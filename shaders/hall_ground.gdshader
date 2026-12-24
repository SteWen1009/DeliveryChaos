shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Hallenboden: geschliffener Industriebeton aus einem Fotoscan mit Schnittfugen, Markierungen, grünem Gehweg,
// Reifenspuren und fleckigem Glanz. Im Kühlhaus liegt eine dünne Eisschicht. Alles in Weltkoordinaten.

uniform sampler2D c_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D c_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D c_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D g_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 half_size = vec2(56.0, 40.0);
uniform vec4 ice_rect = vec4(35.0, -5.0, 56.0, 14.0);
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
	vec4 m = texture(mask, (p + half_size) / (2.0 * half_size));
	vec4 n0 = texture(noise, p / 47.0);
	vec4 n1 = texture(noise, p.yx / 17.0 + 0.37);
	vec4 n2 = texture(noise, p / 5.3);
	vec4 n3 = texture(noise, p / 1.4);

	vec2 ua = p * 0.21;
	const mat2 R = mat2(vec2(0.7648, 0.6442), vec2(-0.6442, 0.7648));
	vec2 ub = R * p * 0.16 + vec2(0.31, 0.77);
	float k = smoothstep(0.40, 0.60, n1.g);
	vec3 col = texture(c_c, ua).rgb;
	vec3 nrm = unpack(texture(c_n, ua).rgb, 0.8);
	vec3 orm = texture(c_r, ua).rgb;
	if (!simple) {
		vec3 bn = unpack(texture(c_n, ub).rgb, 0.8);
		bn.xy = transpose(R) * bn.xy;
		col = mix(col, texture(c_c, ub).rgb, k);
		nrm = mix(nrm, bn, k);
		orm = mix(orm, texture(c_r, ub).rgb, k);
	}
	// Fotoscan ist gelblich: auf kühles Betongrau ziehen, wolkige Helligkeit
	float l = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(vec3(l), col, 0.34) * vec3(0.98, 1.0, 1.02);
	col *= 1.02 + 0.55 * (n0.g - 0.5) + 0.40 * (n2.g - 0.5) + 0.22 * (n3.b - 0.5);

	// Schnittfugen 6 x 6 m
	vec2 fj = abs(fract((p + vec2(2.0, 1.0)) / 6.0 + 0.5) - 0.5) * 6.0;
	float jd = min(fj.x, fj.y);
	float joint = 1.0 - smoothstep(0.005, 0.010 + fwidth(jd), jd);
	float jdirt = 1.0 - smoothstep(0.0, 0.10, jd);
	col *= 1.0 - joint * 0.62 - jdirt * 0.16;

	// Glanz: an befahrenen Stellen poliert, sonst matter; Wischspuren
	float pol = smoothstep(0.34, 0.66, n0.r * 0.5 + n1.r * 0.3 + n2.g * 0.2);
	float rough = mix(0.36, 0.13, pol) + (orm.g - 0.5) * 0.30 + (n3.b - 0.5) * 0.10;

	float soil = 1.0 - m.a;
	col *= 1.0 - soil * 0.62;
	rough = mix(rough, 0.52, soil * 0.6);

	// Gehweg und Markierungen, abgefahren
	float worn = smoothstep(0.26, 0.52, n3.g * 0.55 + n2.b * 0.45) * (1.0 - soil * 0.55);
	vec3 gr = texture(g_c, p * 0.33).rgb;
	gr = mix(gr, vec3(0.03, 0.16, 0.085), 0.6) * (0.85 + 0.3 * n2.g);
	float pg = m.b * mix(0.30, 0.95, worn);
	col = mix(col, gr, pg);
	float pw = m.r * mix(0.30, 0.95, worn);
	float py = m.g * mix(0.30, 0.95, worn);
	col = mix(col, vec3(0.60, 0.60, 0.57) * (0.86 + 0.28 * n2.b), pw);
	col = mix(col, vec3(0.64, 0.38, 0.03) * (0.86 + 0.28 * n2.b), py);
	float paint = max(max(pw, py), pg);
	rough = mix(rough, 0.40, paint);
	nrm.xy *= 1.0 - 0.5 * paint;

	// Eis im Kühlhaus: milchig, glatt, zum Rand hin dünner
	vec2 dd = min(p - ice_rect.xy, ice_rect.zw - p);
	float ice = smoothstep(-0.15, 0.9, min(dd.x, dd.y) + (n2.g - 0.5) * 1.4);
	float frost = smoothstep(0.40, 0.66, n2.g * 0.6 + n1.b * 0.4) * ice;
	col = mix(col, mix(vec3(0.40, 0.50, 0.55), vec3(0.72, 0.79, 0.83), frost), ice * (0.55 + 0.35 * frost));
	rough = mix(rough, mix(0.09, 0.55, frost), ice);
	nrm.xy *= 1.0 - 0.55 * ice;

	vec3 w = normalize(vec3(nrm.x, 0.0, -nrm.y) + wn * nrm.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.9));
	ROUGHNESS = clamp(rough, 0.07, 1.0);
	SPECULAR = 0.5;
	METALLIC = 0.0;
	AO = 1.0 - joint * 0.5;
}
