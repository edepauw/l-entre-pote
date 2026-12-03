extends Node3D

## Sandbox: potes getting together to talk, in twos and threes: standing in a little ring,
## or round a high table (a glass each). One asks another over, or walks up to a group that
## has room; they face each other, look at whoever is talking, the one talking moves his
## hands with his words, the others nod, and now and then the whole group laughs. The word
## goes round; after a while one has had enough and wanders off, and a group of one is no
## group.
##
## Controls: right drag turn the camera, wheel zoom, ZQSD / arrows move the camera ([A]/[E]
## down/up, [Maj] faster), left click give the pote under the mouse a shove, [T] slow
## motion, [R] start again.
##
## Run: Godot --path . res://scenes/discussion.tscn [-- --potes=12 --ivresse=0.3]
##
## Kept light: each pote thinks a few times a second, a group decides who talks a few times
## a minute; one neighbour looked at per tick for elbow room.

const MODEL := "res://models/potes/perso_metal.glb"
const SCALE := 2.1
const ANIM_STRIDE := 0.58
const ACCEL := 4.0
const BRAKE := 8.0
const TURN_RATE := 5.0
const WALK := 1.0
const CAM_SPEED := 4.0
const CAM_FAST := 3.0
const THINK := Vector2(0.25, 0.4)
const ELBOW_ROOM := 0.7
const LOOK_AHEAD := 1.6
const PASS_WIDE := 0.7
const ROOM := 6.0               # half size of the room
## Tables: high round ones, to stand at.
const TABLES := [Vector3(-2.6, 0, -2.2), Vector3(2.8, 0, -1.8), Vector3(-2.2, 0, 2.6), Vector3(2.4, 0, 2.8)]
const TABLE_R := 0.36
const TABLE_H := 0.85
const AT_TABLE := 0.42          # m from the table's edge he stands
const RING := Vector2(0.55, 0.62)       # radius of a standing ring of 2 .. 3
const MAX_GROUP := 3
const JOIN_RANGE := 10.0        # m he will walk to join a group
const ALONE_TIME := Vector2(2.0, 8.0)   # s on his own before he looks for company
const STAY := Vector2(25.0, 70.0)       # s he stays in a group
const SPEAK := Vector2(2.5, 7.0)        # s someone talks before another takes over
const GLANCE := Vector2(1.2, 3.0)       # s the one talking looks at one listener
const NOD_CHANCE := 0.12        # per decision, listening
const LAUGH_CHANCE := 0.22      # when the word changes hands (more drunk)
const LAUGH_TIME := 1.6
const TABLE_CHANCE := 0.4      # a new group takes a free table if there is one
const DOWN_TIME := Vector2(3.0, 5.0)
const RISE_FROM := 1.4
const SHOVE := 1.3

enum { ALONE, JOINING, TALKING, STROLL }


class Group:
	var members: Array = []     # Pote
	var center := Vector3.ZERO
	var table := -1
	var speaker = null          # Pote
	var speak_t := 0.0
	var glance = null           # Pote the speaker looks at
	var glance_t := 0.0


class Pote:
	var id := 0
	var drunk := 0.0
	var root: Node3D
	var anim: AnimationPlayer
	var skel: Skeleton3D
	var body: FloppyBody
	var groove: GrooveWalk
	var talk: TalkMoves
	var balance: Balance
	var solid: AnimatableBody3D
	var label: Label3D
	var bubble: Label3D
	var vel := Vector3.ZERO
	var avoid := Vector3.ZERO
	var state := 0
	var timer := 0.0
	var think := 0.0
	var goal := Vector3.ZERO
	var group: Group
	var stay := 0.0
	var laugh_t := 0.0
	var dodge := 0.0
	var down := false
	var down_t := 0.0
	var doll: LimpBody
	var rise := 1.0
	var rise_way := -1.0
	var stun := 0.0


