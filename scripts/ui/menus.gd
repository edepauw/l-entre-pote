class_name Menus
extends Control

## Main menu, options, credits, pause and loading screens.

signal play_pressed(load_save: bool)
signal resume_pressed
signal quit_to_menu_pressed

var _bg: ColorRect
var _title: Label
var _sub: Label
var _page: VBoxContainer
var _card: PanelContainer
var _board: Panel
var _loading: Control
var _loading_lbl: Label
var _credit: Label

var in_game := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	# A bistro wall: dark bricks in a warm pool of light, and the slate menu board on it.
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.12, 0.07, 0.05)
	add_child(_bg)
	var wall := PhoneUI.Painter.new(_draw_wall)
	wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(wall)
	_board = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.15, 0.13)
	sb.border_color = Color(0.45, 0.28, 0.14)
	sb.set_border_width_all(18)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 24
	sb.shadow_offset = Vector2(8, 12)
	_board.add_theme_stylebox_override("panel", sb)
	_board.position = Vector2(110, 70)
	_board.size = Vector2(640, 600)
	_board.rotation = deg_to_rad(-0.8)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	var smudge := PhoneUI.Painter.new(_draw_smudges)
	smudge.position = Vector2(18, 18)
	smudge.size = _board.size - Vector2(36, 36)
	smudge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(smudge)
	_title = Label.new()
	_title.text = "L'Entre-Potes"
	_title.add_theme_font_override("font", Hud.hand_font())
	_title.add_theme_font_size_override("font_size", 74)
	_title.add_theme_color_override("font_color", Color(0.97, 0.96, 0.9, 0.95))
	_title.position = Vector2(160, 110)
	_title.size = Vector2(560, 110)
	_title.rotation = deg_to_rad(-2.5)
	add_child(_title)
	_sub = Label.new()
	_sub.text = "Bar et jeux, au fond du hangar"
	_sub.add_theme_font_override("font", Hud.hand_font())
	_sub.add_theme_font_size_override("font_size", 24)
	_sub.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 0.9))
	_sub.position = Vector2(168, 215)
	_sub.size = Vector2(540, 40)
	add_child(_sub)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_card.position = Vector2(160, 290)
	_card.custom_minimum_size = Vector2(540, 0)
	_card.theme = _chalk_theme()
	add_child(_card)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 4)
	_card.add_child(_page)
	_credit = UiTheme.label("Modèles maison et Kenney (CC0)", 14, Color(1, 0.9, 0.8, 0.45))
	_credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_credit.position = Vector2(-330, -30)
	_credit.size = Vector2(320, 20)
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_credit)
	_build_loading()
	show_main()


## Menu entries written in chalk: no boxes, they turn yellow and get underlined on hover.
static func _chalk_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Hud.hand_font()
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 4
	empty.content_margin_top = 2
	empty.content_margin_bottom = 2
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0, 0, 0, 0)
	hov.border_color = Color(1.0, 0.82, 0.3, 0.8)
	hov.border_width_bottom = 3
	hov.content_margin_left = 4
	hov.content_margin_top = 2
	hov.content_margin_bottom = 2
	for st in ["normal", "disabled", "focus"]:
		t.set_stylebox(st, "Button", empty)
	t.set_stylebox("hover", "Button", hov)
	t.set_stylebox("pressed", "Button", hov)
	t.set_color("font_color", "Button", Color(0.95, 0.94, 0.88))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.84, 0.35))
	t.set_color("font_focus_color", "Button", Color(0.95, 0.94, 0.88))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.75, 0.25))
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	t.set_font_size("font_size", "Button", 32)
	t.set_color("font_color", "Label", Color(0.95, 0.94, 0.88))
	t.set_font_size("font_size", "Label", 22)
	t.set_color("font_color", "CheckBox", Color(0.95, 0.94, 0.88))
	t.set_color("font_hover_color", "CheckBox", Color(1.0, 0.84, 0.35))
	t.set_font_size("font_size", "CheckBox", 24)
	for st in ["normal", "hover", "pressed", "focus"]:
		t.set_stylebox(st, "CheckBox", empty)
	return t


func _draw_wall(c: Control) -> void:
	var sz := c.size
	var h := 46.0
	var w := 120.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var row := 0
	var y := 0.0
	while y < sz.y:
		var x := -w * 0.5 if row % 2 == 1 else 0.0
		while x < sz.x:
			var k := rng.randf_range(0.0, 1.0)
			c.draw_rect(Rect2(x + 3, y + 3, w - 6, h - 6), Color(0.22, 0.11, 0.07).lerp(Color(0.3, 0.15, 0.09), k))
			x += w
		y += h
		row += 1
	# The lamp lights the board; the far side of the wall sinks into the dark.
	for i in 8:
		c.draw_circle(Vector2(sz.x * 0.78, sz.y * 0.55), 160.0 + i * 140.0, Color(0, 0, 0, 0.07))


