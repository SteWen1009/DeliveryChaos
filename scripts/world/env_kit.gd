class_name EnvKit
extends RefCounted
## Umgebung, Licht und Grafikstufen. Jede Option (Texturen, Schatten, SDFGI, Volumennebel, SSAO, Spiegelungen,
## Bloom, Kantenglättung, Auflösung) hat ihre eigene Stufe in Settings.active und wird hier einzeln umgesetzt.

# SDFGI je Stufe (1 Niedrig .. 4 Ultra): Kaskaden, kleinste Zellgröße (m), Höhenauflösung, Strahlen, Lichtupdate
const GI_CASCADES: Array[int] = [0, 2, 3, 4, 5]
const GI_CELL: Array[float] = [0.0, 1.0, 0.6, 0.4, 0.28]
const GI_RAYS: Array[int] = [0, RenderingServer.ENV_SDFGI_RAY_COUNT_8, RenderingServer.ENV_SDFGI_RAY_COUNT_16,
	RenderingServer.ENV_SDFGI_RAY_COUNT_32, RenderingServer.ENV_SDFGI_RAY_COUNT_64]
const GI_UPDATE: Array[int] = [0, RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES,
	RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES, RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_2_FRAMES,
	RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_1_FRAME]
const GI_ENERGY: Array[float] = [0.0, 1.0, 1.0, 1.0, 1.0]

# Volumennebel je Stufe: Dichte, Reichweite, Voxelraster (Breite/Höhe, Tiefe)
const FOG_DENSITY: Array[float] = [0.0, 0.0012, 0.0016, 0.002, 0.0024]
const FOG_LENGTH: Array[float] = [0.0, 60.0, 80.0, 100.0, 130.0]
const FOG_GRID: Array[int] = [0, 40, 64, 96, 128]
const FOG_DEPTH: Array[int] = [0, 40, 64, 96, 128]


## Himmel und Sonne je Karte: Himmelsfoto, Richtung zur Sonne (passt zum Foto) und Höhe in Grad, Farbe, Stärke, Anteil im Dunst.
## Industriehof: tief im Südwesten. Lagerhalle: höher, fällt schräg durch Lichtbänder, Fenster und Tore.
## Goldmine: Vormittagssonne von vorn auf den Goldberg (photo = wo sie im Himmelsfoto steht, der Himmel wird passend gedreht). Bergdorf: Die Sonne ist weg, nur der letzte rosa Schein liegt noch auf den Bergen.
const LOOK: Array[Dictionary] = [
	{"sky": "sky", "az": Vector2(-0.645, 0.764), "elev": 23.0, "color": Color(1.0, 0.83, 0.64), "sun": 4.3, "vol": 0.75},
	{"sky": "sky", "az": Vector2(-0.80, 0.60), "elev": 39.0, "color": Color(1.0, 0.89, 0.74), "sun": 9.0, "vol": 1.6},
	{"sky": "sky_day", "az": Vector2(0.722, 0.692), "photo": Vector2(-0.560, 0.828), "elev": 47.9, "color": Color(1.0, 0.93, 0.82), "sun": 4.6, "vol": 0.8},
	{"sky": "sky_dusk", "az": Vector2(-0.628, 0.778), "elev": 15.0, "color": Color(1.0, 0.56, 0.44), "sun": 1.0, "vol": 0.3},
]


static func hall() -> bool:
	return Maps.current == Maps.HALL


static func look() -> Dictionary:
	return LOOK[Maps.current]


static func sun_dir() -> Vector3:
	var az: Vector2 = look()["az"]
	var e := deg_to_rad(float(look()["elev"]))
	return Vector3(az.x * cos(e), sin(e), az.y * cos(e)).normalized()


