class_name Gondolas
extends Node3D
## Umlaufseilbahn: Kabinen hängen am Seil, fahren auf der einen Seite hinauf und auf der anderen herunter und schaukeln leicht.

const SPEED := 3.4
const HALF := 2.1       ## Abstand der Seile zur Mitte
const EVERY := 33.0

var _up := PackedVector3Array()   ## Mittellinie des Seils, Punkte alle 1 m
var _side := Vector3.RIGHT
var _len := 0.0
var _cabs: Array[Node3D] = []
var _t := 0.0


func setup(pts: Array[Vector3], side: Vector3) -> void:
	_side = side
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_meta("dynamic_gi", true)
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		var k := int(l)
		for j in k:
			var f := float(j) / k
			_up.append(pts[i].lerp(pts[i + 1], f) - Vector3(0, l * l * 0.00042 * 4.0 * f * (1.0 - f), 0))  # Durchhang
	_up.append(pts[-1])
	_len = _up.size() - 1.0
	var g := Geo.new()
	for sg: float in [-1.0, 1.0]:
		for i in range(0, _up.size() - 1, 4):
			var j := mini(i + 4, _up.size() - 1)
			g.tube(_up[i] + side * HALF * sg, _up[j] + side * HALF * sg, 0.028, 0.028, 5)
	YardKit.inst(self, g.commit(null, Mats.steel_dark()), Transform3D.IDENTITY, null, false)
	var m := _cabin()
	for i in int(_len * 2.0 / EVERY):
		var c := Node3D.new()
		add_child(c)
		YardKit.inst(c, m, Transform3D.IDENTITY)
		_cabs.append(c)
	_process(0.0)


## Kabine, Aufhängung im Ursprung.
func _cabin() -> ArrayMesh:
	var s := LandKit.Stack.new()
	var r := s.g("red")
	var k := s.g("iron")
	k.box(Vector3(0, 0, 0), Vector3(0.14, 0.16, 0.5))
	k.tube(Vector3(0, 0, 0), Vector3(0.32, -0.25, 0), 0.035, 0.035, 8)
	k.tube(Vector3(0.32, -0.25, 0), Vector3(0.32, -0.95, 0), 0.035, 0.035, 8)
	k.tube(Vector3(0.32, -0.95, 0), Vector3(0, -1.2, 0), 0.035, 0.035, 8)
	r.box(Vector3(0, -1.27, 0), Vector3(1.35, 0.12, 1.55))
	r.box(Vector3(0, -2.85, 0), Vector3(1.45, 0.62, 1.7))
	k.box(Vector3(0, -3.2, 0), Vector3(1.2, 0.1, 1.45))
	for x: float in [-0.68, 0.68]:
		for z: float in [-0.78, 0.78]:
			LandKit.beam(r, Vector3(x, -2.6, z), Vector3(x * 0.95, -1.3, z * 0.94), 0.07)
		s.g("glass").quad(Vector3(x, -2.54, -0.74), Vector3(x, -2.54, 0.74), Vector3(x * 0.95, -1.33, 0.70), Vector3(x * 0.95, -1.33, -0.70), Vector3(signf(x), 0, 0))
		LandKit.beam(r, Vector3(x * 1.01, -2.6, 0), Vector3(x * 0.96, -1.3, 0), 0.045)
		for i in 4:  # Skihalter
			k.tube(Vector3(x * 1.08, -2.75, -0.4 + i * 0.26), Vector3(x * 1.14, -2.55, -0.4 + i * 0.26), 0.014, 0.014, 5)
	for z: float in [-0.78, 0.78]:
		s.g("glass").quad(Vector3(-0.64, -2.54, z), Vector3(0.64, -2.54, z), Vector3(0.61, -1.33, z * 0.94), Vector3(-0.61, -1.33, z * 0.94), Vector3(0, 0, signf(z)))
	s.g("lamp").box(Vector3(0, -1.36, 0), Vector3(0.5, 0.04, 0.2))
	LandKit.snow_pad(s.g("snow"), Vector3(0, -1.22, 0), 1.36, 1.56, 0.16)
	return s.build()


func _process(dt: float) -> void:
	_t += dt
	var full := _len * 2.0
	for i in _cabs.size():
		var s := fposmod(_t * SPEED + i * full / _cabs.size(), full)
		var up := s < _len
		var q := s if up else full - s
		var a := int(q)
		var b := mini(a + 1, _up.size() - 1)
		var p := _up[a].lerp(_up[b], q - a)
		# an den Umlenkscheiben wechselt die Kabine weich die Seite
		var sd := smoothstep(0.0, 4.5, q) * smoothstep(0.0, 4.5, _len - q) * (1.0 if up else -1.0)
		var d := _up[b] - _up[a] if b > a else _up[a] - _up[a - 1]
		d.y = 0.0
		var swing := 0.035 * sin(_t * 1.3 + i * 2.1)
		_cabs[i].transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP) * Basis(Vector3.BACK, swing) * Basis(Vector3.RIGHT, 0.02 * sin(_t * 0.9 + i)), p + _side * HALF * sd)
