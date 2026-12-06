class_name Carton
extends Node3D

## A carton of 6 cans put down somewhere (the floor, the camping table…): the boss's stock
## before he has a fridge, warm cans. It does nothing by itself:
## - shut: [E] opens it, [F] picks it up (onto the others in his arms, Player carry "packs");
## - open: [E] takes a can (Player.MAX_CANS in hand at most), [F] shuts it;
## - empty: [E] picks it up, empty, to take to the bin (Placeable job "jeter").
## Saved with the layout (World.layout_data, save_all / load_all).

var drink := ""
var left := Catalog.PACK
var open := false
var size := 0.0                 # a delivery box (drink ""): its side; 0 for a carton of cans
var model: Node3D
var _open_t := 0.0


static func make(d: String, n: int, is_open: bool, box := 0.0) -> Carton:
	var c := Carton.new()
	c.drink = d
	c.left = n if Catalog.DRINKS.has(d) else 0
	c.open = is_open
	c.size = box
	c._open_t = 0.0
	c.model = box_model(d, box)
	c.add_child(c.model)
	c.refresh()
	return c


## A carton of cans of d, or (d "") an empty delivery box of side s (Parcel), flaps shut.
static func box_model(d: String, s := 0.0) -> Node3D:
	if Catalog.DRINKS.has(d):
		return Supermarche.pack_model(d, true)
	if s <= 0.0:
		s = 0.75
	var n := Node3D.new()
	n.name = "Pack"
	var tan := Geo.std(Color(0.72, 0.55, 0.36), 0.95)
	var tape := Geo.std(Color(0.85, 0.75, 0.5), 0.8)
	var inside := Geo.std(Color(0.6, 0.45, 0.28), 0.95)
	var h := s * 0.8
	var t := 0.01
	Geo.box(n, Vector3(s, t, s), Vector3(0, t * 0.5, 0), inside)
	for side: float in [-1.0, 1.0]:
		Geo.box(n, Vector3(s, h, t), Vector3(0, h * 0.5, side * (s - t) * 0.5), tan)
		Geo.box(n, Vector3(t, h, s - 2 * t), Vector3(side * (s - t) * 0.5, h * 0.5, 0), tan)
	for side: float in [-1.0, 1.0]:
		Geo.box(n, Vector3(s * 0.2, h, 0.004), Vector3(0, h * 0.5, side * (s * 0.5 + 0.003)), tape)
	for k in 2:
		var sd := -1.0 if k == 0 else 1.0
		var hinge := Node3D.new()
		hinge.name = "rabat%d" % k
		hinge.position = Vector3(0, h, sd * s * 0.5)
		n.add_child(hinge)
		Geo.box(hinge, Vector3(s - 0.004, t, s * 0.5), Vector3(0, 0, -sd * s * 0.25), tan)
	return n


func _ready() -> void:
	add_to_group("holdable")
	add_to_group("carton")
	Frigo.recount.call_deferred(get_tree())


## The cans still in it show, the others are gone (the first ones go first).
func refresh() -> void:
	var inside := model.get_node_or_null("Canettes")
	if inside == null:
		return
	for k in inside.get_child_count():
		(inside.get_child(k) as Node3D).visible = k >= Catalog.PACK - left


func _process(delta: float) -> void:
	var want := 1.0 if open else 0.0
	if _open_t != want:
		_open_t = move_toward(_open_t, want, delta * 3.0)
		Supermarche.open_pack(model, _open_t)


func hold_pos() -> Vector3:
	return global_position + Vector3(0, (size * 0.8 if size > 0.0 else Supermarche.PACK_SIZE.y) * 0.6, 0)


## Where can k (counting from the first one taken) stands in it.
func can_pos(k: int) -> Vector3:
	var inside := model.get_node_or_null("Canettes")
	if inside and k >= 0 and k < inside.get_child_count():
		return (inside.get_child(k) as Node3D).global_position
	return hold_pos()


func _name() -> String:
	return Catalog.DRINKS[drink].marque if Catalog.DRINKS.has(drink) else "livraison"


