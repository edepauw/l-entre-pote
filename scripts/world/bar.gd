class_name Bar
extends Node3D

## Everything that happens behind the zinc, on the counter model (props: bar/comptoir).
## - take a clean glass from the mat ([E]), it comes into your hand;
## - aim at the right tap and hold [E]: the glass goes under the spout, the lever is
##   pulled; let go at the white line and the full glass comes back into your hand;
## - kegs under the counter feed the taps (any keg on any tap: Game.taps), they run dry and
##   must be swapped; each tap's handle and keg wear the beer's label;
## - clean glasses wait upside down on the mat, dirty ones come back to the sink.
## Local axes of the counter: +Z faces the clients, the bartender stands at -Z.

const KEG_SERVINGS := 30.0
const FILL_SPEED := 0.33
const LEVER_PULL := deg_to_rad(-38.0)
const MAT := Vector3(0.55, 1.062, -0.22)

var counter: Node3D
var levers: Array = []       # Node3D per tap index
var under: Array = [null, null, null]   # Glass waiting under each spout
var kegs: Array = [null, null, null]    # keg model per tap index
var _pull := [0.0, 0.0, 0.0]
var _pouring := [false, false, false]
var _streams: Array = []
var _rack: Node3D
var _pour_sfx := 0.0
var _cooler: Node3D
const COOLER := Vector3(1.05, 0.0, -0.15)
var _was_running := false


static func of(world: Node) -> Bar:
	# The zinc when there is one, else the boss's camping table (cans only).
	var table: Bar = null
	for p in world.get_tree().get_nodes_in_group("bar"):
		if p.counter != null and p.is_inside_tree():
			if not p.cans_only:
				return p
			if table == null:
				table = p
	return table


## The boss's first bar, before the zinc: a camping table with the till on it and the
## cooler at its foot (see setup_table). No taps, no kegs, no glasses: cans only.
var cans_only := false


func setup_table(cooler_at: Vector3) -> void:
	cans_only = true
	_rack = Node3D.new()
	add_child(_rack)
	_build_cooler(cooler_at)


## The drink on tap i ("" with no keg).
static func drink_of(i: int) -> String:
	return str(Game.taps[i].drink) if i < Game.taps.size() else ""


## Demis left in the keg of tap i (-1: no keg).
static func tap_left(i: int) -> float:
	return float(Game.taps[i].left) if i < Game.taps.size() else -1.0


## The tap pouring drink d (the fullest of them), or -1.
static func tap_of(d: String) -> int:
	var best := -1
	for i in Game.taps.size():
		if drink_of(i) == d and tap_left(i) >= 0.5 and (best < 0 or tap_left(i) > tap_left(best)):
			best = i
	return best


static func tap_x(i: int) -> float:
	return -0.48 + i * 0.18


static func keg_pos(i: int) -> Vector3:
	return Vector3(-1.05 + i * 0.5, 0.1, -0.12)


func setup(model: Node3D) -> void:
	for i in 3:
		var l := model.find_child("levier%d" % i, true, false)
		levers.append(l)
		var st := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.007
		cm.bottom_radius = 0.009
		cm.height = 1.0
		st.mesh = cm
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st.visible = false
		add_child(st)
		_streams.append(st)
		for kind in ["tap", "keg"]:
			var p := BarPoint.new()
			p.bar = self
			p.kind = kind
			p.index = i
			p.position = Vector3(tap_x(i), 1.5, -0.02) if kind == "tap" else keg_pos(i) + Vector3(0, 0.45, 0)
			add_child(p)
	var mat_point := BarPoint.new()
	mat_point.bar = self
	mat_point.kind = "tapis"
	mat_point.position = MAT + Vector3(-0.02, 0.12, 0.05)
	add_child(mat_point)
	var sink := BarPoint.new()
	sink.bar = self
	sink.kind = "plonge"
	sink.position = Vector3(-1.38, 1.12, -0.12)
	add_child(sink)
	_rack = Node3D.new()
	add_child(_rack)
	# The cooler under the counter, at the other end from the kegs: cans from the
	# supermarket, before there are kegs and taps.
	_build_cooler(COOLER)


