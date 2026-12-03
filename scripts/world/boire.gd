extends Node3D

## Sandbox: a round at the bar. Each pote walks up to the counter, reaches for a glass,
## takes it off somewhere in the room and drinks it a sip at a time: the glass up to his
## lips, his head back, then down again while he stands about. Every sip goes to his head:
## the walk loosens (GrooveWalk), the body goes floppy (FloppyBody), his balance gets shaky
## (Balance + RecoverySteps) and now and then he sways on his own and has to catch himself.
## Empty, the glass is put down at his feet, or tossed over his shoulder if he is far gone,
## and he goes back for another. Past 100 % he keels over (LimpBody), sleeps it off a bit,
## and gets up again. The barman refills the counter.
##
## Controls: right drag turn the camera, wheel zoom, ZQSD / arrows move the camera ([A]/[E]
## down/up, [Maj] faster), left click give the pote under the mouse a shove, [T] fast
## forward, [R] start again.
##
## Run: Godot --path . res://scenes/boire.tscn
##
## Kept light (the real bar has some 40 clients): each pote thinks a few times a second,
## not every tick; one neighbour looked at per tick for elbow room; glasses are capped.

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 6.0
const WALK := 1.0               # m/s, sober (slower drunk)
const CAM_SPEED := 4.0
const CAM_FAST := 3.0
const THINK := Vector2(0.25, 0.4)       # s between a pote's decisions
const ELBOW_ROOM := 0.85
## The counter: along x, its front edge at FRONT_Z.
const COUNTER_Z := -3.0
const COUNTER_DEPTH := 0.6
const COUNTER_H := 0.8
const SLOT_GAP := 0.85          # m between two places at the counter
const STAND_OFF := 0.42         # m from the counter's edge he stands to take his glass
const GLASS_IN := 0.06          # m the glass sits in from the counter's edge
const REFILL := Vector2(1.5, 3.5)       # s before the barman puts a new glass down
## The glass.
const GLASS_R := 0.075
const GLASS_H := 0.25
const LIQ_H := 0.215
const MAX_EMPTIES := 30
## Drinking. Times in s.
const REACH_TIME := 0.55
const LIFT := 0.5
const SWALLOW := Vector2(0.8, 1.6)
const LOWER := 0.45
const BETWEEN := Vector2(1.5, 4.5)      # between two sips (shorter drunk)
const GULP := 0.26              # of the glass a second, while it is at his lips
const GLASS_DRUNK := 0.12       # one glass, all of it
const SOBER := 0.003            # a second, the drink wearing off
const TOSS_FROM := 0.55         # this drunk, he may toss his empty over his shoulder
## Swaying on his own, drunk: a chance per decision, and how hard (m/s).
const SWAY_CHANCE := 0.1
const SWAY := Vector2(0.2, 0.8)
const DRIFT := 0.45             # m/s his line wanders sideways, smashed
## Out cold.
const OUT_AT := 1.0
const DOWN_TIME := Vector2(6.0, 10.0)
const SLEPT_OFF := 0.3
const RISE_FROM := 1.4
const SHOVE := 1.3              # m/s of your click
## Finding his way round the others: someone this close ahead and this near his line, he
## goes round him.
const LOOK_AHEAD := 1.8
const PASS_WIDE := 0.8
## Beer: drops from one pool, drawn in one go.
const DROPS := 600
const POUR := 1.6               # of a tipped glass a second
const POUR_DROPS := 45.0        # drops a second out of a tipped glass
const DRIBBLE := Vector2(6.0, 30.0)      # drops a second splashing off his face, sober .. smashed

enum { IDLE, TO_BAR, REACH, AWAY, DRINK }


class Pint:
	var rb: RigidBody3D
	var liquid: MeshInstance3D
	var fill := 1.0
	var held := false
	var pour := 0.0


class Slot:
	var x := 0.0
	var glass: Pint
	var taken_by := -1
	var refill := 0.0


