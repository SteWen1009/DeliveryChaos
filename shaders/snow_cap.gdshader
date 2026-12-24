shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_burley, cull_back;

// Schneehaube: liegt als zweite Schicht über einem beliebigen Gegenstand, überall dort, wo die Fläche nach oben zeigt.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D s_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float amount = 1.0;
uniform float thick = 0.018;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w += wn * 0.002 + vec3(0.0, 1.0, 0.0) * thick * smoothstep(0.35, 0.8, wn.y);
	wp = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec4 a = texture(noise, wp.xz / 1.9 + wp.y * 0.13);
	vec4 b = texture(noise, wp.xz / 0.47 + wp.y * 0.31);
	float k = wn.y + (a.g - 0.5) * 0.55 + (b.g - 0.5) * 0.30;
	ALPHA = smoothstep(0.52, 0.66, k * amount);
	vec3 n = texture(s_n, wp.xz * 0.7).rgb * 2.0 - 1.0;
	vec3 g = normalize(wn + vec3(n.x, 0.0, -n.y) * 0.35);
	NORMAL = normalize((VIEW_MATRIX * vec4(g, 0.0)).xyz);
	ALBEDO = vec3(0.735, 0.82, 0.93) * (0.92 + 0.16 * (b.b - 0.5));
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
