class_name Shatter
extends RefCounted
## Lässt ein Bauwerk (Haus, Regal, Tank, Hallendach) zerbersten. Läuft in Arbeitsfäden, damit das Bild nicht stockt.
## Das Netz wird mit schrägen Ebenen immer weiter durchgeschnitten, längs der Bretter in lange, sonst in klobige Stücke;
## Wände bekommen dabei eine Dicke. Ganz nah am Knall bleibt nur Kleinholz, weiter weg fliegen und stürzen große Stücke,
## und was außer Reichweite ist, bleibt als Ruine stehen.

const THICK := 0.15
enum Kind { NONE, PLANK, STONE, METAL, SHINGLE, SNOW, GLASS }

## Der Knall: Ort, Reichweite für Bauwerke und für lose Teile, Weite der Druckwelle
class Spot:
	var pos: Vector3
	var r := 32.0
	var reach := 52.0
	var wave := 80.0

	func _init(p: Vector3, radius: float, loose: float, w: float) -> void:
		pos = p
		r = radius
		reach = loose
		wave = w

	func delay(d: float) -> float:  # dieselbe Kurve wie die Druckwelle in Explosion._process
		return 0.55 * (1.0 - sqrt(maxf(1.0 - d / wave, 0.0)))


class Build:
	var node: MeshInstance3D
	var xf: Transform3D
	var box: AABB
	var surfs: Array = []  ## [Felder, Material]
	var kinds := PackedInt32Array()  ## was davon als Kleinkram wegfliegt
	var params: Dictionary = {}  ## Farbe, Rost und Aufschrift lackierter Teile
	var has := PackedInt32Array()  ## 1 = zweites UV, 2 = Eckenfarben
	var inner: Material  ## Bruchkante und Innenseite
	var inner_stone: Material  ## dasselbe für gemauerte Wände in einem Holzhaus
	var snow := 0.0  ## so viel Schnee lag auf dem, was wegfliegt (m²)
	var grain := Vector3(1.9, 1.9, 1.9)  ## übliche Größe eines Bruchstücks
	var house := false  ## innen kommen Balken und Dielen zum Vorschein
	var sheet := false  ## Blech auf Stahl: verbiegt sich, statt zu brechen
	var slim := false  ## Regal, Gerüst, Steg: fällt ganz oder gar nicht
	var size := 1.0
	var grow := 1.0  ## Anteil der Reichweite: Von einem riesigen Dach bricht nur die Mitte ein
	var delay := 0.0
	var bits: Array[Bit] = []
	var zones: Array[AABB] = []  ## wo etwas wegbricht (in frame): Was dort hängt oder steht, fällt mit
	var spray: Array[PackedFloat32Array] = []  ## je Art: Lage, Flug (siehe debris.gdshader)
	var rest: ArrayMesh
	var frame: Transform3D
	var made := 0
	var swapped := false
	var took := 0.0
	var clock := PackedInt64Array([0, 0, 0, 0, 0, 0])  ## davon: Vorbereiten, Rest, Stücke sammeln, Kanten, Kleinkram, Netze (µs)


class Bit:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var dist := 0.0
	var delay := 0.0
	var mesh: ArrayMesh
	var shade: ArrayMesh  ## nur die Rückseite: reicht für den Schatten und spart viele Zeichenaufrufe
	var turn := Basis.IDENTITY  ## nur bei Balken
	var own := false  ## Netz liegt schon um die eigene Mitte (Balken), nicht im Raum des Bauwerks
	var hull := PackedVector3Array()  ## wahre Form für die Physik, um die Mitte herum (leer = Kasten)
	var airy := false  ## Gerippe oder dünnes Blech: Darauf bleibt nichts liegen
	var body: RigidBody3D


class Part:
	var tris := PackedInt32Array()
	var lo := Vector3.INF
	var hi := -Vector3.INF


class Acc:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c := PackedColorArray()
	var area := 0.0

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		if not t.is_empty():
			a[Mesh.ARRAY_TANGENT] = t
		if not u.is_empty():
			a[Mesh.ARRAY_TEX_UV] = u
		if not u2.is_empty():
			a[Mesh.ARRAY_TEX_UV2] = u2
		if not c.is_empty():
			a[Mesh.ARRAY_COLOR] = c
		return a


## Alle Eckpunkte des Bauwerks; beim Schneiden kommen neue dazu.
class Pool:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector3Array()
	var ts := PackedFloat32Array()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c := PackedColorArray()
	var own := 0  ## ab hier Ecken, die erst beim Schneiden entstanden sind

	func mix(a: int, b: int, k: float) -> int:
		p.push_back(p[a].lerp(p[b], k))
		n.push_back(n[a].lerp(n[b], k))
		t.push_back(t[a].lerp(t[b], k))
		ts.push_back(ts[a])
		u.push_back(u[a].lerp(u[b], k))
		u2.push_back(u2[a].lerp(u2[b], k))
		c.push_back(c[a].lerp(c[b], k))
		return p.size() - 1


