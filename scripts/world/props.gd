class_name Props
extends RefCounted

## Builds the visual model of an item, centered on its footprint, sitting on y = 0.
## Front of every model faces +Z: clients stand on that side.

static var _scenes := {}


static func kenney(path: String, scale: float) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load("res://models/%s.glb" % path)
	var inst: Node3D = (_scenes[path] as PackedScene).instantiate()
	return _wrap(inst, scale)


static func _wrap(inst: Node3D, scale: float) -> Node3D:
	inst.scale = Vector3.ONE * scale
	var holder := Node3D.new()
	holder.add_child(inst)
	var bb := bounds(holder)
	inst.position = Vector3(-(bb.position.x + bb.size.x * 0.5), -bb.position.y, -(bb.position.z + bb.size.z * 0.5))
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return holder


## A model made in Blender (tools/blender), kept at its authored origin. Glass and glowing
## materials get their game-side settings.
static func blend(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load("res://models/%s.glb" % path)
	var inst: Node3D = (_scenes[path] as PackedScene).instantiate()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			match src.resource_name:
				"vitre":
					var g := StandardMaterial3D.new()
					g.albedo_color = Color(0.85, 0.92, 1.0, 0.08)
					g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					g.roughness = 0.02
					g.metallic_specular = 1.0
					mi.set_surface_override_material(i, g)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				"plexi":
					var g := StandardMaterial3D.new()
					g.albedo_color = Color(0.9, 0.95, 1.0, 0.12)
					g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					g.roughness = 0.03
					mi.set_surface_override_material(i, g)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				"led", "neon_rose", "neon_juke", "neon_cote":
					var e := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
					e.emission_energy_multiplier = 2.5
					mi.set_surface_override_material(i, e)
	return inst


static func bounds(root: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var p: Node = mi
		while p != root and p != null:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var a: AABB = t * mi.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	return bb


static func build(id: String) -> Node3D:
	var it: Dictionary = Catalog.item(id)
	var model: String = it.get("model", "")
	if model.begins_with("proc:"):
		var n := Node3D.new()
		match model.substr(5):
			"comptoir": _comptoir(n)
			"table_camping": _table_camping(n)
			"etagere": _etagere(n)
			"jukebox": _jukebox(n)
			"poing": _poing(n)
			"billard": _billard(n)
			"babyfoot": _babyfoot(n)
			"flechettes": _flechettes(n)
			"canap": _canap(n)
			"bowling": _bowling(n)
			"neon": _neon(n, it.get("light", Color.WHITE))
			"palmier": _palmier(n)
			"disco": _disco(n)
			"frigo": Frigo.make(n, "petit")
			"grand_frigo": Frigo.make(n, "grand")
		return n
	var m := kenney(model, it.get("scale", 2.4))
	if it.has("label"):
		# Same cabinet as another machine: a lit sign on top tells them apart.
		var bb := bounds(m)
		var sign := Label3D.new()
		sign.text = it.label
		sign.font_size = 96
		sign.outline_size = 18
		sign.pixel_size = 0.0016
		sign.modulate = Color(1.0, 0.85, 0.3)
		sign.outline_modulate = Color(0.45, 0.15, 0.05)
		# Mounted on a lit box on top of the cabinet, never floating in the air.
		var box_mat := Geo.std(Color(0.12, 0.08, 0.06), 0.5, 0.0, Color(0.25, 0.12, 0.04), 0.6)
		var plate := Geo.box(m, Vector3(maxf(0.5, it.label.length() * 0.11), 0.2, 0.08), Vector3.ZERO, box_mat)
		plate.scale = Vector3.ONE / m.scale
		plate.position = Vector3(0, bb.end.y + 0.1 / m.scale.y, bb.end.z * 0.5 - 0.05 / m.scale.z)
		sign.position = Vector3(0, bb.end.y + 0.1 / m.scale.y, bb.end.z * 0.5 - 0.005 / m.scale.z)
		sign.scale = Vector3.ONE / m.scale
		m.add_child(sign)
	if id == "pince":
		m.rotation.y = PI
		var w := Node3D.new()
		w.add_child(m)
		_pince(w, m)
		return w
	return m


## Where clients stand to use an attraction (local position, local look target).
static func slots(id: String) -> Array:
	var it: Dictionary = Catalog.item(id)
	var sz: Vector2 = it.get("size", Vector2(1, 1))
	var front := sz.y * 0.5 + 0.55
	match id:
		"comptoir":
			return [[Vector3(-1.1, 0, front), Vector3(-1.1, 1, 0)], [Vector3(0, 0, front), Vector3(0, 1, 0)], [Vector3(1.1, 0, front), Vector3(1.1, 1, 0)]]
		"billard":
			return [[Vector3(-0.6, 0, front), Vector3(0, 0.8, 0)], [Vector3(0.6, 0, -front), Vector3(0, 0.8, 0)]]
		"babyfoot":
			return [[Vector3(-sz.x * 0.5 - 0.45, 0, 0), Vector3(0, 0.9, 0)], [Vector3(sz.x * 0.5 + 0.45, 0, 0), Vector3(0, 0.9, 0)]]
		"airhockey":
			return [[Vector3(-sz.x * 0.5 - 0.45, 0, 0), Vector3(0, 0.9, 0)], [Vector3(sz.x * 0.5 + 0.45, 0, 0), Vector3(0, 0.9, 0)]]
		"flechettes":
			return [[Vector3(-0.4, 0, 2.6), Vector3(0, 1.5, 0)], [Vector3(0.4, 0, 2.6), Vector3(0, 1.5, 0)]]
		"canap":
			return [[Vector3(-0.75, 0, 0.55), Vector3(-0.75, 0.8, -1.5)], [Vector3(0, 0, 0.55), Vector3(0, 0.8, -1.5)], [Vector3(0.75, 0, 0.55), Vector3(0.75, 0.8, -1.5)]]
		"bowling":
			return [[Vector3(-0.6, 0, sz.y * 0.5 + 0.6), Vector3(0, 0.5, -6)], [Vector3(0.1, 0, sz.y * 0.5 + 1.0), Vector3(0, 0.5, -6)], [Vector3(0.7, 0, sz.y * 0.5 + 0.6), Vector3(0, 0.5, -6)]]
	var out := []
	var n: int = it.get("slots", 1)
	for i in n:
		var x := (i - (n - 1) * 0.5) * 0.9
		out.append([Vector3(x, 0, front), Vector3(x, 1.0, 0)])
	return out


# ---------------------------------------------------------------- procedural models

static func _m(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	return Geo.std(c, rough, metal)


static func _glow(c: Color, energy := 3.0) -> StandardMaterial3D:
	return Geo.std(c, 0.4, 0.0, c, energy)


static func _shadowed(n: Node3D) -> void:
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _comptoir(n: Node3D) -> void:
	var model := blend("bar/comptoir")
	n.add_child(model)
	# The chrome beer tower in place of the counter's own column and taps.
	Tireuse.fit(model)
	var reg := kenney("deco/caisse", 1.0)
	reg.position = Vector3(1.15, 1.05, -0.1)
	reg.rotation.y = PI
	n.add_child(reg)
	# Taps, kegs, glasses and sink (see Bar). Build-mode ghosts get no Bar logic.
	var bar := Bar.new()
	bar.name = "Bar"
	n.add_child(bar)
	bar.setup(model)
	# Three warm pendant lamps over the zinc.
	var cord := _m(Color(0.05, 0.05, 0.05))
	var shade := _m(Color(0.75, 0.55, 0.2), 0.3, 0.9)
	for x in [-1.2, 0.0, 1.2]:
		Geo.cyl(n, 0.006, 1.0, Vector3(x, 2.85, 0), cord)
		var s := Geo.cyl(n, 0.2, 0.22, Vector3(x, 2.25, 0), shade, Vector3.ZERO, 0.05)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Geo.sphere(n, 0.06, Vector3(x, 2.13, 0), _glow(Color(1, 0.8, 0.55), 6.0))
		var sp := SpotLight3D.new()
		sp.position = Vector3(x, 2.1, 0)
		sp.rotation.x = -PI / 2
		sp.light_color = Color(1, 0.78, 0.5)
		sp.light_energy = 2.5
		sp.spot_range = 3.5
		sp.spot_angle = 50.0
		sp.shadow_enabled = x == 0.0
		n.add_child(sp)


## The boss's first bar: the camping table (tools/blender/table_canette.py), the till on it at
## his side (-z). Clients stand at the front (+z). The fridges come apart (Frigo).
static func _table_camping(n: Node3D) -> void:
	n.add_child(blend("bar/table_camping"))
	var reg := kenney("deco/caisse", 0.8)
	reg.position = Vector3(0.45, 0.9, -0.22)
	reg.rotation.y = PI
	n.add_child(reg)
	var bar := Bar.new()
	bar.name = "Bar"
	n.add_child(bar)
	bar.setup_table()


static func _etagere(n: Node3D) -> void:
	n.add_child(blend("bar/etagere_bar"))
	# Neon "BAR" sign on top: the board is 1.3 x 0.5 m, the letters stay inside the tubes.
	var sign := blend("bar/enseigne_bar")
	sign.position = Vector3(0, 2.72, 0)
	n.add_child(sign)
	for side in [1.0, -1.0]:
		var l := Geo.label(n, "BAR", Vector3(0, 2.72, side * 0.05), 64, Color(1, 0.55, 0.85), 0.0 if side > 0 else PI, 0)
		l.pixel_size = 0.0055
		l.shaded = false
		l.outline_size = 0
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.6, 0.6)
	glow.light_color = Color(1, 0.85, 0.65)
	glow.light_energy = 0.9
	glow.omni_range = 2.6
	n.add_child(glow)


static func _jukebox(n: Node3D) -> void:
	n.add_child(blend("bar/jukebox"))
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.1, 0.5)
	glow.light_color = Color(1, 0.7, 0.4)
	glow.light_energy = 0.6
	glow.omni_range = 2.0
	n.add_child(glow)


## Boxing machine, arcade style: dark plinth, red cabinet with a rounded marquee ringed
## with bulbs, the score display, two light columns (lit by the game) and the leather
## punching ball hanging on a hinged arm that swings back when hit.
static func _poing(n: Node3D) -> void:
	var red := _m(Color(0.82, 0.13, 0.1), 0.45)
	var dark := _m(Color(0.1, 0.1, 0.14), 0.5)
	var chrome := _m(Color(0.85, 0.85, 0.9), 0.15, 0.9)
	var cream := _m(Color(0.98, 0.9, 0.7), 0.6)
	# Plinth and body.
	Geo.box(n, Vector3(0.96, 0.32, 0.7), Vector3(0, 0.16, -0.1), dark)
	Geo.box(n, Vector3(0.98, 0.03, 0.72), Vector3(0, 0.33, -0.1), chrome)
	Geo.box(n, Vector3(0.86, 1.62, 0.42), Vector3(0, 1.15, -0.2), red)
	for side in [-1.0, 1.0]:
		Geo.box(n, Vector3(0.05, 1.62, 0.46), Vector3(side * 0.45, 1.15, -0.2), dark)
		Geo.cyl(n, 0.018, 0.5, Vector3(side * 0.5, 1.2, 0.05), chrome)
	# Marquee: a rounded cream top with a red star, ringed with bulbs.
	Geo.cyl(n, 0.46, 0.4, Vector3(0, 2.0, -0.2), cream, Vector3(PI / 2, 0, 0))
	Geo.cyl(n, 0.4, 0.42, Vector3(0, 2.0, -0.2), red, Vector3(PI / 2, 0, 0))
	var star := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.36, 0.3, 0.02)
	star.mesh = pm
	star.material_override = _m(Color(1.0, 0.85, 0.2), 0.4)
	star.position = Vector3(0, 2.04, 0.02)
	n.add_child(star)
	var bulb := _glow(Color(1.0, 0.85, 0.5), 2.2)
	for k in 13:
		var a := PI * k / 12.0
		Geo.sphere(n, 0.025, Vector3(cos(a) * 0.43, 2.0 + sin(a) * 0.43, 0.02), bulb)
	# Score display in a chrome bezel.
	Geo.box(n, Vector3(0.6, 0.26, 0.04), Vector3(0, 1.62, 0.02), chrome)
	Geo.box(n, Vector3(0.54, 0.2, 0.04), Vector3(0, 1.62, 0.035), _m(Color(0.03, 0.02, 0.03), 0.2))
	var score := Geo.label(n, "000", Vector3(0, 1.62, 0.06), 90, Color(1, 0.25, 0.15))
	score.name = "Score"
	score.pixel_size = 0.0035
	score.outline_size = 0
	# Two light columns, green at the bottom to red at the top (the game lights them).
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	n.add_child(lamps)
	for i in 12:
		var f := float(i) / 11.0
		var c := Color(0.25, 0.9, 0.35).lerp(Color(1.0, 0.85, 0.15), minf(1.0, f * 1.6)).lerp(Color(1.0, 0.2, 0.15), maxf(0.0, f - 0.65) * 2.8)
		var m := StandardMaterial3D.new()
		m.albedo_color = c * 0.3
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.0
		for side in [-1.0, 1.0]:
			var lb := Geo.box(lamps, Vector3(0.13, 0.05, 0.02), Vector3(side * 0.3, 0.46 + i * 0.075, 0.02), m)
			lb.name = "L%d_%d" % [i, 0 if side < 0 else 1]
	# The arm hinge and the punching ball (Pad = the pivot, swings around X).
	Geo.box(n, Vector3(0.3, 0.12, 0.2), Vector3(0, 1.36, 0.08), dark)
	var pad := Node3D.new()
	pad.name = "Pad"
	pad.position = Vector3(0, 1.36, 0.16)
	n.add_child(pad)
	Geo.cyl(pad, 0.025, 0.42, Vector3(0, -0.12, 0.18), chrome, Vector3(PI / 2 - 0.5, 0, 0))
	var leather := _m(Color(0.6, 0.12, 0.08), 0.35)
	Geo.sphere(pad, 0.15, Vector3(0, -0.24, 0.42), leather, Vector3(1.0, 1.15, 0.85))
	Geo.cyl(pad, 0.03, 0.04, Vector3(0, -0.06, 0.36), dark)
	# Coin slot.
	Geo.box(n, Vector3(0.18, 0.1, 0.02), Vector3(0, 0.72, 0.02), chrome)
	Geo.box(n, Vector3(0.04, 0.06, 0.02), Vector3(0, 0.72, 0.03), dark)
	_shadowed(n)


