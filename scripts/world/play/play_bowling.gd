class_name PlayBowling
extends MachinePlay

## Bowling: one frame, two balls. Move left/right with the mouse, hold the click to swing
## back, steer the angle while holding, release to roll. The pins really get knocked over
## (and knock each other); a strike is worth the full 1000.

const BALL_R := 0.11
const PIN_R := 0.06
const START_Z := 4.3
const LANE_X := 0.62
const END_Z := -6.05

var _pins: Array = []        # [node, rest_pos, pos2(x,z), vel2, fallen, tilt_axis, tilt, down]
var _ball: Node3D
var _bpos := Vector2(0, START_Z)
var _bvel := Vector2.ZERO
var _rolling := false
var _gutter := false
var _x := 0.0
var _angle := 0.0
var _hold := -1.0
var _roll := 0
var _down_first := 0
var _wait := -1.0
var _cam_z := START_Z
var _hands: Array[Node3D] = []
var _pop: Label3D
var _pop_t := 0.0
var _roll_t := 0.0


func view() -> Transform3D:
	var follow := clampf(_bpos.y, -2.8, START_Z) if _rolling or _wait >= 0.0 else START_Z
	_cam_z = lerpf(_cam_z, follow, 0.06)
	var eye := Vector3(_x * 0.5 if not _rolling else 0.0, 1.45 - (START_Z - _cam_z) * 0.04, _cam_z + 0.75)
	return look(eye, Vector3(eye.x * 0.3, 0.3, _cam_z - 4.5))


func stand_point() -> Vector3:
	return Vector3(0, 0, 4.9)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 1.45, -5.98))


func board_size() -> Vector2:
	return Vector2(2.0, 0.6)


func _setup() -> void:
	var i := 0
	while true:
		var p := machine.model.find_child("Pin%d" % i, true, false) as Node3D
		if p == null:
			break
		_pins.append([p, p.position, Vector2(p.position.x, p.position.z), Vector2.ZERO, false, Vector3.RIGHT, 0.0, false])
		i += 1
	_ball = Geo.sphere(self, BALL_R, Vector3.ZERO, mat(Color(0.15, 0.3, 0.95), 0.12, 0.2))
	for k in 3:
		Geo.sphere(_ball, 0.016, Vector3(-0.025 + k * 0.025, 0.06, -0.085 + absf(k - 1) * 0.02), mat(Color(0.02, 0.02, 0.05)))
	for r in [true, false]:
		var h := make_hand(r)
		cam.add_child(h)
		_hands.append(h)
	_pop = Label3D.new()
	_pop.font_size = 110
	_pop.outline_size = 18
	_pop.pixel_size = 0.006
	_pop.shaded = false
	_pop.visible = false
	_pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_pop)
	_reset_ball()


func _reset_ball() -> void:
	_bpos = Vector2(_x, START_Z)
	_bvel = Vector2.ZERO
	_rolling = false
	_gutter = false
	_angle = 0.0


func hint() -> String:
	if _rolling:
		return ""
	return "Souris : se placer · maintiens [Clic] pour élancer (souris = effet), lâche pour lancer · boule %d/2" % (_roll + 1)


func board_text() -> String:
	return "BOULE %d/2 · QUILLES %d" % [mini(_roll + 1, 2), _count_down()]


func _mouse(rel: Vector2) -> void:
	if _rolling:
		return
	if _hold >= 0.0:
		_angle = clampf(_angle + rel.x * 0.15, -0.09, 0.09)
	else:
		_x = clampf(_x + rel.x * 0.6, -0.5, 0.5)


func _button(pressed: bool, which: int) -> void:
	if which != 0 or _rolling or _wait >= 0.0:
		return
	if pressed and _hold < 0.0:
		_hold = 0.0
	elif not pressed and _hold >= 0.0:
		var power := clampf(_hold / 1.0, 0.2, 1.0)
		_hold = -1.0
		_rolling = true
		_roll_t = 0.0
		_bpos = Vector2(_x, START_Z)
		_bvel = Vector2(sin(_angle), -cos(_angle)) * (3.5 + power * 4.5)
		Sfx.play("slide", 0.5, -2.0)


func _count_down() -> int:
	var n := 0
	for p in _pins:
		if p[4]:
			n += 1
	return n


