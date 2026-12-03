class_name StairFeet
extends SkeletonModifier3D

## Feet on uneven ground (steps, a kerb, a platform): the walk clip thinks the floor is flat
## at the body's height; this puts each foot down on what is really under it, and lifts the
## swinging one over what is ahead of it.
##
## - A foot on the ground stays on the ground under it.
## - A foot in the air looks a little ahead and climbs (or comes down) to what it will land
##   on, at a speed that is quick sober and sluggish drunk. If the step ahead is higher than
##   the foot got, the toe catches the edge: `stubbed` (the owner makes him trip).
## - The hips come down as far as needed for the lower leg to reach.
##
## The owner gives `ground` (x, z -> height of the floor there, world) and carries the body
## along a smooth height (the slope of the stairs, not every step).
##
## Sits after GrooveWalk and BEFORE RecoverySteps / FightMoves / FloppyBody. On flat ground,
## the feet where the clip has them: a couple of ground lookups a tick, nothing else.

signal stubbed(side: int, at: Vector3)

## The node that carries the character (its basis.z is his front, its y the floor the clip
## walks on).
var body: Node3D
## func(x: float, z: float) -> float
var ground: Callable
var drunk := 0.0

const LOOK := 0.18              # m ahead of the ankle the swinging foot looks
const TOE := 0.09               # m from the ankle to the toe
const HEEL := 0.04
const CLIMB := Vector2(6.0, 2.0)        # m/s a swinging foot rises to a step: sober .. smashed
const DROP := 2.0               # m/s it comes down to a lower one
const LIFT := Vector2(1.0, 0.65)        # how much of the clip's own lift he keeps
const STEP_LIFT := 0.05         # m more a foot is lifted going up a step
const STANCE := 0.025           # m off the floor (clip) under which a foot is down
const STRETCH := 0.985
const DROP_MAX := 0.35          # share of the leg the hips may come down
const STEP_MAX := 0.35          # m: anything higher than this above his foot is a wall, not a step
const FOLLOW := 20.0

var _set := false
var _hips := -1
var _up: Array[int] = [-1, -1]
var _knee: Array[int] = [-1, -1]
var _foot: Array[int] = [-1, -1]
var _l1 := 0.1
var _l2 := 0.1
var _scale := 1.0
var _ankle := 0.1
var _g: Array[float] = [0.0, 0.0]       # height of the floor each foot is on (or going to)
var _air: Array[bool] = [false, false]
var _hit: Array[bool] = [false, false]  # already stubbed this swing
var _toe: Array[float] = [0.0, 0.0]     # floor under the toe last tick
var _drop := 0.0
var _on := false


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	_hips = _find(sk, "Hips")
	var i := 0
	for side: String in ["Left", "Right"]:
		_up[i] = _find(sk, side + "UpLeg")
		_knee[i] = _find(sk, side + "Leg")
		_foot[i] = _find(sk, side + "Foot")
		i += 1
	if _hips < 0 or _up.has(-1) or _knee.has(-1) or _foot.has(-1):
		_hips = -1
		return
	_l1 = sk.get_bone_global_rest(_up[0]).origin.distance_to(sk.get_bone_global_rest(_knee[0]).origin)
	_l2 = sk.get_bone_global_rest(_knee[0]).origin.distance_to(sk.get_bone_global_rest(_foot[0]).origin)
	_scale = sk.global_basis.get_scale().y
	var xf := sk.global_transform
	_ankle = minf((xf * sk.get_bone_global_pose(_foot[0]).origin).y, (xf * sk.get_bone_global_pose(_foot[1]).origin).y) - body.global_position.y
	_g[0] = body.global_position.y
	_g[1] = body.global_position.y
	_toe[0] = body.global_position.y
	_toe[1] = body.global_position.y


## The floor a foot at `p` stands on: the highest point under its sole.
func _under(p: Vector3, fwd: Vector3) -> float:
	var a: float = ground.call(p.x + fwd.x * TOE, p.z + fwd.z * TOE)
	var b: float = ground.call(p.x - fwd.x * HEEL, p.z - fwd.z * HEEL)
	# A wall is not something to stand on.
	var top := body.global_position.y + STEP_MAX
	if a > top:
		a = b
	if b > top:
		b = a
	return minf(maxf(a, b), top)


