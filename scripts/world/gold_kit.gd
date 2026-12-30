class_name GoldKit
extends RefCounted
## Alles aus Gold und alles, womit man es aus dem Berg holt: Klumpen, Halden, Barren, Schatztruhe, Gerüste, Verladeschütte, Dynamitkisten.

static var _mesh: Dictionary = {}


## Goldklumpen, rund 1 m groß (wird beim Aufstellen verkleinert). Drei verschiedene Formen.
static func nugget(no: int) -> ArrayMesh:
	var k := "nug%d" % (no % 3)
	if _mesh.has(k):
		return _mesh[k]
	var f := FastNoiseLite.new()
	f.seed = 5 + no % 3
	f.frequency = 1.25
	f.fractal_octaves = 3
	var g := Geo.new()
	var rings := 6
	var seg := 8
	for j in rings + 1:
		var a := PI * j / rings
		for i in seg + 1:
			var b := TAU * (i % seg) / seg
			var d := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
			var r := 0.46 * (1.0 + 0.75 * f.get_noise_3dv(d)) * (1.0 - 0.16 * absf(f.get_noise_3dv(d * 2.3 + Vector3.ONE * 4.0)))
			g._v(d * r * Vector3(1.12, 0.72, 0.92), d, Vector2.ZERO)
	for j in rings:
		for i in seg:
			var o := j * (seg + 1) + i
			g._tri(o, o + 1, o + seg + 2, g.norms[o] + g.norms[o + seg + 2])
			g._tri(o, o + seg + 2, o + seg + 1, g.norms[o] + g.norms[o + seg + 2])
	# Normalen aus der verbeulten Form, an der Naht gleich
	var nn := PackedVector3Array()
	nn.resize(g.verts.size())
	for t in g.idx.size() / 3:
		var p := [g.idx[t * 3], g.idx[t * 3 + 1], g.idx[t * 3 + 2]]
		var c := (g.verts[p[2]] - g.verts[p[0]]).cross(g.verts[p[1]] - g.verts[p[0]])
		for q: int in p:
			nn[q] += c
	for j in rings + 1:
		var o := j * (seg + 1)
		nn[o] += nn[o + seg]
		nn[o + seg] = nn[o]
	for i in nn.size():
		g.norms[i] = nn[i].normalized() if nn[i].length() > 0.00001 else g.norms[i]
		g.cols[i] = Color.WHITE
	_mesh[k] = g.commit(null, LandKit.mat("nugget"))
	return _mesh[k]


static func _shade(rng: RandomNumberGenerator) -> Color:
	var v := rng.randf_range(0.62, 1.08)
	return Color(v, v * rng.randf_range(0.90, 1.03), v * rng.randf_range(0.75, 1.2))


## Fläche f(u, v) aus Gold, dicht mit Klumpen belegt.
static func cover(n: Node3D, f: Callable, count: int, s0: float, s1: float, seed_v: int, nu: int = 14, nv: int = 14) -> void:
	var g := Geo.new()
	LandKit.patch(g, nu, nv, f)
	for i in g.cols.size():
		g.cols[i] = Color(0.52, 0.46, 0.34)
	YardKit.inst(n, g.commit(null, LandKit.mat("nugget")), Transform3D.IDENTITY)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + seed_v
	var lists: Array = [[], [], []]
	var cols: Array = [PackedColorArray(), PackedColorArray(), PackedColorArray()]
	for i in int(count * ([0.4, 0.7, 1.0, 1.0] as Array[float])[clampi(Settings.lvl("detail"), 0, 3)]):
		var p: Vector3 = f.call(rng.randf_range(0.03, 0.97), sqrt(rng.randf()) if nv < nu else rng.randf_range(0.03, 0.97))
		var s := lerpf(s0, s1, pow(rng.randf(), 2.4))
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * s)
		(lists[i % 3] as Array).append(Transform3D(b, p + Vector3(0, s * 0.16, 0)))
		(cols[i % 3] as PackedColorArray).append(_shade(rng))
	for k in 3:
		var xs: Array[Transform3D] = []
		xs.assign(lists[k])
		YardKit.multi(n, "Nuggets", nugget(k), null, xs, cols[k], false, 75.0)


