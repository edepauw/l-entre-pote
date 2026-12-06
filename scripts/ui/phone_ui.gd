class_name PhoneUI
extends Control

## What the phone's screen shows (rendered in a SubViewport on the 3D phone).
## Home screen with widgets and app icons, and the apps: Matériel (attractions & déco),
## Boissons (kegs & glasses), Messages, Banque (bank), Embauche, Avis.

const W := 450
const H := 975
const TOP := 46            # status bar
const BOTTOM := 34         # home indicator

const APPS := [
	["shop", "Matériel", Color(0.96, 0.42, 0.16)],
	["brass", "Boissons", Color(0.98, 0.76, 0.12)],
	["sms", "Messages", Color(0.2, 0.78, 0.35)],
	["bank", "Banque", Color(0.1, 0.45, 0.35)],
	["jobs", "Embauche", Color(0.25, 0.55, 0.95)],
	["avis", "Avis", Color(0.92, 0.25, 0.35)],
	["compta", "Compta", Color(0.32, 0.22, 0.55)],
	["travaux", "Travaux", Color(0.35, 0.36, 0.42)],
	["store", "AppStore", Color(0.13, 0.5, 0.98)],
]
const STORE_BLUE := Color(0.13, 0.5, 0.98)

var phone: Node
var app := "home"
var thread := ""
var _page: Control
var _banner: Control
var _banner_t := 0.0
var _shop_filter := "attraction"
var _clock: Label


func _ready() -> void:
	size = Vector2(W, H)
	clip_contents = true
	theme = UiTheme.get_theme()
	var wall := Painter.new(_draw_wallpaper)
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wall)
	_page = Control.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	var status := Painter.new(_draw_status)
	status.set_anchors_preset(Control.PRESET_FULL_RECT)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status)
	var home_bar := Button.new()
	home_bar.flat = true
	home_bar.position = Vector2(W * 0.5 - 90, H - BOTTOM)
	home_bar.size = Vector2(180, BOTTOM)
	home_bar.focus_mode = Control.FOCUS_NONE
	home_bar.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	home_bar.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	home_bar.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	home_bar.pressed.connect(func() -> void: open_app("home"))
	add_child(home_bar)
	_banner = Control.new()
	_banner.visible = false
	add_child(_banner)
	Game.message.connect(_on_message)
	Game.money_changed.connect(func(_a: int, _d: int) -> void: _refresh_soon())
	open_app("home")


func _process(delta: float) -> void:
	if app == "home" and is_instance_valid(_clock):
		_clock.text = Game.clock_text()
	for c in get_children():
		if c is Painter:
			c.queue_redraw()
	if _banner_t > 0.0:
		_banner_t -= delta
		var k := clampf(minf(_banner_t, 3.6 - _banner_t) * 4.0, 0.0, 1.0)
		_banner.position.y = lerpf(-120.0, TOP + 4.0, k)
		_banner.visible = _banner_t > 0.0


var _pending := false


func _refresh_soon() -> void:
	if _pending or not (phone and phone.opened):
		return
	_pending = true
	await get_tree().process_frame
	_pending = false
	open_app(app)


# ---------------------------------------------------------------- navigation

func open_app(a: String) -> void:
	app = a
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	match a:
		"home": _home()
		"shop": _shop()
		"brass": _brass()
		"sms": _sms()
		"thread": _thread()
		"bank": _bank()
		"jobs": _jobs()
		"avis": _avis()
		"travaux": _travaux()
		"compta": _compta()
		"store": _store()
		"meteo": _meteo()
		"express": _express()
		"livret": _livret()
		"alerte": _alerte()


func back() -> void:
	if app == "thread":
		open_app("sms")
	elif app != "home":
		open_app("home")


# ---------------------------------------------------------------- drawing helpers

class Painter extends Control:
	var fn: Callable

	func _init(f: Callable) -> void:
		fn = f
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		fn.call(self)


static func font(bold := false) -> Font:
	return UiTheme.display_font() if bold else UiTheme.body_font()


static func lbl(text: String, sz: int, col: Color, bold := false, wrap := false) -> Label:
	# Never tiny, never faint: the phone is read from arm's length in a dark bar.
	sz = maxi(sz, 16)
	if col.get_luminance() > 0.42 and col.get_luminance() < 0.75 and col.s < 0.25:
		col = col.darkened(0.3)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(bold))
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func flat(bg: Color, r := 18, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	s.anti_aliasing = true
	return s


static func pill(text: String, bg: Color, fg := Color.WHITE, sz := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font(true))
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(0.38, 0.38, 0.42))
	b.add_theme_stylebox_override("normal", flat(bg, 22, 18))
	b.add_theme_stylebox_override("hover", flat(bg.lightened(0.12), 22, 18))
	b.add_theme_stylebox_override("pressed", flat(bg.darkened(0.15), 22, 18))
	b.add_theme_stylebox_override("disabled", flat(Color(0.75, 0.75, 0.77), 22, 18))
	b.custom_minimum_size = Vector2(0, 40)
	return b


func _draw_wallpaper(c: Control) -> void:
	if app != "home":
		c.draw_rect(Rect2(0, 0, W, H), Color(0.95, 0.95, 0.96))
		return
	# A plain dark wallpaper (like a real phone in a bar): soft light from the top, no
	# illustration competing with the icons and the widget.
	var steps := 18
	for i in steps:
		var t := float(i) / steps
		c.draw_rect(Rect2(0, H * t, W, H / float(steps) + 1), Color(0.15, 0.14, 0.13).lerp(Color(0.06, 0.06, 0.07), t))


func _draw_status(c: Control) -> void:
	var dark := app != "home"
	var fg := Color(0.08, 0.08, 0.1) if dark and app != "home" else Color.WHITE
	if app != "home":
		fg = Color.WHITE if _header_dark() else Color(0.08, 0.08, 0.1)
	var f := font(true)
	c.draw_string(f, Vector2(30, 31), Game.clock_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, fg)
	# Front camera pill.
	c.draw_rect(Rect2(W * 0.5 - 52, 10, 104, 28), Color.BLACK)
	c.draw_circle(Vector2(W * 0.5 - 52, 24), 14, Color.BLACK)
	c.draw_circle(Vector2(W * 0.5 + 52, 24), 14, Color.BLACK)
	c.draw_circle(Vector2(W * 0.5 + 44, 24), 6, Color(0.12, 0.14, 0.22))
	# Signal, network, battery (drains through the night).
	for i in 4:
		var h := 6.0 + i * 3.5
		c.draw_rect(Rect2(W - 150 + i * 7, 30 - h, 5, h), fg)
	c.draw_string(f, Vector2(W - 118, 31), "5G", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, fg)
	var batt := clampf(1.0 - Game.night_progress() * 0.75, 0.05, 1.0)
	var r := Rect2(W - 82, 15, 40, 19)
	c.draw_rect(r, fg, false, 2.0)
	c.draw_rect(Rect2(r.end.x + 1, 21, 3, 7), fg)
	c.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2((r.size.x - 6) * batt, r.size.y - 6)), UiTheme.GOOD if batt > 0.25 else UiTheme.BAD)
	# Home indicator.
	c.draw_rect(Rect2(W * 0.5 - 70, H - 16, 140, 6), Color(fg, 0.85))


func _header_dark() -> bool:
	return app in ["shop", "sms", "thread", "bank", "jobs", "avis", "brass", "travaux", "compta", "store", "meteo", "express", "livret", "alerte"]


