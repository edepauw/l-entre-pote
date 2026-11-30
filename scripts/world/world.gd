class_name World
extends Node3D

## The hangar, the street outside, time of day, crowds and everything placed by the player.

signal night_over(report: Dictionary)

const HALF_X := 18.0
const HALF_Z := 12.0
const ROOF_Y := 10.0
const DOOR_X := -6.5
const DOOR_W := 3.6

static var daylight := 1.0

var hud: Hud
var player: Player
var structure: Structure
var builder: BuildMode
var nav: NavigationRegion3D
var placed_root: Node3D
var mess_root: Node3D
var npc_root: Node3D
var parcel_root: Node3D
var sign_node: Node3D
var sun: DirectionalLight3D
var env: Environment
var view_level := 0
var opened_today := false
var _lamps: Array[Light3D] = []
var _lamp_mats: Array[StandardMaterial3D] = []
var _window_mat: StandardMaterial3D
var _skylight: StandardMaterial3D
var _house_win: StandardMaterial3D
var _bake_pending := false
var _baking := false
var _spawn_t := 3.0
var _ending := false
var _rng := RandomNumberGenerator.new()
var _sign_label: Label3D
var _sign_board: MeshInstance3D
var fast_forward := 1.0


func build_world(load_save: bool) -> void:
	_rng.randomize()
	_environment()
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Geo.LAYER_WORLD
	nm.cell_size = 0.2
	nm.cell_height = 0.1
	nm.agent_radius = 0.4
	nm.agent_height = 1.7
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 46.0
	nm.filter_baking_aabb = AABB(Vector3(-24, -0.5, -13), Vector3(48, 10, 37))
	nav.navigation_mesh = nm
	nav.bake_finished.connect(_on_baked)
	add_child(nav)
	_hangar()
	_street()
	structure = Structure.new()
	nav.add_child(structure)
	placed_root = Node3D.new()
	nav.add_child(placed_root)
	mess_root = Node3D.new()
	add_child(mess_root)
	npc_root = Node3D.new()
	add_child(npc_root)
	parcel_root = Node3D.new()
	add_child(parcel_root)
	for z in Catalog.ZONES:
		if Game.zones_cleared.has(z.id):
			continue
		var cz := ClutterZone.create(z)
		cz.cleared.connect(func(_c: ClutterZone) -> void:
			request_bake()
			Game.toast.emit("Zone déblayée : %s" % z.name, UiTheme.GOOD))
		nav.add_child(cz)
	if load_save and Game.layout.size() > 0:
		_load_layout(Game.layout)
	else:
		_starter_layout()
	player = Player.new()
	player.world = self
	add_child(player)
	player.global_position = Vector3(DOOR_X, 0.1, 9.0)
	builder = BuildMode.new()
	builder.world = self
	add_child(builder)
	_spawn_day_things()
	_update_daylight()
	request_bake()
	await get_tree().process_frame
	await get_tree().process_frame


# ---------------------------------------------------------------- environment

func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.8, 0.75, 0.7)
	sm.ground_horizon_color = Color(0.5, 0.45, 0.4)
	sm.ground_bottom_color = Color(0.2, 0.18, 0.16)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.78, 0.75)
	env.ambient_light_color = Color(0.75, 0.72, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.2
	env.ssao_detail = 0.8
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.2
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.15
	env.sdfgi_energy = 1.5
	env.sdfgi_bounce_feedback = 0.6
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.9, 0.85, 0.8)
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_ambient_inject = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.06
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.light_energy = 1.3
	add_child(sun)


