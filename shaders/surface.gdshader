shader_type spatial;

// Stylized world-space surfaces for walls, floors and roofs: clean procedural bricks,
// tiles, planks and sheet metal in flat colours, with soft bevels at the joints.
// Patterns follow the world, so they line up across separate boxes.

uniform int pattern = 0; // 0 flat, 1 bricks, 2 checker tiles, 3 planks, 4 corrugated, 5 slabs,
                         // 6 stripes, 7 flower wallpaper, 8 stained (damp, dirty) render
uniform vec3 col_a : source_color = vec3(0.8);
uniform vec3 col_b : source_color = vec3(0.6);
uniform vec3 col_j : source_color = vec3(0.4);
uniform vec2 cell = vec2(0.5, 0.2);
uniform float joint = 0.012;
uniform float vary = 0.06;
uniform float bump = 1.0;
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float base_ao = 0.12;
uniform float level_h = 3.4;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Distance (m) to the nearest joint of a running-bond grid, and the cell id.
vec3 grid(vec2 uv, vec2 c, float offset_rows, float rand_rows) {
	float row = floor(uv.y / c.y);
	float sh = offset_rows * 0.5 * mod(row, 2.0) + rand_rows * hash(vec2(row, 7.0));
	float x = uv.x / c.x + sh;
	vec2 id = vec2(floor(x), row);
	vec2 f = vec2(fract(x) * c.x, fract(uv.y / c.y) * c.y);
	float e = min(min(f.x, c.x - f.x), min(f.y, c.y - f.y));
	return vec3(e, hash(id), id.x + id.y);
}

void fragment() {
	vec3 an = abs(wnrm);
	bool flat_face = an.y >= an.x && an.y >= an.z;
	vec2 uv;
	if (flat_face) {
		uv = wpos.xz;
	} else if (an.x >= an.z) {
		uv = vec2(wpos.z, wpos.y);
	} else {
		uv = vec2(wpos.x, wpos.y);
	}
	vec3 col = col_a;
	float h = 0.0;
	if (pattern == 1 || pattern == 3 || pattern == 5) {
		vec3 g = pattern == 1 ? grid(uv, cell, 1.0, 0.0) : (pattern == 3 ? grid(uv, cell, 0.0, 1.0) : grid(uv, cell, 0.0, 0.0));
		float m = smoothstep(joint, joint + 0.006, g.x);
		vec3 base = mix(col_a, col_b, g.y) * (1.0 + vary * (hash(vec2(g.z, g.y)) - 0.5) * 2.0);
		if (pattern == 3) {
			base *= 0.96 + 0.04 * sin(uv.x * 9.0 + g.y * 20.0 + sin(uv.y * 31.0));
		}
		col = mix(col_j, base, m);
		h = smoothstep(joint, joint + 0.03, g.x) * 0.02;
	} else if (pattern == 2) {
		vec2 id = floor(uv / cell);
		vec2 f = fract(uv / cell) * cell;
		float e = min(min(f.x, cell.x - f.x), min(f.y, cell.y - f.y));
		float chk = mod(id.x + id.y, 2.0);
		vec3 base = mix(col_a, col_b, chk) * (1.0 + vary * (hash(id) - 0.5) * 2.0);
		col = mix(col_j, base, smoothstep(joint, joint + 0.004, e));
		h = smoothstep(joint, joint + 0.02, e) * 0.01;
	} else if (pattern == 6) {
		// Wallpaper stripes: alternating bands with a thin line between them.
		float x = uv.x / cell.x;
		float band = mod(floor(x), 2.0);
		float e = min(fract(x), 1.0 - fract(x)) * cell.x;
		col = mix(col_a, col_b, band);
		col = mix(col_j, col, smoothstep(joint, joint + 0.004, e));
	} else if (pattern == 7) {
		// Flower wallpaper: little four-petal flowers on a half-drop grid.
		vec2 c = cell;
		float row = floor(uv.y / c.y);
		vec2 p = vec2(uv.x / c.x + 0.5 * mod(row, 2.0), uv.y / c.y);
		vec2 f = (fract(p) - 0.5) * c;
		float r = min(c.x, c.y);
		float petals = 1.0;
		for (int k = 0; k < 4; k++) {
			float a = float(k) * 1.5708 + 0.785;
			petals = min(petals, length(f - vec2(cos(a), sin(a)) * r * 0.16) - r * 0.13);
		}
		col = col_a;
		col = mix(col_b, col, smoothstep(-0.003, 0.003, petals));
		col = mix(col_j, col, smoothstep(r * 0.07, r * 0.07 + 0.006, length(f)));
	} else if (pattern == 8) {
		// Tired surface: damp blotches, grime near the floor, a few scuffs.
		float n = vnoise(uv * 0.45) * 0.6 + vnoise(uv * 1.7) * 0.3 + vnoise(uv * 6.0) * 0.1;
		col = mix(col_a, col_b, smoothstep(0.45, 0.75, n));
		if (!flat_face) {
			col = mix(col_j, col, smoothstep(0.0, 0.9 + vnoise(vec2(uv.x * 0.8, 3.0)) * 0.7, wpos.y));
		} else {
			col = mix(col, col_j, smoothstep(0.62, 0.8, vnoise(uv * 0.9 + 7.0)) * 0.6);
		}
		h = n * 0.01;
	} else if (pattern == 4) {
		float w = flat_face ? uv.x : uv.x;
		float s = sin(w * 6.2831853 / cell.x);
		col = col_a * (0.9 + 0.1 * s);
		h = s * 0.012;
	}
	if (!flat_face) {
		float yy = mod(wpos.y + 0.02, level_h);
		col *= mix(1.0 - base_ao, 1.0, smoothstep(0.0, 0.5, yy));
	}
	// Soft bevel from the pattern height, through screen-space derivatives.
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (hx * r1 + hy * r2) * bump;
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