## App icon: rounded square with a drawn glyph.
static func draw_icon(c: Control, id: String, r: Rect2, col: Color) -> void:
	var sb := flat(col, int(r.size.x * 0.26), 0)
	c.draw_style_box(sb, r)
	var hl := flat(Color(1, 1, 1, 0.16), int(r.size.x * 0.26), 0)
	c.draw_style_box(hl, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.5)))
	var m := r.get_center()
	var s := r.size.x / 78.0
	var w := Color.WHITE
	match id:
		"shop":
			var tag := PackedVector2Array([m + Vector2(-22, -14) * s, m + Vector2(10, -14) * s, m + Vector2(24, 0) * s, m + Vector2(10, 14) * s, m + Vector2(-22, 14) * s])
			c.draw_colored_polygon(tag, w)
			c.draw_circle(m + Vector2(12, 0) * s, 4 * s, col)
			c.draw_string(font(true), m + Vector2(-19, 8) * s, "€", HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * s), col)
		"brass":
			c.draw_rect(Rect2(m + Vector2(-16, -12) * s, Vector2(26, 32) * s), Color(1, 1, 1, 0.95))
			c.draw_rect(Rect2(m + Vector2(-13, -4) * s, Vector2(20, 21) * s), Color(0.95, 0.6, 0.1))
			c.draw_arc(m + Vector2(12, 4) * s, 8 * s, -PI / 2, PI / 2, 12, w, 4 * s)
			for k in 3:
				c.draw_circle(m + Vector2(-12 + k * 9, -14) * s, 7 * s, w)
		"sms":
			c.draw_circle(m + Vector2(0, -3) * s, 22 * s, w)
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(-14, 10) * s, m + Vector2(-20, 24) * s, m + Vector2(-2, 16) * s]), w)
			for k in 3:
				c.draw_circle(m + Vector2(-9 + k * 9, -3) * s, 3 * s, col)
		"bank":
			c.draw_circle(m, 22 * s, Color(1.0, 0.82, 0.3))
			c.draw_circle(m, 17 * s, Color(1.0, 0.72, 0.15))
			c.draw_string(font(true), m + Vector2(-9, 10) * s, "€", HORIZONTAL_ALIGNMENT_LEFT, -1, int(28 * s), Color(0.55, 0.35, 0.05))
		"jobs":
			c.draw_circle(m + Vector2(-10, -8) * s, 9 * s, w)
			c.draw_circle(m + Vector2(12, -6) * s, 8 * s, Color(1, 1, 1, 0.8))
			c.draw_rect(Rect2(m + Vector2(-22, 4) * s, Vector2(24, 16) * s), w)
			c.draw_rect(Rect2(m + Vector2(2, 6) * s, Vector2(20, 14) * s), Color(1, 1, 1, 0.8))
		"avis":
			c.draw_colored_polygon(star(m, 24 * s, 10 * s), w)
		"compta":
			# A little bar chart and its trend line.
			for k in 4:
				var hh: float = [14, 24, 18, 30][k] * s
				c.draw_rect(Rect2(m + Vector2(-22 + k * 12, 18) * s - Vector2(0, hh), Vector2(8 * s, hh)), w)
			c.draw_polyline(PackedVector2Array([m + Vector2(-20, 0) * s, m + Vector2(-6, -10) * s, m + Vector2(6, -4) * s, m + Vector2(22, -20) * s]), Color(1, 0.85, 0.3), 3 * s)
		"travaux":
			# Hard hat over a little brick wall.
			for k in 3:
				c.draw_rect(Rect2(m + Vector2(-24 + k * 17, 8) * s, Vector2(14, 8) * s), Color(0.9, 0.45, 0.3))
				c.draw_rect(Rect2(m + Vector2(-16 + k * 17, 18) * s, Vector2(14, 8) * s), Color(0.9, 0.45, 0.3))
			c.draw_circle(m + Vector2(0, -4) * s, 18 * s, Color(1.0, 0.8, 0.15))
			c.draw_rect(Rect2(m + Vector2(-18, -4) * s, Vector2(36, 8) * s), col)
			c.draw_rect(Rect2(m + Vector2(-26, -2) * s, Vector2(52, 6) * s), Color(1.0, 0.8, 0.15))
		"photo":
			c.draw_rect(Rect2(m + Vector2(-22, -12) * s, Vector2(44, 30) * s), w)
			c.draw_circle(m + Vector2(0, 3) * s, 10 * s, col)
		"store":
			# A big "A" made of three sticks, like the real one but drunker.
			c.draw_line(m + Vector2(-16, 20) * s, m + Vector2(2, -20) * s, w, 6 * s)
			c.draw_line(m + Vector2(16, 20) * s, m + Vector2(-2, -20) * s, w, 6 * s)
			c.draw_line(m + Vector2(-20, 6) * s, m + Vector2(20, 6) * s, w, 6 * s)
		"meteo":
			c.draw_circle(m + Vector2(8, -8) * s, 14 * s, Color(1.0, 0.85, 0.2))
			c.draw_circle(m + Vector2(-8, 8) * s, 13 * s, w)
			c.draw_circle(m + Vector2(8, 10) * s, 11 * s, w)
			c.draw_rect(Rect2(m + Vector2(-20, 10) * s, Vector2(38, 11) * s), w)
		"express":
			# A scooter with speed lines.
			c.draw_circle(m + Vector2(-12, 14) * s, 7 * s, w)
			c.draw_circle(m + Vector2(14, 14) * s, 7 * s, w)
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(-16, 8) * s, m + Vector2(8, 8) * s, m + Vector2(14, -12) * s, m + Vector2(20, -12) * s, m + Vector2(16, 12) * s, m + Vector2(-16, 12) * s]), w)
			for k in 3:
				c.draw_line(m + Vector2(-26, -14 + k * 8) * s, m + Vector2(-10, -14 + k * 8) * s, Color(1, 1, 1, 0.7), 3 * s)
		"livret":
			# A piggy bank.
			c.draw_circle(m + Vector2(0, 4) * s, 18 * s, Color(1.0, 0.7, 0.78))
			c.draw_circle(m + Vector2(18, 2) * s, 6 * s, Color(1.0, 0.6, 0.7))
			c.draw_rect(Rect2(m + Vector2(-12, 18) * s, Vector2(6, 6) * s), Color(1.0, 0.6, 0.7))
			c.draw_rect(Rect2(m + Vector2(6, 18) * s, Vector2(6, 6) * s), Color(1.0, 0.6, 0.7))
			c.draw_rect(Rect2(m + Vector2(-6, -14) * s, Vector2(12, 4) * s), Color(0.3, 0.2, 0.2))
			c.draw_circle(m + Vector2(0, -22) * s, 6 * s, Color(1.0, 0.82, 0.3))
		"alerte":
			# A bell.
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(-16, 12) * s, m + Vector2(-12, -8) * s, m + Vector2(0, -18) * s, m + Vector2(12, -8) * s, m + Vector2(16, 12) * s]), w)
			c.draw_rect(Rect2(m + Vector2(-20, 10) * s, Vector2(40, 6) * s), w)
			c.draw_circle(m + Vector2(0, 20) * s, 5 * s, w)
		"annuaire", "pub", "happy", "repavis":
			c.draw_string(font(true), m + Vector2(-12, 12) * s, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(36 * s), w)


