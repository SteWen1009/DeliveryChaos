class_name Snowfall
extends Node3D
## Leiser Schneefall rund um die Kamera.


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var lvl := clampi(Settings.lvl("detail"), 0, 3)
	for k in 2:  # große Flocken nah, feiner Schnee weiter draußen
		var near := k == 0
		var ext := Vector3(9, 6, 9) if near else Vector3(26, 9, 26)
		var p := GPUParticles3D.new()
		p.amount = ([260, 420, 650, 800] if near else [600, 1100, 1900, 2600])[lvl]
		p.lifetime = 7.0
		p.preprocess = 7.0
		p.local_coords = false
		p.visibility_aabb = AABB(-ext * 1.6, ext * 3.2)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = ext
		m.direction = Vector3(0.35, -1, 0.1)
		m.spread = 12.0
		m.initial_velocity_min = 0.8
		m.initial_velocity_max = 1.6
		m.gravity = Vector3.ZERO
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 0.35
		m.turbulence_noise_scale = 3.0
		m.turbulence_noise_speed_random = 0.4
		m.turbulence_influence_min = 0.03
		m.turbulence_influence_max = 0.09
		m.scale_min = 0.5
		m.scale_max = 1.25
		m.color_ramp = Fx.ramp([[0.0, Color(1, 1, 1, 0)], [0.12, Color(1, 1, 1, 0.9)], [0.85, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0)]])
		p.process_material = m
		var q := QuadMesh.new()
		q.size = Vector2.ONE * (0.022 if near else 0.038)
		var mt := StandardMaterial3D.new()
		mt.albedo_texture = Fx.dot_tex()
		mt.albedo_color = Color(0.86, 0.90, 1.0)
		mt.vertex_color_use_as_albedo = true
		mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mt.roughness = 1.0
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		mt.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		mt.emission_enabled = true
		mt.emission = Color(0.30, 0.36, 0.48)
		mt.emission_energy_multiplier = 0.5
		mt.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mt.distance_fade_min_distance = 0.5
		mt.distance_fade_max_distance = 1.6
		q.material = mt
		p.draw_pass_1 = q
		add_child(p)


func _process(_dt: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c != null:
		global_position = c.global_position - c.global_basis.z * 6.0 + Vector3(0, 3.0, 0)
