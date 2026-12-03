extends Node3D

## Sandbox: a bar brawl. A handful of potes, each as drunk as he is, pick someone, walk up
## to him and fight: punches, now and then a low kick, and whatever lies about (bottles,
## cans, chairs) gets picked up and thrown. Everything they do to each other goes through
## what the characters already have: FloppyBody takes the blows, Balance + RecoverySteps
## catch them (or not), LimpBody is the fall. After a few seconds on the floor they get up
## and go at it again.
##
## Controls: left click throw something yourself, right drag turn the camera, wheel zoom,
## ZQSD / arrows move the camera ([A]/[E] down/up, [Maj] faster), [1]-[5] what you throw,
## [T] slow motion, [R] start again.
##
## Run: Godot --path . res://scenes/bagarre.tscn
##
## Kept light (the real bar has some 40 clients): each fighter thinks a few times a second,
## not every tick; he looks at a few others picked at random, never at everyone; nothing is
## created per tick; thrown things and bodies on the floor are capped.

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 7.0
const WALK := 1.15              # m/s
const CAM_SPEED := 4.0
const CAM_FAST := 3.0
## name, mass kg, size m, shape, colour
const THINGS := [
	["Canette", 0.4, 0.07, "cylinder", Color(0.85, 0.15, 0.15)],
	["Bouteille", 0.9, 0.08, "bottle", Color(0.2, 0.55, 0.25)],
	["Ballon de foot", 0.45, 0.11, "sphere", Color(0.95, 0.95, 0.95)],
	["Médecine-ball", 5.0, 0.18, "sphere", Color(0.55, 0.3, 0.15)],
	["Chaise", 6.0, 0.45, "chair", Color(0.6, 0.42, 0.25)],
]
## What lies about at the start (indices in THINGS), repeated to fill.
const LITTER := [1, 0, 4, 1, 0, 1, 4, 0, 2, 1]
const MAX_THINGS := 36
const MAX_DOWN := 8             # bodies on the floor at once; past that the first gets up
const DOWN_TIME := Vector2(3.0, 5.5)
const RISE_FROM := 1.4          # rad from upright he starts getting up at
const DAZE_KEPT := 0.5           # share of his grogginess he still has when he gets back up
const THINK := Vector2(0.2, 0.35)       # s between a fighter's decisions
## Fighting.
const STAND_OFF := 1.25         # m between two men trading blows
const BODY_R := 0.42            # m around a man's middle line a fist counts as landed
const PUNCH_J := Vector2(30.0, 90.0)    # N·s, a jab .. a haymaker
const KICK_J := Vector2(14.0, 34.0)
const KICK_SHARE := 0.14
## The tackle: rare, with a run-up, by a man clear-headed enough to try.
const TACKLE_CHANCE := 0.12     # per approach, sober (less as he gets unsteady)
const TACKLE_MAX_DRUNK := 0.7
const TACKLE_FROM := Vector2(2.0, 3.6)  # m from the other man he may start it
const CHARGE := 3.6             # m/s
const CHARGE_ACCEL := 14.0
const DIVE_FROM := 1.7          # m from the other man he throws himself forward
const DIVE_TIME := 0.5          # s in the air; past that he has missed
const DIVE_OFF := 0.45          # rad a smashed man dives off line (sd)
const TACKLE_HIT := 0.8         # m in front of him the other man is: he has him
const TACKLE_WIDE := 0.5        # if he is no further than this off his line
const DODGE := Vector2(0.2, 0.6)        # chance the other steps aside: against a sober tackler .. a smashed one
const DODGE_SPEED := 6.0        # m/s of that sidestep (it dies off at once)
const TACKLE_DAZE := 0.15
const KICK_REACH := 1.4
const ELBOW_ROOM := 0.9         # m two men keep between them when they are not fighting each other
const LUNGE_STOP := 1.08         # m from the other man he stops stepping in
const LUNGE := 2.0              # m/s forwards while the blow goes out
const COOL := Vector2(0.45, 1.1)        # s between a man's blows (longer drunk)
const MISS_AIM := 0.22          # m a smashed man's fist is off (sd)
const MISS_REEL := 0.5          # m/s a smashed man's missed swing can carry him
## Throwing.
const FETCH_RANGE := 5.0
const FETCH_CHANCE := 0.1       # per decision
const THROW_SPEED := 7.5        # m/s
const THROW_OFF := 0.7          # m a smashed man's throw is off at the target (sd)

