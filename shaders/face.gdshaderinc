// Kopf der Figuren: Haut in der gewählten Farbe. Augen, Zähne und Haare bleiben davon unberührt.
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tone = vec3(1.0);
uniform float hair = 1.0;

void fragment() {
	vec3 c = texture(alb, UV).rgb;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	// Augapfel und Mundhöhle liegen links unten im Bild
	float eye = step(length((UV - vec2(0.2625, 0.932)) / vec2(0.056, 0.066)), 1.0);
	float inner = max(eye, step(length((UV - vec2(0.067, 0.81)) / vec2(0.080, 0.105)), 1.0));
	float skin = smoothstep(0.045, 0.15, l) * (1.0 - inner);
	float dark = 1.0 - clamp(tone.g, 0.0, 1.0);
	vec3 h = c * mix(vec3(hair), mix(vec3(1.0), vec3(0.60, 0.50, 0.42), dark), inner);
	ALBEDO = mix(h, min(c * tone, vec3(0.92)), skin);
	NORMAL_MAP = texture(nrm, UV).rgb;
	ROUGHNESS = mix(mix(0.68, mix(0.52, 0.58, dark), skin), 0.16, eye);
	SPECULAR = mix(0.25, mix(0.42, 0.34, dark), max(skin, inner));
	RIM = 0.12 * skin * (1.0 - dark);
	RIM_TINT = 0.5;
#ifdef SKIN_GLOW
	SSS_STRENGTH = 0.35 * skin;
#endif
}
