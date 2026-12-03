extends Node3D

## Sandbox for the new base character and its floppy body: throw things at them and watch.
## Three of them (sober, tipsy, smashed, each with its own slider). Things to throw: a can,
## a bottle, a football, a medicine ball, a chair. A hit that carries a back past what
## its muscles can catch floors him (LimpBody); [R] stands everyone up again. A shove
## makes him catch his balance with his feet (Balance + RecoverySteps): he steps, staggers,
## and only goes down if his steps cannot catch it.
##
## Controls: left click throw, right drag turn the camera, wheel zoom, ZQSD / arrows move
## the camera ([A]/[E] down/up, [Maj] faster), [1]-[5] what to throw, [M] how they move,
## [T] slow motion, [R] reset, [Espace] throw at all three.
##
## Run: Godot --path . res://scenes/test_perso.tscn [-- --shots=<png prefix>]
## With --shots: throws a medicine ball at the three of them, saves a few pictures, prints
## the bend of each back, and quits.

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 5.0
const START := [[0.0, "à jeun"], [0.5, "pompette"], [1.0, "bourré"]]
const LANE_X := [-2.6, 0.0, 2.6]
## name, mass kg, size m, shape, colour
const THINGS := [
	["Canette", 0.4, 0.07, "cylinder", Color(0.85, 0.15, 0.15)],
	["Bouteille", 0.9, 0.08, "bottle", Color(0.2, 0.55, 0.25)],
	["Ballon de foot", 0.45, 0.11, "sphere", Color(0.95, 0.95, 0.95)],
	["Médecine-ball", 5.0, 0.18, "sphere", Color(0.55, 0.3, 0.15)],
	["Chaise", 6.0, 0.45, "chair", Color(0.6, 0.42, 0.25)],
]
const MODES := ["Aller-retour", "Sur place", "En rond"]
const CAM_SPEED := 4.0
const CAM_FAST := 3.0

var _guys: Array = []
var _thing := 2
var _force := 12.0
var _mode := 0
var _slow := false
var _scene: PackedScene
var _cam: Camera3D
var _yaw := 0.0
var _pitch := -0.32
var _dist := 9.0
var _focus := Vector3(0, 0.9, 0)
var _dragging := false
var _thrown: Array = []
var _hud: Label
var _thing_lbl: Label
var _force_lbl: Label
var _sliders: Array = []
var _shots := ""
var _t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	_stage()
	_scene = load(MODEL)
	_build_ui()
	_spawn_all()
	if _shots != "":
		_thing = 3
		_yaw = 0.35
		_place_cam()


# --- the room ---------------------------------------------------------------------------

func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.18, 0.19, 0.22)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	fs.shape = box
	fs.position.y = -0.5
	floor_.add_child(fs)
	var fmesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fmesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.36, 0.3)
	fmesh.material_override = fm
	floor_.add_child(fmesh)
	add_child(floor_)
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_place_cam()


func _place_cam() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.position = _focus + dir * _dist
	_cam.look_at(_focus)


## Free camera: ZQSD (WASD on QWERTY) and the arrows slide the point it looks at, along the
## floor and relative to where the camera faces; [A]/[E] lower and raise it. Physical keys,
## so it works on any keyboard layout. Real time, so slow motion doesn't slow it down.
func _process(_dt: float) -> void:
	var dt := 1.0 / maxf(1.0, Engine.get_frames_per_second())
	var fwd := 0.0
	var side := 0.0
	var up := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		fwd += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		fwd -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		side += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		side -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		up += 1.0
	if Input.is_physical_key_pressed(KEY_Q):
		up -= 1.0
	if fwd == 0.0 and side == 0.0 and up == 0.0:
		return
	var speed := CAM_SPEED * (CAM_FAST if Input.is_key_pressed(KEY_SHIFT) else 1.0) * dt
	var move := Vector3(-sin(_yaw), 0, -cos(_yaw)) * fwd + Vector3(cos(_yaw), 0, -sin(_yaw)) * side
	if move.length() > 1.0:
		move = move.normalized()
	_focus += move * speed + Vector3(0, up * speed, 0)
	_focus.x = clampf(_focus.x, -19.0, 19.0)
	_focus.z = clampf(_focus.z, -19.0, 19.0)
	_focus.y = clampf(_focus.y, 0.1, 6.0)
	_place_cam()


# --- the characters ---------------------------------------------------------------------

func _spawn_all() -> void:
	for i in 3:
		_guys.append(_spawn(i))


