class_name Explosion
extends Node3D
## Große Explosion: Blitz, volumetrischer Feuerball, Druckwelle, Staubring, Funken, Trümmer, Rauchsäule, Brandfleck,
## Nachglühen. Schleudert lose Gegenstände und Wagen weg.

static var _vol: NoiseTexture3D

var _t: float = 0.0
var _ball: MeshInstance3D
var _mat: ShaderMaterial
var _light: OmniLight3D
var _wave: MeshInstance3D
var _wave_mat: ShaderMaterial
var _size: float = 7.0
var _pushes: bool = true


## Folgeexplosion: kleiner Ball, weniger Teilchen, wirft nichts um.
func _minor() -> bool:
	return _size < 3.0


func _k() -> float:
	return _size / 5.4


## Rauschvolumen schon beim Laden backen (läuft im Hintergrund).
static func prepare() -> void:
	if _vol != null:
		return
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.05
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	n.seed = 12
	_vol = NoiseTexture3D.new()
	_vol.width = 64
	_vol.height = 64
	_vol.depth = 64
	_vol.seamless = true
	_vol.normalize = true
	_vol.noise = n


## push = false: Bombe eines Mitspielers, sie wirft bei mir nichts um.
## dry = nur zum Vorwärmen beim Laden: ohne Ton, ohne Druckwelle, ohne Brandfleck.
static func spawn(parent: Node3D, pos: Vector3, size: float = 5.4, dry: bool = false, push: bool = true) -> Explosion:
	prepare()
	var e := Explosion.new()
	e._size = size
	e._pushes = push
	parent.add_child(e)
	e.global_position = pos
	e._build(dry)
	return e


func _build(dry: bool) -> void:
	set_meta("dynamic_gi", true)
	var q := Settings.lvl("detail")
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_ball = MeshInstance3D.new()
	_ball.mesh = sm
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ball.scale = Vector3.ONE * _size
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/fireball.gdshader")
	_mat.set_shader_parameter("vol", _vol)
	_mat.set_shader_parameter("seed", randf() * 3.0)
	_mat.set_shader_parameter("steps", [20, 28, 40, 56][clampi(q, 0, 3)])
	_mat.set_shader_parameter("sun_dir", EnvKit.sun_dir())
	if Maps.current == Maps.VILLAGE:
		_mat.set_shader_parameter("sun_col", Vector3(1.32, 1.12, 1.28))
		_mat.set_shader_parameter("amb_col", Vector3(0.40, 0.41, 0.60))
	_ball.material_override = _mat
	add_child(_ball)

	_wave = MeshInstance3D.new()
	_wave.mesh = sm
	_wave_mat = ShaderMaterial.new()
	_wave_mat.shader = load("res://shaders/shockwave.gdshader")
	_wave.material_override = _wave_mat
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wave)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.66, 0.34)
	_light.omni_range = 46.0 * _k()
	_light.light_energy = 40.0 * _k()
	_light.light_size = 1.5
	_light.light_specular = 0.0  # Pfützen spiegeln das Feuer schon per SSR; ein Punktlicht würde darin unendlich hell
	_light.shadow_enabled = Settings.lvl("shadow") >= 1 and (_k() > 1.5 or is_equal_approx(_size, 5.4))  # Folgeexplosionen ohne Schatten
	_light.position.y = 2.4
	_light.light_volumetric_fog_energy = 0.35
	add_child(_light)

	if not _minor():
		_add_ring()
	for a: Array in [[170 if q >= 2 else 80, 1.7, 21.0, 72.0], [90 if q >= 2 else 40, 2.6, 12.0, 80.0]] if not _minor() else [[60, 1.4, 15.0, 75.0]]:
		var s := Fx.sparks(a[0], a[1], a[2], a[3])
		s.position.y = 0.6
		(s.process_material as ParticleProcessMaterial).scale_min = 1.0
		(s.process_material as ParticleProcessMaterial).scale_max = 3.2
		(s.process_material as ParticleProcessMaterial).collision_mode = ParticleProcessMaterial.COLLISION_RIGID
		(s.process_material as ParticleProcessMaterial).collision_bounce = 0.35
		(s.process_material as ParticleProcessMaterial).collision_friction = 0.4
		add_child(s)
		s.emitting = true
	_add_debris(q)
	_add_smoke(q if not _minor() else 0)
	if not _minor():
		_add_floor_collision()
	if not dry:
		_add_scorch()
	var fire := Fx.plume(30, 1.1, 0.7, 1.5, [[0.0, Color(2.0, 0.52, 0.08, 0.0)], [0.15, Color(2.0, 0.46, 0.05, 0.6)], [0.6, Color(1.0, 0.14, 0.01, 0.4)], [1.0, Color(0.1, 0.04, 0.03, 0.0)]], 2.2)
	(fire.process_material as ParticleProcessMaterial).emission_sphere_radius = 1.3
	fire.draw_pass_1 = _fire_quad()
	fire.position.y = 0.2
	add_child(fire)
	_stop_at(fire, 6.5 if not _minor() else 2.5)
	if dry:
		return
	if _minor():
		Audio.play_at("boom", global_position + Vector3.UP, 1.0, randf_range(1.35, 1.7), 24.0)
		return

	Audio.play_at("boom", global_position + Vector3.UP, 8.0, 0.9, 34.0)
	Audio.play_at("boom_low", global_position + Vector3.UP, 9.0, 1.0, 40.0)
	if _pushes:
		_push()