func _hangar() -> void:
	var concrete := Geo.surf("hangar")
	Geo.box(nav, Vector3(HALF_X * 2, 0.4, HALF_Z * 2), Vector3(0, -0.2, 0), concrete, true)
	# Painted lines on the concrete, like an old warehouse.
	var paint := Geo.std(Color(0.85, 0.7, 0.2), 0.8)
	for x in [-12.0, 0.0, 12.0]:
		var l := Geo.box(self, Vector3(0.12, 0.01, HALF_Z * 2 - 1.0), Vector3(x, 0.005, 0), paint)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var metal := Geo.surf("tole")
	var brick := Geo.surf("brique")
	_window_mat = Geo.std(Color(0.7, 0.85, 1.0), 0.2, 0.0, Color(0.7, 0.85, 1.0), 0.6).duplicate()
	var h := ROOF_Y
	var frame := Geo.std(Color(0.15, 0.15, 0.17), 0.5, 0.6)
	# North, east and west walls: brick base, corrugated metal above, a band of high windows.
	for side in [[Vector3(0, 0, -HALF_Z - 0.15), Vector3(HALF_X * 2 + 0.6, 0, 0.3)], [Vector3(-HALF_X - 0.15, 0, 0), Vector3(0.3, 0, HALF_Z * 2)], [Vector3(HALF_X + 0.15, 0, 0), Vector3(0.3, 0, HALF_Z * 2)]]:
		var c: Vector3 = side[0]
		var s: Vector3 = side[1]
		_cut_box(Vector3(maxf(s.x, 0.3), 2.5, maxf(s.z, 0.3)), c + Vector3(0, 1.25, 0), brick)
		_cut_box(Vector3(maxf(s.x, 0.3), 3.0, maxf(s.z, 0.3)), c + Vector3(0, 4.0, 0), metal)
		var win := Geo.box(self, Vector3(maxf(s.x - 2.0, 0.32), 1.6, maxf(s.z - 2.0, 0.32)), c + Vector3(0, 6.3, 0), _window_mat)
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var along := Vector3(1, 0, 0) if s.x > s.z else Vector3(0, 0, 1)
		var span := maxf(s.x, s.z) - 2.0
		var k := -span * 0.5
		while k <= span * 0.5 + 0.01:
			Geo.box(self, Vector3(0.08, 1.6, 0.08) + along.abs() * 0.0 + (Vector3(0, 0, 0.3) if s.x > s.z else Vector3(0.3, 0, 0)), c + along * k + Vector3(0, 6.3, 0), frame)
			k += 1.5
		Geo.box(self, along * span + Vector3(0, 0.07, 0) + (Vector3(0, 0, 0.36) if s.x > s.z else Vector3(0.36, 0, 0)), c + Vector3(0, 6.3, 0), frame)
		_cut_box(Vector3(maxf(s.x, 0.3), 2.5, maxf(s.z, 0.3)), c + Vector3(0, 8.35, 0), metal)
	# South wall with the big door.
	var zf := HALF_Z + 0.15
	var left_w := DOOR_X - DOOR_W * 0.5 + HALF_X
	var right_w := HALF_X - (DOOR_X + DOOR_W * 0.5)
	_cut_box(Vector3(left_w, h, 0.3), Vector3(-HALF_X + left_w * 0.5, h * 0.5, zf), brick)
	_cut_box(Vector3(right_w, h, 0.3), Vector3(HALF_X - right_w * 0.5, h * 0.5, zf), brick)
	_cut_box(Vector3(DOOR_W, h - 3.2, 0.3), Vector3(DOOR_X, 3.2 + (h - 3.2) * 0.5, zf), brick)
	Geo.box(self, Vector3(DOOR_W + 0.3, 0.25, 0.4), Vector3(DOOR_X, 3.25, zf), frame)
	var rail := Geo.box(self, Vector3(DOOR_W, 0.6, 0.12), Vector3(DOOR_X, 3.0, zf + 0.2), Geo.surf("rideau"))
	rail.name = "Rideau"
	# Shop windows on the south wall, glowing at night.
	for x in [-14.0, 1.0, 8.0, 14.0]:
		var w := Geo.box(self, Vector3(3.0, 1.8, 0.34), Vector3(x, 1.8, zf), _window_mat)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.add_to_group("cutwall")
		w.set_meta("full_h", 1.8)
		w.set_meta("base_y", 0.9)
	# Roof with skylight strips letting the sun in.
	var roof := Geo.surf("toit")
	_skylight = StandardMaterial3D.new()
	_skylight.albedo_color = Color(0.8, 0.85, 0.9)
	_skylight.roughness = 0.6
	_skylight.emission_enabled = true
	_skylight.emission = Color(0.85, 0.9, 1.0)
	_skylight.emission_energy_multiplier = 0.6
	_skylight.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 6:
		var x0 := -HALF_X + i * 6.0
		Geo.box(self, Vector3(4.4, 0.2, HALF_Z * 2 + 0.6), Vector3(x0 + 2.2, h + 0.1, 0), roof)
		Geo.box(self, Vector3(1.6, 0.2, HALF_Z * 2 - 4.0), Vector3(x0 + 5.2, h + 0.1, 0), roof)
		for z in [-HALF_Z - 0.3, HALF_Z + 0.3]:
			Geo.box(self, Vector3(1.6, 0.2, 2.0), Vector3(x0 + 5.2, h + 0.1, z - signf(z) * 0.7), roof)
		var sky := Geo.box(self, Vector3(1.5, 0.05, HALF_Z * 2 - 4.0), Vector3(x0 + 5.2, h + 0.25, 0), _skylight)
		sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Steel trusses under the roof.
		var truss := Geo.box(self, Vector3(0.25, 0.5, HALF_Z * 2), Vector3(x0 + 4.4 + 0.1, h - 0.25, 0), frame)
		truss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Industrial pendant lamps.
	for x in [-13.5, -4.5, 4.5, 13.5]:
		for z in [-6.0, 5.0]:
			var lamp := Node3D.new()
			lamp.position = Vector3(x, h - 1.0, z)
			add_child(lamp)
			var model := Props.kenney("deco/suspension", 1.6)
			var mh := Props.bounds(model).size.y
			model.position.y = 1.0 - mh
			lamp.add_child(model)
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sp := SpotLight3D.new()
			sp.position = Vector3(0, 1.0 - mh + 0.05, 0)
			sp.rotation.x = -PI / 2
			sp.light_color = Color(1, 0.86, 0.66)
			sp.spot_range = 14.0
			sp.spot_angle = 58.0
			sp.light_volumetric_fog_energy = 0.6
			sp.spot_attenuation = 0.8
			sp.shadow_enabled = x == -13.5 or x == -4.5
			lamp.add_child(sp)
			_lamps.append(sp)
	# The open/closed sign next to the door.
	sign_node = Node3D.new()
	sign_node.position = Vector3(DOOR_X + DOOR_W * 0.5 + 0.9, 0, HALF_Z - 0.6)
	add_child(sign_node)
	Geo.cyl(sign_node, 0.04, 1.3, Vector3(0, 0.65, 0), frame)
	Geo.box(sign_node, Vector3(0.5, 0.05, 0.5), Vector3(0, 0.025, 0), frame)
	_sign_board = Geo.box(sign_node, Vector3(1.1, 0.5, 0.06), Vector3(0, 1.45, 0), Geo.std(Color(0.8, 0.15, 0.12)))
	_sign_label = Geo.label(sign_node, "FERMÉ", Vector3(0, 1.45, 0.04), 70, Color(1, 1, 1), 0.0, 6)
	_sign_label.pixel_size = 0.004
	var sh := SignHold.new()
	sh.world = self
	sign_node.add_child(sh)
	_dressing()
	# Big neon name above the door, outside.
	var neon := Geo.label(self, "L'ENTRE-POTES", Vector3(DOOR_X, 4.6, HALF_Z + 0.35), 150, Color(1.0, 0.75, 0.9), 0.0, 18)
	neon.outline_modulate = Color(1.0, 0.25, 0.6)
	neon.shaded = false
	neon.pixel_size = 0.006
	var sub := Geo.label(self, "BAR · TABAC · LOISIRS", Vector3(DOOR_X, 3.9, HALF_Z + 0.35), 70, Color(0.8, 0.95, 1.0), 0.0, 10)
	sub.outline_modulate = Color(0.2, 0.6, 1.0)
	sub.pixel_size = 0.005
	sub.shaded = false


