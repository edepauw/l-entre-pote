class_name FloppyBody
extends SkeletonModifier3D

## A body held up by muscles, all the time. Runs on top of the animation: the clip gives
## the pose the muscles aim for, and three little physical systems sit on it:
## - the upper body, a pendulum standing on the hips (gravity pulls it over, the muscles
##   pull it back to the clip's pose);
## - the head, a smaller one standing on the top of the back;
## - each arm, a pendulum hanging from its shoulder.
## Each one feels gravity and the acceleration of what it stands on or hangs from: the
## hips set off, brake, bob up and down with the steps, the chest sways under the head,
## the shoulders carry the arms. Hits (hit()) give them a kick.
##
## Drunkenness changes one thing: how strong and how quick the muscles are. Nothing here
## says "lean so far". Sober, the muscles are much stronger than gravity and everything
## snaps back at once. Smashed, they barely beat gravity: the same jolt makes the body
## sag a long way, it comes back slowly and overshoots. The lean comes out of that.

signal knocked(dv: Vector3)     # a hit pushes the whole body (m/s, world): the owner moves it
## The muscles cannot catch it: the owner should let him fall (a rag doll). The hit that did
## it, if any (world point and impulse).
signal fell(point: Vector3, impulse: Vector3)
## With `catches`: his back is carried right over, towards `dir`. He is going down, but on
## his feet first: the owner makes him stagger (Balance.doom) and calls fall() when he does.
signal reeling(dir: Vector3)

## 0 sober .. 1 smashed.
@export_range(0.0, 1.0) var drunk := 0.0
## 0 clear .. 1 out on his feet: what the blows he took have done to him. Each blow adds to
## it (hit()), it wears off slowly, and it counts just like drink: see unsteady().
var dazed := 0.0
## Someone catches his balance with his feet for him (Balance + RecoverySteps): a shove
## above the hips does not floor him here, it is handed over (knocked) and his steps decide.
var catches := false

const G := 9.8
## Muscle strength, as how many times gravity's pull on the segment (sober .. smashed).
## Below 1 he could not stand up; 1.1 is a body that only just holds itself.
const SPINE_HOLD := Vector2(12.0, 1.12)
const HEAD_HOLD := Vector2(16.0, 1.25)
const ARM_HOLD := Vector2(1.4, 0.12)       # hanging: gravity already brings them back
const FORE_HOLD := Vector2(0.8, 0.08)      # the elbow: looser still
## Damping ratio of the muscles (sober .. smashed): low = wobbles before settling.
const SPINE_DAMP := Vector2(0.75, 0.3)
const HEAD_DAMP := Vector2(0.7, 0.25)
const ARM_DAMP := Vector2(0.7, 0.35)
const FORE_DAMP := Vector2(0.8, 0.4)
## The muscles stiffen as the joint bends (the body catches itself before folding).
const CATCH := 0.55             # radians at which they pull twice as hard
const MAX_BEND := 1.1
## The elbow trails the upper arm, but only so far (rad).
const FORE_MAX := 0.5
## The most a shoulder's jolt can be (m/s²).
const SH_ACC_MAX := 8.0
## Nor can a shove that moves the whole body faster than this (m/s), sober .. smashed. A
## 6 kg chair in the chest (about 1 m/s) floors anyone; a medicine ball floors the drunk.
## Blows close together add up (STAGGER_FADE): a volley floors even the sober.
const FALL_PUSH := Vector2(0.9, 0.5)
const STAGGER_FADE := 1.2       # seconds for a shove to be shaken off (e-fold)
## How much more a blow on the legs counts towards a fall than its shove alone.
const TRIP := 0.8
## With feet that catch him (`catches`), FALL_PUSH is only for blows on the legs. Above the
## hips his steps decide, unless the shove is this many times FALL_PUSH: thrown clean off.
const BLOWN := 2.6
## Masses for the hits (kg): the upper body, the head, the whole body.
const UPPER_MASS := 35.0
const HEAD_MASS := 6.0
const BODY_MASS := 75.0
## A tiny tremor of the muscles: the same for everyone, a soft body lets it grow.
const TREMOR := 0.35
## Groggy: how much a blow adds (per m/s it would give the whole body), how much more to
## the head, and how long it takes to wear off (s, e-fold).
const DAZE_GAIN := 0.17
const DAZE_HEAD := 1.6
const DAZE_FADE := 30.0
## How much each bone of the back takes of the upper body's bend, bottom to top.
const SPINE := [["Spine", 0.3], ["Spine1", 0.4], ["Spine2", 0.3]]
const HEAD := [["Neck", 0.45], ["Head", 0.55]]


