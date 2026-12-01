class_name BuildMode
extends Node3D

## Construction: grid tools for structure, free placement for items.
## mode "off" | "build" (toolbar open) ; placing an item works in both.

signal changed

const TOOLS := [
	["Sols", "floor"], ["Papier peint", "paint"],
	["Mur briques", "wall:mur"], ["Cloison", "wall:mur_blanc"], ["Muret", "wall:muret"], ["Plancher d'étage", "deck"], ["Escalier", "stairs"],
	["Déplacer", "move"], ["Démolir", "erase"],
]
const TOOL_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_X]
const MAX_AIM := 14.0

const SELL_RATIO := 0.5

var world: World
var mode := "off"
var tool := "floor:sol_carrelage"
## Last floor and wallpaper picked in the swatches.
var floor_kind := "sol_carrelage"
var paint_kind := "creme"
var hover_run := -1
var _hover_box: MeshInstance3D
var view_level := 0
var info := ""
var info_ok := true
# Free placement
var placing := ""
var moving: Placeable
var ghost: Node3D
var ghost_size := Vector2.ONE
var ghost_rot := 0.0
var ghost_ok := false
var _move_from := Transform3D()
# Grid tools
var _drag_start := Vector3.ZERO
var _dragging := false
var _stair_rot := 0
var _preview: MultiMeshInstance3D
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D
var _mouse_pos := Vector3.ZERO
var _came_from_build := false


func _ready() -> void:
	_ok_mat = _overlay(Color(0.3, 1.0, 0.45, 0.4))
	_bad_mat = _overlay(Color(1.0, 0.3, 0.25, 0.45))
	_preview = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	_preview.multimesh = mm
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_preview)
	_hover_box = MeshInstance3D.new()
	_hover_box.mesh = BoxMesh.new()
	_hover_box.material_override = _ok_mat
	_hover_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hover_box.visible = false
	add_child(_hover_box)


