class_name RecoverySteps
extends SkeletonModifier3D

## The legs of a man catching his balance (see Balance, which decides where the feet go).
## While Balance is active this pins each foot where Balance has it on the floor, whatever
## the body does above them: the body is shoved, the feet stay, and one of them steps. The
## hips come down and across as far as needed for both legs to reach.
##
## Sits after GrooveWalk and BEFORE FloppyBody among the skeleton's children: it moves the
## hips, and the floppy body feels that (the lunge and the landing swing the back and arms).
##
## Left alone (no recent shove) it does nothing at all: one test per tick.

var balance: Balance
## The node that carries the character over the floor (its basis.z is his front).
var body: Node3D

const BLEND_IN := 0.07          # s to take the feet over from the clip
const BLEND_OUT := 0.3          # s to give them back
const STRETCH := 0.985          # how straight a leg may get (share of its length)
const DROP_MAX := 0.3           # how far the hips may come down (share of the leg)
const FOLLOW := 25.0            # 1/s the hips follow what the legs need

var _w := 0.0
var _set := false
var _hips := -1
var _up: Array[int] = [-1, -1]
var _knee: Array[int] = [-1, -1]
var _foot: Array[int] = [-1, -1]
var _l1 := 0.1
var _l2 := 0.1
var _ankle := 0.1               # m the ankle bone is above the floor, standing
var _scale := 1.0
var _fwd := 0.0                 # m the ankles stand in front of the body's middle (behind: < 0)
var _air: Array[float] = [0.0, 0.0]         # m a foot was off the floor when taken over
var _seen: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # where the ankles last were, world
var _drop := 0.0
var _shift := Vector3.ZERO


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
	# Where he keeps his feet, standing (the pose of this first tick), made even.
	var inv := body.global_transform.affine_inverse()
	var l := inv * (sk.global_transform * sk.get_bone_global_pose(_foot[0]).origin)
	var r := inv * (sk.global_transform * sk.get_bone_global_pose(_foot[1]).origin)
	var half := (absf(l.x) + absf(r.x)) * 0.5
	var fwd := (l.z + r.z) * 0.5
	_ankle = (l.y + r.y) * 0.5
	_fwd = fwd
	balance.home[0] = Vector3(half, 0.0, 0.0)
	balance.home[1] = Vector3(-half, 0.0, 0.0)
	balance.leg = (_l1 + _l2) * _scale


func _process_modification_with_delta(dt: float) -> void:
	if balance == null or body == null:
		return
	var on := balance.active
	if not on and _w <= 0.0 and _set:
		return
	var sk := get_skeleton()
	if sk == null or dt <= 0.0:
		return
	if not _set:
		_setup(sk)
	if _hips < 0 or (not on and _w <= 0.0):
		return

	var xf := sk.global_transform
	var floor_y := body.global_position.y
	var clip0 := xf * sk.get_bone_global_pose(_foot[0]).origin
	var clip1 := xf * sk.get_bone_global_pose(_foot[1]).origin
	# Balance keeps the feet by the middle of their soles; the ankle bones are a bit behind.
	var heel := body.global_basis.z * _fwd
	var w := _w * _w * (3.0 - 2.0 * _w)
	if on and balance.need_feet:
		# Taking the feet over: from where they are on screen right now.
		balance.need_feet = false
		var s0 := clip0.lerp(_seen[0], w)
		var s1 := clip1.lerp(_seen[1], w)
		_air[0] = maxf(0.0, s0.y - floor_y - _ankle)
		_air[1] = maxf(0.0, s1.y - floor_y - _ankle)
		balance.foot[0] = Vector3(s0.x - heel.x, 0.0, s0.z - heel.z)
		balance.foot[1] = Vector3(s1.x - heel.x, 0.0, s1.z - heel.z)
		if _w <= 0.0:
			_drop = 0.0
			_shift = Vector3.ZERO
	_w = move_toward(_w, 1.0 if on else 0.0, dt / (BLEND_IN if on else BLEND_OUT))
	w = _w * _w * (3.0 - 2.0 * _w)
	var fade := exp(-dt * 18.0)
	_air[0] *= fade
	_air[1] *= fade
	var f0 := balance.foot[0] + heel
	var f1 := balance.foot[1] + heel
	var t0 := clip0.lerp(Vector3(f0.x, floor_y + _ankle + f0.y + _air[0], f0.z), w)
	var t1 := clip1.lerp(Vector3(f1.x, floor_y + _ankle + f1.y + _air[1], f1.z), w)
	_seen[0] = t0
	_seen[1] = t1

	# The hips: down until both legs reach, then across for what is still out of reach.
	var h0 := xf * sk.get_bone_global_pose(_up[0]).origin
	var h1 := xf * sk.get_bone_global_pose(_up[1]).origin
	var len := (_l1 + _l2) * _scale * STRETCH
	var d0 := Vector2(t0.x - h0.x, t0.z - h0.z).length()
	var d1 := Vector2(t1.x - h1.x, t1.z - h1.z).length()
	var up0 := h0.y - t0.y
	var up1 := h1.y - t1.y
	var drop := maxf(up0 - sqrt(maxf(len * len - d0 * d0, 0.0)), up1 - sqrt(maxf(len * len - d1 * d1, 0.0)))
	drop = clampf(drop, 0.0, DROP_MAX * len)
	var r0 := sqrt(maxf(len * len - (up0 - drop) * (up0 - drop), 0.0))
	var r1 := sqrt(maxf(len * len - (up1 - drop) * (up1 - drop), 0.0))
	var shift := Vector3.ZERO
	for _k in 2:
		var v0 := Vector3(t0.x - h0.x - shift.x, 0.0, t0.z - h0.z - shift.z)
		if v0.length() > r0:
			shift += v0.normalized() * (v0.length() - r0)
		var v1 := Vector3(t1.x - h1.x - shift.x, 0.0, t1.z - h1.z - shift.z)
		if v1.length() > r1:
			shift += v1.normalized() * (v1.length() - r1)
	balance.strain = shift.length() if on else 0.0
	var k := 1.0 - exp(-dt * FOLLOW)
	_drop = lerpf(_drop, drop, k)
	_shift = _shift.lerp(shift, k)
	var to_sk := sk.global_basis.inverse()
	var move := to_sk * (_shift - Vector3(0.0, _drop, 0.0))
	var hp := sk.get_bone_parent(_hips)
	if hp >= 0:
		move = sk.get_bone_global_pose(hp).basis.inverse() * move
	sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) + move)

	var inv := xf.affine_inverse()
	var front := (to_sk * body.global_basis.z).normalized()
	_reach(sk, 0, inv * t0, front)
	_reach(sk, 1, inv * t1, front)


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


## Turns bone b the shortest way so that `tip` (its child) lies along `dir` (skeleton space).
func _aim(sk: Skeleton3D, b: int, tip: int, dir: Vector3) -> void:
	var now := sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(b).origin
	if now.length_squared() < 1e-10 or dir.length_squared() < 1e-10:
		return
	var q := Quaternion(now.normalized(), dir.normalized())
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())