enum { SEEK, FIGHT, FETCH, AIM, TACKLE }


class Thing:
	var rb: RigidBody3D
	var mass := 1.0
	var v := Vector3.ZERO
	var v_prev := Vector3.ZERO
	var armed := false          # in the air: the next man it touches takes it
	var by := -1                # who threw it (it cannot hit him at once)
	var by_t := 0.0
	var air := 0.0
	var held := false
	var mine := false           # thrown by the player


class Fighter:
	var id := 0
	var drunk := 0.0
	var root: Node3D
	var inst: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var body: FloppyBody
	var groove: GrooveWalk
	var balance: Balance
	var moves: FightMoves
	var solid: AnimatableBody3D
	var head := -1
	var chest := -1
	var vel := Vector3.ZERO
	var state := 0
	var foe: Fighter
	var item: Thing
	var think := 0.0
	var cool := 0.0
	var stun := 0.0                 # s he stands there after getting up
	var base := 0.0                 # his drink; `drunk` is that plus how groggy the blows left him
	var carry := 0.0                # groggy he still is from before his last fall
	var shown := -1
	var label: Label3D
	var rise := 1.0
	var rise_way := -1.0
	var patience := 0.0
	var down := false
	var down_t := 0.0
	var doll: LimpBody
	var side := 0
	var power := 0.0
	var avoid := Vector3.ZERO
	var dive_t := -1.0              # s since he threw himself forward (< 0: still running in)
	var dive_dir := Vector3.ZERO
	var rolled := false
	var tip := Vector3.ZERO         # the way he goes over if he falls now (a tackle)


var _fighters: Array[Fighter] = []
var _things: Array[Thing] = []
var _armed: Array[Thing] = []
var _scene: PackedScene
var _count := 6
var _mean_drunk := 0.45
var _kos := 0
var _down := 0
var _thing := 1
var _force := 12.0
var _slow := false
var _cam: Camera3D
var _yaw := 0.5
var _pitch := -0.5
var _dist := 11.0
var _focus := Vector3(0, 0.8, 0)
var _dragging := false
var _hud: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _force_lbl: Label
var _arena := 4.0
var _tick := 0


func _ready() -> void:
	_stage()
	_scene = load(MODEL)
	_build_ui()
	_start()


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
	box.size = Vector3(60, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_.add_child(fs)
	var fmesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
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


## Free camera, as in the other sandbox. Real time, so slow motion doesn't slow it down.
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
	for f in _fighters:
		if f.doll and is_instance_valid(f.doll):
			f.doll.queue_free()
		if f.root and is_instance_valid(f.root):
			f.root.queue_free()
	_fighters.clear()
	for t in _things:
		if is_instance_valid(t.rb):
			t.rb.queue_free()
	_things.clear()
	_armed.clear()
	_kos = 0
	_down = 0
	_arena = 2.0 + sqrt(float(_count)) * 1.3
	for i in _count:
		var f := Fighter.new()
		f.id = i
		f.base = clampf(_mean_drunk + randf_range(-0.3, 0.3), 0.0, 1.0)
		f.drunk = f.base
		f.carry = 0.0
		var a := TAU * i / _count
		var r := _arena * randf_range(0.45, 0.8)
		_build(f, Vector3(sin(a) * r, 0, cos(a) * r), a + PI)
		f.think = randf_range(0.0, THINK.y)
		_fighters.append(f)
	var n := 6 + _count
	for i in n:
		var a := randf() * TAU
		var r := _arena * sqrt(randf()) * 1.1
		var t := _make_thing(LITTER[i % LITTER.size()], false)
		t.rb.global_position = Vector3(sin(a) * r, 0.4, cos(a) * r)
		t.rb.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)


