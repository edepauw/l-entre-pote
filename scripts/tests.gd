class_name Tests
extends RefCounted

## Automated checks. Run with:  -- --test=<name> [--out=<png prefix>]
## Names: menu, start, ragdoll, trouble, build, night, phone, gallery, all

static var _main: Node
static var _out := ""
static var _fails := 0


static func run(main: Node, which: String) -> void:
	_main = main
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	Game.delete_save()
	var list := [which] if which != "all" else ["salle", "start", "futs", "travaux", "deco", "marche", "plafond", "machines", "jeux", "besoins", "ragdoll", "trouble", "build", "staff", "night", "phone", "compta"]
	for t in list:
		print("== %s" % t)
		match t:
			"menu":
				await wait(1.0)
				await shot("menu")
			"start": await _start()
			"ragdoll": await _ragdoll()
			"trouble": await _trouble()
			"build": await _build()
			"staff": await _staff()
			"night": await _night()
			"phone": await _phone()
			"compta": await _compta()
			"gallery": await _gallery()
			"vue": await _vue()
			"potes": await _potes()
			"futs": await _futs()
			"travaux": await _travaux()
			"deco": await _deco()
			"apps": await _apps()
			"appstore": await _appstore()
			"marche": await _marche()
			"plafond": await _plafond()
			"machines": await _machines()
			"jeux": await _jeux()
			"besoins": await _besoins()
			"salle": await _salle()
			"tireuse": await _tireuse()
			"tables": await _tables()
			"frigo": await _frigo()
			"route": await _route()
			"rue": await _rue()
			"poings": await _poings()
			"emporter": await _emporter()
			"vides": await _vides()
			"prendre": await _prendre()
			"traits": await _traits()
			"ventre": await _ventre()
			"foule": await _foule()
			"chantier": await _chantier()
			"entree": await _entree()
			"paiement": await _paiement()
			"prise": await _prise()
		if _main.world:
			_main.teardown()
			await wait(0.3)
		Game.delete_save()
	print("TESTS DONE (%d échec%s)" % [_fails, "" if _fails == 1 else "s"])
	main.get_tree().quit(1 if _fails > 0 else 0)


static func check(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	print(("OK   " if cond else "FAIL ") + what)


## The whole bar service, through real aiming and [E]: pull the right lever, stop at the
## line, slide the glass to the client, watch him drink, pick the empty glass up, wash it.
static func _serve_pint(w: World, n: Npc) -> void:
	var pl: Player = w.player
	var bar := Bar.of(w)
	check(bar != null, "le comptoir a sa tireuse")
	if bar == null:
		return
	var pc2: Vector3 = n.global_position
	eyes(w, Vector3(pc2.x, 0.1, World.BAR_START.z - 1.05), n.global_position + Vector3(0, 1.0, 0))
	await wait(0.3)
	check(pl.focus == n and pl.focus_action.get("job", "") == "hint", "sans verre en main, le client dit ce qu'il veut (%s)" % pl.focus_action.get("text", "rien"))
	check(n.need_bubble.visible and n.need_bubble.need() == "commande", "sa bulle montre un petit verre de sa boisson")
	var tap: BarPoint = null
	var mat: BarPoint = null
	for t in w.get_tree().get_nodes_in_group("bar_point"):
		if t.kind == "tap" and t.bar == bar and Bar.drink_of(t.index) == n.order:
			tap = t
		if t.kind == "tapis" and t.bar == bar:
			mat = t
	var clean := Game.glasses_clean
	eyes(w, Vector3(mat.global_position.x, 0.1, mat.global_position.z - 0.7), mat.global_position)
	await wait(0.3)
	check(pl.focus == mat and pl.focus_action.get("job", "") == "take_glass", "le patron vise le tapis à verres (%s)" % pl.focus_action.get("text", "rien"))
	await tap_e()
	check(pl.carry.get("kind", "") == "verre" and Game.glasses_clean == clean - 1, "un verre propre arrive en main")
	var keg := bar.keg_left(n.order)
	eyes(w, Vector3(tap.global_position.x, 0.1, tap.global_position.z - 0.75), tap.global_position)
	await wait(0.3)
	check(pl.focus == tap and pl.focus_action.get("job", "") == "pour", "le patron vise le levier (%s)" % pl.focus_action.get("text", "rien"))
	Input.action_press("interact")
	var frames := 0
	while (bar.under[tap.index] == null or bar.under[tap.index].fill < 0.89) and frames < 900:
		await _main.get_tree().physics_frame
		frames += 1
		if frames == 100:
			await shot("tirage")
	Input.action_release("interact")
	await wait(0.3)
	check(bar.under[tap.index] == null and pl.carry.get("kind", "") == "verre", "lâché : le verre revient dans la main")
	check(pl.carry.get("quality", "") == "parfait", "bière tirée pile au trait (%.2f)" % float(pl.carry.get("fill", -1.0)))
	await shot("verre_en_main")
	check(bar.keg_left(n.order) < keg - 0.5, "le fût a baissé (%.1f -> %.1f)" % [keg, bar.keg_left(n.order)])
	check(absf(bar._pull[tap.index]) < 0.05, "le levier est revenu")
	eyes(w, Vector3(pc2.x, 0.1, World.BAR_START.z - 1.05), n.global_position + Vector3(0, 1.0, 0))
	await wait(0.3)
	check(pl.focus == n and pl.focus_action.get("job", "") == "give", "le patron sert le client (%s)" % pl.focus_action.get("text", "rien"))
	await tap_e()
	await wait(0.5)
	check(pl.carry.is_empty(), "un seul appui : le verre est donné")
	check(n.state == "boire" and n._glass != null, "le client a son verre en main (%s)" % n.state)
	await wait(4.5)
	check(n.global_position.distance_to(pc2) > 1.0, "il part boire ailleurs (%.1f m · %s, vers %s, arrivé %s, occupé %s, équilibre %s)" % [
		n.global_position.distance_to(pc2), n.state, n._dest, n.arrived(), n.avatar.busy(), n.avatar.balance.active])
	eyes(w, n.global_position + Vector3(1.4, 0.1, 1.4), n.global_position + Vector3(0, 1.2, 0))
	await wait(0.5)
	await shot("client_verre")
	n.timer = 0.0
	var dirty := []
	for k in 16:
		await wait(0.5)
		dirty = w.get_tree().get_nodes_in_group("dirty_glass")
		if dirty.size() > 0:
			break
	check(dirty.size() > 0, "il repose son verre vide")
	if dirty.size() > 0:
		var dg: Node3D = dirty[0]
		# Stand next to it (pushed out of any furniture), then look at it again.
		eyes(w, dg.global_position + Vector3(0.9, 0.1 - dg.global_position.y, 0.9), dg.global_position)
		await wait(0.4)
		w.player.look_at_point(dg.global_position)
		await wait(0.2)
		await shot("verre_sale")
		check(pl.focus == dg, "le patron vise le verre sale (%s)" % pl.focus_action.get("text", "rien"))
		await tap_e()
		check(pl.carry.get("verres", 0) == 1, "verre ramassé")
		var sink: BarPoint = null
		for t in w.get_tree().get_nodes_in_group("bar_point"):
			if t.kind == "plonge" and t.bar == bar:
				sink = t
		eyes(w, Vector3(sink.global_position.x, 0.1, sink.global_position.z - 0.7), sink.global_position)
		await wait(0.3)
		check(pl.focus == sink and pl.focus_action.get("job", "") == "wash", "la plonge (%s)" % pl.focus_action.get("text", "rien"))
		var before := Game.glasses_clean
		await tap_e()
		await wait(1.3)
		check(Game.glasses_clean == before + 1 and pl.carry.is_empty(), "un appui suffit : verre lavé et remis sur le tapis")


static func wait(sec: float) -> void:
	await _main.get_tree().create_timer(sec).timeout


static func shot(tag: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	_main.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, tag])


## A fresh game. Most tests want room to place machines: the three small zones around the
## starting room are already cleared unless `small` asks for the real first day.
static func _new_game(small := false, empty := false) -> World:
	Game.reset()
	if not small:
		Game.zones_cleared = ["z_arriere", "z_ouest", "z_atelier"]
	if not empty:
		# Most tests start from a bar already set up: counter, shelf, two kegs, glasses.
		Game.taps = [{"drink": "", "left": -1.0}, {"drink": "schwep", "left": 30.0}, {"drink": "kro", "left": 30.0}]
		Game.glasses_clean = 10
		Game.glasses_total = 10
		Game.ever_opened = true
		Game.money = 600
	await _main.start_world(false)
	var w: World = _main.world
	if not empty:
		w.place_item("etagere", World.BAR_START + Vector3(0, 0, -1.75), 0.0, 0)
		w.place_item("comptoir", World.BAR_START, 0.0, 0)
		w.place_item("mange_debout", Vector3(-3.6, 0, 9.6), 0.0, 0)
		w.request_bake()
	await wait(1.5)
	return w


## Taps [E] once, like a player pressing the key.
static func tap_e() -> void:
	Input.action_press("interact")
	await _main.get_tree().physics_frame
	await _main.get_tree().physics_frame
	Input.action_release("interact")
	await _main.get_tree().physics_frame


## A point given relative to the zinc (where it stands on the first day).
static func _bar(off: Vector3) -> Vector3:
	return World.BAR_START + off


## Overview camera for screenshots (the game itself is first person).
static func look(w: World, at: Vector3, dist := 14.0, yaw := 0.0) -> void:
	var cam := w.get_node_or_null("TestCam") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "TestCam"
		cam.fov = 45.0
		w.add_child(cam)
	var back := Vector3(0, 0, 1).rotated(Vector3.UP, yaw)
	var pitch := deg_to_rad(52.0)
	cam.global_position = at + back * cos(pitch) * dist + Vector3.UP * sin(pitch) * dist
	cam.look_at(at, Vector3.UP)
	cam.current = true


## Put the boss somewhere, looking at a point, through his own eyes.
static func eyes(w: World, pos: Vector3, target: Vector3) -> void:
	w.player.global_position = pos
	w.player.velocity = Vector3.ZERO
	w.player.look_at_point(target)
	w.player.camera.current = true


## Kegs: an empty one is unplugged, thrown away, a new one delivered, carried and plugged.
static func _futs() -> void:
	var w := await _new_game()
	var pl: Player = w.player
	var bar := Bar.of(w)
	var pts := {}
	for t in w.get_tree().get_nodes_in_group("bar_point"):
		if t.bar == bar:
			pts["%s%d" % [t.kind, t.index]] = t
	var bi := Bar.tap_of("kro")
	Game.taps[bi].left = 0.0
	bar.refresh()
	var tap: BarPoint = pts["tap%d" % bi]
	eyes(w, Vector3(tap.global_position.x, 0.1, tap.global_position.z - 0.75), tap.global_position)
	await wait(0.6)
	eyes(w, Vector3(tap.global_position.x, 0.1, tap.global_position.z - 0.75), tap.global_position)
	await wait(0.3)
	check(pl.focus == tap and "vide" in pl.focus_action.get("text", ""), "fût vide : la tireuse le dit (%s)" % pl.focus_action.get("text", "rien"))
	var slot: BarPoint = pts["keg%d" % bi]
	eyes(w, Vector3(slot.global_position.x, 0.1, slot.global_position.z - 0.8), slot.global_position)
	await wait(0.3)
	await shot("futs_sous_comptoir")
	check(pl.focus == slot and pl.focus_action.get("job", "") == "keg_out", "débrancher le fût vide (%s)" % pl.focus_action.get("text", "rien"))
	Input.action_press("interact")
	await wait(1.3)
	Input.action_release("interact")
	check(pl.carry_kind() == "fut" and not pl.carry.full and Bar.tap_left(bi) < 0.0, "fût vide sur l'épaule")
	await wait(0.2)
	await shot("futs_porte")
	w.place_item("poubelle", Vector3(-6.0, 0, 1.6), 0.0, 0)
	await wait(0.2)
	var bin: Placeable = null
	for p in w.placed_root.get_children():
		if p is Placeable and p.id == "poubelle":
			bin = p
	eyes(w, bin.global_position + Vector3(0, 0.1, -1.4), bin.global_position + Vector3(0, 0.5, 0))
	await wait(0.3)
	check(pl.focus == bin and pl.focus_action.get("job", "") == "jeter", "jeter le fût vide (%s)" % pl.focus_action.get("text", "rien"))
	Input.action_press("interact")
	await wait(1.1)
	Input.action_release("interact")
	check(pl.carry.is_empty(), "fût jeté")
	Game.deliveries.append("fut_kro")
	w._spawn_day_things()
	await wait(0.3)
	var pc: Parcel = null
	for c in w.parcel_root.get_children():
		if c is Parcel and c.item_id == "fut_kro":
			pc = c
	eyes(w, pc.global_position + Vector3(0, 0.1, -1.5), pc.global_position + Vector3(0, 0.5, 0))
	await wait(0.3)
	await shot("futs_livraison")
	check(pl.focus == pc, "le fût livré devant la porte (%s)" % pl.focus_action.get("text", "rien"))
	Input.action_press("interact")
	await wait(1.1)
	Input.action_release("interact")
	await wait(0.4)
	check(pl.carry_kind() == "fut" and pl.carry.full and pl.carry.drink == "kro", "fût neuf sur l'épaule")
	eyes(w, Vector3(slot.global_position.x, 0.1, slot.global_position.z - 0.8), slot.global_position)
	await wait(0.3)
	check(pl.focus == slot and pl.focus_action.get("job", "") == "keg_in", "brancher le fût (%s)" % pl.focus_action.get("text", "rien"))
	Input.action_press("interact")
	await wait(1.7)
	Input.action_release("interact")
	check(pl.carry.is_empty() and absf(Bar.tap_left(bi) - Bar.KEG_SERVINGS) < 0.01, "fût branché, la blonde coule à nouveau")


## The room has walls; a zone is bought on the phone, cleared overnight, its wall gone.
static func _travaux() -> void:
	var w := await _new_game()
	var walls := w.zone_walls.get_child_count()
	check(walls > 0, "des murs autour de la salle (%d pièces)" % walls)
	eyes(w, Vector3(-11, 0.1, 5.5), Vector3(-11, 2.0, -2.0))
	await wait(0.6)
	await shot("murs_nord")
	eyes(w, Vector3(-1, 0.1, 4), Vector3(6, 2.0, 4))
	await wait(0.6)
	await shot("murs_est")
	var hit := _wall_between(w, Vector3(-15.5, 1.5, 0), Vector3(-15.5, 1.5, -5))
	check(hit, "on ne passe pas vers le coin des palettes")
	var ph: Phone = _main.hud.phone
	ph.open()
	await wait(0.7)
	ph.open_app("travaux")
	await wait(0.4)
	await shot("phone_travaux")
	Game.money = 20000
	var before := Game.money
	var cost := 0
	for z in Catalog.ZONES:
		if z.id == "z_nord":
			cost = int(z.cost)
	ph._works("z_nord")
	check(Game.works.has("z_nord") and Game.money == before - cost, "chantier commandé (%s)" % Game.fmt(Game.money))
	await wait(0.3)
	await shot("phone_travaux_prevu")
	ph.close()
	await wait(0.4)
	w.next_day()
	await wait(1.5)
	check(Game.zones_cleared.has("z_nord") and Game.works.is_empty(), "zone déblayée pendant la nuit")
	check(not _wall_between(w, Vector3(-15.5, 1.5, 0), Vector3(-15.5, 1.5, -5)), "la cloison a sauté")
	check(Game.messages[0].from == "Travaux" or Game.messages.any(func(m: Dictionary) -> bool: return m.from == "Travaux" and "terminé" in m.text), "SMS de fin de chantier")
	eyes(w, Vector3(-11, 0.1, 5.5), Vector3(-11, 2.0, -6.0))
	await wait(0.6)
	await shot("murs_apres")


