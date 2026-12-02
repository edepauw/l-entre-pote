class_name DirtyGlass
extends Node3D

## An empty glass a client put down: on a table or the zinc when one is close, on the
## floor otherwise. The boss (or Serge) picks it up and brings it to the sink.

var glass: Glass


## Puts an empty glass down near `hand`, on the closest surface around `feet`.
static func put_down(world: World, hand: Vector3, feet: Vector3) -> DirtyGlass:
	var dg := DirtyGlass.new()
	var pos := Vector3(feet.x, feet.y, feet.z) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	var best := 1.6
	for p in world.placed_root.get_children():
		if not (p is Placeable) or not (p.id in ["table", "comptoir", "tabouret", "mange_debout"]):
			continue
		var top: float = p.global_position.y + (1.07 if p.id == "comptoir" else p.height)
		var local: Vector3 = p.to_local(hand)
		var half: Vector2 = p.size * 0.5 - Vector2(0.12, 0.12)
		local.x = clampf(local.x, -half.x, half.x)
		local.z = clampf(local.z, -half.y, half.y)
		if p.id == "comptoir":
			local.z = clampf(local.z, 0.15, 0.4)   # client side of the zinc
		var on: Vector3 = p.to_global(local)
		var d := Vector2(on.x - feet.x, on.z - feet.z).length()
		if d < best:
			best = d
			pos = Vector3(on.x, top, on.z)
	# Never on top of another glass: step aside until there is room.
	var others: Array = world.get_tree().get_nodes_in_group("dirty_glass")
	for k in 12:
		var clash := false
		for o in others:
			if Vector2(o.position.x - pos.x, o.position.z - pos.z).length() < 0.15 and absf(o.position.y - pos.y) < 0.3:
				clash = true
				break
		if not clash:
			break
		var a := k * 2.4
		pos += Vector3(cos(a), 0, sin(a)) * 0.13
	dg.position = pos
	world.mess_root.add_child(dg)
	return dg


func _ready() -> void:
	glass = Glass.make(false)
	glass.scale = Vector3.ONE * 1.3
	glass.set_dirty()
	glass.rotation.y = randf() * TAU
	add_child(glass)
	# Only in "dirty_glass": the boss must aim at each glass, not vaguely at the table.
	add_to_group("dirty_glass")


func hold_action(actor: Node) -> Dictionary:
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	if role == "menage":
		return {"text": "Ramasser le verre", "time": 0.6, "job": "glass", "verb": "Ramassage"}
	if not actor.has_method("take_dirty_glass"):
		return {}
	if actor.carry_kind() == "fut":
		return {"text": "Verre sale (tu portes un fût)", "time": 1.0, "job": "hint"}
	if int(actor.carry.get("verres", 0)) >= actor.MAX_GLASSES:
		return {"text": "Les mains pleines : va laver les verres à la plonge", "time": 1.0, "job": "hint"}
	return {"text": "Ramasser le verre sale", "time": 0.25, "job": "glass", "verb": "Ramassage"}


func hold_done(actor: Node, _a: Dictionary) -> void:
	if actor.has_method("take_dirty_glass"):
		if not actor.take_dirty_glass():
			return
	else:
		# Serge washes as he goes.
		Game.glasses_clean += 1
		var bar := Bar.of(actor.world)
		if bar:
			bar.refresh()
	Sfx.play_at("click", global_position, 1.9, -6.0)
	queue_free()


func hold_pos() -> Vector3:
	return global_position + Vector3(0, 0.1, 0)