func _spawn(i: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(LANE_X[i], 0, 0)
	var inst := _scene.instantiate() as Node3D
	inst.scale = Vector3.ONE * SCALE
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for n in ["idle", "walk"]:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.play("idle")
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	# The way he walks first, then the legs catching his balance, the floppy body on top of
	# it all (modifiers run in tree order).
	var groove := GrooveWalk.new()
	groove.player = ap
	sk.add_child(groove)
	var balance := Balance.new()
	var steps := RecoverySteps.new()
	steps.balance = balance
	steps.body = root
	sk.add_child(steps)
	var body := FloppyBody.new()
	body.drunk = _sliders[i].value if _sliders.size() > i else START[i][0]
	body.catches = true
	groove.drunk = body.drunk
	balance.drunk = body.drunk
	sk.add_child(body)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var solid := AnimatableBody3D.new()
	solid.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	solid.add_child(cs)
	solid.set_meta("guy", i)
	root.add_child(solid)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.outline_size = 10
	label.position = Vector3(0, 2.15, 0)
	root.add_child(label)
	var g := {"i": i, "root": root, "anim": ap, "body": body, "groove": groove, "balance": balance, "skel": sk, "solid": solid, "label": label,
		"vel": Vector3.ZERO, "down": false, "doll": null,
		"leg": 0, "wait": 0.0, "peak": 0.0, "peak_t": 0.0}
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(g, point, impulse))
	return g


func _fall(g: Dictionary, point: Vector3, impulse: Vector3) -> void:
	if g.down:
		return
	g.down = true
	(g.solid as AnimatableBody3D).collision_layer = 0
	var bal: Balance = g.balance
	if bal.failed:
		# He lost his balance: he topples over his feet, the way he was going.
		g.doll = LimpBody.create(self, g.skel, g.vel + bal.u * 0.3, point, impulse, bal.u)
	else:
		g.doll = LimpBody.create(self, g.skel, g.vel + bal.u, point, impulse)
	bal.reset()


func _reset() -> void:
	for g in _guys:
		if g.doll and is_instance_valid(g.doll):
			g.doll.queue_free()
		g.root.queue_free()
	_guys.clear()
	for b in _thrown:
		if is_instance_valid(b):
			b.queue_free()
	_thrown.clear()
	_spawn_all()


## Where each one wants to go now (velocity, m/s).
func _wish(g: Dictionary, dt: float) -> Vector3:
	var p: Vector3 = g.root.position
	match MODES[_mode]:
		"Sur place":
			return Vector3.ZERO
		"En rond":
			var c := Vector3(LANE_X[g.i], 0, -1.2)
			var r := p - c
			r.y = 0.0
			if r.length() < 0.05:
				r = Vector3(0, 0, 1)
			var tangent := Vector3(-r.z, 0, r.x).normalized()
			return tangent * 1.0 + r.normalized() * (1.2 - r.length()) * 2.0
	# Aller-retour: walk to the front, stop, back, stop.
	if g.wait > 0.0:
		g.wait -= dt
		return Vector3.ZERO
	var goal := Vector3(LANE_X[g.i], 0, 2.0 if g.leg == 0 else -2.5)
	var to := goal - p
	to.y = 0.0
	var v: float = g.vel.length()
	if to.length() < 0.05 or to.length() < v * v / (2.0 * BRAKE):
		if v < 0.05:
			g.leg = 1 - g.leg
			g.wait = 1.5
		return Vector3.ZERO
	return to.normalized() * 1.0


func _physics_process(dt: float) -> void:
	_t += dt
	for g in _guys:
		var deg := rad_to_deg(g.body.spine.bend.length())
		if deg > g.peak or _t - g.peak_t > 2.0:
			g.peak = deg
			g.peak_t = _t
		var lvl: float = g.body.drunk
		# Drink plus the blows taken: what his balance and his walk go by.
		var eff: float = g.body.unsteady()
		g.balance.drunk = eff
		g.groove.drunk = eff
		var groggy: float = g.body.dazed
		g.label.text = "%s %d %%%s%s" % ["à jeun" if lvl < 0.2 else ("pompette" if lvl < 0.7 else "bourré"), roundi(lvl * 100), " · sonné %d %%" % roundi(groggy * 100) if groggy > 0.02 else "", "  — par terre" if g.down else ""]
		if g.down:
			continue
		var want := _wish(g, dt)
		# Shoved: the body goes where the shove sends it, and his feet catch it or not; he
		# does nothing else meanwhile. Left alone, this costs one test.
		var bal: Balance = g.balance
		if bal.active:
			want = Vector3.ZERO
			bal.step(g.root.position, g.root.basis, dt)
			if bal.failed:
				g.body.fall()
				continue
		var v: Vector3 = g.vel
		v = v.move_toward(want, (ACCEL if want.length() >= v.length() else BRAKE) * dt)
		g.vel = v
		g.root.position += (v + bal.u) * dt
		if v.length() > 0.1:
			g.root.rotation.y = rotate_toward(g.root.rotation.y, atan2(v.x, v.z), TURN_RATE * dt)
		var ap: AnimationPlayer = g.anim
		if v.length() > 0.15:
			ap.speed_scale = maxf(0.4, v.length() / ANIM_STRIDE)
			if ap.current_animation != "walk":
				ap.play("walk", 0.15)
		else:
			ap.speed_scale = 1.0
			if ap.current_animation != "idle":
				ap.play("idle", 0.25)
	for b in _thrown.duplicate():
		if not is_instance_valid(b):
			_thrown.erase(b)
			continue
		b.set_meta("v_prev", b.get_meta("v"))
		b.set_meta("v", b.linear_velocity)
	_update_hud()
	if _shots != "":
		_auto_shots()


