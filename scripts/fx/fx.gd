class_name Fx
extends RefCounted
## Effekte: Dampf, Rauch, Funken, Staub, Spritzwasser. Texturen für Rauch werden einmal aus Rauschen gebacken.

static var _tex: Dictionary = {}

## Rauch der Signalfackeln: Das grelle Fackellicht beleuchtet diese Ebene nicht (sonst überstrahlt der Rauch).
const SMOKE_LAYER := 4


## Weiche Rauchwolke (Alpha aus Rauschen, zum Rand hin aus); variant wählt eine von vier Formen.
static func puff_tex() -> Texture2D:
	return load("res://assets/t/yard/puff.png")


static func smoke_material(tint: Color, lit: bool = true, frames: bool = true, soft: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = puff_tex()
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.normal_enabled = lit
	if lit:
		m.normal_texture = load("res://assets/t/yard/puff_n.png")
		m.backlight_enabled = true
		m.normal_scale = 0.8
		m.backlight = Color(0.42, 0.40, 0.38)
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = soft
	if frames:
		m.particles_anim_h_frames = 2
		m.particles_anim_v_frames = 2
		m.particles_anim_loop = false
	m.disable_receive_shadows = false
	return m


static func ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var o := PackedFloat32Array()
	var c := PackedColorArray()
	for e: Array in cols:
		o.append(e[0])
		c.append(e[1])
	g.offsets = o
	g.colors = c
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func curve(pts: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 1.0
	for p: Vector2 in pts:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


## Dampffahne über Kühlturm oder Schornstein.
static func steam(pos: Vector3, r: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 40
	p.lifetime = 26.0
	p.preprocess = 26.0
	p.visibility_aabb = AABB(Vector3(-80, -10, -80), Vector3(160, 130, 160))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = r * 0.55
	pm.direction = Vector3(0.35, 1.0, -0.15)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.05, 0.0, -0.02)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -4.0
	pm.angular_velocity_max = 4.0
	pm.scale_min = r * 1.5
	pm.scale_max = r * 2.1
	pm.scale_curve = curve([Vector2(0, 0.42), Vector2(1, 1.0)])
	pm.color_ramp = ramp([[0.0, Color(1, 1, 1, 0)], [0.08, Color(1, 1, 1, 0.55)], [0.5, Color(1, 1, 1, 0.3)], [1.0, Color(1, 1, 1, 0)]])
	pm.anim_offset_min = 0.0
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = smoke_material(Color(1.0, 0.97, 0.94, 0.9), true, true, 3.0)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_meta("dynamic_gi", true)
	return p


## Kurzer Funkenregen: gestreckte, leuchtende Teilchen mit Schwerkraft.
static func sparks(amount: int, life: float, speed: float, spread: float = 55.0, dir := Vector3.UP) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.randomness = 0.4
	p.fixed_fps = 60
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.2
	pm.damping_max = 1.2
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color_ramp = ramp([[0.0, Color(1.0, 0.95, 0.8, 1)], [0.35, Color(1.0, 0.62, 0.2, 1)], [0.8, Color(0.9, 0.2, 0.03, 0.9)], [1.0, Color(0.4, 0.05, 0.0, 0)]])
	pm.scale_curve = curve([Vector2(0, 1), Vector2(0.6, 0.8), Vector2(1, 0.1)])
	p.process_material = pm
	p.draw_pass_1 = spark_mesh()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-speed, -speed, -speed) * life, Vector3(2, 2, 2) * speed * life)
	return p


