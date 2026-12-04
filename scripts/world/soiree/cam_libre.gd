class_name CamLibre
extends Camera3D

## The sandboxes' free camera: right drag turns round the point looked at, the wheel zooms,
## ZQSD / arrows move that point ([A]/[E] down/up, [Maj] faster). Real time: fast forward
## or slow motion do not change how it moves.

const SPEED := 4.0
const FAST := 3.0

var yaw := 0.5
var pitch := -0.5
var dist := 14.0
var focus := Vector3(0, 0.8, 0)
var _drag := false


func _ready() -> void:
	fov = 45
	place()


func place() -> void:
	var dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	position = focus + dir * dist
	look_at(focus)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_drag = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = maxf(2.5, dist * 0.9)
			place()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = minf(45.0, dist * 1.1)
			place()
	elif e is InputEventMouseMotion and _drag:
		yaw -= e.relative.x * 0.006
		pitch = clampf(pitch - e.relative.y * 0.006, -1.3, 0.2)
		place()


func _process(_dt: float) -> void:
	var dt := 1.0 / maxf(1.0, Engine.get_frames_per_second())
	var fwd := 0.0
	var side := 0.0
	var up := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		fwd += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		fwd -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		side += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		side -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		up += 1.0
	if Input.is_physical_key_pressed(KEY_Q):
		up -= 1.0
	if fwd == 0.0 and side == 0.0 and up == 0.0:
		return
	var speed := SPEED * (FAST if Input.is_key_pressed(KEY_SHIFT) else 1.0) * dt
	var move := Vector3(-sin(yaw), 0, -cos(yaw)) * fwd + Vector3(cos(yaw), 0, -sin(yaw)) * side
	if move.length() > 1.0:
		move = move.normalized()
	focus += move * speed + Vector3(0, up * speed, 0)
	focus.x = clampf(focus.x, -25.0, 25.0)
	focus.z = clampf(focus.z, -25.0, 25.0)
	focus.y = clampf(focus.y, 0.1, 6.0)
	place()
