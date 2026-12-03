extends Node3D

## Short recorded scenes of the new character and its floppy body, to make GIFs.
##
## Run: Godot --path . res://scenes/perso_clips.tscn -- --clip=<name> --out=<folder>
## Saves out/<frame>.png at 20 images a second, then quits.
## Clips: rond (walking round in circles), arret (walking then stopping), balle (hit while
## standing), balle_marche (hit while walking), gros_plan (the smashed one up close:
## walking, a ball in the chest, stopping), chute (a heavy ball: the softer ones go down).

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 5.0
const BRAKE := 9.0
const TURN_RATE := 5.0          # rad/s
const STEP := 3                 # one picture every 3 physics ticks: 20 a second
const DRUNK := [[0.0, "à jeun"], [0.5, "pompette"], [1.0, "bourré"]]

var _clip := "rond"
var _out := ""
var _len := 5.0
var _guys: Array = []
var _cam: Camera3D
var _t := 0.0
var _tick := 0
var _frame := 0
var _thrown := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			_clip = a.substr(7)
		elif a.begins_with("--out="):
			_out = a.substr(6)
	Engine.max_fps = 60
	_stage()
	var scene: PackedScene = load(MODEL)
	match _clip:
		"rond":
			_len = 6.5
			for i in 3:
				_add(scene, i, Vector3(-3.2 + 3.2 * i, 0, 1.3), PI * 0.5)
			_camera(Vector3(0, 5.2, 7.8), Vector3(0, 0.4, 0))
		"arret":
			_len = 5.0
			for i in 3:
				_add(scene, i, Vector3(-3.5, 0, -2.2 + 2.2 * i), PI * 0.5)
			_camera(Vector3(0.6, 3.0, 9.0), Vector3(0.2, 0.7, 0))
		"balle":
			_len = 4.0
			for i in 3:
				_add(scene, i, Vector3(-2.4 + 2.4 * i, 0, 0), 0.0)
			_camera(Vector3(0, 1.7, 7.0), Vector3(0, 1.0, 0))
		"balle_marche":
			_len = 4.5
			for i in 3:
				_add(scene, i, Vector3(-2.4 + 2.4 * i, 0, -4.5), 0.0)
			_camera(Vector3(0, 1.9, 7.5), Vector3(0, 1.0, -1.0))
		"chute":
			_len = 5.0
			for i in 3:
				_add(scene, i, Vector3(-2.6 + 2.6 * i, 0, -4.0), 0.0)
			_camera(Vector3(0.5, 2.6, 7.0), Vector3(0, 0.6, -1.0))
		"gros_plan":
			_len = 6.0
			_add(scene, 2, Vector3(-2.6, 0, 0), PI * 0.5)
			_camera(Vector3(0.2, 1.3, 4.2), Vector3(0.2, 0.95, 0))


## Where each one wants to go at time t (velocity, m/s).
func _wish(g: Dictionary, t: float) -> Vector3:
	match _clip:
		"rond":
			var c: Vector3 = g.home - Vector3(0, 0, 1.3)
			var r: Vector3 = g.root.position - c
			r.y = 0.0
			var tangent := Vector3(-r.z, 0, r.x).normalized()
			return tangent * 1.0 + r.normalized() * (1.3 - r.length()) * 2.0
		"arret":
			return Vector3(1.0, 0, 0) if g.root.position.x < 1.0 - _stop_dist(g) else Vector3.ZERO
		"balle":
			return Vector3.ZERO
		"balle_marche", "chute":
			return Vector3(0, 0, 1.0)
		"gros_plan":
			return Vector3(0.9, 0, 0) if t < 3.4 else Vector3.ZERO
	return Vector3.ZERO


func _events(t: float) -> void:
	match _clip:
		"balle":
			_once("b", t > 0.8, func() -> void:
				for g in _guys:
					_throw_at(g, Vector3(-1.5, 0.0, 0.0)))
		"balle_marche":
			_once("b", t > 1.6, func() -> void:
				for g in _guys:
					_throw_at(g, Vector3(-1.5, 0.0, 0.3)))
		"chute":
			_once("b", t > 1.6, func() -> void:
				for g in _guys:
					_throw_at(g, Vector3(-1.8, 0.1, 0.2), 5.0, 0.2, 9.0))
		"gros_plan":
			_once("b", t > 1.6, func() -> void: _throw_at(_guys[0], Vector3(1.6, 0.05, 0.0)))


func _stop_dist(g: Dictionary) -> float:
	var v: float = g.vel.length()
	return v * v / (2.0 * BRAKE)