static func spark_mesh() -> Mesh:
	if not _tex.has("spark"):
		var m := CapsuleMesh.new()
		m.radius = 0.008
		m.height = 0.13
		m.radial_segments = 5
		m.rings = 1
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(9.0, 7.0, 5.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.material = mat
		_tex["spark"] = m
	return _tex["spark"]


## Brennende Lunte: Funkenquelle, heller Punkt, dünner Rauchfaden, flackerndes Licht.
static func fuse() -> Node3D:
	var n := Node3D.new()
	var s := sparks(46, 0.32, 1.5, 180.0)
	s.one_shot = false
	s.explosiveness = 0.0
	s.emitting = true
	s.local_coords = false
	(s.process_material as ParticleProcessMaterial).scale_min = 0.25
	(s.process_material as ParticleProcessMaterial).scale_max = 0.55
	n.add_child(s)
	n.add_child(glow_dot(0.05, Color(1.0, 0.72, 0.35), 24.0))
	var sm := plume(14, 1.1, 0.10, 0.45, [[0.0, Color(0.8, 0.8, 0.8, 0.0)], [0.15, Color(0.75, 0.75, 0.75, 0.30)], [1.0, Color(0.7, 0.7, 0.7, 0.0)]], 0.8)
	n.add_child(sm)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.28)
	l.light_energy = 1.6
	l.omni_range = 2.2
	l.set_script(load("res://scripts/fx/flicker.gd"))
	n.add_child(l)
	return n


## Rote Handfackel (Bengalo): gleißender Kern, Funken, roter Rauch, der weit nach oben zieht.
static func flare(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.add_child(glow_dot(0.10, Color(1.0, 0.24, 0.13), 14.0))
	var s := sparks(40, 0.5, 2.6, 50.0, Vector3(0.8, 0.8, 0))
	s.one_shot = false
	s.explosiveness = 0.0
	s.emitting = true
	(s.process_material as ParticleProcessMaterial).scale_min = 0.25
	(s.process_material as ParticleProcessMaterial).scale_max = 0.6
	n.add_child(s)
	# Farbrauch: unten dicht und rot, weiter oben dünn und blass
	var hot := [[0.0, Color(0.50, 0.045, 0.03, 0.0)], [0.03, Color(0.46, 0.04, 0.028, 0.36)], [0.25, Color(0.36, 0.045, 0.035, 0.25)], [0.6, Color(0.30, 0.075, 0.06, 0.11)], [1.0, Color(0.28, 0.11, 0.1, 0.0)]]
	var sm := plume(70, 5.6, 0.42, 3.0, hot, 1.7)
	sm.layers = SMOKE_LAYER
	sm.preprocess = 3.0
	n.add_child(sm)
	return n


static func plume(amount: int, life: float, s0: float, s1: float, cols: Array, rise: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, rise * life + 6.0, 12))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = s0 * 0.15
	pm.direction = Vector3(0.12, 1.0, -0.05)
	pm.spread = 7.0
	pm.initial_velocity_min = rise * 0.8
	pm.initial_velocity_max = rise * 1.15
	pm.gravity = Vector3(0.10, 0.0, -0.06)
	pm.damping_min = rise * 0.04
	pm.damping_max = rise * 0.09
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -22.0
	pm.angular_velocity_max = 22.0
	pm.scale_min = s1 * 0.8
	pm.scale_max = s1 * 1.2
	pm.scale_curve = curve([Vector2(0, s0 / s1), Vector2(1, 1)])
	pm.color_ramp = ramp(cols)
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = _shared_smoke()
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _shared_smoke() -> Material:
	if not _tex.has("smoke"):
		_tex["smoke"] = smoke_material(Color.WHITE, true, true, 0.5)
	return _tex["smoke"]


## Feiner Staub: hauchdünne Schleier ohne harte Ränder. Direkt vor der Kamera löst er sich auf, damit man etwas sieht.
static func dust_material() -> Material:
	if not _tex.has("dust"):
		var m := smoke_material(Color.WHITE, true, true, 3.0)
		m.albedo_texture = load("res://assets/t/yard/dust.png")
		m.normal_enabled = false
		m.normal_texture = null
		m.backlight = Color(0.30, 0.29, 0.28)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 5.0
		m.distance_fade_max_distance = 22.0
		_tex["dust"] = m
	return _tex["dust"]


## Runder, weich auslaufender Punkt.
static func dot_tex() -> Texture2D:
	if not _tex.has("dot"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.10), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 128
		t.height = 128
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_tex["dot"] = t
	return _tex["dot"]


## Weich überstrahlter Lichtpunkt (immer zur Kamera).
static func glow_dot(size: float, c: Color, energy: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = dot_tex()
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi
