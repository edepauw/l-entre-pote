class_name Tireuse
extends Node3D

## The beer tower on the zinc (models/bar/tireuse.glb, built by tools/blender/tireuse_rendu.py
## from the modular tower tools/blender/base/tireuse-modulaire.blend): chrome, three spouts
## over the Bar's taps. Its levers are the ones the Bar pulls ("levier0".."levier2").
## Each medallion wears the logo of the keg plugged under its tap, each lever is glazed in
## that beer's colour; no keg, a blank medallion and a black lever.

const CREAM := Color(0.93, 0.89, 0.8)
const SHADER := """
shader_type spatial;
uniform sampler2D logo : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 cream : source_color;
uniform bool has_logo = false;
varying float face_z;
void vertex() {
	face_z = NORMAL.z;
}
void fragment() {
	// Only the front half of the medallion, the one towards the bartender (-z); a copy
	// turned round shows it to the clients.
	if (face_z > 0.05) {
		discard;
	}
	vec4 t = texture(logo, UV);
	bool inside = UV.x >= 0.0 && UV.x <= 1.0 && UV.y >= 0.0 && UV.y <= 1.0;
	float a = (has_logo && inside) ? t.a : 0.0;
	ALBEDO = mix(cream.rgb, t.rgb, a);
	ROUGHNESS = 0.45;
	CLEARCOAT = 0.25;
	CLEARCOAT_ROUGHNESS = 0.3;
}
"""

static var _shader: Shader
static var _faces := {}         # drink id ("" blank) -> medallion material
static var _handles := {}       # drink id ("" none) -> lever material

var tower: Node3D
var _medals: Array = []
var _levers: Array = []
var _shown := ["?", "?", "?"]


## The tower for a counter model: the old column and taps of the counter go, the tower
## comes in their place (its levers named as the old ones, for Bar.setup).
static func fit(counter_model: Node3D) -> Tireuse:
	for n in ["colonne", "traverse"]:
		_drop(counter_model, n)
	for i in 3:
		for n in ["corps_robinet", "nez_robinet", "bec", "levier"]:
			_drop(counter_model, "%s%d" % [n, i])
	var t := Tireuse.new()
	t.name = "Tireuse"
	t.tower = Props.blend("bar/tireuse")
	t.add_child(t.tower)
	t._chrome()
	counter_model.add_child(t)
	for i in 3:
		var m := t.tower.find_child("medaillon%d" % i, true, false) as MeshInstance3D
		if m:
			# The same face for the clients: turned round about the medallion's middle.
			var c := m.mesh.get_aabb().get_center()
			var back := MeshInstance3D.new()
			back.mesh = m.mesh
			var turn := Basis(Vector3.UP, PI)
			back.transform = m.transform * Transform3D(turn, c - turn * c)
			m.get_parent().add_child(back)
			t._medals.append([m, back])
		else:
			t._medals.append([])
		t._levers.append(t.tower.find_child("levier%d" % i, true, false))
	t._apply()
	return t


## Chrome only looks like chrome with something to mirror: indoors, the sky it reflects by
## default is the dark ground under the horizon (the bar came out black). A probe round the
## counter takes a picture of the room for it, once. And a little less polish: a perfect
## mirror on a low-poly tube shows every facet.
func _chrome() -> void:
	var probe := ReflectionProbe.new()
	probe.size = Vector3(7.0, 3.6, 7.0)
	probe.position = Vector3(-0.3, 1.4, 0.0)
	probe.origin_offset = Vector3(0, 0, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 20.0
	add_child(probe)
	for mi: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null or not src.resource_name.begins_with("chrome"):
				continue
			var m := src.duplicate() as BaseMaterial3D
			m.metallic = 1.0
			m.roughness = 0.16 if src.resource_name == "chrome" else 0.3
			m.albedo_color = Color(0.92, 0.92, 0.94)
			mi.set_surface_override_material(i, m)


static func _drop(model: Node3D, n: String) -> void:
	var c := model.find_child(n, true, false)
	if c:
		c.get_parent().remove_child(c)
		c.free()


func _process(_dt: float) -> void:
	# The tower comes with the kegs: none on the zinc while the boss serves cans (no phone
	# to order kegs yet, see Game.phone_unlocked).
	visible = Game.phone_unlocked
	_apply()


func _apply() -> void:
	for i in 3:
		var lever: Node3D = _levers[i]
		if lever:
			# The Bar's little label on the handle: the medallion says it now.
			for c in lever.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh:
					c.visible = false
		var d := Bar.drink_of(i) if Bar.tap_left(i) >= 0.0 else ""
		if not Catalog.DRINKS.has(d):
			d = ""
		if d == _shown[i]:
			continue
		_shown[i] = d
		for m: MeshInstance3D in _medals[i]:
			m.material_override = face(d)
		if lever is MeshInstance3D:
			(lever as MeshInstance3D).material_override = handle(d)


## The medallion's face for drink d (blank cream for "").
static func face(d: String) -> Material:
	if not _faces.has(d):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("cream", CREAM)
		if d != "":
			var tex := load(Catalog.DRINKS[d].logo) as Texture2D
			if tex:
				m.set_shader_parameter("logo", tex)
				m.set_shader_parameter("has_logo", true)
		_faces[d] = m
	return _faces[d]


## The lever's glaze: the beer's colour, the strongest one of its logo (black for "").
static func handle(d: String) -> Material:
	if not _handles.has(d):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.03, 0.03, 0.03) if d == "" else logo_colour(d)
		m.roughness = 0.18
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		_handles[d] = m
	return _handles[d]


## The average of the most saturated third of a logo's pixels.
static func logo_colour(d: String) -> Color:
	var fallback: Color = Catalog.DRINKS[d].color
	var tex := load(Catalog.DRINKS[d].logo) as Texture2D
	if tex == null:
		return fallback
	var img := tex.get_image()
	if img == null:
		return fallback
	if img.is_compressed():
		img.decompress()
	var picks := []
	for y in range(0, img.get_height(), 6):
		for x in range(0, img.get_width(), 6):
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			var sat := (mx - mn) / mx if mx > 0.0 else 0.0
			if sat > 0.35 and mx > 0.15:
				picks.append([sat, c])
	if picks.is_empty():
		return Color(0.04, 0.04, 0.04)
	picks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var n := maxi(1, picks.size() / 3)
	var sum := Color(0, 0, 0)
	for k in n:
		var c: Color = picks[k][1]
		sum += Color(c.r, c.g, c.b)
	return Color(sum.r / n, sum.g / n, sum.b / n)