func _process_modification_with_delta(dt: float) -> void:
	if body == null or not ground.is_valid() or dt <= 0.0:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if not _set:
		_setup(sk)
	if _hips < 0:
		return
	var xf := sk.global_transform
	var base := body.global_position.y
	var fwd := body.global_basis.z
	var d := clampf(drunk, 0.0, 1.0)
	var t: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var flat := true
	for i in 2:
		var clip := xf * sk.get_bone_global_pose(_foot[i]).origin
		var lift := maxf(0.0, clip.y - base - _ankle)
		var here := _under(clip, fwd)
		if lift < STANCE:
			if _air[i]:
				_air[i] = false
				_hit[i] = false
			_g[i] = here
		else:
			_air[i] = true
			var ahead := _under(clip + fwd * LOOK, fwd)
			var want := maxf(here, ahead)
			if want > _g[i]:
				_g[i] = minf(want, _g[i] + lerpf(CLIMB.x, CLIMB.y, d) * dt)
			else:
				_g[i] = maxf(want, _g[i] - DROP * dt)
			# The toe against the edge of a step it has not cleared.
			var sole := _g[i] + lift * lerpf(LIFT.x, LIFT.y, d)
			var toe_floor: float = ground.call(clip.x + fwd.x * TOE, clip.z + fwd.z * TOE)
			# Only as the toe comes over the edge of a step (not a foot lifting off with its toe
			# already past one).
			var crossed := toe_floor > _toe[i] + 0.03 and toe_floor < _g[i] + STEP_MAX
			if not _hit[i] and crossed and toe_floor > sole + lerpf(0.08, 0.03, d):
				_hit[i] = true
				stubbed.emit(i, Vector3(clip.x + fwd.x * TOE, toe_floor, clip.z + fwd.z * TOE))
		_toe[i] = ground.call(clip.x + fwd.x * TOE, clip.z + fwd.z * TOE)
		var up_step := maxf(0.0, _g[i] - base)
		var keep := lerpf(LIFT.x, LIFT.y, d)
		var y := _g[i] + _ankle + lift * keep + (STEP_LIFT * minf(1.0, lift / 0.05) if up_step > 0.03 and _air[i] else 0.0)
		t[i] = Vector3(clip.x, y, clip.z)
		if absf(y - clip.y) > 0.004:
			flat = false
	if flat and _drop < 0.002:
		_on = false
		return
	_on = true
	# The hips: down until both legs reach.
	var span := (_l1 + _l2) * _scale * STRETCH
	var drop := 0.0
	for i in 2:
		var h := xf * sk.get_bone_global_pose(_up[i]).origin
		var flat_d := Vector2(t[i].x - h.x, t[i].z - h.z).length()
		var up := h.y - t[i].y
		drop = maxf(drop, up - sqrt(maxf(span * span - flat_d * flat_d, 0.0)))
	drop = clampf(drop, 0.0, DROP_MAX * span)
	_drop = lerpf(_drop, drop, 1.0 - exp(-dt * FOLLOW))
	var to_sk := sk.global_basis.inverse()
	if _drop > 0.0005:
		var move := to_sk * Vector3(0.0, -_drop, 0.0)
		var hp := sk.get_bone_parent(_hips)
		if hp >= 0:
			move = sk.get_bone_global_pose(hp).basis.inverse() * move
		sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) + move)
	var inv := xf.affine_inverse()
	var front := (to_sk * fwd).normalized()
	_reach(sk, 0, inv * t[0], front)
	_reach(sk, 1, inv * t[1], front)


## The floor under his feet, for the owner (the lower of the two).
func support() -> float:
	return minf(_g[0], _g[1])


## Bends leg i so its ankle is at `to` (skeleton space), the knee towards `front`. The
## foot keeps the turn the clip gave it.
func _reach(sk: Skeleton3D, i: int, to: Vector3, front: Vector3) -> void:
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
	_aim(sk, _up[i], _knee[i], knee - a)
	_aim(sk, _knee[i], _foot[i], a + dir * dist - sk.get_bone_global_pose(_knee[i]).origin)
	var shin_q := sk.get_bone_global_pose(_knee[i]).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_foot[i], (shin_q.inverse() * foot_q).normalized())


func _aim(sk: Skeleton3D, b: int, tip: int, dir: Vector3) -> void:
	var now := sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(b).origin
	if now.length_squared() < 1e-10 or dir.length_squared() < 1e-10:
		return
	var q := Quaternion(now.normalized(), dir.normalized())
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())