## The boss's little fridge (models/bar/frigo.glb, tools/blender/frigo.py): a glass door that
## swings open while he aims at it, and the cans themselves on its shelves, one for one with
## Game.cans (3 levels of 4 x 2, Game.COOLER_CAP).
func _build_cooler(at: Vector3) -> void:
	_cooler = Node3D.new()
	_cooler.position = at
	add_child(_cooler)
	var model := Props.blend("bar/frigo")
	_cooler.add_child(model)
	_door = model.find_child("porte", true, false) as Node3D
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 1.0, 0.0)
	lamp.light_color = Color(0.85, 0.93, 1.0)
	lamp.light_energy = 0.7
	lamp.omni_range = 1.1
	_cooler.add_child(lamp)
	_cans = Node3D.new()
	_cooler.add_child(_cans)
	# Solid: he walks round it, not through it.
	var body := StaticBody3D.new()
	body.collision_layer = Geo.LAYER_WORLD
	body.position = Vector3(0, 0.62, 0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.93, 1.24, 0.55)
	cs.shape = shape
	body.add_child(cs)
	_cooler.add_child(body)
	_cooler_point = BarPoint.new()
	_cooler_point.bar = self
	_cooler_point.kind = "glaciere"
	_cooler_point.position = at + Vector3(0, 0.7, -0.33)
	add_child(_cooler_point)


var _door: Node3D
var _door_hold := 0.0
var _door_open := 0.0
var _cans: Node3D
var _cooler_point: BarPoint
var _can_shown: Array = []      # drink id per slot ("" empty)
var _fly_from = null            # where the next refresh flies new cans in from (null: they just show)
var _unpacker: Node             # who is emptying a pack into the fridge ("ranger")
var _unpack_t := 0.0
const UNPACK_EVERY := 0.17      # s between two cans out of the pack


## The boss empties the pack in his arms into the fridge, one can at a time: each leaves the
## opened pack (Player.pack_can_pos) and flies to its place. An empty pack goes, the next
## one opens. He stops when he looks away, walks off, or the fridge is full; an opened pack
## keeps what is left in it (carry "entame").
func _unpack_tick(delta: float) -> void:
	if _unpacker == null:
		return
	var a := _unpacker
	if not is_instance_valid(a) or a.carry_kind() != "packs" or Game.cans_total() >= Game.COOLER_CAP 			or a.global_position.distance_to(_cooler_point.global_position) > 3.0 			or (a.get("focus") != null and a.get("focus") != _cooler_point):
		_unpacker = null
		return
	_unpack_t -= delta
	if _unpack_t > 0.0:
		return
	_unpack_t = UNPACK_EVERY
	var c: Dictionary = (a.carry as Dictionary).duplicate(true)
	var items: Dictionary = c.get("items", {})
	if items.is_empty():
		a.carry = {}
		_unpacker = null
		return
	var ent: Dictionary = c.get("entame", {})
	if ent.is_empty():
		var d: String = items.keys()[items.size() - 1]
		ent = {"drink": d, "left": Catalog.PACK}
	var d: String = ent.drink
	var from: Vector3 = a.pack_can_pos(Catalog.PACK - int(ent.left)) if a.has_method("pack_can_pos") else _cooler_point.global_position
	ent.left = int(ent.left) - 1
	Game.cans[d] = int(Game.cans.get(d, 0)) + 1
	_fill_fridge(from)
	Sfx.play_at("click", from, 1.2 + randf() * 0.3, -16.0)
	if int(ent.left) <= 0:
		items[d] = int(items.get(d, 1)) - 1
		if int(items[d]) <= 0:
			items.erase(d)
		c.erase("entame")
		Sfx.play_at("thud", from, 1.8, -12.0)
	else:
		c["entame"] = ent
	c["items"] = items
	a.carry = c if not items.is_empty() else {}
	if items.is_empty():
		_unpacker = null
	if Game.tutorial_step == 1:
		Game.tutorial_step = 2
