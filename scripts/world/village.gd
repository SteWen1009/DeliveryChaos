class_name Village
extends RefCounted
## Das verschneite Bergdorf (rund 114 x 78 m, Norden = -Z): Dorfplatz mit großer Tanne in der Mitte, Kirche auf dem Hügel (NW),
## vereister Bach mit überdachter Holzbrücke (O), zugefrorener Teich (SO), Rodelhügel (SW), Seilbahn quer übers Dorf.

const HALF_X := 59.0
const HALF_Z := 42.0
const GROUND_LAYER := 1 | 16

const OUTLINE: PackedVector2Array = [Vector2(-53, -31), Vector2(-32, -38), Vector2(-6, -36), Vector2(16, -39), Vector2(40, -36), Vector2(55, -25), Vector2(56, -4), Vector2(57, 14),
	Vector2(51, 32), Vector2(28, 38), Vector2(4, 36), Vector2(-20, 39), Vector2(-44, 36), Vector2(-56, 23), Vector2(-54, 4), Vector2(-57, -15)]
const STREAM_PTS: PackedVector2Array = [Vector2(29, -50), Vector2(27, -36), Vector2(27.5, -22), Vector2(26.5, -10), Vector2(29, 0), Vector2(30, 9), Vector2(30, 14)]
const POND := Vector2(30.0, 16.0)
const POND_R := Vector2(12.5, 9.0)
const SQUARE := Vector2(-3.0, -7.0)
const CHURCH := Vector3(-24.0, 0.65, -20.0)      ## x, Drehung, z
const HILL := Vector2(-37.0, 21.0)
const BRIDGE_Z := -10.0
const BRIDGE_X := Vector2(20.9, 32.3)
const BRIDGE_W := 4.8
const STATIONS: Array = [
	[-43.0, -27.0, 0.0], [-1.0, -29.6, 0.0], [37.0, -27.6, 0.0], [49.6, -6.0, -PI * 0.5],
	[45.0, 27.6, PI], [8.0, 29.0, PI], [-20.0, 31.5, PI], [-46.8, 8.0, PI * 0.5]]
## Häuser: [x, z, Drehung, Breite, Tiefe, Holz, Läden, Putz]
const HOUSES: Array = [
	[11.4, -20.0, -0.70, 8.6, 8.4, "honey", "green", "plaster"], [12.6, 1.6, -1.66, 7.8, 8.0, "brown", "red", "ochre"], [-19.4, 1.6, 2.35, 8.4, 8.4, "brown", "green", "plaster"],
	[-3.2, 10.2, 3.10, 9.6, 7.6, "honey", "red", "rose"], [-13.6, -31.0, 0.30, 7.6, 7.4, "brown", "blue", "plaster"], [14.2, -32.6, -0.12, 7.6, 7.2, "honey", "green", "ochre"],
	[49.0, -18.6, -1.10, 7.8, 7.4, "brown", "red", "plaster"], [48.6, 10.4, -1.42, 7.8, 8.0, "honey", "blue", "plaster"], [-42.6, -14.6, 1.45, 6.8, 7.2, "honey", "green", "rose"],
	[-5.4, 21.8, 2.95, 8.4, 7.6, "brown", "blue", "plaster"], [23.6, 32.4, 3.24, 8.2, 7.0, "honey", "red", "plaster"]]
const HUT: Array = [39.0, -16.2, 2.7]            ## Heustadl
const LIFT := Vector2(-49.2, -5.6)               ## Talstation der Seilbahn
const LIFT_DIR := Vector2(0.922, 0.387)
const PYLONS: Array = [[17.5, 13.0], [66.0, 17.0]]
const SPAWN := Vector3(5.6, 0.0, 14.4)
const PATHS: Array[PackedVector2Array] = [
	[Vector2(-12, -8), Vector2(-22, -8), Vector2(-34, -5), Vector2(-42, 1), Vector2(-46, 8)],
	[Vector2(-10, -14), Vector2(-14, -23), Vector2(-24, -32), Vector2(-34, -31), Vector2(-43, -27), Vector2(-50, -15), Vector2(-46, -1), Vector2(-46, 8)],
	[Vector2(-3, -16), Vector2(-2, -24), Vector2(0, -30), Vector2(6, -27), Vector2(20, -26), Vector2(19, -12)],
	[Vector2(6, -9), Vector2(18, -10), Vector2(34, -10), Vector2(42, -8), Vector2(49, -6)],
	[Vector2(37, -28), Vector2(43, -23), Vector2(42, -8), Vector2(40, 2), Vector2(43, 14), Vector2(46, 28), Vector2(34, 28), Vector2(16, 27), Vector2(8, 29), Vector2(-4, 31), Vector2(-20, 31.5), Vector2(-32, 34), Vector2(-46, 28), Vector2(-50, 18), Vector2(-46, 8)],
	[Vector2(4, -3), Vector2(5.5, 4), Vector2(5.5, 14), Vector2(7, 28)],
	[Vector2(5.5, 14), Vector2(18, 15)],
	[Vector2(-10, -3), Vector2(-11, 6), Vector2(-12.5, 15), Vector2(-14, 24), Vector2(-20, 31)],
	[Vector2(-12.5, 17), Vector2(-24, 20), Vector2(-37, 21), Vector2(-46, 16), Vector2(-46, 8)]]

static var _t: Terrain
static var _near: ArrayMesh
static var _far: ArrayMesh
static var _n: Array[FastNoiseLite] = []
static var _out: PackedVector2Array
static var _stream: PackedVector2Array
static var _paths: Array[PackedVector2Array] = []
static var _flats: Array = []
static var _deck := 0.0


static func height_at(x: float, z: float) -> float:
	return _t.height_at(x, z) if _t != null else 0.0


static func floor_at(x: float, y: float, z: float) -> float:
	if x > BRIDGE_X.x and x < BRIDGE_X.y and absf(z - BRIDGE_Z) < BRIDGE_W * 0.5 and y > _deck - 0.6:
		return maxf(_deck, height_at(x, z))
	return height_at(x, z)


## 1 = blankes Eis
static func _ice(p: Vector2) -> float:
	if p.x < 14.0 or p.x > 46.0:
		return 0.0
	var e := ((p - POND) / POND_R).length()
	return maxf(1.0 - smoothstep(0.90, 1.04, e), 1.0 - smoothstep(1.7, 2.7, Terrain.line_dist(p, _stream)))


static func grip_at(x: float, z: float) -> float:
	if x > BRIDGE_X.x and x < BRIDGE_X.y and absf(z - BRIDGE_Z) < BRIDGE_W * 0.5:
		return 0.9
	return lerpf(0.76, 0.045, _ice(Vector2(x, z)))


static func draw_map(rect: Callable, disc: Callable, poly: Callable) -> void:
	poly.call(OUTLINE, Color(0.17, 0.20, 0.25))
	disc.call(HILL, 11.0, Color(0.22, 0.26, 0.32))
	disc.call(HILL, 6.0, Color(0.28, 0.32, 0.39))
	disc.call(Vector2(CHURCH.x, CHURCH.z), 10.0, Color(0.22, 0.26, 0.32))
	for l in _paths:
		for i in l.size() - 1:
			var s := (l[i + 1] - l[i]).orthogonal().normalized() * 1.8
			poly.call(PackedVector2Array([l[i] + s, l[i + 1] + s, l[i + 1] - s, l[i] - s]), Color(0.10, 0.12, 0.155))
	disc.call(SQUARE, 9.5, Color(0.10, 0.12, 0.155))
	var ice := Color(0.24, 0.50, 0.62)
	for i in _stream.size() - 1:
		if _stream[i].y > -37.0:
			var s := (_stream[i + 1] - _stream[i]).orthogonal().normalized() * 2.2
			poly.call(PackedVector2Array([_stream[i] + s, _stream[i + 1] + s, _stream[i + 1] - s, _stream[i] - s]), ice)
	var q := PackedVector2Array()
	for k in 28:
		q.append(POND + Vector2.from_angle(TAU * k / 28.0) * POND_R)
	poly.call(q, ice)
	rect.call(BRIDGE_X.x, BRIDGE_Z - 2.4, BRIDGE_X.y, BRIDGE_Z + 2.4, Color(0.46, 0.34, 0.22))


# --- Gelände ---------------------------------------------------------------------------------------

static func _base(x: float, z: float) -> float:
	return 2.4 * smoothstep(10.0, -36.0, z) + 0.30 * _n[0].get_noise_2d(x, z)


static func _setup() -> void:
	if not _n.is_empty():
		return
	for e: Array in [[0.045, 3], [0.17, 3], [0.016, 4], [0.0052, 5]]:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = e[0]
		f.fractal_octaves = e[1]
		f.seed = 40 + _n.size()
		_n.append(f)
	_n[3].fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_out = Terrain.smooth_line(OUTLINE, 3.0, true)
	_stream = Terrain.smooth_line(STREAM_PTS, 1.5)
	for p in PATHS:
		_paths.append(Terrain.smooth_line(p, 2.5))
	# ebene Plätze: Mitte, Radius
	var f := [[SQUARE.x, SQUARE.y, 9.0], [SPAWN.x, SPAWN.z, 4.0], [LIFT.x, LIFT.y, 5.5], [HUT[0], HUT[1], 4.0]]
	for s: Array in HOUSES:
		f.append([s[0], s[1], maxf(s[3], s[4]) * 0.62])
	for s: Array in STATIONS:
		f.append([s[0] - sin(s[2]) * 2.0, s[1] - cos(s[2]) * 2.0, 6.0])
	for q: Array in f:
		_flats.append([Vector2(q[0], q[1]), q[2], _base(q[0], q[1])])
	_deck = _base(26.5, BRIDGE_Z) + 0.03


