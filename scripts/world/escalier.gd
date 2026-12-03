extends Node3D

## Sandbox: a staircase up to a mezzanine. The potes go up, stand about on top, come back
## down, stand about below, and again; up on the left, down on the right. Their feet find
## the steps (StairFeet): sober they climb clean, drunk they lift their feet less and late,
## catch a toe on a step and stumble (Balance + RecoverySteps), and now and then go down
## (LimpBody) and roll down a few steps.
##
## Controls: right drag turn the camera, wheel zoom, ZQSD / arrows move the camera ([A]/[E]
## down/up, [Maj] faster), left click give the pote under the mouse a shove, [T] slow
## motion, [R] start again.
##
## Run: Godot --path . res://scenes/escalier.tscn [-- --potes=12 --ivresse=0.5]

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 6.0
const WALK := 1.0
const ON_STAIRS := 0.65         # of his speed, on the steps
const CAM_SPEED := 4.0
const CAM_FAST := 3.0
const THINK := Vector2(0.25, 0.4)
const ELBOW_ROOM := 0.75
## The stairs: along +z from z = 0, STEPS steps up to the mezzanine.
const RISE := 0.17
const RUN := 0.3
const STEPS := 10
const WIDTH := 2.4
const MEZZ := Rect2(-4.0, 0.0, 8.0, 3.0)        # x, z from the top of the stairs, size
const LANE := 0.5               # m off the middle: up on the left (-x), down on the right
const BODY_FOLLOW := 10.0       # 1/s the body follows the slope
## Tripping.
const STUB_PUSH := Vector2(0.3, 1.0)    # m/s forwards when a toe catches: sober .. smashed
const CARRY := 0.6              # of his walking speed that goes into a stumble
const MISSTEP := 0.08           # chance per decision going down, smashed (by drunk²)
const MISSTEP_PUSH := 1.0
const DOWN_TIME := Vector2(3.0, 5.0)
const RISE_FROM := 1.4
const SHOVE := 1.3

enum { WAIT, WALKING }


class Pote:
	var id := 0
	var drunk := 0.0
	var root: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var body: FloppyBody
	var groove: GrooveWalk
	var feet: StairFeet
	var balance: Balance
	var solid: AnimatableBody3D
	var label: Label3D
	var vel := Vector3.ZERO
	var avoid := Vector3.ZERO
	var state := 0
	var wait := 0.0
	var think := 0.0
	var path: Array[Vector3] = []
	var going_up := true
	var down := false
	var down_t := 0.0
	var doll: LimpBody
	var rise := 1.0
	var rise_way := -1.0
	var stun := 0.0


var _potes: Array[Pote] = []
var _scene: PackedScene
var _count := 10
var _mean_drunk := 0.45
var _slow := false
var _stubs := 0
var _falls := 0
var _ups := 0
var _cam: Camera3D
var _yaw := 1.15
var _pitch := -0.3
var _dist := 10.0
var _focus := Vector3(0, 1.0, 1.5)
var _dragging := false
var _hud: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _tick := 0
var _ground_fn: Callable


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--potes="):
			_count = clampi(int(a.get_slice("=", 1)), 1, 20)
		elif a.begins_with("--ivresse="):
			_mean_drunk = clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
	_ground_fn = ground
	_stage()
	_scene = load(MODEL)
	_build_ui()
	_start()


# --- the place --------------------------------------------------------------------------

func _top() -> float:
	return STEPS * RISE


func _len() -> float:
	return STEPS * RUN


## Height of the floor at (x, z): the steps, the mezzanine, or the ground.
func ground(x: float, z: float) -> float:
	var top := _top()
	var l := _len()
	if absf(x) <= WIDTH * 0.5 and z >= 0.0 and z < l:
		return minf(top, (floorf(z / RUN) + 1.0) * RISE)
	if z >= l and z <= l + MEZZ.size.y and x >= MEZZ.position.x and x <= MEZZ.position.x + MEZZ.size.x:
		return top
	return 0.0


## The smooth height the body is carried at: the slope of the stairs, not each step.
func slope(x: float, z: float) -> float:
	var l := _len()
	if absf(x) <= WIDTH * 0.5 + 0.2 and z > -0.15 and z < l:
		return clampf((z + 0.15) / (l + 0.15), 0.0, 1.0) * _top()
	return ground(x, z)


