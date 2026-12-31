class_name CartGear
extends Node3D
## Was die Extras am Wagen zeigen: Schutzschild-Hülle, Turboflammen, Magnetfeld und der Eisblock, wenn man eingefroren wurde.
## Jeder Teil entsteht erst, wenn er zum ersten Mal gebraucht wird.

var cart: Cart
var shield: bool = false
var magnet: bool = false

var _bubble: MeshInstance3D
var _bubble_mat: ShaderMaterial
var _bubble_k: float = 0.0
var _hit: float = 0.0
var _jets: Array[GPUParticles3D] = []
var _jet_light: OmniLight3D
var _pull: GPUParticles3D
var _ice: Node3D
var _shards: GPUParticles3D
var _was_iced: bool = false


func _init(c: Cart) -> void:
	cart = c
	name = "Gear"
	set_meta("dynamic_gi", true)


## Alles einmal zeigen (Vorwärmen beim Laden).
func warm() -> void:
	_make_bubble()
	_make_jets()
	_make_pull()
	_make_ice()
	_bubble.visible = true
	_ice.visible = true
	for j in _jets:
		j.emitting = true
	_pull.emitting = true
	_shards.restart()


func absorb() -> void:
	_make_bubble()
	_bubble_k = 1.0
	_hit = 1.0


func _process(dt: float) -> void:
	# Schild
	_bubble_k = move_toward(_bubble_k, 1.0 if shield else 0.0, dt * (3.0 if shield else 1.6))
	_hit = maxf(_hit - dt * 1.4, 0.0)
	if shield and _bubble == null:
		_make_bubble()
	if _bubble != null:
		_bubble.visible = _bubble_k > 0.01
		_bubble_mat.set_shader_parameter("power", _bubble_k)
		_bubble_mat.set_shader_parameter("hit", _hit * _hit)
		_bubble.scale = Vector3.ONE * (lerpf(0.75, 1.0, ease(_bubble_k, 0.3)) + 0.22 * _hit * (1.0 - _hit) * 4.0 * 0.5)
	# Turbo
	var hot := cart.turbo_t > 0.0
	if hot and _jets.is_empty():
		_make_jets()
	for j in _jets:
		j.emitting = hot
	if _jet_light != null:
		_jet_light.light_energy = move_toward(_jet_light.light_energy, (1.1 + randf() * 0.7) if hot else 0.0, dt * 60.0)
		_jet_light.visible = _jet_light.light_energy > 0.02
	# Magnet
	if magnet and _pull == null:
		_make_pull()
	if _pull != null:
		_pull.emitting = magnet
	# Eis
	var iced := cart.iced_t > 0.0
	if iced and not _was_iced:
		_make_ice()
		_ice.visible = true
		_ice.scale = Vector3(1.0, 0.05, 1.0)
		var tw := _ice.create_tween()
		tw.tween_property(_ice, "scale", Vector3.ONE, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		Audio.play_at("freeze", cart.global_position, 2.0, 0.8, 14.0)
	elif _was_iced and not iced:
		_ice.visible = false
		_shards.restart()
		Audio.play_at("glass", cart.global_position, 0.0, 1.0, 12.0)
	_was_iced = iced


func _make_bubble() -> void:
	if _bubble != null:
		return
	var s := SphereMesh.new()
	s.radius = 1.32
	s.height = 2.5
	s.radial_segments = 48
	s.rings = 24
	_bubble_mat = ShaderMaterial.new()
	_bubble_mat.shader = load("res://shaders/shield.gdshader")
	s.material = _bubble_mat
	_bubble = MeshInstance3D.new()
	_bubble.mesh = s
	_bubble.position = Vector3(0.0, 0.95, 0.35)
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bubble.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_bubble)


func _make_jets() -> void:
	if not _jets.is_empty():
		return
	for s: float in [-1.0, 1.0]:
		var p := GPUParticles3D.new()
		p.amount = 34
		p.lifetime = 0.24
		p.local_coords = true
		p.emitting = false
		p.position = Vector3(0.33 * s, 0.24, 0.46)
		p.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 4))
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.0, 0.04, 1.0)
		pm.spread = 5.0
		pm.initial_velocity_min = 4.2
		pm.initial_velocity_max = 6.2
		pm.gravity = Vector3(0.0, 0.8, 0.0)
		pm.scale_min = 0.11
		pm.scale_max = 0.19
		pm.scale_curve = Fx.curve([Vector2(0, 0.55), Vector2(0.25, 1.0), Vector2(1, 0.15)])
		pm.color_ramp = Fx.ramp([[0.0, Color(0.55, 0.75, 1.0, 0.95)], [0.22, Color(1.0, 0.82, 0.45, 0.8)], [0.6, Color(1.0, 0.36, 0.06, 0.5)], [1.0, Color(0.4, 0.05, 0.0, 0.0)]])
		p.process_material = pm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = Fx.dot_tex()
		m.albedo_color = Color(0.85, 0.72, 0.62)
		var q := QuadMesh.new()
		q.material = m
		p.draw_pass_1 = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_jets.append(p)
	_jet_light = OmniLight3D.new()
	_jet_light.light_color = Color(1.0, 0.55, 0.22)
	_jet_light.omni_range = 4.0
	_jet_light.light_energy = 0.0
	_jet_light.position = Vector3(0.0, 0.35, 0.9)
	add_child(_jet_light)


