class_name Placeable
extends Node3D

## An item placed freely in the hangar: attraction (earns, wears out) or decoration.

signal broke(p: Placeable)

var id := ""
var data := {}
var level := 0
var model: Node3D
var body: StaticBody3D
var size := Vector2(1, 1)
var height := 1.0
var slot_defs: Array = []
var slot_users: Array = []
var cash := 0
var wear := 0.0
## How fast it wears (second-hand machines wear faster).
var reliability := 1.0
## Best score on this machine and who holds it ("Patron" or a client's name).
var record := 0
var record_who := ""
var broken := false
var light: Light3D
var _coins: Node3D
var _flies: Node3D
var _shake_t := 0.0
var _rattle := 0.0
var _smoke: GPUParticles3D
var _punch := 0.0


static func create(item_id: String) -> Placeable:
	var p := Placeable.new()
	p.id = item_id
	p.data = Catalog.item(item_id)
	p._build()
	return p


func is_attraction() -> bool:
	return data.get("kind", "") == "attraction"


func _build() -> void:
	model = Props.build(id)
	add_child(model)
	var bb := Props.bounds(model)
	size = data.get("size", Vector2(maxf(bb.size.x, 0.4), maxf(bb.size.z, 0.4)))
	height = float(data.get("height", maxf(bb.size.y, 0.3)))
	if not data.get("flat", false):
		body = StaticBody3D.new()
		body.collision_layer = Geo.LAYER_WORLD
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(size.x, minf(height, 2.2), size.y)
		cs.shape = sh
		cs.position.y = sh.size.y * 0.5
		body.add_child(cs)
		body.set_meta("placeable", self)
		add_child(body)
	slot_defs = Props.slots(id) if is_attraction() else []
	slot_users.resize(slot_defs.size())
	if data.has("light"):
		var l := OmniLight3D.new()
		l.light_color = data.light
		l.light_energy = 0.0
		l.omni_range = 5.0 if id != "boule" else 9.0
		l.position = Vector3(0, minf(height, 2.2) + 0.2, 0.3)
		l.shadow_enabled = false
		add_child(l)
		light = l
	if is_attraction():
		_coins = Node3D.new()
		_coins.position = Vector3(size.x * 0.5 - 0.15, minf(height, 1.2) + 0.02, size.y * 0.5 - 0.1)
		if id == "comptoir":
			_coins.position = Vector3(1.2, 1.32, 0.2)
		elif id == "table_camping":
			_coins.position = Vector3(0.45, 1.12, -0.05)
		add_child(_coins)
	add_to_group("placeable")
	add_to_group("holdable")


# ---------------------------------------------------------------- use by clients

func free_slot() -> int:
	if broken:
		return -1
	for i in slot_users.size():
		if slot_users[i] == null or not is_instance_valid(slot_users[i]):
			return i
	return -1


func reserve(i: int, who: Node) -> void:
	slot_users[i] = who


func release(who: Node) -> void:
	for i in slot_users.size():
		if slot_users[i] == who:
			slot_users[i] = null


func slot_world(i: int) -> Array:
	var d: Array = slot_defs[i]
	return [global_transform * (d[0] as Vector3), global_transform * (d[1] as Vector3)]


func users() -> int:
	var n := 0
	for u in slot_users:
		if u != null and is_instance_valid(u):
			n += 1
	return n


func is_full() -> bool:
	return cash >= int(data.get("cap", 50))


## A client finished a round. Returns "ok", "plein" or "cassé".
## One use paid into the till: data.earn, or `earn` when given (a beer's price).
func use_done(rough := 1.0, earn := -1) -> String:
	if broken:
		return "cassé"
	var res := "ok"
	if is_full():
		res = "plein"
	else:
		cash = mini(cash + (int(data.earn) if earn < 0 else earn), int(data.cap))
	add_wear(float(data.get("wear", 2.0)) * randf_range(0.6, 1.4) * rough)
	if id == "poing":
		_punch = 1.0
		var sc: Label3D = model.find_child("Score", true, false)
		if sc:
			sc.text = str(randi_range(120, 999))
	_refresh()
	return res