static func _fire_quad() -> QuadMesh:
	var q := QuadMesh.new()
	var m := Fx.smoke_material(Color.WHITE, false, true, 0.3)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


func _add_ring() -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 64
	p.lifetime = 2.8
	p.visibility_aabb = AABB(Vector3(-25, -2, -25), Vector3(50, 10, 50))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.6
	pm.emission_ring_inner_radius = 1.2
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.8
	pm.radial_velocity_min = 15.0
	pm.radial_velocity_max = 24.0
	pm.damping_min = 14.0
	pm.damping_max = 19.0
	pm.gravity = Vector3(0, 0.3, 0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 2.4
	pm.scale_max = 4.4
	pm.scale_curve = Fx.curve([Vector2(0, 0.25), Vector2(0.25, 0.75), Vector2(1, 1)])
	var thin := 0.55 if _k() > 1.5 else 1.0  # beim großen Knall kommt die Staubwalze der Trümmer noch dazu
	pm.color_ramp = Fx.ramp([[0.0, Color(0.20, 0.16, 0.125, 0.7 * thin)], [0.3, Color(0.19, 0.16, 0.13, 0.42 * thin)], [1.0, Color(0.18, 0.16, 0.14, 0.0)]])
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = Fx._shared_smoke() if _k() < 1.5 else Fx.dust_material()
	p.draw_pass_1 = q
	p.position.y = 0.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true


func _add_debris(q: int) -> void:
	for k in 3 if not _minor() else 1:
		var p := GPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = [10, 18, 30, 44][clampi(q, 0, 3)]
		p.lifetime = 4.5
		p.fixed_fps = 60
		p.visibility_aabb = AABB(Vector3(-30, -2, -30), Vector3(60, 30, 60))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.6
		pm.direction = Vector3.UP
		pm.spread = 68.0
		pm.initial_velocity_min = 5.0
		pm.initial_velocity_max = 19.0
		pm.gravity = Vector3(0, -9.8, 0)
		pm.particle_flag_rotate_y = false
		pm.angular_velocity_min = -720.0
		pm.angular_velocity_max = 720.0
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.scale_min = 0.35
		pm.scale_max = 1.5
		pm.scale_curve = Fx.curve([Vector2(0, 1), Vector2(0.85, 1), Vector2(1, 0)])
		pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
		pm.collision_bounce = 0.3
		pm.collision_friction = 0.55
		p.process_material = pm
		var g := Geo.new()
		var r := RandomNumberGenerator.new()
		r.seed = 5 + k
		g.box(Vector3.ZERO, Vector3(r.randf_range(0.08, 0.2), r.randf_range(0.02, 0.09), r.randf_range(0.1, 0.3)), Basis.from_euler(Vector3(r.randf(), r.randf(), r.randf()) * 3.0))
		var mats: Array[Material] = [YardKit.pbr("asph", 1.0, Color(0.8, 0.8, 0.8), 1), Mats.steel_dark(), Mats.photo("wood", Color(0.5, 0.42, 0.35), 1.5)]
		p.draw_pass_1 = g.commit(null, mats[k])
		add_child(p)
		p.emitting = true


func _add_smoke(q: int) -> void:
	var big := 2.1 if _k() > 1.5 else 1.0  # beim großen Knall steigt eine Rauchsäule auf
	var sm := Fx.plume([24, 40, 64, 90][clampi(q, 0, 3)], 9.0, 2.6 * big, 7.5 * big, [[0.0, Color(0.10, 0.09, 0.085, 0.0)], [0.08, Color(0.09, 0.085, 0.08, 0.75)], [0.5, Color(0.17, 0.16, 0.155, 0.42)], [1.0, Color(0.32, 0.31, 0.30, 0.0)]], 3.4 * sqrt(big))
	(sm.process_material as ParticleProcessMaterial).emission_sphere_radius = 1.1 * big * big
	if big > 1.0:
		sm.visibility_aabb = AABB(Vector3(-22, -4, -22), Vector3(44, 80, 44))
	sm.position.y = 0.8
	sm.emitting = false
	add_child(sm)
	var tw := create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(sm, "emitting", true, 0.0)
	_stop_at(sm, 14.0)


## Teilchenquelle nach t Sekunden versiegen lassen.
func _stop_at(p: GPUParticles3D, t: float) -> void:
	var tw := create_tween()
	tw.tween_interval(t)
	tw.tween_property(p, "emitting", false, 0.0)


func _add_floor_collision() -> void:
	var c := GPUParticlesCollisionBox3D.new()
	c.size = Vector3(70, 2, 70)
	c.position.y = -1.0 - global_position.y + Maps.floor_at(global_position.x, global_position.y, global_position.z)
	add_child(c)


func _add_scorch() -> void:
	var d := Decal.new()
	d.texture_albedo = load("res://assets/t/yard/scorch.png")
	d.size = Vector3(_size * 2.5, 2.0, _size * 2.5)
	d.cull_mask = 16
	d.rotation.y = randf() * TAU
	get_parent().add_child(d)
	d.global_position = Vector3(global_position.x, Maps.floor_at(global_position.x, global_position.y, global_position.z), global_position.z)


func _push() -> void:
	var sp := SphereShape3D.new()
	var far := 13.0 * maxf(_k(), 1.0)
	sp.radius = far
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = sp
	pq.transform = Transform3D(Basis.IDENTITY, global_position)
	pq.collision_mask = 2 | 4
	for hit in get_world_3d().direct_space_state.intersect_shape(pq, 64 if far < 14.0 else 256):
		var b: Object = hit["collider"]
		if b is RigidBody3D:
			var rb := b as RigidBody3D
			var d := rb.global_position - global_position
			var f := clampf(1.0 - d.length() / far, 0.0, 1.0)
			d.y = maxf(d.y, 0.0) + 0.6 * maxf(d.length(), 1.0)
			var v := d.normalized() * (3.5 + 19.0 * f * f)
			if rb is Cart:
				(rb as Cart).blast(v, f)
			else:
				rb.sleeping = false
				rb.linear_velocity += v
				rb.angular_velocity += Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9)) * f