static func _height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var n1 := _n[1].get_noise_2d(x, z)
	var y := _base(x, z) + 0.05 * n1
	var d := Terrain.poly_dist(p, _out) if absf(x) < 75.0 and absf(z) < 60.0 else maxf(absf(x) - 55.0, absf(z) - 38.0)
	if d < 10.0:
		for f: Array in _flats:
			var fd := p.distance_to(f[0])
			if fd < float(f[1]) + 4.5:
				y = lerpf(f[2], y, smoothstep(float(f[1]), float(f[1]) + 4.5, fd))
		# Kirchhügel und Rodelhügel
		var cd := p.distance_to(Vector2(CHURCH.x, CHURCH.z))
		if cd < 15.0:
			y += 1.7 * (1.0 - smoothstep(8.6, 14.8, cd))
		var hd := p.distance_to(HILL)
		if hd < 13.0:
			y += 3.3 * (1.0 - smoothstep(1.8, 12.6, hd + n1 * 0.4))
		# Bach und Teich
		if x > 12.0 and x < 48.0:
			for e: float in [BRIDGE_X.x, BRIDGE_X.y]:
				y = lerpf(_deck - 0.03, y, smoothstep(2.6, 5.5, p.distance_to(Vector2(e, BRIDGE_Z))))
			var sd := Terrain.line_dist(p, _stream)
			var pd := ((p - POND) / POND_R).length()
			var bank := 1.0 - smoothstep(2.0, 5.6, sd + n1 * 0.3)
			var bed := 2.4 * smoothstep(10.0, -36.0, z) - 0.95
			y = lerpf(y, bed, bank)
			y = lerpf(-0.95, y, smoothstep(0.96, 1.36, pd + n1 * 0.03))
		# Wege sind leicht eingefahren
		var wd := 9.0
		for l in _paths:
			wd = minf(wd, Terrain.line_dist(p, l))
		if d < 0.0:
			y += 0.22 * smoothstep(2.0, 4.2, wd) * smoothstep(8.5, 11.0, p.distance_to(SQUARE)) * (1.0 - _ice(p)) * _off_flats(p)
	if d > -1.0:
		# Schneewall am Rand, dann Hang, dann Berge
		y += 1.1 * smoothstep(-1.0, 2.2, d + n1 * 0.5)
		y += 11.0 * smoothstep(1.0, 38.0, d) * (1.0 + 0.6 * _n[2].get_noise_2d(x, z))
		if d > 14.0:
			var r := _n[3].get_noise_2d(x, z) * 0.5 + 0.5
			var up := smoothstep(20.0, 330.0, d)
			y += up * (40.0 + 230.0 * r * r) + 9.0 * _n[2].get_noise_2d(x * 1.7, z * 1.7) * smoothstep(14.0, 60.0, d)
	return y


static func _off_flats(p: Vector2) -> float:
	var k := 1.0
	for f: Array in _flats:
		k = minf(k, smoothstep(float(f[1]) - 1.0, float(f[1]) + 2.0, p.distance_to(f[0])))
	return k


