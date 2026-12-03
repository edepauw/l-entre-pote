class_name DanceMoves
extends SkeletonModifier3D

## Dancing, made up on the spot to a tempo (no clips). On top of the standing pose:
## - the knees bend on the beat (the hips bob down, the feet stay put: leg IK),
## - the hips sway side to side over two beats, the back and shoulders answer the other way,
##   the back twists a little, the head nods,
## - the feet step-touch out and back now and then,
## - the arms do one of a few things, changing every few bars: swing (elbows bent, to and
##   fro), pump (a fist up on the beat), raise (both hands up, swaying), clap (hands meet
##   in front on the beat).
## Each dancer has his own mix (`style`, set once) and drifts. Drunk, he is late on the
## beat and wanders off it, everything gets bigger and sloppier (and the floppy body after
## this adds the rest).
##
## Sits after GrooveWalk and BEFORE RecoverySteps / FloppyBody. `level` 0 does nothing (one
## test a tick); the owner eases it up to dance and down to stop (and down while his feet
## are busy catching his balance).

## The node that carries the character (basis.z his front).
var body: Node3D
## Beats per minute, and the shared clock (seconds) so a floor dances together.
var bpm := 120.0
var clock := 0.0
var drunk := 0.0
## 0 not dancing .. 1 dancing (owner eases it).
var level := 0.0
## His own mix: bounce, sway, twist, nod, steps (0..1 each), set by the owner.
var style := Vector4(1, 1, 0.5, 1)
var steps := 0.5
## Arm moves: 0 swing, 1 pump, 2 raise, 3 clap. The owner may set `arms`; otherwise he
## changes on his own every few bars.
var arms := 0
## The beat the last bar started on (the owner can read `beat` to know where he is).
var beat := 0.0

enum { SWING, PUMP, RAISE, CLAP }

const BOUNCE := 0.055           # m the hips bob down on the beat
const SWAY := 0.05              # m across over two beats
const LEAN := 0.12              # rad the back answers the sway
const TWIST := 0.25             # rad the back turns
const NOD := 0.22               # rad the head nods
const STEP_OUT := 0.13          # m a step-touch goes out
const STEP_LIFT := 0.05
const LATE := 0.12              # beats late, smashed
const DRIFT := 0.18             # beats he wanders off it, smashed
const BIGGER := 0.6             # how much bigger smashed
const ARM_BLEND := 6.0          # 1/s, to a new arm move

var _set := false
var _hips := -1
var _spine := -1
var _chest := -1
var _neck := -1
var _head := -1
var _arm: Array[int] = [-1, -1]
var _fore: Array[int] = [-1, -1]
var _hand: Array[int] = [-1, -1]
var _up: Array[int] = [-1, -1]
var _knee: Array[int] = [-1, -1]
var _foot: Array[int] = [-1, -1]
var _a1 := 0.1
var _a2 := 0.1
var _l1 := 0.1
var _l2 := 0.1
var _scale := 1.0
var _anchor: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # feet, in the body's frame
var _planted := false
var _drift := 0.0
var _drift_to := 0.0
var _drift_t := 0.0
var _hand_now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # body frame, from the shoulder
var _bar := -1


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	_hips = _find(sk, "Hips")
	_spine = _find(sk, "Spine")
	_chest = _find(sk, "Spine2")
	_neck = _find(sk, "Neck")
	_head = _find(sk, "Head")
	var i := 0
	for side: String in ["Left", "Right"]:
		_arm[i] = _find(sk, side + "Arm")
		_fore[i] = _find(sk, side + "ForeArm")
		_hand[i] = _find(sk, side + "Hand")
		_up[i] = _find(sk, side + "UpLeg")
		_knee[i] = _find(sk, side + "Leg")
		_foot[i] = _find(sk, side + "Foot")
		i += 1
	if _hips < 0 or _spine < 0 or _head < 0 or _arm.has(-1) or _fore.has(-1) or _hand.has(-1) or _up.has(-1) or _knee.has(-1) or _foot.has(-1):
		_hips = -1
		return
	_a1 = sk.get_bone_global_rest(_arm[0]).origin.distance_to(sk.get_bone_global_rest(_fore[0]).origin)
	_a2 = sk.get_bone_global_rest(_fore[0]).origin.distance_to(sk.get_bone_global_rest(_hand[0]).origin)
	_l1 = sk.get_bone_global_rest(_up[0]).origin.distance_to(sk.get_bone_global_rest(_knee[0]).origin)
	_l2 = sk.get_bone_global_rest(_knee[0]).origin.distance_to(sk.get_bone_global_rest(_foot[0]).origin)
	_scale = sk.global_basis.get_scale().y


