class_name Chope
extends RefCounted

## A pint glass with beer in it: a rigid body when it stands or rolls about, frozen in a hand
## while someone carries it. Shared shapes and materials, made once.

## A loose glass: its own layer (not the world's: never in the navmesh, never a wall to the
## player's aim), and it lands on the world (floor, counter, tables).
const LAYER_GLASS := 16
const R := 0.075
const H := 0.25
const LIQ_H := 0.215

static var _shape: CylinderShape3D
static var _mesh: CylinderMesh
static var _liq_mesh: CylinderMesh
static var _glass_mat: StandardMaterial3D
static var beer_mat: StandardMaterial3D

var rb: RigidBody3D
var liquid: MeshInstance3D
var fill := 1.0
var held := false
## What is in it (a Catalog.DRINKS id, "" the sandboxes' beer) and how much one glass of it
## goes to his head (PoteBody: drunk per glass).
var drink := ""
var force := 0.12
static var _drink_mats := {}
var pour := 0.0          # drops owed while it pours out (fractions carried over)
## A can, not a glass (Chope.make_can): no beer to see, crushed on the floor when empty.
var is_can := false
const CAN_R := 0.034
const CAN_H := 0.125
static var _can_mesh: CylinderMesh
static var _can_shape: CylinderShape3D
static var _can_mat: StandardMaterial3D


## A can of beer, held like the glass (the hand closes on it a little further out).
static func make_can(parent: Node) -> Chope:
	_init_shared()
	if _can_mesh == null:
		_can_mesh = CylinderMesh.new()
		_can_mesh.top_radius = CAN_R * 0.85
		_can_mesh.bottom_radius = CAN_R
		_can_mesh.height = CAN_H
		_can_mesh.radial_segments = 16
		_can_shape = CylinderShape3D.new()
		_can_shape.radius = CAN_R
		_can_shape.height = CAN_H
		_can_mat = StandardMaterial3D.new()
		_can_mat.albedo_color = Color(0.82, 0.83, 0.85)
		_can_mat.metallic = 0.9
		_can_mat.roughness = 0.3
	var g := Chope.new()
	g.is_can = true
	var rb := RigidBody3D.new()
	rb.mass = 0.35
	rb.collision_layer = LAYER_GLASS
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	cs.shape = _can_shape
	rb.add_child(cs)
	var body := MeshInstance3D.new()
	body.mesh = _can_mesh
	body.material_override = _can_mat
	body.position.x = R - CAN_R
	rb.add_child(body)
	# Beer inside, out of sight: set_fill still has something to scale.
	var liq := MeshInstance3D.new()
	liq.mesh = _liq_mesh
	liq.visible = false
	liq.set_meta("hidden", true)
	rb.add_child(liq)
	g.rb = rb
	g.liquid = liq
	g.set_fill(1.0)
	parent.add_child(rb)
	return g


static func _init_shared() -> void:
	if _shape != null:
		return
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.85, 0.92, 0.95, 0.3)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.roughness = 0.1
	beer_mat = StandardMaterial3D.new()
	beer_mat.albedo_color = Color(0.85, 0.55, 0.1)
	beer_mat.roughness = 0.3
	_shape = CylinderShape3D.new()
	_shape.radius = R
	_shape.height = H
	_mesh = CylinderMesh.new()
	_mesh.top_radius = R
	_mesh.bottom_radius = R * 0.85
	_mesh.height = H
	_liq_mesh = CylinderMesh.new()
	_liq_mesh.top_radius = R * 0.88
	_liq_mesh.bottom_radius = R * 0.75
	_liq_mesh.height = LIQ_H


static func make(parent: Node) -> Chope:
	_init_shared()
	var g := Chope.new()
	var rb := RigidBody3D.new()
	rb.mass = 0.4
	rb.collision_layer = LAYER_GLASS
	rb.collision_mask = 1
	var cs := CollisionShape3D.new()
	cs.shape = _shape
	rb.add_child(cs)
	var shell := MeshInstance3D.new()
	shell.mesh = _mesh
	shell.material_override = _glass_mat
	rb.add_child(shell)
	var liq := MeshInstance3D.new()
	liq.mesh = _liq_mesh
	liq.material_override = beer_mat
	rb.add_child(liq)
	g.rb = rb
	g.liquid = liq
	g.set_fill(1.0)
	parent.add_child(rb)
	return g


func set_fill(f: float) -> void:
	fill = maxf(0.0, f)
	liquid.visible = fill > 0.01 and not is_can
	liquid.scale.y = maxf(0.01, fill)
	liquid.position.y = -H * 0.5 + 0.008 + LIQ_H * fill * 0.5


## Fills it with a drink of the bar: its colour, how strong it is (none: lemonade), and its
## label round the glass.
func set_drink(id: String) -> void:
	drink = id
	if Catalog.DRINKS.has(id) and rb.get_node_or_null("Logo") == null:
		var lg: Node3D
		if is_can:
			lg = Glass.logo_strip(rb, CAN_R + 0.002, 0.0, CAN_H * 0.5, id)
			lg.position.x = R - CAN_R
			# The can wears its beer's colour round the label.
			var col: Color = Catalog.DRINKS[id].get("color", Color(0.8, 0.8, 0.8))
			var band := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = CAN_R + 0.001
			bm.bottom_radius = CAN_R + 0.001
			bm.height = CAN_H * 0.72
			bm.radial_segments = 16
			band.mesh = bm
			band.material_override = Geo.std(col.darkened(0.2), 0.4, 0.5)
			band.position.x = R - CAN_R
			rb.add_child(band)
		else:
			lg = Glass.logo_strip(rb, R * 0.93 + 0.003, H * 0.05, H * 0.4, id)
		lg.name = "Logo"
	var d: Dictionary = Catalog.DRINKS.get(id, {})
	force = float(d.get("force", 0.12 if d.get("alcool", true) else 0.0))
	if d.has("color"):
		if not _drink_mats.has(id):
			var m := beer_mat.duplicate() as StandardMaterial3D
			m.albedo_color = d.color
			_drink_mats[id] = m
		liquid.material_override = _drink_mats[id]


## Into a hand: frozen, touching nothing.
func grab() -> void:
	held = true
	rb.freeze = true
	rb.collision_layer = 0
	rb.collision_mask = 0


## Out of the hand, as it is, going at `v`.
func release(v: Vector3) -> void:
	held = false
	rb.freeze = false
	rb.collision_layer = LAYER_GLASS
	rb.collision_mask = 1
	rb.linear_velocity = v


## Where beer leaves it: the lowest point of its rim.
func lip() -> Vector3:
	var b := rb.global_basis
	var up := b.y
	var down := Vector3.DOWN - up * up.dot(Vector3.DOWN)
	if down.length_squared() > 1e-4:
		down = down.normalized() * R
	return rb.global_position + up * (H * 0.5) + down
