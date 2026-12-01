class_name PlayScreen
extends MachinePlay

## Machines with a screen: the game runs ON the machine's own screen (a texture in the
## world), the boss holds the joystick, the gamepad or dances on the arrows.
## - borne: casse-briques, joystick/mouse to move the paddle;
## - canap: road race on the TV, gamepad in hand, dodge the cars;
## - danse: arrows to hit in time, feet on the pad's four arrows.

var _vp: SubViewport
var _game: ScreenGame
var _screen: MeshInstance3D
var _hands: Array[Node3D] = []
var _pad: Node3D
var _pads: Array[StandardMaterial3D] = []
var _step := 0.0
var _keys := {}


func _spec() -> Dictionary:
	match kind:
		"borne":
			return {"game": "briques", "center": Vector3(0, 1.12, 0.31), "size": Vector2(0.78, 0.42), "tilt": -0.25,
				"eye": Vector3(0, 1.5, 0.98), "at": Vector3(0, 1.1, 0.25), "stand": Vector3(0, 0, 1.0), "board": Vector3(0, 1.76, 0.3), "bsize": Vector2(0.7, 0.18)}
		"canap":
			return {"game": "course", "center": Vector3(0, 1.18, -1.505), "size": Vector2(1.24, 0.66), "tilt": 0.0,
				"eye": Vector3(0, 1.12, 0.42), "at": Vector3(0, 1.08, -1.5), "stand": Vector3(0, 0, 0.45), "board": Vector3(0, 1.66, -1.52), "bsize": Vector2(1.0, 0.2)}
		_:
			return {"game": "danse", "center": Vector3(0, 1.235, -0.47), "size": Vector2(1.5, 0.62), "tilt": 0.0,
				"eye": Vector3(0, 1.95, 0.42), "at": Vector3(0, 1.05, -0.45), "stand": Vector3(0, 0.25, 0.3), "board": Vector3(0, 1.62, -0.44), "bsize": Vector2(0.9, 0.13)}


func view() -> Transform3D:
	var s := _spec()
	var eye: Vector3 = s.eye
	if kind == "danse":
		eye.y -= absf(sin(_step * PI)) * 0.06
	return look(eye, s.at)


func stand_point() -> Vector3:
	return _spec().stand


func board_xform() -> Transform3D:
	return Transform3D(Basis(), _spec().board)


func board_size() -> Vector2:
	return _spec().bsize


