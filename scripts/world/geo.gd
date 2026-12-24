class_name Geo
extends RefCounted
## Baut Geometrie für die Welt: UVs in Metern (für fotografische Texturen), zweite UV für Aufschriften,
## Eckfarbe R = Rostneigung. Die Tangenten für Normalmaps werden beim Ausgeben berechnet.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
var rust: float = 0.0  ## wird jedem neuen Punkt als Farbe R mitgegeben


func _tri(a: int, b: int, c: int, n: Vector3) -> void:
	var cr := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	idx.push_back(a)
	if cr.dot(n) > 0.0:
		idx.push_back(c)
		idx.push_back(b)
	else:
		idx.push_back(b)
		idx.push_back(c)


func _v(p: Vector3, n: Vector3, uv: Vector2, uv2: Vector2 = Vector2(-1.0, -1.0)) -> int:
	verts.push_back(p)
	norms.push_back(n)
	uvs.push_back(uv)
	uv2s.push_back(uv2)
	cols.push_back(Color(rust, 0.0, 0.0))
	return verts.size() - 1


## Viereck p0-p1-p2-p3 (reihum). uv0..uv1: p0/p3 links, p1/p2 rechts.
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, uv0 := Vector2.ZERO, uv1 := Vector2(-1.0, -1.0),
		l0 := Vector2(-1.0, -1.0), l1 := Vector2(-1.0, -1.0)) -> void:
	if uv1.x < 0.0:
		uv1 = uv0 + Vector2((p1 - p0).length(), (p3 - p0).length())
	var a := _v(p0, n, uv0, l0)
	var b := _v(p1, n, Vector2(uv1.x, uv0.y), Vector2(l1.x, l0.y))
	var c := _v(p2, n, uv1, l1)
	var d := _v(p3, n, Vector2(uv0.x, uv1.y), Vector2(l0.x, l1.y))
	_tri(a, b, c, n)
	_tri(a, c, d, n)


func tri(p0: Vector3, p1: Vector3, p2: Vector3, n: Vector3) -> void:
	var ax := (p1 - p0).normalized()
	var ay := n.cross(ax)
	var a := _v(p0, n, Vector2.ZERO)
	var b := _v(p1, n, Vector2((p1 - p0).dot(ax), (p1 - p0).dot(ay)))
	var c := _v(p2, n, Vector2((p2 - p0).dot(ax), (p2 - p0).dot(ay)))
	_tri(a, b, c, n)


func box(c: Vector3, s: Vector3, b: Basis = Basis.IDENTITY, uvo := Vector2.ZERO) -> void:
	var h := s * 0.5
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var up := Vector3.UP if absf(n.y) < 0.5 else Vector3.FORWARD
		var u := up.cross(n)
		var hn := absf(n.dot(h))
		var hu := absf(u.dot(h))
		var hv := absf(up.dot(h))
		quad(c + b * (n * hn - u * hu - up * hv), c + b * (n * hn + u * hu - up * hv),
			c + b * (n * hn + u * hu + up * hv), c + b * (n * hn - u * hu + up * hv), (b * n).normalized(), uvo, uvo + Vector2(hu, hv) * 2.0)


## Röhre von a nach b.
func tube(a: Vector3, b: Vector3, r0: float, r1: float = -1.0, sides: int = 8, caps: bool = false) -> void:
	if r1 < 0.0:
		r1 = r0
	var ax := b - a
	var l := ax.length()
	if l < 0.0001:
		return
	var y := ax / l
	var ref := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	var base := verts.size()
	for ring in 2:
		for j in sides + 1:
			var t := TAU * float(j) / float(sides)
			var d := x * cos(t) + z * sin(t)
			_v((a if ring == 0 else b) + d * (r0 if ring == 0 else r1), d, Vector2(t * maxf(r0, r1), l * float(ring)))
	for j in sides:
		var n := norms[base + j] + norms[base + j + 1]
		_tri(base + j, base + j + 1, base + sides + 1 + j, n)
		_tri(base + j + 1, base + sides + 2 + j, base + sides + 1 + j, n)
	if caps:
		disc(a, -y, r0, sides)
		disc(b, y, r1, sides)


func disc(c: Vector3, n: Vector3, r: float, sides: int = 24, r_in: float = 0.0) -> void:
	var ref := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(n).normalized()
	var z := x.cross(n)
	for j in sides:
		var d0 := x * cos(TAU * float(j) / sides) + z * sin(TAU * float(j) / sides)
		var d1 := x * cos(TAU * float(j + 1) / sides) + z * sin(TAU * float(j + 1) / sides)
		var ia := _v(c + d0 * r, n, Vector2(d0.dot(x), d0.dot(z)) * r)
		var ib := _v(c + d1 * r, n, Vector2(d1.dot(x), d1.dot(z)) * r)
		var ic := _v(c + d1 * r_in, n, Vector2(d1.dot(x), d1.dot(z)) * r_in)
		_tri(ia, ib, ic, n)
		if r_in > 0.0:
			var ie := _v(c + d0 * r_in, n, Vector2(d0.dot(x), d0.dot(z)) * r_in)
			_tri(ia, ic, ie, n)


func path(pts: PackedVector3Array, r: float, sides: int = 6) -> void:
	for i in pts.size() - 1:
		tube(pts[i], pts[i + 1], r, r, sides)