static func _billard(n: Node3D) -> void:
	var wood := _m(Color(0.35, 0.18, 0.1))
	for x in [-1.05, 1.05]:
		for z in [-0.55, 0.55]:
			Geo.box(n, Vector3(0.18, 0.75, 0.18), Vector3(x, 0.38, z), wood)
	Geo.box(n, Vector3(2.5, 0.18, 1.5), Vector3(0, 0.8, 0), wood)
	Geo.box(n, Vector3(2.25, 0.04, 1.25), Vector3(0, 0.9, 0), _m(Color(0.15, 0.55, 0.25), 0.95))
	for x in [-1.13, 0.0, 1.13]:
		for z in [-0.63, 0.63]:
			Geo.cyl(n, 0.07, 0.03, Vector3(x, 0.91, z), _m(Color(0.02, 0.02, 0.02)))
	var cols := [Color(1, 1, 1), Color(1, 0.85, 0.1), Color(0.1, 0.2, 0.8), Color(0.85, 0.1, 0.1), Color(0.45, 0.1, 0.6), Color(1, 0.5, 0.1), Color(0.1, 0.5, 0.2), Color(0.5, 0.1, 0.1), Color(0.05, 0.05, 0.05)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in cols.size():
		var p := Vector3(-0.6, 0.96, 0) if i == 0 else Vector3(0.35 + (i % 4) * 0.09, 0.96, (i / 4 - 1) * 0.1 + rng.randf_range(-0.03, 0.03))
		var ball := Geo.sphere(n, 0.045, p, _m(cols[i], 0.2))
		ball.name = "Ball%d" % i
	var cue := Geo.cyl(n, 0.015, 1.4, Vector3(-0.2, 0.95, 0.3), _m(Color(0.8, 0.65, 0.4)), Vector3(0, 0, PI / 2 - 0.05))
	cue.name = "Cue"
	var lamp := Geo.box(n, Vector3(1.4, 0.15, 0.4), Vector3(0, 2.6, 0), _m(Color(0.1, 0.35, 0.15)))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Geo.box(n, Vector3(1.3, 0.02, 0.35), Vector3(0, 2.52, 0), _glow(Color(1, 0.95, 0.75), 2.0))
	for x in [-0.6, 0.6]:
		Geo.cyl(n, 0.01, 1.0, Vector3(x, 3.15, 0), _m(Color(0.1, 0.1, 0.1)))
	_shadowed(n)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, 2.45, 0)
	sp.rotation.x = -PI / 2
	sp.light_color = Color(1, 0.93, 0.75)
	sp.light_energy = 2.5
	sp.spot_range = 4.0
	sp.spot_angle = 55.0
	sp.name = "NightLight"
	n.add_child(sp)


