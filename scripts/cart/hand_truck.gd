class_name HandTruck
extends Vehicle
## Sackkarre (Fotoscan "Hand Truck" von Poly Haven): nach hinten gekippt, mit ausklappbaren Stützrollen, auf deren Bügel
## der Kurier mitfährt. Leicht und wendig.

const TILT := 0.733  ## 42 Grad nach hinten
const AXLE := Vector3(0.0, 0.0955, -0.21)

static var _split: Array = []  ## [Rahmen, linkes Rad, rechtes Rad, Material]

var _strap: Node3D
var _strap_a: float = 0.0
var _strap_v: float = 0.0


func _build() -> void:
	grip_side = true
	marks = [Vector3(-0.256, 0.0, AXLE.z), Vector3(0.256, 0.0, AXLE.z)]
	load_tilt = TILT
	var tilt := Transform3D(Basis(Vector3.RIGHT, TILT) * Basis(Vector3.UP, PI), AXLE) * Transform3D(Basis.IDENTITY, Vector3(0, -0.0955, 0))
	# Ladefläche: Mitte der Schaufel (Modell z = 0.33 vor der Achse)
	load_pos = tilt * Vector3(0.0, 0.022, 0.345)
	flag_pos = Vector3(-0.21, 0.95, 0.46)
	ride_foot = Vector3(0.145, 0.262, 0.60)
	ride_shift = Vector3(0.0, 0.0, 0.10)
	_split_scan()
	var body := add_part(_split[0], null)
	body.transform = tilt
	# Räder aus dem Scan drehen sich um die Achse
	for i in 2:
		var x: float = -0.256 if i == 0 else 0.256
		var flip := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(-x, -0.0955, 0.0))
		add_wheel(AXLE + Vector3(-x, 0, 0), 0.0955, false, 0.0, [[_split[1 + i], null, flip]])
	# Griffe, Rückenplatte und Gurt in Spielerfarbe
	var g := Geo.new()
	for x: float in [0.186, -0.199]:  # Rohrmitten der beiden Holme im Scan
		var pts := PackedVector3Array()
		for p: Vector2 in [Vector2(1.288, 0.111), Vector2(1.318, 0.084), Vector2(1.347, 0.054), Vector2(1.374, 0.024), Vector2(1.398, -0.004)]:
			pts.append(tilt * Vector3(x, p.x, p.y))
		g.path(curve_pts(pts, 5), 0.0195, 14)
		var e := pts[4]
		g.tube(e, e + (pts[4] - pts[3]).normalized() * 0.004, 0.0195, 0.018, 14, true)
	add_part(g.commit(), color_mat)
	var gp := tilt * Vector3(0.0, 1.349, 0.052)
	add_grips(Vector3(0.192, gp.y, gp.z))
	var plate := Geo.new()
	plate.box(tilt * Vector3(-0.006, 0.912, 0.1435), Vector3(0.36, 0.17, 0.004), Basis(Vector3.RIGHT, TILT))
	add_part(plate.commit(), color_mat)
	var nb := tilt.basis * Vector3(0, 0, -1)
	add_sign(tilt * Vector3(-0.006, 0.912, 0.1412), nb, tilt.basis * Vector3.UP, 0.00040)
	# Stützbügel mit zwei Schwenkrollen und Trittblech
	add_part(shape("ht_strut", _strut_shape), Mats.steel_dark())
	add_part(shape("ht_step", func() -> Mesh:
		var s := Geo.new()
		s.box(Vector3(0, 0.193, 0.42), Vector3(0.40, 0.008, 0.13))
		return s.commit()), YardKit.pbr("mpl", 1.6, Color(0.7, 0.71, 0.73), 1, 0.7, 0.9))
	for sx: float in [-1.0, 1.0]:
		add_wheel(Vector3(0.165 * sx, 0.055, 0.42), 0.055, true, 0.0, [[PalletJack._roller(0.055, 0.030), Mats.rubber()], [PalletJack._hub(0.055, 0.034), Mats.zinc()]],
			[[shape("ht_fork", _fork_shape), Mats.zinc()]])
	# loses Ende des Spanngurts
	_strap = Node3D.new()
	_strap.position = tilt * Vector3(-0.218, 0.70, 0.166)
	add_child(_strap)
	var st := Geo.new()
	st.box(Vector3(0, -0.13, 0), Vector3(0.028, 0.26, 0.0025))
	st.box(Vector3(0, -0.265, 0), Vector3(0.030, 0.018, 0.006))
	add_part(st.commit(), color_mat, _strap)


func jolt(strength: float) -> void:
	super(strength)
	_strap_v += randf_range(-9.0, 9.0) * clampf(strength / 8.0, 0.1, 1.4)


func _animate(dt: float, acc: float, lat: float, _steer: float, on_ground: bool, bump: float) -> void:
	_strap_v += (-sin(_strap_a) * (9.8 if on_ground else 1.5) * 5.0 - acc * 3.6 - _strap_v * 1.8 + bump * 5000.0 * randf_range(-1.0, 1.0)) * dt
	_strap_a = clampf(_strap_a + _strap_v * dt, -1.3, 1.3)
	_strap.rotation = Vector3(-_strap_a, 0.0, clampf(-lat * 0.03, -0.5, 0.5))


## Den Scan in Rahmen und zwei drehbare Räder zerlegen (Räder = alles nahe der Achse außerhalb von x = 0,229).
static func _split_scan() -> void:
	if not _split.is_empty():
		return
	var part: Dictionary = Props.parts("htruck")[0]
	var mesh: Mesh = part["mesh"]
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var sel: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for t in range(0, ix.size(), 3):
		var k := 0
		for s in [1, 2]:
			var sx: float = -1.0 if s == 1 else 1.0
			var all := true
			for j in 3:
				var p := v[ix[t + j]]
				if p.x * sx < 0.2285 or Vector2(p.y - 0.0955, p.z).length() > 0.0975:
					all = false
					break
			if all:
				k = s
		for j in 3:
			sel[k].append(ix[t + j])
	for k in 3:
		var b := a.duplicate()
		b[Mesh.ARRAY_INDEX] = sel[k]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		m.surface_set_material(0, mesh.surface_get_material(0))
		_split.append(m)


static func _strut_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		g.path(curve_pts(PackedVector3Array([Vector3(0.175 * sx, 0.165, -0.13), Vector3(0.18 * sx, 0.172, 0.10), Vector3(0.18 * sx, 0.180, 0.36), Vector3(0.18 * sx, 0.180, 0.49)]), 5), 0.0125, 10)
		g.tube(Vector3(0.18 * sx, 0.182, 0.36), Vector3(0.190 * sx, 0.590, 0.012), 0.0105, 0.0105, 10, true)
	g.tube(Vector3(-0.18, 0.180, 0.49), Vector3(0.18, 0.180, 0.49), 0.0125, 0.0125, 10, true)
	g.tube(Vector3(-0.18, 0.180, 0.36), Vector3(0.18, 0.180, 0.36), 0.0105, 0.0105, 10, true)
	return g.commit()


static func _fork_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(0.022 * sx, 0.032, 0), Vector3(0.004, 0.085, 0.034))
	g.box(Vector3(0, 0.076, 0), Vector3(0.05, 0.006, 0.044))
	g.tube(Vector3(0, 0.076, 0), Vector3(0, 0.125, 0), 0.010, 0.010, 10, true)
	g.tube(Vector3(-0.026, 0, 0), Vector3(0.026, 0, 0), 0.006, 0.006, 8, true)
	return g.commit()
