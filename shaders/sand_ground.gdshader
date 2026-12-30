shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Wüstenboden und Felswände aus Fotoscans. Flaches ist Sand und Schotter, Steiles wird Fels (von drei Seiten projiziert).
// Eckfarben: R = festgefahrene Spur, G = Wasser (Bach), B = Geröll, 1 - A = Goldgehalt im Fels. Alles in Weltkoordinaten.
#include "res://shaders/gold.gdshaderinc"

uniform sampler2D s_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D s_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D s_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D d_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D d_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D k_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D k_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D f_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool simple = false;
uniform float cave = 1.0;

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

// Felswand: Farbe und Weltnormale aus zwei senkrechten Projektionen und einer von oben
void rock(sampler2D tc, sampler2D tn, float s, vec3 w, out vec3 col, out vec3 nor) {
	vec2 ux = wp.zy * s;
	vec2 uy = wp.xz * s;
	vec2 uz = wp.xy * s;
	col = vec3(0.0);
	nor = vec3(0.0);
	if (w.x > 0.0) {
		vec3 nx = unpack(texture(tn, ux).rgb, 1.4);
		col += texture(tc, ux).rgb * w.x;
		nor += vec3(wn.x, wn.y + nx.y, wn.z + nx.x) * w.x;
	}
	if (w.z > 0.0) {
		vec3 nz = unpack(texture(tn, uz).rgb, 1.4);
		col += texture(tc, uz).rgb * w.z;
		nor += vec3(wn.x + nz.x, wn.y + nz.y, wn.z) * w.z;
	}
	if (w.y > 0.0) {
		col += texture(tc, uy).rgb * w.y;
		vec3 ny = unpack(texture(tn, uy).rgb, 1.2);
		nor += vec3(wn.x + ny.x, wn.y, wn.z - ny.y) * w.y;
	}
}

