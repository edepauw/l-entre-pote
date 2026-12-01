class_name Hud
extends Control

## In-game overlay. Kept light so the bar itself stays the show: money pill, clock sign
## with the open/closed lamp, reputation stars, a post-it for the tutorial, keycap prompts,
## phone-style notifications, the build toolbar and the night's report as a till receipt.

signal next_day_pressed

var world: World
var phone: Phone
var _top: HudTop
var _prompt: PromptView
var _prompt_text := ""
var _prompt_key := ""
var _prompt_bad := false
var _gauge: Gauge
var _toasts: VBoxContainer
var _notif: Control
var _notif_t := 0.0
var _postit: PostIt
var _keys: KeysView
var _build_bar: PanelContainer
var _build_info: Label
var _build_tools: HBoxContainer
var _swatches: HBoxContainer
var _stock_box: HBoxContainer
var _level_label: Label
var _report: Control
var minigame: MachinePlay
var _shown_money := 0.0

static var _num_font: SystemFont
static var _hand_font: SystemFont


static func num_font() -> Font:
	if _num_font == null:
		_num_font = SystemFont.new()
		_num_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
		_num_font.font_weight = 700
	return _num_font


static func hand_font() -> Font:
	if _hand_font == null:
		_hand_font = SystemFont.new()
		_hand_font.font_names = PackedStringArray(["Segoe Print", "Comic Sans MS", "Segoe UI"])
		_hand_font.font_weight = 700
	return _hand_font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_top = HudTop.new()
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_top)
	_gauge = Gauge.new()
	_gauge.hud = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gauge)
	_prompt = PromptView.new()
	_prompt.hud = self
	_prompt.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_prompt)
	_toasts = VBoxContainer.new()
	_toasts.size = Vector2(380, 380)
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 8)
	add_child(_toasts)
	_postit = PostIt.new()
	add_child(_postit)
	_keys = KeysView.new()
	_keys.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_keys)
	_notif = Control.new()
	_notif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notif.visible = false
	add_child(_notif)
	_build_ui()
	Game.toast.connect(toast)
	Game.message.connect(_on_message)
	_shown_money = Game.money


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
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "X"]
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
	_swatches = HBoxContainer.new()
	_swatches.add_theme_constant_override("separation", 6)
	v.add_child(_swatches)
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
	phone = Phone.new()
	phone.hud = self
	w.player.camera.add_child(phone)


func phone_open() -> bool:
	return phone != null and phone.opened


func blocks_movement() -> bool:
	return phone_open() or (_report != null and is_instance_valid(_report)) or Game.paused or is_instance_valid(minigame)


## The boss plays a machine for real, in the world (against a rival when a client
## challenged him).
func start_minigame(p: Placeable, rival: Npc) -> void:
	if is_instance_valid(minigame) or not Catalog.GAMES.has(p.id):
		return
	if phone_open():
		phone.close()
	var g := MachinePlay.create(p)
	g.player = world.player
	g.record = p.record
	g.record_who = "TOI" if p.record_who == "Patron" else p.record_who.to_upper()
	if rival:
		g.to_beat = rival.defi_score
		g.rival_name = rival.display_name.to_upper()
		rival.duel_started()
	g.finished.connect(func(s: int) -> void:
		if is_instance_valid(p):
			p.game_result(s, rival if is_instance_valid(rival) else null))
	minigame = g
	p.add_child(g)


