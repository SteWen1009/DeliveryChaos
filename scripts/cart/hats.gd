class_name Hats
extends RefCounted
## Alle Kopfbedeckungen: Liste mit der Zahl abgelieferter Bomben, ab der man sie tragen darf, und ihr Aufbau.
## Maße in Metern im Sitz der Kopfbedeckung (Rider.HAT_SEAT): Augen bei y = 0,04, Scheitel bei 0,17, z zeigt zum Gesicht.

## need = so viele Bomben muss man insgesamt abgeliefert haben (Progress). bare = der Kopf darunter ist verdeckt
const LIST: Array[Dictionary] = [
	{"id": "ohne", "name": "OHNE", "need": 0, "text": "Frische Luft um die Ohren."},
	{"id": "helm", "name": "BAUHELM", "need": 2, "text": "Hilft gegen alles. Außer Bomben."},
	{"id": "fischer", "name": "FISCHERHUT", "need": 5, "text": "Petri Heil und Zünder kühl."},
	{"id": "wolle", "name": "BOMMELMÜTZE", "need": 9, "text": "Von Oma gestrickt, in deiner Farbe."},
	{"id": "kappe", "name": "BASEBALLKAPPE", "need": 14, "text": "Teamfarbe, Schirm nach vorn."},
	{"id": "stroh", "name": "STROHHUT", "need": 20, "text": "Leicht entflammbar. Gute Idee."},
	{"id": "cowboy", "name": "COWBOYHUT", "need": 27, "text": "Der schnellste Wagen im Westen."},
	{"id": "zylinder", "name": "ZYLINDER", "need": 35, "text": "Für gehobene Sprengungen."},
	{"id": "koch", "name": "KOCHMÜTZE", "need": 43, "text": "Heute gibt es C4 überbacken."},
	{"id": "nikolaus", "name": "NIKOLAUSMÜTZE", "need": 52, "text": "Ho, ho, BUMM."},
	{"id": "flieger", "name": "FLIEGERHELM", "need": 62, "text": "Falls du unfreiwillig abhebst."},
	{"id": "wikinger", "name": "WIKINGERHELM", "need": 72, "text": "Nach Walhalla bitte links abbiegen."},
	{"id": "krone", "name": "KRONE", "need": 83, "text": "König der Kuriere."},
	{"id": "party", "name": "PARTYHUT", "need": 95, "text": "Geknallt wird später."},
	{"id": "topf", "name": "KOCHTOPF", "need": 108, "text": "Umgedreht passt er perfekt."},
	{"id": "propeller", "name": "PROPELLERMÜTZE", "need": 122, "text": "Je schneller du fährst, desto schneller dreht sie."},
	{"id": "eimer", "name": "HOLZEIMER", "need": 136, "text": "Der Henkel hält ihn fest."},
	{"id": "tuete", "name": "PAPIERTÜTE", "need": 151, "text": "Keiner weiß, wer du bist."},
	{"id": "maske", "name": "GASMASKE", "need": 167, "text": "Riecht nach Gummi und Angst."},
	{"id": "kegel", "name": "VERKEHRSHÜTCHEN", "need": 184, "text": "Vorsicht, Baustelle im Kopf."},
	{"id": "kaktus", "name": "TOPFPFLANZE", "need": 202, "text": "Nicht vergessen zu gießen."},
	{"id": "poempel", "name": "PÖMPEL", "need": 220, "text": "Sitzt bombenfest."},
	{"id": "ente", "name": "QUIETSCHEENTE", "need": 240, "text": "Quak."},
	{"id": "torte", "name": "ERDBEERTORTE", "need": 260, "text": "Alles Gute zum Überleben!"},
	{"id": "ratte", "name": "KÜCHENRATTE", "need": 282, "text": "Sie lenkt. Du schiebst nur."},
	{"id": "katze", "name": "BETONKATZE", "need": 305, "text": "Vier Kilo reine Verachtung."},
	{"id": "scifi", "name": "RAUMHELM", "need": 330, "text": "Aus der Zukunft, ohne Rückgaberecht."},
	{"id": "kuerbis", "name": "KÜRBISKOPF", "need": 355, "text": "Leuchtet von innen."},
	{"id": "loewe", "name": "LÖWENKOPF", "need": 382, "bare": true, "text": "Echt Bronze. Dein Nacken wird es merken."},
	{"id": "pferd", "name": "PFERDEKOPF", "need": 410, "bare": true, "text": "Eine Pferdestärke mehr."},
	{"id": "fisch", "name": "GOLDFISCHGLAS", "need": 440, "text": "Luft anhalten!"},
	{"id": "disco", "name": "DISCOKUGEL", "need": 475, "bare": true, "text": "Die Party geht mit dir mit."},
	{"id": "hai", "name": "HAI", "need": 510, "text": "Er hat dich schon halb gegessen."},
	{"id": "elefant", "name": "ELEFANTENHUT", "need": 550, "text": "Mit Rüssel. Und Ohren. Und Würde."},
	{"id": "bombe", "name": "BOMBENKOPF", "need": 600, "bare": true, "text": "Du bist jetzt die Bombe."},
]

const RX := 0.098  ## halbe Kopfbreite mit etwas Luft
const RZ := 0.118
const CZ := -0.007

static var _mesh: Dictionary = {}
static var _mat: Dictionary = {}


## Nummer zu einem Namen, 0 wenn es ihn nicht gibt.
static func find(id: String) -> int:
	for i in LIST.size():
		if LIST[i]["id"] == id:
			return i
	return 0


static func hides_head(id: int) -> bool:
	return bool(LIST[id].get("bare", false))


static func make(id: int) -> Hat:
	var h := Hat.new()
	h.name = "Hat"
	match str(LIST[id]["id"]):
		"helm": _helm(h)
		"fischer": _prop(h, "hfish", Transform3D(Basis(Vector3.RIGHT, -0.06).scaled(Vector3.ONE * 1.16), Vector3(0, 0.052, CZ)))
		"wolle": _wolle(h)
		"kappe": _kappe(h)
		"stroh": _stroh(h)
		"cowboy": _cowboy(h)
		"zylinder": _zylinder(h)
		"koch": _koch(h, Transform3D.IDENTITY)
		"nikolaus": _nikolaus(h)
		"flieger": _flieger(h)
		"wikinger": _wikinger(h)
		"krone": _krone(h)
		"party": _party(h)
		"topf": _prop(h, "hpot", Transform3D(Basis(Vector3.RIGHT, PI - 0.10).scaled(Vector3.ONE * 1.27), Vector3(0, 0.222, 0.004)), "pot_enamel_01_base")
		"propeller": _propeller(h)
		"eimer": _eimer(h)
		"tuete": _tuete(h)
		"maske": _maske(h)
		"kegel": YardKit.inst(h, YardKit.cone_mesh(), Transform3D((Basis(Vector3.RIGHT, -0.05) * Basis(Vector3.BACK, 0.05)).scaled(Vector3.ONE * 0.80), Vector3(0, 0.090, CZ)))
		"kaktus": _prop(_stand(h, 0.146), "hplant", Transform3D(Basis.from_scale(Vector3.ONE * 1.3)))
		"poempel": _prop(_stand(h, 0.104, 0.014), "hplung", Transform3D(Basis.from_scale(Vector3.ONE * 1.25)))
		"ente": _prop(_stand(h, 0.136, 0.018), "hduck", Transform3D(Basis.from_scale(Vector3.ONE * 1.0)))
		"torte": _torte(h)
		"ratte": _ratte(h)
		"katze": _prop(_stand(h, 0.144, 0.004), "hcat", Transform3D(Basis.from_scale(Vector3.ONE * 1.05)))
		"scifi": _prop(h, "hsci", Transform3D(Basis.from_scale(Vector3.ONE * 0.142), Vector3(0, 0.028, 0.0)), "", false)
		"kuerbis": _kuerbis(h)
		"loewe": _loewe(h)
		"pferd": YardKit.inst(h, _cut("hhorse", 0.074), Transform3D(Basis.from_scale(Vector3(1.6, 1.35, 1.45)), Vector3(0.01, -0.250, -0.065)))
		"fisch": _fisch(h)
		"disco": _disco(h)
		"hai": _hai(h)
		"elefant": _elefant(h)
		"bombe": _bombe(h)
	return h


# --- Materialien ------------------------------------------------------------------------

## Stoff oder Leder: Gewebe aus dem Foto-Scan, Farbe frei.
static func cloth(kind: String, c: Color, scale: float = 5.0, rough: float = 1.0, bump: float = 1.0, photo: bool = false) -> ORMMaterial3D:
	var k := "%s%s%s%s%s" % [kind, c, scale, rough, bump]
	if not _mat.has(k):
		var m := ORMMaterial3D.new()
		m.albedo_color = c
		if photo:
			m.albedo_texture = YardKit.tex(kind, "c")
		m.normal_enabled = true
		m.normal_texture = YardKit.tex(kind, "n")
		m.normal_scale = bump
		m.orm_texture = YardKit.tex(kind, "r")
		m.roughness = rough
		m.metallic = 0.0
		m.uv1_scale = Vector3(scale, scale, scale)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.7
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mat[k] = m
	return _mat[k]


static func plain(c: Color, rough: float, metal: float = 0.0, painted: bool = false) -> StandardMaterial3D:
	var k := "p%s%s%s%s" % [c, rough, metal, painted]
	if not _mat.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		m.vertex_color_use_as_albedo = painted
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat[k] = m
	return _mat[k]


static func iron(c: Color, rough: float = 0.7) -> StandardMaterial3D:
	var k := "iron%s%s" % [c, rough]
	if not _mat.has(k):
		var m := Mats.photo("metal", c, 5.0, false, 1.0, rough, 0.8)
		m.metallic_texture = null
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat[k] = m
	return _mat[k]