const FRIDGE_LEVEL := 0.35
const FRIDGE_FLOOR := 0.125


## Where can slot k stands in the fridge: the top level first, the front row first.
static func _can_slot(k: int) -> Vector3:
	var level := 2 - k / 8
	var row := (k % 8) / 4
	var col := k % 4
	return Vector3(-0.312 + col * 0.208, FRIDGE_FLOOR + level * FRIDGE_LEVEL + 0.004 + Chope.CAN_H * 0.5, -0.115 + row * 0.23)


## The cans on the shelves, as many and as many of each as Game.cans. Each can keeps its
## place: a can taken goes from the front of its beer's cans, new ones take the first free
## places (top shelf, front row first). From `fly_from` (a pack he opens), the new ones fly
## there one after the other and show when they land.
func _fill_fridge(fly_from = null) -> void:
	if _cans == null:
		return
	while _can_shown.size() < Game.COOLER_CAP:
		_can_shown.append("")
	var have := {}
	for d in _can_shown:
		if d != "":
			have[d] = int(have.get(d, 0)) + 1
	# Too many of a beer: the front ones go (the boss takes from the front).
	for d in have.keys():
		var extra: int = int(have[d]) - int(Game.cans.get(d, 0))
		for k in _can_shown.size():
			if extra <= 0:
				break
			if _can_shown[k] == d:
				_set_slot(k, "")
				extra -= 1
	var ids: Array = Game.cans.keys()
	ids.sort()
	var wait := 0.0
	for d in ids:
		var missing: int = int(Game.cans[d]) - int(have.get(d, 0))
		for k in _can_shown.size():
			if missing <= 0:
				break
			if _can_shown[k] == "":
				_set_slot(k, d)
				if fly_from is Vector3:
					var c := _cans.get_node("c%d" % k) as Node3D
					c.visible = false
					_flying.append({"slot": k, "from": fly_from, "t": -wait})
					wait += 0.06
				missing -= 1


var last_slot := -1                  # the slot a can last went to (_set_slot)
var last_taken := Vector3.ZERO       # where the can last taken out was


func _set_slot(k: int, d: String) -> void:
	_can_shown[k] = d
	var c := _cans.get_node_or_null("c%d" % k) as Node3D
	if d == "":
		if c:
			if c.visible:
				last_taken = c.global_position
			c.visible = false
		return
	last_slot = k
	if c == null:
		c = Props.blend("bar/canette")
		c.name = "c%d" % k
		c.position = _can_slot(k)
		c.rotation.y = randf() * TAU
		_cans.add_child(c)
	c.visible = true
	label_keg(c, d)


var _flying: Array = []     # {slot, from, t}: cans on their way from a pack to the shelf
var _fliers := {}           # slot -> the flying copy


## The cans from the pack to their place: an arc through the open door, a click as each lands.
func _fly_cans(delta: float) -> void:
	if _flying.is_empty():
		return
	_door_hold = 0.4
	var keep: Array = []
	for f in _flying:
		var k: int = f.slot
		f.t += delta * 2.2
		if f.t < 0.0:
			keep.append(f)
			continue
		var shelf := _cans.get_node("c%d" % k) as Node3D
		if not _fliers.has(k):
			var fl := Props.blend("bar/canette")
			label_keg(fl, _can_shown[k])
			add_child(fl)
			_fliers[k] = fl
		var fl: Node3D = _fliers[k]
		var t := minf(1.0, f.t)
		var from: Vector3 = f.from
		var to := shelf.global_position
		# Out through the door's middle: up, then in.
		var door := _cooler.global_transform * Vector3(0, 0.7, -0.6)
		var mid := (from + door) * 0.5 + Vector3(0, 0.25, 0)
		var p := from.lerp(mid, t).lerp(mid.lerp(door, t), t)
		fl.global_position = p.lerp(to, t * t)
		fl.rotation = Vector3(0, t * 6.0, (1.0 - t) * 1.2)
		if t >= 1.0:
			fl.queue_free()
			_fliers.erase(k)
			shelf.visible = _can_shown[k] != ""
			Sfx.play_at("click", to, 1.6 + randf() * 0.4, -14.0)
		else:
			keep.append(f)
	_flying = keep