func add_wear(amount: float) -> void:
	if broken:
		return
	wear = minf(100.0, wear + amount * reliability)
	if wear >= 100.0:
		broken = true
		Sfx.play_at("thud", global_position, 0.6)
		Sfx.play_at("deny", global_position, 0.7)
		for i in slot_users.size():
			slot_users[i] = null
		broke.emit(self)
	_refresh()


func _refresh() -> void:
	if not is_attraction():
		return
	var ratio := float(cash) / float(data.get("cap", 50))
	var want := 0 if cash <= 0 else clampi(int(ratio * 10.0) + 1, 1, 11)
	while _coins.get_child_count() < want:
		var k := _coins.get_child_count()
		var c := Geo.cyl(_coins, 0.09, 0.03, Vector3(randf_range(-0.04, 0.04) + (k % 3) * 0.05 - 0.05, 0.016 + (k / 3) * 0.032, randf_range(-0.04, 0.04)), Geo.std(Color(1.0, 0.8, 0.25), 0.3, 0.9))
		c.rotation.y = randf() * TAU
	while _coins.get_child_count() > want:
		var c := _coins.get_child(_coins.get_child_count() - 1)
		_coins.remove_child(c)
		c.queue_free()
	# No text over the machine: a broken one smokes and shudders, a worn one rattles now
	# and then, dirty toilets draw flies, a full till overflows with coins.
	var dirty: bool = data.get("upkeep", "") == "menage" and (broken or wear > 70.0)
	if dirty and _flies == null:
		_flies = _make_flies()
		add_child(_flies)
	elif not dirty and _flies:
		_flies.queue_free()
		_flies = null
	if broken and _smoke == null and not dirty:
		_smoke = _make_smoke()
		add_child(_smoke)
	elif not broken and _smoke:
		_smoke.queue_free()
		_smoke = null


## Wobble of a machine in trouble: a broken one shudders all the time, a worn one gives
## a rattle (with a creak) every few seconds. Flies circle dirty toilets.
func _animate_state(delta: float) -> void:
	if model == null:
		return
	var amp := 0.0
	if broken:
		_shake_t += delta
		amp = 0.012 + 0.01 * absf(sin(_shake_t * 1.3))
	elif wear > 70.0 and data.get("upkeep", "") != "menage":
		_rattle -= delta
		if _rattle <= -0.45:
			_rattle = randf_range(3.0, 6.0)
			Sfx.play_at("slide", global_position, randf_range(0.35, 0.5), -14.0)
		if _rattle < 0.0:
			_shake_t += delta
			amp = 0.008
	if amp > 0.0:
		model.position.x = sin(_shake_t * 61.0) * amp
		model.position.z = cos(_shake_t * 47.0) * amp * 0.7
		model.rotation.z = sin(_shake_t * 53.0) * amp * 0.8
	elif model.position.x != 0.0 or model.rotation.z != 0.0:
		model.position.x = 0.0
		model.position.z = 0.0
		model.rotation.z = 0.0
	if light and broken:
		light.light_energy = 0.0 if fmod(_shake_t, 1.7) < 0.25 else light.light_energy
	if _flies:
		var t := Time.get_ticks_msec() / 1000.0
		for i in _flies.get_child_count():
			var f := _flies.get_child(i) as Node3D
			var k := float(i) * 1.9
			f.position = Vector3(cos(t * (3.0 + k * 0.3) + k) * (0.25 + 0.1 * sin(t + k)), 0.15 * sin(t * 4.0 + k), sin(t * (2.6 + k * 0.4) + k) * 0.25)


func _make_flies() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, minf(height, 1.2) + 0.25, 0)
	var m := Geo.std(Color(0.05, 0.05, 0.06), 0.6)
	for i in 5:
		Geo.sphere(n, 0.018, Vector3.ZERO, m)
	return n