## Makes fighter f's body (new, or again after a fall), standing at `at`.
func _build(f: Fighter, at: Vector3, yaw: float) -> void:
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
	# Modifiers run in tree order: the walk, the feet catching his balance, his blows, and
	# the floppy body on top of it all.
	var groove := GrooveWalk.new()
	groove.player = ap
	groove.drunk = f.drunk
	sk.add_child(groove)
	var balance := Balance.new()
	balance.drunk = f.drunk
	var steps := RecoverySteps.new()
	steps.balance = balance
	steps.body = root
	sk.add_child(steps)
	var moves := FightMoves.new()
	moves.body = root
	moves.drunk = f.drunk
	sk.add_child(moves)
	var body := FloppyBody.new()
	body.drunk = f.base
	body.dazed = f.carry
	body.catches = true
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
	solid.set_meta("guy", f.id)
	root.add_child(solid)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.outline_size = 8
	label.position = Vector3(0, 2.1, 0)
	label.text = "%d %%" % roundi(f.base * 100)
	f.label = label
	f.shown = -1
	root.add_child(label)
	f.root = root
	f.inst = inst
	f.anim = ap
	f.skel = sk
	f.body = body
	f.groove = groove
	f.balance = balance
	f.moves = moves
	f.solid = solid
	f.head = _bone(sk, "Head")
	f.chest = _bone(sk, "Spine2")
	f.vel = Vector3.ZERO
	f.state = SEEK
	f.item = null
	f.down = false
	f.doll = null
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(f, point, impulse))


func _bone(sk: Skeleton3D, suffix: String) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


