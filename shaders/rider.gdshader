shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Arbeitskleidung aus dem Fotoscan: Warnweste bzw. Helm in Spielerfarbe, Latzhose dunkel, Arbeitshandschuhe,
// Reflexstreifen, die im Gegenlicht der Kamera aufleuchten.

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D spc : filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(0.1, 0.35, 0.9, 1.0);
uniform bool helmet = false;
uniform bool gloves = false;  // die Frau trägt echte Handschuhe mit farbigem Rücken

void fragment() {
	vec3 c = texture(alb, UV).rgb;
	float sp = texture(spc, UV).r;
	float hi = max(c.r, max(c.g, c.b));
	float lo = min(c.r, min(c.g, c.b));
	float sat = (hi - lo) / max(hi, 0.001);
	float rough = 0.86;
	vec3 col = c;
	float spec = 0.35;
	NORMAL_MAP = texture(nrm, UV).rgb;
	if (helmet) {
		float m = smoothstep(0.30, 0.55, sat);
		col = mix(c, tint.rgb * 0.66 * (0.25 + 0.85 * hi), m);
		rough = 0.30;
		spec = 0.5;
	} else {
		float vest = smoothstep(0.66, 0.84, sat) * step(c.b, c.r) * step(UV.y, 0.76);
		float torso = step(0.275, UV.x) * step(UV.x, 0.725) * step(0.07, UV.y) * step(UV.y, 0.72);
		float blue = smoothstep(0.02, 0.10, c.b - c.r);
		col = mix(col, vec3(0.46, 0.50, 0.58) * (dot(c, vec3(0.2, 0.4, 0.4)) * 0.62 + 0.004), blue);
		vec3 t = mix(tint.rgb, vec3(dot(tint.rgb, vec3(0.3, 0.5, 0.2))), 0.10) * 0.44;
		col = mix(col, t * (0.08 + 1.0 * hi), vest);
		float strip = torso * (1.0 - smoothstep(0.10, 0.28, sat)) * smoothstep(0.22, 0.40, hi);
		rough = mix(0.88, 0.62, vest);
		rough = mix(rough, 0.34, strip);
		spec = mix(spec, 0.8, strip);
		col = mix(col, vec3(0.42, 0.435, 0.45) * (0.6 + 0.4 * hi), strip);
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION = vec3(0.75, 0.8, 0.85) * strip * pow(ndv, 3.0) * 0.12;
		// Handschuhe
		float hand = step(gloves ? 0.795 : 0.828, UV.y) * (step(UV.x, 0.235) + step(0.765, UV.x));
		float l = dot(c, vec3(0.33));
		vec3 glove = gloves ? mix(c * 0.55, tint.rgb * 0.40 * (0.15 + hi), smoothstep(0.45, 0.7, sat) * step(c.b, c.r)) : vec3(0.085, 0.078, 0.070) * (0.35 + 1.6 * l);
		col = mix(col, glove, hand);
		rough = mix(rough, 0.62, hand);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough - sp * 0.18, 0.12, 1.0);
	SPECULAR = spec;
}
