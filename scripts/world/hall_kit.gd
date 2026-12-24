class_name HallKit
extends RefCounted
## Baukasten für die Lagerhalle: Regale mit Durchfahrt, Förderstrecken, Stapler, Rolltore, Auflieger, Lampen, Rollwagen.

static var _mesh: Dictionary = {}

const STEEL := Color(0.56, 0.58, 0.60)
const BLUE := Color(0.03, 0.12, 0.30)
const YELLOW := Color(0.75, 0.50, 0.03)


static func paint_mesh(parent: Node3D, g: Geo, c: Color, rust: float = 0.15, xf := Transform3D.IDENTITY, dirt: float = 0.5, shadow: bool = true) -> MeshInstance3D:
	return YardKit.paint(YardKit.inst(parent, g.commit(null, YardKit.painted()), xf, null, shadow), c, rust, -1, Color.WHITE, xf.origin.x * 0.37 + c.r * 9.0, dirt)


## Weiße Sandwichpaneele (Farbe entsättigt, Struktur aus demselben Fotoscan).
static func panel(scale: float, tint: Color, normal: float = 0.8) -> StandardMaterial3D:
	var k := "panel%s%s%s" % [scale, tint, normal]
	if not _mesh.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/t/boxw/c.jpg")
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = YardKit.tex("boxp", "n")
		m.normal_scale = normal
		m.roughness = 0.5
		m.uv1_scale = Vector3(scale, scale, scale)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mesh[k] = m
	return _mesh[k]


static func label(parent: Node3D, text: String, xf: Transform3D, h: float, c := Color(0.08, 0.08, 0.09), lit: bool = true) -> Label3D:
	var lb := Label3D.new()
	lb.text = text
	lb.font = UiKit.font(true)
	lb.font_size = 220
	lb.pixel_size = h / 220.0 * 1.25
	lb.modulate = c
	lb.outline_size = 0
	lb.shaded = lit
	lb.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	lb.transform = xf
	lb.visibility_range_end = 90.0
	parent.add_child(lb)
	return lb


# --- Regale ----------------------------------------------------------------------------

## Palettenregal entlang lokal Z, Mitte im Ursprung. tunnels = Felder ohne die unteren Ebenen (Durchfahrt 3,9 m).
static func rack(parent: Node3D, pos: Vector2, yaw: float, bays: int, levels: PackedFloat32Array, top: float, tunnels: Array) -> Node3D:
	var bay := 2.75
	var n := Node3D.new()
	n.transform = YardKit.at(pos.x, 0, pos.y, yaw)
	parent.add_child(n)
	var l := bays * bay
	YardKit.rack_frame(n, 0.0, -l * 0.5, bays, bay, levels, top, tunnels)
	var b := Basis(Vector3.UP, yaw)
	var run := 0
	for k in bays + 1:
		var open: bool = k < bays and tunnels.has(k)
		if k == bays or open:
			if run > 0:
				var zc := -l * 0.5 + (k - run * 0.5) * bay
				var hz := run * bay * 0.5 + 0.08
				YardKit.box_body(n, Vector3(0, top * 0.5, zc), Vector3(2.44, top, hz * 2.0))
				var o := b * Vector3(0, 0, zc)
				Maps.solid(pos.x + o.x, pos.y + o.z, 1.25, hz, yaw, "rack", Color(0.78, 0.40, 0.12))
			run = 0
		else:
			run += 1
		if open:
			var zt := -l * 0.5 + (k + 0.5) * bay
			YardKit.box_body(n, Vector3(0, (top + 3.95) * 0.5, zt), Vector3(2.44, top - 3.95, bay))
			# Anfahrschutz und Warnbalken über der Durchfahrt
			var g := Geo.new()
			g.rust = 0.3
			for s: float in [-1.0, 1.0]:
				for e: float in [-1.0, 1.0]:
					g.box(Vector3(e * 1.3, 0.55, zt + s * (bay * 0.5 + 0.02)), Vector3(0.16, 1.1, 0.16))
				g.box(Vector3(s * 1.22, 3.84, zt), Vector3(0.05, 0.2, bay - 0.1))
			paint_mesh(n, g, YELLOW, 0.3)
			for s: float in [-1.0, 1.0]:
				label(n, "MAX 3,8 m", Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * 1.25, 3.84, zt)), 0.13)
	return n


