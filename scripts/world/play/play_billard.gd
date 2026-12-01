class_name PlayBillard
extends MachinePlay

## Billard: three shots to pocket as many balls as possible. Turn around the white ball
## with the mouse, hold the click to pull the cue back, release to strike. Real rolling,
## bouncing on the cushions and clacking balls; pocketing the white costs points.

const R := 0.045
const Y := 0.92 + R
const HX := 1.1
const HZ := 0.6
const POCKETS := [Vector2(-1.11, -0.61), Vector2(0, -0.63), Vector2(1.11, -0.61), Vector2(-1.11, 0.61), Vector2(0, 0.63), Vector2(1.11, 0.61)]

var _balls: Array = []      # [node, rest, pos, vel, in]
var _cue: Node3D
var _static_cue: Node3D
var _aim := 0.0
var _hold := -1.0
var _strike := -1.0
var _shots := 0
var _moving := false
var _potted := 0
var _scratch := 0
var _over := 0.0
var _hands: Array[Node3D] = []


func view() -> Transform3D:
	var white: Vector2 = _balls[0][2] if _balls.size() > 0 else Vector2.ZERO
	var d := Vector2(cos(_aim), sin(_aim))
	var behind := Vector3(white.x - d.x * 0.85, 1.38, white.y - d.y * 0.85)
	var aim_t := look(behind, Vector3(white.x + d.x * 0.7, Y - 0.1, white.y + d.y * 0.7))
	var top := look(Vector3(0, 2.6, 1.35), Vector3(0, 0.9, 0.05))
	return aim_t.interpolate_with(top, smoothstep(0.0, 1.0, _over))


func stand_point() -> Vector3:
	return Vector3(-1.5, 0, 0.9)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 2.6, 0.21))


func board_size() -> Vector2:
	return Vector2(1.3, 0.14)


func _setup() -> void:
	for i in 9:
		var b := machine.model.find_child("Ball%d" % i, true, false) as Node3D
		if b:
			_balls.append([b, b.position, Vector2(b.position.x, b.position.z), Vector2.ZERO, false])
	_static_cue = machine.model.find_child("Cue", true, false) as Node3D
	if _static_cue:
		_static_cue.visible = false
	_cue = Node3D.new()
	add_child(_cue)
	var stick := Geo.cyl(_cue, 0.007, 1.45, Vector3(0, 0, 0.73), mat(Color(0.85, 0.68, 0.42), 0.5), Vector3(PI / 2, 0, 0), 0.0)
	(stick.mesh as CylinderMesh).top_radius = 0.016
	(stick.mesh as CylinderMesh).bottom_radius = 0.006
	Geo.cyl(_cue, 0.0165, 0.4, Vector3(0, 0, 1.25), mat(Color(0.12, 0.08, 0.06), 0.5), Vector3(PI / 2, 0, 0))
	Geo.cyl(_cue, 0.0065, 0.01, Vector3(0, 0, 0.003), mat(Color(0.3, 0.5, 0.9)), Vector3(PI / 2, 0, 0))
	for r in [true, false]:
		var h := make_hand(r)
		_cue.add_child(h)
		_hands.append(h)
	_hands[0].position = Vector3(0.03, 0.02, 1.25)
	_hands[0].rotation = Vector3(0, 0, 1.4)
	_hands[1].position = Vector3(-0.02, -0.02, 0.3)
	_hands[1].rotation = Vector3(0, PI, 0)
	if _balls.size() > 0:
		var w: Vector2 = _balls[0][2]
		var target := Vector2(0.4, 0.0)
		_aim = (target - w).angle()


func hint() -> String:
	if _moving:
		return ""
	return "Souris : tourner autour de la blanche · maintiens [Clic] pour reculer la queue, lâche pour frapper · coup %d/3" % (_shots + 1)


func board_text() -> String:
	return "COUP %d/3 · BILLES %d" % [mini(_shots + 1, 3), _potted]


func _mouse(rel: Vector2) -> void:
	if _moving or _strike >= 0.0:
		return
	_aim += rel.x * (0.12 if _hold >= 0.0 else 0.5)


func _button(pressed: bool, which: int) -> void:
	if which != 0 or _moving or _strike >= 0.0:
		return
	if pressed and _hold < 0.0:
		_hold = 0.0
	elif not pressed and _hold >= 0.0:
		_strike = 0.0


func _pull() -> float:
	return 0.5 - 0.5 * cos(clampf(_hold, 0.0, 99.0) * 2.2)


