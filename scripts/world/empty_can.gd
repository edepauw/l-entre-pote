class_name EmptyCan
extends Node3D

## An empty can a client let go of: the real can, fallen from his hand (or put down, or
## thrown), lying where it ends up, whole. It weighs on the mood around it (group "mess" on
## its body) until the boss picks it up ([E], Player.MAX_CANS in his hands) and takes it to
## the bin (Placeable "jeter"), or the cleaner does. Saved with the layout (World.layout_data).

var can: Chope


## The can g, let go of (empty): it stays what it is, a can in the room, to pick up.
static func adopt(w: World, g: Chope) -> EmptyCan:
	if g == null or not is_instance_valid(g.rb):
		return null
	var rb := g.rb
	if rb.get_parent() != w.mess_root:
		if rb.get_parent():
			rb.reparent(w.mess_root)
		else:
			w.mess_root.add_child(rb)
	g.set_fill(0.0)
	rb.freeze = false
	rb.collision_layer = Chope.LAYER_GLASS
	rb.collision_mask = 1
	rb.add_to_group("mess")
	var e := EmptyCan.new()
	e.name = "Vide"
	e.can = g
	rb.add_child(e)
	rb.set_meta("empty_can", e)
	return e


## An empty can of d lying at `at` (a save, an old crushed can), or flying off at v.
static func spawn(w: World, d: String, at: Vector3, v := Vector3.ZERO) -> EmptyCan:
	var g := Chope.make_can(w.mess_root)
	if not Catalog.DRINKS.has(d):
		d = Catalog.DRINKS.keys()[randi() % Catalog.DRINKS.size()]
	g.set_drink(d)
	g.rb.global_position = at + Vector3(0, Chope.CAN_R + 0.01, 0) if v == Vector3.ZERO else at
	if v == Vector3.ZERO:
		# Lying on its side, the way a can ends up.
		g.rb.rotation = Vector3(PI * 0.5, randf() * TAU, 0.0)
	g.rb.linear_velocity = v
	g.rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)) if v != Vector3.ZERO else Vector3.ZERO
	return adopt(w, g)


func _ready() -> void:
	add_to_group("holdable")
	add_to_group("empty_can")


func drink() -> String:
	return can.drink if can else ""


func hold_pos() -> Vector3:
	return (get_parent() as Node3D).global_position


func hold_action(actor: Node) -> Dictionary:
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	if role == "menage":
		return {"text": "Ramasser la canette vide", "time": 0.5, "job": "vide", "verb": "Ramassage"}
	if role != "patron" or not actor.has_method("take_empty_can"):
		return {}
	var kind: String = actor.carry_kind()
	if kind == "vides":
		var n: int = (actor.carry.get("drinks", []) as Array).size()
		if n >= Player.MAX_CANS:
			return {"text": "Les mains pleines de canettes vides : à la poubelle", "time": 1.0, "job": "hint"}
		return {"text": "Ramasser la canette vide (%d en main)" % n, "time": 0.0, "job": "vide"}
	if kind != "":
		return {"text": "Canette vide (les mains prises)", "time": 1.0, "job": "hint"}
	return {"text": "Ramasser la canette vide", "time": 0.0, "job": "vide"}


func hold_done(actor: Node, _a: Dictionary) -> void:
	var rb := get_parent() as Node3D
	if actor.has_method("take_empty_can"):
		if not actor.take_empty_can(drink(), rb.global_position):
			return
	Game.tonight.cleaned += 1
	Sfx.play_at("click", rb.global_position, 1.6, -8.0)
	rb.remove_from_group("mess")
	remove_from_group("holdable")
	rb.queue_free()


# ---------------------------------------------------------------- save

static func save_all(w: World) -> Array:
	var out := []
	for rb in w.mess_root.get_children():
		if rb.has_meta("empty_can") and not rb.is_queued_for_deletion():
			var p: Vector3 = rb.global_position
			out.append({"d": (rb.get_meta("empty_can") as EmptyCan).drink(), "x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.01)})
	return out


static func load_all(w: World, arr: Array) -> void:
	for e in arr:
		spawn(w, str(e.get("d", "")), Vector3(float(e.x), float(e.y) - Chope.CAN_R - 0.01, float(e.z)))
