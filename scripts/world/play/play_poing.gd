class_name PlayPoing
extends MachinePlay

## Coup de poing, played like the real thing:
## - hold [Clic] to draw the fist back (the longer you hold, the more the glove shakes);
## - throw the punch by pushing the mouse forward (up) in one sharp move: the speed of
##   that move is the strength;
## - the light columns run up and down fast: the higher they are when the fist lands,
##   the more the machine counts. Only a fast thrust on the very top gets near 999.
## Three punches, the best one counts, on the machine's own display.

const FIST_REST := Vector3(0.2, -0.25, -0.55)
const FIST_BACK := Vector3(0.23, -0.31, -0.42)
## Mouse speed (in look units per second) where a thrust starts, and full strength.
const THRUST_MIN := 1.4
const THRUST_FULL := 9.5

var _lamp_mats: Array[StandardMaterial3D] = []
var _level := 0.0
var _phase := 0.0
var _speed := 1.9
var _tries: Array[int] = []
var _fist: Node3D
var _armed := -1.0          # seconds the fist has been drawn back, -1 when not
var _punch := -1.0
var _power := 0.0
var _hit_level := 0.0
var _hit_done := false
var _up := 0.0              # mouse push since last frame
var _samples: Array = []    # [time, push] over the last tenth of a second
var _peak := 0.0
var _pad: Node3D
var _pad_swing := 0.0
var _pad_vel := 0.0
var _display: Label3D
var _shown := 0.0
var _target := 0
var _end_t := -1.0
var _tremble := Vector3.ZERO


func view() -> Transform3D:
	return look(Vector3(-0.12, 1.6, 2.25), Vector3(0, 1.38, 0.0))


func stand_point() -> Vector3:
	return Vector3(0, 0, 2.2)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 0.2, 0.26))


func board_size() -> Vector2:
	return Vector2(0.62, 0.13)


func _setup() -> void:
	var lamps := machine.model.find_child("Lamps", true, false)
	if lamps:
		for i in 12:
			var lb := lamps.get_node_or_null("L%d_0" % i) as MeshInstance3D
			if lb:
				_lamp_mats.append(lb.material_override as StandardMaterial3D)
	_fist = make_glove()
	cam.add_child(_fist)
	_fist.position = FIST_REST
	_fist.rotation = Vector3(0.1, 0.25, 0)
	_pad = machine.model.find_child("Pad", true, false) as Node3D
	_display = machine.model.find_child("Score", true, false) as Label3D
	if _display:
		_display.text = "000"
	_phase = randf() * TAU


func hint() -> String:
	if _armed >= 0.0:
		return "Pousse la souris vers l'avant d'un coup sec pour frapper"
	return "Maintiens [Clic] pour armer le poing · coup %d/3" % mini(_tries.size() + 1, 3)


func board_text() -> String:
	return "COUP %d/3 · MEILLEUR %d" % [mini(_tries.size() + 1, 3), _tries.max() if _tries.size() > 0 else 0]


func _mouse(rel: Vector2) -> void:
	_up += -rel.y


func _button(pressed: bool, which: int) -> void:
	if which != 0 or _punch >= 0.0 or _tries.size() >= 3:
		return
	if pressed:
		_armed = 0.0
		_peak = 0.0
	elif _armed >= 0.0:
		# Let go without a thrust: the fist drops back, no punch.
		_armed = -1.0


func _play(delta: float) -> void:
	# The columns: a quick run up and a brief stay at the top, at an uneven pace.
	if _punch < 0.0 and _tries.size() < 3:
		_phase += delta * _speed * (1.0 + 0.35 * sin(t * 1.7))
		_level = pow(0.5 - 0.5 * cos(_phase), 2.2)
	var lit := int(round(_level * _lamp_mats.size()))
	for i in _lamp_mats.size():
		_lamp_mats[i].emission_energy_multiplier = 2.8 if i < lit else 0.0
	# Thrust speed over a fixed 0.1 s window, whatever the frame rate.
	var now := Time.get_ticks_msec() / 1000.0
	_samples.append([now, _up])
	_up = 0.0
	while _samples.size() > 0 and now - float(_samples[0][0]) > 0.1:
		_samples.pop_front()
	var sum := 0.0
	for sm in _samples:
		sum += float(sm[1])
	var push := sum / 0.1
	if _armed >= 0.0 and _punch < 0.0:
		_armed += delta
		# Held too long, the arm tires and shakes.
		var wobble := clampf((_armed - 1.2) * 0.02, 0.0, 0.03)
		_tremble = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * wobble
		_fist.position = _fist.position.lerp(FIST_BACK + _tremble, minf(1.0, delta * 10.0))
		_peak = maxf(_peak, push)
		if push > THRUST_MIN and _armed > 0.12:
			_throw(push, wobble)
	elif _punch < 0.0:
		_fist.position = _fist.position.lerp(FIST_REST, minf(1.0, delta * 8.0))
	# The punch: the glove flies to the ball, hits, comes back.
	if _punch >= 0.0:
		_punch += delta
		var ball_at := cam.to_local(to_world_m(Vector3(0, 1.12, 0.55)))
		var travel := 0.16 - _power * 0.07
		var k := 0.0
		if _punch < travel:
			k = ease(_punch / travel, 0.4)
		elif _punch < travel + 0.34:
			k = 1.0 - ease((_punch - travel) / 0.34, 2.0)
		_fist.position = FIST_BACK.lerp(ball_at, k)
		if _punch >= travel and not _hit_done:
			_hit_done = true
			_hit_level = _level
			var v := clampi(int(round(pow(_power, 1.35) * (0.35 + 0.65 * pow(_hit_level, 3.0)) * 999.0)) + randi_range(-4, 4), 0, 999)
			_tries.append(v)
			_target = v
			_shown = 0.0
			_pad_vel = 3.0 + _power * 9.0
			shake(0.3 + _power)
			Sfx.play("thud", 0.55 + _power * 0.35, 2.0)
		if _punch > 1.4:
			_punch = -1.0
			_speed += 0.5
			if _tries.size() >= 3:
				_end_t = 0.0
	# The ball swings back on its hinge and settles like a pendulum.
	if _pad:
		_pad_vel += (-_pad_swing * 40.0 - _pad_vel * 4.0) * delta
		_pad_swing += _pad_vel * delta
		_pad.rotation.x = -absf(_pad_swing) * 0.9
	if _shown < _target:
		_shown = minf(float(_target), _shown + delta * 700.0)
		if _display:
			_display.text = "%03d" % int(_shown)
		if int(_shown) == _target:
			Sfx.play("coin" if _target > 700 else "blip", 1.0 + _target / 1000.0)
	if _end_t >= 0.0 and phase == "play":
		_end_t += delta
		if _end_t > 0.8:
			score = _tries.max()
			_finish()


func _throw(push: float, wobble: float) -> void:
	_power = clampf((push - THRUST_MIN) / (THRUST_FULL - THRUST_MIN), 0.05, 1.0) * (1.0 - wobble * 12.0)
	_armed = -1.0
	_punch = 0.0
	_hit_done = false
	Sfx.play("slide", 0.6 + _power * 0.4, -10.0)


func _cleanup() -> void:
	if _pad:
		_pad.rotation = Vector3.ZERO
	for m in _lamp_mats:
		m.emission_energy_multiplier = 0.0