static func star(center: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


static func draw_stars(c: Control, pos: Vector2, rating: float, sz: float, col := Color(1.0, 0.75, 0.1)) -> void:
	for i in 5:
		var center := pos + Vector2(i * sz * 1.15 + sz * 0.5, sz * 0.5)
		c.draw_colored_polygon(star(center, sz * 0.5, sz * 0.22), Color(0.82, 0.82, 0.85))
		var fill := clampf(rating - i, 0.0, 1.0)
		if fill > 0.0:
			if fill >= 0.99:
				c.draw_colored_polygon(star(center, sz * 0.5, sz * 0.22), col)
			else:
				c.draw_colored_polygon(star(center, sz * 0.5 * fill + sz * 0.1, sz * 0.22 * fill), col)


static func avatar_color(name: String) -> Color:
	var h := float(absi(hash(name)) % 360) / 360.0
	return Color.from_hsv(h, 0.55, 0.85)


# ---------------------------------------------------------------- home

func _home() -> void:
	var clock := lbl(Game.clock_text(), 86, Color.WHITE, true)
	_clock = clock
	clock.position = Vector2(0, 64)
	clock.size = Vector2(W, 100)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.add_theme_constant_override("shadow_offset_y", 3)
	clock.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
	_page.add_child(clock)
	var sub := lbl("Jour %d · %s" % [Game.day, "OUVERT" if Game.is_open else "fermé"], 20, Color(1, 1, 1, 0.9))
	sub.position = Vector2(0, 162)
	sub.size = Vector2(W, 30)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page.add_child(sub)
	# Bar widget: money, kegs and glasses at a glance.
	var wdg := PanelContainer.new()
	wdg.add_theme_stylebox_override("panel", flat(Color(0.08, 0.06, 0.12, 0.55), 26, 18))
	wdg.position = Vector2(24, 212)
	wdg.size = Vector2(W - 48, 0)
	_page.add_child(wdg)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	wdg.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t1 := lbl("L'ENTRE-POTES", 17, Color(1, 1, 1, 0.7), true)
	t1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t1)
	top.add_child(lbl(Game.fmt(Game.money), 22, UiTheme.GOLD, true))
	var bars := Painter.new(_draw_kegs_widget)
	bars.custom_minimum_size = Vector2(W - 84, 92)
	v.add_child(bars)
	# Icon grid.
	var cols := 4
	var cell := Vector2((W - 32) / float(cols), 118)
	var icons := home_apps()
	for i in icons.size():
		var a: Array = icons[i]
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(16 + (i % cols) * cell.x, 420 + (i / cols) * cell.y)
		b.size = cell
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.pressed.connect(open_app.bind(a[0]))
		var id: String = a[0]
		var col: Color = a[2]
		var name: String = a[1]
		var ic := Painter.new(func(c: Control) -> void:
			var r := Rect2(Vector2((cell.x - 78) * 0.5, 4), Vector2(78, 78))
			if (c.get_parent() as Button).is_hovered():
				r = r.grow(3)
			draw_icon(c, id, r, col)
			if id == "sms" and Game.unread() > 0:
				var bp := r.position + Vector2(r.size.x - 6, 6)
				c.draw_circle(bp, 14, Color(0.95, 0.2, 0.2))
				c.draw_string(font(true), bp + Vector2(-6 if Game.unread() < 10 else -11, 7), str(Game.unread()), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
			c.draw_string_outline(font(true), Vector2(0, 106), name, HORIZONTAL_ALIGNMENT_CENTER, cell.x, 16, 6, Color(0.1, 0.05, 0.15, 0.85))
			c.draw_string(font(true), Vector2(0, 106), name, HORIZONTAL_ALIGNMENT_CENTER, cell.x, 16, Color.WHITE))
		ic.size = cell
		b.add_child(ic)
		_page.add_child(b)


## The home screen's icons: the free apps, the AppStore, then what was bought there.
static func home_apps() -> Array:
	var out: Array = APPS.duplicate()
	for a in Apps.STORE:
		if Game.has_app(a.id):
			out.append([a.id, a.name.split(" ")[0] if a.name.length() > 11 else a.name, a.col])
	return out


func _draw_kegs_widget(c: Control) -> void:
	var y := 4.0
	for i in Game.taps.size():
		var d := Bar.drink_of(i)
		var left := Bar.tap_left(i)
		var col: Color = Catalog.DRINKS[d].color if d != "" else Color(0.5, 0.5, 0.5)
		c.draw_string(font(), Vector2(0, y + 16), Catalog.DRINKS[d].marque if d != "" else "Robinet %d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.85))
		var r := Rect2(100, y + 4, c.size.x - 190, 12)
		c.draw_style_box(flat(Color(1, 1, 1, 0.15), 6, 0), r)
		if left > 0.0:
			c.draw_style_box(flat(col, 6, 0), Rect2(r.position, Vector2(r.size.x * clampf(left / Bar.KEG_SERVINGS, 0.04, 1.0), r.size.y)))
		var txt := "pas de fût" if left < 0.0 else ("VIDE" if left < 0.5 else "%d demis" % int(left))
		c.draw_string(font(true), Vector2(r.end.x + 10, y + 16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.BAD if left < 5.0 else Color.WHITE)
		y += 24.0
	c.draw_string(font(), Vector2(0, y + 16), "Verres propres : %d / %d" % [Game.glasses_clean, Game.glasses_total], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.BAD if Game.glasses_clean <= 2 else Color(1, 1, 1, 0.85))


# ---------------------------------------------------------------- app frame

## Header + scrolling body; returns the body VBox.
func _frame(title: String, col: Color, fg := Color.WHITE, subtitle := "") -> VBoxContainer:
	var head := Panel.new()
	head.add_theme_stylebox_override("panel", flat(col, 0, 0))
	head.position = Vector2.ZERO
	head.size = Vector2(W, TOP + 70 + (22 if subtitle != "" else 0))
	_page.add_child(head)
	var bk := Button.new()
	bk.text = "‹"
	bk.flat = true
	bk.focus_mode = Control.FOCUS_NONE
	bk.add_theme_font_size_override("font_size", 46)
	bk.add_theme_color_override("font_color", fg)
	bk.add_theme_color_override("font_hover_color", fg.lerp(Color.GRAY, 0.3))
	bk.position = Vector2(8, TOP + 2)
	bk.size = Vector2(48, 60)
	bk.pressed.connect(back)
	head.add_child(bk)
	var t := lbl(title, 28, fg, true)
	t.position = Vector2(58, TOP + 12)
	head.add_child(t)
	if subtitle != "":
		var s := lbl(subtitle, 17, Color(fg, 0.85))
		s.position = Vector2(60, TOP + 56)
		head.add_child(s)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, head.size.y)
	sc.size = Vector2(W, H - head.size.y - BOTTOM)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(v)
	return v


func _card(parent: Control, bg := Color.WHITE) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(bg, 18, 16))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v


func _row(parent: Control, sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


## The item itself, a little 3D picture of the real model on a plain tile.
func _thumb(id: String, _it: Dictionary) -> Control:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", flat(Color(0.94, 0.93, 0.9), 10, 2))
	tile.custom_minimum_size = Vector2(96, 96)
	var tr := TextureRect.new()
	tr.texture = Thumbs.texture(Catalog.base_id(id), phone)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(92, 92)
	tile.add_child(tr)
	return tile


# ---------------------------------------------------------------- Matériel

## Three tabs: today's second-hand listings (cheap, risky, haggle), the new catalogue
## (dear, reliable, always there), and your own machines to sell.
func _shop() -> void:
	var orange := Color(0.96, 0.42, 0.16)
	var v := _frame("Matériel", orange, Color.WHITE, "Livraison devant le hangar demain à 16 h")
	var tr := Game.trend_item()
	if tr != "":
		var tc := _card(v, Color(1.0, 0.93, 0.82))
		tc.add_child(lbl("TENDANCE DE LA SEMAINE", 15, orange, true))
		tc.add_child(lbl("« %s » est à la mode : les clients y jouent bien plus. Encore %d jour%s." % [Catalog.ITEMS[tr].name, int(Game.trend.until) - Game.day, "s" if int(Game.trend.until) - Game.day > 1 else ""], 17, Color(0.3, 0.22, 0.15), false, true))
	var chips := _row(v, 8)
	if _shop_filter not in ["occasions", "neuf", "deco", "vendre"]:
		_shop_filter = "occasions"
	for f in [["occasions", "Occasions"], ["neuf", "Neuf"], ["deco", "Déco"], ["vendre", "Revendre"]]:
		var on: bool = _shop_filter == f[0]
		var b := pill(f[1], orange if on else Color.WHITE, Color.WHITE if on else Color(0.25, 0.25, 0.28), 16)
		b.pressed.connect(func() -> void:
			_shop_filter = f[0]
			open_app("shop"))
		chips.add_child(b)
	match _shop_filter:
		"occasions": _shop_used(v)
		"neuf": _shop_new(v)
		"deco": _shop_deco(v)
		"vendre": _shop_sell(v)


func _stats(it: Dictionary) -> String:
	if it.get("need_only", false):
		return "Répond à : %s · %d place%s · se salit vite" % [Catalog.needs_text(it), it.slots, "s" if it.slots > 1 else ""]
	if it.kind == "attraction":
		var stars := "★".repeat(Catalog.popularity(it)) + "☆".repeat(5 - Catalog.popularity(it))
		var line := "%s la partie · popularité %s · %d place%s · usure %s" % [Game.fmt(it.earn), stars, it.slots, "s" if it.slots > 1 else "", Catalog.wear_label(it)]
		if it.has("serves"):
			line += " · calme : %s" % Catalog.needs_text(it)
		return line
	return "Ambiance +%s · %.1f × %.1f m" % [str(it.get("ambiance", 1.0)), it.get("size", Vector2.ONE).x, it.get("size", Vector2.ONE).y]


func _badge(cond: String) -> Control:
	var cd: Dictionary = Catalog.CONDITIONS[cond]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(cd.color, 10, 8))
	p.add_child(lbl(cd.name, 14, Color.WHITE, true))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


func _shop_used(v: VBoxContainer) -> void:
	v.add_child(lbl("Annonces du jour : elles disparaissent ce soir. Moins cher que le neuf, mais l'état compte. Une seule offre par annonce !", 16, Color(0.35, 0.35, 0.38), false, true))
	for l in Game.market:
		var it: Dictionary = Catalog.item(l.item)
		var locked: bool = it.level > Game.level
		var card := _card(v, Color.WHITE if not l.sold else Color(0.9, 0.9, 0.91))
		var h := _row(card)
		h.add_child(_thumb(l.item, it))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		h.add_child(info)
		info.add_child(lbl(it.name, 18, Color(0.1, 0.1, 0.12), true, true))
		var pr := _row(info, 8)
		pr.add_child(lbl(Game.fmt(int(l.price)), 21, Color(0.96, 0.42, 0.16), true))
		var neuf := int(round(float(it.price) * Catalog.NEW_MARKUP / 5.0)) * 5
		pr.add_child(lbl("neuf %s" % Game.fmt(neuf), 14, Color(0.55, 0.55, 0.58)))
		info.add_child(_badge(l.cond))
		info.add_child(lbl("%s · %d vues · expire ce soir" % [l.seller, int(l.views)], 14, Color(0.5, 0.5, 0.53)))
		card.add_child(lbl(_stats(it), 15, Color(0.25, 0.3, 0.45), false, true))
		card.add_child(lbl(Catalog.CONDITIONS[l.cond].desc, 15, Color(0.4, 0.35, 0.3), false, true))
		if l.sold:
			card.add_child(pill("Vendu", Color(0.7, 0.7, 0.72)))
			continue
		if locked:
			var lb := pill("Rang %d requis : %s" % [it.level + 1, Catalog.LEVELS[it.level][1]], Color(0.8, 0.8, 0.82), Color(0.3, 0.3, 0.33), 15)
			lb.disabled = true
			card.add_child(lb)
			continue
		var row := _row(card, 6)
		var buy := pill("Acheter", Color(0.96, 0.42, 0.16))
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = Game.money < int(l.price)
		if buy.disabled:
			buy.text = "Il manque %s" % Game.fmt(int(l.price) - Game.money)
		var lid: String = l.lid
		buy.pressed.connect(func() -> void: phone._buy(lid))
		row.add_child(buy)
		if not l.haggled:
			for pct in [0.15, 0.3]:
				var ob := pill("-%d %%" % int(pct * 100), Color.WHITE, Color(0.96, 0.42, 0.16), 16)
				ob.add_theme_stylebox_override("normal", flat(Color(1.0, 0.93, 0.86), 22, 14))
				var pc: float = pct
				ob.pressed.connect(func() -> void: phone._offer(lid, pc))
				row.add_child(ob)
		else:
			row.add_child(lbl("offre faite", 14, Color(0.55, 0.55, 0.58)))


func _shop_new(v: VBoxContainer) -> void:
	v.add_child(lbl("Matériel neuf : du neuf, garanti, toujours en stock. Plus cher, mais ça s'use lentement.", 16, Color(0.35, 0.35, 0.38), false, true))
	var ids := []
	for id in Catalog.ITEMS:
		var it: Dictionary = Catalog.ITEMS[id]
		if it.price > 0 and it.kind in ["attraction", "deco", "trash"]:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return _new_key(a) < _new_key(b))
	for id in ids:
		var it: Dictionary = Catalog.ITEMS[id]
		var locked: bool = it.level > Game.level
		var price := int(round(float(it.price) * Catalog.NEW_MARKUP / 5.0)) * 5
		var card := _card(v)
		var h := _row(card)
		h.add_child(_thumb(id, it))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(it.name, 18, Color(0.1, 0.1, 0.12), true, true))
		info.add_child(lbl(Game.fmt(price), 21, Color(0.96, 0.42, 0.16), true))
		info.add_child(_badge("neuf"))
		card.add_child(lbl(_stats(it), 15, Color(0.25, 0.3, 0.45), false, true))
		card.add_child(lbl(it.desc, 15, Color(0.3, 0.3, 0.33), false, true))
		var b: Button
		if locked:
			b = pill("Rang %d requis : %s" % [it.level + 1, Catalog.LEVELS[it.level][1]], Color(0.8, 0.8, 0.82), Color(0.3, 0.3, 0.33), 15)
			b.disabled = true
		else:
			var n := Game.ordered(id)
			b = pill("Acheter neuf" + ("  (×%d en route)" % n if n > 0 else ""), Color(0.96, 0.42, 0.16))
			b.disabled = Game.money < price
			if b.disabled:
				b.text = "Il te manque %s" % Game.fmt(price - Game.money)
			var iid: String = id
			b.pressed.connect(func() -> void: phone._buy_new(iid))
		card.add_child(b)


## Floors and wallpapers, in boxes and rolls the boss lays himself (Chantier).
func _shop_deco(v: VBoxContainer) -> void:
	v.add_child(lbl("Sols en cartons de %d m², papier peint en rouleaux de %d m. Livrés devant la porte : tu les poses toi-même, carton en main, en visant le sol ou le mur." % [Catalog.TILE_M2, Catalog.ROLL_M], 16, Color(0.35, 0.35, 0.38), false, true))
	for id: String in Catalog.chantier_ids():
		var it := Catalog.item(id)
		var card := _card(v)
		var h := _row(card)
		var col: Color = it.color
		var is_floor: bool = it.floor
		var ic := Painter.new(func(c: Control) -> void:
			c.draw_style_box(flat(Color(0.96, 0.93, 0.86), 14, 0), Rect2(Vector2.ZERO, c.size))
			if is_floor:
				c.draw_rect(Rect2(14, 30, 68, 50), Color(0.72, 0.55, 0.36))
				c.draw_rect(Rect2(24, 18, 48, 22), col)
				c.draw_rect(Rect2(24, 18, 48, 22), col.darkened(0.3), false, 2.0)
			else:
				c.draw_rect(Rect2(20, 22, 56, 52), col)
				c.draw_circle(Vector2(76, 48), 26.0, col.darkened(0.15))
				c.draw_circle(Vector2(76, 48), 8.0, Color(0.85, 0.8, 0.7)))
		ic.custom_minimum_size = Vector2(96, 96)
		h.add_child(ic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(it.name, 18, Color(0.1, 0.1, 0.12), true, true))
		info.add_child(lbl("%s · ambiance %+d" % [Game.fmt(it.price), int(it.appeal)], 20, Color(0.96, 0.42, 0.16), true))
		card.add_child(lbl(it.desc, 15, Color(0.3, 0.3, 0.33), false, true))
		var n := Game.ordered(id)
		var b := pill("Commander" + ("  (×%d en route)" % n if n > 0 else ""), Color(0.96, 0.42, 0.16))
		b.disabled = Game.money < int(it.price)
		if b.disabled:
			b.text = "Il te manque %s" % Game.fmt(int(it.price) - Game.money)
		var iid := id
		b.pressed.connect(func() -> void: phone._order(iid))
		card.add_child(b)


