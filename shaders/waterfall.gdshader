shader_type spatial;
render_mode cull_disabled, diffuse_burley, depth_draw_opaque;

// Wasserfall: nach unten rauschende Schleier. UV.y = Weg nach unten in Metern.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	float a = texture(noise, vec2(UV.x * 0.9, UV.y * 0.10 - TIME * 0.55)).g;
	float b = texture(noise, vec2(UV.x * 2.1 + 0.4, UV.y * 0.22 - TIME * 0.95)).b;
	float s = a * 0.6 + b * 0.4;
	float edge = smoothstep(0.0, 0.22, UV2.x) * smoothstep(1.0, 0.78, UV2.x);
	ALBEDO = mix(vec3(0.30, 0.42, 0.44), vec3(0.86, 0.92, 0.94), smoothstep(0.36, 0.62, s));
	ALPHA = clamp(smoothstep(0.28, 0.55, s + edge * 0.18 - 0.12), 0.0, 0.92) * edge;
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}