# --- the fight --------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_tick += 1
	var n := _fighters.size()
	for f in _fighters:
		if f.down:
			f.down_t -= dt
			if f.down_t <= 0.0:
				_get_up(f)
			continue
		if f.rise < 1.0:
			# Getting up: from flat on his back, about his feet.
			f.rise = minf(1.0, f.rise + dt * 1.6)
			var e := f.rise * f.rise * (3.0 - 2.0 * f.rise)
			f.root.rotation.x = f.rise_way * RISE_FROM * (1.0 - e)
		var moves := f.moves
		if moves.event != FightMoves.NONE:
			_landed(f)
		f.think -= dt
		if f.think <= 0.0:
			f.think = randf_range(THINK.x, THINK.y)
			_think(f)
		var want := Vector3.ZERO
		var face := Vector3.ZERO
		var bal := f.balance
		if bal.active:
			# Shoved: his feet are busy catching him. No blows meanwhile.
			if moves.busy():
				moves.cancel()
			if f.state == TACKLE:
				f.state = SEEK
			bal.step(f.root.position, f.root.basis, dt)
			if bal.failed:
				f.body.fall()
				continue
		elif f.stun > 0.0:
			f.stun -= dt
		else:
			f.cool -= dt
			var foe := f.foe
			match f.state:
				SEEK:
					if foe != null and not foe.down:
						var to := foe.root.position - f.root.position
						if to.length() > STAND_OFF:
							want = to.normalized() * WALK
						else:
							f.state = FIGHT
				FIGHT:
					if foe == null or foe.down:
						f.state = SEEK
					else:
						face = foe.root.position - f.root.position
						var dist := face.length()
						if dist > STAND_OFF * 1.3 and not moves.busy():
							f.state = SEEK
						elif dist < STAND_OFF * 0.75:
							want = -face.normalized() * 0.5          # too close: half a step back
						if f.cool <= 0.0 and not moves.busy() and _facing(f, face) and dist < STAND_OFF * 1.25:
							_attack(f, foe)
				FETCH:
					var it := f.item
					f.patience -= dt
					if it == null or it.held or it.armed or f.patience <= 0.0 or not is_instance_valid(it.rb):
						f.item = null
						f.state = SEEK
					else:
						var to := it.rb.global_position - f.root.position
						to.y = 0.0
						if to.length() > 0.6:
							want = to.normalized() * WALK
						else:
							_grab(f, it)
				AIM:
					if f.item == null or foe == null or foe.down:
						if f.item == null:
							f.state = SEEK
					else:
						face = foe.root.position - f.root.position
						if not moves.busy() and f.cool <= 0.0 and _facing(f, face):
							moves.throw_it()
				TACKLE:
					want = _tackle(f, foe, dt)
		if f.down:
			continue                    # the tackle took him down with it
		var v := f.vel
		v = v.move_toward(want, (CHARGE_ACCEL if f.state == TACKLE else (ACCEL if want.length() >= v.length() else BRAKE)) * dt)
		f.vel = v
		var step := v + bal.u
		# He steps into the blow, but not into the other man.
		if moves.striking and moves.move != FightMoves.THROW and not bal.active and (f.foe == null or f.foe.root.position.distance_squared_to(f.root.position) > LUNGE_STOP * LUNGE_STOP):
			step += f.root.basis.z * LUNGE
		# Elbow room: one other man looked at per tick, each in turn (never all of them).
		if n > 2:
			var o := _fighters[(f.id + 1 + _tick % (n - 1)) % n]
			if not o.down and o != f.foe:
				var away := f.root.position - o.root.position
				away.y = 0.0
				var gap := away.length()
				if gap < ELBOW_ROOM and gap > 0.01:
					f.avoid = away / gap * ((ELBOW_ROOM - gap) * 4.0)
		f.avoid *= 0.92
		var p := f.root.position + (step + f.avoid) * dt
		var far := Vector2(p.x, p.z).length()
		if far > _arena + 3.0:
			p.x *= (_arena + 3.0) / far
			p.z *= (_arena + 3.0) / far
		f.root.position = p
		if face.length_squared() > 0.01:
			f.root.rotation.y = rotate_toward(f.root.rotation.y, atan2(face.x, face.z), TURN_RATE * dt)
		elif v.length() > 0.1:
			f.root.rotation.y = rotate_toward(f.root.rotation.y, atan2(v.x, v.z), TURN_RATE * dt)
		var ap := f.anim
		if v.length() > 0.15:
			ap.speed_scale = maxf(0.4, v.length() / ANIM_STRIDE)
			if ap.current_animation != "walk":
				ap.play("walk", 0.15)
		else:
			ap.speed_scale = 1.0
			if ap.current_animation != "idle":
				ap.play("idle", 0.25)

	# Things in the air: remember how fast they went (a hit is reported a tick late).
	var i := _armed.size() - 1
	while i >= 0:
		var t := _armed[i]
		t.v_prev = t.v
		t.v = t.rb.linear_velocity
		t.by_t -= dt
		t.air += dt
		if not t.armed or (t.air > 0.4 and t.v.length() < 1.5) or t.air > 4.0:
			_disarm(t)
			_armed.remove_at(i)
		i -= 1

	_hud_t -= dt / maxf(0.05, Engine.time_scale)
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_update_hud()


func _facing(f: Fighter, to: Vector3) -> bool:
	return absf(angle_difference(f.root.rotation.y, atan2(to.x, to.z))) < 0.3