## Schüttkegel aus Gold (Mitte unten), dazu einzelne Klumpen rundherum.
static func heap(n: Node3D, x: float, z: float, r: float, h: float, solid: bool = true) -> void:
	var y0 := Maps.height_at(x, z)
	var lump := FastNoiseLite.new()
	lump.frequency = 2.4
	lump.fractal_octaves = 2
	var f := func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var q := v * r * (1.0 + 0.13 * sin(a * 3.0 + x) + 0.06 * sin(a * 7.0 + z))
		var px := x + cos(a) * q
		var pz := z + sin(a) * q
		var y := (h + 0.12) * pow(maxf(1.0 - pow(v, 1.55), 0.0), 1.25) * (1.0 + (0.16 * sin(a * 2.0 + z) + 0.08 * sin(a * 5.0 + x)) * v)
		y += lump.get_noise_2d(px, pz) * 0.17 * smoothstep(1.0, 0.8, v)
		return Vector3(px, lerpf(y0, Maps.height_at(px, pz), v) - 0.12 + y, pz)
	cover(n, f, int(r * r * 105.0), 0.12, 0.36, int(absf(x * 7.0 + z)), 56, 22)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(x * 3.0 + z * 11.0))
	var xs: Array[Transform3D] = []
	var cs := PackedColorArray()
	for i in int(r * 26.0):
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(0.98, 1.0 + 0.55 * rng.randf())
		var s := rng.randf_range(0.05, 0.17)
		var p := Vector3(x + cos(a) * d, 0, z + sin(a) * d)
		p.y = Maps.height_at(p.x, p.z) + s * 0.18
		xs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3.ONE * s), p))
		cs.append(_shade(rng))
	YardKit.multi(n, "Strewn", nugget(1), null, xs, cs, false, 45.0)
	if not solid:
		return
	var pts := PackedVector3Array([Vector3(x, y0 + h, z)])
	for i in 10:
		pts.append(Vector3(x + cos(TAU * i / 10.0) * r, y0 - 0.1, z + sin(TAU * i / 10.0) * r))
	YardKit.wedge_collider(pts, n)
	Maps.solid(x, z, r * 0.8, r * 0.8, 0.0, "tank", Color(0.95, 0.66, 0.16))


static func _bar() -> ArrayMesh:
	if not _mesh.has("bar"):
		var g := Geo.new()
		var lo := Vector2(0.21, 0.09)
		var hi := Vector2(0.185, 0.062)
		var c := 0.010
		var h := 0.105
		# Mantel, gebrochene Kante, Deckel mit eingeprägtem Feld
		var ring := func(e: Vector2, y: float) -> Array:
			return [Vector3(-e.x, y, -e.y), Vector3(e.x, y, -e.y), Vector3(e.x, y, e.y), Vector3(-e.x, y, e.y)]
		var rs: Array = [ring.call(lo, 0.0), ring.call(hi + Vector2(c, c) * 0.4, h - c), ring.call(hi - Vector2(c, c), h), ring.call(hi - Vector2(0.045, 0.022), h), ring.call(hi - Vector2(0.052, 0.028), h - 0.006)]
		var ns: Array = [0.25, 1.1, 40.0, 0.9]
		for k in 4:
			for i in 4:
				var a: Vector3 = rs[k][i]
				var b: Vector3 = rs[k][(i + 1) % 4]
				var o: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][i] * (1.0 if k < 3 else -1.0)
				g.quad(a, b, rs[k + 1][(i + 1) % 4], rs[k + 1][i], (o + Vector3.UP * float(ns[k])).normalized())
		g.quad(rs[4][0], rs[4][1], rs[4][2], rs[4][3], Vector3.UP)
		_mesh["bar"] = g.commit(null, LandKit.mat("gold"))
	return _mesh["bar"]


