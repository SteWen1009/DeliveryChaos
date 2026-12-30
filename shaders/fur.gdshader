shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Fell aus Schichten: Jede Schicht liegt etwas weiter außen und lässt nur noch die Haarspitzen stehen.

uniform vec4 tint : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform sampler2D hair : filter_linear, repeat_enable;
uniform float len = 0.02;
uniform float dense = 60.0;
instance uniform float layer = 0.0;

void vertex() {
	vec3 down = (inverse(MODEL_MATRIX) * vec4(0.0, -1.0, 0.0, 0.0)).xyz;
	VERTEX += (NORMAL + normalize(down) * 0.35 * layer) * len * layer;
}

void fragment() {
	float h = texture(hair, UV * dense).r;
	if (layer > 0.01 && h < layer * 0.92 + 0.04) {
		discard;
	}
	float tuft = texture(hair, UV * dense * 0.13).r;
	ALBEDO = tint.rgb * mix(0.36, 1.0, layer) * mix(0.82, 1.1, tuft);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	RIM = 0.25;
	RIM_TINT = 0.6;
}
