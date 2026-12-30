class_name Mine
extends RefCounted
## Die Goldmine (Schlucht, rund 116 x 80 m, Norden = -Z): Im Westen der Goldberg mit zwei großen Hallen, Goldadern in den Wänden und
## einem Lichtschacht, dazwischen ein ausgezimmerter Stollen. Bach vom Wasserfall (N) in den Waschteich (S), zwei Felsplateaus mit
## Auffahrten und hoher Holzbrücke darüber, Förderturm (NW), Grubenbahn (S), Goldgräberstadt (O).
## Der Berg selbst ist ein fertiges Netz (assets/maps/goldberg.res, gebaut mit tools/goldberg.py).

const HALF_X := 60.0
const HALF_Z := 42.0
const GROUND_LAYER := 1 | 16
const TOP := 2.6                       ## Höhe der Plateaus

const OUTLINE: PackedVector2Array = [Vector2(-54, -31), Vector2(-40, -38), Vector2(-14, -37), Vector2(4, -40), Vector2(32, -38), Vector2(53, -31), Vector2(58, -8),
	Vector2(55, 8), Vector2(57, 28), Vector2(42, 39), Vector2(14, 37), Vector2(-10, 40), Vector2(-36, 38), Vector2(-54, 30), Vector2(-52, 10), Vector2(-57, -8)]
const RIVER_PTS: PackedVector2Array = [Vector2(8, -46), Vector2(7, -36), Vector2(7.5, -24), Vector2(4, -11), Vector2(5, 0), Vector2(0, 8), Vector2(-2, 14)]
const POOL := Vector2(-2.0, 15.0)
const MESAS: Array[PackedVector2Array] = [
	[Vector2(-24, -16), Vector2(-15, -19), Vector2(-5.5, -16.5), Vector2(-4.5, -5), Vector2(-12, -3), Vector2(-23, -4)],
	[Vector2(14, -17), Vector2(18, -24), Vector2(31, -23.5), Vector2(33.5, -13), Vector2(31, -4), Vector2(16, -3.5)]]
## Auffahrt: [Fuß, oben, Breite]
const RAMPS: Array = [[Vector2(-14.0, 8.5), Vector2(-14.0, -4.0), 5.0], [Vector2(-36.0, -10.0), Vector2(-23.0, -10.0), 5.0],
	[Vector2(21.0, 8.5), Vector2(21.0, -4.5), 5.0], [Vector2(45.5, -11.0), Vector2(32.5, -11.0), 5.0]]
const BRIDGE_A := Vector2(-5.6, -10.0)
const BRIDGE_B := Vector2(16.2, -10.0)
const BRIDGE_W := 4.0
const SPUR: PackedVector2Array = [Vector2(-62, 9.5), Vector2(-46, 10.5), Vector2(-33, 11.5), Vector2(-29, 15), Vector2(-33, 19), Vector2(-46, 20), Vector2(-62, 21)]
## Einschnitte mit Stollen: [vorne, hinten, halbe Breite, Höhe]
const SLOTS: Array = [[Vector2(-42.0, 8.6), Vector2(-42.0, 21.2), 2.7, 3.7], [Vector2(-52.6, 24.6), Vector2(-66.0, 24.2), 1.7, 2.9], [Vector2(55.2, 19.4), Vector2(69.0, 18.6), 1.7, 2.9],
	[Vector2(-18.6, -36.0), Vector2(-19.2, -49.0), 1.7, 2.9], [Vector2(56.6, -4.6), Vector2(69.0, -4.2), 1.7, 2.9], [Vector2(21.0, 36.4), Vector2(21.4, 49.0), 1.7, 2.9]]
## Felsfüße des Goldbergs, um die man herumfährt: [x, z, halbe Breite, halbe Tiefe]
const FEET: Array = [[-49.6, 15.4, 5.0, 4.6], [-34.4, 15.2, 4.6, 3.8], [-28.6, 15.2, 2.6, 4.0], [-27.2, -15.7, 3.4, 3.0], [-52.5, -16.5, 4.0, 4.0], [-22.5, 40.0, 3.4, 3.0]]
const CAVE := Rect2(-60.0, -15.5, 37.0, 54.0)     ## Grundfläche unter dem Berg
const TRACK: PackedVector2Array = [Vector2(-66, 24.2), Vector2(-50, 24.8), Vector2(-32, 26.4), Vector2(-14, 26.6), Vector2(6, 26.2), Vector2(24, 23.2), Vector2(40, 20.4), Vector2(56, 19.4), Vector2(69, 18.6)]
const STATIONS: Array = [
	[-44.0, -26.0, 0.0], [-6.0, -28.0, 0.0], [25.0, -13.0, 0.0], [46.8, -22.0, -PI * 0.5],
	[46.5, 2.0, -PI * 0.5], [38.0, 30.0, PI], [-16.0, 32.4, PI], [-44.0, -2.0, PI * 0.5]]
const HOUSES: Array = [[33.0, 11.6, -0.25, 8.0, 5.6, 3.4, "SALOON"], [20.5, -32.6, 0.12, 7.0, 5.0, 3.0, "GOLDAMT"], [49.4, 11.4, -1.45, 6.0, 4.6, 2.9, "LADEN"]]
const TOWER := Vector2(-28.5, -28.0)
const WATER_TOWER := Vector2(36.5, -30.5)
const SPAWN := Vector3(13.5, 0.0, 16.0)
const SPAWN_YAW := 1.42                 ## Blick zum Goldberg
## Goldreiche Stellen in den Felswänden: [x, z, Umkreis, Gehalt]
const GOLD: Array = [[-57.0, -4.0, 14.0, 1.0], [-28.0, 14.8, 10.0, 0.9], [-42.0, 8.0, 7.0, 0.7], [-40.0, 38.0, 12.0, 0.85], [-19.0, -39.0, 9.0, 0.9], [23.0, -39.0, 9.0, 0.7],
	[58.0, -5.0, 9.0, 0.9], [21.0, 39.0, 9.0, 0.85], [-5.0, -11.0, 5.0, 0.55], [15.0, -8.0, 5.0, 0.55]]
const PATHS: Array[PackedVector2Array] = [
	[Vector2(-50, 0), Vector2(-36, -10), Vector2(-23, -10), Vector2(16, -10), Vector2(45, -11), Vector2(47, -22)],
	[Vector2(-44, -26), Vector2(-36, -20), Vector2(-40, -10), Vector2(-42, 5), Vector2(-42, 24), Vector2(-28, 32), Vector2(-14, 32), Vector2(4, 32), Vector2(38, 30), Vector2(47, 14), Vector2(46, 0)],
	[Vector2(-36, -20), Vector2(-16, -26), Vector2(-6, -28), Vector2(12, -30), Vector2(28, -28), Vector2(42, -24)],
	[Vector2(-14, 9), Vector2(-14, 20), Vector2(-28, 23), Vector2(-42, 24)],
	[Vector2(-42, 5), Vector2(-28, 5), Vector2(-14, 9), Vector2(5, 5), Vector2(14, 14), Vector2(21, 9), Vector2(38, 3), Vector2(47, 1)],
	[Vector2(14, 14), Vector2(12, 24), Vector2(4, 32)]]

static var _t: Terrain
static var _near: ArrayMesh
static var _far: ArrayMesh
static var _n: Array[FastNoiseLite] = []
static var _out: PackedVector2Array
static var _river: PackedVector2Array
static var _paths: Array[PackedVector2Array] = []


static func height_at(x: float, z: float) -> float:
	return _t.height_at(x, z) if _t != null else 0.0


## Auf der Brücke zählt die Fahrbahn, darunter der Boden.
static func floor_at(x: float, y: float, z: float) -> float:
	if y > TOP - 0.7 and x > BRIDGE_A.x and x < BRIDGE_B.x and absf(z - BRIDGE_A.y) < BRIDGE_W * 0.5:
		return TOP
	return height_at(x, z)


static func draw_map(rect: Callable, disc: Callable, poly: Callable) -> void:
	poly.call(OUTLINE, Color(0.155, 0.125, 0.09))
	for i in _river.size() - 1:
		var a := _river[i]
		var b := _river[i + 1]
		if a.y > -39.0:
			var s := (b - a).orthogonal().normalized() * 2.4
			poly.call(PackedVector2Array([a + s, b + s, b - s, a - s]), Color(0.13, 0.30, 0.36))
	disc.call(POOL, 6.0, Color(0.13, 0.30, 0.36))
	for r: Array in RAMPS:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var s := (b - a).orthogonal().normalized() * float(r[2]) * 0.5
		poly.call(PackedVector2Array([a + s, b + s, b - s, a - s]), Color(0.22, 0.19, 0.15))
	for m in MESAS:
		poly.call(m, Color(0.30, 0.25, 0.19))
	var cave := PackedVector2Array([Vector2(-54.5, -14.5), Vector2(-23.5, -14.5), Vector2(-23.5, 38.5), Vector2(-36, 38), Vector2(-54, 30), Vector2(-52, 10), Vector2(-56, -4)])
	poly.call(cave, Color(0.115, 0.082, 0.05))
	for q: Array in FEET:
		rect.call(maxf(q[0] - q[2], -54.0), q[1] - q[3], q[0] + q[2], q[1] + q[3], Color(0.46, 0.34, 0.15))
	rect.call(BRIDGE_A.x, BRIDGE_A.y - 2.0, BRIDGE_B.x, BRIDGE_A.y + 2.0, Color(0.46, 0.34, 0.22))
	var tr := Terrain.smooth_line(TRACK, 3.0)
	for i in tr.size() - 1:
		if absf(tr[i].x) < 53.0:
			var s := (tr[i + 1] - tr[i]).orthogonal().normalized() * 0.5
			poly.call(PackedVector2Array([tr[i] + s, tr[i + 1] + s, tr[i + 1] - s, tr[i] - s]), Color(0.40, 0.33, 0.28))


