shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Fensterscheibe mit Licht dahinter: warmer Raum, Vorhänge links und rechts, spiegelndes Glas. Mehrere Fenster in einem Netz:
// UV.x = Nummer + 0..1, UV.y = 0..1 (Licht an) bzw. 2..3 (Licht aus).

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float energy = 2.6;
global uniform vec4 blast; // letzte Explosion: Ort und Reichweite, in der Scheiben platzen

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float seed_v = floor(UV.x);
	vec2 u = vec2(fract(UV.x), mod(UV.y, 2.0));
	float lit = UV.y < 1.5 ? 1.0 : 0.02;
	vec4 n = texture(noise, vec2(seed_v * 0.37, u.y * 0.05 + seed_v * 0.11));
	// Blick in den Raum: hinten eine hellere Wand mit Lampe, unten dunkle Möbel
	vec2 v = (VIEW.xy / max(VIEW.z, 0.25)) * 0.28;
	vec2 q = u + vec2(-v.x, v.y);
	float lamp = exp(-18.0 * dot(q - vec2(0.35 + 0.3 * fract(seed_v * 1.7), 0.30), q - vec2(0.35 + 0.3 * fract(seed_v * 1.7), 0.30)));
	float room = 0.30 + 0.35 * smoothstep(1.1, 0.0, q.y) + 1.5 * lamp;
	room *= 1.0 - 0.65 * smoothstep(0.66, 0.72, q.y + 0.10 * step(0.5, fract(q.x * 2.3 + seed_v)));
	// Vorhang mit Falten
	float cw = 0.20 + 0.10 * fract(seed_v * 2.3) + 0.05 * sin(u.y * 3.1);
	float edge = min(u.x, 1.0 - u.x);
	float cur = 1.0 - smoothstep(cw - 0.015, cw + 0.015, edge);
	float fold = 0.72 + 0.28 * sin(u.x * 95.0 + sin(u.y * 4.0) * 1.2);
	vec3 col = mix(vec3(1.0, 0.60, 0.24), vec3(1.0, 0.72, 0.42), n.g) * room;
	col = mix(col, vec3(1.0, 0.70, 0.40) * 0.62 * fold, cur);
	ALBEDO = vec3(0.02, 0.022, 0.026);
	EMISSION = col * energy * lit;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	if (distance(wp, blast.xyz) < blast.w * (0.75 + 0.35 * fract(seed_v * 3.17))) {
		// geborsten: Am Rahmen stehen noch Zacken, dahinter ist es dunkel
		float a = atan(u.y - 0.5, u.x - 0.5) * 2.2 + seed_v;
		float jag = 0.05 + 0.13 * abs(fract(a) - 0.5) * 2.0 * (0.5 + fract(floor(a) * 0.37 + seed_v * 0.71));
		float rim = min(edge, min(u.y, 1.0 - u.y));
		float hole = step(jag, rim);
		ALBEDO = mix(vec3(0.10, 0.12, 0.13), vec3(0.006), hole);
		EMISSION = col * energy * 0.012 * hole;
		ROUGHNESS = mix(0.05, 1.0, hole);
		SPECULAR = mix(0.8, 0.0, hole);
	}
}
