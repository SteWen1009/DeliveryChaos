class_name LandKit
extends RefCounted
## Bausteine für die Goldmine und das Bergdorf: Holz- und Steinbauten, Felsen, Tannen, Schnee, Gleise.

static var _mat: Dictionary = {}
static var _mesh: Dictionary = {}


static func clear_cache() -> void:
	_mat.clear()
	_mesh.clear()


# --- Materialien --------------------------------------------------------------------------

## Holz und Stein nach Namen. Bei "plank", "beam" und "log" läuft die Maserung entlang V, bei den übrigen entlang U.
static func mat(k: String) -> Material:
	match k:
		"plank": return YardKit.pbr("wpl", 0.42, Color(1.55, 1.42, 1.25), 0, 1.0, 0.0)       # verwitterte Bretter, senkrecht
		"beam": return YardKit.pbr("wpl", 0.55, Color(1.35, 1.15, 0.95), 0, 1.0, 0.0)        # Balken
		"post": return YardKit.pbr("log", 0.5, Color(1.5, 1.3, 1.1), 0, 1.0, 0.0)            # Rundholz
		"deck": return YardKit.pbr("wbr", 0.40, Color(1.05, 0.95, 0.82), 0, 1.0, 0.0)        # Bohlen, waagrecht
		"honey": return YardKit.pbr("wbr", 0.40, Color(1.0, 0.80, 0.60), 0, 1.0, 0.0)       # Lärchenholz am Chalet
		"brown": return YardKit.pbr("dpl", 0.36, Color(1.05, 0.90, 0.74), 0, 1.0, 0.0)
		"dark": return YardKit.pbr("dpl", 0.45, Color(0.60, 0.52, 0.45), 0, 1.0, 0.0)
		"raw": return YardKit.pbr("raw", 0.42, Color(0.72, 0.74, 0.72), 0, 1.0, 0.0)
		"stone": return YardKit.pbr("stw", 0.42, Color(0.92, 0.92, 0.95), 1, 1.0, 0.0)
		"plaster": return YardKit.pbr("plas", 0.35, Color(1.05, 1.02, 0.95), 1, 1.0, 0.0)
		"ochre": return YardKit.pbr("plas", 0.35, Color(1.08, 0.86, 0.56), 1, 1.0, 0.0)
		"rose": return YardKit.pbr("plas", 0.35, Color(0.98, 0.76, 0.66), 1, 1.0, 0.0)
		"shingle": return YardKit.pbr("shin", 0.42, Color(0.80, 0.74, 0.70), 0, 1.0, 0.0)
		"tin": return YardKit.pbr("rm2", 0.35, Color(0.95, 0.9, 0.86), 0, 1.0, 0.25)
		"corr": return YardKit.pbr("corr", 0.6, Color(0.80, 0.62, 0.50), 0, 1.1, 0.3)
		"rust": return YardKit.pbr("rm4", 0.7, Color(0.9, 0.86, 0.84), 1, 1.0, 0.35)
		"iron": return Mats.steel_dark()
		"snow":
			if not _mat.has(k):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.76, 0.84, 0.95).linear_to_srgb() * 0.97
				m.roughness = 0.8
				m.metallic_specular = 0.3
				m.normal_enabled = true
				m.normal_texture = YardKit.tex("snow", "n")
				m.normal_scale = 0.8
				m.uv1_triplanar = true
				m.uv1_world_triplanar = true
				m.uv1_scale = Vector3.ONE * 0.22
				_mat[k] = m
		"rock": return YardKit.pbr("rface", 0.35, Color(1.15, 0.92, 0.74), 1, 1.0, 0.0)
		"green": return _paint("green", Color(0.05, 0.14, 0.075))
		"red": return _paint("red", Color(0.32, 0.035, 0.025))
		"blue": return _paint("blue", Color(0.05, 0.12, 0.22))
		"orange": return _paint("orange", Color(0.72, 0.22, 0.03))
		"white": return _paint("white", Color(0.72, 0.71, 0.67))
		"gold":  # gegossen: glatt mit kleinen Dellen
			if not _mat.has(k):
				var m := Mats.std(Color(0.97, 0.76, 0.38), 0.32, 1.0)
				m.normal_enabled = true
				m.normal_texture = YardKit.tex("plas", "n")
				m.normal_scale = 0.35
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 1.6
				_mat[k] = m
		"nugget":  # gewachsen: rau und löchrig
			if not _mat.has(k):
				var m := Mats.std(Color(0.88, 0.67, 0.31), 0.50, 1.0)
				m.vertex_color_use_as_albedo = true
				m.normal_enabled = true
				m.normal_texture = YardKit.tex("rface", "n")
				m.normal_scale = 1.3
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 1.9
				_mat[k] = m
		"black": return _paint("black", Color(0.02, 0.02, 0.022))
		"ice":
			if not _mat.has(k):
				var m := Mats.std(Color(0.72, 0.86, 0.95, 0.62), 0.06)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.metallic_specular = 0.7
				_mat[k] = m
		"window":
			if not _mat.has(k):
				var m := ShaderMaterial.new()
				m.shader = load("res://shaders/window.gdshader")
				m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
				_mat[k] = m
		"glass":
			if not _mat.has(k):
				_mat[k] = Mats.std(Color(0.03, 0.032, 0.034), 0.08)
		"lamp": return YardKit.glow(Color(1.0, 0.66, 0.30), 7.0)
	return _mat[k]


