class_name MeshBuilder
extends RefCounted
## Sammelt Röhren, Quader, Loft-Körper und fertige Meshes und baut daraus EIN Mesh.
## Loft = Körper aus Querschnitt-Ringen (Ellipse/Superellipse) entlang der Y-Achse.
## Ring = Vector4(y, halbe Breite x, halbe Tiefe z, Verschiebung z).
## Godot: Vorderseite = Dreieck im Uhrzeigersinn, das regelt _push_tri automatisch.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var idx := PackedInt32Array()


func is_empty() -> bool:
	return verts.is_empty()


# --- Bausteine ----------------------------------------------------------------

func add_mesh(mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY, surface: int = 0) -> void:
	var arr := mesh.surface_get_arrays(surface)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var u: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var base := verts.size()
	var nb := xf.basis.inverse().transposed()
	for i in v.size():
		verts.push_back(xf * v[i])
		norms.push_back((nb * n[i]).normalized())
		uvs.push_back(u[i] if i < u.size() else Vector2.ZERO)
	if ind.is_empty():
		for i in v.size():
			idx.push_back(base + i)
	else:
		for i in ind.size():
			idx.push_back(base + ind[i])


func add_tube(a: Vector3, b: Vector3, r0: float, r1: float = -1.0, sides: int = 6, caps: bool = false) -> void:
	if r1 < 0.0:
		r1 = r0
	var axis := b - a
	var length := axis.length()
	if length < 0.00001:
		return
	var y := axis / length
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	var base := verts.size()
	var slope := (r1 - r0) / length
	for ring in 2:
		var p := a if ring == 0 else b
		var r := r0 if ring == 0 else r1
		for j in sides + 1:
			var t := TAU * float(j) / float(sides)
			var d := x * cos(t) + z * sin(t)
			verts.push_back(p + d * r)
			norms.push_back((d - y * slope).normalized())
			uvs.push_back(Vector2(float(j) / float(sides), float(ring)))
	for j in sides:
		var i0 := base + j
		var i1 := base + j + 1
		var i2 := base + sides + 1 + j
		var i3 := base + sides + 1 + j + 1
		var n_out := norms[i0] + norms[i1]
		_push_tri(i0, i1, i2, n_out)
		_push_tri(i1, i3, i2, n_out)
	if caps:
		_add_disc(a, -y, r0, sides, x, z)
		_add_disc(b, y, r1, sides, x, z)


func _add_disc(c: Vector3, n: Vector3, r: float, sides: int, x: Vector3, z: Vector3) -> void:
	var base := verts.size()
	verts.push_back(c)
	norms.push_back(n)
	uvs.push_back(Vector2(0.5, 0.5))
	for j in sides + 1:
		var t := TAU * float(j) / float(sides)
		verts.push_back(c + (x * cos(t) + z * sin(t)) * r)
		norms.push_back(n)
		uvs.push_back(Vector2(0.5 + 0.5 * cos(t), 0.5 + 0.5 * sin(t)))
	for j in sides:
		_push_tri(base, base + 1 + j, base + 2 + j, n)


## Gebogener Draht: Röhre entlang eines Linienzuges.
func add_polyline_tube(points: PackedVector3Array, r: float, sides: int = 5) -> void:
	for i in points.size() - 1:
		add_tube(points[i], points[i + 1], r, r, sides, false)


func add_box(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var normals: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for n in normals:
		var u := n.cross(Vector3.UP) if absf(n.y) < 0.9 else n.cross(Vector3.RIGHT)
		u = u.normalized()
		var v := n.cross(u)
		var hn := absf(n.x) * h.x + absf(n.y) * h.y + absf(n.z) * h.z
		var hu := absf(u.x) * h.x + absf(u.y) * h.y + absf(u.z) * h.z
		var hv := absf(v.x) * h.x + absf(v.y) * h.y + absf(v.z) * h.z
		var base := verts.size()
		var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for c in corners:
			var p := n * hn + u * (hu * c.x) + v * (hv * c.y)
			verts.push_back(center + basis * p)
			norms.push_back((basis * n).normalized())
			uvs.push_back(Vector2((c.x + 1.0) * 0.5, (c.y + 1.0) * 0.5))
		var nn := norms[base]
		_push_tri(base, base + 1, base + 2, nn)
		_push_tri(base + 1, base + 3, base + 2, nn)


## Ebenes Viereck p0-p1-p2-p3 (im Kreis angeordnet), flach schattiert.
func add_quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n_out: Vector3) -> void:
	var base := verts.size()
	for p in [p0, p1, p2, p3]:
		verts.push_back(p)
		norms.push_back(n_out)
	uvs.push_back(Vector2(0, 0))
	uvs.push_back(Vector2(1, 0))
	uvs.push_back(Vector2(1, 1))
	uvs.push_back(Vector2(0, 1))
	_push_tri(base, base + 1, base + 2, n_out)
	_push_tri(base, base + 2, base + 3, n_out)