func _on_stairs(p: Vector3) -> bool:
	return absf(p.x) <= WIDTH * 0.5 + 0.2 and p.z > -0.2 and p.z < _len() + 0.1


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
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.42, 0.36, 0.3)
	_block(Vector3(0, -0.5, 0), Vector3(60, 1, 60), floor_mat)
	var a := StandardMaterial3D.new()
	a.albedo_color = Color(0.55, 0.35, 0.2)
	var b := StandardMaterial3D.new()
	b.albedo_color = Color(0.48, 0.3, 0.17)
	for i in STEPS:
		var h := (i + 1) * RISE
		_block(Vector3(0, h * 0.5, i * RUN + RUN * 0.5), Vector3(WIDTH, h, RUN), a if i % 2 == 0 else b)
	var mz := StandardMaterial3D.new()
	mz.albedo_color = Color(0.4, 0.33, 0.28)
	var top := _top()
	_block(Vector3(MEZZ.position.x + MEZZ.size.x * 0.5, top * 0.5, _len() + MEZZ.size.y * 0.5), Vector3(MEZZ.size.x, top, MEZZ.size.y), mz)
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_place_cam()


func _block(at: Vector3, size: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	sb.position = at
	add_child(sb)


func _place_cam() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.position = _focus + dir * _dist
	_cam.look_at(_focus)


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
	_focus.x = clampf(_focus.x, -25.0, 25.0)
	_focus.z = clampf(_focus.z, -25.0, 25.0)
	_focus.y = clampf(_focus.y, 0.1, 6.0)
	_place_cam()


# --- setting it up ----------------------------------------------------------------------

func _start() -> void:
	for p in _potes:
		if p.doll and is_instance_valid(p.doll):
			p.doll.queue_free()
		if p.root and is_instance_valid(p.root):
			p.root.queue_free()
	_potes.clear()
	_stubs = 0
	_falls = 0
	_ups = 0
	for i in _count:
		var p := Pote.new()
		p.id = i
		p.drunk = clampf(_mean_drunk + randf_range(-0.3, 0.3), 0.0, 1.0)
		var top := i % 2 == 1
		var at := _top_spot() if top else _bottom_spot()
		_build(p, at, randf() * TAU)
		p.state = WAIT
		p.wait = randf_range(0.0, 4.0)
		p.think = randf_range(0.0, THINK.y)
		_potes.append(p)


func _bottom_spot() -> Vector3:
	return Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-5.0, -1.5))


func _top_spot() -> Vector3:
	var l := _len()
	return Vector3(randf_range(MEZZ.position.x + 0.5, MEZZ.position.x + MEZZ.size.x - 0.5), _top(), randf_range(l + 0.7, l + MEZZ.size.y - 0.4))


func _build(p: Pote, at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(at.x, slope(at.x, at.z), at.z)
	root.rotation.y = yaw
	var inst := _scene.instantiate() as Node3D
	inst.scale = Vector3.ONE * SCALE
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for n in ["idle", "walk"]:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	ap.play("idle")
	ap.seek(randf() * 2.0)
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	# The walk, the feet on the steps, the feet catching his balance, the floppy body.
	var groove := GrooveWalk.new()
	groove.player = ap
	groove.drunk = p.drunk
	sk.add_child(groove)
	var feet := StairFeet.new()
	feet.body = root
	feet.ground = _ground_fn
	feet.drunk = p.drunk
	sk.add_child(feet)
	var balance := Balance.new()
	balance.drunk = p.drunk
	var steps := RecoverySteps.new()
	steps.balance = balance
	steps.body = root
	sk.add_child(steps)
	var body := FloppyBody.new()
	body.drunk = p.drunk
	body.catches = true
	sk.add_child(body)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var solid := AnimatableBody3D.new()
	solid.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	solid.add_child(cs)
	root.add_child(solid)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.outline_size = 8
	label.position = Vector3(0, 2.1, 0)
	label.text = "%d %%" % roundi(p.drunk * 100)
	label.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.3), p.drunk)
	root.add_child(label)
	p.root = root
	p.anim = ap
	p.skel = sk
	p.body = body
	p.groove = groove
	p.feet = feet
	p.balance = balance
	p.solid = solid
	p.label = label
	p.vel = Vector3.ZERO
	p.down = false
	p.doll = null
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(p, point, impulse))
	feet.stubbed.connect(func(_side: int, _at: Vector3) -> void: _stub(p))


# --- going up and down ------------------------------------------------------------------