static func gold() -> StandardMaterial3D:
	return plain(Color(1.0, 0.76, 0.33), 0.2, 1.0)


static func _hair() -> Texture2D:
	if not _mat.has("hairtex"):
		var im := Image.create(128, 128, true, Image.FORMAT_L8)
		var r := RandomNumberGenerator.new()
		r.seed = 9
		for y in 128:
			for x in 128:
				var f := r.randf()
				im.set_pixel(x, y, Color(f, f, f))
		im.generate_mipmaps()
		_mat["hairtex"] = ImageTexture.create_from_image(im)
	return _mat["hairtex"]


## Netz mit Fell: mehrere Schichten übereinander.
static func fur(parent: Node3D, mesh: Mesh, xf: Transform3D, c: Color, length: float, dense: float = 9.0) -> void:
	var k := "fur%s%s%s" % [c, length, dense]
	if not _mat.has(k):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/fur.gdshader")
		m.set_shader_parameter("tint", c)
		m.set_shader_parameter("hair", _hair())
		m.set_shader_parameter("len", length)
		m.set_shader_parameter("dense", dense)
		_mat[k] = m
	var n: int = [7, 10, 14, 18][clampi(Settings.lvl("detail"), 0, 3)]
	for i in n:
		var mi := YardKit.inst(parent, mesh, xf, _mat[k], i == 0 or i == n / 2)
		mi.set_instance_shader_parameter("layer", float(i) / (n - 1))


# --- Formen -----------------------------------------------------------------------------

## Fläche aus f(u, v) mit weichen Normalen; UV = (u * us, v * vs) in Metern.
static func surf(g: Geo, nu: int, nv: int, f: Callable, us: float = 0.6, vs: float = 0.2, col: Callable = Callable()) -> void:
	var p := PackedVector3Array()
	for j in nv + 1:
		for i in nu + 1:
			p.append(f.call(float(i) / nu, float(j) / nv))
	var w := nu + 1
	var ring := p[0].distance_to(p[nu]) < 0.0005 and p[(nv / 2) * w].distance_to(p[(nv / 2) * w + nu]) < 0.0005
	var base := g.verts.size()
	for j in nv + 1:
		for i in w:
			var k := j * w + i
			var il := i - 1 if i > 0 else (nu - 1 if ring else 0)
			var ir := i + 1 if i < nu else (1 if ring else nu)
			var du := p[j * w + ir] - p[j * w + il]
			var dv := p[mini(j + 1, nv) * w + i] - p[maxi(j - 1, 0) * w + i]
			if du.length() < 0.00002:  # Pol: Richtung vom Nachbarring nehmen
				var jj := clampi(j + (1 if j == 0 else -1), 0, nv)
				du = p[jj * w + ir] - p[jj * w + il]
			var n := du.cross(dv)
			g._v(p[k], n.normalized() if n.length() > 1e-12 else Vector3.UP, Vector2(us * i / nu, vs * j / nv))
			if col.is_valid():
				g.cols[g.cols.size() - 1] = col.call(float(i) / nu, float(j) / nv)
	for j in nv:
		for i in nu:
			var a := base + j * w + i
			var n := g.norms[a] + g.norms[a + 1] + g.norms[a + w] + g.norms[a + w + 1]
			g._tri(a, a + 1, a + w + 1, n)
			g._tri(a, a + w + 1, a + w, n)


## Punkt auf dem Kopfumfang (a = 0 vorn).
static func at(a: float, k: float, y: float, out: float = 0.0) -> Vector3:
	return Vector3(sin(a) * (RX * k + out), y, cos(a) * (RZ * k + out) + CZ)


## Haube über dem Kopf. front/back = Höhe des Randes, box: 1 = Halbkugel, kleiner = eckiger, bump(a, v) = Beule nach außen.
static func dome(g: Geo, front: float, back: float, top: float, out: float, box: float = 0.8, bump: Callable = Callable(), nu: int = 56, nv: int = 20,
		col: Callable = Callable()) -> void:
	surf(g, nu, nv, func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var t := v * PI * 0.5
		var k := pow(maxf(cos(t), 0.0), box)
		var y := lerpf(lerpf(back, front, 0.5 + 0.5 * cos(a)), top, pow(sin(t), 0.9))
		var o := out + (float(bump.call(a, v)) if bump.is_valid() else 0.0)
		return Vector3(sin(a) * (RX + o) * k, y, cos(a) * (RZ + o) * k + CZ), 0.66, 0.22, col)


## Wulst rund um den Kopf: h hoch, d dick.
static func roll(g: Geo, front: float, back: float, h: float, d: float, out: float, ribs: int = 0, box: float = 0.6) -> void:
	surf(g, 160 if ribs > 0 else 64, 12, func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var b := v * TAU
		var cb := signf(cos(b)) * pow(absf(cos(b)), box)
		var sb := signf(sin(b)) * pow(absf(sin(b)), box)
		var o := out + d * 0.5 + d * 0.5 * cb + (0.0024 * cos(a * ribs) * maxf(cb, 0.0) if ribs > 0 else 0.0)
		return at(a, 1.0, lerpf(back, front, 0.5 + 0.5 * cos(a)) + h * 0.5 + h * 0.5 * sb, o), 0.66, h * 2.2)


## Krempe: w(a) = Breite, rise(a, v) = Höhe über dem Ansatz. Ober- und Unterseite, t dick.
static func brim(g: Geo, y: float, out: float, w: Callable, rise: Callable, t: float = 0.004, front: float = 0.0) -> void:
	surf(g, 80, 24, func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var q := 1.0 - absf(v * 2.0 - 1.0)
		var up := -cos(v * PI) * t * 0.5
		return at(a, 1.0, y + front * cos(a) + float(rise.call(a, q)) + up, out + float(w.call(a)) * q), 0.8, 0.24)


static func ball(g: Geo, c: Vector3, r: Vector3, nu: int = 20, nv: int = 12) -> void:
	surf(g, nu, nv, func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var t := (v - 0.5) * PI
		return c + Vector3(sin(a) * cos(t) * r.x, sin(t) * r.y, cos(a) * cos(t) * r.z), r.x * TAU, r.y * PI)


## Schlauch entlang path(t) -> Vector3 mit Radius rad(t).
static func hose(g: Geo, path: Callable, rad: Callable, nu: int = 20, nv: int = 24, col: Callable = Callable()) -> void:
	surf(g, nu, nv, func(u: float, v: float) -> Vector3:
		var p: Vector3 = path.call(v)
		var d := ((path.call(minf(v + 0.01, 1.0)) as Vector3) - (path.call(maxf(v - 0.01, 0.0)) as Vector3)).normalized()
		var ref := Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP
		var x := ref.cross(d).normalized()
		var y := d.cross(x)
		var a := u * TAU
		return p + (x * cos(a) + y * sin(a)) * float(rad.call(v)), 0.2, 0.3, col)


