class_name PlayBasket
extends MachinePlay

## Panier: 30 seconds to sink as many balls as possible in the machine's hoop. Aim with
## the mouse, hold the click to charge the throw, release. Balls bounce off the rim and
## the board, roll back down the ramp.

const HOOP := Vector3(0, 1.86, -0.4)
const RIM_R := 0.3
const BALL_R := 0.15
const EYE := Vector3(0, 1.62, 1.8)
const BOARD_Z := -0.76
const TIME := 30.0
const GOAL := 11

var _aim := Vector2.ZERO
var _hold := -1.0
var _balls: Array = []      # [node, pos, vel, scored, life]
var _baskets := 0
var _left := TIME
var _hand_ball: Node3D
var _hands: Array[Node3D] = []
var _model_ball: Node3D
var _cool := 0.0


func view() -> Transform3D:
	var base := look(EYE, HOOP + Vector3(0, 0.05, 0))
	base.basis = base.basis * Basis(Vector3.UP, -_aim.x) * Basis(Vector3.RIGHT, -_aim.y)
	return base


func stand_point() -> Vector3:
	return Vector3(0, 0, 1.8)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 2.2, -0.76))


func board_size() -> Vector2:
	return Vector2(0.75, 0.22)


func _setup() -> void:
	_model_ball = machine.model.find_child("ball", true, false) as Node3D
	if _model_ball:
		_model_ball.visible = false
	for r in [true, false]:
		var h := make_hand(r)
		cam.add_child(h)
		h.position = Vector3(0.1 if r else -0.1, -0.19, -0.32)
		h.rotation = Vector3(0.3, 0.6 if r else -0.6, 1.3 if r else -1.3)
		_hands.append(h)
	_hand_ball = _ball_mesh()
	cam.add_child(_hand_ball)


func _ball_mesh() -> Node3D:
	var b := Geo.sphere(self, BALL_R, Vector3.ZERO, mat(Color(1.0, 0.5, 0.15), 0.6))
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line := mat(Color(0.15, 0.08, 0.05))
	Geo.cyl(b, BALL_R * 1.01, 0.008, Vector3.ZERO, line)
	Geo.cyl(b, BALL_R * 1.01, 0.008, Vector3.ZERO, line, Vector3(PI / 2, 0, 0))
	remove_child(b)
	return b


func hint() -> String:
	return "Souris : viser · maintiens [Clic] pour doser la force, lâche pour tirer"


func board_text() -> String:
	return "PANIERS %d · %d s" % [_baskets, int(ceil(_left))]


func _mouse(rel: Vector2) -> void:
	_aim += rel * 0.4
	_aim = Vector2(clampf(_aim.x, -0.35, 0.35), clampf(_aim.y, -0.25, 0.3))


func _button(pressed: bool, which: int) -> void:
	if which != 0:
		return
	if pressed and _hold < 0.0 and _cool <= 0.0 and _left > 0.0:
		_hold = 0.0
	elif not pressed and _hold >= 0.0:
		_throw()


func _power() -> float:
	return clampf(_hold / 0.9, 0.0, 1.0)


func _play(delta: float) -> void:
	if phase == "play":
		_left = maxf(0.0, _left - delta)
	_cool -= delta
	if _hold >= 0.0:
		_hold += delta
	var p := _power() if _hold >= 0.0 else 0.0
	_hand_ball.visible = _cool <= 0.0 and _left > 0.0
	_hand_ball.position = Vector3(0, -0.2 - p * 0.05, -0.5 + p * 0.08)
	_hands[0].position = _hand_ball.position + Vector3(0.13, -0.02, 0.04)
	_hands[1].position = _hand_ball.position + Vector3(-0.13, -0.02, 0.04)
	for b in _balls:
		_step_ball(b, delta)
	for i in range(_balls.size() - 1, -1, -1):
		if _balls[i][4] <= 0.0:
			(_balls[i][0] as Node3D).queue_free()
			_balls.remove_at(i)
	if phase == "play" and _left <= 0.0 and _balls.is_empty():
		score = mini(1000, int(round(1000.0 * float(_baskets) / GOAL)))
		_finish()


