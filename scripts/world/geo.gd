class_name Geo
extends RefCounted

const LAYER_WORLD := 1
const LAYER_INTERACT := 2

static var _noise: NoiseTexture2D
static var _shaders := {}
static var _mat_cache := {}


static func noise() -> NoiseTexture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = fn
	return _noise


static func shader(path: String) -> Shader:
	if not _shaders.has(path):
		_shaders[path] = load(path)
	return _shaders[path]


static func std(c: Color, rough := 0.8, metal := 0.0, emit := Color(0, 0, 0), emit_energy := 1.0) -> StandardMaterial3D:
	var key := "m%s_%f_%f_%s_%f" % [c.to_html(), rough, metal, emit.to_html(), emit_energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit != Color(0, 0, 0):
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_energy
	_mat_cache[key] = m
	return m


## Stylized surfaces (shaders/surface.gdshader): flat colours, clean patterns, soft bevels.
## pattern: 0 flat, 1 bricks, 2 checker tiles, 3 planks, 4 corrugated, 5 slabs.
const SURF := {
	"hangar": {"pattern": 8, "a": Color(0.6, 0.61, 0.63), "b": Color(0.52, 0.52, 0.5), "j": Color(0.42, 0.4, 0.36), "rough": 0.8},
	"beton": {"pattern": 5, "a": Color(0.74, 0.75, 0.78), "b": Color(0.7, 0.71, 0.74), "j": Color(0.6, 0.61, 0.64), "cell": Vector2(1.0, 1.0), "joint": 0.008, "vary": 0.02, "rough": 0.35},
	"brique": {"pattern": 1, "a": Color(0.8, 0.4, 0.29), "b": Color(0.72, 0.34, 0.25), "j": Color(0.93, 0.86, 0.76), "cell": Vector2(0.5, 0.2), "joint": 0.016, "vary": 0.05, "rough": 0.9},
	"tole": {"pattern": 4, "a": Color(0.42, 0.62, 0.62), "cell": Vector2(0.3, 0.3), "rough": 0.5, "metal": 0.2},
	"toit": {"pattern": 4, "a": Color(0.35, 0.45, 0.5), "cell": Vector2(0.4, 0.4), "rough": 0.55, "metal": 0.2},
	"carrelage": {"pattern": 2, "a": Color(0.96, 0.92, 0.83), "b": Color(0.8, 0.27, 0.27), "j": Color(0.85, 0.8, 0.72), "cell": Vector2(0.5, 0.5), "joint": 0.008, "vary": 0.03, "rough": 0.35},
	"parquet": {"pattern": 3, "a": Color(0.78, 0.52, 0.3), "b": Color(0.7, 0.45, 0.26), "j": Color(0.45, 0.28, 0.16), "cell": Vector2(1.2, 0.2), "joint": 0.006, "vary": 0.05, "rough": 0.5},
	"platre": {"pattern": 0, "a": Color(0.95, 0.93, 0.88), "rough": 0.9},
	"bois": {"pattern": 3, "a": Color(0.6, 0.38, 0.22), "b": Color(0.55, 0.34, 0.2), "j": Color(0.36, 0.22, 0.13), "cell": Vector2(1.0, 0.18), "joint": 0.006, "vary": 0.05, "rough": 0.55},
	"asphalte": {"pattern": 0, "a": Color(0.27, 0.29, 0.34), "rough": 0.9, "ao": 0.0},
	"trottoir": {"pattern": 5, "a": Color(0.78, 0.77, 0.74), "b": Color(0.74, 0.73, 0.7), "j": Color(0.6, 0.59, 0.57), "cell": Vector2(0.6, 0.6), "joint": 0.012, "vary": 0.03, "rough": 0.85, "ao": 0.0},
	"rideau": {"pattern": 4, "a": Color(0.6, 0.64, 0.68), "cell": Vector2(0.12, 0.12), "rough": 0.5, "metal": 0.3},
}


static func surf(kind: String, tint := Color(1, 1, 1), _tile := -1.0) -> ShaderMaterial:
	return surf_from("s%s_%s" % [kind, tint.to_html()], SURF[kind], tint)


## A surface material from a pattern description (SURF entry, wallpaper, floor).
static func surf_from(key: String, d: Dictionary, tint := Color(1, 1, 1)) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = shader("res://shaders/surface.gdshader")
	m.set_shader_parameter("pattern", d.pattern)
	for k in ["a", "b", "j"]:
		var c: Color = d.get(k, d.a) * tint
		m.set_shader_parameter("col_" + k, Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("cell", d.get("cell", Vector2.ONE))
	m.set_shader_parameter("joint", d.get("joint", 0.01))
	m.set_shader_parameter("vary", d.get("vary", 0.0))
	m.set_shader_parameter("rough", d.get("rough", 0.8))
	m.set_shader_parameter("metal", d.get("metal", 0.0))
	m.set_shader_parameter("base_ao", d.get("ao", 0.12))
	_mat_cache[key] = m
	return m


static func segments(w: float, h: float, holes: Array) -> Array:
	var hs := holes.duplicate()
	hs.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	var segs := []
	var cur := 0.0
	for hole: Rect2 in hs:
		if hole.size.x <= 0.0:
			continue
		if hole.position.x > cur + 0.001:
			segs.append(Rect2(cur, 0.0, hole.position.x - cur, h))
		if hole.position.y > 0.001:
			segs.append(Rect2(hole.position.x, 0.0, hole.size.x, hole.position.y))
		if hole.end.y < h - 0.001:
			segs.append(Rect2(hole.position.x, hole.end.y, hole.size.x, h - hole.end.y))
		cur = hole.end.x
	if cur < w - 0.001:
		segs.append(Rect2(cur, 0.0, w - cur, h))
	return segs


static func face_mesh(origin: Vector3, u: Vector3, n: Vector3, w: float, h: float, segs: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for s: Rect2 in segs:
		var p := [
			origin + u * s.position.x + up * s.position.y,
			origin + u * s.position.x + up * s.end.y,
			origin + u * s.end.x + up * s.end.y,
			origin + u * s.end.x + up * s.position.y,
		]
		var t := [
			Vector2(s.position.x / w, s.position.y / h),
			Vector2(s.position.x / w, s.end.y / h),
			Vector2(s.end.x / w, s.end.y / h),
			Vector2(s.end.x / w, s.position.y / h),
		]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(t[k])
			st.add_vertex(p[k])
	return st.commit()


static func add_face(parent: Node3D, origin: Vector3, u: Vector3, n: Vector3, w: float, h: float, holes: Array, mat: Material, collide := true, thickness := 0.12, meta := {}) -> MeshInstance3D:
	var segs := segments(w, h, holes)
	var mi := MeshInstance3D.new()
	mi.mesh = face_mesh(origin, u, n, w, h, segs)
	mi.material_override = mat
	parent.add_child(mi)
	if collide:
		var basis := Basis(u, Vector3.UP, n)
		for s: Rect2 in segs:
			var body := StaticBody3D.new()
			body.collision_layer = LAYER_WORLD
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(s.size.x, s.size.y, thickness)
			cs.shape = shape
			body.add_child(cs)
			var center := origin + u * (s.position.x + s.size.x * 0.5) + Vector3.UP * (s.position.y + s.size.y * 0.5) - n * thickness * 0.5
			body.transform = Transform3D(basis, center)
			for k in meta:
				body.set_meta(k, meta[k])
			parent.add_child(body)
	return mi


static func hquad(parent: Node3D, x0: float, x1: float, z0: float, z1: float, y: float, mat: Material, facing_up := true, collide := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := Vector3.UP if facing_up else Vector3.DOWN
	var p := [Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1)]
	var t := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
	var order := [0, 1, 2, 0, 2, 3] if facing_up else [0, 2, 1, 0, 3, 2]
	for k in order:
		st.set_normal(n)
		st.set_uv(t[k])
		st.add_vertex(p[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = LAYER_WORLD
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(x1 - x0, 0.2, z1 - z0)
		cs.shape = shape
		body.add_child(cs)
		body.position = Vector3((x0 + x1) * 0.5, y - 0.1 if facing_up else y + 0.1, (z0 + z1) * 0.5)
		parent.add_child(body)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide := false, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = LAYER_WORLD
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, top_radius := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi


static func label(parent: Node3D, text: String, pos: Vector3, size := 48, col := Color(1, 1, 1), rot_y := 0.0, outline := 8) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.position = pos
	l.rotation.y = rot_y
	l.double_sided = false
	parent.add_child(l)
	return l


static func omni(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	parent.add_child(l)
	return l


static func collider(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body