func _setup() -> void:
	var s := _spec()
	_vp = SubViewport.new()
	_vp.size = Vector2i(640, int(640.0 * s.size.y / s.size.x))
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_game = ScreenGame.new()
	_game.mode = s.game
	_game.size = Vector2(_vp.size)
	_game.accent = Catalog.GAMES.get(kind, ["", Color(0.4, 0.8, 1.0)])[1]
	_vp.add_child(_game)
	_screen = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = s.size
	_screen.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _vp.get_texture()
	_screen.material_override = m
	_screen.position = s.center + Vector3(0, 0, 0.006)
	_screen.rotation.x = s.tilt
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_screen)
	match kind:
		"canap":
			# A gamepad held in both hands.
			_pad = Node3D.new()
			cam.add_child(_pad)
			_pad.position = Vector3(0, -0.24, -0.38)
			_pad.rotation.x = 0.7
			Geo.box(_pad, Vector3(0.16, 0.03, 0.07), Vector3.ZERO, mat(Color(0.15, 0.15, 0.18), 0.5))
			for sx in [-1.0, 1.0]:
				Geo.cyl(_pad, 0.03, 0.05, Vector3(sx * 0.08, -0.005, 0.03), mat(Color(0.15, 0.15, 0.18), 0.5), Vector3(PI / 2, 0, 0))
			Geo.cyl(_pad, 0.012, 0.02, Vector3(-0.045, 0.02, -0.01), mat(Color(0.3, 0.3, 0.32)))
			for k in 4:
				Geo.sphere(_pad, 0.007, Vector3(0.045 + [0.0, 0.015, 0.0, -0.015][k], 0.018, -0.01 + [-0.015, 0.0, 0.015, 0.0][k]), glow([Color(0.3, 1, 0.4), Color(1, 0.3, 0.3), Color(0.3, 0.6, 1), Color(1, 0.9, 0.3)][k], 1.0))
			for sx in [-1.0, 1.0]:
				var h := make_hand(sx > 0)
				_pad.add_child(h)
				h.position = Vector3(sx * 0.09, 0.0, 0.08)
				h.rotation = Vector3(-0.3, sx * 0.5, sx * 0.4)
				_hands.append(h)
			for mi: MeshInstance3D in _pad.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"borne":
			var h := make_hand(false)
			add_child(h)
			_hands.append(h)
			var h2 := make_hand(true)
			add_child(h2)
			_hands.append(h2)
		_:
			# Four glowing arrows under the feet.
			var arrows := [[Vector2(-0.3, 0.3), 0], [Vector2(0, 0.62), 1], [Vector2(0, -0.02), 2], [Vector2(0.3, 0.3), 3]]
			for a in arrows:
				var c: Color = ScreenGame.LANE_COLS[a[1]]
				var m2 := Geo.std(c * 0.4, 0.5, 0.0, c, 0.0)
				_pads.append(m2)
				var tile := Geo.box(self, Vector3(0.26, 0.01, 0.26), Vector3(a[0].x, 0.262, a[0].y), m2)
				tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var l := Geo.label(self, ScreenGame.LANES[a[1]], Vector3(a[0].x, 0.27, a[0].y), 80, Color(1, 1, 1), 0.0, 0)
				l.rotation.x = -PI / 2
				l.pixel_size = 0.003


func hint() -> String:
	match _game.mode:
		"briques": return "Souris ou Q/D : bouger la raquette · casse toutes les briques"
		"course": return "Souris ou Q/D : tourner · évite les voitures"
		_: return "Flèches ou Z Q S D : tape la flèche quand elle passe la ligne"


func board_text() -> String:
	return _game.status()


func _mouse(rel: Vector2) -> void:
	_game.steer(rel.x * 900.0)


func _key(code: int, pressed: bool) -> void:
	_keys[code] = pressed
	if pressed and _game.mode == "danse":
		var lane := -1
		match code:
			KEY_LEFT, KEY_A: lane = 0
			KEY_DOWN, KEY_S: lane = 1
			KEY_UP, KEY_W: lane = 2
			KEY_RIGHT, KEY_D: lane = 3
		if lane >= 0:
			_game.hit(lane)
			_step = 1.0
			_pads[lane].emission_energy_multiplier = 3.0
			shake(0.08)


func _button(pressed: bool, _which: int) -> void:
	if pressed and _game.mode == "briques":
		_game.launch()


func _play(delta: float) -> void:
	_game.running = phase == "play"
	var dir := 0.0
	if _keys.get(KEY_A, false) or _keys.get(KEY_LEFT, false):
		dir -= 1.0
	if _keys.get(KEY_D, false) or _keys.get(KEY_RIGHT, false):
		dir += 1.0
	if _game.mode != "danse" and dir != 0.0:
		_game.steer(dir * 700.0 * delta)
	_step = maxf(0.0, _step - delta * 4.0)
	for m in _pads:
		m.emission_energy_multiplier = maxf(0.0, m.emission_energy_multiplier - delta * 8.0)
	match kind:
		"borne":
			var lean := _game.lean()
			_hands[0].position = Vector3(-0.33 + lean * 0.03, 1.06, 0.62)
			_hands[0].rotation = Vector3(-1.3, 0, lean * 0.4)
			_hands[1].position = Vector3(0.12, 1.02, 0.66)
			_hands[1].rotation = Vector3(-1.4, 0, 0)
		"canap":
			_pad.rotation.z = -_game.lean() * 0.25
	if _game.over and phase == "play":
		score = _game.final_score()
		_finish()


