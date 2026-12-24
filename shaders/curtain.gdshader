shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

// PVC-Streifenvorhang vor dem Kühlhaus: durchscheinend, glänzend, weicht dem Wagen aus.
uniform float height = 4.0;
uniform float push = 0.0;
uniform float push_x = 0.0;
uniform float swing = 0.0;

varying float vy;

void vertex() {
	float f = UV.y;
	float id = UV2.x * 57.0;
	float near = exp(-pow((VERTEX.x - push_x) / 0.62, 2.0));
	float bend = push * near * f * f;
	bend += sin(TIME * 1.3 + id * 2.1) * 0.018 * f * f + sin(TIME * 4.2 + id * 1.7) * 0.16 * swing * f * f * exp(-pow((VERTEX.x - push_x) / 1.6, 2.0));
	VERTEX.z += bend * 1.15;
	VERTEX.y += abs(bend) * 0.42 * f;
	vy = f;
}

void fragment() {
	float edge = smoothstep(0.42, 0.5, abs(UV.x - 0.5));
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = mix(vec3(0.72, 0.80, 0.80), vec3(0.80, 0.74, 0.50), 0.25 * edge) * (0.75 + 0.25 * (1.0 - vy));
	ALPHA = clamp(0.20 + 0.22 * edge + 0.35 * fres + 0.10 * smoothstep(0.7, 1.0, vy), 0.0, 0.75);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	NORMAL_MAP = vec3(0.5 + (UV.x - 0.5) * 0.35, 0.5, 1.0);
}