static func make_environment() -> Environment:
	var env := Environment.new()
	var gi := Settings.lvl("gi")
	var fog := Settings.lvl("fog")
	var ao := Settings.lvl("ao")
	var ssr := Settings.lvl("ssr")
	# Himmel: HDR-Foto (Poly Haven, CC0) – liefert Licht, Farbe und Spiegelungen
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/hdr/%s.hdr" % look()["sky"])
	sm.energy_multiplier = 1.0
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if Settings.lvl("tex") < 2 else Sky.RADIANCE_SIZE_512
	env.sky = sky
	if look().has("photo"):
		var from: Vector2 = look()["photo"]
		var to: Vector2 = look()["az"]
		env.sky_rotation = Vector3(0, atan2(to.x, to.y) - atan2(from.x, from.y), 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_agx_contrast = 1.42
	env.tonemap_agx_white = 14.0

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.0
	env.adjustment_saturation = 1.14

	env.glow_enabled = Settings.lvl("bloom") >= 1
	env.glow_intensity = 0.42
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.5
	env.glow_hdr_scale = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 0.3)
	env.set_glow_level(2, 0.7)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.5)

	env.ssao_enabled = ao >= 1
	env.ssao_radius = 1.3
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.12
	env.ssil_enabled = ao >= 4
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.7

	env.ssr_enabled = ssr >= 1
	env.ssr_max_steps = [0, 32, 64, 128][clampi(ssr, 0, 3)]
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 1.6
	env.ssr_depth_tolerance = 0.5

	# Feuchte Abendluft: Ferne wird heller und wärmer
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.66, 0.66, 0.68)
	env.fog_light_energy = 0.75
	env.fog_sun_scatter = 0.10
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.5

	# Dunst: macht Sonnenstrahlen durch Dach und Regale sichtbar
	env.volumetric_fog_enabled = fog >= 1
	if fog >= 1:
		env.volumetric_fog_density = FOG_DENSITY[fog]
		env.volumetric_fog_albedo = Color(0.95, 0.92, 0.88)
		env.volumetric_fog_anisotropy = 0.62
		env.volumetric_fog_length = FOG_LENGTH[fog]
		env.volumetric_fog_ambient_inject = 0.1
		env.volumetric_fog_sky_affect = 0.15
		env.volumetric_fog_gi_inject = 0.4 if gi >= 1 else 0.0
		env.volumetric_fog_temporal_reprojection_enabled = fog >= 2
		env.volumetric_fog_detail_spread = 2.0

	env.sdfgi_enabled = gi >= 1
	if gi >= 1:
		env.sdfgi_cascades = GI_CASCADES[gi]
		env.sdfgi_min_cell_size = GI_CELL[gi]
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
		env.sdfgi_use_occlusion = gi >= 3
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.4
		env.sdfgi_energy = GI_ENERGY[gi]
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	match Maps.current:
		Maps.HALL: _indoor(env, gi, fog)
		Maps.MINE: _desert(env, fog)
		Maps.VILLAGE: _winter(env, gi, fog)
	return env


## Goldmine: klare, heiße Luft; die Ferne verschwimmt in hellem Staub.
static func _desert(env: Environment, fog: int) -> void:
	env.tonemap_exposure = 0.80
	env.tonemap_agx_contrast = 1.55
	env.sdfgi_bounce_feedback = 0.25
	env.adjustment_saturation = 1.06
	env.fog_light_color = Color(0.80, 0.70, 0.60)
	env.fog_light_energy = 0.9
	env.fog_density = 0.0008
	env.fog_aerial_perspective = 0.2
	if fog >= 1:
		env.volumetric_fog_density = FOG_DENSITY[fog] * 0.8
		env.volumetric_fog_albedo = Color(0.97, 0.88, 0.76)


## Bergdorf: blaue Stunde. Der Schnee holt viel Licht vom Himmel, die Laternen stehen als Lichthöfe in der kalten Luft.
static func _winter(env: Environment, gi: int, fog: int) -> void:
	env.background_energy_multiplier = 1.0
	env.tonemap_exposure = 0.80
	env.tonemap_agx_contrast = 1.62
	env.adjustment_saturation = 1.22
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.25
	env.ssao_intensity = 2.6
	env.ssao_light_affect = 0.2
	env.fog_light_color = Color(0.46, 0.52, 0.70)
	env.fog_light_energy = 0.55
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.45
	if gi >= 1:
		env.sdfgi_bounce_feedback = 0.3  # weißer Boden: sonst schaukelt sich das Licht auf
	if fog >= 1:
		env.volumetric_fog_density = FOG_DENSITY[fog] * 1.1
		env.volumetric_fog_albedo = Color(0.88, 0.92, 1.0)
		env.volumetric_fog_anisotropy = 0.35
		env.volumetric_fog_length = minf(FOG_LENGTH[fog], 90.0)