# --- Gelände ---------------------------------------------------------------------------------

static func _setup() -> void:
	if not _n.is_empty():
		return
	for e: Array in [[0.045, 3], [0.17, 3], [0.018, 4], [0.0065, 4]]:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = e[0]
		f.fractal_octaves = e[1]
		f.seed = 90 + _n.size()
		_n.append(f)
	_out = Terrain.smooth_line(OUTLINE, 3.0, true)
	_river = Terrain.smooth_line(RIVER_PTS, 1.5)
	for p in PATHS:
		_paths.append(Terrain.smooth_line(p, 2.5))


static func _raw(x: float, z: float) -> float:
	return _height(x, z, true)


static func _solid_rock(x: float, z: float) -> float:
	return _height(x, z, false)


static func _height(x: float, z: float, slots: bool) -> float:
	var p := Vector2(x, z)
	var n0 := _n[0].get_noise_2d(x, z)
	var n1 := _n[1].get_noise_2d(x, z)
	var y := 0.34 * n0 + 0.09 * n1
	var d := Terrain.poly_dist(p, _out) if absf(x) < 75.0 and absf(z) < 60.0 else maxf(absf(x) - 55.0, absf(z) - 38.0)
	# ebene Plätze
	var flat := 1.0
	for s: Array in STATIONS:
		flat = minf(flat, smoothstep(5.5, 9.5, p.distance_to(Vector2(s[0], s[1]) - Vector2(sin(s[2]), cos(s[2])) * 2.0)))
	for s: Array in HOUSES:
		flat = minf(flat, smoothstep(5.0, 8.0, p.distance_to(Vector2(s[0], s[1]))))
	flat = minf(flat, smoothstep(4.0, 8.0, p.distance_to(Vector2(SPAWN.x, SPAWN.z))))
	y *= flat
	if z > 16.0 and z < 30.0:
		y = lerpf(0.0, y, smoothstep(1.4, 3.6, Terrain.line_dist(p, TRACK) + n1 * 0.3))
	if d < 8.0:
		if x > -16.0 and x < 22.0:
			var rd := minf(Terrain.line_dist(p, _river), p.distance_to(POOL) - 2.6)
			y -= (0.98 + 0.05 * n1) * (1.0 - smoothstep(1.3, 5.7, rd + n0 * 0.5 + n1 * 0.35))
		for m in MESAS:
			var md := Terrain.poly_dist(p, m) + n1 * 0.45
			if md < 1.6:
				y = lerpf(TOP + 0.10 * n0 * flat, y, smoothstep(-0.2, 1.5, md))
		for r: Array in RAMPS:
			var a: Vector2 = r[0]
			var e: Vector2 = (r[1] as Vector2) - a
			var l := e.length()
			var t := (p - a).dot(e) / l
			if t > -0.5 and t < l + 1.5:
				var lat := absf((p - a).cross(e) / l)
				var k := 1.0 - smoothstep(float(r[2]) * 0.5, float(r[2]) * 0.5 + 1.5, lat + n1 * 0.25)
				y = lerpf(y, maxf(y, TOP * clampf(t / l, 0.0, 1.0)), k)
		if x < -26.0 and z > 6.0 and z < 24.0:
			var sd := Terrain.poly_dist(p, SPUR) + n1 * 0.7
			y = maxf(y, 6.4 * smoothstep(0.6, -3.6, sd) * (1.0 + 0.30 * n0 + 0.10 * n1) + 0.4 * smoothstep(0.0, -5.0, sd))
	if d > -1.6:
		var w := smoothstep(-1.6 + n1 * 0.9, 4.6 + n0 * 1.5, d)
		var big := _n[2].get_noise_2d(x, z)
		var wall := 12.5 + 7.0 * big + 1.6 * n0
		# Absätze im Fels
		var hgt := wall * w
		hgt = lerpf(hgt, floorf(hgt / 3.1) * 3.1 + 3.1 * smoothstep(0.25, 0.95, fposmod(hgt / 3.1, 1.0)), 0.62)
		y += hgt
		if d > 5.0:
			var far := _n[3].get_noise_2d(x, z)
			y += (d - 5.0) * 0.10 * (0.6 + big) * (1.0 - smoothstep(20.0, 60.0, d))
			var mesa := smoothstep(0.10, 0.17, far) * 34.0 + smoothstep(0.24, 0.29, far) * 26.0
			y = lerpf(y, 6.0 + mesa + 5.0 * big, smoothstep(18.0, 80.0, d))
	if slots:
		for s: Array in SLOTS:
			var a: Vector2 = s[0]
			var e: Vector2 = (s[1] as Vector2) - a
			var l := e.length()
			var t := (p - a).dot(e) / l
			if t > -3.0 and t < l + 0.2:
				var lat := absf((p - a).cross(e) / l)
				y = lerpf(minf(y, 0.0), y, maxf(smoothstep(float(s[2]), float(s[2]) + 0.8, lat), smoothstep(l - 0.6, l, t)))
	return y


static func _paint(x: float, z: float) -> Color:
	if absf(x) > 66.0 or absf(z) > 50.0:
		return Color(0, 0, 0, 1)
	var p := Vector2(x, z)
	var tr := 0.0
	for l in _paths:
		tr = maxf(tr, 1.0 - smoothstep(1.2, 3.4, Terrain.line_dist(p, l)))
	var w := 0.0
	if x > -12.0 and x < 18.0 and z < 24.0:
		var rd := minf(Terrain.line_dist(p, _river), p.distance_to(POOL) - 3.2)
		w = 1.0 - smoothstep(0.5, 3.4, rd)
	var gold := 0.30
	for g: Array in GOLD:
		gold = maxf(gold, float(g[3]) * clampf(1.35 - p.distance_to(Vector2(g[0], g[1])) / float(g[2]), 0.0, 1.0))
	return Color(tr * (1.0 - w), w, smoothstep(-9.0, -1.0, Terrain.poly_dist(p, _out)) * (1.0 - tr), 1.0 - gold)


static func ground_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sand_ground.gdshader")
	for a: Array in [["s_c", "sand", "c"], ["s_n", "sand", "n"], ["s_r", "sand", "r"], ["d_c", "dry", "c"], ["d_n", "dry", "n"], ["k_c", "cliff", "c"], ["k_n", "cliff", "n"],
			["f_c", "rface", "c"], ["f_n", "rface", "n"]]:
		m.set_shader_parameter(a[0], YardKit.tex(a[1], a[2]))
	m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
	m.set_shader_parameter("ripple", load("res://assets/t/yard/ripple.png"))
	m.set_shader_parameter("gold_noise", LandKit.gold_noise())
	m.set_shader_parameter("simple", Settings.lvl("tex") == 0)
	return m


static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	_setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1849
	var root := Node3D.new()
	root.name = "Mine"
	parent.add_child(root)
	var full: bool = opts.get("full", true)
	if _t == null:
		_t = Terrain.new(_raw, HALF_X + 10.0, HALF_Z + 8.0, 0.5)
		_near = _t.mesh(_paint)
		_far = Terrain.far_mesh(_solid_rock, _paint, HALF_X + 10.0, HALF_Z + 8.0, 520.0, 44, 320)
	LandKit.lighten({"nrk": 700, "bush": 5000, "nb2": 14000, "nb3": 14000, "nb4": 14000, "nb5": 12000, "nb6": 12000, "tchest": 9000, "ncl1": 26000, "ncl2": 36000, "quiv": 14000, "lant": 5000, "dtt": 12000, "fpit": 12000})
	var gm := ground_material()
	var g := YardKit.inst(root, _near, Transform3D.IDENTITY, gm)
	g.name = "Ground"
	g.layers = GROUND_LAYER
	var fm := YardKit.inst(root, _far, Transform3D.IDENTITY, gm)
	fm.name = "Umland"
	_t.collider(root)
	_borders(root)
	_mountain(root, gm)
	_tunnels(root, gm)
	_cliffs(root, rng)
	_waterfall(root)
	_bridge(root)
	_headframe(root, rng)
	_town(root, rng)
	_track(root)
	_gold(root, rng)
	_plants(root, rng)
	_details(root, rng)
	var stations := _stations(root)
	var pads: Array[Node3D] = []
	_jumps(root, pads)
	if full:
		_loose_props(root, rng)
	var spots := _spots(rng, pads)
	var spawn := SPAWN + Vector3(0, height_at(SPAWN.x, SPAWN.z), 0)
	if full:
		spots = Maps.nav().reachable_only(spawn, spots)
	return {"stations": stations, "spots": spots, "pads": pads, "spawn": spawn, "spawn_yaw": SPAWN_YAW, "root": root}


