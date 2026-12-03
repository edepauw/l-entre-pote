extends Node3D

## Sandbox: a dance floor. A juke-box plays (you see the beat: the floor and the juke-box
## light up on it), the potes walk onto the floor, each to a free place, turn to the
## juke-box and dance (DanceMoves) for a while, then go and stand at the side and come back.
## They all dance to the same beat, each his own way; drunk, late and loose, and now and
## then a move too far: he has to catch himself (Balance + RecoverySteps) or goes down.
##
## Controls: right drag turn the camera, wheel zoom, ZQSD / arrows move the camera ([A]/[E]
## down/up, [Maj] faster), left click give the pote under the mouse a shove, [T] slow
## motion, [R] start again.
##
## Run: Godot --path . res://scenes/piste.tscn [-- --potes=12 --ivresse=0.5 --bpm=120]

const MODEL := "res://models/potes/perso_metal.glb"
const JUKEBOX := "res://models/bar/jukebox.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 6.0
const WALK := 1.0
const CAM_SPEED := 4.0
const CAM_FAST := 3.0
const THINK := Vector2(0.25, 0.4)
const ELBOW_ROOM := 0.75
const FLOOR_R := 3.2            # the dance floor
const SPOT_GAP := 0.95          # m between two places on it
const SIDE_R := Vector2(4.6, 6.0)       # where they stand about when not dancing
const DANCE_TIME := Vector2(15.0, 40.0)
const REST_TIME := Vector2(4.0, 12.0)
const EASE_IN := 0.8            # s to get going
const EASE_OUT := 0.4
const TOO_FAR := 0.07           # chance per beat, smashed (by drunk³), of a move too far
const TOO_FAR_PUSH := Vector2(0.45, 1.0)
const DOWN_TIME := Vector2(3.0, 5.0)
const RISE_FROM := 1.4
const SHOVE := 1.3

enum { REST, GOING, DANCING, LEAVING }


class Pote:
	var id := 0
	var drunk := 0.0
	var root: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var body: FloppyBody
	var groove: GrooveWalk
	var dance: DanceMoves
	var balance: Balance
	var solid: AnimatableBody3D
	var label: Label3D
	var vel := Vector3.ZERO
	var avoid := Vector3.ZERO
	var state := 0
	var timer := 0.0
	var think := 0.0
	var goal := Vector3.ZERO
	var spot := -1
	var facing := 0.0
	var last_beat := 0
	var down := false
	var down_t := 0.0
	var doll: LimpBody
	var rise := 1.0
	var rise_way := -1.0
	var stun := 0.0


var _potes: Array[Pote] = []
var _spots: Array[Vector3] = []
var _taken: Array[int] = []
var _scene: PackedScene
var _count := 12
var _mean_drunk := 0.4
var _bpm := 120.0
var _clock := 0.0
var _slow := false
var _falls := 0
var _cam: Camera3D
var _yaw := 0.6
var _pitch := -0.45
var _dist := 11.0
var _focus := Vector3(0, 0.8, 0)
var _dragging := false
var _hud: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _bpm_lbl: Label
var _tick := 0
var _floor_mat: StandardMaterial3D
var _light: OmniLight3D
var _juke_at := Vector3(0, 0, -FLOOR_R - 0.9)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--potes="):
			_count = clampi(int(a.get_slice("=", 1)), 1, 20)
		elif a.begins_with("--ivresse="):
			_mean_drunk = clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
		elif a.begins_with("--bpm="):
			_bpm = clampf(float(a.get_slice("=", 1)), 60.0, 180.0)
	_stage()
	_scene = load(MODEL)
	_build_ui()
	_start()


# --- the room ---------------------------------------------------------------------------