func hold_action(actor: Node) -> Dictionary:
	if not actor.has_method("carry_kind") or (actor.get("role") != null and actor.role != "patron"):
		return {}
	var kind: String = actor.carry_kind()
	var c: Dictionary = actor.carry
	var toggle := {"text": "Fermer le carton", "job": "c_fermer"} if open else {"text": "Ouvrir le carton", "job": "c_ouvrir"}
	if left <= 0 and kind == "canette" and Player.cans_of(c).any(func(h: Dictionary) -> bool: return h.drink == drink):
		if not open:
			return {"text": "Ouvrir le carton de %s pour y remettre tes canettes" % _name(), "job": "c_ouvrir", "time": 0.0}
		return {"text": "Remettre une %s dans le carton" % _name(), "job": "c_remettre", "time": 0.0, "alt": toggle}
	if left <= 0:
		if kind == "" or (kind == "carton_vide" and int(c.get("n", 1)) < 4):
			return {"text": "Prendre le carton vide (pour la poubelle)", "job": "c_vide", "time": 0.0, "alt": toggle}
		return {"text": "Carton vide : il va à la poubelle", "job": "hint", "time": 1.0, "alt": toggle}
	if kind == "" or kind == "canette":
		var held: Array = Player.cans_of(c)
		if not open:
			var a := {"text": "Ouvrir le carton de %s (%d canettes)" % [_name(), left], "job": "c_ouvrir", "time": 0.0}
			if kind == "":
				a["alt"] = {"text": "Porter le carton", "job": "c_porter"}
			return a
		# One of his in hand and room in the carton: [F] puts it back ([E] when his hands are full).
		var back := {"text": "Remettre une %s dans le carton" % _name(), "job": "c_remettre", "time": 0.0}
		var can_back := left < Catalog.PACK and held.any(func(h: Dictionary) -> bool: return h.drink == drink)
		if held.size() < Player.MAX_CANS:
			var more := " · %d en main" % held.size() if held.size() > 0 else ""
			return {"text": "Prendre une %s (tiède, %d dans le carton)%s" % [_name(), left, more], "job": "c_canette", "time": 0.0, "alt": back if can_back else toggle}
		if can_back:
			back["alt"] = toggle
			return back
		return {"text": "Tu as déjà %d canettes en main" % held.size(), "job": "hint", "time": 1.0, "alt": toggle}
	if kind == "packs":
		if Supermarche.packs_in(c) >= Supermarche.MAX_PACKS:
			return {"text": "Tu ne peux pas porter plus de %d cartons" % Supermarche.MAX_PACKS, "job": "hint", "time": 1.0, "alt": toggle}
		if (left < Catalog.PACK or open) and c.has("entame"):
			return {"text": "Tu portes déjà un carton entamé", "job": "hint", "time": 1.0, "alt": toggle}
		return {"text": "Empiler le carton de %s" % _name(), "job": "c_porter", "time": 0.0, "alt": toggle}
	return {"text": "Carton de %s (%d canettes)" % [_name(), left], "job": "hint", "time": 1.0, "alt": toggle}


func hold_done(actor: Node, a: Dictionary) -> void:
	match a.job:
		"c_ouvrir":
			open = true
			Sfx.play_at("paper", global_position, 1.3, -8.0)
			if Game.tutorial_step == 1:
				Game.tutorial_step = 2
		"c_fermer":
			open = false
			Sfx.play_at("paper", global_position, 0.9, -10.0)
		"c_canette":
			if left <= 0 or not open:
				return
			var at := can_pos(Catalog.PACK - left)
			left -= 1
			refresh()
			actor.add_can({"drink": drink, "cold": 0.0}, at)
			Sfx.play_at("click", at, 1.4, -10.0)
		"c_remettre":
			var held: Array = Player.cans_of(actor.carry)
			for i in range(held.size() - 1, -1, -1):
				if held[i].drink == drink:
					actor.pop_can(int(held[i].get("id", -1)))
					left += 1
					var inside := model.get_node("Canettes")
					var node := inside.get_child(Catalog.PACK - left) as Node3D
					refresh()
					actor.land_on(node)
					break
		"c_porter":
			var c: Dictionary = actor.carry if actor.carry_kind() == "packs" else {"kind": "packs", "items": {}, "due": {}}
			c = c.duplicate(true)
			var items: Dictionary = c.get("items", {})
			items[drink] = int(items.get(drink, 0)) + 1
			c["items"] = items
			if not c.has("due"):
				c["due"] = {}
			if left < Catalog.PACK or open:
				c["entame"] = {"drink": drink, "left": left, "open": open}
			actor.carry = c
			actor.take_from(global_position + Vector3(0, 0.15, 0))
			_gone()
		"c_vide":
			var c: Dictionary = actor.carry
			var drinks: Array = c.get("drinks", []).duplicate() if actor.carry_kind() == "carton_vide" else []
			drinks.append(drink)
			actor.carry = {"kind": "carton_vide", "n": drinks.size(), "drinks": drinks}
			actor.take_from(global_position + Vector3(0, 0.15, 0))
			_gone()
	Frigo.recount(get_tree())


func _gone() -> void:
	remove_from_group("holdable")
	remove_from_group("carton")
	Sfx.play_at("thud", global_position, 1.6, -12.0)
	queue_free()


# ---------------------------------------------------------------- save

static func save_all(w: Node) -> Array:
	var out: Array = []
	for c in w.get_tree().get_nodes_in_group("carton"):
		if c.is_queued_for_deletion():
			continue
		var p: Vector3 = c.global_position
		out.append({"d": c.drink, "n": c.left, "o": c.open, "s": c.size, "x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.01), "r": snappedf(c.rotation.y, 0.01)})
	return out


## The cartons put down, as saved. An old save (no "cartons", cans in the old cooler behind the
## bar): those cans come back as cartons on the floor by the bar.
static func load_all(w: Node, arr, bar_at: Vector3) -> void:
	if arr == null:
		var k := 0
		for d in Game.cans.keys():
			var n := int(Game.cans[d])
			while n > 0 and Catalog.DRINKS.has(d):
				var c := Carton.make(d, mini(n, Catalog.PACK), n < Catalog.PACK)
				w.add_child(c)
				c.global_position = bar_at + Vector3(-1.2 - (k / 3) * 0.7, 0.0, -1.0 + (k % 3) * 0.5)
				n -= Catalog.PACK
				k += 1
		return
	for e in arr:
		if str(e.d) != "" and not Catalog.DRINKS.has(str(e.d)):
			continue
		var c := Carton.make(str(e.d), int(e.n), bool(e.o), float(e.get("s", 0.0)))
		w.add_child(c)
		c.global_position = Vector3(float(e.x), float(e.y), float(e.z))
		c.rotation.y = float(e.r)