## Entfernung, die für das Zerbrechen zählt: Was über einer zerstörten Stelle hängt, kommt mit herunter.
static func away(w: Vector3, s: Spot) -> float:
	return Vector3(w.x - s.pos.x, maxf(s.pos.y - w.y, 0.0), w.z - s.pos.z).length()


static func ragged(w: Vector3) -> float:
	return 1.0 + 0.12 * sin(w.x * 0.61 + 1.3) * sin(w.z * 0.53 + 0.4) + 0.07 * sin(w.x * 1.7 - w.z * 1.3)


static func hit(w: Vector3, s: Spot, grow: float = 1.0) -> bool:
	return away(w, s) < s.r * ragged(w) * grow


## Waagrechter Abstand einer Hülle zum Knall
static func gap(box: AABB, s: Spot) -> float:
	var p := s.pos.clamp(box.position, box.end)
	return Vector2(p.x - s.pos.x, p.z - s.pos.z).length()


static func cut(b: Build, s: Spot) -> void:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(b.box.position)
	b.frame = Transform3D(b.xf.basis.orthonormalized(), b.xf.origin)
	var m := b.frame.affine_inverse() * b.xf
	var flip := m.basis.determinant() < 0.0
	var nb := m.basis.inverse().transposed()
	var at := b.frame.affine_inverse() * s.pos
	b.spray.clear()
	b.has.clear()
	b.zones.clear()
	for i in Kind.size():
		b.spray.append(PackedFloat32Array())

	# Alles in einen Topf: je Dreieck drei Ecken und die Nummer der Fläche (mal zwei, plus eins für breite Flächen)
	var pool := Pool.new()
	var tris := PackedInt32Array()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for si in b.surfs.size():
		var a: Array = b.surfs[si][0]
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var base := pool.p.size()
		var cnt := vs.size()
		var tg := PackedFloat32Array()
		if a[Mesh.ARRAY_TANGENT] != null:
			tg = a[Mesh.ARRAY_TANGENT]
		for i in cnt:
			var q := m * vs[i]
			pool.p.push_back(q)
			lo = lo.min(q)
			hi = hi.max(q)
			pool.n.push_back((nb * ns[i]).normalized())
			if tg.is_empty():
				pool.t.push_back(Vector3.RIGHT)
				pool.ts.push_back(1.0)
			else:
				pool.t.push_back((m.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized())
				pool.ts.push_back(tg[i * 4 + 3])
		if a[Mesh.ARRAY_TEX_UV] != null:
			pool.u.append_array(a[Mesh.ARRAY_TEX_UV])
		b.has.append((1 if a[Mesh.ARRAY_TEX_UV2] != null else 0) + (2 if a[Mesh.ARRAY_COLOR] != null else 0))
		if a[Mesh.ARRAY_TEX_UV2] != null:
			pool.u2.append_array(a[Mesh.ARRAY_TEX_UV2])
		if a[Mesh.ARRAY_COLOR] != null:
			pool.c.append_array(a[Mesh.ARRAY_COLOR])
		pool.u.resize(base + cnt)
		pool.u2.resize(base + cnt)
		pool.c.resize(base + cnt)
		var ix := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			ix = a[Mesh.ARRAY_INDEX]
		else:
			ix.resize(cnt)
			for i in cnt:
				ix[i] = i
		for t in range(0, ix.size() - 2, 3):
			var ia := base + ix[t]
			var ib := base + ix[t + (2 if flip else 1)]
			var ic := base + ix[t + (1 if flip else 2)]
			var pa := pool.p[ia]
			var pb := pool.p[ib]
			var pc := pool.p[ic]
			var ar := (pb - pa).cross(pc - pa).length()
			if ar < 1e-9:
				continue
			var long := sqrt(maxf(pa.distance_squared_to(pb), maxf(pb.distance_squared_to(pc), pc.distance_squared_to(pa))))
			tris.push_back(ia)
			tris.push_back(ib)
			tris.push_back(ic)
			tris.push_back(si * 2 + (1 if ar / long > 0.55 else 0))

	pool.own = pool.p.size()
	b.clock[0] = Time.get_ticks_usec() - t0
	var rest := PackedInt32Array()
	var stack: Array = [[tris, lo, hi, 1.0]]
	var pp := pool.p
	while not stack.is_empty():
		var job: Array = stack.pop_back()
		tris = job[0]
		lo = job[1]
		hi = job[2]
		var mid := (lo + hi) * 0.5
		var span := hi - lo
		if not b.slim:  # liegt ganz außer Reichweite?
			var q := at.clamp(lo, hi)
			if Vector2(q.x - at.x, q.z - at.z).length() > s.r * 1.2 * b.grow:
				rest.append_array(tris)
				continue
		var w := b.frame * mid
		var d := w.distance_to(s.pos)
		var want := b.grain * (b.size * lerpf(1.45, 2.5, clampf(d / s.r, 0.0, 1.0)) * float(job[3]))
		var ratio := span / want
		var ax := ratio.max_axis_index()
		if ratio[ax] <= 1.0 or span[ax] < 0.3:  # so kleine Splitter nie weiter teilen, sonst nimmt das kein Ende
			_leaf(b, s, pool, tris, lo, hi, w, d, rest, rng)
			continue
		# schräg durchschneiden, nie genau in der Mitte
		var nn := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		nn[ax] = 1.0
		nn = nn.normalized()
		var o := mid
		o[ax] = lerpf(lo[ax], hi[ax], rng.randf_range(0.34, 0.66))
		var off := nn.dot(o)
		var cut2 := _split(pool, tris, nn, off)
		pp = pool.p
		var f := float(job[3])
		if not (cut2[0] as PackedInt32Array).is_empty():
			stack.push_back([cut2[0], cut2[2], cut2[3], f * rng.randf_range(0.66, 1.34)])
		if not (cut2[1] as PackedInt32Array).is_empty():
			stack.push_back([cut2[1], cut2[4], cut2[5], f * rng.randf_range(0.66, 1.34)])
	var t2 := Time.get_ticks_usec()
	b.rest = _mesh(b, _gather(b, pool, rest, false, rng))
	b.clock[1] = Time.get_ticks_usec() - t2
	if b.house:
		_timber(b, s, rng)
	b.took = (Time.get_ticks_usec() - t0) / 1000.0


## Alle Dreiecke an einer Ebene trennen: [davor, dahinter, Hülle davor (2), Hülle dahinter (2)]
static func _split(pool: Pool, tris: PackedInt32Array, nn: Vector3, off: float) -> Array:
	var pp := pool.p
	var one := PackedInt32Array()
	var two := PackedInt32Array()
	var lo1 := Vector3.INF
	var hi1 := -Vector3.INF
	var lo2 := Vector3.INF
	var hi2 := -Vector3.INF
	for t in range(0, tris.size(), 4):
		var ia := tris[t]
		var ib := tris[t + 1]
		var ic := tris[t + 2]
		var tag := tris[t + 3]
		var pa := pp[ia]
		var pb := pp[ib]
		var pc := pp[ic]
		var da := nn.dot(pa) - off
		var db := nn.dot(pb) - off
		var dc := nn.dot(pc) - off
		if da >= -0.002 and db >= -0.002 and dc >= -0.002:
			one.push_back(ia)
			one.push_back(ib)
			one.push_back(ic)
			one.push_back(tag)
			lo1 = lo1.min(pa).min(pb).min(pc)
			hi1 = hi1.max(pa).max(pb).max(pc)
			continue
		if da <= 0.002 and db <= 0.002 and dc <= 0.002:
			two.push_back(ia)
			two.push_back(ib)
			two.push_back(ic)
			two.push_back(tag)
			lo2 = lo2.min(pa).min(pb).min(pc)
			hi2 = hi2.max(pa).max(pb).max(pc)
			continue
		# so drehen, dass a allein auf seiner Seite liegt
		var sa := da > 0.0
		var sb := db > 0.0
		var sc := dc > 0.0
		if sb != sa and sb != sc:
			var k := ia
			ia = ib
			ib = ic
			ic = k
			var kd := da
			da = db
			db = dc
			dc = kd
			sa = sb
		elif sc != sa and sc != sb:
			var k := ic
			ic = ib
			ib = ia
			ia = k
			var kd := dc
			dc = db
			db = da
			da = kd
			sa = sc
		var i1 := pool.mix(ia, ib, da / (da - db))
		var i2 := pool.mix(ia, ic, da / (da - dc))
		pp = pool.p
		var x1 := pp[i1]
		var x2 := pp[i2]
		pa = pp[ia]
		pb = pp[ib]
		pc = pp[ic]
		if sa:
			one.append_array(PackedInt32Array([ia, i1, i2, tag]))
			two.append_array(PackedInt32Array([i1, ib, ic, tag, i1, ic, i2, tag]))
			lo1 = lo1.min(pa).min(x1).min(x2)
			hi1 = hi1.max(pa).max(x1).max(x2)
			lo2 = lo2.min(pb).min(pc).min(x1).min(x2)
			hi2 = hi2.max(pb).max(pc).max(x1).max(x2)
		else:
			two.append_array(PackedInt32Array([ia, i1, i2, tag]))
			one.append_array(PackedInt32Array([i1, ib, ic, tag, i1, ic, i2, tag]))
			lo2 = lo2.min(pa).min(x1).min(x2)
			hi2 = hi2.max(pa).max(x1).max(x2)
			lo1 = lo1.min(pb).min(pc).min(x1).min(x2)
			hi1 = hi1.max(pb).max(pc).max(x1).max(x2)
	return [one, two, lo1, hi1, lo2, hi2]


## Ein fertiges Stück: bleibt stehen, fliegt als Ganzes weg oder zersplittert.
static func _leaf(b: Build, s: Spot, pool: Pool, tris: PackedInt32Array, lo: Vector3, hi: Vector3, w: Vector3, d: float, rest: PackedInt32Array, rng: RandomNumberGenerator, single: bool = false) -> void:
	var low := Maps.floor_at(w.x, w.y, w.z)
	if not single and not b.slim and (not hit(w, s, b.grow) or w.y < low + 0.22 and d > 13.0):
		rest.append_array(tris)
		return
	if not single:  # das ganze Feld, nicht nur die Träger: Dazwischen stehen Paletten
		b.zones.append(AABB(lo, hi - lo))
	if not single and (b.slim or b.sheet):  # Regalträger ohne Pfosten dazwischen: jeder fällt für sich
		var parts := _parts(pool, tris)
		if parts.size() > 1:
			for g: Part in parts:
				var at := b.frame * ((g.lo + g.hi) * 0.5)
				_leaf(b, s, pool, g.tris, g.lo, g.hi, at, at.distance_to(s.pos), rest, rng, true)
			return
	var t0 := Time.get_ticks_usec()
	var bend := b.sheet and (hi - lo).length() > 1.0 and tris.size() < 3600
	if bend:
		tris = _strips(pool, tris, lo, hi)
	var surf := _gather(b, pool, tris, true, rng)
	if bend:
		_buckle(surf, lo, hi, clampf(1.2 - d / s.r, 0.25, 1.0), rng)
	b.clock[2] += Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	var core := d < s.r * 0.33 * ragged(w * 1.7)  # hier hält nichts mehr zusammen
	var late := s.delay(d)
	for si: int in surf:
		if si < 0 or b.kinds[si] == Kind.NONE:
			continue
		var acc: Acc = surf[si]
		var snow := b.kinds[si] == Kind.SNOW
		var glass := b.kinds[si] == Kind.GLASS
		var cnt := acc.area * (5.5 if core else lerpf(2.6, 0.9, clampf(d / s.r, 0.0, 1.0)))
		var k := mini(int(cnt + rng.randf()), 26 if core else (16 if snow or glass else 9))
		for i in k:
			var j := rng.randi() % acc.v.size()
			_throw(b.spray[b.kinds[si]], b.frame * acc.v[j].lerp((lo + hi) * 0.5, rng.randf() * 0.5), s, late, b.kinds[si], rng)
		if snow:  # der Schnee stiebt vom Dach und bleibt nicht auf den Trümmern kleben
			b.snow += acc.area
			surf.erase(si)
		elif glass:
			surf.erase(si)
	b.clock[4] += Time.get_ticks_usec() - t0
	if core and (hi - lo).length() < 9.0:
		return
	# Kleinkram auf großen Stücken weglassen, jedes Material kostet einen Zeichenaufruf
	var small := 0.05 + 0.012 * d
	lo = Vector3.INF
	hi = -Vector3.INF
	for si: int in surf.keys():
		if si >= 0 and surf.size() > 2 and (surf[si] as Acc).area < small:
			surf.erase(si)
			continue
		if si >= 0:
			var vs := (surf[si] as Acc).v
			for v in vs:
				lo = lo.min(v)
				hi = hi.max(v)
	if lo.x > hi.x or (hi - lo).length() < 0.4:
		return
	var bit := Bit.new()
	bit.lo = lo
	bit.hi = hi
	bit.dist = d
	bit.delay = late
	t0 = Time.get_ticks_usec()
	bit.mesh = _mesh(b, surf)
	bit.airy = b.sheet or b.slim
	bit.hull = _hull(surf, (lo + hi) * 0.5)
	var back: Dictionary = {}
	for k in [-1, -2]:
		if surf.has(k):
			back[k] = surf[k]
	if not back.is_empty():
		bit.shade = _mesh(b, back)
	b.clock[5] += Time.get_ticks_usec() - t0
	b.bits.append(bit)


## Was sich nicht berührt, gehört nicht zusammen: [Dreiecke, Hülle (2)] je zusammenhängendem Teil.
static func _parts(pool: Pool, tris: PackedInt32Array) -> Array:
	var up := PackedInt32Array()  # Verweis auf das Teil, in dem es aufgegangen ist
	var seen: Dictionary = {}
	var mine := PackedInt32Array()
	for t in range(0, tris.size(), 4):
		var root := -1
		for k in 3:
			var key := Vector3i((pool.p[tris[t + k]] * 100.0).round())
			var r: int = seen.get(key, -1)
			if r >= 0:
				while up[r] != r:
					r = up[r]
				if root < 0:
					root = r
				elif root != r:
					up[r] = root
		if root < 0:
			root = up.size()
			up.append(root)
		for k in 3:
			seen[Vector3i((pool.p[tris[t + k]] * 100.0).round())] = root
		mine.append(root)
	var boxes: Dictionary = {}
	for i in mine.size():
		var r := mine[i]
		while up[r] != r:
			r = up[r]
		mine[i] = r
		for k in 3:
			var v := pool.p[tris[i * 4 + k]]
			boxes[r] = (boxes[r] as AABB).expand(v) if boxes.has(r) else AABB(v, Vector3.ZERO)
	# Träger stecken nur ineinander, ohne gemeinsame Ecken: Hüllen, die sich berühren, zusammenlegen
	var order: Array = boxes.keys()
	order.sort_custom(func(a: int, c: int) -> bool: return (boxes[a] as AABB).position.x < (boxes[c] as AABB).position.x)
	for i in order.size():
		var a: AABB = (boxes[order[i]] as AABB).grow(0.04)
		for j in range(i + 1, order.size()):
			var c: AABB = boxes[order[j]]
			if c.position.x > a.end.x:
				break
			if a.intersects(c.grow(0.001)):
				var r: int = order[i]
				var q: int = order[j]
				while up[r] != r:
					r = up[r]
				while up[q] != q:
					q = up[q]
				up[q] = r
	var out: Dictionary = {}
	for i in mine.size():
		var r := mine[i]
		while up[r] != r:
			r = up[r]
		if not out.has(r):
			out[r] = Part.new()
		var g: Part = out[r]
		for k in 4:
			g.tris.push_back(tris[i * 4 + k])
		var bb: AABB = boxes[mine[i]]
		g.lo = g.lo.min(bb.position)
		g.hi = g.hi.max(bb.end)
	return out.values()


## Die äußersten Punkte in 14 Richtungen: Daraus baut die Physik die wahre Form. Ein Kasten um eine schräge
## Dachplatte wäre viel zu dick, anderes läge dann sichtbar in der Luft darauf.
static func _hull(surf: Dictionary, mid: Vector3) -> PackedVector3Array:
	var top := PackedFloat32Array()
	var best := PackedVector3Array()
	top.resize(14)
	top.fill(-INF)
	best.resize(14)
	var dirs := PackedVector3Array([Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD])
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				dirs.append(Vector3(x, y, z))
	for si: int in surf:
		if si < 0:
			continue
		var vs := (surf[si] as Acc).v
		for i in range(0, vs.size(), maxi(vs.size() / 90, 1)):
			var v := vs[i]
			for k in 14:
				var h := v.dot(dirs[k])
				if h > top[k]:
					top[k] = h
					best[k] = v
	var out := PackedVector3Array()
	if top[0] == -INF:
		return out
	for v in best:
		var q := (v - mid) * 0.92
		if not out.has(q):
			out.append(q)
	if out.size() < 4:
		return PackedVector3Array()
	# ganz flache Stücke bekommen etwas Dicke, sonst hat die Physik keinen Körper
	var n := (out[1] - out[0]).cross(out[2] - out[0]).normalized() * 0.04
	for v in out.duplicate():
		out.append(v + n)
	return out


## Blech und Träger quer in Streifen teilen, damit sie sich verbiegen lassen
static func _strips(pool: Pool, tris: PackedInt32Array, lo: Vector3, hi: Vector3) -> PackedInt32Array:
	var span := hi - lo
	for ax in 3:
		var n := clampi(int(span[ax] / 0.5), 0, 5)
		if n < 2:
			continue
		var nn := Vector3.ZERO
		nn[ax] = 1.0
		var done := PackedInt32Array()
		var left := tris
		for i in range(1, n):
			var c := _split(pool, left, nn, lerpf(lo[ax], hi[ax], float(i) / n))
			done.append_array(c[1])
			left = c[0]
		done.append_array(left)
		tris = done
	return tris


## Verbogenes Metall: der Länge nach gekrümmt, quer dazu verbeult
static func _buckle(surf: Dictionary, lo: Vector3, hi: Vector3, force: float, rng: RandomNumberGenerator) -> void:
	var span := hi - lo
	var c := (lo + hi) * 0.5
	var iu := span.max_axis_index()
	var iw := span.min_axis_index()
	var iv := 3 - iu - iw
	if iu == iw:
		return
	var half := maxf(span[iu] * 0.5, 0.1)
	var rise := span[iu] * rng.randf_range(0.10, 0.30) * force * (1.0 if rng.randf() < 0.5 else -1.0)
	var skew := rng.randf_range(-0.5, 0.5)
	var amp := rng.randf_range(0.04, 0.16) * force
	var fq := rng.randf_range(1.6, 3.4)
	var ph := rng.randf() * TAU
	for k: int in surf:
		var acc: Acc = surf[k]
		if acc.n.is_empty():
			continue
		var v := acc.v
		var n := acc.n
		for i in v.size():
			var p := v[i]
			var x := (p[iu] - c[iu]) / half
			var y := p[iv] - c[iv]
			var o := n[i]
			var du := rise * (2.0 * x + skew) / half + amp * 0.6 * cos(x * 2.3 + ph)
			var dv := amp * fq * cos(y * fq + ph)
			p[iw] += rise * (x * x + skew * x) + amp * (sin(y * fq + ph) + 0.26 * half * sin(x * 2.3 + ph))
			v[i] = p
			o[iu] -= n[i][iw] * du
			o[iv] -= n[i][iw] * dv
			n[i] = o.normalized()
		acc.v = v
		acc.n = n


## Dreiecke nach Flächen sortiert als Felder; breite Flächen bekommen Rückseite und Bruchkante.
## loose: fliegt weg, vom Schnee darauf zählt dann nur noch die Menge.
static func _gather(b: Build, pool: Pool, tris: PackedInt32Array, loose: bool, rng: RandomNumberGenerator) -> Dictionary:
	# Felder von Objekten sind in Arbeitsfäden langsam (jeder Zugriff sperrt kurz), darum überall örtliche Kopien der Verweise
	var out: Dictionary = {}
	var edge: Dictionary = {}
	var ep := PackedVector3Array()  # je Rand: Anfang, Ende, Außenseite
	var ek := PackedInt32Array()  # und: Rückseite, Art
	var pv := pool.p
	var pn := pool.n
	var pt := pool.t
	var ps := pool.ts
	var pu := pool.u
	var pu2 := pool.u2
	var pco := pool.c
	var own := pool.own
	var by: Dictionary = {}
	for t in range(0, tris.size(), 4):
		var tag := tris[t + 3]
		var si := tag >> 1
		if not by.has(si):
			by[si] = PackedInt32Array()
		var list: PackedInt32Array = by[si]
		list.push_back(tris[t])
		list.push_back(tris[t + 1])
		list.push_back(tris[t + 2])
		list.push_back(tag & 1)
	for si: int in by:
		var list: PackedInt32Array = by[si]
		var kind := b.kinds[si]
		var has := b.has[si]
		var ik := -3 if kind == Kind.SNOW else (-2 if kind == Kind.STONE and b.inner_stone != null else -1)
		var acc := Acc.new()
		out[si] = acc
		var thin := b.sheet and (kind == Kind.METAL or kind == Kind.NONE)
		if not out.has(ik) and not thin and kind != Kind.GLASS and not (loose and kind == Kind.SNOW):
			out[ik] = Acc.new()
		var v := acc.v
		var n := acc.n
		var tg := acc.t
		var u := acc.u
		var u2 := acc.u2
		var co := acc.c
		var bv := PackedVector3Array()
		var bn := PackedVector3Array()
		var area := 0.0
		for t in range(0, list.size(), 4):
			var ia := list[t]
			var ib := list[t + 1]
			var ic := list[t + 2]
			var pa := pv[ia]
			var pb := pv[ib]
			var pc := pv[ic]
			var fn := (pc - pa).cross(pb - pa)  # Vorderseiten laufen im Uhrzeigersinn
			var ar := fn.length()
			area += ar * 0.5
			v.push_back(pa)
			v.push_back(pb)
			v.push_back(pc)
			if loose and (kind == Kind.SNOW or kind == Kind.GLASS):
				continue
			var i := ia
			for e in 3:
				n.push_back(pn[i])
				var g := pt[i]
				tg.push_back(g.x)
				tg.push_back(g.y)
				tg.push_back(g.z)
				tg.push_back(ps[i])
				u.push_back(pu[i])
				if has & 1:
					u2.push_back(pu2[i])
				if has & 2:
					co.push_back(pco[i])
				i = ib if e == 0 else ic
			if list[t + 3] == 0 or ar < 1e-8 or kind == Kind.GLASS:
				continue
			fn /= ar
			if thin:
				i = ia
				for e in 3:
					v.push_back(pv[i] - fn * 0.012)
					n.push_back(-pn[i])
					var g := pt[i]
					tg.push_back(g.x)
					tg.push_back(g.y)
					tg.push_back(g.z)
					tg.push_back(-ps[i])
					u.push_back(pu[i])
					if has & 1:
						u2.push_back(pu2[i])
					if has & 2:
						co.push_back(pco[i])
					i = ic if e == 0 else ib
				continue
			var off := fn * THICK
			bv.push_back(pa - off)
			bv.push_back(pc - off)
			bv.push_back(pb - off)
			bn.push_back(-fn)
			bn.push_back(-fn)
			bn.push_back(-fn)
			var x := ia
			var y := ib
			var p := pa
			var q := pb
			for e in 3:
				var key := Vector3i(((p + q) * 40.0).round())
				if edge.has(key):
					edge.erase(key)
				else:
					edge[key] = ek.size() / 2
					ep.push_back(p)
					ep.push_back(q)
					ep.push_back(fn)
					ek.push_back(ik)
					ek.push_back(kind if x >= own and y >= own else Kind.NONE)
				x = y
				p = q
				y = ic if e == 0 else ia
				q = pc if e == 0 else pa
		acc.v = v
		acc.n = n
		acc.t = tg
		acc.u = u
		acc.u2 = u2
		acc.c = co
		acc.area = area
		if not bv.is_empty():
			(out[ik] as Acc).v.append_array(bv)
			(out[ik] as Acc).n.append_array(bn)
	var t0 := Time.get_ticks_usec()
	for want: int in [-1, -2, -3]:
		if not out.has(want):
			continue
		var acc: Acc = out[want]
		if acc.v.is_empty():
			out.erase(want)
			continue
		var v := acc.v
		var n := acc.n
		for i: int in edge.values():
			if ek[i * 2] != want:
				continue
			var p := ep[i * 3]
			var q := ep[i * 3 + 1]
			var fn := ep[i * 3 + 2]
			var side := fn.cross(q - p)
			if side.length_squared() > 1e-8:
				_quad(v, n, p, q, q - fn * THICK, p - fn * THICK, side.normalized())
			match ek[i * 2 + 1]:
				Kind.PLANK, Kind.SHINGLE: _splinter(v, n, p, q, fn, rng)
				Kind.STONE: _teeth(v, n, p, q, fn, rng)
		acc.v = v
		acc.n = n
	b.clock[3] += Time.get_ticks_usec() - t0
	return out


static func _quad(v: PackedVector3Array, nn: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var k := b
		b = d
		d = k
	v.push_back(a)
	v.push_back(b)
	v.push_back(c)
	v.push_back(a)
	v.push_back(c)
	v.push_back(d)
	for i in 6:
		nn.push_back(n)


static func _tri(v: PackedVector3Array, nn: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var turn := (b - a).cross(c - a).dot(n) > 0.0
	v.push_back(a)
	v.push_back(c if turn else b)
	v.push_back(b if turn else c)
	for i in 3:
		nn.push_back(n)


## Abgerissenes Holz: Aus der Bruchkante stehen unterschiedlich lange, spitze Bretter und Fasern heraus, längs der Maserung.
static func _splinter(v: PackedVector3Array, n: PackedVector3Array, p: Vector3, q: Vector3, fn: Vector3, rng: RandomNumberGenerator) -> void:
	var e := q - p
	var l := e.length()
	if l < 0.1:
		return
	e /= l
	var out := fn.cross(e).normalized()
	var g := Vector3.UP.cross(fn)
	g = g.normalized() if g.length_squared() > 0.06 else Vector3.RIGHT
	var k := out.dot(g)
	if absf(k) > 0.3:
		out = g * signf(k)
	var many := mini(int(l / 0.17 * lerpf(0.22, 0.95, absf(k)) + rng.randf()), 14)
	for i in many:
		var d := (out + e * rng.randf_range(-0.16, 0.16) + fn * rng.randf_range(-0.14, 0.14)).normalized()
		var side := fn.cross(d).normalized()
		var up := d.cross(side)
		if up.dot(fn) < 0.0:
			up = -up
		var wide := rng.randf_range(0.03, 0.085)
		var thick := rng.randf_range(0.012, 0.03)
		var far := 0.07 + 0.85 * pow(rng.randf(), 2.4)
		var o := p + e * l * (i + rng.randf()) / many - fn * rng.randf_range(thick, THICK - thick) - d * 0.05
		var tip := o + d * far + side * rng.randf_range(-0.6, 0.6) * wide
		var w2 := wide * rng.randf_range(0.05, 0.55)
		var a := o - side * wide
		var b := o + side * wide
		var c := tip + side * w2
		var f := tip - side * w2
		var h := up * thick
		_quad(v, n, a + h, b + h, c + h, f + h, up)
		_quad(v, n, a - h, b - h, c - h, f - h, -up)
		_quad(v, n, a - h, a + h, f + h, f - h, -side)
		_quad(v, n, b - h, b + h, c + h, c - h, side)
		_quad(v, n, c - h, c + h, f + h, f - h, d)


## Gebrochenes Mauerwerk: zackiger Rand, unter dem Putz schauen die Steine heraus.
static func _teeth(v: PackedVector3Array, nn: PackedVector3Array, p: Vector3, q: Vector3, fn: Vector3, rng: RandomNumberGenerator) -> void:
	var l := p.distance_to(q)
	if l < 0.08:
		return
	var out := fn.cross(q - p).normalized()
	var n := clampi(int(l / 0.26), 1, 12)
	var a := p
	for i in n:
		var b := p.lerp(q, (i + 1.0 + (rng.randf_range(-0.3, 0.3) if i < n - 1 else 0.0)) / n)
		var tip := a.lerp(b, rng.randf_range(0.25, 0.75)) + out * (0.02 + 0.26 * pow(rng.randf(), 1.5))
		var x := fn * rng.randf_range(0.0, 0.05)
		var y := fn * (THICK - rng.randf_range(0.0, 0.04))
		_tri(v, nn, a - x, b - x, tip - x, fn)
		_tri(v, nn, a - y, b - y, tip - y, -fn)
		_quad(v, nn, a - x, tip - x, tip - y, a - y, fn.cross(tip - a).normalized())
		_quad(v, nn, tip - x, b - x, b - y, tip - y, fn.cross(b - tip).normalized())
		a = b


static func _mesh(b: Build, surf: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	for k: int in surf:
		var acc: Acc = surf[k]
		if acc.v.is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, acc.arrays())
		var m: Material = b.inner
		if k >= 0:
			m = b.surfs[k][1]
		elif k == -2:
			m = b.inner_stone
		elif k == -3:
			m = b.surfs[b.kinds.find(Kind.SNOW)][1]
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out


## Was im Haus steckt und beim Einsturz zum Vorschein kommt: Balken, Sparren und Dielenböden.
static func _timber(b: Build, s: Spot, rng: RandomNumberGenerator) -> void:
	var inv := b.frame.affine_inverse()
	var box := inv * b.box
	var size := b.box.size
	var shapes: Array[ArrayMesh] = []
	for d: Vector3 in [Vector3(4.6, 0.2, 0.18), Vector3(3.1, 0.18, 0.16), Vector3(2.2, 0.16, 0.14), Vector3(2.4, 0.05, 1.3), Vector3(1.7, 0.05, 0.9)]:
		var g := Geo.new()
		g.box(Vector3.ZERO, d, Basis(Vector3.RIGHT, 0.0))
		shapes.append(g.commit(null, b.inner))
	for i in 26:
		var k := rng.randi() % shapes.size()
		var c := box.get_center() + Vector3(rng.randf_range(-0.3, 0.3) * minf(size.x, 13.0), rng.randf_range(-0.38, 0.3) * size.y, rng.randf_range(-0.3, 0.3) * minf(size.z, 13.0))
		var w := b.frame * c
		var d := w.distance_to(s.pos)
		if not hit(w, s, 0.94) or w.y < Maps.floor_at(w.x, w.y, w.z) + 0.4 or d < s.r * 0.2:
			continue
		var h := shapes[k].get_aabb().size * 0.5
		var bit := Bit.new()
		bit.lo = c - h
		bit.hi = c + h
		bit.dist = d
		bit.delay = s.delay(d)
		bit.mesh = shapes[k]
		bit.own = true
		bit.turn = Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), (PI * 0.5 if rng.randf() < 0.5 else 0.0) + rng.randf_range(-0.15, 0.15), rng.randf_range(-0.25, 0.25)))
		b.bits.append(bit)