## Alte Farbe auf Holz: Farbton mit der Struktur der Bretter.
static func _paint(k: String, c: Color) -> Material:
	if not _mat.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.62
		m.normal_enabled = true
		m.normal_texture = YardKit.tex("wpl", "n")
		m.normal_scale = 0.6
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.6, 0.6, 0.6)
		_mat[k] = m
	return _mat[k]


## Sammelt Flächen je Material und stellt sie am Ende als ein einziges Mesh auf.
class Stack:
	var parts: Dictionary = {}

	func g(k: String) -> Geo:
		if not parts.has(k):
			parts[k] = Geo.new()
		return parts[k]

	func build() -> ArrayMesh:
		var m := ArrayMesh.new()
		for k: String in parts:
			(parts[k] as Geo).commit(m, LandKit.mat(k))
		return m

	func flush(parent: Node3D, xf := Transform3D.IDENTITY, shadow: bool = true) -> MeshInstance3D:
		return YardKit.inst(parent, build(), xf, null, shadow)


# --- Grundformen ----------------------------------------------------------------------------

## Kantholz von a nach b (w breit, h hoch), Maserung längs (V).
static func beam(g: Geo, a: Vector3, b: Vector3, w: float, h: float = -1.0, up := Vector3.UP) -> void:
	if h < 0.0:
		h = w
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	d /= l
	if absf(d.dot(up)) > 0.98:
		up = Vector3.RIGHT
	var x := d.cross(up).normalized() * w * 0.5
	var y := x.cross(d).normalized() * h * 0.5
	var o := Vector2(fposmod(a.x * 1.7 + a.z * 0.9, 3.0), fposmod(a.y + b.x, 3.0))
	for s: Array in [[x, y], [-x, y], [y, x], [-y, x]]:
		var n: Vector3 = s[0]
		var t: Vector3 = s[1]
		g.quad(a + n - t, a + n + t, b + n + t, b + n - t, n.normalized(), o, o + Vector2(t.length() * 2.0, l))
	for e: Array in [[a, -d], [b, d]]:
		var c: Vector3 = e[0]
		g.quad(c - x - y, c + x - y, c + x + y, c - x + y, e[1], o, o + Vector2(w, h))


## Einzelner Balken als eigenes Teil.
static func beam_to(n: Node3D, a: Vector3, b: Vector3, w: float, k: String = "beam") -> void:
	var g := Geo.new()
	beam(g, a, b, w)
	YardKit.inst(n, g.commit(null, mat(k)), Transform3D.IDENTITY)


