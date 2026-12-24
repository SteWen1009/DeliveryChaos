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
			tex = noise_tex(0.09, 4, true, 71, 512, false, 6.0)
			scale = 5.0
		"grain":
			tex = noise_tex(0.12, 3, true, 72, 512, false, 5.0)
			scale = 3.0
		_:
			tex = noise_tex(0.25, 3, true, 73, 512, false, 3.0)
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


static func glow(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static var _tex_cache: Dictionary = {}


## Rauschtextur. Auflösung und Feinheit wachsen mit der Qualitätsstufe (Niedrig wie angegeben,
## ab Mittel vierfach bis 2048 und mit immer mehr feinen Oktaven) – die Strukturgröße bleibt gleich, es kommen
## nur feinere Details dazu.
static func noise_tex(freq: float, octaves: int, normal: bool, seed_v: int = 1, size: int = 512,
		cellular: bool = false, bump: float = 4.0) -> Texture2D:
	var q := clampi(Settings.lvl("tex"), 0, 3)
	var key := "%s|%s|%s|%s|%s|%s|%s|%d" % [freq, octaves, normal, seed_v, size, cellular, bump, q]
	if _tex_cache.has(key):
		return _tex_cache[key]
	# Schon einmal erzeugt? Dann von der Festplatte laden (sofort statt ~2 s pro Textur).
	var path := "user://texcache/v2_%s.png" % key.sha1_text()
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			img.generate_mipmaps(normal)
			var cached := ImageTexture.create_from_image(img)
			_tex_cache[key] = cached
			return cached
	var mult: Array[float] = [1.0, 4.0, 4.0, 4.0]
	var extra: Array[int] = [0, 4, 6, 8]
	var eff := mini(int(float(size) * mult[q]), 2048)
	var n := FastNoiseLite.new()
	if cellular:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	else:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = octaves + extra[q]
	n.frequency = freq * float(size) / float(eff)
	n.seed = seed_v
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = eff
	t.height = eff
	t.seamless = true
	t.as_normal_map = normal
	if normal:
		t.bump_strength = bump
	_tex_cache[key] = t
	var state := {"saved": false}
	t.changed.connect(func() -> void:
		if state["saved"]:
			return
		var im := t.get_image()
		if im == null or im.is_empty():
			return
		state["saved"] = true
		if OS.get_environment("DC_DEBUG").contains("texlog"):
			print("[WH] textur %dx%d erzeugt (%s)" % [eff, eff, key])
		var copy := im.duplicate() as Image
		WorkerThreadPool.add_task(func() -> void:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://texcache"))
			copy.save_png(path)))
	return t