static func _new_key(id: String) -> int:
	var it: Dictionary = Catalog.ITEMS[id]
	return (0 if it.kind == "attraction" else 1000000) + int(it.level) * 100000 + int(it.price)


func _shop_sell(v: VBoxContainer) -> void:
	v.add_child(lbl("Revends ce qui ne marche pas pour te payer mieux. Plus c'est usé, moins ça vaut.", 16, Color(0.35, 0.35, 0.38), false, true))
	var w: World = phone.hud.world if phone and phone.hud else null
	if w == null:
		return
	var any := false
	for p in w.placed_root.get_children():
		if not (p is Placeable) or p.is_queued_for_deletion():
			continue
		var val := w.resale_value(p)
		if val <= 0:
			continue
		any = true
		var it: Dictionary = p.data
		var card := _card(v)
		var h := _row(card)
		h.add_child(_thumb(p.id, it))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(it.name, 18, Color(0.1, 0.1, 0.12), true, true))
		var wear: float = p.wear
		var bar := Painter.new(func(c: Control) -> void:
			var r := Rect2(0, 6, c.size.x, 10)
			c.draw_style_box(flat(Color(0.88, 0.88, 0.9), 5, 0), r)
			var col := Color(0.3, 0.75, 0.4) if wear < 45.0 else (Color(0.95, 0.6, 0.15) if wear < 80.0 else Color(0.85, 0.25, 0.2))
			c.draw_style_box(flat(col, 5, 0), Rect2(r.position, Vector2(r.size.x * clampf(1.0 - wear / 100.0, 0.04, 1.0), r.size.y))))
		bar.custom_minimum_size = Vector2(0, 22)
		info.add_child(bar)
		info.add_child(lbl("En panne" if p.broken else "État : %d %%" % int(100.0 - wear), 15, Color(0.45, 0.45, 0.48)))
		var b := pill("Revendre %s" % Game.fmt(val), Color(0.2, 0.6, 0.35))
		var pp: Placeable = p
		b.pressed.connect(func() -> void: phone._sell(pp))
		card.add_child(b)
	if not any:
		v.add_child(lbl("Rien à revendre pour l'instant.", 17, Color(0.45, 0.45, 0.48)))


# ---------------------------------------------------------------- Boissons

func _brass() -> void:
	var v := _frame("Boissons", Color(0.25, 0.14, 0.06), Color(1.0, 0.8, 0.2), "Fûts et verres, livrés devant la porte")
	v.add_child(lbl("Commande avant 2 h, livré demain à 16 h devant ta porte. Fûts de 30 demis : n'importe lequel va sur n'importe quel robinet.", 17, Color(0.35, 0.3, 0.25), false, true))
	var ids := ["verres"]
	for k in Catalog.ITEMS:
		if str(k).begins_with("fut_") and int(Catalog.ITEMS[k].get("level", 0)) <= Game.level:
			ids.append(k)
	for id in ids:
		var it: Dictionary = Catalog.ITEMS[id]
		var card := _card(v)
		var h := _row(card)
		var col: Color = Catalog.DRINKS[it.drink].color if it.has("drink") else Color(0.7, 0.85, 0.95)
		var is_keg: bool = it.has("drink")
		var ic := Painter.new(func(c: Control) -> void:
			var r := Rect2(Vector2.ZERO, c.size)
			c.draw_style_box(flat(Color(0.96, 0.93, 0.86), 14, 0), r)
			if is_keg:
				c.draw_style_box(flat(Color(0.78, 0.8, 0.84), 10, 0), Rect2(20, 14, 56, 68))
				c.draw_rect(Rect2(38, 6, 20, 10), Color(0.15, 0.15, 0.15))
				var logo := load(Catalog.DRINKS[it.drink].logo) as Texture2D
				if logo:
					c.draw_texture_rect(logo, Rect2(14, 20, 68, 68), false)
				else:
					c.draw_rect(Rect2(20, 40, 56, 14), col)
			else:
				for k in 3:
					c.draw_style_box(flat(Color(0.85, 0.93, 1.0), 6, 0), Rect2(14 + k * 24, 26, 20, 46))
					c.draw_rect(Rect2(14 + k * 24, 26, 20, 4), Color.WHITE))
		ic.custom_minimum_size = Vector2(96, 96)
		h.add_child(ic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(it.name, 19, Color(0.12, 0.1, 0.08), true, true))
		info.add_child(lbl(Game.fmt(it.price), 21, Color(0.75, 0.45, 0.05), true))
		var state := ""
		if is_keg:
			var dd: Dictionary = Catalog.DRINKS[it.drink]
			var left := -1.0
			for t in Game.taps.size():
				if Bar.drink_of(t) == it.drink:
					left = maxf(left, Bar.tap_left(t))
			var cost := float(it.price) / Bar.KEG_SERVINGS
			var deg := "sans alcool" if float(dd.force) <= 0.0 else "%.1f°" % (float(dd.force) * 35.0)
			state = "%s le demi · coûte %.2f € · %s" % [Game.fmt(int(dd.prix)), cost, deg]
			state += " · branché : " + ("non" if left < 0.0 else ("fût vide !" if left < 0.5 else "%d demis" % int(left)))
		else:
			state = "Verres : %d propres sur %d" % [Game.glasses_clean, Game.glasses_total]
		info.add_child(lbl(state, 17, Color(0.4, 0.35, 0.3)))
		var n := Game.ordered(id)
		if n > 0:
			var eta := Game.express_eta(id)
			info.add_child(lbl("En route : ×%d (%s)" % [n, "coursier, %d min" % int(ceil(eta)) if eta >= 0.0 else "demain 16 h"], 17, Color(0.2, 0.55, 0.25), true))
		var b := pill("Commander", Color(0.25, 0.14, 0.06), Color(1.0, 0.8, 0.2))
		b.disabled = Game.money < it.price
		if b.disabled:
			b.text = "Il te manque %s" % Game.fmt(it.price - Game.money)
		b.pressed.connect(func() -> void: phone._order(id))
		card.add_child(b)


# ---------------------------------------------------------------- Messages

func _contacts() -> Array:
	var seen := {}
	var out := []
	for m in Game.messages:
		if not seen.has(m.from):
			seen[m.from] = true
			out.append(m)
	return out


