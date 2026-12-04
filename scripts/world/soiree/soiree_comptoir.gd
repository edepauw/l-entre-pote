class_name SoireeComptoir
extends Node3D

## The bar counter: places along it, each with a full glass the barman puts down again a
## moment after it is taken. Its front faces +z (local), the potes stand in front of it.
## It also looks after the glasses lying about (they pour out what is left in them, and the
## oldest go when there are too many).

const DEPTH := 0.6
const HEIGHT := 0.8
const SLOT_GAP := 0.85
const STAND_OFF := 0.42         # m from its front edge a pote stands to take his glass
const GLASS_IN := 0.06          # m the glass sits in from the edge
const REFILL := Vector2(1.5, 3.5)
const MAX_LOOSE := 30
const POUR := 1.6               # of a tipped glass a second
const POUR_DROPS := 45.0

class Slot:
	var x := 0.0
	var glass: Chope
	var taken_by := -1
	var refill := 0.0

var slots: Array[Slot] = []
var half := 2.0
var drops: BeerDrops
var _loose: Array[Chope] = []


## A counter with `n` places, its front edge along x at local z = 0.
func build(n: int) -> void:
	half = n * SLOT_GAP * 0.5 + 0.3
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(half * 2.0, HEIGHT, DEPTH)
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
	tm.size = Vector3(half * 2.0 + 0.1, 0.05, DEPTH + 0.1)
	top.mesh = tm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.22, 0.12, 0.07)
	top.material_override = dark
	top.position.y = HEIGHT * 0.5 + 0.025
	sb.add_child(top)
	sb.position = Vector3(0, HEIGHT * 0.5, -DEPTH * 0.5)
	add_child(sb)
	for i in n:
		var s := Slot.new()
		s.x = (i - (n - 1) * 0.5) * SLOT_GAP
		slots.append(s)
		_serve(s)
	if drops:
		drops.tops.append([Rect2(position.x - half, position.z - DEPTH, half * 2.0, DEPTH), HEIGHT + 0.05])


func _serve(s: Slot) -> void:
	var g := Chope.make(get_parent())
	g.rb.global_position = to_global(Vector3(s.x, HEIGHT + Chope.H * 0.5 + 0.03, -GLASS_IN))
	s.glass = g
	s.refill = 0.0


## A free place for pote `id`, the nearest to `from` (one with a glass on it if possible);
## -1: none free.
func take_slot(id: int, from: Vector3) -> int:
	var best := -1
	var best_d := INF
	var lx := to_local(from).x
	for i in slots.size():
		var s := slots[i]
		if s.taken_by >= 0:
			continue
		var d := absf(s.x - lx) + (0.0 if s.glass else 1.5)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		slots[best].taken_by = id
	return best


func free_slot(i: int, id: int) -> void:
	if i >= 0 and i < slots.size() and slots[i].taken_by == id:
		slots[i].taken_by = -1


## Where he stands at place i, world.
func stand_point(i: int) -> Vector3:
	return to_global(Vector3(slots[i].x, 0.0, STAND_OFF))


## Which way he faces at the counter, world.
func facing() -> Vector3:
	return -global_basis.z


func glass_at(i: int) -> Chope:
	return slots[i].glass


## Takes the glass off place i (the barman puts another one down soon).
func take_glass(i: int) -> Chope:
	var s := slots[i]
	var g := s.glass
	s.glass = null
	s.refill = randf_range(REFILL.x, REFILL.y)
	return g


## A glass let go of somewhere in the room: it pours out, and goes when there are too many.
func loose(g: Chope) -> void:
	_loose.append(g)
	if _loose.size() > MAX_LOOSE:
		var old: Chope = _loose.pop_front()
		if is_instance_valid(old.rb):
			old.rb.queue_free()


## Keeps a pote's feet out of the counter (and behind it).
func keep_out(pos: Vector3) -> Vector3:
	var l := to_local(pos)
	if absf(l.x) < half + 0.35 and l.z < STAND_OFF - 0.02:
		l.z = STAND_OFF - 0.02
		return to_global(l)
	return pos


func _physics_process(dt: float) -> void:
	for s in slots:
		if s.glass == null:
			s.refill -= dt
			if s.refill <= 0.0:
				_serve(s)
	for g in _loose:
		_pour(g, dt)


## A glass in nobody's hand, tipped over with beer still in it, empties itself.
func _pour(g: Chope, dt: float) -> void:
	if g.held or g.fill <= 0.0 or not is_instance_valid(g.rb):
		return
	var up_y := g.rb.global_basis.y.y
	if up_y > 0.35:
		return
	var rate := (0.35 - up_y) / 1.35
	g.set_fill(g.fill - POUR * rate * dt)
	if drops == null:
		return
	g.pour += POUR_DROPS * (0.4 + rate) * dt
	var lip := g.lip()
	var v := g.rb.linear_velocity
	while g.pour >= 1.0:
		g.pour -= 1.0
		drops.drop(lip, v * 0.8 + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.1), randf_range(-0.3, 0.3)))


func clear_glasses() -> void:
	for s in slots:
		if s.glass and is_instance_valid(s.glass.rb):
			s.glass.rb.queue_free()
		s.glass = null
		s.taken_by = -1
		s.refill = randf_range(0.0, 1.0)
	for g in _loose:
		if is_instance_valid(g.rb):
			g.rb.queue_free()
	_loose.clear()
