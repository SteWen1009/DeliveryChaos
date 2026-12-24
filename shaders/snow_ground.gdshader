shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Winterboden: Pulverschnee, festgefahrener Schnee, freigeschaufeltes Pflaster und blankes Eis.
// Eckfarben: R = festgefahren, G = Eis, B = Pflaster. Alles in Weltkoordinaten.

uniform sampler2D s_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D s_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D k_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D k_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool simple = false;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 unpack(vec3 n, float s) {
	n.xy = (n.xy * 2.0 - 1.0) * s;
	n.z = sqrt(max(0.0, 1.0 - dot(n.xy, n.xy)));
	return n;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Abstand zur nächsten Zellgrenze (Sprünge im Eis)
float cracks(vec2 p) {
	vec2 c = floor(p);
	vec2 f = p - c;
	vec2 best = vec2(0.0);
	float d = 9.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 o = vec2(float(i), float(j));
		vec2 r = o + hash2(c + o) - f;
		if (dot(r, r) < d) { d = dot(r, r); best = r; }
	}
	float e = 9.0;
	for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
		vec2 o = vec2(float(i), float(j));
		vec2 r = o + hash2(c + o) - f;
		if (dot(r - best, r - best) > 0.0001) e = min(e, dot(0.5 * (best + r), normalize(r - best)));
	}
	return e;
}