func _once(key: String, cond: bool, f: Callable) -> void:
	if cond and not _thrown.has(key):
		_thrown[key] = true
		f.call()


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


func _camera(at: Vector3, look: Vector3) -> void:
	_cam = Camera3D.new()
	_cam.fov = 40
	add_child(_cam)
	_cam.position = at
	_cam.look_at(look)


func _add(scene: PackedScene, kind: int, at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at
	root.rotation.y = yaw
	var inst := scene.instantiate() as Node3D
	inst.scale = Vector3.ONE * SCALE
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for n in ["idle", "walk"]:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.play("idle")
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var body := FloppyBody.new()
	body.drunk = DRUNK[kind][0]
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
	solid.set_meta("guy", _guys.size())
	root.add_child(solid)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.outline_size = 12
	label.position = Vector3(0, 2.15, 0)
	label.text = DRUNK[kind][1]
	root.add_child(label)
	var g := {"root": root, "anim": ap, "body": body, "vel": Vector3.ZERO, "push": Vector3.ZERO, "home": at,
		"solid": solid, "skel": sk, "down": false}
	body.knocked.connect(func(dv: Vector3) -> void: g.push += dv)
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(g, point, impulse))
	_guys.append(g)


## A ball at his chest, thrown from `from` (relative to him), 14 m/s.
func _throw_at(g: Dictionary, from: Vector3, mass := 0.6, radius := 0.09, speed := 14.0) -> void:
	var p: Vector3 = g.root.position
	var start := p + from + Vector3(0, 1.25, 0)
	var t := from.length() / speed
	var gv: Vector3 = g.vel
	var aim: Vector3 = p + gv * t + Vector3(0, 1.2, 0)
	var ball := RigidBody3D.new()
	ball.mass = mass
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	ball.continuous_cd = true
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = radius
	cs.shape = sp
	ball.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.2, 0.15)
	mi.material_override = mat
	ball.add_child(mi)
	add_child(ball)
	ball.global_position = start
	var v: Vector3 = (aim - start) / t + Vector3(0, 0.5 * 9.8 * t, 0)
	ball.linear_velocity = v
	ball.set_meta("v", v)
	ball.set_meta("v_prev", v)
	ball.body_entered.connect(func(other: Node) -> void:
		if other.has_meta("guy") and not ball.get_meta("done", false):
			ball.set_meta("done", true)
			var bv: Vector3 = ball.get_meta("v_prev")
			var gg: Dictionary = _guys[other.get_meta("guy")]
			gg.body.hit(ball.global_position, bv * ball.mass * 1.5))
	_guys[0].set("balls", true)
	var tracker := func() -> void: pass
	ball.set_meta("track", true)


## His muscles can't take it: he goes limp and falls, carried by his own speed and the hit.
func _fall(g: Dictionary, point: Vector3, impulse: Vector3) -> void:
	if g.down:
		return
	g.down = true
	(g.solid as AnimatableBody3D).collision_layer = 0
	LimpBody.create(self, g.skel, g.vel + g.push, point, impulse)


func _physics_process(dt: float) -> void:
	_t += dt
	_tick += 1
	_events(_t)
	for b in get_children():
		if b is RigidBody3D:
			b.set_meta("v_prev", b.get_meta("v"))
			b.set_meta("v", b.linear_velocity)
	for g in _guys:
		if g.down:
			continue
		var want := _wish(g, _t)
		var v: Vector3 = g.vel
		var rate := ACCEL if want.length() >= v.length() else BRAKE
		v = v.move_toward(want, rate * dt)
		g.vel = v
		g.root.position += (v + g.push) * dt
		g.push = g.push * exp(-dt * 5.0)
		if v.length() > 0.1:
			var yaw := atan2(v.x, v.z)
			g.root.rotation.y = rotate_toward(g.root.rotation.y, yaw, TURN_RATE * dt)
		var ap: AnimationPlayer = g.anim
		var spd := v.length()
		if spd > 0.15:
			ap.speed_scale = maxf(0.4, spd / ANIM_STRIDE)
			if ap.current_animation != "walk":
				ap.play("walk", 0.15)
		else:
			ap.speed_scale = 1.0
			if ap.current_animation != "idle":
				ap.play("idle", 0.25)
	if _out != "" and _tick % STEP == 0:
		var n := _frame
		_frame += 1
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [_out, n])
	if _t >= _len:
		print("CLIP ", _clip, " ", _frame, " frames")
		get_tree().quit()
