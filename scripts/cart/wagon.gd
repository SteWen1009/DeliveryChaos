class_name Wagon
extends Vehicle
## Bollerwagen: Holzkasten auf vier Luftreifen, Schiebebügel hinten, vorne die hochgeklappte Zugdeichsel, die bei jedem
## Stoß wippt. Schwer zu stoppen, aber der Schnellste.

var _bar: Node3D
var _bar_a: float = 0.0
var _bar_v: float = 0.0


func _build() -> void:
	marks = [Vector3(-0.265, 0.0, 0.25), Vector3(0.265, 0.0, 0.25)]
	load_pos = Vector3(0.0, 0.345, -0.13)
	flag_pos = Vector3(-0.29, 0.60, 0.33)
	ride_foot = Vector3(0.16, 0.302, 0.53)
	ride_shift = Vector3(0.0, 0.0, 0.05)
	var wood := Mats.photo("wood", Color(1.05, 0.78, 0.50), 1.1, false, 0.0, 0.9, 0.8)
	add_part(shape("wg_wood", _wood_shape), wood)
	add_painted(shape("wg_frame", _frame_shape), null, 0.10, 0.35)
	add_part(shape("wg_steel", _steel_shape), Mats.steel_dark())
	add_part(shape("wg_step", func() -> Mesh:
		var s := Geo.new()
		s.box(Vector3(0, 0.232, 0.49), Vector3(0.46, 0.008, 0.12))
		return s.commit()), YardKit.pbr("mpl", 1.6, Color(0.7, 0.71, 0.73), 1, 0.7, 0.9))
	var foam := Geo.new()
	foam.tube(Vector3(-0.245, 0.985, 0.60), Vector3(0.245, 0.985, 0.60), 0.0215, 0.0215, 16, true)
	add_part(foam.commit(), Mats.rubber())
	for sx: float in [-1.0, 1.0]:
		for z: float in [-0.47, 0.25]:
			add_wheel(Vector3(0.265 * sx, 0.135, z), 0.135, z < 0.0, 0.25, [tyre(0.135, 0.075), [rim(0.135, 0.068), color_mat]],
				[[shape("wg_fork%d" % int(z < 0.0), _fork_shape.bind(z < 0.0, sx)), Mats.steel_dark()]] if z < 0.0 else [])
	_bar = Node3D.new()
	_bar.position = Vector3(0.0, 0.235, -0.685)
	add_child(_bar)
	add_painted(shape("wg_bar", _bar_shape), _bar, 0.08, 0.2)
	add_part(shape("wg_bargrip", func() -> Mesh:
		var h := Geo.new()
		h.tube(Vector3(-0.085, 0.60, -0.052), Vector3(0.085, 0.60, -0.052), 0.0165, 0.0165, 14, true)
		return h.commit()), Mats.rubber(), _bar)
	add_grips(Vector3(0.18, 0.985, 0.60))
	for side: float in [-1.0, 1.0]:
		var p := Geo.new()
		p.box(Vector3(0.3215 * side, 0.475, -0.13), Vector3(0.004, 0.125, 0.70))
		add_part(p.commit(), color_mat)
		add_sign(Vector3(0.3235 * side, 0.475, -0.13), Vector3(side, 0, 0), Vector3.UP, 0.00068)


func jolt(strength: float) -> void:
	super(strength)
	_bar_v += randf_range(3.0, 7.0) * clampf(strength / 8.0, 0.1, 1.4)


func _animate(dt: float, acc: float, _lat: float, _steer: float, _on_ground: bool, bump: float) -> void:
	_bar_v += (-_bar_a * 90.0 - _bar_v * 3.2 + acc * 1.6 + bump * 2600.0 * randf_range(-1.0, 1.0)) * dt
	_bar_a += _bar_v * dt
	if _bar_a < -0.02:  # schlägt an der Bordwand an
		_bar_a = -0.02
		_bar_v = absf(_bar_v) * 0.4
	_bar.rotation.x = minf(_bar_a, 0.5)


