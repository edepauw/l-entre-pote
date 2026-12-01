shader_type spatial;

// A model's texture with a box cut out of it (model space): used to remove the claw
// baked into the claw machine model so a moving one can take its place.
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 cut_min;
uniform vec3 cut_max;
varying vec3 mpos;

void vertex() {
	mpos = VERTEX;
}

void fragment() {
	if (all(greaterThan(mpos, cut_min)) && all(lessThan(mpos, cut_max))) {
		discard;
	}
	ALBEDO = texture(tex, UV).rgb * tint.rgb;
	ROUGHNESS = 0.6;
}