## Gebogene Fläche aus einer Funktion f(u, v) -> Vector3 (u, v = 0..1), weiche Normalen, zeigt Richtung out.
static func patch(g: Geo, nu: int, nv: int, f: Callable, out := Vector3.UP) -> void:
	var p := PackedVector3Array()
	for j in nv + 1:
		for i in nu + 1:
			p.append(f.call(float(i) / nu, float(j) / nv))
	var w := nu + 1
	var mid := (nv / 2) * w + nu / 2
	var sg := signf((p[mid + 1] - p[mid]).cross(p[mid + w] - p[mid]).dot(out))
	if sg == 0.0:
		sg = 1.0
	var base := g.verts.size()
	for j in nv + 1:
		for i in w:
			var k := j * w + i
			var du := p[k + (1 if i < nu else 0)] - p[k - (1 if i > 0 else 0)]
			var dv := p[k + (w if j < nv else 0)] - p[k - (w if j > 0 else 0)]
			var n := du.cross(dv) * sg
			n = n.normalized() if n.length() > 0.000001 else out
			g._v(p[k], n, Vector2(p[k].x + p[k].y, p[k].z))
	for j in nv:
		for i in nu:
			var a := base + j * w + i
			var n := g.norms[a] + g.norms[a + 1] + g.norms[a + w] + g.norms[a + w + 1]
			g._tri(a, a + 1, a + w + 1, n)
			g._tri(a, a + w + 1, a + w, n)


## Dicke Schneedecke auf einem Satteldach (First entlang Z). half = waagrechte Breite je Seite, tan_a = Neigung
static func roof_snow(g: Geo, y_ridge: float, half: float, z0: float, z1: float, tan_a: float, t: float = 0.34, seed_v: float = 0.0) -> void:
	var f := func(u: float, v: float) -> Vector3:
		# an den Rändern dichter abtasten
		var s := signf(u - 0.5) * (1.0 - pow(1.0 - absf(u * 2.0 - 1.0), 1.7))
		var q := signf(v - 0.5) * (1.0 - pow(1.0 - absf(v * 2.0 - 1.0), 1.7))
		var z := lerpf(z0, z1, q * 0.5 + 0.5)
		var x := s * half
		var e := sqrt(maxf(1.0 - pow(absf(s), 16.0), 0.0)) * sqrt(maxf(1.0 - pow(absf(q), 22.0), 0.0))
		var wave := 1.0 + 0.16 * sin(x * 1.3 + seed_v) * sin(z * 0.9 + seed_v * 2.0) + 0.10 * sin(x * 2.9 - z * 1.7 + seed_v)
		var bulge := 0.05 * e * smoothstep(0.9, 1.0, absf(s))
		var y := y_ridge - sqrt(x * x + 0.10) * tan_a + 0.10 * tan_a + t * e * wave - 0.03
		return Vector3(x + signf(s) * bulge, y - 0.04 * smoothstep(0.985, 1.0, absf(s)), z)
	patch(g, 26, 22, f)


## Schneepolster auf einer waagrechten Fläche.
static func snow_pad(g: Geo, c: Vector3, sx: float, sz: float, t: float, xf := Transform3D.IDENTITY) -> void:
	var f := func(u: float, v: float) -> Vector3:
		var s := signf(u - 0.5) * (1.0 - pow(1.0 - absf(u * 2.0 - 1.0), 1.6))
		var q := signf(v - 0.5) * (1.0 - pow(1.0 - absf(v * 2.0 - 1.0), 1.6))
		var e := sqrt(maxf(1.0 - pow(absf(s), 5.0), 0.0)) * sqrt(maxf(1.0 - pow(absf(q), 5.0), 0.0))
		return xf * (c + Vector3(s * sx * 0.5, t * e, q * sz * 0.5))
	patch(g, 10, 10, f, xf.basis * Vector3.UP)