## Unsichtbare Wand am Fuß der Felsen (und Grenzen für die Wegfindung).
static func _borders(root: Node3D) -> void:
	for i in _out.size():
		var a := _out[i]
		var b := _out[(i + 1) % _out.size()]
		var m := (a + b) * 0.5
		var yaw := -atan2(b.y - a.y, b.x - a.x)
		var l := a.distance_to(b)
		var cut := false
		for s: Array in SLOTS:
			if m.distance_to(s[0]) < 5.0:
				cut = true
		var out := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon(m + out, _out):
			out = -out
		var w := m + out * (1.6 if not cut else 2.6)
		YardKit.box_body(root, Vector3(w.x, 7, w.y), Vector3(l + 1.6, 18, 0.6), yaw)
		Maps.solid(m.x + out.x * 0.6, m.y + out.y * 0.6, l * 0.5 + 0.3, 0.9, yaw, "wall")
		var far := m + out * 5.0
		Maps.solid(far.x, far.y, l * 0.5 + 2.0, 3.6, yaw, "wall")
	# Kanten der Plateaus (außer an Auffahrten und Brücke)
	for m in MESAS:
		var line := Terrain.smooth_line(m, 1.0, true)
		for i in line.size():
			var a := line[i]
			var b := line[(i + 1) % line.size()]
			var c := (a + b) * 0.5
			var free := absf(c.y - BRIDGE_A.y) < 1.9 and c.x > BRIDGE_A.x - 2.0 and c.x < BRIDGE_B.x + 2.0
			for r: Array in RAMPS:
				if c.distance_to(r[1]) < float(r[2]) * 0.5 + 0.2:
					free = true
			if not free:
				Maps.solid(c.x, c.y, 0.6, 0.35, -atan2(b.y - a.y, b.x - a.x), "edge")
	for r: Array in RAMPS:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var s := (b - a).orthogonal().normalized() * (float(r[2]) * 0.5 + 0.5)
		var up := a.lerp(b, 0.62)
		for sg: float in [-1.0, 1.0]:
			Maps.solid(up.x + s.x * sg, up.y + s.y * sg, a.distance_to(b) * 0.36, 0.3, -atan2(b.y - a.y, b.x - a.x), "edge")
	for sg: float in [-1.0, 1.0]:  # Brückengeländer; darunter durch fährt nur der Mensch
		Maps.solid((BRIDGE_A.x + BRIDGE_B.x) * 0.5, BRIDGE_A.y + sg * 2.1, (BRIDGE_B.x - BRIDGE_A.x) * 0.5, 0.15, 0.0, "edge")
	for q: Array in FEET:
		Maps.solid(q[0], q[1], q[2], q[3], 0.0, "wall")


static var _tri: TriangleMesh


## Wo ein Strahl den Goldberg trifft (oder miss, wenn er vorbeigeht).
static func _hit(from: Vector3, dir: Vector3, miss: Vector3) -> Vector3:
	var h := _tri.intersect_ray(from, dir) if _tri != null else {}
	return h.get("position", miss) as Vector3 if not h.is_empty() else miss


static func _roof(x: float, z: float) -> float:
	return _hit(Vector3(x, height_at(x, z) + 1.5, z), Vector3.UP, Vector3(x, 12.0, z)).y


## Der Goldberg mit seinen Hallen: Netz, Kollision, staubige Luft und warme Spiegelungen darin.
static func _mountain(root: Node3D, gm: Material) -> void:
	var m := load("res://assets/maps/goldberg.res") as ArrayMesh
	if _tri == null:
		_tri = m.generate_triangle_mesh()
	var mi := YardKit.inst(root, m, Transform3D.IDENTITY, gm)
	mi.name = "Berg"
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = m.create_trimesh_shape()
	body.add_child(cs)
	root.add_child(body)
	var low := Settings.lvl("gi") < 1
	for q: Array in [[Vector3(-40.5, 5.0, -2.5), Vector3(34, 16, 25)], [Vector3(-40.0, 4.5, 29.0), Vector3(33, 13, 19)]]:
		var p := ReflectionProbe.new()
		p.position = q[0]
		p.size = q[1]
		p.interior = true
		p.box_projection = true
		p.blend_distance = 3.0
		p.max_distance = 90.0
		p.ambient_mode = ReflectionProbe.AMBIENT_COLOR if low else ReflectionProbe.AMBIENT_DISABLED
		p.ambient_color = Color(0.50, 0.36, 0.22)
		p.ambient_color_energy = 0.55
		root.add_child(p)
		if Settings.lvl("fog") >= 1:
			var f := FogVolume.new()
			f.position = q[0]
			f.size = q[1]
			var fm := FogMaterial.new()
			fm.density = 0.010
			fm.albedo = Color(0.95, 0.88, 0.78)
			fm.edge_fade = 0.25
			f.material = fm
			root.add_child(f)


## Ausgezimmerte Stollen: Türstöcke, Bretterverzug, Fels darüber.
static func _tunnels(root: Node3D, gm: Material) -> void:
	var rock_at: Array = []
	for i in SLOTS.size():
		var sl: Array = SLOTS[i]
		var a: Vector2 = sl[0]
		var e: Vector2 = (sl[1] as Vector2) - a
		var l := e.length() - (0.4 if i == 0 else 1.2)
		var hw: float = sl[2]
		var h: float = sl[3]
		var u := e.normalized()
		var side := Vector2(-u.y, u.x)
		var xf := Transform3D(Basis(Vector3(side.x, 0, side.y), Vector3.UP, Vector3(-u.x, 0, -u.y)), Vector3(a.x, 0, a.y))  # lokal: -Z führt hinein
		if xf.basis.determinant() < 0.0:
			xf.basis.x = -xf.basis.x
		var s := LandKit.Stack.new()
		var n := int(round(l / 1.55))
		for k in n + 1:
			var z := -l * k / n
			var big := k == 0 or (i == 0 and k == n)
			var w := 0.30 if big else 0.22
			for sg: float in [-1.0, 1.0]:
				LandKit.beam(s.g("post"), Vector3(sg * (hw - 0.20), -0.2, z), Vector3(sg * (hw - 0.34), h - 0.3, z), w)
				LandKit.beam(s.g("beam"), Vector3(sg * (hw - 0.34), h - 1.0, z), Vector3(sg * (hw - 1.0), h - 0.34, z), 0.14)
			LandKit.beam(s.g("post"), Vector3(-hw - (0.3 if big else 0.05), h - 0.16, z), Vector3(hw + (0.3 if big else 0.05), h - 0.16, z), w + 0.04)
		var bz := int(l / 0.32)
		for k in bz:
			var z := -(k + 0.5) * l / bz
			var wob := 0.04 * sin(k * 5.3)
			s.g("plank").box(Vector3(wob, h + 0.03, z), Vector3(hw * 2.0, 0.05, l / bz - 0.02), Basis.IDENTITY, Vector2(k * 0.4, 0))
		for sg: float in [-1.0, 1.0]:
			for k in 9:
				if (k * 7 + int(sg) + i) % 9 == 3:
					continue
				var y := 0.2 + k * (h - 0.2) / 9.0
				s.g("deck").box(Vector3(sg * (hw - 0.02 - 0.012 * k), y, -l * 0.5), Vector3(0.05, 0.31, l), Basis.IDENTITY, Vector2(k * 0.7, k * 0.3))
		s.flush(root, xf)
		# Fels über dem Stollen
		var roof := Geo.new()
		var ext := 1.7
		var f := func(uu: float, vv: float) -> Vector3:
			var lx := lerpf(-hw - ext, hw + ext, uu)
			var lz := lerpf(0.55 if i == 0 else 0.35, -l - (0.55 if i == 0 else 0.0), vv)
			var p := xf * Vector3(lx, 0, lz)
			var y := maxf(_solid_rock(p.x, p.z), h + 0.55 + 0.35 * _n[1].get_noise_2d(p.x * 3.0, p.z * 3.0))
			y = lerpf(y, minf(y, height_at(p.x, p.z)) - 0.25, smoothstep(0.80, 1.0, absf(uu * 2.0 - 1.0)))
			return Vector3(p.x, y + 0.04, p.z)
		LandKit.patch(roof, 20, 22, f)
		for end: float in ([0.0, 1.0] if i == 0 else [0.0]):
			var nn := xf.basis.z * (1.0 if end == 0.0 else -1.0)
			for k in 20:
				var p0: Vector3 = f.call(k / 20.0, end)
				var p1: Vector3 = f.call((k + 1) / 20.0, end)
				var lx := lerpf(-hw - ext, hw + ext, (k + 0.5) / 20.0)
				var low := h if absf(lx) < hw else -0.5
				if absf(lx) > hw + ext * 0.8:
					continue
				roof.quad(Vector3(p0.x, low, p0.z), Vector3(p1.x, low, p1.z), p1, p0, nn.normalized())
		YardKit.inst(root, roof.commit(), Transform3D.IDENTITY, gm)
		YardKit.box_body(root, xf * Vector3(0, h + 0.4, -l * 0.5), Vector3(hw * 2.0, 0.7, l), xf.basis.get_euler().y)
		for sg: float in [-1.0, 1.0]:
			YardKit.box_body(root, xf * Vector3(sg * (hw + 0.12), h * 0.5, -l * 0.5), Vector3(0.5, h, l), xf.basis.get_euler().y)
		# Laternen
		for z: float in ([-2.6, -l + 2.6] if i == 0 else [-1.2]):
			_lantern(root, xf * Vector3(0.0, h - 0.72, z), 2.4 if i == 0 else 1.6, 9.0)
		for sg: float in [-1.0, 1.0]:
			for end: float in ([0.6, -l - 0.6] if i == 0 else [0.2]):
				var q := xf * Vector3(sg * (hw + 1.25), 0, end)
				rock_at.append([["nb3", "nb2", "nb4"][int(absf(q.x) + sg) % 3], q.x, q.z, q.x + sg, 1.9 if i == 0 else 1.6])
		if i > 0:  # hinten schwarz
			var bk := Geo.new()
			bk.box(Vector3(0, h * 0.5, -l + 0.2), Vector3(hw * 2.0 + 1.0, h + 0.4, 0.1))
			YardKit.inst(root, bk.commit(null, Mats.std(Color(0.004, 0.004, 0.004), 1.0)), xf)
	for q: Array in rock_at:
		LandKit.rock(root, q[0], q[1], q[2], q[3], q[4], 0.12, true, Vector3(0, 0, 0.1))


static func _lantern(root: Node3D, at: Vector3, e: float, r: float, rope: float = 0.28) -> void:
	Props.add(root, "lant", Transform3D(Basis.from_scale(Vector3.ONE * 1.25), at), "", true, false, 60.0)
	var d := Fx.glow_dot(0.16, Color(1.0, 0.62, 0.25), 9.0)
	d.position = at + Vector3(0, 0.13, 0)
	root.add_child(d)
	var g := Geo.new()
	g.tube(at + Vector3(0, 0.34, 0), at + Vector3(0, 0.34 + rope, 0), 0.006, 0.006, 4)
	YardKit.inst(root, g.commit(null, Mats.steel_dark()), Transform3D.IDENTITY, null, false)
	LandKit.omni(root, at + Vector3(0, 0.1, 0), Color(1.0, 0.74, 0.46), e, r)