## A fighter's decision, a few times a second: who to go for, and whether to fetch
## something to throw. Looks at a few others picked at random, not at everyone.
func _think(f: Fighter) -> void:
	# How he is now: his drink, plus the blows he has taken. Everything goes by that.
	var eff := f.body.unsteady()
	f.drunk = eff
	f.balance.drunk = eff
	f.moves.drunk = eff
	f.groove.drunk = eff
	var pct := roundi(f.body.dazed * 20.0) * 5
	if pct != f.shown:
		f.shown = pct
		f.label.text = "%d %%" % roundi(f.base * 100) if pct == 0 else "%d %% · sonné %d %%" % [roundi(f.base * 100), pct]
	if f.foe == null or f.foe.down or f.foe == f or randf() < 0.06:
		var best: Fighter = null
		var best_d := INF
		for _k in 4:
			var o := _fighters[randi() % _fighters.size()]
			if o == f or o.down:
				continue
			var d := o.root.position.distance_squared_to(f.root.position)
			if d < best_d:
				best_d = d
				best = o
		if best != null:
			f.foe = best
			if f.state == FIGHT:
				f.state = SEEK
	# Now and then, with a run-up and a clear enough head: a tackle. One roll per approach.
	if f.state == SEEK and f.foe != null and not f.foe.down and f.item == null:
		var d2 := f.foe.root.position.distance_squared_to(f.root.position)
		var band := d2 > TACKLE_FROM.x * TACKLE_FROM.x and d2 < TACKLE_FROM.y * TACKLE_FROM.y
		if band and not f.rolled and eff < TACKLE_MAX_DRUNK and not f.balance.active and randf() < TACKLE_CHANCE * (1.0 - eff):
			f.state = TACKLE
			f.dive_t = -1.0
			f.patience = 3.0
			f.moves.dive()
		f.rolled = band
	if f.state == SEEK and f.item == null and not f.moves.busy() and randf() < FETCH_CHANCE:
		var pick: Thing = null
		var pick_d := FETCH_RANGE * FETCH_RANGE
		for t in _things:
			if t.held or t.armed:
				continue
			var p := t.rb.global_position
			if p.y > 0.7 or t.rb.linear_velocity.length_squared() > 0.3 or Vector2(p.x, p.z).length() > _arena + 2.5:
				continue
			var d := p.distance_squared_to(f.root.position)
			if d < pick_d:
				pick_d = d
				pick = t
		if pick != null:
			f.item = pick
			f.state = FETCH
			f.patience = 6.0


func _attack(f: Fighter, foe: Fighter) -> void:
	var d := f.drunk
	f.cool = randf_range(COOL.x, COOL.y) * (1.0 + 0.7 * d)
	f.side = 1 - f.side if randf() < 0.7 else f.side
	f.power = randf()
	if randf() < KICK_SHARE:
		f.moves.kick(f.side)
		return
	# At the head, or the chest; as near as his arm gets, and off by as drunk as he is.
	var bone := foe.head if randf() < 0.65 else foe.chest
	var at := foe.skel.global_transform * foe.skel.get_bone_global_pose(bone).origin
	if bone == foe.head:
		at.y += 0.15
	var to := f.root.position - foe.root.position
	to.y = 0.0
	at += to.normalized() * 0.22
	at += Vector3(randfn(0.0, MISS_AIM), randfn(0.0, MISS_AIM * 0.6), randfn(0.0, MISS_AIM)) * d
	f.moves.punch(f.side, at)


## The blow has gone out (or the throw has left his hand): what did it do?
func _landed(f: Fighter) -> void:
	var moves := f.moves
	var kind := moves.event
	moves.event = FightMoves.NONE
	if kind == FightMoves.THROW:
		_let_fly(f)
		return
	var foe := f.foe
	var hit := false
	if foe != null and not foe.down:
		var dir := foe.root.position - f.root.position
		dir.y = 0.0
		var dist := dir.length()
		dir = dir.normalized()
		if kind == FightMoves.PUNCH:
			var a := foe.root.position + Vector3(0, 0.4, 0)
			var b := foe.root.position + Vector3(0, 1.5, 0)
			if Geometry3D.get_closest_point_to_segment(moves.fist, a, b).distance_to(moves.fist) < BODY_R:
				hit = true
				var j := lerpf(PUNCH_J.x, PUNCH_J.y, f.power) * (1.0 - 0.25 * f.drunk)
				foe.body.hit(moves.fist, (dir + Vector3(0, 0.15, 0)) * j)
		elif dist < KICK_REACH and f.root.basis.z.dot(dir) > 0.8:
			hit = true
			foe.body.hit(foe.root.position + Vector3(0, 0.2, 0) - dir * 0.2, dir * lerpf(KICK_J.x, KICK_J.y, f.power))
	if not hit and not f.balance.active:
		# A swing at nothing carries a drunk man with it.
		var reel := MISS_REEL * f.drunk * randf()
		if reel > 0.2:
			f.balance.push(f.root.basis.z * reel * (1.0 if kind == FightMoves.PUNCH else -1.0))


