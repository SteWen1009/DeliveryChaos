shader_type spatial;

// Pappkarton mit Foto-Textur (ambientCG Cardboard004, CC0): die Helligkeitsstruktur des Fotos
// wird auf die Grundfarbe (Vertex-/Instanzfarbe) gelegt. Klebeband, Versandetikett mit Strichcode
// und Kantenabrieb kommen dazu. Erwartet ein Einheits-Quader-Mesh (-0.5 .. 0.5).
// Details nur in der Nähe (spart viel Füllrate in den Regalen).

uniform sampler2D tex_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_rough : hint_roughness_gray, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile_m = 0.55;

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Planare Projektion entlang der dominanten Achse
	vec3 an = abs(wnrm);
	vec2 uvp = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	uvp /= tile_m;
	vec3 tc = texture(tex_color, uvp).rgb;
	float lum = dot(tc, vec3(0.3, 0.59, 0.11));
	vec3 col = COLOR.rgb * tint * clamp(lum / 0.6, 0.55, 1.5);
	float rough = clamp(texture(tex_rough, uvp).r * 1.05, 0.6, 1.0);

	if (length(VERTEX) < 18.0) {
		bool top = abs(lnrm.y) > 0.5;
		bool fb = abs(lnrm.z) > 0.5;
		bool lr = abs(lnrm.x) > 0.5;

		// Kantenabrieb
		vec3 a = abs(lpos) * 2.0;
		float edge = smoothstep(0.92, 1.0, max(a.x, max(a.y, a.z)));
		col = mix(col, col * 1.2 + 0.03, edge * 0.5);

		// Klebeband in der Mitte (oben und an den Stirnseiten)
		if ((top || fb) && abs(lpos.x) < 0.055) {
			col = mix(col, vec3(0.72, 0.58, 0.36), 0.85);
			rough = 0.35;
		}

		// Versandetikett auf den Seitenflächen
		if (fb || lr) {
			float u = fb ? lpos.x : lpos.z;
			float v = lpos.y;
			if (abs(u - 0.12) < 0.26 && v > -0.36 && v < -0.04) {
				col = vec3(0.88, 0.88, 0.86);
				rough = 0.5;
				if (v < -0.2 && v > -0.33 && fract(u * 70.0) > 0.5 && abs(u - 0.12) < 0.2) {
					col = vec3(0.05);
				}
				if (v > -0.17 && v < -0.07 && fract(v * 40.0) > 0.45 && abs(u - 0.12) < 0.22) {
					col = vec3(0.35);
				}
			}
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
}