## Gescannte Felswände am Fuß der Schlucht.
static func _cliffs(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Cliffs"
	root.add_child(n)
	var dens: float = [0.45, 0.7, 1.0, 1.0][clampi(Settings.lvl("detail"), 0, 3)]
	var l := 0.0
	var i := 0
	while i < _out.size():
		var a := _out[i]
		var b := _out[(i + 1) % _out.size()]
		l += a.distance_to(b)
		i += 1
		if l < 11.0:
			continue
		var out := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon(a + out, _out):
			out = -out
		var skip := absf(a.x - 7.5) < 7.0 and a.y < -30.0
		for s: Array in SLOTS:
			if a.distance_to(s[0]) < 9.0:
				skip = true
		if skip:
			continue
		l = 0.0
		if rng.randf() > dens:
			continue
		var big := rng.randf() < 0.6
		var key := "ncl2" if big else "ncl1"
		var sc := rng.randf_range(0.85, 1.25) if big else rng.randf_range(1.2, 1.8)
		var bb := Props.aabb(key)
		var p := a + out * (2.4 + bb.size.z * sc * 0.28)
		var y := height_at(a.x, a.y) - 0.7
		# Vorderseite der Scans zeigt nach +Z, also zur Mitte der Karte drehen
		var yaw := atan2(-out.x, -out.y) + rng.randf_range(-0.15, 0.15)
		Props.add(n, key, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.25), sc)), Vector3(p.x, y, p.y)))
		LandKit.tint(n.get_child(n.get_child_count() - 1), Color(1.0, 0.70, 0.48))
		var rich := 0.0
		for q: Array in GOLD:
			rich = maxf(rich, float(q[3]) * clampf(1.35 - a.distance_to(Vector2(q[0], q[1])) / float(q[2]), 0.0, 1.0))
		if rich > 0.25:
			LandKit.vein(n.get_child(n.get_child_count() - 1), snappedf(rich, 0.1), 1.0)
	# Blöcke: Gruppen am Rand und als Hindernisse
	for q: Array in [["nb3", -33.0, -35.0, 0.4, 1.8], ["nb3", 27.5, 5.2, 2.4, 1.35],
			["nb4", 40.0, -3.4, 0.9, 1.6], ["nb5", 41.6, -1.2, 0.2, 1.6], ["nb3", 53.0, -13.8, 1.3, 1.7], ["nb2", 29.0, 34.4, 0.2, 1.9],
			["nb3", 51.4, 31.0, 2.6, 1.7], ["nb4", -1.0, 36.8, 0.1, 1.5], ["nb2", -34.6, -16.4, 0.5, 1.4], ["nb4", 13.6, -28.6, 1.1, 1.15],
			["nb3", 0.0, -21.6, 0.2, 1.05], ["nb6", 11.6, 3.0, 0.8, 1.6], ["nb5", -9.6, 13.0, 1.4, 1.7], ["nb5", 6.6, 20.0, 2.6, 1.5]]:
		var had := n.get_child_count()
		LandKit.rock(n, q[0], q[1], q[2], q[3], q[4], 0.2, true, Vector3(0.06 * sin(q[1]), 0, 0.08 * cos(q[2])))
		LandKit.vein(n.get_child(had), 0.8)
	# auf dem Felsriegel und den Plateaus
	for q: Array in [["nb5", -21.0, -15.6, 0.3, 1.5], ["nb6", 17.2, -20.6, 0.9, 1.5],
			["nb5", 30.8, -20.4, 1.7, 1.7]]:
		LandKit.rock(n, q[0], q[1], q[2], q[3], q[4], 0.25)