class Pendulum:
	var bend := Vector3.ZERO      # world, horizontal: where its far end has gone, angle (rad)
	var speed := Vector3.ZERO
	var accel := Vector3.ZERO
	var length := 0.5
	var hanging := false
	var max_bend := MAX_BEND

	## base_acc: acceleration of the joint it hangs from or stands on (world).
	func step(base_acc: Vector3, hold: float, damp: float, noise: Vector3, dt: float) -> void:
		var g := maxf(0.5, G + base_acc.y) / length          # stepping down feels lighter
		var ang := bend.length()
		var dir := bend / ang if ang > 1e-6 else Vector3.ZERO
		var pull := dir * sin(minf(ang, PI * 0.5)) * g        # gravity on the tilted segment
		if hanging:
			pull = -pull
		var k := hold * G / length * (1.0 + (ang / CATCH) * (ang / CATCH))
		# Hanging, gravity stiffens it too: the damping is on the whole of it.
		var c := 2.0 * damp * sqrt((hold + (1.0 if hanging else 0.0)) * G / length)
		var flat := Vector3(base_acc.x, 0.0, base_acc.z)
		accel = pull - bend * k - speed * c - flat / length + noise
		speed += accel * dt
		bend += speed * dt
		bend.y = 0.0
		speed.y = 0.0
		if bend.length() > max_bend:
			bend = bend.normalized() * max_bend
			speed -= bend.normalized() * maxf(0.0, speed.dot(bend.normalized()))


var spine := Pendulum.new()
var head := Pendulum.new()
var arms: Array = [Pendulum.new(), Pendulum.new()]
var fores: Array = [Pendulum.new(), Pendulum.new()]
var fallen := false
var _last_hit := [Vector3.ZERO, Vector3.ZERO, 0.0]   # point, impulse, seconds it still counts
var _stagger := 0.0     # recent shoves, added up and fading (m/s)
var _reeling := false
## The pose as it last went to the screen, every bone (local). The skeleton forgets what its
## modifiers did once the frame is drawn; whoever takes over from here (the rag doll) must
## start from what was seen, not from the bare clip.
var shown: Array[Transform3D] = []

var _hips := -1
var _spine_ids: Array[int] = []
var _head_ids: Array[int] = []
var _shoulders: Array[int] = []
var _arm_ids: Array[int] = []
var _hand_ids: Array[int] = []
var _fore_ids: Array[int] = []
var _neck_id := -1
var _started := false
var _hips_pos := Vector3.ZERO
var _hips_vel := Vector3.ZERO
var _hips_acc := Vector3.ZERO
var _sh_acc: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _noise := Vector3.ZERO
var _noise_to := Vector3.ZERO
var _noise_t := 0.0


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _world(sk: Skeleton3D, b: int) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(b).origin


func _setup(sk: Skeleton3D) -> void:
	# Everything moves in physics ticks: the characters, the thrown things, and this.
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_hips = _find(sk, "Hips")
	for c in SPINE:
		_spine_ids.append(_find(sk, c[0]))
	for c in HEAD:
		_head_ids.append(_find(sk, c[0]))
	_neck_id = _head_ids[0]
	for side in ["Left", "Right"]:
		_shoulders.append(_find(sk, side + "Shoulder"))
		_arm_ids.append(_find(sk, side + "Arm"))
		_hand_ids.append(_find(sk, side + "Hand"))
		_fore_ids.append(_find(sk, side + "ForeArm"))
	var top := _find(sk, "HeadTop_End")
	spine.length = _world(sk, _hips).distance_to(_world(sk, _neck_id))
	head.length = _world(sk, _neck_id).distance_to(_world(sk, top)) * 0.5
	for i in 2:
		arms[i].hanging = true
		arms[i].length = _world(sk, _arm_ids[i]).distance_to(_world(sk, _hand_ids[i]))
		fores[i].hanging = true
		fores[i].max_bend = FORE_MAX
		fores[i].length = _world(sk, _fore_ids[i]).distance_to(_world(sk, _hand_ids[i])) * 1.3   # with the hand
	_hips_pos = _world(sk, _hips)
	_started = true