func _process_modification_with_delta(dt: float) -> void:
	if level <= 0.0:
		_planted = false
		return
	var sk := get_skeleton()
	if sk == null or body == null or dt <= 0.0:
		return
	if not _set:
		_setup(sk)
	if _hips < 0:
		return
	var xf := sk.global_transform
	var bt := body.global_transform
	var bx := bt.basis.x.normalized()
	var by := Vector3.UP
	var bz := bt.basis.z.normalized()
	var to_sk := sk.global_basis.inverse()
	var d := clampf(drunk, 0.0, 1.0)
	var w := level * level * (3.0 - 2.0 * level)
	var big := (1.0 + BIGGER * d) * w
	if not _planted:
		# Where his feet are as he starts: they stay there.
		_planted = true
		for i in 2:
			_anchor[i] = bt.affine_inverse() * (xf * sk.get_bone_global_pose(_foot[i]).origin)
			_hand_now[i] = Vector3.ZERO
	# Where he is in the music: late and wandering, drunk.
	_drift_t -= dt
	if _drift_t <= 0.0:
		_drift_t = randf_range(1.0, 3.0)
		_drift_to = randf_range(-1.0, 1.0) * DRIFT * d
	_drift = lerpf(_drift, _drift_to, 1.0 - exp(-dt * 1.5))
	beat = clock * bpm / 60.0 - LATE * d + _drift
	var ph := beat - floorf(beat)
	var two := fposmod(beat, 2.0) / 2.0
	var down := 0.5 - 0.5 * cos(TAU * ph)                 # 0 on the beat .. 1 between
	down = 1.0 - down                                      # 1 on the beat: knees bent
	down = down * down
	var across := sin(TAU * two)
	# A new bar: maybe new arms, maybe a step-touch this bar.
	var bar := int(floorf(beat / 4.0))
	if bar != _bar:
		_bar = bar
		if randf() < 0.35:
			arms = randi() % 4

	# The hips: down on the beat, across over two.
	var hip_move := -by * (BOUNCE * style.x * down) + bx * (SWAY * style.y * across)
	hip_move *= big
	var hp := sk.get_bone_parent(_hips)
	var mv := to_sk * hip_move
	if hp >= 0:
		mv = sk.get_bone_global_pose(hp).basis.inverse() * mv
	sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) + mv)
	# The back: leans against the sway, twists, a little forward on the beat; the head nods.
	_turn(sk, _spine, Quaternion((to_sk * bz).normalized(), LEAN * style.y * across * big))
	_turn(sk, _spine, Quaternion((to_sk * by).normalized(), TWIST * style.z * sin(TAU * two + 0.6) * big))
	_turn(sk, _spine, Quaternion((to_sk * bx).normalized(), 0.06 * down * big))
	var nod := NOD * style.w * (down - 0.4) * big
	_turn(sk, _head, Quaternion((to_sk * bx).normalized(), nod))

	# The feet: put, or stepping out and back (the right on bars even, the left odd).
	for i in 2:
		var k := 1.0 if i == 0 else -1.0
		var a := bt * _anchor[i]
		var stepping := steps > 0.0 and (bar % 2 == i)
		if stepping:
			# Out on beat 1, back on beat 3 of the bar.
			var bb := fposmod(beat, 4.0)
			var out := smoothstep(0.0, 0.5, bb) * (1.0 - smoothstep(2.0, 2.5, bb))
			var lift := 0.0
			if bb < 0.5:
				lift = sin(PI * bb / 0.5)
			elif bb > 2.0 and bb < 2.5:
				lift = sin(PI * (bb - 2.0) / 0.5)
			a += bx * (k * STEP_OUT * steps * out * big) + by * (STEP_LIFT * lift * big)
		_leg(sk, i, xf.affine_inverse() * a, (to_sk * bz).normalized())

	# The arms.
	for i in 2:
		var k := 1.0 if i == 0 else -1.0
		var sh := xf * sk.get_bone_global_pose(_arm[i]).origin
		var reach := (_a1 + _a2) * _scale
		var want := Vector3.ZERO      # body frame, from the shoulder
		match arms:
			SWING:
				var s := across * (1.0 if i == 0 else -1.0)
				want = Vector3(-k * 0.1, -0.2 + 0.06 * down, 0.18 + 0.12 * s)
			PUMP:
				var mine := (int(floorf(beat)) % 2) == i
				var p := (1.0 - ph) * (1.0 - ph) if mine else 0.0
				want = Vector3(k * 0.14 * p, lerpf(-0.18, 0.36, p), lerpf(0.2, 0.16, p))
			RAISE:
				var sw := sin(TAU * two) * 0.12
				want = Vector3(k * 0.28 + sw, 0.3, 0.08)
			CLAP:
				var c := down
				want = Vector3(-k * lerpf(0.08, 0.24, 1.0 - c), -0.17 + 0.05 * c, 0.3)
		_hand_now[i] = _hand_now[i].lerp(want, 1.0 - exp(-dt * ARM_BLEND * (1.0 - 0.4 * d)))
		var h := _hand_now[i]
		var target := sh + bx * (h.x) + by * h.y + bz * h.z
		target = sh + (target - sh).limit_length(reach * 0.98)
		var now := xf * sk.get_bone_global_pose(_hand[i]).origin
		var pole := Vector3.DOWN * 0.7 + bx * (k * 0.7) - bz * 0.2
		_reach(sk, i, xf.affine_inverse() * now.lerp(target, w), to_sk * pole)