var _potes: Array[Pote] = []
var _groups: Array[Group] = []
var _table_used: Array[bool] = [false, false, false, false]
var _table_glasses: Array = []          # per table: 3 MeshInstance3D
var _scene: PackedScene
var _count := 12
var _mean_drunk := 0.3
var _slow := false
var _laughs := 0
var _cam: Camera3D
var _yaw := 0.5
var _pitch := -0.55
var _dist := 13.0
var _focus := Vector3(0, 0.8, 0)
var _dragging := false
var _hud: Label
var _hud_t := 0.0
var _count_lbl: Label
var _drunk_lbl: Label
var _tick := 0
var _dots := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--potes="):
			_count = clampi(int(a.get_slice("=", 1)), 1, 20)
		elif a.begins_with("--ivresse="):
			_mean_drunk = clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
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
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.18, 0.1)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.95, 0.65, 0.15)
	var glass_mesh := CylinderMesh.new()
	glass_mesh.top_radius = 0.055
	glass_mesh.bottom_radius = 0.045
	glass_mesh.height = 0.17
	for t: Vector3 in TABLES:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = TABLE_R
		cyl.height = TABLE_H
		cs.shape = cyl
		cs.position.y = TABLE_H * 0.5
		sb.add_child(cs)
		var top := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = TABLE_R
		tm.bottom_radius = TABLE_R
		tm.height = 0.04
		top.mesh = tm
		top.material_override = wood
		top.position.y = TABLE_H
		sb.add_child(top)
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.04
		lm.bottom_radius = 0.06
		lm.height = TABLE_H
		leg.mesh = lm
		leg.material_override = wood
		leg.position.y = TABLE_H * 0.5
		sb.add_child(leg)
		sb.position = t
		add_child(sb)
		var gl: Array = []
		for k in MAX_GROUP:
			var g := MeshInstance3D.new()
			g.mesh = glass_mesh
			g.material_override = glass
			g.visible = false
			add_child(g)
			gl.append(g)
		_table_glasses.append(gl)
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_place_cam()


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
	_groups.clear()
	for i in TABLES.size():
		_table_used[i] = false
		for g: MeshInstance3D in _table_glasses[i]:
			g.visible = false
	_laughs = 0
	for i in _count:
		var p := Pote.new()
		p.id = i
		p.drunk = clampf(_mean_drunk + randf_range(-0.25, 0.25), 0.0, 1.0)
		_build(p, _free_spot(), randf() * TAU)
		p.state = ALONE
		p.timer = randf_range(0.0, ALONE_TIME.y)
		p.think = randf_range(0.0, THINK.y)
		_potes.append(p)


## Somewhere to stand on his own: clear of the tables.
func _free_spot() -> Vector3:
	for _k in 8:
		var p := Vector3(randf_range(-ROOM + 0.8, ROOM - 0.8), 0.0, randf_range(-ROOM + 0.8, ROOM - 0.8))
		var ok := true
		for t: Vector3 in TABLES:
			if p.distance_to(t) < TABLE_R + 1.2:
				ok = false
				break
		if ok:
			return p
	return Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))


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
	var talk := TalkMoves.new()
	talk.body = root
	talk.drunk = p.drunk
	talk.size = randf_range(0.6, 1.4)
	sk.add_child(talk)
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
	label.font_size = 28
	label.outline_size = 8
	label.position = Vector3(0, 2.05, 0)
	label.text = "%d %%" % roundi(p.drunk * 100)
	label.modulate = Color(1, 1, 1, 0.7).lerp(Color(1.0, 0.45, 0.3, 0.7), p.drunk)
	root.add_child(label)
	var bubble := Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.font_size = 48
	bubble.outline_size = 12
	bubble.position = Vector3(0, 2.4, 0)
	bubble.visible = false
	root.add_child(bubble)
	p.root = root
	p.anim = ap
	p.skel = sk
	p.body = body
	p.groove = groove
	p.talk = talk
	p.balance = balance
	p.solid = solid
	p.label = label
	p.bubble = bubble
	p.vel = Vector3.ZERO
	p.down = false
	p.doll = null
	body.knocked.connect(func(dv: Vector3) -> void: balance.push(dv))
	body.reeling.connect(func(dir: Vector3) -> void: balance.doom(dir))
	body.fell.connect(func(point: Vector3, impulse: Vector3) -> void: _fall(p, point, impulse))


# --- getting together -------------------------------------------------------------------

## A new group: him and someone on his own near him, at a free table or standing.
func _start_group(p: Pote) -> bool:
	var other: Pote = null
	var best := 49.0
	for _k in 6:
		var o := _potes[randi() % _potes.size()]
		if o == p or o.down or o.state != ALONE or o.stun > 0.0:
			continue
		var d := o.root.position.distance_squared_to(p.root.position)
		if d < best:
			best = d
			other = o
	if other == null:
		return false
	var g := Group.new()
	var mid := (p.root.position + other.root.position) * 0.5
	mid.y = 0.0
	if randf() < TABLE_CHANCE:
		var tb := -1
		var tb_d := 64.0
		for i in TABLES.size():
			if _table_used[i]:
				continue
			var d: float = (TABLES[i] as Vector3).distance_squared_to(mid)
			if d < tb_d:
				tb_d = d
				tb = i
		if tb >= 0:
			g.table = tb
			_table_used[tb] = true
			g.center = TABLES[tb]
	if g.table < 0:
		# Standing: somewhere between them, clear of the tables and of other groups.
		g.center = _clear(mid)
	_groups.append(g)
	_join(p, g)
	_join(other, g)
	return true


## A spot near `at` with room for a ring.
func _clear(at: Vector3) -> Vector3:
	var c := at
	for _k in 6:
		var ok := true
		for t: Vector3 in TABLES:
			if c.distance_to(t) < TABLE_R + AT_TABLE + RING.y + 0.6:
				c += (c - t).normalized() * 0.5
				ok = false
		for g in _groups:
			if c.distance_to(g.center) < RING.y * 2.0 + 0.9:
				c += (c - g.center + Vector3(0.01, 0, 0)).normalized() * 0.5
				ok = false
		c.x = clampf(c.x, -ROOM + 1.0, ROOM - 1.0)
		c.z = clampf(c.z, -ROOM + 1.0, ROOM - 1.0)
		if ok:
			break
	return c


## Joins a group with room, near him.
func _join_one(p: Pote) -> bool:
	var best: Group = null
	var best_d := JOIN_RANGE * JOIN_RANGE
	for g in _groups:
		if g.members.size() >= MAX_GROUP:
			continue
		var d := g.center.distance_squared_to(p.root.position)
		if d < best_d:
			best_d = d
			best = g
	if best == null:
		return false
	_join(p, best)
	return true


func _join(p: Pote, g: Group) -> void:
	g.members.append(p)
	p.group = g
	p.state = JOINING
	p.stay = randf_range(STAY.x, STAY.y)
	_layout(g)


## Everyone's place round the middle, in the order they stand round it (nobody crosses).
func _layout(g: Group) -> void:
	var n := g.members.size()
	if n == 0:
		return
	g.members.sort_custom(func(a: Pote, b: Pote) -> bool:
		var da := a.root.position - g.center
		var db := b.root.position - g.center
		return atan2(da.x, da.z) < atan2(db.x, db.z))
	var first: Pote = g.members[0]
	var d0 := first.root.position - g.center
	var start := atan2(d0.x, d0.z)
	var r := (TABLE_R + AT_TABLE) if g.table >= 0 else (RING.x if n <= 2 else RING.y)
	for i in n:
		var a := start + TAU * i / n
		var m: Pote = g.members[i]
		m.goal = g.center + Vector3(sin(a), 0.0, cos(a)) * r
		if m.state == TALKING and m.root.position.distance_to(m.goal) > 0.2:
			m.state = JOINING
	_glasses(g)


## A glass on the table in front of each of them.
func _glasses(g: Group) -> void:
	if g.table < 0:
		return
	var gl: Array = _table_glasses[g.table]
	for k in MAX_GROUP:
		var mi: MeshInstance3D = gl[k]
		if k < g.members.size():
			var m: Pote = g.members[k]
			var dir := m.goal - g.center
			dir.y = 0.0
			mi.position = g.center + dir.normalized() * (TABLE_R - 0.12) + Vector3(0, TABLE_H + 0.1, 0)
			mi.visible = true
		else:
			mi.visible = false


