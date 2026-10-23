shader_type spatial;
render_mode cull_disabled;

// Wimpel am Heck des Wagens: Dreieck, das im Fahrtwind flattert.
// UV.x = 0 am Mast, 1 an der Spitze. UV.y = 0..1 über die Höhe.

uniform vec4 flag_color : source_color = vec4(0.14, 0.4, 0.9, 1.0);
uniform float wave_speed = 10.0;
uniform float wave_amp = 0.045;

void vertex() {
	float k = UV.x;
	VERTEX.x += sin(TIME * wave_speed + VERTEX.z * 15.0) * wave_amp * k;
	VERTEX.y += sin(TIME * wave_speed * 0.8 + VERTEX.z * 9.0 + 1.3) * wave_amp * 0.5 * k;
}

void fragment() {
	float h = abs(UV.y - 0.5) * 2.0;
	if (h > 1.0 - UV.x * 0.92) {
		discard;
	}
	// heller Saum am Mast
	float hem = smoothstep(0.0, 0.07, UV.x);
	vec3 c = mix(flag_color.rgb * 1.25, flag_color.rgb, hem);
	// feine Stoffstruktur
	float weave = 0.96 + 0.04 * sin(UV.x * 220.0) * sin(UV.y * 120.0);
	ALBEDO = c * weave;
	ROUGHNESS = 0.75;
	BACKLIGHT = flag_color.rgb * 0.35;
}
