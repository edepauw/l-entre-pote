class_name Hud
extends Control

## In-game overlay: money, clock, reputation, hold prompt and gauge, toasts, hints,
## build toolbar, the phone and the end-of-night report.

signal next_day_pressed

var world: World
var phone: Phone
var _money: Label
var _money_delta: Label
var _day: Label
var _clock: Label
var _state: Label
var _night_bar: ProgressBar
var _rank: Label
var _rep_bar: ProgressBar
var _prompt: PanelContainer
var _prompt_label: Label
var _gauge: Gauge
var _toasts: VBoxContainer
var _hint: PanelContainer
var _hint_label: Label
var _build_bar: PanelContainer
var _build_info: Label
var _build_tools: HBoxContainer
var _stock_box: HBoxContainer
var _level_label: Label
var _keys: Label
var _report: PanelContainer
var _mid: PanelContainer
var _right: PanelContainer
var _shown_money := 0.0
var _delta_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_top_bar()
	_gauge = Gauge.new()
	_gauge.hud = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gauge)
	_prompt = PanelContainer.new()
	_prompt.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 12, UiTheme.GOLD, 2, 14))
	_prompt_label = UiTheme.label("", 22, UiTheme.CREAM)
	_prompt.add_child(_prompt_label)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt)
	_toasts = VBoxContainer.new()
	_toasts.position = Vector2(1160, 120)
	_toasts.size = Vector2(420, 400)
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 8)
	add_child(_toasts)
	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.1, 0.08, 0.92), 14, UiTheme.ACCENT, 2, 16))
	_hint.position = Vector2(20, 140)
	_hint.custom_minimum_size = Vector2(380, 0)
	_hint_label = UiTheme.label("", 19, UiTheme.CREAM)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(350, 0)
	_hint.add_child(_hint_label)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_keys = UiTheme.label("[ZQSD] Marcher   [Espace] Sauter   [E] maintenir : agir   [Tab] Téléphone   [B] Construire   [Alt] Souris libre", 16, UiTheme.MUTED)
	_keys.position = Vector2(24, 860)
	UiTheme.shadowed(_keys, 2)
	add_child(_keys)
	_build_ui()
	phone = Phone.new()
	phone.hud = self
	add_child(phone)
	Game.toast.connect(toast)
	Game.money_changed.connect(_on_money)
	Game.reputation_changed.connect(func(_p: float, _l: int) -> void: _refresh_rep())
	_shown_money = Game.money
	_refresh_rep()


func _top_bar() -> void:
	var left := PanelContainer.new()
	left.position = Vector2(20, 18)
	left.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 16, Color(0, 0, 0, 0), 0, 18))
	add_child(left)
	var lv := VBoxContainer.new()
	left.add_child(lv)
	_money = UiTheme.label("", 40, UiTheme.GOLD, true)
	lv.add_child(_money)
	var row := HBoxContainer.new()
	lv.add_child(row)
	_day = UiTheme.label("", 18, UiTheme.MUTED)
	row.add_child(_day)
	_money_delta = UiTheme.label("", 18, UiTheme.GOOD)
	row.add_child(_money_delta)
	var mid := PanelContainer.new()
	_mid = mid
	mid.position = Vector2(600, 18)
	mid.custom_minimum_size = Vector2(300, 0)
	mid.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 16, Color(0, 0, 0, 0), 0, 16))
	add_child(mid)
	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(mv)
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 14)
	mv.add_child(crow)
	_clock = UiTheme.label("16:00", 36, UiTheme.CREAM, true)
	crow.add_child(_clock)
	_state = UiTheme.label("FERMÉ", 20, UiTheme.BAD, true)
	crow.add_child(_state)
	_night_bar = ProgressBar.new()
	_night_bar.show_percentage = false
	_night_bar.custom_minimum_size = Vector2(260, 8)
	_night_bar.max_value = 1.0
	mv.add_child(_night_bar)
	var right := PanelContainer.new()
	_right = right
	right.position = Vector2(1200, 18)
	right.custom_minimum_size = Vector2(360, 0)
	right.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 16, Color(0, 0, 0, 0), 0, 16))
	add_child(right)
	var rv := VBoxContainer.new()
	right.add_child(rv)
	_rank = UiTheme.label("", 20, UiTheme.CREAM, true)
	rv.add_child(_rank)
	_rep_bar = ProgressBar.new()
	_rep_bar.show_percentage = false
	_rep_bar.custom_minimum_size = Vector2(320, 10)
	_rep_bar.max_value = 1.0
	rv.add_child(_rep_bar)