## The door: open while the boss aims at the fridge, shut a moment after.
func _swing_door(delta: float) -> void:
	if _door == null:
		return
	_door_hold -= delta
	var target := 1.0 if _door_hold > 0.0 else 0.0
	_door_open = move_toward(_door_open, target, delta * (3.5 if target > 0.0 else 2.5))
	var e := _door_open * _door_open * (3.0 - 2.0 * _door_open)
	_door.rotation.y = -1.75 * e


func _ready() -> void:
	var p := get_parent()
	while p and not (p is Placeable):
		p = p.get_parent()
	counter = p
	if counter:
		add_to_group("bar")
	refresh()


func broken() -> bool:
	return counter == null or (counter as Placeable).broken


## Rebuilds kegs under the counter and the glasses on the mat from Game state.
func refresh() -> void:
	for i in (0 if cans_only else 3):
		var d := drink_of(i)
		var have: bool = d != "" and tap_left(i) >= 0.0
		if kegs[i] != null and (not have or kegs[i].get_meta("drink", "") != d):
			kegs[i].queue_free()
			kegs[i] = null
		if have and kegs[i] == null:
			var k := Props.blend("bar/fut")
			k.position = keg_pos(i)
			k.rotation.y = randf() * TAU
			label_keg(k, d)
			k.set_meta("drink", d)
			add_child(k)
			kegs[i] = k
		_label_handle(i, d)
	_fill_fridge(_fly_from)
	_fly_from = null
	for c in _rack.get_children():
		c.queue_free()
	# The camping table has no glasses: cans only.
	var n := 0 if cans_only else mini(Game.glasses_clean, 12)
	for k in n:
		var g := Glass.make(false)
		var row := k / 4
		var col := k % 4
		if row < 2:
			g.position = MAT + Vector3(-0.2 + col * 0.13, Glass.H, -0.07 + row * 0.13)
		else:
			g.position = Vector3(0.1 + col * 0.13, 0.76 + Glass.H, -0.2 + (row - 2) * 0.12)
		g.rotation.x = PI
		_rack.add_child(g)


## A keg's band wears the beer's label (models/bar/bieres/<id>_bande.png).
static func label_keg(k: Node3D, d: String) -> void:
	if not Catalog.DRINKS.has(d):
		return
	if not _band_mats.has(d):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.WHITE
		var tex := load("res://models/bar/bieres/%s_bande.png" % d) as Texture2D
		if tex:
			m.albedo_texture = tex
		else:
			m.albedo_color = Catalog.DRINKS[d].color
		m.roughness = 0.4
		_band_mats[d] = m
	for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src and src.resource_name == "bande":
				mi.set_surface_override_material(s, _band_mats[d])


static var _band_mats := {}
static var _logo_mats := {}
var _handles: Array = [null, null, null]


## The beer's label as a little plate on tap i's handle (none without a keg).
func _label_handle(i: int, d: String) -> void:
	if i >= levers.size() or levers[i] == null:
		return
	if _handles[i] == null:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.085, 0.085)
		q.mesh = qm
		q.position = Vector3(0, 0.16, 0.012)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(levers[i] as Node3D).add_child(q)
		_handles[i] = q
	var q: MeshInstance3D = _handles[i]
	q.visible = d != ""
	if d != "":
		q.material_override = logo_material(d)


## A see-through material with the beer's label (shared, both sides).
static func logo_material(d: String) -> StandardMaterial3D:
	if not _logo_mats.has(d):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(Catalog.DRINKS[d].logo)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.5
		_logo_mats[d] = m
	return _logo_mats[d]