func _refresh_build() -> void:
	if world == null:
		return
	var b := world.builder
	_build_bar.visible = b.mode == "build"
	_level_label.text = "Vise au réticule · clic gauche (glisser) : construire · [Alt] maintenu : souris libre"
	for c in _build_tools.get_children():
		var tm: String = c.get_meta("tool")
		(c as Button).button_pressed = (b.tool == tm or b.tool.begins_with(tm + ":")) and b.placing == ""
	_refresh_swatches()
	for c in _stock_box.get_children():
		c.queue_free()
	var counts := {}
	for id in Game.stock:
		counts[id] = counts.get(id, 0) + 1
	if counts.is_empty():
		_stock_box.add_child(UiTheme.label("vide (commande sur le téléphone, déballe les colis)", 16, UiTheme.MUTED))
	for id in counts:
		var bt := Button.new()
		var cond_txt: String = (" (%s)" % Catalog.CONDITIONS[Catalog.cond_of(id)].name.to_lower()) if "#" in id else ""
		bt.text = "%s%s ×%d" % [Catalog.item(id).name, cond_txt, counts[id]]
		bt.focus_mode = Control.FOCUS_NONE
		bt.add_theme_font_size_override("font_size", 16)
		bt.pressed.connect(func() -> void: world.builder.start_place_new(id))
		_stock_box.add_child(bt)


## Floor and wallpaper samples to pick from, with price and how much clients like them.
func _refresh_swatches() -> void:
	for c in _swatches.get_children():
		c.queue_free()
	var b := world.builder
	var is_floor := b.tool.begins_with("floor:")
	var is_paint := b.tool.begins_with("paint:")
	_swatches.visible = b.mode == "build" and (is_floor or is_paint)
	if not _swatches.visible:
		return
	var list: Dictionary = Catalog.WALLPAPERS if is_paint else Catalog.STRUCT
	for id in list:
		var it: Dictionary = list[id]
		if is_floor and it.get("kind", "") != "floor":
			continue
		if is_paint and int(it.price) <= 0:
			continue
		var cur := b.tool.ends_with(":" + id)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(112, 92)
		btn.toggle_mode = true
		btn.button_pressed = cur
		var col_a: Color = it.surf.a if it.has("surf") else it.get("color", Color.GRAY)
		var col_b: Color = it.surf.get("b", col_a) if it.has("surf") else it.get("color2", col_a)
		var name: String = it.name
		var price := "%s/%s" % [Game.fmt(int(it.price)), "m" if is_paint else "m²"]
		var appeal := int(it.get("appeal", 0))
		var p := PhoneUI.Painter.new(func(c: Control) -> void:
			var r := Rect2(8, 6, c.size.x - 16, 34)
			c.draw_rect(r, col_a)
			for k in 4:
				c.draw_rect(Rect2(r.position.x + 6 + k * 24, r.position.y + 6, 10, r.size.y - 12), col_b)
			c.draw_rect(r, Color(1, 1, 1, 0.5) if cur else Color(0, 0, 0, 0.3), false, 2.0)
			var f := UiTheme.body_font()
			for i in Hud.wrap(f, name, 13, c.size.x - 10).slice(0, 2).size():
				var line: String = Hud.wrap(f, name, 13, c.size.x - 10)[i]
				c.draw_string(f, Vector2(0, 56 + i * 14), line, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 13, UiTheme.CREAM)
			c.draw_string(Hud.num_font(), Vector2(6, 86), price, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.GOLD)
			c.draw_string(Hud.num_font(), Vector2(0, 86), "♥%+d" % appeal, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 6, 13, UiTheme.GOOD if appeal > 0 else UiTheme.BAD))
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.add_child(p)
		var tool_id: String = ("paint:" if is_paint else "floor:") + str(id)
		btn.pressed.connect(func() -> void: b.set_tool(tool_id))
		_swatches.add_child(btn)