func _build_ui() -> void:
	_build_bar = PanelContainer.new()
	_build_bar.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 16, UiTheme.BLUE, 2, 14))
	_build_bar.visible = false
	add_child(_build_bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_build_bar.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(UiTheme.label("CONSTRUCTION", 20, UiTheme.BLUE, true))
	_level_label = UiTheme.label("", 18, UiTheme.CREAM)
	head.add_child(_level_label)
	var close := Button.new()
	close.text = "Fermer [B]"
	close.pressed.connect(func() -> void: world.builder.close())
	head.add_child(close)
	_build_tools = HBoxContainer.new()
	_build_tools.add_theme_constant_override("separation", 6)
	v.add_child(_build_tools)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "X"]
	for i in BuildMode.TOOLS.size():
		var t: Array = BuildMode.TOOLS[i]
		var b := Button.new()
		b.text = "%s  %s" % [keys[i], t[0]]
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.set_meta("tool", t[1])
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(func() -> void: world.builder.set_tool(t[1]))
		_build_tools.add_child(b)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 6)
	v.add_child(srow)
	srow.add_child(UiTheme.label("Réserve :", 17, UiTheme.MUTED))
	_stock_box = HBoxContainer.new()
	_stock_box.add_theme_constant_override("separation", 6)
	srow.add_child(_stock_box)
	_build_info = UiTheme.label("", 18, UiTheme.CREAM)
	v.add_child(_build_info)


func attach(w: World) -> void:
	world = w
	w.builder.changed.connect(_refresh_build)
	_refresh_build()


func blocks_movement() -> bool:
	return phone.visible or (_report != null and is_instance_valid(_report)) or Game.paused


func _on_money(_amount: int, delta: int) -> void:
	if delta == 0:
		return
	_money_delta.text = ("  +" if delta > 0 else "  ") + Game.fmt(delta)
	_money_delta.add_theme_color_override("font_color", UiTheme.GOOD if delta > 0 else UiTheme.BAD)
	_delta_t = 2.0


func _refresh_rep() -> void:
	_rank.text = "★ %d · %s" % [Game.level + 1, Catalog.LEVELS[Game.level][1]]
	_rep_bar.value = Game.level_progress()


func _refresh_build() -> void:
	if world == null:
		return
	var b := world.builder
	_build_bar.visible = b.mode == "build"
	_level_label.text = "Vise au réticule · clic gauche (glisser) : construire · [Alt] maintenu : souris libre"
	for c in _build_tools.get_children():
		(c as Button).button_pressed = c.get_meta("tool") == b.tool and b.placing == ""
	for c in _stock_box.get_children():
		c.queue_free()
	var counts := {}
	for id in Game.stock:
		counts[id] = counts.get(id, 0) + 1
	if counts.is_empty():
		_stock_box.add_child(UiTheme.label("vide (commande sur le téléphone, déballe les colis)", 16, UiTheme.MUTED))
	for id in counts:
		var bt := Button.new()
		bt.text = "%s ×%d" % [Catalog.item(id).name, counts[id]]
		bt.focus_mode = Control.FOCUS_NONE
		bt.add_theme_font_size_override("font_size", 16)
		bt.pressed.connect(func() -> void: world.builder.start_place_new(id))
		_stock_box.add_child(bt)


