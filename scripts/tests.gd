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
	var list := [which] if which != "all" else ["start", "ragdoll", "trouble", "build", "staff", "night", "phone"]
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
			"gallery": await _gallery()
			"vue": await _vue()
			"potes": await _potes()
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


static func wait(sec: float) -> void:
	await _main.get_tree().create_timer(sec).timeout


static func shot(tag: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	_main.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, tag])


static func _new_game() -> World:
	Game.reset()
	await _main.start_world(false)
	var w: World = _main.world
	await wait(1.5)
	return w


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
	var w := await _new_game()
	check(w.nav.navigation_mesh.get_polygon_count() > 50, "navmesh cuite (%d polygones)" % w.nav.navigation_mesh.get_polygon_count())
	var parcels := w.get_tree().get_nodes_in_group("parcel")
	check(parcels.size() == 1, "un colis devant la porte")
	eyes(w, Vector3(-6.5, 0.1, 10.5), Vector3(-11, 1.0, 1))
	await wait(0.8)
	await shot("start")
	look(w, Vector3(-9, 0, 4), 18.0)
	await wait(0.8)
	await shot("bar")
	# Unpack and place the punching machine.
	var pc: Parcel = parcels[0]
	eyes(w, pc.global_position + Vector3(0, 0, -1.6), pc.global_position + Vector3(0, 0.5, 0))
	await wait(0.3)
	var pl: Player = w.player
	var hit := pl._ray_hit()
	print("     focus=", pl.focus, " cam=", pl.camera.global_position, " dir=", pl.aim_dir(), " hit=", hit.get("collider"), " at=", hit.get("position"), " pc=", pc.global_position, " in_tree=", pc.is_visible_in_tree())
	check(w.player.focus == pc, "le patron vise le colis")
	Input.action_press("interact")
	await wait(0.6)
	check(w.player.hold_ratio() > 0.2, "la jauge se remplit en maintenant [E] (%.0f %%)" % (w.player.hold_ratio() * 100.0))
	await shot("hold")
	await wait(1.2)
	Input.action_release("interact")
	await wait(0.2)
	check(w.builder.placing == "poing", "déballage -> placement de la machine")
	var err := w.builder.can_place(w.builder.ghost_size, Vector3(-4.0, 0, 1.0), 0.0, 0)
	check(err == "", "emplacement libre accepté (%s)" % err)
	var err2 := w.builder.can_place(w.builder.ghost_size, Vector3(-12.0, 0, 0.2), 0.0, 0)
	check(err2 != "", "emplacement sur le comptoir refusé (%s)" % err2)
	w.builder.cancel_place()
	Game.stock.erase("poing")
	w.place_item("poing", Vector3(-4.0, 0, 1.0), 0.0, 0)
	await wait(0.5)
	w.toggle_open()
	check(Game.is_open, "pancarte ouverte")
	w.fast_forward = 4.0
	var t0 := Game.money
	for i in 120:
		await wait(0.5)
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
	eyes(w, Vector3(-9, 0.1, 7.5), Vector3(-12, 1.0, 0.5))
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


static func _ragdoll() -> void:
	var w := await _new_game()
	var n := _spawn(w, Vector3(-9, 0.1, 6))
	await wait(0.8)
	eyes(w, Vector3(-9, 0.1, 9), Vector3(-9, 0.8, 6))
	n.knock_out(Vector3(3.0, 2.5, 0.5), null)
	await wait(0.15)
	await shot("ragdoll_fall")
	await wait(2.5)
	check(n.ko and n.ragdoll != null, "client KO en poupée de chiffon")
	check(n.ragdoll.is_resting(), "la poupée est au repos")
	var c := n.ragdoll.center()
	check(c.y < 1.0 and c.y > -0.3, "étalé par terre (y=%.2f)" % c.y)
	var skel := n.avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head"))
	check(head.origin.y < 1.2, "la tête est tombée (y=%.2f)" % head.origin.y)
	await shot("ragdoll")
	eyes(w, Vector3(-9, 0.1, 6) + Vector3(0, 0, 1.0).rotated(Vector3.UP, 0.0) + (n.ragdoll.center() - Vector3(-9, 0, 6)) * Vector3(1, 0, 1), n.ragdoll.center())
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
	w.builder._apply_tool(Vector3(-8.5, 0, 8.5), Vector3(-8.5, 0, 8.5))
	check(st.stairs.size() == 1, "escalier posé (%d)" % st.stairs.size())
	w.builder.set_tool("wall:mur")
	w.builder._apply_tool(Vector3(-3, 0, 6), Vector3(3, 0, 6))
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
			eyes(w, Vector3(-6.5, 0.1, 9.5), Vector3(-11, 1.2, 1))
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
	eyes(w, Vector3(-7, 0.1, 8), Vector3(-12, 1.0, 0.5))
	_main.hud.phone.open()
	await wait(0.6)
	await shot("phone_home")
	_main.hud.phone.open_app("shop")
	await wait(0.3)
	await shot("phone_shop")
	var before := Game.money
	_main.hud.phone._order("plante")
	check(Game.orders.has("plante") and Game.money < before, "commande passée")
	_main.hud.phone.open_app("jobs")
	await wait(0.3)
	await shot("phone_jobs")
	_main.hud.phone.close()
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
		if id in ["comptoir", "grattage", "bowling"]:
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
	Game.staff = ["caisse", "menage", "maintenance", "securite"]
	await _main.start_world(false)
	var w: World = _main.world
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
	check(counter.cash == 0 and Game.money >= money + 40, "Sophie Nances a ramassé la caisse")
	check(not poing.broken, "Gégé Laclé a réparé la machine")
	check(w.get_tree().get_nodes_in_group("mess").is_empty(), "Serge Pillière a nettoyé")
	var t := _spawn(w, Vector3(-6, 0.1, 6), true)
	t.knock_out(Vector3(1, 1, 0), null)
	for i in 60:
		await wait(0.25)
		if not is_instance_valid(t) or t.thrown:
			break
	check(not is_instance_valid(t) or t.thrown, "Bruno Videur a sorti le fauteur de troubles")