func _avatar(name: String, sz: float) -> Control:
	var col := avatar_color(name)
	var p := Painter.new(func(c: Control) -> void:
		c.draw_circle(Vector2(sz, sz) * 0.5, sz * 0.5, col)
		c.draw_string(font(true), Vector2(0, sz * 0.5 + sz * 0.17), name.substr(0, 1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, sz, int(sz * 0.45), Color.WHITE))
	p.custom_minimum_size = Vector2(sz, sz)
	return p


func _sms() -> void:
	var v := _frame("Messages", Color(0.2, 0.78, 0.35))
	var list := _contacts()
	if list.is_empty():
		v.add_child(lbl("Aucun message.", 19, Color(0.45, 0.45, 0.48), false, true))
	for m in list:
		var from: String = m.from
		var unread := Game.messages.any(func(x: Dictionary) -> bool: return x.from == from and not x.read)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 84)
		b.add_theme_stylebox_override("normal", flat(Color.WHITE, 18, 12))
		b.add_theme_stylebox_override("hover", flat(Color(0.93, 0.97, 0.94), 18, 12))
		b.add_theme_stylebox_override("pressed", flat(Color(0.88, 0.95, 0.9), 18, 12))
		b.pressed.connect(func() -> void:
			thread = from
			open_app("thread"))
		v.add_child(b)
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 12
		h.offset_right = -12
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(h)
		var av := _avatar(from, 54)
		av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(av)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(col)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top)
		var nm := lbl(from, 18, Color(0.1, 0.1, 0.12), true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		top.add_child(nm)
		top.add_child(lbl(("J%d " % m.day if m.day != Game.day else "") + m.t, 16, Color(0.5, 0.5, 0.53)))
		var prev := lbl(m.text, 17, Color(0.35, 0.35, 0.38) if not unread else Color(0.1, 0.1, 0.12))
		prev.clip_text = true
		prev.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		prev.custom_minimum_size = Vector2(250, 0)
		col.add_child(prev)
		if unread:
			var dot := Painter.new(func(c: Control) -> void: c.draw_circle(Vector2(7, 7), 7, Color(0.2, 0.5, 1.0)))
			dot.custom_minimum_size = Vector2(14, 14)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(dot)


func _thread() -> void:
	var v := _frame(thread, Color(0.2, 0.78, 0.35))
	var msgs := Game.messages.filter(func(m: Dictionary) -> bool: return m.from == thread)
	msgs.reverse()
	var last_day := -1
	for m in msgs:
		m.read = true
		if m.day != last_day:
			last_day = m.day
			var d := lbl("Jour %d" % m.day, 16, Color(0.5, 0.5, 0.53), true)
			d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(d)
		var h := _row(v, 8)
		var bub := PanelContainer.new()
		bub.add_theme_stylebox_override("panel", flat(Color(0.88, 0.89, 0.91), 20, 14))
		var bv := VBoxContainer.new()
		bub.add_child(bv)
		var t := lbl(m.text, 19, Color(0.08, 0.08, 0.1), false, true)
		t.custom_minimum_size = Vector2(300, 0)
		bv.add_child(t)
		var ts := lbl(m.t, 12, Color(0.45, 0.45, 0.48))
		ts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		bv.add_child(ts)
		h.add_child(bub)


# ---------------------------------------------------------------- Banque

func _bank() -> void:
	var v := _frame("Banque", Color(0.1, 0.45, 0.35), Color.WHITE, "Banque · compte pro")
	var card := Painter.new(func(c: Control) -> void:
		var r := Rect2(Vector2.ZERO, c.size)
		var steps := 20
		for i in steps:
			var t := float(i) / steps
			c.draw_rect(Rect2(r.size.x * t, 0, r.size.x / steps + 1, r.size.y), Color(0.08, 0.35, 0.28).lerp(Color(0.2, 0.62, 0.45), t))
		c.draw_style_box(flat(Color(1, 1, 1, 0.08), 22, 0), r)
		c.draw_string(font(true), Vector2(22, 40), "BANQUE AGRICOLO", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.85))
		c.draw_string(font(), Vector2(22, 72), "Solde disponible", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.7))
		c.draw_string(font(true), Vector2(22, 118), Game.fmt(Game.money), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
		c.draw_string(font(), Vector2(22, 160), "L'ENTRE-POTES · •••• 4207", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))
		c.draw_circle(Vector2(r.size.x - 70, 40), 18, Color(1, 0.35, 0.25, 0.9))
		c.draw_circle(Vector2(r.size.x - 48, 40), 18, Color(1, 0.75, 0.2, 0.9)))
	card.custom_minimum_size = Vector2(0, 186)
	card.clip_contents = true
	v.add_child(card)
	var t := Game.tonight
	var s := _card(v)
	s.add_child(lbl("Ce soir", 19, Color(0.1, 0.1, 0.12), true))
	for line in [["Recettes", Game.fmt(t.income), Color(0.1, 0.55, 0.3)], ["Dépenses", ("-" if t.spent > 0 else "") + Game.fmt(t.spent), Color(0.8, 0.25, 0.2)], ["Salaires à payer cette nuit", ("-" if Game.salaries() > 0 else "") + Game.fmt(Game.salaries()), Color(0.8, 0.25, 0.2)]]:
		var h := _row(s)
		var a := lbl(line[0], 18, Color(0.35, 0.35, 0.38))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(lbl(line[1], 19, line[2], true))
	v.add_child(lbl("Opérations", 19, Color(0.1, 0.1, 0.12), true))
	var ops := _card(v)
	if Game.ledger.is_empty():
		ops.add_child(lbl("Aucune opération. Ouvre le bar !", 18, Color(0.45, 0.45, 0.48)))
	for e in Game.ledger.slice(0, 25):
		var h := _row(ops)
		var lv := VBoxContainer.new()
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv.add_theme_constant_override("separation", 0)
		h.add_child(lv)
		var nm := lbl(e.label, 18, Color(0.1, 0.1, 0.12), true)
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.custom_minimum_size = Vector2(240, 0)
		lv.add_child(nm)
		lv.add_child(lbl("Jour %d · %s" % [e.day, e.t], 15, Color(0.5, 0.5, 0.53)))
		var amt := int(e.amount)
		h.add_child(lbl(("+" if amt > 0 else "") + Game.fmt(amt), 19, Color(0.1, 0.55, 0.3) if amt > 0 else Color(0.8, 0.25, 0.2), true))


# ---------------------------------------------------------------- Embauche

func _jobs() -> void:
	var v := _frame("Embauche", Color(0.25, 0.55, 0.95), Color.WHITE, "Payés chaque nuit, arrivent le lendemain")
	for sid in Catalog.STAFF:
		var s: Dictionary = Catalog.STAFF[sid]
		var locked: bool = s.level > Game.level
		var card := _card(v)
		var h := _row(card)
		var spec: Dictionary = PoteGen.PRESETS.get(s.model, {})
		var cols: Dictionary = spec.get("colors", {})
		var skin: Color = cols.get("skin", Color(0.96, 0.72, 0.56))
		var hair: Color = cols.get("hat", cols.get("hair", Color(0.3, 0.2, 0.1)))
		var shirt: Color = cols.get("shirt", Color(0.5, 0.5, 0.5))
		var face := Painter.new(func(c: Control) -> void:
			var cc := c.size * 0.5
			c.draw_circle(cc, 46, Color(0.9, 0.93, 1.0))
			# Shoulders cut at the bottom of the round frame, never outside it.
			var pts := PackedVector2Array()
			for k in 25:
				var ang := PI + PI * k / 24.0
				pts.append(cc + Vector2(0, 44) + Vector2(cos(ang) * 30, sin(ang) * 22))
			c.draw_colored_polygon(pts, shirt)
			c.draw_circle(cc + Vector2(0, -4), 26, skin)
			c.draw_arc(cc + Vector2(0, -8), 26, PI * 1.05, PI * 1.95, 16, hair, 14)
			c.draw_circle(cc + Vector2(-9, -6), 3.5, Color(0.1, 0.1, 0.1))
			c.draw_circle(cc + Vector2(9, -6), 3.5, Color(0.1, 0.1, 0.1))
			c.draw_circle(cc + Vector2(0, 3), 6, skin.darkened(0.15))
			c.draw_arc(cc + Vector2(0, 8), 9, 0.3, PI - 0.3, 10, Color(0.3, 0.1, 0.1), 2.5))
		face.custom_minimum_size = Vector2(96, 96)
		h.add_child(face)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(s.name, 19, Color(0.1, 0.1, 0.12), true, true))
		info.add_child(lbl(s.job, 18, Color(0.25, 0.55, 0.95), true))
		info.add_child(lbl("%s / nuit" % Game.fmt(s.salary), 18, Color(0.35, 0.35, 0.38)))
		card.add_child(lbl(s.desc, 17, Color(0.3, 0.3, 0.33), false, true))
		var b: Button
		if locked:
			b = pill("Rang %d requis" % (s.level + 1), Color(0.8, 0.8, 0.82), Color(0.3, 0.3, 0.33))
			b.disabled = true
		elif Game.staff.has(sid):
			b = pill("Licencier (sniff)", Color(0.85, 0.3, 0.3))
			b.pressed.connect(func() -> void: phone._fire(sid))
		elif Game.staff_pending.has(sid):
			b = pill("Arrive demain 16 h", Color(0.8, 0.8, 0.82), Color(0.3, 0.3, 0.33))
			b.disabled = true
		else:
			b = pill("Embaucher", Color(0.25, 0.55, 0.95))
			b.pressed.connect(func() -> void: phone._hire(sid))
		card.add_child(b)


# ---------------------------------------------------------------- Avis

func _avis() -> void:
	var v := _frame("Avis", Color(0.92, 0.25, 0.35), Color.WHITE, "L'Entre-Potes · bar & loisirs")
	var top := _card(v)
	var rating := Game.rating()
	var head := Painter.new(func(c: Control) -> void:
		c.draw_string(font(true), Vector2(0, 52), ("%.1f" % rating).replace(".", ","), HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color(0.1, 0.1, 0.12))
		draw_stars(c, Vector2(110, 14), rating, 30)
		c.draw_string(font(), Vector2(112, 72), "%d avis" % Game.reviews.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.5, 0.5, 0.53)))
	head.custom_minimum_size = Vector2(0, 84)
	top.add_child(head)
	# Live: what tonight's clients grumble about, most frequent first.
	var cp: Dictionary = Game.tonight.get("complaints", {})
	if not cp.is_empty():
		var keys := cp.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return int(cp[a]) > int(cp[b]))
		var parts := []
		for k in keys.slice(0, 3):
			parts.append("%s (%d)" % [Catalog.COMPLAINT_LABELS.get(k, k), int(cp[k])])
		var live := _card(v)
		live.add_child(lbl("Ce soir, ça râle sur…", 19, Color(0.1, 0.1, 0.12), true))
		live.add_child(lbl(", ".join(parts), 17, Color(0.75, 0.25, 0.2), false, true))
	# What last night's clients thought, by topic, and what to work on.
	if not Game.grades.is_empty():
		var gc := _card(v)
		gc.add_child(lbl("Ce qu'en pensent les clients", 19, Color(0.1, 0.1, 0.12), true))
		var worst := ""
		for cat in Catalog.REVIEW_CATS:
			var grade := float(Game.grades.get(cat, 3.0))
			if worst == "" or grade < float(Game.grades.get(worst, 3.0)):
				worst = cat
			var rowp := Painter.new(func(c: Control) -> void:
				c.draw_string(font(), Vector2(0, 21), Catalog.REVIEW_CATS[cat], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.25, 0.25, 0.28))
				draw_stars(c, Vector2(150, 4), grade, 22))
			rowp.custom_minimum_size = Vector2(0, 30)
			gc.add_child(rowp)
		var tips := {"deco": "un coup de papier peint et un vrai sol (Matériel > Déco : cartons de sol, rouleaux), des plantes, des lampes",
			"proprete": "ramasser les verres, laver à la plonge, nettoyer les flaques (ou embaucher Serge)",
			"amusement": "plus de jeux et de machines sur Matériel",
			"service": "servir vite au comptoir et ne jamais tomber à court de fût",
			"confort": "des toilettes propres et de quoi grignoter (Matériel)"}
		gc.add_child(lbl("À améliorer : %s." % tips[worst], 16, Color(0.75, 0.25, 0.2), false, true))
		v.add_child(lbl("Plus ton rang monte, plus les clients deviennent exigeants.", 15, Color(0.45, 0.45, 0.48), false, true))
	var rank := _card(v)
	rank.add_child(lbl("★ Rang %d · %s" % [Game.level + 1, Catalog.LEVELS[Game.level][1]], 19, Color(0.1, 0.1, 0.12), true))
	var bar := Painter.new(func(c: Control) -> void:
		var r := Rect2(0, 4, c.size.x, 14)
		c.draw_style_box(flat(Color(0.9, 0.9, 0.92), 7, 0), r)
		c.draw_style_box(flat(Color(0.92, 0.25, 0.35), 7, 0), Rect2(r.position, Vector2(maxf(14.0, r.size.x * Game.level_progress()), r.size.y))))
	bar.custom_minimum_size = Vector2(0, 22)
	rank.add_child(bar)
	if Game.level + 1 < Catalog.LEVELS.size():
		var unl := []
		for id in Catalog.ITEMS:
			if Catalog.ITEMS[id].level == Game.level + 1 and Catalog.ITEMS[id].price > 0:
				unl.append(Catalog.ITEMS[id].name)
		for sid in Catalog.STAFF:
			if Catalog.STAFF[sid].level == Game.level + 1:
				unl.append(Catalog.STAFF[sid].job)
		rank.add_child(lbl("Prochain rang : %s. Débloque : %s." % [Catalog.LEVELS[Game.level + 1][1], ", ".join(unl) if unl.size() > 0 else "le respect"], 17, Color(0.35, 0.35, 0.38), false, true))
	if Game.reviews.is_empty():
		v.add_child(lbl("Pas encore d'avis. Les clients en laissent après une soirée, bonne ou mauvaise…", 18, Color(0.45, 0.45, 0.48), false, true))
	for r in Game.reviews:
		var c := _card(v)
		var h := _row(c, 10)
		h.add_child(_avatar(r.name, 40))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(col)
		col.add_child(lbl(r.name + ("  ·  " + Catalog.REVIEW_CATS[r.cat] if r.has("cat") and Catalog.REVIEW_CATS.has(r.cat) else ""), 18, Color(0.1, 0.1, 0.12), true))
		var st: float = float(r.stars)
		var stars := Painter.new(func(cc: Control) -> void: draw_stars(cc, Vector2(0, 2), st, 16))
		stars.custom_minimum_size = Vector2(100, 20)
		col.add_child(stars)
		c.add_child(lbl(r.text, 18, Color(0.25, 0.25, 0.28), false, true))
		c.add_child(lbl("Jour %d" % r.day, 15, Color(0.55, 0.55, 0.58)))


