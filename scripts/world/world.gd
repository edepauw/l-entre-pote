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
var chantier: Chantier
var nav: NavigationRegion3D
var placed_root: Node3D
var zone_walls: Node3D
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
var _night_glow: Array[StandardMaterial3D] = []
var _rideau: Node3D
var rue: Rue
var _bake_pending := false
var _baking := false
var _spawn_t := 3.0
var _ending := false
var _rng := RandomNumberGenerator.new()
var _sign_label: Label3D
var _sign_board: MeshInstance3D
var fast_forward := 1.0
var supermarche: Supermarche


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
	supermarche = Supermarche.build(self)
	# Its walls and stalls are part of the navigation (people walk round them, not into them).
	supermarche.reparent(nav)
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
	zone_walls = Node3D.new()
	nav.add_child(zone_walls)
	if load_save and Game.layout.size() > 0:
		_load_layout(Game.layout)
		for k: String in structure.floors:
			if Structure.parse(k)[0] > 0 and Game.ceiling < Catalog.CEILINGS.size() - 1:
				Game.ceiling = Catalog.CEILINGS.size() - 1
	else:
		_starter_layout()
	rebuild_zone_walls()
	player = Player.new()
	player.world = self
	add_child(player)
	player.global_position = Vector3(DOOR_X, 0.1, 9.0)
	builder = BuildMode.new()
	builder.world = self
	add_child(builder)
	chantier = Chantier.new(self)
	add_child(chantier)
	_spawn_day_things()
	Game.parcel_arrived.connect(_on_parcel_arrived)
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
	env.tonemap_exposure = 1.1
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
	# No SDFGI: in the dark closed room its reflections turned every rounded surface into
	# a mirror (clients looked chrome-plated) and blotched the floor. SSIL and the warm
	# ambient colour do the bounce light.
	env.sdfgi_enabled = false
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
	# The roller shutter, hidden in the shop front's sign band: half down when closed.
	_rideau = Node3D.new()
	_rideau.name = "Rideau"
	_rideau.position = Vector3(DOOR_X, 3.2, Rue.Z_BAR + 0.06)
	add_child(_rideau)
	var slats := Geo.box(_rideau, Vector3(DOOR_W, 1.0, 0.04), Vector3(0, -0.5, 0), Rue.louvres(Color(0.66, 0.68, 0.7)))
	slats.name = "Lames"
	Geo.box(_rideau, Vector3(DOOR_W + 0.04, 0.07, 0.07), Vector3(0, -1.0, 0), frame).name = "Barre"
	_set_rideau(0.0 if Game.is_open else 1.0)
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
	# Out on the pavement next to the door, like any bar's chalkboard.
	board.position = Vector3(DOOR_X - 2.7, 0, HALF_Z + 1.0)
	board.rotation.y = 0.25
	add_child(board)
	# Chalk text sized to fit inside the slate (0.6 x 0.8 m, from y 0.45 to 1.25).
	var head := Geo.label(board, "Aujourd'hui", Vector3(0, 1.14, 0.04), 64, Color(1, 0.85, 0.5), 0.0, 0)
	head.pixel_size = 0.001
	var lines := ["Blonde   3,00", "Ambrée   3,50", "Limonade   2,00", "Chips   1,00"]
	for i in lines.size():
		var l := Geo.label(board, lines[i], Vector3(0, 0.98 - i * 0.12, 0.04), 52, Color(0.95, 0.95, 0.9), 0.0, 0)
		l.pixel_size = 0.001


func _wall_thing(id: String, at: Vector3, rot: float, y: float, scale := 1.0) -> Node3D:
	var m := Props.kenney(id, scale)
	add_child(m)
	m.rotation.y = rot
	var bb := Props.bounds(m)
	var depth := bb.size.z
	# Off the wall lining (10 cm) of the room.
	m.position = at + Vector3(sin(rot), 0, cos(rot)) * (depth * 0.5 + 0.11) + Vector3(0, y, 0)
	return m


