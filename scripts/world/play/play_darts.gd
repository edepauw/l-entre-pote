class_name PlayDarts
extends MachinePlay

## Fléchettes: from the oche, aim at the real board (the hand trembles), hold the click
## to draw the arm back, release to throw. Too soft and the dart drops, too long and it
## flies high. Three darts, they stay stuck in the board.

const CENTER := Vector3(0, 1.6, -0.045)
const EYE := Vector3(0, 1.62, 2.4)
const RINGS := [[0.05, 333], [0.14, 250], [0.22, 160], [0.30, 100], [0.36, 50]]

var _aim := Vector2.ZERO
var _hold := -1.0
var _left := 3
var _total := 0
var _hand: Node3D
var _dart_in_hand: Node3D
var _fly: Node3D
var _fly_t := 0.0
var _fly_from := Vector3.ZERO
var _fly_to := Vector3.ZERO
var _fly_pts := 0
var _fly_miss := false
var _stuck: Array[Node3D] = []
var _end_t := -1.0
var _pop: Label3D
var _pop_t := 0.0


func view() -> Transform3D:
	var base := look(EYE, CENTER)
	var sway := Vector2(sin(t * 1.7) * 0.6 + sin(t * 4.1) * 0.25, cos(t * 1.3) * 0.5 + sin(t * 3.3) * 0.3) * 0.006 * (1.0 + (3 - _left) * 0.35 + maxf(0.0, _hold - 1.0) * 3.0)
	var a := _aim + sway
	base.basis = base.basis * Basis(Vector3.UP, -a.x) * Basis(Vector3.RIGHT, -a.y)
	return base


func stand_point() -> Vector3:
	return Vector3(0, 0, 2.4)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 0.95, -0.03))


func board_size() -> Vector2:
	return Vector2(0.56, 0.21)


func _setup() -> void:
	_hand = make_hand(true)
	cam.add_child(_hand)
	_hand.position = Vector3(0.13, -0.16, -0.3)
	_hand.rotation = Vector3(0.35, 0.1, -0.5)
	_dart_in_hand = _make_dart()
	cam.add_child(_dart_in_hand)
	_pop = Label3D.new()
	_pop.font_size = 72
	_pop.outline_size = 14
	_pop.pixel_size = 0.0028
	_pop.shaded = false
	_pop.no_depth_test = true
	_pop.visible = false
	add_child(_pop)


func _make_dart() -> Node3D:
	var d := Node3D.new()
	Geo.cyl(d, 0.0025, 0.03, Vector3(0, 0, -0.075), mat(Color(0.8, 0.8, 0.85), 0.2, 0.9), Vector3(PI / 2, 0, 0), 0.0005)
	Geo.cyl(d, 0.007, 0.07, Vector3(0, 0, -0.03), mat(Color(0.2, 0.2, 0.25), 0.3, 0.8), Vector3(PI / 2, 0, 0))
	Geo.cyl(d, 0.003, 0.05, Vector3(0, 0, 0.025), mat(Color(0.1, 0.1, 0.1)), Vector3(PI / 2, 0, 0))
	var fl := mat(Color(1.0, 0.35, 0.25) if _stuck.size() % 2 == 0 else Color(0.25, 0.6, 1.0))
	Geo.box(d, Vector3(0.03, 0.002, 0.035), Vector3(0, 0, 0.045), fl)
	Geo.box(d, Vector3(0.002, 0.03, 0.035), Vector3(0, 0, 0.045), fl)
	for mi: MeshInstance3D in d.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return d


func hint() -> String:
	return "Souris : viser · maintiens [Clic] pour armer, lâche pour lancer · fléchette %d/3" % mini(4 - _left, 3)


func board_text() -> String:
	return "%d PTS · FLÉCHETTE %d/3" % [_total, mini(4 - _left, 3)]


func _mouse(rel: Vector2) -> void:
	_aim += rel * 0.35
	_aim = _aim.limit_length(0.2)


func _button(pressed: bool, which: int) -> void:
	if which != 0:
		return
	if pressed and _fly == null and _left > 0 and _hold < 0.0:
		_hold = 0.0
	elif not pressed and _hold >= 0.0:
		_throw()


