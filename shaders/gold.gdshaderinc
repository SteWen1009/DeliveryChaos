// Goldadern im Fels: breite Bänder aus hellem Quarz, darin verästeltes Gold und einzelne Körner. Alles in Weltkoordinaten.

float gh(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

uniform sampler2D gold_noise : filter_linear, repeat_enable;  // R = Zufallswert, G = derselbe Wert eine Schicht höher (64 x 64)

// weiches 3D-Rauschen 0..1 aus einem Texturzugriff
float gn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 t = textureLod(gold_noise, (i.xz + vec2(37.0, 17.0) * i.y + f.xz + 0.5) / 64.0, 0.0).rg;
	return mix(t.x, t.y, f.y);
}

// amount: 0 = nichts, 1 = Mutterader. Liefert x = Gold, y = Quarz, z = feine Körnung (für Glanz und Farbe)
vec3 gold_vein(vec3 p, float amount) {
	vec3 w = vec3(gn(p * 0.55 + 7.0), gn(p * 0.55 + 19.0), gn(p * 0.55 + 31.0)) - 0.5;
	float fine = gn(p * 5.3);
	float mid = gn(p * 2.1 + 4.0);
	vec3 q = p + w * 2.6;
	q.y *= 1.5;
	float a = abs(gn(q * 0.17 + 3.0) - 0.5) * 2.0;           // große, seltene Adern
	float b = abs(gn(q * 0.43 + 11.0) - 0.5) * 2.0;          // dünnes Geäst
	float patchy = smoothstep(0.62 - 0.55 * amount, 0.95 - 0.55 * amount, gn(p * 0.11 + 23.0));
	float wa = 0.10 * amount * amount + 0.022 * amount;
	float wb = 0.055 * amount * patchy;
	float edge = (fine - 0.5) * 0.05 + (mid - 0.5) * 0.06;
	float da = (a + edge) / max(wa, 0.001);
	float db = (b + edge) / max(wb, 0.001);
	float quartz = max(1.0 - smoothstep(1.15, 1.7, da), (1.0 - smoothstep(1.1, 1.6, db)) * step(0.02, wb));
	float core = max(1.0 - smoothstep(0.75, 1.05, da + (mid - 0.5) * 0.9), (1.0 - smoothstep(0.7, 1.0, db + (mid - 0.5) * 0.7)) * step(0.02, wb));
	// Körner rund um die Adern
	float near = clamp(1.0 - (min(da, db) - 1.0) * 0.14, 0.0, 1.0) * smoothstep(0.1, 0.5, amount);
	float speck = smoothstep(0.80 - 0.16 * near, 0.86 - 0.16 * near, gn(p * 7.7 + 2.0)) * near;
	return vec3(clamp(max(core, speck), 0.0, 1.0), clamp(quartz, 0.0, 1.0), fine);
}
