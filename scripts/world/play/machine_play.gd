class_name MachinePlay
extends Node3D

## The boss plays a machine for real, in the world: the view walks up to the machine,
## his hands throw, punch, steer or pull, and the score lights up on the machine itself.
## Each machine has its own game (subclasses); all score out of 1000 for records and bets.
## Coordinates in subclasses are in the machine's own space (front = +Z, metres).

signal finished(score: int)

var machine: Placeable
var player: Player
var kind := ""
var rival_name := ""
var to_beat := -1
var record := 0
var record_who := ""
var _flash := ""
var _flash_t := 0.0
var score := 0
## intro (the view moves in), play, result (score shown), leave (the view moves back).
var phase := "intro"
var t := 0.0
var cam: Camera3D
var board: Label3D
var _blend := 0.0
var _shake := 0.0
var _result_t := 0.0
var _verdict := ""


static func create(p: Placeable) -> MachinePlay:
	var g: MachinePlay
	match p.id:
		"poing": g = PlayPoing.new()
		"fletchettes": g = PlayDarts.new()
		"basket": g = PlayBasket.new()
		"bowling": g = PlayBowling.new()
		"billard": g = PlayBillard.new()
		"airhockey": g = PlayHockey.new()
		"babyfoot": g = PlayBabyfoot.new()
		"flipper": g = PlayFlipper.new()
		"pince": g = PlayPince.new()
		_: g = PlayScreen.new()
	g.machine = p
	g.kind = p.id
	return g


# ---------------------------------------------------------------- to override

## Where the boss's eyes are while playing (machine space).
func view() -> Transform3D:
	return look(Vector3(0, 1.6, 1.8), Vector3(0, 1.0, 0))


## Where the boss's feet are while playing (machine space).
func stand_point() -> Vector3:
	return Vector3(0, 0, machine.size.y * 0.5 + 0.6)


## Where the machine's score display is (machine space), facing its local +Z.
func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, minf(machine.height, 2.3) + 0.3, machine.size.y * 0.5))


## Size of the machine's score panel (metres); the text is shrunk to fit inside.
func board_size() -> Vector2:
	return Vector2(0.8, 0.24)


func _setup() -> void:
	pass


func _play(_delta: float) -> void:
	pass


func _mouse(_rel: Vector2) -> void:
	pass


## Left (0) or right (1) mouse button, or [E] as the left one.
func _button(_pressed: bool, _which: int) -> void:
	pass


func _key(_code: int, _pressed: bool) -> void:
	pass


func _cleanup() -> void:
	pass


func board_text() -> String:
	return str(score)


## The controls, shown in the bottom prompt.
func hint() -> String:
	return ""


# ---------------------------------------------------------------- engine

func _ready() -> void:
	cam = Camera3D.new()
	cam.top_level = true
	cam.fov = 64.0
	cam.near = 0.02
	cam.far = 200.0
	add_child(cam)
	cam.global_transform = player.camera.global_transform
	cam.current = true
	board = Label3D.new()
	board.font_size = 64
	board.outline_size = 12
	board.pixel_size = 0.0022
	board.modulate = Color(1.0, 0.85, 0.3)
	board.outline_modulate = Color(0.05, 0.02, 0.0, 0.9)
	board.shaded = false
	board.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var panel_at := Node3D.new()
	panel_at.transform = board_xform()
	add_child(panel_at)
	var bs := board_size()
	var frame := Geo.box(panel_at, Vector3(bs.x + 0.03, bs.y + 0.03, 0.02), Vector3(0, 0, -0.012), mat(Color(0.2, 0.2, 0.24), 0.4, 0.6))
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face := Geo.box(panel_at, Vector3(bs.x, bs.y, 0.02), Vector3(0, 0, -0.006), Geo.std(Color(0.03, 0.02, 0.05), 0.3, 0.0, Color(0.08, 0.04, 0.1), 0.5))
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.position = Vector3(0, 0, 0.006)
	panel_at.add_child(board)
	var feet := machine.global_transform * stand_point()
	player.global_position = Vector3(feet.x, player.global_position.y, feet.z)
	player.velocity = Vector3.ZERO
	_setup()
	Sfx.play("blip", 0.8)


func _process(delta: float) -> void:
	t += delta
	_shake = maxf(0.0, _shake - delta * 3.0)
	match phase:
		"intro":
			_blend = minf(1.0, _blend + delta / 0.7)
			if t > 1.2:
				phase = "play"
				t = 0.0
				Sfx.play("blip", 1.3)
		"play":
			_blend = 1.0
			_play(delta)
		"result":
			_result_t += delta
			_play(delta)
			if _result_t > 2.6:
				phase = "leave"
		"leave":
			_blend = maxf(0.0, _blend - delta / 0.55)
			if _blend <= 0.0:
				_done()
				return
	var target := machine.global_transform * view()
	var k := smoothstep(0.0, 1.0, _blend)
	var tr := player.camera.global_transform.interpolate_with(target, k)
	if _shake > 0.0:
		tr.origin += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.018
	cam.global_transform = tr
	board.text = _board_full()
	_fit_board()


## Shrinks the text so it always stays inside its panel.
func _fit_board() -> void:
	var bs := board_size()
	var a := board.get_aabb()
	if a.size.x <= 0.0 or a.size.y <= 0.0:
		return
	var s := minf(1.0, minf(bs.x * 0.9 / a.size.x, bs.y * 0.82 / a.size.y))
	board.scale = Vector3(s, s, 1)


## Shows a short message (STRIKE, +50...) on the machine's own score panel for a moment,
## like a real cabinet does, instead of text floating in the air.
func flash(text: String, dur := 1.6) -> void:
	_flash = text
	_flash_t = dur


