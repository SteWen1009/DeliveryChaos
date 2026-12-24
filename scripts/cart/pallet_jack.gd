class_name PalletJack
extends Vehicle
## Handhubwagen: zwei Gabeln mit Holzpalette, Hydraulikpumpe, Deichsel. Beim Lenken schwenkt die ganze Deichsel samt
## Lenkrädern, die Hände gehen mit. Hinten klappt ein Trittblech für die Mitfahrt aus.

const TILLER := Vector3(0.0, 0.0, 0.33)

var _tiller: Node3D
var _lever: Node3D
var _yaw: float = 0.0
var _lev_a: float = 0.0
var _lev_v: float = 0.0


func _build() -> void:
	marks = [Vector3(-0.062, 0.0, 0.33), Vector3(0.062, 0.0, 0.33)]
	load_pos = Vector3(0.0, 0.348, -0.30)
	flag_pos = Vector3(-0.21, 0.40, 0.29)
	ride_foot = Vector3(0.135, 0.222, 0.50)
	add_painted(shape("pj_frame", _frame_shape), null, 0.16, 0.35)
	add_part(shape("pj_steel", _steel_shape), Mats.steel_dark())
	add_part(shape("pj_step", _step_shape), YardKit.pbr("mpl", 1.6, Color(0.75, 0.76, 0.78), 1, 0.7, 0.9))
	add_part(shape("pj_pallet", _pallet_shape), Mats.photo("wood", Color(1.45, 1.55, 1.50), 1.3, false, 0.0, 1.0, 1.0))
	# Laufrollen in den Gabelspitzen
	for sx: float in [-1.0, 1.0]:
		for z: float in [-0.60, -0.69]:
			add_wheel(Vector3(0.185 * sx, 0.041, z), 0.041, false, 0.0, [[_roller(0.041, 0.072), _pu()], [_hub(0.041, 0.076), Mats.zinc()]])
	# Deichsel mit Lenkrädern
	_tiller = Node3D.new()
	_tiller.name = "Tiller"
	_tiller.position = TILLER
	add_child(_tiller)
	add_painted(shape("pj_tiller", _tiller_shape), _tiller, 0.08, 0.15)
	add_part(shape("pj_pump", _pump_shape), Mats.steel_dark(), _tiller)
	add_part(shape("pj_piston", _piston_shape), Mats.zinc(), _tiller)
	add_part(shape("pj_grip", _grip_shape), Mats.rubber(), _tiller)
	_lever = Node3D.new()
	_lever.position = Vector3(0.0, 0.925, 0.235)
	_tiller.add_child(_lever)
	add_part(shape("pj_lever", func() -> Mesh:
		var g := Geo.new()
		g.box(Vector3(0, 0.02, 0.02), Vector3(0.018, 0.075, 0.010), Basis(Vector3.RIGHT, 0.5))
		g.box(Vector3(0, 0.055, 0.04), Vector3(0.05, 0.018, 0.012), Basis(Vector3.RIGHT, 0.5))
		return g.commit()), Mats.std(Color(0.55, 0.03, 0.02), 0.4), _lever)
	for sx: float in [-1.0, 1.0]:
		add_wheel(Vector3(0.062 * sx, 0.088, 0.0), 0.088, false, 0.0, [[_roller(0.088, 0.05), _pu()], [_hub(0.088, 0.054), Mats.zinc()]], [], _tiller)
	add_grips(Vector3(0.098, 0.985, 0.27), _tiller)
	for side: float in [-1.0, 1.0]:
		add_sign(Vector3(0.266 * side, 0.176, -0.27), Vector3(side, 0, 0), Vector3.UP, 0.00042)


func jolt(strength: float) -> void:
	super(strength)
	_lev_v += randf_range(8.0, 16.0) * clampf(strength / 8.0, 0.1, 1.4)


func _animate(dt: float, acc: float, _lat: float, steer: float, _on_ground: bool, bump: float) -> void:
	_yaw = lerpf(_yaw, -steer * 0.40, 1.0 - exp(-9.0 * dt))
	_tiller.rotation.y = _yaw
	_lev_v += (-_lev_a * 260.0 - _lev_v * 7.0 - acc * 3.0 + bump * 6000.0 * randf_range(-1.0, 1.0)) * dt
	_lev_a = clampf(_lev_a + _lev_v * dt, -0.35, 0.35)
	_lever.rotation.x = _lev_a


static func _pu() -> Material:
	return shape_mat("pu", func() -> Material: return Mats.std(Color(0.30, 0.055, 0.030), 0.48))


static var _mats: Dictionary = {}