static func bez(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return a.bezier_interpolate(b, c, d, t)


## Netz einmal bauen und merken.
static func _once(k: String, build: Callable) -> ArrayMesh:
	if not _mesh.has(k):
		_mesh[k] = build.call()
	return _mesh[k]


static func _put(p: Node3D, k: String, mat: Material, fill: Callable, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	return YardKit.inst(p, _once(k, func() -> ArrayMesh:
		var g := Geo.new()
		fill.call(g)
		return g.commit()), xf, mat)


## Teil, das die Spielerfarbe annimmt.
static func _tinted(h: Hat, mi: MeshInstance3D) -> void:
	var m := mi.material_override.duplicate() as Material
	mi.material_override = m
	h.tints.append(m)


static func _prop(p: Node3D, key: String, xf: Transform3D, sel: String = "", center: bool = true) -> void:
	Props.add(p, key, xf, sel, center)


## Stellplatz oben auf dem Kopf für alles, was dort balanciert und wackelt.
static func _stand(h: Hat, y: float, soft: float = 0.012) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, y, CZ)
	h.add_child(n)
	h.sway(n, soft, 90.0, 4.5, 0.42)
	return n


## Modell ohne alles unterhalb von y0 (Sockel der Büsten).
static func _cut(key: String, y0: float) -> ArrayMesh:
	return _once("cut" + key, func() -> ArrayMesh:
		var out := ArrayMesh.new()
		for p: Dictionary in Props.parts(key):
			var m: Mesh = p["mesh"]
			for s in m.get_surface_count():
				var a := m.surface_get_arrays(s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				var keep := PackedInt32Array()
				var xf: Transform3D = p["xf"]
				for i in range(0, ix.size(), 3):
					if maxf((xf * v[ix[i]]).y, maxf((xf * v[ix[i + 1]]).y, (xf * v[ix[i + 2]]).y)) > y0:
						keep.append_array([ix[i], ix[i + 1], ix[i + 2]])
				a[Mesh.ARRAY_INDEX] = keep
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
				var mat := m.surface_get_material(s).duplicate() as BaseMaterial3D
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				out.surface_set_material(out.get_surface_count() - 1, mat)
		return out)


# --- Die Kopfbedeckungen ------------------------------------------------------------------

static func _helm(h: Hat) -> void:
	var mesh := _once("helm", func() -> ArrayMesh:
		var n := (load("res://assets/rider/man.fbx") as PackedScene).instantiate()
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		var a := mi.mesh.surface_get_arrays(2)
		n.free()
		var seat: Vector3 = Rider.HAT_SEAT[0][0]
		var turn := Basis(Vector3.RIGHT, -PI * 0.5)  # die Vorlage hat z oben
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var no: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ta: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in v.size():
			v[i] = turn * v[i] - seat
			no[i] = turn * no[i]
			var t := turn * Vector3(ta[i * 4], ta[i * 4 + 1], ta[i * 4 + 2])
			ta[i * 4] = t.x
			ta[i * 4 + 1] = t.y
			ta[i * 4 + 2] = t.z
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = no
		a[Mesh.ARRAY_TANGENT] = ta
		a[Mesh.ARRAY_BONES] = null
		a[Mesh.ARRAY_WEIGHTS] = null
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return out)
	if not _mat.has("helm"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/rider.gdshader")
		m.set_shader_parameter("helmet", true)
		for k: Array in [["alb", "helmet_c"], ["nrm", "helmet_n"], ["spc", "helmet_s"]]:
			m.set_shader_parameter(k[0], load("res://assets/rider/%s.jpg" % k[1]))
		_mat["helm"] = m
	_tinted(h, YardKit.inst(h, mesh, Transform3D.IDENTITY, _mat["helm"]))


static func _wolle(h: Hat) -> void:
	_tinted(h, _put(h, "wolle", cloth("knit", Color.WHITE, 7.0, 1.0, 1.6), func(g: Geo) -> void:
		dome(g, 0.085, 0.045, 0.196, 0.008, 0.72, func(a: float, v: float) -> float:
			return 0.0022 * cos(a * 52.0) * (1.0 - v) + 0.006 * sin(a * 2.0 + 1.0) * v * (1.0 - v), 208)))
	_put(h, "wollrand", cloth("knit", Color(0.80, 0.78, 0.74), 7.0, 1.0, 1.6), func(g: Geo) -> void:
		roll(g, 0.066, 0.026, 0.056, 0.015, 0.006, 52))
	_bommel(h, Vector3(0, 0.190, CZ), 0.026, Color(0.82, 0.80, 0.76), 0.022)


static func _bommel(h: Hat, p: Vector3, r: float, c: Color, length: float) -> Node3D:
	var n := Node3D.new()
	n.position = p
	h.add_child(n)
	fur(n, _once("ball%s" % r, func() -> ArrayMesh:
		var g := Geo.new()
		ball(g, Vector3.ZERO, Vector3.ONE * r, 28, 18)
		return g.commit()), Transform3D(Basis.IDENTITY, Vector3(0, r, 0)), c, length, 9.0)
	h.sway(n, 0.03, 160.0, 5.0, 0.6)
	return n


## Schirm einer Kappe.
static func _visor(g: Geo, y: float, l: float, half: float = 1.05) -> void:
	surf(g, 30, 14, func(u: float, v: float) -> Vector3:
		var s := u * 2.0 - 1.0
		var a := s * half
		var q := 1.0 - absf(v * 2.0 - 1.0)
		var o := l * sqrt(maxf(1.0 - pow(absf(s), 2.6), 0.0)) * q
		var p := at(a, 1.0, y, 0.003)
		p.z += o
		p.x *= 1.0 - 0.10 * q
		p.y += -0.020 * q - 0.026 * s * s - cos(v * PI) * 0.0022
		return p, 0.25, 0.17)


## Punkt auf der Kappenstirn, x/y in Metern um die Mitte des Aufnähers.
static func _on_cap(x: float, y: float, out: float) -> Vector3:
	var v := 0.42 + y / 0.17
	var a := x / 0.105
	var t := v * PI * 0.5
	var k := pow(cos(t), 0.70)
	return Vector3(sin(a) * (RX + 0.0062 + out) * k, lerpf(0.074, 0.181, pow(sin(t), 0.9)) + out * 0.5, cos(a) * (RZ + 0.0085 + out) * k + CZ)


static func _patch_on_cap(g: Geo, r: float, x: float, y: float, out: float) -> void:
	surf(g, 32, 6, func(u: float, v: float) -> Vector3:
		var q := (1.0 - v) * r
		return _on_cap(x + sin(u * TAU) * q, y - cos(u * TAU) * q, out * smoothstep(0.0, 0.18, v)), 0.2, 0.03)


static func _kappe(h: Hat) -> void:
	_tinted(h, _put(h, "kappe", cloth("cotton", Color.WHITE, 9.0, 0.95, 1.2), func(g: Geo) -> void:
		dome(g, 0.074, 0.040, 0.181, 0.006, 0.70, func(a: float, v: float) -> float:
			var s := absf(fposmod(a / TAU * 6.0 + 0.5, 1.0) - 0.5)
			return -0.0022 * exp(-pow(s / 0.035, 2.0)) + 0.004 * (1.0 - v) * maxf(cos(a), 0.0), 96)
		_visor(g, 0.076, 0.082)
		ball(g, Vector3(0, 0.182, CZ), Vector3(0.009, 0.005, 0.009), 14, 8)))
	# aufgestickte Bombe
	_put(h, "stick_w", cloth("terry", Color(0.86, 0.86, 0.84), 14.0), func(g: Geo) -> void:
		_patch_on_cap(g, 0.030, 0.0, 0.0, 0.0016))
	_put(h, "stick_s", cloth("terry", Color(0.03, 0.03, 0.035), 14.0), func(g: Geo) -> void:
		_patch_on_cap(g, 0.0155, -0.003, -0.004, 0.0028)
		hose(g, func(t: float) -> Vector3: return _on_cap(0.004 + 0.012 * t, 0.010 + 0.011 * sin(t * 2.2), 0.003), func(_t: float) -> float: return 0.0021, 8, 10))


static func _band(h: Hat, k: String, mat: Material, y0: float, y1: float, out: float, grow: float = 0.0) -> void:
	_put(h, k, mat, func(g: Geo) -> void:
		surf(g, 72, 6, func(u: float, v: float) -> Vector3:
			return at(u * TAU, 1.0, lerpf(y0, y1, v), out + grow * v + 0.0022 * sin(v * PI)), 0.66, y1 - y0))


static func _stroh(h: Hat) -> void:
	var straw := cloth("hess", Color(1.0, 0.86, 0.60), 6.0, 0.85, 1.6, true)
	_put(h, "stroh", straw, func(g: Geo) -> void:
		dome(g, 0.070, 0.066, 0.192, 0.007, 0.42, func(a: float, v: float) -> float:
			return 0.0012 * sin(v * 95.0) + 0.0012 * sin(a * 5.0 + v * 3.0), 72, 44)
		brim(g, 0.071, 0.006, func(a: float) -> float: return 0.118 + 0.006 * sin(a * 3.0 + 1.0),
			func(a: float, q: float) -> float: return 0.0012 * sin(q * 62.0) - 0.013 * q * q * (0.5 + 0.5 * cos(a * 2.0)) + 0.012 * q * q * sin(a * 3.0 + 0.7) + 0.004 * q * sin(a * 7.0)))
	_band(h, "strohband", cloth("cotton", Color(0.42, 0.03, 0.035), 9.0), 0.076, 0.106, 0.009)


static func _cowboy(h: Hat) -> void:
	var skin := cloth("suede", Color(0.30, 0.155, 0.075), 5.0, 0.95, 1.4)
	_put(h, "cowboy", skin, func(g: Geo) -> void:
		surf(g, 88, 34, func(u: float, v: float) -> Vector3:
			var a := u * TAU
			var t := v * PI * 0.5
			var k := pow(maxf(cos(t), 0.0), 0.40)
			var hh := pow(sin(t), 0.85)
			var p := Vector3(sin(a) * (RX + 0.008) * k, lerpf(0.068, 0.218, hh), cos(a) * (RZ + 0.008) * k + CZ)
			var f := smoothstep(-0.02, 0.10, p.z)
			p.x *= 1.0 - (0.30 * f + 0.06) * smoothstep(0.35, 1.0, hh)  # vorn eingedrückt
			p.y -= 0.040 * exp(-pow(p.x / 0.026, 2.0)) * smoothstep(0.80, 1.0, hh) * smoothstep(0.13, 0.06, absf(p.z + 0.01))
			p.y += 0.012 * smoothstep(0.6, 1.0, hh) * f
			return p, 0.7, 0.3)
		brim(g, 0.070, 0.006, func(a: float) -> float: return 0.098 + 0.014 * cos(a * 2.0),
			func(a: float, q: float) -> float: return 0.074 * pow(q, 2.2) * pow(absf(sin(a)), 3.0) - 0.010 * q * q * pow(absf(cos(a)), 2.0)))
	_band(h, "cowboyband", cloth("leather", Color(0.35, 0.30, 0.28), 7.0, 0.8, 1.0, true), 0.076, 0.096, 0.010)
	_put(h, "cowboystern", gold(), func(g: Geo) -> void:
		var c := Vector3(0, 0.088, 0.137)
		for i in 5:
			var a0 := TAU * i / 5.0
			var tip := c + Vector3(sin(a0), cos(a0), 0) * 0.019
			for s: float in [-1.0, 1.0]:
				var a1 := a0 + s * TAU / 10.0
				var i1 := c + Vector3(sin(a1), cos(a1), 0) * 0.0085
				var mid := c + Vector3(0, 0, 0.005)
				var n := (tip - mid).cross(i1 - mid).normalized()
				g.tri(mid, tip, i1, n if n.z > 0.0 else -n))


static func _zylinder(h: Hat) -> void:
	_put(h, "zylinder", cloth("velvet", Color(0.022, 0.022, 0.026), 6.0, 0.62, 0.8), func(g: Geo) -> void:
		surf(g, 80, 30, func(u: float, v: float) -> Vector3:
			var a := u * TAU
			var q := minf(v / 0.8, 1.0)
			var k := 1.0 - 0.05 * sin(q * PI) + 0.06 * q * q
			var y := lerpf(0.070, 0.292, q)
			if v > 0.8:
				var e := (v - 0.8) / 0.2
				k = lerpf(k, 0.0, e)
				y = 0.292 + 0.004 * sin(minf(e * 4.0, 1.0) * PI * 0.5)
			return at(a, k, y, 0.007 * minf(k, 1.0)), 0.7, 0.36)
		brim(g, 0.071, 0.005, func(_a: float) -> float: return 0.055,
			func(a: float, q: float) -> float: return 0.034 * pow(q, 2.4) * pow(absf(sin(a)), 2.0) - 0.008 * q * absf(cos(a)), 0.005))
	_band(h, "zylinderband", plain(Color(0.10, 0.012, 0.02), 0.32), 0.076, 0.118, 0.0065, -0.003)


## Kochmütze; xf: auch in klein für die Ratte.
static func _koch(p: Node3D, xf: Transform3D) -> void:
	var white := cloth("cotton", Color(0.60, 0.60, 0.585), 8.0, 1.0, 1.0)
	_put(p, "koch", white, func(g: Geo) -> void:
		surf(g, 72, 4, func(u: float, v: float) -> Vector3:
			return at(u * TAU, 1.0, lerpf(0.066, 0.146, v), 0.007 + 0.003 * v), 0.66, 0.08)
		surf(g, 240, 40, func(u: float, v: float) -> Vector3:
			var a := u * TAU
			var t := v * PI
			var puff := pow(sin(t), 0.75)
			var pleat := 0.010 * cos(a * 20.0) * (0.35 + 0.65 * puff) * (1.0 - v * 0.55)
			var k := (1.0 - v) * (RX + 0.010) + puff * 0.052 * (1.0 + 0.12 * sin(a * 3.0 + 0.6)) + pleat * (1.0 if v < 0.97 else 0.0)
			k = maxf(k, 0.0) * smoothstep(1.0, 0.93, v)
			var y := 0.146 + 0.132 * pow(v, 0.62) - 0.030 * smoothstep(0.55, 1.0, v) + 0.008 * sin(a * 2.0) * puff
			return Vector3(sin(a) * k + 0.018 * v, y, cos(a) * (k + 0.018 * (1.0 - v)) + CZ - 0.012 * v), 0.9, 0.3), xf)


static func _nikolaus(h: Hat) -> void:
	var path := func(t: float) -> Vector3:
		return bez(Vector3(0, 0.075, CZ), Vector3(0, 0.235, -0.010), Vector3(0.080, 0.285, -0.045), Vector3(0.158, 0.150, -0.070), t)
	_put(h, "nikolaus", cloth("velvet", Color(0.46, 0.012, 0.018), 6.0, 0.95, 1.2), func(g: Geo) -> void:
		surf(g, 64, 40, func(u: float, v: float) -> Vector3:
			var a := u * TAU
			var p: Vector3 = path.call(v)
			var d := ((path.call(minf(v + 0.02, 1.0)) as Vector3) - (path.call(maxf(v - 0.02, 0.0)) as Vector3)).normalized()
			var x := d.cross(Vector3.BACK).normalized()
			var z := x.cross(d)
			var r := pow(1.0 - v, 0.92) * 0.94 + 0.10
			r *= 1.0 + 0.05 * sin(v * 26.0 + a) * v + 0.035 * sin(a * 3.0 + v * 9.0) * v
			return p + x * sin(a) * (RX + 0.008) * r + z * cos(a) * (RZ + 0.008) * r * (1.0 - 0.10 * v), 0.66, 0.4))
	fur(h, _once("nikorand", func() -> ArrayMesh:
		var g := Geo.new()
		roll(g, 0.060, 0.030, 0.042, 0.020, 0.004, 0, 1.0)
		return g.commit()), Transform3D.IDENTITY, Color(0.68, 0.67, 0.65), 0.013, 9.0)
	var n := Node3D.new()
	n.position = Vector3(0.156, 0.158, -0.070)
	h.add_child(n)
	fur(n, _once("ball0.026", func() -> ArrayMesh:
		var g := Geo.new()
		ball(g, Vector3.ZERO, Vector3.ONE * 0.026, 28, 18)
		return g.commit()), Transform3D(Basis.IDENTITY, Vector3(0.003, -0.030, 0)), Color(0.70, 0.69, 0.67), 0.018, 9.0)
	h.sway(n, 0.05, 70.0, 3.0, 1.0)


static func _flieger(h: Hat) -> void:
	_prop(h, "hfly", Transform3D(Basis.from_scale(Vector3.ONE * 0.93), Vector3(0, -0.482, 0.006)), "GlassPlastic|LeatherParts|Lenses", false)


static func _wikinger(h: Hat) -> void:
	var steel := iron(Color(0.50, 0.49, 0.47), 0.75)
	var brass := iron(Color(0.80, 0.56, 0.24), 0.55)
	_put(h, "wikinger", steel, func(g: Geo) -> void:
		dome(g, 0.076, 0.050, 0.190, 0.010, 0.86, func(a: float, v: float) -> float: return 0.0014 * sin(a * 9.0 + v * 17.0) * sin(v * 23.0 + a * 4.0), 72, 26))
	_put(h, "wikibeschlag", brass, func(g: Geo) -> void:
		roll(g, 0.066, 0.040, 0.024, 0.006, 0.010, 0, 0.5)
		for side: float in [0.0, PI * 0.5]:  # Bügel von vorn nach hinten und quer
			surf(g, 8, 60, func(u: float, v: float) -> Vector3:
				var t := v * PI
				var w := (u - 0.5) * 0.026
				var y := lerpf(0.062, 0.1935, pow(sin(t), 0.9))
				var k := signf(cos(t)) * pow(absf(cos(t)), 0.86)
				var o := 0.0125 + 0.002 * cos((u - 0.5) * PI)
				return Vector3(w, y + 0.002, k * (RZ + o) + CZ) if side == 0.0 else Vector3(k * (RX + o), y + 0.002, w + CZ), 0.03, 0.4)
		surf(g, 12, 16, func(u: float, v: float) -> Vector3:  # Nasenschutz
			var s := (u - 0.5) * 2.0
			return Vector3(s * lerpf(0.010, 0.016, v), lerpf(0.078, 0.000, v), 0.126 + 0.012 * sin(v * 2.2) - 0.006 * s * s), 0.03, 0.08)
		for i in 26:
			var a := TAU * i / 26.0
			ball(g, at(a, 1.0, lerpf(0.052, 0.078, 0.5 + 0.5 * cos(a)), 0.0165), Vector3.ONE * 0.0035, 8, 6)
		for i in 9:
			var t := PI * (i + 1) / 10.0
			var y := lerpf(0.062, 0.1955, pow(sin(t), 0.9))
			var k := signf(cos(t)) * pow(absf(cos(t)), 0.86)
			ball(g, Vector3(0, y + 0.003, k * (RZ + 0.0145) + CZ), Vector3.ONE * 0.0035, 8, 6)
			ball(g, Vector3(k * (RX + 0.0145), y + 0.003, CZ), Vector3.ONE * 0.0035, 8, 6)
		for s: float in [-1.0, 1.0]:
			hose(g, func(t: float) -> Vector3: return Vector3(s * (0.098 + 0.030 * t), 0.108 + 0.004 * t, CZ), func(t: float) -> float: return 0.034 - 0.005 * t + 0.002 * sin(t * PI), 24, 6))
	var horn := plain(Color.WHITE, 0.42, 0.0, true)
	_put(h, "hoerner", horn, func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			hose(g, func(t: float) -> Vector3: return bez(Vector3(s * 0.120, 0.110, CZ), Vector3(s * 0.205, 0.115, CZ + 0.005), Vector3(s * 0.235, 0.190, CZ + 0.02), Vector3(s * 0.190, 0.285, CZ + 0.05), t),
				func(t: float) -> float: return 0.0275 * pow(1.0 - t, 0.75) + 0.0012 + 0.0009 * sin(t * 90.0) * (1.0 - t), 24, 70,
				func(_u: float, t: float) -> Color: return Color(0.74, 0.65, 0.50).lerp(Color(0.13, 0.085, 0.055), smoothstep(0.45, 0.95, t)).darkened(0.12 * absf(sin(t * 45.0)))))


static func _krone(h: Hat) -> void:
	var top := func(a: float) -> float: return 0.112 + 0.066 * pow(absf(cos(a * 4.0)), 2.2)
	_put(h, "krone", gold(), func(g: Geo) -> void:
		for o: float in [0.010, 0.007]:
			surf(g, 192, 14, func(u: float, v: float) -> Vector3:
				var a := u * TAU
				var y := lerpf(0.066, float(top.call(a)), v)
				return at(a, 1.0, y, o + 0.16 * (y - 0.066) + 0.0016 * (exp(-pow((y - 0.074) / 0.003, 2.0)) + exp(-pow((y - 0.108) / 0.003, 2.0)))), 0.66, 0.1)
		for i in 8:
			var a := TAU * i / 8.0
			ball(g, at(a, 1.0, 0.184, 0.0275), Vector3.ONE * 0.0085, 16, 10)
			for k in 7:  # Perlenreihe zwischen den Zacken
				var b := a + TAU / 8.0 * (k + 0.5) / 7.0
				ball(g, at(b, 1.0, 0.0915 + 0.016 * signf(k - 3.0) * float(k == 3), 0.0155), Vector3.ONE * 0.0026, 8, 6))
	for q: Array in [["rubin", Color(0.55, 0.005, 0.02), 0], ["saphir", Color(0.01, 0.05, 0.55), 1], ["smaragd", Color(0.0, 0.32, 0.09), 2], ["ametyst", Color(0.26, 0.03, 0.45), 3]]:
		var m := plain(q[1], 0.04)
		m.clearcoat_enabled = true
		m.clearcoat_roughness = 0.02
		m.emission_enabled = true
		m.emission = q[1]
		m.emission_energy_multiplier = 0.25
		_put(h, q[0], m, func(g: Geo) -> void:
			for i in 2:
				var a := TAU * (int(q[2]) + i * 4) / 8.0
				var c := at(a, 1.0, 0.0915, 0.0155)
				var g2 := Geo.new()
				ball(g2, Vector3.ZERO, Vector3(0.012, 0.0095, 0.006), 10, 6)
				g.add(g2, Transform3D(Basis(Vector3.UP, a), c)))
	_put(h, "kronkissen", cloth("velvet", Color(0.34, 0.008, 0.02), 6.0, 1.0, 1.2), func(g: Geo) -> void:
		dome(g, 0.08, 0.075, 0.190, 0.004, 0.6, func(a: float, v: float) -> float: return 0.012 * sin(v * PI) * (0.6 + 0.4 * absf(cos(a * 4.0))), 64, 20))
	fur(h, _once("kronrand", func() -> ArrayMesh:
		var g := Geo.new()
		roll(g, 0.050, 0.040, 0.022, 0.012, 0.004, 0, 1.0)
		return g.commit()), Transform3D.IDENTITY, Color(0.68, 0.67, 0.64), 0.009, 10.0)


static func _party(h: Hat) -> void:
	var n := Node3D.new()
	n.position = Vector3(0.012, 0.128, 0.004)
	n.rotation = Vector3(0.05, 0, -0.16)
	h.add_child(n)
	_put(n, "party", plain(Color.WHITE, 0.24, 0.55, true), func(g: Geo) -> void:
		var cols: Array[Color] = [Color(0.95, 0.10, 0.35), Color(1.0, 0.72, 0.05), Color(0.05, 0.60, 0.85), Color(0.35, 0.80, 0.15)]
		surf(g, 144, 90, func(u: float, v: float) -> Vector3:
			var r := lerpf(0.074, 0.003, v)
			return Vector3(sin(u * TAU) * r, v * 0.235, cos(u * TAU) * r), 0.4, 0.24,
			func(u: float, v: float) -> Color:
				var s := fposmod(u * 4.0 + v * 2.5, 4.0)
				return cols[int(s) % 4] if fposmod(s, 1.0) > 0.18 else Color(0.95, 0.95, 0.95)))
	fur(n, _once("partyball", func() -> ArrayMesh:
		var g := Geo.new()
		ball(g, Vector3.ZERO, Vector3.ONE * 0.011, 20, 12)
		return g.commit()), Transform3D(Basis.IDENTITY, Vector3(0, 0.240, 0)), Color(1.0, 0.80, 0.10), 0.030, 7.0)
	fur(n, _once("partyrand", func() -> ArrayMesh:
		var g := Geo.new()
		surf(g, 48, 10, func(u: float, v: float) -> Vector3:
			var r := 0.076 + 0.006 * cos(v * TAU)
			return Vector3(sin(u * TAU) * r, 0.006 * sin(v * TAU), cos(u * TAU) * r), 0.5, 0.05)
		return g.commit()), Transform3D.IDENTITY, Color(0.85, 0.12, 0.55), 0.014, 8.0)
	_put(h, "partygummi", plain(Color(0.85, 0.85, 0.85), 0.6), func(g: Geo) -> void:
		hose(g, func(t: float) -> Vector3:
			var a := lerpf(-1.0, 1.0, t)
			return Vector3(signf(a) * 0.101 * pow(absf(sin(absf(a) * PI * 0.5)), 0.7), lerpf(-0.102, 0.135, pow(absf(a), 1.6)), 0.052 - 0.045 * absf(a)),
			func(_t: float) -> float: return 0.0013, 6, 50))


static func _propeller(h: Hat) -> void:
	var cols: Array[Color] = [Color(0.72, 0.02, 0.02), Color(0.95, 0.62, 0.02), Color(0.02, 0.20, 0.72), Color(0.05, 0.45, 0.08)]
	var m := cloth("cotton", Color(0.99, 0.99, 0.99), 9.0, 0.95, 1.2)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	_put(h, "propeller", m, func(g: Geo) -> void:
		dome(g, 0.074, 0.050, 0.184, 0.007, 0.74, func(a: float, _v: float) -> float:
			var s := absf(fposmod(a / TAU * 8.0 + 0.5, 1.0) - 0.5)
			return -0.002 * exp(-pow(s / 0.04, 2.0)), 96, 20, func(u: float, _v: float) -> Color: return cols[int(u * 7.999) % 4])
		var b0 := g.cols.size()
		_visor(g, 0.076, 0.045, 0.9)
		for i in range(b0, g.cols.size()):
			g.cols[i] = cols[0])
	_put(h, "propstab", plain(Color(0.75, 0.76, 0.78), 0.25, 1.0), func(g: Geo) -> void:
		g.tube(Vector3(0, 0.18, CZ), Vector3(0, 0.235, CZ), 0.0035, 0.0035, 12, true)
		ball(g, Vector3(0, 0.184, CZ), Vector3(0.014, 0.006, 0.014), 16, 8)
		ball(g, Vector3(0, 0.238, CZ), Vector3.ONE * 0.008, 16, 10))
	var r := Node3D.new()
	r.position = Vector3(0, 0.231, CZ)
	h.add_child(r)
	_put(r, "propblatt", plain(Color(0.95, 0.60, 0.02), 0.28), func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			surf(g, 10, 16, func(u: float, v: float) -> Vector3:
				var w := 0.034 * sqrt(maxf(1.0 - pow(v * 2.0 - 1.0, 4.0), 0.0)) * (0.55 + 0.45 * v)
				var x := (u - 0.5) * w
				return Vector3(s * v * 0.115, x * 0.55 * s, x), 0.03, 0.1))
	h.spin = r
	h.spin_speed = Vector2(3.5, 2.6)


static func _eimer(h: Hat) -> void:
	_prop(h, "hbuck", Transform3D(Basis(Vector3.RIGHT, PI - 0.08).scaled(Vector3.ONE * 0.70), Vector3(0, 0.290, 0.0)), "wooden_bucket_01")
	for c in h.get_children():
		if (c as MeshInstance3D).mesh.get_aabb().size.z < 0.02:  # der Henkel gehört unter das Kinn
			c.queue_free()
	_put(h, "henkel", iron(Color(0.16, 0.15, 0.15), 0.8), func(g: Geo) -> void:
		hose(g, func(t: float) -> Vector3:
			var a := lerpf(-1.0, 1.0, t) * PI * 0.5
			return Vector3(sin(a) * 0.124, 0.085 - cos(a) * 0.205, 0.015 + cos(a) * 0.085), func(_t: float) -> float: return 0.0034, 10, 40))


static func _face_mat(tex: String, glow: float = 0.0) -> StandardMaterial3D:
	if not _mat.has(tex):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/t/hats/%s.png" % tex)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission_texture = m.albedo_texture
			m.emission_energy_multiplier = glow
		_mat[tex] = m
	return _mat[tex]


static func _tuete(h: Hat) -> void:
	var n := FastNoiseLite.new()
	n.seed = 4
	n.frequency = 1.0
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var skin := func(a: float, y: float, o: float) -> Vector3:
		var s := sin(a)
		var c := cos(a)
		var e := pow(pow(absf(s), 16.0) + pow(absf(c), 16.0), -1.0 / 16.0)
		var p := Vector3(s * e, y, c * e)
		# geknülltes Papier: große und kleine Falten mit scharfen Kanten, unten stärker als am steifen Boden
		var soft := smoothstep(0.21, 0.10, y)
		var crease := (n.get_noise_3d(p.x * 1.7, y * 9.0, p.z * 1.7) * 0.012 + n.get_noise_3d(p.x * 4.5 + 9.0, y * 24.0, p.z * 4.5) * 0.004) * (0.35 + 0.65 * soft)
		var side := smoothstep(0.75, 1.0, absf(p.x)) * (1.0 - absf(p.z))  # eingefaltete Seiten
		return Vector3(p.x * (0.128 + o + crease - 0.024 * side * soft), y, p.z * (0.140 + o + crease) + 0.004)
	var paper := plain(Color(0.60, 0.44, 0.285), 0.86).duplicate() as StandardMaterial3D
	paper.normal_enabled = true
	paper.normal_texture = YardKit.tex("leather", "n")
	paper.normal_scale = 0.22
	paper.uv1_scale = Vector3(5, 5, 5)
	_put(h, "tuete", paper, func(g: Geo) -> void:
		surf(g, 240, 110, func(u: float, v: float) -> Vector3:
			var a := u * TAU + 0.2
			if v > 0.88:  # Boden der Tüte liegt oben
				var p: Vector3 = skin.call(a, 0.214, 0.0)
				var k := 1.0 - (v - 0.88) / 0.12
				return Vector3(p.x * k, 0.214 + 0.0022 * float(absf(p.x * k) < 0.055) - 0.004 * (1.0 - k), p.z * k)
			var zig := 0.007 * (absf(fposmod(a / TAU * 72.0, 1.0) - 0.5) * 2.0)
			return skin.call(a, lerpf(-0.155 + zig, 0.214, v / 0.88), 0.0), 1.0, 0.4))
	_put(h, "tuetengesicht", _face_mat("tuete"), func(g: Geo) -> void:
		surf(g, 70, 70, func(u: float, v: float) -> Vector3:
			var x := (0.5 - u) * -0.250
			return skin.call(atan2(x, 0.140), lerpf(0.165, -0.105, v), 0.0016), 1.0, 1.0))


## Mund und Filter hängen im Original an einem langen Schlauch; hier endet er vor der Brust.
static func _maske(h: Hat) -> void:
	var mesh := _once("maske", func() -> ArrayMesh:
		var p: Dictionary = Props.parts("hmask")[0]
		var m: Mesh = p["mesh"]
		var xf: Transform3D = p["xf"]
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var q := xf * v[i]
			if q.y < -0.19:  # Schlauch stauchen, Filter kleiner und ein Stück nach vorn
				var t := clampf((-0.19 - q.y) / 0.555, 0.0, 1.0)
				var y := -0.19 - t * 0.12
				if q.y < -0.745:
					y += (q.y + 0.745) * 0.62
					q.x *= 0.62
					q.z = 0.15 + (q.z - 0.15) * 0.8
				q.y = y
				q.z += 0.10 * smoothstep(0.0, 1.0, t)
			v[i] = q
		a[Mesh.ARRAY_VERTEX] = v
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(0, m.surface_get_material(0))
		return out)
	YardKit.inst(h, mesh, Transform3D(Basis.from_scale(Vector3(1.05, 1.06, 1.07)), Vector3(0, 0.050, 0.004)))


static func _torte(h: Hat) -> void:
	var n := _stand(h, 0.128, 0.007)
	_prop(n, "hcake", Transform3D(Basis.from_scale(Vector3(1.22, 1.25, 1.22))))
	var wax := plain(Color(0.92, 0.90, 0.84), 0.5)
	for i in 5:
		var a := TAU * i / 5.0
		var c := Vector3(sin(a) * 0.062, 0.088, cos(a) * 0.062)
		_put(n, "kerze", wax, func(g: Geo) -> void:
			g.tube(Vector3.ZERO, Vector3(0, 0.062, 0), 0.0042, 0.0040, 12, true)
			g.tube(Vector3(0, 0.06, 0), Vector3(0, 0.070, 0), 0.0008, 0.0008, 5), Transform3D(Basis.IDENTITY, c))
		_put(n, "flamme", plain(Color(1, 1, 1), 1.0) if false else YardKit.glow(Color(1.0, 0.55, 0.12), 7.0), func(g: Geo) -> void:
			g.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0036, 0.006), Vector2(0.0030, 0.012), Vector2(0.0, 0.024)]), 10, Vector3.ZERO, true),
			Transform3D(Basis.IDENTITY, c + Vector3(0, 0.067, 0)))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.28)
	l.light_energy = 0.5
	l.omni_range = 1.4
	l.position = Vector3(0, 0.19, 0)
	l.set_script(load("res://scripts/fx/flicker.gd"))
	n.add_child(l)


