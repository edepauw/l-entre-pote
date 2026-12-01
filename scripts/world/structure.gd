class_name Structure
extends Node3D

## Grid-built structure: floor tiles, walls, low walls, stairs and mezzanine decks.
## Cell (x, z) spans [x, x+1] × [z, z+1]. Wall edge d=0 lies on line z (from x to x+1),
## d=1 lies on line x (from z to z+1).

signal changed

const LEVEL_H := 3.4
const WALL_H := 3.0
const LOW_H := 1.0
const STAIR_LEN := 4

var floors := {}   # "lv,x,z" -> struct id
var walls := {}    # "lv,x,z,d" -> struct id
var stairs := {}   # "lv,x,z" -> rot (0: monte vers -Z, 1: vers +X, 2: vers +Z, 3: vers -X)
var levels: Array[Node3D] = []


func _ready() -> void:
	for i in 3:
		var n := Node3D.new()
		n.name = "Niveau%d" % i
		add_child(n)
		levels.append(n)


static func key(lv: int, x: int, z: int) -> String:
	return "%d,%d,%d" % [lv, x, z]


static func wkey(lv: int, x: int, z: int, d: int) -> String:
	return "%d,%d,%d,%d" % [lv, x, z, d]


static func parse(k: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for s in k.split(","):
		out.append(int(s))
	return out


func is_deck(lv: int, x: int, z: int) -> bool:
	return lv > 0 and floors.has(key(lv, x, z))


static func stair_dir(rot: int) -> Vector2i:
	return [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][rot % 4]


static func stair_side(rot: int) -> Vector2i:
	var d := stair_dir(rot)
	return Vector2i(-d.y, d.x)


## Two cells wide, four long. The last two cells are the top row.
func stair_cells(lv: int, x: int, z: int, rot: int) -> Array:
	var d := stair_dir(rot)
	var side := stair_side(rot)
	var out := []
	for i in STAIR_LEN:
		out.append(Vector2i(x, z) + d * i)
		out.append(Vector2i(x, z) + d * i + side)
	return out


## Cell occupied by any stair on that level?
func stair_at(lv: int, c: Vector2i) -> bool:
	for k in stairs:
		var p := parse(k)
		if p[0] == lv and c in stair_cells(p[0], p[1], p[2], stairs[k]):
			return true
	return false


func rebuild() -> void:
	for l in levels:
		for c in l.get_children():
			c.queue_free()
	var carre := {}
	for k in floors:
		var p := parse(k)
		_floor_tile(p[0], p[1], p[2], floors[k])
	for k in walls:
		var p := parse(k)
		_wall(p[0], p[1], p[2], p[3], walls[k])
	for k in stairs:
		var p := parse(k)
		_stair(p[0], p[1], p[2], stairs[k])
	_railings_and_pillars()
	changed.emit()


func _floor_tile(lv: int, x: int, z: int, sid: String) -> void:
	var s: Dictionary = Catalog.STRUCT[sid]
	var c: Color = s.color
	if s.has("color2") and (x + z) % 2 != 0:
		c = s.color2
	if sid == "sol_moquette" and (x * 7 + z * 3) % 5 == 0:
		c = s.color2
	var parent := levels[lv]
	var mat: Material = Geo.std(c, 0.55)
	if s.has("surf"):
		mat = Geo.surf_from("f_" + sid, s.surf)
	match sid:
		"sol_carrelage": mat = Geo.surf("carrelage")
		"sol_parquet", "plancher": mat = Geo.surf("parquet")
		"sol_beton": mat = Geo.surf("beton")
	if lv == 0:
		var mi := Geo.box(parent, Vector3(1.0, 0.03, 1.0), Vector3(x + 0.5, 0.015, z + 0.5), mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var y := lv * LEVEL_H
	var top := Geo.box(parent, Vector3(1.0, 0.06, 1.0), Vector3(x + 0.5, y - 0.03, z + 0.5), mat)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var under := Geo.box(parent, Vector3(1.0, 0.2, 1.0), Vector3(x + 0.5, y - 0.16, z + 0.5), Geo.std(Color(0.3, 0.3, 0.33), 0.6, 0.3))
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_collider(parent, Vector3(1.0, 0.26, 1.0), Vector3(x + 0.5, y - 0.13, z + 0.5))


func _wall(lv: int, x: int, z: int, d: int, sid: String) -> void:
	var s: Dictionary = Catalog.STRUCT[sid]
	var h := LOW_H if s.kind == "low_wall" else WALL_H
	var y := lv * LEVEL_H
	var size := Vector3(1.0 + 0.15, h, 0.15) if d == 0 else Vector3(0.15, h, 1.0 + 0.15)
	var pos := Vector3(x + 0.5, y + h * 0.5, z) if d == 0 else Vector3(x, y + h * 0.5, z + 0.5)
	var wmat: Material = Geo.surf("brique") if sid == "mur" else (Geo.surf("platre") if sid == "mur_blanc" else Geo.surf("bois"))
	var mi := Geo.box(levels[lv], size, pos, wmat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if s.kind == "low_wall":
		Geo.box(mi, Vector3(size.x + 0.06, 0.06, size.z + 0.06), Vector3(0, h * 0.5 + 0.03, 0), Geo.std(Color(0.5, 0.36, 0.22)))
	else:
		mi.add_to_group("cutwall")
		mi.set_meta("full_h", h)
		mi.set_meta("base_y", y)
	_collider(levels[lv], size, pos)


func _stair(lv: int, x: int, z: int, rot: int) -> void:
	var holder := Node3D.new()
	var d := stair_dir(rot)
	var side := stair_side(rot)
	var start := Vector3(x + 0.5, lv * LEVEL_H, z + 0.5) - Vector3(d.x, 0, d.y) * 0.5 + Vector3(side.x, 0, side.y) * 0.5
	holder.position = start
	holder.rotation.y = [0.0, -PI / 2, PI, PI / 2][rot % 4]
	levels[lv].add_child(holder)
	var wood := Geo.surf("bois")
	var steps := 14
	var run := float(STAIR_LEN) / steps
	var rise := LEVEL_H / steps
	for i in steps:
		var st := Geo.box(holder, Vector3(1.96, rise, run + 0.02), Vector3(0, rise * (i + 0.5), -run * (i + 0.5)), wood)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var metal := Geo.std(Color(0.2, 0.2, 0.22), 0.4, 0.6)
	for sx in [-1.0, 1.0]:
		var rail := Geo.box(holder, Vector3(0.05, 0.05, sqrt(STAIR_LEN * STAIR_LEN + LEVEL_H * LEVEL_H)), Vector3(sx, LEVEL_H * 0.5 + 0.9, -STAIR_LEN * 0.5), metal)
		rail.rotation.x = atan2(LEVEL_H, STAIR_LEN)
	# Smooth ramp collider, walkable for players and the navmesh.
	var body := StaticBody3D.new()
	body.collision_layer = Geo.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	var len := sqrt(STAIR_LEN * STAIR_LEN + LEVEL_H * LEVEL_H)
	sh.size = Vector3(1.96, 0.1, len)
	cs.shape = sh
	cs.position = Vector3(0, LEVEL_H * 0.5 - 0.05, -STAIR_LEN * 0.5)
	cs.rotation.x = atan2(LEVEL_H, STAIR_LEN)
	body.add_child(cs)
	holder.add_child(body)


func _railings_and_pillars() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.85, 0.95, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	var metal := Geo.std(Color(0.22, 0.22, 0.25), 0.4, 0.6)
	var tops := {}
	for k in stairs:
		var p := parse(k)
		var cells := stair_cells(p[0], p[1], p[2], stairs[k])
		var d := stair_dir(stairs[k])
		for last: Vector2i in [cells[-1], cells[-2]]:
			tops[Vector3i(last.x, p[0] + 1, last.y)] = d
	for k in floors:
		var p := parse(k)
		var lv := p[0]
		if lv == 0:
			continue
		var x := p[1]
		var z := p[2]
		var y := lv * LEVEL_H
		for dir in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			if is_deck(lv, x + dir.x, z + dir.y):
				continue
			# Opening where a stair arrives: the stair's last cell is the neighbour.
			var nb := Vector3i(x + dir.x, lv, z + dir.y)
			if tops.has(nb) and tops[nb] == -dir:
				continue
			var d := 0 if dir.y != 0 else 1
			var ex := x + (1 if dir.x > 0 else 0)
			var ez := z + (1 if dir.y > 0 else 0)
			if walls.has(wkey(lv, ex if d == 1 else x, ez if d == 0 else z, d)):
				continue
			var size := Vector3(1.0, 1.0, 0.05) if d == 0 else Vector3(0.05, 1.0, 1.0)
			var pos := Vector3(x + 0.5, y + 0.5, ez) if d == 0 else Vector3(ex, y + 0.5, z + 0.5)
			var g := Geo.box(levels[lv], size, pos, glass)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Geo.box(levels[lv], Vector3(size.x + 0.04, 0.06, size.z + 0.04), pos + Vector3(0, 0.52, 0), metal)
			_collider(levels[lv], Vector3(size.x, 1.1, size.z), pos + Vector3(0, 0.05, 0))
		var corner := not is_deck(lv, x - 1, z) and not is_deck(lv, x, z - 1)
		if (x % 4 == 0 and z % 4 == 0) or corner:
			var pil := Geo.box(levels[0], Vector3(0.22, y - 0.25, 0.22), Vector3(x + 0.12, (y - 0.25) * 0.5, z + 0.12), metal)
			pil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_collider(levels[0], Vector3(0.22, 2.4, 0.22), Vector3(x + 0.12, 1.2, z + 0.12))


func _collider(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Geo.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)


## Show only levels up to `lv` (upper floors hidden so the camera can see below).
func show_up_to(lv: int) -> void:
	for i in levels.size():
		levels[i].visible = i <= lv


func save_data() -> Dictionary:
	return {"floors": floors, "walls": walls, "stairs": stairs}


func load_data(d: Dictionary) -> void:
	floors = d.get("floors", {})
	walls = d.get("walls", {})
	stairs = {}
	var st: Dictionary = d.get("stairs", {})
	for k in st:
		stairs[k] = int(st[k])
	rebuild()