func _cut_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := Geo.box(nav, size, pos, mat, false)
	Geo.collider(nav, size, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.add_to_group("cutwall")
	mi.set_meta("full_h", size.y)
	mi.set_meta("base_y", pos.y - size.y * 0.5)


func _ground(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Geo.LAYER_WORLD
	body.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## The pavement in front of the hangar (part of the navigation), what holds people up on
## the road and the grass, then the street itself (rue.gd): fronts, houses, trees, lamps.
func _street() -> void:
	var len := Rue.END_X * 2.0
	Geo.box(nav, Vector3(len, 0.3, 5.6), Vector3(0, -0.15, HALF_Z + 2.5), Geo.surf("trottoir"), true)
	# The road sits a kerb lower than the pavement: its floor is level with the pavement,
	# no step to climb back.
	_ground(Vector3(len, 0.3, 8.4), Vector3(0, -0.15, HALF_Z + 9.3))
	for side in [-1.0, 1.0]:
		_ground(Vector3(14, 0.3, 30), Vector3(side * (HALF_X + 7.2), -0.15, 0))
	var grass := Geo.std(Color(0.35, 0.42, 0.3), 1.0)
	Geo.box(nav, Vector3(60, 0.3, 30), Vector3(0, -0.15, -HALF_Z - 15.2), grass, false)
	for side in [-1.0, 1.0]:
		Geo.box(self, Vector3(14, 0.3, 26.7), Vector3(side * (HALF_X + 7.2), -0.15, -1.65), grass)
	_house_win = Geo.std(Color(0.3, 0.35, 0.4), 0.2, 0.0, Color(1.0, 0.75, 0.4), 0.0).duplicate()
	rue = Rue.build(self)


# ---------------------------------------------------------------- layout

## Where the zinc stands on the first day: facing the door, in the small starting room.
const BAR_START := Vector3(-6.5, 0, 7.7)


## What the boss finds the first day: Roger's old zinc facing the door, the cooler behind
## it, nothing to drink. He buys packs at the supermarket next door and serves cans.
func _starter_layout() -> void:
	structure.rebuild()
	# The boss's first bar: a camping table (till, cartons of cans). No places at it: until he
	# buys a table, clients take their can away (Npc.takeaway). The zinc comes later.
	place_item("table_camping", BAR_START, 0.0, 0)


func _load_layout(d: Dictionary) -> void:
	structure.load_data(d.get("structure", {}))
	for pd in d.get("placed", []):
		var p := place_item(Catalog.fix_id(pd.id), Vector3(pd.x, pd.y, pd.z), float(pd.r), int(pd.get("lv", 0)))
		p.load_data(pd)
	for md in d.get("mess", []):
		spawn_mess(md.k, Vector3(md.x, md.y, md.z))
	Carton.load_all(self, d.get("cartons", null), BAR_START)
	EmptyCan.load_all(self, d.get("vides", []))


func layout_data() -> Dictionary:
	var placed := []
	for p in placed_root.get_children():
		if p is Placeable and not p.is_queued_for_deletion():
			placed.append(p.save_data())
	var mess := []
	for m in mess_root.get_children():
		if m is Mess and m.is_in_group("mess"):
			mess.append({"k": m.kind, "x": snappedf(m.position.x, 0.01), "y": snappedf(m.position.y, 0.01), "z": snappedf(m.position.z, 0.01)})
	return {"structure": structure.save_data(), "placed": placed, "mess": mess, "cartons": Carton.save_all(self), "vides": EmptyCan.save_all(self)}


func save_game() -> void:
	Game.layout = layout_data()
	Game.save_game()


func place_item(id: String, pos: Vector3, rot: float, lv: int) -> Placeable:
	var cond := Catalog.cond_of(id) if "#" in id else ""
	id = Catalog.base_id(id)
	var p := Placeable.create(id)
	if cond != "":
		var cd: Dictionary = Catalog.CONDITIONS[cond]
		p.reliability = float(cd.rate)
		p.wear = minf(float(cd.wear), 100.0)
		p.broken = p.wear >= 100.0 and p.is_attraction()
	p.position = pos
	p.rotation.y = rot
	p.level = lv
	placed_root.add_child(p)
	p._refresh()
	request_bake()
	return p


# ---------------------------------------------------------------- daily cycle

func _spawn_day_things() -> void:
	for c in parcel_root.get_children():
		c.queue_free()
	var i := 0
	if Game.deliveries.size() > 0 and Game.day > 1:
		Game.notify("Le livreur", "%d colis déposé%s devant le hangar. J'ai sonné, personne. Bonne journée !" % [Game.deliveries.size(), "s" if Game.deliveries.size() > 1 else ""])
	for id in Game.deliveries:
		_drop_parcel(id, i)
		i += 1
	for s in get_tree().get_nodes_in_group("staff"):
		s.queue_free()
	# Inside the small starting room, so they are never shut behind a closed zone.
	var homes := {"caisse": BAR_START + Vector3(-1.0, 0, -1.1), "menage": Vector3(-3.4, 0, 11.2), "maintenance": Vector3(-9.9, 0, 11.4), "securite": Vector3(-4.6, 0, 10.8)}
	for sid in Game.staff:
		var st := Staff.new()
		npc_root.add_child(st)
		st.setup_staff(self, sid)
		st.home = homes.get(sid, Vector3(-8, 0, 8))
		st.global_position = st.home + Vector3(0, 0.1, 0)
	opened_today = false
	_ending = false


func _drop_parcel(id: String, i: int) -> void:
	var pc := Parcel.create(id)
	pc.position = Vector3(DOOR_X + ((i % 3) - 1) * 1.3, 0, HALF_Z + 1.7 + (i / 3) * 1.5)
	pc.rotation.y = _rng.randf_range(-0.3, 0.3)
	pc.unpacked.connect(_on_unpacked.bind(pc))
	parcel_root.add_child(pc)


func _on_parcel_arrived(id: String) -> void:
	_drop_parcel(id, parcel_root.get_child_count())
	Sfx.play("door", 1.2, -6.0)


func _on_unpacked(item_id: String, _at: Vector3, pc: Parcel) -> void:
	Game.deliveries.erase(item_id)
	var it := Catalog.item(item_id)
	if it.get("kind", "") == "chantier":
		# A box of tiles or a roll of wallpaper: in his arms, to lay (Chantier). Same kind
		# again goes on the pile.
		var kind := "carrelage" if it.floor else "papier"
		var more := Catalog.TILE_M2 if it.floor else int(Catalog.ROLL_M / CELL)
		var c: Dictionary = player.carry
		if c.get("kind", "") == kind and c.get("fin", "") == it.fin:
			more += int(c.get("left", 0))
		player.carry = {"kind": kind, "fin": it.fin, "left": more}
		return
	if it.get("kind", "") == "boisson":
		if it.has("drink"):
			player.carry = {"kind": "fut", "drink": it.drink, "full": true}
		else:
			Game.glasses_total += int(it.get("glasses", 6))
			Game.glasses_clean += int(it.get("glasses", 6))
			var bar := Bar.of(self)
			if bar:
				bar.refresh()
		return
	Game.stock.append(item_id)
	builder.start_place_new(item_id)


func toggle_open() -> void:
	if not Game.is_open and Game.minutes >= Game.LAST_CALL:
		Game.toast.emit("Trop tard pour ouvrir", UiTheme.BAD)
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
	if _rideau:
		create_tween().tween_method(_set_rideau, _rideau.get_meta("f", 0.0), 0.0 if Game.is_open else 1.0, 0.6)


## The shutter from rolled up (0) to half down (1, its bar 1.25 m below the sign).
func _set_rideau(f: float) -> void:
	_rideau.set_meta("f", f)
	var drop := maxf(f * 1.25, 0.001)
	var slats := _rideau.get_node("Lames") as Node3D
	slats.scale.y = drop
	slats.position.y = -drop * 0.5
	(_rideau.get_node("Barre") as Node3D).position.y = -drop
	_rideau.visible = f > 0.01


## Elbow room: people walking do not go through one another (crowds at the door). Each one
## near another is eased away from him, and the two keep to their right when they meet;
## move_and_collide keeps them out of the walls.
const ELBOW := 0.7


func _physics_process(delta: float) -> void:
	if npc_root == null:
		return
	var walking: Array[Npc] = []
	var all: Array[Npc] = []
	for c in npc_root.get_children():
		if c is Npc and not c.ko and not c.thrown and not c.grabbed and c.avatar and not c.avatar.down:
			all.append(c)
			if c._has_dest and not c.arrived():
				walking.append(c)
	for a in walking:
		var push := Vector3.ZERO
		var pa := a.global_position
		var va := Vector3(a.velocity.x, 0, a.velocity.z)
		for b in all:
			if b == a:
				continue
			var d := pa - b.global_position
			d.y = 0.0
			var l := d.length()
			if l >= ELBOW or absf(pa.y - b.global_position.y) > 1.0:
				continue
			var away := d / l if l > 0.01 else Vector3(cos(a.get_instance_id()), 0, sin(a.get_instance_id()))
			push += away * (ELBOW - l) / ELBOW
			if va.length() > 0.3 and va.dot(-away) > 0.0:
				# Coming at him: step to the right.
				push += va.normalized().cross(Vector3.UP) * 0.5 * (ELBOW - l) / ELBOW
		if push.length_squared() > 0.0001:
			a.move_and_collide(push.limit_length(1.0) * 1.6 * delta)


func _process(delta: float) -> void:
	if Game.paused:
		return
	var dt := delta * fast_forward
	Game.minutes += dt * Game.MINUTES_PER_SECOND
	_sample_drunk()
	if Game.is_open and Game.minutes >= Game.LAST_CALL:
		Game.set_open(false)
		_refresh_sign()
		Game.toast.emit("2 h du matin : fermeture", UiTheme.GOLD)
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
	# Low ambient: inside a bar the light comes from the bulbs, not from everywhere at once.
	env.ambient_light_energy = lerpf(0.2, 0.36, daylight)
	env.ambient_light_color = Color(0.62, 0.5, 0.45).lerp(Color(0.85, 0.76, 0.66), daylight)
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
	for m in _night_glow:
		var day := float(m.get_meta("day", 0.12))
		m.emission_energy_multiplier = float(m.get_meta("glow", 1.0)) * (day + (1.0 - day) * night)
	_skylight.emission_energy_multiplier = lerpf(0.02, 0.6, daylight)


func _spawn_interval() -> float:
	var h := Game.minutes / 60.0
	var peak := 0.55 + 0.45 * clampf(1.0 - absf(h - 22.5) / 3.5, 0.0, 1.0)
	var base := 11.0 / (1.0 + Game.level * 0.35)
	# The night's affluence (Game.forecast, shown by the Météo du Zinc app).
	return base / peak / Game.affluence() * _rng.randf_range(0.7, 1.3)


func client_count() -> int:
	var n := 0
	for c in npc_root.get_children():
		if c is Npc and c.role == "client" and not c.thrown:
			n += 1
	return n


## How many clients the bar holds at a time: the places at its tables (tables bring people).
func table_places() -> int:
	var n := 0
	for p in placed_root.get_children():
		if p is Placeable and not p.is_queued_for_deletion():
			n += int(p.data.get("standing", 0))
	return n


const TAKEAWAY := 2
var _trouble_day := -1   # the last day a troublemaker came


func _spawn_client() -> void:
	# The tables' places, and a couple more who take a can away (Npc.takeaway).
	if client_count() >= table_places() + TAKEAWAY:
		return
	var trouble := false
	var tchance := 0.08 + 0.025 * Game.level + 0.1 * Game.night_progress()
	if Game.day == 1:
		tchance = 0.0 if Game.minutes < 19.5 * 60.0 else 0.25
	# Every night has at least one: the first client after 20:00 who comes on a night
	# that had none yet is looking for trouble.
	if Game.minutes >= 20.0 * 60.0 and _trouble_day != Game.day:
		tchance = 1.0
	if _rng.randf() < tchance and get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n is Npc and n.is_trouble).size() < 1 + Game.level / 3:
		trouble = true
		_trouble_day = Game.day
	var n := Npc.new()
	npc_root.add_child(n)
	var nm: String = (Catalog.TROUBLE_NAMES if trouble else Catalog.CLIENT_NAMES)[_rng.randi() % (Catalog.TROUBLE_NAMES if trouble else Catalog.CLIENT_NAMES).size()]
	n.setup(self, ("rnd_t:%d" if trouble else "rnd:%d") % _rng.randi(), nm, trouble)
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	n.global_position = Vector3(DOOR_X + side * _rng.randf_range(10, 16), 0.1, HALF_Z + _rng.randf_range(2.0, 4.0))
	Game.tonight.clients += 1


## Le Fêtard comes with friends (ClientTrait): k more clients right behind him, while the
## tables (and the cans to take away) leave room for them.
func bring_friends(by: Npc, k: int) -> void:
	var came := 0
	for i in k:
		if client_count() >= table_places() + TAKEAWAY + 1:
			break
		var n := Npc.new()
		npc_root.add_child(n)
		n.setup(self, "rnd:%d" % _rng.randi(), Catalog.CLIENT_NAMES[_rng.randi() % Catalog.CLIENT_NAMES.size()], false)
		n.global_position = by.global_position + Vector3(_rng.randf_range(-1.2, 1.2), 0, _rng.randf_range(0.8, 1.8))
		Game.tonight.clients += 1
		came += 1
	if came > 0:
		Game.toast.emit("%s (fêtard) débarque avec %d pote%s" % [by.display_name, came, "s" if came > 1 else ""], Color(1, 0.85, 0.4))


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
	Game.tonight.metrics = night_metrics()
	Game.end_night()
	var grew := false
	for cz in get_tree().get_nodes_in_group("clutter"):
		if Game.zones_cleared.has(cz.zid):
			cz.clear(false)
			grew = true
	if grew or _built_ceiling != Game.ceiling:
		rebuild_zone_walls()
		request_bake()
	_spawn_day_things()
	_refresh_sign()
	save_game()


# ---------------------------------------------------------------- the room's walls

## Every wall facing the bar room is lined with a covering the player picks wall by wall:
## the hangar's own walls (a lining just inside them) and the partitions in front of the
## corners not cleared yet. Walls are cut in 50 cm cells, a straight run is "a wall".

## Room walls go up to the false ceiling.
static func wall_h() -> float:
	return float(Catalog.CEILINGS[clampi(Game.ceiling, 0, Catalog.CEILINGS.size() - 1)].h)
const CELL := 0.5
const SOUTH_WINDOWS := [-14.0, 1.0, 8.0, 14.0]
const DIRS := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]

