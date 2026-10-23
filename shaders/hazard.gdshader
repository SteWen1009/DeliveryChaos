shader_type spatial;

// Warnstreifen gelb/schwarz (Rampe, Poller).

uniform float stripe_scale = 0.9;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = step(0.5, fract((wpos.x + wpos.z + wpos.y) * stripe_scale));
	vec3 yellow = vec3(0.92, 0.62, 0.04);
	vec3 black = vec3(0.035, 0.035, 0.04);
	ALBEDO = mix(black, yellow, s);
	ROUGHNESS = 0.5;
	METALLIC = 0.1;
}
