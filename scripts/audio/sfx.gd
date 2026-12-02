extends Node

const RATE := 22050
const STEP_SURFACES := ["concrete", "wood", "carpet"]
const STEP_VARIANTS := 5

var _sounds := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx := 0
var brush_player: AudioStreamPlayer
var hum_player: AudioStreamPlayer
var pour_player: AudioStreamPlayer
var _pour_target := 0.0
var music_player: AudioStreamPlayer
var _music_thread: Thread
var _music_stream: AudioStreamWAV
var _brush_target := 0.0
var _last_step := -1
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool3d_idx := 0
var _notes: Array[AudioStreamWAV] = []

## Pentatonic marimba, two octaves: used for progress and celebrations.
const NOTES := [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1174.66, 1318.51, 1567.98, 1760.0]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_build_sounds()
	brush_player = AudioStreamPlayer.new()
	brush_player.bus = "SFX"
	brush_player.stream = _sounds["brush"]
	brush_player.volume_db = -60.0
	add_child(brush_player)
	pour_player = AudioStreamPlayer.new()
	pour_player.bus = "SFX"
	pour_player.stream = _sounds["pour_loop"]
	pour_player.volume_db = -60.0
	add_child(pour_player)
	hum_player = AudioStreamPlayer.new()
	hum_player.bus = "SFX"
	hum_player.stream = _sounds["hum"]
	hum_player.volume_db = -8.0
	add_child(hum_player)
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	music_player.volume_db = -7.0
	add_child(music_player)
	_music_thread = Thread.new()
	_music_thread.start(_generate_music)
	for i in 8:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 6.0
		p3.max_distance = 60.0
		add_child(p3)
		_pool3d.append(p3)
	for f in NOTES:
		_notes.append(_marimba(f))
	Settings.apply()


func _exit_tree() -> void:
	if _music_thread and _music_thread.is_started():
		_music_thread.wait_to_finish()


func _setup_buses() -> void:
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx_idx) == 0:
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.35
		rev.wet = 0.12
		rev.damping = 0.6
		AudioServer.add_bus_effect(sfx_idx, rev)


func _process(delta: float) -> void:
	var cur := db_to_linear(brush_player.volume_db)
	var pc := db_to_linear(pour_player.volume_db)
	pc = move_toward(pc, _pour_target, delta * 2.5)
	pour_player.volume_db = linear_to_db(maxf(pc, 0.0001))
	if pc > 0.001 and not pour_player.playing:
		pour_player.play()
	elif pc <= 0.001 and pour_player.playing:
		pour_player.stop()
	cur = move_toward(cur, _brush_target, delta * 4.0)
	brush_player.volume_db = linear_to_db(maxf(cur, 0.0001))
	if cur > 0.001 and not brush_player.playing:
		brush_player.play()
	elif cur <= 0.001 and brush_player.playing:
		brush_player.stop()
	if music_player.stream == null and _music_stream != null:
		music_player.stream = _music_stream
		music_player.play()


func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not _sounds.has(name):
		return
	var p := _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _sounds[name]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


## Positional sound for things happening somewhere in the world.
func play_at(name: String, pos: Vector3, pitch := 1.0, volume_db := 0.0) -> void:
	if not _sounds.has(name) or not is_inside_tree():
		return
	var p := _pool3d[_pool3d_idx]
	_pool3d_idx = (_pool3d_idx + 1) % _pool3d.size()
	p.stream = _sounds[name]
	p.global_position = pos
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func note(i: int, volume_db := -4.0) -> void:
	var p := _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _notes[clampi(i, 0, _notes.size() - 1)]
	p.pitch_scale = 1.0
	p.volume_db = volume_db
	p.play()


func arpeggio(steps: Array, gap := 0.07, volume_db := -2.0) -> void:
	for k in steps:
		note(k, volume_db)
		await get_tree().create_timer(gap).timeout


func _marimba(freq: float) -> AudioStreamWAV:
	var n := int(RATE * 1.4)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * freq * t) * exp(-t * 4.5) * 0.55
		v += sin(TAU * freq * 3.99 * t) * exp(-t * 18.0) * 0.18
		v += sin(TAU * freq * 2.0 * t) * exp(-t * 9.0) * 0.12
		v += randf_range(-1.0, 1.0) * exp(-t * 500.0) * 0.25
		v *= minf(1.0, t * 800.0)
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w