# --- things -----------------------------------------------------------------------------

func _grab(f: Fighter, t: Thing) -> void:
	t.held = true
	t.armed = false
	t.rb.freeze = true
	t.rb.collision_layer = 0
	t.rb.collision_mask = 0
	f.moves.held = t.rb
	f.moves.held_side = 1 if randf() < 0.8 else 0
	f.state = AIM
	f.cool = 0.35


## Lets go of what he holds, as it is (he was hit, or fell).
func _drop(f: Fighter) -> void:
	var t := f.item
	f.item = null
	f.moves.held = null
	if t == null or not t.held:
		return
	t.held = false
	t.rb.freeze = false
	t.rb.collision_layer = 1
	t.rb.collision_mask = 1
	t.rb.linear_velocity = f.vel + f.balance.u


func _let_fly(f: Fighter) -> void:
	var t := f.item
	var foe := f.foe
	_drop(f)
	f.state = SEEK
	f.cool = 0.5
	if t == null:
		return
	var from := f.moves.fist
	t.rb.global_position = from
	var aim := from + f.root.basis.z * 4.0
	if foe != null and not foe.down:
		aim = foe.root.position + foe.vel * 0.3 + Vector3(0, 1.15, 0)
	var off := THROW_OFF * f.drunk
	aim += Vector3(randfn(0.0, off), randfn(0.0, off * 0.5), randfn(0.0, off))
	var speed := THROW_SPEED * (1.0 + randfn(0.0, 0.15) * f.drunk) * (0.8 if t.mass > 3.0 else 1.0)
	var time := maxf(0.12, from.distance_to(aim) / speed)
	t.rb.linear_velocity = (aim - from) / time + Vector3(0, 4.9 * time, 0)
	t.rb.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	t.rb.add_collision_exception_with(f.solid)
	_arm(t, f.id)


func _arm(t: Thing, by: int) -> void:
	t.armed = true
	t.by = by
	t.by_t = 0.4
	t.air = 0.0
	t.v = t.rb.linear_velocity
	t.v_prev = t.v
	if not _armed.has(t):
		_armed.append(t)


func _disarm(t: Thing) -> void:
	t.armed = false
	if t.by >= 0 and t.by < _fighters.size() and is_instance_valid(_fighters[t.by].solid):
		t.rb.remove_collision_exception_with(_fighters[t.by].solid)
	t.by = -1


func _on_touch(other: Node, t: Thing) -> void:
	if not t.armed or not other.has_meta("guy"):
		return
	var id: int = other.get_meta("guy")
	if id >= _fighters.size() or (id == t.by and t.by_t > 0.0):
		return
	var f := _fighters[id]
	if f.down:
		return
	t.armed = false                 # one blow per throw; after that it just bounces off
	var v := t.v_prev if t.v_prev.length() > t.v.length() else t.v
	f.body.hit(t.rb.global_position, v * t.mass * 1.5)