func _draw_smudges(c: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 26:
		var p := Vector2(rng.randf() * c.size.x, rng.randf() * c.size.y)
		c.draw_circle(p, rng.randf_range(30, 110), Color(1, 1, 1, 0.006))


func _clear() -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()


func _btn(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size = Vector2(0, 56 if primary else 48)
	if primary:
		b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 1.0, -8.0)
		cb.call())
	_page.add_child(b)
	return b


func _show_frame(full_bg: bool) -> void:
	visible = true
	_bg.visible = full_bg
	_board.visible = true
	_title.visible = full_bg
	_sub.visible = full_bg
	_credit.visible = full_bg
	_card.visible = true
	_loading.visible = false


func show_main() -> void:
	in_game = false
	_show_frame(true)
	_clear()
	if Game.has_save():
		var ok := Game.load_game()
		var info := "Jour %d · %s" % [Game.day, Game.fmt(Game.money)] if ok else ""
		_btn("Continuer" + ("  (%s)" % info if info != "" else ""), func() -> void: play_pressed.emit(true), true)
		_btn("Nouvelle partie", _confirm_new)
	else:
		_btn("Ouvrir le bar", func() -> void: play_pressed.emit(false), true)
	_btn("Réglages", show_options)
	_btn("Crédits", show_credits)
	_btn("Quitter", func() -> void: get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST))
	await get_tree().process_frame
	if _page.get_child_count() > 0:
		(_page.get_child(0) as Button).grab_focus()


func _confirm_new() -> void:
	_clear()
	_page.add_child(_chalk("Repartir de zéro ? Ta partie actuelle sera effacée.", 24))
	_btn("Oui, nouveau hangar", func() -> void:
		Game.delete_save()
		play_pressed.emit(false), true)
	_btn("Non, retour", show_main)


func show_pause() -> void:
	in_game = true
	_show_frame(false)
	_clear()
	_page.add_child(_chalk("Pause", 44, Color(1.0, 0.84, 0.35)))
	_btn("Reprendre", func() -> void: resume_pressed.emit(), true)
	_btn("Réglages", show_options)
	_btn("Sauvegarder et quitter au menu", func() -> void: quit_to_menu_pressed.emit())


func show_options() -> void:
	_clear()
	_page.add_child(_chalk("Réglages", 40, Color(1.0, 0.84, 0.35)))
	_slider("Volume général", Settings.master_volume, func(v: float) -> void: Settings.master_volume = v)
	_slider("Musique", Settings.music_volume, func(v: float) -> void: Settings.music_volume = v)
	_slider("Effets", Settings.sfx_volume, func(v: float) -> void: Settings.sfx_volume = v)
	_page.add_child(_chalk("Sensibilité de la souris", 22))
	var sens := HSlider.new()
	sens.min_value = 0.05
	sens.max_value = 0.6
	sens.step = 0.01
	sens.value = Settings.sensitivity
	sens.custom_minimum_size = Vector2(440, 24)
	sens.value_changed.connect(func(v: float) -> void: Settings.sensitivity = v)
	_page.add_child(sens)
	var fs := CheckBox.new()
	fs.text = "Plein écran"
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply()
		Settings.save_settings())
	_page.add_child(fs)
	_page.add_child(_chalk("Touches : ZQSD marcher, Maj courir, Espace sauter, E agir, Tab téléphone, B construire, Alt souris libre, Échap pause.", 19, Color(0.85, 0.85, 0.8)))
	_btn("Retour", func() -> void:
		Settings.save_settings()
		if in_game:
			show_pause()
		else:
			show_main(), true)


func _chalk(text: String, sz: int, col := Color(0.95, 0.94, 0.88)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Hud.hand_font())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	return l


func _slider(text: String, value: float, cb: Callable) -> void:
	_page.add_child(_chalk(text, 22))
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(440, 24)
	s.value_changed.connect(func(v: float) -> void:
		cb.call(v)
		Settings.apply())
	_page.add_child(s)


func show_credits() -> void:
	_clear()
	_page.add_child(_chalk("Crédits", 40, Color(1.0, 0.84, 0.35)))
	_page.add_child(_chalk("Personnages et décor faits maison dans Blender. Animations et autres modèles : Kenney (kenney.nl, CC0). Sons et musique synthétisés dans le jeu. Moteur : Godot.", 21))
	_btn("Retour", show_main, true)


func hide_all() -> void:
	visible = false


func _build_loading() -> void:
	_loading = ColorRect.new()
	(_loading as ColorRect).color = Color(0.08, 0.06, 0.1)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.visible = false
	add_child(_loading)
	_loading_lbl = UiTheme.label("", 30, UiTheme.CREAM, true)
	_loading_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_lbl.position = Vector2(-600, -20)
	_loading_lbl.size = Vector2(1200, 40)
	_loading.add_child(_loading_lbl)


func show_loading(text: String) -> void:
	visible = true
	_loading.visible = true
	_loading_lbl.text = text


func hide_loading() -> void:
	_loading.visible = false


## The slate grows to fit whatever is written on it (options take more room).
func _process(_delta: float) -> void:
	if _board and _card:
		_board.size.y = maxf(600.0, _card.position.y + _card.size.y - _board.position.y + 50.0)