## Fenster: Rahmen, Sprossen, leuchtende Scheibe, auf Wunsch Läden. xf: Mitte auf der Wand, +Z zeigt nach außen.
static func window(s: Stack, xf: Transform3D, w: float, h: float, no: int, lit: bool = true, shutters: String = "", frame: String = "white") -> void:
	var fr := s.g(frame)
	var b := xf.basis
	for e: Array in [[Vector3(0, h * 0.5 + 0.04, 0.03), Vector3(w + 0.18, 0.09, 0.09)], [Vector3(0, -h * 0.5 - 0.04, 0.05), Vector3(w + 0.26, 0.08, 0.15)],
			[Vector3(-w * 0.5 - 0.04, 0, 0.03), Vector3(0.09, h, 0.09)], [Vector3(w * 0.5 + 0.04, 0, 0.03), Vector3(0.09, h, 0.09)],
			[Vector3(0, 0, 0.028), Vector3(0.055, h, 0.045)], [Vector3(0, h * 0.18, 0.028), Vector3(w, 0.045, 0.045)]]:
		fr.box(xf * (e[0] as Vector3), e[1], b)
	var y := 0.0 if lit else 2.0
	s.g("window").quad(xf * Vector3(-w * 0.5, h * 0.5, 0.015), xf * Vector3(w * 0.5, h * 0.5, 0.015), xf * Vector3(w * 0.5, -h * 0.5, 0.015), xf * Vector3(-w * 0.5, -h * 0.5, 0.015),
		(b * Vector3.BACK).normalized(), Vector2(no + 0.001, y + 0.001), Vector2(no + 0.999, y + 0.999))
	if shutters != "":
		for sg: float in [-1.0, 1.0]:
			var c := Vector3(sg * (w * 0.75 + 0.10), 0, 0.035)
			s.g(shutters).box(xf * c, Vector3(w * 0.5, h + 0.08, 0.045), b)
			for k: float in [-0.3, 0.3]:
				s.g(shutters).box(xf * (c + Vector3(0, h * k, 0.032)), Vector3(w * 0.44, 0.09, 0.025), b)


## Brettertür mit Beschlägen.
static func door(s: Stack, xf: Transform3D, w: float, h: float, col: String = "brown", frame: String = "dark") -> void:
	var b := xf.basis
	var n := maxi(int(w / 0.18), 3)
	for i in n:
		s.g(col).box(xf * Vector3(-w * 0.5 + (i + 0.5) * w / n, h * 0.5, 0.03), Vector3(w / n - 0.012, h, 0.05), b)
	for y: float in [0.22, 0.78]:
		s.g(frame).box(xf * Vector3(0, h * y, 0.065), Vector3(w * 0.94, 0.13, 0.03), b)
	for e: Array in [[Vector3(-w * 0.5 - 0.07, h * 0.5, 0.05), Vector3(0.14, h + 0.14, 0.14)], [Vector3(w * 0.5 + 0.07, h * 0.5, 0.05), Vector3(0.14, h + 0.14, 0.14)],
			[Vector3(0, h + 0.07, 0.05), Vector3(w + 0.28, 0.16, 0.16)]]:
		s.g(frame).box(xf * (e[0] as Vector3), e[1], b)
	s.g("iron").tube(xf * Vector3(w * 0.36, h * 0.46, 0.06), xf * Vector3(w * 0.36, h * 0.46, 0.13), 0.022, 0.022, 8, true)


## Fotoscans haben oft 100 000 Dreiecke und mehr. Hier wird die feinste vom Import erzeugte Stufe genommen,
## die mit max_tris auskommt (Name -> Obergrenze je Netz).
static func lighten(limits: Dictionary) -> void:
	for key: String in limits:
		for p in Props.parts(key):
			if p.has("light"):
				continue
			p["light"] = true
			var src := p["mesh"] as Mesh
			var info := RenderingServer.mesh_get_surface(src.get_rid(), 0)
			if src.get_surface_count() != 1 or info.is_empty():
				continue
			var want: int = int(limits[key]) * 3
			if int(info.get("index_count", 0)) <= want:
				continue
			for l: Dictionary in info.get("lods", []):
				var raw: PackedByteArray = l["index_data"]
				var wide := int(info["vertex_count"]) > 65536
				var n := raw.size() / (4 if wide else 2)
				if n > want:
					continue
				var idx := PackedInt32Array()
				idx.resize(n)
				for i in n:
					idx[i] = raw.decode_u32(i * 4) if wide else raw.decode_u16(i * 2)
				var arr := src.surface_get_arrays(0)
				arr[Mesh.ARRAY_INDEX] = idx
				var m := ArrayMesh.new()
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				m.surface_set_material(0, src.surface_get_material(0))
				p["mesh"] = m
				break


# --- Aufstellen -------------------------------------------------------------------------------