static func _ratte(h: Hat) -> void:
	var n := _stand(h, 0.142, 0.008)
	_prop(n, "hrat", Transform3D(Basis.from_scale(Vector3.ONE * 2.25), Vector3(0, 0, -0.01)))
	_koch(n, Transform3D(Basis(Vector3.RIGHT, 0.25).scaled(Vector3.ONE * 0.30), Vector3(0, 0.046, 0.055)))


static func _loewe(h: Hat) -> void:
	YardKit.inst(h, _cut("hlion", 0.075), Transform3D(Basis.from_scale(Vector3(1.18, 1.18, 1.32)), Vector3(0, -0.215, 0.025)))
	# Die Büste ist hinten flach: eigene Mähne in Strähnen für den Hinterkopf
	if not _mat.has("bronze"):
		var b := (Props.parts("hlion")[0]["mesh"] as Mesh).surface_get_material(0).duplicate() as BaseMaterial3D
		b.uv1_triplanar = true
		b.uv1_scale = Vector3.ONE * 3.2
		b.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat["bronze"] = b
	var m: Material = _mat["bronze"]
	_put(h, "loewenmaehne", m, func(g: Geo) -> void:
		surf(g, 300, 80, func(u: float, v: float) -> Vector3:
			var a := u * TAU
			var t := (v - 0.5) * PI
			var flow := a * 17.0 + 2.6 * sin(v * 15.0 + 1.5 * sin(a * 3.0)) + 1.3 * sin(a * 5.0 + v * 23.0)
			var o := 1.0 + 0.075 * pow(absf(sin(flow)), 0.7) + 0.030 * absf(sin(flow * 2.3 + v * 30.0)) + 0.05 * sin(v * 17.0 + a * 4.0)
			var k := pow(maxf(cos(t), 0.0), 0.8) * o
			return Vector3(sin(a) * k * 0.142, 0.015 + sin(t) * 0.205 * (1.0 + 0.03 * sin(a * 9.0)), -0.030 + cos(a) * k * (0.080 if cos(a) > 0.0 else 0.125)), 1.0, 0.5))