## Small things on the walls that make the hangar feel used: lamps, extinguishers,
## electrical box, a clock, the chalkboard menu.
func _dressing() -> void:
	var walls := [
		[Vector3(-HALF_X, 0, 0), PI / 2, Vector3(0, 0, 1)],
		[Vector3(0, 0, -HALF_Z), 0.0, Vector3(1, 0, 0)],
		[Vector3(HALF_X, 0, 0), -PI / 2, Vector3(0, 0, 1)],
	]
	var lit := 0
	for w in walls:
		var base: Vector3 = w[0]
		var along: Vector3 = w[2]
		var span := HALF_Z if along.z > 0 else HALF_X
		var k := -span + 3.0
		while k < span - 1.0:
			var lamp := _wall_thing("furniture/lampWall", base + along * k, w[1], 2.7, 2.4)
			var warm := base.x < 0.0 and k < 8.0
			if warm and lit < 6:
				lit += 1
				var o := OmniLight3D.new()
				o.light_color = Color(1, 0.72, 0.45)
				o.light_energy = 1.4
				o.omni_range = 5.0
				o.position = Vector3(0, 0.1, 0.35)
				lamp.add_child(o)
				_lamps.append(o)
			k += 6.0
	_wall_thing("deco/extincteur", Vector3(-HALF_X, 0, 3.0), PI / 2, 0.8)
	_wall_thing("deco/extincteur", Vector3(HALF_X, 0, -4.0), -PI / 2, 0.8)
	_wall_thing("deco/tableau_elec", Vector3(-15.5, 0, -HALF_Z), 0.0, 1.2)
	_wall_thing("deco/horloge", Vector3(-HALF_X, 0, -1.0), PI / 2, 2.3, 1.4)
	var board := Props.kenney("deco/ardoise", 1.0)
	board.position = Vector3(-5.6, 0, 6.6)
	board.rotation.y = -0.6
	add_child(board)
	var menu := Geo.label(board, "Café ........ 1,50
Demi ........ 3,00
Diabolo ..... 2,50
Grattage ... 2,00", Vector3(0, 0.78, 0.04), 40, Color(0.95, 0.95, 0.9), 0.0, 0)
	menu.pixel_size = 0.0035
	menu.position.z = 0.04
	var sign := Geo.label(board, "Aujourd'hui", Vector3(0, 1.08, 0.04), 48, Color(1, 0.85, 0.5), 0.0, 0)
	sign.pixel_size = 0.0035
	sign.position.z = 0.04


func _wall_thing(id: String, at: Vector3, rot: float, y: float, scale := 1.0) -> Node3D:
	var m := Props.kenney(id, scale)
	add_child(m)
	m.rotation.y = rot
	var bb := Props.bounds(m)
	var depth := bb.size.z
	m.position = at + Vector3(sin(rot), 0, cos(rot)) * (depth * 0.5 + 0.01) + Vector3(0, y, 0)
	return m


func _cut_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := Geo.box(nav, size, pos, mat, false)
	Geo.collider(nav, size, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.add_to_group("cutwall")
	mi.set_meta("full_h", size.y)
	mi.set_meta("base_y", pos.y - size.y * 0.5)


func _street() -> void:
	var walk := Geo.surf("trottoir")
	Geo.box(nav, Vector3(60, 0.3, 5.6), Vector3(0, -0.15, HALF_Z + 2.5), walk, true)
	var road := Geo.box(self, Vector3(60, 0.3, 8.0), Vector3(0, -0.27, HALF_Z + 9.3), Geo.surf("asphalte"))
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Geo.box(self, Vector3(60, 0.25, 0.25), Vector3(0, -0.02, HALF_Z + 5.3), Geo.std(Color(0.7, 0.68, 0.65)))
	for x in range(-26, 27, 4):
		var d := Geo.box(self, Vector3(2.0, 0.02, 0.15), Vector3(x, -0.11, HALF_Z + 9.3), Geo.std(Color(0.95, 0.95, 0.9)))
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Geo.box(nav, Vector3(60, 0.3, 30), Vector3(0, -0.15, -HALF_Z - 15.2), Geo.std(Color(0.35, 0.42, 0.3), 1.0), false)
	for side in [-1.0, 1.0]:
		Geo.box(self, Vector3(14, 0.3, 30), Vector3(side * (HALF_X + 7.2), -0.15, 0), Geo.std(Color(0.35, 0.42, 0.3), 1.0))
	for x in [-20.0, -10.0, 4.0, 16.0]:
		var sl := Props.kenney("deco/reverbere", 1.15)
		sl.position = Vector3(x, 0, HALF_Z + 4.7)
		sl.rotation.y = PI
		add_child(sl)
		var l := Geo.omni(self, Vector3(x, 4.3, HALF_Z + 4.3), Color(1, 0.8, 0.5), 0.0, 10.0)
		_lamps.append(l)
	# Houses across the road, simple and varied.
	_house_win = Geo.std(Color(0.3, 0.35, 0.4), 0.2, 0.0, Color(1.0, 0.75, 0.4), 0.0).duplicate()
	var cols := [Color(0.85, 0.75, 0.6), Color(0.7, 0.55, 0.5), Color(0.8, 0.8, 0.72), Color(0.6, 0.65, 0.7), Color(0.9, 0.85, 0.7)]
	var x := -30.0
	var i := 0
	while x < 30.0:
		var w := _rng.randf_range(5.0, 8.0)
		var hh := _rng.randf_range(6.0, 11.0)
		var house := Geo.box(self, Vector3(w - 0.3, hh, 6), Vector3(x + w * 0.5, hh * 0.5, HALF_Z + 17.5), Geo.std(cols[i % cols.size()], 0.9))
		house.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for fy in range(1, int(hh / 3.0)):
			for fx in int(w / 2.2):
				var win := Geo.box(self, Vector3(0.9, 1.2, 0.1), Vector3(x + 1.2 + fx * 2.2, fy * 3.0, HALF_Z + 14.45), _house_win if (fx + fy + i) % 3 != 0 else _window_mat)
				win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		x += w
		i += 1


# ---------------------------------------------------------------- layout

func _starter_layout() -> void:
	for x in range(-16, -5):
		for z in range(-1, 7):
			structure.floors[Structure.key(0, x, z)] = "sol_carrelage"
	for x in range(-16, -10):
		structure.walls[Structure.wkey(0, x, 7, 0)] = "muret"
	structure.rebuild()
	place_item("vitrine", Vector3(-12.0, 0, -0.75), 0.0, 0)
	place_item("comptoir", Vector3(-12.0, 0, 0.55), 0.0, 0)
	place_item("grattage", Vector3(-7.4, 0, 0.0), 0.0, 0)
	place_item("table", Vector3(-14.0, 0, 4.2), 0.0, 0)
	place_item("table", Vector3(-9.0, 0, 4.4), 0.4, 0)
	for p in [Vector3(-14.9, 0, 4.0), Vector3(-13.1, 0, 4.4), Vector3(-9.9, 0, 4.7), Vector3(-8.1, 0, 4.1)]:
		place_item("tabouret", p, _rng.randf() * TAU, 0)
	place_item("plante", Vector3(-16.4, 0, -0.6), 0.0, 0)
	place_item("poubelle", Vector3(-6.0, 0, 1.6), 0.0, 0)
	place_item("lampe", Vector3(-16.3, 0, 6.2), 0.0, 0)


func _load_layout(d: Dictionary) -> void:
	structure.load_data(d.get("structure", {}))
	for pd in d.get("placed", []):
		var p := place_item(pd.id, Vector3(pd.x, pd.y, pd.z), float(pd.r), int(pd.get("lv", 0)))
		p.load_data(pd)
	for md in d.get("mess", []):
		spawn_mess(md.k, Vector3(md.x, md.y, md.z))


func layout_data() -> Dictionary:
	var placed := []
	for p in placed_root.get_children():
		if p is Placeable and not p.is_queued_for_deletion():
			placed.append(p.save_data())
	var mess := []
	for m in mess_root.get_children():
		if m is Mess and m.is_in_group("mess"):
			mess.append({"k": m.kind, "x": snappedf(m.position.x, 0.01), "y": snappedf(m.position.y, 0.01), "z": snappedf(m.position.z, 0.01)})
	return {"structure": structure.save_data(), "placed": placed, "mess": mess}


func save_game() -> void:
	Game.layout = layout_data()
	Game.save_game()


func place_item(id: String, pos: Vector3, rot: float, lv: int) -> Placeable:
	var p := Placeable.create(id)
	p.position = pos
	p.rotation.y = rot
	p.level = lv
	placed_root.add_child(p)
	request_bake()
	return p


# ---------------------------------------------------------------- daily cycle

func _spawn_day_things() -> void:
	for c in parcel_root.get_children():
		c.queue_free()
	var i := 0
	for id in Game.deliveries:
		var pc := Parcel.create(id)
		pc.position = Vector3(DOOR_X + ((i % 3) - 1) * 1.3, 0, HALF_Z + 1.7 + (i / 3) * 1.5)
		pc.rotation.y = _rng.randf_range(-0.3, 0.3)
		pc.unpacked.connect(_on_unpacked.bind(pc))
		parcel_root.add_child(pc)
		i += 1
	for s in get_tree().get_nodes_in_group("staff"):
		s.queue_free()
	var homes := {"caisse": Vector3(-10, 0, 2.5), "menage": Vector3(-6, 0, 3.5), "maintenance": Vector3(-15, 0, 2.5), "securite": Vector3(-4, 0, 9.5)}
	for sid in Game.staff:
		var st := Staff.new()
		npc_root.add_child(st)
		st.setup_staff(self, sid)
		st.home = homes.get(sid, Vector3(-8, 0, 8))
		st.global_position = st.home + Vector3(0, 0.1, 0)
	opened_today = false
	_ending = false


func _on_unpacked(item_id: String, _at: Vector3, pc: Parcel) -> void:
	Game.deliveries.erase(item_id)
	Game.stock.append(item_id)
	if Game.tutorial_step == 0:
		Game.tutorial_step = 1
	builder.start_place_new(item_id)


func toggle_open() -> void:
	if not Game.is_open and Game.minutes >= Game.LAST_CALL:
		Game.toast.emit("Il est trop tard pour ouvrir !", UiTheme.BAD)
		return
	Game.set_open(not Game.is_open)
	if Game.is_open:
		opened_today = true
		_spawn_t = 1.0
		Sfx.play("door")
		Sfx.arpeggio([0, 4, 7], 0.07)
		if Game.tutorial_step == 2:
			Game.tutorial_step = 3
	else:
		Sfx.play("door", 0.8)
	_refresh_sign()


func _refresh_sign() -> void:
	_sign_label.text = "OUVERT" if Game.is_open else "FERMÉ"
	_sign_board.material_override = Geo.std(Color(0.15, 0.6, 0.25) if Game.is_open else Color(0.8, 0.15, 0.12))
	var r := get_node_or_null("Rideau") as Node3D
	if r:
		create_tween().tween_property(r, "position:y", 3.0 if Game.is_open else 1.6, 0.6)


func _process(delta: float) -> void:
	if Game.paused:
		return
	var dt := delta * fast_forward
	Game.minutes += dt * Game.MINUTES_PER_SECOND
	if Game.is_open and Game.minutes >= Game.LAST_CALL:
		Game.set_open(false)
		_refresh_sign()
		Game.toast.emit("2 h du matin : fermeture obligatoire !", UiTheme.GOLD)
	_update_daylight()
	if Game.is_open:
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_t = _spawn_interval()
			_spawn_client()
	_check_end_of_night()
	if _bake_pending and not _baking:
		_bake_pending = false
		_baking = true
		nav.bake_navigation_mesh(true)
	view_level = player.level() if player else 0


func set_view_level(_lv: int) -> void:
	pass


func _update_daylight() -> void:
	var h := Game.minutes / 60.0
	daylight = clampf(1.0 - (h - 19.0) / 3.0, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(h - 20.0) / 1.6, 0.0, 1.0)
	var sun_h := lerpf(-0.15, 0.9, clampf((22.0 - h) / 6.0, 0.0, 1.0))
	sun.rotation = Vector3(-sun_h, deg_to_rad(-35.0), 0)
	sun.light_energy = 1.4 * daylight
	sun.light_color = Color(1, 0.95, 0.88).lerp(Color(1, 0.55, 0.3), dusk)
	sun.visible = daylight > 0.01
	env.ambient_light_energy = lerpf(0.18, 0.9, daylight)
	env.ambient_light_color = Color(0.55, 0.55, 0.7).lerp(Color(0.85, 0.82, 0.78), daylight)
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	sm.sky_top_color = Color(0.03, 0.04, 0.1).lerp(Color(0.35, 0.55, 0.85), daylight).lerp(Color(0.45, 0.35, 0.6), dusk * 0.5)
	sm.sky_horizon_color = Color(0.08, 0.08, 0.15).lerp(Color(0.8, 0.75, 0.7), daylight).lerp(Color(1.0, 0.55, 0.35), dusk * 0.6)
	var night := 1.0 - daylight
	var on := 0.6 + night * 0.4 if Game.is_open or night > 0.3 else 0.45
	for l in _lamps:
		if l is SpotLight3D:
			l.light_energy = 6.0 * on
		else:
			l.light_energy = 1.6 * night
	for m in _lamp_mats:
		m.emission_energy_multiplier = 0.2 + on * 3.0
	_window_mat.emission = Color(0.7, 0.85, 1.0).lerp(Color(0.12, 0.16, 0.3), night)
	_window_mat.emission_energy_multiplier = lerpf(0.6, 0.35, night)
	_window_mat.albedo_color = Color(0.7, 0.85, 1.0).lerp(Color(0.05, 0.06, 0.1), night)
	_house_win.emission_energy_multiplier = night * 1.6
	_skylight.emission_energy_multiplier = lerpf(0.02, 0.6, daylight)


func _spawn_interval() -> float:
	var h := Game.minutes / 60.0
	var peak := 0.55 + 0.45 * clampf(1.0 - absf(h - 22.5) / 3.5, 0.0, 1.0)
	var base := 11.0 / (1.0 + Game.level * 0.35)
	return base / peak * _rng.randf_range(0.7, 1.3)


func client_count() -> int:
	var n := 0
	for c in npc_root.get_children():
		if c is Npc and c.role == "client" and not c.thrown:
			n += 1
	return n


func _spawn_client() -> void:
	var slots := 0
	for p in attractions():
		slots += p.slot_defs.size()
	if client_count() >= mini(4 + Game.level * 3, int(slots * 1.4) + 2):
		return
	var trouble := false
	var tchance := 0.03 + 0.025 * Game.level + 0.07 * Game.night_progress()
	if Game.day == 1:
		tchance = 0.0 if Game.minutes < 20.5 * 60.0 else 0.12
	if _rng.randf() < tchance and get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n is Npc and n.is_trouble).size() < 1 + Game.level / 3:
		trouble = true
	var n := Npc.new()
	npc_root.add_child(n)
	var nm: String = (Catalog.TROUBLE_NAMES if trouble else Catalog.CLIENT_NAMES)[_rng.randi() % (Catalog.TROUBLE_NAMES if trouble else Catalog.CLIENT_NAMES).size()]
	n.setup(self, ("rnd_t:%d" if trouble else "rnd:%d") % _rng.randi(), nm, trouble)
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	n.global_position = Vector3(DOOR_X + side * _rng.randf_range(10, 16), 0.1, HALF_Z + _rng.randf_range(2.0, 4.0))
	Game.tonight.clients += 1


func _check_end_of_night() -> void:
	if _ending or Game.is_open:
		return
	if not (opened_today or Game.minutes >= Game.LAST_CALL):
		return
	if Game.minutes < Game.DAY_START + 30.0:
		return
	if client_count() > 0 and Game.minutes < Game.LAST_CALL + 30.0:
		return
	_ending = true
	for c in npc_root.get_children():
		if c is Npc and c.role == "client":
			if c.ragdoll:
				c.ragdoll.queue_free()
			c.queue_free()
	night_over.emit(Game.tonight.duplicate())


## Called by the summary screen: books are closed and a new afternoon starts.
func next_day() -> void:
	Game.end_night()
	_spawn_day_things()
	_refresh_sign()
	save_game()


# ---------------------------------------------------------------- queries used by people

func entry_point() -> Vector3:
	return Vector3(DOOR_X + _rng.randf_range(-1.0, 1.0), 0, HALF_Z - 2.0)


func door_point() -> Vector3:
	return Vector3(DOOR_X, 0, HALF_Z + 1.5)


func exit_point() -> Vector3:
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	return Vector3(DOOR_X + side * 14.0, 0, HALF_Z + 3.0)


func wander_point(from: Vector3) -> Vector3:
	var decos := placed_root.get_children().filter(func(p: Node) -> bool: return p is Placeable and p.data.kind == "deco" and p.global_position.distance_to(from) < 12.0)
	var base := from
	if decos.size() > 0 and _rng.randf() < 0.7:
		base = decos[_rng.randi() % decos.size()].global_position
	var p := base + Vector3(_rng.randf_range(-2.5, 2.5), 0, _rng.randf_range(-2.5, 2.5))
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p)