static func _babyfoot(n: Node3D) -> void:
	var wood := _m(Color(0.55, 0.38, 0.2))
	for x in [-0.6, 0.6]:
		for z in [-0.35, 0.35]:
			Geo.box(n, Vector3(0.1, 0.7, 0.1), Vector3(x, 0.35, z), wood)
	Geo.box(n, Vector3(1.3, 0.25, 0.8), Vector3(0, 0.82, 0), wood)
	Geo.box(n, Vector3(1.2, 0.02, 0.7), Vector3(0, 0.95, 0), _m(Color(0.2, 0.6, 0.25)))
	var chrome := _m(Color(0.8, 0.8, 0.85), 0.2, 0.9)
	for i in 8:
		var red := i in [0, 1, 3, 5]
		var rod := Node3D.new()
		rod.name = "Rod%d" % i
		rod.position = Vector3(-0.52 + i * 0.15, 1.02, 0)
		n.add_child(rod)
		Geo.cyl(rod, 0.012, 1.3, Vector3.ZERO, chrome, Vector3(PI / 2, 0, 0))
		var col := Color(0.85, 0.15, 0.15) if red else Color(0.15, 0.3, 0.85)
		for k in 3:
			Geo.box(rod, Vector3(0.04, 0.1, 0.05), Vector3(0, -0.04, -0.22 + k * 0.22), _m(col))
			Geo.sphere(rod, 0.022, Vector3(0, 0.02, -0.22 + k * 0.22), _m(Color(0.95, 0.78, 0.6)))
		Geo.cyl(rod, 0.03, 0.1, Vector3(0, 0, 0.7 if red else -0.7), _m(Color(0.1, 0.1, 0.1)), Vector3(PI / 2, 0, 0))
	_shadowed(n)