static func _kuerbis(h: Hat) -> void:
	var skin := func(a: float, t: float, o: float) -> Vector3:
		var rib := absf(cos(a * 6.0))
		var r := 0.190 * (0.90 + 0.10 * pow(rib, 0.6)) + o
		var y := sin(t)
		var k := pow(maxf(cos(t), 0.0), 0.85)
		return Vector3(sin(a) * k * r, 0.028 + y * 0.158 - 0.022 * smoothstep(0.80, 1.0, absf(y)) * signf(y), cos(a) * k * r + 0.004)
	var m := plain(Color(1, 1, 1), 0.42, 0.0, true)
	m.normal_enabled = true
	m.normal_texture = YardKit.tex("leather", "n")
	m.normal_scale = 0.5
	m.uv1_scale = Vector3(5, 5, 5)
	_put(h, "kuerbis", m, func(g: Geo) -> void:
		surf(g, 168, 44, func(u: float, v: float) -> Vector3: return skin.call(u * TAU, (v - 0.5) * PI * 0.985, 0.0), 1.2, 0.6,
			func(u: float, v: float) -> Color:
				var rib := absf(cos(u * TAU * 6.0))
				return Color(0.90, 0.36, 0.035).lerp(Color(0.62, 0.17, 0.015), pow(1.0 - rib, 3.0)).lerp(Color(0.45, 0.36, 0.06), smoothstep(0.88, 1.0, v) * 0.6)))
	_put(h, "kuerbisgesicht", _face_mat("kuerbis", 3.2), func(g: Geo) -> void:
		surf(g, 60, 40, func(u: float, v: float) -> Vector3: return skin.call((u - 0.5) * 1.75, lerpf(0.72, -0.78, v), 0.0016), 1.0, 1.0))
	_put(h, "stiel", cloth("suede", Color(0.20, 0.23, 0.08), 9.0, 1.0, 1.5), func(g: Geo) -> void:
		hose(g, func(t: float) -> Vector3: return Vector3(0.03 * t * t, 0.158 + 0.075 * t, -0.015 * t),
			func(t: float) -> float: return 0.026 - 0.016 * smoothstep(0.0, 0.5, t) + 0.004 * smoothstep(0.8, 1.0, t), 14, 16))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.50, 0.12)
	l.light_energy = 0.9
	l.omni_range = 1.6
	l.position = Vector3(0, 0.03, 0.30)
	l.set_script(load("res://scripts/fx/flicker.gd"))
	h.add_child(l)


