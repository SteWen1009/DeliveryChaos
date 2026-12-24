shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Hofboden nach dem Regen: Asphalt und Beton aus Fotoscans, abgefahrene Markierungen, Reifenspuren, nasse Stellen und
// Pfützen (spiegeln Himmel und Umgebung). Alles in Weltkoordinaten, damit Hof, Rampe und Umland zusammenpassen.

uniform sampler2D a_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D a_h : filter_linear_mipmap, repeat_enable;
uniform sampler2D c_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D c_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D c_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 half_size = vec2(62.0, 44.0);
uniform vec4 dry_rect = vec4(-60.5, -43.5, -23.5, -13.5); // überdacht (x0, z0, x1, z1)
uniform float wet = 1.0;
uniform float only_concrete = 0.0;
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

void fragment() {
	vec2 p = wp.xz;
	vec2 muv = (p + half_size) / (2.0 * half_size);
	bool inside = all(greaterThan(muv, vec2(0.0))) && all(lessThan(muv, vec2(1.0)));
	vec4 m = inside ? texture(mask, muv) : vec4(0.0, 0.0, 0.0, 1.0);
	float conc = max(smoothstep(0.35, 0.65, m.b + (texture(noise, p / 3.1).b - 0.5) * 0.5), only_concrete);

	vec4 n0 = texture(noise, p / 61.0);
	vec4 n1 = texture(noise, p.yx / 23.0 + 0.37);
	vec4 n2 = texture(noise, p / 7.3);
	vec4 n3 = texture(noise, p / 1.9);

	// --- Asphalt: zwei verdrehte Kachelungen, weich überblendet, damit sich nichts sichtbar wiederholt
	vec2 ua = p * 0.31;
	const mat2 R = mat2(vec2(0.7648, 0.6442), vec2(-0.6442, 0.7648));
	vec2 ub = R * p * 0.23 + vec2(0.31, 0.77);
	float k = smoothstep(0.42, 0.58, n1.g);
	vec3 ac = texture(a_c, ua).rgb;
	vec3 an = unpack(texture(a_n, ua).rgb, 1.0);
	vec3 ar = texture(a_r, ua).rgb;
	float ah = texture(a_h, ua).r;
	if (!simple) {
		vec3 bn = unpack(texture(a_n, ub).rgb, 1.0);
		bn.xy = transpose(R) * bn.xy * vec2(1.0, 1.0);
		ac = mix(ac, texture(a_c, ub).rgb, k);
		an = mix(an, bn, k);
		ar = mix(ar, texture(a_r, ub).rgb, k);
		ah = mix(ah, texture(a_h, ub).r, k);
	}
	ac *= 0.78 + 0.5 * (n0.g - 0.5) + 0.42 * (n2.g - 0.5) + 0.35 * (n3.b - 0.5);

	// --- Beton: Platten 5 x 5 m mit Fugen, jede Platte etwas anders hell
	vec2 cu = p * 0.24;
	vec3 cc = texture(c_c, cu).rgb;
	vec3 cn = unpack(texture(c_n, cu).rgb, 1.0);
	vec3 cr = texture(c_r, cu).rgb;
	vec2 cell = floor(p / 5.0);
	float tone = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	cc = cc * vec3(1.5, 1.42, 1.28) * (0.82 + 0.22 * tone + 0.7 * (n2.g - 0.5) + 0.55 * (n0.g - 0.5) + 0.3 * (n3.b - 0.5));
	vec2 fj = abs(fract(p / 5.0 + 0.5) - 0.5) * 5.0;
	float jd = min(fj.x, fj.y);
	float jw = fwidth(jd) + 0.0001;
	float joint = 1.0 - smoothstep(0.012, 0.022 + jw, jd);
	cc *= 1.0 - joint * 0.72;
	float jdirt = 1.0 - smoothstep(0.0, 0.35, jd);
	cc *= 1.0 - jdirt * 0.18 * n3.g * 2.0;

	vec3 col = mix(ac, cc, conc);
	vec3 nrm = mix(an, cn, conc);
	float rough = mix(ar.g, cr.g * 0.95, conc);
	float ao = mix(ar.r, 1.0 - joint * 0.5, conc);
	float height = mix(ah, 0.5 + 0.3 * (n3.b - 0.5) - joint * 0.4, conc);

	// --- Spuren, Öl, Flicken
	float soil = 1.0 - m.a;
	col *= 1.0 - soil * 0.78;
	rough = mix(rough, 0.55, soil * 0.5);

	// --- Markierungen: an erhabenen Stellen abgefahren
	float worn = smoothstep(0.30, 0.56, n3.g * 0.55 + n2.b * 0.35 + (1.0 - abs(height - 0.5)) * 0.2) * (1.0 - soil * 0.7);
	float pw = m.r * mix(0.35, 0.94, worn);
	float py = m.g * mix(0.30, 0.92, worn);
	vec3 white = vec3(0.56, 0.55, 0.51) * (0.82 + 0.36 * n2.b);
	vec3 yellow = vec3(0.60, 0.34, 0.035) * (0.82 + 0.36 * n2.b);
	col = mix(col, white, pw);
	col = mix(col, yellow, py);
	float paint = max(pw, py);
	rough = mix(rough, 0.56, paint);
	nrm.xy *= 1.0 - 0.55 * paint;

	// --- Nässe und Pfützen
	vec2 dd = max(dry_rect.xy - p, p - dry_rect.zw);
	float dry = smoothstep(-0.8, 1.4, max(dd.x, dd.y) + (n2.g - 0.5) * 3.0);
	float water = n0.r * 0.62 + n1.r * 0.38;
	float slope = smoothstep(0.93, 0.995, wn.y);
	water = water + (0.5 - height) * 0.05 + joint * conc * 0.03 - conc * 0.012;
	float damp = smoothstep(0.44, 0.56, water) * wet * dry;
	float pud = smoothstep(0.562, 0.584, water) * wet * dry * slope;
	col *= mix(1.0, 0.52, damp);
	rough = mix(rough, rough * 0.62, damp);
	col *= mix(1.0, 0.55, pud);
	rough = mix(rough, 0.035, pud);
	nrm.xy *= 1.0 - 0.4 * damp;
	vec2 rp = unpack(texture(ripple, p * 0.55 + TIME * vec2(0.021, 0.013)).rgb, 1.0).xy + unpack(texture(ripple, p.yx * 0.83 - TIME * vec2(0.017, 0.024)).rgb, 1.0).xy;
	nrm = normalize(mix(nrm, vec3(rp * 0.012, 1.0), pud));
	ao = mix(ao, 1.0, pud);

	vec3 w = normalize(vec3(nrm.x, 0.0, -nrm.y) + wn * nrm.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.9));
	ROUGHNESS = clamp(rough, 0.07, 1.0);
	SPECULAR = mix(0.5, 0.32, pud);
	METALLIC = 0.0;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