func _overlay(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	return m


func active() -> bool:
	return mode == "build" or placing != ""


func wants_wheel() -> bool:
	return placing != "" or (mode == "build" and tool == "stairs")


func open() -> void:
	mode = "build"
	view_level = world.player.level()
	if Game.tutorial_step == 5:
		Game.tutorial_step = 6
	changed.emit()


func close() -> void:
	cancel_place()
	mode = "off"
	_dragging = false
	_preview.multimesh.instance_count = 0
	_hover_box.visible = false
	info = ""
	changed.emit()


func set_tool(t: String) -> void:
	cancel_place()
	if t == "floor":
		t = "floor:" + floor_kind
	elif t == "paint":
		t = "paint:" + paint_kind
	elif t.begins_with("floor:"):
		floor_kind = t.substr(6)
	elif t.begins_with("paint:"):
		paint_kind = t.substr(6)
	_hover_box.visible = false
	tool = t
	_dragging = false
	changed.emit()


func change_level(d: int) -> void:
	view_level = clampi(view_level + d, 0, 2)
	changed.emit()


# ---------------------------------------------------------------- free placement

func start_place_new(id: String) -> void:
	cancel_place()
	_came_from_build = mode == "build"
	placing = id
	moving = null
	_make_ghost(id)
	if mode != "build":
		view_level = world.player.level()
	changed.emit()


func start_move(p: Placeable) -> void:
	cancel_place()
	_came_from_build = mode == "build"
	placing = p.id
	moving = p
	_move_from = p.transform
	ghost_rot = p.rotation.y
	p.visible = false
	if p.body:
		p.body.collision_layer = 0
	_make_ghost(p.id)
	changed.emit()


func _make_ghost(id: String) -> void:
	ghost = Props.build(id)
	add_child(ghost)
	var it := Catalog.item(id)
	var bb := Props.bounds(ghost)
	ghost_size = it.get("size", Vector2(maxf(bb.size.x, 0.4), maxf(bb.size.z, 0.4)))
	for mi: MeshInstance3D in ghost.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l: Light3D in ghost.find_children("*", "Light3D", true, false):
		l.visible = false
	var floor_mark := Geo.box(ghost, Vector3(ghost_size.x, 0.02, ghost_size.y), Vector3(0, 0.02, 0), _ok_mat)
	floor_mark.name = "Mark"


func cancel_place() -> void:
	if placing == "":
		return
	if moving and is_instance_valid(moving):
		moving.transform = _move_from
		moving.visible = true
		if moving.body:
			moving.body.collision_layer = Geo.LAYER_WORLD
	elif placing != "":
		Game.toast.emit("Rangé dans la réserve : %s" % Catalog.item(placing).name, UiTheme.MUTED)
	placing = ""
	moving = null
	if ghost:
		ghost.queue_free()
		ghost = null
	changed.emit()


func _confirm_place() -> void:
	if not ghost_ok:
		Sfx.play("deny")
		return
	var pos := ghost.global_position
	if moving and is_instance_valid(moving):
		moving.global_position = pos
		moving.rotation.y = ghost_rot
		moving.level = view_level
		moving.visible = true
		if moving.body:
			moving.body.collision_layer = Geo.LAYER_WORLD
		world.request_bake()
	else:
		Game.stock.erase(placing)
		world.place_item(placing, pos, ghost_rot, view_level)
		if Game.tutorial_step == 1:
			Game.tutorial_step = 2
	Sfx.play("buy")
	placing = ""
	moving = null
	ghost.queue_free()
	ghost = null
	if not _came_from_build and mode == "build":
		mode = "off"
	changed.emit()


func can_place(size: Vector2, pos: Vector3, rot: float, lv: int, flat := false) -> String:
	var b := Basis(Vector3.UP, rot)
	var corners := []
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			corners.append(pos + b * Vector3(size.x * sx, 0, size.y * sz))
	corners.append(pos)
	for c: Vector3 in corners:
		if not world.is_inside(c):
			return "Hors du hangar"
		if world.in_clutter(c):
			return "Zone encombrée : déblaie-la d'abord"
		if lv > 0 and not world.structure.is_deck(lv, int(floor(c.x)), int(floor(c.z))):
			return "Il faut un plancher sous l'objet"
	if flat:
		return ""
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(maxf(size.x - 0.08, 0.1), 1.6, maxf(size.y - 0.08, 0.1))
	q.shape = sh
	q.transform = Transform3D(b, pos + Vector3(0, 0.95, 0))
	q.collision_mask = Geo.LAYER_WORLD
	var hits := get_world_3d().direct_space_state.intersect_shape(q, 4)
	if hits.size() > 0:
		return "Ça touche quelque chose"
	return ""


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not active():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if placing != "":
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_confirm_place()
				get_viewport().set_input_as_handled()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_place()
				get_viewport().set_input_as_handled()
			elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var step := PI / 2 if Input.is_key_pressed(KEY_SHIFT) else PI / 12
				ghost_rot += step if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -step
				get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_start = _mouse_pos
			elif _dragging:
				_dragging = false
				_apply_tool(_drag_start, _mouse_pos)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = false
			get_viewport().set_input_as_handled()
		elif mb.pressed and tool == "stairs" and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_stair_rot = (_stair_rot + (1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 3)) % 4
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and mode == "build" and placing == "":
		var i := TOOL_KEYS.find((event as InputEventKey).physical_keycode)
		if i >= 0:
			set_tool(TOOLS[i][1])
			get_viewport().set_input_as_handled()


func _plane_y() -> float:
	var lv := view_level
	if placing == "" and tool == "deck":
		lv = view_level + 1
	return lv * Structure.LEVEL_H


func _mouse_on_plane(y: float) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.ZERO
	var mp := aim_screen()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	var t := MAX_AIM
	if absf(d.y) > 0.001:
		var tp := (y - o.y) / d.y
		if tp > 0.0:
			t = minf(tp, MAX_AIM)
	var p := o + d * t
	return Vector3(p.x, y, p.z)


## Where the player aims: the crosshair, or the mouse cursor when it is free.
func aim_screen() -> Vector2:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return get_viewport().get_visible_rect().size * 0.5
	return get_viewport().get_mouse_position()


func _process(_delta: float) -> void:
	if not active():
		return
	view_level = world.player.level()
	_mouse_pos = _mouse_on_plane(_plane_y())
	if placing != "":
		_preview.multimesh.instance_count = 0
		var p := _mouse_pos
		if Input.is_key_pressed(KEY_SHIFT):
			p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
			ghost_rot = snappedf(ghost_rot, PI / 2)
		ghost.global_position = p
		ghost.rotation.y = ghost_rot
		var err := can_place(ghost_size, p, ghost_rot, view_level, Catalog.item(placing).get("flat", false))
		ghost_ok = err == ""
		var mat := _ok_mat if ghost_ok else _bad_mat
		for mi: MeshInstance3D in ghost.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = mat
		info = ("%s — clic gauche : poser · molette : tourner · Maj : aligner · clic droit : annuler" % Catalog.item(placing).name) if ghost_ok else err
		info_ok = ghost_ok
		return
	if tool.begins_with("paint:"):
		_preview.multimesh.instance_count = 0
		_update_paint()
		return
	_hover_box.visible = false
	_update_preview()


# ---------------------------------------------------------------- grid tools

func _cells_rect(a: Vector3, b: Vector3) -> Array:
	var x0 := int(floor(minf(a.x, b.x)))
	var x1 := int(floor(maxf(a.x, b.x)))
	var z0 := int(floor(minf(a.z, b.z)))
	var z1 := int(floor(maxf(a.z, b.z)))
	var out := []
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			out.append(Vector2i(x, z))
	return out


## Wall edges from vertex to vertex, along the dominant axis.
func _edges_line(a: Vector3, b: Vector3) -> Array:
	var va := Vector2i(roundi(a.x), roundi(a.z))
	var vb := Vector2i(roundi(b.x), roundi(b.z))
	var out := []
	if absi(vb.x - va.x) >= absi(vb.y - va.y):
		for x in range(mini(va.x, vb.x), maxi(va.x, vb.x)):
			out.append(Vector3i(x, va.y, 0))
	else:
		for z in range(mini(va.y, vb.y), maxi(va.y, vb.y)):
			out.append(Vector3i(va.x, z, 1))
	return out


func _cell_ok_ground(lv: int, c: Vector2i) -> bool:
	var center := Vector3(c.x + 0.5, 0, c.y + 0.5)
	if not world.is_inside(center) or world.in_clutter(center):
		return false
	if lv > 0:
		return world.structure.is_deck(lv, c.x, c.y)
	return true


func _tool_plan(a: Vector3, b: Vector3) -> Dictionary:
	## Returns {items: [[kind, data, ok]], cost, err}
	var st := world.structure
	var items := []
	var cost := 0
	var err := ""
	var lv := view_level
	var parts := tool.split(":")
	match parts[0]:
		"floor":
			var sid: String = parts[1]
			for c in _cells_rect(a, b):
				var ok: bool = _cell_ok_ground(lv, c) and st.floors.get(Structure.key(lv, c.x, c.y), "") != sid
				items.append(["cell", c, ok, lv])
				if ok:
					cost += int(Catalog.STRUCT[sid].price)
		"deck":
			var dl := lv + 1
			if World.wall_h() < 6.9:
				return {"items": [], "cost": 0, "err": "Plafond trop bas pour un étage : fais-le rehausser en double hauteur (appli Les Gros Bras)"}
			if dl > 2:
				return {"items": [], "cost": 0, "err": "Pas plus de deux étages : le toit est juste au-dessus"}
			for c in _cells_rect(a, b):
				var center := Vector3(c.x + 0.5, 0, c.y + 0.5)
				var ok: bool = world.is_inside(center) and not world.in_clutter(center) and not st.floors.has(Structure.key(dl, c.x, c.y)) and not st.stair_at(lv, c)
				if dl == 2 and not st.is_deck(1, c.x, c.y):
					ok = false
				items.append(["cell", c, ok, dl])
				if ok:
					cost += int(Catalog.STRUCT.plancher.price)
		"wall":
			var sid: String = parts[1]
			for e in _edges_line(a, b):
				var mid := Vector3(e.x + 0.5, 0, e.y) if e.z == 0 else Vector3(e.x, 0, e.y + 0.5)
				var ok: bool = world.is_inside(mid) and not st.walls.has(Structure.wkey(lv, e.x, e.y, e.z)) and not world.in_clutter(mid)
				if lv > 0:
					var c1 := Vector2i(e.x, e.y)
					var c2 := Vector2i(e.x, e.y - 1) if e.z == 0 else Vector2i(e.x - 1, e.y)
					ok = ok and (st.is_deck(lv, c1.x, c1.y) or st.is_deck(lv, c2.x, c2.y))
				if ok and _edge_blocked(lv, e):
					ok = false
				items.append(["edge", e, ok, lv])
				if ok:
					cost += int(Catalog.STRUCT[sid].price)
		"stairs":
			if World.wall_h() < 6.9:
				return {"items": [], "cost": 0, "err": "Plafond trop bas pour un escalier : il faut la double hauteur (appli Les Gros Bras)"}
			var c0 := Vector2i(int(floor(b.x)), int(floor(b.z)))
			var cells := st.stair_cells(lv, c0.x, c0.y, _stair_rot)
			var all_ok := lv < 2
			for c in cells:
				var ok: bool = _cell_ok_ground(lv, c) and not st.stair_at(lv, c) and not st.floors.has(Structure.key(lv + 1, c.x, c.y))
				ok = ok and not _cell_blocked(lv, c)
				all_ok = all_ok and ok
				items.append(["cell", c, ok, lv])
			var top: Vector2i = cells[-1] + Structure.stair_dir(_stair_rot)
			var top2: Vector2i = cells[-2] + Structure.stair_dir(_stair_rot)
			if not st.is_deck(lv + 1, top.x, top.y) or not st.is_deck(lv + 1, top2.x, top2.y):
				all_ok = false
				err = "L'escalier doit arriver sur un plancher d'étage (molette : tourner)"
			for i in items.size():
				items[i][2] = all_ok
			cost = int(Catalog.STRUCT.escalier.price) if all_ok else 0
		"erase", "move":
			pass
	return {"items": items, "cost": cost, "err": err}


func _edge_blocked(lv: int, e: Vector3i) -> bool:
	var size := Vector3(0.9, 1.4, 0.2) if e.z == 0 else Vector3(0.2, 1.4, 0.9)
	var pos := (Vector3(e.x + 0.5, 0, e.y) if e.z == 0 else Vector3(e.x, 0, e.y + 0.5)) + Vector3(0, lv * Structure.LEVEL_H + 0.9, 0)
	return _box_hits(size, pos, true)


func _cell_blocked(lv: int, c: Vector2i) -> bool:
	return _box_hits(Vector3(0.9, 1.4, 0.9), Vector3(c.x + 0.5, lv * Structure.LEVEL_H + 0.9, c.y + 0.5), true)


func _box_hits(size: Vector3, pos: Vector3, only_items: bool) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	q.shape = sh
	q.transform = Transform3D(Basis(), pos)
	q.collision_mask = Geo.LAYER_WORLD
	for h in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var col: Object = h.collider
		if not only_items or (col and col.has_meta("placeable")):
			return true
	return false


func _update_preview() -> void:
	var a := _drag_start if _dragging else _mouse_pos
	var plan := _tool_plan(a, _mouse_pos)
	var items: Array = plan.items
	var mm := _preview.multimesh
	mm.instance_count = 0
	mm.use_colors = true
	mm.instance_count = items.size()
	var any_ok := false
	for i in items.size():
		var it: Array = items[i]
		var lvy: float = it[3] * Structure.LEVEL_H
		var t := Transform3D()
		if it[0] == "cell":
			var c: Vector2i = it[1]
			t = Transform3D(Basis().scaled(Vector3(0.96, 0.06, 0.96)), Vector3(c.x + 0.5, lvy + 0.05, c.y + 0.5))
		else:
			var e: Vector3i = it[1]
			var h := 1.0 if tool == "wall:muret" else 3.0
			var sz := Vector3(1.0, h, 0.18) if e.z == 0 else Vector3(0.18, h, 1.0)
			var pos := (Vector3(e.x + 0.5, 0, e.y) if e.z == 0 else Vector3(e.x, 0, e.y + 0.5)) + Vector3(0, lvy + h * 0.5, 0)
			t = Transform3D(Basis().scaled(sz), pos)
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, Color(0.3, 1, 0.45, 0.45) if it[2] else Color(1, 0.3, 0.25, 0.45))
		any_ok = any_ok or it[2]
	if _preview.material_override == null:
		var m := _overlay(Color(1, 1, 1, 1))
		m.vertex_color_use_as_albedo = true
		_preview.material_override = m
	var parts := tool.split(":")
	var label := ""
	match parts[0]:
		"floor": label = Catalog.STRUCT[parts[1]].name
		"deck": label = "Plancher d'étage (niveau %d)" % (view_level + 1)
		"wall": label = Catalog.STRUCT[parts[1]].name
		"stairs": label = "Escalier (molette : tourner)"
		"erase": label = "Démolir / revendre : clic sur un objet, un mur, un escalier, ou glisser sur un sol"
		"move": label = "Déplacer : clic sur un objet"
	if plan.err != "":
		info = plan.err
		info_ok = false
	elif items.size() > 0:
		info = "%s — %s" % [label, Game.fmt(plan.cost)] if any_ok else "%s — emplacement impossible" % label
		info_ok = any_ok
	else:
		info = label
		info_ok = true


