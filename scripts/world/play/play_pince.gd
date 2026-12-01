class_name PlayPince
extends MachinePlay

## Pince: steer the claw over a plush with the mouse (or ZQSD), click to drop it. It goes
## down, closes, comes back up (a badly centred plush slips…) and carries its catch to the
## chute. Three tries.

const TOP := 1.36
const FLOOR := 0.65
const LIM := 0.4
const HOLE := Vector2(-0.36, 0.0)

var _claw: Node3D
var _rod: Node3D
var _head: Node3D
var _prongs: Array[Node3D] = []
var _prizes: Array = []      # [node, rest]
var _c := Vector2.ZERO
var _y := TOP
var _open := 0.55
var _state := "move"
var _st := 0.0
var _caught: Node3D
var _slip := 0.0
var _tries := 0
var _won := 0
var _keys := {}
var _timer := 12.0
var _hand: Node3D


func view() -> Transform3D:
	return look(Vector3(0.05, 1.55, 1.45), Vector3(0, 1.02, 0))


func stand_point() -> Vector3:
	return Vector3(0, 0, 1.5)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 1.575, 0.87))


func board_size() -> Vector2:
	return Vector2(0.5, 0.14)


func _setup() -> void:
	_claw = machine.model.find_child("Claw", true, false) as Node3D
	_rod = _claw.find_child("Rod", true, false) as Node3D
	_head = _claw.find_child("Head", true, false) as Node3D
	for i in 3:
		_prongs.append(_claw.find_child("Prong%d" % i, true, false) as Node3D)
	var i := 0
	while true:
		var p := machine.model.find_child("Prize%d" % i, true, false) as Node3D
		if p == null:
			break
		_prizes.append([p, p.position])
		i += 1
	_hand = make_hand(true)
	add_child(_hand)
	_c = Vector2(_claw.position.x, _claw.position.z)


func hint() -> String:
	if _state != "move":
		return ""
	return "Souris ou ZQSD : déplacer la pince · [Clic] : descendre · essai %d/3 · %d s" % [_tries + 1, int(ceil(_timer))]


func board_text() -> String:
	return "ESSAI %d/3 · GAGNÉ %d" % [mini(_tries + 1, 3), _won]


func _mouse(rel: Vector2) -> void:
	if _state == "move":
		_c += Vector2(rel.x, rel.y) * 0.6
		_clamp()


func _clamp() -> void:
	_c = Vector2(clampf(_c.x, -LIM, LIM), clampf(_c.y, -LIM, LIM))


func _key(code: int, pressed: bool) -> void:
	_keys[code] = pressed


func _button(pressed: bool, which: int) -> void:
	if which == 0 and pressed and _state == "move":
		_drop()


func _drop() -> void:
	_state = "down"
	_st = 0.0
	Sfx.play("slide", 0.6, -6.0)


func _play(delta: float) -> void:
	_st += delta
	match _state:
		"move":
			var iv := Vector2.ZERO
			if _keys.get(KEY_A, false) or _keys.get(KEY_LEFT, false): iv.x -= 1
			if _keys.get(KEY_D, false) or _keys.get(KEY_RIGHT, false): iv.x += 1
			if _keys.get(KEY_W, false) or _keys.get(KEY_UP, false): iv.y -= 1
			if _keys.get(KEY_S, false) or _keys.get(KEY_DOWN, false): iv.y += 1
			_c += iv * 0.35 * delta
			_clamp()
			if phase == "play":
				_timer -= delta
				if _timer <= 0.0:
					_drop()
		"down":
			_y -= delta * 0.55
			if _y <= FLOOR + 0.2:
				_y = FLOOR + 0.2
				_state = "close"
				_st = 0.0
		"close":
			_open = lerpf(0.55, 0.08, minf(1.0, _st / 0.45))
			if _st > 0.5:
				_grab()
				_state = "up"
				_st = 0.0
		"up":
			_y = minf(TOP, _y + delta * 0.45)
			if _caught and _slip > 0.0 and _y > FLOOR + 0.45:
				_slip = 0.0
				_let_go(false)
			if _y >= TOP:
				_state = "carry" if _caught else "next"
				_st = 0.0
		"carry":
			_c = _c.move_toward(HOLE, delta * 0.4)
			if _c.distance_to(HOLE) < 0.005:
				_state = "release"
				_st = 0.0
		"release":
			_open = lerpf(0.08, 0.55, minf(1.0, _st / 0.3))
			if _st > 0.2 and _caught:
				_let_go(true)
			if _st > 0.9:
				_state = "next"
				_st = 0.0
		"next":
			_open = 0.55
			_tries += 1
			_timer = 12.0
			if _tries >= 3:
				_state = "done"
				score = mini(1000, _won * 333 + (1 if _won >= 3 else 0))
				_finish()
			else:
				_state = "move"
	if _state != "close" and _state != "release" and _state != "up" and _state != "carry":
		_open = move_toward(_open, 0.55, delta)
	_claw.position = Vector3(_c.x, TOP + 0.07, _c.y)
	var drop := TOP + 0.07 - _y
	_rod.scale = Vector3(1, maxf(0.05, drop + 0.02), 1)
	_rod.position.y = -drop * 0.5
	_head.position.y = -drop
	for k in 3:
		_prongs[k].rotation.x = _open
	if _caught:
		_caught.global_position = _head.global_position + Vector3(0, -0.13, 0)
	_claw.rotation.y = sin(t * 3.0) * 0.03 if _state == "move" else 0.0
	_hand.position = Vector3(0.18, 0.86, 0.78)
	_hand.rotation = Vector3(-1.2, 0.0, 0.0)
	_hand.position += Vector3(clampf(_c.x * 0.1, -0.04, 0.04), 0, clampf(_c.y * 0.1, -0.04, 0.04))


func _grab() -> void:
	var best: Node3D = null
	var bd := 9.0
	for p in _prizes:
		var n: Node3D = p[0]
		if not n.visible:
			continue
		var lp := to_local_m(n.global_position)
		var d := Vector2(lp.x, lp.z).distance_to(_c)
		if d < bd:
			bd = d
			best = n
	var chance := clampf(1.25 - bd / 0.085, 0.0, 0.92)
	if best and randf() < chance:
		_caught = best
		_slip = 1.0 if randf() < bd / 0.12 * 0.5 else 0.0
		Sfx.play("click", 0.8)
	else:
		Sfx.play("deny", 1.2, -10.0)


func _let_go(won: bool) -> void:
	var n := _caught
	_caught = null
	var tw := create_tween()
	if won:
		_won += 1
		tw.tween_property(n, "global_position", n.global_position + Vector3(0, -0.5, 0), 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func() -> void: n.visible = false)
		Sfx.arpeggio([0, 4, 7, 12], 0.07)
		shake(0.2)
	else:
		var lp := to_local_m(n.global_position)
		tw.tween_property(n, "global_position", to_world_m(Vector3(lp.x, FLOOR + 0.08, lp.z)), 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		Sfx.play("thud", 1.2)


func _cleanup() -> void:
	for p in _prizes:
		var n: Node3D = p[0]
		n.position = p[1]
		n.visible = true
	_claw.position = Vector3(0, TOP + 0.07, 0)
	_rod.scale = Vector3(1, 0.09, 1)
	_rod.position.y = -0.035
	_head.position.y = -0.07