func _process(delta: float) -> void:
	if world == null:
		return
	var vs := get_viewport_rect().size
	size = vs
	_toasts.position = Vector2(vs.x - 400, vs.y - 90 - _toasts.size.y)
	_update_mouse()
	_shown_money = lerpf(_shown_money, Game.money, minf(1.0, delta * 8.0))
	if absf(_shown_money - Game.money) < 1.0:
		_shown_money = Game.money
	_top.money = int(round(_shown_money))
	_top.phone_out = phone_open()
	if phone_open():
		_notif_t = 0.0
		_notif.visible = false
	_top.queue_redraw()
	_update_prompt()
	_update_hint()
	_keys.visible = Game.tutorial_step < 6 and not _build_bar.visible and not phone_open() and not is_instance_valid(minigame)
	_keys.queue_redraw()
	if _notif_t > 0.0:
		_notif_t -= delta
		var k := clampf(minf(_notif_t, 4.6 - _notif_t) * 4.0, 0.0, 1.0)
		_notif.position = Vector2(vs.x - 440 + (1.0 - k) * 460.0, 112)
		_notif.visible = _notif_t > 0.0
	if _build_bar.visible or world.builder.placing != "":
		_build_info.text = world.builder.info
		_build_info.add_theme_color_override("font_color", UiTheme.CREAM if world.builder.info_ok else UiTheme.BAD)
		_build_bar.position = Vector2((size.x - _build_bar.size.x) * 0.5, size.y - _build_bar.size.y - 20)


func wants_free_mouse() -> bool:
	return phone_open() or (_report != null and is_instance_valid(_report)) or Game.paused or Input.is_key_pressed(KEY_ALT)


func _update_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := Input.MOUSE_MODE_VISIBLE if wants_free_mouse() else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want and get_window().has_focus():
		Input.mouse_mode = want


func _update_prompt() -> void:
	var p := world.player
	_prompt_text = ""
	_prompt_key = ""
	_prompt_bad = false
	if is_instance_valid(minigame):
		_prompt_text = minigame.hint() if minigame.phase == "play" else ""
	elif world.builder.placing != "" and not _build_bar.visible:
		_prompt_text = world.builder.info
		_prompt_bad = not world.builder.info_ok
	elif p.focus and is_instance_valid(p.focus) and not p.focus_action.is_empty() and not blocks_movement():
		var job: String = p.focus_action.get("job", "")
		if job in ["hint", "info"]:
			_prompt_text = p.focus_action.text
		elif job == "pour" and p.holding:
			_prompt_key = "E"
			_prompt_text = "Lâche quand la bière touche le trait blanc !"
		else:
			_prompt_key = "E"
			_prompt_text = p.focus_action.text
	_prompt.queue_redraw()
	_gauge.queue_redraw()


func _update_hint() -> void:
	var t := ""
	match Game.tutorial_step:
		0: t = "Un colis t'attend devant la porte, dehors. Vise-le et maintiens [E] pour le déballer."
		1: t = "Vise un endroit libre : clic gauche pour poser la machine, molette pour la tourner."
		2: t = "Prêt ? Tourne la pancarte « OUVERT » à droite de la porte (maintiens [E])."
		3: t = "Un client au comptoir ? Derrière le zinc, tire le levier de sa bière [E] et lâche au trait blanc. Puis vise-le et [E] pour lui glisser le verre. Lave les verres vides à la plonge."
		4: t = "Sors ton téléphone [Tab] : Brass'Express pour les fûts, Le Bon Coup pour les machines, Les Gros Bras pour agrandir."
		5: t = "[B] pour construire : sols, murs, escaliers. Les colis déballés vont dans la réserve."
	_postit.text = t
	_postit.visible = t != "" and not phone_open() and _report == null and not is_instance_valid(minigame)
	_postit.position = Vector2(26, 128)