## Modell mit Kollision auf dem Gelände.
static func place(n: Node3D, key: String, x: float, z: float, yaw: float, sel: String = "", s: float = 1.0, col: bool = true, dy: float = 0.0) -> void:
	var y := Maps.height_at(x, z) + dy
	Props.add(n, key, YardKit.at(x, y, z, yaw, s), sel)
	if col:
		var sz := Props.aabb(key, sel).size * s
		YardKit.box_body(n, Vector3(x, y + sz.y * 0.5, z), sz, yaw)
		Maps.solid(x, z, sz.x * 0.5, sz.z * 0.5, yaw, "low")


## Felsbrocken, etwas eingegraben und beliebig gedreht. Kollision als passende Kugelform aus den Netzpunkten.
static func rock(n: Node3D, key: String, x: float, z: float, yaw: float, s: float, sink: float = 0.18, solid: bool = true, tilt := Vector3.ZERO) -> void:
	var bb := Props.aabb(key)
	var b := Basis(Vector3.UP, yaw) * Basis.from_euler(tilt)
	var y := Maps.height_at(x, z) - bb.size.y * s * sink
	var xf := Transform3D(b.scaled(Vector3.ONE * s), Vector3(x, y, z))
	Props.add(n, key, xf)
	if key == "nb5":
		tint(n.get_child(n.get_child_count() - 1), Color(0.86, 0.62, 0.45))
	if not solid:
		return
	var k := "hull/" + key
	if not _mesh.has(k):
		var pts := PackedVector3Array()
		var off := -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
		for p in Props.parts(key):
			var arr := (p["mesh"] as Mesh).surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			# äußerste Punkte in 42 Richtungen
			for i in 42:
				var a := TAU * i * 0.618034
				var yy := 1.0 - 2.0 * (i + 0.5) / 42.0
				var d := Vector3(cos(a) * sqrt(1.0 - yy * yy), yy, sin(a) * sqrt(1.0 - yy * yy))
				var best := -INF
				var at := Vector3.ZERO
				for q in range(0, v.size(), maxi(v.size() / 4000, 1)):
					var t := v[q].dot(d)
					if t > best:
						best = t
						at = v[q]
				pts.append((p["xf"] as Transform3D) * at + off)
		_mesh[k] = pts
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	var sp := PackedVector3Array()
	for p: Vector3 in _mesh[k]:
		sp.append(xf * p)
	cv.points = sp
	cs.shape = cv
	body.add_child(cs)
	n.add_child(body)
	Maps.solid(x, z, bb.size.x * s * 0.46, bb.size.z * s * 0.46, yaw, "tank", Color(0.50, 0.40, 0.30))


## Helle oder graue Steine an den Sandstein der Schlucht angleichen (nur Goldmine).
static func tint(o: Node, c: Color) -> void:
	if Maps.current != Maps.MINE:
		return
	if o is MeshInstance3D:
		var mi := o as MeshInstance3D
		var src := mi.get_active_material(0)
		if src is BaseMaterial3D:
			var k := "tint%d/%s" % [src.get_instance_id(), c.to_html()]
			if not _mat.has(k):
				var m := src.duplicate() as BaseMaterial3D
				m.albedo_color = c
				_mat[k] = m
			mi.material_override = _mat[k]
	for q in o.get_children():
		tint(q, c)