static func _flechettes(n: Node3D) -> void:
	Geo.box(n, Vector3(1.1, 2.2, 0.12), Vector3(0, 1.1, -0.15), _m(Color(0.12, 0.12, 0.14)))
	var rings := [[0.36, Color(0.1, 0.1, 0.1)], [0.3, Color(0.9, 0.15, 0.15)], [0.22, Color(0.95, 0.9, 0.75)], [0.14, Color(0.15, 0.55, 0.25)], [0.05, Color(0.9, 0.15, 0.15)]]
	for i in rings.size():
		Geo.cyl(n, rings[i][0], 0.03 + i * 0.005, Vector3(0, 1.6, -0.08 + i * 0.004), _m(rings[i][1]), Vector3(PI / 2, 0, 0))
	Geo.box(n, Vector3(0.6, 0.25, 0.04), Vector3(0, 0.95, -0.08), _glow(Color(0.2, 1.0, 0.5), 1.5))
	Geo.box(n, Vector3(1.0, 0.02, 0.06), Vector3(0, 0.01, 2.3), _m(Color(0.9, 0.9, 0.9)))
	_shadowed(n)


static func _canap(n: Node3D) -> void:
	var sofa := kenney("furniture/loungeSofaLong", 2.0)
	sofa.position = Vector3(0, 0, 0.3)
	n.add_child(sofa)
	var tvc := kenney("furniture/cabinetTelevision", 2.2)
	tvc.position = Vector3(0, 0, -1.6)
	n.add_child(tvc)
	var tv := kenney("furniture/televisionModern", 2.2)
	tv.position = Vector3(0, 0.68, -1.6)
	n.add_child(tv)
	var screen := Geo.box(n, Vector3(1.3, 0.7, 0.02), Vector3(0, 1.18, -1.52), _glow(Color(0.35, 0.6, 1.0), 1.2))
	screen.name = "Screen"
	var rug := kenney("furniture/rugRound", 2.0)
	rug.position = Vector3(0, 0.005, -0.6)
	n.add_child(rug)