func _layout() -> void:
	var vs := get_viewport_rect().size
	size = vs
	_mid.position = Vector2((vs.x - _mid.size.x) * 0.5, 18)
	_right.position = Vector2(vs.x - _right.size.x - 20, 18)
	_toasts.position = Vector2(vs.x - 440, 130)
	_keys.position = Vector2(24, vs.y - 36)


func _process(delta: float) -> void:
	if world == null:
		return
	_layout()
	_update_mouse()
	_shown_money = lerpf(_shown_money, Game.money, minf(1.0, delta * 8.0))
	if absf(_shown_money - Game.money) < 1.0:
		_shown_money = Game.money
	_money.text = Game.fmt(int(round(_shown_money)))
	_day.text = "Jour %d" % Game.day
	if _delta_t > 0.0:
		_delta_t -= delta
		_money_delta.modulate.a = clampf(_delta_t, 0.0, 1.0)
	_clock.text = Game.clock_text()
	_state.text = "OUVERT" if Game.is_open else "FERMÉ"
	_state.add_theme_color_override("font_color", UiTheme.GOOD if Game.is_open else UiTheme.BAD)
	_night_bar.value = Game.night_progress()
	_update_prompt()
	_update_hint()
	if _build_bar.visible or world.builder.placing != "":
		_build_info.text = world.builder.info
		_build_info.add_theme_color_override("font_color", UiTheme.CREAM if world.builder.info_ok else UiTheme.BAD)
		_build_bar.position = Vector2((size.x - _build_bar.size.x) * 0.5, size.y - _build_bar.size.y - 20)
	if world.builder.placing != "" and not _build_bar.visible:
		_prompt.visible = true
		_prompt_label.text = world.builder.info
		_prompt_label.add_theme_color_override("font_color", UiTheme.CREAM if world.builder.info_ok else UiTheme.BAD)
		_prompt.position = Vector2((size.x - _prompt.size.x) * 0.5, size.y * 0.5 + 60)
	_keys.visible = not _build_bar.visible


func wants_free_mouse() -> bool:
	return phone.visible or (_report != null and is_instance_valid(_report)) or Game.paused or Input.is_key_pressed(KEY_ALT)


func _update_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := Input.MOUSE_MODE_VISIBLE if wants_free_mouse() else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want and get_window().has_focus():
		Input.mouse_mode = want


func _update_prompt() -> void:
	var p := world.player
	_prompt_label.add_theme_color_override("font_color", UiTheme.CREAM)
	if p.focus and is_instance_valid(p.focus) and not p.focus_action.is_empty() and not blocks_movement():
		_prompt.visible = true
		_prompt_label.text = "[E] maintenir — %s" % p.focus_action.text
		_prompt.position = Vector2((size.x - _prompt.size.x) * 0.5, size.y * 0.5 + 60)
	else:
		_prompt.visible = false
	_gauge.queue_redraw()


func _update_hint() -> void:
	var t := ""
	match Game.tutorial_step:
		0: t = "Un colis t'attend devant la porte, dehors. Approche-toi et maintiens [E] pour le déballer."
		1: t = "Vise un endroit libre dans le bar : clic gauche pour poser la machine, molette pour la tourner."
		2: t = "Quand tu es prêt, tourne la pancarte « OUVERT » à droite de la porte (maintiens [E])."
		3: t = "Les clients paient dans les machines. Les pièces s'empilent : vise une machine et maintiens [E] pour les récupérer."
		4: t = "Ouvre ton téléphone avec [Tab] : commande de nouvelles attractions sur « Le Bon Coup ». Livraison demain à 16 h."
		5: t = "Appuie sur [B] pour construire : sols, murs, escaliers et étages. Les colis déballés vont dans la réserve."
	_hint.visible = t != "" and not phone.visible
	_hint_label.text = t


func toast(text: String, col := UiTheme.CREAM) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 12, col, 2, 12))
	var l := UiTheme.label(text, 19, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(p)
	while _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()
	var tw := p.create_tween()
	p.modulate.a = 0.0
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func show_report(r: Dictionary) -> void:
	Game.paused = true
	_report = PanelContainer.new()
	_report.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 22, UiTheme.GOLD, 3, 30))
	_report.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_report)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_report.add_child(v)
	v.add_child(UiTheme.label("Bilan de la nuit — jour %d" % Game.day, 34, UiTheme.GOLD, true))
	var lines := [
		["Recette encaissée", Game.fmt(r.income), UiTheme.GOOD],
		["Encore dans les machines", Game.fmt(_cash_left()), UiTheme.GOLD],
		["Clients", str(r.clients), UiTheme.CREAM],
		["Ravis / mécontents", "%d / %d" % [r.happy, r.angry], UiTheme.CREAM],
		["Bagarres (KO)", str(r.fights), UiTheme.BAD if r.fights > 0 else UiTheme.CREAM],
		["Fauteurs de troubles sortis", str(r.kicked), UiTheme.CREAM],
		["Réparations / nettoyages", "%d / %d" % [r.repairs, r.cleaned], UiTheme.CREAM],
		["Salaires à payer", "-" + Game.fmt(Game.salaries()), UiTheme.BAD if Game.salaries() > 0 else UiTheme.MUTED],
		["Réputation", "%+.0f" % r.rep, UiTheme.GOOD if r.rep >= 0 else UiTheme.BAD],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 60)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for l in lines:
		grid.add_child(UiTheme.label(l[0], 21, UiTheme.MUTED))
		var val := UiTheme.label(l[1], 22, l[2], true)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(val)
	var quip := UiTheme.label(_quip(r), 19, UiTheme.CREAM)
	quip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quip.custom_minimum_size = Vector2(520, 0)
	v.add_child(quip)
	var b := Button.new()
	b.text = "Au lit ! Demain, 16 h"
	b.custom_minimum_size = Vector2(0, 52)
	b.pressed.connect(func() -> void:
		_report.queue_free()
		_report = null
		Game.paused = false
		next_day_pressed.emit())
	v.add_child(b)
	await get_tree().process_frame
	_report.position = (size - _report.size) * 0.5
	b.grab_focus()


func _cash_left() -> int:
	var c := 0
	if world:
		for p in world.attractions():
			c += p.cash
	return c


func _quip(r: Dictionary) -> String:
	if r.clients == 0:
		return "Pas un chat ce soir. Même le chat n'est pas venu. Pense à tourner la pancarte !"
	if r.fights >= 3:
		return "Une soirée « coup de poing » au sens propre. Un videur, peut-être ?"
	if r.angry > r.happy:
		return "Les clients sont repartis grognons. Machines en panne, sol collant ? Ça se soigne."
	if r.income > 400:
		return "La caisse chante, le hangar vibre. Tu deviens une institution du quartier."
	return "Une bonne petite soirée. Les habitués commencent à causer de toi au marché."


func reset_report() -> void:
	if _report:
		_report.queue_free()
		_report = null


class Gauge extends Control:
	var hud: Hud

	func _draw() -> void:
		if hud == null or hud.world == null or hud.world.player == null:
			return
		var p := hud.world.player
		if hud.wants_free_mouse():
			return
		var sp := get_viewport_rect().size * 0.5
		var r := p.hold_ratio()
		var aimed := p.focus != null and is_instance_valid(p.focus) and not p.focus_action.is_empty()
		draw_circle(sp, 3.5 if not aimed else 5.0, Color(0, 0, 0, 0.5))
		draw_circle(sp, 2.2 if not aimed else 3.5, UiTheme.GOLD if aimed else Color(1, 1, 1, 0.85))
		if aimed and r <= 0.0:
			draw_arc(sp, 16.0, 0, TAU, 40, Color(1, 0.82, 0.35, 0.5), 2.0, true)
		if r > 0.0:
			draw_arc(sp, 22.0, 0, TAU, 48, Color(0, 0, 0, 0.45), 9.0, true)
			draw_arc(sp, 22.0, -PI / 2, -PI / 2 + TAU * r, 48, UiTheme.GOLD, 6.0, true)