func _play(delta: float) -> void:
	# The arm draws back while the click is held.
	var back := clampf(_hold, 0.0, 1.0) if _hold >= 0.0 else 0.0
	if _hold >= 0.0:
		_hold += delta
	_hand.position = Vector3(0.13, -0.16 + back * 0.03, -0.3 + back * 0.09)
	_dart_in_hand.visible = _left > 0 and _fly == null
	_dart_in_hand.position = _hand.position + Vector3(-0.02, 0.035, -0.06)
	_dart_in_hand.rotation = Vector3(0.12 - back * 0.25, 0.05, 0)
	if _fly:
		_fly_t += delta / 0.3
		var k := minf(_fly_t, 1.0)
		var p := _fly_from.lerp(_fly_to, k) + Vector3(0, sin(k * PI) * 0.12, 0)
		var dir := (_fly_to - _fly_from).normalized() + Vector3(0, cos(k * PI) * 0.35, 0)
		_fly.global_position = to_world_m(p)
		_fly.global_basis = machine.global_basis * Basis.looking_at(dir, Vector3.UP)
		if _fly_t >= 1.0:
			_land()
	if _pop.visible:
		_pop_t += delta
		_pop.position.y += delta * 0.15
		_pop.modulate.a = clampf(1.6 - _pop_t, 0.0, 1.0)
		if _pop_t > 1.6:
			_pop.visible = false
	if _end_t >= 0.0 and phase == "play":
		_end_t += delta
		if _end_t > 1.0:
			score = mini(1000, _total + (1 if _total >= 999 else 0))
			_finish()


func _throw() -> void:
	var power := _hold / 0.7
	_hold = -1.0
	_left -= 1
	var ct := machine.global_transform.affine_inverse() * cam.global_transform
	var o := ct.origin
	var d := -ct.basis.z
	if absf(d.z) < 0.01:
		d.z = -0.01
	var tt := (CENTER.z - o.z) / d.z
	var hit := o + d * tt
	# A soft throw drops, an over-held one flies high.
	if power < 1.0:
		hit.y -= (1.0 - power) * 0.42
	elif power > 1.6:
		hit.y += (power - 1.6) * 0.3
	_fly = _make_dart()
	add_child(_fly)
	_fly_from = to_local_m(_dart_in_hand.global_position)
	_fly_to = hit
	_fly_t = 0.0
	var dist := Vector2(hit.x - CENTER.x, hit.y - CENTER.y).length()
	_fly_pts = 0
	for r in RINGS:
		if dist < r[0]:
			_fly_pts = r[1]
			break
	_fly_miss = dist >= 0.36
	Sfx.play("slide", 1.6, -6.0)


func _land() -> void:
	var d := _fly
	_fly = null
	if _fly_miss:
		# Bounces off the cabinet and falls to the floor.
		Sfx.play("click", 0.7)
		var tw := create_tween()
		var p0 := d.global_position
		tw.tween_property(d, "global_position", Vector3(p0.x, machine.global_position.y + 0.02, p0.z + 0.25), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(d, "rotation:z", 1.6, 0.45)
		_popup("RATÉ", Color(1, 0.4, 0.35), _fly_to)
	else:
		d.global_position = to_world_m(_fly_to + Vector3(0, 0, 0.06))
		Sfx.play("thud", 1.9, -2.0)
		_total += _fly_pts
		shake(0.15)
		_popup("PLEIN CENTRE !" if _fly_pts >= 333 else "+%d" % _fly_pts, UiTheme.GOLD if _fly_pts >= 250 else Color(1, 1, 1), _fly_to)
		if _fly_pts >= 333:
			Sfx.play("coin", 1.5)
	_stuck.append(d)
	if _left <= 0:
		_end_t = 0.0


func _popup(text: String, c: Color, at: Vector3) -> void:
	_pop.text = text
	_pop.modulate = c
	_pop.position = at + Vector3(0, 0.12, 0.25)
	_pop.visible = true
	_pop_t = 0.0