func _throw() -> void:
	var power := _power()
	_hold = -1.0
	_cool = 0.45
	var ct := machine.global_transform.affine_inverse() * cam.global_transform
	var dir := -ct.basis.z
	dir = (dir + Vector3(0, 0.95, 0)).normalized()
	var start := to_local_m(_hand_ball.global_position)
	var node := _ball_mesh()
	add_child(node)
	node.position = start
	_balls.append([node, start, dir * (3.2 + power * 3.4), false, 6.0])
	Sfx.play("slide", 1.2, -8.0)


func _ramp_y(z: float) -> float:
	return 0.45 + clampf(0.65 - z, 0.0, 1.45) * 0.39


func _step_ball(b: Array, delta: float) -> void:
	var node: Node3D = b[0]
	var pos: Vector3 = b[1]
	var vel: Vector3 = b[2]
	b[4] = float(b[4]) - delta
	for _i in 4:
		var dt := delta / 4.0
		vel.y -= 9.8 * dt
		var prev := pos
		pos += vel * dt
		# Rim: a ring of radius RIM_R around the hoop centre.
		var flat := Vector2(pos.x - HOOP.x, pos.z - HOOP.z)
		var fl := flat.length()
		var ring := Vector3(HOOP.x, HOOP.y, HOOP.z)
		if fl > 0.001:
			ring += Vector3(flat.x, 0, flat.y) / fl * RIM_R
		var to_ball := pos - ring
		var dist := to_ball.length()
		if dist < BALL_R + 0.02 and dist > 0.0001:
			var n := to_ball / dist
			pos = ring + n * (BALL_R + 0.02)
			var vn := vel.dot(n)
			if vn < 0.0:
				vel -= n * vn * 1.6
				vel *= 0.85
				Sfx.play("click", 0.6, -6.0)
		# Backboard.
		if pos.z - BALL_R < BOARD_Z and pos.y > 1.2 and vel.z < 0.0:
			pos.z = BOARD_Z + BALL_R
			vel.z = -vel.z * 0.6
			Sfx.play("thud", 1.4, -8.0)
		# Through the hoop, going down.
		if not b[3] and prev.y >= HOOP.y and pos.y < HOOP.y and fl < RIM_R - BALL_R * 0.4:
			b[3] = true
			_baskets += 1
			Sfx.play("coin", 1.0 + _baskets * 0.04)
			shake(0.15)
			vel = Vector3(vel.x * 0.2, minf(vel.y, -1.0), vel.z * 0.2)
		# Inside the bucket the ball is held by the net.
		if b[3] and pos.y < HOOP.y and pos.y > HOOP.y - 0.5:
			var f := Vector2(pos.x - HOOP.x, pos.z - HOOP.z)
			if f.length() > RIM_R - BALL_R:
				f = f.normalized() * (RIM_R - BALL_R)
				pos.x = HOOP.x + f.x
				pos.z = HOOP.z + f.y
				vel.x *= 0.5
				vel.z *= 0.5
		# The ramp brings the balls back to the front.
		var ry := _ramp_y(pos.z) + BALL_R
		if pos.y < ry and absf(pos.x) < 0.7 and pos.z < 0.9 and pos.z > -0.8:
			pos.y = ry
			if vel.y < 0.0:
				vel.y = -vel.y * 0.35
			vel.z += 2.6 * dt
			vel.x *= 0.98
		if pos.y < BALL_R:
			pos.y = BALL_R
			vel.y = absf(vel.y) * 0.4
			vel *= 0.9
	if pos.z > 0.95 or pos.y < 0.2:
		b[4] = minf(float(b[4]), 0.0)
	b[1] = pos
	b[2] = vel
	node.position = pos
	node.rotate_x(vel.z * delta * 6.0)


func _cleanup() -> void:
	if _model_ball:
		_model_ball.visible = true
