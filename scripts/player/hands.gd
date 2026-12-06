class_name Hands
extends Node3D

## The boss's two fists at the bottom of his view (models/potes/main.glb, built by
## tools/blender/main.py, tinted with his skin): resting low when his hands are free, on
## what he carries otherwise, and thrown forward when he punches (Player.punch).

const REST_R := Vector3(0.36, -0.42, -0.62)
const PUNCH_TIME := 0.32
const HIT_AT := 0.4           # share of the punch when the fist arrives

var right: Node3D
var left: Node3D
var _right_at := REST_R
var _left_at := Vector3(-REST_R.x, REST_R.y, REST_R.z)
var _right_rot := Vector3.ZERO
var _left_rot := Vector3.ZERO
var _punch := -1.0            # time into the punch (-1: none)
var _punch_side := 1          # 1 right, -1 left
var _t := 0.0


func _ready() -> void:
	var skin: Color = PoteGen.PRESETS["pote-patron"].colors.skin
	right = _fist(skin, false)
	left = _fist(skin, true)


func _fist(skin: Color, mirrored: bool) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	var m := Props.blend("potes/main")
	if mirrored:
		m.scale.x = -1.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = skin
	mat.roughness = 0.6
	mat.rim_enabled = true
	mat.rim = 0.25
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 1
	pivot.add_child(m)
	return pivot


## Where the hands go for what he carries: [right pos, left pos, right rot, left rot]
## (null: hidden).
func _pose(kind: String) -> Array:
	match kind:
		"":
			return [REST_R, Vector3(-REST_R.x, REST_R.y, REST_R.z), Vector3(0.15, -0.25, -0.1), Vector3(0.15, 0.25, 0.1)]
		"canette", "verre":
			# The right fist round the can or the glass (Player's carry view), the left down.
			return [Vector3(0.32, -0.44, -0.66), Vector3(-0.4, -0.5, -0.6), Vector3(0.1, 0.4, -1.2), Vector3(0.15, 0.25, 0.1)]
		"canettes":
			# Two cans or more: a fist round each side (Player.CAN_SPOTS).
			return [Vector3(0.36, -0.7, -0.74), Vector3(-0.36, -0.7, -0.74), Vector3(0.6, 0.3, -0.4), Vector3(0.6, -0.3, 0.4)]
		"packs", "fut", "carton_vide", "colis":
			# Under the load, both sides.
			return [Vector3(0.62, -0.72, -0.9), Vector3(0.12, -0.74, -0.92), Vector3(0.2, 0.0, -1.3), Vector3(0.2, 0.0, 1.3)]
		"verres":
			return [Vector3(0.3, -0.48, -0.56), Vector3(-0.4, -0.5, -0.6), Vector3(0.1, 0.3, -0.9), Vector3(0.15, 0.25, 0.1)]
	return [REST_R, Vector3(-REST_R.x, REST_R.y, REST_R.z), Vector3.ZERO, Vector3.ZERO]


func punching() -> bool:
	return _punch >= 0.0


## Throws a punch (the free fist, right then left in turn). False if one is on its way.
func punch() -> bool:
	if _punch >= 0.0:
		return false
	_punch = 0.0
	_punch_side = -_punch_side
	return true


## True on the frame the fist lands (Player checks what it hits then).
func update(delta: float, carry_kind: String, moving: float) -> bool:
	_t += delta
	var p := _pose(carry_kind)
	var bob := Vector3(sin(_t * 1.6) * 0.006, sin(_t * 2.1) * 0.008 - moving * absf(sin(_t * 7.0)) * 0.02, 0.0)
	var r_to: Vector3 = p[0] + bob
	var l_to: Vector3 = p[1] + bob * Vector3(-1, 1, 1)
	var r_rot: Vector3 = p[2]
	var l_rot: Vector3 = p[3]
	var landed := false
	if _punch >= 0.0:
		var prev := _punch / PUNCH_TIME
		_punch += delta
		var f := _punch / PUNCH_TIME
		if prev < HIT_AT and f >= HIT_AT:
			landed = true
		# Out fast, back slower.
		var out := f / HIT_AT if f < HIT_AT else 1.0 - (f - HIT_AT) / (1.0 - HIT_AT)
		out = clampf(out, 0.0, 1.0)
		out = 1.0 - pow(1.0 - out, 3.0)
		var hit := Vector3(0.1 * _punch_side, -0.2, -1.05)
		if _punch_side > 0:
			r_to = r_to.lerp(hit, out)
			r_rot = r_rot.lerp(Vector3(0.05, 0.0, -0.3), out)
		else:
			l_to = l_to.lerp(hit, out)
			l_rot = l_rot.lerp(Vector3(0.05, 0.0, 0.3), out)
		if f >= 1.0:
			_punch = -1.0
	var k := 1.0 if _punch >= 0.0 else minf(1.0, delta * 12.0)
	_right_at = _right_at.lerp(r_to, k)
	_left_at = _left_at.lerp(l_to, k)
	_right_rot = _right_rot.lerp(r_rot, k)
	_left_rot = _left_rot.lerp(l_rot, k)
	right.position = _right_at
	left.position = _left_at
	right.rotation = _right_rot
	left.rotation = _left_rot
	return landed