void fragment() {
	vec2 p = wp.xz;
	vec4 n0 = texture(noise, p / 67.0);
	vec4 n1 = texture(noise, p.yx / 23.0 + 0.37);
	vec4 n2 = texture(noise, p / 6.1);
	vec4 n3 = texture(noise, p / 1.7);

	float water = smoothstep(0.50, 0.60, COLOR.g + (n2.g - 0.5) * 0.10);
	float rk = smoothstep(0.17, 0.30, 1.0 - wn.y + (n2.g - 0.5) * 0.10 + (n3.b - 0.5) * 0.05) * (1.0 - water);
	vec3 col = vec3(0.0);
	vec3 g = wn;
	float rough = 0.9;
	float metal = 0.0;
	if (rk < 0.997) {  // unter blankem Fels muss kein Sand gerechnet werden
	// --- Sand und Schotter
	vec2 ua = p * 0.27;
	const mat2 R = mat2(vec2(0.7648, 0.6442), vec2(-0.6442, 0.7648));
	vec2 ub = R * p * 0.19 + vec2(0.31, 0.77);
	float k = smoothstep(0.42, 0.58, n1.g);
	vec3 sc = texture(s_c, ua).rgb;
	vec3 sn = unpack(texture(s_n, ua).rgb, 1.0);
	float sr = texture(s_r, ua).g;
	if (!simple) {
		vec3 bn = unpack(texture(s_n, ub).rgb, 1.0);
		bn.xy = transpose(R) * bn.xy;
		sc = mix(sc, texture(s_c, ub).rgb, k);
		sn = mix(sn, bn, k);
	}
	vec3 dc = texture(d_c, p * 0.21).rgb;
	vec3 dn = unpack(texture(d_n, p * 0.21).rgb, 1.1);
	float gravel = smoothstep(0.42, 0.62, n0.g * 0.5 + n1.b * 0.3 + n2.g * 0.2 + COLOR.b * 0.5 + (dot(dc, vec3(0.33)) - 0.25) * 0.4);
	col = mix(sc * vec3(0.88, 0.80, 0.74), dc * vec3(1.0, 0.90, 0.78), gravel);
	vec3 nrm = mix(sn, dn, gravel);
	rough = mix(sr, 0.92, gravel);
	col *= 0.92 + 0.5 * (n0.r - 0.5) + 0.35 * (n2.g - 0.5) + 0.18 * (n3.b - 0.5);
	// Fahrspuren: glatter, heller, staubig
	float track = smoothstep(0.25, 0.75, COLOR.r + (n2.b - 0.5) * 0.5 + (n3.g - 0.5) * 0.25);
	col = mix(col, vec3(0.47, 0.32, 0.20) * (0.80 + 0.45 * n2.g), track * 0.40);
	nrm.xy *= 1.0 - 0.45 * track;

	// --- Bach: nasser Rand, darüber dünnes, fließendes Wasser
	float wet = smoothstep(0.12, 0.45, COLOR.g + (n2.g - 0.5) * 0.18);
	col *= mix(1.0, 0.46, wet);
	rough = mix(rough, 0.45, wet);
	if (water > 0.002) {
	vec3 w1 = unpack(texture(ripple, p * 0.42 + TIME * vec2(0.02, 0.16)).rgb, 1.0);
	vec3 w2 = unpack(texture(ripple, p.yx * 0.71 + TIME * vec2(0.11, -0.03)).rgb, 1.0);
	col = mix(col, col * vec3(0.55, 0.72, 0.68) + vec3(0.004, 0.012, 0.012), water);
	rough = mix(rough, 0.05, water);
	nrm = normalize(mix(nrm, vec3((w1.xy + w2.xy) * 0.10, 1.0), water));
	}
	if (wet > 0.05) {  // Goldstaub im Bachbett
		vec2 c = floor(p * 21.0);
		float h = gh(vec3(c, 3.0));
		float dust = step(0.90, h) * (1.0 - smoothstep(0.18, 0.34, length(fract(p * 21.0) - 0.5))) * smoothstep(0.45, 0.65, n2.b * 0.6 + n3.g * 0.4) * wet;
		col = mix(col, vec3(1.0, 0.64, 0.18), dust);
		metal = dust * 0.9;
		rough = mix(rough, 0.28, dust);
		nrm.xy += (vec2(fract(h * 71.0), fract(h * 37.0)) - 0.5) * 1.2 * dust;
	}
	g = normalize(vec3(nrm.x, 0.0, -nrm.y) + wn * nrm.z);
	}

	// --- Fels
	if (rk > 0.003) {
		vec3 w = pow(abs(wn), vec3(5.0));
		w /= w.x + w.y + w.z;
		w = max(w - 0.02, vec3(0.0));
		w /= w.x + w.y + w.z;
		vec3 c1;
		vec3 m1;
		rock(k_c, k_n, 0.115, w, c1, m1);
		if (!simple) {  // zweiter Fels in anderem Maßstab, wolkig gemischt, dazu feine Struktur
			vec3 c2;
			vec3 m2;
			rock(f_c, f_n, 0.23, w, c2, m2);
			float q = smoothstep(0.40, 0.62, texture(noise, vec2(wp.x + wp.z, wp.y * 2.2) / 31.0).g);
			c1 = mix(c1, c2 * vec3(1.18, 0.98, 0.80), q * 0.75);
			m1 = mix(m1, m2, 0.25 + 0.5 * q);
		}
		// Gesteinsschichten: Bänder, die sich leicht wellen
		float bandn = texture(noise, vec2((wp.x - wp.z) / 90.0, wp.y / 40.0)).r;
		float band = texture(noise, vec2(0.37, wp.y / 21.0 + bandn * 0.12)).g;
		c1 *= mix(vec3(0.78, 0.66, 0.60), vec3(1.42, 1.16, 0.92), smoothstep(0.36, 0.64, band));
		c1 = pow(c1, vec3(0.92)) * 1.12;
		// im Berg ist der Fels unverwittert: dunkler und grauer
		float deep = smoothstep(-25.5, -31.0, wp.x) * smoothstep(-15.0, -11.5, wp.z) * smoothstep(19.0, 13.5, wp.y) * cave;
		c1 = mix(c1, mix(vec3(dot(c1, vec3(0.35, 0.45, 0.20))), c1, 0.42) * vec3(0.62, 0.58, 0.56), deep);
		col = mix(col, c1, rk);
		rough = mix(rough, 0.9, rk);
		g = normalize(mix(g, normalize(m1), rk));
		float amount = 1.0 - COLOR.a;
		if (amount > 0.02) {
			vec3 v = gold_vein(wp, amount) * vec3(rk, rk, 1.0);
			col = mix(col, vec3(0.46, 0.40, 0.33) * (0.50 + 0.35 * v.z + 0.9 * dot(col, vec3(0.4))), v.y * 0.8);
			rough = mix(rough, 0.55, v.y);
			col = mix(col, vec3(1.0, 0.60, 0.15) * mix(0.42 + 0.33 * v.z, 0.72 + 0.4 * v.z, deep), v.x);
			rough = mix(rough, mix(0.44, 0.30, deep) + 0.26 * v.z, v.x);
			metal = v.x * mix(0.80, 0.92, deep);
			vec3 b = vec3(gn(wp * 13.0), gn(wp * 13.0 + 9.0), gn(wp * 13.0 + 17.0)) - 0.5;
			g = normalize(g + b * 0.9 * v.x);
		}
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(g, 0.0)).xyz);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.85));
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.28, 0.5, water);
	METALLIC = metal;
}
