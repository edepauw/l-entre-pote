class_name PoteLife
extends SkeletonModifier3D

## Runs after the AnimationPlayer on a pote's skeleton and makes him feel alive:
## arms hang down and swing with the walk (the Kenney clips keep them stuck out at 45°),
## the chest breathes, the head turns to look at someone, the eyes blink and the mouth
## moves while a speech bubble is up.

var speed := 0.0          # m/s, from Avatar.locomote
var relaxed := Vector2(1, 1)          # right, left arm: 1 = hanging (ours), 0 = left to the clip
var relaxed_target := Vector2(1, 1)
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
	var walk := clampf(speed / 2.5, 0.0, 1.6)
	_phase += delta * (2.0 + speed * 2.6)
	# Arms: lower them along the body, swing them opposite to each other.
	for side in [1.0, -1.0]:
		var b := _bone("arm-right" if side > 0 else "arm-left")
		if b < 0:
			continue
		var q: Quaternion = sk.get_bone_pose_rotation(b)
		var down := Quaternion(Vector3(0, 0, 1), side * deg_to_rad(78.0))
		var swing := sin(_phase + (0.0 if side > 0 else PI)) * deg_to_rad(32.0) * walk
		swing += sin(_t * 1.7 + side) * deg_to_rad(2.5)   # idle sway
		var relaxed_q := Quaternion(Vector3(1, 0, 0), swing) * down
		sk.set_bone_pose_rotation(b, q.slerp(relaxed_q, relaxed.x if side > 0 else relaxed.y))
	# Torso: breathing and a little twist with the steps.
	var tb := _bone("torso")
	if tb >= 0:
		var breath := sin(_t * 2.2) * 0.018
		sk.set_bone_pose_scale(tb, Vector3(1.0 + breath * 0.5, 1.0 + breath, 1.0 + breath * 0.5))
		var twist := Quaternion(Vector3(0, 1, 0), sin(_phase) * deg_to_rad(7.0) * walk)
		sk.set_bone_pose_rotation(tb, twist * sk.get_bone_pose_rotation(tb))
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
		sk.set_bone_pose_rotation(hb, _head_q * sk.get_bone_pose_rotation(hb))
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
		mouth.visible = not alt
		mouth_alt.visible = alt
