class_name NeedBubble
extends Node3D

## A round thought bubble above a client's head: the icon of his most pressing need
## (beer, burger, toilets) over a gauge that fills from the bottom. Full means he goes home.

const SIZE := 0.46

static var _shader: Shader
static var _emoji: SystemFont

var _disc: MeshInstance3D
var _mat: ShaderMaterial
var _icon: Label3D
var _need := ""


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled, fog_disabled;
uniform float fill = 0.0;
uniform vec4 fill_col : source_color = vec4(1.0, 0.6, 0.2, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float aa = fwidth(d) * 1.5;
	float inner = 0.84;
	vec3 c = vec3(0.98, 0.95, 0.88);
	float level = 1.0 - UV.y;
	float wave = 0.025 * sin(UV.x * 18.0 + TIME * 3.0);
	if (level < fill * 1.0 + wave && fill > 0.0) {
		c = fill_col.rgb;
	}
	c = mix(c, vec3(0.13, 0.1, 0.1), smoothstep(inner - aa, inner, d));
	ALBEDO = c;
	ALPHA = 1.0 - smoothstep(1.0 - aa, 1.0, d);
}
"""
		_emoji = SystemFont.new()
		_emoji.font_names = PackedStringArray(["Segoe UI Emoji", "Noto Color Emoji", "Apple Color Emoji", "Sans-Serif"])
	_disc = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(SIZE, SIZE)
	_disc.mesh = q
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.render_priority = 10
	_disc.material_override = _mat
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)
	_icon = Label3D.new()
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.no_depth_test = true
	_icon.render_priority = 11
	_icon.font = _emoji
	_icon.font_size = 80
	_icon.outline_size = 0
	_icon.pixel_size = 0.0036
	add_child(_icon)
	visible = false


func need() -> String:
	return _need


## Shows `n` with its gauge (0..1); an empty need hides the bubble.
func show_need(n: String, gauge: float) -> void:
	_need = n
	visible = n != ""
	if n == "":
		return
	_icon.text = str(Catalog.NEEDS[n].icon)
	var g := clampf(gauge, 0.0, 1.0)
	_mat.set_shader_parameter("fill", g)
	var col := Color(0.55, 0.85, 0.4).lerp(Color(1.0, 0.65, 0.15), clampf(g * 2.0, 0.0, 1.0))
	col = col.lerp(Color(0.95, 0.22, 0.18), clampf(g * 2.0 - 1.0, 0.0, 1.0))
	_mat.set_shader_parameter("fill_col", col)
