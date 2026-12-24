class_name CartFx
extends Node3D
## Alles, was der Wagen aufwirbelt: Reifenqualm und Gummispuren beim Driften, Funken bei harten Landungen und Aufprall,
## Staub unter den Schuhen beim Bremsen.

const MARKS := 420
const MARK_LEN := 0.22

static var _mark_mesh: ArrayMesh

var _smoke: Array[GPUParticles3D] = []
var _sparks: GPUParticles3D
var _burst: GPUParticles3D
var _marks: MultiMeshInstance3D
var _next: int = 0
var _loose: float = 0.0  ## wie sehr der Untergrund aufwirbelt
var _last: Array[Vector3] = [Vector3.INF, Vector3.INF]


func _init() -> void:
	name = "CartFx"


func _ready() -> void:
	set_meta("dynamic_gi", true)
	# Reifenqualm, Sandstaub oder Pulverschnee
	var tint: Color = [Color(0.46, 0.42, 0.36), Color(0.62, 0.62, 0.63), Color(0.62, 0.47, 0.32), Color(0.88, 0.92, 0.98)][Maps.current]
	_loose = [0.0, 0.0, 0.42, 0.34][Maps.current]
	var mat := Fx.smoke_material(tint, true, true, 0.25)
	for i in 2:
		var p := _dust(26, 0.95, mat, 0.16, 0.95)
		p.amount_ratio = 0.0
		add_child(p)
		_smoke.append(p)
	_burst = _dust(22, 1.15, mat, 0.30, 1.35)
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	_burst.emitting = false
	var bm := _burst.process_material as ParticleProcessMaterial
	bm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	bm.emission_ring_axis = Vector3.UP
	bm.emission_ring_radius = 0.5
	bm.emission_ring_inner_radius = 0.35
	bm.emission_ring_height = 0.02
	bm.radial_velocity_min = 1.4
	bm.radial_velocity_max = 3.0
	add_child(_burst)
	_sparks = Fx.sparks(34, 0.55, 5.0, 60.0)
	_sparks.local_coords = false
	add_child(_sparks)
	_build_marks()


func _dust(amount: int, life: float, mat: Material, s0: float, s1: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-14, -2, -14), Vector3(28, 8, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.06
	pm.direction = Vector3.UP
	pm.spread = 55.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0, 0.35, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.6
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -40.0
	pm.angular_velocity_max = 40.0
	pm.scale_min = s1 * 0.7
	pm.scale_max = s1 * 1.2
	pm.scale_curve = Fx.curve([Vector2(0, s0 / s1), Vector2(1, 1)])
	pm.color_ramp = Fx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.08, Color(1, 1, 1, 0.42)], [0.45, Color(1, 1, 1, 0.20)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = mat
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _build_marks() -> void:
	if _mark_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# quer weich auslaufender Streifen, Länge 1 (wird je Stück gestreckt)
		var xs: Array[float] = [-0.024, -0.014, 0.014, 0.024]
		var al: Array[float] = [0.0, 1.0, 1.0, 0.0]
		for i in 3:
			for k: Array in [[i, 0.5], [i + 1, 0.5], [i, -0.5], [i + 1, 0.5], [i + 1, -0.5], [i, -0.5]]:
				st.set_color(Color(1, 1, 1, al[k[0]]))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(xs[k[0]], 0.0, -float(k[1])))
		_mark_mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.012, 0.012, 0.013)
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.75
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = -1
		_mark_mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mark_mesh
	mm.instance_count = MARKS
	for i in MARKS:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0)))
		mm.set_instance_color(i, Color(1, 1, 1, 0))
	_marks = MultiMeshInstance3D.new()
	_marks.multimesh = mm
	if Maps.current >= Maps.MINE:  # Spur im Sand bzw. im Schnee statt Gummiabrieb
		var mt := _mark_mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		mt.albedo_color = Color(0.20, 0.125, 0.07) if Maps.current == Maps.MINE else Color(0.30, 0.36, 0.46)
		mt.roughness = 0.95
		_marks.material_override = mt
	_marks.top_level = true
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_marks.custom_aabb = AABB(Vector3(-70, -2, -70), Vector3(140, 12, 140))
	add_child(_marks)