static func _wall_between(w: World, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, Geo.LAYER_WORLD)
	var r := w.get_world_3d().direct_space_state.intersect_ray(q)
	return not r.is_empty()


## The room starts tired; wallpaper goes on wall by wall, floors cell by cell, and the
## clients (and their reviews) notice, relative to the bar's rank.
static func _deco() -> void:
	var w := await _new_game()
	var ugly := w.beauty()
	check(ugly < 0.0, "la salle commence moche (beauté %.2f)" % ugly)
	check(w.wall_runs.size() >= 4, "la salle a ses murs (%d)" % w.wall_runs.size())
	eyes(w, Vector3(-9, 0.1, 9.5), Vector3(-14, 1.6, -2))
	await wait(0.8)
	await shot("deco_avant")
	# Night with the ugly room at rank 1: lenient clients.
	Game.tonight.clients = 10
	Game.tonight.happy = 6
	w.next_day()
	await wait(0.6)
	var lenient := float(Game.grades.get("deco", 0.0))
	check(lenient >= 2.0, "au début, les clients sont indulgents sur la déco (%.1f étoiles)" % lenient)
	check(Game.reviews.size() > 0 and Game.reviews[0].has("cat"), "des avis par thème (%s)" % (Game.reviews[0].get("cat", "?") if Game.reviews.size() > 0 else "aucun"))
	# Wallpaper on the north wall, by aiming at it with the tool.
	Game.money = 5000
	w.builder.open()
	w.builder.set_tool("paint")
	w.builder.set_tool("paint:fleuri")
	eyes(w, Vector3(-9, 0.1, 5.0), Vector3(-9, 1.8, -2))
	await wait(0.5)
	check(w.builder.hover_run >= 0, "le mur visé s'allume (%s)" % w.builder.info)
	await shot("deco_visee")
	var money := Game.money
	var run := w.builder.hover_run
	w.builder._apply_tool(Vector3.ZERO, Vector3.ZERO)
	await wait(0.4)
	var key: String = w.wall_runs[run].keys[0] if run < w.wall_runs.size() else ""
	check(Game.money < money and Game.wall_finish.get(key, "") == "fleuri", "papier peint posé (%s)" % Game.fmt(money - Game.money))
	# Everything else: lambris, a wooden floor, and the room becomes lovely.
	for i in w.wall_runs.size():
		w.paint_run(i, ["lambris", "fleuri", "vert"][i % 3])
	for x in range(-18, 6):
		for z in range(-2, 12):
			w.structure.floors[Structure.key(0, x, z)] = "sol_parquet" if (x < -10) else "sol_damier"
	w.structure.rebuild()
	Game.ceiling = 2
	w.rebuild_zone_walls()
	w._beauty_t = -1.0
	var nice := w.beauty()
	check(nice > ugly + 2.0, "la salle est devenue belle (%.2f -> %.2f)" % [ugly, nice])
	w.builder.set_tool("floor")
	await wait(0.6)
	await shot("deco_sols")
	w.builder.close()
	eyes(w, Vector3(-9, 0.1, 9.5), Vector3(-14, 1.6, -2))
	await wait(0.8)
	await shot("deco_apres")
	# Same nice room, judged by a famous bar's clients: they expect more.
	Game.tonight.clients = 10
	w.next_day()
	await wait(0.3)
	var at_start := float(Game.grades.get("deco", 0.0))
	Game.reputation = 3000.0
	Game.level = Catalog.LEVELS.size() - 1
	Game.tonight.clients = 10
	w.next_day()
	await wait(0.3)
	var famous := float(Game.grades.get("deco", 0.0))
	check(at_start > famous, "à haut rang les clients sont plus exigeants (%.1f -> %.1f)" % [at_start, famous])
	# Clients stay longer in a nice room.
	var c := Npc.new()
	w.npc_root.add_child(c)
	c.setup(w, "rnd:3", "Test", false)
	c.global_position = Vector3(-8, 0.1, 6)
	c.max_visits = 3
	c._look_around()
	check(c.max_visits > 3, "dans une belle salle, on reste plus longtemps (%d tournées)" % c.max_visits)
	var ph: Phone = _main.hud.phone
	ph.open()
	await wait(0.7)
	ph.open_app("avis")
	await wait(0.4)
	await shot("deco_avis")
	ph.close()


## The bar's books: sales, cost of the kegs, losses, incidents, fixed costs taken at the
## close, the night's result kept in the history, the Compta app.
static func _compta() -> void:
	var w := await _new_game()
	Game.zones_cleared = ["z_arriere"]
	for night in 3:
		Game.set_open(true)
		for k in 12 + night * 4:
			Game.sale("kro", 3)
			Game.drawn("kro", 0.92)
		for k in 6:
			Game.sale("hein", 4)
			Game.drawn("hein", 0.9)
		Game.lost("kro", 1.5)
		Game.tonight.demande["guin"] = 3 + night
		Game.tonight.clients = 10 + night * 3
		Game.tonight.served = 18 + night * 4
		Game.add_money(60 + night * 15, "Caisse du zinc")
		Game.incident("chute", "Test")
		Game.tonight.ivresse = [{"h": 18, "moy": 0.1, "ivres": 0, "clients": 6}, {"h": 20, "moy": 0.35, "ivres": 0, "clients": 9}, {"h": 22, "moy": 0.62, "ivres": 2, "clients": 8}, {"h": 0, "moy": 0.8, "ivres": 4, "clients": 6}]
		Game.tonight.metrics = {"machines": 5}
		if night == 2:
			var dt := Game.drink_totals()
			check(dt.ca == (12 + 8) * 3 + 6 * 4, "chiffre d'affaires de la bière (%d €)" % dt.ca)
			check(dt.cost > 0 and dt.marge == dt.ca - dt.cost, "marge = ventes - coût des demis (%d €)" % dt.marge)
			check(dt.loss > 0, "la bière perdue se compte (%d €)" % dt.loss)
			var ph: Phone = _main.hud.phone
			ph.open()
			await wait(0.7)
			ph.open_app("compta")
			await wait(0.4)
			await shot("compta")
			ph.close()
		var before := Game.money
		var ch := Game.charges(5)
		var expect := 0
		for k in ch:
			expect += int(ch[k])
		check(ch["Loyer"] == Game.RENT + Game.RENT_ZONE and ch["Électricité"] == 5 * Game.POWER_PER_MACHINE, "loyer et électricité (%s)" % str(ch))
		Game.set_open(false)
		Game.end_night()
		check(before - Game.money == expect + Game.salaries(), "charges prélevées à la fermeture (%d €)" % (before - Game.money))
	check(Game.history.size() == 3, "trois nuits dans l'historique (%d)" % Game.history.size())
	var last: Dictionary = Game.history[-1]
	check(int(last.result) == int(last.income) - int(last.spent) - int(last.salaries) - int(last.charges), "résultat de la nuit (%d €)" % int(last.result))
	var ph: Phone = _main.hud.phone
	ph.open()
	await wait(0.7)
	ph.open_app("compta")
	await wait(0.4)
	await shot("compta_historique")
	ph.close()
	Game.save_game()
	Game.history = []
	Game.load_game()
	check(Game.history.size() == 3, "l'historique est sauvegardé")
	# Refusing a glass to a client who can hardly stand.
	var w2 := await _new_game()
	var n := _spawn(w2, Vector3(-6, 0.1, 9))
	await wait(0.3)
	n.state = "commande"
	n.order = "kro"
	n.drunk = 0.8
	var a := n.hold_action(w2.player)
	check(a.get("job", "") == "refuse", "le patron peut refuser un client ivre (%s)" % a.get("text", "rien"))
	var refus := int(Game.tonight.refus)
	n.hold_done(w2.player, a)
	check(int(Game.tonight.refus) == refus + 1 and n.state == "leave", "refusé : il rentre chez lui (%s)" % n.state)
	n.drunk = 0.3
	n.state = "commande"
	check(n.hold_action(w2.player).get("job", "") == "hint", "un client sobre, on le sert")


## The phone from the start, its AppStore: buy apps, they land on the home screen, are
## saved, and work (express courier, affluence, savings interest, shortage alerts).
static func _appstore() -> void:
	await _new_game()
	var ph: Phone = _main.hud.phone
	check(Game.phone_unlocked, "téléphone dès le début")
	Game.money = 400
	ph.open()
	await wait(0.8)
	check(ph.opened, "téléphone sorti sans l'acheter")
	ph.open_app("store")
	await wait(0.4)
	await shot("store")
	check(not Game.buy_app("pub"), "une appli « bientôt » ne s'achète pas")
	for id in ["meteo", "express", "livret", "alerte"]:
		ph.ui.buy_app(id)
	check(Game.apps.size() == 4 and Game.money == 400 - 25 - 45 - 60 - 15, "4 applis achetées (%s, reste %d)" % [Game.apps, Game.money])
	ph.open_app("home")
	await wait(0.4)
	await shot("store_home")
	check(PhoneUI.home_apps().size() == PhoneUI.APPS.size() + 4, "les applis achetées sont sur l'accueil")
	# Coursier Express: delivered in 30 minutes, not tomorrow.
	Game.minutes = 18 * 60
	var m := Game.money
	ph._order("fut_leche")
	check(Game.orders.is_empty() and Game.express.size() == 1 and Game.money == m - Catalog.item("fut_leche").price - Apps.EXPRESS_FEE, "commande partie en coursier")
	ph.open_app("express")
	await wait(0.4)
	await shot("store_express")
	Game.minutes += Apps.EXPRESS_DELAY + 1.0
	await wait(0.3)
	check(Game.express.is_empty() and Game.deliveries.has("fut_leche"), "le coursier a livré (%s)" % [Game.deliveries])
	# Météo: tonight's affluence drives the arrivals.
	Game.forecast = [1.3, 0.8, 1.0]
	ph.open_app("meteo")
	await wait(0.4)
	await shot("store_meteo")
	check(is_equal_approx(Game.affluence(), 1.3), "affluence de ce soir lue par le monde")
	# Alerte Rupture: low keg during service.
	Game.taps[1].left = 4.0
	Game.set_open(true)
	await wait(0.3)
	check(Game.messages[0].from == "Alerte Rupture", "SMS d'alerte (%s)" % Game.messages[0].from)
	ph.open_app("alerte")
	await wait(0.4)
	await shot("store_alerte")
	Game.set_open(false)
	# Livret: interest at night; and everything is saved.
	Game.money = 1000
	Game.end_night()
	check(Game.livret_total > 0, "intérêts du livret versés (%d)" % Game.livret_total)
	ph.open_app("livret")
	await wait(0.4)
	await shot("store_livret")
	Game.save_game()
	Game.apps = []
	check(Game.load_game() and Game.has_app("livret") and Game.apps.size() == 4, "applis sauvegardées")
	ph.close()
	await wait(0.3)


## Every phone app, after a couple of evenings, for screenshots.
static func _apps() -> void:
	var w := await _new_game()
	var ph: Phone = _main.hud.phone
	Game.add_money(240, "Caisse · Comptoir")
	Game.add_money(36, "Caisse · Juke-box")
	Game.tonight.clients = 14
	Game.tonight.happy = 9
	Game.tonight.angry = 2
	Game.complain("attente")
	Game.complain("sale")
	w.next_day()
	Game.add_reputation(30)
	ph._order("fut_leche")
	ph._order("billard")
	Game.notify("Jean-Mi (habitué)", "Psst, il reste à peine 5 demis de blonde. Pense à commander chez Boissons.")
	eyes(w, Vector3(-9, 0.1, 9.5), Vector3(-14, 1.6, -2))
	await wait(0.5)
	ph.open()
	await wait(0.8)
	await shot("app_accueil")
	for app in ["sms", "brass", "shop", "travaux", "bank", "jobs", "avis"]:
		ph.open_app(app)
		await wait(3.8)
		await shot("app_" + app)
	ph.ui._shop_filter = "deco"
	ph.open_app("shop")
	await wait(0.4)
	await shot("app_shop_deco")
	ph.ui.thread = "Tonton Roger"
	ph.open_app("thread")
	await wait(0.4)
	await shot("app_conversation")
	ph.close()


## Matériel market: listings of the day, haggling, condition on arrival, resale, trend.
static func _marche() -> void:
	var w := await _new_game()
	var ph: Phone = _main.hud.phone
	Game.money = 3000
	var att := Game.market.filter(func(l: Dictionary) -> bool: return Catalog.item(l.item).kind == "attraction")
	check(Game.market.size() >= 5 and att.size() >= 2, "annonces du jour (%d, dont %d attractions)" % [Game.market.size(), att.size()])
	check(Game.trend_item() != "", "tendance de la semaine : %s" % Game.trend_item())
	var l: Dictionary = att[0]
	l.cond = "use"
	l.item = "poing"
	l.price = 225
	ph.open()
	await wait(0.7)
	ph.open_app("shop")
	await wait(3.8)
	await shot("marche_occasions")
	var before := int(l.price)
	ph._offer(l.lid, 0.3)
	check(l.haggled, "offre faite (prix %s -> %s)" % [Game.fmt(before), Game.fmt(int(l.price))])
	ph._offer(l.lid, 0.15)
	check(Game.messages[0].from == l.seller, "le vendeur répond par SMS : %s" % Game.messages[0].text)
	var money := Game.money
	ph._buy(l.lid)
	check(l.sold and Game.orders.has("poing#use") and Game.money == money - int(l.price), "machine d'occasion achetée")
	ph.ui._shop_filter = "neuf"
	ph.open_app("shop")
	await wait(0.4)
	await shot("marche_neuf")
	ph.close()
	await wait(0.5)
	var p := w.place_item("poing#use", Vector3(-4.0, 0, 3.0), 0.0, 0)
	check(absf(p.wear - 50.0) < 0.1 and absf(p.reliability - 1.35) < 0.01, "arrive usée (%.0f %%) et s'use plus vite" % p.wear)
	var p2 := w.place_item("poing#hs", Vector3(-2.0, 0, 3.0), 0.0, 0)
	check(p2.broken, "une machine « à réparer » arrive en panne")
	var val := w.resale_value(p)
	ph.open()
	await wait(0.7)
	ph.ui._shop_filter = "vendre"
	ph.open_app("shop")
	await wait(0.4)
	await shot("marche_revendre")
	money = Game.money
	ph._sell(p)
	await wait(0.4)
	check(val > 0 and Game.money == money + val and not is_instance_valid(p) or p.is_queued_for_deletion(), "revendue %s" % Game.fmt(val))
	ph.close()
	w.next_day()
	await wait(0.4)
	check(Game.market.size() >= 5 and not Game.market.any(func(x: Dictionary) -> bool: return x.sold), "nouvelles annonces le lendemain")


