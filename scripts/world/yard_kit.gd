class_name YardKit
extends RefCounted
## Bausteine des Industriehofs: Container mit echter Wellung, Tanks, Regale, Portalkran, Wasserturm, Rohre, Gerüst,
## Rampen, Masten. Alles in Metern, Vorderseite -Z bzw. entlang X wie beschrieben.

static var _mat: Dictionary = {}
static var _mesh: Dictionary = {}


static func clear_cache() -> void:
	_mat.clear()
	_mesh.clear()


# --- Materialien ---------------------------------------------------------------

static func tex(key: String, map: String) -> Texture2D:
	return load("res://assets/t/%s/%s.jpg" % [key, map])


## Fotografisches PBR-Material (Farbe, Normalmap, AO/Rauheit/Metall) mit scale Kacheln pro Meter.
static func pbr(key: String, scale: float, tint := Color.WHITE, tri: int = 0, rough: float = 1.0, metal: float = 1.0) -> ORMMaterial3D:
	var k := "%s|%s|%s|%d|%s|%s" % [key, scale, tint, tri, rough, metal]
	if _mat.has(k):
		return _mat[k]
	var m := ORMMaterial3D.new()
	m.albedo_texture = tex(key, "c")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = tex(key, "n")
	m.orm_texture = tex(key, "r")
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = Vector3(scale, scale, scale)
	m.uv1_triplanar = tri > 0
	m.uv1_world_triplanar = tri == 2
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat[k] = m
	return m


static func painted(seams: bool = false, rough: float = 0.42) -> ShaderMaterial:
	var k := "painted%s%s" % [seams, rough]
	if not _mat.has(k):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/painted_metal.gdshader")
		m.set_shader_parameter("rust_c", tex("rm4", "c"))
		m.set_shader_parameter("rust_n", tex("rm4", "n"))
		m.set_shader_parameter("rust_r", tex("rm4", "r"))
		m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
		m.set_shader_parameter("logos", load("res://assets/t/yard/logos.png"))
		m.set_shader_parameter("seams", 1.0 if seams else 0.0)
		m.set_shader_parameter("base_rough", rough)
		_mat[k] = m
	return _mat[k]


static func galv() -> StandardMaterial3D:
	if not _mat.has("galv"):
		var m := Mats.photo("metal", Color(0.78, 0.80, 0.82), 1.6, false, 0.85, 0.75, 0.6)
		m.metallic_texture = null
		_mat["galv"] = m
	return _mat["galv"]


static func glow(c: Color, e: float) -> StandardMaterial3D:
	var k := "glow%s%s" % [c, e]
	if not _mat.has(k):
		_mat[k] = Mats.glow(c, e)
	return _mat[k]


static func rubber() -> StandardMaterial3D:
	return Mats.rubber()


# --- Platzieren ------------------------------------------------------------------

static func inst(parent: Node3D, mesh: Mesh, xf: Transform3D, mat: Material = null, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	if mat != null:
		mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Farbe, Rostmenge und Aufschrift eines lackierten Teils setzen.
static func paint(mi: MeshInstance3D, c: Color, rust: float = 0.35, logo: int = -1, ink := Color(0.84, 0.84, 0.8), seed_v: float = 0.0,
		dirt: float = 1.0) -> MeshInstance3D:
	mi.set_instance_shader_parameter("paint", c)
	mi.set_instance_shader_parameter("ink", ink)
	mi.set_instance_shader_parameter("info", Vector4(seed_v, rust, float(logo), dirt))
	return mi


static func at(x: float, y: float, z: float, yaw: float = 0.0, s: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(x, y, z))


# --- Container (20 Fuß: 6,06 x 2,59 x 2,44 m, Länge entlang X, Türen bei +X) --------------------------

const CL := 6.06
const CH := 2.59
const CW := 2.44


## Trapezwelle entlang der Achse u von a nach b, Fläche zeigt nach n; v = zweite Achse von va bis vb.
static func _corr(g: Geo, o: Vector3, u: Vector3, v: Vector3, n: Vector3, l: float, h: float, pitch: float, depth: float, logo: bool) -> void:
	var cnt := maxi(1, int(round(l / pitch)))
	var p := l / float(cnt)
	var steps: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.26, 0.0), Vector2(0.5, 1.0), Vector2(0.76, 1.0), Vector2(1.0, 0.0)]
	var d := 0.0
	for i in cnt:
		for k in 4:
			var s0 := steps[k]
			var s1 := steps[k + 1]
			var u0 := (float(i) + s0.x) * p
			var u1 := (float(i) + s1.x) * p
			var a := o + u * u0 - n * (depth * s0.y)
			var b := o + u * u1 - n * (depth * s1.y)
			var fn := (b - a).cross(v).normalized()
			if fn.dot(n) < 0.0:
				fn = -fn
			var w := (b - a).length()
			var l0 := Vector2(-1, -1)
			var l1 := l0
			if logo:
				l0 = Vector2((u0 / l - 0.14) / 0.72, (0.0 / h - 0.42) / 0.36)
				l1 = Vector2((u1 / l - 0.14) / 0.72, (1.0 - 0.42) / 0.36)
			g.quad(a, b, b + v * h, a + v * h, fn, Vector2(d, 0.0), Vector2(d + w, h), l0, l1)
			d += w


static func container_mesh(open: bool = false) -> ArrayMesh:
	var key := "cont%s" % open
	if _mesh.has(key):
		return _mesh[key]
	var g := Geo.new()
	var dk := Geo.new()
	var x0 := -CL * 0.5
	var x1 := CL * 0.5
	var zh := CW * 0.5
	# Seitenwände, Stirnwand, Dach
	var o := 0.16
	var ph := CH - 0.16 - 0.12
	_corr(g, Vector3(x1 - o, 0.16, -zh + 0.03), Vector3.LEFT, Vector3.UP, Vector3.FORWARD, CL - 2 * o, ph, 0.278, 0.036, true)
	_corr(g, Vector3(x0 + o, 0.16, zh - 0.03), Vector3.RIGHT, Vector3.UP, Vector3.BACK, CL - 2 * o, ph, 0.278, 0.036, true)
	_corr(g, Vector3(x0 + 0.12, CH - 0.02, zh - 0.06), Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, CL - 0.24, CW - 0.12, 0.21, 0.02, false)
	if not open:
		_corr(g, Vector3(x0 + 0.03, 0.16, -zh + 0.16), Vector3.BACK, Vector3.UP, Vector3.LEFT, CW - 0.32, ph, 0.25, 0.045, false)
	# Rahmen
	g.rust = 0.75
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			g.box(Vector3(sx * (x1 - 0.08), CH * 0.5, sz * (zh - 0.08)), Vector3(0.16, CH - 0.23, 0.16))
			for y: float in [0.059, CH - 0.059]:
				g.box(Vector3(sx * (x1 - 0.089), y, sz * (zh - 0.081)), Vector3(0.18, 0.118, 0.164))
				dk.disc(Vector3(sx * (x1 - 0.089), y, sz * (zh + 0.002)), Vector3(0, 0, sz), 0.036, 10)
				dk.disc(Vector3(sx * (x1 + 0.002), y, sz * (zh - 0.081)), Vector3(sx, 0, 0), 0.032, 10)
	for sz: float in [-1.0, 1.0]:
		g.box(Vector3(0, 0.085, sz * (zh - 0.03)), Vector3(CL - 0.34, 0.16, 0.055))
		g.box(Vector3(0, CH - 0.065, sz * (zh - 0.035)), Vector3(CL - 0.34, 0.09, 0.06))
		for sx: float in [-1.0, 1.0]:  # Gabeltaschen
			dk.quad(Vector3(sx * 1.03 - 0.18, 0.03, sz * (zh + 0.001)), Vector3(sx * 1.03 + 0.18, 0.03, sz * (zh + 0.001)),
				Vector3(sx * 1.03 + 0.18, 0.14, sz * (zh + 0.001)), Vector3(sx * 1.03 - 0.18, 0.14, sz * (zh + 0.001)), Vector3(0, 0, sz))
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(sx * (x1 - 0.05), 0.08, 0), Vector3(0.1, 0.15, CW - 0.33))
		g.box(Vector3(sx * (x1 - 0.05), CH - 0.07, 0), Vector3(0.1, 0.13, CW - 0.33))
	g.rust = 0.25
	if open:
		# Türflügel an beiden Enden ganz nach außen geklappt
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_door_leaf(g, dk, Transform3D(Basis(Vector3.UP, 0.0 if sz > 0 else PI), Vector3(sx * (x1 - 0.66), 0.14, sz * (zh + 0.045))))
		for i in 11:  # Bodenbretter
			dk.box(Vector3(0, 0.15, -1.06 + 0.212 * i), Vector3(CL - 0.1, 0.03, 0.205))
	else:
		_door_leaf(g, dk, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x1 - 0.02, 0.15, 0.535)))
		_door_leaf(g, dk, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x1 - 0.02, 0.15, -0.535)))
		dk.box(Vector3(x1 - 0.045, CH * 0.5, 0), Vector3(0.03, CH - 0.3, CW - 0.34))
	var m := g.commit(null, painted())
	var dark: Material = Mats.std(Color(0.035, 0.033, 0.03), 0.85) if not open else pbr("brush", 0.5, Color(0.55, 0.42, 0.3))
	dk.commit(m, dark)
	_mesh[key] = m
	return m


## Türflügel, 1,07 m breit, Außenseite +Z, Unterkante im Ursprung.
static func _door_leaf(g: Geo, dk: Geo, xf: Transform3D) -> void:
	var d := Geo.new()
	d.rust = 0.25
	var w := 1.05
	var h := CH - 0.31
	d.box(Vector3(0, h * 0.5, 0), Vector3(w, h, 0.045))
	for y: float in [h * 0.16, h * 0.38, h * 0.62, h * 0.84]:
		d.box(Vector3(0, y, 0.026), Vector3(w - 0.12, h * 0.15, 0.022))
	d.rust = 0.6
	for x: float in [-0.28, 0.28]:
		d.tube(Vector3(x, -0.02, 0.075), Vector3(x, h + 0.02, 0.075), 0.017, 0.017, 7)
		for y: float in [0.06, h * 0.33, h * 0.66, h - 0.06]:
			d.box(Vector3(x, y, 0.06), Vector3(0.09, 0.05, 0.05))
		d.box(Vector3(x + 0.17, h * 0.42, 0.095), Vector3(0.36, 0.035, 0.018))
		d.box(Vector3(x + 0.31, h * 0.42, 0.08), Vector3(0.05, 0.1, 0.05))
	g.add(d, xf)


static func container(parent: Node3D, xf: Transform3D, c: Color, logo: int, seed_v: float, rust: float = 0.3, open: bool = false,
		ink := Color(0.86, 0.86, 0.82)) -> MeshInstance3D:
	return paint(inst(parent, container_mesh(open), xf), c, rust, logo, ink, seed_v)


# --- Tanks und Türme -----------------------------------------------------------------

## Stehender Tank mit Kegeldach, Geländer und Wendeltreppe.
static func tank(parent: Node3D, pos: Vector3, r: float, h: float, c: Color, logo: int, stair_a: float, seed_v: float) -> void:
	var g := Geo.new()
	var prof := PackedVector2Array([Vector2(r + 0.05, 0.0), Vector2(r + 0.05, 0.12), Vector2(r, 0.13)])
	var rows := int(ceil(h / 1.75))
	for i in range(1, rows + 1):
		prof.append(Vector2(r, 0.13 + (h - 0.13) * float(i) / rows))
	# Aufschrift zur Hofmitte hin
	var face := atan2(-pos.z, -pos.x)
	g.lathe(prof, 72, Vector3.ZERO, false, false, Vector4(face, 0.55, h * 0.45, h * 0.45 + r * 0.55))
	g.lathe(PackedVector2Array([Vector2(r + 0.07, h - 0.1), Vector2(r + 0.07, h + 0.03), Vector2(r, h + 0.03), Vector2(0.4, h + r * 0.16), Vector2(0.4, h + r * 0.16 + 0.3), Vector2(0.0, h + r * 0.16 + 0.32)]), 72)
	g.rust = 0.4
	for i in range(1, rows):  # Verstärkungsringe
		if i % 2 == 0:
			var y := 0.13 + (h - 0.13) * float(i) / rows
			g.lathe(PackedVector2Array([Vector2(r, y - 0.05), Vector2(r + 0.09, y - 0.05), Vector2(r + 0.09, y + 0.05), Vector2(r, y + 0.05)]), 72)
	paint(inst(parent, g.commit(null, painted(true)), Transform3D(Basis.IDENTITY, pos)), c, 0.42, logo, Color(0.09, 0.09, 0.1), seed_v, 1.2)
	# Treppe und Geländer (verzinkt)
	var s := Geo.new()
	var n := int(h / 0.21)
	var rm := r + 0.5
	var pts := PackedVector3Array()
	var mids := PackedVector3Array()
	var st := PackedVector3Array()
	for i in n + 1:
		var a := stair_a + float(i) * 0.27 / rm
		var y := h * float(i) / n
		var d := Vector3(cos(a), 0, sin(a))
		s.box(d * rm + Vector3(0, y, 0), Vector3(0.82, 0.035, 0.27), Basis(Vector3.UP, -a))
		var e := d * (r + 0.9) + Vector3(0, y, 0)
		pts.append(e + Vector3(0, 1.0, 0))
		mids.append(e + Vector3(0, 0.52, 0))
		st.append(e)
		if i % 4 == 0:
			s.tube(e, e + Vector3(0, 1.0, 0), 0.018, 0.018, 5)
			s.tube(d * r + Vector3(0, maxf(y - 0.5, 0.0), 0), e, 0.022, 0.022, 5)
	s.path(pts, 0.022, 6)
	s.path(mids, 0.015, 5)
	s.path(st, 0.035, 5)
	s.path(_ring(r - 0.1, h + 1.05, 48), 0.022, 6)
	s.path(_ring(r - 0.1, h + 0.6, 48), 0.015, 5)
	for i in 24:
		var a := TAU * i / 24.0
		s.tube(Vector3(cos(a) * (r - 0.1), h, sin(a) * (r - 0.1)), Vector3(cos(a) * (r - 0.1), h + 1.05, sin(a) * (r - 0.1)), 0.02, 0.02, 5)
	inst(parent, s.commit(null, galv()), Transform3D(Basis.IDENTITY, pos))


static func _ring(r: float, y: float, n: int, a0: float = 0.0, a1: float = TAU) -> PackedVector3Array:
	var p := PackedVector3Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append(Vector3(cos(a) * r, y, sin(a) * r))
	return p