## Palette mit gestapelten Goldbarren (wide Barren breit, high Lagen, nach oben schmäler).
static func bars(n: Node3D, x: float, z: float, yaw: float, wide: int = 5, high: int = 6) -> void:
	var y := Maps.height_at(x, z)
	var at := YardKit.at(x, y, z, yaw)
	var w := wide * 0.215 + 0.25
	var s := LandKit.Stack.new()
	for i in 6:
		s.g("deck").box(Vector3(-w * 0.5 + (i + 0.5) * w / 6.0, 0.30, 0), Vector3(w / 6.0 - 0.015, 0.045, w), Basis.IDENTITY, Vector2(i * 0.4, 0))
	for q: float in [-0.42, 0.0, 0.42]:
		s.g("beam").box(Vector3(0, 0.14, q * w), Vector3(w, 0.28, 0.13), Basis.IDENTITY, Vector2(q, 0))
	s.flush(n, at)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(x * 13.0 + z))
	var xs: Array[Transform3D] = []
	for l in high:
		var cnt := wide - l / 2
		for i in cnt:
			for e: float in ([-0.5, 0.5] if cnt >= 3 else [0.0]):
				var p := Vector3((i - (cnt - 1) * 0.5) * 0.205, 0.323 + l * 0.106, e * 0.44)
				var b := Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.03, 0.03))
				if l % 2 == 1:
					p = Vector3(p.z, p.y, p.x)
					b = Basis(Vector3.UP, rng.randf_range(-0.03, 0.03))
				xs.append(at * Transform3D(b, p))
	YardKit.multi(n, "Bars", _bar(), null, xs)
	var c := Vector3(x, y + 0.5, z)
	YardKit.box_body(n, c, Vector3(w, 1.0, w), yaw)
	Maps.solid(x, z, w * 0.5, w * 0.5, yaw, "low", Color(1.0, 0.74, 0.20))


## Offene Truhe voller Gold.
static func chest(n: Node3D, x: float, z: float, yaw: float, s: float = 1.5) -> void:
	var h := Node3D.new()
	h.transform = YardKit.at(x, Maps.height_at(x, z), z, yaw, s)
	n.add_child(h)
	Props.add(h, "tchest", Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), "treasure_chest_bottom|treasure_chest_handle", false)
	for p in Props.pick("tchest", "treasure_chest_lid"):  # Deckel hinten hochgeklappt
		var hinge: Transform3D = p["xf"]
		YardKit.inst(h, p["mesh"], Transform3D(Basis(Vector3.RIGHT, -1.75), hinge.origin + Vector3(0, 0.02, 0)) * Transform3D(hinge.basis, Vector3.ZERO))
	var f := func(u: float, v: float) -> Vector3:
		var a := u * 2.0 - 1.0
		var b := v * 2.0 - 1.0
		return Vector3(a * 0.41, 0.34 + 0.16 * (1.0 - a * a) * (1.0 - b * b) + 0.012 * sin(a * 21.0) * sin(b * 17.0), b * 0.20)
	cover(h, f, 130, 0.035, 0.10, int(absf(x)))
	YardKit.box_body(n, Vector3(x, h.position.y + 0.4, z), Vector3(1.0, 0.8, 0.6) * s, yaw)
	Maps.solid(x, z, 0.5 * s, 0.35 * s, yaw, "low", Color(1.0, 0.74, 0.20))


