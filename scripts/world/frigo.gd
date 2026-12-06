class_name Frigo
extends Node3D

## A fridge for the cans, bought on the phone (Matériel > Neuf > Petit frigo / Grand frigo) and
## delivered like any furniture: the little glass-door one (models/bar/frigo.glb) or the big
## chest with its glass lid (models/bar/grand_frigo.glb, the user's model,
## tools/blender/grand_frigo.py).
## - the boss opens and shuts it himself: [E] opens, [F] shuts; it stays as he left it;
## - open, [E] takes a can out (Player.MAX_CANS in hand at most), puts one back when his hands
##   are full, or empties the carton in his arms into it, one can after the other;
## - shut, it chills what is in it: every can has a coldness (0 warm, 1 icy) that rises to the
##   fridge's best while the door is shut, and falls slowly out of it (or with the door left
##   open). A cold can served earns a tip (Player._fresh_tip).
## Game.cans counts every can the bar has: in the fridges and in the cartons put down (recount).

const SPECS := {
	"petit": {"model": "bar/frigo", "door": "porte", "best": 0.7, "chill": 90.0, "name": "petit frigo"},
	"grand": {"model": "bar/grand_frigo", "door": "couvercle", "best": 1.0, "chill": 50.0, "name": "grand frigo"},
}
const WARM_TIME := 300.0        # s for an icy can to get warm out of the cold
const UNPACK_EVERY := 0.17      # s between two cans out of the carton
const COLD := 0.45              # "fraîche" from here (tip +1)
const ICY := 0.85               # "glacée" from here (tip +2)

var kind := "petit"
var spec := {}
var cans: Array = []            # per slot: {} empty, or {"drink", "cold"}
var open := false
var _door: Node3D
var _door_t := 0.0
var _shelf: Node3D
var _unpacker: Node
var _unpack_t := 0.0
var _flying: Array = []         # {slot, from, t, node}
var _live := false              # false for a build-mode ghost
var placeable: Node3D           # the piece of furniture it is (what the boss aims at)


static func make(parent: Node3D, k: String) -> Frigo:
	var f := Frigo.new()
	f.name = "Frigo"
	f.kind = k
	parent.add_child(f)
	f._build()
	return f


func _build() -> void:
	spec = SPECS[kind]
	var model := Props.blend(spec.model)
	add_child(model)
	_door = model.find_child(spec.door, true, false) as Node3D
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 1.0, 0.0) if kind == "petit" else Vector3(0, 0.6, 0)
	lamp.light_color = Color(0.85, 0.93, 1.0)
	lamp.light_energy = 0.6
	lamp.omni_range = 1.1
	add_child(lamp)
	_shelf = Node3D.new()
	add_child(_shelf)
	cans.resize(cap())
	for i in cans.size():
		cans[i] = {}


func _ready() -> void:
	var p := get_parent()
	while p and not (p is Placeable):
		p = p.get_parent()
	_live = p != null
	placeable = p
	if _live:
		add_to_group("frigo")


func cap() -> int:
	return 24 if kind == "petit" else 48


func display_name() -> String:
	return spec.name


## Where can slot k stands. The little one: three levels of 4 x 2, the top shelf and the front
## row first. The big chest: two layers of 8 x 3 on its floor, the bottom layer first.
func slot_pos(k: int) -> Vector3:
	if kind == "petit":
		var level := 2 - k / 8
		var row := (k % 8) / 4
		var col := k % 4
		return Vector3(-0.312 + col * 0.208, 0.125 + level * 0.35 + 0.004 + Chope.CAN_H * 0.5, -0.115 + row * 0.23)
	var layer := k / 24
	var row := (k % 24) / 8
	var col := k % 8
	return Vector3(-0.728 + col * 0.208, 0.035 + Chope.CAN_H * 0.5 + layer * (Chope.CAN_H + 0.01), -0.208 + row * 0.208)


## Where the cans go in and out: through the door, or over the chest.
func mouth() -> Vector3:
	return global_transform * (Vector3(0, 0.7, -0.6) if kind == "petit" else Vector3(0, 1.1, -0.15))


func count() -> int:
	var n := 0
	for c in cans:
		if not (c as Dictionary).is_empty():
			n += 1
	return n


func count_of(d: String) -> int:
	var n := 0
	for c in cans:
		if c.get("drink", "") == d:
			n += 1
	return n


func _free_slot() -> int:
	for k in cans.size():
		if (cans[k] as Dictionary).is_empty():
			return k
	return -1