static func _waterfall(root: Node3D) -> void:
	# fällt in Stufen über die Felsabsätze
	var g := Geo.new()
	var line := PackedVector2Array()
	var len := 0.0
	var lens := PackedFloat32Array()
	for i in 41:
		var z := lerpf(-49.8, -39.2, i / 40.0)
		var y := 0.0
		for k in 5:
			y = maxf(y, _solid_rock(6.4 + k * 0.6, z)) if k > 0 else _solid_rock(6.4, z)
		line.append(Vector2(z, maxf(y, -1.3)))
		if i > 0:
			len += line[i].distance_to(line[i - 1])
		lens.append(len)
	var f := func(u: float, v: float) -> Vector3:
		var p := line[int(round(v * 40.0))]
		var x := 7.5 + (u - 0.5) * lerpf(2.6, 4.2, v)
		return Vector3(x + 0.12 * sin(v * 17.0 + u * 4.0), p.y + 0.22 + 0.05 * sin(u * 9.0 + v * 30.0) - 0.25 * absf(u * 2.0 - 1.0), p.x + 0.35 + 0.12 * sin(u * 7.0))
	LandKit.patch(g, 8, 40, f, Vector3.BACK)
	for i in g.verts.size():
		var u := (i % 9) / 8.0
		g.uvs[i] = Vector2(u * 1.6, lens[i / 9])
		g.uv2s[i] = Vector2(u, 0.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/waterfall.gdshader")
	m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
	YardKit.inst(root, g.commit(), Transform3D.IDENTITY, m, false)
	var mist := Fx.plume(26, 3.2, 1.6, 4.2, [[0.0, Color(1, 1, 1, 0.0)], [0.2, Color(0.95, 0.97, 1.0, 0.16)], [1.0, Color(1, 1, 1, 0.0)]], 0.7)
	mist.position = Vector3(7.4, -0.8, -39.6)
	mist.preprocess = 3.0
	root.add_child(mist)
	for q: Array in [["nb3", 3.6, -39.4, 0.4, 1.7], ["nb4", 11.8, -39.6, 1.9, 1.7], ["nb2", 9.0, -41.4, 0.0, 1.3]]:
		LandKit.rock(root, q[0], q[1], q[2], q[3], q[4], 0.25)
	YardKit.box_body(root, Vector3(7.5, 3, -39.8), Vector3(9, 10, 1.0))


static func _bridge(root: Node3D) -> void:
	LandKit.bridge(root, Vector3(BRIDGE_A.x, TOP, BRIDGE_A.y), Vector3(BRIDGE_B.x, TOP, BRIDGE_B.y), BRIDGE_W, [0.10, 0.33, 0.66, 0.90])
	for q: Array in [[BRIDGE_A.x, BRIDGE_A.y - 1.94], [BRIDGE_B.x, BRIDGE_B.y + 1.94]]:
		_lantern(root, Vector3(q[0], TOP + 1.2, q[1]), 0.8, 5.0)


# --- Gold und Bergbau -----------------------------------------------------------------------------

## Kurzes Gleisstück von a nach b, darauf volle Loren (Abstände vom Anfang).
static func _siding(n: Node3D, a: Vector2, b: Vector2, at: Array, seed_v: int) -> void:
	var pts := PackedVector3Array()
	var k := maxi(int(a.distance_to(b) / 0.25), 2)
	for i in k + 1:
		var p := a.lerp(b, float(i) / k)
		pts.append(Vector3(p.x, maxf(height_at(p.x, p.y), 0.0), p.y))
	LandKit.rails(n, pts)
	var d := (b - a).normalized()
	var yaw := atan2(d.x, d.y)
	for i in at.size():
		var p := a + d * float(at[i])
		var y := maxf(height_at(p.x, p.y), 0.0)
		var l := Node3D.new()
		l.transform = YardKit.at(p.x, y + 0.09, p.y, yaw)
		n.add_child(l)
		OreTrain.lore(l, seed_v + i)
		YardKit.box_body(n, Vector3(p.x, y + 0.72, p.y), Vector3(1.05, 1.35, 1.95), yaw)
		Maps.solid(p.x, p.y, 0.55, 1.0, yaw, "low", Color(0.95, 0.66, 0.16))


static func _flood(n: Node3D, x: float, z: float, to: Vector3, e: float) -> void:
	var y := height_at(x, z)
	var yaw := atan2(to.x - x, to.z - z)
	Props.add(n, "flood", YardKit.at(x, y, z, yaw, 1.15), "flood_lights_standing_double_a")
	YardKit.cyl_body(n, Vector3(x, y, z), 0.35, 1.8)
	Maps.solid(x, z, 0.35, 0.35, 0.0, "low")
	var l := SpotLight3D.new()
	l.light_color = Color(1.0, 0.92, 0.78)
	l.light_energy = e
	l.spot_range = 24.0
	l.spot_angle = 46.0
	l.spot_attenuation = 0.8
	l.light_specular = 0.6
	l.light_volumetric_fog_energy = 0.6
	l.position = Vector3(x, y + Props.aabb("flood", "flood_lights_standing_double_a").size.y * 1.05, z) + Vector3(sin(yaw), 0, cos(yaw)) * 0.35
	n.add_child(l)
	l.look_at_from_position(l.position, to, Vector3.UP)
	var g := Fx.glow_dot(0.42, Color(1.0, 0.92, 0.78), 3.0)
	g.position = l.position
	n.add_child(g)


static func _gold(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Gold"
	root.add_child(n)
	# --- vor dem Berg: Halde unter der Schütte, darüber das große Schild
	var face := _hit(Vector3(-10.0, 5.2, 14.8), Vector3.LEFT, Vector3(-26, 5.2, 14.8)).x
	GoldKit.heap(n, -23.7, 14.8, 3.0, 2.3)
	GoldKit.hopper(n, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(face + 0.9, 5.0, 14.8)), 2.6)
	GoldKit.glints(n, Vector3(-23.7, 1.3, 14.8), Vector3(2.4, 1.2, 2.4), 26)
	_sign(n)
	# --- Nordhalle: Mutterader mit Gerüst, Halde im Sonnenstrahl, Loren vor dem Stollen
	GoldKit.heap(n, -52.0, -8.4, 2.8, 2.2)
	GoldKit.glints(n, Vector3(-52.0, 1.3, -8.4), Vector3(2.4, 1.2, 2.4), 26)
	GoldKit.gallery(n, -53.3, 0.2, PI * 0.5, 7.2, 3)
	GoldKit.glints(n, Vector3(-55.0, 5.5, -3.0), Vector3(1.6, 4.5, 9.0), 40)
	GoldKit.tower(n, -34.2, -2.4, 0.3, _roof(-34.2, -2.4))
	_siding(n, Vector2(-54.0, 7.1), Vector2(-45.8, 7.6), [2.0, 4.15, 6.3], 11)
	_flood(n, -48.4, 4.2, Vector3(-57.0, 7.0, -5.0), 13.0)
	_flood(n, -31.6, 7.6, Vector3(-44.0, 9.0, -2.0), 11.0)
	# --- Südhalle
	GoldKit.heap(n, -49.6, 29.4, 2.2, 1.7)
	GoldKit.glints(n, Vector3(-49.6, 1.0, 29.4), Vector3(1.9, 1.0, 1.9), 18)
	GoldKit.tower(n, -44.2, 30.9, 0.45, _roof(-44.2, 30.9))
	_siding(n, Vector2(-39.6, 33.6), Vector2(-30.6, 35.8), [1.8, 3.95, 6.1], 21)
	_flood(n, -29.2, 33.6, Vector3(-42.0, 6.0, 37.0), 12.0)
	# --- Laternen an langen Seilen
	for q: Array in [[-42.5, 5.4, -7.5], [-29.5, 6.0, 1.5], [-47.5, 5.6, 4.6], [-37.0, 5.0, 5.8], [-36.0, 5.4, 23.0], [-28.5, 5.6, 28.6], [-47.0, 5.0, 24.6], [-38.5, 5.4, 31.2], [-30.5, 6.2, -9.0]]:
		_lantern(n, Vector3(q[0], q[1], q[2]), 3.4, 13.0, _roof(q[0], q[2]) - float(q[1]))
	for q: Array in [[-53.0, 3.7, -2.2], [-53.0, 6.2, 2.4], [-34.2, 3.6, -1.0], [-44.2, 3.5, 29.6]]:
		_lantern(n, Vector3(q[0], q[1], q[2]), 1.8, 7.0)
	# --- weitere Stollen in den Wänden: Gleis, volle Lore und eine Halde davor
	for i in range(3, SLOTS.size()):
		var a: Vector2 = SLOTS[i][0]
		var d := ((SLOTS[i][1] as Vector2) - a).normalized()
		_siding(n, a + d * 5.0, a - d * 3.4, [6.4], 30 + i)
	for q: Array in [[-22.6, -31.6, 1.9, 1.4], [-36.0, -31.4, 2.5, 1.9], [53.2, -8.6, 1.8, 1.4], [25.2, 34.4, 1.8, 1.4], [-3.0, 22.6, 1.1, 0.7]]:
		GoldKit.heap(n, q[0], q[1], q[2], q[3])
		GoldKit.glints(n, Vector3(q[0], height_at(q[0], q[1]) + 0.8, q[1]), Vector3(q[2], q[3] * 0.6, q[2]), 14)
	# --- Goldamt: Barren und offene Truhe
	GoldKit.bars(n, 25.6, -30.4, 0.2, 5, 7)
	GoldKit.bars(n, 27.6, -31.2, -0.1, 4, 5)
	GoldKit.bars(n, 15.4, -32.0, 0.4, 4, 6)
	GoldKit.chest(n, 26.9, -29.2, 0.15)
	GoldKit.glints(n, Vector3(26.4, 1.0, -30.4), Vector3(1.5, 0.6, 1.2), 16)
	GoldKit.bars(n, 38.9, 13.4, 1.2, 3, 4)
	GoldKit.chest(n, -26.4, 9.6, 2.3)
	# --- Dynamit
	for q: Array in [[-38.0, 7.7, 0.2, true], [-36.7, 7.9, -0.1, false], [-25.6, 20.6, 1.2, true], [-23.4, -20.8, 0.5, true], [-22.2, -21.0, 0.2, false], [52.6, -1.6, 1.8, true]]:
		GoldKit.tnt(n, q[0], q[1], q[2], q[3])
	# --- Werkzeug
	for q: Array in [["pick", -49.4, -9.6, 0.6], ["pick", -21.0, 12.8, 2.0], ["pick", -47.4, 28.4, 1.1], ["pick", -24.4, -33.0, 0.3]]:
		Props.add(n, q[0], Transform3D(Basis(Vector3.UP, q[3]) * Basis(Vector3.BACK, 0.32), Vector3(q[1], height_at(q[1], q[2]), q[2])))
	for q: Array in [["buck", -20.6, 13.9, 0.2], ["buck", -48.8, -7.6, 1.2], ["pan", -5.0, 20.4, 0.4], ["pan", -4.0, 19.8, 1.9], ["pan", -20.4, 14.8, 0.8], ["pan", 7.6, 10.4, 2.8]]:
		LandKit.place(n, q[0], q[1], q[2], q[3], "", 1.7 if q[0] == "pan" else 1.0, false)
		if q[0] == "pan":
			for k in 9:
				var p := Vector3(q[1] + rng.randf_range(-0.10, 0.10), height_at(q[1], q[2]) + 0.03, q[2] + rng.randf_range(-0.10, 0.10))
				YardKit.inst(n, GoldKit.nugget(k), Transform3D(Basis(Vector3.UP, k).scaled(Vector3.ONE * rng.randf_range(0.03, 0.07)), p))
	if Settings.lvl("detail") >= 0:
		for q: Array in [[-19.6, 12.2, 0.42], [-20.2, 17.6, 0.34], [-22.4, 10.9, 0.5], [-48.2, -11.0, 0.45], [-49.6, -5.2, 0.36], [-46.6, 27.2, 0.42], [-33.2, -29.4, 0.4], [-20.2, -29.2, 0.36], [51.0, -8.0, 0.4], [23.0, 32.9, 0.4],
				[29.2, -29.0, 0.32], [-30.6, 4.0, 0.4], [-1.4, 22.0, 0.3]]:
			GoldKit.loose(n, q[0], q[1], q[2])


## Schild über den Eingängen: schwere Bohlen an Ketten, goldene Buchstaben, von Laternen beleuchtet.
static func _sign(n: Node3D) -> void:
	var y := 11.4
	var x := -99.0
	for z: float in [9.8, 12.3, 14.8, 17.3, 19.8]:
		for dy: float in [-1.0, 0.0, 1.0]:
			x = maxf(x, _hit(Vector3(-10.0, y + dy, z), Vector3.LEFT, Vector3(-26, 0, 0)).x)
	var at := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + 0.45, y, 14.8))
	var s := LandKit.Stack.new()
	for i in 5:
		s.g("deck").box(Vector3(0.05 * sin(i * 4.0), -0.92 + i * 0.46, 0), Vector3(10.4 + 0.2 * sin(i * 2.3), 0.44, 0.10), Basis.IDENTITY, Vector2(i * 1.7, i * 0.45))
	for px: float in [-4.7, -1.6, 1.6, 4.7]:
		LandKit.beam(s.g("post"), Vector3(px, -1.5, -0.14), Vector3(px, 1.9, -0.14), 0.20)
		LandKit.beam(s.g("post"), Vector3(px, 1.35, -0.14), Vector3(px, 1.0, -2.6), 0.20)
		LandKit.beam(s.g("post"), Vector3(px, -1.1, -0.14), Vector3(px, -1.6, -2.6), 0.20)
	LandKit.beam(s.g("beam"), Vector3(-5.5, 1.32, 0.0), Vector3(5.5, 1.32, 0.0), 0.20, 0.16)
	LandKit.beam(s.g("beam"), Vector3(-5.5, -1.28, 0.0), Vector3(5.5, -1.28, 0.0), 0.20, 0.16)
	s.flush(n, at)
	# Buchstaben aus Blech, mit Kante
	for k in 2:
		var lb := HallKit.label(n, "GOLDMINE", at * Transform3D(Basis.IDENTITY, Vector3(0.03 * (1 - k), -0.03 * (1 - k), 0.07 + 0.03 * k)), 1.75, Color(0.10, 0.06, 0.02) if k == 0 else Color(1.0, 0.70, 0.20))
		lb.outline_size = 0
	for px: float in [-3.6, 0.0, 3.6]:
		LandKit.beam_to(n, at * Vector3(px, 1.45, 0.0), at * Vector3(px, 1.75, 1.0), 0.06)
		_lantern(n, at * Vector3(px, 1.2, 0.95), 1.6, 5.0, 0.12)


# --- Förderturm -----------------------------------------------------------------------------------

