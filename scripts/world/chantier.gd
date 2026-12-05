class_name Chantier
extends Node3D

## Laying floors and wallpaper by hand (replaces the old [B] build bar): with a box of tiles
## or rolls of wallpaper in his arms (Player.carry kind "carrelage" / "papier", from a
## Matériel > Déco parcel), the boss aims at the floor or a wall of the room and [E]: a square
## metre of floor, or the wall in front of him as far as his rolls go. The player's focus is
## this node while he carries such a box (Player._update_focus).

const FLOOR_TIME := 0.55
const WALL_TIME := 1.1

var world: World
var cell := Vector2i(-999, -999)
var run := -1
var _box: MeshInstance3D
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D


func _init(w: World) -> void:
	world = w
	_ok_mat = _mat(Color(0.4, 1.0, 0.5, 0.28))
	_bad_mat = _mat(Color(1.0, 0.35, 0.3, 0.28))
	_box = MeshInstance3D.new()
	_box.mesh = BoxMesh.new()
	(_box.mesh as BoxMesh).size = Vector3.ONE
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box.visible = false
	add_child(_box)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	return m


## What he aims at with his box: a floor cell or a wall run. False: nothing to work on.
func aim(p: Player) -> bool:
	var c: Dictionary = p.carry
	var o := p.aim_origin()
	var q := PhysicsRayQueryParameters3D.create(o, o + p.aim_dir() * 4.5, Geo.LAYER_WORLD)
	q.exclude = [p.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	cell = Vector2i(-999, -999)
	run = -1
	_box.visible = false
	if hit.is_empty():
		return false
	if c.kind == "carrelage":
		var at: Vector3 = hit.position
		if (hit.normal as Vector3).y < 0.7 or at.y > 0.4:
			return false
		var cc := Vector2i(int(floor(at.x)), int(floor(at.z)))
		var center := Vector3(cc.x + 0.5, 0, cc.y + 0.5)
		if not world.is_inside(center) or world.in_clutter(center):
			return false
		cell = cc
		_box.scale = Vector3(1.0, 0.04, 1.0)
		_box.global_position = center + Vector3(0, 0.03, 0)
		_box.material_override = _ok_mat
		_box.visible = _floor_at(cell) != str(c.fin)
		return true
	if hit.collider and hit.collider.has_meta("wall_run"):
		run = int(hit.collider.get_meta("wall_run"))
		if run < 0 or run >= world.wall_runs.size():
			run = -1
			return false
		var r: Dictionary = world.wall_runs[run]
		var a: Vector2 = r.a
		var b: Vector2 = r.b
		var n: Vector2 = r.n
		var mid := (a + b) * 0.5 + n * 0.06
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var h := World.wall_h()
		_box.scale = Vector3(r.length, h, 0.04) if along_x else Vector3(0.04, h, r.length)
		_box.global_position = Vector3(mid.x, h * 0.5, mid.y)
		_box.material_override = _ok_mat
		_box.visible = _todo(run, str(c.fin)) > 0
		return true
	return false


func hide_aim() -> void:
	_box.visible = false


func _floor_at(c: Vector2i) -> String:
	return str(world.structure.floors.get(Structure.key(0, c.x, c.y), ""))


## The wall keys of run r not yet in fin.
func _todo(r: int, fin: String) -> int:
	var keys: Array = world.wall_runs[r].keys
	return keys.filter(func(k: String) -> bool: return Game.wall_finish.get(k, "decrepi") != fin).size()


func hold_pos() -> Vector3:
	return _box.global_position


func hold_action(actor: Node) -> Dictionary:
	var c: Dictionary = actor.get("carry")
	if c == null or c.get("kind", "") not in ["carrelage", "papier"]:
		return {}
	var fin := str(c.fin)
	var left := int(c.get("left", 0))
	if c.kind == "carrelage":
		if cell.x == -999:
			return {}
		var name: String = Catalog.STRUCT[fin].name
		if _floor_at(cell) == fin:
			return {"text": "Déjà en %s ici (%d m² dans le carton)" % [name.to_lower(), left], "time": 1.0, "job": "hint"}
		return {"text": "Poser le %s (%d m² dans le carton)" % [name.to_lower(), left], "time": FLOOR_TIME, "job": "chantier", "verb": "Carrelage"}
	if run < 0:
		return {}
	var wname: String = Catalog.WALLPAPERS[fin].name
	var todo := _todo(run, fin)
	if todo <= 0:
		return {"text": "Ce mur est déjà en %s" % wname.to_lower(), "time": 1.0, "job": "hint"}
	var metres := todo * World.CELL
	var line := "Tapisser ce mur en %s (%.1f m, il te reste %.1f m de rouleau)" % [wname.to_lower(), metres, left * World.CELL]
	return {"text": line.replace(".", ","), "time": WALL_TIME, "job": "chantier", "verb": "Papier peint"}


func hold_done(actor: Node, _a: Dictionary) -> void:
	var c: Dictionary = (actor.carry as Dictionary).duplicate()
	var fin := str(c.fin)
	var left := int(c.get("left", 0))
	if c.kind == "carrelage":
		if cell.x == -999 or _floor_at(cell) == fin:
			return
		world.structure.floors[Structure.key(0, cell.x, cell.y)] = fin
		world.structure.rebuild()
		world.set_view_level(world.view_level)
		left -= 1
		Sfx.play_at("floor", _box.global_position, randf_range(0.9, 1.1))
	else:
		if run < 0:
			return
		# As far as the rolls go: the wall keys in order, in half-metre strips.
		var keys: Array = world.wall_runs[run].keys
		for k: String in keys:
			if left <= 0:
				break
			if Game.wall_finish.get(k, "decrepi") != fin:
				Game.wall_finish[k] = fin
				left -= 1
		world.rebuild_zone_walls()
		Sfx.play("brush", 1.0)
		Sfx.arpeggio([0, 4, 7], 0.05)
	if left <= 0:
		actor.carry = {}
		Game.toast.emit("Carton vide" if c.kind == "carrelage" else "Plus de rouleau", UiTheme.GOLD)
	else:
		c["left"] = left
		actor.carry = c