class Pote:
	var id := 0
	var drunk := 0.0
	var root: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var body: FloppyBody
	var groove: GrooveWalk
	var balance: Balance
	var moves: FightMoves
	var solid: AnimatableBody3D
	var label: Label3D
	var shown := -1
	var vel := Vector3.ZERO
	var avoid := Vector3.ZERO
	var state := 0
	var wait := 0.0
	var think := 0.0
	var spot := Vector3.ZERO
	var slot: Slot
	var glass: Pint
	var phase := 0              # in DRINK: 0 lifting, 1 swallowing, 2 lowering, 3 standing about
	var t := 0.0
	var dur := 0.0
	var drank := 0
	var down := false
	var down_t := 0.0
	var doll: LimpBody
	var rise := 1.0
	var rise_way := -1.0
	var stun := 0.0
	var dodge := 0.0             # -1 .. 1: stepping round someone in his way (to his left +)
	var drip := 0.0
	var stream: MeshInstance3D


var _potes: Array[Pote] = []
var _slots: Array[Slot] = []
var _empties: Array[Pint] = []
var _scene: PackedScene
var _count := 6
var _start_drunk := 0.1
var _fast := false
var _glasses := 0
var _outs := 0
var _cam: Camera3D
var _yaw := 0.35
var _pitch := -0.45
var _dist := 9.0
var _focus := Vector3(0, 0.8, -0.5)
var _dragging := false
var _hud: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _counter: Node3D
var _half := 2.0
var _tick := 0
var _glass_mat: StandardMaterial3D
var _beer_mat: StandardMaterial3D
var _glass_shape: CylinderShape3D
var _glass_mesh: CylinderMesh
var _liq_mesh: CylinderMesh
var _stream_mesh: CylinderMesh
var _drops: MultiMeshInstance3D
var _dp := PackedVector3Array()
var _dv := PackedVector3Array()
var _ds := PackedFloat32Array()
var _dn := 0
var _xf := Transform3D.IDENTITY


func _ready() -> void:
	# Godot ... res://scenes/boire.tscn -- --potes=20 --ivresse=0.3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--potes="):
			_count = clampi(int(a.get_slice("=", 1)), 1, 20)
		elif a.begins_with("--ivresse="):
			_start_drunk = clampf(float(a.get_slice("=", 1)), 0.0, 0.9)
	_stage()
	_scene = load(MODEL)
	_build_ui()
	_start()


# --- the room ---------------------------------------------------------------------------

func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.17, 0.15, 0.14)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.6, 0.55)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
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
	fm.albedo_color = Color(0.36, 0.27, 0.2)
	fmesh.material_override = fm
	floor_.add_child(fmesh)
	add_child(floor_)
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.85, 0.92, 0.95, 0.3)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.roughness = 0.1
	_beer_mat = StandardMaterial3D.new()
	_beer_mat.albedo_color = Color(0.85, 0.55, 0.1)
	_beer_mat.roughness = 0.3
	_glass_shape = CylinderShape3D.new()
	_glass_shape.radius = GLASS_R
	_glass_shape.height = GLASS_H
	_glass_mesh = CylinderMesh.new()
	_glass_mesh.top_radius = GLASS_R
	_glass_mesh.bottom_radius = GLASS_R * 0.85
	_glass_mesh.height = GLASS_H
	_liq_mesh = CylinderMesh.new()
	_liq_mesh.top_radius = GLASS_R * 0.88
	_liq_mesh.bottom_radius = GLASS_R * 0.75
	_liq_mesh.height = LIQ_H
	_stream_mesh = CylinderMesh.new()
	_stream_mesh.top_radius = 0.017
	_stream_mesh.bottom_radius = 0.012
	_stream_mesh.height = 1.0
	_stream_mesh.radial_segments = 6
	_stream_mesh.rings = 1
	_make_drops()
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_place_cam()


## The counter, as long as there are places at it.
func _build_counter(slots: int) -> void:
	if _counter and is_instance_valid(_counter):
		_counter.queue_free()
	_half = slots * SLOT_GAP * 0.5 + 0.3
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(_half * 2.0, COUNTER_H, COUNTER_DEPTH)
	cs.shape = shape
	sb.add_child(cs)
	var front := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	front.mesh = bm
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.4, 0.22, 0.12)
	front.material_override = wood
	sb.add_child(front)
	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(_half * 2.0 + 0.1, 0.05, COUNTER_DEPTH + 0.1)
	top.mesh = tm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.22, 0.12, 0.07)
	top.material_override = dark
	top.position.y = COUNTER_H * 0.5 + 0.025
	sb.add_child(top)
	sb.position = Vector3(0, COUNTER_H * 0.5, COUNTER_Z - COUNTER_DEPTH * 0.5)
	add_child(sb)
	_counter = sb


