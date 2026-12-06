class_name FightMoves
extends SkeletonModifier3D

## A man's moves in a brawl, made up on the spot (no clips): a punch, a low kick, an
## overarm throw, carrying a thing in his hand, reaching for one, and drinking from it. Each is a wind-up, a quick strike and a
## recoil. The arm is aimed at a point (the fist leads, the elbow follows), the back turns
## into the blow; the kick swings the thigh.
##
## At the end of the strike `event` is set (the kind of move) and `fist` says where the
## fist (or foot) got to, world: the owner decides what it hit, and clears `event`.
##
## Sits after GrooveWalk and RecoverySteps and BEFORE FloppyBody: the floppy body lets the
## punching arm swing loose on top of it, as drunk as he is.
##
## Doing nothing (no move, nothing in hand) costs one test per tick.

enum { NONE, PUNCH, KICK, THROW, DIVE }

## The node that carries the character over the floor (its basis.z is his front).
var body: Node3D
## 0 sober .. 1 smashed: slower, and the wind-up is bigger.
var drunk := 0.0
## What he carries: this follows his hand (side `held_side`). Set by the owner.
var held: Node3D
var held_side := 1

var move := NONE
var event := NONE               # a strike just landed (or a throw left): the owner clears it
var fist := Vector3.ZERO        # where the fist / foot / thrown thing is at that moment, world
var striking := false           # in the quick part of the blow (the owner may lunge)
## Charging head down, arms out in front (a tackle). 0 running in .. 1 thrown forward; the
## owner sets it while the move is DIVE, and ends the move (cancel()).
var dive_level := 0.0
var arm_len := 0.5              # shoulder to fist, m (known after the first tick)
## Drinking: 0 the glass held in front of him .. 1 at his lips, head back (owner drives it).
var sip := 0.0
## Reaching out with the held_side hand: 0 .. 1 the wrist at `reach_at`, world.
var reach := 0.0
var reach_at := Vector3.ZERO
## The held thing is kept upright in his hand (tipped as he drinks) instead of left as it is.
var upright := false
## With `upright`: where the thing is held, in his frame (across to his hand side, height,
## forwards; m), and where it sits from the wrist (towards his middle, up, forwards).
var belly := Vector3(0.1, 1.0, 0.44)
var held_off := Vector3.ZERO

## Sober .. smashed, seconds.
const WIND := Vector2(0.16, 0.3)
const STRIKE := Vector2(0.07, 0.12)
const BACK := Vector2(0.22, 0.4)
const TWIST_BACK := 0.35        # rad the back turns away in the wind-up
const TWIST_IN := 0.5           # and into the blow
const LEAN_IN := 0.16           # rad he leans into a punch
const KICK_BACK := 0.35         # rad the thigh goes back, then forward
const KICK_UP := 1.0
const FIST := 0.1               # m the fist is past the wrist
const DIVE_LEAN := Vector2(0.4, 1.15)    # rad he bends forward: charging .. diving
const CARRY_BLEND := 0.25       # s to bring the hand up when he picks something up
const SIP_HEAD := 0.3          # rad the head tips back as he drinks
const SIP_TILT := 2.0           # rad the glass tips over, pouring
const SIP_LEAN := -0.1          # rad he leans back under it
const MOUTH := Vector2(0.4, 0.04)       # his mouth from the head bone, upright: forwards, up (m)
const POUR_FROM := Vector2(0.14, 0.3)  # the glass held over his mouth: forwards, up (m)
const SIP_GRIP := 0.17           # m the glass sits up from the wrist (he holds it by the bottom)
const HANDOFF := 0.45           # s for the hand to come back from where it took the thing

