shader_type spatial;

// Pappkarton: Grundfarbe aus Vertex-/Instanzfarbe, Klebeband, Versandetikett mit Strichcode.
// Erwartet ein Einheits-Quader-Mesh (-0.5 .. 0.5), Größe über die Instanz-Transformation.
// Details nur in der Nähe (spart viel Füllrate in den Regalen).

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float detail = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wpos;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = texture(grain, wpos.xz * 2.5 + wpos.y * 1.9).r;
	vec3 col = COLOR.rgb * tint * (0.86 + 0.26 * g);
	float rough = 0.86;

	if (detail > 0.5 && length(VERTEX) < 14.0) {
		// Pappfasern, Kantenabrieb, Schmutz
		float f = texture(grain, wpos.xz * 13.0 + wpos.y * 9.0).r;
		col *= 0.9 + 0.2 * f;
		vec3 a = abs(lpos) * 2.0;
		float edge = smoothstep(0.9, 1.0, max(a.x, max(a.y, a.z)));
		col = mix(col, col * 1.22 + 0.03, edge * 0.55);
		col *= 0.9 + 0.1 * smoothstep(-0.5, 0.2, lpos.y);
		rough = 0.8 + 0.15 * f;
	}
	if (length(VERTEX) < 18.0) {
		bool top = abs(lnrm.y) > 0.5;
		bool fb = abs(lnrm.z) > 0.5;
		bool lr = abs(lnrm.x) > 0.5;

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
