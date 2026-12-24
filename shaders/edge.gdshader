shader_type canvas_item;

// Bildrand: rot pulsierend bei Gefahr, blau vereist beim Kühlspray.

uniform float danger = 0.0;
uniform float frost = 0.0;
uniform sampler2D noise : source_color, filter_linear_mipmap, repeat_enable;

float h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float v = pow(max(abs(c.x), abs(c.y)) * 0.55 + length(c) * 0.36, 3.2);
	float red = smoothstep(0.35, 1.15, v) * danger * 0.75;
	vec2 q = UV * vec2(16.0, 9.0);
	float ice = vn(q * 1.6) * 0.5 + vn(q * 4.3) * 0.3 + vn(q * 11.0) * 0.2;
	float fr = smoothstep(0.55, 1.15, v + (ice - 0.5) * 0.7) * frost * 0.8;
	vec3 col = mix(vec3(0.85, 0.02, 0.0), vec3(0.72, 0.9, 1.0), fr / max(fr + red, 0.0001));
	COLOR = vec4(col, max(red, fr));
}