## Demis left of drink d on the taps (the fullest keg of it), -1 when none is plugged.
func keg_left(d: String) -> float:
	var best := -1.0
	for i in Game.taps.size():
		if drink_of(i) == d:
			best = maxf(best, tap_left(i))
	return best


func available(d: String) -> bool:
	if cans_only:
		return int(Game.cans.get(d, 0)) > 0
	return tap_of(d) >= 0 or int(Game.cans.get(d, 0)) > 0


## A can out of the cooler (one less of drink d). False when there is none.
func take_can(d: String) -> bool:
	if int(Game.cans.get(d, 0)) <= 0:
		return false
	Game.cans[d] = int(Game.cans[d]) - 1
	if int(Game.cans[d]) <= 0:
		Game.cans.erase(d)
		var m: String = Catalog.DRINKS[d].marque if Catalog.DRINKS.has(d) else d
		Game.notify("Jean-Mi (habitué)", "Patron, y'a plus de %s dans le frigo !" % m)
	refresh()
	return true


## The can to hand over: what the client waiting longest wants, if the cooler has it;
## else the drink there is most of.
func can_to_take() -> String:
	var best := ""
	var waited := -1.0
	for n in get_tree().get_nodes_in_group("npc"):
		if n is Npc and n.state == "commande" and int(Game.cans.get(n.order, 0)) > 0:
			var w: float = n._order_time - n.timer
			if w > waited:
				waited = w
				best = n.order
	if best != "":
		return best
	var most := 0
	for d in Game.cans:
		if int(Game.cans[d]) > most:
			most = int(Game.cans[d])
			best = d
	return best


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	_swing_door(delta)
	_unpack_tick(delta)
	_fly_cans(delta)
	if cans_only:
		return
	var running := false
	var running_fill := 0.0
	for i in 3:
		var target: float = LEVER_PULL if _pouring[i] else 0.0
		_pull[i] = move_toward(_pull[i], target, delta * 6.0)
		if levers[i]:
			(levers[i] as Node3D).rotation.x = _pull[i]
		var st: MeshInstance3D = _streams[i]
		var g: Glass = under[i]
		st.visible = _pouring[i] and absf(_pull[i]) > 0.3 and tap_left(i) >= 0.5
		if st.visible:
			running = true
			running_fill = g.fill if g else 0.0
			var top := 1.3
			var bottom := 1.066 + (g.fill * Glass.H if g else 0.0)
			st.scale.y = maxf(0.01, top - bottom)
			st.position = Vector3(tap_x(i), (top + bottom) * 0.5, -0.04)
			var m := StandardMaterial3D.new() if st.material_override == null else st.material_override as StandardMaterial3D
			m.albedo_color = Catalog.DRINKS[drink_of(i)].color
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.85
			st.material_override = m
		_pouring[i] = false
	if running != _was_running or running:
		Sfx.set_pour(running, running_fill)
		_was_running = running


## [E] held on a lever: the empty glass in hand goes under the spout, the lever is
## pulled and the glass fills.
func pour(i: int, delta: float, who: Node3D) -> void:
	var d := drink_of(i)
	if under[i] == null:
		if d == "" or tap_left(i) < 0.5 or who.get("carry") == null or who.carry.get("kind", "") != "verre" or who.carry.get("drink", "") != "":
			return
		who.carry = {}
		var g := Glass.make(false, true)
		g.set_drink(d)
		g.position = Vector3(tap_x(i), 1.066, -0.04)
		add_child(g)
		under[i] = g
		if who.has_method("land_on"):
			who.land_on(g)
		Sfx.play_at("click", g.global_position, 1.7, -12.0)
	var g: Glass = under[i]
	if g.drink != d and g.fill > 0.02:
		return
	g.set_drink(d)
	_pouring[i] = true
	if absf(_pull[i]) < 0.3:
		return
	if tap_left(i) < 0.5:
		_sputter(i)
		return
	var add := delta * FILL_SPEED * float(Catalog.DRINKS[d].get("tirage", 1.0))
	_drain(i, add)
	if g.fill + add > 1.0:
		Game.lost(d, g.fill + add - 1.0)
		g.set_fill(1.0)
		if not g.get_meta("spilled", false):
			g.set_meta("spilled", true)
			Sfx.play_at("splat", g.global_position, 1.3, -6.0)
			if who and who.get("world"):
				who.world.spawn_mess("flaque", who.global_position + (who.global_position.direction_to(g.global_position) * 0.4))
	else:
		g.set_fill(g.fill + add)