static func _paint(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	if absf(x) > 66.0 or absf(z) > 50.0:
		# Bergwald: dunkle Flecken auf den Hängen
		var d := maxf(absf(x) - 55.0, absf(z) - 38.0)
		var w := smoothstep(-0.15, 0.2, _n[2].get_noise_2d(x * 1.3, z * 1.3)) * smoothstep(40.0, 80.0, d) * (1.0 - smoothstep(150.0, 260.0, d))
		return Color(0, 0, 0, 1.0 - w)
	var tr := 0.0
	for l in _paths:
		tr = maxf(tr, 1.0 - smoothstep(1.4, 3.0, Terrain.line_dist(p, l)))
	var sq := 1.0 - smoothstep(7.5, 10.5, p.distance_to(SQUARE))
	var ice := _ice(p)
	return Color(maxf(tr, sq) * (1.0 - ice), ice, clampf(maxf(sq * 0.95, tr * 0.42 * (1.0 - smoothstep(16.0, 30.0, p.distance_to(SQUARE)))), 0.0, 1.0))


static func ground_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/snow_ground.gdshader")
	for a: Array in [["s_c", "snow", "c"], ["s_n", "snow", "n"], ["f_c", "snowf", "c"], ["f_n", "snowf", "n"], ["p_c", "cob", "c"], ["p_n", "cob", "n"], ["p_r", "cob", "r"], ["k_c", "rface", "c"], ["k_n", "rface", "n"]]:
		m.set_shader_parameter(a[0], YardKit.tex(a[1], a[2]))
	m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
	m.set_shader_parameter("simple", Settings.lvl("tex") == 0)
	return m


static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	_setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var root := Node3D.new()
	root.name = "Village"
	parent.add_child(root)
	var full: bool = opts.get("full", true)
	if _t == null:
		_t = Terrain.new(_height, HALF_X + 10.0, HALF_Z + 8.0, 0.5)
		_near = _t.mesh(_paint)
		_far = Terrain.far_mesh(_height, _paint, HALF_X + 10.0, HALF_Z + 8.0, 760.0, 64, 440)
	LandKit.lighten({"slamp": 7000, "wlant": 3000, "fpit": 12000, "gnome": 8000, "stump": 8000, "dqt": 8000})
	var gm := ground_material()
	var g := YardKit.inst(root, _near, Transform3D.IDENTITY, gm)
	g.name = "Ground"
	g.layers = GROUND_LAYER
	YardKit.inst(root, _far, Transform3D.IDENTITY, gm).name = "Umland"
	_t.collider(root)
	_borders(root)
	var ice: Array[Transform3D] = []
	for i in HOUSES.size():
		_chalet(root, HOUSES[i], i, rng, ice)
	_church(root, ice, rng)
	_hut(root)
	_icicles(root, ice)
	_bridge(root)
	_lift(root)
	_square(root, rng)
	_pond(root, rng)
	_lamps(root)
	_firs(root, rng)
	_details(root, rng)
	var stations := _stations(root)
	var pads: Array[Node3D] = []
	_jumps(root, pads)
	if full:
		_loose_props(root, rng)
	var snow := Snowfall.new()
	root.add_child(snow)
	var spots := _spots(rng, pads)
	var spawn := SPAWN + Vector3(0, height_at(SPAWN.x, SPAWN.z), 0)
	if full:
		spots = Maps.nav().reachable_only(spawn, spots)
	return {"stations": stations, "spots": spots, "pads": pads, "spawn": spawn, "spawn_yaw": 0.0, "root": root}


static func _borders(root: Node3D) -> void:
	for i in _out.size():
		var a := _out[i]
		var b := _out[(i + 1) % _out.size()]
		var m := (a + b) * 0.5
		var yaw := -atan2(b.y - a.y, b.x - a.x)
		var l := a.distance_to(b)
		var out := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon(m + out, _out):
			out = -out
		var w := m + out * 1.5
		YardKit.box_body(root, Vector3(w.x, 7, w.y), Vector3(l + 1.4, 18, 0.6), yaw)
		Maps.solid(w.x, w.y, l * 0.5 + 0.3, 1.0, yaw, "wall")
		var far := m + out * 5.5
		Maps.solid(far.x, far.y, l * 0.5 + 2.0, 3.6, yaw, "wall")
	for sg: float in [-1.0, 1.0]:  # Brückengeländer
		Maps.solid((BRIDGE_X.x + BRIDGE_X.y) * 0.5, BRIDGE_Z + sg * 2.5, (BRIDGE_X.y - BRIDGE_X.x) * 0.5, 0.15, 0.0, "edge")


# --- Häuser --------------------------------------------------------------------------------------------

## Berghaus: Steinsockel, verputztes Erdgeschoss, Holzstock mit Balkon, Satteldach mit dicker Schneedecke. Giebel = +Z.
static func _chalet(root: Node3D, q: Array, no: int, rng: RandomNumberGenerator, ice: Array[Transform3D]) -> void:
	var w: float = q[3]
	var d: float = q[4]
	var wood: String = q[5]
	var col: String = q[6]
	var n := Node3D.new()
	n.name = "Haus%d" % no
	n.transform = YardKit.at(q[0], height_at(q[0], q[1]), q[1], q[2])
	root.add_child(n)
	var s := LandKit.Stack.new()
	var h1 := 2.75
	var h2 := 2.35 + 0.15 * (no % 3)
	var y1 := 0.35 + h1
	var y2 := y1 + h2
	var tan_a := 0.46
	var ov := 0.95
	var ridge := y2 + (w * 0.5 + 0.12) * tan_a
	s.g("stone").box(Vector3(0, -0.45, 0), Vector3(w + 0.14, 1.7, d + 0.14))
	s.g(q[7]).box(Vector3(0, 0.35 + h1 * 0.5, 0), Vector3(w, h1, d))
	# Holzstock kragt etwas vor
	var ww := w + 0.24
	var dd := d + 0.24
	s.g(wood).box(Vector3(0, y1 + h2 * 0.5, 0), Vector3(ww, h2, dd), Basis.IDENTITY, Vector2(no * 0.7, no * 0.4))
	for sz: float in [-1.0, 1.0]:
		var z := sz * dd * 0.5
		# Giebeldreieck aus Brettern
		var rows := 9
		for r in rows:
			var a := y2 + (ridge - y2) * r / rows
			var b := y2 + (ridge - y2) * (r + 1) / rows
			var wa := ww * 0.5 * (1.0 - float(r) / rows)
			var wb := ww * 0.5 * (1.0 - float(r + 1) / rows)
			s.g(wood).quad(Vector3(-wa * sz, a, z), Vector3(wa * sz, a, z), Vector3(wb * sz, b, z), Vector3(-wb * sz, b, z), Vector3(0, 0, sz), Vector2(no + 0.0, r * 0.3), Vector2(no + wa * 2.0, r * 0.3 + b - a))
		# Balkenlage und Köpfe
		LandKit.beam(s.g("dark"), Vector3(-ww * 0.5 - 0.02, y1 + 0.02, z + sz * 0.02), Vector3(ww * 0.5 + 0.02, y1 + 0.02, z + sz * 0.02), 0.10, 0.26)
		for i in 7:
			var x := lerpf(-w * 0.5 + 0.3, w * 0.5 - 0.3, i / 6.0)
			LandKit.beam(s.g("dark"), Vector3(x, y1 - 0.14, z - sz * 0.2), Vector3(x, y1 - 0.14, z + sz * 0.22), 0.14, 0.18)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("dark"), Vector3(sx * ww * 0.5, y1, sz * dd * 0.5), Vector3(sx * ww * 0.5, y2, sz * dd * 0.5), 0.2)
	# Dach: Pfetten, Bretterunterseite, Ortgang, Schnee
	var z0 := -dd * 0.5 - 0.75
	var z1 := dd * 0.5 + 1.35
	var half := ww * 0.5 + ov
	var top := ridge + 0.16
	for sx: float in [-1.0, 1.0]:
		var e := Vector3(sx * half, top - half * tan_a, 0)
		var nn := Vector3(sx * tan_a, 1, 0).normalized()
		s.g(wood).quad(Vector3(e.x, e.y - 0.12, z0), Vector3(e.x, e.y - 0.12, z1), Vector3(0, top - 0.12, z1), Vector3(0, top - 0.12, z0), -nn, Vector2.ZERO, Vector2(z1 - z0, half * 1.1))
		s.g("shingle").quad(Vector3(e.x, e.y, z0), Vector3(e.x, e.y, z1), Vector3(0, top, z1), Vector3(0, top, z0), nn, Vector2.ZERO, Vector2(z1 - z0, half * 1.1))
		s.g("dark").quad(Vector3(e.x, e.y - 0.14, z0), Vector3(e.x, e.y - 0.14, z1), Vector3(e.x, e.y + 0.02, z1), Vector3(e.x, e.y + 0.02, z0), Vector3(sx, 0, 0))
		for z: float in [z0, z1]:
			LandKit.beam(s.g("dark"), Vector3(sx * (half + 0.03), e.y - 0.10, z), Vector3(0, top - 0.07, z), 0.06, 0.28)
		for k: float in [0.0, 0.52, 0.97]:
			var px := sx * ww * 0.5 * k
			LandKit.beam(s.g("dark"), Vector3(px, top - absf(px) * tan_a - 0.24, z0 + 0.1), Vector3(px, top - absf(px) * tan_a - 0.24, z1 - 0.1), 0.18, 0.2)
		# Sparrenköpfe an der Traufe
		for i in int((z1 - z0) / 0.75):
			var z := z0 + 0.35 + i * 0.75
			LandKit.beam(s.g("dark"), Vector3(sx * (ww * 0.5 - 0.1), top - (ww * 0.5 - 0.1) * tan_a - 0.2, z), Vector3(sx * (half - 0.05), e.y - 0.2, z), 0.09, 0.14)
		for i in int((z1 - z0) * 3.4):
			if rng.randf() < 0.80:
				ice.append(n.transform * Transform3D(Basis.from_scale(Vector3(1, 1, 1) * Vector3(rng.randf_range(0.7, 1.2), pow(rng.randf(), 2.2) * 0.85 + 0.10, rng.randf_range(0.7, 1.2))),
					Vector3(sx * (half + 0.03), e.y - 0.10, z0 + 0.1 + i / 3.4)))
	LandKit.roof_snow(s.g("snow"), top, half + 0.10, z0 - 0.08, z1 + 0.08, tan_a, 0.36 + 0.05 * (no % 3), no * 1.7)
	# Kamin
	var cx := w * (0.2 if no % 2 == 0 else -0.2)
	var cz := -d * 0.18
	s.g(q[7]).box(Vector3(cx, top + 0.15, cz), Vector3(0.62, 2.0, 0.62))
	s.g("stone").box(Vector3(cx, top + 1.18, cz), Vector3(0.78, 0.12, 0.78))
	s.g("dark").box(Vector3(cx, top + 1.36, cz), Vector3(0.44, 0.3, 0.44))
	LandKit.snow_pad(s.g("snow"), Vector3(cx, top + 1.24, cz), 0.8, 0.8, 0.2)
	if no % 3 != 2:
		var sm := Fx.plume(16, 5.5, 0.35, 2.3, [[0.0, Color(0.62, 0.64, 0.70, 0.0)], [0.12, Color(0.62, 0.64, 0.70, 0.34)], [1.0, Color(0.7, 0.72, 0.78, 0.0)]], 0.85)
		sm.position = Vector3(cx, top + 1.5, cz)
		sm.preprocess = 6.0
		sm.visibility_range_end = 90.0
		n.add_child(sm)
	# Balkon über die ganze Giebelseite
	var bz := dd * 0.5
	var bd := 1.15
	for i in 5:
		s.g("dark").box(Vector3(0, y1 + 0.02, bz + 0.12 + i * 0.22), Vector3(ww + 0.2, 0.05, 0.21), Basis.IDENTITY, Vector2(0, i * 0.3))
	for i in 5:
		var x := lerpf(-ww * 0.5 + 0.1, ww * 0.5 - 0.1, i / 4.0)
		LandKit.beam(s.g("dark"), Vector3(x, y1 - 0.12, bz - 0.2), Vector3(x, y1 - 0.12, bz + bd), 0.13, 0.17)
		LandKit.beam(s.g(wood), Vector3(x, y1, bz + bd - 0.06), Vector3(x, top - absf(x) * tan_a - 0.3 if i % 2 == 0 else y1 + 1.02, bz + bd - 0.06), 0.11)
	LandKit.beam(s.g("dark"), Vector3(-ww * 0.5 - 0.1, y1 + 1.0, bz + bd - 0.06), Vector3(ww * 0.5 + 0.1, y1 + 1.0, bz + bd - 0.06), 0.14, 0.08)
	LandKit.beam(s.g("dark"), Vector3(-ww * 0.5, y1 + 0.18, bz + bd - 0.06), Vector3(ww * 0.5, y1 + 0.18, bz + bd - 0.06), 0.06, 0.08)
	var cnt := int(ww / 0.17)
	for i in cnt:
		var x := -ww * 0.5 + (i + 0.5) * ww / cnt
		for e: Array in [[0.36, 0.13, 0.36], [0.58, 0.085, 0.14], [0.80, 0.13, 0.32]]:  # ausgesägte Bretter
			s.g(wood).box(Vector3(x, y1 + float(e[0]), bz + bd - 0.03), Vector3(e[1], e[2], 0.028), Basis.IDENTITY, Vector2(i * 0.31, 0))
	for sx: float in [-1.0, 1.0]:
		LandKit.beam(s.g("dark"), Vector3(sx * ww * 0.5, y1 + 1.0, bz), Vector3(sx * ww * 0.5, y1 + 1.0, bz + bd), 0.12, 0.08)
		for i in 5:
			s.g(wood).box(Vector3(sx * ww * 0.5, y1 + 0.58, bz + 0.14 + i * 0.2), Vector3(0.028, 0.78, 0.13), Basis.IDENTITY, Vector2(i * 0.31, 0))
	LandKit.snow_pad(s.g("snow"), Vector3(0, y1 + 1.04, bz + bd - 0.06), ww + 0.2, 0.17, 0.12)
	# Fenster und Türen
	var fr := Transform3D(Basis.IDENTITY, Vector3(0, 0, d * 0.5))
	var up := Transform3D(Basis.IDENTITY, Vector3(0, 0, bz))
	var k := no * 7
	var door_x := -w * 0.24 if no % 2 == 0 else w * 0.24
	LandKit.door(s, fr * Transform3D(Basis.IDENTITY, Vector3(door_x, 0.36, 0)), 1.1, 2.1, wood, "dark")
	s.g("stone").box(Vector3(door_x, 0.17, d * 0.5 + 0.55), Vector3(1.9, 0.32, 1.1))
	for x: float in ([-door_x, -door_x * 0.05] if w > 8.0 else [-door_x]):
		LandKit.window(s, fr * Transform3D(Basis.IDENTITY, Vector3(x, 1.85, 0)), 1.0, 1.15, k, rng.randf() < 0.75, col)
		k += 1
	for x: float in [-w * 0.30, w * 0.30]:
		LandKit.window(s, up * Transform3D(Basis.IDENTITY, Vector3(x, y1 + 1.25, 0)), 0.9, 1.1, k, rng.randf() < 0.75, col)
		k += 1
	LandKit.window(s, up * Transform3D(Basis.IDENTITY, Vector3(0, y1 + 1.05, 0)), 0.95, 1.95, k, true, "")
	LandKit.window(s, up * Transform3D(Basis.IDENTITY, Vector3(0, y2 + 0.72, 0)), 0.7, 0.7, k + 1, rng.randf() < 0.5, "")
	k += 2
	for side: Array in [[PI * 0.5, w * 0.5, d], [-PI * 0.5, w * 0.5, d], [PI, d * 0.5, w]]:
		var b := Basis(Vector3.UP, side[0])
		for fl in 2:
			for x: float in [-float(side[2]) * 0.27, float(side[2]) * 0.27]:
				var o := float(side[1]) + (0.12 if fl == 1 else 0.0)
				LandKit.window(s, Transform3D(b, b * Vector3(x, 0, o) + Vector3(0, 1.85 if fl == 0 else y1 + 1.2, 0)), 0.9, 1.05, k, rng.randf() < 0.6, col)
				k += 1
	# Schneewehen an den Wänden
	for sx: float in [-1.0, 1.0]:
		LandKit.snow_pad(s.g("snow"), Vector3(sx * (w * 0.5 + 0.40), -0.12, 0), 1.5, d + 0.9, 0.62)
	LandKit.snow_pad(s.g("snow"), Vector3(0, -0.12, -d * 0.5 - 0.4), w + 1.2, 1.5, 0.66)
	LandKit.snow_pad(s.g("snow"), Vector3(-door_x * 1.1, -0.1, d * 0.5 + 0.35), w * 0.5, 1.0, 0.44)
	s.flush(n)
	_woodpile(n, Vector3((w * 0.5 + 0.32) * (1.0 if no % 2 == 0 else -1.0), 0.34, -d * 0.05), PI * 0.5, 2.6, 8)
	# Licht an der Tür
	_wall_lamp(n, Vector3(door_x + 0.95, 2.25, d * 0.5 + 0.16))
	LandKit.omni(n, Vector3(door_x + 0.95, 2.2, d * 0.5 + 0.75), Color(1.0, 0.60, 0.28), 2.6, 9.0, 60.0)
	YardKit.box_body(root, n.transform * Vector3(0, 2.2, 0.25), Vector3(w + 0.5, 6.5, d + 0.7), q[2])
	var c := n.transform * Vector3(0, 0, 0.25)
	Maps.solid(c.x, c.z, w * 0.5 + 0.2, d * 0.5 + 0.35, q[2], "cont", Color(0.62, 0.46, 0.34))