## Drehkörper um die Y-Achse. prof = Punkte (Radius, Höhe) von unten nach oben; logo: Bogenlänge der Aufschrift in Radiant.
func lathe(prof: PackedVector2Array, sides: int = 32, o := Vector3.ZERO, smooth_v: bool = false, inside: bool = false,
		logo := Vector4(-1.0, 0.0, 0.0, 0.0), b := Basis.IDENTITY) -> void:
	var v := 0.0
	var ref_r := 0.0
	for p in prof:
		ref_r = maxf(ref_r, p.x)
	for i in prof.size() - 1:
		var p0 := prof[i]
		var p1 := prof[i + 1]
		var d := p1 - p0
		var l := d.length()
		if l < 0.00001:
			continue
		var nn := Vector2(d.y, -d.x) / l
		var n0 := nn
		var n1 := nn
		if smooth_v:
			if i > 0:
				var e := p0 - prof[i - 1]
				n0 = (nn + Vector2(e.y, -e.x).normalized()).normalized()
			if i < prof.size() - 2:
				var e2 := prof[i + 2] - p1
				n1 = (nn + Vector2(e2.y, -e2.x).normalized()).normalized()
		var sg := -1.0 if inside else 1.0
		var base := verts.size()
		for j in sides + 1:
			var t := TAU * float(j) / float(sides)
			var c := Vector3(cos(t), 0.0, sin(t))
			var l0 := Vector2(-1.0, -1.0)
			var l1 := l0
			if logo.x >= 0.0:  # logo = (Mitte rad, halbe Breite rad, y0, y1)
				var lu := 0.5 - angle_difference(logo.x, t) / (2.0 * logo.y)
				l0 = Vector2(lu, (p0.y - logo.z) / (logo.w - logo.z))
				l1 = Vector2(lu, (p1.y - logo.z) / (logo.w - logo.z))
			_v(o + b * (c * p0.x + Vector3(0, p0.y, 0)), b * (c * n0.x + Vector3(0, n0.y, 0)) * sg, Vector2(t * ref_r, v), l0)
			_v(o + b * (c * p1.x + Vector3(0, p1.y, 0)), b * (c * n1.x + Vector3(0, n1.y, 0)) * sg, Vector2(t * ref_r, v + l), l1)
		for j in sides:
			var q := base + j * 2
			var n := norms[q] + norms[q + 1] + norms[q + 2] + norms[q + 3]
			_tri(q, q + 2, q + 1, n)
			_tri(q + 2, q + 3, q + 1, n)
		v += l


func add(o: Geo, xf: Transform3D) -> void:
	var b := verts.size()
	for i in o.verts.size():
		verts.push_back(xf * o.verts[i])
		norms.push_back((xf.basis * o.norms[i]).normalized())
	uvs.append_array(o.uvs)
	uv2s.append_array(o.uv2s)
	cols.append_array(o.cols)
	for i in o.idx:
		idx.push_back(b + i)


func commit(into: ArrayMesh = null, mat: Material = null) -> ArrayMesh:
	if into == null:
		into = ArrayMesh.new()
	if verts.is_empty():
		return into
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.generate_tangents()
	st.commit(into)
	if mat != null:
		into.surface_set_material(into.get_surface_count() - 1, mat)
	return into


## Eckige Kontur abrunden (r = Radius je Ecke, seg = Unterteilung).
static func rounded(pts: PackedVector2Array, r: float, seg: int = 4) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var a := pts[(i + n - 1) % n] - p
		var b := pts[(i + 1) % n] - p
		var k := minf(r, minf(a.length(), b.length()) * 0.45)
		var p0 := p + a.normalized() * k
		var p1 := p + b.normalized() * k
		for j in seg + 1:
			var t := float(j) / seg
			out.append(p0.lerp(p, t).lerp(p.lerp(p1, t), t))
	return out


## Seitenansicht (x = nach hinten (+Z), y = Höhe) quer zur Fahrtrichtung ausziehen: Breite w entlang X, Mitte bei x0.
func prism(poly: PackedVector2Array, w: float, x0: float = 0.0, xf := Transform3D.IDENTITY) -> void:
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	var sg := 1.0 if area > 0.0 else -1.0
	var d := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		var l := e.length()
		if l < 0.0001:
			continue
		var nn := Vector3(0.0, -e.x, e.y).normalized() * sg
		quad(xf * Vector3(x0 - w * 0.5, a.y, a.x), xf * Vector3(x0 + w * 0.5, a.y, a.x), xf * Vector3(x0 + w * 0.5, b.y, b.x), xf * Vector3(x0 - w * 0.5, b.y, b.x),
			(xf.basis * nn).normalized(), Vector2(0.0, d), Vector2(w, d + l))
		d += l
	var ids := Geometry2D.triangulate_polygon(poly)
	for s: float in [-1.0, 1.0]:
		var n := (xf.basis * Vector3(s, 0, 0)).normalized()
		var base := verts.size()
		for p in poly:
			_v(xf * Vector3(x0 + s * w * 0.5, p.y, p.x), n, p)
		for i in range(0, ids.size(), 3):
			_tri(base + ids[i], base + ids[i + 1], base + ids[i + 2], n)