# ---------------------------------------------------------------- Travaux (extensions)

func _travaux() -> void:
	var v := _frame("Travaux", Color(0.35, 0.36, 0.42), Color(1.0, 0.8, 0.15), "Déblayage, démolition, agrandissement")
	v.add_child(lbl("On vide une zone du hangar et on abat la cloison pendant la nuit. Le lendemain, c'est ta salle.", 17, Color(0.3, 0.3, 0.33), false, true))
	# Ceiling height: a little side view of a pote under each height.
	var cc := _card(v)
	var cur: Dictionary = Catalog.CEILINGS[Game.ceiling]
	cc.add_child(lbl("Hauteur sous plafond : %s m" % str(cur.h).replace(".", ","), 19, Color(0.1, 0.1, 0.12), true))
	var side := Painter.new(func(c: Control) -> void:
		var n := Catalog.CEILINGS.size()
		var colw := c.size.x / n
		for i in n:
			var hh: float = Catalog.CEILINGS[i].h
			var x0 := i * colw + 6
			var base := c.size.y - 18
			var k := (c.size.y - 30) / 7.0
			var col := Color(0.45, 0.8, 0.5) if i <= Game.ceiling else (Color(1.0, 0.7, 0.2) if i == Game.ceiling_work else Color(0.8, 0.8, 0.82))
			c.draw_rect(Rect2(x0, base - hh * k, colw - 12, hh * k), Color(col, 0.35))
			c.draw_rect(Rect2(x0, base - hh * k - 4, colw - 12, 4), col)
			c.draw_circle(Vector2(x0 + 18, base - 1.75 * k + 6), 6, Color(0.3, 0.3, 0.33))
			c.draw_rect(Rect2(x0 + 14, base - 1.75 * k + 12, 8, 1.75 * k - 12), Color(0.3, 0.3, 0.33))
			c.draw_string(font(true), Vector2(x0, base + 15), str(hh).replace(".", ",") + " m", HORIZONTAL_ALIGNMENT_CENTER, colw - 12, 13, Color(0.3, 0.3, 0.33)))
	side.custom_minimum_size = Vector2(0, 150)
	cc.add_child(side)
	cc.add_child(lbl("%s : %s" % [cur.name, cur.desc], 16, Color(0.35, 0.35, 0.38), false, true))
	var nxt := Game.ceiling + 1
	if nxt < Catalog.CEILINGS.size():
		var nc: Dictionary = Catalog.CEILINGS[nxt]
		var cb: Button
		if Game.ceiling_work >= nxt:
			cb = pill("Rehausse à %s m cette nuit" % str(nc.h).replace(".", ","), Color(1.0, 0.7, 0.2), Color(0.2, 0.15, 0.05))
			cb.disabled = true
		else:
			cb = pill("Rehausser à %s m · %s" % [str(nc.h).replace(".", ","), Game.fmt(int(nc.cost))], Color(0.35, 0.36, 0.42), Color(1.0, 0.8, 0.15))
			cb.disabled = Game.money < int(nc.cost)
			if cb.disabled:
				cb.text = "Rehausser à %s m : il te manque %s" % [str(nc.h).replace(".", ","), Game.fmt(int(nc.cost) - Game.money)]
			cb.pressed.connect(func() -> void: phone._raise_ceiling())
		cc.add_child(cb)
		cc.add_child(lbl("%s : %s" % [nc.name, nc.desc], 15, Color(0.45, 0.45, 0.48), false, true))
	var plan := Painter.new(_draw_plan)
	plan.custom_minimum_size = Vector2(0, 280)
	v.add_child(plan)
	var legend := _row(v, 14)
	for l in [["Ton bar", Color(0.45, 0.8, 0.5)], ["Encombré", Color(0.62, 0.6, 0.58)], ["Cette nuit", Color(1.0, 0.7, 0.2)]]:
		var col: Color = l[1]
		var sw := Painter.new(func(c: Control) -> void: c.draw_style_box(flat(col, 4, 0), Rect2(0, 3, 16, 16)))
		sw.custom_minimum_size = Vector2(16, 22)
		legend.add_child(sw)
		legend.add_child(lbl(l[0], 16, Color(0.3, 0.3, 0.33)))
	for z in Catalog.ZONES:
		var done: bool = Game.zones_cleared.has(z.id)
		var planned: bool = Game.works.has(z.id)
		var card := _card(v)
		var h := _row(card)
		var t := lbl(z.name, 19, Color(0.1, 0.1, 0.12), true, true)
		h.add_child(t)
		h.add_child(lbl(Game.fmt(int(z.cost)), 20, Color(0.75, 0.45, 0.05), true))
		card.add_child(lbl("%d m² · %s" % [int(z.rect.get_area()), z.get("desc", "")], 16, Color(0.35, 0.35, 0.38), false, true))
		var b: Button
		if done:
			b = pill("Déjà à toi", Color(0.45, 0.8, 0.5))
			b.disabled = true
		elif planned:
			b = pill("Chantier cette nuit", Color(1.0, 0.7, 0.2), Color(0.2, 0.15, 0.05))
			b.disabled = true
		else:
			b = pill("Lancer le chantier", Color(0.35, 0.36, 0.42), Color(1.0, 0.8, 0.15))
			b.disabled = Game.money < int(z.cost)
			if b.disabled:
				b.text = "Il te manque %s" % Game.fmt(int(z.cost) - Game.money)
			var zid: String = z.id
			b.pressed.connect(func() -> void: phone._works(zid))
		card.add_child(b)


## Top view of the hangar: your bar in green, the closed corners in grey.
func _draw_plan(c: Control) -> void:
	var hx := World.HALF_X
	var hz := World.HALF_Z
	var r := Rect2(Vector2.ZERO, c.size)
	var k := minf((r.size.x - 20) / (hx * 2.0), (r.size.y - 40) / (hz * 2.0))
	var o := Vector2((r.size.x - hx * 2.0 * k) * 0.5, 10)
	var to := func(x: float, z: float) -> Vector2: return o + Vector2((x + hx) * k, (z + hz) * k)
	c.draw_style_box(flat(Color(0.45, 0.8, 0.5), 10, 0), Rect2(to.call(-hx, -hz), Vector2(hx * 2, hz * 2) * k))
	for z in Catalog.ZONES:
		if Game.zones_cleared.has(z.id):
			continue
		var a := World.zone_area(z.rect)
		var col := Color(1.0, 0.7, 0.2) if Game.works.has(z.id) else Color(0.62, 0.6, 0.58)
		var rr := Rect2(to.call(a.position.x, a.position.y), a.size * k)
		c.draw_rect(rr, col)
		for i in int(rr.size.x / 14) + int(rr.size.y / 14):
			var p := rr.position + Vector2(i * 14, 0)
			c.draw_line(p, p + Vector2(-rr.size.y, rr.size.y), Color(1, 1, 1, 0.12), 2.0)
		c.draw_rect(rr, Color(0.25, 0.22, 0.2), false, 3.0)
		var lines := Hud.wrap(font(true), str(z.name), 14, rr.size.x - 10)
		for i in lines.size():
			var y := rr.position.y + rr.size.y * 0.5 + 6 + (i - (lines.size() - 1) * 0.5) * 17
			c.draw_string(font(true), Vector2(rr.position.x, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 14, Color(0.15, 0.12, 0.1))
	c.draw_rect(Rect2(to.call(-hx, -hz), Vector2(hx * 2, hz * 2) * k), Color(0.2, 0.2, 0.24), false, 4.0)
	# The door and a "you are here" for the bar.
	var door: Vector2 = to.call(World.DOOR_X, hz)
	c.draw_rect(Rect2(door - Vector2(World.DOOR_W * 0.5 * k, 3), Vector2(World.DOOR_W * k, 6)), Color.WHITE)
	c.draw_string(font(true), door + Vector2(-40, 26), "Entrée", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color(0.3, 0.3, 0.33))
	var bar: Vector2 = to.call(World.BAR_START.x, World.BAR_START.z)
	c.draw_circle(bar, 9, Color(0.9, 0.3, 0.2))
	c.draw_string(font(true), bar + Vector2(14, 6), "Le zinc", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.15, 0.3, 0.15))


# ---------------------------------------------------------------- notifications