static func _fisch(h: Hat) -> void:
	var c := Vector3(0, 0.028, 0.004)
	var glass := StandardMaterial3D.new()
	if not _mat.has("glas"):
		glass.albedo_color = Color(0.75, 0.90, 0.95, 0.10)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.02
		glass.metallic_specular = 0.9
		glass.rim_enabled = true
		glass.rim = 1.0
		glass.rim_tint = 0.1
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.render_priority = 2
		_mat["glas"] = glass
		var w := glass.duplicate() as StandardMaterial3D
		w.albedo_color = Color(0.06, 0.34, 0.45, 0.34)
		w.metallic_specular = 0.25
		w.rim_enabled = false
		w.cull_mode = BaseMaterial3D.CULL_BACK
		w.render_priority = 1
		_mat["wasser"] = w
	_put(h, "glas", _mat["glas"], func(g: Geo) -> void:
		var r := 0.188
		surf(g, 56, 34, func(u: float, v: float) -> Vector3:
			var t := lerpf(-0.93, 0.98, v)
			var a := u * TAU
			return c + Vector3(sin(a) * cos(t) * r, sin(t) * r, cos(a) * cos(t) * r), 1.0, 0.6)
		surf(g, 56, 10, func(u: float, v: float) -> Vector3:  # dicker Rand oben
			var a := u * TAU
			var q := cos(0.98) * r + 0.004 + 0.007 * cos(v * TAU)
			return c + Vector3(sin(a) * q, sin(0.98) * r + 0.004 + 0.007 * sin(v * TAU), cos(a) * q), 1.0, 0.05))
	var level := 0.012  # knapp unter der Nase wird es nass
	_put(h, "wasser", _mat["wasser"], func(g: Geo) -> void:
		var r := 0.182
		var t1 := asin((level - c.y) / r)
		surf(g, 48, 18, func(u: float, v: float) -> Vector3:
			var t := lerpf(-0.90, t1, v)
			var a := u * TAU
			return c + Vector3(sin(a) * cos(t) * r, sin(t) * r, cos(a) * cos(t) * r), 1.0, 0.4)
		g.disc(Vector3(c.x, level, c.z), Vector3.UP, cos(t1) * r, 48, 0.075))
	var scale_mat := plain(Color(0.86, 0.17, 0.008), 0.3)
	scale_mat.emission_enabled = true
	scale_mat.emission = Color(1.0, 0.22, 0.01)
	scale_mat.emission_energy_multiplier = 0.08
	for q: Array in [[0.150, 0.9, 0.0, -0.032, 1.75], [0.143, 0.75, 2.3, -0.080, 1.4], [0.153, -1.1, 4.2, -0.014, 1.1]]:
		var f := Node3D.new()
		f.scale = Vector3.ONE * float(q[4])
		h.add_child(f)
		_put(f, "goldfisch", scale_mat, func(g: Geo) -> void:
			surf(g, 16, 18, func(u: float, v: float) -> Vector3:
				var a := u * TAU
				var r := 0.016 * pow(sin(minf(v * 1.06, 1.0) * PI), 0.7) * (1.0 - 0.45 * v) + 0.0012
				return Vector3(sin(a) * r * 0.62, cos(a) * r * 1.15, lerpf(0.026, -0.026, v)), 0.05, 0.05)
			for s: float in [-1.0, 1.0]:
				surf(g, 6, 8, func(u: float, v: float) -> Vector3: return Vector3(0.004 * sin(v * 4.0) * s, (u - 0.5) * 0.010 + s * v * 0.020 * (0.5 + 0.5 * u), -0.022 - v * 0.024), 0.02, 0.03)
			surf(g, 8, 5, func(u: float, v: float) -> Vector3: return Vector3(0, 0.014 + 0.012 * v * sin(u * PI), 0.012 - u * 0.026 - 0.006 * v), 0.02, 0.02))
		_put(f, "fischauge", plain(Color(0.01, 0.01, 0.01), 0.1), func(g: Geo) -> void:
			for s: float in [-1.0, 1.0]:
				ball(g, Vector3(s * 0.0068, 0.004, 0.017), Vector3.ONE * 0.0026, 10, 8))
		h.swim.append([f, q[0], q[1], q[2], q[3]])