## Arrival (bar, boxes, two standing tables), the false ceiling and buying more height.
static func _plafond() -> void:
	var w := await _new_game()
	w.place_item("cartons", Vector3(-3.5, 0, 6.6), 0.3, 0)
	check(absf(World.wall_h() - 3.2) < 0.01, "plafond bas au départ (%.1f m)" % World.wall_h())
	eyes(w, Vector3(-6.5, 0.1, 11.2), _bar(Vector3(0, 1.4, 0)))
	await wait(0.8)
	await shot("arrivee")
	var cartons: Placeable = null
	for p in w.placed_root.get_children():
		if p is Placeable and p.id == "cartons":
			cartons = p
	eyes(w, cartons.global_position + Vector3(1.8, 0.1, -1.2), cartons.global_position + Vector3(0, 0.6, 0))
	await wait(0.4)
	check(w.player.focus == cartons and w.player.focus_action.get("job", "") == "debarras", "on peut débarrasser les cartons (%s)" % w.player.focus_action.get("text", "rien"))
	Input.action_press("interact")
	await wait(2.9)
	Input.action_release("interact")
	await wait(0.3)
	check(not is_instance_valid(cartons) or cartons.is_queued_for_deletion(), "cartons débarrassés")
	Game.money = 5000
	var ph: Phone = _main.hud.phone
	ph.open()
	await wait(0.7)
	ph.open_app("travaux")
	await wait(0.4)
	await shot("phone_plafond")
	ph._raise_ceiling()
	check(Game.ceiling_work == 1, "rehausse commandée")
	ph.close()
	await wait(0.4)
	w.next_day()
	await wait(1.0)
	check(Game.ceiling == 1 and absf(World.wall_h() - 4.2) < 0.01, "plafond rehaussé à %.1f m" % World.wall_h())
	eyes(w, Vector3(-6.5, 0.1, 11.2), _bar(Vector3(0, 1.4, 0)))
	await wait(0.8)
	await shot("plafond_4m")
	w.builder.open()
	w.builder.set_tool("deck")
	await wait(0.3)
	check(not w.builder.info_ok and "Plafond" in w.builder.info, "pas d'étage sous un plafond bas (%s)" % w.builder.info)
	w.builder.close()


## The boss plays the machines: skill games, records that draw clients, bets.
static func _machines() -> void:
	var w := await _new_game()
	var hud: Hud = _main.hud
	var spots := {"poing": Vector3(-4.0, 0, 3.0), "fletchettes": Vector3(-1.0, 0, 7.0), "babyfoot": Vector3(-6.5, 0, 3.0)}
	var ps := {}
	for id in spots:
		ps[id] = w.place_item(id, spots[id], 0.0, 0)
	await wait(0.5)
	for id in spots:
		var p: Placeable = ps[id]
		var front := p.global_position + p.global_transform.basis.z * 1.6
		eyes(w, Vector3(front.x, 0.1, front.z), p.global_position + Vector3(0, 1.0, 0))
		await wait(0.4)
		check(w.player.focus == p and w.player.focus_action.get("job", "") == "play", "on peut jouer au %s (%s)" % [id, w.player.focus_action.get("text", "rien")])
		Input.action_press("interact")
		await wait(0.6)
		Input.action_release("interact")
		await wait(0.2)
		check(is_instance_valid(hud.minigame) and hud.minigame.kind == id, "partie lancée sur la machine « %s »" % id)
		await wait(2.4)
		await shot("jeu_" + id)
		hud.minigame.autoplay(720 if id == "poing" else 400)
		await wait(2.6)
		check(not is_instance_valid(hud.minigame) and not hud.blocks_movement(), "partie terminée")
	var poing: Placeable = ps.poing
	check(poing.record == 720 and poing.record_who == "Patron", "record du patron affiché (%d)" % poing.record)
	check(poing.record_pull() > 1.5, "un record attire les clients (x%.2f)" % poing.record_pull())
	var front2 := poing.global_position + poing.global_transform.basis.z * 2.4
	eyes(w, Vector3(front2.x + 1.0, 0.1, front2.z), poing.global_position + Vector3(0, 1.8, 0))
	await wait(0.5)
	await shot("record_machine")
	# A client can beat a weak record.
	var flp: Placeable = ps.fletchettes
	var c := Npc.new()
	w.npc_root.add_child(c)
	c.setup(w, "rnd:11", "Kévin Tamarre", false)
	c.global_position = Vector3(-2, 0.1, 5)
	flp.record = 150
	flp.record_who = "Patron"
	for i in 200:
		flp.client_try_record(c)
		if flp.record_who != "Patron":
			break
	check(flp.record_who == "Kévin Tamarre", "un client peut battre ton record (%d par %s)" % [flp.record, flp.record_who])
	# Bets: a client dares the boss at the baby-foot (bar open, or he goes home).
	w.toggle_open()
	var bf: Placeable = ps.babyfoot
	for round in [[800, true], [100, false]]:
		c.defi_machine = bf
		c.bet = 20
		c.defi_score = 500
		c.state = "defi"
		c.timer = 60.0
		var front3 := bf.global_position + bf.global_transform.basis.z * 1.8
		eyes(w, Vector3(front3.x, 0.1, front3.z), bf.global_position + Vector3(0, 1.0, 0))
		await wait(0.4)
		check(w.player.focus == bf and w.player.focus_action.get("job", "") == "duel", "le défi se relève à la machine (%s)" % w.player.focus_action.get("text", "rien"))
		var money := Game.money
		Input.action_press("interact")
		await wait(0.6)
		Input.action_release("interact")
		await wait(1.8)
		if round[0] == 800:
			await shot("jeu_defi")
		hud.minigame.autoplay(round[0])
		await wait(2.6)
		if round[1]:
			check(Game.money == money + 20, "pari gagné : +20 € (%s)" % Game.fmt(Game.money - money))
		else:
			check(Game.money == money - 20, "pari perdu : -20 € (%s)" % Game.fmt(Game.money - money))
		check(c.state not in ["defi", "duel"], "le client repart après le défi (%s)" % c.state)


## Every machine is played for real, in the world: inputs go to the machine's own game.
static func _jeux() -> void:
	var w := await _new_game()
	var hud: Hud = _main.hud
	w.toggle_open()
	var ids := ["poing", "fletchettes", "basket", "bowling", "billard", "airhockey", "babyfoot", "flipper", "pince", "borne", "canap", "danse"]
	for id in ids:
		var at := Vector3(-3.0, 0, 4.0) if id != "bowling" else Vector3(-3.0, 0, -1.0)
		var p := w.place_item(id, at, 0.0, 0)
		await wait(0.3)
		eyes(w, p.global_position + Vector3(0, 0.1, 2.5), p.global_position + Vector3(0, 1.0, 0))
		hud.start_minigame(p, null)
		var g := hud.minigame
		check(is_instance_valid(g) and g.kind == id, "partie lancée au %s" % id)
		check(hud.blocks_movement(), "le patron ne marche pas pendant la partie")
		await wait(1.5)
		check(g.phase == "play", "%s : on joue (%s)" % [id, g.phase])
		check(g.cam.current, "%s : la vue est sur la machine" % id)
		match id:
			"poing":
				for _i in 80:
					await wait(0.02)
					if g.get("_level") > 0.9:
						break
				# Arm (hold the click), then a sharp push of the mouse forward.
				g._button(true, 0)
				await wait(0.3)
				await shot("jeu_poing_arme")
				g._mouse(Vector2(0, -0.6))
				await wait(0.05)
				await shot("jeu_poing")
				await wait(1.5)
				check(g.get("_tries").size() == 1, "poing : un coup porté d'un geste de la souris (%s)" % str(g.get("_tries")))
				check(int(g.get("_tries")[0]) < 990 if g.get("_tries").size() > 0 else false, "poing : pas 999 au premier essai")
			"fletchettes":
				for k in 2:
					g._button(true, 0)
					await wait(0.75)
					g._button(false, 0)
					await wait(0.5)
				await shot("jeu_fletchettes")
				check(g.get("_left") == 1, "fléchettes : deux lancers")
			"basket":
				g._mouse(Vector2(0, 0.02))
				g._button(true, 0)
				await wait(0.42)
				g._button(false, 0)
				await wait(0.3)
				await shot("jeu_basket")
				await wait(1.2)
			"bowling":
				await shot("jeu_bowling_vise")
				g._button(true, 0)
				await wait(0.9)
				g._button(false, 0)
				await wait(1.6)
				await shot("jeu_bowling")
				await wait(2.5)
				await shot("jeu_bowling_quilles")
				check(g.get("_roll") >= 1 or g.phase != "play", "bowling : la boule est lancée")
			"billard":
				g._button(true, 0)
				await wait(0.5)
				await shot("jeu_billard_vise")
				g._button(false, 0)
				await wait(0.7)
				await shot("jeu_billard")
				check(g.get("_shots") == 1, "billard : un coup joué")
			"airhockey":
				for k in 30:
					g._mouse(Vector2(0.004 * sin(k * 0.3), -0.003))
					await wait(0.03)
				await shot("jeu_airhockey")
			"babyfoot":
				await wait(0.8)
				g._button(true, 0)
				await wait(0.08)
				await shot("jeu_babyfoot")
			"flipper":
				await wait(1.2)
				g._button(true, 0)
				await wait(0.1)
				await shot("jeu_flipper")
				g._button(false, 0)
			"pince":
				g._mouse(Vector2(0.15, -0.05))
				await wait(0.3)
				await shot("jeu_pince_vise")
				g._button(true, 0)
				await wait(1.6)
				await shot("jeu_pince")
			"borne":
				g._button(true, 0)
				await wait(1.5)
				await shot("jeu_borne")
			"canap":
				g._mouse(Vector2(0.05, 0))
				await wait(2.0)
				await shot("jeu_canap")
			"danse":
				await wait(1.6)
				g._key(KEY_LEFT, true)
				await wait(0.05)
				await shot("jeu_danse")
		g.autoplay(500)
		await wait(1.6)
		check(not is_instance_valid(hud.minigame), "%s : partie finie, retour au patron" % id)
		check(w.player.camera.current, "%s : la vue revient au patron" % id)
		check(p.record == 500, "%s : record enregistré (%d)" % [id, p.record])
		p.queue_free()
		await wait(0.2)


## Line-up of every character, to judge them side by side.
static func _potes() -> void:
	var w := await _new_game()
	var ids: Array = ["pote-patron", "pote-sophie", "pote-serge", "pote-gege", "pote-bruno"]
	for i in 19:
		ids.append(("rnd_t:%d" if i % 5 == 4 else "rnd:%d") % (i * 7919 + 13))
	var first: Avatar = null
	for i in ids.size():
		var a := Avatar.new()
		w.add_child(a)
		a.setup(ids[i])
		a.global_position = Vector3(-4.0 + (i % 8) * 1.15 + (0.55 if (i / 8) % 2 == 1 else 0.0), 0.03, 1.5 + (i / 8) * 1.5)
		if i == 4:
			a.play("walk")
		if first == null:
			first = a
	check(first.anim != null and first.anim.has_animation("walk") and first.anim.has_animation("idle") and first.anim.has_animation("sit"), "animations des potes")
	var looks := {}
	for i in 1000:
		looks[str(PoteGen.part_names(PoteGen.spec("rnd:%d" % i)))] = true
	check(looks.size() > 600, "%d silhouettes différentes sur 1000 tirages (hors couleurs)" % looks.size())
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50.0
	cam.global_position = Vector3(0.3, 3.4, 9.8)
	cam.look_at(Vector3(0.3, 0.7, 2.9))
	cam.current = true
	await wait(1.5)
	await shot("potes")
	cam.global_position = Vector3(-1.1, 1.15, 4.7)
	cam.look_at(Vector3(-1.1, 0.95, 1.5))
	await wait(0.5)
	await shot("potes_zoom")


## Visual check: the bar through the boss's eyes, by day and by night.
static func _vue() -> void:
	var w := await _new_game()
	var views := [[Vector3(-3.5, 0.1, 7.5), Vector3(-12, 1.2, 1)], [Vector3(-9.5, 0.1, 5.5), Vector3(-12, 1.3, 0)], [Vector3(-14.5, 0.1, 5.5), Vector3(0, 2.5, -6)]]
	for hour in [16.5, 22.5]:
		Game.minutes = int(hour * 60.0)
		w._update_daylight()
		for i in views.size():
			eyes(w, views[i][0], views[i][1])
			await wait(1.2)
			await shot("vue_%d_%d" % [int(hour), i])
	var fwd := Vector3(sin(-0.6), 0, cos(-0.6))
	eyes(w, Vector3(-5.6, 0.1, 6.6) + fwd * 1.4, Vector3(-5.6, 0.85, 6.6))
	await wait(0.6)
	await shot("vue_ardoise")
	eyes(w, Vector3(-11.0, 0.1, 0.8), Vector3(-11.0, 1.5, -2.0))
	await wait(0.6)
	await shot("vue_panneau")
	eyes(w, Vector3(-6.0, 0.1, 3.2), Vector3(-7.4, 1.7, 0.0))
	await wait(0.6)
	await shot("vue_jukebox")
	eyes(w, Vector3(-12.0, 0.1, 4.2), Vector3(-12.0, 1.9, -0.75))
	await wait(0.6)
	await shot("vue_etagere")
	eyes(w, Vector3(-11.6, 0.1, -0.1), Vector3(-11.6, 1.15, 1.0))
	await wait(0.6)
	await shot("vue_zinc_barman")
	eyes(w, Vector3(-11.4, 0.1, 2.4), Vector3(-11.6, 1.2, 0.9))
	await wait(0.6)
	await shot("vue_zinc_client")
	# Some clients at the counter, to judge characters next to the props.
	for k in 3:
		var c := Npc.new()
		w.npc_root.add_child(c)
		c.setup(w, "rnd:%d" % (k + 40), Catalog.CLIENT_NAMES[k])
		c.state = "test"
		c.global_position = Vector3(-13.1 + k * 1.1, 0.05, 1.7)
		c.rotation.y = 0.0
	eyes(w, Vector3(-11.5, 0.1, 5.0), Vector3(-12, 1.2, 0.5))
	await wait(1.5)
	await shot("vue_clients")
	check(true, "captures de la vue")