func step(surface: String, running: bool) -> void:
	var k := randi() % STEP_VARIANTS
	if k == _last_step:
		k = (k + 1) % STEP_VARIANTS
	_last_step = k
	play("step_%s%d" % [surface, k], randf_range(0.94, 1.06), (-4.0 if running else -8.0) + randf_range(-1.5, 0.5))


func play_var(name: String, spread := 0.08, volume_db := 0.0) -> void:
	play(name, 1.0 + randf_range(-spread, spread), volume_db + randf_range(-1.5, 1.0))


func set_brush(amount: float, pitch := 1.0) -> void:
	_brush_target = clampf(amount, 0.0, 1.0) * 0.55
	brush_player.pitch_scale = pitch


## The tap running: a soft loop that fades in and out, its pitch rising as the glass fills.
func set_pour(on: bool, fill := 0.0) -> void:
	_pour_target = 0.22 if on else 0.0
	pour_player.pitch_scale = 0.9 + clampf(fill, 0.0, 1.0) * 0.35


func set_hum(on: bool) -> void:
	if on and not hum_player.playing:
		hum_player.play()
	elif not on:
		hum_player.stop()


# ---------- synthesis ----------

func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	b.fill(0.0)
	return b


func _bell(b: PackedFloat32Array, start: float, freq: float, amp: float, decay: float) -> void:
	var i0 := int(start * RATE)
	var n := mini(b.size() - i0, int(decay * 5.0 * RATE))
	var partials := [[1.0, 1.0], [2.0, 0.45], [3.01, 0.22], [4.2, 0.1]]
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t / decay) * minf(1.0, t * 400.0)
		var v := 0.0
		for p in partials:
			v += sin(TAU * freq * p[0] * t) * p[1] * exp(-t * (p[0] - 1.0) * 1.5)
		b[i0 + i] += v * env * amp


func _noise_burst(b: PackedFloat32Array, start: float, length: float, amp: float, lp: float, attack := 0.002) -> void:
	var i0 := int(start * RATE)
	var n := mini(b.size() - i0, int(length * RATE))
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / attack) * pow(1.0 - float(i) / n, 2.0)
		y += (randf_range(-1.0, 1.0) - y) * lp
		b[i0 + i] += y * env * amp


func _tone(b: PackedFloat32Array, start: float, length: float, f0: float, f1: float, amp: float, square := 0.0) -> void:
	var i0 := int(start * RATE)
	var n := mini(b.size() - i0, int(length * RATE))
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var f := lerpf(f0, f1, k)
		ph += TAU * f / RATE
		var s := sin(ph)
		if square > 0.0:
			s = lerpf(s, signf(s), square)
		var env := minf(1.0, float(i) / 80.0) * (1.0 - k)
		b[i0 + i] += s * env * amp