func autoplay(s: int) -> void:
	_game.running = false
	super.autoplay(s)


# ---------------------------------------------------------------- the games on screen

class ScreenGame extends Control:
	const LANES := ["←", "↓", "↑", "→"]
	const LANE_COLS := [Color(1.0, 0.4, 0.6), Color(0.4, 0.8, 1.0), Color(0.5, 1.0, 0.5), Color(1.0, 0.8, 0.3)]

	var mode := "briques"
	var accent := Color(0.4, 0.8, 1.0)
	var running := false
	var over := false
	var t := 0.0
	# briques
	var paddle := 0.5
	var ball := Vector2.ZERO
	var bvel := Vector2.ZERO
	var stuck := true
	var bricks: Array = []
	var lives := 3
	var broken := 0
	var _lean := 0.0
	# course
	var car := 0.5
	var cars: Array = []
	var dist := 0.0
	var speed := 0.35
	var crash := 0.0
	var spawn := 0.0
	# danse
	var notes: Array = []
	var flash := {}
	var streak := 0
	var hits := 0

	func _ready() -> void:
		if mode == "briques":
			for r in 5:
				for c in 10:
					bricks.append(Rect2(0.04 + c * 0.092, 0.1 + r * 0.06, 0.086, 0.048))
		if mode == "danse":
			var nt := 2.0
			for i in 34:
				notes.append([nt, randi() % 4, 0])
				nt += [0.42, 0.42, 0.63, 0.32][randi() % 4]

	func lean() -> float:
		return _lean

	func steer(px: float) -> void:
		var d := px / size.x
		_lean = clampf(d * 8.0, -1.0, 1.0)
		if mode == "briques":
			paddle = clampf(paddle + d, 0.08, 0.92)
		elif mode == "course":
			car = clampf(car + d * 0.8, 0.18, 0.82)

	func launch() -> void:
		if stuck and running:
			stuck = false
			bvel = Vector2(randf_range(-0.25, 0.25), -0.7)
			Sfx.play("blip", 1.4, -8.0)

	func hit(lane: int) -> void:
		if not running:
			return
		flash[lane] = 0.15
		for n in notes:
			if n[1] == lane and n[2] == 0 and absf(n[0] - t) < 0.2:
				n[2] = 1
				streak += 1
				hits += 1
				Sfx.note(mini(streak, 9), -10.0)
				return
		streak = 0
		Sfx.play("deny", 1.4, -14.0)

	func status() -> String:
		match mode:
			"briques": return "BRIQUES %d/50 · VIES %d" % [broken, lives]
			"course": return "%d m · %d s" % [int(dist * 100), int(ceil(maxf(0.0, 40.0 - t)))]
		return "%d / %d · x%d" % [hits, notes.size(), streak]

	func final_score() -> int:
		match mode:
			"briques": return clampi(int(round(broken * 20.0)), 0, 1000)
			"course": return clampi(int(round(dist * 100.0 / 1.6)), 0, 1000)
		return clampi(int(round(1000.0 * pow(float(hits) / notes.size(), 1.3))), 0, 1000)

	func _process(delta: float) -> void:
		_lean = move_toward(_lean, 0.0, delta * 4.0)
		if running and not over:
			t += delta
			match mode:
				"briques": _briques(delta)
				"course": _course(delta)
				"danse": _danse()
		queue_redraw()

	func _briques(delta: float) -> void:
		if t > 75.0 or lives <= 0 or bricks.is_empty():
			over = true
			return
		if stuck:
			ball = Vector2(paddle, 0.86)
			return
		for _s in 4:
			var dt := delta / 4.0
			ball += bvel * dt
			var asp := size.y / size.x
			if ball.x < 0.01 or ball.x > 0.99:
				bvel.x = -bvel.x
				ball.x = clampf(ball.x, 0.01, 0.99)
			if ball.y < 0.02:
				bvel.y = absf(bvel.y)
			if ball.y > 0.86 and ball.y < 0.9 and absf(ball.x - paddle) < 0.09 and bvel.y > 0.0:
				bvel.y = -absf(bvel.y)
				bvel.x = (ball.x - paddle) * 7.0
				bvel = bvel.normalized() * minf(1.4, bvel.length() * 1.02 + 0.01)
				Sfx.play("click", 1.8, -12.0)
			if ball.y > 1.02:
				lives -= 1
				stuck = true
				Sfx.play("deny", 0.9, -8.0)
				return
			for i in range(bricks.size() - 1, -1, -1):
				var b: Rect2 = bricks[i]
				if b.grow(0.008).has_point(ball):
					bricks.remove_at(i)
					broken += 1
					bvel.y = -bvel.y
					Sfx.note(broken % 8, -14.0)
					break
			if asp < 0.0:
				pass

	func _course(delta: float) -> void:
		if t >= 40.0:
			over = true
			return
		crash = maxf(0.0, crash - delta)
		var sp := speed * (0.25 if crash > 0.0 else 1.0)
		speed = minf(1.1, speed + delta * 0.012)
		dist += sp * delta
		spawn -= delta * sp
		if spawn <= 0.0:
			spawn = randf_range(0.16, 0.32)
			cars.append([[0.27, 0.5, 0.73][randi() % 3], -0.15, LANE_COLS[randi() % 4]])
		for c in cars:
			c[1] += sp * delta * 1.6
			if crash <= 0.0 and absf(c[0] - car) < 0.1 and absf(c[1] - 0.8) < 0.12:
				crash = 1.6
				Sfx.play("thud", 0.6)
		cars = cars.filter(func(c: Array) -> bool: return c[1] < 1.2)

	func _danse() -> void:
		for n in notes:
			if n[2] == 0 and t - n[0] > 0.18:
				n[2] = -1
				streak = 0
		if t > notes[-1][0] + 1.0:
			over = true

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.03, 0.1))
		match mode:
			"briques": _draw_briques(w, h)
			"course": _draw_course(w, h)
			"danse": _draw_danse(w, h)
		if not running and not over and t == 0.0:
			draw_string(UiTheme.display_font(), Vector2(0, h * 0.55), "PRÊT ?", HORIZONTAL_ALIGNMENT_CENTER, w, 56, Color.WHITE)
		if over:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
			draw_string(UiTheme.display_font(), Vector2(0, h * 0.5), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, w, 56, accent)
			draw_string(Hud.num_font(), Vector2(0, h * 0.72), str(final_score()), HORIZONTAL_ALIGNMENT_CENTER, w, 48, UiTheme.GOLD)
		# Scanlines for the CRT feel.
		var y := 0.0
		while y < h:
			draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.18), 1.0)
			y += 3.0

	func _draw_briques(w: float, h: float) -> void:
		var cols := [Color(1, 0.35, 0.4), Color(1, 0.6, 0.25), Color(1, 0.9, 0.3), Color(0.4, 1, 0.5), Color(0.4, 0.75, 1)]
		for b: Rect2 in bricks:
			var r := Rect2(b.position * Vector2(w, h), b.size * Vector2(w, h))
			draw_rect(r, cols[int((b.position.y - 0.1) / 0.06 + 0.1) % 5])
			draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), Color(1, 1, 1, 0.35))
		draw_rect(Rect2((paddle - 0.08) * w, 0.88 * h, 0.16 * w, 0.028 * h), accent)
		draw_circle(ball * Vector2(w, h), 6.0, Color.WHITE)
		draw_string(Hud.num_font(), Vector2(10, 26), "%05d" % (broken * 20), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiTheme.GOLD)
		for i in lives:
			draw_circle(Vector2(w - 18 - i * 18, 18), 6, Color(1, 0.4, 0.5))
		if stuck and running:
			draw_string(UiTheme.body_font(), Vector2(0, h * 0.7), "CLIC POUR LANCER", HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color(1, 1, 1, 0.8))

	func _draw_course(w: float, h: float) -> void:
		draw_rect(Rect2(0, 0, w, h), Color(0.18, 0.5, 0.22))
		draw_rect(Rect2(w * 0.14, 0, w * 0.72, h), Color(0.22, 0.22, 0.26))
		var off := fmod(dist * 6.0, 1.0)
		for k in 8:
			var y := (k - 1 + off) * h / 6.0
			for lx in [0.385, 0.615]:
				draw_rect(Rect2(w * lx - 3, y, 6, h / 14.0), Color(1, 1, 1, 0.8))
			draw_rect(Rect2(w * 0.12, y, w * 0.02, h / 12.0), Color(1, 0.2, 0.2) if k % 2 == 0 else Color.WHITE)
			draw_rect(Rect2(w * 0.86, y, w * 0.02, h / 12.0), Color(1, 0.2, 0.2) if k % 2 == 0 else Color.WHITE)
		for c in cars:
			_car(Vector2(c[0] * w, c[1] * h), c[2], w)
		var blink := crash <= 0.0 or int(crash * 10.0) % 2 == 0
		if blink:
			_car(Vector2(car * w, 0.8 * h), accent, w)
		draw_string(Hud.num_font(), Vector2(10, 28), "%d m" % int(dist * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiTheme.GOLD)
		draw_string(Hud.num_font(), Vector2(w - 110, 28), "%d s" % int(ceil(maxf(0.0, 40.0 - t))), HORIZONTAL_ALIGNMENT_RIGHT, 100, 24, Color.WHITE)

	func _car(p: Vector2, c: Color, w: float) -> void:
		var cw := w * 0.075
		draw_rect(Rect2(p.x - cw * 0.5, p.y - cw * 0.85, cw, cw * 1.7), c)
		draw_rect(Rect2(p.x - cw * 0.38, p.y - cw * 0.45, cw * 0.76, cw * 0.5), Color(0.15, 0.2, 0.3))
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				draw_rect(Rect2(p.x + sx * cw * 0.5 - 3, p.y + sy * cw * 0.55 - 6, 6, 12), Color(0.05, 0.05, 0.05))

	func _draw_danse(w: float, h: float) -> void:
		var lw := w / 4.0
		var line_y := h * 0.2
		for i in 4:
			var x := i * lw
			var f := float(flash.get(i, 0.0))
			draw_rect(Rect2(x + 6, 0, lw - 12, h), Color(LANE_COLS[i], 0.06 + f * 2.0))
			draw_string(UiTheme.display_font(), Vector2(x, line_y + 14), LANES[i], HORIZONTAL_ALIGNMENT_CENTER, lw, 40, Color(LANE_COLS[i], 0.55))
			if flash.has(i):
				flash[i] = maxf(0.0, f - get_process_delta_time())
		draw_rect(Rect2(0, line_y - 2, w, 4), Color(1, 1, 1, 0.7))
		for n in notes:
			if n[2] != 0:
				continue
			var dt: float = n[0] - t
			if dt > 2.2 or dt < -0.3:
				continue
			var y := line_y + dt * (h - line_y) / 2.0
			var x: float = float(n[1]) * lw + lw * 0.5
			draw_circle(Vector2(x, y), 20, LANE_COLS[n[1]])
			draw_string(UiTheme.display_font(), Vector2(x - lw * 0.5, y + 12), LANES[n[1]], HORIZONTAL_ALIGNMENT_CENTER, lw, 30, Color(0.05, 0.05, 0.1))
		draw_string(Hud.num_font(), Vector2(10, h - 12), "%d / %d" % [hits, notes.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UiTheme.GOLD)
		if streak > 2:
			draw_string(Hud.num_font(), Vector2(w - 170, h - 12), "x%d" % streak, HORIZONTAL_ALIGNMENT_RIGHT, 160, 26, Color(0.5, 1, 0.5))