func _on_message(m: Dictionary) -> void:
	if app == "thread" and thread == m.from and phone and phone.opened:
		m.read = true
		open_app("thread")
		return
	if phone and phone.opened:
		show_banner(m)
		_refresh_soon()


func show_banner(m: Dictionary) -> void:
	for c in _banner.get_children():
		c.queue_free()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", flat(Color(0.97, 0.97, 0.98, 0.97), 22, 14))
	p.custom_minimum_size = Vector2(W - 24, 0)
	_banner.add_child(p)
	_banner.position = Vector2(12, -120)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var ic := Painter.new(func(c: Control) -> void: draw_icon(c, "sms", Rect2(0, 0, 40, 40), Color(0.2, 0.78, 0.35)))
	ic.custom_minimum_size = Vector2(40, 40)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(lbl(m.from, 18, Color(0.1, 0.1, 0.12), true))
	var t := lbl(m.text, 16, Color(0.3, 0.3, 0.33), false, true)
	t.custom_minimum_size = Vector2(W - 110, 0)
	v.add_child(t)
	_banner_t = 3.6
	_banner.visible = true

# ---------------------------------------------------------------- Compta

const INK := Color(0.1, 0.1, 0.12)
const GREY := Color(0.45, 0.45, 0.48)
const PLUS := Color(0.1, 0.55, 0.3)
const MINUS := Color(0.8, 0.25, 0.2)


## One line of figures: what, how much.
func _kv(card: Control, what: String, value: String, col := INK, bold := true) -> void:
	var h := _row(card)
	var a := lbl(what, 18, Color(0.35, 0.35, 0.38))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(lbl(value, 19, col, bold))


static func _money(n: int, sign := false) -> String:
	return ("+" if sign and n > 0 else ("-" if n < 0 else "")) + Game.fmt(absi(n))