## Wasserturm: Wahrzeichen in der Mitte des Kreisverkehrs.
static func water_tower(parent: Node3D, pos: Vector3) -> void:
	var g := Geo.new()
	g.rust = 0.5
	var h := 10.5
	var r0 := 3.5
	var r1 := 2.55
	var legs: Array[Vector3] = []
	var tops: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		legs.append(Vector3(cos(a) * r0, 0, sin(a) * r0))
		tops.append(Vector3(cos(a) * r1, h, sin(a) * r1))
		g.tube(legs[i], tops[i], 0.16, 0.13, 12)
		g.box(legs[i] + Vector3(0, 0.03, 0), Vector3(0.55, 0.06, 0.55), Basis(Vector3.UP, -a))
	for lv in 3:
		var f0 := lv / 3.0
		var f1 := (lv + 1) / 3.0
		for i in 6:
			var j := (i + 1) % 6
			g.tube(legs[i].lerp(tops[i], f0), legs[j].lerp(tops[j], f1), 0.03, 0.03, 6)
			g.tube(legs[j].lerp(tops[j], f0), legs[i].lerp(tops[i], f1), 0.03, 0.03, 6)
			if lv < 2:
				g.tube(legs[i].lerp(tops[i], f1), legs[j].lerp(tops[j], f1), 0.06, 0.06, 7)
	g.tube(Vector3(0, 0, 0), Vector3(0, h, 0), 0.28, 0.28, 16)  # Steigrohr
	paint(inst(parent, g.commit(null, painted()), Transform3D(Basis.IDENTITY, pos)), Color(0.30, 0.33, 0.34), 0.5, -1, Color.WHITE, 2.0)
	var t := Geo.new()
	var th := 4.4
	var tr := 3.1
	t.lathe(PackedVector2Array([Vector2(0.28, h - 0.9), Vector2(1.6, h - 0.55), Vector2(2.6, h + 0.05), Vector2(tr, h + 0.7)]), 56, Vector3.ZERO, true)
	for q in 3:
		t.lathe(PackedVector2Array([Vector2(tr, h + 0.7 + q * 1.2), Vector2(tr, h + 0.7 + (q + 1) * 1.2)]), 56, Vector3.ZERO, false, false, Vector4(-0.9 + q * 0.0, 0.95, h + 1.6, h + 2.9))
	t.lathe(PackedVector2Array([Vector2(tr + 0.12, h + th - 0.1), Vector2(tr + 0.12, h + th), Vector2(0.35, h + th + 1.35), Vector2(0.3, h + th + 1.7), Vector2(0.0, h + th + 1.75)]), 56)
	paint(inst(parent, t.commit(null, painted(true)), Transform3D(Basis.IDENTITY, pos)), Color(0.62, 0.60, 0.55), 0.55, 4, Color(0.42, 0.05, 0.03), 5.0, 1.3)
	var s := Geo.new()
	var y := h + 0.55
	s.lathe(PackedVector2Array([Vector2(tr, y - 0.05), Vector2(tr + 0.85, y - 0.05), Vector2(tr + 0.85, y), Vector2(tr, y)]), 48)
	for ry: float in [0.5, 1.0]:
		s.path(_ring(tr + 0.82, y + ry, 48), 0.02, 6)
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(cos(a), 0, sin(a)) * (tr + 0.82) + Vector3(0, y, 0)
		s.tube(d, d + Vector3(0, 1.0, 0), 0.018, 0.018, 5)
	for sx: float in [-0.22, 0.22]:  # Leiter
		s.tube(Vector3(sx, 0.2, r0 - 0.35), Vector3(sx, y + 1.0, r1 + 0.75), 0.02, 0.02, 6)
	for i in 34:
		var f := float(i) / 34.0
		var zz := lerpf(r0 - 0.35, r1 + 0.75, f)
		var yy := lerpf(0.3, y + 0.9, f)
		s.tube(Vector3(-0.22, yy, zz), Vector3(0.22, yy, zz), 0.012, 0.012, 5)
	inst(parent, s.commit(null, galv()), Transform3D(Basis.IDENTITY, pos))