static func _bowling(n: Node3D) -> void:
	var lane := _m(Color(0.82, 0.62, 0.38), 0.25)
	Geo.box(n, Vector3(1.4, 0.1, 12.4), Vector3(0, 0.05, -0.2), lane)
	for x in [-0.85, 0.85]:
		Geo.box(n, Vector3(0.3, 0.06, 12.4), Vector3(x, 0.03, -0.2), _m(Color(0.25, 0.25, 0.28), 0.4, 0.5))
		Geo.box(n, Vector3(0.1, 0.4, 12.6), Vector3(x * 1.23, 0.2, -0.2), _m(Color(0.12, 0.1, 0.3)))
	for i in 7:
		Geo.box(n, Vector3(0.04, 0.005, 0.25), Vector3(-0.45 + i * 0.15, 0.105, 2.5), _m(Color(0.3, 0.15, 0.1)))
	var white := _m(Color(0.97, 0.97, 0.95), 0.3)
	var rowz := [-5.2, -5.45, -5.7, -5.95]
	var pin_i := 0
	for r in 4:
		for k in r + 1:
			var pin := Node3D.new()
			pin.name = "Pin%d" % pin_i
			pin_i += 1
			pin.position = Vector3((k - r * 0.5) * 0.25, 0.1, rowz[r])
			n.add_child(pin)
			Geo.cyl(pin, 0.055, 0.38, Vector3(0, 0.19, 0), white, Vector3.ZERO, 0.03)
			Geo.cyl(pin, 0.058, 0.03, Vector3(0, 0.28, 0), _m(Color(0.85, 0.1, 0.1)))
	Geo.box(n, Vector3(2.2, 1.0, 0.6), Vector3(0, 1.3, -6.3), _m(Color(0.1, 0.1, 0.15)))
	Geo.box(n, Vector3(2.2, 0.1, 0.4), Vector3(0, 0.82, -6.2), _glow(Color(1, 0.4, 0.8), 2.0))
	Geo.box(n, Vector3(0.5, 0.6, 0.9), Vector3(0.75, 0.3, 5.9), _m(Color(0.2, 0.2, 0.3)))
	for i in 3:
		Geo.sphere(n, 0.11, Vector3(0.65 + i * 0.1, 0.71, 5.6 + i * 0.25), _m([Color(0.1, 0.3, 0.9), Color(0.9, 0.2, 0.3), Color(0.1, 0.1, 0.1)][i], 0.15))
	var scr := Geo.box(n, Vector3(1.2, 0.7, 0.08), Vector3(0, 2.4, 5.0), _glow(Color(0.2, 0.3, 0.9), 1.0))
	scr.name = "Screen"
	Geo.cyl(n, 0.04, 2.1, Vector3(0, 1.05, 5.0), _m(Color(0.2, 0.2, 0.22)))
	var l := Geo.label(n, "BOWLING", Vector3(0, 2.4, 5.05), 46, Color(1, 1, 1))
	l.pixel_size = 0.004
	_shadowed(n)