## Zufallswerte für gold.gdshaderinc: G ist R, um (37, 17) versetzt = die nächste Schicht.
static func gold_noise() -> ImageTexture:
	if not _mat.has("goldnoise"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 79
		var v := PackedByteArray()
		for i in 4096:
			v.append(rng.randi() % 256)
		var d := PackedByteArray()
		for y in 64:
			for x in 64:
				d.append(v[y * 64 + x])
				d.append(v[((y + 17) % 64) * 64 + (x + 37) % 64])
		_mat["goldnoise"] = ImageTexture.create_from_image(Image.create_from_data(64, 64, false, Image.FORMAT_RG8, d))
	return _mat["goldnoise"]


## Goldadern über einem Felsen (als zweite Schicht auf dem vorhandenen Material).
static func vein(n: Node, amount: float, scale: float = 1.9) -> void:
	var k := "vein%.2f/%.1f" % [amount, scale]
	if not _mat.has(k):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/gold_vein.gdshader")
		m.set_shader_parameter("amount", amount)
		m.set_shader_parameter("scale", scale)
		m.set_shader_parameter("gold_noise", gold_noise())
		_mat[k] = m
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_overlay = _mat[k]
	for c in n.get_children():
		vein(c, amount, scale)


## Schneehaube über allem unter n (als zweite Schicht auf den vorhandenen Materialien).
static func snow_on(n: Node, amount: float = 1.0) -> void:
	var k := "cap%.2f" % amount
	if not _mat.has(k):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/snow_cap.gdshader")
		m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
		m.set_shader_parameter("s_n", YardKit.tex("snow", "n"))
		m.set_shader_parameter("amount", amount)
		_mat[k] = m
	if n is GeometryInstance3D and not (n is GPUParticles3D) and not (n is Label3D):
		(n as GeometryInstance3D).material_overlay = _mat[k]
	for c in n.get_children():
		snow_on(c, amount)


static func omni(parent: Node3D, at: Vector3, c: Color, e: float, r: float, fade: float = 70.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.3
	l.light_size = 0.15
	l.light_specular = 0.25
	l.light_volumetric_fog_energy = 0.8
	l.distance_fade_enabled = true
	l.distance_fade_begin = fade
	l.distance_fade_length = 15.0
	parent.add_child(l)
	return l


## Bretterschanze auf Holzböcken (Fahrtrichtung -Z).
static func kicker(parent: Node3D, pos: Vector3, yaw: float, w: float = 3.6, l: float = 5.4, h: float = 1.25) -> void:
	var s := Stack.new()
	var n := 18
	var sl := Vector3(0, h, -l).normalized()
	var up := Vector3(0, l, h).normalized()
	var b := Basis(Vector3.RIGHT, up, -sl)
	for i in n:
		var f := (i + 0.5) / n
		var c := Vector3(0.03 * sin(i * 7.0), h * f, l * 0.5 - l * f) - up * 0.03
		s.g("deck").box(c, Vector3(w + 0.10 * sin(i * 3.3), 0.06, l / n - 0.012), b, Vector2(i * 0.37, i * 0.26))
	for sx: float in [-1.0, 0.0, 1.0]:
		var x := sx * (w * 0.5 - 0.12)
		beam(s.g("beam"), Vector3(x, -0.08, l * 0.5), Vector3(x, h - 0.12, -l * 0.5 + 0.05), 0.12, 0.16)
		for i in range(1, 5):
			var f := i / 4.0
			beam(s.g("beam"), Vector3(x, -0.05, l * (0.5 - f) + 0.06), Vector3(x, h * f - 0.12, l * (0.5 - f) + 0.06), 0.12)
	beam(s.g("beam"), Vector3(-w * 0.5, 0.1, -l * 0.5 + 0.12), Vector3(w * 0.5, h - 0.2, -l * 0.5 + 0.12), 0.06, 0.14)
	beam(s.g("beam"), Vector3(w * 0.5, 0.1, -l * 0.5 + 0.12), Vector3(-w * 0.5, h - 0.2, -l * 0.5 + 0.12), 0.06, 0.14)
	var root := Node3D.new()
	root.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	parent.add_child(root)
	s.flush(root)
	YardKit.wedge_collider(PackedVector3Array([Vector3(-w * 0.5, 0, l * 0.5), Vector3(w * 0.5, 0, l * 0.5), Vector3(w * 0.5, h, -l * 0.5), Vector3(-w * 0.5, h, -l * 0.5),
		Vector3(-w * 0.5, -0.3, -l * 0.5), Vector3(w * 0.5, -0.3, -l * 0.5), Vector3(-w * 0.5, -0.3, l * 0.5), Vector3(w * 0.5, -0.3, l * 0.5)]), root)


## Holzsteg/Brücke zwischen zwei Punkten auf gleicher Höhe. Liefert nichts, stellt Bohlen, Geländer, Böcke und Kollision auf.
static func bridge(parent: Node3D, a: Vector3, b: Vector3, w: float, bents: Array, rail: bool = true) -> void:
	var s := Stack.new()
	var d := b - a
	var l := d.length()
	var root := Node3D.new()
	root.transform = Transform3D(Basis(Vector3.UP, -atan2(d.z, d.x)), a)
	parent.add_child(root)
	var n := int(l / 0.24)
	for i in n:
		var x := (i + 0.5) * l / n
		s.g("plank").box(Vector3(x, -0.03 + 0.006 * sin(i * 5.1), 0.04 * sin(i * 2.7)), Vector3(l / n - 0.014, 0.06, w),
			Basis(Vector3.UP, 0.008 * sin(i * 9.0)), Vector2(i * 0.31, i * 0.17))
	for z: float in [-w * 0.36, 0.0, w * 0.36]:
		beam(s.g("beam"), Vector3(0, -0.22, z), Vector3(l, -0.22, z), 0.2, 0.3)
	for sg: float in [-1.0, 1.0]:
		var z := sg * (w * 0.5 - 0.06)
		if rail:
			var k := int(round(l / 2.0))
			for i in k + 1:
				var x := l * i / k
				beam(s.g("post"), Vector3(x, -0.35, z), Vector3(x, 1.05, z), 0.13)
			beam(s.g("beam"), Vector3(-0.1, 1.0, z), Vector3(l + 0.1, 1.0, z), 0.10, 0.14)
			beam(s.g("beam"), Vector3(0, 0.52, z), Vector3(l, 0.52, z), 0.05, 0.14)
			YardKit.box_body(root, Vector3(l * 0.5, 0.45, z), Vector3(l, 1.3, 0.14))
	var inv := root.transform.affine_inverse()
	for t: float in bents:  # Böcke bis auf den Grund
		var x := l * t
		for sg: float in [-1.0, 1.0]:
			var top := Vector3(x, -0.36, sg * w * 0.38)
			var gx := root.transform * Vector3(x, 0, sg * w * 0.62)
			var foot := inv * Vector3(gx.x, Maps.height_at(gx.x, gx.z) - 0.3, gx.z)
			beam(s.g("post"), top, foot, 0.24)
			var c := root.transform * ((top + foot) * 0.5)
			YardKit.box_body(parent, c, Vector3(0.34, absf(top.y - foot.y), 0.5), root.rotation.y)
			beam(s.g("beam"), Vector3(top.x, top.y - 0.2, top.z), Vector3(foot.x, foot.y + 0.5, -foot.z), 0.06, 0.16)
		beam(s.g("post"), Vector3(x, -0.46, -w * 0.55), Vector3(x, -0.46, w * 0.55), 0.24)
	s.flush(root)
	YardKit.box_body(root, Vector3(l * 0.5, -0.12, 0), Vector3(l, 0.24, w))


# --- Tannen --------------------------------------------------------------------------------------

static func fir_material(snow: float) -> ShaderMaterial:
	var k := "fir%.2f" % snow
	if not _mat.has(k):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/fir.gdshader")
		m.set_shader_parameter("twig", load("res://assets/t/fir/twig.png"))
		m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
		m.set_shader_parameter("snow", snow)
		_mat[k] = m
	return _mat[k]


## Tanne, 10 m hoch, aus gebogenen Ästen. detail 0 = fern, 1 = nah
static func fir_mesh(seed_v: int, detail: int, snow: float = 1.0) -> ArrayMesh:
	var k := "fir%d/%d/%.1f" % [seed_v, detail, snow]
	if _mesh.has(k):
		return _mesh[k]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 77 + 5
	var hgt := 10.0
	var wide := rng.randf_range(2.1, 2.7)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var whorls := 24 if detail > 0 else 11
	var seg := 3 if detail > 0 else 1
	for i in whorls:
		var f := float(i) / whorls
		var y := lerpf(0.7, hgt - 0.35, pow(f, 0.88))
		var len := wide * pow(1.0 - f, 0.82) * rng.randf_range(0.90, 1.10) + 0.22
		var cnt := (int(lerpf(9.0, 5.0, f))) if detail > 0 else (6 if f < 0.6 else 4)
		var a0 := rng.randf() * TAU
		for q in cnt:
			var a := a0 + TAU * q / cnt + rng.randf_range(-0.22, 0.22)
			var out := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-sin(a), 0, cos(a))
			var ln := len * rng.randf_range(0.82, 1.12)
			var hw := ln * (0.40 if detail > 0 else 0.52) + 0.06
			var droop := lerpf(0.34, -0.25, f) + rng.randf_range(-0.06, 0.06)
			var u0 := 0.5 if rng.randf() < 0.5 else 0.0
			var rnd := rng.randf()
			var yb := y + rng.randf_range(-0.5, 0.5) * hgt / whorls * (0.9 if detail > 0 else 0.4)
			side = (side + Vector3.UP * rng.randf_range(-0.30, 0.30)).normalized()  # Äste stehen nie ganz gerade
			var base := v.size()
			for s in seg + 1:
				var t := float(s) / seg
				var p := Vector3(0, yb, 0) + out * ln * t + Vector3(0, -droop * ln * t + 0.16 * ln * t * t, 0)
				var up := (Vector3.UP + out * (droop - 0.32 * t)).normalized()
				for w: float in [-1.0, 0.0, 1.0]:
					v.append(p + side * w * hw - up * absf(w) * hw * 0.30)
					n.append((up + side * w * 0.45 + out * 0.25).normalized())
					uv.append(Vector2(u0 + 0.25 + w * 0.245, 0.995 - t * 0.99))
					c.append(Color(0.12 + 0.88 * t * (1.0 - 0.3 * f), rnd, 0.55 + 0.3 * f))
			for s in seg:
				for w in 2:
					var o := base + s * 3 + w
					idx.append_array(PackedInt32Array([o, o + 4, o + 1, o, o + 3, o + 4]))
	# Wipfel
	for q in 3:
		var side := Vector3(cos(q * PI / 3.0), 0, sin(q * PI / 3.0))
		var base := v.size()
		for e: Array in [[-1, 0], [1, 0], [1, 1], [-1, 1]]:
			v.append(Vector3(0, hgt - 1.0 + e[1] * 1.25, 0) + side * e[0] * 0.32)
			n.append((Vector3.UP + side * e[0] * 0.4).normalized())
			uv.append(Vector2(0.25 + e[0] * 0.2, 0.95 - e[1] * 0.9))
			c.append(Color(0.7, 0.6, 1.0))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, fir_material(snow))
	if detail > 0:
		var tr := Geo.new()
		tr.tube(Vector3(0, -0.4, 0), Vector3(0, hgt - 0.6, 0), 0.19, 0.03, 9)
		tr.commit(m, YardKit.pbr("log", 0.6, Color(0.9, 0.78, 0.66), 0, 1.0, 0.0))
	_mesh[k] = m
	return m