## [{keys, a, b, n, length, zone, outer}]
var wall_runs: Array = []
var _beauty := 0.0
var _beauty_t := -1.0


## A zone's rect pushed out to the hangar walls when it nearly touches them.
static func zone_area(r: Rect2) -> Rect2:
	var x0 := -HALF_X if r.position.x + HALF_X < 1.5 else r.position.x
	var z0 := -HALF_Z if r.position.y + HALF_Z < 1.5 else r.position.y
	var x1 := HALF_X if HALF_X - r.end.x < 1.5 else r.end.x
	var z1 := HALF_Z if HALF_Z - r.end.y < 1.5 else r.end.y
	return Rect2(x0, z0, x1 - x0, z1 - z0)


func closed_zones() -> Array:
	return Catalog.ZONES.filter(func(z: Dictionary) -> bool: return not Game.zones_cleared.has(z.id))


func _open_grid(closed: Array) -> Dictionary:
	var nx := int(HALF_X / CELL)
	var nz := int(HALF_Z / CELL)
	var areas := closed.map(func(z: Dictionary) -> Rect2: return zone_area(z.rect))
	var open := {}
	for ix in range(-nx, nx):
		for iz in range(-nz, nz):
			var p := Vector2((ix + 0.5) * CELL, (iz + 0.5) * CELL)
			var ok := true
			for ar: Rect2 in areas:
				if ar.has_point(p):
					ok = false
					break
			if ok:
				open[Vector2i(ix, iz)] = true
	return open


