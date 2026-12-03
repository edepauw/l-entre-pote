class_name TalkMoves
extends SkeletonModifier3D

## Being in a conversation, made up on the spot (no clips):
## - looking at someone: the head turns to a point, helped by the neck and the top of the
##   back, as far as a neck goes;
## - talking: the hands come up in front of him and move with the words, now and then a
##   bigger gesture to make a point (one hand or both, a new choice each sentence);
## - nodding (the owner calls nod()), laughing (laugh()): the head and back tip back and
##   the shoulders shake.
## Drunk: bigger gestures, slower to look round.
##
## Sits after GrooveWalk and BEFORE RecoverySteps / FloppyBody. Not looking, not talking,
## not laughing: one test a tick.

## The node that carries the character (basis.z his front).
var body: Node3D
## A point to look at, world; ZERO: straight ahead.
var look_at := Vector3.ZERO
var talking := false
var drunk := 0.0
## His own way: how big his gestures are (0.5 .. 1.5).
var size := 1.0

const YAW_MAX := 1.1            # rad he turns his head and shoulders to look
const PITCH_MAX := 0.45
const SHARE := Vector3(0.3, 0.3, 0.4)   # of the turn: top of the back, neck, head
const LOOK_RATE := Vector2(6.0, 3.0)    # 1/s: sober .. smashed
const TALK_BLEND := 3.0         # 1/s the hands come up / go down
const HANDS := Vector3(0.08, -0.1, 0.42)        # hands in front of the belly: towards the middle, down, forwards (from the shoulder)
const WORDS := 3.2              # Hz the hands move with
const POINT := Vector2(0.9, 2.2)        # s between two bigger gestures
const NOD := 0.2                # rad
const NOD_TIME := 0.45
const LAUGH_TIME := 1.6
const LAUGH_BACK := 0.22        # rad the back tips
const LAUGH_HEAD := 0.3
const SHAKE := 7.0              # Hz the shoulders shake laughing

var _set := false
var _chest := -1
var _neck := -1
var _head := -1
var _arm: Array[int] = [-1, -1]
var _fore: Array[int] = [-1, -1]
var _hand: Array[int] = [-1, -1]
var _a1 := 0.1
var _a2 := 0.1
var _scale := 1.0
var _yaw := 0.0
var _pitch := 0.0
var _talk := 0.0
var _t := 0.0
var _hands := 1                 # 0 left, 1 right, 2 both
var _point := 0.0               # a bigger gesture going: 1 .. 0
var _next_point := 1.0
var _sentence := 0.0
var _nod := 0.0
var _laugh := 0.0
var _hand_now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func nod() -> void:
	_nod = 1.0


func laugh() -> void:
	_laugh = 1.0


func busy() -> bool:
	return look_at != Vector3.ZERO or talking or _talk > 0.0 or _nod > 0.0 or _laugh > 0.0 or absf(_yaw) > 0.01 or absf(_pitch) > 0.01


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	_chest = _find(sk, "Spine2")
	_neck = _find(sk, "Neck")
	_head = _find(sk, "Head")
	var i := 0
	for side: String in ["Left", "Right"]:
		_arm[i] = _find(sk, side + "Arm")
		_fore[i] = _find(sk, side + "ForeArm")
		_hand[i] = _find(sk, side + "Hand")
		i += 1
	if _chest < 0 or _neck < 0 or _head < 0 or _arm.has(-1) or _fore.has(-1) or _hand.has(-1):
		_head = -1
		return
	_a1 = sk.get_bone_global_rest(_arm[0]).origin.distance_to(sk.get_bone_global_rest(_fore[0]).origin)
	_a2 = sk.get_bone_global_rest(_fore[0]).origin.distance_to(sk.get_bone_global_rest(_hand[0]).origin)
	_scale = sk.global_basis.get_scale().y