static func shape_mat(key: String, builder: Callable) -> Material:
	if not _mats.has(key):
		_mats[key] = builder.call()
	return _mats[key]


## Rolle mit gerundeten Kanten (Achse = X).
static func _roller(r: float, w: float) -> Mesh:
	return shape("roller%.3f" % r, func() -> Mesh:
		var g := Geo.new()
		var h := w * 0.5
		g.lathe(PackedVector2Array([Vector2(r * 0.62, -h), Vector2(r * 0.90, -h), Vector2(r * 0.98, -h * 0.82), Vector2(r, -h * 0.6), Vector2(r, h * 0.6), Vector2(r * 0.98, h * 0.82), Vector2(r * 0.90, h), Vector2(r * 0.62, h)]),
			32, Vector3.ZERO, false, false, Vector4(-1, 0, 0, 0), Basis(Vector3.BACK, -PI * 0.5))
		return g.commit())


static func _hub(r: float, w: float) -> Mesh:
	return shape("hub%.3f" % r, func() -> Mesh:
		var g := Geo.new()
		var h := w * 0.5
		var ax := Basis(Vector3.BACK, -PI * 0.5)
		g.lathe(PackedVector2Array([Vector2(0.0, -h * 0.9), Vector2(r * 0.22, -h * 0.9), Vector2(r * 0.26, -h * 0.55), Vector2(r * 0.55, -h * 0.55), Vector2(r * 0.63, -h * 0.98)]), 24, Vector3.ZERO, false, false, Vector4(-1, 0, 0, 0), ax)
		g.lathe(PackedVector2Array([Vector2(r * 0.63, h * 0.98), Vector2(r * 0.55, h * 0.55), Vector2(r * 0.26, h * 0.55), Vector2(r * 0.22, h * 0.9), Vector2(0.0, h * 0.9)]), 24, Vector3.ZERO, false, false, Vector4(-1, 0, 0, 0), ax)
		for i in 4:  # Schrauben, damit man die Drehung sieht
			var o := Vector3(0, sin(TAU * i / 4.0), cos(TAU * i / 4.0)) * r * 0.42
			g.tube(o - Vector3(h * 0.7, 0, 0), o + Vector3(h * 0.7, 0, 0), r * 0.06, r * 0.06, 6, true)
		return g.commit())


static func _frame_shape() -> Mesh:
	var g := Geo.new()
	g.rust = 0.12
	for sx: float in [-1.0, 1.0]:
		# Gabel: oben Blech, seitlich Wangen, Spitze abgeschrägt
		g.prism(PackedVector2Array([Vector2(0.22, 0.205), Vector2(-0.70, 0.205), Vector2(-0.80, 0.180), Vector2(-0.815, 0.165), Vector2(-0.80, 0.155), Vector2(-0.70, 0.186), Vector2(0.22, 0.186)]), 0.162, 0.185 * sx)
		for e: float in [-0.077, 0.077]:
			g.prism(PackedVector2Array([Vector2(0.24, 0.200), Vector2(-0.77, 0.186), Vector2(-0.77, 0.165), Vector2(-0.55, 0.140), Vector2(0.24, 0.140)]), 0.008, 0.185 * sx + e)
		# Verstärkung am Rahmen
		g.prism(PackedVector2Array([Vector2(0.18, 0.205), Vector2(0.235, 0.205), Vector2(0.235, 0.40), Vector2(0.21, 0.40)]), 0.012, 0.225 * sx)
	# Rahmen: Rückwand mit runden Ecken und schräge Haube
	g.prism(PackedVector2Array([Vector2(0.225, 0.115), Vector2(0.225, 0.40), Vector2(0.245, 0.42), Vector2(0.262, 0.42), Vector2(0.262, 0.115)]), 0.50)
	g.prism(PackedVector2Array([Vector2(0.26, 0.42), Vector2(0.335, 0.405), Vector2(0.345, 0.385), Vector2(0.26, 0.33)]), 0.25)
	return g.commit(null, YardKit.painted(false, 0.36))


static func _steel_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		# Hebelgestänge und Rollenschwinge
		g.tube(Vector3(0.185 * sx, 0.155, 0.22), Vector3(0.185 * sx, 0.150, -0.55), 0.010, 0.010, 8)
		for e: float in [-0.044, 0.044]:
			g.box(Vector3(0.185 * sx + e, 0.075, -0.645), Vector3(0.007, 0.050, 0.155))
			g.box(Vector3(0.185 * sx + e, 0.115, -0.60), Vector3(0.007, 0.10, 0.040), Basis(Vector3.RIGHT, 0.5))
		# Arme zum Trittblech
		g.box(Vector3(0.222 * sx, 0.135, 0.42), Vector3(0.016, 0.040, 0.36))
	g.box(Vector3(0, 0.150, 0.20), Vector3(0.34, 0.028, 0.03))
	return g.commit()