# --- throwing ---------------------------------------------------------------------------

func _throw(from: Vector3, v: Vector3) -> void:
	var th: Array = THINGS[_thing]
	var mass: float = th[1]
	var size: float = th[2]
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.contact_monitor = true
	rb.max_contacts_reported = 4
	rb.continuous_cd = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = th[4]
	match th[3]:
		"sphere":
			_part(rb, _sphere_shape(size), _sphere_mesh(size), mat, Vector3.ZERO)
		"cylinder":
			_part(rb, _cyl_shape(size * 0.5, size * 1.7), _cyl_mesh(size * 0.5, size * 1.7), mat, Vector3.ZERO)
		"bottle":
			_part(rb, _cyl_shape(size * 0.45, size * 2.6), _cyl_mesh(size * 0.45, size * 2.6), mat, Vector3.ZERO)
			_part(rb, null, _cyl_mesh(size * 0.17, size * 1.1), mat, Vector3(0, size * 1.8, 0))
		"chair":
			var s := size
			_part(rb, _box_shape(Vector3(s, s * 0.08, s)), _box_mesh(Vector3(s, s * 0.08, s)), mat, Vector3.ZERO)
			_part(rb, _box_shape(Vector3(s, s, s * 0.08)), _box_mesh(Vector3(s, s, s * 0.08)), mat, Vector3(0, s * 0.5, -s * 0.46))
			for x in [-1, 1]:
				for z in [-1, 1]:
					_part(rb, _box_shape(Vector3(s * 0.08, s, s * 0.08)), _box_mesh(Vector3(s * 0.08, s, s * 0.08)), mat, Vector3(x * s * 0.44, -s * 0.5, z * s * 0.44))
	add_child(rb)
	rb.global_position = from
	rb.linear_velocity = v
	rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	rb.set_meta("v", v)
	rb.set_meta("v_prev", v)
	rb.body_entered.connect(func(other: Node) -> void: _on_hit(rb, other))
	_thrown.append(rb)
	while _thrown.size() > 40:
		var old: RigidBody3D = _thrown.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _on_hit(rb: RigidBody3D, other: Node) -> void:
	if not other.has_meta("guy") or rb.get_meta("done", false):
		return
	rb.set_meta("done", true)          # one blow per throw; after that it just bounces off
	var v: Vector3 = rb.get_meta("v_prev")     # reported a tick late: the speed before
	var v2: Vector3 = rb.get_meta("v")
	if v2.length() > v.length():
		v = v2
	for g in _guys:
		if g.i == other.get_meta("guy") and not g.down:
			g.body.hit(rb.global_position, v * rb.mass * 1.5)


func _part(rb: RigidBody3D, shape: Shape3D, mesh: Mesh, mat: Material, at: Vector3) -> void:
	if shape:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = at
		rb.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	rb.add_child(mi)


func _sphere_shape(r: float) -> Shape3D:
	var s := SphereShape3D.new()
	s.radius = r
	return s


