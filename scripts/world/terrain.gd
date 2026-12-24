class_name Terrain
extends RefCounted
## Gelände aus einer Höhenfunktion: feines Netz für den befahrbaren Bereich (Bild, Kollision und Höhenabfrage benutzen
## dieselben Dreiecke, darum schwebt nichts) und ein grobes Netz für die Landschaft dahinter.

var x0: float
var z0: float
var step: float
var nx: int
var nz: int
var h := PackedFloat32Array()


## height(x, z) -> m. Bereich -hx..hx, -hz..hz
func _init(height: Callable, hx: float, hz: float, step_m: float = 0.5) -> void:
	x0 = -hx
	z0 = -hz
	step = step_m
	nx = int(round(hx * 2.0 / step)) + 1
	nz = int(round(hz * 2.0 / step)) + 1
	for row: PackedFloat32Array in _rows(nz, func(iz: int) -> PackedFloat32Array:
			var r := PackedFloat32Array()
			r.resize(nx)
			for ix in nx:
				r[ix] = height.call(x0 + ix * step, z0 + iz * step)
			return r):
		h.append_array(row)


## Rechnet f(0) .. f(n - 1) auf allen Prozessorkernen (die Karten wären sonst mehrere Sekunden lang nicht da).
static func _rows(n: int, f: Callable) -> Array:
	var out: Array = []
	out.resize(n)
	var id := WorkerThreadPool.add_group_task(func(i: int) -> void: out[i] = f.call(i), n, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(id)
	return out


func height_at(x: float, z: float) -> float:
	var fx := clampf((x - x0) / step, 0.0, nx - 1.001)
	var fz := clampf((z - z0) / step, 0.0, nz - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var i := iz * nx + ix
	var a := h[i]
	var d := h[i + nx + 1]
	if fx >= fz:  # Dreieck a - b - d
		var b := h[i + 1]
		return a + (b - a) * fx + (d - b) * fz
	var c := h[i + nx]
	return a + (d - c) * fx + (c - a) * fz


func normal_at(x: float, z: float) -> Vector3:
	var e := step
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


## Netz mit weichen Normalen; paint(x, z, y, steil) -> Color landet als Eckfarbe im Bodenshader.
func mesh(paint: Callable) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	v.resize(nx * nz)
	n.resize(nx * nz)
	for row: PackedColorArray in _rows(nz, func(iz: int) -> PackedColorArray:
			var r := PackedColorArray()
			r.resize(nx)
			for ix in nx:
				r[ix] = paint.call(x0 + ix * step, z0 + iz * step)
			return r):
		c.append_array(row)
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			var x := x0 + ix * step
			var z := z0 + iz * step
			var l := h[i - 1] if ix > 0 else h[i]
			var r := h[i + 1] if ix < nx - 1 else h[i]
			var u := h[i - nx] if iz > 0 else h[i]
			var d := h[i + nx] if iz < nz - 1 else h[i]
			var nn := Vector3(l - r, 2.0 * step, u - d).normalized()
			v[i] = Vector3(x, h[i], z)
			n[i] = nn
			if ix < nx - 1 and iz < nz - 1:
				idx[k] = i
				idx[k + 1] = i + 1
				idx[k + 2] = i + nx + 1
				idx[k + 3] = i
				idx[k + 4] = i + nx + 1
				idx[k + 5] = i + nx
				k += 6
	return _commit(v, n, c, idx)


static func _commit(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func collider(parent: Node3D) -> StaticBody3D:
	var f := PackedVector3Array()
	f.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		var z := z0 + iz * step
		for ix in nx - 1:
			var i := iz * nx + ix
			var x := x0 + ix * step
			var a := Vector3(x, h[i], z)
			var d := Vector3(x + step, h[i + nx + 1], z + step)
			f[k] = a
			f[k + 1] = Vector3(x + step, h[i + 1], z)
			f[k + 2] = d
			f[k + 3] = a
			f[k + 4] = d
			f[k + 5] = Vector3(x, h[i + nx], z + step)
			k += 6
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(f)
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


## Umland: Ringe um den befahrbaren Bereich, nach außen immer gröber. r = Ausdehnung (m)
static func far_mesh(height: Callable, paint: Callable, hx: float, hz: float, r: float, rings: int, around: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for ring: Array in _rows(rings + 1, func(i: int) -> Array:
			var rv := PackedVector3Array()
			var rc := PackedColorArray()
			var f := float(i) / rings
			var grow := (r - maxf(hx, hz)) * pow(f, 1.9)
			for j in around:
				var t := float(j) / around * 4.0
				var side := int(t)
				var q := (t - side) * 2.0 - 1.0
				# Rechteck, das nach außen rund wird
				var p: Vector2 = [Vector2(q, -1), Vector2(1, q), Vector2(-q, 1), Vector2(-1, -q)][side]
				var rect := p * Vector2(hx, hz)
				var circ := rect.normalized() * (maxf(hx, hz) + grow)
				var w := rect.lerp(circ, smoothstep(0.0, 0.5, f)) if i > 0 else rect
				if i > 0:
					w += rect.normalized() * grow * (1.0 - smoothstep(0.0, 0.5, f))
				var y: float = height.call(w.x, w.y)
				if i == 0:
					w -= rect.normalized() * 1.5
					y = float(height.call(w.x, w.y)) - 0.5  # schiebt sich unter das feine Netz
				rv.append(Vector3(w.x, y, w.y))
				rc.append(paint.call(w.x, w.y))
			return [rv, rc]):
		v.append_array(ring[0])
		c.append_array(ring[1])
	n.resize(v.size())
	for i in rings:
		for j in around:
			var a := i * around + j
			var b := i * around + (j + 1) % around
			for t: Array in [[a, b, b + around], [a, b + around, a + around]]:
				var cr := (v[t[2]] - v[t[0]]).cross(v[t[1]] - v[t[0]])
				var tri := t if cr.y > 0.0 else [t[0], t[2], t[1]]
				if cr.y < 0.0:
					cr = -cr
				for q: int in tri:
					idx.append(q)
					n[q] += cr
	for i in n.size():
		n[i] = n[i].normalized()
	return _commit(v, n, c, idx)


# --- Hilfen für Höhenfunktionen -------------------------------------------------------------

## Abstand zum Vieleck: innen negativ, außen positiv.
static func poly_dist(p: Vector2, poly: PackedVector2Array) -> float:
	var d := INF
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		var e := b - a
		var w := p - a
		d = minf(d, (w - e * clampf(w.dot(e) / e.length_squared(), 0.0, 1.0)).length_squared())
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return -sqrt(d) if inside else sqrt(d)


## Abstand zu einem offenen Linienzug.
static func line_dist(p: Vector2, line: PackedVector2Array) -> float:
	var d := INF
	for i in line.size() - 1:
		var e := line[i + 1] - line[i]
		var w := p - line[i]
		d = minf(d, (w - e * clampf(w.dot(e) / e.length_squared(), 0.0, 1.0)).length_squared())
	return sqrt(d)


## Eckigen Linienzug zu einer weichen Kurve mit gleichmäßigen Schritten machen.
static func smooth_line(pts: PackedVector2Array, step_m: float, closed: bool = false) -> PackedVector2Array:
	var c := Curve2D.new()
	var n := pts.size()
	for i in n + (1 if closed else 0):
		var p := pts[i % n]
		var a := pts[posmod(i - 1, n)] if closed or i > 0 else p
		var b := pts[(i + 1) % n] if closed or i < n - 1 else p
		var t := (b - a) * 0.17
		c.add_point(p, -t, t)
	c.bake_interval = step_m
	var out := PackedVector2Array()
	var l := c.get_baked_length()
	var k := maxi(int(round(l / step_m)), 1)
	for i in k + (0 if closed else 1):
		out.append(c.sample_baked(l * i / k, true))
	return out