static func _step_shape() -> Mesh:
	var g := Geo.new()
	g.prism(Geo.rounded(PackedVector2Array([Vector2(0.445, 0.140), Vector2(0.445, 0.157), Vector2(0.605, 0.157), Vector2(0.622, 0.175), Vector2(0.630, 0.170), Vector2(0.612, 0.140)]), 0.004, 2), 0.43)
	return g.commit()


static func _pallet_shape() -> Mesh:
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 5:  # Deckbretter
		var z := -0.665 + i * 0.1825
		g.box(Vector3(r.randf_range(-0.004, 0.004), 0.336, z), Vector3(0.60, 0.020, 0.128 if i % 2 == 0 else 0.098), Basis(Vector3.UP, r.randf_range(-0.008, 0.008)), Vector2(r.randf() * 3.0, r.randf() * 3.0))
	for x: float in [-0.27, 0.0, 0.27]:
		g.box(Vector3(x, 0.317, -0.30), Vector3(0.085, 0.018, 0.80), Basis.IDENTITY, Vector2(r.randf() * 3.0, x))
		for z: float in [-0.64, -0.30, 0.04]:
			g.box(Vector3(x, 0.262, z), Vector3(0.085, 0.092, 0.10), Basis.IDENTITY, Vector2(r.randf() * 3.0, z))
	return g.commit()


static func _tiller_shape() -> Mesh:
	var g := Geo.new()
	g.path(curve_pts(PackedVector3Array([Vector3(0, 0.44, 0.02), Vector3(0, 0.62, 0.09), Vector3(0, 0.80, 0.175)])), 0.0175, 12)
	# Griffschlaufe: von der Stange auseinander und oben quer
	for sx: float in [-1.0, 1.0]:
		g.path(curve_pts(PackedVector3Array([Vector3(0.0, 0.79, 0.17), Vector3(0.075 * sx, 0.835, 0.195), Vector3(0.150 * sx, 0.915, 0.235), Vector3(0.152 * sx, 0.965, 0.260), Vector3(0.125 * sx, 0.985, 0.270)]), 7), 0.0125, 10)
	g.tube(Vector3(-0.13, 0.985, 0.27), Vector3(0.13, 0.985, 0.27), 0.0125, 0.0125, 10)
	g.box(Vector3(0, 0.885, 0.218), Vector3(0.062, 0.075, 0.034), Basis(Vector3.RIGHT, 0.45))
	return g.commit(null, YardKit.painted(false, 0.36))


static func _grip_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		g.tube(Vector3(0.040 * sx, 0.985, 0.27), Vector3(0.150 * sx, 0.985, 0.27), 0.0185, 0.0185, 14, true)
	return g.commit()


static func _pump_shape() -> Mesh:
	var g := Geo.new()
	g.lathe(PackedVector2Array([Vector2(0.0, 0.15), Vector2(0.058, 0.15), Vector2(0.060, 0.16), Vector2(0.060, 0.30), Vector2(0.046, 0.32), Vector2(0.036, 0.33), Vector2(0.036, 0.36), Vector2(0.0, 0.36)]), 26)
	g.box(Vector3(0, 0.20, 0.052), Vector3(0.07, 0.085, 0.05))
	g.tube(Vector3(0, 0.22, 0.075), Vector3(0, 0.34, 0.075), 0.020, 0.020, 14, true)
	# Gelenkgabel der Deichsel
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(0.028 * sx, 0.40, 0.015), Vector3(0.010, 0.15, 0.052))
	g.tube(Vector3(-0.045, 0.425, 0.015), Vector3(0.045, 0.425, 0.015), 0.010, 0.010, 10, true)
	# Achse der Lenkräder
	g.tube(Vector3(-0.10, 0.088, 0), Vector3(0.10, 0.088, 0), 0.012, 0.012, 10, true)
	g.box(Vector3(0, 0.12, 0), Vector3(0.045, 0.08, 0.07))
	return g.commit()


static func _piston_shape() -> Mesh:
	var g := Geo.new()
	g.tube(Vector3(0, 0.35, 0), Vector3(0, 0.41, 0), 0.021, 0.021, 18, true)
	g.tube(Vector3(0, 0.33, 0.075), Vector3(0, 0.405, 0.06), 0.011, 0.011, 12, true)
	return g.commit()