func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08, 0.07, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.5, 0.65)
	env.environment.ambient_light_energy = 0.5
	env.environment.glow_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 0.6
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
	fm.albedo_color = Color(0.25, 0.2, 0.18)
	fmesh.material_override = fm
	floor_.add_child(fmesh)
	add_child(floor_)
	# The dance floor: lights up on the beat.
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = FLOOR_R
	cyl.bottom_radius = FLOOR_R
	cyl.height = 0.02
	cyl.radial_segments = 48
	disc.mesh = cyl
	_floor_mat = StandardMaterial3D.new()
	_floor_mat.albedo_color = Color(0.2, 0.12, 0.3)
	_floor_mat.emission_enabled = true
	_floor_mat.emission = Color(0.9, 0.3, 1.0)
	disc.material_override = _floor_mat
	disc.position.y = 0.0
	add_child(disc)
	# The juke-box, with its light.
	var jb_scene := load(JUKEBOX) as PackedScene
	if jb_scene:
		var jb := jb_scene.instantiate() as Node3D
		add_child(jb)
		var aabb := _aabb(jb)
		var s := 1.5 / maxf(0.01, aabb.size.y)
		jb.scale = Vector3.ONE * s
		jb.position = _juke_at - Vector3(0, aabb.position.y * s, 0)
	_light = OmniLight3D.new()
	_light.position = _juke_at + Vector3(0, 1.6, 0.6)
	_light.omni_range = 7.0
	_light.light_color = Color(1.0, 0.5, 0.9)
	add_child(_light)
	# The places on the floor, in rings.
	_spots.clear()
	var r := 0.0
	while r <= FLOOR_R - 0.5:
		var n := maxi(1, int(TAU * r / SPOT_GAP))
		for k in n:
			var a := TAU * k / n + r
			_spots.append(Vector3(sin(a) * r, 0.0, cos(a) * r))
		r += SPOT_GAP
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_place_cam()


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform * mi.get_aabb()
		var p := mi.get_parent()
		while p != n and p is Node3D:
			b = (p as Node3D).transform * b
			p = p.get_parent()
		out = b if first else out.merge(b)
		first = false
	return out


func _place_cam() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.position = _focus + dir * _dist
	_cam.look_at(_focus)


func _process(_dt: float) -> void:
	# The beat, seen: the floor and the juke-box flash on it.
	var ph := fposmod(_clock * _bpm / 60.0, 1.0)
	var flash := (1.0 - ph) * (1.0 - ph)
	_floor_mat.emission_energy_multiplier = 0.15 + 1.2 * flash
	_light.light_energy = 0.6 + 2.5 * flash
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
	_taken.clear()
	_taken.resize(_spots.size())
	_taken.fill(-1)
	_falls = 0
	for i in _count:
		var p := Pote.new()
		p.id = i
		p.drunk = clampf(_mean_drunk + randf_range(-0.3, 0.3), 0.0, 1.0)
		_build(p, _side_spot(), randf() * TAU)
		p.state = REST
		p.timer = randf_range(0.0, 3.0)
		p.think = randf_range(0.0, THINK.y)
		_potes.append(p)


func _side_spot() -> Vector3:
	var a := randf_range(-PI * 0.8, PI * 0.8)       # not behind the juke-box
	var r := randf_range(SIDE_R.x, SIDE_R.y)
	return Vector3(sin(a) * r, 0.0, cos(a) * r)


func _build(p: Pote, at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(at.x, 0.0, at.z)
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
	var groove := GrooveWalk.new()
	groove.player = ap
	groove.drunk = p.drunk
	sk.add_child(groove)
	var dance := DanceMoves.new()
	dance.body = root
	dance.bpm = _bpm
	dance.drunk = p.drunk
	# His own way of dancing.
	dance.style = Vector4(randf_range(0.5, 1.2), randf_range(0.3, 1.2), randf_range(0.0, 1.0), randf_range(0.3, 1.2))
	dance.steps = randf_range(0.0, 1.0) if randf() < 0.6 else 0.0
	dance.arms = randi() % 4
	sk.add_child(dance)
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
	p.dance = dance
	p.balance = balance
	p.solid = solid
	p.label = label
	p.vel = Vector3.ZERO
	p.down = false
	p.doll = null
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(p, point, impulse))


