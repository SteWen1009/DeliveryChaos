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
const GI_ENERGY: Array[float] = [0.0, 0.3, 0.32, 0.38, 0.42]

# Volumennebel je Stufe: Dichte, Reichweite, Voxelraster (Breite/Höhe, Tiefe)
const FOG_DENSITY: Array[float] = [0.0, 0.004, 0.0065, 0.0095, 0.0135]
const FOG_LENGTH: Array[float] = [0.0, 60.0, 80.0, 100.0, 130.0]
const FOG_GRID: Array[int] = [0, 40, 64, 96, 128]
const FOG_DEPTH: Array[int] = [0, 40, 64, 96, 128]


static func make_environment() -> Environment:
	var env := Environment.new()
	var gi := Settings.lvl("gi")
	var fog := Settings.lvl("fog")
	var ao := Settings.lvl("ao")
	var ssr := Settings.lvl("ssr")
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	# Hallen-Himmel: helle Oberlichter oben, dunkler Boden – gibt Metall glaubwürdige Reflexe
	sm.sky_top_color = Color(0.36, 0.40, 0.46)
	sm.sky_horizon_color = Color(0.70, 0.73, 0.76)
	sm.sky_curve = 0.22
	sm.ground_bottom_color = Color(0.16, 0.165, 0.18)
	sm.ground_horizon_color = Color(0.46, 0.47, 0.49)
	sm.ground_curve = 0.06
	sm.sky_energy_multiplier = 0.9
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if Settings.lvl("tex") < 2 else Sky.RADIANCE_SIZE_512
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0 if gi == 0 else 0.42  # mit SDFGI liefert das den Rest
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08

	env.glow_enabled = Settings.lvl("bloom") >= 1
	env.glow_intensity = 0.5
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0 if gi == 0 else 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.5)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.4)

	env.ssao_enabled = ao >= 1
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.35

	env.ssr_enabled = ssr >= 1
	env.ssr_max_steps = [0, 24, 48, 96][clampi(ssr, 0, 3)]
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.4

	# Leichter Dunst für Tiefe
	env.fog_enabled = true
	env.fog_light_color = Color(0.50, 0.55, 0.62)
	env.fog_density = 0.002
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25

	# Staub in der Luft: macht die Lichtstrahlen der Oberlichter sichtbar
	env.volumetric_fog_enabled = fog >= 1
	if fog >= 1:
		env.volumetric_fog_density = FOG_DENSITY[fog]
		env.volumetric_fog_albedo = Color(0.86, 0.89, 0.95)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = FOG_LENGTH[fog]
		env.volumetric_fog_ambient_inject = 0.2
		env.volumetric_fog_gi_inject = 0.5 if gi >= 1 else 0.0
		env.volumetric_fog_temporal_reprojection_enabled = fog >= 2
		env.volumetric_fog_detail_spread = 2.0

	env.sdfgi_enabled = gi >= 1
	if gi >= 1:
		env.sdfgi_cascades = GI_CASCADES[gi]
		env.sdfgi_min_cell_size = GI_CELL[gi]
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_50_PERCENT if gi <= 2 else \
			(Environment.SDFGI_Y_SCALE_75_PERCENT if gi == 3 else Environment.SDFGI_Y_SCALE_100_PERCENT)
		env.sdfgi_use_occlusion = gi >= 3
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.3
		env.sdfgi_energy = GI_ENERGY[gi]
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
		# nur zum Abstimmen: DC_GIT="energie,bounce,himmel,ambient"
		var t := OS.get_environment("DC_GIT")
		if t != "":
			var v := t.split(",")
			env.sdfgi_energy = float(v[0])
			env.sdfgi_bounce_feedback = float(v[1])
			env.sdfgi_read_sky_light = int(v[2]) == 1
			env.ambient_light_energy = float(v[3])
	return env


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


## Bewegte oder oft wechselnde Teile (Wagen, Figuren, Pakete) tragen nicht zu SDFGI bei – sonst müsste die
## ganze Beleuchtung bei jeder Bewegung neu berechnet werden. Sie werden aber trotzdem davon beleuchtet.
static func make_dynamic(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	for c in node.get_children():
		make_dynamic(c)


static var _watching: bool = false


## Alle Meshes unter Wagen, Figur und Paketen automatisch als "dynamisch" markieren, sobald sie in den Baum kommen.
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
			if p is Cart or p is RemoteCart or p is Rider or p is CartModel:
				# Wagen und Figur liegen zusätzlich auf Ebene 2: nur sie bekommen das weiche Aufhelllicht
				(n as GeometryInstance3D).layers |= 2
				dynamic = true
			elif p is Parcel or p is Station or p is GuideArrow or p.has_meta("dynamic_gi"):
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
	front.light_energy = 0.9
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
	l.light_energy = 1.1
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
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.55
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.4
	sun.shadow_opacity = 0.84  # Schatten sind nie ganz schwarz: etwas Streulicht bleibt
	match sh:
		0:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 26.0
		1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 38.0
		2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 80.0
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = 1.0
	# Wie stark das Sonnenlicht als abprallendes Licht (SDFGI) weitergegeben wird
	sun.light_indirect_energy = [1.0, 0.6, 0.55, 0.5, 0.5][clampi(Settings.lvl("gi"), 0, 4)]
	sun.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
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