func _make_thing(kind: int, mine: bool) -> Thing:
	var th: Array = THINGS[kind]
	var size: float = th[2]
	var rb := RigidBody3D.new()
	rb.mass = th[1]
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
	var t := Thing.new()
	t.rb = rb
	t.mass = th[1]
	t.mine = mine
	rb.body_entered.connect(_on_touch.bind(t))
	_things.append(t)
	# Too many about: the oldest one nobody holds goes.
	if _things.size() > MAX_THINGS:
		for old in _things:
			if not old.held and not old.armed and old != t:
				_things.erase(old)
				old.rb.queue_free()
				break
	return t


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


## The player joins in: one of the current thing, from the camera.
func _throw(from: Vector3, v: Vector3) -> void:
	var t := _make_thing(_thing, true)
	t.rb.global_position = from
	t.rb.linear_velocity = v
	t.rb.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	_arm(t, -1)


# --- down and up again ------------------------------------------------------------------

func _fall(f: Fighter, point: Vector3, impulse: Vector3) -> void:
	if f.down:
		return
	f.down = true
	f.down_t = randf_range(DOWN_TIME.x, DOWN_TIME.y)
	_kos += 1
	f.carry = f.body.dazed * DAZE_KEPT
	_down += 1
	f.moves.cancel()
	_drop(f)
	f.solid.collision_layer = 0
	var bal := f.balance
	if bal.failed:
		# He lost his balance: he topples over his feet, the way he was going.
		f.doll = LimpBody.create(self, f.skel, f.vel + bal.u * 0.3, point, impulse, bal.u)
	else:
		f.doll = LimpBody.create(self, f.skel, f.vel + bal.u, point, impulse, f.tip)
	f.tip = Vector3.ZERO
	bal.reset()
	# Too many on the floor: the one who has been there longest gets up now.
	if _down > MAX_DOWN:
		var first: Fighter = null
		for o in _fighters:
			if o.down and o != f and (first == null or o.down_t < first.down_t):
				first = o
		if first != null:
			first.down_t = 0.0


## Back on his feet where he lies: a fresh body (the fallen one is thrown away), dazed for
## a moment, unfolding from a crouch.
func _get_up(f: Fighter) -> void:
	var at := f.root.position
	var yaw := randf() * TAU
	var way := -1.0
	if f.doll and is_instance_valid(f.doll):
		var hips: RigidBody3D = f.doll.bodies.get("Hips")
		var chest: RigidBody3D = f.doll.bodies.get("Spine1")
		if hips and chest:
			# Where he lies: his feet stay put, and he comes up the way he is turned
			# (from his back, or from his belly).
			var along := chest.global_position - hips.global_position
			along.y = 0.0
			if along.length() > 0.05:
				along = along.normalized()
				var hb := _bone(f.skel, "Hips")
				var front := f.skel.global_basis * f.skel.get_bone_global_pose(hb).basis.z
				way = -1.0 if front.y > 0.0 else 1.0
				yaw = atan2(along.x * way, along.z * way)
				at = hips.global_position - along * 0.5
			else:
				at = hips.global_position
		f.doll.queue_free()
	for t in _armed:
		if t.by == f.id:
			t.by = -1               # his old body is going: nothing left to make an exception of
	f.root.queue_free()
	_down -= 1
	_build(f, at, yaw)
	f.rise = 0.0
	f.rise_way = way
	f.root.rotation.x = way * RISE_FROM
	f.stun = randf_range(0.7, 1.3)
	f.think = 0.1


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
			_dist = minf(40.0, _dist * 1.1)
			_place_cam()
	elif e is InputEventMouseMotion and _dragging:
		_yaw -= e.relative.x * 0.006
		_pitch = clampf(_pitch - e.relative.y * 0.006, -1.3, 0.2)
		_place_cam()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				_thing = e.keycode - KEY_1
			KEY_T:
				_slow = not _slow
				Engine.time_scale = 0.25 if _slow else 1.0
			KEY_R:
				_start()


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	ui.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	_count_lbl = _slider(col, "Potes", 2, 20, 1, _count, func(v: float) -> void:
		_count = roundi(v)
		_count_lbl.text = "%d" % _count
		_start())
	_count_lbl.text = "%d" % _count
	_drunk_lbl = _slider(col, "Ivresse moyenne", 0.0, 1.0, 0.01, _mean_drunk, func(v: float) -> void:
		_mean_drunk = v
		_drunk_lbl.text = "%d %%" % roundi(v * 100)
		_start())
	_drunk_lbl.text = "%d %%" % roundi(_mean_drunk * 100)

	_force_lbl = _slider(col, "Force de ton lancer", 4.0, 25.0, 0.5, _force, func(v: float) -> void:
		_force = v
		_force_lbl.text = "%.1f m/s" % v)
	_force_lbl.text = "%.1f m/s" % _force
	_hud = Label.new()
	col.add_child(_hud)
	var help := Label.new()
	help.text = "Clic gauche : lancer · clic droit glissé : tourner · molette : zoom\nZQSD / flèches : se déplacer · [A]/[E] descendre/monter · [Maj] plus vite\n[1-5] ton objet · [T] ralenti · [R] recommencer"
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
	_hud.text = "%d img/s%s\nDebout : %d · par terre : %d · mis au tapis : %d\nObjets : %d (en l'air : %d) · tu lances : %s" % [
		roundi(Engine.get_frames_per_second()), "   · RALENTI" if _slow else "",
		_fighters.size() - _down, _down, _kos, _things.size(), _armed.size(), THINGS[_thing][0]]