func _process_modification_with_delta(dt: float) -> void:
	if _set and not busy():
		return
	var sk := get_skeleton()
	if sk == null or body == null or dt <= 0.0:
		return
	if not _set:
		_setup(sk)
	if _head < 0:
		return
	_t += dt
	var d := clampf(drunk, 0.0, 1.0)
	var xf := sk.global_transform
	var to_sk := sk.global_basis.inverse()
	var bx := body.global_basis.x.normalized()
	var bz := body.global_basis.z.normalized()

	# Looking: where the target is from his head, in his own frame.
	var want_yaw := 0.0
	var want_pitch := 0.0
	if look_at != Vector3.ZERO:
		var head := xf * sk.get_bone_global_pose(_head).origin
		var local := body.global_basis.orthonormalized().inverse() * (look_at - head)
		want_yaw = clampf(atan2(local.x, local.z), -YAW_MAX, YAW_MAX)
		want_pitch = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -PITCH_MAX, PITCH_MAX)
	var k := 1.0 - exp(-dt * lerpf(LOOK_RATE.x, LOOK_RATE.y, d))
	_yaw = lerpf(_yaw, want_yaw, k)
	_pitch = lerpf(_pitch, want_pitch, k)
	# Nodding and laughing, on top.
	var nod_a := 0.0
	if _nod > 0.0:
		_nod = maxf(0.0, _nod - dt / NOD_TIME)
		nod_a = sin(PI * (1.0 - _nod)) * NOD
	var back := 0.0
	var head_back := 0.0
	if _laugh > 0.0:
		_laugh = maxf(0.0, _laugh - dt / LAUGH_TIME)
		var e := sin(PI * (1.0 - _laugh))
		back = LAUGH_BACK * e * (1.0 + 0.5 * d) + 0.04 * e * sin(TAU * SHAKE * _t)
		head_back = LAUGH_HEAD * e
	var up := (to_sk * Vector3.UP).normalized()
	var side := (to_sk * (Basis(Vector3.UP, _yaw) * bx)).normalized()
	var bones: Array[int] = [_chest, _neck, _head]
	for i in 3:
		var s: float = SHARE[i]
		_turn(sk, bones[i], Quaternion(up, _yaw * s))
		var tip := -_pitch * s
		if i == 0:
			tip -= back
		elif i == 2:
			tip += nod_a - head_back
		_turn(sk, bones[i], Quaternion(side, tip))

	# Talking: the hands.
	_talk = move_toward(_talk, 1.0 if talking else 0.0, dt * TALK_BLEND)
	if _talk <= 0.0 and _laugh <= 0.0:
		return
	_sentence -= dt
	if _sentence <= 0.0:
		_sentence = randf_range(1.5, 4.0)
		var r := randf()
		_hands = 1 if r < 0.45 else (0 if r < 0.65 else 2)
	_next_point -= dt
	if _next_point <= 0.0:
		_next_point = randf_range(POINT.x, POINT.y)
		_point = 1.0
	_point = maxf(0.0, _point - dt * 2.2)
	var big := size * (1.0 + 0.6 * d)
	var w := _talk * _talk * (3.0 - 2.0 * _talk)
	for i in 2:
		var mine := _hands == 2 or _hands == i
		var kk := 1.0 if i == 0 else -1.0
		var want := Vector3.ZERO
		if mine and talking:
			var ph := _t * TAU * WORDS + i * 1.7
			var p := sin(PI * (1.0 - _point)) if _point > 0.0 else 0.0
			want = Vector3(HANDS.x, HANDS.y, HANDS.z)
			want += Vector3(0.03 * sin(ph * 0.7), 0.035 * sin(ph), 0.025 * sin(ph * 1.3)) * big
			# The point being made: the hand goes out and up, palm open.
			want += Vector3(-0.08, 0.1, 0.1) * p * big
		else:
			want = Vector3(-0.06, -0.38, 0.12)      # down by his side
		_hand_now[i] = _hand_now[i].lerp(want, 1.0 - exp(-dt * 8.0))
		var h := _hand_now[i]
		var sh := xf * sk.get_bone_global_pose(_arm[i]).origin
		var target := sh + bx * (-kk * h.x) + Vector3.UP * h.y + bz * h.z
		target = sh + (target - sh).limit_length((_a1 + _a2) * _scale * 0.98)
		var now := xf * sk.get_bone_global_pose(_hand[i]).origin
		var pole := Vector3.DOWN * 0.8 + bx * (kk * 0.6) - bz * 0.3
		_reach(sk, i, xf.affine_inverse() * now.lerp(target, w), to_sk * pole)


func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())


func _point_bone(sk: Skeleton3D, b: int, tip: int, dir: Vector3) -> void:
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
	var s := pole - dir * pole.dot(dir)
	if s.length_squared() < 1e-6:
		s = Vector3.DOWN - dir * dir.dot(Vector3.DOWN)
	s = s.normalized()
	var elbow := a + (dir * cos_a + s * sqrt(1.0 - cos_a * cos_a)) * _a1
	_point_bone(sk, _arm[i], _fore[i], elbow - a)
	_point_bone(sk, _fore[i], _hand[i], a + dir * dist - sk.get_bone_global_pose(_fore[i]).origin)