func add_tri(p0: Vector3, p1: Vector3, p2: Vector3, n_out: Vector3) -> void:
	var base := verts.size()
	for p in [p0, p1, p2]:
		verts.push_back(p)
		norms.push_back(n_out)
	uvs.push_back(Vector2(0, 0))
	uvs.push_back(Vector2(1, 0))
	uvs.push_back(Vector2(0.5, 1))
	_push_tri(base, base + 1, base + 2, n_out)


func add_loft(rings: Array, xf: Transform3D = Transform3D.IDENTITY, segs: int = 20,
		squareness: float = 2.0, uv_scale: Vector2 = Vector2.ONE) -> void:
	var n := rings.size()
	if n < 2:
		return
	var expo := 2.0 / squareness
	var pos: Array = []
	for i in n:
		var r: Vector4 = rings[i]
		var row := PackedVector3Array()
		row.resize(segs)
		var rx := maxf(r.y, 0.0004)
		var rz := maxf(r.z, 0.0004)
		for j in segs:
			var t := TAU * float(j) / float(segs)
			var c := cos(t)
			var s := sin(t)
			row[j] = Vector3(rx * signf(c) * pow(absf(c), expo), r.x, rz * signf(s) * pow(absf(s), expo) + r.w)
		pos.append(row)

	var vcoord := PackedFloat32Array()
	vcoord.resize(n)
	var acc := 0.0
	for i in n:
		if i > 0:
			acc += ((pos[i] as PackedVector3Array)[0] - (pos[i - 1] as PackedVector3Array)[0]).length()
		vcoord[i] = acc

	# Orientierung der Flächennormalen einmal bestimmen (wichtig bei umgeklappten Pfaden)
	var sgn := 1.0
	for i in range(1, n - 1):
		var r: Vector4 = rings[i]
		if r.y + r.z < 0.03:
			continue
		var row_i: PackedVector3Array = pos[i]
		var dj0 := row_i[1] - row_i[segs - 1]
		var di0 := (pos[i + 1] as PackedVector3Array)[0] - (pos[i - 1] as PackedVector3Array)[0]
		var nn0 := dj0.cross(di0)
		var rad0 := Vector3(row_i[0].x, 0.0, row_i[0].z - r.w)
		if nn0.length() > 1e-9 and rad0.length() > 1e-3:
			sgn = 1.0 if nn0.dot(rad0) > 0.0 else -1.0
			break

	var base := verts.size()
	var nb := xf.basis.inverse().transposed()
	for i in n:
		var r: Vector4 = rings[i]
		var row_i: PackedVector3Array = pos[i]
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, n - 1)
		var tiny := r.y + r.z < 0.006
		for j in segs + 1:
			var jj := j % segs
			var p := row_i[jj]
			var nrm: Vector3
			if tiny:
				var dir := 1.0
				if i == 0:
					dir = signf((rings[0] as Vector4).x - (rings[1] as Vector4).x)
				elif i == n - 1:
					dir = signf((rings[n - 1] as Vector4).x - (rings[n - 2] as Vector4).x)
				nrm = Vector3(0.0, dir, 0.0)
			else:
				var dj := row_i[(jj + 1) % segs] - row_i[(jj - 1 + segs) % segs]
				var di := (pos[i1] as PackedVector3Array)[jj] - (pos[i0] as PackedVector3Array)[jj]
				nrm = dj.cross(di) * sgn
				if nrm.length() < 1e-9:
					nrm = Vector3(p.x, 0.0, p.z - r.w)
				nrm = nrm.normalized()
			verts.push_back(xf * p)
			norms.push_back((nb * nrm).normalized())
			uvs.push_back(Vector2(float(j) / float(segs) * uv_scale.x, vcoord[i] * uv_scale.y))

	for i in n - 1:
		for j in segs:
			var a := base + i * (segs + 1) + j
			var b := a + 1
			var c := a + segs + 1
			var d := c + 1
			var n_out := norms[a] + norms[b] + norms[c] + norms[d]
			_push_tri(a, b, c, n_out)
			_push_tri(b, d, c, n_out)


