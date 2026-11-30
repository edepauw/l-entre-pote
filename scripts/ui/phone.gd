class_name Phone
extends PanelContainer

## The boss's smartphone: order things, hire people, check the books.

const W := 430.0
const H := 760.0

var hud: Hud
var _screen: VBoxContainer
var _app := "home"
var _slide := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.05, 0.05, 0.06), 42, Color(0.3, 0.3, 0.33), 4, 18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var bar := HBoxContainer.new()
	v.add_child(bar)
	var clock := UiTheme.label("16:00", 16, UiTheme.CREAM)
	clock.name = "Clock"
	bar.add_child(clock)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	bar.add_child(UiTheme.label("▮▮▮ 4G  87%", 14, UiTheme.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_screen = VBoxContainer.new()
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen.add_theme_constant_override("separation", 10)
	scroll.add_child(_screen)
	var home := Button.new()
	home.text = "●"
	home.flat = true
	home.add_theme_font_size_override("font_size", 26)
	home.pressed.connect(func() -> void:
		if _app == "home":
			close()
		else:
			open_app("home"))
	v.add_child(home)
	visible = false
	Game.money_changed.connect(func(_a: int, _d: int) -> void:
		if visible:
			open_app(_app))


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	visible = true
	_slide = 0.0
	Sfx.play("blip", 1.3)
	open_app("home")
	if Game.tutorial_step == 4:
		Game.tutorial_step = 5


func close() -> void:
	visible = false
	Sfx.play("blip", 0.9)


func _process(delta: float) -> void:
	if not visible:
		return
	_slide = minf(1.0, _slide + delta * 6.0)
	var vp := get_viewport_rect().size
	var e := 1.0 - pow(1.0 - _slide, 3.0)
	position = Vector2(vp.x - W - 40, vp.y - (H + 30) * e)
	(find_child("Clock", true, false) as Label).text = Game.clock_text()


func _clear() -> void:
	for c in _screen.get_children():
		_screen.remove_child(c)
		c.queue_free()


func open_app(app: String) -> void:
	_app = app
	_clear()
	match app:
		"home": _home()
		"shop": _shop()
		"jobs": _jobs()
		"money": _money()
		"rep": _rep()


func _title(t: String, sub := "", col := UiTheme.ACCENT) -> void:
	var l := UiTheme.label(t, 28, col, true)
	_screen.add_child(l)
	if sub != "":
		var s := UiTheme.label(sub, 15, UiTheme.MUTED)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_screen.add_child(s)


func _home() -> void:
	var hello := UiTheme.label("Salut patron !", 30, UiTheme.CREAM, true)
	_screen.add_child(hello)
	_screen.add_child(UiTheme.label("%s · jour %d" % [Game.fmt(Game.money), Game.day], 17, UiTheme.GOLD))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_screen.add_child(grid)
	var apps := [
		["shop", "Le Bon Coup", "Commandes livrées demain", Color(1.0, 0.45, 0.25)],
		["jobs", "Job & Potes", "Embaucher du monde", Color(0.35, 0.7, 1.0)],
		["money", "Mes Sous", "Les comptes du bar", Color(0.45, 0.85, 0.45)],
		["rep", "Réput'", "Ton rang dans le quartier", Color(1.0, 0.8, 0.3)],
	]
	for a in apps:
		var b := Button.new()
		b.custom_minimum_size = Vector2(185, 130)
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(a[3]).darkened(0.55), 22, a[3], 2, 10))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(a[3]).darkened(0.35), 22, a[3], 3, 10))
		b.text = "%s\n%s" % [a[1], a[2]]
		b.add_theme_font_size_override("font_size", 18)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(open_app.bind(a[0]))
		grid.add_child(b)
	if Game.orders.size() > 0:
		var names := Game.orders.map(func(id: String) -> String: return Catalog.item(id).name)
		var l := UiTheme.label("En livraison demain : " + ", ".join(names), 15, UiTheme.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_screen.add_child(l)


func _card(title: String, body: String, price: String, col: Color) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK_SOFT, 16, Color(1, 1, 1, 0.06), 1, 12))
	_screen.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var t := UiTheme.label(title, 19, col, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(t)
	h.add_child(UiTheme.label(price, 18, UiTheme.GOLD, true))
	var b := UiTheme.label(body, 15, UiTheme.MUTED)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(340, 0)
	v.add_child(b)
	return v


func _shop() -> void:
	_title("Le Bon Coup", "Le site où tout est d'occase mais rien n'est cassé. Livraison devant ta porte demain à 16 h.")
	for kind in [["attraction", "Attractions"], ["deco", "Déco & confort"]]:
		_screen.add_child(UiTheme.label(kind[1], 20, UiTheme.CREAM, true))
		var ids := []
		for id in Catalog.ITEMS:
			var it: Dictionary = Catalog.ITEMS[id]
			var k: String = it.kind
			if k == "trash":
				k = "deco"
			if k == kind[0] and it.price > 0:
				ids.append(id)
		ids.sort_custom(func(a: String, b: String) -> bool: return Catalog.ITEMS[a].level * 100000 + Catalog.ITEMS[a].price < Catalog.ITEMS[b].level * 100000 + Catalog.ITEMS[b].price)
		for id in ids:
			var it: Dictionary = Catalog.ITEMS[id]
			var locked: bool = it.level > Game.level
			var extra := ""
			if it.kind == "attraction":
				extra = "\n%s par partie · %d place%s" % [Game.fmt(it.earn), it.slots, "s" if it.slots > 1 else ""]
			var v := _card(it.name if not locked else "🔒 " + it.name, it.desc + extra, Game.fmt(it.price), UiTheme.CREAM if not locked else UiTheme.MUTED)
			var b := Button.new()
			if locked:
				b.text = "Rang %d requis : %s" % [it.level + 1, Catalog.LEVELS[it.level][1]]
				b.disabled = true
			else:
				var n := Game.orders.count(id)
				b.text = "Commander" + (" (×%d en route)" % n if n > 0 else "")
				b.disabled = Game.money < it.price
				b.pressed.connect(_order.bind(id))
			b.add_theme_font_size_override("font_size", 16)
			v.add_child(b)


func _order(id: String) -> void:
	var it := Catalog.item(id)
	if not Game.spend(it.price):
		return
	Game.orders.append(id)
	Sfx.play("buy")
	Game.toast.emit("Commandé : %s. Livraison demain à 16 h." % it.name, UiTheme.GOOD)
	open_app("shop")


func _jobs() -> void:
	_title("Job & Potes", "Des gens motivés, payés chaque nuit. Ils arrivent le lendemain de l'embauche.")
	for sid in Catalog.STAFF:
		var s: Dictionary = Catalog.STAFF[sid]
		var locked: bool = s.level > Game.level
		var v := _card("%s — %s" % [s.job, s.name], s.desc, "%s / nuit" % Game.fmt(s.salary), UiTheme.CREAM if not locked else UiTheme.MUTED)
		var b := Button.new()
		b.add_theme_font_size_override("font_size", 16)
		if locked:
			b.text = "Rang %d requis" % (s.level + 1)
			b.disabled = true
		elif Game.staff.has(sid):
			b.text = "Licencier (sniff)"
			b.pressed.connect(func() -> void:
				Game.staff.erase(sid)
				for st in get_tree().get_nodes_in_group("staff"):
					if st.role == sid:
						st.queue_free()
				Game.toast.emit("%s range son badge. Sans rancune." % s.name, UiTheme.MUTED)
				open_app("jobs"))
		elif Game.staff_pending.has(sid):
			b.text = "Arrive demain"
			b.disabled = true
		else:
			b.text = "Embaucher"
			b.pressed.connect(func() -> void:
				Game.staff_pending.append(sid)
				Sfx.play("buy")
				Game.toast.emit("%s commence demain à 16 h !" % s.name, UiTheme.GOOD)
				open_app("jobs"))
		v.add_child(b)


func _money() -> void:
	_title("Mes Sous", "Les comptes, sans comptes d'apothicaire.", UiTheme.GOOD)
	var t := Game.tonight
	_card("Ce soir", "Recette : %s\nDépenses : %s\nClients : %d" % [Game.fmt(t.income), Game.fmt(t.spent), t.clients], Game.fmt(Game.money), UiTheme.CREAM)
	_card("Salaires de la nuit", "Payés automatiquement au bilan.", "-" + Game.fmt(Game.salaries()), UiTheme.CREAM)
	if not Game.last_night.is_empty():
		var l := Game.last_night
		_card("Nuit dernière", "Recette : %s\nClients : %d · bagarres : %d" % [Game.fmt(l.get("income", 0)), l.get("clients", 0), l.get("fights", 0)], "", UiTheme.MUTED)


func _rep() -> void:
	_title("Réput'", "Les clients contents font grimper ta réputation. Chaque rang débloque du nouveau.", UiTheme.GOLD)
	for i in Catalog.LEVELS.size():
		var unl := []
		for id in Catalog.ITEMS:
			if Catalog.ITEMS[id].level == i and Catalog.ITEMS[id].price > 0:
				unl.append(Catalog.ITEMS[id].name)
		for sid in Catalog.STAFF:
			if Catalog.STAFF[sid].level == i:
				unl.append(Catalog.STAFF[sid].job)
		var col := UiTheme.GOLD if i == Game.level else (UiTheme.CREAM if i < Game.level else UiTheme.MUTED)
		_card("★ %d · %s" % [i + 1, Catalog.LEVELS[i][1]], ("Débloque : " + ", ".join(unl)) if unl.size() > 0 else "Le respect du quartier.", "%d pts" % Catalog.LEVELS[i][0], col)
	_screen.add_child(UiTheme.label("Ta réputation : %d pts" % int(Game.reputation), 18, UiTheme.GOLD, true))