static func _start() -> void:
	var w := await _new_game(false, true)
	var pl: Player = w.player
	var need := int(round(float(Catalog.ITEMS.comptoir.price) * Catalog.NEW_MARKUP / 5.0)) * 5 + int(Catalog.ITEMS.fut_kro.price)
	check(w.attractions().is_empty() and w.get_tree().get_nodes_in_group("parcel").is_empty(), "le local est vide au départ")
	check(Game.money == need, "juste de quoi payer un comptoir et un fût (%s)" % Game.fmt(Game.money))
	eyes(w, Vector3(-6.5, 0.1, 11.2), _bar(Vector3(1, 1.0, 0)))
	await wait(0.8)
	await shot("start")
	var ph: Phone = _main.hud.phone
	ph._buy_new("comptoir")
	ph._order("fut_kro")
	await wait(0.3)
	var parcels := w.get_tree().get_nodes_in_group("parcel")
	check(parcels.size() == 2 and Game.orders.is_empty(), "premier jour : livré tout de suite devant la porte (%d colis)" % parcels.size())
	check(Game.money == 0, "plus un sou après les achats (%s)" % Game.fmt(Game.money))
	var cheapest := 99999
	for z in Catalog.ZONES:
		cheapest = mini(cheapest, int(z.cost))
	check(cheapest > 2000, "agrandir coûte cher (%s minimum)" % Game.fmt(cheapest))
	# Unpack the counter with one press and put it where the zinc goes.
	var pc: Parcel = null
	var kp: Parcel = null
	for x in parcels:
		if Catalog.base_id((x as Parcel).item_id) == "comptoir":
			pc = x
		else:
			kp = x
	eyes(w, pc.global_position + Vector3(0, 0, -1.6), pc.global_position + Vector3(0, 0.5, 0))
	await wait(0.3)
	check(pl.focus == pc, "le patron vise le colis du comptoir")
	await tap_e()
	await wait(1.6)
	check(w.builder.placing.begins_with("comptoir"), "un appui : déballage -> placement du comptoir (%s)" % w.builder.placing)
	w.builder.cancel_place()
	Game.stock.clear()
	w.place_item("comptoir", World.BAR_START, 0.0, 0)
	w.request_bake()
	await wait(0.8)
	eyes(w, kp.global_position + Vector3(0, 0, -1.6), kp.global_position + Vector3(0, 0.5, 0))
	await wait(0.3)
	await tap_e()
	await wait(1.6)
	check(pl.carry.get("kind", "") == "fut" and pl.carry.get("full", false), "fût sur l'épaule")
	var bar := Bar.of(w)
	var slot: BarPoint = null
	for t in w.get_tree().get_nodes_in_group("bar_point"):
		if t.kind == "keg" and t.bar == bar and Bar.drink_of(t.index) == "":
			slot = t
	eyes(w, Vector3(slot.global_position.x, 0.1, slot.global_position.z - 0.8), slot.global_position)
	await wait(0.3)
	check(pl.focus == slot and pl.focus_action.get("job", "") == "keg_in", "le patron vise l'emplacement du fût (%s)" % pl.focus_action.get("text", "rien"))
	await tap_e()
	check(bar.available("kro") and pl.carry.is_empty(), "fût de blonde branché d'un appui")
	# There is room to stand behind the counter, between the zinc and the bottle shelves.
	var behind := _bar(Vector3(0, 0.1, -1.05))
	eyes(w, behind, _bar(Vector3(0, 1.0, 2.0)))
	await wait(0.6)
	var bp := w.player.global_position
	check(absf(bp.z - behind.z) < 0.15 and absf(bp.x - behind.x) < 0.15, "on tient derrière le comptoir (%s)" % bp.snapped(Vector3.ONE * 0.01))
	w.toggle_open()
	check(Game.is_open, "pancarte ouverte")
	w.fast_forward = 4.0
	var t0 := Game.money
	var served := false
	for i in 120:
		await wait(0.5)
		# The boss serves whoever waits at the bar, through the real aim + hold path once.
		for n in w.npc_root.get_children():
			if is_instance_valid(n) and n is Npc and n.state == "commande":
				if not served:
					served = true
					await _serve_pint(w, n)
				else:
					n.serve()
		var c := 0
		for p in w.attractions():
			c += p.cash
		if c > 0 and i > 30:
			break
	var clients := w.client_count()
	for n in w.npc_root.get_children():
		if n is Npc:
			print("     npc %s state=%s pos=%s dest=%s fin=%s next=%s" % [n.display_name, n.state, n.global_position.snapped(Vector3.ONE * 0.1), n._dest.snapped(Vector3.ONE * 0.1), n.agent.is_navigation_finished(), n.agent.get_next_path_position().snapped(Vector3.ONE * 0.1)])
	check(Game.tonight.clients > 2, "des clients sont venus (%d)" % Game.tonight.clients)
	var cash := 0
	for p in w.attractions():
		cash += p.cash
	check(cash > 0, "les machines ont encaissé (%s)" % Game.fmt(cash))
	eyes(w, _bar(Vector3(2.5, 0.1, 3.0)), _bar(Vector3(0, 1.0, -0.5)))
	await wait(0.5)
	await shot("clients")
	# Collect from the counter like the boss would.
	for p in w.attractions():
		if p.cash > 0:
			eyes(w, p.global_position + p.global_transform.basis.z * (p.size.y * 0.5 + 0.9), p.global_position + Vector3(0, 1.0, 0))
			await wait(0.2)
			check(w.player.focus == p, "le réticule vise %s" % p.data.name)
			var a: Dictionary = p.hold_action(w.player)
			if not a.is_empty() and a.job == "cash":
				p.hold_done(w.player, a)
	await wait(0.4)
	check(Game.money > t0, "argent récupéré (%s -> %s)" % [Game.fmt(t0), Game.fmt(Game.money)])
	w.fast_forward = 1.0


static func _spawn(w: World, pos: Vector3, trouble := false) -> Npc:
	var n := Npc.new()
	w.npc_root.add_child(n)
	n.setup(w, "rnd:7" if not trouble else "rnd_t:7", "Testeur" if not trouble else "Ray Volté", trouble)
	n.global_position = pos
	n.state = "test"
	return n


## The first day: a small room by the door, the zinc facing it, the rest of the hangar
## to clear zone by zone. A few bulbs, warm and low.
static func _salle() -> void:
	var w := await _new_game(true)
	var area := w._open_grid(w.closed_zones()).size() * World.CELL * World.CELL
	check(area > 40.0 and area < 65.0, "petite salle de départ (%.0f m²)" % area)
	var bar: Placeable = null
	for p in w.placed_root.get_children():
		if p is Placeable and p.id == "comptoir":
			bar = p
	check(bar != null and not w.in_clutter(bar.global_position), "le zinc est dans la salle")
	await wait(1.0)
	var map := w.get_world_3d().navigation_map
	var to: Vector3 = bar.slot_world(1)[0]
	var path := NavigationServer3D.map_get_path(map, Vector3(World.DOOR_X, 0, World.HALF_Z - 1.0), to, true)
	check(path.size() > 0 and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < 0.6, "on va de la porte au zinc")
	check(w.get_tree().get_nodes_in_group("clutter").size() == Catalog.ZONES.size(), "%d zones à déblayer" % Catalog.ZONES.size())
	check(w.builder.can_place(Vector2(1, 1), Vector3(-6.5, 0, 2.0), 0.0, 0) != "", "l'arrière-boutique est encombrée")
	check(w.builder.can_place(Vector2(1, 1), Vector3(-3.6, 0, 11.0), 0.0, 0) == "", "on peut poser une machine dans la salle")
	var bulbs := w.zone_walls.get_children().filter(func(n: Node) -> bool: return n is SpotLight3D).size()
	check(bulbs >= 2 and bulbs <= 4, "quelques ampoules seulement (%d)" % bulbs)
	eyes(w, Vector3(-6.5, 0.1, 11.4), _bar(Vector3(0, 1.2, 0)))
	await wait(4.0)
	_main._resume()
	await shot("salle_jour")
	Game.minutes = 22.5 * 60.0
	await wait(2.0)
	_main._resume()
	await shot("salle_nuit")
	eyes(w, Vector3(-9.9, 0.1, 11.5), Vector3(-3.5, 1.1, 7.0))
	await wait(1.5)
	_main._resume()
	await shot("salle_coin")
	Game.works.append("z_arriere")
	w.next_day()
	await wait(1.5)
	var area2 := w._open_grid(w.closed_zones()).size() * World.CELL * World.CELL
	check(area2 > area + 50.0, "l'arrière-boutique agrandit la salle (%.0f m²)" % area2)


## Client needs: thirst, boredom, then from rank 1 the toilets and hunger.
static func _besoins() -> void:
	var m := ClientMind.create(4)
	check(m.has("soif") and m.has("ennui") and m.has("vessie") and m.has("faim"), "jour 4 : soif, ennui, envie pressante, faim")
	check(not ClientMind.create(3).has("vessie") and not ClientMind.create(3).has("faim"), "jours 1 à 3 : ni envie pressante ni faim")
	m.needs.soif = 10.0
	m.tick(10.0, "")
	check(absf(m.value("soif") - 10.0 - float(Catalog.NEEDS.soif.rate) * 10.0) < 0.01, "la soif monte avec le temps (%.1f)" % m.value("soif"))
	m.needs.vessie = 95.0
	check(m.score(Catalog.item("toilettes")) > m.score(Catalog.item("billard")), "envie pressante : les toilettes passent avant le billard")
	m.needs.vessie = 5.0
	check(m.score(Catalog.item("toilettes")) < 0.01, "sans envie, personne ne va aux toilettes")
	m.drank("kro")
	check(m.value("vessie") >= 35.0 and m.value("soif") < 1.0, "une blonde désaltère et remplit la vessie")
	m.needs.faim = 90.0
	m.used(Catalog.item("distrib_snack"))
	check(m.value("faim") < 40.0, "un paquet de chips cale la faim (%.0f)" % m.value("faim"))
	var lost := m.tick(1000.0, "")
	check(m.lost <= ClientMind.MAX_PENALTY + 0.01 and lost > 0.0, "les besoins coûtent de la satisfaction, avec un plafond (%.1f)" % m.lost)

	var w := await _new_game()
	var tonton := func() -> bool: return Game.messages.any(func(x: Dictionary) -> bool: return x.from == "Tonton Roger" and "toilettes" in x.text)
	Game.add_reputation(70.0)
	check(Game.level >= 1 and not tonton.call(), "rang 1 le premier soir : Tonton ne parle pas encore des toilettes")
	Game.day = 2
	Game.end_night()
	check(Game.day == 3 and Game.needs_intro and tonton.call(), "matin du jour 3 : Tonton Roger prévient pour les toilettes")
	Game.day = 4
	Game.set_open(true)
	var n := _spawn(w, Vector3(-4, 0.1, 10.5))
	check(n.mind != null and n.mind.has("vessie"), "le client a des besoins")
	n.mind.needs.vessie = 80.0
	n.mind.needs.soif = 0.0
	n.mind.needs.faim = 0.0
	n.state = "wander"
	await wait(1.3)
	check(n.need_bubble.visible and n.need_bubble.need() == "vessie", "bulle toilettes au-dessus de sa tête")
	n.state = "test"
	n.global_position = Vector3(-4.5, 0.1, 9.0)
	eyes(w, Vector3(-4.5, 1.9, 11.6), Vector3(-4.5, 1.6, 8.0))
	await wait(0.3)
	await shot("bulle")
	n.mind.needs.vessie = 100.0
	n.state = "choose"
	for i in 12:
		await wait(0.25)
		if not is_instance_valid(n) or n.state == "leave":
			break
	check(not is_instance_valid(n) or n.state == "leave", "jauge pleine sans toilettes : il rentre chez lui")
	check(int(Game.tonight.complaints.get("toilettes", 0)) >= 1, "plainte : pas de toilettes")

	var wc := w.place_item("toilettes", Vector3(-3.0, 0, 6.5), 0.0, 0)
	await wait(1.0)
	var c := _spawn(w, Vector3(-4.2, 0.1, 10.8))
	c.mind.needs.vessie = 95.0
	c.mind.needs.soif = 0.0
	c.state = "choose"
	await wait(0.4)
	check(c.target == wc, "envie pressante : il file aux toilettes (%s)" % (c.target.id if c.target else "rien"))
	eyes(w, Vector3(-3.0, 0.1, 10.5), Vector3(-3.0, 0.8, 6.5))
	for i in 80:
		await wait(0.25)
		if c.mind.value("vessie") < 20.0:
			break
	await shot("toilettes")
	check(c.mind.value("vessie") < 20.0, "soulagé (%.0f)" % c.mind.value("vessie"))
	check(wc.wear > 0.0, "les toilettes se salissent (%.0f %%)" % wc.wear)
	check(c.visits == 0, "le petit coin ne compte pas comme une partie")
	wc.wear = 80.0
	wc._refresh()
	check(wc._flies != null, "les toilettes sales attirent les mouches")
	var a := wc.hold_action(w.player)
	check(a.get("job", "") == "clean", "le patron peut nettoyer les toilettes (%s)" % a.get("text", "rien"))
	wc.hold_done(w.player, a)
	check(wc.wear == 0.0, "toilettes propres")
	if is_instance_valid(c) and c.state != "leave":
		var info := c.hold_action(w.player)
		check(info.get("job", "") == "info" and c.display_name in str(info.get("text", "")), "fiche client : %s" % info.get("text", "rien"))
	var vend := w.place_item("distrib_snack", Vector3(1.0, 0, 6.5), 0.0, 0)
	await wait(1.0)
	var h := _spawn(w, Vector3(-1, 0.1, 9))
	h.mind.needs.faim = 95.0
	h.mind.needs.vessie = 0.0
	h.mind.needs.soif = 0.0
	h.state = "choose"
	await wait(0.4)
	check(h.target == vend, "affamé : il va au distributeur de snacks (%s)" % (h.target.id if h.target else "rien"))
	Game.tonight.complaints = {"toilettes": 3, "faim": 2}
	Game.tonight.clients = 5
	Game._night_reviews()
	check(float(Game.grades.get("confort", 5.0)) <= 2.0, "avis : confort mal noté sans toilettes ni snacks (%.1f)" % float(Game.grades.get("confort", 0.0)))


static func _ragdoll() -> void:
	var w := await _new_game()
	var n := _spawn(w, Vector3(-1, 0.1, 6))
	await wait(0.8)
	eyes(w, Vector3(-1, 0.1, 9), Vector3(-1, 0.8, 6))
	n.knock_out(Vector3(3.0, 2.5, 0.5), null)
	await wait(0.15)
	await shot("ragdoll_fall")
	await wait(2.5)
	check(n.ko and n.ragdoll != null, "client KO en poupée de chiffon")
	check(n.ragdoll.is_resting(), "la poupée est au repos")
	var c := n.ragdoll.center()
	check(c.y < 1.0 and c.y > -0.3, "étalé par terre (y=%.2f)" % c.y)
	var skel := n.avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hb := -1
	for i in skel.get_bone_count():
		if skel.get_bone_name(i).ends_with("Head"):
			hb = i
	var head := skel.global_transform * skel.get_bone_global_pose(hb)
	check(head.origin.y < 1.2, "la tête est tombée (y=%.2f)" % head.origin.y)
	await shot("ragdoll")
	eyes(w, Vector3(-1, 0.1, 6) + Vector3(0, 0, 1.0) + (n.ragdoll.center() - Vector3(-1, 0, 6)) * Vector3(1, 0, 1), n.ragdoll.center())
	await wait(0.3)
	check(w.player.focus == n, "le réticule vise le client KO")
	var a := n.hold_action(w.player)
	check(a.get("job", "") == "wake", "on peut le réveiller")
	n.hold_done(w.player, a)
	await wait(0.5)
	check(not n.ko, "réveillé")
	await shot("ragdoll_wake")


