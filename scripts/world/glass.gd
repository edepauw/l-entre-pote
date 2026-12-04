class_name Glass
extends Node3D

## A beer glass with its drink: the one the boss holds in view (overlay, with the white
## fill line) or the one a client carries around. Origin at the bottom of the glass.

const H := 0.17
const R_TOP := 0.048
const R_BOT := 0.036

var fill := 0.0
var drink := ""
var _liquid: MeshInstance3D
var _foam: MeshInstance3D
var _liq_mat: StandardMaterial3D
var _foam_mat: StandardMaterial3D
var _stream: MeshInstance3D
var _body_mat: StandardMaterial3D
var _logo: Node3D
var _overlay := false

static var _strips := {}        # "r/size" -> ArrayMesh
static var _overlay_logos := {}  # drink id -> material drawn over everything (the boss's hand)


## The beer's label on a glass: a strip curved round it at radius r, `size` high, its middle
## at height y, on the front and the back. Returns the holder (hide it to hide the label).
static func logo_strip(parent: Node3D, r: float, y: float, size: float, d: String, overlay := false) -> Node3D:
	var key := "%.4f/%.4f" % [r, size]
	if not _strips.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var arc := size / r              # the strip as wide (along the glass) as it is high
		var n := 12
		for k in n:
			var a0 := -arc * 0.5 + arc * k / n
			var a1 := -arc * 0.5 + arc * (k + 1) / n
			var p00 := Vector3(sin(a0) * r, size * 0.5, cos(a0) * r)
			var p10 := Vector3(sin(a1) * r, size * 0.5, cos(a1) * r)
			var p01 := Vector3(sin(a0) * r, -size * 0.5, cos(a0) * r)
			var p11 := Vector3(sin(a1) * r, -size * 0.5, cos(a1) * r)
			var u0 := float(k) / n
			var u1 := float(k + 1) / n
			for v in [[p00, u0, 0.0], [p10, u1, 0.0], [p11, u1, 1.0], [p00, u0, 0.0], [p11, u1, 1.0], [p01, u0, 1.0]]:
				var pos: Vector3 = v[0]
				st.set_normal(Vector3(pos.x, 0.0, pos.z).normalized())
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(pos)
		_strips[key] = st.commit()
	var holder := Node3D.new()
	holder.position.y = y
	var mat: Material = Bar.logo_material(d)
	if overlay:
		if not _overlay_logos.has(d):
			var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.no_depth_test = true
			m.render_priority = 6
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_overlay_logos[d] = m
		mat = _overlay_logos[d]
	for side in [0.0, PI]:
		var mi := MeshInstance3D.new()
		mi.mesh = _strips[key]
		mi.material_override = mat
		mi.rotation.y = side
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	parent.add_child(holder)
	return holder


static func make(overlay: bool, line := false) -> Glass:
	var g := Glass.new()
	g._overlay = overlay
	g._build(overlay, line)
	return g


func _mat(c: Color, overlay: bool, prio: int, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.2
	if c.a < 1.0 or overlay:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if overlay:
		m.no_depth_test = true
		m.render_priority = prio
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _cyl(r_top: float, r_bot: float, h: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 20
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build(overlay: bool, with_line := false) -> void:
	# Held in view (overlay), the drink keeps its true colour whatever shadow falls on it.
	_liq_mat = _mat(Color(1, 0.8, 0.2, 0.95), overlay, 1, overlay)
	_liquid = _cyl(R_TOP * 0.94, R_BOT * 0.92, 1.0, _liq_mat)
	_foam_mat = _mat(Color(1, 0.98, 0.92, 0.97), overlay, 2, overlay)
	_foam = _cyl(R_TOP * 0.95, R_TOP * 0.93, 0.022, _foam_mat)
	var glass_mat := _mat(Color(0.82, 0.92, 1.0, 0.38), overlay, 3)
	_body_mat = glass_mat
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic_specular = 1.0
	var body := _cyl(R_TOP, R_BOT, H, glass_mat)
	body.position.y = H * 0.5
	var base := _cyl(R_BOT, R_BOT, 0.012, _mat(Color(0.85, 0.93, 1.0, 0.5), overlay, 3))
	base.position.y = 0.006
	var rim := _cyl(R_TOP + 0.003, R_TOP + 0.003, 0.008, _mat(Color(1, 1, 1, 0.95), overlay, 4))
	rim.position.y = H
	if overlay or with_line:
		# The white line you aim for: a thin ring painted on the glass.
		var r := lerpf(R_BOT, R_TOP, Catalog.LINE) + 0.002
		var line := _cyl(r, r, 0.005, _mat(Color(1, 1, 1, 1), overlay, 5, true))
		line.position.y = H * Catalog.LINE
	if overlay:
		_stream = _cyl(0.008, 0.008, 0.6, _liq_mat)
		_stream.position.y = H + 0.3
		_stream.visible = false
	set_fill(0.0)


func set_drink(id: String) -> void:
	if id != drink and _logo:
		_logo.queue_free()
		_logo = null
	drink = id
	if id == "":
		return
	# The beer's label comes with the beer (a clean glass has none).
	if _logo == null and Catalog.DRINKS.has(id):
		_logo = logo_strip(self, lerpf(R_BOT, R_TOP, 0.55) + 0.0015, H * 0.55, H * 0.42, id, _overlay)
	var d: Dictionary = Catalog.DRINKS[id]
	var c: Color = d.color
	_liq_mat.albedo_color = Color(c.r, c.g, c.b, 0.6 if not d.foam else 0.95)
	_foam_mat.albedo_color = Color(1, 0.98, 0.92, 0.97) if d.foam else Color(1, 1, 1, 0.5)


func set_fill(f: float) -> void:
	fill = clampf(f, 0.0, 1.0)
	var h := maxf(fill * H, 0.001)
	_liquid.visible = fill > 0.005
	_liquid.scale.y = h
	_liquid.position.y = h * 0.5 + 0.004
	_foam.visible = fill > 0.05
	_foam.position.y = h + 0.004


func pouring(on: bool) -> void:
	if _stream:
		_stream.visible = on


## Empty glass with foam traces left on the sides: clearly a dirty one.
func set_dirty() -> void:
	# A drop of beer at the bottom and a cloudy glass: no rings around it, which read
	# as several glasses stacked.
	set_fill(0.08)
	_foam.visible = false
	_body_mat.albedo_color = Color(0.93, 0.9, 0.8, 0.5)
