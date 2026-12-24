shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_never, fog_disabled;

// Druckwelle: verzerrt das Bild dahinter in einem dünnen, schnell wachsenden Ring.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float strength = 0.05;

void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float ring = smoothstep(0.45, 0.93, f) * (1.0 - smoothstep(0.93, 1.0, f));
	ALBEDO = texture(screen, SCREEN_UV + NORMAL.xy * vec2(1.0, -1.0) * ring * strength).rgb * (1.0 + ring * strength * 2.5);
	ALPHA = clamp(ring * 3.0, 0.0, 1.0);
}