## A trip from where he is: up if he is below, down if he is on top. Up on the left, down
## on the right, so they don't walk into each other on the steps.
func _plan(p: Pote) -> void:
	var at := p.root.position
	var l := _len()
	p.going_up = at.y < _top() * 0.5
	p.path.clear()
	var lane := -LANE if p.going_up else LANE
	if p.going_up:
		if not _on_stairs(at):
			p.path.append(Vector3(lane, 0.0, -0.7))
		p.path.append(Vector3(lane, 0.0, l + 0.45))
		p.path.append(_top_spot())
	else:
		if not _on_stairs(at):
			p.path.append(Vector3(lane, 0.0, l + 0.45))
		p.path.append(Vector3(lane, 0.0, -0.7))
		p.path.append(_bottom_spot())
	p.state = WALKING


func _physics_process(dt: float) -> void:
	_tick += 1
	var n := _potes.size()
	for p in _potes:
		if p.down:
			p.down_t -= dt
			if p.down_t <= 0.0:
				_get_up(p)
			continue
		if p.rise < 1.0:
			p.rise = minf(1.0, p.rise + dt * 1.6)
			var e := p.rise * p.rise * (3.0 - 2.0 * p.rise)
			p.root.rotation.x = p.rise_way * RISE_FROM * (1.0 - e)
		p.think -= dt
		if p.think <= 0.0:
			p.think = randf_range(THINK.x, THINK.y)
			_think(p)
		var want := Vector3.ZERO
		var bal := p.balance
		if bal.active:
			bal.step(p.root.position, p.root.basis, dt)
			if bal.failed:
				p.body.fall()
				continue
		elif p.stun > 0.0:
			p.stun -= dt
		else:
			match p.state:
				WAIT:
					p.wait -= dt
					if p.wait <= 0.0:
						_plan(p)
				WALKING:
					if p.path.is_empty():
						p.state = WAIT
						p.wait = randf_range(2.0, 5.0)
						if p.going_up:
							_ups += 1
					else:
						var to := p.path[0] - p.root.position
						to.y = 0.0
						var d := to.length()
						if d < (0.5 if p.path.size() == 1 else 0.25):
							p.path.pop_front()
						else:
							var speed := WALK * (1.0 - 0.3 * p.drunk)
							if _on_stairs(p.root.position):
								speed *= ON_STAIRS
							want = to / d * minf(speed, d * 2.0 + 0.2)
		var v := p.vel.move_toward(want, (ACCEL if want.length() >= p.vel.length() else BRAKE) * dt)
		p.vel = v
		if n > 1:
			var o := _potes[(p.id + 1 + _tick % maxi(1, n - 1)) % n]
			if o != p and not o.down and not bal.active and absf(o.root.position.y - p.root.position.y) < 0.6:
				var away := p.root.position - o.root.position
				away.y = 0.0
				var gap := away.length()
				if gap < ELBOW_ROOM and gap > 0.01:
					p.avoid = away / gap * ((ELBOW_ROOM - gap) * 3.0)
		p.avoid *= 0.9
		if bal.active:
			p.avoid = Vector3.ZERO
		var pos := p.root.position + (v + bal.u + p.avoid) * dt
		# Carried along the slope; never sunk into a step.
		var h := slope(pos.x, pos.z)
		pos.y = lerpf(p.root.position.y, h, 1.0 - exp(-dt * BODY_FOLLOW))
		p.root.position = pos
		if v.length() > 0.1:
			p.root.rotation.y = rotate_toward(p.root.rotation.y, atan2(v.x, v.z), TURN_RATE * dt)
		var ap := p.anim
		if v.length() > 0.15:
			ap.speed_scale = maxf(0.4, v.length() / ANIM_STRIDE)
			if ap.current_animation != "walk":
				ap.play("walk", 0.2)
		else:
			ap.speed_scale = 1.0
			if ap.current_animation != "idle":
				ap.play("idle", 0.3)
	_hud_t -= dt / maxf(0.05, Engine.time_scale)
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_update_hud()


func _think(p: Pote) -> void:
	var eff := p.body.unsteady()
	p.balance.drunk = eff
	p.groove.drunk = eff
	p.feet.drunk = eff
	# Going down drunk, a foot now and then lands on the edge of a step and slips off.
	if p.state == WALKING and not p.going_up and _on_stairs(p.root.position) and not p.balance.active:
		if randf() < MISSTEP * eff * eff:
			_shaken(p, p.root.basis.z * MISSTEP_PUSH * randf_range(0.7, 1.2))
			_stubs += 1


## His toe caught a step: thrown forwards, as hard as he is drunk.
func _stub(p: Pote) -> void:
	if p.down or p.balance.active:
		return
	_stubs += 1
	var d := p.body.unsteady()
	_shaken(p, p.root.basis.z * lerpf(STUB_PUSH.x, STUB_PUSH.y, d) * randf_range(0.8, 1.2))


# --- down and up again ------------------------------------------------------------------