var _built_ceiling := -1


func rebuild_zone_walls() -> void:
	_built_ceiling = Game.ceiling
	for c in zone_walls.get_children():
		zone_walls.remove_child(c)
		c.queue_free()
	wall_runs = []
	_beauty_t = -1.0
	var closed := closed_zones()
	var open := _open_grid(closed)
	var lines := {}
	for cell: Vector2i in open:
		for d in 4:
			var nb: Vector2i = cell + DIRS[d]
			if open.has(nb):
				continue
			var line := cell.y if d < 2 else cell.x
			var pos := cell.x if d < 2 else cell.y
			if d == 1 and nb.y >= int(HALF_Z / CELL):
				var x := (cell.x + 0.5) * CELL
				if absf(x - DOOR_X) < DOOR_W * 0.5 + 0.2:
					continue
			var k := "%d:%d" % [d, line]
			if not lines.has(k):
				lines[k] = []
			lines[k].append(pos)
	_build_ceiling(open)
	for k: String in lines:
		var parts := k.split(":")
		var d := int(parts[0])
		var line := int(parts[1])
		var ps: Array = lines[k]
		ps.sort()
		var start: int = ps[0]
		for i in ps.size():
			var last := i == ps.size() - 1
			# A wall ends where it stops, and where the corner behind it changes.
			if last or ps[i + 1] != ps[i] + 1 or _behind(d, line, ps[i + 1], closed) != _behind(d, line, ps[i], closed):
				_build_run(d, line, start, ps[i], closed)
				if not last:
					start = ps[i + 1]