## Lagerhalle: kein Außendunst, dafür staubige Luft, in der die Sonnenstrahlen stehen; die Kamera ist heller eingestellt.
static func _indoor(env: Environment, gi: int, fog: int) -> void:
	env.tonemap_exposure = 1.08
	env.tonemap_agx_contrast = 1.5
	env.fog_enabled = false
	env.adjustment_saturation = 1.10
	env.glow_hdr_threshold = 2.2
	env.glow_intensity = 0.36
	env.ssao_radius = 1.5
	env.ssao_intensity = 3.2
	env.ssao_light_affect = 0.45  # viele Lampen von überall: sonst fehlt der Schatten unter Kisten und Regalen
	if gi < 1:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.80, 0.86, 0.95)
		env.ambient_light_energy = 0.55
	else:
		env.sdfgi_use_occlusion = false  # gibt an den hohen Wänden sonst sichtbare Streifen
		env.sdfgi_bounce_feedback = 0.55
		env.sdfgi_energy = 1.25
	if fog >= 1:
		env.volumetric_fog_density = FOG_DENSITY[fog] * 1.9
		env.volumetric_fog_albedo = Color(0.94, 0.93, 0.90)
		env.volumetric_fog_anisotropy = 0.45
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_length = minf(FOG_LENGTH[fog], 90.0)


## Globale Qualitätsschalter der Engine für Nebel, SDFGI und SSAO (gelten für alle Umgebungen).
static func apply_global(_vp: Viewport = null) -> void:
	var gi := Settings.lvl("gi")
	if gi >= 1:
		RenderingServer.environment_set_sdfgi_ray_count(GI_RAYS[gi])
		RenderingServer.environment_set_sdfgi_frames_to_update_light(GI_UPDATE[gi])
		RenderingServer.environment_set_sdfgi_frames_to_converge(
			RenderingServer.ENV_SDFGI_CONVERGE_IN_10_FRAMES if gi >= 3 else RenderingServer.ENV_SDFGI_CONVERGE_IN_30_FRAMES)
	var fog := Settings.lvl("fog")
	if fog >= 1:
		RenderingServer.environment_set_volumetric_fog_volume_size(FOG_GRID[fog], FOG_DEPTH[fog])
		RenderingServer.environment_set_volumetric_fog_filter_active(fog >= 2)
	var ao := Settings.lvl("ao")
	if ao >= 1:
		var qualities: Array[int] = [RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
			RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
			RenderingServer.ENV_SSAO_QUALITY_HIGH]
		RenderingServer.environment_set_ssao_quality(qualities[ao] as RenderingServer.EnvironmentSSAOQuality,
			ao <= 2, 0.5, 2, 50.0, 300.0)


