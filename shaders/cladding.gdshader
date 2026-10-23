shader_type spatial;

// Hallenwand: Trapezblech mit Sicherheitsstreifen und Lichtband oben.

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rib = sin((wpos.x + wpos.z) * 16.0);
	vec3 col = vec3(0.34, 0.36, 0.39) * (0.86 + 0.14 * rib);
	float rough = 0.55;
	float h = wpos.y;
	// Sockel dunkel
	if (h < 1.1) {
		col = vec3(0.12, 0.13, 0.15);
	}
	// Sicherheitsstreifen
	if (h > 1.1 && h < 1.3) {
		col = vec3(0.9, 0.66, 0.05);
		rough = 0.5;
	}
	// Lichtband (Fenster)
	vec3 emit = vec3(0.0);
	if (h > 11.8 && h < 13.4) {
		float cell = fract((wpos.x + wpos.z) / 4.5);
		if (cell > 0.06 && cell < 0.94) {
			col = vec3(0.04);
			emit = vec3(0.55, 0.72, 0.95) * 1.7;
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.2;
	EMISSION = emit;
}
