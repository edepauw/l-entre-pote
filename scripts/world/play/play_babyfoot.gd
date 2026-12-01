class_name PlayBabyfoot
extends MachinePlay

## Baby-foot, red against the blue robot: the mouse slides your four rods, the click makes
## your players kick. First to 3 goals (or the best after 60 s).

const FIELD_X := 0.58
const FIELD_Z := 0.33
const GOAL_Z := 0.1
const BALL_R := 0.02
const Y := 0.96 + BALL_R
const RED := [0, 1, 3, 5]
const BLUE := [2, 4, 6, 7]
const SLIDE := 0.11

var _rods: Array[Node3D] = []
var _rod_x: Array[float] = []
var _offset := 0.0
var _ai_off := 0.0
var _kick := 0.0
var _ai_kick := 0.0
var _ball: Node3D
var _p := Vector2.ZERO
var _v := Vector2.ZERO
var _gf := 0
var _ga := 0
var _left := 60.0
var _serve := 0.8
var _hands: Array[Node3D] = []


func view() -> Transform3D:
	return look(Vector3(0.0, 1.78, 1.3), Vector3(0.0, 0.9, -0.05))


func stand_point() -> Vector3:
	return Vector3(0, 0, 1.3)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 1.22, -0.6))


func board_size() -> Vector2:
	return Vector2(0.8, 0.24)


func _setup() -> void:
	for i in 8:
		var r := machine.model.find_child("Rod%d" % i, true, false) as Node3D
		_rods.append(r)
		_rod_x.append(r.position.x if r else -0.52 + i * 0.15)
	_ball = Geo.sphere(self, BALL_R, Vector3(0, Y, 0), mat(Color(0.97, 0.97, 0.92), 0.4))
	for k in 2:
		var h := make_hand(k == 0)
		add_child(h)
		_hands.append(h)
	_serve_ball()


func _serve_ball() -> void:
	_p = Vector2(0, 0)
	_v = Vector2(randf_range(-0.3, 0.3), randf_range(-0.6, 0.6))
	_serve = 0.9


func hint() -> String:
	return "Souris haut/bas : glisser tes barres rouges · [Clic] : frapper"


func board_text() -> String:
	return "ROUGE %d - %d BLEU · %d s" % [_gf, _ga, int(ceil(_left))]


func _mouse(rel: Vector2) -> void:
	_offset = clampf(_offset + rel.y * 0.5, -SLIDE, SLIDE)


func _button(pressed: bool, which: int) -> void:
	if which == 0 and pressed and _kick <= 0.0:
		_kick = 0.25
		Sfx.play("slide", 1.8, -10.0)


## Figures of a rod (x, z) given its slide.
func _figures(i: int) -> Array[Vector2]:
	var off := _offset if i in RED else _ai_off
	var out: Array[Vector2] = []
	for k in 3:
		out.append(Vector2(_rod_x[i], -0.22 + k * 0.22 + off))
	return out


func _play(delta: float) -> void:
	if phase == "play":
		_left = maxf(0.0, _left - delta)
	_kick = maxf(0.0, _kick - delta)
	_ai_kick = maxf(0.0, _ai_kick - delta)
	# The blue robot follows the ball and kicks when it is close.
	_ai_off = move_toward(_ai_off, clampf(_p.y - _nearest_figure_base(), -SLIDE, SLIDE), (0.35 + Game.level * 0.03) * delta)
	if _serve > 0.0:
		_serve -= delta
	elif phase == "play":
		for _s in 6:
			_step(delta / 6.0)
	# Rods slide and spin.
	for i in 8:
		if _rods[i] == null:
			continue
		var red := i in RED
		var k := (_kick if red else _ai_kick) / 0.25
		_rods[i].position.z = _offset if red else _ai_off
		_rods[i].rotation.z = sin(k * PI) * (-1.4 if red else 1.4)
	_ball.position = Vector3(_p.x, Y, _p.y)
	_ball.rotate_z(-_v.x * delta / BALL_R)
	for k in 2:
		var rod: int = RED[1 + k * 2]
		_hands[k].position = Vector3(_rod_x[rod], 1.02, 0.8 + _offset)
		_hands[k].rotation = Vector3(-PI / 2, 0, PI / 2 + sin(_kick / 0.25 * PI) * 1.2)
	if phase == "play" and (_gf >= 3 or _ga >= 3 or (_left <= 0.0 and _gf != _ga) or _left < -10.0):
		_end()


func _nearest_figure_base() -> float:
	var best := 0.0
	var bd := 9.0
	for k in 3:
		var z := -0.22 + k * 0.22
		if absf(_p.y - z) < bd:
			bd = absf(_p.y - z)
			best = z
	return best


func _step(dt: float) -> void:
	_p += _v * dt
	_v *= 1.0 - 0.35 * dt
	if absf(_p.y) > FIELD_Z - BALL_R:
		_p.y = signf(_p.y) * (FIELD_Z - BALL_R)
		_v.y = -_v.y * 0.8
		Sfx.play("click", 1.6, -16.0)
	if absf(_p.x) > FIELD_X - BALL_R:
		if absf(_p.y) < GOAL_Z:
			_goal(_p.x > 0.0)
			return
		_p.x = signf(_p.x) * (FIELD_X - BALL_R)
		_v.x = -_v.x * 0.8
		Sfx.play("click", 1.6, -16.0)
	for i in 8:
		var red := i in RED
		var kicking := (_kick if red else _ai_kick) > 0.08
		for f in _figures(i):
			var d := _p - f
			if absf(d.x) < 0.025 + BALL_R and absf(d.y) < 0.03 + BALL_R:
				var dir := 1.0 if red else -1.0
				if kicking:
					_v = Vector2(dir * randf_range(2.2, 3.0), d.y * 18.0 + randf_range(-0.4, 0.4))
					Sfx.play("thud", 1.7, -4.0)
				else:
					# Blocked: bounces off the figure.
					_v.x = -_v.x * 0.6
					if absf(_v.x) < 0.2:
						_v.x = dir * 0.3
					Sfx.play("click", 1.3, -12.0)
				_p.x = f.x + signf(d.x if absf(d.x) > 0.001 else dir) * (0.026 + BALL_R)
				if not red and not kicking and _ai_kick <= 0.0 and randf() < 0.6:
					_ai_kick = 0.25
	# The robot kicks when the ball rests in front of one of its figures.
	if _ai_kick <= 0.0:
		for i in BLUE:
			for f in _figures(i):
				if absf(_p.x - f.x) < 0.06 and absf(_p.y - f.y) < 0.04 and _p.x < f.x + 0.01 and randf() < 0.05:
					_ai_kick = 0.25


func _goal(mine: bool) -> void:
	if mine:
		_gf += 1
		Sfx.arpeggio([0, 4, 7], 0.06)
		shake(0.3)
	else:
		_ga += 1
		Sfx.play("deny", 0.8)
	_serve_ball()


func _end() -> void:
	if _gf > _ga:
		score = 700 + (3 - _ga) * 100 - (0 if _gf >= 3 else 50)
	else:
		score = _gf * 180 + 40
	_finish()


func _cleanup() -> void:
	for i in 8:
		if _rods[i]:
			_rods[i].position.z = 0.0
			_rods[i].rotation = Vector3.ZERO
