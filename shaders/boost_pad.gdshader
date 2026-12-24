shader_type spatial;

// Beschleuniger: Rollenbahn aus Stahlrollen mit Gummibelag, darüber laufende bernsteinfarbene LED-Pfeile in Fahrtrichtung (-Z).
// UV 0..1: x quer, y in Fahrtrichtung.

uniform vec3 led : source_color = vec3(1.0, 0.45, 0.03);
uniform float led_energy = 2.4;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 p = vec2(UV.x * 2.64, UV.y * 4.08);
	float row = fract(p.y / 0.17) - 0.5;
	float gap = smoothstep(0.40, 0.47, abs(row));
	float n = texture(noise, p * 0.6).b;
	vec3 col = mix(vec3(0.045, 0.044, 0.042) * (0.7 + 0.7 * n), vec3(0.004), gap);
	float rough = mix(0.55 + 0.25 * (n - 0.5), 0.9, gap);
	vec3 nrm = normalize(vec3(0.0, row * 1.7, 1.0));
	// Pfeile aus LED-Punkten
	float x = abs(UV.x - 0.5) * 2.0;
	float c = fract(p.y / 1.36 + x * 0.62 - TIME * 1.35);
	float band = smoothstep(0.0, 0.04, c) * (1.0 - smoothstep(0.30, 0.36, c)) * (1.0 - smoothstep(0.80, 0.84, x));
	vec2 d = fract(p / 0.085) - 0.5;
	float dot_m = 1.0 - smoothstep(0.24, 0.34, length(d));
	float fade = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
	EMISSION = led * led_energy * band * dot_m * fade;
	col = mix(col, led * 0.18, band * 0.25);
	// Wartungsstreifen am Rand
	float edge = smoothstep(0.88, 0.9, x);
	float st = step(0.5, fract((p.x + p.y) * 2.2));
	col = mix(col, mix(vec3(0.02), vec3(0.50, 0.29, 0.02), st) * (0.6 + 0.6 * n), edge);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.15;
	NORMAL_MAP = nrm * 0.5 + 0.5;
}