func _play(delta: float) -> void:
	if _balls.is_empty():
		return
	var white: Vector2 = _balls[0][2]
	var d := Vector2(cos(_aim), sin(_aim))
	var back := 0.0
	if _hold >= 0.0 and _strike < 0.0:
		_hold += delta
		back = _pull() * 0.28
	if _strike >= 0.0:
		_strike += delta
		var power := _pull()
		back = lerpf(power * 0.28, -0.02, minf(1.0, _strike / 0.07))
		if _strike >= 0.07 and not _moving:
			_balls[0][3] = d * (0.4 + power * 3.6)
			_moving = true
			_shots += 1
			_hold = -1.0
			Sfx.play("click", 1.4, 2.0)
	_cue.visible = not _moving or _strike < 0.4
	var tip := Vector3(white.x - d.x * (R + 0.01 + back), Y + 0.01, white.y - d.y * (R + 0.01 + back))
	_cue.position = tip
	_cue.basis = Basis.looking_at(Vector3(d.x, -0.08, d.y), Vector3.UP)
	_over = move_toward(_over, 1.0 if _moving else 0.0, delta * 1.5)
	if _moving:
		for _s in 6:
			_step(delta / 6.0)
		var still := true
		for b in _balls:
			if not b[4] and (b[3] as Vector2).length() > 0.01:
				still = false
		if still and _strike > 0.5:
			_moving = false
			_strike = -1.0
			for b in _balls:
				b[3] = Vector2.ZERO
			if _balls[0][4]:
				# The white went in: back on the spot.
				_balls[0][4] = false
				_balls[0][2] = Vector2(-0.6, 0)
				(_balls[0][0] as Node3D).visible = true
			if _shots >= 3 or _all_in():
				score = clampi(_potted * 300 - _scratch * 150 + (100 if _potted >= 3 else 0), 0, 1000)
				_finish()
	for b in _balls:
		var node: Node3D = b[0]
		var p: Vector2 = b[2]
		if not b[4]:
			node.position = Vector3(p.x, Y, p.y)


func _all_in() -> bool:
	for i in range(1, _balls.size()):
		if not _balls[i][4]:
			return false
	return true


func _step(dt: float) -> void:
	for b in _balls:
		if b[4]:
			continue
		var v: Vector2 = b[3]
		var sp := v.length()
		if sp > 0.0:
			v = v * maxf(0.0, sp - 0.45 * dt) / sp
		var p: Vector2 = b[2] + v * dt
		if absf(p.x) > HX - R:
			p.x = signf(p.x) * (HX - R)
			v.x = -v.x * 0.8
			Sfx.play("thud", 1.8, -14.0)
		if absf(p.y) > HZ - R:
			p.y = signf(p.y) * (HZ - R)
			v.y = -v.y * 0.8
			Sfx.play("thud", 1.8, -14.0)
		b[2] = p
		b[3] = v
		for pk: Vector2 in POCKETS:
			if p.distance_to(pk) < 0.075:
				_pot(b)
				break
	for i in _balls.size():
		var a: Array = _balls[i]
		if a[4]:
			continue
		for j in range(i + 1, _balls.size()):
			var b: Array = _balls[j]
			if b[4]:
				continue
			var r := disc_hit(a[2], a[3], R, b[2], b[3], R, 0.95)
			if r.size() > 0:
				var rel := ((a[3] as Vector2) - (b[3] as Vector2)).length()
				a[2] = r[0]
				a[3] = r[1]
				b[2] = r[2]
				b[3] = r[3]
				if rel > 0.15:
					Sfx.play("click", 2.0, -16.0 + minf(rel, 3.0) * 5.0)


func _pot(b: Array) -> void:
	b[4] = true
	b[3] = Vector2.ZERO
	var node: Node3D = b[0]
	var tw := create_tween()
	tw.tween_property(node, "position:y", Y - 0.15, 0.2)
	tw.tween_callback(func() -> void: node.visible = false)
	Sfx.play("thud", 0.8)
	if b == _balls[0]:
		_scratch += 1
		Sfx.play("deny", 1.0, -6.0)
	else:
		_potted += 1
		Sfx.play("coin", 1.2 + _potted * 0.1)


func _cleanup() -> void:
	for b in _balls:
		var node: Node3D = b[0]
		node.position = b[1]
		node.visible = true
	if _static_cue:
		_static_cue.visible = true
