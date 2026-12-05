class_name Soiree
extends Node3D

## Sandbox: a whole evening. A room with a bar counter, a dance floor and its juke-box, and
## high tables; potes who come in a little tipsy or sober and live their evening on their
## own. Each one has a body (PoteBody) and a mind (PoteMind): his envies (thirst, wanting to
## move, wanting to talk, wanting a rest) rise, he goes for what answers the strongest
## (ActBoire, ActDanser, ActDiscuter, ActPoser at a table, or ActFlaner when nothing pulls), and what he does feeds the others: a glass
## quenches him but makes him want to dance, dancing makes him thirsty... He gets drunker as
## the night goes on: looser, sways, falls, and past 100 % out cold for a while.
##
## Controls: left click give the pote under the mouse a shove, right drag turn the camera,
## wheel zoom, ZQSD / arrows move the camera ([A]/[E] down/up, [Maj] faster), [T] speed
## (×1, ×3, ×0.25), [H] hide the list, [R] start again.
##
## Run: Godot --path . res://scenes/soiree.tscn [-- --potes=14 --ivresse=0.1]
## Check it without a window: Godot --headless --fixed-fps 60 --path . res://scenes/soiree.tscn
##   -- --test=600 (simulated seconds; prints what everyone does every 30 s, then quits).
## Pictures: add --shots=<folder> (one every 0.5 s; needs a window, not --headless).

const BOUNDS := Rect2(-9.0, -6.1, 18.0, 13.6)       # x, z
const COUNTER_AT := Vector3(-2.5, 0, -6.0)          # its front edge, middle
const COUNTER_SLOTS := 8
const FLOOR_AT := Vector3(4.8, 0, 0.8)
const FLOOR_R := 3.0
const TABLES := [Vector3(-6.4, 0, 0.6), Vector3(-3.2, 0, 2.8), Vector3(-6.6, 0, 4.9), Vector3(-0.6, 0, 5.4),
	Vector3(-7.4, 0, -2.6), Vector3(2.6, 0, 6.4)]
const TALK_ZONE := Rect2(-8.2, -3.5, 8.6, 10.2)
const SHOVE := 1.3
const SPEEDS := [1.0, 3.0, 0.25]

var comptoir: SoireeComptoir
var piste: SoireePiste
var causette: SoireeCausette
var drops: BeerDrops
var bodies: Array = []          # PoteBody, `id` = place here
var minds: Array[PoteMind] = []
## This pote's choices are printed (--suivre=N), -1 none.
var follow := -1

var _count := 14
var _start_drunk := 0.1
var _speed := 0
var _cam: CamLibre
var _hud: Label
var _list: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _tick := 0
var _t := 0.0
var _test := 0.0
var _test_next := 0.0
var _shots := ""
var _shot_t := 0.0
var _shot_n := 0
var _perf := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--potes="):
			_count = clampi(int(a.get_slice("=", 1)), 1, 30)
		elif a.begins_with("--ivresse="):
			_start_drunk = clampf(float(a.get_slice("=", 1)), 0.0, 0.9)
		elif a.begins_with("--test="):
			_test = float(a.get_slice("=", 1))
		elif a.begins_with("--shots="):
			_shots = a.get_slice("=", 1)
		elif a == "--perf":
			_perf = true
		elif a.begins_with("--tshirts="):
			PoteBody.shirt_filter = a.get_slice("=", 1).split(",")
		elif a.begins_with("--coupes="):
			PoteBody.hair_filter = a.get_slice("=", 1).split(",")
		elif a.begins_with("--suivre="):
			follow = int(a.get_slice("=", 1))
	_stage()
	_build_ui()
	_start()
	if _perf:
		_measure()


