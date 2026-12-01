class_name PlayHockey
extends MachinePlay

## Air hockey against the machine's robot paddle: move your paddle with the mouse, hit the
## puck into the opposite goal. First to 3 (or the best after 60 s).

const HX := 1.0
const HZ := 0.62
const GOAL_Z := 0.24
const Y := 0.65
const MALLET_R := 0.16
const PUCK_R := 0.095
const TIME := 60.0

var _mine: Node3D
var _theirs: Node3D
var _puck: Node3D
var _rest: Array = []
var _me := Vector2(0.75, 0)
var _me_prev := Vector2(0.75, 0)
var _ai := Vector2(-0.75, 0)
var _ai_prev := Vector2(-0.75, 0)
var _p := Vector2.ZERO
var _pv := Vector2.ZERO
var _gf := 0
var _ga := 0
var _left := TIME
var _serve := 0.8
var _hand: Node3D
var _ai_speed := 1.9


func view() -> Transform3D:
	return look(Vector3(1.75, 1.6, 0.0), Vector3(-0.15, 0.55, 0.0))


func stand_point() -> Vector3:
	return Vector3(1.8, 0, 0)


func board_xform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0.07, 1.0, 0))


func board_size() -> Vector2:
	return Vector2(0.9, 0.18)


func _setup() -> void:
	_mine = machine.model.find_child("player-a", true, false) as Node3D
	_theirs = machine.model.find_child("player-b", true, false) as Node3D
	_puck = machine.model.find_child("puck", true, false) as Node3D
	for n in [_mine, _theirs, _puck]:
		_rest.append((n as Node3D).position if n else Vector3.ZERO)
	_ai_speed = 1.6 + Game.level * 0.12
	_hand = make_hand(true)
	add_child(_hand)
	_serve_puck(-1)


func _serve_puck(towards: int) -> void:
	_p = Vector2(0.25 * towards, randf_range(-0.2, 0.2))
	_pv = Vector2.ZERO
	_serve = 0.9


func hint() -> String:
	return "Souris : déplacer ton palet · marque dans le but d'en face"


func board_text() -> String:
	return "TOI %d - %d MACHINE · %d s" % [_gf, _ga, int(ceil(_left))]


func _mouse(rel: Vector2) -> void:
	# The view looks toward -X: screen right is -Z, screen up is -X.
	_me += Vector2(rel.y, -rel.x) * 1.5
	_me.x = clampf(_me.x, MALLET_R + 0.02, HX - MALLET_R)
	_me.y = clampf(_me.y, -HZ + MALLET_R, HZ - MALLET_R)


func _play(delta: float) -> void:
	if phase == "play":
		_left = maxf(0.0, _left - delta)
	var my_v := (_me - _me_prev) / maxf(delta, 0.001)
	_me_prev = _me
	# The robot: attacks the puck in its half, otherwise guards its goal.
	var want := Vector2(-HX + 0.25, clampf(_p.y * 0.6, -0.3, 0.3))
	if _p.x < 0.05:
		want = _p + Vector2(-0.12, 0)
	_ai = _ai.move_toward(want, _ai_speed * delta)
	_ai.x = clampf(_ai.x, -HX + MALLET_R, -MALLET_R - 0.02)
	_ai.y = clampf(_ai.y, -HZ + MALLET_R, HZ - MALLET_R)
	var ai_v := (_ai - _ai_prev) / maxf(delta, 0.001)
	_ai_prev = _ai
	if _serve > 0.0:
		_serve -= delta
	elif phase == "play":
		for _s in 6:
			var dt := delta / 6.0
			_p += _pv * dt
			_pv *= 1.0 - 0.15 * dt
			for m in [[_me, my_v], [_ai, ai_v]]:
				var r := disc_hit(m[0], m[1], MALLET_R, _p, _pv, PUCK_R, 0.9, 50.0, 1.0)
				if r.size() > 0:
					_p = r[2]
					_pv = r[3].limit_length(7.0)
					Sfx.play("click", 1.5, -6.0)
			if absf(_p.y) > HZ - PUCK_R:
				_p.y = signf(_p.y) * (HZ - PUCK_R)
				_pv.y = -_pv.y * 0.9
				Sfx.play("click", 1.1, -12.0)
			if absf(_p.x) > HX - PUCK_R:
				if absf(_p.y) < GOAL_Z:
					_goal(_p.x < 0.0)
					break
				_p.x = signf(_p.x) * (HX - PUCK_R)
				_pv.x = -_pv.x * 0.9
				Sfx.play("click", 1.1, -12.0)
	_place(_mine, _me, Y)
	_place(_theirs, _ai, Y)
	_place(_puck, _p, Y)
	_hand.position = Vector3(_me.x + 0.02, Y + 0.12, _me.y)
	_hand.rotation = Vector3(-0.9, PI / 2, 0)
	if phase == "play" and (_gf >= 3 or _ga >= 3 or (_left <= 0.0 and _gf != _ga) or _left < -10.0):
		_end()
	elif phase == "play" and _left <= 0.0 and _gf == _ga:
		_left = 0.0


func _place(n: Node3D, p: Vector2, y: float) -> void:
	if n:
		n.global_position = to_world_m(Vector3(p.x, y, p.y))


func _goal(mine: bool) -> void:
	if mine:
		_gf += 1
		Sfx.arpeggio([0, 4, 7], 0.06)
		shake(0.3)
	else:
		_ga += 1
		Sfx.play("deny", 0.8)
	_serve_puck(1 if mine else -1)


func _end() -> void:
	if _gf > _ga:
		score = 700 + (3 - _ga) * 100 - (0 if _gf >= 3 else 50)
	else:
		score = _gf * 180 + 40
	_finish()


func _cleanup() -> void:
	var nodes := [_mine, _theirs, _puck]
	for i in 3:
		if nodes[i]:
			(nodes[i] as Node3D).position = _rest[i]
