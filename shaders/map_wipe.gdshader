shader_type canvas_item;
render_mode unshaded;

// Kartenwechsel im Menü: Von der Figur aus läuft eine Druckwelle über das alte Bild und gibt die neue Karte frei.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float progress = 0.0;
uniform vec2 center = vec2(0.5, 0.55);
uniform vec4 glow : source_color = vec4(1.0, 0.6, 0.2, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 d = (UV - center) * vec2(aspect, 1.0);
	vec2 e = d / max(length(d), 0.0001);
	// unruhige Front wie bei einer Staubwalze
	float rough = (noise(e * 2.6 + vec2(10.0, 7.0 + progress * 2.0)) - 0.5) * 0.10 + (noise(e * 8.0 + vec2(30.0, 21.0 + progress * 5.0)) - 0.5) * 0.035;
	float r = length(d);
	float front = progress * 1.75 - 0.14 + rough * smoothstep(0.0, 0.25, progress);
	float x = r - front;
	vec2 dir = d / max(r, 0.0001) / vec2(aspect, 1.0);
	// vor der Front staucht sich das alte Bild, dahinter schwappt das neue nach
	float push = exp(-pow(x / 0.075, 2.0)) * 0.040 * smoothstep(0.0, 0.12, progress);
	vec3 old = texture(TEXTURE, UV - dir * push).rgb;
	vec3 fresh = textureLod(screen, SCREEN_UV - dir * push * 0.8, 0.0).rgb;
	float k = smoothstep(-0.022, 0.022, x);
	float rim = 0.8 * exp(-pow(x / 0.011, 2.0)) + 0.30 * exp(-pow(x / 0.06, 2.0));
	// Funken fliegen mit der Front nach außen
	float spark = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = d * (34.0 + 22.0 * float(i)) - normalize(d + 0.0001) * progress * (30.0 + 16.0 * float(i));
		vec2 cell = floor(q);
		vec2 o = vec2(hash(cell + float(i) * 7.0), hash(cell + 3.7)) * 0.7 + 0.15;
		float size = 0.05 + 0.13 * pow(hash(cell + 9.1), 3.0);
		spark += smoothstep(size, size * 0.2, length(fract(q) - o)) * step(0.45, hash(cell + 5.3));
	}
	spark *= exp(-pow((x + 0.02) / 0.075, 2.0)) * 1.6;
	float power = smoothstep(0.0, 0.06, progress) * smoothstep(1.0, 0.70, progress);
	COLOR = vec4(mix(fresh, old, k) + glow.rgb * (rim * 0.85 + spark) * power, 1.0);
}