## What lies behind a wall cell: a zone id, or "" for the hangar's outer wall.
func _behind(d: int, line: int, pos: int, closed: Array) -> String:
	var cell := Vector2i(pos, line) if d < 2 else Vector2i(line, pos)
	var nb: Vector2i = cell + DIRS[d]
	var p := Vector2((nb.x + 0.5) * CELL, (nb.y + 0.5) * CELL)
	for z in closed:
		if zone_area(z.rect).has_point(p):
			return z.id
	return ""


func _build_run(d: int, line: int, p0: int, p1: int, closed: Array) -> void:
	var plane := float(line + (1 if d == 1 or d == 3 else 0)) * CELL
	var n := Vector2(-DIRS[d].x, -DIRS[d].y)
	var a: Vector2
	var b: Vector2
	if d < 2:
		a = Vector2(p0 * CELL, plane)
		b = Vector2((p1 + 1) * CELL, plane)
	else:
		a = Vector2(plane, p0 * CELL)
		b = Vector2(plane, (p1 + 1) * CELL)
	var beyond := (a + b) * 0.5 - n * 0.3
	var outer := absf(beyond.x) >= HALF_X or absf(beyond.y) >= HALF_Z
	var zone := {}
	for z in closed:
		if zone_area(z.rect).has_point(beyond):
			zone = z
	var keys := []
	for p in range(p0, p1 + 1):
		keys.append("%d:%d:%d" % [d, line, p])
	var idx := wall_runs.size()
	wall_runs.append({"keys": keys, "a": a, "b": b, "n": n, "length": a.distance_to(b), "zone": zone, "outer": outer})
	var t := 0.1 if outer else 0.3
	# Cells with the same covering (and window or not) share one box.
	var seg_start := 0
	for i in keys.size():
		var fin: String = Game.wall_finish.get(keys[i], "decrepi")
		var win := _is_window_cell(d, outer, p0 + i)
		var last := i == keys.size() - 1
		var next_fin: String = "" if last else Game.wall_finish.get(keys[i + 1], "decrepi")
		var next_win := false if last else _is_window_cell(d, outer, p0 + i + 1)
		if last or next_fin != fin or next_win != win:
			var sa := a.lerp(b, float(seg_start) / keys.size())
			var sb := a.lerp(b, float(i + 1) / keys.size())
			_wall_piece(sa, sb, n, t, outer, fin, win, idx)
			seg_start = i + 1
	# Skirting board along the whole wall, cap on partitions.
	var mid := (a + b) * 0.5 + (n * t * 0.5 if outer else -n * t * 0.5)
	var length := a.distance_to(b)
	var along_x := d < 2
	var sk := Vector3(length, 0.14, t + 0.04) if along_x else Vector3(t + 0.04, 0.14, length)
	Geo.box(zone_walls, sk, Vector3(mid.x, 0.07, mid.y), Geo.surf("bois"))
	if not outer:
		var cap := Vector3(length + 0.08, 0.12, t + 0.08) if along_x else Vector3(t + 0.08, 0.12, length + 0.08)
		Geo.box(zone_walls, cap, Vector3(mid.x, wall_h() + 0.06, mid.y), Geo.std(Color(0.55, 0.5, 0.48), 0.8))
	# Expansions are bought on the phone (Travaux); no poster on the bar's walls.


