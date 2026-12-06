class_name HandGrip
extends SkeletonModifier3D

## The hand that holds his glass (or his can) closes on it: the palm turns to lie flat
## against it (the thumb towards its top), the fingers curl round it one way and the thumb
## folds over the other way, each until it rests against the thing and no further, whatever
## the arm is doing (carrying it, lifting it to his lips). A glass is thinner than a can:
## the hand closes more on it. It opens again when he lets go.
##
## His hands are mittens: one chain of bones for all the fingers (*HandIndex1..4) and one
## bone for the thumb (*HandThumb1, from the ball of the thumb to its tip, its Z along the
## fingers: tools/blender/base_pouce.py). The thing is a cylinder standing on its Y, where
## FightMoves puts it (`moves`, upright).
##
## Sits last, after FloppyBody: the hand is where it will be shown. Costs a few tests per
## tick when his hands are empty.

var moves: FightMoves
## The thing in his hand: its radius at the bottom and at the top, and its height (m)...
var shape := Vector3(0.075, 0.075, 0.25)
## ...and where its middle is, in its own frame.
var centre := Vector3.ZERO

# Lengths in the skeleton's units (the model's own, before it is scaled up).
const PALM := 0.04              # from the hand's bone to the skin of the palm
const ALONG := 0.012            # the thing sits this far up the hand from the wrist
const TURN := 0.25              # s for the palm to turn to the thing, and back
const THUMB := 0.04             # the thumb, root to tip
const THUMB_THICK := Vector2(0.016, 0.011)     # half its thickness: half way, at the tip
const THUMB_SHUT := 1.5         # rad: as far as it folds
const TIP := 0.02               # the fingers go on this far past their last bone
const FINGER_THICK: Array[float] = [0.036, 0.034, 0.03, 0.022, 0.014]   # half the mitten's thickness at each joint, then at its tip
const CURL: Array[float] = [0.9, 1.1, 1.0, 0.7]     # rad each joint bends, the fist shut
const SKIN := 0.004             # how far they sink into the thing: resting on it, no gap
const LOOSE := 0.3              # the fingers closed this much (0 .. 1) on a thing out of their reach
const STEP := 0.07
const QUICK := 10.0             # 1/s: how fast they get there

var _set := false
var _thumb: Array[int] = [-1, -1]
var _fingers: Array = [[], []]             # per side: the bones of the chain, root first
var _bend: Array = [[], []]                # per side, per joint: the axis it curls about, in its parent's frame
var _palm: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]   # per side, in the hand's frame: palm, thumb, fingers
var _hold: Array[float] = [0.0, 0.0]       # 0 .. 1: the palm turned to the thing
var _held: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]   # the hand turned to it, from the forearm
var _fold: Array[float] = [0.0, 0.0]       # the thumb, rad
var _curl: Array[float] = [0.0, 0.0]       # the fingers, 0 .. 1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	var i := 0
	for side: String in ["Left", "Right"]:
		var hand := -1
		var chain: Array[int] = [-1, -1, -1, -1]
		for b in sk.get_bone_count():
			var n := sk.get_bone_name(b)
			if n.ends_with(side + "HandThumb1"):
				_thumb[i] = b
			elif n.ends_with(side + "Hand"):
				hand = b
			for k in 4:
				if n.ends_with("%sHandIndex%d" % [side, k + 1]):
					chain[k] = b
		if hand < 0 or chain.has(-1):
			_thumb[i] = -1
		if _thumb[i] >= 0:
			# The fingers curl about the hand's width, towards the palm: the way the thumb
			# folds too (about its Z).
			var rest := sk.get_bone_rest(_thumb[i])
			var along := sk.get_bone_rest(chain[0]).origin.normalized()
			var palm := rest.basis.z.normalized().cross(rest.basis.y.normalized())
			var width := along.cross(palm).normalized()
			var frame := Basis.IDENTITY             # the joint's parent, in the hand's frame, at rest
			var axes: Array[Vector3] = []
			for b in chain:
				axes.append((frame.inverse() * width).normalized())
				frame = frame * sk.get_bone_rest(b).basis.orthonormalized()
			_fingers[i] = chain
			_bend[i] = axes
			_palm[i] = Basis(palm, rest.basis.y.normalized(), along)
		i += 1


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or moves == null or dt <= 0.0:
		return
	if not _set:
		_setup(sk)
	var holding := moves.upright and moves.held != null and is_instance_valid(moves.held)
	var gain := 1.0 - exp(-QUICK * dt)
	for i in 2:
		if _thumb[i] < 0:
			continue
		var hand := moves.hand_bone(i)
		var fold := 0.0
		var curl := 0.0
		var mine := holding and i == moves.held_side and hand >= 0
		if not mine and _hold[i] == 0.0 and _fold[i] == 0.0 and _curl[i] == 0.0:
			continue
		_hold[i] = move_toward(_hold[i], 1.0 if mine else 0.0, dt / TURN)
		if hand >= 0:
			if mine:
				_held[i] = _flat(sk, i, hand)
			if _hold[i] > 0.0:
				sk.set_bone_pose_rotation(hand, sk.get_bone_pose_rotation(hand).slerp(_held[i], smoothstep(0.0, 1.0, _hold[i])))
		if mine:
			# The thing, seen from the hand's bone.
			var place := (sk.global_transform * sk.get_bone_global_pose(hand)).affine_inverse() * moves.held_place(sk)
			curl = _closed(func(c: float) -> float: return _finger_gap(sk, i, place, c), 1.0, LOOSE)
			fold = _closed(func(a: float) -> float: return _thumb_gap(sk, i, place, a), THUMB_SHUT, THUMB_SHUT)
		_fold[i] = lerpf(_fold[i], fold, gain)
		_curl[i] = lerpf(_curl[i], curl, gain)
		if fold == 0.0 and curl == 0.0 and absf(_fold[i]) < 0.003 and _curl[i] < 0.003:
			_fold[i] = 0.0
			_curl[i] = 0.0
		var rest := sk.get_bone_rest(_thumb[i])
		sk.set_bone_pose_rotation(_thumb[i], Quaternion(rest.basis.z.normalized(), _fold[i]) * rest.basis.get_rotation_quaternion())
		for k in 4:
			var b: int = _fingers[i][k]
			sk.set_bone_pose_rotation(b, Quaternion(_bend[i][k], _curl[i] * CURL[k]) * sk.get_bone_rest(b).basis.get_rotation_quaternion())