void fragment() {
	vec2 p = wp.xz;
	vec4 n0 = texture(noise, p / 53.0);
	vec4 n1 = texture(noise, p.yx / 19.0 + 0.37);
	vec4 n2 = texture(noise, p / 5.3);
	vec4 n3 = texture(noise, p / 1.3);

	// --- Pulverschnee
	vec3 sc = texture(s_c, p * 0.24).rgb;
	vec3 sn = unpack(texture(s_n, p * 0.24).rgb, 1.0);
	if (!simple) {
		const mat2 R = mat2(vec2(0.7648, 0.6442), vec2(-0.6442, 0.7648));
		vec3 bn = unpack(texture(s_n, R * p * 0.15).rgb, 1.0);
		bn.xy = transpose(R) * bn.xy;
		sn = mix(sn, bn, smoothstep(0.4, 0.6, n1.g));
	}
	float l = dot(sc, vec3(0.33));
	vec3 col = vec3(0.735, 0.82, 0.93) * (0.86 + 0.22 * l + 0.10 * (n0.g - 0.5) + 0.08 * (n2.g - 0.5));
	float rough = 0.78;
	vec3 nrm = sn;

	// --- festgefahren: körnig, etwas dunkler, fester Glanz
	float pack = smoothstep(0.30, 0.70, COLOR.r + (n2.b - 0.5) * 0.45 + (n3.g - 0.5) * 0.25);
	if (pack > 0.01) {
	vec3 fc = texture(f_c, p * 0.33).rgb;
	vec3 fn = unpack(texture(f_n, p * 0.33).rgb, 0.75);
	float fl = dot(fc, vec3(0.33));
	vec3 pc = vec3(0.56, 0.635, 0.73) * (0.62 + 0.75 * fl) * (0.95 + 0.35 * (n2.g - 0.5));
	col = mix(col, pc, pack * 0.85);
	nrm = mix(nrm, fn, pack);
	rough = mix(rough, 0.52, pack);
	}

	// --- Pflaster schaut heraus: zuerst die Steinköpfe, in den Fugen bleibt Schnee
	if (COLOR.b > 0.01) {
		vec3 cc = texture(p_c, p * 0.42).rgb;
		vec3 cn = unpack(texture(p_n, p * 0.42).rgb, 1.0);
		vec3 cr = texture(p_r, p * 0.42).rgb;
		float stone = smoothstep(0.55, 0.85, cr.r);
		float show = smoothstep(0.42, 0.62, COLOR.b * 0.95 + (stone - 0.5) * 0.28 + (n2.g - 0.5) * 0.75 + (n3.b - 0.5) * 0.30);
		col = mix(col, cc * vec3(0.52, 0.55, 0.62), show);
		nrm = mix(nrm, cn, show);
		rough = mix(rough, 0.34 + 0.3 * n2.b, show);
	}

	// --- Eis: dunkel und glasig, mit Sprüngen, eingeschlossenen Blasen und verwehtem Schnee
	float ice = smoothstep(0.42, 0.58, COLOR.g + (n2.g - 0.5) * 0.22);
	if (ice > 0.002) {
		float c1 = cracks(p * 0.16 + (n1.rg - 0.5) * 0.35);
		float c2 = cracks(p * 0.55 + (n2.rg - 0.5) * 0.30 + 7.3);
		float wd = fwidth(p.x) + fwidth(p.y);
		float line = (1.0 - smoothstep(0.004, 0.012 + wd * 0.10, c1)) * 0.85 + (1.0 - smoothstep(0.004, 0.014 + wd * 0.25, c2)) * 0.35 * smoothstep(0.45, 0.6, n1.b);
		float halo = (1.0 - smoothstep(0.0, 0.09, c1)) * 0.22;
		vec3 ic = mix(vec3(0.045, 0.105, 0.135), vec3(0.16, 0.28, 0.33), smoothstep(0.35, 0.65, n1.g * 0.6 + n0.b * 0.4));
		ic += vec3(0.10, 0.13, 0.14) * smoothstep(0.62, 0.72, n3.g) * 0.5;
		ic = mix(ic, vec3(0.62, 0.72, 0.78), clamp(line + halo, 0.0, 0.8));
		float drift = smoothstep(0.52, 0.68, n0.g * 0.35 + n1.r * 0.40 + n2.g * 0.25);
		float dust = drift * 0.9 + smoothstep(0.55, 0.75, n3.b) * 0.10;
		ic = mix(ic, vec3(0.72, 0.77, 0.83), dust);
		col = mix(col, ic, ice);
		rough = mix(rough, mix(0.06 + 0.10 * n2.b, 0.7, max(dust, line * 0.5)), ice);
		nrm.xy *= mix(1.0, 0.06 + 0.4 * drift, ice);
	}
	vec3 g = normalize(vec3(nrm.x, 0.0, -nrm.y) + wn * max(nrm.z, 0.2));

	// --- steile Hänge: Fels unter dem Schnee
	float rk = smoothstep(0.36, 0.52, (1.0 - wn.y) + (n1.g - 0.5) * 0.25 + (n2.g - 0.5) * 0.12);
	if (rk > 0.003) {
		vec3 w = pow(abs(wn), vec3(4.0));
		w /= w.x + w.y + w.z;
		float s = 0.05;
		vec3 kc = texture(k_c, wp.zy * s).rgb * w.x + texture(k_c, wp.xy * s).rgb * w.z + texture(k_c, wp.xz * s).rgb * w.y;
		kc = mix(vec3(dot(kc, vec3(0.33))), kc, 0.25) * vec3(0.72, 0.78, 0.88);
		vec3 kx = unpack(texture(k_n, wp.zy * s).rgb, 1.3);
		vec3 kz = unpack(texture(k_n, wp.xy * s).rgb, 1.3);
		vec3 kn = vec3(wn.x, wn.y + kx.y, wn.z + kx.x) * (w.x + 0.5 * w.y) + vec3(wn.x + kz.x, wn.y + kz.y, wn.z) * (w.z + 0.5 * w.y);
		float ledge = smoothstep(0.45, 0.75, normalize(kn).y);  // auf Absätzen bleibt Schnee liegen
		rk *= 1.0 - ledge * 0.85;
		col = mix(col, kc, rk);
		rough = mix(rough, 0.9, rk);
		g = normalize(mix(g, normalize(kn), max(rk, 0.35 * (1.0 - ledge))));
	}

	// ferner Bergwald als dunkler, körniger Bewuchs
	float wood = (1.0 - COLOR.a) * smoothstep(0.36, 0.52, texture(noise, p / 9.0).g * 0.6 + n2.b * 0.5) * (1.0 - rk);
	col = mix(col, vec3(0.045, 0.062, 0.070) + 0.10 * smoothstep(0.55, 0.75, n3.g), wood * 0.9);

	NORMAL = normalize((VIEW_MATRIX * vec4(g, 0.0)).xyz);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.9));
	// Schneekristalle glitzern in der Nähe
	float near = 1.0 - smoothstep(3.0, 14.0, -VERTEX.z);
	if (near > 0.01 && !simple) {
		vec2 cell = floor(p * 90.0);
		vec2 r = hash2(cell);
		float tw = step(0.9965, r.x) * step(0.4, fract(r.y + dot(VIEW, vec3(7.0, 5.0, 3.0))));
		rough = mix(rough, 0.12, tw * near * (1.0 - ice));
	}
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.35, 0.55, ice);
	METALLIC = 0.0;
	SSS_STRENGTH = 0.0;
}