## --perf: the room with 15, 30 and 45 potes in turn, a few seconds each, real time: frames a
## second, ms per frame in physics / process, triangles and draw calls on screen. Then quits.
func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var lines := PackedStringArray(["potes  img/s  ms_image  ms_physique  ms_process  triangles  appels"])
	for n in [15, 30, 45]:
		_count = n
		_start()
		await get_tree().create_timer(4.0).timeout
		var frames := 0
		var phys := 0.0
		var proc := 0.0
		var t0 := Time.get_ticks_usec()
		var tris := 0
		var calls := 0
		while Time.get_ticks_usec() - t0 < 8_000_000:
			await get_tree().process_frame
			frames += 1
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			proc += Performance.get_monitor(Performance.TIME_PROCESS)
			tris = maxi(tris, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			calls = maxi(calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		var secs := (Time.get_ticks_usec() - t0) / 1e6
		lines.append("%5d  %5.1f  %8.1f  %11.2f  %10.2f  %9d  %6d" % [n, frames / secs, secs * 1000.0 / frames,
			phys / frames * 1000.0, proc / frames * 1000.0, tris, calls])
	print("PERF
" + "
".join(lines))
	get_tree().quit()


# --- the room ---------------------------------------------------------------------------

func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.1, 0.09, 0.11)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.57, 0.6)
	env.environment.ambient_light_energy = 0.55
	env.environment.glow_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 30, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	add_child(sun)
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_.add_child(fs)
	var fmesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fmesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.23, 0.18)
	fmesh.material_override = fm
	floor_.add_child(fmesh)
	add_child(floor_)
	# The room's walls (low, so the camera sees over them).
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.42, 0.33, 0.26)
	var r := BOUNDS.grow(0.7)
	for w: Array in [[Vector3(r.get_center().x, 0, r.position.y), Vector3(r.size.x, 0, 0.2)],
			[Vector3(r.position.x, 0, r.get_center().y), Vector3(0.2, 0, r.size.y)],
			[Vector3(r.end.x, 0, r.get_center().y), Vector3(0.2, 0, r.size.y)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(maxf(w[1].x, 0.2), 1.2, maxf(w[1].z, 0.2))
		mi.mesh = bm
		mi.material_override = wall_mat
		mi.position = w[0] + Vector3(0, 0.6, 0)
		add_child(mi)
	drops = BeerDrops.new()
	add_child(drops)
	comptoir = SoireeComptoir.new()
	comptoir.drops = drops
	add_child(comptoir)
	comptoir.position = COUNTER_AT
	comptoir.build(COUNTER_SLOTS)
	piste = SoireePiste.new()
	add_child(piste)
	piste.position = FLOOR_AT
	piste.build(FLOOR_R)
	causette = SoireeCausette.new()
	add_child(causette)
	causette.blocked = func(p: Vector3) -> bool: return piste.on_floor(p, 1.3) or p.z < COUNTER_AT.z + 1.8
	causette.build(TABLES, TALK_ZONE)
	_cam = CamLibre.new()
	_cam.yaw = 0.25
	_cam.pitch = -0.62
	_cam.dist = 17.0
	_cam.focus = Vector3(0, 0.5, 0.5)
	add_child(_cam)


## Seconds since the evening started.
func now() -> float:
	return _t


## Somewhere to stand about: off the floor, away from the counter and the tables.
func random_spot(_from: Vector3) -> Vector3:
	var p := Vector3.ZERO
	for _k in 12:
		p = Vector3(randf_range(BOUNDS.position.x + 0.6, BOUNDS.end.x - 0.6), 0.0,
			randf_range(COUNTER_AT.z + 2.0, BOUNDS.end.y - 0.6))
		if piste.on_floor(p, 0.8) or p.distance_to(piste.juke_at) < 1.6:
			continue
		var ok := true
		for t: Vector3 in TABLES:
			if p.distance_to(t) < 1.2:
				ok = false
				break
		if ok:
			return p
	return p


func _keep_out(pos: Vector3) -> Vector3:
	pos = comptoir.keep_out(pos)
	pos = causette.keep_out(pos)
	var j := pos - piste.juke_at
	j.y = 0.0
	if j.length_squared() < 0.8 * 0.8 and j.length_squared() > 1e-6:
		pos = piste.juke_at + j.normalized() * 0.8
	return pos


# --- setting it up ----------------------------------------------------------------------

func _start() -> void:
	for m in minds:
		m.drop()
	for b: PoteBody in bodies:
		b.remove()
	bodies.clear()
	minds.clear()
	comptoir.clear_glasses()
	piste.clear()
	causette.clear()
	drops.clear()
	causette.laughs = 0
	_t = 0.0
	for i in _count:
		var at := random_spot(Vector3.ZERO)
		var b := PoteBody.create(self, at, randf() * TAU, clampf(_start_drunk + randf_range(-0.1, 0.15), 0.0, 0.9), i)
		b.drops = drops
		b.bounds = BOUNDS
		b.keep_out = _keep_out
		b.dropped = comptoir.loose
		bodies.append(b)
		minds.append(PoteMind.new(b, self))


func _physics_process(dt: float) -> void:
	_tick += 1
	_t += dt
	for m in minds:
		m.tick(dt)
	for b: PoteBody in bodies:
		b.tick(dt, bodies, _tick)
	_hud_t -= dt / maxf(0.05, Engine.time_scale)
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_update_hud()
	if _test > 0.0:
		if _t >= _test_next:
			_test_next += 30.0
			print(_report())
		if _t >= _test:
			get_tree().quit()
	if follow >= 0 and follow < bodies.size() and OS.get_cmdline_user_args().has("--gros-plan"):
		var b: PoteBody = bodies[follow]
		_cam.focus = _cam.focus.lerp(b.position + Vector3(0, 1.45, 0), minf(1.0, dt * 3.0))
		_cam.yaw = lerp_angle(_cam.yaw, b.rotation.y + 0.5, minf(1.0, dt * 1.5))
		_cam.pitch = -0.15
		_cam.dist = 2.4
		_cam.place()
	if _shots != "":
		_shot_t -= dt
		if _shot_t <= 0.0:
			_shot_t = 0.5
			var n := _shot_n
			_shot_n += 1
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [_shots, n])


# --- input and HUD ----------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		_shove_at(e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_T:
				_speed = (_speed + 1) % SPEEDS.size()
				Engine.time_scale = SPEEDS[_speed]
			KEY_H:
				_list.visible = not _list.visible
			KEY_R:
				_start()


func _shove_at(at: Vector2) -> void:
	var from := _cam.project_ray_origin(at)
	var dir := _cam.project_ray_normal(at)
	var best: PoteBody = null
	var best_d := 0.5
	for b: PoteBody in bodies:
		if b.down:
			continue
		var c := b.position + Vector3(0, 1.0, 0)
		var d := (c - from - dir * dir.dot(c - from)).length()
		if d < best_d:
			best_d = d
			best = b
	if best != null:
		best.shove(Vector3(dir.x, 0.0, dir.z).normalized() * SHOVE)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	ui.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	_count_lbl = _slider(col, "Potes", 1, 30, 1, _count, func(v: float) -> void:
		_count = roundi(v)
		_count_lbl.text = "%d" % _count
		_start())
	_count_lbl.text = "%d" % _count
	_drunk_lbl = _slider(col, "Ivresse en arrivant", 0.0, 0.9, 0.01, _start_drunk, func(v: float) -> void:
		_start_drunk = v
		_drunk_lbl.text = "%d %%" % roundi(v * 100)
		_start())
	_drunk_lbl.text = "%d %%" % roundi(_start_drunk * 100)
	_hud = Label.new()
	col.add_child(_hud)
	var help := Label.new()
	help.text = "Clic gauche : bousculer un pote · clic droit glissé : tourner · molette : zoom\nZQSD / flèches : se déplacer · [A]/[E] descendre/monter · [Maj] plus vite\n[T] vitesse ×1 / ×3 / ×0,25 · [H] cacher la liste · [R] recommencer"
	help.add_theme_font_size_override("font_size", 13)
	col.add_child(help)
	_list = Label.new()
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	_list.add_theme_font_override("font", mono)
	_list.add_theme_font_size_override("font_size", 13)
	col.add_child(_list)


func _slider(col: Control, title: String, lo: float, hi: float, step: float, value: float, changed: Callable) -> Label:
	var row := HBoxContainer.new()
	col.add_child(row)
	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.custom_minimum_size.x = 150
	row.add_child(name_lbl)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = value
	sl.custom_minimum_size = Vector2(200, 22)
	sl.focus_mode = Control.FOCUS_NONE
	row.add_child(sl)
	var val := Label.new()
	row.add_child(val)
	sl.value_changed.connect(changed)
	return val


func _bar(v: float) -> String:
	var n := clampi(roundi(v * 5.0), 0, 5)
	return "█".repeat(n) + "·".repeat(5 - n)


## Who does what, and the evening so far.
func _counts() -> Dictionary:
	var c := {"au bar": 0, "danse": 0, "discute": 0, "se pose": 0, "traîne": 0, "par terre": 0}
	for m in minds:
		if m.body.down:
			c["par terre"] += 1
		elif m.act is ActBoire:
			c["au bar"] += 1
		elif m.act is ActDanser:
			c["danse"] += 1
		elif m.act is ActDiscuter:
			c["discute"] += 1
		elif m.act is ActPoser:
			c["se pose"] += 1
		else:
			c["traîne"] += 1
	return c


func _update_hud() -> void:
	if _hud == null:
		return
	var c := _counts()
	var glasses := 0.0
	var falls := 0
	var drunk := 0.0
	for m in minds:
		glasses += m.drank
		falls += m.body.falls
		drunk += m.body.drunk
	_hud.text = "%d img/s · ×%s · soirée %d:%02d\nAu bar %d · piste %d · discutent %d · se posent %d · traînent %d · à terre %d\nVerres bus %d · ivresse moyenne %d %% · chutes %d · rires %d" % [
		roundi(Engine.get_frames_per_second()), str(SPEEDS[_speed]), int(_t) / 60, int(_t) % 60,
		c["au bar"], c["danse"], c["discute"], c["se pose"], c["traîne"], c["par terre"],
		roundi(glasses), roundi(drunk / maxf(1.0, minds.size()) * 100.0), falls, causette.laughs]
	if _list.visible:
		var lines := PackedStringArray()
		lines.append("     ivr  fait            soif  bouger causer repos")
		for m in minds:
			lines.append("#%02d %3d%%  %-14s  %s %s  %s  %s" % [m.body.id, roundi(m.body.drunk * 100.0),
				m.body.doing.left(14), _bar(m.envies.soif), _bar(m.envies.bouger), _bar(m.envies.causer), _bar(m.envies.repos)])
		_list.text = "\n".join(lines)


func _report() -> String:
	var c := _counts()
	var glasses := 0.0
	var falls := 0
	var drunk := 0.0
	var env := {"soif": 0.0, "bouger": 0.0, "causer": 0.0, "repos": 0.0}
	for m in minds:
		glasses += m.drank
		falls += m.body.falls
		drunk += m.body.drunk
		for k in env:
			env[k] += m.envies[k]
	var n := maxf(1.0, minds.size())
	var gs := PackedStringArray()
	for g in causette.groups:
		gs.append("%d/%d" % [causette.here(g), g.members.size()])
		if causette.here(g) == 0 and OS.get_cmdline_user_args().has("--debug"):
			gs.append("\n  centre %s table %d" % [g.center, g.table])
			for m in g.members:
				gs.append("\n   #%d at %s place %s arr %s busy %s going %s act %s" % [m.id, m.position, causette.place(m, g), m.arrived, m.busy(), m.going, minds[m.id].act.nom if minds[m.id].act else "-"])
	if OS.get_cmdline_user_args().has("--debug"):
		for m in minds:
			if m.act is ActDanser:
				var a: ActDanser = m.act
				gs.append("\n   danseur #%d at %s place %s arr %s lvl %.1f" % [m.body.id, m.body.position.snapped(Vector3.ONE * 0.01),
					piste.spots[a._spot].snapped(Vector3.ONE * 0.01) if a._spot >= 0 else Vector3.ZERO, m.body.arrived, m.body.dance.level])
	return "groupes là/membres: " + " ".join(gs) + "\n" + "t=%4ds  bar %d  piste %d  discutent %d  posés %d  traînent %d  à terre %d | verres %.1f  ivresse %d%%  chutes %d  rires %d | soif %.2f bouger %.2f causer %.2f repos %.2f  groupes %d" % [
		int(_t), c["au bar"], c["danse"], c["discute"], c["se pose"], c["traîne"], c["par terre"], glasses,
		roundi(drunk / n * 100.0), falls, causette.laughs, env.soif / n, env.bouger / n, env.causer / n, env.repos / n, causette.groups.size()]