func _sphere_mesh(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _cyl_shape(r: float, h: float) -> Shape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return s


func _cyl_mesh(r: float, h: float) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m


func _box_shape(size: Vector3) -> Shape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


func _box_mesh(size: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = size
	return m


## One of the current thing at each of them, from the camera's side, at chest height.
func _throw_at_all() -> void:
	for g in _guys:
		if g.down:
			continue
		var p: Vector3 = g.root.position
		var side := (_cam.position - p)
		side.y = 0.0
		var start := p + side.normalized() * 1.6 + Vector3(0, 1.3, 0)
		var aim := p + (g.vel as Vector3) * 0.12 + Vector3(0, 1.2, 0)
		var t := start.distance_to(aim) / _force
		_throw(start, (aim - start) / t + Vector3(0, 4.9 * t, 0))


# --- input and HUD ----------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			var from := _cam.project_ray_origin(e.position)
			var dir := _cam.project_ray_normal(e.position)
			_throw(from + dir * 0.6, dir * _force + Vector3(0, 1.0, 0))
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_dist = maxf(2.5, _dist * 0.9)
			_place_cam()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_dist = minf(25.0, _dist * 1.1)
			_place_cam()
	elif e is InputEventMouseMotion and _dragging:
		_yaw -= e.relative.x * 0.006
		_pitch = clampf(_pitch - e.relative.y * 0.006, -1.3, 0.2)
		_place_cam()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				_thing = e.keycode - KEY_1
			KEY_M:
				_mode = (_mode + 1) % MODES.size()
			KEY_T:
				_slow = not _slow
				Engine.time_scale = 0.25 if _slow else 1.0
			KEY_R:
				_reset()
			KEY_SPACE:
				_throw_at_all()


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	ui.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	for i in 3:
		var row := HBoxContainer.new()
		col.add_child(row)
		var who := Label.new()
		who.text = "Pote %d — ivresse" % (i + 1)
		who.custom_minimum_size.x = 150
		row.add_child(who)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.01
		sl.value = START[i][0]
		sl.custom_minimum_size = Vector2(200, 22)
		sl.focus_mode = Control.FOCUS_NONE
		row.add_child(sl)
		var val := Label.new()
		val.text = "%d %%" % roundi(sl.value * 100)
		row.add_child(val)
		sl.value_changed.connect(func(v: float) -> void:
			val.text = "%d %%" % roundi(v * 100)
			if _guys.size() > i:
				_guys[i].body.drunk = v
				_guys[i].groove.drunk = v
				_guys[i].balance.drunk = v)
		_sliders.append(sl)
	var frow := HBoxContainer.new()
	col.add_child(frow)
	var fl := Label.new()
	fl.text = "Force du lancer"
	fl.custom_minimum_size.x = 150
	frow.add_child(fl)
	var fs := HSlider.new()
	fs.min_value = 4.0
	fs.max_value = 25.0
	fs.step = 0.5
	fs.value = _force
	fs.custom_minimum_size = Vector2(200, 22)
	fs.focus_mode = Control.FOCUS_NONE
	frow.add_child(fs)
	_force_lbl = Label.new()
	frow.add_child(_force_lbl)
	fs.value_changed.connect(func(v: float) -> void: _force = v)
	_thing_lbl = Label.new()
	col.add_child(_thing_lbl)
	_hud = Label.new()
	col.add_child(_hud)
	var help := Label.new()
	help.text = "Clic gauche : lancer · clic droit glissé : tourner · molette : zoom\nZQSD / flèches : se déplacer · [A]/[E] descendre/monter · [Maj] plus vite\n[1-5] objet · [Espace] un sur chacun · [M] déplacement · [T] ralenti · [R] tout relever"
	help.add_theme_font_size_override("font_size", 13)
	col.add_child(help)


func _update_hud() -> void:
	if _hud == null:
		return
	_force_lbl.text = "%.1f m/s" % _force
	var names := []
	for k in THINGS.size():
		names.append(("[%s]" if k == _thing else "%s") % ("%d %s" % [k + 1, THINGS[k][0]]))
	_thing_lbl.text = "Objet : " + "  ".join(names) + "   (%.1f kg)" % THINGS[_thing][1]
	var lines := ["Déplacement : %s%s" % [MODES[_mode], "   · RALENTI" if _slow else ""]]
	for g in _guys:
		lines.append("Pote %d : dos penché %2.0f° (max 2 s : %2.0f°)%s" % [g.i + 1, rad_to_deg(g.body.spine.bend.length()), g.peak, "  — par terre" if g.down else ("  — se rattrape (%d pas)" % g.balance.steps if g.balance.active else "")])
	_hud.text = "\n".join(lines)


# --- --shots ----------------------------------------------------------------------------

var _shot_i := 0
const SHOT_AT := [[1.5, "avant"], [2.05, "coup_1"], [2.3, "coup_2"], [2.7, "coup_3"], [3.5, "apres"]]


func _auto_shots() -> void:
	if _t >= 2.0 and not has_meta("thrown"):
		set_meta("thrown", true)
		_throw_at_all()
	if _shot_i >= SHOT_AT.size() or _t < SHOT_AT[_shot_i][0]:
		return
	var shot: String = SHOT_AT[_shot_i][1]
	_shot_i += 1
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_shots, shot])
	var s := []
	for g in _guys:
		s.append("%.0f°%s" % [g.peak, " (par terre)" if g.down else ""])
	print("SHOT ", shot, "  ", ", ".join(s))
	if _shot_i >= SHOT_AT.size():
		get_tree().quit()
