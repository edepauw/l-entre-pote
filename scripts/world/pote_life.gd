class_name PoteLife
extends SkeletonModifier3D

## Runs after the AnimationPlayer on a pote's skeleton and makes him feel alive:
## arms hang down and swing with the walk (the Kenney clips keep them stuck out at 45°),
## the chest breathes, the head turns to look at someone, the eyes blink and the mouth
## moves while a speech bubble is up.

var speed := 0.0          # m/s, from Avatar.locomote
var relaxed := Vector2(1, 1)          # right, left arm: 1 = hanging (ours), 0 = left to the clip
var relaxed_target := Vector2(1, 1)
## Right arm along the body, a little forward, mitten upright behind a glass (the clip
## holds the mitten flat and stuck out).
var holding_glass := false
var _hold := 0.0
const HOLD_DOWN := 70.0    # degrees below the T-pose: hanging, not stuck out
const HOLD_FWD := 25.0     # degrees towards the front
const HOLD_ROLL := 90.0    # turns the mitten around the arm
## A sip, 0..1 (set by the client): the arm brings the glass up, the head tips back and
## the mouth opens.
var sip := 0.0
## Where the mitten holds the raised glass (world), ZERO when not sipping.
var sip_aim := Vector3.ZERO
## Shoulder to the hand socket along the arm bone (set by the client holding the glass).
var arm_reach := 0.15
const SIP_HEAD := 24.0
## 0 sober .. 1 smashed: arms dangle and flop, the body sways, the head lolls.
var drunk := 0.0
var look_at := Vector3.ZERO   # world point, ZERO = look ahead
var talking := false

var eyes: Array = []      # meshes hidden for a blink
var mouth: MeshInstance3D
var mouth_alt: MeshInstance3D

var _t := 0.0
var _phase := 0.0
var _blink := 0.0
var _next_blink := 2.0
var _talk := 0.0
var _head_q := Quaternion.IDENTITY
var _bones := {}


func _ready() -> void:
	_t = randf() * 10.0
	_next_blink = randf_range(1.0, 4.0)


