class_name Mats
extends RefCounted
## Materialfabrik: PBR-Materialien für Wagen, Figur und Welt.

static var _cache: Dictionary = {}


static func std(color: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _shared(key: String, builder: Callable) -> StandardMaterial3D:
	var k := key + "#" + str(Settings.active_quality)
	if not _cache.has(k):
		_cache[k] = builder.call()
	return _cache[k]


## Zusätzliche Feinstruktur (Kratzer, Maserung, Poren) als Triplanar-Normalmap – erst ab Hoch.
static func add_detail(m: StandardMaterial3D, kind: String) -> StandardMaterial3D:
	var q := Settings.active_quality
	if q < 1:
		return m
	var tex: Texture2D
	var scale := 4.0
	var strength: float = [0.0, 0.85, 1.1, 1.4][q]
	match kind:
		"scratch":
			tex = HallBuilder.noise_tex(0.09, 4, true, 71, 512, false, 6.0)
			scale = 5.0
		"grain":
			tex = HallBuilder.noise_tex(0.12, 3, true, 72, 512, false, 5.0)
			scale = 3.0
		_:
			tex = HallBuilder.noise_tex(0.25, 3, true, 73, 512, false, 3.0)
			scale = 22.0
			strength *= 0.7
	m.normal_enabled = true
	m.normal_texture = tex
	m.normal_scale = strength
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m


## Verzinktes/verchromtes Drahtmetall des Wagens.
static func zinc() -> StandardMaterial3D:
	return _shared("zinc", func():
		var m := std(Color(0.86, 0.88, 0.9), 0.24, 1.0)
		return add_detail(m, "scratch"))


static func steel_dark() -> StandardMaterial3D:
	return _shared("steel_dark", func():
		return add_detail(std(Color(0.1, 0.11, 0.125), 0.42, 0.85), "scratch"))


static func plastic_dark() -> StandardMaterial3D:
	return _shared("plastic_dark", func():
		return std(Color(0.05, 0.055, 0.06), 0.5, 0.0))


static func rubber() -> StandardMaterial3D:
	return _shared("rubber", func():
		return std(Color(0.025, 0.025, 0.028), 0.88, 0.0))


static func hub_plastic() -> StandardMaterial3D:
	return _shared("hub", func():
		return std(Color(0.62, 0.64, 0.68), 0.4, 0.0))


## Glänzender Kunststoff in Spielerfarbe (pro Wagen/Figur eine eigene Instanz).
static func plastic_color(c: Color) -> StandardMaterial3D:
	var m := std(c, 0.34, 0.0)
	m.clearcoat_enabled = true
	m.clearcoat = 0.55
	m.clearcoat_roughness = 0.18
	return m


## Stoff (Jacke, Mütze) in Spielerfarbe.
static func fabric_color(c: Color) -> StandardMaterial3D:
	var m := std(Color.from_hsv(c.h, c.s * 0.86, c.v * 0.8), 0.88, 0.0)
	m.rim_enabled = true
	m.rim = 0.12
	m.rim_tint = 0.5
	_weave(m, 0.7)
	return m


static func fabric(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := std(c, rough, 0.0)
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.5
	_weave(m, 0.6)
	return m


## Feine Gewebestruktur und Knitter (Triplanar-Normalmap, braucht keine Tangenten).
static func _weave(m: StandardMaterial3D, strength: float) -> void:
	var q := Settings.active_quality
	m.normal_enabled = true
	m.normal_texture = HallBuilder.noise_tex(0.06, 3, true, 3, 256, true, 3.0 + float(q) * 0.8)
	m.normal_scale = strength * (1.0 + 0.3 * float(q))
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(7.0, 7.0, 7.0)


static func skin(c: Color = Color(0.82, 0.60, 0.47)) -> StandardMaterial3D:
	var m := std(c, 0.52, 0.0)
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.65
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	add_detail(m, "pores")
	if Settings.active_quality >= 2:
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = 0.3
	return m


static func reflective() -> StandardMaterial3D:
	return _shared("reflective", func():
		var m := std(Color(0.78, 0.8, 0.82), 0.28, 0.75)
		m.emission_enabled = true
		m.emission = Color(0.55, 0.57, 0.6)
		m.emission_energy_multiplier = 0.22
		return m)


static func glow(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