## The ceiling over the open room: dark wooden slats merged into rectangles, with bare
## filament bulbs hanging on cords. Pools of warm light, dark corners: a bar, not an office.
func _build_ceiling(open: Dictionary) -> void:
	var h := wall_h()
	var mat := Geo.std(Color(0.11, 0.075, 0.06), 0.9)
	# The hangar's work lights hang above the room: they stay for the cluttered zones
	# only, or they would shine straight through the ceiling.
	for l in _lamps:
		if l is SpotLight3D:
			var lamp := l.get_parent() as Node3D
			var over := open.has(Vector2i(int(floor(lamp.position.x / CELL)), int(floor(lamp.position.z / CELL))))
			lamp.visible = not over
	var rows := {}
	for cell: Vector2i in open:
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	var strips := {}
	for iz in rows:
		var xs: Array = rows[iz]
		xs.sort()
		var start: int = xs[0]
		for i in xs.size():
			if i == xs.size() - 1 or xs[i + 1] != xs[i] + 1:
				var k := "%d:%d" % [start, xs[i]]
				if not strips.has(k):
					strips[k] = []
				strips[k].append(iz)
				if i < xs.size() - 1:
					start = xs[i + 1]
	for k: String in strips:
		var xr := k.split(":")
		var x0 := int(xr[0])
		var x1 := int(xr[1]) + 1
		var zs: Array = strips[k]
		zs.sort()
		var zstart: int = zs[0]
		for i in zs.size():
			if i == zs.size() - 1 or zs[i + 1] != zs[i] + 1:
				var z1: int = zs[i] + 1
				var size := Vector3((x1 - x0) * CELL, 0.08, (z1 - zstart) * CELL)
				var ceil_box := Geo.box(zone_walls, size, Vector3((x0 + x1) * 0.5 * CELL, h + 0.04, (zstart + z1) * 0.5 * CELL), mat)
				ceil_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if i < zs.size() - 1:
					zstart = zs[i + 1]
	var cord := Geo.std(Color(0.05, 0.05, 0.05), 0.6)
	var shade := Geo.std(Color(0.12, 0.2, 0.16), 0.45, 0.6)
	var bulb := Geo.std(Color(1.0, 0.75, 0.45), 0.3, 0.0, Color(1.0, 0.6, 0.28), 2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Few bulbs, far apart (one per ~27 m²), in staggered rows starting from the door:
	# pools of light and dark corners, never a grid of office panels.
	var bulbs := []
	var row := 0
	var bz := HALF_Z - 1.5
	while bz > -HALF_Z:
		var bx := DOOR_X + (3.0 if row % 2 == 1 else 0.0)
		while bx - 6.0 > -HALF_X:
			bx -= 6.0
		while bx < HALF_X:
			bulbs.append(Vector2(bx, bz))
			bx += 6.0
		bz -= 4.5
		row += 1
	for b: Vector2 in bulbs:
		var x := b.x
		var z := b.y
		if not open.has(Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))):
			continue
		# Bulbs stay above head height, whatever the ceiling.
		var drop := rng.randf_range(0.55, 0.85) + maxf(0.0, h - 3.2) * 0.5
		var y := h - drop
		var c := Geo.cyl(zone_walls, 0.008, drop, Vector3(x, h - drop * 0.5, z), cord)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Enamel shade: the light goes down onto the tables, the ceiling stays dark.
		Geo.cyl(zone_walls, 0.07, 0.16, Vector3(x, y - 0.02, z), shade, Vector3.ZERO, 0.03).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Geo.sphere(zone_walls, 0.045, Vector3(x, y - 0.11, z), bulb).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sp := SpotLight3D.new()
		sp.position = Vector3(x, y - 0.12, z)
		sp.rotation.x = -PI / 2
		sp.light_color = Color(1.0, 0.72, 0.45)
		sp.light_energy = 2.6
		sp.spot_range = y + 1.5
		sp.spot_angle = 52.0
		sp.spot_angle_attenuation = 1.6
		sp.light_volumetric_fog_energy = 0.15
		sp.shadow_enabled = false
		zone_walls.add_child(sp)