static func _wall_lamp(n: Node3D, at: Vector3) -> void:
	Props.add(n, "wlant", Transform3D(Basis.from_scale(Vector3.ONE * 0.9), at - Vector3(0, 0.2, 0)), "", true, false, 50.0)
	var d := Fx.glow_dot(0.30, Color(1.0, 0.62, 0.28), 7.0)
	d.position = at + Vector3(0, 0.0, 0.05)
	n.add_child(d)


## Gestapelte Scheite, Stirnseiten nach vorn.
static func _woodpile(n: Node3D, at: Vector3, yaw: float, l: float, rows: int) -> void:
	var g := Geo.new()
	var e := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 100.0 + l * 7.0)
	for r in rows:
		var c := int(l / 0.17)
		for i in c:
			var rad := rng.randf_range(0.065, 0.088)
			var p := Vector3(-l * 0.5 + (i + 0.5 + 0.5 * (r % 2)) * l / c, 0.08 + r * 0.142, rng.randf_range(-0.03, 0.03))
			g.tube(p - Vector3(0, 0, 0.2), p + Vector3(0, 0, 0.2), rad, rad, 7)
			for sg: float in [-1.0, 1.0]:
				e.disc(p + Vector3(0, 0, 0.2 * sg), Vector3(0, 0, sg), rad, 7)
	var m := g.commit(null, LandKit.mat("post"))
	e.commit(m, LandKit.mat("raw"))
	var sn := Geo.new()
	LandKit.snow_pad(sn, Vector3(0, rows * 0.142 + 0.02, 0), l + 0.15, 0.5, 0.2)
	sn.commit(m, LandKit.mat("snow"))
	YardKit.inst(n, m, Transform3D(Basis(Vector3.UP, yaw), at))


static func _icicles(root: Node3D, xfs: Array[Transform3D]) -> void:
	var g := Geo.new()
	g.tube(Vector3.ZERO, Vector3(0.004, -0.55, 0), 0.030, 0.017, 6)
	g.tube(Vector3(0.004, -0.55, 0), Vector3(0, -1.0, 0), 0.017, 0.002, 6)
	YardKit.multi(root, "Icicles", g.commit(null, LandKit.mat("ice")), null, xfs, PackedColorArray(), false, 60.0)


## Dorfkirche mit Zwiebelturm; der Turm steht vorn (+Z).
static func _church(root: Node3D, ice: Array[Transform3D], rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Church"
	n.transform = YardKit.at(CHURCH.x, height_at(CHURCH.x, CHURCH.z), CHURCH.z, CHURCH.y)
	root.add_child(n)
	var s := LandKit.Stack.new()
	var w := 7.6
	var d := 10.5
	var h := 5.4
	var nz := -2.2  # Mitte des Langhauses
	var tan_a := 1.05
	s.g("stone").box(Vector3(0, -0.6, nz), Vector3(w + 0.3, 2.0, d + 0.3))
	s.g("plaster").box(Vector3(0, h * 0.5 + 0.3, nz), Vector3(w, h, d))
	var ev := h + 0.3
	var top := ev + (w * 0.5 + 0.45) * tan_a
	for sz: float in [-1.0, 1.0]:
		s.g("plaster").tri(Vector3(-w * 0.5, ev, nz + sz * d * 0.5), Vector3(w * 0.5, ev, nz + sz * d * 0.5), Vector3(0, ev + w * 0.5 * tan_a, nz + sz * d * 0.5), Vector3(0, 0, sz))
	for sx: float in [-1.0, 1.0]:
		var e := Vector3(sx * (w * 0.5 + 0.45), ev, 0)
		var nn := Vector3(sx * tan_a, 1, 0).normalized()
		var za := nz - d * 0.5 - 0.35
		var zb := nz + d * 0.5 + 0.2
		s.g("shingle").quad(Vector3(e.x, e.y, za), Vector3(e.x, e.y, zb), Vector3(0, top, zb), Vector3(0, top, za), nn, Vector2.ZERO, Vector2(zb - za, 6.2))
		s.g("dark").quad(Vector3(e.x, e.y - 0.1, za), Vector3(e.x, e.y - 0.1, zb), Vector3(0, top - 0.1, zb), Vector3(0, top - 0.1, za), -nn)
		s.g("dark").box(Vector3(e.x, e.y - 0.06, (za + zb) * 0.5), Vector3(0.10, 0.2, zb - za))
		for i in 26:
			if rng.randf() < 0.8:
				ice.append(n.transform * Transform3D(Basis.from_scale(Vector3(1.1, pow(rng.randf(), 2.0) * 1.0 + 0.1, 1.1)), Vector3(e.x, e.y - 0.14, lerpf(za + 0.2, zb - 0.2, i / 25.0))))
		# hohe Fenster
		var b := Basis(Vector3.UP, sx * PI * 0.5)
		for i in 3:
			var x := lerpf(-3.4, 3.4, i / 2.0)
			var at := b * Vector3(x, 0, w * 0.5) + Vector3(0, 3.0, nz)
			LandKit.window(s, Transform3D(b, at), 0.95, 2.7, 80 + i, true, "", "stone")
			s.g("stone").box(at + b * Vector3(0, 1.52, 0.03), Vector3(1.3, 0.2, 0.12), b)
			s.g("stone").box(b * Vector3(x + 1.7, 0, w * 0.5 + 0.2) + Vector3(0, 2.0, nz), Vector3(0.55, 4.2, 0.5), b)
			LandKit.snow_pad(s.g("snow"), b * Vector3(x + 1.7, 0, w * 0.5 + 0.2) + Vector3(0, 4.08, nz), 0.6, 0.6, 0.2)
		LandKit.snow_pad(s.g("snow"), Vector3(sx * (w * 0.5 + 0.5), -0.1, nz), 1.9, d + 1.0, 0.8)
	LandKit.roof_snow(s.g("snow"), top, w * 0.5 + 0.5, nz - d * 0.5 - 0.42, nz + d * 0.5 + 0.24, tan_a, 0.30, 4.0)
	# Turm
	var t := 3.7
	var tz := nz + d * 0.5 + t * 0.5 - 0.2
	var th := 13.2
	s.g("stone").box(Vector3(0, -0.4, tz), Vector3(t + 0.35, 2.6, t + 0.35))
	s.g("plaster").box(Vector3(0, th * 0.5, tz), Vector3(t, th, t))
	for y: float in [4.6, 8.6, th]:
		s.g("stone").box(Vector3(0, y, tz), Vector3(t + 0.3, 0.22, t + 0.3))
	LandKit.snow_pad(s.g("snow"), Vector3(0, th + 0.08, tz), t + 0.4, t + 0.4, 0.35)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i in 12:
				s.g("stone").box(Vector3(sx * t * 0.5, 1.6 + i * 0.95, tz + sz * t * 0.5), Vector3(0.5 if i % 2 == 0 else 0.34, 0.5, 0.34 if i % 2 == 0 else 0.5))
	for i in 4:
		var b := Basis(Vector3.UP, i * PI * 0.5)
		var o := func(p: Vector3) -> Vector3: return b * (p + Vector3(0, 0, t * 0.5)) + Vector3(0, 0, tz)
		# Schallöffnung mit Lamellen
		s.g("black").box(o.call(Vector3(0, 10.9, 0.0)), Vector3(1.15, 2.3, 0.06), b)
		for k in 9:
			s.g("dark").box(o.call(Vector3(0, 9.95 + k * 0.24, 0.05)), Vector3(1.1, 0.05, 0.16), b * Basis(Vector3.RIGHT, 0.6))
		s.g("stone").box(o.call(Vector3(0, 12.15, 0.05)), Vector3(1.55, 0.22, 0.16), b)
		s.g("stone").box(o.call(Vector3(0, 9.7, 0.06)), Vector3(1.45, 0.14, 0.2), b)
		if i % 2 == 0 and i != 2 or i % 2 == 1:
			_clock(s, Transform3D(b, o.call(Vector3(0, 7.1, 0.02))))
	LandKit.door(s, Transform3D(Basis.IDENTITY, Vector3(0, 0.2, tz + t * 0.5)), 1.5, 2.6, "dark", "stone")
	s.g("stone").box(Vector3(0, 0.05, tz + t * 0.5 + 0.8), Vector3(2.8, 0.34, 1.6))
	# Zwiebelhaube
	s.g("tin").lathe(PackedVector2Array([Vector2(2.05, th + 0.25), Vector2(1.75, th + 0.75), Vector2(1.25, th + 1.25), Vector2(1.12, th + 1.7), Vector2(1.45, th + 2.2), Vector2(1.62, th + 2.8), Vector2(1.5, th + 3.45), Vector2(1.1, th + 4.1),
		Vector2(0.62, th + 4.7), Vector2(0.3, th + 5.4), Vector2(0.10, th + 6.4)]), 28, Vector3(0, 0, tz), true)
	s.g("gold").lathe(PackedVector2Array([Vector2(0.0, th + 6.3), Vector2(0.2, th + 6.42), Vector2(0.26, th + 6.6), Vector2(0.2, th + 6.78), Vector2(0.0, th + 6.9)]), 16, Vector3(0, 0, tz), true)
	s.g("gold").box(Vector3(0, th + 7.45, tz), Vector3(0.07, 1.2, 0.07))
	s.g("gold").box(Vector3(0, th + 7.65, tz), Vector3(0.62, 0.07, 0.07))
	var mi := s.flush(n)
	mi.name = "Church"
	var cap := LandKit.Stack.new()
	cap.g("tin").lathe(PackedVector2Array([Vector2(1.46, th + 2.2), Vector2(1.63, th + 2.8), Vector2(1.51, th + 3.45), Vector2(1.11, th + 4.1), Vector2(0.63, th + 4.7), Vector2(0.31, th + 5.4)]), 28, Vector3(0, 0, tz), true)
	LandKit.snow_on(cap.flush(n), 1.25)
	_wall_lamp(n, Vector3(1.25, 2.6, tz + t * 0.5 + 0.12))
	LandKit.omni(n, Vector3(0.6, 2.8, tz + t * 0.5 + 1.2), Color(1.0, 0.62, 0.30), 3.0, 10.0, 65.0)
	# Strahler, die den Turm von unten beleuchten
	for sx: float in [-1.0, 1.0]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx * 5.0, 0.6, tz + 5.5)
		sp.light_color = Color(1.0, 0.72, 0.42)
		sp.light_energy = 9.0
		sp.spot_range = 24.0
		sp.spot_angle = 24.0
		sp.spot_attenuation = 0.8
		sp.light_volumetric_fog_energy = 0.25
		n.add_child(sp)
		sp.look_at_from_position(sp.position, Vector3(0, 10.5, tz), Vector3.UP)
	YardKit.box_body(root, n.transform * Vector3(0, 3, nz), Vector3(w + 0.6, 7, d + 0.6), CHURCH.y)
	YardKit.box_body(root, n.transform * Vector3(0, 6, tz), Vector3(t + 0.4, 13, t + 0.4), CHURCH.y)
	var a := n.transform * Vector3(0, 0, nz)
	Maps.solid(a.x, a.z, w * 0.5 + 0.35, d * 0.5 + 0.3, CHURCH.y, "cont", Color(0.80, 0.78, 0.72))
	a = n.transform * Vector3(0, 0, tz + 0.3)
	Maps.solid(a.x, a.z, t * 0.5 + 0.3, t * 0.5 + 0.7, CHURCH.y, "cont", Color(0.80, 0.78, 0.72))


