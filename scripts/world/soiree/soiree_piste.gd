class_name SoireePiste
extends Node3D

## The dance floor: a disc that lights up on the beat, a juke-box behind it, places on it
## in rings. Keeps the beat for everyone (`clock`, `bpm`) so the floor dances together.

const JUKEBOX := "res://models/bar/jukebox.glb"
const SPOT_GAP := 0.95

var radius := 3.0
var bpm := 120.0
var clock := 0.0
var spots: Array[Vector3] = []          # world
var taken: Array[int] = []
var juke_at := Vector3.ZERO             # world
var _mat: StandardMaterial3D
var _light: OmniLight3D


func build(r: float) -> void:
	radius = r
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = 0.02
	cyl.radial_segments = 48
	disc.mesh = cyl
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.2, 0.12, 0.3)
	_mat.emission_enabled = true
	_mat.emission = Color(0.9, 0.3, 1.0)
	disc.material_override = _mat
	add_child(disc)
	# The juke-box, behind the floor (local -z).
	var local_juke := Vector3(0, 0, -r - 0.9)
	var jb_scene := load(JUKEBOX) as PackedScene
	if jb_scene:
		var jb := jb_scene.instantiate() as Node3D
		add_child(jb)
		var aabb := _aabb(jb)
		var s := 1.5 / maxf(0.01, aabb.size.y)
		jb.scale = Vector3.ONE * s
		jb.position = local_juke - Vector3(0, aabb.position.y * s, 0)
	juke_at = to_global(local_juke)
	_light = OmniLight3D.new()
	_light.position = local_juke + Vector3(0, 1.6, 0.6)
	_light.omni_range = 7.0
	_light.light_color = Color(1.0, 0.5, 0.9)
	add_child(_light)
	var d := 0.0
	while d <= r - 0.5:
		var n := maxi(1, int(TAU * d / SPOT_GAP))
		for k in n:
			var a := TAU * k / n + d
			spots.append(to_global(Vector3(sin(a) * d, 0.0, cos(a) * d)))
		d += SPOT_GAP
	taken.resize(spots.size())
	taken.fill(-1)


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


## A free place for pote `id`: of a few picked at random, the one with the most room round
## it (and not too far from `from`); -1 when the floor is full.
func take_spot(id: int, from: Vector3) -> int:
	var best := -1
	var best_v := -INF
	for _k in 10:
		var i := randi() % spots.size()
		if taken[i] >= 0:
			continue
		var room := 3.0
		for j in spots.size():
			if taken[j] >= 0:
				room = minf(room, spots[i].distance_to(spots[j]))
		var v := room - 0.15 * spots[i].distance_to(from)
		if v > best_v:
			best_v = v
			best = i
	if best >= 0:
		taken[best] = id
	return best


func free_spot(i: int, id: int) -> void:
	if i >= 0 and i < taken.size() and taken[i] == id:
		taken[i] = -1


## Is this point on the floor (with some margin)?
func on_floor(p: Vector3, margin := 0.0) -> bool:
	var l := to_local(p)
	return Vector2(l.x, l.z).length() < radius + margin


func dancers() -> int:
	var n := 0
	for t in taken:
		if t >= 0:
			n += 1
	return n


func clear() -> void:
	taken.fill(-1)


func _physics_process(dt: float) -> void:
	clock += dt


func _process(_dt: float) -> void:
	var ph := fposmod(clock * bpm / 60.0, 1.0)
	var flash := (1.0 - ph) * (1.0 - ph)
	_mat.emission_energy_multiplier = 0.15 + 1.2 * flash
	_light.light_energy = 0.6 + 2.5 * flash