static func _neon(n: Node3D, col: Color) -> void:
	Geo.cyl(n, 0.04, 1.8, Vector3(0, 0.9, 0), _m(Color(0.15, 0.15, 0.17), 0.4, 0.6))
	Geo.box(n, Vector3(0.5, 0.05, 0.3), Vector3(0, 0.025, 0), _m(Color(0.15, 0.15, 0.17), 0.4, 0.6))
	Geo.box(n, Vector3(1.4, 0.55, 0.05), Vector3(0, 2.0, 0), _m(Color(0.05, 0.05, 0.06)))
	var words := ["BAR", "BIÈRE", "JEUX", "BILLARD"]
	var l := Geo.label(n, words[randi() % words.size()], Vector3(0, 2.0, 0.04), 110, col.lightened(0.3), 0.0, 14)
	l.outline_modulate = col
	l.pixel_size = 0.004
	l.shaded = false
	_shadowed(n)


static func _palmier(n: Node3D) -> void:
	Geo.cyl(n, 0.32, 0.5, Vector3(0, 0.25, 0), _m(Color(0.65, 0.35, 0.22)), Vector3.ZERO, 0.38)
	var trunk := _m(Color(0.5, 0.38, 0.22))
	var top := Vector3.ZERO
	for i in 6:
		top = Vector3(sin(i * 0.5) * 0.08, 0.5 + i * 0.35, 0)
		Geo.cyl(n, 0.1 - i * 0.008, 0.36, top + Vector3(0, 0.18, 0), trunk)
	var leaf := _m(Color(0.2, 0.55, 0.22))
	for i in 7:
		var a := TAU * i / 7.0
		var mi := Geo.box(n, Vector3(0.28, 0.03, 1.3), top + Vector3(sin(a) * 0.55, 0.3, cos(a) * 0.55), leaf)
		mi.rotation = Vector3(0.45, a, 0)
	_shadowed(n)