func _make_smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 2.0
	p.position = Vector3(0, minf(height, 2.2), 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.color = Color(0.25, 0.25, 0.27, 0.7)
	p.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.3, 0.32, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.draw_pass_1 = mesh
	return p


# ---------------------------------------------------------------- hold actions

func hold_action(actor: Node) -> Dictionary:
	var fr := frigo()
	if fr:
		return fr.hold_action(actor)
	if data.get("junk", false):
		var r: String = actor.get("role") if actor.get("role") != null else "patron"
		if r == "patron":
			return {"text": "Débarrasser %s" % str(data.name).to_lower(), "time": 2.4, "job": "debarras", "verb": "Débarras"}
		return {}
	if data.get("kind", "") == "trash" and actor.get("carry") != null and actor.carry.get("kind", "") == "fut" and not actor.carry.get("full", true):
		return {"text": "Jeter le fût vide", "time": 0.8, "job": "jeter", "verb": "Poubelle"}
	if data.get("kind", "") == "trash" and actor.get("carry") != null and actor.carry.get("kind", "") == "vides":
		var nv: int = (actor.carry.get("drinks", []) as Array).size()
		return {"text": "Jeter %s" % ("la canette vide" if nv <= 1 else "les %d canettes vides" % nv), "time": 0.0, "job": "jeter", "verb": "Poubelle"}
	if data.get("kind", "") == "trash" and actor.get("carry") != null and actor.carry.get("kind", "") == "carton_vide":
		var n := int(actor.carry.get("n", 1))
		return {"text": "Jeter %s" % ("le carton vide" if n <= 1 else "les %d cartons vides" % n), "time": 0.0, "job": "jeter", "verb": "Poubelle"}
	if not is_attraction():
		return {}
	var role: String = actor.get("role") if actor.get("role") != null else "patron"
	# Toilets get dirty rather than worn: the cleaner looks after them, mop in hand.
	if data.get("upkeep", "") == "menage":
		if broken and role in ["patron", "maintenance", "menage"]:
			return {"text": "Déboucher %s" % data.name, "time": 2.4, "job": "repair", "verb": "Débouchage"}
		if wear > 45.0 and role in ["patron", "menage"]:
			return {"text": "Nettoyer %s" % data.name, "time": 1.6, "job": "clean", "verb": "Nettoyage"}
		return {}
	if broken and role in ["patron", "maintenance"]:
		return {"text": "Réparer %s" % data.name, "time": 2.4, "job": "repair", "verb": "Réparation"}
	if role == "patron" and not broken and Catalog.GAMES.has(id):
		var rival := challenger()
		if rival:
			return {"text": "Relever le défi de %s (mise %s)" % [rival.display_name, Game.fmt(rival.bet)], "time": 0.4, "job": "duel", "verb": "Défi"}
	if cash > 0 and role in ["patron", "caisse"]:
		return {"text": "Récupérer %s" % Game.fmt(cash), "time": clampf(0.5 + cash / 60.0, 0.6, 1.6), "job": "cash", "verb": "Encaissement"}
	if wear > 45.0 and role in ["patron", "maintenance"]:
		return {"text": "Entretenir %s" % data.name, "time": 1.4, "job": "repair", "verb": "Entretien"}
	if role == "patron" and Catalog.GAMES.has(id):
		var rec := ("record %d (%s)" % [record, "toi" if record_who == "Patron" else record_who]) if record > 0 else "pas encore de record"
		return {"text": "Jouer · %s" % rec, "time": 0.4, "job": "play", "verb": "Partie"}
	return {}


func hold_done(actor: Node, action: Dictionary) -> void:
	var fr := frigo()
	if fr:
		fr.hold_done(actor, action)
		return
	match action.job:
		"play", "duel":
			var hud: Hud = actor.world.hud if actor.get("world") else null
			if hud:
				hud.start_minigame(self, challenger() if action.job == "duel" else null)
			return
		"debarras":
			Game.add_money(25, "Trouvé dans un carton")
			Game.toast.emit("Cartons débarrassés : 25 € trouvés dedans", UiTheme.GOOD)
			Sfx.play_at("paper", global_position)
			remove_from_group("placeable")
			var w := get_parent()
			while w and not (w is World):
				w = w.get_parent()
			queue_free()
			if w:
				w.request_bake()
			return
		"jeter":
			actor.carry = {}
			Sfx.play_at("thud", global_position, 0.8)
		"cash":
			var amount := cash
			cash = 0
			Game.add_money(amount, "Caisse · %s" % data.get("name", "?"))
			if actor.has_method("collect_fx"):
				actor.collect_fx(global_position + Vector3(0, 1.0, 0), amount)
			Sfx.play_at("cash", global_position)
		"repair":
			if broken:
				Game.tonight.repairs += 1
			broken = false
			wear = 0.0
			Sfx.play_at("unlock", global_position)
		"clean":
			wear = 0.0
			Game.tonight.cleaned = int(Game.tonight.get("cleaned", 0)) + 1
			Sfx.play_at("sparkle", global_position)
	_refresh()


func _process(delta: float) -> void:
	if light:
		var night := 1.0 - World.daylight
		light.light_energy = lerpf(0.0, 2.2 if id != "boule" else 3.0, night)
	var nl: Light3D = model.get_node_or_null("NightLight")
	if nl:
		nl.light_energy = lerpf(0.6, 2.5, 1.0 - World.daylight)
	if id == "boule":
		var ball := model.get_node_or_null("Ball") as Node3D
		if ball:
			ball.rotation.y += delta * 1.2
		if light:
			light.light_color = Color.from_hsv(fmod(Time.get_ticks_msec() / 3000.0, 1.0), 0.6, 1.0)
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta * 3.0)
		var pad := model.get_node_or_null("Pad") as Node3D
		if pad:
			pad.rotation.x = -sin(_punch * PI) * 0.7
	_animate_state(delta)
	if _smoke and randf() < delta * 1.5:
		Sfx.play_at("blip", global_position, randf_range(2.0, 3.0), -14.0)


