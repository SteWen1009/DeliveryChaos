shader_type spatial;
render_mode world_vertex_coords, diffuse_burley, specular_schlick_ggx;

// Kleine Trümmer (Bretter, Steine, Blech, Schindeln): Flugbahn, ein Hüpfer und Liegenbleiben werden hier gerechnet,
// das kostet den Prozessor nichts. INSTANCE_CUSTOM = Anfangsgeschwindigkeit + Startzeit, COLOR = Flugzeit / 16, Drall / 32 + 0,5, Zufall, Helligkeit / 2
// Das Netz selbst darf keine Farben haben, sie würden damit malgenommen.

uniform float age = 0.0;
uniform sampler2D tex_c : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float uv_scale = 1.0;
uniform float rough = 0.95;
uniform float metal = 0.0;
uniform float glow = 0.0; // Schnee streut Licht, seine Schattenseite ist nie dunkel

varying float shade;

vec3 turn(vec3 p, vec3 k, float a) {
	return p * cos(a) + cross(k, p) * sin(a) + k * dot(k, p) * (1.0 - cos(a));
}

void vertex() {
	vec3 v = INSTANCE_CUSTOM.xyz;
	float t1 = COLOR.r * 16.0;
	float hop = min((9.8 * t1 - v.y) * 0.22, 2.4);
	float t2 = max(hop, 0.0) / 4.9;
	float t = clamp(age - INSTANCE_CUSTOM.w, 0.0, t1 + t2);
	float a = min(t, t1);
	float b = max(t - t1, 0.0);
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 at = p0 + v * a - vec3(0.0, 4.9 * a * a, 0.0) + vec3(v.x, 0.0, v.z) * 0.32 * b + vec3(0.0, hop * b - 4.9 * b * b, 0.0);
	vec3 axis = normalize(vec3(sin(COLOR.b * 41.0), 0.35 * cos(COLOR.b * 77.0), cos(COLOR.b * 41.0)) + vec3(0.0001));
	float ang = (COLOR.g - 0.5) * 32.0 * (t1 + t2 - t); // endet flach am Boden
	float on = step(INSTANCE_CUSTOM.w, age);
	VERTEX = at + turn(VERTEX - p0, axis, ang) * on;
	NORMAL = turn(NORMAL, axis, ang);
	TANGENT = turn(TANGENT, axis, ang);
	BINORMAL = turn(BINORMAL, axis, ang);
	UV = UV * uv_scale + vec2(fract(COLOR.b * 7.3), fract(COLOR.b * 3.1));
	shade = COLOR.a * 2.0;
}

void fragment() {
	ALBEDO = texture(tex_c, UV).rgb * tint * shade;
	EMISSION = ALBEDO * glow;
	NORMAL_MAP = texture(tex_n, UV).rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
}
