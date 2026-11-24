shader_type spatial;

// Haut für Kopf und Hals: Grundton mit Wangenröte, Augenschatten, Nasenspitze, Stirnglanz und Bartschatten,
// feine Poren über eine Normalmap, weicher Rand (Streulicht) und leichter Glanz. Koordinaten = Kopf-Raum
// (Gesicht zeigt nach -Z, Ursprung in der Kopfmitte). "head" = 0 für den Hals (keine Gesichtsmerkmale).

uniform vec3 tone : source_color = vec3(0.82, 0.6, 0.47);
uniform float head = 1.0;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap;
uniform sampler2D mottle : repeat_enable, filter_linear_mipmap;
uniform float pore_strength = 0.8;
uniform float stubble = 0.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec3 c = tone;
	float face = head * (1.0 - smoothstep(-0.045, 0.03, lpos.z));
	float ax = abs(lpos.x);
	// Wangen: warme Röte unter den Augen
	float cheek = exp(-pow(length(vec2(ax - 0.05, lpos.y + 0.022)) / 0.034, 2.0)) * face;
	c = mix(c, c * vec3(1.1, 0.8, 0.76), cheek * 0.5);
	// Augenhöhlen etwas dunkler und kühler
	float eye = exp(-pow(length(vec2(ax - 0.032, lpos.y - 0.012)) / 0.026, 2.0)) * face;
	c = mix(c, c * vec3(0.78, 0.7, 0.76), eye * 0.5);
	// Nasenspitze und Nasenflügel rötlicher
	float nose = exp(-pow(length(vec2(lpos.x, lpos.y + 0.038)) / 0.016, 2.0)) * face;
	c = mix(c, c * vec3(1.08, 0.78, 0.74), nose * 0.5);
	// Stirn heller, Kinn und Unterkiefer etwas dunkler (Bartschatten)
	c *= 1.0 + 0.05 * head * smoothstep(0.02, 0.07, lpos.y) * face;
	float lower = head * (1.0 - smoothstep(-0.075, -0.03, lpos.y)) * (1.0 - smoothstep(-0.05, 0.04, lpos.z));
	c = mix(c, c * vec3(0.7, 0.66, 0.68), lower * stubble);
	// Ohren und Hals: durchblutet, etwas kräftiger
	float ear = head * smoothstep(0.06, 0.075, ax) * smoothstep(-0.05, 0.0, lpos.z + 0.04);
	c = mix(c, c * vec3(1.07, 0.84, 0.8), ear * 0.5);

	float m = texture(mottle, lpos.xy * 9.0 + lpos.z * 7.0).r;
	c *= 0.93 + 0.14 * m;
	// Poren: ohne Tangenten keine Normalmap möglich, daher als feine Helligkeits- und Glanzschwankung
	float pn = texture(pores, lpos.xy * 38.0 + lpos.zz * 31.0).r;
	c *= 1.0 - pore_strength * 0.07 * abs(pn - 0.5) * 4.0;
	ALBEDO = c;
	ROUGHNESS = 0.5 + 0.12 * (1.0 - m) - 0.1 * cheek + pore_strength * 0.1 * abs(pn - 0.5);
	SPECULAR = 0.4;
	// Streulicht der Haut: warmes Durchscheinen an dünnen Stellen (Ohren, Nase) und am Rand
	SSS_STRENGTH = 0.25;
	SSS_TRANSMITTANCE_COLOR = vec4(0.75, 0.5, 0.4, 1.0);
	SSS_TRANSMITTANCE_DEPTH = 0.012;
	RIM = 0.05;
	RIM_TINT = 0.2;
}