## Kiste mit Dynamitbündeln.
static func tnt(n: Node3D, x: float, z: float, yaw: float, open: bool = true) -> void:
	var at := YardKit.at(x, Maps.height_at(x, z), z, yaw)
	var s := LandKit.Stack.new()
	for sg: float in [-1.0, 1.0]:
		for k in 3:
			s.g("deck").box(Vector3(0, 0.10 + k * 0.17, sg * 0.30), Vector3(1.0, 0.16, 0.03), Basis.IDENTITY, Vector2(k * 0.4, sg))
			s.g("deck").box(Vector3(sg * 0.50, 0.10 + k * 0.17, 0), Vector3(0.03, 0.16, 0.63), Basis(Vector3.UP, 0.0), Vector2(k * 0.3, sg))
		s.g("beam").box(Vector3(sg * 0.44, 0.27, 0.325), Vector3(0.09, 0.54, 0.025))
	s.g("deck").box(Vector3(0, 0.30 if open else 0.535, 0), Vector3(1.0, 0.03, 0.62), Basis.IDENTITY, Vector2(0.2, 0.7))
	if open:
		if not _mesh.has("stick"):
			var g := Geo.new()
			for i in 7:
				var o := Vector3.ZERO if i == 0 else Vector3(cos(i * PI / 3.0), sin(i * PI / 3.0), 0) * 0.052
				g.tube(o + Vector3(0, 0, -0.13), o + Vector3(0, 0, 0.13), 0.025, 0.025, 12, true)
			_mesh["stick"] = g.commit(null, Mats.std(Color(0.52, 0.045, 0.03), 0.6))
			var d := Geo.new()
			for z0: float in [-0.07, 0.07]:
				d.tube(Vector3(0, 0, z0 - 0.012), Vector3(0, 0, z0 + 0.012), 0.080, 0.080, 14)
			d.path(PackedVector3Array([Vector3(0, 0, 0.13), Vector3(0.01, 0.03, 0.19), Vector3(0.05, 0.05, 0.23), Vector3(0.08, 0.03, 0.27)]), 0.005, 5)
			_mesh["wrap"] = d.commit(null, Mats.std(Color(0.30, 0.26, 0.18), 0.8))
		var xs: Array[Transform3D] = []
		for i in 5:
			for j in 2:
				xs.append(at * Transform3D(Basis(Vector3.UP, 0.08 * sin(i * 3.0 + j)), Vector3(-0.36 + i * 0.18, 0.40 + 0.02 * sin(i * 5.0), -0.14 + j * 0.28)))
		YardKit.multi(n, "Sticks", _mesh["stick"], null, xs)
		YardKit.multi(n, "Wraps", _mesh["wrap"], null, xs, PackedColorArray(), false)
	s.flush(n, at)
	var lb := HallKit.label(n, "DYNAMIT", at * Transform3D(Basis.IDENTITY, Vector3(0, 0.27, 0.318)), 0.20, Color(0.42, 0.05, 0.03))
	lb.outline_size = 0
	YardKit.box_body(n, at * Vector3(0, 0.28, 0), Vector3(1.0, 0.56, 0.62), yaw)
	Maps.solid(x, z, 0.5, 0.32, yaw, "low", Color(0.55, 0.15, 0.10))


## Turm aus Grubenholz vom Boden bis unter die Decke, mit Bühnen, Leiter und Laterne.
static func tower(n: Node3D, x: float, z: float, yaw: float, h: float, w: float = 1.15) -> void:
	var at := YardKit.at(x, Maps.height_at(x, z), z, yaw)
	var s := LandKit.Stack.new()
	var lv := int(maxf(round(h / 2.7), 2.0))
	var st := h / lv
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandKit.beam(s.g("post"), Vector3(sx * w, -0.3, sz * w), Vector3(sx * w, h + 0.5, sz * w), 0.30)
	for l in range(1, lv + 1):
		var y := l * st
		for sg: float in [-1.0, 1.0]:
			LandKit.beam(s.g("post"), Vector3(-w - 0.35, y - 0.12, sg * w), Vector3(w + 0.35, y - 0.12, sg * w), 0.24)
			LandKit.beam(s.g("beam"), Vector3(sg * w, y - 0.36, -w - 0.3), Vector3(sg * w, y - 0.36, w + 0.3), 0.20)
			LandKit.beam(s.g("beam"), Vector3(-w, y - st + 0.15, sg * w), Vector3(w, y - 0.3, sg * w), 0.11)
			LandKit.beam(s.g("beam"), Vector3(sg * w, y - st + 0.15, w), Vector3(sg * w, y - 0.45, -w), 0.11)
		if l < lv:
			for i in 9:
				if l % 2 == 1 and i > 6:
					continue
				s.g("plank").box(Vector3(-w + 0.1 + i * w * 0.24, y + 0.03, 0), Vector3(w * 0.23, 0.05, w * 2.3), Basis.IDENTITY, Vector2(i * 0.37, l))
	for sx: float in [-0.24, 0.24]:  # Leiter
		LandKit.beam(s.g("beam"), Vector3(sx, 0.0, w + 0.42), Vector3(sx, st * 2.0 + 0.7, w + 0.20), 0.07)
	for i in int(st * 2.0 / 0.32):
		LandKit.beam(s.g("beam"), Vector3(-0.25, 0.3 + i * 0.32, w + 0.41 - i * 0.012), Vector3(0.25, 0.3 + i * 0.32, w + 0.41 - i * 0.012), 0.045)
	s.flush(n, at)
	YardKit.box_body(n, at * Vector3(0, 2.0, 0), Vector3(w * 2.0 + 0.3, 4.4, w * 2.0 + 0.3), yaw)
	Maps.solid(x, z, w + 0.2, w + 0.3, yaw, "cont", Color(0.50, 0.36, 0.20))