func _place_cam() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.position = _focus + dir * _dist
	_cam.look_at(_focus)


## Free camera, as in the other sandboxes. Real time, so fast forward doesn't speed it up.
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
	for s in _slots:
		if s.glass and is_instance_valid(s.glass.rb):
			s.glass.rb.queue_free()
	_slots.clear()
	for g in _empties:
		if is_instance_valid(g.rb):
			g.rb.queue_free()
	_empties.clear()
	_glasses = 0
	_dn = 0
	_outs = 0
	var n_slots := clampi(ceili(_count * 0.5), 2, 8)
	_build_counter(n_slots)
	for i in n_slots:
		var s := Slot.new()
		s.x = (i - (n_slots - 1) * 0.5) * SLOT_GAP
		_slots.append(s)
		_serve(s)
	for i in _count:
		var p := Pote.new()
		p.id = i
		p.drunk = clampf(_start_drunk + randf_range(-0.1, 0.1), 0.0, 0.95)
		_build(p, _random_spot(), randf() * TAU)
		p.wait = randf_range(0.0, 3.0)
		p.think = randf_range(0.0, THINK.y)
		_potes.append(p)


## Somewhere in the room to stand and drink, clear of the counter.
func _random_spot() -> Vector3:
	var w := maxf(2.5, _half + 1.0)
	return Vector3(randf_range(-w, w), 0.0, randf_range(COUNTER_Z + 1.4, COUNTER_Z + 1.4 + w * 1.1))


func _stand_z() -> float:
	return COUNTER_Z + STAND_OFF


## Makes pote p's body (new, or again after a fall), standing at `at`.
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
	# Modifiers run in tree order: the walk, the feet catching his balance, his hands (the
	# glass), and the floppy body on top of it all.
	var groove := GrooveWalk.new()
	groove.player = ap
	groove.drunk = p.drunk
	sk.add_child(groove)
	var balance := Balance.new()
	balance.drunk = p.drunk
	var steps := RecoverySteps.new()
	steps.balance = balance
	steps.body = root
	sk.add_child(steps)
	var moves := FightMoves.new()
	moves.body = root
	moves.drunk = p.drunk
	moves.held_side = 1
	moves.upright = true
	moves.held_off = Vector3(GLASS_R + 0.035, 0.02, 0.0)
	sk.add_child(moves)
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
	solid.set_meta("pote", p.id)
	root.add_child(solid)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.outline_size = 8
	label.position = Vector3(0, 2.1, 0)
	var stream := MeshInstance3D.new()
	stream.mesh = _stream_mesh
	stream.material_override = _beer_mat
	stream.top_level = true
	stream.visible = false
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(stream)
	p.stream = stream
	p.label = label
	p.shown = -1
	root.add_child(label)
	p.root = root
	p.anim = ap
	p.skel = sk
	p.body = body
	p.groove = groove
	p.balance = balance
	p.moves = moves
	p.solid = solid
	p.vel = Vector3.ZERO
	p.state = IDLE
	p.down = false
	p.doll = null
	_show(p)
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(p, point, impulse))


## A full glass on the counter at slot s.
func _serve(s: Slot) -> void:
	var g := _make_glass()
	g.rb.position = Vector3(s.x, COUNTER_H + GLASS_H * 0.5 + 0.03, COUNTER_Z - GLASS_IN)
	s.glass = g
	s.refill = 0.0