func toast(text: String, col := UiTheme.CREAM) -> void:
	var p := PanelContainer.new()
	var sb := UiTheme.box(Color(0.1, 0.1, 0.13, 0.9), 12, Color(0, 0, 0, 0), 0, 14)
	sb.border_width_left = 6
	sb.border_color = col
	p.add_theme_stylebox_override("panel", sb)
	var l := UiTheme.label(text, 18, UiTheme.CREAM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(p)
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	var tw := p.create_tween()
	p.modulate.a = 0.0
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


## An SMS lands: the phone buzzes and a notification slides in (unless the phone is out).
func _on_message(m: Dictionary) -> void:
	Sfx.play("elevator_ding", 1.5, -6.0)
	if phone_open():
		return
	for c in _notif.get_children():
		c.queue_free()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", PhoneUI.flat(Color(0.97, 0.97, 0.98, 0.96), 22, 14))
	p.custom_minimum_size = Vector2(420, 0)
	_notif.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var ic := PhoneUI.Painter.new(func(c: Control) -> void: PhoneUI.draw_icon(c, "sms", Rect2(0, 0, 44, 44), Color(0.2, 0.78, 0.35)))
	ic.custom_minimum_size = Vector2(44, 44)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var who := PhoneUI.lbl(m.from, 17, Color(0.1, 0.1, 0.12), true)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(who)
	top.add_child(PhoneUI.lbl("[Tab] lire", 14, Color(0.5, 0.5, 0.53)))
	var t := PhoneUI.lbl(m.text, 15, Color(0.25, 0.25, 0.28), false, true)
	t.custom_minimum_size = Vector2(330, 0)
	t.max_lines_visible = 3
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(t)
	_notif_t = 4.6
	_notif.visible = true


# ---------------------------------------------------------------- night report: a till receipt

func show_report(r: Dictionary) -> void:
	Game.paused = true
	if phone_open():
		phone.close()
	_report = Control.new()
	_report.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_report)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_report.add_child(dim)
	var paper := PanelContainer.new()
	var sb := UiTheme.box(Color(0.99, 0.98, 0.94), 4, Color(0, 0, 0, 0), 0, 34)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	paper.add_theme_stylebox_override("panel", sb)
	_report.add_child(paper)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	paper.add_child(v)
	var ink := Color(0.15, 0.15, 0.18)
	_receipt_line(v, "L'ENTRE-POTES", 30, ink, true)
	_receipt_line(v, "Bar · Jeux · Loisirs", 18, Color(0.4, 0.4, 0.43), true)
	_receipt_line(v, "TICKET DE FIN DE NUIT · JOUR %d" % Game.day, 18, Color(0.4, 0.4, 0.43), true)
	_receipt_line(v, "-".repeat(40), 20, ink)
	_receipt_row(v, "Clients", str(r.clients), ink)
	_receipt_row(v, "Ravis / mécontents", "%d / %d" % [r.happy, r.angry], ink)
	_receipt_row(v, "Bagarres", str(r.fights), Color(0.75, 0.15, 0.1) if r.fights > 0 else ink)
	_receipt_row(v, "Fauteurs sortis", str(r.kicked), ink)
	_receipt_row(v, "Réparations / nettoyages", "%d / %d" % [r.repairs, r.cleaned], ink)
	_receipt_line(v, "-".repeat(40), 20, ink)
	_receipt_row(v, "RECETTE", Game.fmt(r.income), Color(0.1, 0.5, 0.25))
	_receipt_row(v, "Dépenses", ("-" if int(r.get("spent", 0)) > 0 else "") + Game.fmt(int(r.get("spent", 0))), ink)
	_receipt_row(v, "Salaires", ("-" if Game.salaries() > 0 else "") + Game.fmt(Game.salaries()), ink)
	_receipt_row(v, "Reste dans les caisses", Game.fmt(_cash_left()), ink)
	_receipt_line(v, "=".repeat(40), 20, ink)
	_receipt_row(v, "RÉPUTATION", "%+.0f" % r.rep, Color(0.1, 0.5, 0.25) if r.rep >= 0 else Color(0.75, 0.15, 0.1))
	var quip := Label.new()
	quip.text = _quip(r)
	quip.add_theme_font_override("font", hand_font())
	quip.add_theme_font_size_override("font_size", 19)
	quip.add_theme_color_override("font_color", Color(0.2, 0.3, 0.65))
	quip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quip.custom_minimum_size = Vector2(480, 0)
	v.add_child(quip)
	_receipt_line(v, "Merci de votre visite · À demain 16 h", 16, Color(0.45, 0.45, 0.48), true)
	var b := Button.new()
	b.text = "Au lit !"
	b.custom_minimum_size = Vector2(0, 50)
	b.pressed.connect(func() -> void:
		_report.queue_free()
		_report = null
		Game.paused = false
		next_day_pressed.emit())
	v.add_child(b)
	await get_tree().process_frame
	paper.position = (size - paper.size) * 0.5
	b.grab_focus()