# --- the tackle -------------------------------------------------------------------------

## A tackle, tick by tick: he runs at the other man head down, and from DIVE_FROM throws
## himself at his waist, straight ahead whatever the other does meanwhile. He gets him and
## they both go down, or he doesn't and lands on his face. Returns the speed he wants.
func _tackle(f: Fighter, foe: Fighter, dt: float) -> Vector3:
	if foe == null:
		_no_tackle(f)
		return Vector3.ZERO
	var to := foe.root.position - f.root.position
	to.y = 0.0
	var dist := to.length()
	if f.dive_t < 0.0:
		f.patience -= dt
		if foe.down or f.patience <= 0.0 or dist < 0.01:
			_no_tackle(f)
			return Vector3.ZERO
		if dist > DIVE_FROM:
			return to / dist * CHARGE
		# He commits. Drunk, not quite at the man; and the man may see it coming.
		f.dive_t = 0.0
		f.dive_dir = (to / dist).rotated(Vector3.UP, randfn(0.0, DIVE_OFF) * f.drunk)
		if not foe.balance.active and randf() < lerpf(DODGE.x, DODGE.y, f.drunk) * (1.0 - 0.6 * foe.drunk):
			var aside := Vector3(-to.z, 0.0, to.x) / dist
			foe.avoid = aside * (DODGE_SPEED if randf() < 0.5 else -DODGE_SPEED)
	f.dive_t += dt
	f.moves.dive_level = minf(1.0, f.dive_t / 0.2)
	var dir := f.dive_dir
	var ahead := to.dot(dir)
	if not foe.down and ahead < TACKLE_HIT and ahead > -0.3 and (to - dir * ahead).length() < TACKLE_WIDE:
		# Got him, round the waist: the two of them go over together, the way he was going.
		foe.balance.u += dir * (CHARGE * 0.65)
		foe.tip = dir * 1.2
		foe.body.dazed = minf(1.0, foe.body.dazed + TACKLE_DAZE)
		foe.body.fall(foe.root.position + Vector3(0, 0.6, 0), Vector3.ZERO)
		f.vel *= 0.25
		f.tip = dir * 1.5
		f.body.fall()
		return Vector3.ZERO
	if f.dive_t > DIVE_TIME:
		# Nobody there: flat on his face.
		f.tip = dir * 2.0
		f.body.fall()
		return Vector3.ZERO
	return dir * CHARGE


func _no_tackle(f: Fighter) -> void:
	f.state = SEEK
	f.moves.cancel()