## Abbaugerüst vor der Wand: lange Bühnen auf drei Höhen (Längsrichtung X, Wand bei -Z).
static func gallery(n: Node3D, x: float, z: float, yaw: float, l: float, levels: int) -> void:
	var at := YardKit.at(x, Maps.height_at(x, z), z, yaw)
	var s := LandKit.Stack.new()
	var bays := int(round(l / 2.4))
	var st := 2.5
	for i in bays + 1:
		var px := -l * 0.5 + l * i / bays
		for sz: float in [-0.7, 0.7]:
			LandKit.beam(s.g("post"), Vector3(px, -0.4, sz), Vector3(px + 0.05 * sin(i * 5.0), levels * st + 0.9, sz), 0.19)
		for k in range(1, levels + 1):
			LandKit.beam(s.g("beam"), Vector3(px, k * st - 0.10, -1.5), Vector3(px, k * st - 0.10, 0.95), 0.15)
			if i < bays and (i + k) % 2 == 0:
				LandKit.beam(s.g("beam"), Vector3(px, (k - 1) * st + 0.1, 0.72), Vector3(px + l / bays, k * st - 0.1, 0.72), 0.09)
	for k in range(1, levels + 1):
		for j in 7:
			s.g("deck").box(Vector3(0.05 * sin(j * 4.0 + k), k * st + 0.02, -1.35 + j * 0.31), Vector3(l + 0.35, 0.05, 0.28), Basis.IDENTITY, Vector2(j * 0.7, j * 0.31))
		LandKit.beam(s.g("beam"), Vector3(-l * 0.5, k * st + 0.95, 0.72), Vector3(l * 0.5, k * st + 0.95, 0.72), 0.08)
		var lx := l * (0.30 if k % 2 == 0 else -0.30)
		for sx: float in [-0.22, 0.22]:
			LandKit.beam(s.g("beam"), Vector3(lx + sx, (k - 1) * st, 1.35), Vector3(lx + sx, k * st + 0.8, 0.84), 0.06)
		for i in 9:
			LandKit.beam(s.g("beam"), Vector3(lx - 0.24, (k - 1) * st + 0.25 + i * 0.3, 1.31 - i * 0.046), Vector3(lx + 0.24, (k - 1) * st + 0.25 + i * 0.3, 1.31 - i * 0.046), 0.04)
	s.flush(n, at)
	YardKit.box_body(n, at * Vector3(0, 1.8, 0.1), Vector3(l + 0.4, 4.0, 2.0), yaw)
	Maps.solid(x, z, l * 0.5 + 0.2, 1.1, yaw, "cont", Color(0.50, 0.36, 0.20))