func _make_glass() -> Pint:
	var g := Pint.new()
	var rb := RigidBody3D.new()
	rb.mass = 0.4
	var cs := CollisionShape3D.new()
	cs.shape = _glass_shape
	rb.add_child(cs)
	var shell := MeshInstance3D.new()
	shell.mesh = _glass_mesh
	shell.material_override = _glass_mat
	rb.add_child(shell)
	var liq := MeshInstance3D.new()
	liq.mesh = _liq_mesh
	liq.material_override = _beer_mat
	rb.add_child(liq)
	g.rb = rb
	g.liquid = liq
	_set_fill(g, 1.0)
	add_child(rb)
	return g


func _set_fill(g: Pint, fill: float) -> void:
	g.fill = maxf(0.0, fill)
	g.liquid.visible = g.fill > 0.01
	g.liquid.scale.y = maxf(0.01, g.fill)
	g.liquid.position.y = -GLASS_H * 0.5 + 0.008 + LIQ_H * g.fill * 0.5


# --- the round --------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_tick += 1
	for s in _slots:
		if s.glass == null:
			s.refill -= dt
			if s.refill <= 0.0:
				_serve(s)
	var n := _potes.size()
	for p in _potes:
		if p.down:
			p.down_t -= dt
			if p.down_t <= 0.0:
				_get_up(p)
			continue
		p.drunk = maxf(0.0, p.drunk - SOBER * dt)
		if p.rise < 1.0:
			p.rise = minf(1.0, p.rise + dt * 1.4)
			var e := p.rise * p.rise * (3.0 - 2.0 * p.rise)
			p.root.rotation.x = p.rise_way * RISE_FROM * (1.0 - e)
		p.think -= dt
		if p.think <= 0.0:
			p.think = randf_range(THINK.x, THINK.y)
			_think(p)
			if p.down:
				continue
		var want := Vector3.ZERO
		var face := Vector3.ZERO
		var bal := p.balance
		var moves := p.moves
		if bal.active:
			# Swaying: his feet are busy catching him; the glass waits.
			moves.reach = 0.0
			bal.step(p.root.position, p.root.basis, dt)
			if bal.failed:
				p.body.fall()
				continue
		elif p.stun > 0.0:
			p.stun -= dt
		else:
			match p.state:
				IDLE:
					p.wait -= dt
					if p.wait <= 0.0:
						_go_to_bar(p)
				TO_BAR:
					if p.slot == null:
						p.state = IDLE
						continue
					var to := Vector3(p.slot.x, 0.0, _stand_z()) - p.root.position
					to.y = 0.0
					if to.length() > 0.12:
						want = _walk(p, to)
					else:
						face = Vector3(0, 0, -1)
						if _facing(p, face):
							p.state = REACH
							p.t = 0.0
				REACH:
					face = Vector3(0, 0, -1)
					var g: Pint = p.slot.glass if p.slot else null
					if g == null:
						_leave_bar(p)
						p.state = IDLE
						p.wait = randf_range(0.5, 1.5)
					else:
						p.t += dt
						var gp := g.rb.global_position
						var back := p.root.position - gp
						back.y = 0.0
						moves.reach_at = gp - p.root.basis.x * (GLASS_R + 0.035) - Vector3(0, 0.02, 0)
						moves.reach = minf(1.0, p.t / REACH_TIME)
						if p.t >= REACH_TIME + 0.1:
							_take(p, g)
				AWAY:
					var to := p.spot - p.root.position
					to.y = 0.0
					if to.length() > 0.2:
						want = _walk(p, to)
					else:
						p.state = DRINK
						p.phase = 0
						p.t = 0.0
						p.dur = LIFT * (1.0 + 0.5 * p.drunk)
				DRINK:
					_drink(p, dt)
		var v := p.vel.move_toward(want, (ACCEL if want.length() >= p.vel.length() else BRAKE) * dt)
		p.vel = v
		# Elbow room: one other pote looked at per tick, each in turn.
		if n > 1:
			var o := _potes[(p.id + 1 + _tick % maxi(1, n - 1)) % n]
			if o != p and not o.down:
				var away := p.root.position - o.root.position
				away.y = 0.0
				var gap := away.length()
				if gap < ELBOW_ROOM and gap > 0.01:
					p.avoid = away / gap * ((ELBOW_ROOM - gap) * 3.0)
		p.avoid *= 0.92
		var pos := p.root.position + (v + bal.u + p.avoid) * dt
		pos.z = maxf(pos.z, _stand_z() - 0.02)
		pos.x = clampf(pos.x, -8.0, 8.0)
		pos.z = minf(pos.z, 8.0)
		p.root.position = pos
		if face.length_squared() > 0.01:
			p.root.rotation.y = rotate_toward(p.root.rotation.y, atan2(face.x, face.z), TURN_RATE * dt)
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
	for g in _empties:
		_pour(g, dt)
	_move_drops(dt)
	_hud_t -= dt / maxf(0.05, Engine.time_scale)
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_update_hud()


