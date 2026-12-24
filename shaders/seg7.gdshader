shader_type spatial;
render_mode cull_back;

// Rote LED-Anzeige des Zünders: Sekunden und Hundertstel (SS:HH) als 7-Segment-Ziffern.

instance uniform float secs = 45.0;
instance uniform float on = 1.0;
uniform vec3 led : source_color = vec3(1.0, 0.05, 0.02);
uniform float energy = 4.5;

float bar(vec2 p, vec2 c, vec2 h) {
	vec2 d = abs(p - c) - h;
	return 1.0 - smoothstep(-0.012, 0.022, max(d.x, d.y));
}

float digit(vec2 p, int d) {
	int m[10] = {63, 6, 91, 79, 102, 109, 125, 7, 127, 111};
	int b = m[clamp(d, 0, 9)];
	p.x -= (p.y - 0.5) * 0.10;
	float r = 0.0;
	const float w = 0.055;
	if ((b & 1) != 0) r = max(r, bar(p, vec2(0.5, 0.90), vec2(0.23, w)));
	if ((b & 2) != 0) r = max(r, bar(p, vec2(0.80, 0.70), vec2(w, 0.155)));
	if ((b & 4) != 0) r = max(r, bar(p, vec2(0.80, 0.30), vec2(w, 0.155)));
	if ((b & 8) != 0) r = max(r, bar(p, vec2(0.5, 0.10), vec2(0.23, w)));
	if ((b & 16) != 0) r = max(r, bar(p, vec2(0.20, 0.30), vec2(w, 0.155)));
	if ((b & 32) != 0) r = max(r, bar(p, vec2(0.20, 0.70), vec2(w, 0.155)));
	if ((b & 64) != 0) r = max(r, bar(p, vec2(0.5, 0.50), vec2(0.23, w)));
	return r;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y) * vec2(4.6, 1.24) - vec2(0.05, 0.12);
	float s = clamp(secs, 0.0, 99.99);
	int si = int(floor(s));
	int hi = int(floor(fract(s) * 100.0));
	float lit = 0.0;
	float ghost = 0.0;
	int ds[4] = {si / 10, si % 10, hi / 10, hi % 10};
	float xs[4] = {0.0, 1.02, 2.46, 3.48};
	for (int i = 0; i < 4; i++) {
		vec2 p = uv - vec2(xs[i], 0.0);
		if (p.x > 0.0 && p.x < 1.02 && p.y > 0.0 && p.y < 1.0) {
			lit = digit(p, ds[i]);
			ghost = digit(p, 8);
		}
	}
	float colon = max(1.0 - smoothstep(0.06, 0.09, length(uv - vec2(2.25, 0.32))), 1.0 - smoothstep(0.06, 0.09, length(uv - vec2(2.25, 0.68))));
	lit = max(lit, colon * step(0.35, fract(s)));
	ALBEDO = vec3(0.012, 0.004, 0.004) + led * ghost * 0.02;
	ROUGHNESS = 0.12;
	EMISSION = led * lit * energy * on;
}