static func _trouble() -> void:
	var w := await _new_game()
	w.place_item("billard", Vector3(-3.0, 0, 4.0), 0.0, 0)
	await wait(1.0)
	Game.set_open(true)
	var victims := []
	for i in 3:
		victims.append(_spawn(w, Vector3(-8 + i, 0.1, 5)))
	var t := _spawn(w, Vector3(-4, 0.1, 7), true)
	await wait(0.5)
	t.state = "choose"
	t.trouble_cd = 0.0
	for v in victims:
		v.state = "test"
	eyes(w, Vector3(-6, 0.1, 10), Vector3(-6, 1.0, 5))
	var ko := false
	for i in 40:
		await wait(0.25)
		for v in victims:
			if is_instance_valid(v) and v.ko:
				ko = true
		if ko:
			break
	check(t.revealed, "le fauteur de troubles se révèle")
	await wait(1.0)
	await shot("trouble")
	check(ko or Game.tonight.fights > 0 or w.attractions().any(func(p: Placeable) -> bool: return p.wear > 5.0), "il a fait des dégâts")
	var a := t.hold_action(w.player)
	check(a.get("job", "") == "trouble", "on peut le sortir")
	t.hold_done(w.player, a)
	await wait(0.4)
	await shot("thrown")
	await wait(4.0)
	check(not is_instance_valid(t), "il a été jeté dehors")


static func _build() -> void:
	var w := await _new_game()
	# Upper floors need the double-height ceiling.
	Game.ceiling = Catalog.CEILINGS.size() - 1
	w.rebuild_zone_walls()
	var st := w.structure
	w.builder.open()
	Game.money = 20000
	w.builder.view_level = 0
	w.builder.set_tool("deck")
	w.builder._apply_tool(Vector3(-16.5, 3.4, -1.5), Vector3(-12.5, 3.4, -1.5) + Vector3(0, 0, -0.0))
	check(st.floors.size() > 0, "plancher posé")
	w.builder.set_tool("deck")
	# A proper mezzanine above the west side, out of the bar's way.
	w.builder._apply_tool(Vector3(-17.5, 3.4, 7.5), Vector3(-12.5, 3.4, 10.5))
	check(st.is_deck(1, -16, 9), "mezzanine posée")
	w.builder.set_tool("stairs")
	w.builder._stair_rot = 3
	# The stairs go where the west standing table stands, between the zinc and the door.
	for p in w.placed_root.get_children():
		if p is Placeable and p.id == "mange_debout" and p.global_position.x < -8.0:
			p.queue_free()
	await wait(0.2)
	w.builder._apply_tool(Vector3(-8.5, 0, 10.5), Vector3(-8.5, 0, 10.5))
	check(st.stairs.size() == 1, "escalier posé (%d)" % st.stairs.size())
	w.builder.set_tool("wall:mur")
	w.builder._apply_tool(Vector3(-3, 0, 4), Vector3(3, 0, 4))
	check(st.walls.size() >= 6, "mur posé")
	w.builder.close()
	await wait(2.5)
	var n := _spawn(w, Vector3(-6, 0.1, 9))
	var map := w.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, Vector3(-6, 0, 9), Vector3(-15.5, 3.4, 9.0), true)
	print("     path ", path.size(), " last=", path[-1] if path.size() > 0 else null, " closest=", NavigationServer3D.map_get_closest_point(map, Vector3(-15.5, 3.4, 9.0)), " ramp=", NavigationServer3D.map_get_closest_point(map, Vector3(-11, 1.7, 9.5)))
	n.go_to(Vector3(-15.5, 3.4, 9.0))
	look(w, Vector3(-11, 1.5, 8), 18.0, 0.5)
	for i in 50:
		await wait(0.25)
		if n.global_position.y > 3.0:
			break
	await shot("build")
	check(n.global_position.y > 3.0, "un client monte à l'étage par l'escalier (y=%.2f)" % n.global_position.y)
	eyes(w, Vector3(-15.5, 3.6, 9.0), Vector3(-6, 0.5, 3))
	await wait(1.0)
	check(w.view_level == 1, "le patron est à l'étage")
	await shot("build_up")
	eyes(w, Vector3(-4, 0.2, 9.5), Vector3(-12, 2.5, 8.5))
	await wait(1.0)
	await shot("build_down")
	# Build by aiming: floor tool under the crosshair.
	eyes(w, Vector3(-2, 0.1, 9), Vector3(1, 0, 9))
	w.builder.open()
	w.builder.set_tool("floor:sol_parquet")
	await wait(0.3)
	var aim := w.builder._mouse_on_plane(0.0)
	check(aim.distance_to(Vector3(1, 0, 9)) < 1.5, "le réticule vise le sol (%s)" % aim.snapped(Vector3.ONE * 0.1))
	await shot("build_aim")
	w.builder.close()


static func _night() -> void:
	var w := await _new_game()
	w.toggle_open()
	w.fast_forward = 12.0
	var report := {}
	w.night_over.connect(func(r: Dictionary) -> void: report.merge(r))
	for i in 400:
		await wait(0.25)
		if Game.minutes > 22.5 * 60.0 and i % 40 == 0:
			eyes(w, Vector3(-6.5, 0.1, 11.2), _bar(Vector3(1, 1.2, 0)))
		if not report.is_empty():
			break
	await shot("night")
	check(not report.is_empty(), "la nuit se termine avec un bilan")
	check(report.get("clients", 0) > 3, "des clients pendant la nuit (%d)" % report.get("clients", 0))
	var lay := w.layout_data()
	w.fast_forward = 1.0
	w.next_day()
	check(Game.day == 2, "jour 2")
	check(Game.has_save(), "sauvegarde écrite")
	var placed: int = lay.placed.size()
	_main.teardown()
	await wait(0.3)
	check(Game.load_game(), "sauvegarde relue")
	await _main.start_world(true)
	await wait(1.0)
	check(_main.world.placed_root.get_child_count() == placed, "objets restaurés (%d)" % placed)
	check(Game.day == 2, "jour restauré")


static func _phone() -> void:
	var w := await _new_game()
	var ph: Phone = _main.hud.phone
	eyes(w, Vector3(-6.5, 0.1, 11.2), _bar(Vector3(0, 1.0, -0.5)))
	await wait(0.3)
	await shot("hud")
	Game.notify("Maman", "T'as mangé ? Pas que des chips hein.")
	await wait(0.6)
	await shot("hud_sms")
	ph.open()
	await wait(0.8)
	check(ph.opened and ph.visible, "téléphone sorti")
	await shot("phone_home")
	# A real click on the 3D screen opens Boissons.
	var at := ph.screen_point(Vector2(16 + 104.5 * 1.5, 463))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = at
	press.global_position = at
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await wait(0.4)
	check(ph.ui.app == "brass", "clic sur l'icône Boissons (%s, écran %s)" % [ph.ui.app, at.snapped(Vector2.ONE)])
	await shot("phone_brass")
	var before := Game.money
	ph._order("fut_leche")
	check(Game.orders.has("fut_leche") and Game.money < before, "fût d'ambrée commandé")
	check(Game.messages.size() > 0 and Game.messages[0].from == "Boissons", "SMS de confirmation du grossiste")
	for app in ["shop", "sms", "bank", "jobs", "avis"]:
		ph.open_app(app)
		await wait(0.35)
		await shot("phone_" + app)
	ph.ui.thread = "Tonton Roger"
	ph.open_app("thread")
	await wait(0.35)
	await shot("phone_thread")
	ph._order("plante")
	check(Game.orders.has("plante"), "commande passée sur Matériel")
	ph.close()
	await wait(0.5)
	check(not ph.visible, "téléphone rangé")
	Game.add_reputation(200)
	check(Game.level >= 2, "rang monté (%d)" % Game.level)
	_main.hud.show_report(Game.tonight)
	await wait(0.4)
	await shot("report")


static func _gallery() -> void:
	var w := await _new_game()
	for z in w.get_tree().get_nodes_in_group("clutter"):
		z.clear(false)
	await wait(0.5)
	var x := -14.0
	var z := -8.0
	for id in Catalog.ITEMS:
		if id in ["comptoir", "jukebox", "bowling"]:
			continue
		var it: Dictionary = Catalog.ITEMS[id]
		w.place_item(id, Vector3(x, 0, z), 0.0, 0)
		x += 3.4
		if x > 14.0:
			x = -14.0
			z += 4.0
	w.place_item("bowling", Vector3(14.0, 0, 3.0), 0.0, 0)
	Game.minutes = 23 * 60
	look(w, Vector3(0, 0, -4), 26.0)
	await wait(1.5)
	await shot("gallery")
	look(w, Vector3(-8, 0, -6), 12.0)
	await wait(1.0)
	await shot("gallery_a")
	look(w, Vector3(6, 0, -6), 12.0)
	await wait(1.0)
	await shot("gallery_b")
	look(w, Vector3(-7, 0, 0), 12.0)
	await wait(1.0)
	await shot("gallery_c")
	look(w, Vector3(14, 0, 4), 14.0)
	await wait(1.0)
	await shot("gallery_d")


static func _staff() -> void:
	Game.reset()
	Game.zones_cleared = ["z_arriere", "z_ouest", "z_atelier"]
	Game.staff = ["caisse", "menage", "maintenance", "securite"]
	await _main.start_world(false)
	var w: World = _main.world
	w.place_item("comptoir", World.BAR_START, 0.0, 0)
	w.request_bake()
	await wait(1.5)
	check(w.get_tree().get_nodes_in_group("staff").size() == 4, "4 employés au travail")
	var counter: Placeable = w.attractions()[0]
	counter.cash = 40
	counter._refresh()
	var poing := w.place_item("poing", Vector3(-3.5, 0, 2.0), 0.0, 0)
	poing.add_wear(100.0)
	w.spawn_mess("flaque", Vector3(-9, 0, 3))
	w.spawn_mess("chips", Vector3(-7, 0, 5))
	var money := Game.money
	eyes(w, Vector3(-6, 0.1, 9.5), Vector3(-9, 0.8, 2))
	for i in 80:
		await wait(0.25)
		if counter.cash == 0 and not poing.broken and w.get_tree().get_nodes_in_group("mess").is_empty():
			break
	await shot("staff")
	check(counter.cash == 0 and Game.money >= money + 40, "Sophie a ramassé la caisse")
	check(not poing.broken, "Gérard a réparé la machine")
	check(w.get_tree().get_nodes_in_group("mess").is_empty(), "Serge a nettoyé")
	var t := _spawn(w, Vector3(-3, 0.1, 10), true)
	t.knock_out(Vector3(1, 1, 0), null)
	for i in 60:
		await wait(0.25)
		if not is_instance_valid(t) or t.thrown:
			break
	check(not is_instance_valid(t) or t.thrown, "Bruno a sorti le fauteur de troubles")


## The chrome tower on the zinc, seen by a client and by the boss (pictures only).
static func _tireuse() -> void:
	Game.phone_unlocked = true
	var w := await _new_game()
	Game.phone_unlocked = true
	Game.taps = [{"drink": "hein", "left": 30.0}, {"drink": "guin", "left": 30.0}, {"drink": "kro", "left": 30.0}]
	Bar.of(w).refresh()
	var c := World.BAR_START + Vector3(-0.3, 0, 0)
	eyes(w, c + Vector3(0.5, 0, 1.3), c + Vector3(0, 1.35, 0))
	await wait(1.0)
	await shot("tireuse_client")
	eyes(w, c + Vector3(-0.3, 0, -0.9), c + Vector3(0, 1.35, 0))
	await wait(1.0)
	await shot("tireuse_patron")
	Game.minutes = 22 * 60
	await wait(1.0)
	await shot("tireuse_nuit")


## His fists: seen at rest and with a can, a punch thrown, a troublemaker down at the third.
static func _poings() -> void:
	var w := await _new_game(true, true)
	var tl := World.BAR_START
	eyes(w, tl + Vector3(0, 0, -2.2), tl + Vector3(0, 0.9, 0))
	await wait(0.6)
	await shot("poings_repos")
	w.player.carry = {"kind": "canette", "drink": Catalog.DRINKS.keys()[0]}
	await wait(0.6)
	await shot("poings_canette")
	w.player.carry = {}
	var n := Npc.new()
	w.npc_root.add_child(n)
	n.setup(w, "rnd_t:77", "Kevin", true)
	n.global_position = tl + Vector3(2.0, 0.1, -2.2)
	await wait(1.0)
	eyes(w, tl + Vector3(0.9, 0, -2.2), n.global_position + Vector3(0, 1.3, 0))
	await wait(0.3)
	for k in 3:
		# He walks on: the boss follows and faces him before each punch.
		var at: Vector3 = n.global_position
		var back := (w.player.global_position - at)
		back.y = 0.0
		eyes(w, at + back.normalized() * 1.0, at + Vector3(0, 1.3, 0))
		w.player.hands.punch()
		await wait(0.12)
		if k == 0:
			await shot("poings_coup")
		await wait(0.45)
	check(n.ko, "le fauteur de trouble est KO après 3 coups (coups : %d)" % n._punches)
	await wait(0.5)
	await shot("poings_ko")


## The street, from several points of view (for the eye: the façades, the bar's shop front,
## the supermarket, the street from inside the bar), by day and by night.
static func _rue() -> void:
	var w := await _new_game(true, true)
	var cam := Camera3D.new()
	cam.fov = 62.0
	w.add_child(cam)
	var dx := World.DOOR_X
	var z := World.HALF_Z
	var views := [
		["face", Vector3(dx + 1.0, 1.7, z + 14.5), Vector3(dx, 4.5, z)],
		["large", Vector3(dx + 17.0, 2.0, z + 9.5), Vector3(dx - 4.0, 3.5, z)],
		["devanture", Vector3(dx + 2.5, 1.7, z + 5.5), Vector3(dx - 0.5, 2.6, z)],
		["supermarche", Vector3(Supermarche.DOOR_X + 2.0, 1.7, z + 7.5), Vector3(Supermarche.DOOR_X, 3.0, Supermarche.Z1)],
		["enfilade", Vector3(dx + 14.0, 1.7, z + 2.6), Vector3(dx - 20.0, 2.5, z + 1.5)],
		["enfilade_est", Vector3(dx - 8.0, 1.7, z + 3.0), Vector3(dx + 30.0, 2.5, z + 1.5)],
		["en_face", Vector3(dx, 1.7, z + 3.5), Vector3(dx + 2.0, 4.5, z + 16.0)],
	]
	for hour in [17.0, 22.5]:
		Game.minutes = hour * 60.0
		await wait(0.4)
		cam.current = true
		for v in views:
			cam.global_position = v[1]
			cam.look_at(v[2], Vector3.UP)
			var f0 := Engine.get_frames_drawn()
			await wait(0.5)
			if v[0] == "large":
				print("rue %s %dh : %d img/s" % [v[0], int(hour), int((Engine.get_frames_drawn() - f0) / 0.5)])
			await shot("rue_%s_%dh" % [v[0], int(hour)])
		eyes(w, Vector3(dx + 0.5, 0.1, z - 5.0), Vector3(dx, 1.6, z + 6.0))
		await wait(0.6)
		await shot("rue_interieur_%dh" % int(hour))