static func _clock(s: LandKit.Stack, xf: Transform3D) -> void:
	var b := xf.basis
	var nn := (b * Vector3.BACK).normalized()
	s.g("white").disc(xf * Vector3(0, 0, 0.02), nn, 0.82, 32)
	for i in 12:
		var a := TAU * i / 12.0
		s.g("black").box(xf * Vector3(sin(a) * 0.68, cos(a) * 0.68, 0.03), Vector3(0.05, 0.16, 0.02), b * Basis(Vector3.BACK, -a))
	for e: Array in [[-0.95, 0.40, 0.07], [0.55, 0.62, 0.05]]:
		var dir := Vector3(sin(e[0]), cos(e[0]), 0)
		s.g("black").box(xf * (dir * float(e[1]) * 0.42 + Vector3(0, 0, 0.05)), Vector3(e[2], e[1], 0.02), b * Basis(Vector3.BACK, -float(e[0])))
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		s.g("gold").box(xf * Vector3(sin(a) * 0.84, cos(a) * 0.84, 0.03), Vector3(0.23, 0.06, 0.06), b * Basis(Vector3.BACK, -a))


## Heustadl aus Rundholz, halb offen, mit Schneedach.
static func _hut(root: Node3D) -> void:
	var n := Node3D.new()
	n.transform = YardKit.at(HUT[0], height_at(HUT[0], HUT[1]), HUT[1], HUT[2])
	root.add_child(n)
	var s := LandKit.Stack.new()
	var w := 4.8
	var d := 4.4
	for i in 11:
		var y := 0.14 + i * 0.235
		for sz: float in [-1.0, 1.0]:
			if sz > 0.0 and i > 1 and i < 9:
				for sx: float in [-1.0, 1.0]:
					s.g("post").tube(Vector3(sx * (w * 0.5 + 0.2), y, sz * d * 0.5), Vector3(sx * w * 0.24, y, sz * d * 0.5), 0.125, 0.125, 9, true)
			else:
				s.g("post").tube(Vector3(-w * 0.5 - 0.2, y, sz * d * 0.5), Vector3(w * 0.5 + 0.2, y, sz * d * 0.5), 0.125, 0.125, 9, true)
		for sx: float in [-1.0, 1.0]:
			s.g("post").tube(Vector3(sx * w * 0.5, y + 0.11, -d * 0.5 - 0.2), Vector3(sx * w * 0.5, y + 0.11, d * 0.5 + 0.2), 0.125, 0.125, 9, true)
	var tan_a := 0.5
	var top := 2.7 + (w * 0.5) * tan_a + 0.2
	for sx: float in [-1.0, 1.0]:
		var e := Vector3(sx * (w * 0.5 + 0.7), top - (w * 0.5 + 0.7) * tan_a, 0)
		var nn := Vector3(sx * tan_a, 1, 0).normalized()
		s.g("shingle").quad(Vector3(e.x, e.y, -d * 0.5 - 0.6), Vector3(e.x, e.y, d * 0.5 + 0.8), Vector3(0, top, d * 0.5 + 0.8), Vector3(0, top, -d * 0.5 - 0.6), nn)
		s.g("dark").quad(Vector3(e.x, e.y - 0.08, -d * 0.5 - 0.6), Vector3(e.x, e.y - 0.08, d * 0.5 + 0.8), Vector3(0, top - 0.08, d * 0.5 + 0.8), Vector3(0, top - 0.08, -d * 0.5 - 0.6), -nn)
		for z: float in [-d * 0.5, d * 0.5]:
			s.g("plank").tri(Vector3(0, 2.7, z), Vector3(sx * w * 0.5, 2.7, z), Vector3(0, top - 0.1, z), Vector3(0, 0, signf(z)))
	s.g("black").box(Vector3(0, 1.3, d * 0.2), Vector3(w - 0.3, 2.5, 0.05))
	LandKit.roof_snow(s.g("snow"), top, w * 0.5 + 0.75, -d * 0.5 - 0.65, d * 0.5 + 0.85, tan_a, 0.42, 9.0)
	LandKit.snow_pad(s.g("snow"), Vector3(0, -0.1, -d * 0.5 - 0.4), w + 1.4, 1.5, 0.6)
	s.flush(n)
	YardKit.box_body(root, n.transform * Vector3(0, 1.5, 0), Vector3(w + 0.4, 3.4, d + 0.4), HUT[2])
	Maps.solid(HUT[0], HUT[1], w * 0.5 + 0.2, d * 0.5 + 0.2, HUT[2], "cont", Color(0.50, 0.38, 0.28))


## Überdachte Holzbrücke über den vereisten Bach.
static func _bridge(root: Node3D) -> void:
	var a := Vector3(BRIDGE_X.x, _deck, BRIDGE_Z)
	var b := Vector3(BRIDGE_X.y, _deck, BRIDGE_Z)
	LandKit.bridge(root, a, b, BRIDGE_W, [0.24, 0.76])
	var n := Node3D.new()
	n.position = a
	root.add_child(n)
	var l := b.x - a.x
	var s := LandKit.Stack.new()
	var h := 3.15
	var hw := BRIDGE_W * 0.5 + 0.12
	for i in 7:
		var x := lerpf(0.15, l - 0.15, i / 6.0)
		for sg: float in [-1.0, 1.0]:
			LandKit.beam(s.g("dark"), Vector3(x, -0.3, sg * hw), Vector3(x, h, sg * hw), 0.2)
			LandKit.beam(s.g("dark"), Vector3(x, h - 0.75, sg * hw), Vector3(x, h, sg * (hw - 0.8)), 0.12)
		LandKit.beam(s.g("dark"), Vector3(x, h, -hw - 0.1), Vector3(x, h, hw + 0.1), 0.18, 0.2)
		for sg: float in [-1.0, 1.0]:
			LandKit.beam(s.g("dark"), Vector3(x, h, sg * (hw + 0.7)), Vector3(x, h + 1.55, 0), 0.12, 0.16)
	for sg: float in [-1.0, 1.0]:
		LandKit.beam(s.g("dark"), Vector3(-0.3, h, sg * hw), Vector3(l + 0.3, h, sg * hw), 0.2, 0.22)
		for i in 9:  # Bretterschürze oben
			s.g("brown").box(Vector3(l * (i + 0.5) / 9.0, h - 0.24, sg * (hw + 0.11)), Vector3(l / 9.0 - 0.01, 0.46, 0.04), Basis.IDENTITY, Vector2(i * 0.6, 0))
		var nn := Vector3(0, 1, sg * 0.5).normalized()
		var y0 := h - 0.02
		s.g("shingle").quad(Vector3(-0.8, y0, sg * (hw + 0.9)), Vector3(l + 0.8, y0, sg * (hw + 0.9)), Vector3(l + 0.8, h + 1.68, 0), Vector3(-0.8, h + 1.68, 0), nn, Vector2.ZERO, Vector2(l + 1.6, 3.8))
		s.g("brown").quad(Vector3(-0.8, y0 - 0.06, sg * (hw + 0.9)), Vector3(l + 0.8, y0 - 0.06, sg * (hw + 0.9)), Vector3(l + 0.8, h + 1.62, 0), Vector3(-0.8, h + 1.62, 0), -nn, Vector2.ZERO, Vector2(l + 1.6, 3.8))
	for x: float in [-0.05, l + 0.05]:
		for r in 7:
			var y := h + 0.1 + r * 0.2
			s.g("brown").box(Vector3(x, y, 0), Vector3(0.04, 0.19, (h + 1.5 - y) / 1.55 * (hw + 0.6) * 2.0), Basis.IDENTITY, Vector2(r * 0.4, 0))
	s.flush(n)
	var sn := Geo.new()
	LandKit.roof_snow(sn, h + 1.70, hw + 0.95, -l - 0.85, 0.85, (1.70) / (hw + 0.9), 0.38, 2.0)
	YardKit.inst(n, sn.commit(null, LandKit.mat("snow")), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO))
	for x: float in [2.2, l - 2.2]:
		_wall_lamp(n, Vector3(x, h - 0.45, 0))
		LandKit.omni(n, Vector3(x, h - 0.7, 0), Color(1.0, 0.60, 0.28), 1.5, 7.0)


# --- Seilbahn ---------------------------------------------------------------------------------------------