static func _wood_shape() -> Mesh:
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 7:  # Boden
		g.box(Vector3(-0.255 + 0.085 * i, 0.326, -0.13), Vector3(0.081, 0.018, 0.97), Basis.IDENTITY, Vector2(r.randf() * 4.0, r.randf() * 4.0))
	for k in 3:  # Bordwände aus je drei Brettern
		var y := 0.375 + 0.100 * k
		for sx: float in [-1.0, 1.0]:
			g.box(Vector3(0.306 * sx, y, -0.13), Vector3(0.017, 0.088, 0.99), Basis.IDENTITY, Vector2(r.randf() * 4.0, r.randf() * 4.0))
		for z: float in [-0.618, 0.358]:
			g.box(Vector3(0, y, z), Vector3(0.592, 0.088, 0.017), Basis.IDENTITY, Vector2(r.randf() * 4.0, r.randf() * 4.0))
	return g.commit()


static func _frame_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		for z: float in [-0.625, 0.365]:  # Eckwinkel
			g.box(Vector3(0.3165 * sx, 0.47, z - signf(z) * 0.022), Vector3(0.005, 0.32, 0.05))
			g.box(Vector3(0.296 * sx, 0.47, z + signf(z) * 0.0035), Vector3(0.045, 0.32, 0.005))
		g.box(Vector3(0.20 * sx, 0.296, -0.13), Vector3(0.035, 0.036, 0.94))  # Längsträger
		# Schiebebügel
		g.path(curve_pts(PackedVector3Array([Vector3(0.225 * sx, 0.30, 0.34), Vector3(0.262 * sx, 0.36, 0.392), Vector3(0.275 * sx, 0.62, 0.440), Vector3(0.275 * sx, 0.88, 0.545), Vector3(0.262 * sx, 0.965, 0.590), Vector3(0.235 * sx, 0.985, 0.60)]), 7), 0.0145, 12)
	g.tube(Vector3(-0.24, 0.985, 0.60), Vector3(0.24, 0.985, 0.60), 0.0145, 0.0145, 12)
	g.box(Vector3(0, 0.278, -0.47), Vector3(0.52, 0.030, 0.06))
	return g.commit(null, YardKit.painted(false, 0.36))


static func _steel_shape() -> Mesh:
	var g := Geo.new()
	g.tube(Vector3(-0.31, 0.135, 0.25), Vector3(0.31, 0.135, 0.25), 0.011, 0.011, 10, true)
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(0.20 * sx, 0.21, 0.25), Vector3(0.012, 0.17, 0.05))
		g.box(Vector3(0.20 * sx, 0.232, 0.43), Vector3(0.014, 0.022, 0.24))
		for z: float in [-0.60, -0.13, 0.34]:  # Schrauben
			for y: float in [0.375, 0.575]:
				g.tube(Vector3(0.312 * sx, y, z), Vector3(0.3205 * sx, y, z), 0.0075, 0.006, 8, true)
	g.box(Vector3(0, 0.235, -0.655), Vector3(0.09, 0.05, 0.07))
	return g.commit()


static func _fork_shape(_front: bool, _sx: float) -> Mesh:
	var g := Geo.new()
	g.tube(Vector3(-0.047, 0, 0), Vector3(0.047, 0, 0), 0.0085, 0.0085, 10, true)
	for s: float in [-1.0, 1.0]:
		g.box(Vector3(0.0455 * s, 0.075, 0), Vector3(0.005, 0.165, 0.032))
	g.box(Vector3(0, 0.155, 0), Vector3(0.096, 0.007, 0.05))
	return g.commit()


static func _bar_shape() -> Mesh:
	var g := Geo.new()
	g.path(curve_pts(PackedVector3Array([Vector3(0, 0.0, 0.0), Vector3(0, 0.12, -0.035), Vector3(0, 0.40, -0.045), Vector3(0, 0.60, -0.052)]), 6), 0.0125, 12)
	g.tube(Vector3(-0.09, 0.60, -0.052), Vector3(0.09, 0.60, -0.052), 0.011, 0.011, 10, true)
	return g.commit(null, YardKit.painted(false, 0.36))