func attractions() -> Array:
	var out := []
	for p in placed_root.get_children():
		if p is Placeable and p.is_attraction() and not p.is_queued_for_deletion() and p.is_in_group("placeable"):
			out.append(p)
	return out


func has_item(id: String) -> bool:
	for p in placed_root.get_children():
		if p is Placeable and p.id == id:
			return true
	return false


## Ambiance around a point: decoration helps, mess, breakdowns and bodies on the floor hurt.
func mood_at(pos: Vector3) -> float:
	var m := 0.0
	for p in placed_root.get_children():
		if not p is Placeable:
			continue
		var d: float = p.global_position.distance_to(pos)
		if p.data.kind == "deco" and d < 6.0:
			m += float(p.data.get("ambiance", 1.0)) * (1.0 - d / 6.0)
		elif p.broken and d < 5.0:
			m -= 1.5
	for ms in mess_root.get_children():
		if ms.is_in_group("mess"):
			var d: float = ms.global_position.distance_to(pos)
			if d < 4.0:
				m -= 1.3 * (1.0 - d / 4.0)
	for n in npc_root.get_children():
		if n is Npc and n.ko and not n.thrown and n.hold_pos().distance_to(pos) < 6.0:
			m -= 2.0
	var cell := Structure.key(0, int(floor(pos.x)), int(floor(pos.z)))
	if structure.floors.has(cell):
		m += 0.6
	return clampf(m, -5.0, 6.0)


