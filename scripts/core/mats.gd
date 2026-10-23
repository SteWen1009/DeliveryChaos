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
	if not _cache.has(key):
		_cache[key] = builder.call()
	return _cache[key]


## Verzinktes/verchromtes Drahtmetall des Wagens.
static func zinc() -> StandardMaterial3D:
	return _shared("zinc", func():
		var m := std(Color(0.86, 0.88, 0.9), 0.24, 1.0)
		return m)


static func steel_dark() -> StandardMaterial3D:
	return _shared("steel_dark", func():
		return std(Color(0.1, 0.11, 0.125), 0.42, 0.85))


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
	var m := std(c, 0.82, 0.0)
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	return m


static func fabric(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := std(c, rough, 0.0)
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.5
	return m


static func skin(c: Color = Color(0.82, 0.60, 0.47)) -> StandardMaterial3D:
	var m := std(c, 0.52, 0.0)
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.65
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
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