func _fall(p: Pote, point: Vector3, impulse: Vector3) -> void:
	if p.down:
		return
	p.down = true
	p.down_t = randf_range(DOWN_TIME.x, DOWN_TIME.y)
	_falls += 1
	p.solid.collision_layer = 0
	var bal := p.balance
	p.doll = LimpBody.create(self, p.skel, p.vel + bal.u * 0.3, point, impulse, bal.u)
	bal.reset()


func _get_up(p: Pote) -> void:
	var at := p.root.position
	var yaw := randf() * TAU
	var way := -1.0
	if p.doll and is_instance_valid(p.doll):
		var hips: RigidBody3D = p.doll.bodies.get("Hips")
		var chest: RigidBody3D = p.doll.bodies.get("Spine1")
		if hips and chest:
			var along := chest.global_position - hips.global_position
			along.y = 0.0
			if along.length() > 0.05:
				along = along.normalized()
				var front := p.skel.global_basis * p.skel.get_bone_global_pose(_hips_bone(p.skel)).basis.z
				way = -1.0 if front.y > 0.0 else 1.0
				yaw = atan2(along.x * way, along.z * way)
				at = hips.global_position - along * 0.5
			else:
				at = hips.global_position
		p.doll.queue_free()
	p.root.queue_free()
	_build(p, at, yaw)
	p.rise = 0.0
	p.rise_way = way
	p.root.rotation.x = way * RISE_FROM
	p.stun = randf_range(0.8, 1.5)
	p.state = WAIT
	p.wait = randf_range(0.5, 1.5)
	p.think = 0.1


func _hips_bone(sk: Skeleton3D) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == "Hips" or n.ends_with(":Hips") or n.ends_with("_Hips"):
			return i
	return 0


# --- input and HUD ----------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_shove_at(e.position)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_dist = maxf(2.5, _dist * 0.9)
			_place_cam()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_dist = minf(40.0, _dist * 1.1)
			_place_cam()
	elif e is InputEventMouseMotion and _dragging:
		_yaw -= e.relative.x * 0.006
		_pitch = clampf(_pitch - e.relative.y * 0.006, -1.3, 0.2)
		_place_cam()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_T:
				_slow = not _slow
				Engine.time_scale = 0.25 if _slow else 1.0
			KEY_R:
				_start()


func _shove_at(at: Vector2) -> void:
	var from := _cam.project_ray_origin(at)
	var dir := _cam.project_ray_normal(at)
	var best: Pote = null
	var best_d := 0.5
	for p in _potes:
		if p.down:
			continue
		var c := p.root.position + Vector3(0, 1.0, 0)
		var d := (c - from - dir * dir.dot(c - from)).length()
		if d < best_d:
			best_d = d
			best = p
	if best != null:
		var push := Vector3(dir.x, 0.0, dir.z).normalized() * SHOVE
		best.body.hit(best.root.position + Vector3(0, 1.2, 0), push * 70.0)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	ui.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	_count_lbl = _slider(col, "Potes", 1, 20, 1, _count, func(v: float) -> void:
		_count = roundi(v)
		_count_lbl.text = "%d" % _count
		_start())
	_count_lbl.text = "%d" % _count
	_drunk_lbl = _slider(col, "Ivresse moyenne", 0.0, 1.0, 0.01, _mean_drunk, func(v: float) -> void:
		_mean_drunk = v
		_drunk_lbl.text = "%d %%" % roundi(v * 100)
		_start())
	_drunk_lbl.text = "%d %%" % roundi(_mean_drunk * 100)
	_hud = Label.new()
	col.add_child(_hud)
	var help := Label.new()
	help.text = "Clic gauche : bousculer un pote · clic droit glissé : tourner · molette : zoom\nZQSD / flèches : se déplacer · [A]/[E] descendre/monter · [Maj] plus vite\n[T] ralenti · [R] recommencer"
	help.add_theme_font_size_override("font_size", 13)
	col.add_child(help)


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


func _update_hud() -> void:
	if _hud == null:
		return
	var down := 0
	for p in _potes:
		if p.down:
			down += 1
	_hud.text = "%d img/s%s\nMontées : %d · pieds accrochés : %d · chutes : %d · à terre : %d" % [
		roundi(Engine.get_frames_per_second()), "   · RALENTI" if _slow else "", _ups, _stubs, _falls, down]


## Thrown off his stride: the way he was walking goes into the stumble (Balance only knows
## the speed it is given), and he stops walking under his own steam.
func _shaken(p: Pote, dv: Vector3) -> void:
	p.balance.push(dv + p.vel * CARRY)
	p.vel = Vector3.ZERO
