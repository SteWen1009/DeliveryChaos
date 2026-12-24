shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Lackiertes Blech (Container, Tanks, Stahlbau): Farbe pro Objekt, Rost aus einem Fotoscan an Kanten und in Bodennähe,
// Laufspuren, Staub, Schweißnähte und Aufschriften, die der Wellung folgen.

uniform sampler2D rust_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D logos : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float seams = 0.0;
uniform float base_rough = 0.42;
instance uniform vec4 paint : source_color = vec4(0.2, 0.3, 0.45, 1.0);
instance uniform vec4 ink : source_color = vec4(0.85, 0.85, 0.82, 1.0);
instance uniform vec4 info = vec4(0.0, 0.35, -1.0, 1.0); // Zufall, Rostmenge, Aufschrift (0-15), Schmutz

varying vec3 op;
varying float vert;  // 1 = senkrechte Fläche (nur dort läuft Regenwasser)

void vertex() {
	op = VERTEX;
	vert = 1.0 - smoothstep(0.35, 0.7, abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).y));
}

void fragment() {
	vec2 uv = UV + info.x * vec2(3.17, 7.31);
	vec4 na = texture(noise, uv * 0.11);
	vec4 nb = texture(noise, uv * 0.47 + 0.3);
	vec3 rc = texture(rust_c, uv * 0.42).rgb;
	float chip = rc.b - rc.r * 0.55;                       // hoch = Farbe hält, niedrig = Rost
	float edge = COLOR.r;
	float low = 1.0 - smoothstep(0.0, 0.7, op.y);
	float amount = info.y * (0.55 + 1.1 * na.r) + edge * 0.30 + low * 0.10;
	float rust = smoothstep(0.02, -0.10, chip - amount * 0.40 + 0.26) * smoothstep(0.38, 0.62, nb.g + amount * 0.5 - 0.20);

	vec3 col = paint.rgb * (0.86 + 0.34 * (na.g - 0.5) + 0.22 * (nb.b - 0.5));
	// ausgeblichen, Staub, Regenläufer
	float streak = texture(noise, vec2(uv.x * 0.9, uv.y * 0.07)).g;
	streak = smoothstep(0.52, 0.86, streak) * vert;
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.08 + 0.012, 0.16);
	col *= 1.0 - streak * 0.26 * info.w;
	vec3 dust = vec3(0.22, 0.185, 0.14);
	col = mix(col, dust, clamp((low * 0.55 + (nb.g - 0.5) * 0.5) * 0.55 * info.w, 0.0, 0.6));
	float rough = base_rough + 0.22 * (nb.g - 0.3) + streak * 0.12;

	// Aufschrift
	if (FRONT_FACING && info.z > -0.5 && UV2.x >= 0.0 && UV2.x <= 1.0 && UV2.y >= 0.0 && UV2.y <= 1.0) {
		float i = floor(info.z + 0.5);
		vec2 cell = vec2(mod(i, 2.0), floor(i / 2.0));
		vec2 l = (cell + vec2(UV2.x, 1.0 - UV2.y)) * vec2(0.5, 0.125);
		float a = texture(logos, l).r * mix(0.55, 0.95, smoothstep(0.32, 0.55, nb.b));
		col = mix(col, ink.rgb * (0.88 + 0.2 * (na.b - 0.5)), a);
	}
	// Schweißnähte
	if (seams > 0.5) {
		vec2 s = vec2(abs(fract(UV.x / 2.45) - 0.5) * 2.45, abs(fract(UV.y / 1.75) - 0.5) * 1.75);
		float d = min(1.225 - s.x, 0.875 - s.y);
		float w = fwidth(d) + 0.0005;
		float line = 1.0 - smoothstep(0.012, 0.018 + w, d);
		col *= 1.0 - line * 0.35;
		rust = max(rust, (1.0 - smoothstep(0.0, 0.09, d)) * smoothstep(0.55, 0.75, nb.r + info.y * 0.2) * 0.8);
	}
	// Rostläufer unter Roststellen
	float run = smoothstep(0.56, 0.8, texture(noise, vec2(uv.x * 1.3, uv.y * 0.10 + 0.5)).b) * clamp(amount * 1.1, 0.0, 1.0) * vert;
	col = mix(col, vec3(0.23, 0.095, 0.035), run * 0.36);

	vec3 rusty = mix(rc * vec3(1.0, 0.86, 0.76), vec3(0.12, 0.05, 0.022), 0.42) * 0.82;
	ALBEDO = mix(col, rusty, rust);
	ROUGHNESS = clamp(mix(rough, 0.86, rust), 0.08, 1.0);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.35, rust);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(rust_n, uv * 0.42).rgb, 0.18 + 0.82 * rust);
	NORMAL_MAP_DEPTH = 0.7;
}