func trash_factor(pos: Vector3) -> float:
	for p in placed_root.get_children():
		if p is Placeable and p.data.kind == "trash" and p.global_position.distance_to(pos) < 4.5:
			return 0.35
	return 1.0


func spawn_mess(kind: String, pos: Vector3) -> void:
	if mess_root.get_child_count() > 70:
		return
	var lv := clampi(int(floor((pos.y + 0.8) / Structure.LEVEL_H)), 0, 2)
	var m := Mess.create(kind)
	m.level = lv
	m.position = Vector3(pos.x, lv * Structure.LEVEL_H + 0.01, pos.z)
	mess_root.add_child(m)


func random_client(pos: Vector3, exclude: Node) -> Npc:
	var list := []
	for n in npc_root.get_children():
		if n is Npc and n != exclude and n.role == "client" and not n.is_trouble and not n.ko and n.global_position.distance_to(pos) < 16.0:
			list.append(n)
	if list.is_empty():
		return null
	return list[_rng.randi() % list.size()]


func trouble_started(n: Npc) -> void:
	Game.toast.emit("⚠ %s fout le bazar !" % n.display_name, UiTheme.BAD)
	Sfx.play("deny", 0.7)


func knocked_out(victim: Npc, by: Npc) -> void:
	for n in npc_root.get_children():
		if n is Npc and n != victim and n != by and n.role == "client" and not n.ko and not n.is_trouble:
			var d: float = n.global_position.distance_to(victim.hold_pos())
			if d < 6.0:
				if _rng.randf() < 0.35:
					n.flee()
				elif _rng.randf() < 0.5:
					n._grumble("ko")
	if by and is_instance_valid(by) and by.is_trouble:
		var avenger := random_client(by.global_position, victim)
		if avenger and avenger.global_position.distance_to(by.global_position) < 5.0 and _rng.randf() < 0.35:
			avenger.say("Tu vas voir, toi !", Color(1, 0.8, 0.4), 1.5)
			get_tree().create_timer(1.1).timeout.connect(func() -> void:
				if is_instance_valid(by) and not by.ko and is_instance_valid(avenger) and not avenger.ko:
					avenger.avatar.gesture("attack-melee-left", 0.6)
					avenger._look = by.global_position
					by.knock_out((by.global_position - avenger.global_position).normalized() * 6.0 + Vector3(0, 3, 0), avenger))


