shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_burley, cull_back;

// Goldadern als zweite Schicht über einem Felsbrocken.
#include "res://shaders/gold.gdshaderinc"

uniform float amount = 0.8;
uniform float scale = 1.9;

varying vec3 wp;

void vertex() {
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + wn * 0.003;
	wp = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 v = gold_vein(wp * scale, amount);
	float a = max(v.x, v.y * 0.75);
	if (a < 0.02) {
		discard;
	}
	ALPHA = a;
	ALBEDO = mix(vec3(0.40, 0.35, 0.29) * (0.75 + 0.5 * v.z), vec3(1.0, 0.60, 0.15) * (0.45 + 0.35 * v.z), v.x);
	METALLIC = v.x * 0.82;
	ROUGHNESS = mix(0.55, 0.42 + 0.25 * v.z, v.x);
	vec3 b = vec3(gn(wp * 23.0), gn(wp * 23.0 + 9.0), gn(wp * 23.0 + 17.0)) - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b, 0.0)).xyz * 0.75 * v.x);
}