## Bewegte oder oft wechselnde Teile (Wagen, Figuren, Bomben) tragen nicht zu SDFGI bei – sonst müsste die
## ganze Beleuchtung bei jeder Bewegung neu berechnet werden. Sie werden aber trotzdem davon beleuchtet.
static func make_dynamic(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	for c in node.get_children():
		make_dynamic(c)


static var _watching: bool = false


## Alle Meshes unter Wagen, Figur und Bomben automatisch als "dynamisch" markieren, sobald sie in den Baum kommen.
static func watch_dynamic(tree: SceneTree) -> void:
	if _watching:
		return
	_watching = true
	tree.node_added.connect(func(n: Node) -> void:
		if not (n is GeometryInstance3D):
			return
		var p := n.get_parent()
		var dynamic := false
		while p != null:
			if p is Cart or p is Rider or p is Vehicle:
				# Wagen und Figur liegen zusätzlich auf Ebene 2: nur sie bekommen das weiche Aufhelllicht
				(n as GeometryInstance3D).layers |= 2
				dynamic = true
			elif p is Bomb or p is Station or p is GuideArrow or p.has_meta("dynamic_gi"):
				dynamic = true
			p = p.get_parent()
		if dynamic:
			(n as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC)


## Weiches Aufhelllicht für Wagen und Figur (nur Ebene 2): mit SDFGI bekommen Dinge im Schatten sonst zu wenig Streulicht,
## und die Figur wirkt schwarz. Wirft keine Schatten und beleuchtet weder Boden noch Regale.
static func add_character_fill(parent: Node3D) -> void:
	var gi := Settings.lvl("gi")
	# von vorn (Gesicht, Brust) – schwach, damit Gegenlicht das Gesicht nicht schwarz lässt
	var front := OmniLight3D.new()
	front.name = "FaceFill"
	front.light_color = Color(1.0, 0.95, 0.9)
	front.light_energy = 0.4
	front.omni_range = 5.0
	front.omni_attenuation = 0.9
	front.shadow_enabled = false
	front.light_cull_mask = 2
	front.light_specular = 0.2
	front.position = Vector3(0.3, 2.0, -1.6)
	parent.add_child(front)
	if gi < 1:
		return
	var l := OmniLight3D.new()
	l.name = "CharacterFill"
	l.light_color = Color(1.0, 0.96, 0.9)
	l.light_energy = 0.35
	l.omni_range = 6.0
	l.omni_attenuation = 0.8
	l.shadow_enabled = false
	l.light_cull_mask = 2
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_specular = 0.3
	l.position = Vector3(0.0, 2.6, 0.9)
	parent.add_child(l)


static func make_sun() -> DirectionalLight3D:
	var sh := Settings.lvl("shadow")
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = look()["color"]
	sun.light_energy = look()["sun"]
	sun.light_angular_distance = 0.7 if sh >= 2 else 0.0
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.3
	sun.shadow_blur = 1.2
	match sh:
		0:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 34.0
		1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 60.0
		2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 110.0
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 170.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = sh >= 2
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = look()["vol"]
	if Maps.current == Maps.VILLAGE:  # schwaches Restlicht: ferne Schatten sieht man nicht
		sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, 90.0)
	if hall():
		# Hinter der Schattengrenze schiene die Sonne durchs Dach: Der Schatten muss auf jeder Stufe die ganze Halle abdecken
		sun.directional_shadow_max_distance = 150.0
		sun.directional_shadow_fade_start = 0.98
		if sh <= 1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.22
	sun.basis = Basis.looking_at(-sun_dir(), Vector3.UP)
	return sun


static func make_camera_attributes(dof: bool = false) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = dof
	a.dof_blur_far_distance = 16.0
	a.dof_blur_far_transition = 40.0
	a.dof_blur_near_enabled = false
	a.dof_blur_amount = 0.025
	return a


## Grafikstufen auf den Viewport anwenden (Kantenglättung, Auflösung, Schattenqualität, Filter).
static func apply_viewport(vp: Viewport) -> void:
	apply_global(vp)
	var sh := Settings.lvl("shadow")
	RenderingServer.directional_shadow_atlas_set_size(2048 if sh < 2 else 4096, true)
	var sq := RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
	match sh:
		1: sq = RenderingServer.SHADOW_QUALITY_SOFT_LOW
		2: sq = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
		3: sq = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if sh < 2 else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	vp.use_taa = false
	vp.use_debanding = true
	var aniso: Array[int] = [Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X, Viewport.ANISOTROPY_16X]
	vp.anisotropic_filtering_level = aniso[clampi(Settings.lvl("tex"), 0, 3)]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED
	match Settings.lvl("aa"):
		1: vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		2: vp.msaa_3d = Viewport.MSAA_2X
		3: vp.msaa_3d = Viewport.MSAA_4X
		4: vp.msaa_3d = Viewport.MSAA_8X
	var scale: float = [0.67, 0.77, 0.87, 1.0][clampi(Settings.lvl("res"), 0, 3)]
	if scale < 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = scale
		vp.fsr_sharpness = 0.2
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