## Portalkran: zwei Beinpaare bei x0/x1 (Fahrtrichtung Z), Kastenträger, Katze mit hängendem Container.
static func gantry(parent: Node3D, x0: float, x1: float, z: float, half: float, h: float) -> Node3D:
	var g := Geo.new()
	g.rust = 0.3
	for x: float in [x0, x1]:
		for s: float in [-1.0, 1.0]:
			g.tube(Vector3(x, 0.55, z + s * half), Vector3(x, h, z + s * 0.9), 0.26, 0.22, 4)
			g.box(Vector3(x, 0.45, z + s * half), Vector3(0.6, 0.5, 1.3))
		g.box(Vector3(x, h * 0.42, z), Vector3(0.26, 0.3, half * 1.35))
		g.box(Vector3(x, h + 0.1, z), Vector3(0.7, 0.5, 2.9))
	var l := x1 - x0 + 7.0
	var cx := (x0 + x1) * 0.5
	for s: float in [-1.0, 1.0]:
		g.box(Vector3(cx, h + 0.95, z + s * 1.0), Vector3(l, 1.2, 0.5))
		g.box(Vector3(cx, h + 1.62, z + s * 1.0), Vector3(l, 0.08, 0.7))
	for i in 9:
		g.box(Vector3(cx - l * 0.5 + 0.3 + (l - 0.6) * i / 8.0, h + 0.6, z), Vector3(0.25, 0.35, 1.8))
	paint(inst(parent, g.commit(null, painted()), Transform3D.IDENTITY), Color(0.62, 0.24, 0.012), 0.42, -1, Color.WHITE, 3.0)
	var s := Geo.new()
	for sz: float in [-1.0, 1.0]:
		for ry: float in [0.55, 1.05]:
			s.tube(Vector3(cx - l * 0.5, h + 1.66 + ry, z + sz * 1.3), Vector3(cx + l * 0.5, h + 1.66 + ry, z + sz * 1.3), 0.02, 0.02, 5)
		for i in 23:
			var xx := cx - l * 0.5 + l * i / 22.0
			s.tube(Vector3(xx, h + 1.6, z + sz * 1.3), Vector3(xx, h + 2.71, z + sz * 1.3), 0.02, 0.02, 5)
	for i in 28:  # Leiter am Bein
		var yy := 0.8 + i * 0.36
		var zz := lerpf(z + half, z + 0.9, (yy - 0.55) / (h - 0.55))
		s.tube(Vector3(x0 - 0.34, yy, zz - 0.2), Vector3(x0 - 0.34, yy, zz + 0.2), 0.013, 0.013, 5)
	inst(parent, s.commit(null, galv()), Transform3D.IDENTITY)
	var dk := Geo.new()
	for x: float in [x0, x1]:
		for sg: float in [-1.0, 1.0]:
			for k: float in [-0.38, 0.38]:
				dk.tube(Vector3(x - 0.16, 0.22, z + sg * half + k), Vector3(x + 0.16, 0.22, z + sg * half + k), 0.22, 0.22, 16, true)
	inst(parent, dk.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
	# Laufkatze mit Last (schwingt leicht)
	var tr := Node3D.new()
	tr.name = "Trolley"
	tr.position = Vector3(cx + 3.0, h + 1.7, z)
	parent.add_child(tr)
	var t := Geo.new()
	t.box(Vector3(0, 0.35, 0), Vector3(2.0, 0.5, 2.5))
	t.box(Vector3(0.3, 0.95, 0.3), Vector3(1.0, 0.8, 1.2))
	paint(inst(tr, t.commit(null, painted()), Transform3D.IDENTITY), Color(0.62, 0.24, 0.012), 0.4, -1, Color.WHITE, 7.0)
	var load_n := Node3D.new()
	load_n.name = "Load"
	load_n.set_meta("dynamic_gi", true)
	tr.add_child(load_n)
	var c := Geo.new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			c.tube(Vector3(sx * 0.7, 0.2, sz * 0.5), Vector3(sx * 2.6, -4.4, sz * 1.05), 0.02, 0.02, 5)
	c.box(Vector3(0, -4.45, 0), Vector3(5.9, 0.16, 0.5))
	for sx: float in [-1.0, 1.0]:
		c.box(Vector3(sx * 2.8, -4.45, 0), Vector3(0.25, 0.2, 2.4))
	inst(load_n, c.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
	container(load_n, at(0, -7.15, 0), Color(0.42, 0.055, 0.04), 1, 11.0, 0.3)
	return load_n


## Hohlprofil-Regal mit Paletten; Länge entlang Z. Liefert Knoten; Fachböden werden von außen bestückt.
static func rack_frame(parent: Node3D, x: float, z0: float, bays: int, bay: float, levels: PackedFloat32Array, top: float, tunnels: Array = []) -> void:
	var p := Geo.new()
	var b := Geo.new()
	var gd := Geo.new()
	p.rust = 0.1
	b.rust = 0.1
	for k in bays + 1:
		var z := z0 + k * bay
		for dx: float in [-1.12, -0.06, 0.06, 1.12]:
			# offenes C-Profil
			p.box(Vector3(x + dx, top * 0.5, z - 0.045), Vector3(0.09, top, 0.004))
			p.box(Vector3(x + dx, top * 0.5, z + 0.045), Vector3(0.09, top, 0.004))
			p.box(Vector3(x + dx + signf(dx) * 0.045, top * 0.5, z), Vector3(0.004, top, 0.09))
			p.box(Vector3(x + dx, 0.005, z), Vector3(0.16, 0.01, 0.14))
		for s: float in [-1.0, 1.0]:
			var y := 0.25
			var up := true
			while y < top - 0.9:
				var a := Vector3(x + s * 0.08, y if up else y + 0.85, z)
				var c := Vector3(x + s * 1.1, y + 0.85 if up else y, z)
				p.tube(a, c, 0.014, 0.014, 5)
				up = not up
				y += 0.85
		for s: float in [-1.0, 1.0]:
			gd.box(Vector3(x + s * 1.2, 0.2, z), Vector3(0.05, 0.4, 0.2))
			gd.box(Vector3(x + s * 1.16, 0.2, z), Vector3(0.12, 0.4, 0.05))
	for lv in levels:
		for k in bays:
			if tunnels.has(k) and lv < 4.0:
				continue
			var zc := z0 + (k + 0.5) * bay
			for dx: float in [-1.1, -0.1, 0.1, 1.1]:
				b.box(Vector3(x + dx, lv - 0.06, zc), Vector3(0.05, 0.12, bay - 0.1))
	paint(inst(parent, p.commit(null, painted()), Transform3D.IDENTITY), Color(0.045, 0.13, 0.33), 0.2, -1, Color.WHITE, x, 0.6)
	paint(inst(parent, b.commit(null, painted()), Transform3D.IDENTITY), Color(0.62, 0.15, 0.01), 0.22, -1, Color.WHITE, x + 1.0, 0.6)
	paint(inst(parent, gd.commit(null, painted()), Transform3D.IDENTITY), Color(0.75, 0.50, 0.03), 0.45, -1, Color.WHITE, x + 2.0, 1.0)


static func pallet_mesh() -> ArrayMesh:
	if not _mesh.has("pallet"):
		var g := Geo.new()
		for z: float in [-0.54, -0.27, 0.0, 0.27, 0.54]:
			g.box(Vector3(0, 0.133, z), Vector3(0.8, 0.022, 0.12 if absf(z) > 0.4 or z == 0.0 else 0.09), Basis.IDENTITY, Vector2(z * 3.0, z))
		for z: float in [-0.5, 0.0, 0.5]:
			g.box(Vector3(0, 0.011, z), Vector3(0.8, 0.022, 0.1), Basis.IDENTITY, Vector2(z, 0.4))
			for x: float in [-0.35, 0.0, 0.35]:
				g.box(Vector3(x, 0.072, z), Vector3(0.1, 0.1, 0.12), Basis.IDENTITY, Vector2(x, z))
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/wood/color.jpg")
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/wood/normal.jpg")
		m.roughness_texture = load("res://assets/textures/wood/rough.jpg")
		m.albedo_color = Color(0.95, 0.86, 0.72)
		m.uv1_scale = Vector3(0.9, 0.9, 0.9)
		_mesh["pallet"] = g.commit(null, m)
	return _mesh["pallet"]


## Aufgeschütteter Betonkörper (Rampe, Deck, Sockel) aus Eckpunkten: konvexer Keil mit rechteckigem Grundriss.
static func wedge_collider(pts: PackedVector3Array, parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	cv.points = pts
	cs.shape = cv
	body.add_child(cs)
	parent.add_child(body)


static func box_body(parent: Node3D, c: Vector3, s: Vector3, yaw: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = c
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)
	return body


static func cyl_body(parent: Node3D, c: Vector3, r: float, h: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = c + Vector3(0, h * 0.5, 0)
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	cs.shape = s
	body.add_child(cs)
	parent.add_child(body)
	return body


## Sprungschanze: Stahlrahmen mit Riffelblech, Anfahrt aus -Z... Richtung +Z hoch (yaw dreht).
static func kicker(parent: Node3D, pos: Vector3, yaw: float, w: float = 3.6, l: float = 5.4, h: float = 1.25) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	var g := Geo.new()
	var a := Vector3(-w * 0.5, 0.0, l * 0.5)
	var b := Vector3(w * 0.5, 0.0, l * 0.5)
	var c := Vector3(w * 0.5, h, -l * 0.5)
	var d := Vector3(-w * 0.5, h, -l * 0.5)
	var nn := Vector3(0, l, h).normalized()
	g.quad(a, b, c, d, nn)
	inst(n, g.commit(null, pbr("mpl", 0.9, Color(0.85, 0.82, 0.78), 0, 0.85, 0.7)), Transform3D.IDENTITY)
	var s := Geo.new()
	s.rust = 0.5
	var th := 0.07
	for sx: float in [-1.0, 1.0]:
		var x := sx * w * 0.5
		s.tube(Vector3(x, 0.02, l * 0.5), Vector3(x, h, -l * 0.5), th * 0.7, th * 0.7, 4)
		s.tube(Vector3(x, 0.05, l * 0.5), Vector3(x, 0.05, -l * 0.5), th * 0.6, th * 0.6, 4)
		for i in 5:
			var f := float(i + 1) / 5.0
			var z := lerpf(l * 0.5, -l * 0.5, f)
			s.tube(Vector3(x, 0.0, z), Vector3(x, h * f, z), 0.04, 0.04, 4)
			if i > 0:
				s.tube(Vector3(x, 0.0, z), Vector3(x, h * (f - 0.2), z + l / 5.0), 0.025, 0.025, 4)
	for i in 6:
		var f := float(i) / 5.0
		s.tube(Vector3(-w * 0.5, h * f - 0.03, lerpf(l * 0.5, -l * 0.5, f)), Vector3(w * 0.5, h * f - 0.03, lerpf(l * 0.5, -l * 0.5, f)), 0.04, 0.04, 4)
	for x: float in [-0.5, 0.5]:
		s.tube(Vector3(x * w, 0.0, -l * 0.5), Vector3(-x * w * 0.2, h, -l * 0.5), 0.03, 0.03, 4)
	paint(inst(n, s.commit(null, painted()), Transform3D.IDENTITY), Color(0.72, 0.42, 0.02), 0.5, -1, Color.WHITE, pos.x)
	wedge_collider(PackedVector3Array([a, b, c, d, Vector3(-w * 0.5, 0, -l * 0.5), Vector3(w * 0.5, 0, -l * 0.5)]), n)


## Beschleuniger: Rollenbahn im Stahlrahmen (Fahrtrichtung -Z), schiebt den Wagen an.
static func booster(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var pad := Area3D.new()
	pad.position = pos
	pad.rotation.y = yaw
	pad.collision_layer = 8
	pad.collision_mask = 2
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.8, 1.2, 4.2)
	cs.shape = bs
	cs.position = Vector3(0, 0.5, 0)
	pad.add_child(cs)
	if not _mesh.has("boost"):
		var f := Geo.new()
		f.rust = 0.4
		for sx: float in [-1.0, 1.0]:
			f.box(Vector3(sx * 1.4, 0.02, 0), Vector3(0.16, 0.05, 4.3))
		for sz: float in [-1.0, 1.0]:
			f.box(Vector3(0, 0.02, sz * 2.1), Vector3(2.8, 0.05, 0.14))
		var m := f.commit(null, painted())
		var top := Geo.new()
		top.quad(Vector3(-1.32, 0.022, 2.04), Vector3(1.32, 0.022, 2.04), Vector3(1.32, 0.022, -2.04), Vector3(-1.32, 0.022, -2.04), Vector3.UP, Vector2(0, 0), Vector2(1, 1))
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/boost_pad.gdshader")
		sm.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
		top.commit(m, sm)
		_mesh["boost"] = m
	var mi := inst(pad, _mesh["boost"], Transform3D.IDENTITY, null, false)
	paint(mi, Color(0.75, 0.45, 0.02), 0.45)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	pad.body_entered.connect(func(b: Node3D) -> void:
		if b is Cart:
			(b as Cart).boost())
	parent.add_child(pad)
	return pad


## Lichtmast mit zwei LED-Flutern.
static func light_mast(parent: Node3D, pos: Vector3, yaw: float, h: float = 9.0, lit: bool = true) -> void:
	var g := Geo.new()
	g.tube(Vector3.ZERO, Vector3(0, h, 0), 0.11, 0.06, 12)
	g.lathe(PackedVector2Array([Vector2(0.24, 0), Vector2(0.24, 0.05), Vector2(0.14, 0.12), Vector2(0.11, 0.5)]), 16)
	g.box(Vector3(0, h, 0), Vector3(1.5, 0.08, 0.08))
	for sx: float in [-0.55, 0.55]:
		g.box(Vector3(sx, h + 0.05, -0.14), Vector3(0.62, 0.42, 0.12), Basis(Vector3.RIGHT, -0.75))
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	inst(parent, g.commit(null, galv()), xf)
	var e := Geo.new()
	for sx: float in [-0.55, 0.55]:
		var b := Basis(Vector3.RIGHT, -0.75)
		e.box(Vector3(sx, h + 0.05, -0.14) + b * Vector3(0, 0, -0.065), Vector3(0.54, 0.34, 0.01), b)
	inst(parent, e.commit(null, glow(Color(1.0, 0.93, 0.80), 6.0) if lit else Mats.std(Color(0.7, 0.72, 0.75), 0.15)), xf, null, false)
	box_body(parent, pos + Vector3(0, 1.5, 0), Vector3(0.4, 3.0, 0.4))


## Dickes Betonrohr zum Durchfahren (Achse entlang X), so weit eingegraben, dass unten der Hofboden durchläuft.
static func big_pipe(parent: Node3D, pos: Vector3, yaw: float, l: float = 6.0, ri: float = 1.95, ro: float = 2.2, cy: float = 1.45) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	var g := Geo.new()
	var b := Basis(Vector3.BACK, -PI * 0.5)
	var o := Vector3(-l * 0.5, cy, 0)
	g.lathe(PackedVector2Array([Vector2(ro, 0), Vector2(ro, l)]), 56, o, false, false, Vector4(-1, 0, 0, 0), b)
	g.lathe(PackedVector2Array([Vector2(ri, 0), Vector2(ri, l)]), 56, o, false, true, Vector4(-1, 0, 0, 0), b)
	g.lathe(PackedVector2Array([Vector2(ro + 0.12, 0.0), Vector2(ro + 0.12, 0.5), Vector2(ro, 0.62)]), 56, o, false, false, Vector4(-1, 0, 0, 0), b)
	g.disc(o, Vector3.LEFT, ro + 0.12, 56, ri)
	g.disc(o + Vector3(l, 0, 0), Vector3.RIGHT, ro, 56, ri)
	inst(n, g.commit(null, pbr("brush", 0.45, Color(1.15, 1.12, 1.05), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	# Kollision: Kranz aus Balken (ohne den Teil unter dem Boden)
	var seg := 14
	for i in seg:
		var a := TAU * (i + 0.5) / seg
		var c := Vector3(0, cy + sin(a) * (ri + ro) * 0.5, cos(a) * (ri + ro) * 0.5)
		if c.y < 0.25:
			continue
		var body := box_body(n, c, Vector3(l, TAU * ro / seg, ro - ri))
		body.rotation = Vector3(-a, 0, 0)


## Rohrgerüst entlang X mit Holzböden.
static func scaffold(parent: Node3D, pos: Vector3, yaw: float, bays: int, levels: int) -> void:
	var g := Geo.new()
	var p := Geo.new()
	var bw := 2.5
	var d := 0.95
	var h := 2.0
	for i in bays + 1:
		for z: float in [0.0, d]:
			g.tube(Vector3(i * bw, 0, z), Vector3(i * bw, levels * h + 1.0, z), 0.024, 0.024, 8)
			g.box(Vector3(i * bw, 0.01, z), Vector3(0.15, 0.015, 0.15))
		for lv in range(1, levels + 1):
			g.tube(Vector3(i * bw, lv * h - 0.05, 0), Vector3(i * bw, lv * h - 0.05, d), 0.024, 0.024, 7)
	for lv in range(1, levels + 1):
		for y: float in [-0.05, 0.5, 1.0]:
			g.tube(Vector3(-0.1, lv * h + y, d), Vector3(bays * bw + 0.1, lv * h + y, d), 0.024, 0.024, 7)
		g.tube(Vector3(-0.1, lv * h - 0.05, 0), Vector3(bays * bw + 0.1, lv * h - 0.05, 0), 0.024, 0.024, 7)
		for i in bays:
			for k in 3:
				p.box(Vector3((i + 0.5) * bw, lv * h, 0.17 + k * 0.3), Vector3(bw - 0.03, 0.04, 0.28), Basis.IDENTITY, Vector2(i * 1.7, k * 0.6 + lv))
			p.box(Vector3((i + 0.5) * bw, lv * h + 0.1, d), Vector3(bw - 0.05, 0.16, 0.03), Basis.IDENTITY, Vector2(i, lv))
	for i in bays:
		if i % 2 == 0:
			for lv in levels:
				g.tube(Vector3(i * bw, lv * h, d + 0.03), Vector3((i + 1) * bw, (lv + 1) * h, d + 0.03), 0.024, 0.024, 7)
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	inst(parent, g.commit(null, galv()), xf)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/wood/color.jpg")
	wood.normal_enabled = true
	wood.normal_texture = load("res://assets/textures/wood/normal.jpg")
	wood.roughness = 0.9
	wood.albedo_color = Color(0.8, 0.72, 0.6)
	wood.uv1_scale = Vector3(0.6, 0.6, 0.6)
	inst(parent, p.commit(null, wood), xf)


## Leitkegel als Kollisionskörper zum Umwerfen.
static func cone_mesh() -> ArrayMesh:
	if not _mesh.has("cone"):
		var o := Geo.new()
		var w := Geo.new()
		var r := func(y: float) -> float: return lerpf(0.135, 0.028, (y - 0.035) / 0.70)
		o.lathe(PackedVector2Array([Vector2(r.call(0.035), 0.035), Vector2(r.call(0.30), 0.30)]), 28, Vector3.ZERO)
		w.lathe(PackedVector2Array([Vector2(r.call(0.30) + 0.001, 0.30), Vector2(r.call(0.44) + 0.001, 0.44)]), 28)
		o.lathe(PackedVector2Array([Vector2(r.call(0.44), 0.44), Vector2(r.call(0.53), 0.53)]), 28)
		w.lathe(PackedVector2Array([Vector2(r.call(0.53) + 0.001, 0.53), Vector2(r.call(0.62) + 0.001, 0.62)]), 28)
		o.lathe(PackedVector2Array([Vector2(r.call(0.62), 0.62), Vector2(r.call(0.72), 0.72), Vector2(0.018, 0.735), Vector2(0.012, 0.70)]), 28)
		var b := Geo.new()
		b.box(Vector3(0, 0.0175, 0), Vector3(0.36, 0.035, 0.36))
		b.lathe(PackedVector2Array([Vector2(0.17, 0.035), Vector2(0.15, 0.05), Vector2(0.13, 0.055)]), 28)
		var om := Mats.std(Color(0.80, 0.13, 0.02), 0.46)
		var wm := Mats.std(Color(0.78, 0.78, 0.76), 0.32)
		for m: StandardMaterial3D in [om, wm]:
			m.normal_enabled = true
			m.normal_texture = load("res://assets/t/yard/ripple.png")
			m.normal_scale = 0.35
			m.uv1_scale = Vector3(1.5, 1.5, 1.0)
		var mesh := o.commit(null, om)
		w.commit(mesh, wm)
		b.commit(mesh, Mats.std(Color(0.03, 0.03, 0.032), 0.8))
		_mesh["cone"] = mesh
	return _mesh["cone"]


## Loser Gegenstand mit Physik (Kegel, Fass, Kiste ...).
static func loose(parent: Node3D, pos: Vector3, yaw: float, mass: float, shape: Shape3D, shape_y: float) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.mass = mass
	rb.collision_layer = 4
	rb.collision_mask = 1 | 2 | 4
	rb.position = pos
	rb.rotation.y = yaw
	rb.sleeping = true
	rb.add_to_group("loose")
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	rb.set_meta("dynamic_gi", true)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = shape_y
	rb.add_child(cs)
	parent.add_child(rb)
	return rb


static func cone(parent: Node3D, x: float, z: float, y: float = 0.0) -> void:
	if not _mesh.has("cone_s"):
		var s := CylinderShape3D.new()
		s.radius = 0.16
		s.height = 0.72
		_mesh["cone_s"] = s
	var rb := loose(parent, Vector3(x, y, z), x * 3.1, 2.4, _mesh["cone_s"], 0.36)
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = Vector3(0, 0.14, 0)
	inst(rb, cone_mesh(), Transform3D.IDENTITY)


## Karton-Material mit Foto-Textur (Helligkeit/Rauheit), Farbe kommt aus der Instanz.
static func make_carton_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/cardboard.gdshader")
	m.set_shader_parameter("tex_color", load("res://assets/textures/cardboard/color.jpg"))
	m.set_shader_parameter("tex_rough", load("res://assets/textures/cardboard/rough.jpg"))
	return m


## Viele gleiche Meshes in einem Rutsch (MultiMesh), auf Wunsch mit Farbe pro Stück.
## Wie multi(), aber nach Feldern aufgeteilt: Was nicht im Bild ist, wird nicht gezeichnet, und Fernes wird einfacher.
static func multi_cells(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D], cell: float,
		cast_shadow: bool = true, view_range: float = 0.0) -> void:
	var by: Dictionary = {}
	for x in xfs:
		var c := Vector2i(floori(x.origin.x / cell), floori(x.origin.z / cell))
		if not by.has(c):
			by[c] = [] as Array[Transform3D]
		(by[c] as Array[Transform3D]).append(x)
	for c: Vector2i in by:
		multi(parent, "%s_%d_%d" % [node_name, c.x, c.y], mesh, mat, by[c], PackedColorArray(), cast_shadow, view_range)


static func multi(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D],
		colors: PackedColorArray = PackedColorArray(), cast_shadow: bool = true, view_range: float = 0.0) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if view_range > 0.0:
		mi.visibility_range_end = view_range
	parent.add_child(mi)