## The coldest can of drink d, or -1.
func _coldest(d: String) -> int:
	var best := -1
	for k in cans.size():
		if cans[k].get("drink", "") == d and (best < 0 or float(cans[k].cold) > float(cans[best].cold)):
			best = k
	return best


func _node(k: int) -> Node3D:
	var c := _shelf.get_node_or_null("c%d" % k) as Node3D
	if c == null:
		c = Props.blend("bar/canette")
		c.name = "c%d" % k
		c.position = slot_pos(k)
		c.rotation.y = randf() * TAU
		c.visible = false
		_shelf.add_child(c)
	return c


func _show(k: int) -> void:
	var c := _node(k)
	var d: String = cans[k].get("drink", "")
	c.visible = d != ""
	if d != "":
		Bar.label_keg(c, d)


## Puts a can in slot k (or the first free one). Returns the slot, -1 when full.
func put(can: Dictionary, k := -1) -> int:
	if k < 0:
		k = _free_slot()
	if k < 0:
		return -1
	cans[k] = {"drink": str(can.drink), "cold": float(can.get("cold", 0.0))}
	_show(k)
	return k


## Takes the coldest can of d out: {"drink", "cold", "pos"} ({} when there is none).
func take(d: String) -> Dictionary:
	var k := _coldest(d)
	if k < 0:
		return {}
	var c: Dictionary = cans[k]
	var pos := _node(k).global_position
	cans[k] = {}
	_node(k).visible = false
	return {"drink": c.drink, "cold": float(c.cold), "pos": pos}


static func freshness(cold: float) -> String:
	if cold >= ICY:
		return "glacée"
	if cold >= COLD:
		return "fraîche"
	return "tiède"


## The tip a can of that coldness earns when served.
static func tip_for(cold: float) -> int:
	return 2 if cold >= ICY else (1 if cold >= COLD else 0)


# ---------------------------------------------------------------- the bar's stock

## Every fridge and every carton put down (not those in his arms), all drinks: Game.cans.
static func recount(tree: SceneTree) -> void:
	var total := {}
	for f in tree.get_nodes_in_group("frigo"):
		if f.is_queued_for_deletion():
			continue
		for c in f.cans:
			if not (c as Dictionary).is_empty():
				total[c.drink] = int(total.get(c.drink, 0)) + 1
	for c in tree.get_nodes_in_group("carton"):
		if c.is_queued_for_deletion() or c.left <= 0:
			continue
		total[c.drink] = int(total.get(c.drink, 0)) + c.left
	Game.cans = total


## A can of d out of the bar's stock without the boss (Sophie, a client helping himself): the
## coldest one in a fridge, else out of a carton. Its coldness, or -1 when there is none.
static func take_any(tree: SceneTree, d: String) -> float:
	var best: Frigo = null
	var best_c := -1.0
	for f in tree.get_nodes_in_group("frigo"):
		var k: int = f._coldest(d)
		if k >= 0 and float(f.cans[k].cold) > best_c:
			best = f
			best_c = float(f.cans[k].cold)
	if best:
		best.take(d)
		recount(tree)
		return best_c
	for c in tree.get_nodes_in_group("carton"):
		if c.drink == d and c.left > 0 and not c.is_queued_for_deletion():
			c.left -= 1
			c.open = true
			c.refresh()
			recount(tree)
			return 0.0
	return -1.0


## The drinks the clients waiting at the bar want and he does not have in hand yet, the one
## waiting longest first.
static func wanted(tree: SceneTree, held: Array) -> Array:
	var have := {}
	for c in held:
		have[c.drink] = int(have.get(c.drink, 0)) + 1
	var waiting: Array = []
	for n in tree.get_nodes_in_group("npc"):
		if n is Npc and n.state == "commande" and not n.ko:
			waiting.append([n._order_time - n.timer, n.order])
	waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array = []
	for w in waiting:
		var d: String = w[1]
		if int(have.get(d, 0)) > 0:
			have[d] = int(have[d]) - 1
		else:
			out.append(d)
	return out


## The can to hand him: what a waiting client wants (that this fridge has), else the beer there
## is most of here.
func _pick(held: Array) -> String:
	for d in wanted(get_tree(), held):
		if count_of(d) > 0:
			return d
	var best := ""
	var most := 0
	for c in cans:
		var d: String = c.get("drink", "")
		if d != "" and count_of(d) > most:
			most = count_of(d)
			best = d
	return best