static func _disco(h: Hat) -> void:
	var n := Node3D.new()
	n.position = Vector3(0, 0.035, 0.0)
	h.add_child(n)
	_put(n, "disco", plain(Color(0.92, 0.93, 0.95), 0.07, 1.0), func(g: Geo) -> void:
		var r := 0.198
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var rows := 34
		for j in rows:
			var t0 := (float(j) / rows - 0.5) * PI
			var t1 := (float(j + 1) / rows - 0.5) * PI
			var cnt := maxi(int(round(cos((t0 + t1) * 0.5) * rows * 2.0)), 4)
			for i in cnt:
				var a0 := TAU * (i + 0.04) / cnt
				var a1 := TAU * (i + 0.96) / cnt
				var b0 := lerpf(t0, t1, 0.04)
				var b1 := lerpf(t0, t1, 0.96)
				var p := func(a: float, b: float) -> Vector3: return Vector3(sin(a) * cos(b), sin(b), cos(a) * cos(b)) * r
				var mid := Vector3(sin((a0 + a1) * 0.5) * cos((b0 + b1) * 0.5), sin((b0 + b1) * 0.5), cos((a0 + a1) * 0.5) * cos((b0 + b1) * 0.5))
				var nn := (mid + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.045).normalized()
				g.quad(p.call(a0, b0), p.call(a1, b0), p.call(a1, b1), p.call(a0, b1), nn))
	_put(n, "discokern", plain(Color(0.03, 0.03, 0.035), 0.5), func(g: Geo) -> void: ball(g, Vector3.ZERO, Vector3.ONE * 0.1955, 32, 20))
	h.spin = n
	h.spin_speed = Vector2(0.7, 0.12)
	_put(h, "discostab", iron(Color(0.6, 0.6, 0.62), 0.5), func(g: Geo) -> void:
		g.lathe(PackedVector2Array([Vector2(0.03, 0.225), Vector2(0.03, 0.245), Vector2(0.012, 0.25), Vector2(0.012, 0.262), Vector2(0.0, 0.262)]), 24))
	# bunte Lichtpunkte wandern über Boden und Wände
	if not _mat.has("discolicht"):
		var im := Image.create(512, 256, true, Image.FORMAT_RGB8)
		var r := RandomNumberGenerator.new()
		r.seed = 31
		var cols: Array[Color] = [Color(1, 0.15, 0.5), Color(0.15, 0.5, 1), Color(1, 0.8, 0.2), Color(0.3, 1, 0.4), Color(1, 1, 1), Color(0.7, 0.25, 1)]
		for i in 210:
			var y := r.randi_range(8, 247)
			var wide := 1.0 / maxf(sin(PI * y / 256.0), 0.2)
			var x := r.randi_range(0, 511)
			var c := cols[r.randi() % cols.size()]
			for dy in range(-4, 5):
				for dx in range(-int(4 * wide) - 1, int(4 * wide) + 2):
					var d := Vector2(dx / wide, dy).length()
					if d < 4.0 and y + dy >= 0 and y + dy < 256:
						im.set_pixel(posmod(x + dx, 512), y + dy, c * (1.0 - smoothstep(2.6, 4.0, d)))
		im.generate_mipmaps()
		_mat["discolicht"] = ImageTexture.create_from_image(im)
	var l := OmniLight3D.new()
	l.light_projector = _mat["discolicht"]
	l.light_energy = 5.0
	l.omni_range = 9.0
	l.omni_attenuation = 0.7
	l.light_specular = 0.0
	l.shadow_enabled = false
	n.add_child(l)


static func _hai(h: Hat) -> void:
	# Der Körper liegt quer über dem Kopf, das Maul geht vorn über die Stirn auf. t = 0 Schnauze, 1 = Schwanz
	var mid := func(t: float) -> Vector3:
		return bez(Vector3(0, 0.150, 0.265), Vector3(0, 0.155, 0.10), Vector3(0, 0.150, -0.18), Vector3(0, 0.250, -0.46), t)
	var size := func(t: float) -> Vector2:
		var r := pow(clampf(t / 0.34, 0.0, 1.0), 0.55) * (1.0 - 0.90 * pow(smoothstep(0.42, 1.0, t), 1.15))
		return Vector2(0.158, 0.118) * maxf(r, 0.02)
	var body := func(a: float, t: float, o: float) -> Vector3:
		var s: Vector2 = size.call(t)
		var m: Vector3 = mid.call(t)
		return m + Vector3(sin(a) * (s.x + o), cos(a) * (s.y + o) * (1.0 if cos(a) > 0.0 else 0.85), 0)
	var skin := plain(Color(1, 1, 1), 0.38, 0.0, true)
	skin.normal_enabled = true
	skin.normal_texture = YardKit.tex("leather", "n")
	skin.normal_scale = 0.35
	skin.uv1_scale = Vector3(7, 7, 7)
	var tone := func(a: float, t: float) -> Color:
		var c := Color(0.23, 0.31, 0.38).lerp(Color(0.80, 0.82, 0.82), smoothstep(0.12, -0.10, cos(a) + 0.10 * sin(t * 9.0)))
		return c
	# u läuft von einem Mundwinkel um das Kinn zum anderen, b um den Kieferwulst
	var jaw := func(u: float, b: float, o: float) -> Vector3:
		var s := (u - 0.5) * 2.0
		var a := s * 1.45
		var thin := 1.0 - 0.45 * pow(absf(s), 2.0)
		return Vector3(sin(a) * (0.134 + (0.019 * thin + o) * cos(b)), lerpf(-0.120, 0.070, pow(absf(s), 2.6)) + (0.026 * thin + o) * sin(b), cos(a) * (0.168 + (0.021 * thin + o) * cos(b)) - 0.012)
	var cheek := func(s: float, u: float, v: float, o: float) -> Vector3:
		var top: Vector3 = body.call(s * 1.62, lerpf(0.300, 0.52, u), o)
		var low: Vector3 = jaw.call(0.5 + s * lerpf(0.30, 0.50, u), 0.0, o)
		low.z -= 0.10 * u * u
		low.y += 0.02 * u
		var p := top.lerp(low, v)
		p.x += s * 0.020 * sin(v * PI)
		p.z -= 0.050 * sin(v * PI) * (1.0 - u)
		return p
	_put(h, "hai", skin, func(g: Geo) -> void:
		# vorn nur der Oberkiefer, ab der Kopfmitte rundherum
		surf(g, 60, 34, func(u: float, v: float) -> Vector3:
			var t := v * 0.42
			return body.call((u - 0.5) * 2.0 * 1.62, t, 0.0), 0.7, 0.4, func(u: float, v: float) -> Color: return tone.call((u - 0.5) * 3.24, v * 0.42))
		surf(g, 60, 40, func(u: float, v: float) -> Vector3: return body.call(u * TAU, lerpf(0.42, 1.0, v), 0.0), 0.7, 0.5,
			func(u: float, v: float) -> Color: return tone.call(u * TAU, lerpf(0.42, 1.0, v)))
		var grey := func(_u: float, v: float) -> Color: return Color(0.20, 0.28, 0.35).darkened(0.25 * v)
		surf(g, 24, 14, func(u: float, v: float) -> Vector3:  # Rückenflosse
			var a := u * TAU
			var l := lerpf(0.075, 0.012, pow(v, 0.8))
			return Vector3(sin(a) * 0.012 * (1.0 - v), 0.258 + v * 0.125, -0.045 - 0.075 * v * v + cos(a) * l), 0.2, 0.15, grey)
		for s: float in [-1.0, 1.0]:  # Schwanz und Seitenflossen
			surf(g, 20, 12, func(u: float, v: float) -> Vector3:
				var a := u * TAU
				var l := lerpf(0.040, 0.008, v)
				return Vector3(sin(a) * 0.008 * (1.0 - v), 0.252 + s * v * (0.135 if s > 0.0 else 0.085), -0.455 - 0.075 * v + cos(a) * l), 0.15, 0.15, grey)
			surf(g, 20, 12, func(u: float, v: float) -> Vector3:
				var a := u * TAU
				var l := lerpf(0.050, 0.010, v)
				return Vector3(s * (0.125 + v * 0.120), 0.105 - v * 0.075 + sin(a) * 0.008 * (1.0 - v), -0.115 - 0.060 * v + cos(a) * l), 0.15, 0.15, grey)
		# Unterkiefer unter dem Kinn, Backen verbinden ihn mit dem Kopf
		surf(g, 60, 16, func(u: float, v: float) -> Vector3: return jaw.call(u, v * TAU, 0.0), 0.5, 0.1,
			func(_u: float, _v: float) -> Color: return Color(0.80, 0.82, 0.82))
		for s: float in [-1.0, 1.0]:
			surf(g, 24, 20, func(u: float, v: float) -> Vector3: return cheek.call(s, u, v, 0.0), 0.3, 0.3,
				func(_u: float, v: float) -> Color: return Color(0.23, 0.31, 0.38).lerp(Color(0.80, 0.82, 0.82), smoothstep(0.05, 0.45, v))))
	_put(h, "haimaul", plain(Color(0.36, 0.035, 0.045), 0.3), func(g: Geo) -> void:
		surf(g, 50, 26, func(u: float, v: float) -> Vector3: return body.call((u - 0.5) * 2.0 * 1.60, 0.02 + v * 0.42, -0.008), 0.6, 0.4)
		surf(g, 60, 8, func(u: float, v: float) -> Vector3: return jaw.call(u, lerpf(1.2, 3.9, v), 0.0012), 0.5, 0.1)
		for s: float in [-1.0, 1.0]:
			surf(g, 24, 16, func(u: float, v: float) -> Vector3: return cheek.call(s, u, v, -0.005), 0.3, 0.3))
	_put(h, "haizaehne", plain(Color(0.90, 0.88, 0.80), 0.18), func(g: Geo) -> void:
		var tooth := func(p: Vector3, down: Vector3, along: Vector3, l: float) -> void:
			var out := down.cross(along).normalized()
			surf(g, 8, 5, func(u: float, v: float) -> Vector3:
				var a := u * TAU
				return p + down * v * l + (along * sin(a) * 0.0082 + out * cos(a) * 0.0034) * pow(1.0 - v, 0.8), 0.02, 0.02)
		for s: float in [-1.0, 1.0]:
			for i in 12:  # Oberkiefer: entlang des Randes von der Schnauze zum Mundwinkel
				var t := 0.045 + 0.028 * i
				var p: Vector3 = body.call(s * 1.60, t, -0.005)
				var q: Vector3 = body.call(s * 1.60, t + 0.01, -0.005)
				tooth.call(p + Vector3(0, 0.004, 0), Vector3(-s * 0.12, -1, 0).normalized(), (q - p).normalized(), 0.026 - 0.0008 * i)
		for i in 17:
			var u := 0.13 + 0.74 * i / 16.0
			var p2: Vector3 = jaw.call(u, 1.75, 0.0)
			tooth.call(p2 - Vector3(0, 0.004, 0), Vector3(0, 1, 0), ((jaw.call(u + 0.01, 1.75, 0.0) as Vector3) - p2).normalized(), 0.022))
	_put(h, "haiaugen", plain(Color(0.008, 0.008, 0.01), 0.06), func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			ball(g, body.call(s * 1.02, 0.175, -0.002), Vector3.ONE * 0.0135, 18, 12))
	_put(h, "haikiemen", plain(Color(0.05, 0.07, 0.09), 0.8), func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			for i in 4:
				hose(g, func(t: float) -> Vector3: return body.call(s * lerpf(1.15, 1.75, t), 0.435 + 0.026 * i + 0.012 * sin(t * PI), 0.0005), func(t: float) -> float: return 0.0022 * sin(t * PI) + 0.0003, 6, 12))


