shader_type spatial;

// Frachtcontainer: Wellblech-Rippen, Eckpfosten, abgenutzt. Mesh = echte Maße (BoxMesh).

uniform vec3 paint : source_color = vec3(0.1, 0.3, 0.7);
uniform float detail = 0.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wpos;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = texture(grain, wpos.xz * 0.6 + wpos.y * 0.4).r;
	vec3 col = paint * (0.8 + 0.3 * g);
	float rough = 0.55;
	bool side_x = abs(lnrm.x) > 0.5;
	bool side_z = abs(lnrm.z) > 0.5;
	if (side_x || side_z) {
		float c = side_z ? lpos.x : lpos.z;
		float rib = 0.5 + 0.5 * sin(c * 38.0);
		col *= 0.82 + 0.18 * rib;
		// Schmutz unten
		col *= 0.72 + 0.28 * smoothstep(-1.3, 0.4, lpos.y);
	}
	// Eckpfosten / Türriegel an den Stirnseiten (Längsachse = X)
	if (side_x) {
		float d = abs(lpos.z);
		col = mix(col, paint * 0.55, step(1.05, d) * 0.0);
		float bar = step(abs(fract(lpos.z * 2.4) - 0.5), 0.06);
		col = mix(col, vec3(0.55, 0.56, 0.58), bar * 0.8);
		rough = mix(rough, 0.35, bar);
	}
	if (detail > 0.5) {
		// Rost unten, Kratzer und Farbabplatzer
		float r1 = texture(grain, wpos.xz * 1.7 + wpos.y * 1.3).r;
		float r2 = texture(grain, wpos.xz * 6.0 + wpos.y * 5.0).r;
		float rust = smoothstep(0.55, 0.85, r1 * (1.15 - smoothstep(-1.3, 0.9, lpos.y)) + r2 * 0.25);
		col = mix(col, vec3(0.32, 0.15, 0.07) * (0.7 + 0.5 * r2), rust * 0.75);
		rough = mix(rough, 0.9, rust);
		float scratch = smoothstep(0.78, 0.9, r2) * 0.35;
		col = mix(col, vec3(0.62, 0.64, 0.66), scratch);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.35;
}
