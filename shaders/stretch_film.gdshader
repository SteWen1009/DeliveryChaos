shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// Stretchfolie um eine Palette (Folienwickel): fast durchsichtig, an flachen Blickwinkeln deutlicher,
// leichte Wickelbänder und kräftiger Glanz. Farbe/Deckkraft kommen aus der Instanzfarbe.

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float band = 0.5 + 0.5 * sin(UV.y * 70.0 + sin(UV.x * 17.0) * 1.7);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(0.12 + fres * 0.5 + band * 0.07, 0.0, 0.78) * COLOR.a;
	ROUGHNESS = 0.07;
	SPECULAR = 0.9;
}