static func _mono() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Courier New", "Monospace"])
	return f


func _receipt_line(v: Control, text: String, sz: int, col: Color, center := false) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _mono())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


func _receipt_row(v: Control, a: String, b: String, col: Color) -> void:
	var pad := maxi(1, 40 - a.length() - b.length())
	_receipt_line(v, a + " ".repeat(pad) + b, 20, col)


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
		return "Les clients sont repartis grognons. Bière à sec, verres sales, machines en panne ? Ça se soigne."
	if r.income > 400:
		return "La caisse chante, le hangar vibre. Tu deviens une institution du quartier."
	return "Une bonne petite soirée. Les habitués commencent à causer de toi au marché."


func reset_report() -> void:
	if _report:
		_report.queue_free()
		_report = null


static func draw_key(c: CanvasItem, r: Rect2, key: String) -> void:
	c.draw_style_box(PhoneUI.flat(Color(0.55, 0.55, 0.6), 9, 0), Rect2(r.position + Vector2(0, 4), r.size))
	c.draw_style_box(PhoneUI.flat(Color(0.97, 0.96, 0.92), 9, 0), r)
	c.draw_string(UiTheme.display_font(), Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 7), key, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color(0.15, 0.15, 0.18))


# ---------------------------------------------------------------- drawn widgets

## Money pill with a coin, clock sign with the open lamp, reputation stars.
class HudTop extends Control:
	var money := 0
	var phone_out := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var vs := size
		var nf := Hud.num_font()
		var df := UiTheme.display_font()
		var ink := Color(0.08, 0.08, 0.1, 0.82)
		var mtxt := Game.fmt(money)
		var mw := nf.get_string_size(mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
		draw_style_box(PhoneUI.flat(ink, 31, 0), Rect2(20, 20, mw + 96, 62))
		draw_circle(Vector2(52, 51), 21, Color(1.0, 0.72, 0.15))
		draw_circle(Vector2(52, 51), 16, Color(1.0, 0.84, 0.35))
		draw_string(df, Vector2(32, 61), "€", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, Color(0.65, 0.42, 0.05))
		draw_string(nf, Vector2(82, 65), mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, UiTheme.GOLD)
		draw_string(nf, Vector2(34, 106), "JOUR %d" % Game.day, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8))
		if phone_out:
			return
		# Clock sign, centred.
		var cw := 260.0
		var cr := Rect2(vs.x * 0.5 - cw * 0.5, 16, cw, 72)
		draw_style_box(PhoneUI.flat(ink, 18, 0), cr)
		var night := Game.night_progress()
		var sun := cr.position + Vector2(34, 36)
		if night < 0.35:
			draw_circle(sun, 13, Color(1.0, 0.8, 0.3))
		else:
			draw_circle(sun, 13, Color(0.92, 0.92, 1.0))
			draw_circle(sun + Vector2(6, -4), 11, Color(0.08, 0.08, 0.1))
		draw_string(nf, cr.position + Vector2(58, 50), Game.clock_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, UiTheme.CREAM)
		var lamp := Color(0.35, 0.95, 0.45) if Game.is_open else Color(1.0, 0.35, 0.3)
		var lp := cr.position + Vector2(cw - 46, 28)
		draw_circle(lp, 14, Color(lamp, 0.25))
		draw_circle(lp, 7, lamp)
		draw_string(df, cr.position + Vector2(cw - 90, 58), "OUVERT" if Game.is_open else "FERMÉ", HORIZONTAL_ALIGNMENT_CENTER, 88, 13, lamp)
		var bar := Rect2(cr.position.x + 20, cr.end.y - 9, cw - 40, 4)
		draw_rect(bar, Color(1, 1, 1, 0.15))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * night, bar.size.y)), UiTheme.ACCENT)
		# Reputation: rank name and stars (the next one fills up).
		var n := Catalog.LEVELS.size()
		var rw := maxf(250.0, 44.0 + n * 30.0)
		var rr := Rect2(vs.x - rw - 20, 20, rw, 62)
		draw_style_box(PhoneUI.flat(ink, 31, 0), rr)
		var lv := Game.level
		draw_string(df, rr.position + Vector2(22, 27), str(Catalog.LEVELS[lv][1]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, rw - 44, 15, UiTheme.CREAM)
		for i in n:
			var c := rr.position + Vector2(32 + i * 30, 44)
			draw_colored_polygon(PhoneUI.star(c, 11, 5), UiTheme.GOLD if i <= lv else Color(1, 1, 1, 0.18))
			if i == lv + 1:
				var k := maxf(Game.level_progress(), 0.05)
				draw_colored_polygon(PhoneUI.star(c, 11 * k, 5 * k), Color(UiTheme.GOLD, 0.75))


## Tutorial on a yellow sticky note with a strip of tape.
class PostIt extends Control:
	var text := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(330, 220)
		rotation = deg_to_rad(-2.0)

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if text == "":
			return
		var f := Hud.hand_font()
		var lines := Hud.wrap(f, text, 17, size.x - 36)
		var h := 30.0 + lines.size() * 27.0
		var r := Rect2(0, 0, size.x, h)
		draw_rect(Rect2(r.position + Vector2(5, 6), r.size), Color(0, 0, 0, 0.25))
		draw_rect(r, Color(1.0, 0.93, 0.45))
		draw_rect(Rect2(0, h - 10, size.x, 10), Color(0.95, 0.86, 0.38))
		draw_rect(Rect2(size.x * 0.5 - 45, -10, 90, 22), Color(1, 1, 1, 0.55))
		for i in lines.size():
			draw_string(f, Vector2(18, 34 + i * 27), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.18, 0.2, 0.35))


