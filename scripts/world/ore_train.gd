class_name OreTrain
extends Node3D
## Grubenbahn: Akkulok mit drei Loren fährt aus dem einen Stollen quer durchs Tal in den anderen und kommt nach einer Pause
## von der Gegenseite zurück. Vor dem Wagen bremst sie.

const SPEED := 4.2
const GAP: Array[float] = [0.0, 2.35, 4.45, 6.55]
const PAUSE := 7.0

var _path := PackedVector3Array()
var _len := 0.0
var _s := 0.0
var _v := 0.0
var _wait := 0.0
var _held := 0.0
var _dir := 1.0
var _cars: Array[AnimatableBody3D] = []
var _wheels: Array[Node3D] = []
var _cart: Node3D


## pts: Punkte alle 0,25 m
func setup(pts: PackedVector3Array) -> void:
	_path = pts
	_len = (pts.size() - 1) * 0.25
	for i in 4:
		var b := AnimatableBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		b.sync_to_physics = false
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		b.set_meta("dynamic_gi", true)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.05, 1.35, 1.95)
		cs.shape = bs
		cs.position.y = 0.72
		b.add_child(cs)
		add_child(b)
		_cars.append(b)
		if i == 0:
			_loco(b)
		else:
			_lore(b, i)
	_s = _len * 0.30
	_place(true)


func _wheel(n: Node3D, z: float) -> void:
	var ax := Node3D.new()
	ax.position = Vector3(0, 0.27, z)
	n.add_child(ax)
	_wheels.append(ax)
	var g := Geo.new()
	g.tube(Vector3(-0.44, 0, 0), Vector3(0.44, 0, 0), 0.03, 0.03, 8)
	for sg: float in [-1.0, 1.0]:
		g.tube(Vector3(sg * 0.35, 0, 0), Vector3(sg * 0.41, 0, 0), 0.18, 0.18, 22, true)
		g.tube(Vector3(sg * 0.33, 0, 0), Vector3(sg * 0.35, 0, 0), 0.21, 0.21, 22, true)
		for i in 5:
			var a := TAU * i / 5.0
			g.tube(Vector3(sg * 0.41, sin(a) * 0.10, cos(a) * 0.10), Vector3(sg * 0.42, sin(a) * 0.10, cos(a) * 0.10), 0.03, 0.03, 6, true)
	YardKit.inst(ax, g.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)


## Muldenkipper mit Erz.
func _lore(n: Node3D, k: int) -> void:
	var g := Geo.new()
	g.rust = 0.7
	for sg: float in [-1.0, 1.0]:
		g.box(Vector3(sg * 0.26, 0.42, 0), Vector3(0.08, 0.12, 1.75))
		for z: float in [-0.52, 0.52]:
			g.box(Vector3(sg * 0.26, 0.32, z), Vector3(0.10, 0.18, 0.2))
		g.box(Vector3(0, 0.42, sg * 0.92), Vector3(0.36, 0.16, 0.12))
	# Wanne: unten schmal, oben breit
	var lo := Vector2(0.30, 0.62)
	var hi := Vector2(0.56, 0.86)
	var y0 := 0.50
	var y1 := 1.22
	for t: float in [0.0, 0.03]:
		var s := 1.0 if t == 0.0 else -1.0
		for sg: float in [-1.0, 1.0]:
			g.quad(Vector3(sg * (lo.x - t), y0 + t, -lo.y + t), Vector3(sg * (lo.x - t), y0 + t, lo.y - t), Vector3(sg * (hi.x - t), y1, hi.y - t), Vector3(sg * (hi.x - t), y1, -hi.y + t), Vector3(sg * 0.9, -0.35, 0).normalized() * s)
			g.quad(Vector3(-lo.x + t, y0 + t, sg * (lo.y - t)), Vector3(lo.x - t, y0 + t, sg * (lo.y - t)), Vector3(hi.x - t, y1, sg * (hi.y - t)), Vector3(-hi.x + t, y1, sg * (hi.y - t)), Vector3(0, -0.3, sg * 0.95).normalized() * s)
	for sg: float in [-1.0, 1.0]:
		g.tube(Vector3(sg * hi.x, y1, -hi.y), Vector3(sg * hi.x, y1, hi.y), 0.03, 0.03, 8)
		g.tube(Vector3(-hi.x, y1, sg * hi.y), Vector3(hi.x, y1, sg * hi.y), 0.03, 0.03, 8)
		for z: float in [-0.4, 0.0, 0.4]:
			g.box(Vector3(sg * 0.445, 0.86, z), Vector3(0.04, 0.74, 0.05), Basis(Vector3.BACK, -sg * 0.35))
	YardKit.paint(YardKit.inst(n, g.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.20, 0.15, 0.11), 0.85, -1, Color.WHITE, k * 3.1)
	_wheel(n, -0.52)
	_wheel(n, 0.52)
	var heap := Geo.new()
	var f := func(u: float, v: float) -> Vector3:
		var x := (u - 0.5) * 2.0
		var z := (v - 0.5) * 2.0
		return Vector3(x * 0.52, 1.10 + 0.22 * (1.0 - x * x) * (1.0 - z * z) + 0.04 * sin(x * 9.0 + k) * sin(z * 11.0), z * 0.82)
	LandKit.patch(heap, 12, 14, f)
	YardKit.inst(n, heap.commit(null, YardKit.pbr("dry", 0.8, Color(1.0, 0.85, 0.62), 1, 1.0, 0.0)), Transform3D.IDENTITY)
	var rng := RandomNumberGenerator.new()
	rng.seed = k
	for i in 9:
		var p := Vector3(rng.randf_range(-0.36, 0.36), 0, rng.randf_range(-0.62, 0.62))
		p.y = 1.10 + 0.20 * (1.0 - pow(p.x / 0.52, 2.0)) * (1.0 - pow(p.z / 0.82, 2.0))
		var part: Dictionary = Props.parts("nrk")[i % Props.parts("nrk").size()]
		var mi := YardKit.inst(n, part["mesh"], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.5)), p))
		if i % 3 == 0:
			mi.material_override = LandKit.mat("gold")


