shader_type spatial;

// Hallenboden: Beton mit Fugen, Flecken, glänzenden Stellen und aufgemalten Markierungen.

uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_c : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_n2 : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float detail = 0.0;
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
	vec3 col = base_color * (0.78 + 0.34 * n1) * (0.92 + 0.16 * n2);

	// Plattenfugen
	vec2 cell = p / joint_size;
	vec2 d = abs(fract(cell + 0.5) - 0.5) * joint_size;
	float jd = min(d.x, d.y);
	float joint = 1.0 - smoothstep(joint_width, joint_width + 0.03, jd);
	col *= 1.0 - joint * 0.6;

	// glatte, glänzende Stellen (Reifenabrieb, Politur)
	float rough = mix(0.9, 0.4, smoothstep(0.42, 0.78, n1 * 0.7 + n2 * 0.5));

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

	vec3 nm = texture(noise_n, p * 0.45).rgb;
	// Hoch/Ultra: Risse, Ölflecken, feines Korn und zweite Normalmap
	if (detail > 0.5) {
		float c = texture(noise_c, p * 0.045).r;
		float patch = smoothstep(0.52, 0.72, texture(noise_a, p * 0.035 + vec2(9.1, 4.4)).r);
		float crack = (1.0 - smoothstep(0.003, 0.018, c)) * patch;
		col *= 1.0 - crack * 0.4;
		rough = mix(rough, 0.95, crack);
		float oil = smoothstep(0.64, 0.78, texture(noise_a, p * 0.06 + vec2(5.3, 1.7)).r);
		col *= 1.0 - oil * 0.3;
		rough = mix(rough, 0.18, oil * 0.85);
		float fine = texture(noise_b, p * 0.9).r;
		col *= 0.94 + 0.12 * fine;
		// Zuschlagkörner: sehr feines, scharfes Korn
		float g1 = texture(noise_b, p * 6.0).r;
		float g2 = texture(noise_b, p * 21.0).r;
		col *= 0.86 + 0.16 * g1 + 0.12 * g2;
		vec3 n2 = texture(noise_n2, p * 2.6).rgb;
		nm = normalize((nm * 2.0 - 1.0) + (n2 * 2.0 - 1.0) * (0.7 * min(detail, 2.0))) * 0.5 + 0.5;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.35 + 0.22 * min(detail, 2.5);
}