## Verladeschütte: Bunker aus Bohlen, aus dessen Rinne ständig Goldklumpen auf die Halde fallen (Öffnung Richtung +Z).
static func hopper(n: Node3D, at: Transform3D, drop: float) -> void:
	var s := LandKit.Stack.new()
	for sg: float in [-1.0, 1.0]:
		for k in 7:  # Seitenwände, unten schmal
			var y := 0.3 + k * 0.28
			var w := 0.75 + k * 0.13
			s.g("deck").box(Vector3(sg * w, y, -1.0), Vector3(0.06, 0.30, 2.0), Basis(Vector3.BACK, -sg * 0.42), Vector2(k * 0.4, k * 0.31))
			if sg > 0.0:
				s.g("deck").box(Vector3(0, y, 0.0), Vector3(w * 2.0, 0.27, 0.06), Basis.IDENTITY, Vector2(k * 0.3, k * 0.31))
		LandKit.beam(s.g("post"), Vector3(sg * 1.75, 2.3, -1.6), Vector3(sg * 1.75, 2.3, 0.35), 0.20)
		LandKit.beam(s.g("post"), Vector3(sg * 1.45, -0.6, -1.9), Vector3(sg * 1.75, 2.3, 0.2), 0.18)
		LandKit.beam(s.g("beam"), Vector3(sg * 0.42, 0.32, -0.3), Vector3(sg * 0.42, -0.42, 1.55), 0.06, 0.34)
	LandKit.beam(s.g("post"), Vector3(-2.0, 2.45, 0.22), Vector3(2.0, 2.45, 0.22), 0.22)
	s.g("rust").quad(Vector3(-0.40, 0.20, -0.3), Vector3(0.40, 0.20, -0.3), Vector3(0.40, -0.54, 1.55), Vector3(-0.40, -0.54, 1.55), Vector3(0, 1.0, 0.4).normalized())
	s.flush(n, at)
	var h := Node3D.new()
	h.transform = at
	n.add_child(h)
	cover(h, func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * 2.6, 2.15 + 0.35 * sin(u * PI) * sin(v * PI), -1.9 + v * 1.8), 120, 0.12, 0.30, 3)
	cover(h, func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * 0.74, 0.30 - 0.74 * v, -0.3 + v * 1.80), 45, 0.10, 0.20, 4, 6, 8)
	# fallende Klumpen
	var p := GPUParticles3D.new()
	p.amount = 46
	p.lifetime = sqrt(2.0 * drop / 9.8) + 0.16
	p.position = Vector3(0, -0.50, 1.55)
	p.visibility_aabb = AABB(Vector3(-2, -drop - 1.0, -1.5), Vector3(4, drop + 2.0, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.30, 0.04, 0.05)
	pm.direction = Vector3(0, -0.4, 1)
	pm.spread = 9.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, -9.8, 0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.particle_flag_rotate_y = true
	pm.scale_min = 0.09
	pm.scale_max = 0.22
	p.process_material = pm
	p.draw_pass_1 = nugget(2)
	p.set_meta("dynamic_gi", true)
	h.add_child(p)
	var dust := Fx.plume(10, 1.8, 0.5, 1.6, [[0.0, Color(0.85, 0.66, 0.38, 0.0)], [0.25, Color(0.85, 0.66, 0.38, 0.13)], [1.0, Color(0.9, 0.75, 0.5, 0.0)]], 0.5)
	dust.position = Vector3(0, -0.5 - drop, 2.0)
	h.add_child(dust)


## Lose Goldklumpen, die man anschubsen kann.
static func loose(n: Node3D, x: float, z: float, s: float) -> void:
	var sh := SphereShape3D.new()
	sh.radius = s * 0.40
	var rb := YardKit.loose(n, Vector3(x, Maps.height_at(x, z) + s * 0.02, z), x * 3.0, 14.0 * s, sh, s * 0.40)
	YardKit.inst(rb, nugget(int(absf(x + z))), Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(0, s * 0.38, 0)))


## Goldglitzern: kleine Lichtblitze, die kurz aufleuchten. box = halbe Ausdehnung
static func glints(n: Node3D, at: Vector3, box: Vector3, amount: int) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.5
	p.randomness = 1.0
	p.position = at
	p.visibility_aabb = AABB(-box - Vector3.ONE, box * 2.0 + Vector3.ONE * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_max = 0.0
	pm.scale_min = 0.05
	pm.scale_max = 0.17
	pm.scale_curve = Fx.curve([Vector2(0, 0), Vector2(0.42, 0.0), Vector2(0.5, 1.0), Vector2(0.58, 0.0), Vector2(1, 0)])
	p.process_material = pm
	if not _mesh.has("glint"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.albedo_texture = Fx.dot_tex()
		m.albedo_color = Color(7.0, 5.0, 2.0)
		var q := QuadMesh.new()
		q.material = m
		_mesh["glint"] = q
	p.draw_pass_1 = _mesh["glint"]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(p)