## No more [B] bar: tiles and wallpaper come in parcels (Matériel > Déco), laid by hand.
static func _chantier() -> void:
	var w := await _new_game(true, true)
	var tl := World.BAR_START
	check(Catalog.item("carton:sol_damier").get("kind", "") == "chantier", "le carton de damier existe")
	Game.phone_unlocked = true
	Game.money = 500
	var ph: Phone = _main.hud.phone
	ph.open()
	await wait(0.7)
	ph.ui._shop_filter = "deco"
	ph.open_app("shop")
	await wait(0.4)
	await shot("chantier_phone")
	ph.close()
	await wait(0.5)
	w._on_unpacked("carton:sol_damier", Vector3.ZERO, null)
	check(w.player.carry.get("kind", "") == "carrelage" and int(w.player.carry.left) == Catalog.TILE_M2, "le carton en main (%s)" % str(w.player.carry))
	eyes(w, tl + Vector3(0, 0, -2.0), tl + Vector3(0.3, -1.5, -0.4))
	await wait(0.4)
	await shot("chantier_carton")
	check(w.player.focus == w.chantier, "on vise le sol avec le carton")
	var laid := 0
	for k in 3:
		var a: Dictionary = w.chantier.hold_action(w.player)
		if a.get("job", "") == "chantier":
			w.chantier.hold_done(w.player, a)
			laid += 1
		eyes(w, tl + Vector3(0.6 * (k + 1), 0, -2.0), tl + Vector3(0.6 * (k + 1) + 0.3, -1.5, -0.4))
		await wait(0.3)
	check(laid >= 2, "du carrelage posé (%d m²)" % laid)
	await shot("chantier_sol")
	# Wallpaper: a roll, the wall in front of him.
	w.player.carry = {}
	w._on_unpacked("rouleau:fleuri", Vector3.ZERO, null)
	w._on_unpacked("rouleau:fleuri", Vector3.ZERO, null)
	check(w.player.carry.get("kind", "") == "papier" and int(w.player.carry.left) == 2 * int(Catalog.ROLL_M / World.CELL), "deux rouleaux en main")
	eyes(w, tl + Vector3(-1.0, 0, -2.0), tl + Vector3(-1.0, 1.4, -9.0))
	await wait(0.4)
	await shot("chantier_rouleau")
	var a2: Dictionary = w.chantier.hold_action(w.player)
	check(a2.get("job", "") == "chantier", "on vise un mur avec le rouleau (%s)" % a2.get("text", "rien"))
	if a2.get("job", "") == "chantier":
		w.chantier.hold_done(w.player, a2)
	await wait(0.4)
	await shot("chantier_mur")
	check(Game.wall_finish.values().has("fleuri"), "le mur est tapissé")


## Cartons put down by the bar, as the boss does it: n cans of each drink (packs of 6).
static func _stock(w: World, cans: Dictionary, at := World.BAR_START + Vector3(-1.3, 0, -0.3)) -> void:
	var k := 0
	for d in cans:
		var n := int(cans[d])
		while n > 0:
			var c := Carton.make(d, mini(n, Catalog.PACK), true)
			w.add_child(c)
			c.global_position = at + Vector3(-(k / 2) * 0.75, 0, (k % 2) * 0.5)
			n -= Catalog.PACK
			k += 1
	Frigo.recount(w.get_tree())


## Cartons: put down where he aims, they stay shut until he opens them ([E]) and shuts them
## ([F]); he takes up to 4 cans, gives each client the one he ordered (each can flies to the
## client's hand), a cold one earns a tip; the empty carton goes to the bin. A delivered box
## stays there, open and empty, once unpacked.
static func _prendre() -> void:
	var w := await _new_game(true, true)
	var pl: Player = w.player
	var ids: Array = Catalog.DRINKS.keys()
	var d0: String = ids[0]
	var d1: String = ids[1]
	var tl := World.BAR_START
	pl.carry = {"kind": "packs", "items": {d0: 1, d1: 1}, "due": {}}
	eyes(w, tl + Vector3(-1.5, 0, -2.4), tl + Vector3(-1.5, 0, -1.0))
	await wait(0.5)
	check(pl.focus is Player.DropSpot and pl.focus_action.get("job", "") == "poser", "viser le sol : poser le carton (%s)" % pl.focus_action.get("text", "rien"))
	await shot("carton_poser_vise")
	var top := pl.top_pack_drink()
	pl._complete(pl.focus_action)
	await wait(0.6)
	var boxes := w.get_tree().get_nodes_in_group("carton")
	check(boxes.size() == 1, "un carton par terre (%d)" % boxes.size())
	var box: Carton = boxes[0] if boxes.size() > 0 else null
	if box == null:
		return
	check(box.drink == top and box.left == 6 and not box.open, "plein et fermé")
	check(pl.carry_kind() == "packs" and Supermarche.packs_in(pl.carry) == 1, "l'autre carton reste en main")
	check(int(Game.cans.get(top, 0)) == 6, "le bar compte ses 6 canettes (%s)" % str(Game.cans))
	pl.carry = {}
	await wait(1.0)
	check(not box.open, "il ne s'ouvre pas tout seul")
	await shot("carton_ferme")
	var a: Dictionary = box.hold_action(pl)
	check(a.get("job", "") == "c_ouvrir" and a.get("alt", {}).get("job", "") == "c_porter", "[E] ouvrir, [F] porter")
	box.hold_done(pl, a)
	await wait(0.6)
	await shot("carton_ouvert")
	a = box.hold_action(pl)
	check(a.get("job", "") == "c_canette" and a.get("alt", {}).get("job", "") == "c_fermer", "ouvert : [E] canette, [F] fermer")
	for i in 4:
		box.hold_done(pl, box.hold_action(pl))
		await wait(0.12)
	check(Player.cans_of(pl.carry).size() == 4, "4 canettes en main (%d)" % Player.cans_of(pl.carry).size())
	check(box.hold_action(pl).get("job", "") != "c_canette", "pas une cinquième (%s)" % box.hold_action(pl).get("text", ""))
	await wait(0.5)
	check(pl._carry_view.get_child_count() == 4, "on les voit toutes les 4 (%d)" % pl._carry_view.get_child_count())
	await shot("carton_4_canettes")
	# Back in the carton: [E] with full hands, [F] otherwise; even into the empty carton.
	var left0 := box.left
	a = box.hold_action(pl)
	check(a.get("job", "") == "c_remettre", "mains pleines : [E] remettre (%s)" % a.get("text", ""))
	box.hold_done(pl, a)
	await wait(0.6)
	check(Player.cans_of(pl.carry).size() == 3 and box.left == left0 + 1, "une canette retourne dans le carton (%d en main, %d dedans)" % [Player.cans_of(pl.carry).size(), box.left])
	a = box.hold_action(pl)
	check(a.get("job", "") == "c_canette" and a.get("alt", {}).get("job", "") == "c_remettre", "[E] en reprendre une, [F] remettre")
	box.hold_done(pl, a.alt)
	await wait(0.6)
	check(box.left == left0 + 2, "et une autre avec [F] (%d dedans)" % box.left)
	box.left = 0
	box.refresh()
	a = box.hold_action(pl)
	check(a.get("job", "") == "c_remettre", "même dans le carton vide (%s)" % a.get("text", ""))
	box.hold_done(pl, a)
	await wait(0.6)
	check(box.left == 1, "elle y est (%d)" % box.left)
	# Two clients, two orders: each gets his own beer, the can in hand flies to him.
	pl.carry = {}
	await wait(0.4)
	pl.add_can({"drink": d1, "cold": 0.0}, box.hold_pos())
	pl.add_can({"drink": d0, "cold": 0.95}, box.hold_pos())
	pl.add_can({"drink": d1, "cold": 0.0}, box.hold_pos())
	await wait(0.5)
	var ns: Array = []
	for k in 2:
		var n := Npc.new()
		w.npc_root.add_child(n)
		n.setup(w, "rnd:%d" % (7 + k), "Client %d" % k, false)
		n.global_position = tl + Vector3(-0.6 + k * 1.2, 0.1, -2.6)
		ns.append(n)
	await wait(0.5)
	ns[0].order = d0
	ns[1].order = d1
	for n in ns:
		n.state = "commande"
	eyes(w, tl + Vector3(0, 0, -4.2), tl + Vector3(0, 1.2, -2.6))
	var money := Game.money
	pl.focus = ns[0]
	pl._complete(pl._ask(ns[0]))
	await wait(0.05)
	check(ns[0].state != "commande", "le premier a eu sa %s (%s)" % [d0, ns[0].state])
	var rest: Array = Player.cans_of(pl.carry)
	check(rest.size() == 2 and rest.all(func(c): return c.drink == d1), "il reste les 2 %s en main" % d1)
	check(pl._flying_off.size() == 1, "c'est la canette de la main qui vole vers lui")
	var crb: Node3D = ns[0]._glass.rb if ns[0]._glass else null
	check(crb != null and not crb.visible, "sa canette reste cachée tant que la mienne vole")
	await shot("donner_vol")
	await wait(0.8)
	check(crb != null and crb.visible, "puis il l'a en main")
	check(Game.money >= money + 2, "glacée : pourboire en plus (%d €)" % (Game.money - money))
	await shot("donner_fraiche")
	ns[1].state = "commande"
	pl.focus = ns[1]
	pl._complete(pl._ask(ns[1]))
	await wait(0.6)
	check(ns[1].state != "commande" and Player.cans_of(pl.carry).size() == 1, "le second a la sienne, une reste en main (%s, %d, %s)" % [ns[1].state, Player.cans_of(pl.carry).size(), pl.focus_action.get("text", "")])
	# The empty carton: picked up, thrown in the bin.
	pl.carry = {}
	box.left = 0
	box.refresh()
	await wait(0.3)
	a = box.hold_action(pl)
	check(a.get("job", "") == "c_vide", "carton vide : le prendre (%s)" % a.get("text", ""))
	box.hold_done(pl, a)
	await wait(0.5)
	check(pl.carry_kind() == "carton_vide", "le carton vide en main")
	await shot("carton_vide_main")
	var bin := w.place_item("poubelle", tl + Vector3(-2.5, 0, -2.5), 0.0, 0)
	a = bin.hold_action(pl)
	check(a.get("job", "") == "jeter", "à la poubelle (%s)" % a.get("text", ""))
	bin.hold_done(pl, a)
	await wait(0.5)
	check(pl.carry.is_empty(), "jeté")
	# A delivery: unpacked, its box stays there, open and empty.
	var pc := Parcel.create("plante")
	pc.unpacked.connect(w._on_unpacked.bind(pc))
	w.parcel_root.add_child(pc)
	pc.global_position = tl + Vector3(-1.5, 0, -1.5)
	await wait(0.3)
	a = pc.hold_action(pl)
	check(a.get("alt", {}).get("job", "") == "colis_porter", "un colis se porte aussi ([F])")
	pc.hold_done(pl, {"job": "parcel"})
	await wait(0.6)
	w.builder.cancel_place()
	var empties := w.get_tree().get_nodes_in_group("carton").filter(func(c): return c.drink == "")
	check(empties.size() == 1, "le carton du colis reste là, vide")
	eyes(w, tl + Vector3(-1.5, 0, -3.2), tl + Vector3(-1.5, 0.3, -1.5))
	await wait(0.8)
	await shot("colis_vide")


## No place left at a table: the client takes his can at the bar and goes off with it.
static func _emporter() -> void:
	var w := await _new_game(true, true)
	var tl := World.BAR_START
	var n := Npc.new()
	w.npc_root.add_child(n)
	n.setup(w, "rnd:12", "Gégé", false)
	n.global_position = tl + Vector3(0.5, 0.1, 1.2)
	await wait(0.5)
	n.takeaway = true
	n._start_drinking({"drink": Catalog.DRINKS.keys()[0], "fill": 1.0, "can": true})
	eyes(w, tl + Vector3(0, 0, -1.0), n.global_position + Vector3(0, 1.3, 0))
	await wait(0.6)
	await shot("emporter")
	check(n.state == "leave" and n._glass != null, "il repart avec sa canette (%s)" % n.state)
	var dirty := w.get_tree().get_nodes_in_group("dirty_glass").size()
	n._depart()
	await wait(0.3)
	check(w.get_tree().get_nodes_in_group("dirty_glass").size() == dirty, "pas de canette laissée par terre")


## The road holds him up (it had no floor: he fell through).
static func _route() -> void:
	var w := await _new_game(true, true)
	for z in [World.HALF_Z + 7.0, World.HALF_Z + 11.0]:
		eyes(w, Vector3(2.0, 0.5, z), Vector3(2.0, 1.0, z + 3.0))
		await wait(1.5)
		check(w.player.global_position.y > -0.3, "debout sur la route à z=%.1f (y=%.2f)" % [z, w.player.global_position.y])