func _board_full() -> String:
	var top := ""
	if _flash_t > 0.0:
		_flash_t -= get_process_delta_time()
		return _flash + "
" + board_text()
	match phase:
		"intro": top = "PRÊT ?"
		"result": top = "%d · %s" % [score, _verdict]
		_: top = board_text()
	var sub := ""
	if to_beat >= 0:
		sub = "À BATTRE : %d (%s)" % [to_beat, rival_name]
	elif record > 0:
		sub = "RECORD : %d (%s)" % [record, record_who]
	else:
		sub = "PAS ENCORE DE RECORD"
	return top + "\n" + sub


func _input(event: InputEvent) -> void:
	if phase == "leave":
		return
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_BACKSPACE:
		if phase == "play":
			_finish()
		get_viewport().set_input_as_handled()
		return
	if phase != "play":
		if event is InputEventMouse or event.is_action("interact"):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_mouse((event as InputEventMouseMotion).relative * Settings.sensitivity * 0.01)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_button(mb.pressed, 0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_button(mb.pressed, 1)
	elif event.is_action("interact") and not (event is InputEventKey and event.echo):
		_button(event.is_pressed(), 0)
	elif event is InputEventKey and not event.echo:
		_key((event as InputEventKey).physical_keycode, event.pressed)
	else:
		return
	get_viewport().set_input_as_handled()


## Ends the game with the current score.
func _finish() -> void:
	if phase == "result" or phase == "leave":
		return
	score = clampi(score, 0, 1000)
	phase = "result"
	_result_t = 0.0
	if to_beat >= 0:
		_verdict = "GAGNÉ !" if score > to_beat else "PERDU…"
		Sfx.arpeggio([0, 4, 7, 12] if score > to_beat else [7, 4, 0], 0.08)
	elif score > record:
		_verdict = "RECORD !"
		Sfx.arpeggio([0, 4, 7, 12], 0.07)
	else:
		_verdict = "PAS MAL" if score > record * 0.7 else "BOF…"
		Sfx.play("blip", 0.7)


## Test hook: ends the game at once with this score.
func autoplay(s: int) -> void:
	score = s
	_finish()
	_result_t = 2.0


func _done() -> void:
	_cleanup()
	if is_instance_valid(machine):
		machine._show_record()
	player.camera.current = true
	finished.emit(score)
	queue_free()


# ---------------------------------------------------------------- helpers

## A camera transform at `eye` looking at `at` (machine space).
static func look(eye: Vector3, at: Vector3) -> Transform3D:
	var up := Vector3.UP if absf((at - eye).normalized().y) < 0.98 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(at - eye, up), eye)


## Machine-space position of a world point, and back.
func to_local_m(p: Vector3) -> Vector3:
	return machine.global_transform.affine_inverse() * p


func to_world_m(p: Vector3) -> Vector3:
	return machine.global_transform * p


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


static func mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	return Geo.std(c, rough, metal)


static func glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	return Geo.std(c, 0.4, 0.0, c, energy)


## The boss's stylized hand (open, palm down), wrist at the origin, fingers toward -Z.
static func make_hand(right := true) -> Node3D:
	var h := Node3D.new()
	var skin := mat(Color(0.96, 0.74, 0.58), 0.8)
	var sleeve := mat(Color(0.92, 0.62, 0.18), 0.9)
	Geo.cyl(h, 0.032, 0.1, Vector3(0, 0, 0.07), sleeve, Vector3(PI / 2, 0, 0), 0.036)
	Geo.box(h, Vector3(0.085, 0.032, 0.09), Vector3(0, 0, -0.04), skin)
	for i in 4:
		var x := -0.03 + i * 0.02
		var f := Geo.box(h, Vector3(0.017, 0.022, 0.065 - absf(i - 1.5) * 0.008), Vector3(x, -0.004, -0.112), skin)
		f.rotation.x = -0.25
	var th := Geo.box(h, Vector3(0.02, 0.022, 0.05), Vector3(-0.05 if right else 0.05, -0.006, -0.04), skin)
	th.rotation.y = 0.6 if right else -0.6
	for mi: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h


## Closed fist with a boxing glove, knuckles toward -Z.
static func make_glove() -> Node3D:
	var h := Node3D.new()
	Geo.cyl(h, 0.04, 0.12, Vector3(0, 0, 0.14), mat(Color(0.92, 0.62, 0.18), 0.9), Vector3(PI / 2, 0, 0))
	Geo.cyl(h, 0.06, 0.07, Vector3(0, 0, 0.06), mat(Color(0.95, 0.95, 0.95), 0.6), Vector3(PI / 2, 0, 0))
	Geo.sphere(h, 0.085, Vector3(0, 0, -0.03), mat(Color(0.85, 0.1, 0.08), 0.35), Vector3(1.0, 0.9, 1.15))
	Geo.sphere(h, 0.035, Vector3(-0.07, -0.01, 0.0), mat(Color(0.85, 0.1, 0.08), 0.35))
	for mi: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h


## Collision of two discs (2D, equal masses unless given): separates and exchanges speed.
static func disc_hit(pa: Vector2, va: Vector2, ra: float, pb: Vector2, vb: Vector2, rb: float, rest := 0.95, ma := 1.0, mb := 1.0) -> Array:
	var d := pb - pa
	var dist := d.length()
	if dist >= ra + rb or dist < 0.0001:
		return []
	var n := d / dist
	var over := ra + rb - dist
	var tot := ma + mb
	pa -= n * over * (mb / tot)
	pb += n * over * (ma / tot)
	var rel := (va - vb).dot(n)
	if rel > 0.0:
		var j := (1.0 + rest) * rel / (1.0 / ma + 1.0 / mb)
		va -= n * j / ma
		vb += n * j / mb
	return [pa, va, pb, vb]