# ---------------------------------------------------------------- the boss

func hold_action(actor: Node) -> Dictionary:
	if not actor.has_method("carry_kind") or (actor.get("role") != null and actor.role != "patron"):
		return {}
	var nm := display_name()
	if not open:
		return {"text": "Ouvrir le %s" % nm, "job": "frigo_ouvrir", "time": 0.0}
	var a := _open_action(actor)
	a["alt"] = {"text": "Fermer le %s" % nm, "job": "frigo_fermer"}
	return a


func _open_action(actor: Node) -> Dictionary:
	var c: Dictionary = actor.carry
	var n := count()
	var kind_c: String = actor.carry_kind()
	if kind_c == "packs":
		if not (c.get("due", {}) as Dictionary).is_empty():
			return {"text": "Ces packs ne sont pas payés", "job": "hint", "time": 1.0}
		if n >= cap():
			return {"text": "Le frigo est plein (%d canettes)" % n, "job": "hint", "time": 1.0}
		if _unpacker == actor:
			return {"text": "Rangement… (%d/%d)" % [n, cap()], "job": "hint", "time": 1.0}
		return {"text": "Ranger %d canettes dans le frigo (%d/%d)" % [mini(Supermarche.cans_in(c), cap() - n), n, cap()], "job": "ranger", "time": 0.0}
	if kind_c == "canette" or kind_c == "":
		var held: Array = Player.cans_of(c)
		if held.size() < Player.MAX_CANS and n > 0:
			var d := _pick(held)
			var k := _coldest(d)
			var more := " · %d en main" % held.size() if held.size() > 0 else ""
			return {"text": "Prendre une %s (%s, %d au frigo)%s" % [Catalog.DRINKS[d].marque, freshness(float(cans[k].cold)), count_of(d), more], "job": "canette", "time": 0.0}
		if held.size() > 0 and n < cap():
			var bd: String = held[held.size() - 1].drink
			return {"text": "Remettre la %s au frigo" % Catalog.DRINKS[bd].marque, "job": "can_back", "time": 0.0}
		if n <= 0:
			return {"text": "Frigo vide : range des cartons dedans", "job": "hint", "time": 1.0}
		return {"text": "Le frigo est plein", "job": "hint", "time": 1.0}
	return {"text": "Le %s (%d/%d)" % [display_name(), n, cap()], "job": "hint", "time": 1.0}


func hold_done(actor: Node, a: Dictionary) -> void:
	match a.job:
		"frigo_ouvrir":
			open = true
			Sfx.play_at("click", global_position + Vector3(0, 0.8, 0), 0.7, -8.0)
		"frigo_fermer":
			open = false
			_unpacker = null
			Sfx.play_at("thud", global_position + Vector3(0, 0.8, 0), 1.6, -10.0)
		"ranger":
			if actor.carry.has("entame"):
				actor.carry.entame["open"] = true
			_unpacker = actor
			_unpack_t = 0.1
		"canette":
			var held: Array = Player.cans_of(actor.carry)
			var d := _pick(held)
			var can := take(d)
			if not can.is_empty():
				actor.add_can({"drink": can.drink, "cold": can.cold}, can.pos)
				Sfx.play_at("click", can.pos, 1.4, -10.0)
		"can_back":
			var k := _free_slot()
			if k < 0:
				return
			var can: Dictionary = actor.pop_can()
			if can.is_empty():
				return
			put(can, k)
			var slot := _node(k)
			actor.land_on(slot, func() -> void: _show(k))
	recount(get_tree())


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_swing_door(delta)
	if not _live:
		return
	_unpack_tick(delta)
	_fly(delta)
	var best: float = spec.best
	for c in cans:
		if (c as Dictionary).is_empty():
			continue
		var t: float = c.cold
		if open:
			c.cold = maxf(0.0, t - delta / WARM_TIME)
		elif t > best:
			c.cold = maxf(best, t - delta / WARM_TIME)
		else:
			c.cold = minf(best, t + delta / float(spec.chill))


func _swing_door(delta: float) -> void:
	if _door == null:
		return
	_door_t = move_toward(_door_t, 1.0 if open else 0.0, delta * (3.0 if open else 2.5))
	var e := _door_t * _door_t * (3.0 - 2.0 * _door_t)
	if kind == "petit":
		_door.rotation.y = -1.75 * e
	else:
		_door.rotation.x = 1.25 * e