static func _headframe(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Headframe"
	n.position = Vector3(TOWER.x, height_at(TOWER.x, TOWER.y), TOWER.y)
	root.add_child(n)
	var s := LandKit.Stack.new()
	var h := 11.5
	var foot := 2.7
	var top := 1.15
	var leg := func(sx: float, sz: float, y: float) -> Vector3:
		var k := lerpf(foot, top, y / h)
		return Vector3(sx * k, y, sz * k)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("post"), leg.call(sx, sz, -0.4), leg.call(sx, sz, h), 0.34)
	for lv: float in [2.6, 5.4, 8.0, 10.2]:
		for e: Array in [[-1, -1, 1, -1], [1, -1, 1, 1], [1, 1, -1, 1], [-1, 1, -1, -1]]:
			LandKit.beam(s.g("beam"), leg.call(e[0], e[1], lv), leg.call(e[2], e[3], lv), 0.22)
	for lv: Array in [[0.2, 2.6], [2.6, 5.4], [5.4, 8.0], [8.0, 10.2]]:
		for e: Array in [[-1, -1, 1, -1], [1, -1, 1, 1], [-1, 1, -1, -1]]:
			LandKit.beam(s.g("beam"), leg.call(e[0], e[1], lv[0]), leg.call(e[2], e[3], lv[1]), 0.13)
			LandKit.beam(s.g("beam"), leg.call(e[2], e[3], lv[0]), leg.call(e[0], e[1], lv[1]), 0.13)
	# Plattform mit Dach
	for i in 14:
		s.g("plank").box(Vector3(-1.75 + i * 0.27, h + 0.05, 0), Vector3(0.25, 0.07, 3.5), Basis.IDENTITY, Vector2(i * 0.4, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("beam"), Vector3(sx * 1.55, h, sz * 1.55), Vector3(sx * 1.55, h + 3.2, sz * 1.55), 0.16)
		s.g("corr").quad(Vector3(sx * 2.2, h + 3.05, -2.2), Vector3(sx * 2.2, h + 3.05, 2.2), Vector3(0, h + 4.1, 2.2), Vector3(0, h + 4.1, -2.2), Vector3(sx, 2.0, 0).normalized())
		s.g("corr").quad(Vector3(sx * 2.2, h + 3.02, -2.2), Vector3(sx * 2.2, h + 3.02, 2.2), Vector3(0, h + 4.07, 2.2), Vector3(0, h + 4.07, -2.2), -Vector3(sx, 2.0, 0).normalized())
		LandKit.beam(s.g("beam"), Vector3(-1.6, h + 1.0, sx * 1.6), Vector3(1.6, h + 1.0, sx * 1.6), 0.08)
	# Schrägstreben zum Maschinenhaus
	for sx: float in [-0.9, 0.9]:
		LandKit.beam(s.g("post"), Vector3(sx, h - 0.6, 1.0), Vector3(sx * 1.5, -0.3, 7.6), 0.28)
	for f: float in [0.3, 0.6]:
		LandKit.beam(s.g("beam"), Vector3(-1.2, lerpf(h - 0.6, 0.0, f), lerpf(1.0, 7.6, f)), Vector3(1.2, lerpf(h - 0.6, 0.0, f), lerpf(1.0, 7.6, f)), 0.16)
	# Schacht: Bretterverschlag mit Tor
	for i in 20:
		var f := (i + 0.5) / 20.0
		for sz: float in [-1.0, 1.0]:
			if sz > 0.0 and absf(f - 0.5) < 0.24:
				continue
			s.g("plank").box(Vector3(lerpf(-2.5, 2.5, f), 1.25, sz * 2.5), Vector3(0.24, 2.5 + 0.08 * sin(i * 3.0), 0.05), Basis.IDENTITY, Vector2(i * 0.41, 0))
		for sx: float in [-1.0, 1.0]:
			s.g("plank").box(Vector3(sx * 2.5, 1.25, lerpf(-2.5, 2.5, f)), Vector3(0.05, 2.5 + 0.08 * sin(i * 4.0), 0.24), Basis.IDENTITY, Vector2(i * 0.41, 0))
	s.g("black").box(Vector3(0, 0.03, 0.4), Vector3(4.8, 0.05, 4.0))
	# Seile
	for x: float in [-0.35, 0.35]:
		s.g("iron").tube(Vector3(x, 0.2, 0.0), Vector3(x, h + 1.6, 0.0), 0.018, 0.018, 5)
		s.g("iron").tube(Vector3(x, h + 2.6, 0.1), Vector3(x * 0.8, 1.6, 8.6), 0.018, 0.018, 5)
	s.flush(n)
	# Seilscheiben
	for x: float in [-0.35, 0.35]:
		var w := Node3D.new()
		w.position = Vector3(x, h + 1.6, 1.0)
		w.set_script(load("res://scripts/world/spin.gd"))
		w.set("speed", Vector3(1.6 * signf(x), 0, 0))
		w.set_meta("dynamic_gi", true)
		n.add_child(w)
		var g := Geo.new()
		var b := Basis(Vector3.BACK, PI * 0.5)
		g.lathe(PackedVector2Array([Vector2(0.92, -0.05), Vector2(1.02, -0.07), Vector2(1.0, 0.0), Vector2(1.02, 0.07), Vector2(0.92, 0.05), Vector2(0.92, -0.05)]), 40, Vector3.ZERO, false, false, Vector4(-1, 0, 0, 0), b)
		g.tube(Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), 0.13, 0.13, 14, true)
		for i in 8:
			var a := TAU * i / 8.0
			g.tube(Vector3(0, sin(a) * 0.1, cos(a) * 0.1), Vector3(0, sin(a) * 0.95, cos(a) * 0.95), 0.03, 0.025, 6)
		YardKit.inst(w, g.commit(null, LandKit.mat("rust")), Transform3D.IDENTITY)
	# Maschinenhaus
	_shed(root, TOWER.x, TOWER.y + 10.6, PI, 4.6, 3.6, 2.6, "", rng)
	YardKit.box_body(n, Vector3(0, 3, 0), Vector3(5.4, 6, 5.4))
	Maps.solid(TOWER.x, TOWER.y, 2.7, 2.7, 0.0, "cont", Color(0.50, 0.36, 0.22))
	for sx: float in [-1.0, 1.0]:
		YardKit.box_body(n, Vector3(sx * 1.3, 1.5, 6.3), Vector3(0.4, 3, 2.6))
	Maps.solid(TOWER.x, TOWER.y + 6.0, 1.7, 2.6, 0.0, "low", Color(0.50, 0.36, 0.22))


# --- Häuser -----------------------------------------------------------------------------------------

## Bretterhaus mit Schaufassade (Vorderseite +Z), Vordach und Blechdach.
static func _shed(root: Node3D, x: float, z: float, yaw: float, w: float, d: float, h: float, title: String, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.transform = YardKit.at(x, height_at(x, z), z, yaw)
	root.add_child(n)
	var s := LandKit.Stack.new()
	var porch := 1.7 if title != "" else 0.0
	var front := h + (1.5 if title != "" else 0.4)
	var cnt := int(w / 0.23)
	for i in cnt:
		var px := -w * 0.5 + (i + 0.5) * w / cnt
		var fh := front + 0.05 * sin(i * 3.7) if title != "" else h + 0.6 * (1.0 - absf(px) / (w * 0.5))
		s.g("plank").box(Vector3(px, fh * 0.5, d * 0.5), Vector3(w / cnt - 0.012, fh, 0.05), Basis.IDENTITY, Vector2(i * 0.53, i * 0.2))
		var bh := h + 0.9 * (1.0 - absf(px) / (w * 0.5))
		s.g("plank").box(Vector3(px, bh * 0.5, -d * 0.5), Vector3(w / cnt - 0.012, bh, 0.05), Basis.IDENTITY, Vector2(i * 0.31, i * 0.2))
	cnt = int(d / 0.23)
	for i in cnt:
		for sx: float in [-1.0, 1.0]:
			s.g("plank").box(Vector3(sx * w * 0.5, h * 0.5, -d * 0.5 + (i + 0.5) * d / cnt), Vector3(0.05, h, d / cnt - 0.012), Basis.IDENTITY, Vector2(i * 0.47, i * 0.2))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("beam"), Vector3(sx * (w * 0.5 + 0.02), 0, sz * (d * 0.5 + 0.02)), Vector3(sx * (w * 0.5 + 0.02), h if sz < 0.0 else front, sz * (d * 0.5 + 0.02)), 0.16)
		var y1 := h + 0.95
		var nn := Vector3(sx * 0.9, w * 0.5, 0).normalized()
		var x1 := sx * (w * 0.5 + 0.35)
		var y0 := h - 0.10
		s.g("corr").quad(Vector3(x1, y0, -d * 0.5 - 0.3), Vector3(x1, y0, d * 0.5 - 0.06), Vector3(0, y1, d * 0.5 - 0.06), Vector3(0, y1, -d * 0.5 - 0.3), nn)
		s.g("corr").quad(Vector3(x1, y0 - 0.03, -d * 0.5 - 0.3), Vector3(x1, y0 - 0.03, d * 0.5 - 0.06), Vector3(0, y1 - 0.03, d * 0.5 - 0.06), Vector3(0, y1 - 0.03, -d * 0.5 - 0.3), -nn)
	if title != "":
		# Gesims, Schild, Veranda
		s.g("beam").box(Vector3(0, front + 0.05, d * 0.5 + 0.08), Vector3(w + 0.3, 0.14, 0.3))
		s.g("beam").box(Vector3(0, front - 0.18, d * 0.5 + 0.06), Vector3(w + 0.16, 0.10, 0.16))
		s.g("deck").box(Vector3(0, h + 0.72, d * 0.5 + 0.07), Vector3(w * 0.78, 0.85, 0.06), Basis.IDENTITY, Vector2(0.3, 0.2))
		var lb := HallKit.label(n, title, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.72, d * 0.5 + 0.11)), 0.56, Color(0.86, 0.74, 0.50))
		lb.outline_size = 0
		for i in int(w / 0.24):
			s.g("plank").box(Vector3(-w * 0.5 + (i + 0.5) * 0.24, 0.10, d * 0.5 + porch * 0.5), Vector3(0.225, 0.05, porch), Basis.IDENTITY, Vector2(i * 0.41, 0))
		s.g("beam").box(Vector3(0, 0.05, d * 0.5 + porch - 0.05), Vector3(w, 0.12, 0.1))
		for k in 4:
			var px := lerpf(-w * 0.5 + 0.15, w * 0.5 - 0.15, k / 3.0)
			LandKit.beam(s.g("post"), Vector3(px, 0, d * 0.5 + porch - 0.12), Vector3(px, h - 0.45, d * 0.5 + porch - 0.12), 0.14)
			LandKit.beam(s.g("beam"), Vector3(px, h - 0.95, d * 0.5 + porch - 0.12), Vector3(px + (0.45 if k < 3 else -0.45), h - 0.45, d * 0.5 + porch - 0.12), 0.07)
		LandKit.beam(s.g("beam"), Vector3(-w * 0.5, h - 0.4, d * 0.5 + porch - 0.12), Vector3(w * 0.5, h - 0.4, d * 0.5 + porch - 0.12), 0.12, 0.16)
		var pn := Vector3(0, porch, 0.4).normalized()
		s.g("corr").quad(Vector3(-w * 0.5 - 0.2, h - 0.33, d * 0.5 + porch + 0.2), Vector3(w * 0.5 + 0.2, h - 0.33, d * 0.5 + porch + 0.2), Vector3(w * 0.5 + 0.2, h + 0.12, d * 0.5), Vector3(-w * 0.5 - 0.2, h + 0.12, d * 0.5), pn)
		s.g("corr").quad(Vector3(-w * 0.5 - 0.2, h - 0.36, d * 0.5 + porch + 0.2), Vector3(w * 0.5 + 0.2, h - 0.36, d * 0.5 + porch + 0.2), Vector3(w * 0.5 + 0.2, h + 0.09, d * 0.5), Vector3(-w * 0.5 - 0.2, h + 0.09, d * 0.5), -pn)
		_lantern(root, n.transform * Vector3(w * 0.18, h - 1.25, d * 0.5 + porch * 0.55), 0.9, 6.0)
	var f := Transform3D(Basis.IDENTITY, Vector3(0, 0, d * 0.5 + 0.03))
	LandKit.door(s, f * Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), 1.05, 2.1, "deck", "beam")
	if w > 5.0:
		for sx: float in [-1.0, 1.0]:
			LandKit.window(s, f * Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.31, 1.55, 0)), 0.95, 1.1, rng.randi() % 40, rng.randf() < 0.35, "", "beam")
	for sx: float in [-1.0, 1.0]:
		LandKit.window(s, Transform3D(Basis(Vector3.UP, sx * PI * 0.5), Vector3(sx * (w * 0.5 + 0.03), 1.55, 0)), 0.8, 0.9, rng.randi() % 40, false, "", "beam")
	s.g("iron").tube(Vector3(w * 0.28, h, -d * 0.2), Vector3(w * 0.28, h + 1.7, -d * 0.2), 0.11, 0.11, 12)
	s.g("iron").tube(Vector3(w * 0.28, h + 1.7, -d * 0.2), Vector3(w * 0.28, h + 1.85, -d * 0.2), 0.2, 0.04, 12)
	s.flush(n)
	var c := n.transform * Vector3(0, h * 0.5, porch * 0.5)
	YardKit.box_body(root, c, Vector3(w + 0.1, h + 1.0, d + porch), yaw)
	Maps.solid(c.x, c.z, w * 0.5, (d + porch) * 0.5, yaw, "cont", Color(0.52, 0.37, 0.23))


