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
	var k := key + "#" + str(Settings.lvl("tex")) + "g" + str(Settings.lvl("gi"))
	if not _cache.has(k):
		_cache[k] = builder.call()
	return _cache[k]


static func _photo_tex(kind: String, map_name: String) -> Texture2D:
	var key := "photo/%s/%s" % [kind, map_name]
	if not _cache.has(key):
		var path := "res://assets/textures/%s/%s.jpg" % [kind, map_name]
		_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _cache[key]


## Material aus echten Foto-Texturen (ambientCG, CC0): Farbe, Normalmap, Rauheit (bei Metall auch Metallizität).
## scale = Kacheln pro Meter (Triplanar), world = Weltkoordinaten (nur für ruhende Objekte).
static func photo(kind: String, tint: Color = Color.WHITE, scale: float = 1.0, world: bool = false,
		metallic: float = 0.0, rough: float = 1.0, normal_strength: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _photo_tex(kind, "color")
	m.albedo_color = tint
	m.roughness_texture = _photo_tex(kind, "rough")
	m.roughness = rough
	m.metallic = metallic
	var nt := _photo_tex(kind, "normal")
	if nt != null:
		m.normal_enabled = true
		m.normal_texture = nt
		m.normal_scale = normal_strength
	if metallic > 0.0 and kind == "metal":
		m.metallic_texture = _photo_tex(kind, "metal")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3(scale, scale, scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Zusätzliche Feinstruktur (Kratzer, Maserung, Poren) als Triplanar-Normalmap – erst ab Hoch.
static func add_detail(m: StandardMaterial3D, kind: String) -> StandardMaterial3D:
	var q := Settings.lvl("tex")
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
		# Mit SDFGI spiegelt Metall die helle Umgebung viel stärker: Aufhellung zurücknehmen, sonst "leuchtet" der Korb
		var k := 2.6 if Settings.lvl("gi") == 0 else 1.55
		var m := photo("metal", Color(k, k * 1.02, k * 1.08), 5.0, false, 1.0, 0.7, 0.8)
		m.metallic_texture = null
		return m)


static func steel_dark() -> StandardMaterial3D:
	return _shared("steel_dark", func():
		return photo("metal", Color(0.2, 0.21, 0.24), 5.0, false, 0.85, 0.9, 0.9))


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
	# Das Gewebefoto ist mittelgrau, daher die Spielerfarbe aufhellen, damit sie leuchtet
	var base := Color(c.r * 2.3, c.g * 2.3, c.b * 2.3)
	var m := photo("fabric", base, 4.2, false, 0.0, 1.0, 0.55)
	m.rim_enabled = true
	m.rim = 0.12
	m.rim_tint = 0.5
	return m


static func fabric(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := photo("fabric", Color(c.r * 2.3, c.g * 2.3, c.b * 2.3), 4.2, false, 0.0, rough, 0.5)
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.5
	return m


## Feine Gewebestruktur und Knitter (Triplanar-Normalmap, braucht keine Tangenten).
static func _weave(m: StandardMaterial3D, strength: float) -> void:
	var q := Settings.lvl("tex")
	m.normal_enabled = true
	m.normal_texture = HallBuilder.noise_tex(0.06, 3, true, 3, 256, true, 3.0 + float(q) * 0.8)
	m.normal_scale = strength * (1.0 + 0.3 * float(q))
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(7.0, 7.0, 7.0)


## Haar: feine senkrechte Strähnen (gestreckte Triplanar-Normalmap) und weicher Glanzsaum.
static func hair(c: Color) -> StandardMaterial3D:
	var m := std(c, 0.52, 0.0)
	m.rim_enabled = true
	m.rim = 0.4
	m.rim_tint = 0.35
	if Settings.lvl("tex") >= 1:
		m.normal_enabled = true
		m.normal_texture = HallBuilder.noise_tex(0.12, 3, true, 72, 512, false, 6.0)
		m.normal_scale = 1.1
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(55.0, 4.0, 55.0)
	return m


## Haut-Shader für Kopf (head = 1) und Hals (head = 0): Wangenröte, Augenschatten, Bartschatten, Poren, Streulicht.
static func skin_shader(c: Color, head: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/skin.gdshader")
	m.set_shader_parameter("tone", c)
	m.set_shader_parameter("head", head)
	m.set_shader_parameter("pores", HallBuilder.noise_tex(0.3, 2, false, 73, 512))
	m.set_shader_parameter("mottle", HallBuilder.noise_tex(0.05, 3, false, 5, 256))
	m.set_shader_parameter("pore_strength", 0.0 if Settings.lvl("tex") < 1 else 0.9)
	m.set_shader_parameter("stubble", 0.3)
	return m


static func skin(c: Color = Color(0.82, 0.60, 0.47)) -> StandardMaterial3D:
	var m := std(c, 0.52, 0.0)
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.65
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	add_detail(m, "pores")
	if Settings.lvl("tex") >= 2:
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