static func _elefant(h: Hat) -> void:
	var grey := Color(0.36, 0.37, 0.40)
	fur(h, _once("elefant", func() -> ArrayMesh:
		var g := Geo.new()
		dome(g, 0.080, 0.000, 0.232, 0.024, 0.86, func(a: float, v: float) -> float: return 0.012 * sin(v * PI) * absf(cos(a * 0.5 + PI * 0.5)), 64, 26)
		roll(g, 0.066, -0.014, 0.034, 0.026, 0.004, 0, 1.0)
		return g.commit()), Transform3D.IDENTITY, grey, 0.007, 12.0)
	for s: float in [-1.0, 1.0]:  # Ohren
		var e := Node3D.new()
		e.position = Vector3(s * 0.100, 0.120, -0.030)
		e.basis = Basis(Vector3.UP, -s * 0.42) * Basis(Vector3.BACK, -s * 0.10)
		h.add_child(e)
		var ear := func(u: float, v: float, o: float) -> Vector3:
			var a := lerpf(-2.05, 1.95, u)
			var r := v * (0.205 + 0.030 * sin(a * 2.0 + 0.6) - 0.035 * smoothstep(0.2, 1.4, a))
			return Vector3(s * (cos(a) * r + 0.0), sin(a) * r, 0.030 * sin(v * 4.2 + a * 1.3) * v + o)
		fur(e, _once("ohr%s" % s, func() -> ArrayMesh:
			var g := Geo.new()
			surf(g, 44, 20, func(u: float, v: float) -> Vector3: return ear.call(u if s > 0.0 else 1.0 - u, v, -0.006), 0.5, 0.2)
			return g.commit()), Transform3D.IDENTITY, grey, 0.007, 12.0)
		_put(e, "ohrinnen%s" % s, cloth("velvet", Color(0.62, 0.34, 0.36), 6.0, 1.0, 1.0), func(g: Geo) -> void:
			surf(g, 44, 20, func(u: float, v: float) -> Vector3: return ear.call(u, v * 0.965, 0.002), 0.5, 0.2))
		h.wave(e, Vector3.UP, 0.20, 2.6, 0.0 if s < 0.0 else 0.25)
		h.sway(e, 0.03, 90.0, 5.0, 0.5)
		_put(h, "stosszahn%s" % s, plain(Color(0.88, 0.84, 0.72), 0.25), func(g: Geo) -> void:
			hose(g, func(t: float) -> Vector3: return bez(Vector3(s * 0.062, 0.092, 0.125), Vector3(s * 0.078, 0.060, 0.185), Vector3(s * 0.080, 0.075, 0.235), Vector3(s * 0.066, 0.125, 0.262), t),
				func(t: float) -> float: return 0.0125 * pow(1.0 - t, 0.6) + 0.001, 16, 24))
		_put(h, "elefantauge%s" % s, plain(Color(0.012, 0.010, 0.010), 0.07), func(g: Geo) -> void: ball(g, Vector3(s * 0.072, 0.158, 0.098), Vector3.ONE * 0.0125, 18, 12))
		_put(h, "elefantweiss%s" % s, plain(Color(0.88, 0.88, 0.86), 0.2), func(g: Geo) -> void: ball(g, Vector3(s * 0.0695, 0.157, 0.0935), Vector3(0.0175, 0.0185, 0.012), 18, 12))
	# Rüssel: Kette aus Ringen, jeder dreht sich ein wenig gegen den vorigen
	var link: Node3D = h
	var bends: Array[float] = [0.55, 0.40, 0.28, 0.05, -0.30, -0.48, -0.55, -0.55, -0.45]
	for i in bends.size():
		var n := Node3D.new()
		n.position = Vector3(0, 0.128, 0.118) if i == 0 else Vector3(0, 0, 0.036)
		n.basis = Basis(Vector3.RIGHT, bends[i])
		link.add_child(n)
		var r0 := lerpf(0.044, 0.017, float(i) / bends.size())
		var r1 := lerpf(0.044, 0.017, float(i + 1) / bends.size())
		fur(n, _once("ruessel%d" % i, func() -> ArrayMesh:
			var g := Geo.new()
			surf(g, 24, 14, func(u: float, v: float) -> Vector3:
				var a := -u * TAU
				var r := lerpf(r0, r1, v) * (1.0 - 0.10 * pow(absf(v * 2.0 - 1.0), 3.0)) * (sqrt(maxf(1.0 - pow(maxf(v - 0.6, 0.0) / 0.4, 2.0), 0.0)) if i == bends.size() - 1 else 1.0)
				return Vector3(sin(a) * r, cos(a) * r, lerpf(-0.010, 0.044, v)), 0.25, 0.06)
			return g.commit()), Transform3D.IDENTITY, grey, 0.005, 12.0)
		if i > 0:
			h.wave(n, Vector3.RIGHT, 0.075, 1.7, -0.55 * i)
			h.wave(n, Vector3.UP, 0.06, 1.1, -0.4 * i)
		if i == bends.size() - 1:
			_put(n, "nasenloch", plain(Color(0.10, 0.05, 0.05), 0.6), func(g: Geo) -> void:
				for s: float in [-1.0, 1.0]:
					ball(g, Vector3(s * 0.0062, 0.001, 0.043), Vector3(0.0036, 0.0046, 0.004), 10, 8))
		link = n
	_bommel(h, Vector3(0, 0.226, -0.01), 0.010, Color(0.20, 0.20, 0.22), 0.030)


static func _bombe(h: Hat) -> void:
	var black := iron(Color(0.15, 0.15, 0.165), 0.8)
	_put(h, "bombe", black, func(g: Geo) -> void:
		ball(g, Vector3(0, 0.030, 0.0), Vector3.ONE * 0.196, 48, 30)
		g.lathe(PackedVector2Array([Vector2(0.066, 0.205), Vector2(0.060, 0.222), Vector2(0.060, 0.252), Vector2(0.054, 0.258), Vector2(0.040, 0.258), Vector2(0.038, 0.240), Vector2(0.0, 0.240)]), 36))
	_put(h, "bombenauge", plain(Color(0.92, 0.92, 0.90), 0.22), func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			ball(g, Vector3(s * 0.050, 0.062, 0.186), Vector3(0.021, 0.038, 0.010), 20, 14))
	_put(h, "bombenlunte", cloth("knit", Color(0.62, 0.54, 0.40), 16.0), func(g: Geo) -> void:
		hose(g, func(t: float) -> Vector3: return bez(Vector3(0, 0.24, 0), Vector3(0.005, 0.32, 0), Vector3(0.05, 0.34, -0.02), Vector3(0.082, 0.312, -0.045), t), func(_t: float) -> float: return 0.0085, 10, 24))
	var f := Fx.fuse()
	f.position = Vector3(0.082, 0.312, -0.045)
	h.add_child(f)