## The fridges: bought and put anywhere, aimed at anywhere on them; the boss opens and shuts
## them himself, takes cans out (the coldest first), empties his cartons into them.
static func _frigo() -> void:
	var w := await _new_game(true, true)
	var pl: Player = w.player
	var ids: Array = Catalog.DRINKS.keys()
	var tl := World.BAR_START
	var p := w.place_item("petit_frigo", tl + Vector3(-1.6, 0, -0.4), 0.0, 0)
	var fr := p.frigo()
	check(fr != null, "le petit frigo est un frigo")
	if fr == null:
		return
	for i in 6:
		fr.put({"drink": ids[0], "cold": 0.8})
	for i in 6:
		fr.put({"drink": ids[1], "cold": 0.2})
	await wait(0.6)
	Frigo.recount(w.get_tree())
	check(int(Game.cans.get(ids[0], 0)) == 6, "le bar compte les canettes du frigo")
	var fp := p.global_position
	# Aimed at its top corner, not its middle.
	eyes(w, fp + Vector3(0.25, 0, -1.5), fp + Vector3(0.38, 1.15, -0.2))
	await wait(0.4)
	check(pl.focus == p and pl.focus_action.get("job", "") == "frigo_ouvrir", "visé dans le coin : ouvrir (%s)" % pl.focus_action.get("text", "rien"))
	await shot("frigo_ferme")
	pl._complete(pl.focus_action)
	await wait(1.0)
	check(fr.open, "ouvert")
	await wait(1.0)
	check(fr.open, "et il reste ouvert")
	await shot("frigo_ouvert")
	var a: Dictionary = fr.hold_action(pl)
	check(a.get("job", "") == "canette" and a.get("alt", {}).get("job", "") == "frigo_fermer", "[E] prendre, [F] fermer (%s)" % a.get("text", ""))
	for i in 3:
		fr.hold_done(pl, fr.hold_action(pl))
		await wait(0.1)
	check(Player.cans_of(pl.carry).size() == 3, "3 canettes en main")
	check(float(Player.cans_of(pl.carry)[0].cold) >= 0.7, "les plus fraîches d'abord")
	await wait(0.4)
	await shot("frigo_3_canettes")
	pl.carry = {}
	# Two cartons in his arms: emptied into it, the empty one stays in his hands.
	pl.carry = {"kind": "packs", "items": {ids[0]: 1, ids[1]: 1}, "due": {}}
	eyes(w, fp + Vector3(0.2, 0, -1.5), fp + Vector3(0, 0.7, 0))
	await wait(0.6)
	a = fr.hold_action(pl)
	check(a.get("job", "") == "ranger", "ranger les cartons (%s)" % a.get("text", ""))
	var before := fr.count()
	fr.hold_done(pl, a)
	await wait(0.7)
	await shot("frigo_vol")
	await wait(4.0)
	check(fr.count() == before + 12, "12 canettes rangées (%d)" % (fr.count() - before))
	check(pl.carry_kind() == "carton_vide", "le dernier carton vide reste en main (%s)" % pl.carry_kind())
	check(w.get_tree().get_nodes_in_group("carton").size() == 1, "le premier est tombé à ses pieds")
	await shot("frigo_range")
	pl.carry = {}
	fr.hold_done(pl, {"job": "frigo_fermer"})
	await wait(1.2)
	check(not fr.open, "refermé")
	await shot("frigo_referme")
	# The big chest: more room, colder.
	var g := w.place_item("grand_frigo", tl + Vector3(1.7, 0, 1.6), 0.0, 0)
	var gf := g.frigo()
	check(gf != null and gf.cap() > fr.cap(), "le grand frigo tient plus")
	if gf == null:
		return
	for i in 30:
		gf.put({"drink": ids[i % 3], "cold": 1.0})
	eyes(w, g.global_position + Vector3(0.3, 0, -1.5), g.global_position + Vector3(0.8, 0.7, -0.25))
	await wait(0.4)
	check(pl.focus == g and pl.focus_action.get("job", "") == "frigo_ouvrir", "le grand aussi, visé au bord (%s)" % pl.focus_action.get("text", "rien"))
	await shot("grand_frigo_ferme")
	look(w, g.global_position, 2.6, PI * 0.7)
	await wait(0.2)
	await shot("grand_frigo_cote")
	w.player.camera.current = true
	gf.hold_done(pl, {"job": "frigo_ouvrir"})
	await wait(1.2)
	await shot("grand_frigo_ouvert")
	look(w, g.global_position, 3.0, PI)
	await wait(0.2)
	await shot("grand_frigo_vue")
	w.player.camera.current = true
	check(Frigo.tip_for(1.0) == 2 and Frigo.tip_for(0.5) == 1 and Frigo.tip_for(0.0) == 0, "glacée +2 €, fraîche +1 €, tiède rien")


## Tables bring people: with only the camping table, nobody stays (they take their can and
## go); a table bought, they stay at it, order from their place and the boss brings the can there.
static func _tables() -> void:
	var w := await _new_game(true, true)
	check(w.table_places() == 0, "la table de camping ne fait pas de places (%d)" % w.table_places())
	_stock(w, {"kro": 12})
	Game.money = 200
	Bar.of(w).refresh()
	Engine.time_scale = 4.0
	w.toggle_open()
	var most := 0
	var stayed := 0
	for k in 60:
		await wait(0.5)
		most = maxi(most, w.client_count())
		for c in w.npc_root.get_children():
			if c is Npc and not c.is_trouble and (c.state == "boire" or c.seat != null):
				stayed += 1
	check(most <= World.TAKEAWAY, "sans table, pas plus que les clients à emporter (%d au plus)" % most)
	check(stayed == 0, "sans table, personne ne reste (%d)" % stayed)
	w.place_item("mange_debout", World.BAR_START + Vector3(0.0, 0.0, 3.0), 0.0, 0)
	check(w.table_places() == 2, "un mange-debout, deux places (%d)" % w.table_places())
	most = 0
	var n: Npc = null
	for k in 90:
		await wait(0.5)
		most = maxi(most, w.client_count())
		for c in w.npc_root.get_children():
			if c is Npc and c.state == "commande" and c.seat != null:
				n = c
		if n:
			break
	Engine.time_scale = 1.0
	check(most <= 2 + World.TAKEAWAY, "pas plus de clients que de places + à emporter (%d au plus)" % most)
	check(n != null, "un client commande depuis sa place à la table")
	if n == null:
		return
	check(n.target == null and n.global_position.distance_to(n.seat_spot()) < 1.2, "il est à sa place, pas au comptoir (%.1f m)" % n.global_position.distance_to(n.seat_spot()))
	eyes(w, n.global_position + Vector3(0.4, 0, 1.6), n.global_position + Vector3(0, 1.2, 0))
	await wait(0.5)
	await shot("tables_commande")
	w.player.carry = {"kind": "canette", "drink": n.order}
	var money := Game.money
	n.hold_done(w.player, {"job": "give"})
	await wait(1.5)
	check(n.state == "boire", "servi à table, il boit (%s)" % n.state)
	check(w.player.carry.is_empty(), "la canette a quitté la main du patron")
	await shot("tables_boit")
	var tl := World.BAR_START
	eyes(w, tl + Vector3(1.6, 0, -1.8), tl + Vector3(0, 0.6, 0))
	await wait(0.6)
	await shot("tables_vue")


## Close up on a pote's hand round his can, then his glass: the fingers and the thumb wrap
## round it (carrying it, then drinking from it), and open again once he lets go.
static func _prise() -> void:
	var w := await _new_game(true, true)
	var at := World.BAR_START + Vector3(0.0, 0.0, 2.0)
	var p := PoteBody.create(w, at, PI, 0.0, 0)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.02
	w.add_child(cam)
	for kind in ["canette", "verre"]:
		var g := Chope.make_can(w) if kind == "canette" else Chope.make(w)
		p.take(g)
		await wait(1.2)
		check(p.grip._fold[1] > 0.3 and p.grip._curl[1] > 0.1, "%s : le pouce (%.2f rad) et les doigts (%.2f) se referment dessus" % [kind, p.grip._fold[1], p.grip._curl[1]])
		var c: Vector3 = g.rb.global_position + Vector3(0, Chope.H * 0.3, 0)
		var bx := p.global_basis.x
		var bz := p.global_basis.z
		for v in [["face", bz * 0.75 + bx * 0.25], ["dessus", bz * 0.45 + bx * 0.2 + Vector3(0, 0.5, 0)], ["cote", -bx * 0.7 + bz * 0.25], ["dos", -bz * 0.5 - bx * 0.75 + Vector3(0, 0.5, 0)]]:
			cam.global_position = c + v[1]
			cam.look_at(c)
			cam.current = true
			await wait(0.15)
			await shot("%s_%s" % [kind, v[0]])
		# A sip (nobody ticks him here: lifted by hand): he still holds it, tipped over his mouth.
		for k in 11:
			p.moves.sip = k / 10.0
			await wait(0.05)
		await wait(0.4)
		cam.global_position = g.rb.global_position + bz * 0.8 - bx * 0.5 + Vector3(0, 0.1, 0)
		cam.look_at(g.rb.global_position)
		await wait(0.1)
		await shot("%s_boit" % kind)
		p.moves.sip = 0.0
		p.let_go()
		await wait(0.8)
		check(p.grip._fold[1] < 0.02 and p.grip._curl[1] < 0.02, "%s lâché : la main se rouvre" % kind)
		if kind == "canette":
			cam.global_position = c + bz * 0.75 + bx * 0.25
			cam.look_at(c)
			await wait(0.1)
			await shot("lache")
		if is_instance_valid(g.rb):
			g.rb.queue_free()


## Clients' traits of character: the round at a table, the glass left on the table and the
## pique-assiette who drinks from it (and the fight), the can thrown, the râleur boxed quiet,
## the slate claimed, the singer in his corner, the clumsy one's puddle.
## The empty can falls from the client's hand and lies whole on the floor (no crushed can out
## of nowhere); aiming at him is not aiming at it; the boss picks it up and bins it.
static func _vides() -> void:
	var w := await _new_game(true, true)
	var at := World.BAR_START + Vector3(0.0, 0.0, 3.0)
	var bin := w.place_item("poubelle", at + Vector3(-2.5, 0, 0), 0.0, 0)
	Game.is_open = true
	w._spawn_t = 1e9
	var n := _client(w, "Gégé", at)
	await wait(0.5)
	n._start_drinking({"drink": Catalog.DRINKS.keys()[0], "fill": 0.02, "can": true})
	var g := n._glass
	await wait(0.5)
	n.avatar.let_go()
	await wait(0.2)
	var e: EmptyCan = null
	for x in w.get_tree().get_nodes_in_group("empty_can"):
		e = x
	check(e != null and e.can == g, "la canette lâchée est la vraie, pas une autre")
	if e == null:
		return
	var crushed := 0
	for m in w.mess_root.get_children():
		if m is Mess and m.kind == "canette":
			crushed += 1
	check(crushed == 0, "pas de canette écrasée sortie de nulle part (%d)" % crushed)
	await wait(2.0)
	var y := e.hold_pos().y
	check(y < 0.2, "elle est tombée par terre (y=%.2f)" % y)
	# Aimed at the client standing over it: it's him, not the can.
	n.global_position = Vector3(e.hold_pos().x, 0.0, e.hold_pos().z) + Vector3(0.1, 0, 0)
	n.state = "wander"
	n._has_dest = false
	await wait(0.2)
	eyes(w, n.global_position + Vector3(0, 0, 1.6), n.global_position + Vector3(0, 1.0, 0))
	await wait(0.3)
	check(not (w.player.focus is EmptyCan), "on vise le client, pas la canette à ses pieds (%s)" % w.player.focus_action.get("text", "rien"))
	n.queue_free()
	await wait(0.3)
	eyes(w, e.hold_pos() + Vector3(0, 0, 1.3), e.hold_pos())
	await wait(0.3)
	await shot("vides_sol")
	check(w.player.focus == e, "on vise la canette vide (%s)" % w.player.focus_action.get("text", "rien"))
	var a := e.hold_action(w.player)
	check(a.get("job", "") == "vide", "on peut la ramasser (%s)" % a.get("text", ""))
	e.hold_done(w.player, a)
	await wait(0.4)
	check(w.player.carry_kind() == "vides" and (w.player.carry.drinks as Array).size() == 1, "elle est dans la main du patron")
	check(w.get_tree().get_nodes_in_group("empty_can").is_empty(), "plus rien par terre")
	await shot("vides_main")
	var b := bin.hold_action(w.player)
	check(b.get("job", "") == "jeter", "à la poubelle (%s)" % b.get("text", ""))
	bin.hold_done(w.player, b)
	check(w.player.carry.is_empty(), "jetée, les mains vides")
	# An old save's crushed can comes back a real one.
	w.spawn_mess("canette", at + Vector3(1, 0, 1))
	await wait(0.2)
	check(w.get_tree().get_nodes_in_group("empty_can").size() == 1, "ancienne canette écrasée : une vraie canette vide")
	var saved: Array = w.layout_data().get("vides", [])
	check(saved.size() == 1, "les canettes vides se sauvegardent (%d)" % saved.size())


static func _client(w: World, nm: String, at: Vector3, car := "") -> Npc:
	var n := Npc.new()
	w.npc_root.add_child(n)
	n.setup(w, "rnd:%d" % (randi() % 20), nm, false)
	n.caractere = car
	n.avatar.drink_mult = ClientTrait.drunk_mult(car)
	n.max_visits = 99
	n.global_position = at
	return n


