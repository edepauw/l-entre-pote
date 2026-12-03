class_name GrooveWalk
extends SkeletonModifier3D

## How this guy carries himself when he walks: arms folded (elbows at his sides, forearms
## out in front, loose fists before the belly) and a little groove in the step.
##
## It only changes the pose the muscles aim for, so it must sit BEFORE FloppyBody among the
## skeleton's children: the clip plays, this folds the arms and adds the groove, and the
## floppy body then lets all of it sag and swing as drunk as he is.
##
## Everything is in step with the walk clip (read from the AnimationPlayer), never with a
## clock of its own: the bounce lands on the footfalls at any walking speed. Standing still
## the arms come back down and the clip's idle is left alone.
##
## The arms are aimed, not keyed: each segment is turned by the shortest way from where the
## clip has it to where it should point, in the chest's frame. No bone axis convention is
## assumed, and the clip's own twist is kept, so the wrists do not wind up.

## The clip this goes with, and the player it runs in (set by the owner).
const WALK_CLIP := "walk"
var player: AnimationPlayer
## 0 sober .. 1 smashed: the forearms droop and the groove gets sloppier.
@export_range(0.0, 1.0) var drunk := 0.0

## How folded the arms are standing still (0 = the idle clip's hanging arms .. 1 = as walking).
const IDLE_FOLD := 0.0
## Seconds to fold the arms when setting off, and to let them down when stopping.
const FOLD_TIME := 0.35
const UNFOLD_TIME := 0.6
## Upper arm: how far the elbow sticks out from straight down (rad), sideways and backwards.
const ELBOW_OUT := 0.16
const ELBOW_BACK := 0.12
## Forearm: above the horizontal (rad), and turned in towards the belly (rad).
const FORE_UP := -0.06
const FORE_IN := 0.12
## Smashed, the forearms droop by this much (rad) and the elbows drift out.
const DRUNK_DROOP := 0.4
const DRUNK_OUT := 0.1
## The fingers close on the palm (rad per finger bone).
const FIST_CURL := 0.9

## The groove, per stride (left step + right step). Angles in rad, moves in skeleton units
## (the model is about 0.86 tall before its scale).
const BOUNCE := 0.006          # hips up and down, twice a stride
const SWAY := 0.008            # hips over the standing foot
const ROLL := 0.07             # the back leans over the standing foot, shoulder dipping
const HEAD_LEVEL := 0.6        # share of that lean the neck takes back
const NOD := 0.07              # the head nods on each footfall
const ELBOW_SWING := 0.14      # upper arms, against the legs
const PUMP := 0.2              # forearms, up as the arm comes forward
const PUMP_BEAT := 0.09        # both forearms together, on each footfall
## The upper body is a touch late on the feet: that lag is what makes it a groove.
const BEAT_LAG := 0.5
## Smashed, the groove is this much bigger.
const DRUNK_GROOVE := 0.4

