class_name UiTheme
extends RefCounted

const INK := Color(0.09, 0.1, 0.12, 0.93)
const INK_SOFT := Color(0.16, 0.17, 0.2, 0.95)
const CREAM := Color(0.98, 0.95, 0.88)
const MUTED := Color(0.72, 0.7, 0.66)
const ACCENT := Color(1.0, 0.55, 0.24)
const GOOD := Color(0.45, 0.9, 0.55)
const BAD := Color(1.0, 0.42, 0.38)
const GOLD := Color(1.0, 0.82, 0.35)
const BLUE := Color(0.45, 0.65, 1.0)

static var _theme: Theme
static var _display: SystemFont
static var _body: SystemFont


static func display_font() -> SystemFont:
	if _display == null:
		_display = SystemFont.new()
		# A plain bold, never a condensed black face: it has to stay readable small.
		_display.font_names = PackedStringArray(["Segoe UI", "Arial", "Sans-Serif"])
		_display.font_weight = 700
	return _display


static func body_font() -> SystemFont:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Segoe UI", "Arial", "Sans-Serif"])
		_body.font_weight = 400
	return _body


static func box(bg: Color, radius := 14, border := Color(0, 0, 0, 0), bw := 0, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	s.anti_aliasing = true
	return s


static func get_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 20
	t.set_color("font_color", "Label", CREAM)
	t.set_stylebox("panel", "Panel", box(INK, 18))
	t.set_stylebox("panel", "PanelContainer", box(INK, 18))
	t.set_stylebox("normal", "Button", box(Color(0.22, 0.23, 0.27), 10, Color(1, 1, 1, 0.06), 1, 16))
	t.set_stylebox("hover", "Button", box(ACCENT.darkened(0.1), 10, ACCENT.lightened(0.2), 2, 16))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(0.35), 10, ACCENT, 2, 16))
	t.set_stylebox("disabled", "Button", box(Color(0.16, 0.16, 0.18, 0.9), 10, Color(1, 1, 1, 0.03), 1, 16))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 10, GOLD, 2, 16))
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.53, 0.5))
	t.set_font_size("font_size", "Button", 20)
	var bg := box(Color(0.2, 0.2, 0.23), 6, Color(0, 0, 0, 0), 0, 0)
	bg.content_margin_top = 0
	bg.content_margin_bottom = 0
	var fill := box(ACCENT, 6, Color(0, 0, 0, 0), 0, 0)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_stylebox("slider", "HSlider", box(Color(0.25, 0.25, 0.28), 4, Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 4, Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT.lightened(0.2), 4, Color(0, 0, 0, 0), 0, 3))
	var sb := box(Color(1, 1, 1, 0.08), 6, Color(0, 0, 0, 0), 0, 0)
	t.set_stylebox("scroll", "VScrollBar", sb)
	t.set_stylebox("grabber", "VScrollBar", box(Color(1, 1, 1, 0.3), 6, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT, 6, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(ACCENT, 6, Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("panel", "TooltipPanel", box(INK, 8))
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_color("font_color", "CheckBox", CREAM)
	_theme = t
	return t


static func label(text: String, size := 20, col := CREAM, display := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if display:
		l.add_theme_font_override("font", display_font())
	return l


static func shadowed(l: Label, size := 3) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", size)
	l.add_theme_constant_override("shadow_outline_size", size)
	return l
