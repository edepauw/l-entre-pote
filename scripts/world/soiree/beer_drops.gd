class_name BeerDrops
extends MultiMeshInstance3D

## Beer in the air: one pool of drops for the whole room, drawn in one go. Each falls, and
## where it lands (the floor, or a top in `tops`) it splashes into a few small ones. A fixed
## pool, swapped in and out: nothing is created as they go, and only live drops are touched.

const COUNT := 800

## Flat tops drops land on besides the floor: [Rect2 (x, z), height].
var tops: Array = []

var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _s := PackedFloat32Array()
var _n := 0
var _xf := Transform3D.IDENTITY


## The one pool of drops of a room (made the first time it is asked for).
static func of(room: Node) -> BeerDrops:
	if room.has_meta("beer_drops"):
		var d = room.get_meta("beer_drops")
		if is_instance_valid(d):
			return d
	var drops := BeerDrops.new()
	room.add_child(drops)
	room.set_meta("beer_drops", drops)
	return drops


func _ready() -> void:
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
	mm.instance_count = COUNT
	mm.visible_instance_count = 0
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_p.resize(COUNT)
	_v.resize(COUNT)
	_s.resize(COUNT)


## One drop at `at`, going at `v` (size 1 a drop, less a splash).
func drop(at: Vector3, v: Vector3, size := 1.0) -> void:
	if _n >= COUNT:
		return
	_p[_n] = at
	_v[_n] = v
	_s[_n] = size
	_n += 1


func clear() -> void:
	_n = 0
	multimesh.visible_instance_count = 0


func _ground(p: Vector3) -> float:
	for t: Array in tops:
		var r: Rect2 = t[0]
		if r.has_point(Vector2(p.x, p.z)):
			return t[1]
	return 0.0


func _physics_process(dt: float) -> void:
	if _n == 0 and multimesh.visible_instance_count == 0:
		return
	var i := _n - 1
	while i >= 0:
		var v := _v[i]
		v.y -= 9.8 * dt
		var p := _p[i] + v * dt
		var s := _s[i]
		var ground := _ground(p)
		var landed := p.y <= ground and _p[i].y > ground - 0.02
		if landed or p.y < -0.5:
			# A big drop splashes into a few small ones; a small one is gone.
			if landed and s > 0.6:
				for k in (3 if v.y < -2.0 else 2):
					var a := randf() * TAU
					var out := randf_range(0.4, 1.1)
					drop(Vector3(p.x, ground + 0.01, p.z), Vector3(cos(a) * out, randf_range(0.6, 1.4), sin(a) * out), randf_range(0.3, 0.5))
			_n -= 1
			_p[i] = _p[_n]
			_v[i] = _v[_n]
			_s[i] = _s[_n]
		else:
			_p[i] = p
			_v[i] = v
		i -= 1
	var mm := multimesh
	for k in _n:
		var s := _s[k]
		var sp := absf(_v[k].y)
		_xf.basis = Basis.from_scale(Vector3(s, s * (1.0 + minf(sp * 0.35, 1.6)), s))
		_xf.origin = _p[k]
		mm.set_instance_transform(k, _xf)
	mm.visible_instance_count = _n
