class_name PlayFlipper
extends MachinePlay

## Flipper: a real ball on the machine's sloped playfield. Left click (or Q) for the left
## flipper, right click (or D) for the right one. Bumpers score; three balls.

const ORIGIN := Vector3(0, 1.0, 0.03)
const HU := 0.36
const TOP := -0.52
const DRAIN := 0.62
const BALL_R := 0.022
const FLIP_LEN := 0.15
const PIVOTS := [Vector2(-0.16, 0.47), Vector2(0.16, 0.47)]
const BUMPERS := [Vector2(-0.12, -0.2), Vector2(0.12, -0.2), Vector2(0.0, -0.36), Vector2(0.0, -0.06)]
const BUMPER_R := 0.04
const REST := 0.5
const UP := -0.45

var _x := Vector3.RIGHT
var _v := Vector3.BACK
var _n := Vector3.UP
var _ball: Node3D
var _p := Vector2.ZERO
var _vel := Vector2.ZERO
var _flip := [REST, REST]
var _flip_w := [0.0, 0.0]
var _held := [false, false]
var _flippers: Array[Node3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _bumper_flash: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _points := 0
var _ball_n := 1
var _launch := 0.8
var _dead := false


func view() -> Transform3D:
	return look(Vector3(0, 1.66, 1.12), Vector3(0, 1.0, -0.05))


func stand_point() -> Vector3:
	return Vector3(0, 0, 1.1)


func board_xform() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 1.36, -0.31))


func board_size() -> Vector2:
	return Vector2(0.7, 0.2)


func _at(u: float, v: float, h := 0.0) -> Vector3:
	return ORIGIN + _x * u + _v * v + _n * h


func _setup() -> void:
	_v = Vector3(0, -0.16, 1).normalized()
	_n = _v.cross(_x).normalized()
	var basis := Basis(_x, _n, _v)
	# Our playfield over the machine's glass: dark board, lanes, bumpers, flippers.
	var field := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(HU * 2 + 0.04, 0.01, DRAIN - TOP + 0.04)
	field.mesh = q
	field.material_override = mat(Color(0.12, 0.08, 0.3), 0.5)
	field.transform = Transform3D(basis, _at(0, (TOP + DRAIN) * 0.5, 0.0))
	add_child(field)
	for s in [-1.0, 1.0]:
		var wall := Geo.box(self, Vector3(0.015, 0.03, DRAIN - TOP), Vector3.ZERO, mat(Color(0.85, 0.85, 0.9), 0.3, 0.7))
		wall.transform = Transform3D(basis, _at(s * (HU + 0.008), (TOP + DRAIN) * 0.5, 0.015))
		var guide := Geo.box(self, Vector3(0.012, 0.025, 0.24), Vector3.ZERO, mat(Color(0.85, 0.85, 0.9), 0.3, 0.7))
		guide.transform = Transform3D(basis * Basis(Vector3.UP, -s * PI / 4), _at(s * 0.275, 0.385, 0.012))
	var top := Geo.box(self, Vector3(HU * 2, 0.03, 0.015), Vector3.ZERO, mat(Color(0.85, 0.85, 0.9), 0.3, 0.7))
	top.transform = Transform3D(basis, _at(0, TOP - 0.008, 0.015))
	for i in BUMPERS.size():
		var b: Vector2 = BUMPERS[i]
		var c: Color = [Color(1.0, 0.3, 0.5), Color(0.3, 0.8, 1.0), Color(1.0, 0.8, 0.2), Color(0.5, 1.0, 0.4)][i]
		var m := Geo.std(c * 0.6, 0.4, 0.0, c, 0.6)
		_bumper_mats.append(m)
		var cy := Geo.cyl(self, BUMPER_R, 0.035, Vector3.ZERO, m)
		cy.transform = Transform3D(basis, _at(b.x, b.y, 0.02))
		var cap := Geo.cyl(self, BUMPER_R * 0.7, 0.012, Vector3.ZERO, mat(Color(1, 1, 1), 0.3))
		cap.transform = Transform3D(basis, _at(b.x, b.y, 0.042))
	for i in 2:
		var f := Node3D.new()
		add_child(f)
		var arm := Geo.box(f, Vector3(FLIP_LEN, 0.025, 0.026), Vector3(FLIP_LEN * 0.5 * (1 if i == 0 else -1), 0, 0), mat(Color(1, 1, 1), 0.3))
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Geo.cyl(f, 0.016, 0.03, Vector3.ZERO, mat(Color(1.0, 0.3, 0.3), 0.4))
		_flippers.append(f)
	_ball = Geo.sphere(self, BALL_R, Vector3.ZERO, mat(Color(0.9, 0.9, 0.95), 0.08, 1.0))
	_new_ball()


func _new_ball() -> void:
	_p = Vector2(0.3, 0.42)
	_vel = Vector2.ZERO
	_launch = 0.9
	_dead = false