var _set := false
var _spine := -1
var _arm: Array[int] = [-1, -1]
var _fore: Array[int] = [-1, -1]
var _hand: Array[int] = [-1, -1]
var _thigh: Array[int] = [-1, -1]
var _l1 := 0.1
var _l2 := 0.1
var _scale := 1.0
var _side := 0
var _t := 0.0
var _aim := Vector3.ZERO        # world: where the fist must get to
var _carry := 0.0
var _fired := false
var _dive := 0.0
var _head := -1
var _grip := Vector3.ZERO      # body frame: where the hand took the thing
var _handoff := 0.0
var _off := Vector3.ZERO
var _tilt := 0.0
## His mouth, world, as shown (after the whole pose): where what he pours lands.
var mouth := Vector3.ZERO


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	sk.skeleton_updated.connect(_place_held)
	_spine = _find(sk, "Spine1")
	_head = _find(sk, "Head")
	var i := 0
	for side: String in ["Left", "Right"]:
		_arm[i] = _find(sk, side + "Arm")
		_fore[i] = _find(sk, side + "ForeArm")
		_hand[i] = _find(sk, side + "Hand")
		_thigh[i] = _find(sk, side + "UpLeg")
		i += 1
	if _spine < 0 or _arm.has(-1) or _fore.has(-1) or _hand.has(-1) or _thigh.has(-1):
		_spine = -1
		return
	_l1 = sk.get_bone_global_rest(_arm[0]).origin.distance_to(sk.get_bone_global_rest(_fore[0]).origin)
	_l2 = sk.get_bone_global_rest(_fore[0]).origin.distance_to(sk.get_bone_global_rest(_hand[0]).origin)
	_scale = sk.global_basis.get_scale().y
	arm_len = (_l1 + _l2) * _scale + FIST


func busy() -> bool:
	return move != NONE


## A punch with arm `side` (0 left, 1 right) at a point in the world.
func punch(side: int, at: Vector3) -> void:
	_begin(PUNCH, side)
	_aim = at


## A low kick with leg `side`, straight ahead.
func kick(side: int) -> void:
	_begin(KICK, side)


## Throws what he holds (overarm, with the hand that holds it). The owner lets go of the
## thing when `event` comes.
func throw_it() -> void:
	_begin(THROW, held_side)


## Head down, arms forward, until the owner cancels it. See dive_level.
func dive() -> void:
	_begin(DIVE, 0)
	dive_level = 0.0


func cancel() -> void:
	move = NONE
	striking = false


func _begin(kind: int, side: int) -> void:
	move = kind
	_side = side
	_t = 0.0
	_fired = false
	striking = false


func _process_modification_with_delta(dt: float) -> void:
	if move == NONE and held == null and _carry <= 0.0 and _dive <= 0.0 and reach <= 0.0 and _set:
		return
	var sk := get_skeleton()
	if sk == null or body == null or dt <= 0.0:
		return
	if not _set:
		_setup(sk)
	if _spine < 0:
		return
	if move == DIVE or _dive > 0.0:
		_dive = move_toward(_dive, 1.0 if move == DIVE else 0.0, dt / 0.16)
		_dive_pose(sk)
		if move == DIVE:
			return
	var d := clampf(drunk, 0.0, 1.0)
	var wind := lerpf(WIND.x, WIND.y, d)
	var strike := lerpf(STRIKE.x, STRIKE.y, d)
	var back := lerpf(BACK.x, BACK.y, d)
	# Where he is in the move: w how much of it shows, cock 1 wound up .. 0 struck out.
	var w := 0.0
	var go := 0.0
	if move != NONE:
		_t += dt
		if _t < wind:
			w = smoothstep(0.0, 1.0, _t / wind)
			striking = false
		elif _t < wind + strike:
			w = 1.0
			go = (_t - wind) / strike
			go = 1.0 - (1.0 - go) * (1.0 - go)
			striking = true
		else:
			var e := (_t - wind - strike) / back
			w = 1.0 - smoothstep(0.0, 1.0, e)
			go = 1.0 - smoothstep(0.0, 0.6, e) * 0.5
			striking = false
			if e >= 1.0:
				move = NONE
	var xf := sk.global_transform
	var to_sk := sk.global_basis.inverse()
	var k := 1.0 if _side == 0 else -1.0
	var done := move != NONE and not _fired and _t >= wind + strike

	if move == KICK:
		var ang := lerpf(KICK_BACK, -KICK_UP, go) * w
		_turn(sk, _thigh[_side], Quaternion((to_sk * body.global_basis.x).normalized(), ang))
		if done:
			_fired = true
			event = KICK
			fist = body.global_position + body.global_basis.z * 0.6 + Vector3(0.0, 0.25, 0.0)
	elif move == PUNCH or move == THROW:
		# The back turns away, then into the blow.
		var twist := lerpf(TWIST_BACK, -TWIST_IN, go) * k * w * (1.0 + 0.4 * d)
		_turn(sk, _spine, Quaternion((to_sk * Vector3.UP).normalized(), twist))
		if move == PUNCH:
			_turn(sk, _spine, Quaternion((to_sk * body.global_basis.x).normalized(), LEAN_IN * go * w))
		var sh := xf * sk.get_bone_global_pose(_arm[_side]).origin
		var bx := body.global_basis.x
		var bz := body.global_basis.z
		var cocked: Vector3
		var out: Vector3
		if move == PUNCH:
			cocked = sh + bx * (k * 0.08) - bz * (0.1 + 0.08 * d) + Vector3(0.0, -0.12, 0.0)
			out = _aim
		else:
			cocked = sh + bx * (k * 0.1) - bz * 0.22 + Vector3(0.0, 0.3, 0.0)
			out = sh + bz * 0.38 + Vector3(0.0, 0.22, 0.0)
		var span := (_l1 + _l2) * _scale * 0.98
		var want := cocked.lerp(out, go)
		want = sh + (want - sh).limit_length(span)
		var now := xf * sk.get_bone_global_pose(_hand[_side]).origin
		_reach(sk, _side, xf.affine_inverse() * now.lerp(want, w), to_sk * (Vector3.DOWN * 0.8 + bx * (k * 0.6) - bz * 0.3))
		if done:
			_fired = true
			event = move
			var wrist := xf * sk.get_bone_global_pose(_hand[_side]).origin
			var elbow := xf * sk.get_bone_global_pose(_fore[_side]).origin
			fist = wrist + (wrist - elbow).normalized() * FIST

	# Reaching out for something: the hand goes to `reach_at`.
	if reach > 0.0:
		var rk := 1.0 if held_side == 0 else -1.0
		var now3 := xf * sk.get_bone_global_pose(_hand[held_side]).origin
		_reach(sk, held_side, xf.affine_inverse() * now3.lerp(reach_at, smoothstep(0.0, 1.0, reach)), to_sk * (Vector3.DOWN * 0.8 + body.global_basis.x * (rk * 0.6) - body.global_basis.z * 0.2))
		# Where the hand was when it got there: it comes back from there, not from the clip.
		_grip = body.global_transform.affine_inverse() * reach_at
		_handoff = 1.0 if reach >= 1.0 else 0.0
	# Carrying: the hand in front of him, and the thing in it; drinking, at his lips.
	elif held != null or _carry > 0.0:
		_carry = move_toward(_carry, 1.0 if held != null else 0.0, dt / CARRY_BLEND)
		var hk := 1.0 if held_side == 0 else -1.0
		var bx := body.global_basis.x
		var bz := body.global_basis.z
		var s := smoothstep(0.0, 1.0, clampf(sip, 0.0, 1.0))
		if s > 0.0 and _head >= 0:
			_turn(sk, _spine, Quaternion((to_sk * bx).normalized(), SIP_LEAN * s))
			_turn(sk, _head, Quaternion((to_sk * bx).normalized(), -SIP_HEAD * s))
		# The thing's own offset from the wrist (upright only): towards his middle, up, forwards.
		var off := (bx * (-hk * held_off.x) + Vector3(0.0, held_off.y + SIP_GRIP * s, 0.0) + bz * held_off.z) if upright else Vector3.ZERO
		if not (move != NONE and _side == held_side and move != KICK):
			var sh2 := xf * sk.get_bone_global_pose(_arm[held_side]).origin
			var hold := sh2 + bx * (hk * 0.02) + bz * 0.26 + Vector3(0.0, -0.3, 0.0)
			if upright:
				# Where the THING goes; the hand is beside it.
				hold = body.global_position + bx * (hk * belly.x) + Vector3(0.0, belly.y, 0.0) + bz * belly.z - off
				if s > 0.0 and _head >= 0:
					var over := _mouth(sk) + bz * POUR_FROM.x + Vector3(0.0, POUR_FROM.y, 0.0)
					hold = hold.lerp(over - off, s)
			if _handoff > 0.0:
				_handoff = move_toward(_handoff, 0.0, dt / HANDOFF)
				_carry = 1.0
				hold = hold.lerp(body.global_transform * _grip, smoothstep(0.0, 1.0, _handoff))
			var now2 := xf * sk.get_bone_global_pose(_hand[held_side]).origin
			_reach(sk, held_side, xf.affine_inverse() * now2.lerp(hold, smoothstep(0.0, 1.0, _carry)), to_sk * (Vector3.DOWN * 0.8 + bx * (hk * 0.6) - bz * 0.3))
		_off = off
		_tilt = SIP_TILT * s


## Bends arm i so its wrist is at `to` (skeleton space), the elbow towards `pole`.
func _reach(sk: Skeleton3D, i: int, to: Vector3, pole: Vector3) -> void:
	var a := sk.get_bone_global_pose(_arm[i]).origin
	var v := to - a
	var full := _l1 + _l2
	var dist := clampf(v.length(), full * 0.25, full * 0.998)
	var dir := v.normalized() if v.length_squared() > 1e-10 else Vector3.DOWN
	var cos_a := clampf((_l1 * _l1 + dist * dist - _l2 * _l2) / (2.0 * _l1 * dist), -1.0, 1.0)
	var side := pole - dir * pole.dot(dir)
	if side.length_squared() < 1e-6:
		side = Vector3.DOWN - dir * dir.dot(Vector3.DOWN)
	side = side.normalized()
	var elbow := a + (dir * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * _l1
	_point(sk, _arm[i], _fore[i], elbow - a)
	_point(sk, _fore[i], _hand[i], a + dir * dist - sk.get_bone_global_pose(_fore[i]).origin)


## Turns bone b, in skeleton space, by q (on top of the pose it has).
func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())


## Turns bone b the shortest way so that `tip` (its child) lies along `dir` (skeleton space).
func _point(sk: Skeleton3D, b: int, tip: int, dir: Vector3) -> void:
	var now := sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(b).origin
	if now.length_squared() < 1e-10 or dir.length_squared() < 1e-10:
		return
	_turn(sk, b, Quaternion(now.normalized(), dir.normalized()))


## The tackle: bent forward at the waist, both arms reaching out in front.
func _dive_pose(sk: Skeleton3D) -> void:
	var w := _dive * _dive * (3.0 - 2.0 * _dive)
	var xf := sk.global_transform
	var to_sk := sk.global_basis.inverse()
	var bx := body.global_basis.x
	var bz := body.global_basis.z
	var lean := lerpf(DIVE_LEAN.x, DIVE_LEAN.y, clampf(dive_level, 0.0, 1.0)) * w
	_turn(sk, _spine, Quaternion((to_sk * bx).normalized(), lean))
	var inv := xf.affine_inverse()
	for i in 2:
		var k := 1.0 if i == 0 else -1.0
		var sh := xf * sk.get_bone_global_pose(_arm[i]).origin
		var out := sh + bz * 0.45 - bx * (k * 0.08) + Vector3(0.0, -0.12 - 0.2 * dive_level, 0.0)
		var now := xf * sk.get_bone_global_pose(_hand[i]).origin
		_reach(sk, i, inv * now.lerp(out, w), to_sk * (Vector3.DOWN * 0.6 + bx * (k * 0.8)))


## The thing in his hand goes where the hand is once the whole pose is done (the floppy body
## after us still swings the arm), so it never lags behind it.
func _place_held() -> void:
	if held == null or body == null or _spine < 0:
		return
	var sk := get_skeleton()
	if _head >= 0:
		mouth = _mouth(sk)
	var xf := sk.global_transform
	var wr := xf * sk.get_bone_global_pose(_hand[held_side]).origin
	if upright:
		held.global_transform = held_place(sk)
	else:
		var el := xf * sk.get_bone_global_pose(_fore[held_side]).origin
		held.global_position = wr + (wr - el).normalized() * FIST


## Where the thing kept upright in his hand goes, world, with the pose as it is now.
func held_place(sk: Skeleton3D) -> Transform3D:
	var wr := sk.global_transform * sk.get_bone_global_pose(_hand[held_side]).origin
	return Transform3D(Basis(body.global_basis.x, -_tilt) * body.global_basis.orthonormalized(), wr + _off)


## The bone of his hand on side i (0 left, 1 right), -1 before the first move.
func hand_bone(i: int) -> int:
	return _hand[i] if _spine >= 0 else -1


## His mouth, world: in front of the head bone, turned with the head as it is now.
func _mouth(sk: Skeleton3D) -> Vector3:
	var g := sk.global_basis
	var now := (g * sk.get_bone_global_pose(_head).basis).get_rotation_quaternion()
	var rest := (g * sk.get_bone_global_rest(_head).basis).get_rotation_quaternion()
	var off := body.global_basis.z * MOUTH.x + Vector3(0.0, MOUTH.y, 0.0)
	return sk.global_transform * sk.get_bone_global_pose(_head).origin + (now * rest.inverse()) * off
