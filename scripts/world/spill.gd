class_name Spill
extends Node3D

## Drops of drink a clumsy client lets run down his chin: they fall, burst into a few
## droplets on the floor and leave a small puddle that dries up. One per client, in world
## space (the drops keep falling when he walks on).

const GRAVITY := 9.8
const DROP_R := 0.012
const PUDDLE_TIME := 5.0

static var _sphere: SphereMesh
static var _disc: CylinderMesh

var floor_y := 0.0
## Set when its client is gone: frees itself once the last puddle has dried.
var orphan := false
var _mat: StandardMaterial3D
var _puddle_mat: StandardMaterial3D
## {node, vel} falling drops; {node, vel, life} splash droplets; {node, age, size} puddles.
var _drops: Array = []
var _bits: Array = []
var _puddles: Array = []
## {node, life, r} drops stuck on the face; {node, t, out, r} drops running down the chin.
var _stuck: Array = []
var _runs: Array = []


func _init() -> void:
	top_level = true
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 8
		_sphere.rings = 4
		_disc = CylinderMesh.new()
		_disc.top_radius = 1.0
		_disc.bottom_radius = 1.0
		_disc.height = 0.004
		_disc.radial_segments = 16
		_disc.rings = 1
	set_color(Color(1, 0.8, 0.2))


func set_color(c: Color) -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.1
	_mat.emission_enabled = true
	_mat.emission = c * 0.6
	_puddle_mat = _mat.duplicate()
	_puddle_mat.albedo_color = Color(c.r, c.g, c.b, 0.45)


func _ball(r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * r
	add_child(mi)
	return mi


## Lets one drop go at `from` (world), with a little push.
func drip(from: Vector3, push: Vector3) -> void:
	var n := _ball(DROP_R * randf_range(0.7, 1.2), _mat)
	n.global_position = from
	_drops.append({node = n, vel = push})


## Beer missing the mouth at `at` (world): a spray of droplets bursting out, a few stuck
## on the face around it, and one trickle running down the chin before it drops. Stuck
## drops and trickles ride on `face` (they move with the head).
func splash_face(face: Node3D, at: Vector3, out: Vector3, side: Vector3) -> void:
	for i in randi_range(4, 7):
		var bit := _ball(DROP_R * randf_range(0.5, 0.85), _mat)
		bit.global_position = at
		var v := out * randf_range(0.3, 0.8) + side * randf_range(-0.9, 0.9) + Vector3.UP * randf_range(0.2, 0.7)
		_bits.append({node = bit, vel = v, life = 0.3, r = bit.scale.x})
	for i in randi_range(2, 3):
		var s := _ball(DROP_R * randf_range(0.6, 0.95), _mat)
		s.reparent(face, false)
		var spot := at + side * randf_range(-0.09, 0.09) + Vector3.UP * randf_range(-0.08, 0.04) - out * 0.012
		s.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * s.scale.x), spot)
		_stuck.append({node = s, life = randf_range(1.2, 2.2), r = s.scale.x})
	var run := _ball(DROP_R * randf_range(0.8, 1.1), _mat)
	run.reparent(face, false)
	run.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * run.scale.x), at + side * randf_range(-0.03, 0.03) - out * 0.008)
	_runs.append({node = run, t = randf_range(0.25, 0.55), out = out, r = run.scale.x})


func busy() -> bool:
	return not (_drops.is_empty() and _bits.is_empty() and _puddles.is_empty() and _stuck.is_empty() and _runs.is_empty())


func _process(delta: float) -> void:
	for s in _stuck.duplicate():
		s.life -= delta
		if not is_instance_valid(s.node) or s.life <= 0.0:
			if is_instance_valid(s.node):
				s.node.queue_free()
			_stuck.erase(s)
			continue
		var n: MeshInstance3D = s.node
		var k := clampf(s.life / 0.4, 0.0, 1.0)
		n.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * s.r * k), n.global_position)
	for r in _runs.duplicate():
		if not is_instance_valid(r.node):
			_runs.erase(r)
			continue
		var n: MeshInstance3D = r.node
		r.t -= delta
		# Runs down the chin, stretched, then lets go.
		n.global_transform = Transform3D(Basis.from_scale(Vector3(r.r, r.r * 1.8, r.r)), n.global_position + (Vector3.DOWN * 0.14 + r.out * 0.03) * delta)
		if r.t <= 0.0:
			n.reparent(self, true)
			n.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * r.r), n.global_position)
			_drops.append({node = n, vel = Vector3.DOWN * 0.15 + r.out * 0.25})
			_runs.erase(r)
	for d in _drops.duplicate():
		var n: MeshInstance3D = d.node
		d.vel.y -= GRAVITY * delta
		n.global_position += d.vel * delta
		# Stretched along the fall, like a real drop.
		var r := n.scale.x
		n.scale = Vector3(r, r * clampf(1.0 + d.vel.length() * 0.35, 1.0, 2.5), r)
		if n.global_position.y <= floor_y + r:
			_splash(Vector3(n.global_position.x, floor_y, n.global_position.z), r)
			n.queue_free()
			_drops.erase(d)
	for b in _bits.duplicate():
		var n: MeshInstance3D = b.node
		b.life -= delta
		b.vel.y -= GRAVITY * delta
		n.global_position += b.vel * delta
		if n.global_position.y < floor_y:
			n.global_position.y = floor_y
			b.vel = Vector3.ZERO
		n.scale = Vector3.ONE * b.r * clampf(b.life / 0.35, 0.0, 1.0)
		if b.life <= 0.0:
			n.queue_free()
			_bits.erase(b)
	for p in _puddles.duplicate():
		var n: MeshInstance3D = p.node
		p.age += delta
		var grow := clampf(p.age / 0.25, 0.0, 1.0)
		var dry := clampf(1.0 - (p.age - PUDDLE_TIME * 0.6) / (PUDDLE_TIME * 0.4), 0.0, 1.0)
		n.scale = Vector3(p.size * grow * (0.6 + 0.4 * dry), 1.0, p.size * grow * (0.6 + 0.4 * dry))
		if p.age >= PUDDLE_TIME:
			n.queue_free()
			_puddles.erase(p)
	if orphan and not busy():
		queue_free()


## The drop bursts into droplets flying out in a ring and leaves a little puddle.
func _splash(at: Vector3, r: float) -> void:
	var count := randi_range(5, 8)
	for i in count:
		var a := TAU * (float(i) + randf() * 0.6) / count
		var out := randf_range(0.5, 1.1)
		var bit := _ball(r * randf_range(0.35, 0.6), _mat)
		bit.global_position = at + Vector3(0, 0.005, 0)
		_bits.append({node = bit, vel = Vector3(cos(a) * out, randf_range(0.9, 1.6), sin(a) * out), life = 0.35, r = bit.scale.x})
	# Puddles merge where drops keep landing: grow the one nearby instead of stacking.
	for p in _puddles:
		var n: MeshInstance3D = p.node
		if Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length() < p.size * 0.8:
			p.size = minf(p.size + 0.006, 0.09)
			p.age = minf(p.age, 0.25)
			return
	var mi := MeshInstance3D.new()
	mi.mesh = _disc
	mi.material_override = _puddle_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at + Vector3(0, 0.003, 0)
	_puddles.append({node = mi, age = 0.0, size = randf_range(0.02, 0.032)})