## The speed he wants towards `to`: slowing as he gets there, and wandering off his line
## as drunk as he is.
func _walk(p: Pote, to: Vector3) -> Vector3:
	var d := to.length()
	var dir := to / d
	var speed := minf(WALK * (1.0 - 0.35 * p.drunk), d * 2.0 + 0.2)
	var side := Vector3(dir.z, 0.0, -dir.x)
	# Someone in the way: round him, a bit slower.
	if p.dodge != 0.0:
		speed *= 1.0 - 0.35 * absf(p.dodge)
		dir = (dir + side * (p.dodge * 1.3)).normalized()
		side = Vector3(dir.z, 0.0, -dir.x)
	var wander := sin(Time.get_ticks_msec() * 0.0017 + p.id * 2.3) * DRIFT * p.drunk * p.drunk * minf(1.0, d)
	return dir * speed + side * wander


func _facing(p: Pote, to: Vector3) -> bool:
	return absf(angle_difference(p.root.rotation.y, atan2(to.x, to.z))) < 0.25


## A few times a second: how drunk he is now, the label, and a sway now and then.
func _think(p: Pote) -> void:
	var d := p.drunk
	p.body.drunk = d
	var eff := p.body.unsteady()
	p.balance.drunk = eff
	p.moves.drunk = eff
	p.groove.drunk = eff
	_show(p)
	if d >= OUT_AT:
		p.body.fall()
		return
	_look_ahead(p)
	if not p.balance.active and p.stun <= 0.0 and p.state != REACH and randf() < SWAY_CHANCE * d * d * d * d:
		var a := randf() * TAU
		p.balance.push(Vector3(sin(a), 0.0, cos(a)) * lerpf(SWAY.x, SWAY.y, d) * randf_range(0.6, 1.0))


func _show(p: Pote) -> void:
	var pct := roundi(p.drunk * 100.0)
	if pct != p.shown:
		p.shown = pct
		p.label.text = "%d %%" % pct
		p.label.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.3), clampf(p.drunk, 0.0, 1.0))


func _go_to_bar(p: Pote) -> void:
	var best: Slot = null
	var best_d := INF
	for s in _slots:
		if s.taken_by >= 0:
			continue
		var d := absf(s.x - p.root.position.x) + (0.0 if s.glass else 1.5)
		if d < best_d:
			best_d = d
			best = s
	if best == null:
		p.wait = randf_range(1.0, 2.0)
		return
	best.taken_by = p.id
	p.slot = best
	p.state = TO_BAR


func _leave_bar(p: Pote) -> void:
	if p.slot:
		p.slot.taken_by = -1
		p.slot = null
	p.moves.reach = 0.0


## He has the glass: off the counter, into his hand, and off with it somewhere.
func _take(p: Pote, g: Pint) -> void:
	var s := p.slot
	s.glass = null
	s.refill = randf_range(REFILL.x, REFILL.y)
	_leave_bar(p)
	g.held = true
	g.rb.freeze = true
	g.rb.collision_layer = 0
	g.rb.collision_mask = 0
	p.glass = g
	p.moves.held = g.rb
	p.moves.sip = 0.0
	p.spot = _random_spot()
	p.state = AWAY