## The fridge it is (petit_frigo, grand_frigo), else null.
func frigo() -> Frigo:
	return model.get_node_or_null("Frigo") as Frigo if model else null


func save_data() -> Dictionary:
	var fr := frigo()
	if fr:
		var d := _save_base()
		d["frigo"] = fr.save_cans()
		return d
	return _save_base()


func _save_base() -> Dictionary:
	return {"id": id, "x": snappedf(position.x, 0.01), "y": snappedf(position.y, 0.01), "z": snappedf(position.z, 0.01), "r": snappedf(rotation.y, 0.001), "lv": level, "cash": cash, "wear": snappedf(wear, 0.1), "broken": broken, "rel": reliability, "rec": record, "rec_who": record_who}


func load_data(d: Dictionary) -> void:
	cash = int(d.get("cash", 0))
	wear = float(d.get("wear", 0.0))
	broken = bool(d.get("broken", false))
	reliability = float(d.get("rel", 1.0))
	record = int(d.get("rec", 0))
	record_who = str(d.get("rec_who", ""))
	if frigo() and d.has("frigo"):
		frigo().load_cans(d.frigo)
	_show_record()
	_refresh()


# ---------------------------------------------------------------- records and bets

## A client waiting at this machine to challenge the boss, if any.
func challenger() -> Npc:
	for n in get_tree().get_nodes_in_group("npc"):
		if n is Npc and n.state == "defi" and n.defi_machine == self:
			return n
	return null


func _show_record() -> void:
	pass


## How much a boss record draws people to this machine (1 = no effect).
func record_pull() -> float:
	return 1.0 + float(record) / 1000.0 if record_who == "Patron" else 1.0


## The boss finished a game here (against `rival` or alone).
func game_result(score: int, rival: Npc) -> void:
	if score > record:
		var beaten := record_who if record_who != "Patron" else ""
		record = score
		record_who = "Patron"
		_show_record()
		Game.add_reputation(0.6)
		Game.toast.emit("Nouveau record : %s, %d" % [data.name, score], UiTheme.GOLD)
		if beaten != "":
			Game.notify(beaten, "Ok ok, t'as repris le record au %s… Je reviendrai." % data.name)
	if rival == null or not is_instance_valid(rival):
		return
	rival.duel_over(score > rival.defi_score)


## A client may beat the boss's record while playing.
func client_try_record(n: Npc) -> void:
	if record_who != "Patron" or record <= 0:
		if record == 0 and randf() < 0.15:
			record = int(250 + randf() * 400)
			record_who = n.display_name
			_show_record()
		return
	var chance := 0.25 * pow(1.0 - float(record) / 1000.0, 2.0)
	if randf() < chance:
		record = mini(999, record + randi_range(5, 60))
		record_who = n.display_name
		_show_record()
		n.avatar.gesture("emote-yes", 1.5)
		Game.notify(n.display_name, "J'ai battu ton record au %s : %d ! Viens le reprendre si t'es cap'." % [data.name, record])
