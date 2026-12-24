shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// Tannenäste aus Fotozweigen, mit Schnee auf der Oberseite. Eckfarbe R = Abstand vom Stamm (bewegt sich mehr), G = Zufall.

uniform sampler2D twig : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float snow = 1.0;

varying vec3 wp;
varying float up;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.1 + wp.x * 0.35 + wp.z * 0.22;
	VERTEX.y += sin(t + COLOR.g * 6.0) * 0.035 * COLOR.r * COLOR.r;
	VERTEX.x += sin(t * 0.7) * 0.02 * COLOR.r * COLOR.r;
	up = COLOR.b;
}

void fragment() {
	vec4 t = texture(twig, UV);
	float a = t.a;
	// weiter weg wird die Kante großzügiger, sonst werden ferne Bäume kahl
	a *= 1.0 + 0.35 * clamp(-VERTEX.z / 40.0, 0.0, 2.0);
	vec4 n = texture(noise, wp.xz / 1.3 + wp.y * 0.21);
	vec4 m = texture(noise, wp.zx / 0.37 + wp.y * 0.4);
	float s = smoothstep(0.40, 0.58, n.g * 0.60 + m.g * 0.40 + (up - 0.5) * 0.22) * snow;
	if (up > 0.95) s = 0.35 + 0.4 * s;  // Wipfel
	else if (!FRONT_FACING) s *= 0.10;  // Unterseite
	vec3 col = t.rgb * mix(0.55, 1.15, COLOR.r) * (0.75 + 0.5 * COLOR.g);
	ALBEDO = mix(col, vec3(0.735, 0.82, 0.93) * (0.80 + 0.35 * t.g + 0.1 * m.b), s);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	nw.y = up > 0.95 ? abs(nw.y) : max(nw.y, -0.35);  // der Wipfel ist von beiden Seiten hell, unten kommt Licht vom Schnee
	NORMAL = normalize((VIEW_MATRIX * vec4(nw + vec3(0.0, 0.56, 0.0), 0.0)).xyz);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.05, 0.08, 0.03) * (1.0 - s) + vec3(0.12) * s;
}