var _fold := 0.0               # 0 arms as the clip has them .. 1 folded
var _phase := 0.0              # where in the stride (rad); kept while stopping
var _ready_ids := false
var _hips := -1
var _spine := -1
var _chest := -1
var _neck := -1
var _arm: Array[int] = []
var _fore: Array[int] = []
var _hand: Array[int] = []
var _fingers: Array = []       # per side, the finger bones from the knuckle out
var _chest_rest_inv := Basis.IDENTITY


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_hips = _find(sk, "Hips")
	_spine = _find(sk, "Spine")
	_chest = _find(sk, "Spine2")
	_neck = _find(sk, "Neck")
	for side: String in ["Left", "Right"]:
		_arm.append(_find(sk, side + "Arm"))
		_fore.append(_find(sk, side + "ForeArm"))
		var hand := _find(sk, side + "Hand")
		_hand.append(hand)
		var chain: Array[int] = []
		for i in sk.get_bone_count():
			var b := sk.get_bone_parent(i)
			while b >= 0 and b != hand:
				b = sk.get_bone_parent(b)
			# The last bone of a finger is only its tip: nothing hangs on it.
			if b == hand and hand >= 0 and not sk.get_bone_children(i).is_empty():
				chain.append(i)
		_fingers.append(chain)
	if _chest >= 0:
		_chest_rest_inv = sk.get_bone_global_rest(_chest).basis.orthonormalized().inverse()
	_ready_ids = true


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or dt <= 0.0:
		return
	if not _ready_ids:
		_setup(sk)
	if _hips < 0 or _chest < 0:
		return

	var walking := player != null and player.current_animation == WALK_CLIP
	if walking:
		_phase = TAU * player.current_animation_position / maxf(0.01, player.current_animation_length)
		_fold = minf(1.0, _fold + dt / FOLD_TIME)
	else:
		_fold = maxf(IDLE_FOLD, _fold - dt / UNFOLD_TIME)
	var fold := smoothstep(0.0, 1.0, _fold)
	# The groove belongs to the steps: it fades with the arms coming down.
	var walk_w := smoothstep(0.0, 1.0, inverse_lerp(IDLE_FOLD, 1.0, _fold)) if IDLE_FOLD < 1.0 else 0.0
	if not walking:
		walk_w = minf(walk_w, fold)
	var d := clampf(drunk, 0.0, 1.0)
	var groove := walk_w * (1.0 + DRUNK_GROOVE * d)

	# The clip: sin(phase) > 0 while the left leg swings forward; the left foot carries
	# him around phase = PI, the right one around 0. Feet land at PI/2 and 3 PI/2.
	var s := sin(_phase)
	var c := cos(_phase)
	var beat := cos(2.0 * _phase - BEAT_LAG)       # +1 just after the legs pass, -1 after a footfall
	var s_late := sin(_phase - BEAT_LAG)
	var c_late := cos(_phase - BEAT_LAG)

	# Hips: down on each footfall, and over the foot that stands.
	if groove > 0.0:
		var hp := sk.get_bone_pose_position(_hips)
		sk.set_bone_pose_position(_hips, hp + Vector3(-SWAY * c, BOUNCE * cos(2.0 * _phase), 0.0) * groove)
		# The back leans over that foot (its shoulder dips), the neck keeps the head up.
		var roll := ROLL * c_late * groove
		_turn(sk, _spine, Quaternion(Vector3.BACK, roll))
		if _neck >= 0:
			_turn(sk, _neck, Quaternion(Vector3.BACK, -roll * HEAD_LEVEL) * Quaternion(Vector3.RIGHT, -NOD * beat * groove))

	if fold <= 0.0:
		return
	# The arms, in the chest's frame (x his left, y up, z forwards) so they go with the back.
	var chest := sk.get_bone_global_pose(_chest).basis.orthonormalized() * _chest_rest_inv
	for i in 2:
		if _arm[i] < 0 or _fore[i] < 0 or _hand[i] < 0:
			continue
		var k := 1.0 if i == 0 else -1.0            # +1 left, -1 right
		# Upper arm: down along the body, the elbow a little out and back. It swings
		# against the legs: the left elbow goes back while the left leg comes forward.
		var out := ELBOW_OUT + DRUNK_OUT * d
		var fwd := -ELBOW_BACK - ELBOW_SWING * k * s_late * groove
		var up_dir := chest * Vector3(k * sin(out), -cos(out) * cos(fwd), cos(out) * sin(fwd))
		_aim(sk, _arm[i], _fore[i], up_dir, fold)
		# Forearm: out in front, pumping up as the arm comes forward and on each footfall.
		var lift := FORE_UP - DRUNK_DROOP * d + (-PUMP * k * s_late - PUMP_BEAT * beat) * groove
		var fore_dir := chest * Vector3(-k * sin(FORE_IN) * cos(lift), sin(lift), cos(FORE_IN) * cos(lift))
		_aim(sk, _fore[i], _hand[i], fore_dir, fold)
		_fist(sk, i, k, fold)


## Turns bone b, in skeleton space, by q (on top of the pose it has).
func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	if b < 0:
		return
	var p := sk.get_bone_parent(b)
	var parent_q := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	var glob := sk.get_bone_global_pose(b).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (parent_q.inverse() * q * glob).normalized())


## Turns bone b the shortest way so that `tip` (a bone further down) lies along `dir`
## (skeleton space), by the share `weight` of the way.
func _aim(sk: Skeleton3D, b: int, tip: int, dir: Vector3, weight: float) -> void:
	var now := sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(b).origin
	if now.length_squared() < 1e-10 or dir.length_squared() < 1e-10:
		return
	var q := Quaternion(now.normalized(), dir.normalized())
	_turn(sk, b, Quaternion.IDENTITY.slerp(q, weight))


## Closes the hand: the fingers curl towards the palm, which faces the other hand once the
## forearm is up (the thumb on top). About the hand's own "up" then, whichever way the
## clip left it: the axis is found from the forearm and the way across the body.
func _fist(sk: Skeleton3D, i: int, k: float, weight: float) -> void:
	var chain: Array = _fingers[i]
	if chain.is_empty():
		return
	var along := (sk.get_bone_global_pose(_hand[i]).origin - sk.get_bone_global_pose(_fore[i]).origin).normalized()
	var inward := Vector3(-k, 0.0, 0.0)
	var axis := along.cross(inward)
	if axis.length_squared() < 1e-6:
		return
	var q := Quaternion(axis.normalized(), FIST_CURL * weight)
	for b: int in chain:
		_turn(sk, b, q)