static func _disco(n: Node3D) -> void:
	var metal := _m(Color(0.15, 0.15, 0.17), 0.4, 0.6)
	Geo.box(n, Vector3(0.6, 0.06, 0.6), Vector3(0, 0.03, 0), metal)
	Geo.cyl(n, 0.035, 2.8, Vector3(0, 1.4, 0), metal)
	var ball := Geo.sphere(n, 0.32, Vector3(0, 2.6, 0.35), Geo.std(Color(0.85, 0.85, 0.9), 0.15, 0.5, Color(0.7, 0.7, 0.8), 0.8))
	ball.name = "Ball"
	Geo.box(n, Vector3(0.04, 0.04, 0.4), Vector3(0, 2.85, 0.18), metal)
	_shadowed(n)


## The claw machine: the model's own claw is cut out (shader) and replaced by one that
## moves, plus plushies in the pit.
static func _pince(n: Node3D, model: Node3D) -> void:
	var cut := Geo.shader("res://shaders/cutout.gdshader")
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.name != "claw-machine":
			continue
		for si in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if base == null:
				continue
			var sm := ShaderMaterial.new()
			sm.shader = cut
			sm.set_shader_parameter("tex", base.albedo_texture)
			sm.set_shader_parameter("tint", base.albedo_color)
			sm.set_shader_parameter("cut_min", Vector3(-0.118, 0.325, -0.118))
			sm.set_shader_parameter("cut_max", Vector3(0.118, 0.555, 0.118))
			mi.set_surface_override_material(si, sm)
	var metal := _m(Color(0.82, 0.84, 0.9), 0.25, 0.85)
	var claw := Node3D.new()
	claw.name = "Claw"
	claw.position = Vector3(0, 1.43, 0)
	n.add_child(claw)
	Geo.box(claw, Vector3(0.12, 0.04, 0.12), Vector3.ZERO, _m(Color(0.3, 0.3, 0.34), 0.4, 0.6))
	var rod := Node3D.new()
	rod.name = "Rod"
	rod.scale = Vector3(1, 0.09, 1)
	rod.position.y = -0.045
	claw.add_child(rod)
	Geo.cyl(rod, 0.01, 1.0, Vector3.ZERO, metal)
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = -0.09
	claw.add_child(head)
	Geo.cyl(head, 0.055, 0.07, Vector3(0, -0.035, 0), metal, Vector3.ZERO, 0.03)
	Geo.sphere(head, 0.03, Vector3(0, -0.075, 0), _m(Color(1.0, 0.45, 0.3), 0.4))
	for i in 3:
		var arm := Node3D.new()
		arm.rotation.y = TAU * i / 3.0
		head.add_child(arm)
		var pr := Node3D.new()
		pr.name = "Prong%d" % i
		pr.position = Vector3(0, -0.06, 0.045)
		pr.rotation.x = 0.55
		arm.add_child(pr)
		Geo.box(pr, Vector3(0.025, 0.12, 0.018), Vector3(0, -0.06, 0), metal)
		var tip := Geo.box(pr, Vector3(0.025, 0.05, 0.018), Vector3(0, -0.13, -0.018), metal)
		tip.rotation.x = 0.7
	# The chute to the prize door (on the model's door side, -X here).
	var glass := Geo.std(Color(0.7, 0.85, 1.0, 0.35), 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chute := Geo.box(n, Vector3(0.22, 0.24, 0.24), Vector3(-0.36, 0.78, 0.0), glass)
	chute.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var placed: Array[Vector2] = []
	var cols := [Color(1.0, 0.55, 0.7), Color(0.55, 0.8, 1.0), Color(1.0, 0.85, 0.35), Color(0.6, 0.95, 0.55), Color(0.85, 0.6, 1.0), Color(1.0, 0.6, 0.35)]
	var count := 0
	for _try in 300:
		if count >= 9:
			break
		var p := Vector2(rng.randf_range(-0.18, 0.42), rng.randf_range(-0.42, 0.42))
		var ok := true
		for q in placed:
			if q.distance_to(p) < 0.17:
				ok = false
		if not ok:
			continue
		placed.append(p)
		var plush := Node3D.new()
		plush.name = "Prize%d" % count
		plush.position = Vector3(p.x, 0.65, p.y)
		plush.rotation.y = rng.randf() * TAU
		n.add_child(plush)
		var c: Color = cols[count % cols.size()]
		var fur := _m(c, 0.95)
		Geo.sphere(plush, 0.075, Vector3(0, 0.07, 0), fur, Vector3(1, 0.9, 1))
		Geo.sphere(plush, 0.058, Vector3(0, 0.17, 0.0), fur)
		for sx in [-1.0, 1.0]:
			Geo.sphere(plush, 0.022, Vector3(sx * 0.04, 0.22, 0), fur)
			Geo.sphere(plush, 0.008, Vector3(sx * 0.02, 0.18, 0.052), _m(Color(0.05, 0.05, 0.05)))
		Geo.sphere(plush, 0.022, Vector3(0, 0.155, 0.05), _m(c.lightened(0.5), 0.9))
		count += 1