func _is_window_cell(d: int, outer: bool, p: int) -> bool:
	if not outer or d != 1:
		return false
	var x := (p + 0.5) * CELL
	for wx in SOUTH_WINDOWS:
		if absf(x - wx) < 1.5:
			return true
	return false


func _wall_piece(a: Vector2, b: Vector2, n: Vector2, t: float, outer: bool, fin: String, win: bool, run: int) -> void:
	var mid := (a + b) * 0.5 + (n * t * 0.5 if outer else -n * t * 0.5)
	var length := a.distance_to(b)
	var along_x := absf(b.x - a.x) > absf(b.y - a.y)
	var mat := Geo.surf_from("w_" + fin, Catalog.WALLPAPERS[fin].surf)
	var spans := [[0.0, wall_h()]] if not win else [[0.0, 0.9], [2.7, wall_h()]]
	for sp in spans:
		var h: float = sp[1] - sp[0]
		var size := Vector3(length, h, t) if along_x else Vector3(t, h, length)
		var mi := Geo.box(zone_walls, size, Vector3(mid.x, sp[0] + h * 0.5, mid.y), mat, true)
		var body := mi.get_child(0)
		body.set_meta("wall_run", run)


## Covers a whole wall with a wallpaper. Returns false when there is nothing to do or no money.
func paint_run(run: int, fin: String) -> bool:
	if run < 0 or run >= wall_runs.size():
		return false
	var r: Dictionary = wall_runs[run]
	var cost := paint_cost(run, fin)
	if cost <= 0 and r.keys.all(func(k: String) -> bool: return Game.wall_finish.get(k, "decrepi") == fin):
		return false
	if cost > 0 and not Game.spend(cost, "Déco · %s" % Catalog.WALLPAPERS[fin].name):
		return false
	for k in r.keys:
		Game.wall_finish[k] = fin
	Sfx.play("brush", 1.0)
	Sfx.arpeggio([0, 4, 7], 0.05)
	rebuild_zone_walls()
	return true


func paint_cost(run: int, fin: String) -> int:
	var r: Dictionary = wall_runs[run]
	var todo: int = r.keys.filter(func(k: String) -> bool: return Game.wall_finish.get(k, "decrepi") != fin).size()
	return int(ceil(todo * CELL * float(Catalog.WALLPAPERS[fin].price)))


## How nice the room is, about -2 (bare hangar) to +5: walls, floor and decoration.
func beauty() -> float:
	var now := Time.get_ticks_msec() / 1000.0
	if _beauty_t >= 0.0 and now - _beauty_t < 2.0:
		return _beauty
	_beauty_t = now
	var wsum := 0.0
	var wn := 0
	for r in wall_runs:
		for k in r.keys:
			wsum += float(Catalog.WALLPAPERS[Game.wall_finish.get(k, "decrepi")].appeal)
			wn += 1
	var walls := wsum / maxf(1.0, wn)
	var open := _open_grid(closed_zones())
	var fsum := 0.0
	var fn := 0
	for c: Vector2i in open:
		if c.x % 2 != 0 or c.y % 2 != 0:
			continue
		var key := Structure.key(0, int(floor(c.x * CELL)), int(floor(c.y * CELL)))
		var kind: String = structure.floors.get(key, "")
		fsum += float(Catalog.STRUCT[kind].get("appeal", 1)) if kind != "" else -1.0
		fn += 1
	var floors := fsum / maxf(1.0, fn)
	var deco := 0.0
	for p in placed_root.get_children():
		if p is Placeable and p.data.get("kind", "") == "deco":
			deco += float(p.data.get("ambiance", 1.0))
	var area := open.size() * CELL * CELL
	var deco_score := clampf(deco / maxf(area / 25.0, 1.0) * 2.0, 0.0, 5.0)
	var ceil_score := float(Catalog.CEILINGS[Game.ceiling].appeal)
	_beauty = walls * 0.3 + floors * 0.3 + deco_score * 0.22 + ceil_score * 0.18
	return _beauty


var _drunk_hour := -1


## Once an hour while the bar is open: how drunk the room is (for the Compta app).
func _sample_drunk() -> void:
	var h := int(Game.minutes / 60.0)
	if not Game.is_open or h == _drunk_hour:
		return
	_drunk_hour = h
	var n := 0
	var sum := 0.0
	var high := 0
	for c in get_tree().get_nodes_in_group("npc"):
		if c is Npc and c.role == "client" and not c.thrown:
			n += 1
			sum += c.drunk
			if c.drunk >= 0.75:
				high += 1
	Game.tonight.ivresse.append({"h": h % 24, "moy": sum / maxf(1.0, n), "ivres": high, "clients": n})