# --- the dancing ------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_tick += 1
	_clock += dt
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
		var face := 0.0
		var turn := false
		var bal := p.balance
		var dance := p.dance
		var dancing := false
		if bal.active:
			bal.step(p.root.position, p.root.basis, dt)
			if bal.failed:
				p.body.fall()
				continue
		elif p.stun > 0.0:
			p.stun -= dt
		else:
			match p.state:
				REST:
					p.timer -= dt
					if p.timer <= 0.0:
						_go_dance(p)
				GOING, LEAVING:
					var to := p.goal - p.root.position
					to.y = 0.0
					var d := to.length()
					if d > 0.15:
						want = to / d * minf(WALK * (1.0 - 0.3 * p.drunk), d * 2.0 + 0.2)
					elif p.state == GOING:
						p.state = DANCING
						p.timer = randf_range(DANCE_TIME.x, DANCE_TIME.y)
					else:
						p.state = REST
						p.timer = randf_range(REST_TIME.x, REST_TIME.y)
				DANCING:
					dancing = true
					face = p.facing
					turn = true
					p.timer -= dt
					if p.timer <= 0.0:
						_leave_floor(p)
					else:
						# A move too far now and then, on the beat, as drunk as he is.
						var b := int(floorf(dance.beat))
						if b != p.last_beat:
							p.last_beat = b
							var d3 := p.drunk * p.drunk * p.drunk
							if randf() < TOO_FAR * d3:
								var a := randf() * TAU
								bal.push(Vector3(sin(a), 0.0, cos(a)) * lerpf(TOO_FAR_PUSH.x, TOO_FAR_PUSH.y, p.drunk))
		# Easing the dance in and out (out at once while his feet catch his balance).
		if dancing and not bal.active:
			dance.level = minf(1.0, dance.level + dt / EASE_IN)
		else:
			dance.level = maxf(0.0, dance.level - dt / (EASE_OUT * (0.4 if bal.active else 1.0)))
		if dance.level > 0.0:
			dance.clock = _clock
			dance.bpm = _bpm
		var v := p.vel.move_toward(want, (ACCEL if want.length() >= p.vel.length() else BRAKE) * dt)
		p.vel = v
		if n > 1 and not bal.active and not dancing:
			var o := _potes[(p.id + 1 + _tick % maxi(1, n - 1)) % n]
			if o != p and not o.down:
				var away := p.root.position - o.root.position
				away.y = 0.0
				var gap := away.length()
				if gap < ELBOW_ROOM and gap > 0.01:
					p.avoid = away / gap * ((ELBOW_ROOM - gap) * 3.0)
		p.avoid *= 0.9
		if bal.active or dancing:
			p.avoid = Vector3.ZERO
		p.root.position += (v + bal.u + p.avoid) * dt
		if turn:
			p.root.rotation.y = rotate_toward(p.root.rotation.y, face, TURN_RATE * 0.5 * dt)
		elif v.length() > 0.1:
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
	p.dance.drunk = eff


## A free place on the floor, the nearest of a few; facing the juke-box, more or less.
func _go_dance(p: Pote) -> void:
	var best := -1
	var best_d := INF
	for _k in 6:
		var i := randi() % _spots.size()
		if _taken[i] >= 0:
			continue
		var d := _spots[i].distance_squared_to(p.root.position)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		p.timer = randf_range(1.0, 3.0)
		return
	_taken[best] = p.id
	p.spot = best
	p.goal = _spots[best]
	var to := _juke_at - p.goal
	p.facing = atan2(to.x, to.z) + randf_range(-0.5, 0.5)
	p.state = GOING


func _leave_floor(p: Pote) -> void:
	_free_spot(p)
	p.goal = _side_spot()
	p.state = LEAVING


func _free_spot(p: Pote) -> void:
	if p.spot >= 0 and _taken[p.spot] == p.id:
		_taken[p.spot] = -1
	p.spot = -1


# --- down and up again ------------------------------------------------------------------

func _fall(p: Pote, point: Vector3, impulse: Vector3) -> void:
	if p.down:
		return
	p.down = true
	p.down_t = randf_range(DOWN_TIME.x, DOWN_TIME.y)
	_falls += 1
	_free_spot(p)
	p.dance.level = 0.0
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
	# Back on the floor if he still feels like it, or off to the side.
	p.state = REST
	p.timer = randf_range(1.0, 4.0)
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
	_bpm_lbl = _slider(col, "Tempo", 60, 180, 1, _bpm, func(v: float) -> void:
		# Keep the beat where it is: only how fast it goes changes.
		_clock = _clock * _bpm / v
		_bpm = v
		_bpm_lbl.text = "%d BPM" % roundi(v))
	_bpm_lbl.text = "%d BPM" % roundi(_bpm)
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
	var dancing := 0
	var down := 0
	for p in _potes:
		if p.down:
			down += 1
		elif p.state == DANCING:
			dancing += 1
	_hud.text = "%d img/s%s\nSur la piste : %d · à terre : %d · chutes : %d" % [
		roundi(Engine.get_frames_per_second()), "   · RALENTI" if _slow else "", dancing, down, _falls]
