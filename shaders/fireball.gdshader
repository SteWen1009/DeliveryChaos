shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled;

// Volumetrischer Feuerball: Strahlen laufen durch eine verrauschte Kugel. Innen glühend (Schwarzkörperfarben),
// außen kühlt er zu schwarzem Rauch ab, der von der Sonne beleuchtet wird, aufsteigt und sich auflöst.

uniform sampler3D vol : repeat_enable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float age = 0.0;
uniform float seed = 0.0;
uniform int steps = 44;
uniform vec3 sun_dir = vec3(-0.6, 0.35, 0.7);
uniform vec3 sun_col = vec3(3.2, 2.3, 1.5);
uniform vec3 amb_col = vec3(0.42, 0.47, 0.55);

varying vec3 lp;
varying vec3 cam_l;
varying vec3 sun_l;

void vertex() {
	lp = VERTEX;
	mat4 inv = inverse(MODEL_MATRIX);
	cam_l = (inv * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	sun_l = normalize(mat3(inv) * sun_dir);
}

float dens(vec3 p, out float n) {
	vec3 q = p * 0.62 + vec3(seed, seed * 1.7 - age * 0.10, seed * 0.6);
	float a = texture(vol, q).r;
	float b = texture(vol, q * 2.7 + vec3(0.3, -age * 0.16, 0.1)).r;
	float c = texture(vol, q * 6.3 + vec3(0.7, -age * 0.22, 0.4)).r;
	n = a * 0.56 + b * 0.29 + c * 0.15;
	float r = length(p * vec3(1.0, 1.0 - 0.12 * min(age, 1.0), 1.0));
	float grow = 1.0 - exp(-age * 7.5);
	float edge = mix(0.10, 0.74, grow) + 0.05 * min(age, 3.0);
	float d = edge - r + (n - 0.5) * 1.5;
	float fade = smoothstep(1.6, 6.5, age);
	return smoothstep(0.0, 0.16, d - fade * 0.95) * (1.0 - smoothstep(0.88, 1.0, r));
}

vec3 fire(float t) {
	// t 0..1.6 -> dunkelrot, orange, gelb, weiß
	vec3 c = vec3(0.55, 0.07, 0.008) * smoothstep(0.02, 0.40, t);
	c += vec3(1.55, 0.42, 0.035) * smoothstep(0.30, 0.75, t);
	c += vec3(2.6, 1.35, 0.32) * smoothstep(0.65, 1.05, t);
	c += vec3(5.5, 4.2, 2.4) * smoothstep(1.0, 1.55, t);
	return c;
}

void fragment() {
	vec3 rd = normalize(lp - cam_l);
	float b = dot(cam_l, rd);
	float disc = b * b - dot(cam_l, cam_l) + 1.0;
	if (disc <= 0.0) {
		discard;
	}
	float sq = sqrt(disc);
	float t0 = max(-b - sq, 0.0);
	float t1 = -b + sq;
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 1.0)).xyz;
	vec3 sl = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	t1 = min(t1, dot(sl - cam_l, rd));
	if (t1 <= t0) {
		discard;
	}
	float dt = (t1 - t0) / float(steps);
	float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))) + age * 7.0);
	float tr = 1.0;
	vec3 acc = vec3(0.0);
	float t = t0 + dt * jit;
	float heat0 = 0.55 * exp(-age * 9.0) + 1.12 * exp(-age * 1.05);
	for (int i = 0; i < steps; i++) {
		vec3 p = cam_l + rd * t;
		float n;
		float d = dens(p, n);
		if (d > 0.01) {
			float r = length(p);
			float heat = heat0 * (1.10 - r * 0.62) + (n - 0.50) * 2.6 * exp(-age * 0.4) - 0.17 * age;
			float n2;
			float sh = dens(p + sun_l * 0.13, n2) + dens(p + sun_l * 0.30, n2);
			float light = exp(-sh * 1.7);
			vec3 smoke = mix(vec3(0.030, 0.027, 0.025), vec3(0.10, 0.095, 0.09), smoothstep(0.5, 5.0, age));
			vec3 e = smoke * (sun_col * light * 2.1 + amb_col * (0.75 + 0.5 * p.y));
			e += fire(clamp(heat, 0.0, 1.6));
			float a = 1.0 - exp(-d * dt * 11.0);
			acc += tr * a * e;
			tr *= 1.0 - a;
			if (tr < 0.02) {
				break;
			}
		}
		t += dt;
	}
	ALBEDO = acc;
	ALPHA = 1.0 - tr;
	PREMUL_ALPHA_FACTOR = 1.0;
}
