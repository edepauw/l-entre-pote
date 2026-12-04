class_name SoireeCausette
extends Node3D

## Where potes get together to talk (see discussion.gd, which this comes from): high tables
## to stand at, and standing rings in a part of the room. Someone who feels like talking
## joins a group with room near him, or starts one (at a free table, or standing) and waits
## there for company. When two or more are there, the word goes round: the one talking moves
## his hands and looks from one to another, the others look at him and nod, and now and then
## the whole group laughs (more often the drunker they are).

const TABLE_R := 0.36
const TABLE_H := 0.85
const AT_TABLE := 0.42
const RING := Vector2(0.55, 0.65)       # radius of a standing ring of 2 .. more
const MAX_GROUP := 4
const JOIN_RANGE := 12.0
const TABLE_CHANCE := 0.6
const SPEAK := Vector2(2.5, 7.0)
const GLANCE := Vector2(1.2, 3.0)
const NOD := 0.35               # nods a second, listening
const LAUGH_CHANCE := 0.22      # when the word changes hands (more drunk)
const LAUGH_TIME := 1.6

class Group:
	var members: Array[PoteBody] = []
	var places := {}            # PoteBody -> Vector3
	var center := Vector3.ZERO
	var table := -1
	var speaker: PoteBody
	var speak_t := 0.0
	var glance: PoteBody
	var glance_t := 0.0

var tables: Array[Vector3] = []
var used: Array[bool] = []
var zone := Rect2(-5, -5, 10, 10)       # where standing rings may go (x, z)
## func(p: Vector3) -> bool: somewhere a ring must not stand (the dance floor...).
var blocked: Callable
var groups: Array[Group] = []
var laughs := 0
var _tick := 0


## High tables at `at` (world), standing rings within `zone_`.
func build(at: Array, zone_: Rect2) -> void:
	zone = zone_
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.18, 0.1)
	for t: Vector3 in at:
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
		add_child(sb)
		sb.global_position = t
		tables.append(t)
		used.append(false)


## Keeps a pote's feet off the tables.
func keep_out(pos: Vector3) -> Vector3:
	for t in tables:
		var d := pos - t
		d.y = 0.0
		var r := TABLE_R + 0.25
		if d.length_squared() < r * r and d.length_squared() > 1e-6:
			pos = t + d.normalized() * r
	return pos


## Pote p wants to talk: into a group with room near him, or a new one of his own. With
## `at_table`, he wants a table to lean on: a table group with room, or a free table; null
## when there is none.
func join(p: PoteBody, at_table := false) -> Group:
	var best: Group = null
	var best_d := JOIN_RANGE * JOIN_RANGE * (4.0 if at_table else 1.0)
	for g in groups:
		if g.members.size() >= MAX_GROUP or (at_table and g.table < 0):
			continue
		# A lone one waiting is the best company to find.
		var d := g.center.distance_squared_to(p.position) * (0.5 if g.members.size() == 1 else 1.0)
		if d < best_d:
			best_d = d
			best = g
	if best == null:
		best = Group.new()
		if at_table or randf() < TABLE_CHANCE:
			var tb := -1
			var tb_d := INF
			for i in tables.size():
				if used[i]:
					continue
				var d := tables[i].distance_squared_to(p.position)
				if d < tb_d:
					tb_d = d
					tb = i
			if tb >= 0:
				best.table = tb
				used[tb] = true
				best.center = tables[tb]
		if best.table < 0:
			if at_table:
				return null
			best.center = _clear(p.position)
		groups.append(best)
	best.members.append(p)
	_layout(best)
	return best


func leave(p: PoteBody, g: Group) -> void:
	if g == null or not g.members.has(p):
		return
	g.members.erase(p)
	g.places.erase(p)
	p.talk.talking = false
	p.talk.look_at = Vector3.ZERO
	p.say("")
	if g.speaker == p:
		g.speaker = null
	if g.glance == p:
		g.glance = null
	if g.members.is_empty():
		groups.erase(g)
		if g.table >= 0:
			used[g.table] = false
	else:
		_layout(g)


## Where p stands in his group, world.
func place(p: PoteBody, g: Group) -> Vector3:
	return g.places.get(p, g.center)


## How many of the group are there (standing at their place).
func here(g: Group) -> int:
	var n := 0
	for m in g.members:
		if m.arrived and not m.busy():
			n += 1
	return n


func clear() -> void:
	groups.clear()
	used.fill(false)


## A spot near `at` with room for a ring: clear of the tables, the other groups, and
## whatever `blocked` says.
func _clear(at: Vector3) -> Vector3:
	var c := Vector3(clampf(at.x, zone.position.x, zone.end.x), 0.0, clampf(at.z, zone.position.y, zone.end.y))
	var mid := Vector3(zone.get_center().x, 0.0, zone.get_center().y)
	for _k in 10:
		var ok := true
		for t in tables:
			if c.distance_to(t) < TABLE_R + AT_TABLE + RING.y + 0.6:
				c += (c - t + Vector3(0.01, 0, 0)).normalized() * 0.5
				ok = false
		for g in groups:
			if c.distance_to(g.center) < RING.y * 2.0 + 0.9:
				c += (c - g.center + Vector3(0.01, 0, 0)).normalized() * 0.5
				ok = false
		if blocked.is_valid() and blocked.call(c):
			c = c.move_toward(mid, 0.8)
			ok = false
		c.x = clampf(c.x, zone.position.x, zone.end.x)
		c.z = clampf(c.z, zone.position.y, zone.end.y)
		if ok:
			break
	return c


## Everyone's place round the middle, in the order they stand round it (nobody crosses).
func _layout(g: Group) -> void:
	var n := g.members.size()
	if n == 0:
		return
	var c := g.center
	g.members.sort_custom(func(a: PoteBody, b: PoteBody) -> bool:
		var da := a.position - c
		var db := b.position - c
		return atan2(da.x, da.z) < atan2(db.x, db.z))
	var d0 := g.members[0].position - c
	var start := atan2(d0.x, d0.z)
	var r := (TABLE_R + AT_TABLE) if g.table >= 0 else (RING.x if n <= 2 else RING.y)
	for i in n:
		var a := start + TAU * i / n
		g.places[g.members[i]] = c + Vector3(sin(a), 0.0, cos(a)) * r


func _physics_process(dt: float) -> void:
	_tick += 1
	for g in groups:
		_group_tick(g, dt)


## Who talks, and who he looks at; everyone else looks at him.
func _group_tick(g: Group, dt: float) -> void:
	var there: Array[PoteBody] = []
	for m in g.members:
		if m.arrived and not m.busy():
			there.append(m)
	if there.size() < 2:
		if g.speaker != null:
			g.speaker.talk.talking = false
			g.speaker.say("")
			g.speaker = null
		for m in g.members:
			# Waiting: looking about, at whoever is on his way over.
			var other: PoteBody = null
			for o in g.members:
				if o != m:
					other = o
			m.talk.look_at = _head_of(other) if other != null and m.arrived else Vector3.ZERO
		return
	g.speak_t -= dt
	if g.speaker == null or g.speak_t <= 0.0 or not there.has(g.speaker):
		var before := g.speaker
		if before != null:
			before.talk.talking = false
			before.say("")
		# Someone else, mostly; drunk, he goes on.
		var next: PoteBody = there[randi() % there.size()]
		if next == before and randf() < 0.6:
			next = there[(there.find(before) + 1) % there.size()]
		g.speaker = next
		g.speak_t = randf_range(SPEAK.x, SPEAK.y) * (1.0 + 0.6 * next.drunk)
		g.glance_t = 0.0
		if before != null:
			var mood := 0.0
			for m in there:
				mood += m.drunk
			if randf() < LAUGH_CHANCE * (1.0 + mood / there.size()):
				_laugh(there)
		next.talk.talking = true
	var sp := g.speaker
	if sp._bubble_t <= 0.0:
		sp.say(["•", "• •", "• • •"][(_tick / 12 + sp.id) % 3])
	# The one talking looks from one to another.
	g.glance_t -= dt
	if g.glance == null or g.glance_t <= 0.0 or g.glance == sp or not there.has(g.glance):
		g.glance_t = randf_range(GLANCE.x, GLANCE.y)
		var pick: PoteBody = there[randi() % there.size()]
		if pick == sp:
			pick = there[(there.find(sp) + 1) % there.size()]
		g.glance = pick
	sp.talk.look_at = _head_of(g.glance)
	for m in g.members:
		if m == sp:
			continue
		if there.has(m):
			m.talk.look_at = _head_of(sp)
			if randf() < NOD * dt:
				m.talk.nod()
		else:
			m.talk.look_at = Vector3.ZERO


func _head_of(p: PoteBody) -> Vector3:
	return p.position + Vector3(0, 1.35, 0)


func _laugh(there: Array[PoteBody]) -> void:
	laughs += 1
	for m in there:
		m.talk.laugh()
		m.eyes.laugh()
		m.say("ha ha !", Color(1.0, 0.85, 0.4), LAUGH_TIME)
