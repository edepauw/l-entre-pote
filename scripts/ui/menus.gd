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
var _loading: Control
var _loading_lbl: Label
var _credit: Label
var _t := 0.0
var in_game := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.11, 0.08, 0.14)
	add_child(_bg)
	var grad := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.35, 0.6, 0.45), Color(0.2, 0.3, 0.8, 0.0)])
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 1.1)
	gt.fill_to = Vector2(0.5, 0.0)
	grad.texture = gt
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(grad)
	_title = UiTheme.label("L'ENTRE-POTES", 104, Color(1.0, 0.8, 0.92), true)
	_title.add_theme_color_override("font_outline_color", Color(1.0, 0.25, 0.6))
	_title.add_theme_constant_override("outline_size", 14)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.position = Vector2(-700, 60)
	_title.size = Vector2(1400, 130)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.pivot_offset = Vector2(700, 65)
	add_child(_title)
	_sub = UiTheme.label("Bar · Tabac · Loisirs — un hangar, des potes, et beaucoup de n'importe quoi.", 23, Color(0.75, 0.9, 1.0))
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_sub.position = Vector2(-700, 190)
	_sub.size = Vector2(1400, 40)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.shadowed(_sub, 2)
	add_child(_sub)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(500, 0)
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.position.y += 70
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 12)
	_card.add_child(_page)
	_credit = UiTheme.label("Modèles maison + Kenney (CC0) · Bruits de pas : Kenney (CC0)", 14, Color(1, 1, 1, 0.55))
	_credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_credit.position = Vector2(16, -30)
	_credit.size = Vector2(900, 20)
	add_child(_credit)
	_build_loading()
	show_main()


func _process(delta: float) -> void:
	_t += delta
	_title.rotation = sin(_t * 0.7) * 0.012
	var flick := 1.0 if fmod(_t, 4.3) > 0.12 else 0.55
	_title.modulate.a = flick


func _clear() -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()


func _btn(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58 if primary else 50)
	if primary:
		b.add_theme_font_override("font", UiTheme.display_font())
		b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 1.0, -8.0)
		cb.call())
	_page.add_child(b)
	return b


func _show_frame(full_bg: bool) -> void:
	visible = true
	_bg.visible = full_bg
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
	_btn("Options", show_options)
	_btn("Crédits", show_credits)
	_btn("Quitter", func() -> void: get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST))
	await get_tree().process_frame
	if _page.get_child_count() > 0:
		(_page.get_child(0) as Button).grab_focus()


func _confirm_new() -> void:
	_clear()
	var l := UiTheme.label("Repartir de zéro ? Ta partie actuelle sera effacée.", 20, UiTheme.CREAM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(l)
	_btn("Oui, nouveau hangar", func() -> void:
		Game.delete_save()
		play_pressed.emit(false), true)
	_btn("Non, retour", show_main)


func show_pause() -> void:
	in_game = true
	_show_frame(false)
	_clear()
	_page.add_child(UiTheme.label("Pause", 36, UiTheme.GOLD, true))
	_btn("Reprendre", func() -> void: resume_pressed.emit(), true)
	_btn("Options", show_options)
	_btn("Sauvegarder et quitter au menu", func() -> void: quit_to_menu_pressed.emit())


func show_options() -> void:
	_clear()
	_page.add_child(UiTheme.label("Options", 32, UiTheme.GOLD, true))
	_slider("Volume général", Settings.master_volume, func(v: float) -> void: Settings.master_volume = v)
	_slider("Musique", Settings.music_volume, func(v: float) -> void: Settings.music_volume = v)
	_slider("Effets", Settings.sfx_volume, func(v: float) -> void: Settings.sfx_volume = v)
	_page.add_child(UiTheme.label("Sensibilité de la souris", 17, UiTheme.MUTED))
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
	var keys := UiTheme.label("Touches : souris regarder · ZQSD marcher · Maj courir · Espace sauter · E (maintenir) agir · Tab téléphone · B construire (1 à 0 et X : outils) · Alt maintenu : souris libre · Échap pause", 15, UiTheme.MUTED)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.custom_minimum_size = Vector2(460, 0)
	_page.add_child(keys)
	_btn("Retour", func() -> void:
		Settings.save_settings()
		if in_game:
			show_pause()
		else:
			show_main(), true)


func _slider(text: String, value: float, cb: Callable) -> void:
	_page.add_child(UiTheme.label(text, 17, UiTheme.MUTED))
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
	_page.add_child(UiTheme.label("Crédits", 32, UiTheme.GOLD, true))
	var l := UiTheme.label("Conception et code : toi et Claude.\n\nPersonnages et décor du bar : faits maison dans Blender.
Animations des personnages et autres modèles 3D : Kenney — Mini Characters, Mini Arcade, Furniture Kit, Food Kit (kenney.nl, licence CC0).\nBruits de pas : Kenney Impact Sounds (CC0).\nSons et musique : synthétisés dans le jeu.\nMoteur : Godot Engine.\n\nAucun client n'a été blessé pendant la fabrication de ce jeu. Ils sont juste tombés dans les pommes.", 17, UiTheme.CREAM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	_page.add_child(l)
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
