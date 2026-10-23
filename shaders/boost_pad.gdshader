shader_type spatial;

// Boost-Feld: dunkle Platte mit laufenden Pfeilen in Fahrtrichtung (-Z) und leuchtendem Rand.
// Erwartet einen flachen Quader mit Einheitsmaßen -0.5..0.5 (Größe über Transform/Mesh-Größe).

uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.08);
uniform float glow_energy = 3.0;
uniform vec2 pad_size = vec2(3.0, 5.0);

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	vec3 col = vec3(0.04, 0.045, 0.05);
	vec3 emit = vec3(0.0);
	float rough = 0.35;
	if (lnrm.y > 0.5) {
		float u = lpos.x / pad_size.x + 0.5;
		float v = lpos.z / pad_size.y + 0.5;
		float c = fract(v * 3.2 + TIME * 1.1 - abs(u - 0.5) * 0.95);
		float band = smoothstep(0.0, 0.06, c) * (1.0 - smoothstep(0.30, 0.38, c));
		float side = 1.0 - smoothstep(0.38, 0.5, abs(u - 0.5));
		float edge_x = smoothstep(0.43, 0.47, abs(u - 0.5)) * 1.0;
		float edge_z = smoothstep(0.46, 0.49, abs(v - 0.5));
		float rim = max(edge_x, edge_z);
		emit = glow_color * (band * side + rim * 0.8) * glow_energy;
		col = mix(col, glow_color * 0.3, band * side * 0.4);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.4;
	EMISSION = emit;
}
