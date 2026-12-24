class_name Parcels
extends Node3D
## Pakete, die über die Förderstrecke laufen: am Wandausschnitt herein, die Wendel hinunter, durch die Halle und wieder hinaus.

var _pts: PackedVector3Array
var _step: float = 0.25
var _len: float = 0.0
var _mm: Array[MultiMesh] = []
var _items: Array = []  # [MultiMesh-Nr., Index, Strecke, Größe, Drehung]
var _t: float = 0.0

const SPEED := 1.15


func setup(pts: PackedVector3Array, width: float) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_meta("dynamic_gi", true)
	# auf gleichmäßige Schritte bringen
	_pts = PackedVector3Array()
	var acc := 0.0
	_pts.append(pts[0])
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := a.distance_to(b)
		var d := _step - acc
		while d <= l:
			_pts.append(a.lerp(b, d / l))
			d += _step
		acc = l - (d - _step)
	_len = (_pts.size() - 2) * _step
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var s := 0.0
	var lists: Array = [[], []]
	while s < _len - 1.0:
		var kind := 1 if rng.randf() < 0.22 else 0
		var size := Vector3(rng.randf_range(0.30, width - 0.10), rng.randf_range(0.14, 0.42), rng.randf_range(0.34, 0.66)) if kind == 0 else Vector3(0.40, 0.24, 0.60)
		(lists[kind] as Array).append([s, size, rng.randf_range(-0.07, 0.07), rng.randf()])
		s += rng.randf_range(1.15, 2.9)
	var meshes: Array[Mesh] = [BoxMesh.new(), _tote()]
	for k in 2:
		var list: Array = lists[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[k]
		mm.instance_count = list.size()
		mm.custom_aabb = AABB(Vector3(-60, -1, -45), Vector3(120, 8, 90))
		for i in list.size():
			var q: Array = list[i]
			_items.append([k, i, q[0], q[1], q[2]])
			var f: float = q[3]
			mm.set_instance_color(i, Color(0.60, 0.44, 0.29).lightened(f * 0.2 - 0.08) if k == 0 else [Color(0.03, 0.12, 0.34), Color(0.45, 0.05, 0.03), Color(0.40, 0.41, 0.42)][int(f * 2.99)])
		_mm.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if k == 0:
			mi.material_override = YardKit.make_carton_material()
		else:
			var m := Mats.std(Color.WHITE, 0.42)
			m.vertex_color_use_as_albedo = true
			mi.material_override = m
		add_child(mi)
	_process(0.0)


## Offene Kunststoffkiste mit den Maßen 1 x 1 x 1 (wird skaliert).
static func _tote() -> ArrayMesh:
	var g := Geo.new()
	g.box(Vector3(0, -0.47, 0), Vector3(0.94, 0.06, 0.94))
	for s: float in [-1.0, 1.0]:
		g.box(Vector3(s * 0.47, 0, 0), Vector3(0.05, 1.0, 0.98))
		g.box(Vector3(0, 0, s * 0.475), Vector3(0.94, 1.0, 0.04))
		g.box(Vector3(s * 0.49, 0.45, 0), Vector3(0.05, 0.1, 1.04))
		g.box(Vector3(0, 0.45, s * 0.50), Vector3(1.0, 0.1, 0.04))
	var m := g.commit()
	return m


func _process(dt: float) -> void:
	_t += dt * SPEED
	for it: Array in _items:
		var s := fmod(float(it[2]) + _t, _len)
		var f := s / _step
		var i := int(f)
		var a := _pts[i]
		var b := _pts[i + 1]
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 2, _pts.size() - 1)
		var d := (_pts[i1] - _pts[i0]).normalized()
		var size: Vector3 = it[3]
		var x := Vector3(-d.z, 0, d.x).normalized()
		var bs := Basis(x, d.cross(x) * -1.0, d) * Basis(Vector3.UP, float(it[4]))
		var y := bs.y if bs.y.y > 0.0 else -bs.y
		_mm[it[0]].set_instance_transform(it[1], Transform3D(Basis(bs.x * size.x, y * size.y, bs.z * size.z), a.lerp(b, f - i) + y * (size.y * 0.5 + 0.03)))