static func _lift(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Lift"
	root.add_child(n)
	var yaw := atan2(LIFT_DIR.x, LIFT_DIR.y)
	var y := height_at(LIFT.x, LIFT.y)
	var b := Transform3D(Basis(Vector3.UP, yaw), Vector3(LIFT.x, y, LIFT.y))
	# Talstation: Betonsockel, Glas und Holz, großes Tor zum Seil hin (+Z)
	var s := LandKit.Stack.new()
	var w := 7.4
	var d := 6.6
	s.g("plaster").box(Vector3(0, 1.1, 0), Vector3(w, 3.4, d))
	s.g("dark").box(Vector3(0, 2.86, 0), Vector3(w + 0.1, 0.2, d + 0.1))
	for sx: float in [-1.0, 1.0]:
		s.g("honey").box(Vector3(sx * (w * 0.5 - 0.1), 5.0, 0), Vector3(0.2, 4.2, d))
		LandKit.beam(s.g("dark"), Vector3(sx * (w * 0.5 - 0.1), 2.9, d * 0.5), Vector3(sx * (w * 0.5 - 0.1), 7.2, d * 0.5), 0.3)
	s.g("honey").box(Vector3(0, 5.0, -d * 0.5 + 0.1), Vector3(w, 4.2, 0.2))
	s.g("dark").box(Vector3(0, 7.2, 0.6), Vector3(w + 1.2, 0.28, d + 2.4))
	LandKit.snow_pad(s.g("snow"), Vector3(0, 7.32, 0.6), w + 1.3, d + 2.5, 0.55)
	s.g("deck").box(Vector3(0, 2.92, 0), Vector3(w - 0.4, 0.06, d - 0.3))
	for i in 4:
		LandKit.window(s, Transform3D(Basis.IDENTITY, Vector3(-2.55 + i * 1.7, 1.45, d * 0.5)), 1.3, 1.5, 60 + i, i != 2, "")
	for sg: float in [-1.0, 1.0]:
		for i in 3:
			LandKit.window(s, Transform3D(Basis(Vector3.UP, sg * PI * 0.5), Vector3(sg * w * 0.5, 4.9, -2.0 + i * 2.0)), 1.5, 2.2, 66 + i, true, "", "dark")
	# Umlenkscheibe
	var wh := Node3D.new()
	wh.set_script(load("res://scripts/world/spin.gd"))
	wh.set("speed", Vector3(0, -1.35, 0))
	wh.set_meta("dynamic_gi", true)
	n.add_child(wh)
	wh.position = b * Vector3(0, 6.35, 0.2)
	var g := Geo.new()
	g.lathe(PackedVector2Array([Vector2(1.95, -0.07), Vector2(2.1, -0.09), Vector2(2.06, 0.0), Vector2(2.1, 0.09), Vector2(1.95, 0.07), Vector2(1.95, -0.07)]), 40)
	for i in 6:
		var a := TAU * i / 6.0
		g.tube(Vector3.ZERO, Vector3(cos(a) * 1.98, 0, sin(a) * 1.98), 0.06, 0.05, 8)
	g.tube(Vector3(0, -0.2, 0), Vector3(0, 0.7, 0), 0.16, 0.16, 14, true)
	YardKit.inst(wh, g.commit(null, LandKit.mat("red")), Transform3D.IDENTITY)
	s.flush(n, b)
	var lb := HallKit.label(n, "BERGBAHN", b * Transform3D(Basis.IDENTITY, Vector3(0, 7.2, d * 0.5 + 1.82)), 0.24, Color(1.0, 0.78, 0.45), false)
	lb.outline_size = 0
	LandKit.omni(n, b * Vector3(0, 5.6, 1.4), Color(1.0, 0.74, 0.48), 2.6, 9.0)
	YardKit.box_body(root, b * Vector3(0, 3.2, 0), Vector3(w + 0.2, 8.0, d + 0.2), yaw)
	Maps.solid(LIFT.x, LIFT.y, w * 0.5 + 0.1, d * 0.5 + 0.1, yaw, "cont", Color(0.62, 0.46, 0.34))
	# Stützen und Seil
	var side := Vector2(-LIFT_DIR.y, LIFT_DIR.x)
	var pts: Array[Vector3] = [b * Vector3(0, 6.35, 0.2)]
	var st := LandKit.Stack.new()
	for q: Array in PYLONS:
		var t := (float(q[0]) - LIFT.x) / LIFT_DIR.x
		var p := LIFT + LIFT_DIR * t
		var gy := _height(p.x, p.y)
		var hgt: float = q[1]
		var base := Vector3(p.x, gy, p.y)
		pts.append(base + Vector3(0, hgt, 0))
		st.g("stone").box(base + Vector3(0, 0.1, 0), Vector3(1.5, 1.0, 1.5), Basis(Vector3.UP, yaw))
		LandKit.snow_pad(st.g("snow"), base + Vector3(0, 0.58, 0), 1.5, 1.5, 0.3)
		st.g("rust").tube(base + Vector3(0, 0.4, 0), base + Vector3(0, hgt - 0.1, 0), 0.42, 0.27, 20)
		var s3 := Vector3(side.x, 0, side.y)
		var f3 := Vector3(LIFT_DIR.x, 0, LIFT_DIR.y)
		LandKit.beam(st.g("rust"), base + Vector3(0, hgt - 0.25, 0) - s3 * 2.5, base + Vector3(0, hgt - 0.25, 0) + s3 * 2.5, 0.3, 0.34)
		for sg: float in [-1.0, 1.0]:
			LandKit.beam(st.g("iron"), base + Vector3(0, hgt - 0.08, 0) + s3 * 2.1 * sg - f3 * 1.2, base + Vector3(0, hgt - 0.08, 0) + s3 * 2.1 * sg + f3 * 1.2, 0.10, 0.12)
			for i in 6:
				var c := base + Vector3(0, hgt - 0.12, 0) + s3 * 2.1 * sg + f3 * (-1.0 + i * 0.4)
				st.g("iron").tube(c - s3 * 0.05, c + s3 * 0.05, 0.14, 0.14, 14, true)
		if absf(p.x) < 55.0:
			YardKit.cyl_body(root, base, 0.8, 6.0)
			Maps.solid(p.x, p.y, 0.75, 0.75, yaw, "low", Color(0.5, 0.5, 0.55))
	st.flush(n)
	var end := LIFT + LIFT_DIR * 236.0
	pts.append(Vector3(end.x, _height(end.x, end.y) + 9.0, end.y))
	var gd := Gondolas.new()
	n.add_child(gd)
	gd.setup(pts, Vector3(side.x, 0, side.y))


# --- Platz, Teich, Lampen, Bäume -------------------------------------------------------------------------------

static func _square(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Square"
	root.add_child(n)
	var c := SQUARE + Vector2(0.0, -1.5)
	var y := height_at(c.x, c.y)
	# große Tanne mit Lichtern
	YardKit.inst(n, LandKit.fir_mesh(3, 1, 0.75), Transform3D(Basis.from_scale(Vector3(1.22, 1.18, 1.22)), Vector3(c.x, y + 0.35, c.y)))
	var xfs: Array[Transform3D] = []
	for i in 210:
		var f := pow(float(i) / 210.0, 0.86)
		var a := i * 2.399963
		var r := lerpf(3.35, 0.16, pow(f, 0.9)) * rng.randf_range(0.90, 1.04)
		var yy := y + lerpf(1.35, 11.7, f) - r * 0.20
		xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.2)), Vector3(c.x + cos(a) * r, yy, c.y + sin(a) * r)))
	var sp := SphereMesh.new()
	sp.radius = 0.048
	sp.height = 0.12
	sp.radial_segments = 8
	sp.rings = 4
	YardKit.multi(n, "Lights", sp, YardKit.glow(Color(1.0, 0.62, 0.24), 22.0), xfs, PackedColorArray(), false)
	LandKit.omni(n, Vector3(c.x, y + 3.2, c.y + 0.1), Color(1.0, 0.64, 0.32), 4.0, 12.0, 90.0)
	LandKit.omni(n, Vector3(c.x, y + 8.5, c.y + 0.1), Color(1.0, 0.64, 0.32), 2.2, 9.0, 90.0)
	var s := LandKit.Stack.new()
	s.g("stone").lathe(PackedVector2Array([Vector2(1.75, -0.3), Vector2(1.75, 0.42), Vector2(1.45, 0.42), Vector2(1.45, 0.2)]), 28)
	LandKit.snow_pad(s.g("snow"), Vector3(0, 0.30, 0), 3.1, 3.1, 0.24)
	s.flush(n, Transform3D(Basis.IDENTITY, Vector3(c.x, y, c.y)))
	YardKit.cyl_body(n, Vector3(c.x, y, c.y), 1.75, 5.0)
	Maps.solid(c.x, c.y, 1.55, 1.55, 0.0, "tank", Color(0.16, 0.42, 0.24))
	# Bänke um den Platz
	for q: Array in [[-0.6, 8.0], [0.55, 8.2], [2.4, 8.0], [3.75, 8.2]]:
		var p := SQUARE + Vector2(sin(q[0]), cos(q[0])) * float(q[1])
		var h := Node3D.new()
		n.add_child(h)
		LandKit.place(h, "bench", p.x, p.y, float(q[0]) + PI)
		LandKit.snow_on(h)