## The sips: up to his lips, a swallow, down again, a moment standing about.
func _drink(p: Pote, dt: float) -> void:
	var g := p.glass
	p.stream.visible = p.phase == 1 and g != null
	if g == null:
		p.state = IDLE
		p.wait = 1.0
		return
	var m := p.moves
	p.t += dt
	var k := clampf(p.t / p.dur, 0.0, 1.0)
	match p.phase:
		0:
			m.sip = k
		1:
			m.sip = 1.0
			var gulp := minf(g.fill, GULP * dt * (1.0 + 0.6 * p.drunk))
			_set_fill(g, g.fill - gulp)
			p.drunk += gulp * GLASS_DRUNK
			_pouring(p, g, dt)
			if g.fill <= 0.0:
				k = 1.0
		2:
			m.sip = 1.0 - k
		3:
			m.sip = 0.0
	if k < 1.0:
		return
	p.t = 0.0
	match p.phase:
		0:
			p.phase = 1
			p.dur = randf_range(SWALLOW.x, SWALLOW.y)
		1:
			p.phase = 2
			p.dur = LOWER * (1.0 + 0.5 * p.drunk)
		2:
			if g.fill <= 0.0:
				_done_with(p)
			else:
				p.phase = 3
				p.dur = randf_range(BETWEEN.x, BETWEEN.y) * (1.0 - 0.5 * p.drunk)
		3:
			p.phase = 0
			p.dur = LIFT * (1.0 + 0.5 * p.drunk)


## The glass is empty: put down at his feet, or over his shoulder if he is far gone.
func _done_with(p: Pote) -> void:
	var g := p.glass
	_glasses += 1
	p.drank += 1
	var toss := p.drunk > TOSS_FROM and randf() < 0.6
	_let_go(p)
	if toss:
		g.rb.linear_velocity = -p.root.basis.z * randf_range(1.0, 2.5) + p.root.basis.x * randf_range(-1.0, 1.0) + Vector3(0, randf_range(2.5, 3.5), 0)
		g.rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	else:
		g.rb.linear_velocity = p.root.basis.z * 0.3 + Vector3(0, -0.2, 0)
	p.state = IDLE
	p.wait = randf_range(1.0, 4.0) * (1.0 - 0.5 * p.drunk)


## Lets go of the glass as it is (empty, or spilt as he falls).
func _let_go(p: Pote) -> void:
	var g := p.glass
	p.stream.visible = false
	p.glass = null
	p.moves.held = null
	p.moves.sip = 0.0
	if g == null:
		return
	g.held = false
	g.rb.freeze = false
	g.rb.collision_layer = 1
	g.rb.collision_mask = 1
	g.rb.linear_velocity = p.vel + p.balance.u
	_empties.append(g)
	if _empties.size() > MAX_EMPTIES:
		var old: Pint = _empties.pop_front()
		if is_instance_valid(old.rb):
			old.rb.queue_free()


# --- out cold, and up again -------------------------------------------------------------

func _fall(p: Pote, point: Vector3, impulse: Vector3) -> void:
	if p.down:
		return
	p.down = true
	p.down_t = randf_range(DOWN_TIME.x, DOWN_TIME.y)
	_outs += 1
	p.moves.cancel()
	p.moves.reach = 0.0
	if p.glass:
		# A gush out of it as it goes, and it pours out the rest wherever it lands.
		var g := p.glass
		var lip := _lip(g)
		var gush := mini(roundi(g.fill * 40.0), 40)
		for k in gush:
			_drop(lip, p.vel + p.root.basis.z * randf_range(0.3, 1.6) + Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 1.6), randf_range(-0.6, 0.6)))
		_set_fill(g, g.fill * 0.5)
		_let_go(p)
	_leave_bar(p)
	p.state = IDLE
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
				var hb := _hips_bone(p.skel)
				var front := p.skel.global_basis * p.skel.get_bone_global_pose(hb).basis.z
				way = -1.0 if front.y > 0.0 else 1.0
				yaw = atan2(along.x * way, along.z * way)
				at = hips.global_position - along * 0.5
			else:
				at = hips.global_position
		p.doll.queue_free()
	p.root.queue_free()
	at.z = maxf(at.z, _stand_z() + 0.3)
	if p.drunk >= OUT_AT:
		p.drunk = OUT_AT - SLEPT_OFF
	_build(p, at, yaw)
	p.rise = 0.0
	p.rise_way = way
	p.root.rotation.x = way * RISE_FROM
	p.stun = randf_range(1.0, 2.0)
	p.wait = randf_range(2.0, 5.0)
	p.think = 0.1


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
				_fast = not _fast
				Engine.time_scale = 3.0 if _fast else 1.0
			KEY_R:
				_start()