## The boss empties the carton in his arms into the fridge, one can at a time: each leaves the
## opened carton (Player.pack_can_pos) and flies to its place. An emptied carton goes to his
## feet (more in his arms) or stays in his hands, empty, for the bin. He stops when he looks
## away, walks off, shuts the door or the fridge is full.
func _unpack_tick(delta: float) -> void:
	if _unpacker == null:
		return
	var a := _unpacker
	if not is_instance_valid(a) or a.carry_kind() != "packs" or count() >= cap() or not open 			or a.global_position.distance_to(global_position) > 3.2 			or (a.get("focus") != null and a.get("focus") != placeable):
		_unpacker = null
		return
	_unpack_t -= delta
	if _unpack_t > 0.0:
		return
	_unpack_t = UNPACK_EVERY
	var c: Dictionary = (a.carry as Dictionary).duplicate(true)
	var items: Dictionary = c.get("items", {})
	if items.is_empty():
		_unpacker = null
		return
	var ent: Dictionary = c.get("entame", {})
	if ent.is_empty():
		var d0: String = items.keys()[items.size() - 1]
		ent = {"drink": d0, "left": Catalog.PACK, "open": true}
	ent["open"] = true
	var d: String = ent.drink
	if int(ent.left) <= 0:
		_empty_carton(a, c, items, d)
		return
	var from: Vector3 = a.pack_can_pos(Catalog.PACK - int(ent.left))
	ent.left = int(ent.left) - 1
	c["entame"] = ent
	var k := put({"drink": d, "cold": 0.0})
	var node := _node(k)
	node.visible = false
	_flying.append({"slot": k, "from": from, "t": 0.0})
	Sfx.play_at("click", from, 1.2 + randf() * 0.3, -16.0)
	a.carry = c
	recount(get_tree())
	if int(ent.left) <= 0:
		_unpack_t = 0.35
	if Game.tutorial_step == 1:
		Game.tutorial_step = 2


## The top carton is empty: down at his feet when more are in his arms, else it stays in his
## hands, empty, to throw away.
func _empty_carton(a: Node, c: Dictionary, items: Dictionary, d: String) -> void:
	items[d] = int(items.get(d, 1)) - 1
	if int(items[d]) <= 0:
		items.erase(d)
	c.erase("entame")
	c["items"] = items
	Sfx.play_at("thud", a.global_position + Vector3(0, 1, 0), 1.8, -12.0)
	if items.is_empty():
		a.carry = {"kind": "carton_vide", "n": 1, "drinks": [d]}
		_unpacker = null
		return
	var box := Carton.make(d, 0, true)
	a.world.add_child(box)
	var fwd: Vector3 = a.aim_dir() * Vector3(1, 0, 1)
	box.global_position = a.global_position + fwd.normalized() * 0.55 + a.global_transform.basis.x * 0.35
	box.rotation.y = a.rotation.y
	a.carry = c
	a.land_on(box)


func _fly(delta: float) -> void:
	if _flying.is_empty():
		return
	var keep: Array = []
	for f in _flying:
		var k: int = f.slot
		f.t += delta * 2.2
		var shelf := _node(k)
		if not f.has("node"):
			var fl := Props.blend("bar/canette")
			Bar.label_keg(fl, cans[k].get("drink", ""))
			get_parent().add_child(fl)
			f["node"] = fl
		var fl: Node3D = f.node
		var t := minf(1.0, f.t)
		var from: Vector3 = f.from
		var to := shelf.global_position
		var door := mouth()
		var mid := (from + door) * 0.5 + Vector3(0, 0.25, 0)
		var p := from.lerp(mid, t).lerp(mid.lerp(door, t), t)
		fl.global_position = p.lerp(to, t * t)
		fl.rotation = Vector3(0, t * 6.0, (1.0 - t) * 1.2)
		if t >= 1.0:
			fl.queue_free()
			_show(k)
			Sfx.play_at("click", to, 1.6 + randf() * 0.4, -14.0)
		else:
			keep.append(f)
	_flying = keep


# ---------------------------------------------------------------- save

func save_cans() -> Array:
	var out: Array = []
	for c in cans:
		out.append([] if (c as Dictionary).is_empty() else [c.drink, snappedf(float(c.cold), 0.01)])
	return out


func load_cans(arr: Array) -> void:
	for k in mini(arr.size(), cans.size()):
		var e: Array = arr[k]
		cans[k] = {} if e.is_empty() or not Catalog.DRINKS.has(str(e[0])) else {"drink": str(e[0]), "cold": float(e[1])}
		_show(k)