static func _traits() -> void:
	var w := await _new_game(true, true)
	var dk: String = Catalog.DRINKS.keys()[0]
	w.place_item("mange_debout", World.BAR_START + Vector3(0.0, 0.0, 3.0), 0.0, 0)
	var tbl: Placeable = null
	for p in w.get_tree().get_nodes_in_group("placeable"):
		if p is Placeable and int(p.data.get("standing", 0)) > 0:
			tbl = p
	check(tbl != null, "une table pour s'asseoir")
	if tbl == null:
		return
	Game.is_open = true
	w._spawn_t = 1e9
	var tp := tbl.global_position
	# Le Généreux pays his round: the other one at his table orders too.
	var g := _client(w, "Gégé", tp + Vector3(0.8, 0, 0.8), "genereux")
	var b := _client(w, "Bébert", tp + Vector3(-0.8, 0, 0.8))
	await wait(0.4)
	for n: Npc in [g, b]:
		n._claim_seat()
		n.state = "choose"
	check(g._seat_ok() and b.seat == g.seat, "tous les deux à la même table")
	var k := g.round_for_table()
	check(k == 1, "le généreux paie sa tournée à l'autre (%d)" % k)
	check(b.state == "go_cmd" and b.has_meta("tournee"), "et ils commandent (%s)" % b.state)
	var lone := _client(w, "Solo", tp + Vector3(5, 0, 3), "genereux")
	await wait(0.2)
	check(lone.round_for_table() == 0, "sans table, pas de tournée")
	# He leaves his glass on his table and goes off.
	for n: Npc in [b]:
		n.state = "wander"
		n.go_to(w.client_point(tp + Vector3(6, 0, 4)))
	g.global_position = g.seat_spot()
	g._start_drinking({"drink": dk, "fill": 1.0, "can": false})
	await wait(0.6)
	check(g._park_glass(), "il pose son verre sur sa table")
	var pg: Chope = g.parked
	check(pg != null and g._glass == null, "il s'en souvient (verre posé, mains vides)")
	if pg == null:
		return
	var top := tbl.global_position.y + tbl.height
	check(absf(pg.rb.global_position.y - Chope.H * 0.5 - top) < 0.05, "le verre est posé sur le plateau (%.2f / %.2f)" % [pg.rb.global_position.y - Chope.H * 0.5, top])
	g.state = "wander"
	g.go_to(w.client_point(tp + Vector3(4, 0, -3)))
	await wait(2.5)
	eyes(w, tp + Vector3(2.2, 0, 2.2), pg.rb.global_position)
	await wait(0.3)
	await shot("traits_verre_pose")
	# The pique-assiette helps himself.
	var p := _client(w, "Pique", tp + Vector3(-3, 0, 2), "pique")
	await wait(0.3)
	check(ClientTrait.parked_glass_for(p) == g, "le pique-assiette repère le verre posé")
	p.start_pique(g)
	var before := pg.fill
	for i in 40:
		await wait(0.25)
		if p.state == "pique_reste":
			break
	check(p.state == "pique_reste" and pg.fill < before - 0.2, "il boit dedans (%s, %.2f → %.2f)" % [p.state, before, pg.fill])
	await shot("traits_pique")
	# The owner comes back for it, sees who drank it: fight.
	g._parked_away = false
	g._go_back_to_glass()
	for i in 60:
		await wait(0.25)
		if g.state != "reprend":
			break
	check(not pg.rb.has_meta("pique") and is_instance_valid(pg.rb), "il a repris son verre")
	check(g.state == "baston" or p.ko, "et il cherche la bagarre au pique-assiette (%s)" % g.state)
	for i in 40:
		await wait(0.25)
		if p.ko:
			break
	check(p.ko, "le pique-assiette finit par terre")
	for i in 60:
		await wait(0.25)
		if g._glass == pg:
			break
	check(g._glass == pg and g.parked == null, "puis il reprend son verre posé pendant la bagarre (%s)" % g.state)
	await wait(1.0)
	await shot("traits_baston")
	# Le Con throws his empty can.
	var con := _client(w, "Leconn", tp + Vector3(3, 0, -2), "con")
	var vic := _client(w, "Victime", tp + Vector3(5, 0, -1))
	await wait(0.4)
	var sat0: float = vic.sat
	Game.reputation = 5.0
	var rep0 := Game.reputation
	ClientTrait.throw_can(con, vic)
	await wait(1.0)
	check(vic.sat <= sat0 - 11.0, "la canette jetée touche sa victime (%.0f → %.0f)" % [sat0, vic.sat])
	check(Game.reputation < rep0, "et ça coûte en réputation")
	# Le Râleur: a punch and he's quiet, the room is grateful.
	var r := _client(w, "Raleur", tp + Vector3(2, 0, 3), "raleur")
	var nb := _client(w, "Voisin", tp + Vector3(3, 0, 3.5))
	await wait(0.4)
	var rs: float = r.sat
	var ns: float = nb.sat
	r.punched(r.global_position + Vector3(0, 1.5, 0), Vector3(1, 0, 0))
	check(r.calmed and not r.ko, "le râleur boxé se calme")
	check(absf(r.sat - rs) < 1.0 and nb.sat > ns + 3.0, "sans se vexer, et le voisin est content (%.0f → %.0f)" % [ns, nb.sat])
	# Le Fantôme: the slate is claimed.
	var f := _client(w, "Fanfan", tp + Vector3(-2, 0, -3), "fantome")
	await wait(0.3)
	f.owes = 6
	var ha := f.hold_action(w.player)
	check(ha.get("job", "") == "ardoise", "on peut réclamer l'ardoise (%s)" % ha.get("text", ""))
	var m0 := Game.money
	f.hold_done(w.player, {"job": "ardoise"})
	check(Game.money == m0 + 6 and f.owes == 0, "il paie son ardoise (%d €)" % (Game.money - m0))
	# Le Chanteur off to a corner.
	var ch := _client(w, "Dalida", tp + Vector3(1, 0, -3), "chanteur")
	await wait(0.3)
	var at := ClientTrait.corner_for(ch)
	check(w.is_inside(at) and not w.in_clutter(at), "son coin est dans la salle, libre")
	ch.start_chant(at)
	for i in 60:
		await wait(0.25)
		if ch._phase == 1:
			break
	check(ch.state == "chante" and ch._phase == 1, "il chante dans son coin (%s)" % ch.state)
	await wait(1.0)
	eyes(w, ch.global_position + Vector3(1.5, 0, 1.5), ch.global_position + Vector3(0, 1.4, 0))
	await wait(0.3)
	await shot("traits_chanteur")
	# Le Maladroit spills it.
	var md := _client(w, "Gaffeur", tp + Vector3(-3, 0, -1), "maladroit")
	await wait(0.3)
	md._start_drinking({"drink": dk, "fill": 1.0, "can": false})
	await wait(0.5)
	var mess := w.get_tree().get_nodes_in_group("mess").size()
	md.spill()
	await wait(0.3)
	check(md._glass == null, "le maladroit a renversé son verre")
	check(w.get_tree().get_nodes_in_group("mess").size() > mess, "flaque par terre")

## Several clients come in from both ends of the street at once, then go back out: nobody
## stays stuck in front of the door or on the terrace.
static func _entree() -> void:
	var w := await _new_game(true, true)
	await wait(1.0)
	var ns: Array[Npc] = []
	for i in 8:
		var n := Npc.new()
		w.npc_root.add_child(n)
		n.setup(w, "rnd:%d" % (40 + i), "Client %d" % i, false)
		var side := -1.0 if i % 2 == 0 else 1.0
		n.global_position = Vector3(World.DOOR_X + side * (10.0 + i * 0.8), 0.1, World.HALF_Z + 2.0 + (i % 3) * 0.9)
		n.state = "test"
		ns.append(n)
	await wait(0.3)
	for n in ns:
		n.go_to(w.entry_point())
	look(w, Vector3(World.DOOR_X, 0, World.HALF_Z + 1.0), 13.0)
	for k in 30:
		await wait(0.5)
		if k == 6:
			await shot("entree_approche")
		if k == 10:
			await shot("entree_porte")
		if ns.all(func(n: Npc) -> bool: return n.arrived()):
			break
	var inside := ns.filter(func(n: Npc) -> bool: return n.arrived()).size()
	check(inside == ns.size(), "les %d clients sont entrés (%d)" % [ns.size(), inside])
	for n in ns:
		if not n.arrived():
			print("   coincé : %s en %s vers %s" % [n.display_name, n.global_position, n._dest])
	await shot("entree_dedans")
	for n in ns:
		n.go_to(w.exit_point())
	for k in 40:
		await wait(0.5)
		if k == 5:
			await shot("entree_sortie")
		if ns.all(func(n: Npc) -> bool: return n.arrived()):
			break
	var out := ns.filter(func(n: Npc) -> bool: return n.arrived()).size()
	check(out == ns.size(), "les %d clients sont ressortis (%d)" % [ns.size(), out])
	for n in ns:
		if not n.arrived():
			print("   coincé : %s en %s vers %s" % [n.display_name, n.global_position, n._dest])


## Served, he holds the money out with his free hand (the can in the other), the boss takes
## it (the same note flies to him), the arm comes down and he goes off to drink.
static func _paiement() -> void:
	var w := await _new_game(true, true)
	var tl := World.BAR_START
	var n := Npc.new()
	w.npc_root.add_child(n)
	n.setup(w, "rnd:21", "Jojo", false)
	n.global_position = tl + Vector3(0.3, 0.1, 1.0)
	await wait(0.6)
	var dk: String = Catalog.DRINKS.keys()[0]
	eyes(w, tl + Vector3(0, 0.1, -0.9), n.global_position + Vector3(0, 1.2, 0))
	await wait(0.3)
	w.player.carry = {"kind": "canette", "drink": dk}
	await wait(0.3)
	n.order = dk
	n.state = "commande"
	var money := Game.money
	n.hold_done(w.player, {"job": "give"})
	await wait(0.9)
	var p := n.avatar.skel.get_node_or_null("Paiement") as Paiement
	check(p != null and Paiement.holds(n), "servi, il paie de la main libre")
	check(n.avatar.glass != null, "sa canette dans l'autre main (%s)" % n.state)
	await shot("paiement_tend")
	if p and p.money:
		var hand: Vector3 = p.money.global_position
		check(hand.distance_to(n.global_position + Vector3(0, 1.0, 0)) > 0.35, "le bras est tendu (argent à %.2f m de son ventre)" % hand.distance_to(n.global_position + Vector3(0, 1.0, 0)))
		check(Vector2(hand.x - n.global_position.x, hand.z - n.global_position.z).dot(Vector2(w.player.global_position.x - n.global_position.x, w.player.global_position.z - n.global_position.z)) > 0.0, "vers le patron")
	var cam := Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	var np := n.global_position
	var tp := w.player.global_position
	var across := Vector3(tp.z - np.z, 0, np.x - tp.x).normalized()
	cam.global_position = np + (tp - np) * 0.3 + across * 2.8 + Vector3(0, 1.4, 0)
	cam.look_at(np + (tp - np) * 0.3 + Vector3(0, 1.0, 0))
	cam.current = true
	if p and p.money:
		var sk := n.avatar.skel
		var sh: Vector3 = sk.global_transform * sk.get_bone_global_pose(p.moves._arm[p.side]).origin
		var hd: Vector3 = sk.global_transform * sk.get_bone_global_pose(p.moves._hand[p.side]).origin
		print("   épaule %s main %s (%.2f m), bras %.2f m" % [sh, hd, sh.distance_to(hd), p.moves.arm_len])
	await shot("paiement_cote")
	await wait(0.2)
	await shot("paiement_cote2")
	w.player.camera.current = true
	var fly: Node3D = p.money if p else null
	await wait(0.6)
	check(Game.money >= money, "l'argent est encaissé (%d -> %d)" % [money, Game.money])
	await wait(0.35)
	check(fly == null or not is_instance_valid(fly) or fly.global_position.distance_to(w.player.global_position) < 2.0, "le même billet vole jusqu'au patron")
	await wait(1.0)
	check(not Paiement.holds(n), "puis il baisse le bras")
	check(w.find_children("Argent", "", true, false).is_empty(), "pas d'argent resté en l'air ni de copie")
	await shot("paiement_fini")
	await wait(3.0)
	check(n.global_position.distance_to(tl + Vector3(0.3, 0, 1.0)) > 0.8 or n.arrived(), "et il repart boire (%s)" % n.state)



## The belly swells as he drinks, and he walks like a self-balancing pendulum: leaning first,
## his feet catching up late, the more so the rounder he is.
static func _ventre() -> void:
	var w := await _new_game(true, true)
	var at := World.BAR_START + Vector3(0, 0, 3.5)
	var a := PoteBody.create(w, at + Vector3(-0.7, 0, 0), 0.0, 0.0, 0)
	var b := PoteBody.create(w, at + Vector3(0.7, 0, 0), 0.0, 0.0, 1)
	for p: PoteBody in [a, b]:
		p.bounds = Rect2(-100, -100, 200, 200)
	a.plump = 0.0
	b.plump = 0.0
	a._show_belly()
	b._show_belly()
	check(b._belly_mi.size() == 3, "le ventre déforme peau, t-shirt et pantalon (%d)" % b._belly_mi.size())
	# He drinks a glass and a half: it shows.
	var g := Chope.make(w)
	g.set_fill(1.0)
	b.take(g)
	await wait(0.3)
	for i in 6000:
		b.tick(1.0 / 60.0, [b], i)
		if g.fill <= 0.0:
			break
	b.belly = minf(PoteBody.BELLY_MAX, b.belly)
	check(b.belly > 0.1, "boire remplit le ventre (%.2f)" % b.belly)
	b.belly = 1.0
	b._show_belly()
	var i_b := b._belly_mi[0].find_blend_shape_by_name("ventre") if b._belly_mi.size() > 0 else -1
	check(i_b >= 0 and b._belly_mi[0].get_blend_shape_value(i_b) > 0.9, "le ventre est gonflé à fond")
	eyes(w, at + Vector3(0, 1.3, 3.4), at + Vector3(0, 0.9, 0))
	await wait(0.4)
	await shot("ventre_face")
	eyes(w, at + Vector3(3.4, 1.3, 0.0), at + Vector3(0, 0.9, 0))
	await wait(0.4)
	await shot("ventre_profil")
	# Off they go, and stop: the round one leans further, and sways longer.
	var res := {}
	for p: PoteBody in [a, b]:
		p.position = at + Vector3(0, 0, -3)
		p.rotation.y = 0.0
		p.vel = Vector3.ZERO
		p.lean = Vector3.ZERO
		p._lean_v = Vector3.ZERO
		p.walk_to(at + Vector3(0, 0, 1.5))
		var most := 0.0
		var sway_after := 0.0
		var stopped := -1
		for i in 360:
			p.tick(1.0 / 60.0, [p], i)
			most = maxf(most, p.lean.length())
			if stopped < 0 and p.arrived:
				stopped = i
			if stopped >= 0 and i > stopped + 30:
				sway_after = maxf(sway_after, p.lean.length())
		res[p] = [most, sway_after, p.position.distance_to(at + Vector3(0, 0, 1.5))]
		print("  rondeur %.2f : penche %.1f°, balance encore %.1f° après l'arrêt, à %.2f m" % [p.roundness(), rad_to_deg(most), rad_to_deg(sway_after), res[p][2]])
	check(res[b][0] > res[a][0] * 2.0, "le rond penche bien plus que le maigre")
	check(res[b][1] > res[a][1], "et il balance plus longtemps après l'arrêt")
	check(res[a][2] < 0.4 and res[b][2] < 0.4, "les deux arrivent où ils allaient")
	# Caught mid-stride, side on.
	for p: PoteBody in [a, b]:
		p.position = at + Vector3(0, 0, -3) + (Vector3(-0.8, 0, 0) if p == a else Vector3(0.8, 0, 0))
		p.vel = Vector3.ZERO
		p.lean = Vector3.ZERO
		p._lean_v = Vector3.ZERO
		p.walk_to(p.position + Vector3(0, 0, 6))
	eyes(w, at + Vector3(4.0, 1.3, -2.0), at + Vector3(0, 0.9, -2.0))
	for i in 40:
		for p: PoteBody in [a, b]:
			p.tick(1.0 / 60.0, [a, b], i)
		await w.get_tree().process_frame
	await shot("ventre_marche")


## The small bar full (3 at the camping table, takeaways at the counter that is the same table):
## nobody stands in anyone, nobody keeps jerking about where he waits.
static func _foule() -> void:
	var w := await _new_game(true, true)
	_stock(w, {"kro": 12})
	Game.money = 200
	Bar.of(w).refresh()
	Engine.time_scale = 2.0
	w.toggle_open()
	var last := {}
	var jumps := {}
	var close := 0
	var frames := 0
	for k in 3000:
		await w.get_tree().physics_frame
		var ns := []
		for c in w.npc_root.get_children():
			if c is Npc and not c.ko:
				ns.append(c)
				var av: Vector3 = c.avatar.global_position
				if last.has(c) and c.state == "commande" and av.distance_to(last[c]) > 0.015:
					jumps[c.display_name + ":" + c.state] = jumps.get(c.display_name + ":" + c.state, 0) + 1
				last[c] = av
		frames += 1
		for i in ns.size():
			for j in range(i + 1, ns.size()):
				if ns[i].state in ["commande", "go_cmd", "boire"] and ns[j].state in ["commande", "go_cmd", "boire"] and ns[i].avatar.global_position.distance_to(ns[j].avatar.global_position) < 0.5:
					close += 1
	Engine.time_scale = 1.0
	check(jumps.is_empty(), "personne ne gigote en attendant (%s)" % jumps)
	check(close < frames / 50, "personne ne se rentre dedans (%d images sur %d)" % [close, frames])
