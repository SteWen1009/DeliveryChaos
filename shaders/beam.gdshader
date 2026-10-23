shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;

// Leuchtstrahl über Paketen und Stationen: weich, nach oben auslaufend.

uniform vec3 beam_color : source_color = vec3(1.0);
uniform float intensity = 1.1;

void fragment() {
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float h = 1.0 - UV.y;
	float flicker = 0.88 + 0.12 * sin(TIME * 3.0 + UV.y * 22.0);
	ALBEDO = beam_color * intensity;
	ALPHA = pow(f, 1.6) * (0.12 + 0.88 * pow(h, 1.4)) * flicker;
}