## Figures for the evening reviews.
func night_metrics() -> Dictionary:
	var mess := 0
	for m in mess_root.get_children():
		if m.is_in_group("mess") or m.is_in_group("dirty_glass"):
			mess += 1
	var kinds := {}
	for p in attractions():
		if p.id != "comptoir" and not p.data.get("need_only", false):
			kinds[p.id] = true
	var machines := 0
	for p in attractions():
		if not p.data.get("need_only", false):
			machines += 1
	return {"beauty": beauty(), "mess": mess, "fun": kinds.size() + (1 if has_item("comptoir") else 0), "machines": machines}


# ---------------------------------------------------------------- queries used by people

func entry_point() -> Vector3:
	return Vector3(DOOR_X + _rng.randf_range(-1.0, 1.0), 0, HALF_Z - 2.0)


func door_point() -> Vector3:
	return Vector3(DOOR_X, 0, HALF_Z + 1.5)


func exit_point() -> Vector3:
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	return Vector3(DOOR_X + side * 14.0, 0, HALF_Z + 3.0)


## True behind a counter (the bartender's side), where clients never go.
func is_behind_bar(pos: Vector3) -> bool:
	for p in placed_root.get_children():
		if p is Placeable and p.data.get("bar", false):
			var l: Vector3 = p.to_local(pos)
			if l.z < 0.0 and l.z > -1.6 and absf(l.x) < p.size.x * 0.5 + 0.6:
				return true
	return false


## Closest walkable point to `p` that is not behind the bar.
func client_point(p: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	var q := NavigationServer3D.map_get_closest_point(map, p)
	var tries := 0
	while is_behind_bar(q) and tries < 8:
		q = NavigationServer3D.map_get_closest_point(map, p + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(1.5, 4.0)))
		tries += 1
	return q


func wander_point(from: Vector3) -> Vector3:
	var decos := placed_root.get_children().filter(func(p: Node) -> bool: return p is Placeable and p.data.kind == "deco" and p.global_position.distance_to(from) < 12.0)
	var base := from
	if decos.size() > 0 and _rng.randf() < 0.7:
		base = decos[_rng.randi() % decos.size()].global_position
	var p := base + Vector3(_rng.randf_range(-2.5, 2.5), 0, _rng.randf_range(-2.5, 2.5))
	return client_point(p)


func attractions() -> Array:
	var out := []
	for p in placed_root.get_children():
		if p is Placeable and p.is_attraction() and not p.is_queued_for_deletion() and p.is_in_group("placeable"):
			out.append(p)
	return out


## Whether something in working order answers a client need (toilets, snacks…).
func answers(need: String) -> bool:
	for p: Placeable in attractions():
		if not p.broken and p.data.get("serves", {}).has(need):
			return true
	return false


## Sells a placed item back on Matériel (worth less when worn).
func resale_value(p: Placeable) -> int:
	var price := int(p.data.get("price", 0))
	return maxi(0, int(round(price * 0.45 * (1.0 - p.wear / 140.0) / 5.0)) * 5)


func sell_item(p: Placeable) -> int:
	var v := resale_value(p)
	if v <= 0 or not is_instance_valid(p):
		return 0
	if p.cash > 0:
		Game.add_money(p.cash, "Caisse · %s" % p.data.name)
	for u in p.slot_users:
		if u != null and is_instance_valid(u) and u.has_method("target_release"):
			u.target_release()
			u.state = "choose"
	Game.add_money(v, "Vente · %s" % p.data.name)
	p.remove_from_group("placeable")
	p.queue_free()
	request_bake()
	return v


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
	var kind: String = structure.floors.get(cell, "")
	m += float(Catalog.STRUCT[kind].get("appeal", 1)) * 0.3 if kind != "" else -0.3
	m += beauty() * 0.4
	return clampf(m, -5.0, 6.0)


func trash_factor(pos: Vector3) -> float:
	for p in placed_root.get_children():
		if p is Placeable and p.data.kind == "trash" and p.global_position.distance_to(pos) < 4.5:
			return 0.35
	return 1.0


func spawn_mess(kind: String, pos: Vector3) -> void:
	if mess_root.get_child_count() > 70:
		return
	if kind == "canette":
		# Never a crushed can out of nowhere: an old save's is a real empty can (EmptyCan).
		EmptyCan.spawn(self, "", pos)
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
	Game.toast.emit("Un client agressif s'en prend aux autres", UiTheme.BAD)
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
	Game.toast.emit("Client agressif mis dehors", UiTheme.GOOD)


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