func _process(dt: float) -> void:
	_t += dt
	if _ball != null:
		_mat.set_shader_parameter("age", _t)
		_ball.position.y = _size * 0.30 + _t * 1.35
		_ball.scale = Vector3.ONE * _size * (1.0 + 0.07 * _t)
		if _t > 6.6:
			_ball.queue_free()
			_ball = null
	if _wave != null:
		var f := _t / 0.55
		_wave.scale = Vector3.ONE * lerpf(1.0, 34.0 * (_k() if not _minor() else 0.16), 1.0 - pow(1.0 - minf(f, 1.0), 2.0))
		_wave_mat.set_shader_parameter("strength", 0.11 * (1.0 - minf(f, 1.0)))
		if f >= 1.0:
			_wave.queue_free()
			_wave = null
	var e := 40.0 * exp(-_t * 9.0) + 13.0 * exp(-_t * 1.9) + (1.6 if _t < 6.5 else maxf(0.0, 1.6 - (_t - 6.5)))
	_light.light_energy = _k() * e * (0.88 + 0.12 * sin(_t * 41.0) * sin(_t * 23.0))
	_light.omni_range = _k() * lerpf(46.0, 14.0, minf(_t / 3.0, 1.0))
	if _t > 1.2 and _k() > 1.5:  # hunderte Trümmer: Der Schein ist jetzt schwach, die Schatten kosten nur noch
		_light.shadow_enabled = false
	if _t > 26.0:
		queue_free()