## [E] let go: the lever springs back. A glass poured enough (or overflowing) comes
## straight back into the boss's hand; a short one stays under the tap to top up.
func release(i: int, who: Node3D) -> void:
	var g: Glass = under[i]
	if g == null or who.get("carry") == null or not (who.carry as Dictionary).is_empty():
		return
	if g.fill < 0.6 and not g.get_meta("spilled", false):
		return
	who.carry = {"kind": "verre", "drink": g.drink, "fill": g.fill, "quality": quality(g)}
	under[i] = null
	g.queue_free()
	Sfx.play_at("click", global_transform * Vector3(tap_x(i), 1.1, 0), 1.3, -14.0)


func _sputter(i: int) -> void:
	_pour_sfx -= get_process_delta_time()
	if _pour_sfx <= 0.0:
		_pour_sfx = 0.5
		Sfx.play_at("click", global_transform * Vector3(tap_x(i), 1.3, 0), 0.6, -4.0)


func quality(g: Glass) -> String:
	if g.get_meta("spilled", false):
		return "deborde"
	if g.fill >= Catalog.PERFECT.x and g.fill <= Catalog.PERFECT.y:
		return "parfait"
	if g.fill >= 0.7:
		return "bien"
	return "leger"


## Index of a poured glass of that drink waiting under a tap, or -1.
func ready_glass(d: String) -> int:
	var best := -1
	for i in 3:
		var g: Glass = under[i]
		if g and g.drink == d and g.fill > 0.3 and not _pouring_now(i):
			if best < 0 or g.fill > (under[best] as Glass).fill:
				best = i
	return best


func any_ready() -> Glass:
	for g in under:
		if g and (g as Glass).fill > 0.3:
			return g
	return null


func _pouring_now(i: int) -> bool:
	return absf(_pull[i]) > 0.05


## Slides glass i along the zinc to the client, who takes it in hand.
func serve(i: int, client: Npc) -> void:
	var g: Glass = under[i]
	under[i] = null
	var info := {"drink": g.drink, "fill": g.fill, "quality": quality(g)}
	var dest := to_local(client.global_position)
	dest = Vector3(clampf(dest.x, -1.6, 1.6), 1.066, 0.3)
	var tw := g.create_tween()
	tw.tween_property(g, "position", Vector3(g.position.x, 1.066, 0.15), 0.18)
	tw.tween_property(g, "position", dest, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		g.queue_free()
		if is_instance_valid(client):
			client.receive(info)
	)
	Sfx.play_at("slide", g.global_position, 1.3, -4.0)


## Sophie pours off-screen: costs a glass and a serving like everybody else.
func staff_pour(d: String) -> bool:
	var i := tap_of(d)
	if i < 0:
		return take_can(d)
	if Game.glasses_clean <= 0 or i < 0:
		return false
	_take_glass()
	_drain(i, 0.9)
	refresh()
	return true


func _drain(i: int, amount: float) -> void:
	var d := drink_of(i)
	var before := tap_left(i)
	Game.taps[i].left = maxf(0.0, before - amount)
	Game.drawn(d, minf(amount, before))
	var m: String = Catalog.DRINKS[d].marque if Catalog.DRINKS.has(d) else d
	if before >= 0.5 and tap_left(i) < 0.5:
		Game.notify("Jean-Mi (habitué)", "Patron ! La %s fait pschitt, le fût est vide ! Faut changer le fût sous le zinc." % m)
	elif before >= 5.0 and tap_left(i) < 5.0:
		Game.notify("Jean-Mi (habitué)", "Psst, il reste à peine 5 demis de %s. Pense à en commander dans l'appli Boissons." % m)


func _take_glass() -> void:
	Game.glasses_clean -= 1
	if Game.glasses_clean == 0:
		Game.notify("Odile (habituée)", "Y'a plus un verre propre sur le tapis… On boit au goulot ou tu fais la plonge ?")


# ---------------------------------------------------------------- points

func point_action(p: BarPoint, actor: Node) -> Dictionary:
	if not actor.has_method("carry_kind"):
		return {}
	if broken():
		return {}
	if p.kind in ["tap", "keg"] and not Game.phone_unlocked:
		return {}           # no tower and no kegs yet: the cans come first
	var d := drink_of(p.index)
	var dn: String = Catalog.DRINKS[d].name if d != "" else ""
	var mq: String = Catalog.DRINKS[d].marque if d != "" else ""
	match p.kind:
		"tap":
			var g: Glass = under[p.index]
			var c: Dictionary = actor.carry
			if d == "" or tap_left(p.index) < 0.0:
				return {"text": "Robinet vide : branche un fût dessous", "job": "hint", "time": 1.0}
			if tap_left(p.index) < 0.5:
				return {"text": "Le fût de %s est vide : change-le sous le comptoir" % mq, "job": "hint", "time": 1.0}
			if g:
				if not c.is_empty():
					return {"text": "Un verre attend sous ce robinet", "job": "hint", "time": 1.0}
				return {"text": "Finir de tirer %s" % dn, "job": "pour", "time": 9999.0}
			if c.get("kind", "") == "verre" and c.get("drink", "") == "":
				return {"text": "Tirer %s" % dn, "job": "pour", "time": 9999.0}
			if c.get("kind", "") == "verre":
				return {"text": "Tu as déjà un verre plein en main", "job": "hint", "time": 1.0}
			return {"text": "Robinet de %s : prends d'abord un verre propre" % mq, "job": "hint", "time": 1.0}
		"tapis":
			var c: Dictionary = actor.carry
			if not c.is_empty():
				return {}
			if Game.glasses_clean <= 0:
				return {"text": "Plus de verre propre : lave les sales à la plonge", "job": "hint", "time": 1.0}
			return {"text": "Prendre un verre propre", "job": "take_glass", "time": 0.0}
		"keg":
			var left := tap_left(p.index)
			var c: Dictionary = actor.carry
			if c.get("kind", "") == "fut" and c.get("full", false):
				var cm: String = Catalog.DRINKS[c.drink].marque if Catalog.DRINKS.has(c.drink) else str(c.drink)
				if left < 0.0:
					return {"text": "Brancher le fût de %s" % cm, "job": "keg_in", "time": 1.4, "verb": "Branchement"}
				return {"text": "Il y a déjà un fût de %s ici (%d demis)" % [mq, int(left)], "job": "hint", "time": 1.0}
			if left >= 0.0 and left < 0.5 and c.is_empty():
				return {"text": "Débrancher le fût de %s vide" % mq, "job": "keg_out", "time": 1.0, "verb": "Débranchement"}
			if left >= 0.0:
				return {"text": "Fût de %s : encore %d demis" % [mq, int(left)], "job": "hint", "time": 1.0}
			return {}
		"glaciere":
			if actor.get("focus") == p:
				_door_hold = 0.3
			var c: Dictionary = actor.carry
			var n := Game.cans_total()
			if c.get("kind", "") == "packs":
				if not (c.get("due", {}) as Dictionary).is_empty():
					return {"text": "Ces packs ne sont pas payés", "job": "hint", "time": 1.0}
				var cans := Supermarche.cans_in(c)
				if n >= Game.COOLER_CAP:
					return {"text": "Le frigo est plein (%d canettes)" % n, "job": "hint", "time": 1.0}
				if _unpacker == actor:
					return {"text": "Rangement… (%d/%d)" % [n, Game.COOLER_CAP], "job": "hint", "time": 1.0}
				return {"text": "Ranger %d canettes dans le frigo (%d/%d)" % [mini(cans, Game.COOLER_CAP - n), n, Game.COOLER_CAP], "job": "ranger", "time": 0.0}
			if c.get("kind", "") == "canette":
				return {"text": "Remettre la canette de %s dans le frigo" % Catalog.DRINKS[c.drink].marque, "job": "can_back", "time": 0.0}
			if not c.is_empty():
				return {}
			if n <= 0:
				return {"text": "Frigo vide : va acheter des packs au Carrefourre (à gauche en sortant)", "job": "hint", "time": 1.0}
			var cdn := can_to_take()
			return {"text": "Prendre une %s (%d au frigo)" % [Catalog.DRINKS[cdn].marque, int(Game.cans[cdn])], "job": "canette", "time": 0.0}
		"plonge":
			var dirty := int(actor.carry.get("verres", 0)) if actor.carry.get("kind", "") == "verres" else 0
			if dirty > 0:
				return {"text": "Laver %d verre%s" % [dirty, "s" if dirty > 1 else ""], "job": "wash", "time": 0.5 + dirty * 0.35, "verb": "Plonge"}
			return {"text": "La plonge : rapporte ici les verres sales (%d propres)" % Game.glasses_clean, "job": "hint", "time": 1.0}
	return {}


func point_done(p: BarPoint, actor: Node, a: Dictionary) -> void:
	var d := drink_of(p.index)
	match a.job:
		"take_glass":
			if Game.glasses_clean > 0 and (actor.carry as Dictionary).is_empty():
				_take_glass()
				actor.carry = {"kind": "verre", "drink": "", "fill": 0.0}
				Sfx.play_at("click", p.global_position, 1.9, -12.0)
				refresh()
		"keg_in":
			Game.taps[p.index] = {"drink": str(actor.carry.drink), "left": KEG_SERVINGS}
			actor.carry = {}
			Sfx.play_at("unlock", p.global_position)
			refresh()
			if kegs[p.index] and actor.has_method("land_on"):
				actor.land_on(kegs[p.index])
		"keg_out":
			var kp: Vector3 = kegs[p.index].global_position if kegs[p.index] else p.global_position
			Game.taps[p.index] = Game._no_keg()
			actor.carry = {"kind": "fut", "drink": d, "full": false}
			if actor.has_method("take_from"):
				actor.take_from(kp)
			Sfx.play_at("thud", p.global_position, 1.4, -6.0)
			refresh()
		"ranger":
			# He opens the top pack and the cans go in one by one (_unpack_tick).
			_unpacker = actor
			_unpack_t = 0.1
		"canette":
			var cd := can_to_take()
			if cd != "" and (actor.carry as Dictionary).is_empty() and take_can(cd):
				actor.carry = {"kind": "canette", "drink": cd}
				if actor.has_method("take_from"):
					actor.take_from(last_taken)
				Sfx.play_at("click", p.global_position, 1.4, -10.0)
		"can_back":
			var bd: String = actor.carry.drink
			Game.cans[bd] = int(Game.cans.get(bd, 0)) + 1
			actor.carry = {}
			last_slot = -1
			refresh()
			var sk := last_slot
			var slot := _cans.get_node_or_null("c%d" % sk) as Node3D if sk >= 0 else null
			if slot and actor.has_method("land_on"):
				actor.land_on(slot, func() -> void: slot.visible = _can_shown[sk] != "")
		"wash":
			var n := int(actor.carry.get("verres", 0))
			actor.carry = {}
			Game.glasses_clean += n
			Sfx.play_at("splat", p.global_position, 1.8, -6.0)
			refresh()