## The pote whose middle is nearest the mouse ray gets a shove away from the camera.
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
	_drunk_lbl = _slider(col, "Ivresse au départ", 0.0, 0.9, 0.01, _start_drunk, func(v: float) -> void:
		_start_drunk = v
		_drunk_lbl.text = "%d %%" % roundi(v * 100)
		_start())
	_drunk_lbl.text = "%d %%" % roundi(_start_drunk * 100)
	_hud = Label.new()
	col.add_child(_hud)
	var help := Label.new()
	help.text = "Clic gauche : bousculer un pote · clic droit glissé : tourner · molette : zoom\nZQSD / flèches : se déplacer · [A]/[E] descendre/monter · [Maj] plus vite\n[T] accéléré ×3 · [R] recommencer"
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
	var sum := 0.0
	for p in _potes:
		sum += p.drunk
		if p.down:
			down += 1
	_hud.text = "%d img/s%s\nVerres vidés : %d · ivresse moyenne : %d %%\nÀ terre : %d · chutes : %d" % [
		roundi(Engine.get_frames_per_second()), "   · ACCÉLÉRÉ ×3" if _fast else "",
		_glasses, roundi(sum / maxf(1.0, _potes.size()) * 100.0), down, _outs]


func _hips_bone(sk: Skeleton3D) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == "Hips" or n.ends_with(":Hips") or n.ends_with("_Hips"):
			return i
	return 0


## Is anyone in his way? Looked at a few times a second, against everyone (a few dozen
## distances): the nearest one on his line ahead, and which side to pass him.
func _look_ahead(p: Pote) -> void:
	p.dodge = 0.0
	if p.state != TO_BAR and p.state != AWAY:
		return
	var goal := Vector3(p.slot.x, 0.0, _stand_z()) if p.state == TO_BAR and p.slot else p.spot
	var to := goal - p.root.position
	to.y = 0.0
	var left := to.length()
	if left < 0.3:
		return
	var dir := to / left
	var side := Vector3(dir.z, 0.0, -dir.x)
	var best := LOOK_AHEAD
	for o in _potes:
		if o == p or o.down:
			continue
		var rel := o.root.position - p.root.position
		rel.y = 0.0
		var ahead := rel.dot(dir)
		if ahead <= 0.0 or ahead > minf(best, left + 0.3):
			continue
		var off := rel.dot(side)
		if absf(off) > PASS_WIDE:
			continue
		best = ahead
		# Pass on the side he is not on; the closer and the more square on, the harder.
		var way := -signf(off) if absf(off) > 0.05 else (1.0 if p.id % 2 == 0 else -1.0)
		p.dodge = way * (1.0 - ahead / LOOK_AHEAD) * (1.0 - absf(off) / PASS_WIDE * 0.5)
		p.dodge = clampf(p.dodge * 1.6, -1.0, 1.0)


# --- beer on the floor ------------------------------------------------------------------

## One pool of drops for the whole room, drawn in one go (a MultiMesh): each falls, and
## where it lands (floor, counter top) it splashes into a few small ones. A fixed pool,
## swapped in and out: nothing is created as they go, and only live drops are touched.
func _make_drops() -> void:
	var beer := StandardMaterial3D.new()
	beer.albedo_color = Color(0.95, 0.65, 0.15)
	beer.roughness = 0.15
	beer.emission_enabled = true
	beer.emission = Color(0.35, 0.2, 0.02)
	var drop := SphereMesh.new()
	drop.radius = 0.018
	drop.height = 0.036
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = beer
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = drop
	mm.instance_count = DROPS
	mm.visible_instance_count = 0
	_drops = MultiMeshInstance3D.new()
	_drops.multimesh = mm
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drops)
	_dp.resize(DROPS)
	_dv.resize(DROPS)
	_ds.resize(DROPS)