static func _town(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Town"
	root.add_child(n)
	for q: Array in HOUSES:
		_shed(n, q[0], q[1], q[2], q[3], q[4], q[5], q[6], rng)
	# Wasserturm aus Fassdauben
	var y := height_at(WATER_TOWER.x, WATER_TOWER.y)
	var s := LandKit.Stack.new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("post"), Vector3(sx * 1.55, -0.3, sz * 1.55), Vector3(sx * 1.15, 4.2, sz * 1.15), 0.26)
	for e: Array in [[-1, -1, 1, -1], [1, -1, 1, 1], [1, 1, -1, 1], [-1, 1, -1, -1]]:
		LandKit.beam(s.g("beam"), Vector3(e[0] * 1.5, 0.3, e[1] * 1.5), Vector3(e[2] * 1.2, 3.8, e[3] * 1.2), 0.11)
		LandKit.beam(s.g("beam"), Vector3(e[2] * 1.5, 0.3, e[3] * 1.5), Vector3(e[0] * 1.2, 3.8, e[1] * 1.2), 0.11)
	for i in 9:
		s.g("plank").box(Vector3(-1.6 + i * 0.4, 4.28, 0), Vector3(0.38, 0.1, 3.7), Basis.IDENTITY, Vector2(i * 0.4, 0))
	for i in 34:
		var a := TAU * i / 34.0
		s.g("plank").box(Vector3(cos(a) * 1.7, 5.6, sin(a) * 1.7), Vector3(0.33, 2.6, 0.06), Basis(Vector3.UP, PI * 0.5 - a), Vector2(i * 0.37, i * 0.21))
	for yy: float in [4.6, 5.3, 6.0, 6.7]:
		s.g("rust").lathe(PackedVector2Array([Vector2(1.745, yy - 0.035), Vector2(1.76, yy), Vector2(1.745, yy + 0.035)]), 34)
	s.g("shingle").lathe(PackedVector2Array([Vector2(2.05, 6.85), Vector2(0.05, 8.05)]), 34)
	s.g("iron").tube(Vector3(0, 4.3, 1.7), Vector3(0, 3.4, 2.5), 0.09, 0.09, 10)
	s.flush(n, Transform3D(Basis(Vector3.UP, 0.4), Vector3(WATER_TOWER.x, y, WATER_TOWER.y)))
	YardKit.cyl_body(n, Vector3(WATER_TOWER.x, y, WATER_TOWER.y), 1.9, 6.0)
	Maps.solid(WATER_TOWER.x, WATER_TOWER.y, 1.7, 1.7, 0.4, "cont", Color(0.50, 0.36, 0.22))


# --- Grubenbahn ----------------------------------------------------------------------------------------

static func _track(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Track"
	root.add_child(n)
	var pts := PackedVector3Array()
	for p in Terrain.smooth_line(TRACK, 0.25):
		pts.append(Vector3(p.x, maxf(height_at(p.x, p.y), 0.0) if absf(p.x) < 54.0 else 0.0, p.y))
	LandKit.rails(n, pts)
	var t := OreTrain.new()
	n.add_child(t)
	t.setup(pts)


# --- Bewuchs und Kleinkram ---------------------------------------------------------------------------------

static func _plants(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Plants"
	root.add_child(n)
	for q: Array in [[-38.6, -33.4, 2.7], [-51.0, -24.0, 2.3], [28.6, -35.0, 2.6], [51.6, -26.6, 2.4], [54.0, 5.4, 2.2], [52.0, 25.6, 2.6], [16.4, 34.0, 2.8],
			[25.4, 12.4, 2.0], [-20.4, 5.2, 2.5], [38.8, -16.4, 2.4], [-30.0, -21.4, 2.1], [-6.6, 22.0, 1.9]]:
		var y := height_at(q[0], q[1])
		Props.add(n, "quiv", Transform3D(Basis(Vector3.UP, q[0]).scaled(Vector3(q[2], q[2] * 1.12, q[2])), Vector3(q[0], y - 0.08, q[1])))
		YardKit.cyl_body(n, Vector3(q[0], y, q[1]), 0.28 * q[2] / 2.4, 3.0)
		Maps.solid(q[0], q[1], 0.28, 0.28, 0.0, "low", Color(0.35, 0.40, 0.22))
	# Büsche und Steine: viele, je Sorte in einem Rutsch
	var dens: int = [80, 150, 230, 300][clampi(Settings.lvl("detail"), 0, 3)]
	for key: String in ["bush", "nrk"]:
		var parts := Props.parts(key)
		var lists: Array = []
		for p in parts:
			lists.append([] as Array[Transform3D])
		var made := 0
		var tries := 0
		while made < dens and tries < 6000:
			tries += 1
			var x := rng.randf_range(-57.0, 57.0)
			var z := rng.randf_range(-39.0, 39.0)
			var d := Terrain.poly_dist(Vector2(x, z), _out)
			var c := _paint(x, z)
			var edge := smoothstep(-13.0, -1.0, d)
			if d > 3.0 or c.r > 0.25 or c.g > (0.1 if key == "bush" else 0.95) or rng.randf() > edge * 0.9 + 0.10 + c.g * 0.5 or not Maps.is_free(x, z, 0.3) and d < -2.0:
				continue
			if key == "bush" and CAVE.has_point(Vector2(x, z)):
				continue
			if absf(Terrain.line_dist(Vector2(x, z), TRACK)) < 1.6 or _t.normal_at(x, z).y < 0.75:
				continue
			var near_station := false
			for st: Array in STATIONS:
				if Vector2(st[0], st[1]).distance_to(Vector2(x, z)) < 5.6:
					near_station = true
			if near_station:
				continue
			made += 1
			var i := rng.randi() % parts.size()
			var s := rng.randf_range(0.9, 1.9) if key == "bush" else rng.randf_range(0.6, 2.4)
			var bb: AABB = (parts[i]["mesh"] as Mesh).get_aabb()
			var o := Transform3D(Basis.IDENTITY, -Vector3(bb.get_center().x, bb.position.y + bb.size.y * (0.02 if key == "bush" else 0.22), bb.get_center().z))
			(lists[i] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, height_at(x, z), z)) * o)
		for i in parts.size():
			var src := (parts[i]["mesh"] as Mesh).surface_get_material(0).duplicate() as BaseMaterial3D
			src.albedo_color = Color(2.3, 2.1, 1.7) if key == "bush" else Color(0.92, 0.68, 0.50)
			YardKit.multi_cells(n, "%s%d" % [key, i], parts[i]["mesh"], src, lists[i], 24.0, key == "bush", 75.0 if key == "bush" else 60.0)