func _build_sounds() -> void:
	seed(1234)
	var b := _buf(1.0)
	var y := 0.0
	var y2 := 0.0
	for i in b.size():
		y += (randf_range(-1.0, 1.0) - y) * 0.18
		y2 += (y - y2) * 0.5
		var t := float(i) / RATE
		b[i] = (y - y2 * 0.6) * (0.75 + 0.25 * sin(TAU * 9.0 * t)) * 1.6
	var fade := 400
	for i in fade:
		var k := float(i) / fade
		b[i] = lerpf(b[b.size() - fade + i], b[i], k)
	_sounds["brush"] = _wav(b, true)

	b = _buf(1.6)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = (sin(TAU * 62.0 * t) * 0.35 + sin(TAU * 124.0 * t) * 0.12) * (0.85 + 0.15 * sin(TAU * 0.625 * t)) + randf_range(-0.03, 0.03)
	_sounds["hum"] = _wav(b, true)

	b = _buf(1.6)
	_bell(b, 0.0, 1046.5, 0.25, 0.35)
	_bell(b, 0.09, 1318.5, 0.22, 0.35)
	_bell(b, 0.18, 1568.0, 0.22, 0.4)
	_bell(b, 0.3, 2093.0, 0.25, 0.6)
	_sounds["complete"] = _wav(b)

	b = _buf(2.6)
	var chord := [523.25, 659.25, 783.99, 1046.5]
	for k in 3:
		for c in chord:
			_bell(b, k * 0.16, c * pow(1.122, k), 0.1, 0.5)
	for c in chord:
		_bell(b, 0.6, c * 1.5, 0.12, 0.9)
	_noise_burst(b, 0.0, 0.5, 0.15, 0.6)
	_sounds["floor"] = _wav(b)

	b = _buf(0.5)
	_bell(b, 0.0, 1760.0, 0.25, 0.08)
	_bell(b, 0.06, 2349.0, 0.25, 0.12)
	_sounds["coin"] = _wav(b)

	b = _buf(0.6)
	_bell(b, 0.0, 1975.0, 0.22, 0.07)
	_bell(b, 0.07, 2637.0, 0.22, 0.15)
	_tone(b, 0.0, 0.08, 180.0, 90.0, 0.4)
	_sounds["buy"] = _wav(b)

	b = _buf(0.9)
	for k in 5:
		_bell(b, k * 0.05, 2000.0 + k * 300.0, 0.12, 0.08)
	_noise_burst(b, 0.0, 0.1, 0.2, 0.9)
	_bell(b, 0.28, 1568.0, 0.3, 0.3)
	_sounds["cash"] = _wav(b)

	b = _buf(0.3)
	_tone(b, 0.0, 0.25, 160.0, 140.0, 0.35, 0.8)
	_sounds["deny"] = _wav(b)

	b = _buf(0.12)
	_tone(b, 0.0, 0.04, 2400.0, 1800.0, 0.3)
	_noise_burst(b, 0.0, 0.02, 0.2, 0.9)
	_sounds["click"] = _wav(b)

	b = _buf(0.08)
	_tone(b, 0.0, 0.06, 520.0, 520.0, 0.28, 0.5)
	_sounds["blip"] = _wav(b)

	b = _buf(1.1)
	var ph := 0.0
	for i in int(0.9 * RATE):
		var t := float(i) / RATE
		var f := 90.0 + 40.0 * sin(t * 7.0) + 30.0 * sin(t * 23.0)
		ph += TAU * f / RATE
		var env := sin(PI * t / 0.9)
		b[i] += (fmod(ph, TAU) / TAU - 0.5) * env * 0.25 * (0.6 + 0.4 * randf())
	_noise_burst(b, 0.85, 0.2, 0.5, 0.25)
	_tone(b, 0.85, 0.15, 90.0, 50.0, 0.5)
	_sounds["door"] = _wav(b)

	b = _buf(0.5)
	_noise_burst(b, 0.0, 0.03, 0.5, 0.95)
	_bell(b, 0.0, 3200.0, 0.12, 0.04)
	_noise_burst(b, 0.12, 0.04, 0.6, 0.9)
	_bell(b, 0.12, 2600.0, 0.15, 0.06)
	_sounds["unlock"] = _wav(b)

	b = _buf(1.8)
	_bell(b, 0.0, 659.25, 0.3, 0.5)
	_bell(b, 0.32, 830.6, 0.3, 0.7)
	_sounds["elevator_ding"] = _wav(b)

	b = _buf(0.9)
	_noise_burst(b, 0.0, 0.8, 0.25, 0.08, 0.2)
	_tone(b, 0.0, 0.8, 120.0, 80.0, 0.12)
	_sounds["slide"] = _wav(b)

	for surface in STEP_SURFACES:
		for k in STEP_VARIANTS:
			_sounds["step_%s%d" % [surface, k]] = load("res://audio/footsteps/footstep_%s_%03d.ogg" % [surface, k])

	b = _buf(2.2)
	_noise_burst(b, 0.0, 1.8, 0.9, 0.35, 0.001)
	_tone(b, 0.0, 0.9, 80.0, 30.0, 0.9)
	_noise_burst(b, 0.05, 1.2, 0.4, 0.05)
	_sounds["bomb"] = _wav(b)

	b = _buf(0.12)
	_tone(b, 0.0, 0.1, 1400.0, 1400.0, 0.25, 0.6)
	_sounds["fuse"] = _wav(b)

	b = _buf(0.7)
	ph = 0.0
	for i in int(0.6 * RATE):
		var t := float(i) / RATE
		var k := t / 0.6
		var f := 480.0 + 380.0 * sin(PI * minf(k * 1.4, 1.0)) + 10.0 * sin(TAU * 6.0 * t)
		ph += TAU * f / RATE
		var env := sin(PI * k)
		b[i] = (sin(ph) * 0.5 + sin(ph * 2.0) * 0.3 + sin(ph * 3.0) * 0.15) * env * 0.4
	_sounds["meow"] = _wav(b)

	b = _buf(1.0)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = randf_range(-1.0, 1.0) * maxf(0.0, sin(TAU * 17.0 * t)) * (1.0 - t) * 0.4
	_sounds["flutter"] = _wav(b)

	b = _buf(0.35)
	_noise_burst(b, 0.0, 0.3, 0.6, 0.15, 0.005)
	_tone(b, 0.0, 0.12, 200.0, 60.0, 0.3)
	_sounds["splat"] = _wav(b)

	b = _buf(0.9)
	var y3 := 0.0
	for i in int(0.8 * RATE):
		var t := float(i) / RATE
		y3 += (randf_range(-1.0, 1.0) - y3) * (0.05 + 0.1 * t)
		b[i] = y3 * sin(PI * t / 0.8) * 0.9 + sin(TAU * (180.0 - 60.0 * t) * t) * 0.08
	_sounds["pour"] = _wav(b)

	# Beer running into a glass: soft hiss (no low rumble) and small bubbles, looped.
	b = _buf(2.0)
	var lo := 0.0
	var hi := 0.0
	for i in b.size():
		var t := float(i) / RATE
		hi += (randf_range(-1.0, 1.0) - hi) * 0.35
		lo += (hi - lo) * 0.04
		b[i] = (hi - lo) * 0.18 * (0.85 + 0.15 * sin(TAU * 3.0 * t))
	for k in 34:
		var st := randf_range(0.0, 1.9)
		var f0 := randf_range(500.0, 900.0)
		_tone(b, st, randf_range(0.025, 0.05), f0, f0 * 1.6, 0.05)
	var xf := 600
	for i in xf:
		var k := float(i) / xf
		b[i] = lerpf(b[b.size() - xf + i], b[i], k)
	_sounds["pour_loop"] = _wav(b, true)

	b = _buf(1.2)
	for k in 6:
		_bell(b, k * 0.07, 2093.0 * pow(1.06, k * 2), 0.08, 0.2)
	_sounds["sparkle"] = _wav(b)

	b = _buf(0.6)
	_noise_burst(b, 0.0, 0.5, 0.3, 0.3, 0.02)
	_sounds["paper"] = _wav(b)

	b = _buf(0.5)
	_tone(b, 0.0, 0.4, 70.0, 40.0, 0.6)
	_noise_burst(b, 0.0, 0.3, 0.3, 0.1)
	_sounds["thud"] = _wav(b)

	b = _buf(2.5)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = (sin(TAU * 110.0 * t) * 0.2 + sin(TAU * 164.8 * t) * 0.15 + sin(TAU * 220.0 * t + sin(TAU * 0.5 * t)) * 0.1) * sin(PI * t / 2.5)
	_sounds["mystery"] = _wav(b)
	randomize()