## Turns bone b, in skeleton space, by q (on top of the pose it has).
func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())


func _point(sk: Skeleton3D, b: int, tip: int, dir: Vector3) -> void:
	var now := sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(b).origin
	if now.length_squared() < 1e-10 or dir.length_squared() < 1e-10:
		return
	_turn(sk, b, Quaternion(now.normalized(), dir.normalized()))


## Arm i: the wrist at `to` (skeleton space), the elbow towards `pole`.
func _reach(sk: Skeleton3D, i: int, to: Vector3, pole: Vector3) -> void:
	var a := sk.get_bone_global_pose(_arm[i]).origin
	var v := to - a
	var full := _a1 + _a2
	var dist := clampf(v.length(), full * 0.25, full * 0.998)
	var dir := v.normalized() if v.length_squared() > 1e-10 else Vector3.DOWN
	var cos_a := clampf((_a1 * _a1 + dist * dist - _a2 * _a2) / (2.0 * _a1 * dist), -1.0, 1.0)
	var side := pole - dir * pole.dot(dir)
	if side.length_squared() < 1e-6:
		side = Vector3.DOWN - dir * dir.dot(Vector3.DOWN)
	side = side.normalized()
	var elbow := a + (dir * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * _a1
	_point(sk, _arm[i], _fore[i], elbow - a)
	_point(sk, _fore[i], _hand[i], a + dir * dist - sk.get_bone_global_pose(_fore[i]).origin)


## Leg i: the ankle at `to` (skeleton space), the knee towards `front`; the foot keeps its turn.
func _leg(sk: Skeleton3D, i: int, to: Vector3, front: Vector3) -> void:
	var a := sk.get_bone_global_pose(_up[i]).origin
	var foot_q := sk.get_bone_global_pose(_foot[i]).basis.get_rotation_quaternion()
	var v := to - a
	var full := _l1 + _l2
	var dist := clampf(v.length(), full * 0.3, full * 0.998)
	var dir := v.normalized() if v.length_squared() > 1e-10 else Vector3.DOWN
	var cos_a := clampf((_l1 * _l1 + dist * dist - _l2 * _l2) / (2.0 * _l1 * dist), -1.0, 1.0)
	var side := front - dir * front.dot(dir)
	if side.length_squared() < 1e-6:
		side = Vector3.UP - dir * dir.y
	side = side.normalized()
	var knee := a + (dir * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * _l1
	_point(sk, _up[i], _knee[i], knee - a)
	_point(sk, _knee[i], _foot[i], a + dir * dist - sk.get_bone_global_pose(_knee[i]).origin)
	var shin_q := sk.get_bone_global_pose(_knee[i]).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_foot[i], (shin_q.inverse() * foot_q).normalized())