## One drop of beer at `at`, going at `v` (size 1 a drop, less a splash).
func _drop(at: Vector3, v: Vector3, size := 1.0) -> void:
	if _dn >= DROPS:
		return
	_dp[_dn] = at
	_dv[_dn] = v
	_ds[_dn] = size
	_dn += 1


func _move_drops(dt: float) -> void:
	if _dn == 0 and _drops.multimesh.visible_instance_count == 0:
		return
	var mm := _drops.multimesh
	var top := COUNTER_H + 0.05
	var i := _dn - 1
	while i >= 0:
		var v := _dv[i]
		v.y -= 9.8 * dt
		var p := _dp[i] + v * dt
		var s := _ds[i]
		var on_counter := absf(p.x) < _half and p.z < COUNTER_Z and p.z > COUNTER_Z - COUNTER_DEPTH
		var ground := top if on_counter else 0.0
		if p.y <= ground and _dp[i].y > ground - 0.02:
			# Landed: a big drop splashes into a few small ones; a small one is gone.
			if s > 0.6:
				var n := 3 if v.y < -2.0 else 2
				for k in n:
					var a := randf() * TAU
					var out := randf_range(0.4, 1.1)
					_drop(Vector3(p.x, ground + 0.01, p.z), Vector3(cos(a) * out, randf_range(0.6, 1.4), sin(a) * out), randf_range(0.3, 0.5))
			_dn -= 1
			_dp[i] = _dp[_dn]
			_dv[i] = _dv[_dn]
			_ds[i] = _ds[_dn]
		elif p.y < -0.5:
			_dn -= 1
			_dp[i] = _dp[_dn]
			_dv[i] = _dv[_dn]
			_ds[i] = _ds[_dn]
		else:
			_dp[i] = p
			_dv[i] = v
		i -= 1
	for k in _dn:
		var s := _ds[k]
		var sp := absf(_dv[k].y)
		_xf.basis = Basis.from_scale(Vector3(s, s * (1.0 + minf(sp * 0.35, 1.6)), s))
		_xf.origin = _dp[k]
		mm.set_instance_transform(k, _xf)
	mm.visible_instance_count = _dn


## Where beer leaves a glass: the lowest point of its rim.
func _lip(g: Pint) -> Vector3:
	var b := g.rb.global_basis
	var up := b.y
	var down := Vector3.DOWN - up * up.dot(Vector3.DOWN)
	if down.length_squared() > 1e-4:
		down = down.normalized() * GLASS_R
	return g.rb.global_position + up * (GLASS_H * 0.5) + down


## A glass not in anyone's hand, tipped over with beer still in it, empties itself.
func _pour(g: Pint, dt: float) -> void:
	if g.fill <= 0.0 or not is_instance_valid(g.rb):
		return
	var up_y := g.rb.global_basis.y.y
	if up_y > 0.35:
		return
	var rate := (0.35 - up_y) / 1.35
	_set_fill(g, g.fill - POUR * rate * dt)
	g.pour += POUR_DROPS * (0.4 + rate) * dt
	var lip := _lip(g)
	var v := g.rb.linear_velocity
	while g.pour >= 1.0:
		g.pour -= 1.0
		_drop(lip, v * 0.8 + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.1), randf_range(-0.3, 0.3)))


## He pours it in from above: a stream from the glass's lip to his mouth, and what does not
## go in splashes off his face (more of it the drunker he is).
func _pouring(p: Pote, g: Pint, dt: float) -> void:
	var lip := _lip(g)
	var m := p.moves.mouth
	var d := m - lip
	var span := d.length()
	if span > 0.02:
		var y := d / span
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		p.stream.global_transform = Transform3D(Basis(x, y * span, z), lip + d * 0.5)
	p.drip += lerpf(DRIBBLE.x, DRIBBLE.y, p.drunk * p.drunk) * dt
	var fwd := p.root.basis.z
	var side := p.root.basis.x
	while p.drip >= 1.0:
		p.drip -= 1.0
		_drop(m + fwd * 0.03, fwd * randf_range(0.2, 0.9) + side * randf_range(-0.7, 0.7) + Vector3(0, randf_range(0.0, 1.0), 0), randf_range(0.5, 1.0))