# --- Gleise ----------------------------------------------------------------------------------------

## Schwellen und Schienen entlang einer Kurve (Punkte alle 0,25 m).
static func rails(parent: Node3D, pts: PackedVector3Array, gauge: float = 0.76) -> void:
	var tie: Array[Transform3D] = []
	var g := Geo.new()
	g.rust = 0.5
	var acc := 0.0
	for i in range(1, pts.size()):
		acc += pts[i].distance_to(pts[i - 1])
		if acc > 0.72:
			acc = 0.0
			var d := (pts[i] - pts[i - 1]).normalized()
			tie.append(Transform3D(Basis.looking_at(d, Vector3.UP) * Basis(Vector3.UP, 0.05 * sin(i * 7.0)), pts[i] + Vector3(0, -0.015, 0)))
	if not _mesh.has("tie"):
		var t := Geo.new()
		beam(t, Vector3(-0.72, 0, 0), Vector3(0.72, 0, 0), 0.2, 0.09)
		_mesh["tie"] = t.commit(null, mat("beam"))
	YardKit.multi(parent, "Ties", _mesh["tie"], null, tie)
	for sg: float in [-1.0, 1.0]:
		var i := 0
		while i < pts.size() - 1:
			var j := mini(i + 4, pts.size() - 1)
			var side_a := _side(pts, i) * sg * gauge * 0.5
			var side_b := _side(pts, j) * sg * gauge * 0.5
			beam(g, pts[i] + side_a + Vector3(0, 0.055, 0), pts[j] + side_b + Vector3(0, 0.055, 0), 0.05, 0.07)
			i = j
	YardKit.inst(parent, g.commit(null, mat("rust")), Transform3D.IDENTITY)


static func _side(p: PackedVector3Array, i: int) -> Vector3:
	var d := p[mini(i + 2, p.size() - 1)] - p[maxi(i - 2, 0)]
	return Vector3(-d.z, 0, d.x).normalized()