func _leave(p: Pote) -> void:
	var g := p.group
	p.group = null
	p.talk.talking = false
	p.talk.look_at = Vector3.ZERO
	p.bubble.visible = false
	if g == null:
		return
	g.members.erase(p)
	if g.speaker == p:
		g.speaker = null
	if g.glance == p:
		g.glance = null
	if g.members.size() < 2:
		# A group of one is no group.
		for m: Pote in g.members.duplicate():
			_leave(m)
			_wander(m)
		_groups.erase(g)
		if g.table >= 0:
			_table_used[g.table] = false
			for mi: MeshInstance3D in _table_glasses[g.table]:
				mi.visible = false
	else:
		_layout(g)


func _wander(p: Pote) -> void:
	p.goal = _clear(p.root.position + Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5)))
	p.state = STROLL


# --- each tick --------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_tick += 1
	var n := _potes.size()
	for g in _groups:
		_group_tick(g, dt)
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
		if p.laugh_t > 0.0:
			p.laugh_t -= dt
			if p.laugh_t <= 0.0:
				p.bubble.visible = p.talk.talking
		p.think -= dt
		if p.think <= 0.0:
			p.think = randf_range(THINK.x, THINK.y)
			_think(p)
		var want := Vector3.ZERO
		var face := Vector3.ZERO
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
				ALONE:
					p.timer -= dt
				JOINING, STROLL:
					var to := p.goal - p.root.position
					to.y = 0.0
					var d := to.length()
					if d > 0.12:
						want = _walk(p, to)
					elif p.state == JOINING:
						p.state = TALKING
					else:
						p.state = ALONE
						p.timer = randf_range(ALONE_TIME.x, ALONE_TIME.y)
				TALKING:
					face = p.group.center - p.root.position
		var v := p.vel.move_toward(want, (ACCEL if want.length() >= p.vel.length() else BRAKE) * dt)
		p.vel = v
		if n > 1 and not bal.active and p.state != TALKING:
			var o := _potes[(p.id + 1 + _tick % maxi(1, n - 1)) % n]
			if o != p and not o.down and (o.group == null or o.group != p.group):
				var away := p.root.position - o.root.position
				away.y = 0.0
				var gap := away.length()
				if gap < ELBOW_ROOM and gap > 0.01:
					p.avoid = away / gap * ((ELBOW_ROOM - gap) * 3.0)
		p.avoid *= 0.9
		if bal.active or p.state == TALKING:
			p.avoid = Vector3.ZERO
		var pos := p.root.position + (v + bal.u + p.avoid) * dt
		pos.x = clampf(pos.x, -ROOM, ROOM)
		pos.z = clampf(pos.z, -ROOM, ROOM)
		p.root.position = pos
		if face.length_squared() > 0.01:
			p.root.rotation.y = rotate_toward(p.root.rotation.y, atan2(face.x, face.z), TURN_RATE * 0.6 * dt)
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


## Who talks, and who he looks at; everyone else looks at him.
func _group_tick(g: Group, dt: float) -> void:
	var here := 0
	for m: Pote in g.members:
		if m.state == TALKING:
			here += 1
	if here < 2:
		if g.speaker != null:
			(g.speaker as Pote).talk.talking = false
			(g.speaker as Pote).bubble.visible = false
			g.speaker = null
		for m: Pote in g.members:
			# On his way: looking at where he is going, or at the others already there.
			m.talk.look_at = Vector3.ZERO if m.state != TALKING else _head_of(g.members[0] if g.members[0] != m else g.members[g.members.size() - 1])
		return
	g.speak_t -= dt
	if g.speaker == null or g.speak_t <= 0.0 or (g.speaker as Pote).state != TALKING:
		var before: Pote = g.speaker
		if before != null:
			before.talk.talking = false
			before.bubble.visible = before.laugh_t > 0.0
		# Someone else, mostly; drunk, he goes on.
		var next: Pote = g.members[randi() % g.members.size()]
		if next == before and randf() < 0.6:
			next = g.members[(g.members.find(before) + 1) % g.members.size()]
		if next.state != TALKING:
			next = before if before != null and before.state == TALKING else null
		g.speaker = next
		g.speak_t = randf_range(SPEAK.x, SPEAK.y) * (1.0 + (0.6 * next.drunk if next else 0.0))
		g.glance_t = 0.0
		if before != null and next != null:
			var mood := 0.0
			for m: Pote in g.members:
				mood += m.drunk
			if randf() < LAUGH_CHANCE * (1.0 + mood / g.members.size()):
				_laugh(g)
		if next != null:
			next.talk.talking = true
			next.bubble.visible = true
	var sp: Pote = g.speaker
	if sp == null:
		return
	# The one talking looks from one to another.
	g.glance_t -= dt
	if g.glance == null or g.glance_t <= 0.0 or g.glance == sp or not g.members.has(g.glance):
		g.glance_t = randf_range(GLANCE.x, GLANCE.y)
		var pick: Pote = g.members[randi() % g.members.size()]
		if pick == sp:
			pick = g.members[(g.members.find(sp) + 1) % g.members.size()]
		g.glance = pick
	sp.talk.look_at = _head_of(g.glance)
	for m: Pote in g.members:
		if m != sp:
			m.talk.look_at = _head_of(sp) if m.state == TALKING else Vector3.ZERO