func _bone(name: String) -> int:
	if not _bones.has(name):
		_bones[name] = get_skeleton().find_bone(name)
	return _bones[name]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_t += delta
	relaxed = relaxed.move_toward(relaxed_target, delta * 4.0)
	_hold = move_toward(_hold, 1.0 if holding_glass else 0.0, delta * 5.0)
	var walk := clampf(speed / 2.5, 0.0, 1.6)
	_phase += delta * (2.0 + speed * 2.6)
	# Arms: lower them along the body, swing them opposite to each other.
	for side in [1.0, -1.0]:
		var b := _bone("arm-right" if side > 0 else "arm-left")
		if b < 0:
			continue
		var q: Quaternion = sk.get_bone_pose_rotation(b)
		# Drunk: arms hang right down and flop about, out of step with the legs.
		var flop := sin(_t * 2.3 + side * 1.3) * deg_to_rad(9.0) * drunk
		var down := Quaternion(Vector3(0, 0, 1), side * (deg_to_rad(78.0 + 8.0 * drunk) + flop))
		var swing := sin(_phase + (0.0 if side > 0 else PI)) * deg_to_rad(32.0) * walk * (1.0 + drunk * 0.9)
		swing += sin(_t * 1.7 + side) * deg_to_rad(2.5 + 16.0 * drunk)   # idle sway
		var relaxed_q := Quaternion(Vector3(1, 0, 0), swing) * down
		q = q.slerp(relaxed_q, relaxed.x if side > 0 else relaxed.y)
		var stretch := 1.0
		if side > 0 and _hold > 0.0:
			var hold_q := Quaternion(Vector3(0, 1, 0), deg_to_rad(HOLD_FWD)) * Quaternion(Vector3(0, 0, 1), deg_to_rad(HOLD_DOWN)) * Quaternion(Vector3(1, 0, 0), deg_to_rad(HOLD_ROLL))
			q = q.slerp(hold_q, _hold)
			if sip > 0.0 and sip_aim != Vector3.ZERO:
				# Point the arm (along -X in T-pose) at the glass, mitten turned on its side.
				var parent := sk.get_bone_parent(b)
				var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
				var shoulder := pg * sk.get_bone_rest(b).origin
				var aim := sk.global_transform.affine_inverse() * sip_aim
				var dir := pg.basis.inverse() * (aim - shoulder)
				var sip_q := Quaternion(Vector3(-1, 0, 0), dir.normalized()) * Quaternion(Vector3(1, 0, 0), deg_to_rad(HOLD_ROLL))
				q = q.slerp(sip_q, sip)
				# The kit arm is too short to reach the mouth: stretch it, cartoon style,
				# so the mitten (and the glass in it) gets there.
				stretch = lerpf(1.0, clampf(dir.length() / arm_reach, 0.7, 2.4), sip)
		if side > 0:
			sk.set_bone_pose_scale(b, Vector3(stretch, 1.0, 1.0))
		sk.set_bone_pose_rotation(b, q)
	# Torso: breathing and a little twist with the steps.
	var tb := _bone("torso")
	if tb >= 0:
		var breath := sin(_t * 2.2) * 0.018
		sk.set_bone_pose_scale(tb, Vector3(1.0 + breath * 0.5, 1.0 + breath, 1.0 + breath * 0.5))
		var twist := Quaternion(Vector3(0, 1, 0), sin(_phase) * deg_to_rad(7.0) * walk)
		# Drunk: the whole body rocks side to side and slumps forward a little.
		var rock := Quaternion(Vector3(0, 0, 1), (sin(_t * 1.6) * 11.0 + sin(_t * 3.7) * 3.0) * deg_to_rad(1.0) * drunk)
		var slump := Quaternion(Vector3(1, 0, 0), deg_to_rad(9.0 + sin(_t * 0.9) * 4.0) * drunk)
		sk.set_bone_pose_rotation(tb, rock * slump * twist * sk.get_bone_pose_rotation(tb))
	# Head: turn towards what we look at (limited), small bob otherwise.
	var hb := _bone("head")
	if hb >= 0:
		var want := Quaternion(Vector3(1, 0, 0), sin(_t * 1.3) * deg_to_rad(3.0))
		if look_at != Vector3.ZERO:
			var head_world := sk.global_transform * sk.get_bone_global_pose(hb)
			var to := sk.global_transform.basis.inverse() * (look_at - head_world.origin)
			var yaw := clampf(atan2(to.x, to.z), deg_to_rad(-60.0), deg_to_rad(60.0))
			var pitch := clampf(-atan2(to.y, Vector2(to.x, to.z).length()), deg_to_rad(-25.0), deg_to_rad(25.0))
			want = Quaternion(Vector3(0, 1, 0), yaw) * Quaternion(Vector3(1, 0, 0), pitch)
		_head_q = _head_q.slerp(want, minf(1.0, delta * 6.0))
		var tip := Quaternion(Vector3(1, 0, 0), -deg_to_rad(SIP_HEAD) * sip)
		# Drunk: the head lolls, rolling one way then the other.
		tip = tip * Quaternion(Vector3(0, 0, 1), sin(_t * 1.1 + 0.7) * deg_to_rad(14.0) * drunk) * Quaternion(Vector3(1, 0, 0), deg_to_rad(6.0) * drunk * (1.0 - sip))
		sk.set_bone_pose_rotation(hb, tip * _head_q * sk.get_bone_pose_rotation(hb))
	# Blink.
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.12
		_next_blink = randf_range(1.8, 5.0) if randf() > 0.15 else 0.25
	_blink -= delta
	var open := _blink <= 0.0
	for e: MeshInstance3D in eyes:
		e.visible = open
	# Mouth flaps while talking.
	if mouth and mouth_alt:
		var alt := false
		if talking:
			_talk -= delta
			if _talk <= 0.0:
				_talk = randf_range(0.08, 0.18)
				mouth_alt.set_meta("on", not mouth_alt.get_meta("on", false))
			alt = mouth_alt.get_meta("on", false)
		if sip > 0.5:
			# Open wide: whichever of the two mouths is the round "oh".
			alt = "__oh__" in String(mouth_alt.name)
		mouth.visible = not alt
		mouth_alt.visible = alt
