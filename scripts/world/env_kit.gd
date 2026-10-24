class_name EnvKit
extends RefCounted
## Umgebung, Licht und Qualitätsstufen (0 Niedrig, 1 Mittel, 2 Hoch, 3 Ultra).


static func make_environment(quality: int) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	# Hallen-Himmel: helle Oberlichter oben, dunkler Boden – gibt Metall glaubwürdige Reflexe
	sm.sky_top_color = Color(0.36, 0.40, 0.46)
	sm.sky_horizon_color = Color(0.70, 0.73, 0.76)
	sm.sky_curve = 0.22
	sm.ground_bottom_color = Color(0.08, 0.085, 0.095)
	sm.ground_horizon_color = Color(0.40, 0.41, 0.43)
	sm.ground_curve = 0.06
	sm.sky_energy_multiplier = 0.9
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if quality < 2 else Sky.RADIANCE_SIZE_512
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08

	env.glow_enabled = quality >= 1
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.5)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.4)

	env.ssao_enabled = quality >= 2
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.35

	env.ssr_enabled = quality >= 3
	env.ssr_fade_in = 0.3
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.4

	# Leichter Dunst für Tiefe
	env.fog_enabled = true
	env.fog_light_color = Color(0.50, 0.55, 0.62)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25

	# Staub im Licht (nur ab Hoch)
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.85, 0.88, 0.95)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 80.0
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_gi_inject = 0.0

	env.sdfgi_enabled = false
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = 0.4
	env.sdfgi_energy = 0.9
	return env


static func make_sun(quality: int) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.55
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.4
	match quality:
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
	sun.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
	return sun


static func make_camera_attributes(quality: int, dof: bool = false) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = dof and quality >= 1
	a.dof_blur_far_distance = 7.0
	a.dof_blur_far_transition = 18.0
	a.dof_blur_near_enabled = false
	a.dof_blur_amount = 0.09
	return a


## Qualitätsstufe auf den Viewport anwenden (Kantenglättung, Auflösung).
static func apply_viewport(vp: Viewport, quality: int) -> void:
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality < 2 else 4096, true)
	var sq := RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
	match quality:
		1: sq = RenderingServer.SHADOW_QUALITY_SOFT_LOW
		2: sq = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
		3: sq = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	vp.use_taa = false
	var aniso: Array[int] = [Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X]
	vp.anisotropic_filtering_level = aniso[clampi(quality, 0, 3)]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	match quality:
		0:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = 0.67
		1:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = 0.8
		2:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.msaa_3d = Viewport.MSAA_2X
		_:
			vp.msaa_3d = Viewport.MSAA_4X