## Feine Funken, die von außen zum Wagen gezogen werden.
func _make_pull() -> void:
	if _pull != null:
		return
	_pull = Fx.sparks(70, 0.75, 1.0, 180.0)
	_pull.one_shot = false
	_pull.explosiveness = 0.0
	_pull.local_coords = true
	_pull.position = Vector3(0.0, 0.55, 0.0)
	var pm := _pull.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 2.2
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.05
	pm.gravity = Vector3.ZERO
	pm.radial_accel_min = -9.0
	pm.radial_accel_max = -6.0
	pm.damping_min = 0.0
	pm.damping_max = 0.0
	pm.scale_min = 0.3
	pm.scale_max = 0.8
	pm.color_ramp = Fx.ramp([[0.0, Color(0.5, 0.7, 1.0, 0.0)], [0.3, Color(0.45, 0.65, 1.0, 0.8)], [1.0, Color(1.0, 0.45, 0.4, 1.0)]])
	_pull.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	add_child(_pull)


## Eisblock: durchsichtiger Kern, ringsum Kristalle, die aus dem Boden wachsen.
func _make_ice() -> void:
	if _ice != null:
		return
	_ice = Node3D.new()
	_ice.visible = false
	add_child(_ice)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.84, 1.0, 0.30)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.06
	m.metallic_specular = 0.7
	m.rim_enabled = true
	m.rim = 0.6
	m.normal_enabled = true
	m.normal_texture = Mats.noise_tex(0.02, 3, true, 5, 256)
	m.normal_scale = 0.7
	m.emission_enabled = true
	m.emission = Color(0.10, 0.22, 0.34)
	m.emission_energy_multiplier = 0.35
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var crystal := func(at: Vector3, dir: Vector3, l: float, r: float) -> void:
		var o := Geo.new()
		o.lathe(PackedVector2Array([Vector2(r * 0.72, -0.1), Vector2(r, l * 0.28), Vector2(r * 0.80, l * 0.72), Vector2(0.0, l)]), 6)
		var x := dir.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		g.add(o, Transform3D(Basis(x, dir, x.cross(dir)).rotated(dir, rng.randf() * 1.0), at))
	for i in 15:
		var a := TAU * i / 15.0 + rng.randf_range(-0.15, 0.15)
		var out := Vector3(cos(a) * 0.62, 0.0, sin(a) * 1.02 + 0.30)
		crystal.call(out, (Vector3(cos(a) * 0.45, 1.0, sin(a) * 0.45)).normalized(), rng.randf_range(0.45, 1.05), rng.randf_range(0.13, 0.22))
	crystal.call(Vector3(-0.05, 0.0, 0.85), Vector3(0.05, 1.0, 0.03).normalized(), 2.0, 0.50)
	crystal.call(Vector3(0.0, 0.0, -0.05), Vector3(-0.04, 1.0, -0.06).normalized(), 1.25, 0.58)
	var mi := YardKit.inst(_ice, g.commit(null, m), Transform3D.IDENTITY, null, false)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_shards = GPUParticles3D.new()
	_shards.amount = 46
	_shards.lifetime = 0.9
	_shards.one_shot = true
	_shards.explosiveness = 1.0
	_shards.emitting = false
	_shards.local_coords = false
	_shards.position = Vector3(0.0, 0.8, 0.3)
	_shards.visibility_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 8, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.55, 0.7, 0.8)
	pm.direction = Vector3.UP
	pm.spread = 110.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0, -9.8, 0)
	pm.particle_flag_rotate_y = true
	pm.angle_max = 360.0
	pm.scale_min = 0.35
	pm.scale_max = 1.3
	pm.scale_curve = Fx.curve([Vector2(0, 1), Vector2(0.7, 0.9), Vector2(1, 0)])
	_shards.process_material = pm
	var pr := PrismMesh.new()
	pr.size = Vector3(0.10, 0.16, 0.05)
	pr.material = m
	_shards.draw_pass_1 = pr
	add_child(_shards)