## Something hits the body: point and impulse (N·s = kg·m/s) in world space.
func hit(point: Vector3, impulse: Vector3) -> void:
	var sk := get_skeleton()
	if sk == null or not _started or fallen:
		return
	var j := Vector3(impulse.x, 0.0, impulse.z)
	var hips := _world(sk, _hips)
	var neck := _world(sk, _neck_id)
	# Turning kick on the upper body: the higher the hit, the longer the lever.
	var up := clampf((point.y - hips.y) / spine.length, -0.5, 1.4)
	if up > 0.0:
		var inertia := UPPER_MASS * spine.length * spine.length / 3.0
		spine.speed += j * up * spine.length / inertia
	# On the head: it is knocked about its neck.
	var hl := point.y - neck.y
	if hl > 0.0:
		var hi := HEAD_MASS * head.length * head.length
		head.speed += j * minf(hl, head.length * 2.0) / hi * 0.35
	# Every blow leaves him a bit more groggy, one to the head most of all. (After the
	# kicks above: this blow is taken with the muscles he had.)
	dazed = minf(1.0, dazed + j.length() / BODY_MASS * DAZE_GAIN * (DAZE_HEAD if hl > 0.0 else 1.0))
	# The arm nearest the hit, if it is right there.
	for i in 2:
		var a := _world(sk, _arm_ids[i])
		var h := _world(sk, _hand_ids[i])
		var seg := Geometry3D.get_closest_point_to_segment(point, a, h)
		if seg.distance_to(point) < arms[i].length * 0.45:
			arms[i].speed += j / (4.0 * arms[i].length)
	# And the whole body slides a little (more where the hit is low).
	var dv := j / BODY_MASS * (1.2 - 0.5 * clampf(up, 0.0, 1.0))
	_last_hit = [point, impulse, 0.6]
	# Knocked clean off his feet: the rag doll takes the blow itself (on the part it
	# struck), so it must not also be in the body's speed. Otherwise the swing itself
	# decides: if the back gets carried all the way over, he goes down (see the step).
	# A blow under the hips takes the feet away: it unbalances him more than it moves him.
	_stagger += dv.length() * (1.0 + TRIP * clampf(-up * 2.0, 0.0, 1.0))
	var limit := lerpf(FALL_PUSH.x, FALL_PUSH.y, unsteady())
	if catches and up >= 0.0:
		# He has feet to catch himself with: the shove goes to the body and the steps
		# decide whether he goes down (see Balance).
		if dv.length() > limit * BLOWN:
			_fall(point, impulse)
		else:
			knocked.emit(dv)
	elif _stagger > limit:
		_fall(point, impulse)
	else:
		knocked.emit(dv)


## The owner's call: he could not catch his balance (or whatever else floors him).
func fall(point := Vector3.ZERO, impulse := Vector3.ZERO) -> void:
	_fall(point, impulse)


func _fall(point: Vector3, impulse: Vector3) -> void:
	if fallen:
		return
	fallen = true
	fell.emit(point, impulse)


