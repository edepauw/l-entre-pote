class_name PlayPoing
extends MachinePlay

## Coup de poing: the light columns on the cabinet rise and fall; punch the pad when they
## are at the top. Three punches, the best one counts, on the machine's red display.

const LAMPS := 12

var _lamp_mats: Array[StandardMaterial3D] = []
var _lamp_cols: Array[Color] = []
var _level := 0.0
var _speed := 1.25
var _tries: Array[int] = []
var _fist: Node3D
var _punch := -1.0
var _hit_level := 0.0
var _hit_done := false
var _pad: Node3D
var _pad_rest := Vector3.ZERO
var _pad_kick := 0.0
var _display: Label3D
var _shown := 0.0
var _target := 0
var _end_t := -1.0
const FIST_REST := Vector3(0.22, -0.27, -0.4)


func view() -> Transform3D:
	return look(Vector3(-0.08, 1.58, 1.6), Vector3(0, 1.28, 0.3))


func stand_point() -> Vector3:
	return Vector3(0, 0, 1.6)


func board_xform() -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 1.335, 0.17))


func board_size() -> Vector2:
	return Vector2(0.48, 0.11)


func _setup() -> void:
	for i in LAMPS:
		var f := float(i) / (LAMPS - 1)
		var c := Color(0.25, 0.9, 0.35).lerp(Color(1.0, 0.85, 0.15), minf(1.0, f * 1.6)).lerp(Color(1.0, 0.2, 0.15), maxf(0.0, f - 0.65) * 2.8)
		var m := Geo.std(c * 0.25, 0.5, 0.0, c, 0.0)
		_lamp_mats.append(m)
		_lamp_cols.append(c)
		for side in [-1.0, 1.0]:
			Geo.box(self, Vector3(0.14, 0.055, 0.02), Vector3(side * 0.33, 0.42 + i * 0.075, 0.16), m)
	_fist = make_glove()
	cam.add_child(_fist)
	_fist.position = FIST_REST
	_fist.rotation = Vector3(0.1, 0.25, 0)
	_pad = machine.model.find_child("Pad", true, false) as Node3D
	if _pad:
		_pad_rest = _pad.position
	_display = machine.model.find_child("Score", true, false) as Label3D
	if _display:
		_display.text = "000"


func hint() -> String:
	return "[Clic] Frappe quand la colonne est en haut · coup %d/3" % mini(_tries.size() + 1, 3)


func board_text() -> String:
	return "COUP %d/3 · MEILLEUR %d" % [mini(_tries.size() + 1, 3), _tries.max() if _tries.size() > 0 else 0]


func _play(delta: float) -> void:
	if phase == "play" and _punch < 0.0 and _tries.size() < 3:
		_level = 0.5 - 0.5 * cos(t * _speed * PI)
	var lit := int(round(_level * LAMPS))
	for i in LAMPS:
		_lamp_mats[i].emission_energy_multiplier = 2.6 if i < lit else 0.0
	# The punch: the glove flies to the pad, hits, comes back.
	if _punch >= 0.0:
		_punch += delta
		var pad_at := cam.to_local(to_world_m(Vector3(0, 1.17, 0.62)))
		var k := 0.0
		if _punch < 0.11:
			k = ease(_punch / 0.11, 0.4)
		elif _punch < 0.45:
			k = 1.0 - ease((_punch - 0.11) / 0.34, 2.0)
		_fist.position = FIST_REST.lerp(pad_at, k)
		if _punch >= 0.11 and not _hit_done:
			_hit_done = true
			var v := clampi(int(round(pow(_hit_level, 1.8) * 999.0)) + randi_range(-6, 6), 0, 999)
			_tries.append(v)
			_target = v
			_shown = 0.0
			_pad_kick = 0.2 + _hit_level * 0.5
			shake(0.4 + _hit_level)
			Sfx.play("thud", 0.6 + _hit_level * 0.3, 4.0)
		if _punch > 1.3:
			_punch = -1.0
			t = 0.0
			_speed += 0.45
			if _tries.size() >= 3:
				_end_t = 0.0
	if _pad:
		_pad_kick = maxf(0.0, _pad_kick - delta * 1.6)
		_pad.position = _pad_rest + Vector3(0, 0, -0.35 * _pad_kick)
		_pad.rotation.x = -_pad_kick * 0.8
	if _shown < _target:
		_shown = minf(float(_target), _shown + delta * 900.0)
		if _display:
			_display.text = "%03d" % int(_shown)
		if int(_shown) == _target:
			Sfx.play("coin" if _target > 700 else "blip", 1.0 + _target / 1000.0)
	if _end_t >= 0.0 and phase == "play":
		_end_t += delta
		if _end_t > 0.6:
			score = _tries.max()
			_finish()


func _button(pressed: bool, which: int) -> void:
	if which == 0 and pressed and _punch < 0.0 and _tries.size() < 3:
		_punch = 0.0
		_hit_done = false
		_hit_level = _level


func _cleanup() -> void:
	if _pad:
		_pad.position = _pad_rest
		_pad.rotation = Vector3.ZERO
