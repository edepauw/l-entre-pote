class_name PoteEyes
extends SkeletonModifier3D

## A pote's eyes and brows, modelled in Blender (tools/blender/base_yeux.py): eyeballs and
## eyebrows on their own bones under the head, eyelids in the face's own skin, shut by shape
## keys on the body's mesh (mi_g / ferme_g, mi_d / ferme_d). This drives them:
## - the eyeballs look at `look` (a point, world), or wander about; drunk they lag and
##   drift apart a little;
## - the upper lids blink now and then, slower drunk, and sag the drunker he is (half shut,
##   smashed); a laugh squints them; `shut` closes them;
## - the brows go up as he talks (with the words) and when he laughs, and sag, inner ends
##   up, drunk.
## Each bone is set from its rest every tick (after the clips), so nothing builds up.
## Bones: y is the front, z up, x towards his right (the Blender rig: see base_yeux.py).
## A lid between open and half shut is the "mi" shape alone; on to shut, "mi" gives way to
## "ferme" (each shape turns the lid's skin round the eye, a straight mix of the two would
## cut through the eyeball).

const LOOK_MAX := 0.55          # rad an eye turns, at most
const BLINK := Vector2(2.0, 6.0)
const BLINK_TIME := 0.14
const BROW_UP := 0.008          # model units, raised
const LAUGH_TIME := 1.4

## What he looks at, world; ZERO: nothing in particular.
var look := Vector3.ZERO
var drunk := 0.0
var shut := false
var talking := false

var _set := false
var _eye := [-1, -1]
var _skin: MeshInstance3D
var _mi := [-1, -1]
var _ferme := [-1, -1]
var _brow := [-1, -1]
var _blink := 2.0
var _blink_t := -1.0
var _wander := Vector2.ZERO
var _wander_t := 0.0
var _aim := [Vector2.ZERO, Vector2.ZERO]
var _laugh := 0.0
var _word := 0.0
var _word_t := 0.0
var _brow_up := 0.0


func laugh() -> void:
	_laugh = LAUGH_TIME


func _find(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _setup(sk: Skeleton3D) -> void:
	_set = true
	var i := 0
	for side: String in ["Left", "Right"]:
		_eye[i] = _find(sk, side + "Eye")
		_brow[i] = _find(sk, side + "Brow")
		i += 1
	for c in sk.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and (c as MeshInstance3D).mesh.get_blend_shape_count() > 0:
			var m := c as MeshInstance3D
			var k := 0
			for sfx in ["g", "d"]:
				_mi[k] = m.find_blend_shape_by_name("mi_" + sfx)
				_ferme[k] = m.find_blend_shape_by_name("ferme_" + sfx)
				k += 1
			if _ferme[0] >= 0:
				_skin = c
				break
	_blink = randf_range(BLINK.x, BLINK.y)


## Lid i shut by `v` (0 open .. 1 shut).
func _lids(i: int, v: float) -> void:
	if _skin == null or _ferme[i] < 0:
		return
	_skin.set_blend_shape_value(_mi[i], v * 2.0 if v < 0.5 else 2.0 - v * 2.0)
	_skin.set_blend_shape_value(_ferme[i], maxf(0.0, v * 2.0 - 1.0))


## Shuts the lids at once (he is going down out cold: the rag doll keeps the pose as it is).
func shut_now() -> void:
	for i in 2:
		_lids(i, 1.0)


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _set:
		_setup(sk)
	if _eye[0] < 0:
		return
	var d := clampf(drunk, 0.0, 1.0)
	_laugh = maxf(0.0, _laugh - dt)
	# --- the lids: open, sagging drunk, a blink, a laugh's squint, shut.
	var open := 1.0 - 0.4 * d * d
	_blink -= dt
	if _blink <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
	if _blink_t >= 0.0:
		var len := BLINK_TIME * (1.0 + 1.5 * d)
		_blink_t += dt
		open *= absf(_blink_t / len * 2.0 - 1.0)
		if _blink_t >= len:
			_blink_t = -1.0
			_blink = randf_range(BLINK.x, BLINK.y) * (1.0 - 0.4 * d)
	if _laugh > 0.0:
		open = minf(open, 0.35)
	if shut:
		open = 0.0
	# --- the eyes: at what he looks at, or about.
	var want := Vector2.ZERO
	var at := Vector3.ZERO
	if look != Vector3.ZERO:
		at = sk.global_transform.affine_inverse() * look
	else:
		_wander_t -= dt
		if _wander_t <= 0.0:
			_wander_t = randf_range(0.6, 2.5)
			_wander = Vector2(randf_range(-0.35, 0.35), randf_range(-0.12, 0.15))
		want = _wander
	var follow := minf(1.0, dt * lerpf(18.0, 5.0, d))
	for i in 2:
		var side := 1.0 if i == 0 else -1.0     # Left is +x on the model
		var e: int = _eye[i]
		var rest := sk.get_bone_rest(e)
		var frame := sk.get_bone_global_pose(sk.get_bone_parent(e)) * rest
		var aim := want
		if at != Vector3.ZERO:
			var l := frame.basis.inverse() * (at - frame.origin)
			# In the bone: y ahead, z up, x to his right.
			if l.y > 0.01:
				aim = Vector2(atan2(-l.x, l.y), atan2(l.z, l.y))
		# Drunk, each eye goes its own way a little (outwards).
		aim.x += side * 0.12 * d
		aim = aim.limit_length(LOOK_MAX)
		_aim[i] = (_aim[i] as Vector2).lerp(aim, follow)
		var a: Vector2 = _aim[i]
		var q := Quaternion(Vector3.BACK, a.x) * Quaternion(Vector3.RIGHT, a.y)
		sk.set_bone_pose_rotation(e, rest.basis.get_rotation_quaternion() * q)
		# The lid follows the eye down a little, and shuts as `open` goes to 0.
		_lids(i, clampf(1.0 - open - minf(a.y, 0.0) * 0.4 * open, 0.0, 1.0))
	# --- the brows: up with his words and his laughs; drunk, down with the inner ends up.
	if talking:
		_word_t -= dt
		if _word_t <= 0.0:
			_word_t = randf_range(0.25, 0.8)
			_word = randf_range(0.0, 1.0) if randf() < 0.6 else 0.0
	else:
		_word = 0.0
	var up := BROW_UP * (0.6 * _word + (1.0 if _laugh > 0.0 else 0.0)) - BROW_UP * 0.4 * d
	_brow_up = lerpf(_brow_up, up, minf(1.0, dt * 12.0))
	if _brow[0] >= 0:
		for i in 2:
			var side := 1.0 if i == 0 else -1.0
			var b: int = _brow[i]
			var r := sk.get_bone_rest(b)
			sk.set_bone_pose_position(b, r.origin + r.basis * Vector3(0, 0, _brow_up))
			# Inner end up drunk: turn about his front axis (the inner end is +x on the left).
			sk.set_bone_pose_rotation(b, r.basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -side * 0.25 * d))
