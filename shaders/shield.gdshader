shader_type spatial;
// Schutzschild um den Wagen: am Rand sichtbar, in der Mitte fast unsichtbar, mit feinem Wabenmuster. hit = eben einen Knall geschluckt.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.30, 1.0, 0.62);
uniform float power = 1.0;
uniform float hit = 0.0;
varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float hex(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(mod(p, 1.0) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec2 uv = vec2(atan(lp.z, lp.x) * 3.2, lp.y * 4.2);
	float cell = 1.0 - smoothstep(0.02, 0.09, hex(uv));
	float band = 0.5 + 0.5 * sin(lp.y * 5.0 - TIME * 2.4);
	float e = f * 0.55 + cell * (0.03 + 0.10 * f + 0.05 * band * band) + hit * (0.35 + 0.6 * cell + f);
	ALBEDO = tint * e * power * 1.6;
	ALPHA = clamp(e * power, 0.0, 1.0);
}
