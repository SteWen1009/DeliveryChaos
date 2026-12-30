shader_type spatial;
// Lose Haarsträhnen und Wimpern: Flächen mit ausgeschnittenem Rand, von beiden Seiten sichtbar
render_mode cull_disabled, alpha_to_coverage, diffuse_burley, specular_schlick_ggx;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform float hair = 1.0;

void fragment() {
	vec4 c = texture(alb, UV);
	ALBEDO = c.rgb * hair;
	ALPHA = clamp((c.a - 0.25) * 2.2, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(alb, 0));
	ROUGHNESS = 0.68;
	SPECULAR = 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // die Strähnen sind wie eine geschlossene Fläche beleuchtet, egal von welcher Seite man schaut
	}
}