## Alle Regale bestücken. list = [[Knoten, Felder, Durchfahrten], ...]
static func stock(list: Array, levels: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var dens: float = [0.6, 0.75, 0.86, 0.9][clampi(Settings.lvl("detail"), 0, 3)]
	for r: Array in list:
		var n: Node3D = r[0]
		var bays: int = r[1]
		var pal: Array[Transform3D] = []
		var boxes: Array[Transform3D] = []
		var cols := PackedColorArray()
		for side: float in [-1.0, 1.0]:
			for li in levels.size():
				for b in bays:
					if (r[2] as Array).has(b) and levels[li] < 4.0:
						continue
					for slot in 2:
						if rng.randf() > dens:
							continue
						var p := Vector3(side * 0.6, levels[li], -bays * 1.375 + (b + 0.5) * 2.75 + (slot - 0.5) * 1.3)
						Yard._pallet_load(n, p, rng.randf_range(-0.04, 0.04), rng, pal, boxes, cols, li <= 1 and Settings.lvl("detail") >= 1, 1.5)
		Yard._flush_pallets(n, pal, boxes, cols)


# --- Förderstrecke ------------------------------------------------------------------------

## Mittellinie einer Förderstrecke in 25-cm-Schritten.
class Line:
	var pts := PackedVector3Array()
	const STEP := 0.25

	func start(p: Vector3) -> Line:
		pts.append(p)
		return self

	func to(p: Vector3) -> Line:
		var a := pts[pts.size() - 1]
		var n := maxi(1, int(round(a.distance_to(p) / STEP)))
		for i in range(1, n + 1):
			var f := float(i) / n
			var q := a.lerp(p, f)
			if absf(p.y - a.y) > 0.01:
				q.y = lerpf(a.y, p.y, smoothstep(0.0, 1.0, f) * 0.35 + f * 0.65)
			pts.append(q)
		return self

	## Bogen um (cx, cz) von a0 nach a1 (Grad, 0 = +X, 90 = +Z), Höhe läuft gleichmäßig auf y1.
	func arc(cx: float, cz: float, r: float, a0: float, a1: float, y1: float) -> Line:
		var y0 := pts[pts.size() - 1].y
		var n := maxi(2, int(round(deg_to_rad(absf(a1 - a0)) * r / STEP)))
		for i in range(1, n + 1):
			var f := float(i) / n
			var a := deg_to_rad(lerpf(a0, a1, f))
			pts.append(Vector3(cx + cos(a) * r, lerpf(y0, y1, f), cz + sin(a) * r))
		return self


## Sichtbare Förderstrecke: Wangen, Rollen, Ständer bzw. Abhängung. spiral = [Startindex, Endindex] ohne Ständer.
static func conveyor(parent: Node3D, ln: Line, w: float, roof: float, spiral: Vector2i) -> void:
	var g := Geo.new()   # Wangen (lackiert)
	var s := Geo.new()   # Ständer, Abhängung (verzinkt)
	var under := Geo.new()
	var rollers: Array[Transform3D] = []
	var slats: Array[Transform3D] = []
	var p := ln.pts
	var right := func(i: int) -> Vector3:
		var d := p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]
		return Vector3(-d.z, 0, d.x).normalized()
	var hw := w * 0.5
	var u := 0.0
	var last_leg := -99.0
	for i in p.size() - 1:
		var a := p[i]
		var b := p[i + 1]
		var ra: Vector3 = right.call(i)
		var rb: Vector3 = right.call(i + 1)
		var l := a.distance_to(b)
		var in_sp := i >= spiral.x and i < spiral.y
		for sd: float in [-1.0, 1.0]:
			var oa := a + ra * sd * (hw + 0.04)
			var ob := b + rb * sd * (hw + 0.04)
			var ia := a + ra * sd * hw
			var ib := b + rb * sd * hw
			var up := Vector3(0, 0.07, 0)
			var dn := Vector3(0, -0.15, 0)
			var n := (ra * sd).normalized()
			g.quad(oa + dn, ob + dn, ob + up, oa + up, n, Vector2(u, 0), Vector2(u + l, 0.22))
			g.quad(ia + dn, ib + dn, ib + up, ia + up, -n, Vector2(u, 0), Vector2(u + l, 0.22))
			g.quad(ia + up, ib + up, ob + up, oa + up, Vector3.UP, Vector2(u, 0), Vector2(u + l, 0.04))
			g.quad(ia + dn, ib + dn, ob + dn, oa + dn, Vector3.DOWN, Vector2(u, 0), Vector2(u + l, 0.04))
			if not in_sp and a.y > 2.4:  # Seitenführung hoch oben
				s.tube(oa + Vector3(0, 0.36, 0), ob + Vector3(0, 0.36, 0), 0.016, 0.016, 5)
				if i % 6 == 0:
					s.tube(oa, oa + Vector3(0, 0.36, 0), 0.014, 0.014, 5)
		if a.y > 2.4 or in_sp:
			under.quad(a - ra * hw + Vector3(0, -0.13, 0), a + ra * hw + Vector3(0, -0.13, 0), b + rb * hw + Vector3(0, -0.13, 0), b - rb * hw + Vector3(0, -0.13, 0), Vector3.DOWN, Vector2(0, u), Vector2(w, u + l))
		var cnt := 2
		for k in cnt:
			var f := (k + 0.5) / cnt
			var q := a.lerp(b, f)
			var x := ra.lerp(rb, f).normalized()
			var z := (b - a).normalized()
			var bs := Basis(x, z.cross(x), z)
			if in_sp:
				slats.append(Transform3D(bs, q + Vector3(0, 0.02, 0)))
			else:
				rollers.append(Transform3D(bs, q))
		if not in_sp and u - last_leg > 2.4:
			last_leg = u
			if a.y < 3.0:
				for sd: float in [-1.0, 1.0]:
					var f := a + ra * sd * (hw + 0.02)
					s.box(Vector3(f.x, (a.y - 0.1) * 0.5, f.z), Vector3(0.05, a.y - 0.1, 0.05))
					s.box(Vector3(f.x, 0.008, f.z), Vector3(0.14, 0.016, 0.14))
				s.tube(a + ra * hw + Vector3(0, -a.y + 0.25, 0), a - ra * hw + Vector3(0, -a.y + 0.25, 0), 0.02, 0.02, 5)
			else:
				for sd: float in [-1.0, 1.0]:
					var f := a + ra * sd * (hw + 0.06)
					s.tube(f + Vector3(0, -0.2, 0), Vector3(f.x, roof, f.z), 0.012, 0.012, 5)
				s.box(a + Vector3(0, -0.2, 0), Vector3(0.05, 0.05, w + 0.3), Basis(ra.cross(Vector3.UP), Vector3.UP, ra))
		u += l
	paint_mesh(parent, g, Color(0.05, 0.16, 0.34), 0.12)
	YardKit.inst(parent, s.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	YardKit.inst(parent, under.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	var cy := CylinderMesh.new()
	cy.top_radius = 0.028
	cy.bottom_radius = 0.028
	cy.height = 1.0
	cy.radial_segments = 8
	cy.rings = 1
	var turn := Basis(Vector3.BACK, PI * 0.5) * Basis.from_scale(Vector3(1, w - 0.02, 1))
	for i in rollers.size():
		rollers[i] = rollers[i] * Transform3D(turn, Vector3.ZERO)
	YardKit.multi(parent, "Rollers", cy, YardKit.galv(), rollers, PackedColorArray(), false, 0.0)
	var sl := BoxMesh.new()
	sl.size = Vector3(w - 0.02, 0.02, 0.115)
	YardKit.multi(parent, "Slats", sl, Mats.std(Color(0.10, 0.11, 0.12), 0.45), slats, PackedColorArray(), true)


# --- Stapler ------------------------------------------------------------------------------

## Gabelstapler (vorn = -Z). lift = Gabelhöhe.
static func forklift(parent: Node3D, xf: Transform3D, c: Color, lift: float = 0.12) -> Node3D:
	var n := Node3D.new()
	n.transform = xf
	parent.add_child(n)
	var body := Geo.new()
	body.rust = 0.05
	# Gegengewicht und Rahmen als Seitenprofil (x = nach hinten, y = Höhe)
	body.prism(Geo.rounded(PackedVector2Array([Vector2(0.35, 0.22), Vector2(1.18, 0.30), Vector2(1.30, 0.55), Vector2(1.27, 1.02), Vector2(1.05, 1.16), Vector2(0.30, 1.12), Vector2(0.22, 0.75)]), 0.14), 1.08)
	body.prism(Geo.rounded(PackedVector2Array([Vector2(-0.72, 0.24), Vector2(0.45, 0.24), Vector2(0.45, 0.62), Vector2(-0.10, 0.60), Vector2(-0.18, 0.44), Vector2(-0.52, 0.44), Vector2(-0.60, 0.92), Vector2(-0.72, 0.92)]), 0.05), 1.0)
	for sx: float in [-1.0, 1.0]:  # Kotflügel vorn
		body.prism(Geo.rounded(PackedVector2Array([Vector2(-0.98, 0.52), Vector2(-0.88, 0.74), Vector2(-0.40, 0.74), Vector2(-0.24, 0.52), Vector2(-0.30, 0.48), Vector2(-0.44, 0.68), Vector2(-0.84, 0.68), Vector2(-0.93, 0.50)]), 0.04), 0.26, sx * 0.50)
	paint_mesh(n, body, c, 0.12, Transform3D.IDENTITY, 0.7)
	var dk := Geo.new()
	dk.box(Vector3(0, 0.33, 1.16), Vector3(0.7, 0.16, 0.30))
	# Fahrerschutzdach
	var posts: Array = [[-0.46, -0.60, 0.92, -0.42, 2.06], [-0.46, 0.98, 1.10, 0.62, 2.10]]
	for q: Array in posts:
		for sx: float in [-1.0, 1.0]:
			dk.tube(Vector3(sx * float(q[0]), q[2], q[1]), Vector3(sx * float(q[0]), q[4], q[3]), 0.032, 0.032, 8)
	for sx: float in [-0.46, 0.46]:
		dk.tube(Vector3(sx, 2.06, -0.48), Vector3(sx, 2.10, 0.66), 0.035, 0.035, 8)
	for i in 9:
		dk.box(Vector3(0, 2.08, -0.46 + i * 0.135), Vector3(0.92, 0.035, 0.028))
	# Hubgerüst
	for sx: float in [-1.0, 1.0]:
		dk.box(Vector3(sx * 0.36, 1.12, -0.98), Vector3(0.055, 2.12, 0.11))
		dk.box(Vector3(sx * 0.29, 1.14 + lift * 0.4, -1.0), Vector3(0.05, 2.06, 0.09))
		dk.box(Vector3(sx * 0.22, 0.34 + lift, -1.10), Vector3(0.05, 0.5, 0.05))
	for y: float in [0.12, 1.05, 2.16]:
		dk.box(Vector3(0, y, -0.98), Vector3(0.76, 0.07, 0.07))
	for y: float in [0.14, 0.52]:
		dk.box(Vector3(0, y + lift, -1.12), Vector3(1.0, 0.09, 0.045))
	for i in 7:  # Lastschutzgitter
		dk.box(Vector3(-0.45 + i * 0.15, 0.86 + lift, -1.12), Vector3(0.022, 0.64, 0.022))
	dk.box(Vector3(0, 1.18 + lift, -1.12), Vector3(0.94, 0.03, 0.03))
	for sx: float in [-0.12, 0.12]:
		dk.tube(Vector3(sx, 0.55 + lift, -1.02), Vector3(sx, 2.12, -1.02), 0.012, 0.012, 5)
	# Sitz, Lenkrad, Hebel
	dk.prism(Geo.rounded(PackedVector2Array([Vector2(0.02, 1.12), Vector2(0.50, 1.10), Vector2(0.56, 1.24), Vector2(0.66, 1.68), Vector2(0.55, 1.70), Vector2(0.44, 1.30), Vector2(0.04, 1.26)]), 0.05), 0.48)
	dk.tube(Vector3(0, 0.90, -0.62), Vector3(0, 1.20, -0.36), 0.03, 0.03, 8)
	var wb := Basis(Vector3.RIGHT, 0.7)
	for i in 14:
		var a0 := TAU * i / 14.0
		var a1 := TAU * (i + 1) / 14.0
		dk.tube(Vector3(0, 1.21, -0.35) + wb * Vector3(cos(a0) * 0.16, 0, sin(a0) * 0.16), Vector3(0, 1.21, -0.35) + wb * Vector3(cos(a1) * 0.16, 0, sin(a1) * 0.16), 0.014, 0.014, 5)
	for i in 3:
		dk.tube(Vector3(0.20 + i * 0.06, 0.92, -0.62), Vector3(0.20 + i * 0.06, 1.12, -0.55), 0.008, 0.012, 5)
	YardKit.inst(n, dk.commit(null, Mats.std(Color(0.03, 0.031, 0.034), 0.5)), Transform3D.IDENTITY)
	var fk := Geo.new()
	for sx: float in [-0.26, 0.26]:
		fk.prism(PackedVector2Array([Vector2(-1.14, lift + 0.62), Vector2(-1.18, lift + 0.62), Vector2(-1.18, lift - 0.02), Vector2(-2.28, lift - 0.055), Vector2(-2.28, lift - 0.065), Vector2(-1.14, lift - 0.07)]), 0.11, sx)
	YardKit.inst(n, fk.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	# Räder
	var ty := Geo.new()
	var rim := Geo.new()
	for q: Array in [[-0.62, 0.32, 0.50, 0.24], [0.82, 0.25, 0.47, 0.18]]:
		for sx: float in [-1.0, 1.0]:
			var r: float = q[1]
			var hw: float = float(q[3]) * 0.5
			var b := Basis(Vector3.BACK, -PI * 0.5 * sx)
			var o := Vector3(sx * float(q[2]), r, q[0])
			ty.lathe(PackedVector2Array([Vector2(r * 0.6, -hw), Vector2(r * 0.94, -hw), Vector2(r, -hw * 0.8), Vector2(r, hw * 0.8), Vector2(r * 0.94, hw), Vector2(r * 0.6, hw)]), 28, o, false, false, Vector4(-1, 0, 0, 0), b)
			rim.lathe(PackedVector2Array([Vector2(r * 0.6, hw * 0.96), Vector2(r * 0.52, hw * 0.55), Vector2(r * 0.24, hw * 0.5), Vector2(r * 0.22, hw * 0.9), Vector2(0.0, hw * 0.92)]), 24, o, false, false, Vector4(-1, 0, 0, 0), b)
	YardKit.inst(n, ty.commit(null, Mats.rubber()), Transform3D.IDENTITY)
	YardKit.inst(n, rim.commit(null, Mats.std(Color(0.62, 0.60, 0.55), 0.5)), Transform3D.IDENTITY)
	Props.add(n, "prop", Transform3D(Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * 0.62), Vector3(0.24, 1.30, 0.98)), "", true)
	# Lampen
	var lm := Geo.new()
	for sx: float in [-0.44, 0.44]:
		lm.tube(Vector3(sx, 1.98, -0.52), Vector3(sx, 1.98, -0.56), 0.055, 0.055, 14, true)
	YardKit.inst(n, lm.commit(null, YardKit.glow(Color(1.0, 0.96, 0.88), 4.0)), Transform3D.IDENTITY, null, false)
	var be := Geo.new()
	be.tube(Vector3(0.3, 2.10, 0.5), Vector3(0.3, 2.22, 0.5), 0.05, 0.045, 14, true)
	YardKit.inst(n, be.commit(null, YardKit.glow(Color(1.0, 0.42, 0.03), 2.4)), Transform3D.IDENTITY, null, false)
	return n


# --- Fahrerlose Transportroboter --------------------------------------------------------------

static func agv_model(n: Node3D, led: StandardMaterial3D) -> void:
	var g := Geo.new()
	g.prism(Geo.rounded(PackedVector2Array([Vector2(-0.72, 0.07), Vector2(0.72, 0.07), Vector2(0.76, 0.16), Vector2(0.70, 0.31), Vector2(-0.70, 0.31), Vector2(-0.76, 0.16)]), 0.05), 0.92)
	paint_mesh(n, g, Color(0.72, 0.73, 0.72), 0.03, Transform3D.IDENTITY, 0.5)
	var d := Geo.new()
	d.prism(Geo.rounded(PackedVector2Array([Vector2(-0.80, 0.05), Vector2(0.80, 0.05), Vector2(0.80, 0.13), Vector2(-0.80, 0.13)]), 0.03), 0.98)
	d.box(Vector3(0, 0.335, 0), Vector3(0.78, 0.05, 1.1))
	for sx: float in [-1.0, 1.0]:
		d.tube(Vector3(sx * 0.36, 0.31, sx * -0.60), Vector3(sx * 0.36, 0.38, sx * -0.60), 0.06, 0.055, 16, true)
	YardKit.inst(n, d.commit(null, Mats.std(Color(0.035, 0.036, 0.04), 0.5)), Transform3D.IDENTITY)
	var l := Geo.new()
	for sx: float in [-1.0, 1.0]:
		l.box(Vector3(sx * 0.462, 0.21, 0), Vector3(0.008, 0.03, 1.2))
		l.box(Vector3(0, 0.21, sx * 0.752), Vector3(0.7, 0.03, 0.012), Basis(Vector3.RIGHT, 0.0))
	YardKit.inst(n, l.commit(null, led), Transform3D.IDENTITY, null, false)


# --- Rolltor, Verladetor, Auflieger ----------------------------------------------------------------

## Sektionaltor in der Wand (lokal +Z zeigt in die Halle). up = 0 zu .. 1 offen.
static func dock_door(parent: Node3D, xf: Transform3D, w: float, h: float, up: float, num: int) -> void:
	var n := Node3D.new()
	n.transform = xf
	parent.add_child(n)
	if up < 0.95:
		var p := Geo.new()
		var win := Geo.new()
		var rows := 6
		var sh := h / rows
		for i in rows:
			var y := up * h + i * sh
			if y + sh > h + 0.01:
				break
			p.box(Vector3(0, y + sh * 0.5, 0.02), Vector3(w, sh - 0.012, 0.045))
			p.box(Vector3(0, y + sh * 0.5, 0.045), Vector3(w - 0.1, sh - 0.12, 0.012))
			if i == 3:
				for k in 3:
					win.box(Vector3((k - 1) * w * 0.3, y + sh * 0.5, 0.054), Vector3(w * 0.22, sh * 0.42, 0.006))
		paint_mesh(n, p, Color(0.60, 0.62, 0.63), 0.12, Transform3D.IDENTITY, 0.9)
		YardKit.inst(n, win.commit(null, YardKit.glow(Color(0.85, 0.92, 1.0), 1.6)), Transform3D.IDENTITY, null, false)
	var f := Geo.new()
	for sx: float in [-1.0, 1.0]:  # Laufschienen, Torsionswelle
		f.box(Vector3(sx * (w * 0.5 + 0.06), h * 0.5, 0.07), Vector3(0.09, h, 0.1))
		f.tube(Vector3(sx * (w * 0.5 + 0.06), h, 0.09), Vector3(sx * (w * 0.5 + 0.06), h + 0.55, 0.45), 0.025, 0.025, 6)
		f.tube(Vector3(sx * (w * 0.5 + 0.06), h + 0.55, 0.45), Vector3(sx * (w * 0.5 + 0.06), h + 0.75, 2.6), 0.025, 0.025, 6)
	f.tube(Vector3(-w * 0.5 - 0.2, h + 0.35, 0.22), Vector3(w * 0.5 + 0.2, h + 0.35, 0.22), 0.045, 0.045, 10)
	f.box(Vector3(w * 0.5 + 0.35, h + 0.35, 0.24), Vector3(0.3, 0.3, 0.3))
	YardKit.inst(n, f.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	if up > 0.5:  # aufgerollte Sektionen unter der Decke
		var r := Geo.new()
		for i in 5:
			r.box(Vector3(0, h + 0.56 + i * 0.045, 0.62 + i * 0.42), Vector3(w, 0.045, 0.41), Basis(Vector3.RIGHT, -0.1))
		paint_mesh(n, r, Color(0.60, 0.62, 0.63), 0.12, Transform3D.IDENTITY, 0.9)
	var gd := Geo.new()  # Poller
	gd.rust = 0.4
	for sx: float in [-1.0, 1.0]:
		gd.tube(Vector3(sx * (w * 0.5 + 0.42), 0, 0.5), Vector3(sx * (w * 0.5 + 0.42), 1.05, 0.5), 0.09, 0.09, 16, true)
	paint_mesh(n, gd, YELLOW, 0.4)
	# Nummernschild, Ampel
	var pl := Geo.new()
	pl.box(Vector3(0, h + 1.25, 0.03), Vector3(1.3, 1.0, 0.05))
	paint_mesh(n, pl, Color(0.03, 0.10, 0.26), 0.05, Transform3D.IDENTITY, 0.3)
	label(n, str(num), Transform3D(Basis.IDENTITY, Vector3(0, h + 1.25, 0.065)), 0.72, Color(0.9, 0.9, 0.88))
	var bx := Geo.new()
	bx.box(Vector3(-w * 0.5 - 0.55, 2.2, 0.08), Vector3(0.2, 0.46, 0.12))
	bx.box(Vector3(w * 0.5 + 0.6, 1.45, 0.07), Vector3(0.26, 0.4, 0.12))
	YardKit.inst(n, bx.commit(null, Mats.std(Color(0.04, 0.04, 0.045), 0.5)), Transform3D.IDENTITY)
	var am := Geo.new()
	var green := up > 0.5
	am.tube(Vector3(-w * 0.5 - 0.55, 2.1 if green else 2.31, 0.14), Vector3(-w * 0.5 - 0.55, 2.1 if green else 2.31, 0.155), 0.068, 0.068, 18, true)
	YardKit.inst(n, am.commit(null, YardKit.glow(Color(0.06, 1.0, 0.25) if green else Color(1.0, 0.07, 0.03), 5.0)), Transform3D.IDENTITY, null, false)


## Offener Auflieger hinter einem Verladetor: befahrbar, Boden auf Hallenhöhe. Länge l nach lokal -Z.
static func trailer_box(parent: Node3D, xf: Transform3D, l: float, w: float, h: float) -> void:
	var n := Node3D.new()
	n.transform = xf
	parent.add_child(n)
	var fl := Geo.new()
	fl.box(Vector3(0, -0.03, -l * 0.5 - 0.4), Vector3(w, 0.06, l), Basis(Vector3.UP, 0))
	YardKit.inst(n, fl.commit(null, Mats.photo("wood", Color(0.42, 0.33, 0.26), 0.5, false, 0.0, 0.8)), Transform3D.IDENTITY)
	var pl := Geo.new()  # Überladebrücke
	pl.box(Vector3(0, -0.012, -0.25), Vector3(w - 0.4, 0.03, 1.5))
	YardKit.inst(n, pl.commit(null, YardKit.pbr("mpl", 0.9, Color(0.6, 0.6, 0.6), 0, 0.85, 0.7)), Transform3D.IDENTITY)
	var wl := Geo.new()
	for sx: float in [-1.0, 1.0]:
		wl.box(Vector3(sx * (w * 0.5 + 0.03), h * 0.5, -l * 0.5 - 0.4), Vector3(0.06, h, l))
		for i in 9:
			wl.box(Vector3(sx * (w * 0.5 - 0.012), h * 0.5, -0.8 - i * l / 9.0), Vector3(0.03, h, 0.07))
		wl.box(Vector3(sx * (w * 0.5 - 0.02), 0.35, -l * 0.5 - 0.4), Vector3(0.03, 0.1, l))
	wl.box(Vector3(0, h + 0.03, -l * 0.5 - 0.4), Vector3(w + 0.12, 0.06, l))
	wl.box(Vector3(0, h * 0.5, -l - 0.4), Vector3(w + 0.12, h, 0.08))
	paint_mesh(n, wl, Color(0.66, 0.67, 0.66), 0.05, Transform3D.IDENTITY, 0.8)
	var ds := Geo.new()  # Torabdichtung aus schwarzen Kissen
	for sx: float in [-1.0, 1.0]:
		ds.box(Vector3(sx * (w * 0.5 + 0.16), h * 0.5, -0.36), Vector3(0.42, h + 0.4, 0.55))
	ds.box(Vector3(0, h + 0.2, -0.36), Vector3(w + 0.7, 0.42, 0.55))
	YardKit.inst(n, ds.commit(null, Mats.rubber()), Transform3D.IDENTITY)
	var lt := Geo.new()
	for i in 3:
		lt.box(Vector3(0, h - 0.02, -2.2 - i * 3.2), Vector3(0.14, 0.02, 1.1))
	YardKit.inst(n, lt.commit(null, YardKit.glow(Color(0.95, 0.97, 1.0), 3.0)), Transform3D.IDENTITY, null, false)
	for sx: float in [-1.0, 1.0]:
		YardKit.box_body(n, Vector3(sx * (w * 0.5 + 0.1), h * 0.5, -l * 0.5 - 0.2), Vector3(0.24, h, l + 0.4))
	YardKit.box_body(n, Vector3(0, h * 0.5, -l - 0.4), Vector3(w, h, 0.2))
	YardKit.box_body(n, Vector3(0, h + 0.1, -l * 0.5 - 0.4), Vector3(w, 0.2, l))


# --- Lampen, Ventilator, Rollwagen ----------------------------------------------------------------------

static func highbay_mesh() -> ArrayMesh:
	if not _mesh.has("hb"):
		var g := Geo.new()
		g.box(Vector3(0, 0, 0), Vector3(1.5, 0.07, 0.34))
		for i in 9:
			g.box(Vector3(-0.66 + i * 0.165, 0.065, 0), Vector3(0.02, 0.07, 0.30))
		for sx: float in [-0.6, 0.6]:
			g.tube(Vector3(sx, 0.05, 0), Vector3(sx * 0.4, 1.5, 0), 0.006, 0.006, 4)
		var m := g.commit(null, Mats.std(Color(0.55, 0.56, 0.58), 0.45, 0.2))
		var e := Geo.new()
		for sz: float in [-0.08, 0.08]:
			e.box(Vector3(0, -0.038, sz), Vector3(1.4, 0.012, 0.11))
		e.commit(m, YardKit.glow(Color(0.93, 0.97, 1.0), 9.0))
		_mesh["hb"] = m
	return _mesh["hb"]


## Großer, langsam drehender Deckenventilator.
static func fan(parent: Node3D, pos: Vector3, r: float) -> void:
	var g := Geo.new()
	g.tube(Vector3(0, 0.15, 0), Vector3(0, 1.8, 0), 0.05, 0.05, 10)
	g.box(Vector3(0, 0.25, 0), Vector3(0.45, 0.3, 0.45))
	YardKit.inst(parent, g.commit(null, YardKit.galv()), Transform3D(Basis.IDENTITY, pos))
	var n := Node3D.new()
	n.position = pos
	n.set_script(load("res://scripts/world/spin.gd"))
	n.set("speed", Vector3(0, 2.3, 0))
	n.set_meta("dynamic_gi", true)
	parent.add_child(n)
	var b := Geo.new()
	b.tube(Vector3(0, -0.12, 0), Vector3(0, 0.1, 0), 0.34, 0.34, 24, true)
	for i in 6:
		var bs := Basis(Vector3.UP, TAU * i / 6.0)
		b.box(bs * Vector3(r * 0.5 + 0.2, 0, 0), Vector3(r - 0.3, 0.03, 0.2), bs * Basis(Vector3.RIGHT, 0.22))
		b.box(bs * Vector3(r + 0.07, 0.04, 0), Vector3(0.04, 0.16, 0.24), bs)
	YardKit.inst(n, b.commit(null, Mats.std(Color(0.62, 0.64, 0.66), 0.4, 0.3)), Transform3D.IDENTITY)


## Rollcontainer aus Drahtgitter (0,8 x 0,7 x 1,7 m).
static func cage_mesh() -> ArrayMesh:
	if not _mesh.has("cage"):
		var g := Geo.new()
		var w := 0.40
		var d := 0.35
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				g.tube(Vector3(sx * w, 0.15, sz * d), Vector3(sx * w, 1.68, sz * d), 0.014, 0.014, 6)
			for y: float in [0.2, 0.45, 0.7, 0.95, 1.2, 1.45, 1.66]:
				g.tube(Vector3(sx * w, y, -d), Vector3(sx * w, y, d), 0.0045, 0.0045, 4)
			for i in 6:
				g.tube(Vector3(sx * w, 0.18, -d + (i + 0.5) * d / 3.0), Vector3(sx * w, 1.66, -d + (i + 0.5) * d / 3.0), 0.0035, 0.0035, 4)
		for y: float in [0.2, 0.45, 0.7, 0.95, 1.2, 1.45, 1.66]:
			g.tube(Vector3(-w, y, -d), Vector3(w, y, -d), 0.0045, 0.0045, 4)
		for i in 7:
			g.tube(Vector3(-w + (i + 0.5) * w / 3.5, 0.18, -d), Vector3(-w + (i + 0.5) * w / 3.5, 1.66, -d), 0.0035, 0.0035, 4)
		g.box(Vector3(0, 0.16, 0), Vector3(w * 2, 0.03, d * 2))
		var m := g.commit(null, YardKit.galv())
		var t := Geo.new()
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				t.tube(Vector3(sx * 0.33 - 0.018, 0.06, sz * 0.27), Vector3(sx * 0.33 + 0.018, 0.06, sz * 0.27), 0.06, 0.06, 14, true)
		t.commit(m, Mats.rubber())
		_mesh["cage"] = m
	return _mesh["cage"]


## Streifenvorhang aus PVC (Breite w, Höhe h, hängt in der lokalen XY-Ebene), weicht dem Wagen aus.
static func curtain(parent: Node3D, xf: Transform3D, w: float, h: float) -> void:
	var g := Geo.new()
	var n := int(ceil(w / 0.17))
	for i in n:
		var x0 := -w * 0.5 + i * w / n
		var x1 := x0 + w / n * 1.18
		var z := 0.012 if i % 2 == 0 else -0.012
		for k in 8:
			var y0 := h * (1.0 - k / 8.0)
			var y1 := h * (1.0 - (k + 1) / 8.0) + (0.03 if k == 7 else 0.0)
			g.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3.BACK, Vector2(0, float(k) / 8.0), Vector2(1, float(k + 1) / 8.0),
				Vector2(float(i) / n, 0), Vector2(float(i) / n, 0))
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/curtain.gdshader")
	m.set_shader_parameter("height", h)
	var mi := YardKit.inst(parent, g.commit(null, m), xf, null, false)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.set_script(load("res://scripts/world/curtain.gd"))
	var bar := Geo.new()
	bar.box(Vector3(0, h + 0.05, 0), Vector3(w + 0.1, 0.12, 0.08))
	YardKit.inst(parent, bar.commit(null, YardKit.galv()), xf)