func _head_of(p: Pote) -> Vector3:
	return p.root.position + Vector3(0, 1.35, 0)


func _laugh(g: Group) -> void:
	_laughs += 1
	for m: Pote in g.members:
		if m.state == TALKING:
			m.talk.laugh()
			m.laugh_t = LAUGH_TIME
			m.bubble.text = "ha ha !"
			m.bubble.modulate = Color(1.0, 0.85, 0.4)
			m.bubble.visible = true


## The speech bubble's dots, and a few decisions.
func _think(p: Pote) -> void:
	var eff := p.body.unsteady()
	p.balance.drunk = eff
	p.groove.drunk = eff
	p.talk.drunk = eff
	if p.talk.talking and p.laugh_t <= 0.0:
		p.bubble.text = ["•", "• •", "• • •"][(_tick / 12 + p.id) % 3]
		p.bubble.modulate = Color(1, 1, 1)
	match p.state:
		ALONE:
			if p.timer <= 0.0 and p.stun <= 0.0 and not p.balance.active:
				if not (randf() < 0.55 and _join_one(p)) and not _start_group(p):
					p.timer = randf_range(1.0, 3.0)
		TALKING:
			p.stay -= THINK.y
			if p.stay <= 0.0:
				_leave(p)
				_wander(p)
			elif p.group and p.group.speaker != p and randf() < NOD_CHANCE:
				p.talk.nod()
	_look_ahead(p)


## Someone in his way: round him (see boire.gd).
func _look_ahead(p: Pote) -> void:
	p.dodge = 0.0
	if p.state != JOINING and p.state != STROLL:
		return
	var to := p.goal - p.root.position
	to.y = 0.0
	var left := to.length()
	if left < 0.4:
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
		if ahead <= 0.0 or ahead > minf(best, left - 0.2):
			continue
		var off := rel.dot(side)
		if absf(off) > PASS_WIDE:
			continue
		best = ahead
		var way := -signf(off) if absf(off) > 0.05 else (1.0 if p.id % 2 == 0 else -1.0)
		p.dodge = clampf(way * (1.0 - ahead / LOOK_AHEAD) * 1.6, -1.0, 1.0)


func _walk(p: Pote, to: Vector3) -> Vector3:
	var d := to.length()
	var dir := to / d
	var speed := minf(WALK * (1.0 - 0.3 * p.drunk), d * 2.0 + 0.2)
	if p.dodge != 0.0:
		var side := Vector3(dir.z, 0.0, -dir.x)
		speed *= 1.0 - 0.35 * absf(p.dodge)
		dir = (dir + side * (p.dodge * 1.3)).normalized()
	return dir * speed


# --- down and up again ------------------------------------------------------------------

func _fall(p: Pote, point: Vector3, impulse: Vector3) -> void:
	if p.down:
		return
	_leave(p)
	p.down = true
	p.down_t = randf_range(DOWN_TIME.x, DOWN_TIME.y)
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
	p.state = ALONE
	p.timer = randf_range(2.0, 5.0)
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
	var alone := 0
	var tables := 0
	for g in _groups:
		if g.table >= 0:
			tables += 1
	for p in _potes:
		if p.group == null and not p.down:
			alone += 1
	_hud.text = "%d img/s%s\nGroupes : %d (dont %d à une table) · seuls : %d · fous rires : %d" % [
		roundi(Engine.get_frames_per_second()), "   · RALENTI" if _slow else "", _groups.size(), tables, alone, _laughs]