static func _pond(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Pond"
	root.add_child(n)
	var ice_y := height_at(POND.x, POND.y)
	# Steg am Westufer
	LandKit.bridge(n, Vector3(16.2, height_at(16.2, 20.4) + 0.05, 20.4), Vector3(22.6, height_at(16.2, 20.4) + 0.05, 19.4), 1.9, [0.45, 0.95], false)
	Maps.solid(19.4, 19.9, 3.3, 1.0, 0.155, "low", Color(0.50, 0.38, 0.28))
	# zwei Eishockeytore
	for sg: float in [-1.0, 1.0]:
		var s := LandKit.Stack.new()
		var g := s.g("red")
		for x: float in [-0.9, 0.9]:
			g.tube(Vector3(x, 0, 0), Vector3(x, 1.2, 0), 0.03, 0.03, 10)
			g.tube(Vector3(x, 0.02, 0), Vector3(x * 0.85, 0.02, 0.8), 0.02, 0.02, 8)
			g.tube(Vector3(x, 1.2, 0), Vector3(x * 0.85, 0.02, 0.8), 0.018, 0.018, 8)
		g.tube(Vector3(-0.92, 1.2, 0), Vector3(0.92, 1.2, 0), 0.03, 0.03, 10)
		g.tube(Vector3(-0.77, 0.02, 0.8), Vector3(0.77, 0.02, 0.8), 0.02, 0.02, 8)
		for i in 13:
			var f := i / 12.0
			s.g("white").tube(Vector3(lerpf(-0.9, 0.9, f), 1.2, 0.0), Vector3(lerpf(-0.77, 0.77, f), 0.02, 0.8), 0.005, 0.005, 3)
			s.g("white").tube(Vector3(lerpf(-0.9, -0.77, f), 1.2 * (1.0 - f), 0.8 * f), Vector3(lerpf(0.9, 0.77, f), 1.2 * (1.0 - f), 0.8 * f), 0.005, 0.005, 3)
		var rb := YardKit.loose(n, Vector3(POND.x + 2.0 + sg * 7.0, ice_y + 0.02, POND.y - 1.0), -sg * PI * 0.5 + PI, 16.0, _box_shape(Vector3(1.9, 1.2, 0.8)), 0.6)
		(rb.get_child(0) as CollisionShape3D).position.z = 0.4
		s.flush(rb)
	for q: Array in [[41.0, 21.0, -1.2], [20.0, 25.6, 2.6]]:
		var h := Node3D.new()
		n.add_child(h)
		LandKit.place(h, "bench", q[0], q[1], q[2])
		LandKit.snow_on(h)


static func _box_shape(sz: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = sz
	return b


static func _lamps(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Lamps"
	root.add_child(n)
	for q: Array in [[-12.4, -11.6], [6.2, -13.0], [7.9, -5.2], [-11.4, -0.6], [-31.0, -8.6], [-38.0, 3.8], [-17.4, -27.0], [-34.8, -34.0], [5.6, -33.0], [20.0, -16.0], [34.6, -13.0], [43.6, -12.6], [37.0, 4.6], [44.0, 18.6],
			[36.8, 31.0], [15.0, 24.0], [1.6, 26.6], [8.8, 10.4], [-9.6, 14.2], [-15.6, 27.0], [-32.6, 31.6], [-51.6, 14.0], [-51.4, -20.0]]:
		var y := height_at(q[0], q[1])
		Props.add(n, "slamp", Transform3D(Basis(Vector3.UP, q[0]), Vector3(q[0], y - 0.05, q[1])))
		YardKit.cyl_body(n, Vector3(q[0], y, q[1]), 0.14, 3.6)
		Maps.solid(q[0], q[1], 0.16, 0.16, 0.0, "low")
		var top := Vector3(q[0], y + 3.38, q[1])
		LandKit.omni(n, top, Color(1.0, 0.62, 0.30), 3.4, 11.0, 75.0)
		var d := Fx.glow_dot(1.1, Color(1.0, 0.60, 0.26), 2.4)
		d.position = top
		n.add_child(d)
		var c := Fx.glow_dot(0.34, Color(1.0, 0.78, 0.48), 9.0)
		c.position = top
		n.add_child(c)
	LandKit.snow_on(n)


static func _firs(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Firs"
	root.add_child(n)
	var near: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
	var far: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	# einzelne Bäume im Dorf
	for q: Array in [[-33.6, -14.0, 0.85], [-15.0, -15.8, 0.62], [-31.6, -27.4, 0.9], [18.4, -6.2, 0.55], [21.0, -21.4, 0.7], [33.0, -21.0, 0.95], [34.4, -4.0, 0.8], [36.6, 0.4, 0.6], [44.0, 2.6, 0.9], [-26.6, 9.0, 0.8],
			[-29.4, 11.2, 0.55], [-22.6, 14.0, 0.95], [-26.0, 27.4, 0.75], [-38.0, 34.0, 0.9], [-48.0, 32.0, 1.0], [15.4, 20.6, 0.6], [-13.8, 36.0, 0.85], [15.0, 34.4, 0.8], [30.4, 28.8, 0.55], [51.0, 19.0, 0.9], [52.6, 1.8, 0.75],
			[-33.0, 6.8, 0.6], [-52.4, 1.6, 0.6], [6.0, -35.8, 0.7], [-6.4, 28.2, 0.5], [-24.4, -35.4, 0.8], [30.4, -34.2, 0.85]]:
		var y := height_at(q[0], q[1])
		(near[rng.randi() % 3] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * float(q[2])), Vector3(q[0], y - 0.1, q[1])))
		YardKit.cyl_body(n, Vector3(q[0], y, q[1]), 0.45 * float(q[2]) + 0.12, 5.0)
		Maps.solid(q[0], q[1], 0.45 * float(q[2]) + 0.1, 0.45 * float(q[2]) + 0.1, 0.0, "tank", Color(0.16, 0.36, 0.24))
	# Wald ringsum
	var lvl := clampi(Settings.lvl("detail"), 0, 3)
	var want: int = [260, 480, 800, 1000][lvl]
	var tries := 0
	while want > 0 and tries < 9000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 1.0)
		var p := Vector2(cos(a), sin(a)) * lerpf(38.0, 175.0, r * r)
		p.x *= 1.25
		var d := Terrain.poly_dist(p, _out)
		if d < 2.6 or p.distance_to(Vector2(28, -46)) < 5.0 or _n[2].get_noise_2d(p.x, p.y) < -0.28 - 0.3 * float(d < 12.0):
			continue
		var t := (p - LIFT).dot(LIFT_DIR)
		if t > 0.0 and absf((p - LIFT).cross(LIFT_DIR)) < 5.0:  # Schneise der Seilbahn
			continue
		want -= 1
		var s := rng.randf_range(0.75, 1.45)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.15), s, s * rng.randf_range(0.9, 1.15))), Vector3(p.x, _height(p.x, p.y) - 0.25, p.y))
		if d < 3.0 + 2.0 * lvl:
			(near[rng.randi() % 3] as Array[Transform3D]).append(xf)
		else:
			(far[rng.randi() % 2] as Array[Transform3D]).append(xf)
	for i in 3:
		YardKit.multi_cells(n, "Near%d" % i, LandKit.fir_mesh(i, 1), null, near[i], 26.0)
	for i in 2:
		YardKit.multi_cells(n, "Far%d" % i, LandKit.fir_mesh(10 + i, 0), null, far[i], 45.0, false)


static func _details(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Details"
	root.add_child(n)
	for q: Array in [["car", -27.8, -0.6, 1.45], ["car", 43.4, -28.6, 0.4], ["wine", 3.4, -27.0, 0.2], ["wine", 17.4, -2.6, 1.0], ["stump", -28.0, 16.0, 0.4], ["stump", 38.4, -6.0, 1.0], ["picnic", -8.6, 31.6, 0.3],
			["fpit", -33.8, 13.4, 0.0], ["wcr2", -13.0, -26.2, 0.4], ["dqt", -51.0, 25.0, 0.5]]:
		LandKit.place(n, q[0], q[1], q[2], q[3])
	for q: Array in [["gnome", 7.6, -14.2, -0.6], ["gnome", 1.8, 6.2, 2.6], ["gnome", 43.6, 7.6, -1.4]]:
		LandKit.place(n, q[0], q[1], q[2], q[3], "", 1.0, false)
	LandKit.snow_on(n, 1.1)
	Props.add(n, "axe", Transform3D(Basis(Vector3.UP, 0.7) * Basis(Vector3.BACK, 0.9), Vector3(-28.0, height_at(-28.0, 16.0) + 0.42, 16.0)))
	# Feuerschale am Fuß des Rodelhügels
	var f := Vector3(-33.8, height_at(-33.8, 13.4) + 0.3, 13.4)
	var sm := Fx.plume(16, 3.0, 0.25, 1.3, [[0.0, Color(0.6, 0.6, 0.64, 0.0)], [0.15, Color(0.6, 0.6, 0.64, 0.25)], [1.0, Color(0.7, 0.7, 0.74, 0.0)]], 1.0)
	sm.position = f
	n.add_child(sm)
	var fire := Fx.plume(18, 0.7, 0.34, 0.10, [[0.0, Color(1.0, 0.5, 0.12, 0.0)], [0.2, Color(1.0, 0.55, 0.16, 0.9)], [1.0, Color(1.0, 0.25, 0.04, 0.0)]], 1.1)
	var fm := Fx.smoke_material(Color(1.0, 0.6, 0.25), false, true, 0.2)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.42, 0.10)
	fm.emission_energy_multiplier = 5.0
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	(fire.draw_pass_1 as QuadMesh).material = fm
	fire.position = f
	n.add_child(fire)
	LandKit.omni(n, f + Vector3(0, 0.6, 0), Color(1.0, 0.45, 0.16), 3.4, 8.0)
	# Zäune, Holzstöße
	for q: Array in [[Vector2(36.0, 24.6), Vector2(42.0, 23.4)], [Vector2(-28.6, 30.6), Vector2(-24.0, 33.6)], [Vector2(8.0, 20.0), Vector2(12.6, 21.4)], [Vector2(-37.6, -23.0), Vector2(-37.0, -30.0)],
			[Vector2(44.6, -14.0), Vector2(39.6, -11.6)]]:
		_fence(n, q[0], q[1])
	for q: Array in [[-7.6, -21.8, 0.4], [18.6, 7.6, 0.1], [-31.8, 26.0, 1.0]]:
		_woodpile(n, Vector3(q[0], height_at(q[0], q[1]), q[1]), q[2], 3.2, 7)
		YardKit.box_body(n, Vector3(q[0], height_at(q[0], q[1]) + 0.5, q[1]), Vector3(3.2, 1.2, 0.5), q[2])
		Maps.solid(q[0], q[1], 1.6, 0.3, q[2], "low", Color(0.50, 0.38, 0.28))
	# Rodeln am Hügel
	for q: Array in [[-33.0, 15.2, 0.7], [-32.2, 14.6, 1.2]]:
		_sled(n, Vector3(q[0], height_at(q[0], q[1]), q[1]), q[2])
	# Schilder
	var at := Vector3(-11.6, height_at(-11.6, -5.0), -5.0)
	var p := LandKit.Stack.new()
	LandKit.beam(p.g("post"), Vector3(0, -0.2, 0), Vector3(0, 2.7, 0), 0.13)
	for k in 3:
		var a: float = [1.2, -0.7, 0.25][k]
		var b := Basis(Vector3.UP, a)
		p.g("brown").box(b * Vector3(0.45, 2.45 - k * 0.36, 0.09), Vector3(1.3, 0.28, 0.04), b, Vector2(k * 0.4, k * 0.31))
		var lb := HallKit.label(n, ["RODELHÜGEL", "BERGBAHN", "EISTEICH"][k], Transform3D(b, at + b * Vector3(0.45, 2.45 - k * 0.36, 0.115)), 0.155, Color(0.90, 0.82, 0.66))
		lb.outline_size = 0
	LandKit.snow_pad(p.g("snow"), Vector3(0, 2.68, 0), 0.24, 0.24, 0.16)
	p.flush(n, Transform3D(Basis.IDENTITY, at))
	Maps.solid(at.x, at.z, 0.15, 0.15, 0.0, "low")
	YardKit.box_body(n, at + Vector3(0, 1, 0), Vector3(0.2, 2.4, 0.2))