## Muscle strength goes down geometrically: each glass takes away the same share of what
## is left, so half drunk is already clearly softer, not just a bit.
static func _soften(range_: Vector2, d: float) -> float:
	return range_.x * pow(range_.y / range_.x, d)


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or dt <= 0.0:
		return
	if not _started:
		_setup(sk)
	if _hips < 0 or _neck_id < 0:
		return
	dazed *= exp(-dt / DAZE_FADE)
	var d := unsteady()

	# The hips, as the clip and the walking move them.
	var hp := _world(sk, _hips)
	var hv := (hp - _hips_pos) / dt
	_hips_pos = hp
	if hv.length() > 30.0:              # teleported
		hv = _hips_vel
	_hips_acc = _hips_acc.lerp((hv - _hips_vel) / dt, 1.0 - exp(-dt * 30.0))
	_hips_vel = hv

	# Muscle tremor: slow random wandering, the same strength drunk or not.
	_noise_t -= dt
	if _noise_t <= 0.0:
		_noise_t = randf_range(0.3, 0.9)
		_noise_to = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * TREMOR
	_noise = _noise.lerp(_noise_to, 1.0 - exp(-dt * 3.0))

	spine.step(_hips_acc, _soften(SPINE_HOLD, d), lerpf(SPINE_DAMP.x, SPINE_DAMP.y, d), _noise, dt)
	_last_hit[2] -= dt
	_stagger *= exp(-dt / STAGGER_FADE)
	if spine.bend.length() >= MAX_BEND * 0.99:
		if catches:
			if not _reeling:
				_reeling = true
				reeling.emit(spine.bend)
		# Carried over: the hit that started it (if recent) goes on into the fall.
		elif _last_hit[2] > 0.0:
			_fall(_last_hit[0], _last_hit[1] * 0.5)
		else:
			_fall(Vector3.ZERO, Vector3.ZERO)
	elif _reeling and spine.bend.length() < MAX_BEND * 0.6:
		_reeling = false
	# The neck rides on the top of the back: its acceleration is the hips' plus the swing.
	var neck_acc := _hips_acc + spine.accel * spine.length
	head.step(neck_acc, _soften(HEAD_HOLD, d), lerpf(HEAD_DAMP.x, HEAD_DAMP.y, d), _noise * 0.5, dt)

	# Bend the bones. Rotations in skeleton space, turned into local ones through the
	# (already bent) parent.
	var basis := sk.global_basis.orthonormalized()
	var to_sk := basis.inverse()
	var parent_q := sk.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
	var chest_q := parent_q
	for i in _spine_ids.size():
		parent_q = _bend(sk, _spine_ids[i], parent_q, spine.bend * float(SPINE[i][1]), Vector3.UP, to_sk)
		chest_q = parent_q
	for i in _head_ids.size():
		parent_q = _bend(sk, _head_ids[i], parent_q, head.bend * float(HEAD[i][1]), Vector3.UP, to_sk)

	# Arms: hang from the shoulders, which the chest carries.
	for i in 2:
		if _arm_ids[i] < 0 or _shoulders[i] < 0:
			continue
		# The shoulder moves with the hips and the swing of the back, like the neck. Not
		# its raw position: that also holds the clip's own shoulder moves and the spin of
		# the body turning round, which would fling the arms out sideways.
		_sh_acc[i] = (_hips_acc + spine.accel * spine.length).limit_length(SH_ACC_MAX)
		arms[i].step(_sh_acc[i], _soften(ARM_HOLD, d), lerpf(ARM_DAMP.x, ARM_DAMP.y, d), _noise * 0.3, dt)
		var shoulder_q: Quaternion = chest_q * sk.get_bone_pose_rotation(_shoulders[i])
		var arm_q := _bend(sk, _arm_ids[i], shoulder_q, arms[i].bend, Vector3.DOWN, to_sk)
		# The forearm hangs from the elbow, which the upper arm swings about: it trails. Only
		# the swing this adds counts, not the clip's own arm swing (the clip already moves
		# the forearm along with it): the shoulder's jolts plus the upper arm's swing.
		if _fore_ids[i] < 0:
			continue
		var el_acc: Vector3 = _sh_acc[i] + arms[i].accel * arms[i].length
		fores[i].step(el_acc, _soften(FORE_HOLD, d), lerpf(FORE_DAMP.x, FORE_DAMP.y, d), _noise * 0.2, dt)
		# It swings about the way it really lies, not about "straight down": folded (see
		# GrooveWalk) it points forwards, and a sideways swing must then carry the fist
		# across the belly, not roll the wrist. Hanging down, this is the same as before.
		var lie := Vector3.DOWN
		if _hand_ids[i] >= 0:
			var seg := sk.get_bone_global_pose(_hand_ids[i]).origin - sk.get_bone_global_pose(_fore_ids[i]).origin
			if seg.length_squared() > 1e-10:
				lie = (basis * seg).normalized()
		_bend(sk, _fore_ids[i], arm_q, fores[i].bend, lie, to_sk)

	shown.resize(sk.get_bone_count())
	for i in shown.size():
		shown[i] = sk.get_bone_pose(i)


## Turns bone b about its joint so its far end goes by `bend` (world, horizontal angle
## vector). `from` is where the segment points when straight (up, or down for arms). A
## segment that lies partly along the bend turns that much less: its end cannot be pushed
## along its own length.
func _bend(sk: Skeleton3D, b: int, parent_q: Quaternion, bend: Vector3, from: Vector3, to_sk: Basis) -> Quaternion:
	if b < 0:
		return parent_q
	var local_q := sk.get_bone_pose_rotation(b)
	var new_q := parent_q * local_q
	var ang := bend.length()
	if ang > 1e-5:
		var across := from.cross(bend / ang)
		if across.length_squared() > 1e-8:
			var axis := (to_sk * across).normalized()
			new_q = Quaternion(axis, ang * across.length()) * new_q
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * new_q).normalized())
	return new_q


## How far the top of the back leans now (radians, any direction).
func lean_angle() -> float:
	return spine.bend.length()


## How unsteady he is, 0 .. 1: his drink plus the blows he has taken. What the muscles here
## go by, and what the owner should give whatever else depends on his state (Balance, ...).
func unsteady() -> float:
	return clampf(drunk + dazed, 0.0, 1.0)
