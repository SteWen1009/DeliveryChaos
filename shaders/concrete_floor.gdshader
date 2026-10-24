shader_type spatial;

// Hallenboden: Beton mit Fugen, Flecken, glänzenden Stellen und aufgemalten Markierungen.

uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_c : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_n2 : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float detail = 0.0;
uniform float gloss_oil = 0.18;
uniform float gloss_floor = 0.32;  // Rauheit der polierten Stellen (mit SDFGI höher, sonst spiegelt der Himmel zu stark)
uniform sampler2D tex_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_rough : hint_roughness_gray, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 tile_m = vec2(1.1, 0.55);
uniform vec3 base_color : source_color = vec3(0.36, 0.365, 0.372);
uniform float joint_size = 6.0;
uniform float joint_width = 0.035;
uniform vec4 paint_rects[64];
uniform vec4 paint_colors[64];
uniform int paint_count = 0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(noise_a, p * 0.02).r;
	float n2 = texture(noise_b, p * 0.3).r;
	float n3 = texture(noise_b, p * 1.7).r;

	// Foto-Beton (ambientCG Concrete034, CC0): zweite, größere und gedrehte Lage gegen sichtbares Kacheln
	vec2 uv1 = p / tile_m;
	vec2 uv2 = vec2(0.8 * p.x + 0.6 * p.y, -0.6 * p.x + 0.8 * p.y) / (tile_m * 3.3) + vec2(0.37, 0.11);
	float mk = smoothstep(0.3, 0.7, texture(noise_a, p * 0.05 + vec2(2.7, 8.1)).r);
	vec3 tc = mix(texture(tex_color, uv1).rgb, texture(tex_color, uv2).rgb, mk);
	vec3 col = tc * 0.4 * (0.85 + 0.3 * n1);

	// Plattenfugen
	vec2 cell = p / joint_size;
	vec2 d = abs(fract(cell + 0.5) - 0.5) * joint_size;
	float jd = min(d.x, d.y);
	float joint = 1.0 - smoothstep(joint_width, joint_width + 0.03, jd);
	col *= 1.0 - joint * 0.6;

	// glatte, glänzende Stellen (Reifenabrieb, Politur) auf dem matten Foto-Beton
	float tr = mix(texture(tex_rough, uv1).r, texture(tex_rough, uv2).r, mk);
	float polish = smoothstep(0.42, 0.78, n1 * 0.7 + n2 * 0.5);
	float rough = mix(clamp(tr, 0.45, 1.0), gloss_floor, polish * 0.75);

	// Farbmarkierungen
	for (int i = 0; i < 64; i++) {
		if (i >= paint_count) {
			break;
		}
		vec4 r = paint_rects[i];
		if (p.x > r.x && p.x < r.z && p.y > r.y && p.y < r.w) {
			float wear = 0.74 + 0.26 * n3;
			col = mix(col, paint_colors[i].rgb, wear * paint_colors[i].a);
			rough = mix(rough, 0.55, 0.8);
		}
	}

	vec3 nm1 = texture(tex_normal, uv1).rgb * 2.0 - 1.0;
	vec3 nm2 = texture(tex_normal, uv2).rgb * 2.0 - 1.0;
	vec3 nm = normalize(mix(nm1, nm2, mk)) * 0.5 + 0.5;
	// Ölflecken
	float oil = smoothstep(0.64, 0.78, texture(noise_a, p * 0.06 + vec2(5.3, 1.7)).r) * step(0.5, detail);
	col *= 1.0 - oil * 0.3;
	rough = mix(rough, gloss_oil, oil * 0.85);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.0;
}