func _generate_music() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bpm := 84.0
	var beat := 60.0 / bpm
	var bars := 8
	var length := bars * 4 * beat
	var n := int(length * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	b.fill(0.0)
	var chords := [[48, 52, 55, 59, 62], [45, 48, 52, 55, 59], [41, 45, 48, 52, 57], [43, 47, 50, 53, 57]]
	var scale := [60, 62, 64, 67, 69, 72, 74, 76]
	for bar in bars:
		var ch: Array = chords[(bar / 2) % 4]
		var t0 := bar * 4 * beat
		_ep_note(b, t0, ch[0] - 12, 2.0 * beat, 0.22)
		_ep_note(b, t0 + 2.5 * beat, ch[0] - 12, 1.2 * beat, 0.16)
		for k in [0.0, 1.5, 2.0, 3.5]:
			for note in ch.slice(1):
				_ep_note(b, t0 + k * beat, note, beat * 0.9, 0.055)
		for e in 8:
			if rng.randf() < 0.42:
				var note: int = scale[rng.randi() % scale.size()] + 12
				_ep_note(b, t0 + e * beat * 0.5, note, beat * 0.6, 0.06)
	var lp := 0.0
	for i in n:
		lp += (b[i] - lp) * 0.35
		b[i] = lp + randf_range(-0.004, 0.004)
	var tail := int(0.05 * RATE)
	for i in tail:
		b[n - tail + i] *= 1.0 - float(i) / tail
	_music_stream = _wav(b, true)


func _ep_note(b: PackedFloat32Array, start: float, midi: int, length: float, amp: float) -> void:
	var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
	var i0 := int(start * RATE)
	var cnt := mini(b.size() - i0, int((length + 0.6) * RATE))
	var w := TAU * f / RATE
	for i in cnt:
		var t := float(i) / RATE
		var env := minf(1.0, t * 200.0) * exp(-t * 2.2)
		if t > length:
			env *= exp(-(t - length) * 10.0)
		var s := sin(w * i) + 0.25 * sin(w * 2.0 * i) * exp(-t * 6.0) + 0.08 * sin(w * 3.0 * i) * exp(-t * 9.0)
		b[i0 + i] += s * env * amp