## The bar's numbers: tonight as it goes, each beer, what was asked for and not on tap, how
## drunk the room got, what went wrong, last night's result and the nights before.
func _compta() -> void:
	var v := _frame("Compta", Color(0.32, 0.22, 0.55), Color.WHITE, "Les chiffres de ton bar")
	var t: Dictionary = Game.tonight
	var dt := Game.drink_totals()
	# --- tonight, live
	var s := _card(v)
	s.add_child(lbl("Ce soir · jour %d (en direct)" % Game.day, 19, INK, true))
	_kv(s, "Bière vendue (dans la caisse du zinc)", _money(dt.ca), PLUS)
	_kv(s, "Coût des fûts tirés", _money(-dt.cost), MINUS)
	_kv(s, "Marge sur la bière", _money(dt.marge, true), PLUS if dt.marge >= 0 else MINUS)
	_kv(s, "Bière perdue (débordée, renversée)", _money(-dt.loss), MINUS if dt.loss > 0 else GREY)
	_kv(s, "Argent encaissé", _money(int(t.income)), PLUS)
	_kv(s, "Clients · verres servis", "%d · %d" % [int(t.clients), int(t.served)])
	_kv(s, "Refus de service · servis trop ivres", "%d · %d" % [int(t.get("refus", 0)), int(t.get("servi_ivre", 0))], MINUS if int(t.get("servi_ivre", 0)) > 0 else INK)
	# --- each beer
	v.add_child(lbl("Par bière, ce soir", 19, INK, true))
	var beers := []
	for d in Catalog.DRINKS:
		if int(t.ventes.get(d, 0)) > 0 or float(t.tires.get(d, 0.0)) > 0.0:
			beers.append(d)
	var bc := _card(v)
	if beers.is_empty():
		bc.add_child(lbl("Rien de vendu pour l'instant.", 18, GREY))
	else:
		beers.sort_custom(func(a: String, b: String) -> bool: return int(t.ca.get(a, 0)) > int(t.ca.get(b, 0)))
		var top := 1
		for d in beers:
			top = maxi(top, int(t.ca.get(d, 0)))
		var chart := Painter.new(func(c: Control) -> void:
			var y := 0.0
			for d in beers:
				var dd: Dictionary = Catalog.DRINKS[d]
				var ca := int(t.ca.get(d, 0))
				var cost := float(t.tires.get(d, 0.0)) * Game.demi_cost(d)
				var logo := load(dd.logo) as Texture2D
				if logo:
					c.draw_texture_rect(logo, Rect2(0, y, 34, 34), false)
				c.draw_string(font(true), Vector2(42, y + 15), dd.marque, HORIZONTAL_ALIGNMENT_LEFT, 160, 15, INK)
				c.draw_string(font(), Vector2(42, y + 32), "%d verres · %d demis tirés" % [int(t.ventes.get(d, 0)), roundi(float(t.tires.get(d, 0.0)))], HORIZONTAL_ALIGNMENT_LEFT, 200, 13, GREY)
				var x0 := 250.0
				var w := c.size.x - x0 - 70.0
				c.draw_style_box(flat(Color(0, 0, 0, 0.06), 5, 0), Rect2(x0, y + 6, w, 22))
				c.draw_style_box(flat(dd.color.darkened(0.1), 5, 0), Rect2(x0, y + 6, maxf(4.0, w * ca / top), 22))
				var cw := w * minf(cost / maxf(1.0, top), 1.0)
				c.draw_rect(Rect2(x0, y + 24, cw, 4), MINUS)
				c.draw_string(font(true), Vector2(c.size.x - 64, y + 23), Game.fmt(ca), HORIZONTAL_ALIGNMENT_RIGHT, 64, 16, PLUS if ca >= cost else MINUS)
				y += 42.0)
		chart.custom_minimum_size = Vector2(0, 42 * beers.size())
		bc.add_child(chart)
		bc.add_child(lbl("Barre : ce qu'elle a rapporté · trait rouge : ce qu'ont coûté ses demis.", 14, GREY, false, true))
	# --- what was asked for and not on tap
	if not t.demande.is_empty():
		v.add_child(lbl("Demandé, mais pas au robinet", 19, INK, true))
		var dc := _card(v)
		var ds: Array = t.demande.keys()
		ds.sort_custom(func(a: String, b: String) -> bool: return int(t.demande[a]) > int(t.demande[b]))
		for d in ds:
			_kv(dc, Catalog.DRINKS[d].marque if Catalog.DRINKS.has(d) else d, "%d fois" % int(t.demande[d]), Color(0.75, 0.45, 0.05))
		dc.add_child(lbl("Ces clients ont pris autre chose en râlant. Un fût de plus à la carte ?", 14, GREY, false, true))
	# --- how drunk the room is
	v.add_child(lbl("Ivresse de la salle", 19, INK, true))
	var ic := _card(v)
	var samples: Array = t.ivresse
	if samples.size() < 2:
		ic.add_child(lbl("Pas encore assez de recul : une mesure par heure d'ouverture.", 16, GREY, false, true))
	else:
		var curve := Painter.new(func(c: Control) -> void:
			var r := Rect2(30, 6, c.size.x - 40, c.size.y - 30)
			c.draw_rect(r, Color(0, 0, 0, 0.03))
			for lv in [0.25, 0.5, 0.75, 1.0]:
				var yy: float = r.end.y - r.size.y * lv
				c.draw_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(0, 0, 0, 0.08), 1.0)
				c.draw_string(font(), Vector2(0, yy + 5), "%d" % roundi(lv * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GREY)
			var danger := r.end.y - r.size.y * 0.75
			c.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, danger - r.position.y), Color(0.9, 0.2, 0.2, 0.07))
			var pts := PackedVector2Array()
			for i in samples.size():
				var x := r.position.x + r.size.x * i / float(samples.size() - 1)
				pts.append(Vector2(x, r.end.y - r.size.y * clampf(float(samples[i].moy), 0.0, 1.0)))
				c.draw_string(font(), Vector2(x - 10, c.size.y - 4), "%dh" % int(samples[i].h), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GREY)
				if int(samples[i].ivres) > 0:
					c.draw_circle(pts[i], 5.0 + 1.5 * int(samples[i].ivres), Color(0.9, 0.2, 0.2, 0.5))
			c.draw_polyline(pts, Color(0.55, 0.3, 0.85), 3.0, true))
		curve.custom_minimum_size = Vector2(0, 170)
		ic.add_child(curve)
		ic.add_child(lbl("Ivresse moyenne des clients ; les ronds rouges : combien sont au-delà de 75 %.", 14, GREY, false, true))
	# --- what went wrong
	var inc: Array = t.incidents
	v.add_child(lbl("Incidents (%d)" % inc.size(), 19, INK, true))
	var nc := _card(v)
	if inc.is_empty():
		nc.add_child(lbl("Rien à signaler.", 18, GREY))
	var counts := {}
	for e in inc:
		counts[e.kind] = int(counts.get(e.kind, 0)) + 1
	if not counts.is_empty():
		var parts := PackedStringArray()
		for k in counts:
			parts.append("%s ×%d" % [k, counts[k]])
		nc.add_child(lbl(" · ".join(parts), 16, MINUS, true, true))
	for e in inc.slice(maxi(0, inc.size() - 8)):
		_kv(nc, "%s · %s" % [e.t, e.who], str(e.kind), MINUS, false)
	# --- last night's result
	var ln: Dictionary = Game.last_night
	if not ln.is_empty():
		v.add_child(lbl("Résultat de la nuit dernière (jour %d)" % int(ln.get("day", Game.day - 1)), 19, INK, true))
		var rc := _card(v)
		var ldt := Game.drink_totals(ln)
		_kv(rc, "Argent encaissé", _money(int(ln.income)), PLUS)
		_kv(rc, "dont bière vendue", _money(ldt.ca), GREY, false)
		_kv(rc, "Achats (fûts, matériel, travaux)", _money(-int(ln.spent)), MINUS)
		_kv(rc, "Salaires", _money(-int(ln.get("salaries", 0))), MINUS)
		var ch: Dictionary = ln.get("charges", {})
		var fixed := 0
		for k in ch:
			_kv(rc, k, _money(-int(ch[k])), MINUS, false)
			fixed += int(ch[k])
		var res := int(ln.income) - int(ln.spent) - int(ln.get("salaries", 0)) - fixed
		_kv(rc, "Résultat", _money(res, true), PLUS if res >= 0 else MINUS)
	# --- the nights before
	var hist: Array = Game.history.slice(maxi(0, Game.history.size() - 14))
	v.add_child(lbl("Les dernières nuits", 19, INK, true))
	var hc := _card(v)
	if hist.size() < 2:
		hc.add_child(lbl("Les courbes apparaissent après deux nuits.", 16, GREY))
	else:
		var top := 1
		var low := 0
		var most := 1
		for n in hist:
			top = maxi(top, int(n.income))
			low = mini(low, int(n.result))
			most = maxi(most, int(n.clients))
		var graph := Painter.new(func(c: Control) -> void:
			var r := Rect2(44, 8, c.size.x - 54, c.size.y - 32)
			var span := float(top - low)
			var y_of := func(val: float) -> float: return r.end.y - r.size.y * (val - low) / span
			c.draw_line(Vector2(r.position.x, y_of.call(0.0)), Vector2(r.end.x, y_of.call(0.0)), Color(0, 0, 0, 0.25), 1.5)
			var bw := r.size.x / hist.size()
			var inc_pts := PackedVector2Array()
			var res_pts := PackedVector2Array()
			for i in hist.size():
				var n: Dictionary = hist[i]
				var x := r.position.x + bw * (i + 0.5)
				var ch_h := r.size.y * 0.35 * int(n.clients) / float(most)
				c.draw_rect(Rect2(x - bw * 0.3, r.end.y - ch_h, bw * 0.6, ch_h), Color(0.4, 0.6, 0.95, 0.25))
				inc_pts.append(Vector2(x, y_of.call(float(n.income))))
				res_pts.append(Vector2(x, y_of.call(float(n.result))))
				c.draw_string(font(), Vector2(x - 8, c.size.y - 6), "J%d" % int(n.day), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREY)
				if int(n.incidents) > 0:
					c.draw_circle(Vector2(x, r.position.y + 6), 3.0 + int(n.incidents), Color(0.9, 0.2, 0.2, 0.55))
			c.draw_polyline(inc_pts, PLUS, 3.0, true)
			c.draw_polyline(res_pts, Color(0.55, 0.3, 0.85), 3.0, true)
			c.draw_string(font(), Vector2(0, r.position.y + 10), Game.fmt(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREY)
			c.draw_string(font(), Vector2(0, y_of.call(0.0) + 4), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREY))
		graph.custom_minimum_size = Vector2(0, 200)
		hc.add_child(graph)
		hc.add_child(lbl("Vert : encaissé · violet : résultat · bleu : clients · rouge : incidents.", 14, GREY, false, true))
	# --- the fixed costs, so there is no surprise
	v.add_child(lbl("Charges de chaque nuit", 19, INK, true))
	var fc := _card(v)
	var now := Game.charges(_machines())
	for k in now:
		_kv(fc, k, _money(-int(now[k])), MINUS, false)
	fc.add_child(lbl("Prélevées à la fermeture. Le loyer monte avec chaque zone ouverte, l'électricité avec chaque machine, l'assurance avec chaque incident de la nuit.", 14, GREY, false, true))


func _machines() -> int:
	var w: World = phone.hud.world if phone and phone.hud else null
	return int(w.night_metrics().get("machines", 0)) if w else 0


# ---------------------------------------------------------------- AppStore

## Apps paid with the bar's money: bought once, on the home screen for good.
func _store() -> void:
	var v := _frame("AppStore", STORE_BLUE, Color.WHITE, "Payé avec la caisse du bar")
	v.add_child(lbl("Les applis de base (Matériel, Boissons…) sont offertes. Celles-ci, faut les mériter.", 17, Color(0.35, 0.35, 0.4), false, true))
	for a in Apps.STORE:
		var card := _card(v)
		var h := _row(card)
		var id: String = a.id
		var col: Color = a.col
		var ic := Painter.new(func(c: Control) -> void: draw_icon(c, id, Rect2(Vector2(2, 2), Vector2(74, 74)), col))
		ic.custom_minimum_size = Vector2(78, 78)
		h.add_child(ic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(lbl(a.name, 20, INK, true, true))
		info.add_child(lbl("« %s »" % a.pitch, 16, Color(0.4, 0.4, 0.45), false, true))
		card.add_child(lbl(a.desc, 17, Color(0.2, 0.2, 0.24), false, true))
		var b: Button
		if a.get("soon", false):
			b = pill("Bientôt · %s" % Game.fmt(int(a.price)), Color(0.8, 0.8, 0.82), Color(0.3, 0.3, 0.33))
			b.disabled = true
		elif Game.has_app(id):
			b = pill("Ouvrir", Color(0.9, 0.93, 1.0), STORE_BLUE)
			b.pressed.connect(open_app.bind(id))
		else:
			b = pill("Acheter · %s" % Game.fmt(int(a.price)), STORE_BLUE)
			b.disabled = Game.money < int(a.price)
			if b.disabled:
				b.text = "Il te manque %s" % Game.fmt(int(a.price) - Game.money)
			b.pressed.connect(buy_app.bind(id))
		card.add_child(b)


func buy_app(id: String) -> void:
	if not Game.buy_app(id):
		return
	Sfx.play("buy")
	var a := Apps.get_app(id)
	Game.notify("AppStore", "« %s » installée sur ton écran d'accueil. Merci pour ton achat, on n'en doutait pas." % a.name)
	open_app("store")


## Météo du Zinc: tonight's affluence and the next two nights'.
func _meteo() -> void:
	var v := _frame("Météo du Zinc", Color(0.2, 0.6, 0.95), Color.WHITE, "Affluence prévue, fiable à 90 %")
	var names := ["Ce soir", "Demain", "Après-demain"]
	for i in mini(3, Game.forecast.size()):
		var f := float(Game.forecast[i])
		var card := _card(v)
		var h := _row(card)
		var t := lbl("%s · jour %d" % [names[i], Game.day + i], 20, INK, true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		var good := f >= 1.1
		h.add_child(lbl("%d %%" % int(round(f * 100.0)), 22, UiTheme.GOOD if good else (UiTheme.BAD if f < 0.9 else INK), true))
		var bar := Painter.new(func(c: Control) -> void:
			var r := Rect2(Vector2.ZERO, c.size)
			c.draw_style_box(flat(Color(0.9, 0.92, 0.95), 8, 0), r)
			c.draw_style_box(flat(Color(0.2, 0.6, 0.95), 8, 0), Rect2(r.position, Vector2(r.size.x * clampf((f - 0.6) / 0.8, 0.05, 1.0), r.size.y))))
		bar.custom_minimum_size = Vector2(0, 16)
		card.add_child(bar)
		card.add_child(lbl(Apps.affluence_text(f), 18, Color(0.3, 0.3, 0.35), true))
	v.add_child(lbl("100 % = un soir normal. Au-dessus : plus de clients qui poussent la porte (prévois fûts, canettes et verres). En dessous : pas la peine de racheter tout le Carrefourre.", 17, Color(0.35, 0.35, 0.4), false, true))


## Coursier Express: what is on the road and until when it rides.
func _express() -> void:
	var v := _frame("Coursier Express", Color(0.9, 0.2, 0.25), Color.WHITE, "Livré en 30 min, jusqu'à 23 h")
	var card := _card(v)
	if Game.express_ok():
		card.add_child(lbl("Le coursier est dispo : tes commandes Matériel et Boissons partent en scooter (%s le trajet)." % Game.fmt(Apps.EXPRESS_FEE), 18, INK, false, true))
	else:
		card.add_child(lbl("Après 23 h, le coursier dort. Tes commandes arrivent demain à 16 h, comme tout le monde.", 18, INK, false, true))
	v.add_child(lbl("EN ROUTE", 16, Color(0.45, 0.45, 0.5), true))
	if Game.express.is_empty():
		v.add_child(lbl("Rien sur la route. Le scooter chauffe.", 17, Color(0.4, 0.4, 0.45)))
	for e in Game.express:
		var c2 := _card(v)
		_kv(c2, Catalog.item(e.id).get("name", e.id), "%d min" % int(ceil(maxf(0.0, float(e.at) - Game.minutes))))


## Livret Pote: the rate and what it already paid.
func _livret() -> void:
	var v := _frame("Livret Pote", Color(0.15, 0.55, 0.3), Color.WHITE, "Ton argent dort, mais il bosse")
	var card := _card(v)
	_kv(card, "Taux", "1 % par nuit")
	_kv(card, "Plafond", "%s par nuit" % Game.fmt(Apps.LIVRET_MAX))
	var next := mini(Apps.LIVRET_MAX, int(floor(maxf(0.0, Game.money) * Apps.LIVRET_RATE)))
	_kv(card, "Cette nuit (estimé)", "+" + Game.fmt(next), UiTheme.GOOD)
	_kv(card, "Gagné depuis le début", Game.fmt(Game.livret_total), UiTheme.GOOD)
	v.add_child(lbl("Les intérêts tombent à la fermeture, sur ce qu'il reste après les salaires et les charges. Garde un peu de trésorerie : c'est payé pour ça.", 17, Color(0.35, 0.35, 0.4), false, true))


## Alerte Rupture: what it watches, and how it stands right now.
func _alerte() -> void:
	var v := _frame("Alerte Rupture", Color(0.95, 0.55, 0.1), Color.WHITE, "Surveille pendant le service")
	var card := _card(v)
	for i in Game.taps.size():
		var d := Bar.drink_of(i)
		var left := Bar.tap_left(i)
		var txt := "pas de fût" if left < 0.0 else "%d demis" % int(left)
		_kv(card, "Robinet %d%s" % [i + 1, " · " + Catalog.DRINKS[d].marque if d != "" else ""], txt, UiTheme.BAD if left >= 0.0 and left < 6.0 else INK)
	_kv(card, "Canettes au frigo", str(Game.cans_total()), UiTheme.BAD if Game.cans_total() <= 3 else INK)
	_kv(card, "Verres propres", "%d / %d" % [Game.glasses_clean, Game.glasses_total], UiTheme.BAD if Game.glasses_clean <= 1 else INK)
	v.add_child(lbl("Un SMS quand un fût passe sous 6 demis, quand le frigo tombe à 3 canettes ou quand il ne reste qu'un verre propre. Une fois par problème, promis, on n'est pas ta mère.", 17, Color(0.35, 0.35, 0.4), false, true))
