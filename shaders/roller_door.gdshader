shader_type spatial;

// Rolltor: waagerechte Lamellen, Fensterreihe, Gummidichtung, Schmutz unten. Ein Rolltor ist ein Quad (Breite x Höhe,
// Ursprung Mitte); "open_amount" hebt die Unterkante an (0 = zu, 1 = ganz aufgerollt).

instance uniform float open_amount = 0.0;
instance uniform vec3 door_col : source_color = vec3(0.62, 0.64, 0.68);
uniform float door_w = 4.0;
uniform float door_h = 4.0;

varying vec2 luv;

void vertex() {
	luv = vec2(UV.x * door_w, (1.0 - UV.y) * door_h);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	float lift = open_amount * door_h;
	if (luv.y < lift) {
		discard;
	}
	float y = luv.y;
	float x = luv.x;
	float s = fract(y / 0.115);
	float groove = smoothstep(0.0, 0.14, s) * (1.0 - smoothstep(0.86, 1.0, s));
	vec3 col = door_col * (0.7 + 0.3 * groove);

	// Fensterreihe nahe der Oberkante
	float wy = door_h - 0.74;
	if (y > wy && y < wy + 0.3) {
		float wc = fract(x / 0.85);
		if (wc > 0.08 && wc < 0.92) {
			col = vec3(0.035, 0.045, 0.06);
		}
	}
	// Gummidichtung unten
	if (y < lift + 0.14) {
		col = vec3(0.03);
	}
	// Schmutz: dunkler nach unten, senkrechte Laufspuren, Abrieb an den Seiten
	float dirt = smoothstep(2.0, 0.0, y - lift) * 0.55;
	float streak = hash11(floor(x * 9.0)) * smoothstep(3.0, 0.0, y) * 0.35;
	col *= 1.0 - dirt * 0.6 - streak;
	float side = smoothstep(0.0, 0.18, x) * smoothstep(0.0, 0.18, door_w - x);
	col *= 0.78 + 0.22 * side;

	ALBEDO = col;
	ROUGHNESS = mix(0.38, 0.62, groove);
	METALLIC = 0.45;
	NORMAL_MAP = vec3(0.5, 0.5 + (s - 0.5) * 0.35 * (1.0 - step(y, lift)), 1.0);
	NORMAL_MAP_DEPTH = 1.0;
}