static func wrap(f: Font, t: String, sz: int, w: float) -> Array:
	var out := []
	var cur := ""
	for word in t.split(" "):
		var test := word if cur == "" else cur + " " + word
		if f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w and cur != "":
			out.append(cur)
			cur = word
		else:
			cur = test
	if cur != "":
		out.append(cur)
	return out


## Bottom-centre action prompt: a keycap and the action on a soft dark pill.
class PromptView extends Control:
	var hud: Hud

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var t: String = hud._prompt_text
		if t == "":
			return
		var key: String = hud._prompt_key
		var f := UiTheme.body_font()
		var sz := 22
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var kw := 44.0 if key != "" else 0.0
		var total := tw + kw + (14.0 if key != "" else 0.0) + 40.0
		var pos := Vector2((size.x - total) * 0.5, size.y * 0.78)
		draw_style_box(PhoneUI.flat(Color(0.06, 0.06, 0.08, 0.72), 26, 0), Rect2(pos, Vector2(total, 54)))
		var x := pos.x + 20
		if key != "":
			Hud.draw_key(self, Rect2(x, pos.y + 7, kw, 38), key)
			x += kw + 14
		var col := UiTheme.CREAM if key != "" else Color(1, 0.85, 0.6)
		if hud._prompt_bad:
			col = UiTheme.BAD
		draw_string(f, Vector2(x, pos.y + 35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## Controls reminder for the first evenings, as keycaps.
class KeysView extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var items := [["ZQSD", "marcher"], ["E", "agir"], ["Tab", "téléphone"], ["B", "construire"], ["Alt", "souris"]]
		var f := UiTheme.body_font()
		var x := 24.0
		var y := size.y - 52
		var total := 0.0
		for it in items:
			total += maxf(40.0, f.get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 22) + 8 + f.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22
		draw_style_box(PhoneUI.flat(Color(0.06, 0.06, 0.08, 0.6), 24, 0), Rect2(x - 10, y - 8, total, 54))
		for it in items:
			var kw := maxf(40.0, f.get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 22)
			Hud.draw_key(self, Rect2(x, y, kw, 34), it[0])
			x += kw + 8
			draw_string(f, Vector2(x, y + 24), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.9))
			x += f.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22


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