func thrown_out(n: Npc) -> void:
	Game.toast.emit("%s a pris la porte. Bon débarras !" % n.display_name, UiTheme.GOOD)


func throw_bottle(from: Npc, victim: Npc) -> void:
	var b := Props.kenney("food/wine-red", 0.5)
	add_child(b)
	var a := from.global_position + Vector3(0, 1.6, 0)
	b.global_position = a
	var dur := 0.75
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(victim):
			return
		var e := victim.hold_pos() + Vector3(0, 1.5, 0)
		var p := a.lerp(e, t) + Vector3(0, sin(t * PI) * 2.2, 0)
		b.global_position = p
		b.rotation = Vector3(t * 14.0, t * 5.0, 0), 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		b.queue_free()
		if is_instance_valid(victim) and not victim.ko:
			var push := (victim.global_position - a)
			push.y = 0.0
			victim.knock_out(push.normalized() * 4.0 + Vector3(0, 2.5, 0), from)
			spawn_mess("bris", victim.global_position)
			Sfx.play_at("splat", victim.global_position, 1.4))


# ---------------------------------------------------------------- navigation

func request_bake() -> void:
	_bake_pending = true


func _on_baked() -> void:
	_baking = false


func is_inside(p: Vector3) -> bool:
	return absf(p.x) < HALF_X - 0.2 and absf(p.z) < HALF_Z - 0.2


func in_clutter(p: Vector3) -> bool:
	for c in get_tree().get_nodes_in_group("clutter"):
		if (c as ClutterZone).rect.grow(0.2).has_point(Vector2(p.x, p.z)):
			return true
	return false


class SignHold extends Node3D:
	var world: World

	func _ready() -> void:
		add_to_group("holdable")

	func hold_action(actor: Node) -> Dictionary:
		if actor.get("role") != null and actor.get("role") != "patron":
			return {}
		return {"text": "Tourner la pancarte : %s" % ("FERMER" if Game.is_open else "OUVRIR"), "time": 0.35, "job": "sign", "verb": "Pancarte"}

	func hold_done(_actor: Node, _action: Dictionary) -> void:
		world.toggle_open()