static func _details(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Details"
	root.add_child(n)
	# Fässer, Kisten, Leitern
	for q: Array in [["wine", 38.6, 13.6, 0.4], ["wine", 39.2, 12.8, 1.4], ["wine", -24.0, -22.6, 1.0],
			["wcr2", -33.4, -25.0, 0.1], ["wcr2", -33.5, -23.2, 0.2], ["wcr2", 50.6, 15.6, 0.9], ["mcr2", -32.8, -20.6, 0.5],
			["dtt", -18.4, 35.2, 0.5], ["dtt", 13.4, -21.6, 1.3]]:
		LandKit.place(n, q[0], q[1], q[2], q[3])
	for q: Array in [["wbar", 17.0, 25.8, 0.3, "wooden_barrels_01_piece01"], ["wbar", 16.2, 26.4, 1.3, "wooden_barrels_01_piece02"], ["wbar", 15.8, 25.5, 2.1, "wooden_barrels_01_piece08"], ["buck", -5.4, 21.4, 0.4, ""],
			["buck", 30.4, 16.0, 0.4, ""], ["fpit", 26.6, 15.6, 0.0, ""]]:
		LandKit.place(n, q[0], q[1], q[2], q[3], q[4], 1.0, q[0] == "fpit")
	var fire := Fx.plume(18, 2.6, 0.25, 1.1, [[0.0, Color(0.5, 0.48, 0.45, 0.0)], [0.2, Color(0.5, 0.48, 0.46, 0.22)], [1.0, Color(0.6, 0.58, 0.55, 0.0)]], 1.0)
	fire.position = Vector3(26.6, height_at(26.6, 15.6) + 0.3, 15.6)
	n.add_child(fire)
	# Goldwaschrinne am Teich
	var s := LandKit.Stack.new()
	for sg: float in [-1.0, 1.0]:
		LandKit.beam(s.g("deck"), Vector3(0, 1.55, sg * 0.32), Vector3(7.0, 0.55, sg * 0.32), 0.05, 0.34)
		for k in 4:
			var f := k / 3.0
			LandKit.beam(s.g("beam"), Vector3(0.2 + f * 6.6, -1.4, sg * 0.4), Vector3(0.2 + f * 6.6, 1.45 - f, sg * 0.36), 0.1)
	s.g("deck").quad(Vector3(0, 1.42, 0.32), Vector3(7.0, 0.42, 0.32), Vector3(7.0, 0.42, -0.32), Vector3(0, 1.42, -0.32), Vector3(1, 7, 0).normalized())
	s.g("glass").quad(Vector3(0, 1.50, 0.29), Vector3(7.0, 0.50, 0.29), Vector3(7.0, 0.50, -0.29), Vector3(0, 1.50, -0.29), Vector3(1, 7, 0).normalized())
	for k in 9:
		LandKit.beam(s.g("beam"), Vector3(0.5 + k * 0.7, 1.45 - 0.1 * k, -0.32), Vector3(0.5 + k * 0.7, 1.45 - 0.1 * k, 0.32), 0.05)
	var sx := Transform3D(Basis(Vector3.UP, -0.5), Vector3(-10.6, 0.0, 18.2))
	s.flush(n, sx)
	var wash: Array[Transform3D] = []
	for i in 260:  # an den Querleisten bleibt das Gold liegen
		var k := i % 9
		var px := 0.44 + k * 0.7 - absf(rng.randfn(0.0, 0.10))
		wash.append(sx * Transform3D(Basis.from_euler(Vector3(i, i * 2.0, 0)).scaled(Vector3.ONE * rng.randf_range(0.03, 0.10)), Vector3(px, 1.52 - px / 7.0, rng.randf_range(-0.27, 0.27))))
	YardKit.multi(n, "Wash", GoldKit.nugget(0), null, wash, PackedColorArray(), false, 60.0)
	var c := sx * Vector3(3.5, 0.5, 0)
	YardKit.box_body(n, c, Vector3(7.0, 2.4, 0.8), -0.5)
	Maps.solid(c.x, c.z, 3.5, 0.45, -0.5, "low", Color(0.50, 0.36, 0.22))
	# Zaun am Pferdeplatz, Wegweiser
	for q: Array in [[Vector2(8.0, 33.0), Vector2(15.0, 32.0)]]:
		_fence(n, q[0], q[1])
	var p := LandKit.Stack.new()
	LandKit.beam(p.g("post"), Vector3(0, -0.2, 0), Vector3(0, 2.7, 0), 0.14)
	var names := ["GOLDAMT", "STOLLEN", "SALOON"]
	var at := Vector3(18.2, height_at(18.2, 12.4), 12.4)
	for k in 3:
		var a: float = [-0.4, 2.6, 0.5][k]
		var b := Basis(Vector3.UP, a)
		p.g("deck").box(b * Vector3(0.45, 2.45 - k * 0.36, 0.09), Vector3(1.25, 0.28, 0.04), b, Vector2(k * 0.4, k * 0.31))
		var lb := HallKit.label(n, names[k], Transform3D(b, at + b * Vector3(0.45, 2.45 - k * 0.36, 0.115)), 0.17, Color(0.10, 0.06, 0.03))
		lb.outline_size = 0
	p.flush(n, Transform3D(Basis.IDENTITY, at))
	Maps.solid(at.x, at.z, 0.15, 0.15, 0.0, "low")
	YardKit.box_body(n, at + Vector3(0, 1, 0), Vector3(0.2, 2.4, 0.2))


static func _fence(n: Node3D, a: Vector2, b: Vector2) -> void:
	var s := LandKit.Stack.new()
	var l := a.distance_to(b)
	var k := int(round(l / 1.8))
	var prev := Vector3.ZERO
	for i in k + 1:
		var p := a.lerp(b, float(i) / k)
		var v := Vector3(p.x, height_at(p.x, p.y), p.y)
		LandKit.beam(s.g("post"), v - Vector3(0, 0.3, 0), v + Vector3(0.03 * sin(i * 3.0), 1.15, 0.04 * cos(i * 5.0)), 0.13)
		if i > 0:
			for y: float in [0.5, 0.95]:
				LandKit.beam(s.g("post"), prev + Vector3(0, y + 0.05 * sin(i * 2.0 + y), 0), v + Vector3(0, y, 0), 0.08)
		prev = v
	s.flush(n)
	var m := (a + b) * 0.5
	var yaw := -atan2(b.y - a.y, b.x - a.x)
	YardKit.box_body(n, Vector3(m.x, height_at(m.x, m.y) + 0.5, m.y), Vector3(l, 1.2, 0.2), yaw)
	Maps.solid(m.x, m.y, l * 0.5, 0.15, yaw, "low", Color(0.50, 0.36, 0.22))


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
	# [x, z, Drehung, mit Schanze]: über den Bach und über die Gleise
	for k: Array in [[13.6, 5.0, PI * 0.5, true], [-18.8, 21.8, PI, true], [44.0, 24.6, 0.0, false], [-47.6, -12.6, 0.0, false], [16.0, -28.4, -PI * 0.5, false], [-30.0, 29.6, PI * 0.5, false]]:
		var d := Vector3(-sin(k[2]), 0, -cos(k[2]))
		var at := Vector3(k[0], height_at(k[0], k[1]), k[1])
		if k[3]:
			LandKit.kicker(root, at, k[2])
			Maps.solid(k[0], k[1], 1.9, 2.8, k[2], "low", Color(0.60, 0.42, 0.24))
			at -= d * 6.4
		var n := _t.normal_at(at.x, at.z)
		var pad := YardKit.booster(root, Vector3(at.x, height_at(at.x, at.z) + 0.03, at.z), k[2])
		pad.basis = Basis(Quaternion(Vector3.UP, n)) * pad.basis
		pads.append(pad)


static func _loose_props(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Loose"
	root.add_child(n)
	var cy := CylinderShape3D.new()
	cy.radius = 0.36
	cy.height = 0.88
	for q: Array in [[31.0, 18.0], [31.9, 18.3], [31.3, 17.1], [-38.0, 4.4], [-37.2, 4.8], [43.4, -6.4], [44.1, -5.9], [2.0, 29.4], [2.8, 29.9], [-10.0, -21.6], [-9.2, -22.0]]:
		var rb := YardKit.loose(n, Vector3(q[0], height_at(q[0], q[1]), q[1]), rng.randf() * TAU, 9.0, cy, 0.44)
		Props.add(rb, "wine")
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.50, 0.44, 1.10)
	for q: Array in [[18.0, 29.0, 1.3], [36.0, -6.0, 0.7], [-38.4, -14.0, 1.0]]:
		var b := Basis(Vector3.UP, q[2])
		for k: Array in [[-0.29, 0.0], [0.29, 0.0], [0.0, 0.46]]:
			var p := Vector3(q[0], 0.01 + k[1], q[1]) + b * Vector3(k[0], 0, 0)
			p.y += height_at(p.x, p.z)
			Props.add(YardKit.loose(n, p, q[2] + rng.randf_range(-0.05, 0.05), 5.0, bx, 0.22), "wcr2")


static func _spots(rng: RandomNumberGenerator, pads: Array[Node3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var x := -54.0
	while x <= 55.0:
		var z := -37.0
		while z <= 38.0:
			var p := Vector2(x + rng.randf_range(-1.3, 1.3), z + rng.randf_range(-1.3, 1.3))
			var ok := Terrain.poly_dist(p, _out) < -3.2 and Maps.is_free(p.x, p.y, 1.7) and _t.normal_at(p.x, p.y).y > 0.985
			if ok and Terrain.line_dist(p, TRACK) < 2.4 or p.y > BRIDGE_A.y - 3.5 and p.y < BRIDGE_A.y + 3.5 and p.x > BRIDGE_A.x and p.x < BRIDGE_B.x:
				ok = false
			if ok and p.x > -49.0 and p.x < -30.0 and p.y > 8.0 and p.y < 22.0:
				ok = false
			for s: Array in STATIONS:
				if ok and Vector2(s[0], s[1]).distance_to(p) < 7.0:
					ok = false
			for pd in pads:
				if ok and Vector2(pd.position.x, pd.position.z).distance_to(p) < 4.0:
					ok = false
			if ok:
				out.push_back(Vector3(p.x, height_at(p.x, p.y), p.y))
			z += 4.8
		x += 4.8
	return out