## Wallpaper tool: the wall under the crosshair lights up with its price.
func _update_paint() -> void:
	var fin := tool.substr(6)
	var wp: Dictionary = Catalog.WALLPAPERS[fin]
	hover_run = -1
	var cam := get_viewport().get_camera_3d()
	var mp := aim_screen()
	var q := PhysicsRayQueryParameters3D.create(cam.project_ray_origin(mp), cam.project_ray_origin(mp) + cam.project_ray_normal(mp) * 40.0, Geo.LAYER_WORLD)
	q.exclude = [world.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.collider and hit.collider.has_meta("wall_run"):
		hover_run = hit.collider.get_meta("wall_run")
	if hover_run < 0 or hover_run >= world.wall_runs.size():
		_hover_box.visible = false
		info = "%s (%s / m, ambiance %+d) — vise un mur de la salle" % [wp.name, Game.fmt(int(wp.price)), int(wp.appeal)]
		info_ok = true
		return
	var r: Dictionary = world.wall_runs[hover_run]
	var a: Vector2 = r.a
	var b: Vector2 = r.b
	var n: Vector2 = r.n
	var mid := (a + b) * 0.5 + n * 0.06
	var along_x := absf(b.x - a.x) > absf(b.y - a.y)
	_hover_box.scale = Vector3(r.length, World.wall_h(), 0.04) if along_x else Vector3(0.04, World.wall_h(), r.length)
	_hover_box.position = Vector3(mid.x, World.wall_h() * 0.5, mid.y)
	_hover_box.visible = true
	var cost := world.paint_cost(hover_run, fin)
	if cost <= 0:
		info = "Ce mur est déjà en %s" % wp.name
		info_ok = false
		_hover_box.material_override = _bad_mat
		return
	info_ok = Game.money >= cost
	_hover_box.material_override = _ok_mat if info_ok else _bad_mat
	info = "%s — mur de %.0f m — %s — ambiance %+d · clic gauche" % [wp.name, r.length, Game.fmt(cost), int(wp.appeal)]
	if not info_ok:
		info = "%s — mur de %.0f m — il te manque %s" % [wp.name, r.length, Game.fmt(cost - Game.money)]


func _apply_tool(a: Vector3, b: Vector3) -> void:
	var st := world.structure
	var parts := tool.split(":")
	if parts[0] == "paint":
		if hover_run >= 0 and world.paint_run(hover_run, parts[1]):
			changed.emit()
		else:
			Sfx.play("deny")
		return
	if parts[0] == "erase":
		_erase(a, b)
		return
	if parts[0] == "move":
		var p := _pick_placeable()
		if p:
			start_move(p)
		return
	var plan := _tool_plan(a, b)
	if plan.cost <= 0:
		Sfx.play("deny")
		return
	if not Game.spend(plan.cost, "Travaux"):
		return
	for it in plan.items:
		if not it[2]:
			continue
		match parts[0]:
			"floor":
				st.floors[Structure.key(it[3], it[1].x, it[1].y)] = parts[1]
			"deck":
				st.floors[Structure.key(it[3], it[1].x, it[1].y)] = "plancher"
			"wall":
				st.walls[Structure.wkey(it[3], it[1].x, it[1].y, it[1].z)] = parts[1]
	if parts[0] == "stairs":
		var c0 := Vector2i(int(floor(b.x)), int(floor(b.z)))
		st.stairs[Structure.key(view_level, c0.x, c0.y)] = _stair_rot
	st.rebuild()
	world.request_bake()
	world.set_view_level(world.view_level)
	Sfx.play("buy")


func _pick_placeable() -> Placeable:
	var cam := get_viewport().get_camera_3d()
	var mp := aim_screen()
	var q := PhysicsRayQueryParameters3D.create(cam.project_ray_origin(mp), cam.project_ray_origin(mp) + cam.project_ray_normal(mp) * 200.0, Geo.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and hit.collider and hit.collider.has_meta("placeable"):
		var p: Placeable = hit.collider.get_meta("placeable")
		if p.level <= view_level:
			return p
	# Flat items (rugs) have no body: closest one under the mouse.
	for p in world.placed_root.get_children():
		if p is Placeable and p.body == null and p.level == view_level and Vector2(p.global_position.x - _mouse_pos.x, p.global_position.z - _mouse_pos.z).length() < 0.8:
			return p
	return null


func _erase(a: Vector3, b: Vector3) -> void:
	var st := world.structure
	var lv := view_level
	var refund := 0.0
	if a.distance_to(b) < 0.3:
		var p := _pick_placeable()
		if p:
			if p.id == "comptoir" and world.attractions().filter(func(x: Placeable) -> bool: return x.id == "comptoir").size() <= 1:
				Game.toast.emit("Pas question de revendre le comptoir : c'est l'âme du bar !", UiTheme.BAD)
				return
			refund = p.data.price * SELL_RATIO
			if p.cash > 0:
				Game.add_money(p.cash, "Caisse récupérée")
			p.remove_from_group("placeable")
			p.queue_free()
			Game.add_money(int(refund), "Revente")
			Game.toast.emit("Revendu : %s (+%s)" % [p.data.name, Game.fmt(int(refund))], UiTheme.GOOD)
			world.request_bake()
			Sfx.play("cash")
			return
		var v := Vector2(b.x, b.z)
		for k in st.walls.keys():
			var w := Structure.parse(k)
			if w[0] != lv:
				continue
			var mid := Vector2(w[1] + 0.5, w[2]) if w[3] == 0 else Vector2(w[1], w[2] + 0.5)
			if mid.distance_to(v) < 0.4:
				refund += Catalog.STRUCT[st.walls[k]].price * SELL_RATIO
				st.walls.erase(k)
				_finish_erase(refund)
				return
		var c := Vector2i(int(floor(b.x)), int(floor(b.z)))
		for k in st.stairs.keys():
			var s := Structure.parse(k)
			if s[0] == lv and c in st.stair_cells(lv, s[1], s[2], st.stairs[k]):
				refund += Catalog.STRUCT.escalier.price * SELL_RATIO
				st.stairs.erase(k)
				_finish_erase(refund)
				return
	for c in _cells_rect(a, b):
		var k := Structure.key(lv, c.x, c.y)
		if st.floors.has(k):
			if lv > 0 and _cell_blocked(lv, c):
				continue
			refund += Catalog.STRUCT[st.floors[k]].price * SELL_RATIO
			st.floors.erase(k)
	_finish_erase(refund)


func _finish_erase(refund: float) -> void:
	if refund <= 0.0:
		Sfx.play("deny")
		return
	Game.add_money(int(refund), "Revente")
	world.structure.rebuild()
	world.request_bake()
	world.set_view_level(world.view_level)
	Sfx.play("slide")