static func _sled(n: Node3D, at: Vector3, yaw: float) -> void:
	var s := LandKit.Stack.new()
	for x: float in [-0.2, 0.2]:
		LandKit.beam(s.g("iron"), Vector3(x, 0.02, 0.5), Vector3(x, 0.02, -0.35), 0.03, 0.03)
		LandKit.beam(s.g("honey"), Vector3(x, 0.05, 0.5), Vector3(x, 0.05, -0.35), 0.035, 0.05)
		LandKit.beam(s.g("honey"), Vector3(x, 0.05, -0.35), Vector3(x, 0.26, -0.55), 0.035, 0.05)
		for z: float in [0.35, -0.2]:
			LandKit.beam(s.g("honey"), Vector3(x, 0.05, z), Vector3(x * 0.85, 0.25, z), 0.035)
	for i in 5:
		s.g("honey").box(Vector3(-0.17 + i * 0.085, 0.27, 0.05), Vector3(0.07, 0.02, 0.95), Basis.IDENTITY, Vector2(0, i * 0.3))
	s.flush(n, Transform3D(Basis(Vector3.UP, yaw), at))


## Lattenzaun mit Schneehäubchen.
static func _fence(n: Node3D, a: Vector2, b: Vector2) -> void:
	var s := LandKit.Stack.new()
	var l := a.distance_to(b)
	var k := int(round(l / 1.7))
	var prev := Vector3.ZERO
	for i in k + 1:
		var p := a.lerp(b, float(i) / k)
		var v := Vector3(p.x, height_at(p.x, p.y), p.y)
		LandKit.beam(s.g("post"), v - Vector3(0, 0.3, 0), v + Vector3(0.03 * sin(i * 3.0), 1.1, 0.04 * cos(i * 5.0)), 0.13)
		LandKit.snow_pad(s.g("snow"), v + Vector3(0, 1.08, 0), 0.2, 0.2, 0.14)
		if i > 0:
			for y: float in [0.42, 0.88]:
				LandKit.beam(s.g("plank"), prev + Vector3(0, y, 0), v + Vector3(0, y, 0), 0.05, 0.13)
			var d := v - prev
			var xf := Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (prev + v) * 0.5 + Vector3(0, 0.94, 0))
			LandKit.snow_pad(s.g("snow"), Vector3.ZERO, 0.10, d.length(), 0.09, xf)
		prev = v
	s.flush(n)
	var m := (a + b) * 0.5
	var yaw := -atan2(b.y - a.y, b.x - a.x)
	YardKit.box_body(n, Vector3(m.x, height_at(m.x, m.y) + 0.5, m.y), Vector3(l, 1.3, 0.2), yaw)
	Maps.solid(m.x, m.y, l * 0.5, 0.15, yaw, "low", Color(0.50, 0.38, 0.28))


static func _stations(root: Node3D) -> Array[Station]:
	var out: Array[Station] = []
	for i in STATIONS.size():
		var s: Array = STATIONS[i]
		var st := Station.new()
		root.add_child(st)
		var y := height_at(s[0], s[1])
		st.position = Vector3(s[0], y, s[1])
		st.rotation.y = s[2]
		st.setup(i + 1)
		out.append(st)
		var back := Basis(Vector3.UP, s[2]) * Vector3(0, 0, -Station.CHAMBER_Z)
		Maps.solid(s[0] + back.x, s[1] + back.z, 1.5, 1.05, s[2], "low", Color(0.35, 0.36, 0.38))
		YardKit.box_body(root, Vector3(s[0] + back.x, y + 0.85, s[1] + back.z), Vector3(2.9, 1.7, 2.0), s[2])
	return out


static func _jumps(root: Node3D, pads: Array[Node3D]) -> void:
	# [x, z, Drehung, mit Schanze, Anlauf]
	for k: Array in [[-25.4, 21.2, -PI * 0.5, true, 6.6], [-24.0, -32.6, PI * 0.5, true, 5.6], [22.6, 15.0, -PI * 0.5, false, 0.0], [41.8, -1.0, PI, false, 0.0], [-46.4, 17.6, 0.0, false, 0.0], [6.0, 21.6, PI, false, 0.0]]:
		var d := Vector3(-sin(k[2]), 0, -cos(k[2]))
		var at := Vector3(k[0], height_at(k[0], k[1]), k[1])
		if k[3]:
			LandKit.kicker(root, at, k[2], 3.6, 5.4, 1.1)
			Maps.solid(k[0], k[1], 1.9, 2.8, k[2], "low", Color(0.60, 0.42, 0.24))
			at -= d * float(k[4])
		var n := _t.normal_at(at.x, at.z)
		var pad := YardKit.booster(root, Vector3(at.x, height_at(at.x, at.z) + 0.05, at.z), k[2])
		pad.basis = Basis(Quaternion(Vector3.UP, n)) * pad.basis
		pads.append(pad)


static func _loose_props(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Loose"
	root.add_child(n)
	# Schneemänner: zerfallen nicht, kippen aber herrlich um
	for q: Array in [[-8.4, 0.2, 0.6], [39.4, 12.4, -1.3], [-41.0, 12.8, 0.4], [16.0, -24.0, 2.8]]:
		var cy := CylinderShape3D.new()
		cy.radius = 0.42
		cy.height = 1.55
		var rb := YardKit.loose(n, Vector3(q[0], height_at(q[0], q[1]), q[1]), q[2], 14.0, cy, 0.78)
		var s := LandKit.Stack.new()
		for e: Array in [[0.40, 0.46], [1.02, 0.34], [1.50, 0.235]]:
			var prof := PackedVector2Array()
			for i in 13:
				var a := PI * i / 12.0
				prof.append(Vector2(sin(a) * float(e[1]) * (1.0 + 0.02 * sin(i * 3.0)), float(e[0]) - cos(a) * float(e[1]) * 0.94))
			s.g("snow").lathe(prof, 24, Vector3.ZERO, true)
		s.g("orange").tube(Vector3(0, 1.50, 0.21), Vector3(0.01, 1.47, 0.48), 0.035, 0.004, 9)
		for x: float in [-0.085, 0.085]:
			s.g("black").box(Vector3(x, 1.57, 0.205), Vector3(0.045, 0.045, 0.04))
		for i in 3:
			s.g("black").box(Vector3(0, 0.88 + i * 0.13, 0.31 + 0.02 * sin(i * 2.0)), Vector3(0.05, 0.05, 0.05))
		for sg: float in [-1.0, 1.0]:
			LandKit.beam(s.g("post"), Vector3(sg * 0.25, 1.08, 0), Vector3(sg * 0.85, 1.38, 0.1), 0.028)
			LandKit.beam(s.g("post"), Vector3(sg * 0.70, 1.30, 0.07), Vector3(sg * 0.80, 1.50, 0.02), 0.018)
		s.g("black").lathe(PackedVector2Array([Vector2(0.0, 1.69), Vector2(0.30, 1.69), Vector2(0.30, 1.715), Vector2(0.19, 1.72), Vector2(0.18, 1.98), Vector2(0.0, 1.985)]), 24)
		s.g("red").lathe(PackedVector2Array([Vector2(0.19, 1.24), Vector2(0.27, 1.27), Vector2(0.27, 1.33), Vector2(0.2, 1.36)]), 20, Vector3.ZERO, true)
		s.g("red").box(Vector3(0.12, 1.12, 0.31), Vector3(0.09, 0.32, 0.03), Basis(Vector3.BACK, 0.12))
		s.flush(rb)
	var cy2 := CylinderShape3D.new()
	cy2.radius = 0.36
	cy2.height = 0.88
	for q: Array in [[-10.6, -20.4], [-9.8, -20.0], [40.4, -21.6], [41.2, -21.2], [12.0, 25.6], [-36.0, 0.6], [-35.2, 0.9]]:
		var rb := YardKit.loose(n, Vector3(q[0], height_at(q[0], q[1]), q[1]), rng.randf() * TAU, 9.0, cy2, 0.44)
		Props.add(rb, "wine")
		LandKit.snow_on(rb)
	var bx := _box_shape(Vector3(0.50, 0.44, 1.10))
	for q: Array in [[17.0, -14.0, 0.4], [-16.0, 11.0, 1.3], [38.0, 25.6, 0.2]]:
		var b := Basis(Vector3.UP, q[2])
		for k: Array in [[-0.29, 0.0], [0.29, 0.0], [0.0, 0.46]]:
			var p := Vector3(q[0], 0.01 + k[1], q[1]) + b * Vector3(k[0], 0, 0)
			p.y += height_at(p.x, p.z)
			var rb := YardKit.loose(n, p, q[2] + rng.randf_range(-0.05, 0.05), 5.0, bx, 0.22)
			Props.add(rb, "wcr2")
			LandKit.snow_on(rb)


static func _spots(rng: RandomNumberGenerator, pads: Array[Node3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var x := -53.0
	while x <= 54.0:
		var z := -36.0
		while z <= 36.0:
			var p := Vector2(x + rng.randf_range(-1.3, 1.3), z + rng.randf_range(-1.3, 1.3))
			var ok := Terrain.poly_dist(p, _out) < -3.2 and Maps.is_free(p.x, p.y, 1.6) and _t.normal_at(p.x, p.y).y > 0.975
			if ok and p.x > BRIDGE_X.x - 2.0 and p.x < BRIDGE_X.y + 2.0 and absf(p.y - BRIDGE_Z) < 4.0:
				ok = false
			for s: Array in STATIONS:
				if ok and Vector2(s[0], s[1]).distance_to(p) < 7.0:
					ok = false
			for pd in pads:
				if ok and Vector2(pd.position.x, pd.position.z).distance_to(p) < 4.0:
					ok = false
			if ok:
				out.push_back(Vector3(p.x, height_at(p.x, p.y), p.y))
			z += 4.6
		x += 4.6
	return out