## Jedes Bild vom Wagen gerufen.
func update(_dt: float, cart: Cart) -> void:
	var on_ground := cart.grounded_count >= 2
	var slide := absf(cart.side_speed)
	var drift := smoothstep(1.3, 4.5, slide) if on_ground else 0.0
	var brake := smoothstep(2.0, 7.0, cart.forward_speed) if on_ground and cart.is_braking else 0.0
	# auf Sand und Schnee staubt es schon beim normalen Fahren
	drift = maxf(drift, _loose * smoothstep(3.0, 11.0, absf(cart.forward_speed)) if on_ground else 0.0)
	var k := maxf(drift, brake * 0.55) * (0.25 if Maps.grip_at(cart.global_position.x, cart.global_position.z) < 0.6 else 1.0)
	var xf := cart.get_global_transform_interpolated()
	var feet := cart.rider.skid_amount()
	for i in 2:
		if i >= cart.model.marks.size() and feet <= 0.2:  # Schubkarre: nur ein Rad
			_smoke[i].emitting = false
			continue
		var at := xf * (cart.model.marks[mini(i, cart.model.marks.size() - 1)] + Vector3(0.0, -Cart.RIDE_H + 0.03, 0.0))
		var from := at
		if feet > 0.2:  # beim Bremsen staubt es unter den Schuhsohlen
			from = xf * Vector3(-0.14 + 0.28 * i, -Cart.RIDE_H + 0.03, 0.72 + 0.2 * i)
		_smoke[i].global_position = from
		_smoke[i].amount_ratio = clampf(maxf(k, feet * 0.8), 0.0, 1.0)
		_smoke[i].emitting = _smoke[i].amount_ratio > 0.03
		_mark(i, at, k)


func _mark(i: int, at: Vector3, k: float) -> void:
	if k < 0.12:
		_last[i] = Vector3.INF
		return
	var g := Vector3(at.x, Maps.floor_at(at.x, at.y, at.z) + 0.006, at.z)
	if absf(at.y - g.y) > 0.12:
		_last[i] = Vector3.INF
		return
	if _last[i] == Vector3.INF:
		_last[i] = g
		return
	var d := g - _last[i]
	var l := d.length()
	if l < MARK_LEN:
		return
	if l < 2.0:
		var z := -d / l
		var x := Vector3.UP.cross(z).normalized()
		var b := Basis(x, z.cross(x), z * l * 1.02)
		_marks.multimesh.set_instance_transform(_next, Transform3D(b, _last[i] + d * 0.5))
		_marks.multimesh.set_instance_color(_next, Color(1, 1, 1, clampf(k * 0.62, 0.0, 0.62)))
		_next = (_next + 1) % MARKS
	_last[i] = g


func land(strength: float) -> void:
	if strength < 2.5:
		return
	_burst.position = Vector3(0.0, -Cart.RIDE_H + 0.05, 0.0)
	_burst.amount_ratio = clampf(strength / 9.0, 0.3, 1.0)
	_burst.restart()
	if strength > 5.0:
		_spark_at(Vector3(0.0, -Cart.RIDE_H + 0.05, 0.42), clampf(strength / 11.0, 0.3, 0.8))


func crash(strength: float) -> void:
	if strength > 4.0:
		_spark_at(Vector3(0.0, 0.05, -0.62), clampf(strength / 12.0, 0.35, 1.0))


func _spark_at(at: Vector3, k: float) -> void:
	_sparks.position = at
	_sparks.amount_ratio = k
	_sparks.restart()


## Alles einmal anwerfen (Vorwärmen beim Laden).
func test_all() -> void:
	for p in _smoke:
		p.amount_ratio = 1.0
	_burst.restart()
	_sparks.restart()
	for i in 4:
		_marks.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, global_position))
		_marks.multimesh.set_instance_color(i, Color(1, 1, 1, 0.5))
