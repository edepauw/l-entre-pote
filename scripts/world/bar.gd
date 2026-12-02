class_name Bar
extends Node3D

## Everything that happens behind the zinc, on the counter model (props: bar/comptoir).
## - take a clean glass from the mat ([E]), it comes into your hand;
## - aim at the right tap and hold [E]: the glass goes under the spout, the lever is
##   pulled; let go at the white line and the full glass comes back into your hand;
## - kegs under the counter feed the taps, they run dry and must be swapped;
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
var _was_running := false


static func of(world: Node) -> Bar:
	for p in world.get_tree().get_nodes_in_group("bar"):
		if p.counter != null and p.is_inside_tree():
			return p
	return null


static func drink_of(i: int) -> String:
	for d in Catalog.DRINKS:
		if int(Catalog.DRINKS[d].tap) == i:
			return d
	return ""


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
	for i in 3:
		var d := drink_of(i)
		var have: bool = float(Game.kegs.get(d, -1.0)) >= 0.0
		if have and kegs[i] == null:
			var k := Props.blend("bar/fut")
			k.position = keg_pos(i)
			k.rotation.y = randf() * TAU
			_tint_keg(k, d)
			add_child(k)
			kegs[i] = k
		elif not have and kegs[i] != null:
			kegs[i].queue_free()
			kegs[i] = null
	for c in _rack.get_children():
		c.queue_free()
	var n := mini(Game.glasses_clean, 12)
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


func _tint_keg(k: Node3D, d: String) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Catalog.DRINKS[d].color
	m.roughness = 0.4
	for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src and src.resource_name == "bande":
				mi.set_surface_override_material(s, m)


func keg_left(d: String) -> float:
	return float(Game.kegs.get(d, -1.0))


func available(d: String) -> bool:
	return keg_left(d) >= 0.5


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	var running := false
	var running_fill := 0.0
	for i in 3:
		var target: float = LEVER_PULL if _pouring[i] else 0.0
		_pull[i] = move_toward(_pull[i], target, delta * 6.0)
		if levers[i]:
			(levers[i] as Node3D).rotation.x = _pull[i]
		var st: MeshInstance3D = _streams[i]
		var g: Glass = under[i]
		st.visible = _pouring[i] and absf(_pull[i]) > 0.3 and available(drink_of(i))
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
		if not available(d) or who.get("carry") == null or who.carry.get("kind", "") != "verre" or who.carry.get("drink", "") != "":
			return
		who.carry = {}
		var g := Glass.make(false, true)
		g.set_drink(d)
		g.position = Vector3(tap_x(i), 1.066, -0.04)
		add_child(g)
		under[i] = g
		Sfx.play_at("click", g.global_position, 1.7, -12.0)
	var g: Glass = under[i]
	if g.drink != d and g.fill > 0.02:
		return
	g.set_drink(d)
	_pouring[i] = true
	if absf(_pull[i]) < 0.3:
		return
	if not available(d):
		_sputter(i)
		return
	var add := delta * FILL_SPEED
	_drain(d, add)
	if g.fill + add > 1.0:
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
	if Game.glasses_clean <= 0 or not available(d):
		return false
	_take_glass()
	_drain(d, 0.9)
	refresh()
	return true


func _drain(d: String, amount: float) -> void:
	var before := keg_left(d)
	Game.kegs[d] = maxf(0.0, before - amount)
	if before >= 0.5 and keg_left(d) < 0.5:
		Game.notify("Jean-Mi (habitué)", "Patron ! %s fait pschitt, le fût est vide ! Faut changer le fût sous le zinc." % Catalog.DRINKS[d].name.capitalize())
	elif before >= 5.0 and keg_left(d) < 5.0:
		Game.notify("Jean-Mi (habitué)", "Psst, il reste à peine 5 demis de %s. Pense à en commander dans l'appli Boissons." % d)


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
	var d := drink_of(p.index)
	var dn: String = Catalog.DRINKS[d].name if d != "" else ""
	match p.kind:
		"tap":
			var g: Glass = under[p.index]
			var c: Dictionary = actor.carry
			if keg_left(d) < 0.0:
				return {"text": "Robinet de %s : pas de fût branché" % d, "job": "hint", "time": 1.0}
			if not available(d):
				return {"text": "Le fût de %s est vide : change-le sous le comptoir" % d, "job": "hint", "time": 1.0}
			if g:
				if not c.is_empty():
					return {"text": "Un verre attend sous ce robinet", "job": "hint", "time": 1.0}
				return {"text": "Finir de tirer %s" % dn, "job": "pour", "time": 9999.0}
			if c.get("kind", "") == "verre" and c.get("drink", "") == "":
				return {"text": "Tirer %s" % dn, "job": "pour", "time": 9999.0}
			if c.get("kind", "") == "verre":
				return {"text": "Tu as déjà un verre plein en main", "job": "hint", "time": 1.0}
			return {"text": "Robinet de %s : prends d'abord un verre propre" % d, "job": "hint", "time": 1.0}
		"tapis":
			var c: Dictionary = actor.carry
			if not c.is_empty():
				return {}
			if Game.glasses_clean <= 0:
				return {"text": "Plus de verre propre : lave les sales à la plonge", "job": "hint", "time": 1.0}
			return {"text": "Prendre un verre propre", "job": "take_glass", "time": 0.0}
		"keg":
			var left := keg_left(d)
			var c: Dictionary = actor.carry
			if c.get("kind", "") == "fut" and c.get("full", false):
				if c.drink != d:
					return {"text": "Ce fût de %s va sous le robinet de %s" % [c.drink, c.drink], "job": "hint", "time": 1.0}
				if left < 0.0:
					return {"text": "Brancher le fût de %s" % d, "job": "keg_in", "time": 1.4, "verb": "Branchement"}
				return {"text": "Le fût de %s n'est pas encore vide (%d demis)" % [d, int(left)], "job": "hint", "time": 1.0}
			if left >= 0.0 and left < 0.5 and c.is_empty():
				return {"text": "Débrancher le fût de %s vide" % d, "job": "keg_out", "time": 1.0, "verb": "Débranchement"}
			if left >= 0.0:
				return {"text": "Fût de %s : encore %d demis" % [d, int(left)], "job": "hint", "time": 1.0}
			return {}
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
			actor.carry = {}
			Game.kegs[d] = KEG_SERVINGS
			Sfx.play_at("unlock", p.global_position)
			refresh()
		"keg_out":
			Game.kegs[d] = -1.0
			actor.carry = {"kind": "fut", "drink": d, "full": false}
			Sfx.play_at("thud", p.global_position, 1.4, -6.0)
			refresh()
		"wash":
			var n := int(actor.carry.get("verres", 0))
			actor.carry = {}
			Game.glasses_clean += n
			Sfx.play_at("splat", p.global_position, 1.8, -6.0)
			refresh()