## Ein kleines Trümmerteil mit seiner ganzen Flugbahn (Aufbau wie MultiMesh.buffer: 12 Lage, 4 Farbe, 4 frei).
static func _throw(buf: PackedFloat32Array, p: Vector3, s: Spot, late: float, kind: int, rng: RandomNumberGenerator) -> void:
	var out := p - s.pos
	var d := out.length()
	out.y = maxf(out.y, 0.0)
	out = out.normalized() if d > 0.3 else Vector3.UP
	var f := clampf(1.0 - d / (s.r * 1.15), 0.0, 1.0)
	var fast := (1.5 + 30.0 * pow(f, 1.6)) * rng.randf_range(0.35, 1.15) * (0.8 if kind == Kind.STONE else 1.0)
	var v := (out + Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(0.05, 0.85), rng.randf_range(-0.45, 0.45))).normalized() * fast
	# Wo schlägt es auf? Zweimal nachrechnen, das Gelände ist nicht eben
	var low := Maps.floor_at(p.x, p.y, p.z)
	var t := 0.0
	for i in 2:
		var fall := maxf(p.y - low - 0.03, 0.0)
		t = (v.y + sqrt(v.y * v.y + 19.6 * fall)) / 9.8
		low = Maps.floor_at(p.x + v.x * t, p.y + 1.0, p.z + v.z * t)
	t = (v.y + sqrt(v.y * v.y + 19.6 * maxf(p.y - low - 0.03, 0.0))) / 9.8
	var k := rng.randf_range(0.45, 1.35) if kind != Kind.SNOW else 0.14 + 0.62 * pow(rng.randf(), 2.0)
	var bs := (Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.14, 0.14))).scaled_local(Vector3(k * rng.randf_range(0.6, 1.3), rng.randf_range(0.8, 1.2) * (k if kind == Kind.SNOW else 1.0), k * rng.randf_range(0.7, 1.2)))
	buf.append_array(PackedFloat32Array([
		bs.x.x, bs.y.x, bs.z.x, p.x, bs.x.y, bs.y.y, bs.z.y, p.y, bs.x.z, bs.y.z, bs.z.z, p.z,
		t / 16.0, 0.5 + rng.randf_range(4.0, 15.0) / 32.0 * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf(), rng.randf_range(0.6, 1.15) * 0.5,
		v.x, v.y, v.z, late + rng.randf() * 0.06]))