func _loco(n: Node3D) -> void:
	var g := Geo.new()
	g.rust = 0.35
	g.box(Vector3(0, 0.46, 0), Vector3(0.80, 0.16, 1.95))
	g.box(Vector3(0, 0.92, -0.28), Vector3(0.92, 0.78, 1.15))
	g.box(Vector3(0, 1.33, -0.28), Vector3(0.84, 0.06, 1.05))
	g.box(Vector3(0, 0.74, 0.86), Vector3(0.92, 0.44, 0.16))
	for i in 5:
		g.box(Vector3(0.465, 0.78 + i * 0.08, -0.28), Vector3(0.012, 0.03, 0.7))
		g.box(Vector3(-0.465, 0.78 + i * 0.08, -0.28), Vector3(0.012, 0.03, 0.7))
	YardKit.paint(YardKit.inst(n, g.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.62, 0.36, 0.02), 0.5)
	var d := Geo.new()
	d.box(Vector3(0, 0.80, 0.55), Vector3(0.5, 0.08, 0.36))
	d.box(Vector3(0, 0.62, 0.55), Vector3(0.4, 0.3, 0.3))
	d.tube(Vector3(0.28, 0.9, 0.24), Vector3(0.28, 1.28, 0.32), 0.018, 0.018, 8)
	d.tube(Vector3(-0.42, 0.95, 0.9), Vector3(-0.42, 1.75, 0.9), 0.025, 0.025, 8)
	d.tube(Vector3(0.42, 0.95, 0.9), Vector3(0.42, 1.75, 0.9), 0.025, 0.025, 8)
	d.tube(Vector3(-0.42, 1.75, 0.9), Vector3(0.42, 1.75, 0.9), 0.025, 0.025, 8)
	for z: float in [-1.0, 1.0]:
		d.box(Vector3(0, 0.46, z), Vector3(0.4, 0.2, 0.1))
		d.tube(Vector3(0, 1.18 if z < 0.0 else 0.92, z * 0.88), Vector3(0, 1.18 if z < 0.0 else 0.92, z * 0.97), 0.10, 0.11, 18)
	YardKit.inst(n, d.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
	for z: float in [-1.0, 1.0]:
		var l := Geo.new()
		l.disc(Vector3(0, 1.18 if z < 0.0 else 0.92, z * 0.965), Vector3(0, 0, z), 0.095, 18)
		YardKit.inst(n, l.commit(null, YardKit.glow(Color(1.0, 0.86, 0.60), 9.0)), Transform3D.IDENTITY, null, false)
	_wheel(n, -0.55)
	_wheel(n, 0.55)


func _at(s: float) -> Transform3D:
	var f := clampf(s, 0.0, _len - 0.01) / 0.25
	var i := int(f)
	var p := _path[i].lerp(_path[mini(i + 1, _path.size() - 1)], f - i)
	var d := _path[mini(i + 3, _path.size() - 1)] - _path[maxi(i - 3, 0)]
	return Transform3D(Basis.looking_at(d.normalized() * _dir, Vector3.UP), p)


func _place(jump: bool) -> void:
	for i in _cars.size():
		_cars[i].transform = _at(_s - GAP[i] * _dir)
		if jump:
			_cars[i].reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_cart):
		_cart = get_tree().get_first_node_in_group("carts") as Node3D
	if _wait > 0.0:
		_wait -= dt
		return
	var want := SPEED
	if _cart != null:
		var q := _cars[0].to_local(_cart.global_position)
		var ahead := absf(q.x) < 1.5 and q.z < 0.6 and q.z > -6.0 and absf(q.y) < 1.8
		_held = _held + dt if ahead else maxf(_held - dt * 0.5, 0.0)
		if ahead:  # erst halten, nach zwei Sekunden langsam weiterschieben (sonst stehen sich beide im Weg)
			want = 0.0 if _held < 2.0 else 1.1
	_v = move_toward(_v, want, dt * (7.0 if want < _v else 1.6))
	_s += _v * dt * _dir
	for w in _wheels:
		w.rotation.x -= _v * dt / 0.18
	if (_dir > 0.0 and _s > _len - 1.0) or (_dir < 0.0 and _s < 1.0):
		# im Berg wenden
		_dir = -_dir
		_s = _len - 1.0 if _dir < 0.0 else 1.0
		_wait = PAUSE
		_v = 0.0
		_place(true)
		return
	_place(false)