func hint() -> String:
	return "[Clic gauche] / Q : flipper gauche · [Clic droit] / D : flipper droit · bille %d/3" % _ball_n


func board_text() -> String:
	return "%d PTS · BILLE %d/3" % [_points, _ball_n]


func _button(pressed: bool, which: int) -> void:
	_set_flip(which, pressed)


func _key(code: int, pressed: bool) -> void:
	match code:
		KEY_A, KEY_Q, KEY_LEFT, KEY_SHIFT:
			_set_flip(0, pressed)
		KEY_D, KEY_RIGHT, KEY_P:
			_set_flip(1, pressed)


func _set_flip(i: int, on: bool) -> void:
	if on and not _held[i]:
		Sfx.play("click", 0.9, -6.0)
	_held[i] = on


func _play(delta: float) -> void:
	for i in 2:
		var target: float = UP if _held[i] else REST
		var before: float = _flip[i]
		_flip[i] = move_toward(_flip[i], target, delta * 22.0)
		_flip_w[i] = (_flip[i] - before) / maxf(delta, 0.001)
		var side := 1.0 if i == 0 else -1.0
		var piv: Vector2 = PIVOTS[i]
		_flippers[i].transform = Transform3D(Basis(_x, _n, _v) * Basis(Vector3.UP, -side * _flip[i]), _at(piv.x, piv.y, 0.02))
	for i in 4:
		_bumper_flash[i] = maxf(0.0, _bumper_flash[i] - delta * 4.0)
		_bumper_mats[i].emission_energy_multiplier = 0.6 + _bumper_flash[i] * 4.0
	if _launch > 0.0:
		_launch -= delta
		if _launch <= 0.0:
			_vel = Vector2(-0.25, -2.6)
			Sfx.play("slide", 1.4)
	elif not _dead and phase == "play":
		for _s in 8:
			_step(delta / 8.0)
	_ball.position = _at(_p.x, _p.y, BALL_R + 0.005)
	if _dead:
		_launch = 0.0


func _flip_tip(i: int) -> Vector2:
	var side := 1.0 if i == 0 else -1.0
	var a: float = _flip[i]
	return PIVOTS[i] + Vector2(side * cos(a), sin(a)) * FLIP_LEN


func _step(dt: float) -> void:
	_vel.y += 2.4 * dt
	_vel = _vel.limit_length(4.0)
	_p += _vel * dt
	if absf(_p.x) > HU - BALL_R:
		_p.x = signf(_p.x) * (HU - BALL_R)
		_vel.x = -_vel.x * 0.6
	if _p.y < TOP + BALL_R:
		_p.y = TOP + BALL_R
		_vel.y = -_vel.y * 0.6
	# Guides funnel the ball to the flippers.
	for s in [-1.0, 1.0]:
		var a := Vector2(s * HU, 0.3)
		var b := Vector2(s * 0.19, 0.47)
		_segment(a, b, Vector2.ZERO, 0.5)
	for i in 2:
		var piv: Vector2 = PIVOTS[i]
		var tip := _flip_tip(i)
		var c := Geometry2D.get_closest_point_to_segment(_p, piv, tip)
		var side := 1.0 if i == 0 else -1.0
		# Surface speed of the flipper where the ball touches it.
		var arm := c - piv
		var surf := Vector2(-arm.y, arm.x) * float(_flip_w[i]) * side
		_segment(piv, tip, surf, 0.35)
	for i in BUMPERS.size():
		var bp: Vector2 = BUMPERS[i]
		var d := _p - bp
		if d.length() < BALL_R + BUMPER_R:
			var n := d.normalized()
			_p = bp + n * (BALL_R + BUMPER_R)
			_vel = _vel - 2.0 * _vel.dot(n) * n
			_vel += n * 1.1
			_points += 100
			_bumper_flash[i] = 1.0
			Sfx.play("blip", 1.0 + i * 0.15, -4.0)
	if _p.y > DRAIN:
		_dead = true
		Sfx.play("deny", 0.7)
		_ball_n += 1
		if _ball_n > 3:
			_ball_n = 3
			score = mini(1000, _points / 6)
			_finish()
		else:
			_new_ball()


## Ball against a segment moving at `surf` (flippers); returns nothing, edits the ball.
func _segment(a: Vector2, b: Vector2, surf: Vector2, rest: float) -> void:
	var c := Geometry2D.get_closest_point_to_segment(_p, a, b)
	var d := _p - c
	var dist := d.length()
	if dist >= BALL_R + 0.012 or dist < 0.0001:
		return
	var n := d / dist
	_p = c + n * (BALL_R + 0.012)
	var rel := _vel - surf
	var vn := rel.dot(n)
	if vn < 0.0:
		rel -= (1.0 + rest) * vn * n
		_vel = rel + surf
		if surf.length() > 0.5:
			Sfx.play("thud", 1.6, -8.0)