func _play(delta: float) -> void:
	if _hold >= 0.0:
		_hold += delta
	# The ball in the hands before the throw, then on the lane.
	var swing := clampf(_hold, 0.0, 1.0) if _hold >= 0.0 else 0.0
	if not _rolling:
		_bpos.x = _x
		var hold_at := cam.global_transform * Vector3(0.12, -0.45 + swing * 0.08, -0.55 + swing * 0.3)
		_ball.global_position = hold_at
		for k in 2:
			_hands[k].visible = true
			_hands[k].position = Vector3(0.12 + (0.11 if k == 0 else -0.11), -0.48 + swing * 0.08, -0.52 + swing * 0.3)
			_hands[k].rotation = Vector3(0.6, 0.5 if k == 0 else -0.5, 1.2 if k == 0 else -1.2)
	else:
		for h in _hands:
			h.visible = false
		var steps := 6
		for _s in steps:
			var dt := delta / steps
			_bpos += _bvel * dt
			_bvel *= 1.0 - 0.05 * dt
			if not _gutter and absf(_bpos.x) > LANE_X:
				_gutter = true
				_bpos.x = signf(_bpos.x) * 0.8
				_bvel.x = 0.0
				Sfx.play("thud", 0.5, -6.0)
			if not _gutter:
				for p in _pins:
					var r := disc_hit(_bpos, _bvel, BALL_R, p[2], p[3], PIN_R, 0.6, 5.0, 1.0)
					if r.size() > 0:
						_bpos = r[0]
						_bvel = r[1]
						p[2] = r[2]
						p[3] = r[3]
						_knock(p)
			_step_pins(dt)
		_ball.position = Vector3(_bpos.x, BALL_R + 0.1 - (0.06 if _gutter else 0.0), _bpos.y)
		_ball.rotate_x(-_bvel.length() * delta / BALL_R)
		_roll_t += delta
		if _bpos.y < END_Z or _bvel.length() < 0.15 or _roll_t > 5.0:
			_rolling = false
			_wait = 0.0
			_ball.visible = false
	if _wait >= 0.0:
		_step_pins(delta)
		_wait += delta
		if _wait > 2.2:
			_wait = -1.0
			_next_ball()
	for p in _pins:
		_draw_pin(p, delta)
	if _pop.visible:
		_pop_t += delta
		_pop.modulate.a = clampf(2.0 - _pop_t, 0.0, 1.0)


func _knock(p: Array) -> void:
	if p[4]:
		return
	var v: Vector2 = p[3]
	if v.length() < 0.25:
		return
	p[4] = true
	var dir := v.normalized()
	p[5] = Vector3(-dir.y, 0, dir.x).normalized()
	Sfx.play("click", randf_range(0.7, 1.0), -2.0)
	shake(0.06)


func _step_pins(dt: float) -> void:
	for i in _pins.size():
		var a: Array = _pins[i]
		if a[7]:
			continue
		a[2] = (a[2] as Vector2) + (a[3] as Vector2) * dt
		a[3] = (a[3] as Vector2) * maxf(0.0, 1.0 - 2.2 * dt)
		for j in range(i + 1, _pins.size()):
			var b: Array = _pins[j]
			if b[7]:
				continue
			var r := disc_hit(a[2], a[3], PIN_R, b[2], b[3], PIN_R, 0.5)
			if r.size() > 0:
				a[2] = r[0]
				a[3] = r[1]
				b[2] = r[2]
				b[3] = r[3]
				_knock(a)
				_knock(b)
		if absf((a[2] as Vector2).x) > 0.75 or (a[2] as Vector2).y < -6.15:
			a[3] = Vector2.ZERO


func _draw_pin(p: Array, delta: float) -> void:
	var node: Node3D = p[0]
	if p[4]:
		p[6] = minf(PI / 2, float(p[6]) + delta * 7.0)
	var rest: Vector3 = p[1]
	var pos2: Vector2 = p[2]
	node.position = Vector3(pos2.x, rest.y, pos2.y)
	node.basis = Basis(p[5], float(p[6])) if float(p[6]) > 0.0 else Basis()


func _next_ball() -> void:
	var down := _count_down()
	_roll += 1
	if _roll == 1:
		_down_first = down
		if down == 10:
			_popup("STRIKE !", UiTheme.GOLD)
			Sfx.arpeggio([0, 4, 7, 12, 16], 0.06)
			score = 1000
			_finish()
			return
		_popup("%d QUILLE%s" % [down, "S" if down > 1 else ""], Color.WHITE)
		# The fallen pins are swept away, the ball comes back.
		for p in _pins:
			if p[4]:
				p[7] = true
				(p[0] as Node3D).visible = false
		_ball.visible = true
		_reset_ball()
	else:
		if down == 10:
			_popup("SPARE !", UiTheme.GOLD)
			Sfx.arpeggio([0, 4, 7, 12], 0.07)
		else:
			_popup("%d QUILLES" % down, Color.WHITE)
		score = down * 90 + (50 if down == 10 else 0)
		_finish()


func _popup(text: String, c: Color) -> void:
	_pop.text = text
	_pop.modulate = c
	_pop.position = Vector3(0, 1.2, -4.6)
	_pop.visible = true
	_pop_t = 0.0


func _cleanup() -> void:
	for p in _pins:
		var node: Node3D = p[0]
		node.position = p[1]
		node.basis = Basis()
		node.visible = true