## How far from his wrist the middle of the thing is held (m), on a model scaled up by `scale`.
func reach(scale: float) -> float:
	return Vector2((shape.x + shape.y) * 0.5 + PALM * scale, ALONG * scale).length()


## The hand's bone turned (from its parent) so the palm lies flat against the thing: the
## thumb's way along its height, the thing a little way up the hand.
func _flat(sk: Skeleton3D, i: int, hand: int) -> Quaternion:
	var place := moves.held_place(sk)
	var up := place.basis.y.normalized()
	var to := place * centre - sk.global_transform * sk.get_bone_global_pose(hand).origin
	to -= up * to.dot(up)
	var far := to.length()
	if far < 0.001:
		return sk.get_bone_pose_rotation(hand)
	to /= far
	# Which way the fingers point, the palm and the thumb given (the left hand's mirror).
	var way := signf(_palm[i].z.dot(_palm[i].x.cross(_palm[i].y)))
	var a := asin(clampf(way * ALONG * sk.global_basis.get_scale().y / far, -0.9, 0.9))
	var palm := to * cos(a) + up.cross(to) * sin(a)
	var want := Basis(palm, up, palm.cross(up) * way) * _palm[i].transposed()
	var p := sk.get_bone_parent(hand)
	var from := sk.global_basis.orthonormalized() * (sk.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY)
	return (from.inverse() * want).get_rotation_quaternion()


## How far something closes (0 .. `most`) before it meets the thing: `gap` says the room
## left at each stage (under 0: in the thing). `loose` when it never meets it.
func _closed(gap: Callable, most: float, loose: float) -> float:
	if gap.call(0.0) < 0.0:
		return 0.0
	var free := 0.0
	var step := STEP * most
	while free < most:
		if gap.call(free + step) < 0.0:
			var stuck := free + step
			for k in 3:
				var mid := (free + stuck) * 0.5
				if gap.call(mid) < 0.0:
					stuck = mid
				else:
					free = mid
			return free
		free += step
	return loose


## Room left between the thing and a ball of radius r at p (hand's frame and units).
func _room(place: Transform3D, p: Vector3, r: float) -> float:
	var unit := place.basis.y.length()
	var up := place.basis.y / unit
	var d := p - place * centre
	var h := d.dot(up)
	var thing := lerpf(shape.x, shape.y, clampf(h / (shape.z * unit) + 0.5, 0.0, 1.0)) * unit
	return maxf((d - up * h).length() - thing, absf(h) - shape.z * 0.5 * unit) - r + SKIN


func _thumb_gap(sk: Skeleton3D, i: int, place: Transform3D, a: float) -> float:
	var rest := sk.get_bone_rest(_thumb[i])
	var out := Quaternion(rest.basis.z.normalized(), a) * rest.basis.y.normalized()
	return minf(_room(place, rest.origin + out * THUMB * 0.5, THUMB_THICK.x), _room(place, rest.origin + out * (THUMB - THUMB_THICK.y), THUMB_THICK.y))


## The fingers curled by c (0 .. 1): balls along the chain, from the second joint to the tip.
func _finger_gap(sk: Skeleton3D, i: int, place: Transform3D, c: float) -> float:
	var at := Transform3D.IDENTITY
	var gap := INF
	for k in 4:
		var rest := sk.get_bone_rest(_fingers[i][k])
		at = at * Transform3D(Basis(Quaternion(_bend[i][k], c * CURL[k]) * rest.basis.get_rotation_quaternion()), rest.origin)
		if k > 0:
			gap = minf(gap, _room(place, at.origin, FINGER_THICK[k]))
	return minf(gap, _room(place, at * Vector3(0.0, TIP, 0.0), FINGER_THICK[4]))
