shader_type spatial;

// Boost-Feld: runde dunkle Platte, von allen Seiten befahrbar. Das Muster zeigt nach außen in acht Richtungen:
// laufende Pfeilspitzen auf acht Speichen, dazu Ringwellen und ein leuchtender Rand – keine Vorzugsrichtung.
// Erwartet einen flachen Zylinder mit Radius pad_radius (Oberseite = Muster).

uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.08);
uniform float glow_energy = 3.0;
uniform float pad_radius = 2.3;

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
		vec2 p = lpos.xz / pad_radius;
		float r = length(p);
		float a = atan(p.y, p.x);
		float sector = TAU / 8.0;
		float ad = a - round(a / sector) * sector;
		float lat = r * sin(ad);       // seitlicher Abstand zur nächsten Speiche
		float along = r * cos(ad);     // Abstand vom Mittelpunkt entlang der Speiche
		// Pfeilspitzen (V nach außen) wandern von innen nach außen
		float c = fract((along + abs(lat) * 0.9) * 2.6 - TIME * 1.0);
		float chev = smoothstep(0.0, 0.07, c) * (1.0 - smoothstep(0.26, 0.34, c));
		float spoke = 1.0 - smoothstep(0.1, 0.15, abs(lat));
		float inside = smoothstep(0.14, 0.24, r) * (1.0 - smoothstep(0.8, 0.88, r));
		float arrows = chev * spoke * inside;
		// Ringwellen, die langsam nach außen laufen
		float wave = smoothstep(0.55, 1.0, sin((r * 4.2 - TIME * 1.3) * 3.1416) * 0.5 + 0.5) * (1.0 - smoothstep(0.85, 0.95, r)) * 0.18;
		// leuchtender Rand und pulsierender Kern
		float rim = smoothstep(0.88, 0.92, r) * (1.0 - smoothstep(0.96, 1.0, r));
		float core = (1.0 - smoothstep(0.0, 0.2, r)) * (0.5 + 0.5 * sin(TIME * 3.0));
		float k = arrows + wave + rim * 0.9 + core * 0.7;
		emit = glow_color * k * glow_energy;
		col = mix(col, glow_color * 0.3, clamp(arrows * 0.4 + rim * 0.3, 0.0, 1.0));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.4;
	EMISSION = emit;
}
