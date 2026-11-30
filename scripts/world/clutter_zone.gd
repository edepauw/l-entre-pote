class_name ClutterZone
extends Node3D

## A corner of the hangar buried under pallets, boxes and tarps. Pay and hold to clear it.

signal cleared(zone: ClutterZone)

var zid := ""
var zname := ""
var rect := Rect2()
var cost := 0
var _junk: Array[Node3D] = []
var _sign: Node3D
var _blocker: StaticBody3D


static func create(z: Dictionary) -> ClutterZone:
	var c := ClutterZone.new()
	c.zid = z.id
	c.zname = z.name
	c.rect = z.rect
	c.cost = z.cost
	c._build()
	return c


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(zid)
	var wood := Geo.std(Color(0.6, 0.45, 0.28))
	var tarp := [Geo.std(Color(0.32, 0.4, 0.48), 0.95), Geo.std(Color(0.4, 0.42, 0.34), 0.95), Geo.std(Color(0.45, 0.36, 0.3), 0.95)]
	var n := int(rect.get_area() / 4.0)
	for i in n:
		var p := Vector3(rng.randf_range(rect.position.x + 0.6, rect.end.x - 0.6), 0, rng.randf_range(rect.position.y + 0.6, rect.end.y - 0.6))
		var holder := Node3D.new()
		holder.position = p
		holder.rotation.y = rng.randf() * TAU
		add_child(holder)
		match rng.randi() % 4:
			0:
				for k in rng.randi_range(1, 4):
					Geo.box(holder, Vector3(1.2, 0.14, 1.0), Vector3(0, 0.07 + k * 0.15, 0), wood)
			1:
				var h := 0.0
				for k in rng.randi_range(1, 3):
					var s := rng.randf_range(0.5, 0.9)
					var b := Geo.box(holder, Vector3(s, s * 0.8, s), Vector3(rng.randf_range(-0.1, 0.1), h + s * 0.4, 0), Geo.std(Color(0.7, 0.53, 0.34).darkened(rng.randf() * 0.2)))
					b.rotation.y = rng.randf_range(-0.3, 0.3)
					h += s * 0.8
			2:
				var t := Geo.box(holder, Vector3(1.6, rng.randf_range(0.6, 1.3), 1.3), Vector3(0, 0.45, 0), tarp[rng.randi() % 3])
				t.scale = Vector3(1, 1, 1)
			3:
				Geo.cyl(holder, 0.32, 0.9, Vector3(0, 0.45, 0), Geo.std(Color(0.38, 0.42, 0.42), 0.7, 0.4))
				Geo.cyl(holder, 0.32, 0.9, Vector3(0.68, 0.45, 0.1), Geo.std(Color(0.5, 0.3, 0.22), 0.7, 0.4))
		_junk.append(holder)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_blocker = StaticBody3D.new()
	_blocker.collision_layer = Geo.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(rect.size.x, 1.6, rect.size.y)
	cs.shape = sh
	_blocker.position = Vector3(rect.get_center().x, 0.8, rect.get_center().y)
	_blocker.add_child(cs)
	_blocker.add_to_group("clutter_blocker")
	add_child(_blocker)
	_sign = Node3D.new()
	add_child(_sign)
	_place_sign()
	add_to_group("holdable")
	add_to_group("clutter")


func _place_sign() -> void:
	# Sign on the side of the zone that faces the open area (south or west).
	var p := Vector3(rect.get_center().x, 0, rect.end.y + 0.35)
	if rect.position.y > -3.0:
		p = Vector3(rect.position.x - 0.35, 0, rect.get_center().y)
		_sign.rotation.y = -PI / 2
	_sign.position = p
	Geo.cyl(_sign, 0.04, 1.4, Vector3(0, 0.7, 0), Geo.std(Color(0.3, 0.3, 0.32)))
	Geo.box(_sign, Vector3(1.6, 0.8, 0.05), Vector3(0, 1.5, 0), Geo.std(Color(0.95, 0.8, 0.2)))
	var l := Geo.label(_sign, "%s\nDéblayer : %s" % [zname, Game.fmt(cost)], Vector3(0, 1.5, 0.03), 40, Color(0.15, 0.1, 0.05), 0.0, 0)
	l.pixel_size = 0.0045


func sign_pos() -> Vector3:
	return _sign.global_position


func hold_action(actor: Node) -> Dictionary:
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	if role != "patron":
		return {}
	return {"text": "Déblayer « %s » (%s)" % [zname, Game.fmt(cost)], "time": 1.8, "job": "clutter", "verb": "Déblayage", "pos": sign_pos()}


func hold_done(_actor: Node, _action: Dictionary) -> void:
	if not Game.spend(cost):
		Sfx.play("deny")
		return
	clear(true)


func clear(animated: bool) -> void:
	remove_from_group("holdable")
	remove_from_group("clutter")
	if not Game.zones_cleared.has(zid):
		Game.zones_cleared.append(zid)
	_blocker.queue_free()
	if not animated:
		queue_free()
		cleared.emit(self)
		return
	Sfx.arpeggio([0, 2, 4, 7], 0.06)
	var i := 0
	for j in _junk:
		var tw := create_tween()
		tw.tween_interval(i * 0.025)
		tw.tween_property(j, "position", j.position + Vector3(randf_range(-2, 2), 5.0, randf_range(-2, 2)), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(j, "scale", Vector3.ONE * 0.01, 0.5)
		i += 1
	_sign.queue_free()
	get_tree().create_timer(0.6 + i * 0.025).timeout.connect(func() -> void:
		cleared.emit(self)
		queue_free())