func add_ellipsoid(center: Vector3, radii: Vector3, basis: Basis = Basis.IDENTITY, segs: int = 14, steps: int = 7) -> void:
	var xf := Transform3D(basis, center)
	add_loft(ellipsoid_rings(radii.x, radii.y, radii.z, steps), xf, segs)


## Kapsel-/Kegelstumpf-Glied von y=0 nach y=-length (Rundung oben r0, unten r1).
func add_limb(length: float, r0: float, r1: float, xf: Transform3D = Transform3D.IDENTITY, segs: int = 14,
		cap_steps: int = 4, squareness: float = 2.0) -> void:
	add_loft(limb_rings(length, r0, r1, cap_steps), xf, segs, squareness)


# --- Ausgabe ----------------------------------------------------------------

func commit(into: ArrayMesh, material: Material = null) -> void:
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		into.surface_set_material(into.get_surface_count() - 1, material)


func build(material: Material = null) -> ArrayMesh:
	var m := ArrayMesh.new()
	commit(m, material)
	return m


func _push_tri(a: int, b: int, c: int, n_out: Vector3) -> void:
	var cr := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if cr.dot(n_out) > 0.0:
		idx.push_back(a)
		idx.push_back(c)
		idx.push_back(b)
	else:
		idx.push_back(a)
		idx.push_back(b)
		idx.push_back(c)


# --- Ring-Hilfen -----------------------------------------------------------

## Ellipsoid von unten nach oben.
static func ellipsoid_rings(rx: float, ry: float, rz: float, steps: int = 7) -> Array:
	var rings: Array = []
	var total := steps * 2
	for k in total + 1:
		var a := -PI * 0.5 + PI * float(k) / float(total)
		rings.append(Vector4(ry * sin(a), rx * cos(a), rz * cos(a), 0.0))
	return rings


## Gerundetes Glied: obere Halbkugel (r0) um y=0, untere Halbkugel (r1) um y=-length.
static func limb_rings(length: float, r0: float, r1: float, cap_steps: int = 4) -> Array:
	var rings: Array = []
	# unten (Spitze) -> Mitte -> oben
	for k in cap_steps + 1:
		var a := -PI * 0.5 + (PI * 0.5) * float(k) / float(cap_steps)
		rings.append(Vector4(-length + r1 * sin(a), r1 * cos(a), r1 * cos(a), 0.0))
	for k in range(cap_steps + 1):
		var a := (PI * 0.5) * float(k) / float(cap_steps)
		rings.append(Vector4(r0 * sin(a), r0 * cos(a), r0 * cos(a), 0.0))
	return rings


## Radius (rx, rz, zshift) einer Ring-Liste in der Höhe y (linear dazwischen).
static func ring_at(rings: Array, y: float) -> Vector4:
	for i in rings.size() - 1:
		var a: Vector4 = rings[i]
		var b: Vector4 = rings[i + 1]
		if (y >= a.x and y <= b.x) or (y <= a.x and y >= b.x):
			var span := b.x - a.x
			var t := 0.0 if absf(span) < 1e-6 else (y - a.x) / span
			return Vector4(y, lerpf(a.y, b.y, t), lerpf(a.z, b.z, t), lerpf(a.w, b.w, t))
	return rings[rings.size() - 1]


## Dünnes Band um einen Körper (Reflexstreifen, Nähte): Ringe des Körpers bei y0..y1 etwas aufgeblasen.
static func band_rings(body: Array, y0: float, y1: float, grow: float = 0.004, steps: int = 2) -> Array:
	var out: Array = []
	for k in steps + 1:
		var y := lerpf(y0, y1, float(k) / float(steps))
		var r := ring_at(body, y)
		out.append(Vector4(y, r.y + grow, r.z + grow, r.w))
	return out
