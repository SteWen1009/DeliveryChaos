class_name Wreck
extends Node3D
## Verwüstung nach einer Explosion: reißt Kisten, Fässer, Laternen, Bäume, Schilder und Lampen aus der Karte und schleudert
## sie als echte Körper weg, dazu Krater, brennende Trümmer, Folgeexplosionen, Ruß an den Wänden und Stromausfall.
## Beim Laden merkt sich index(), was sich losreißen lässt; blast() wählt daraus, was in Reichweite steht.
## Die Teile bleiben in ihrem Netz (auch im MultiMesh), nur ihre Lage folgt dem Körper. Wagen stoßen nicht damit zusammen.

const REACH := 14.0  ## so weit fliegen Kisten und Kleinkram
const TALL_REACH := 17.0  ## so weit knicken Laternen und Bäume um
const LAYER := 32

class Piece:
	var refs: Array = []  ## [Netz, Nummer im MultiMesh oder -1, Lage in der Welt]
	var rel: Array[Transform3D] = []
	var box: AABB
	var dist: float
	var delay: float
	var tall := false
	var huge := false  ## Container
	var body: RigidBody3D
	var ghost := false  ## steckt noch in einem festen Körper (z. B. im Regal)
	var still := 0.0


# Verzeichnis der losen Teile
var _node: Array[GeometryInstance3D] = []
var _num := PackedInt32Array()
var _org := PackedVector3Array()
var _mid := PackedVector3Array()
var _dim := PackedVector3Array()
var _gone := PackedByteArray()
var _big := PackedByteArray()
var _lights: Array[Light3D] = []

var _wait: Array[Piece] = []  ## fliegt los, sobald die Druckwelle da ist
var _fly: Array[Piece] = []
var _props: Array = []  ## feste Körper kleiner Gegenstände: [Körper, Hülle]
var _trails: Array = []  ## [Piece, Feuer, Rauch, Ende]
var _bangs: Array = []  ## [Zeit, Piece]
var _pos := Vector3.ZERO
var _t := 0.0
var _own := true


func _init() -> void:
	name = "Wreck"
	set_meta("dynamic_gi", true)


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("blast", Vector4(0.0, -1000.0, 0.0, 0.0))
	set_process(false)
	set_physics_process(false)


## Beim Laden einmal zeigen, damit im Spiel nichts mehr nachgeladen werden muss.
func warm(at: Vector3) -> void:
	_crater(at)
	_chunks(at, 4)
	_glass(at, Vector3.UP, 0.0)


# --- Verzeichnis -----------------------------------------------------------------------------------

func index(root: Node, skip_dynamic: bool = true) -> void:
	for c in root.get_children():
		_walk(c, skip_dynamic)


func _walk(n: Node, skip: bool) -> void:
	if n is PhysicsBody3D and not (n is StaticBody3D) or n is AnimatableBody3D or n is GPUParticles3D or n is CanvasLayer or n is Cart or n is Bomb or n == self:
		return
	if skip and n.has_meta("dynamic_gi"):
		return
	if n is MultiMeshInstance3D:
		var mi := n as MultiMeshInstance3D
		var mm := mi.multimesh
		if mm != null and mm.mesh != null:
			var bb := mm.mesh.get_aabb()
			var g := mi.global_transform
			for i in mm.instance_count:
				var xf := g * mm.get_instance_transform(i)
				_note(mi, i, xf.origin, xf * bb)
	elif n is MeshInstance3D or n is Label3D:
		var gi := n as GeometryInstance3D
		if gi.visible:
			_note(gi, -1, gi.global_position, gi.global_transform * gi.get_aabb())
	elif (n is OmniLight3D or n is SpotLight3D) and (n as Light3D).visible:
		_lights.append(n)
	for c in n.get_children():
		_walk(c, skip)


func _note(n: GeometryInstance3D, i: int, org: Vector3, bb: AABB) -> void:
	var s := bb.size
	var big := i < 0 and _is_huge(n.get_aabb().size * n.global_basis.get_scale().abs())
	var longest := maxf(s.x, maxf(s.y, s.z))
	if longest < 0.05 and not n is Label3D or longest > 15.0 or (s.y < 0.02 and longest > 0.3 and not n is Label3D):
		return
	if s.y < 0.3 and minf(s.x, s.z) > 1.5:  # Platten und Matten, über die man fährt
		return
	if longest > 3.4 and not _is_tall(s) and not big and s.x * s.y * s.z > 16.0:
		return
	_node.append(n)
	_num.append(i)
	_org.append(org)
	_mid.append(bb.get_center())
	_dim.append(s)
	_gone.append(0)
	_big.append(1 if big else 0)


static func _is_tall(s: Vector3) -> bool:
	return s.y > 2.2 and maxf(s.x, s.z) < s.y * 0.62


## Container auf dem Industriehof
static func _is_huge(s: Vector3) -> bool:
	return Maps.current == Maps.YARD and s.y > 2.1 and s.y < 3.3 and minf(s.x, s.z) > 1.9 and minf(s.x, s.z) < 3.6 and maxf(s.x, s.z) > 5.0 and maxf(s.x, s.z) < 13.5


# --- Knall -----------------------------------------------------------------------------------------

## own = meine eigene Bombe (volles Programm); sonst die eines Mitspielers.
func blast(pos: Vector3, own: bool = true) -> void:
	_pos = pos
	_own = own
	_t = 0.0
	var q := clampi(Settings.lvl("detail"), 0, 3)
	var us := Time.get_ticks_usec()
	var all := _collect(pos)
	var us1 := Time.get_ticks_usec()
	var cap: int = [55, 100, 170, 230][q]
	var tall := 0
	for p in all:
		if (p.tall or p.huge) and tall < 16:
			tall += 1
			_wait.append(p)
	for p in all:
		if _wait.size() >= cap:
			break
		if not p.tall and not p.huge:
			_wait.append(p)
	_find_props(pos)
	_chunks(pos, [5, 9, 16, 22][q])
	for p in _wait:
		for r: Array in p.refs:
			if r.size() > 3:
				_gone[r[3]] = 1
		# die Druckwelle läuft mit derselben Kurve wie in Explosion._process
		p.delay = 0.55 * (1.0 - sqrt(maxf(1.0 - p.dist / 34.0, 0.0)))
	_wait.sort_custom(func(a: Piece, b: Piece) -> bool: return a.delay < b.delay)
	_plan_trails([2, 4, 7, 9][q])
	_plan_bangs([1, 2, 3, 3][q])
	_blackout(pos)
	_crater(pos)
	_soot(pos)
	RenderingServer.global_shader_parameter_set("blast", Vector4(pos.x, pos.y, pos.z, 17.0))
	set_process(true)
	set_physics_process(true)
	if App.test_mode:
		print("[WRECK] %d Teile von %d in Reichweite (%d große), %d feste Körper, Suche %.1f ms, Rest %.1f ms" % [_wait.size(), all.size(), tall, _props.size(), (us1 - us) / 1000.0, (Time.get_ticks_usec() - us1) / 1000.0])


## Alles in Reichweite einsammeln, Zusammengehöriges bündeln, nach Entfernung sortiert.
func _collect(pos: Vector3) -> Array[Piece]:
	var by: Dictionary = {}
	var out: Array[Piece] = []
	for i in _mid.size():
		if _gone[i] != 0:
			continue
		var s := _dim[i]
		var tall := _is_tall(s)
		var big := _big[i] != 0
		var d := pos.distance_to(Vector3(_mid[i].x, clampf(pos.y, _mid[i].y - s.y * 0.5, _mid[i].y + s.y * 0.5), _mid[i].z))
		if big:
			d = Vector2(pos.x - _mid[i].x, pos.z - _mid[i].z).length()  # der ganze Stapel kippt
		if d > (TALL_REACH if tall else REACH):
			continue
		if not tall and maxf(s.x, maxf(s.y, s.z)) > 3.4 and d > (11.0 if big else 8.5):
			continue
		var n := _node[i]
		if not is_instance_valid(n):
			continue
		var xf := n.global_transform
		if _num[i] >= 0:
			xf = xf * (n as MultiMeshInstance3D).multimesh.get_instance_transform(_num[i])
		var bb := AABB(_mid[i] - s * 0.5, s)
		var ref := [n, _num[i], xf, i]
		var key := Vector3i((_org[i] * 16.0).round())
		var joined := false
		for p: Piece in by.get(key, []):
			if p.box.grow(0.12).intersects(bb):
				p.refs.append(ref)
				p.box = p.box.merge(bb)
				p.tall = _is_tall(p.box.size)
				p.dist = minf(p.dist, d)
				joined = true
				break
		if joined:
			continue
		var p := Piece.new()
		p.refs.append(ref)
		p.box = bb
		p.dist = d
		p.tall = tall
		p.huge = big
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append(p)
		out.append(p)
	# Was an einer Laterne oder einem Schild hängt, fällt mit um
	var keep: Array[Piece] = []
	var talls := out.filter(func(p: Piece) -> bool: return p.tall)
	for p in out:
		if not p.tall:
			var c := p.box.get_center()
			var host: Piece = null
			for h: Piece in talls:
				var slim := maxf(h.box.size.x, h.box.size.z) < 1.6
				if h.box.grow(0.35).has_point(c) and (slim or p.box.position.y > h.box.position.y + 1.0):
					host = h
					break
			if host != null:
				host.refs.append_array(p.refs)
				continue
			if p.refs[0][0] is Label3D or maxf(p.box.size.x, maxf(p.box.size.y, p.box.size.z)) < 3.4:
				for h: Piece in out:  # Aufschriften und Anbauteile gehen mit ihrem Schild oder Container mit
					if h == p or h.refs[0][0] is Label3D:
						continue
					if p.refs[0][0] is Label3D and h.box.grow(0.25).has_point(c) or h.huge and h.box.grow(0.12).encloses(p.box):
						host = h
						break
			if host != null:
				host.refs.append_array(p.refs)
				continue
			if p.refs[0][0] is Label3D:
				continue
			# zum Rand hin bleibt immer mehr stehen
			if not p.huge and randf() < smoothstep(0.65, 1.1, p.dist / REACH):
				continue
		keep.append(p)
	keep.sort_custom(func(a: Piece, b: Piece) -> bool: return a.dist < b.dist)
	return keep


## Feste Körper kleiner Gegenstände in der Nähe: Fliegt der Gegenstand weg, verschwindet auch sein Hindernis.
func _find_props(pos: Vector3) -> void:
	_props.clear()
	var sp := SphereShape3D.new()
	sp.radius = TALL_REACH
	var pq := PhysicsShapeQueryParameters3D.new()
	pq.shape = sp
	pq.transform = Transform3D(Basis.IDENTITY, pos)
	pq.collision_mask = 1
	var seen: Dictionary = {}
	for hit in get_world_3d().direct_space_state.intersect_shape(pq, 256):
		var b := hit["collider"] as StaticBody3D
		if b == null or b is AnimatableBody3D or seen.has(b):
			continue
		seen[b] = true
		var bb := AABB()
		var first := true
		var big := false
		for c in b.get_children():
			if c is CollisionShape3D:
				var s := (c as CollisionShape3D).shape
				var e := Vector3.ONE * 1000.0
				if s is BoxShape3D:
					e = (s as BoxShape3D).size
				elif s is CylinderShape3D:
					e = Vector3((s as CylinderShape3D).radius * 2.0, (s as CylinderShape3D).height, (s as CylinderShape3D).radius * 2.0)
				big = big or _is_huge(Vector3(e.x, 2.5, e.z))
				var w := (c as CollisionShape3D).global_transform * AABB(-e * 0.5, e)
				bb = w if first else bb.merge(w)
				first = false
		if first:
			continue
		if _is_tall(bb.size) or big or maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) < 3.8:
			_props.append([b, bb])


func _launch(p: Piece) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = LAYER
	rb.collision_mask = 1 | 4 | LAYER
	rb.can_sleep = true
	rb.angular_damp = 0.5
	var cs := CollisionShape3D.new()
	var c := p.box.get_center()
	var s := p.box.size
	var basis0 := Basis.IDENTITY
	var xf0: Transform3D = p.refs[0][2]
	if not p.tall and absf(xf0.basis.determinant()) > 1e-9:
		# Kasten in der eigenen Drehung des Teils, um alles herum, was dazugehört
		basis0 = xf0.basis.orthonormalized()
		var inv0 := basis0.inverse()
		var hull := AABB()
		for k in p.refs.size():
			var n: GeometryInstance3D = p.refs[k][0]
			var own := (n as MultiMeshInstance3D).multimesh.mesh.get_aabb() if n is MultiMeshInstance3D else n.get_aabb()
			var w := (Transform3D(inv0, Vector3.ZERO) * (p.refs[k][2] as Transform3D)) * own
			hull = w if k == 0 else hull.merge(w)
		s = hull.size
		c = basis0 * hull.get_center()
	var longest := maxf(s.x, maxf(s.y, s.z))
	if longest < 0.24:
		var sp := SphereShape3D.new()
		sp.radius = maxf(longest * 0.4, 0.03)
		cs.shape = sp
	else:
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(s.x * 0.94, 0.04), maxf(s.y * 0.94, 0.04), maxf(s.z * 0.94, 0.04))
		if p.tall:
			bs.size.x = minf(bs.size.x, 0.9)
			bs.size.z = minf(bs.size.z, 0.9)
		cs.shape = bs
	rb.add_child(cs)
	rb.mass = clampf(s.x * s.y * s.z * 160.0, 0.3, 900.0)
	add_child(rb)
	rb.global_transform = Transform3D(basis0, c)
	rb.reset_physics_interpolation()
	p.body = rb
	var inv := rb.global_transform.affine_inverse()
	for r: Array in p.refs:
		p.rel.append(inv * (r[2] as Transform3D))
		var g: GeometryInstance3D = r[0]
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if r[1] < 0:
			g.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

	var away := c - _pos
	away.y = maxf(away.y, 0.0)
	var flat := Vector3(away.x, 0.0, away.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
	var f := clampf(1.0 - p.dist / (TALL_REACH if p.tall else REACH), 0.0, 1.0)
	if p.tall:
		# umknicken: Drehung um den Fuß, weg vom Knall
		var w := 1.1 + 2.4 * f
		var cam := get_viewport().get_camera_3d()
		if cam != null:  # nicht genau auf die Kamera fallen
			var to := cam.global_position - Vector3(c.x, 0.0, c.z)
			to.y = 0.0
			if to.length() < s.y + 4.0 and flat.angle_to(to) < 0.9:
				flat = flat.rotated(Vector3.UP, (0.95 - flat.angle_to(to)) * (-1.0 if flat.cross(to).y > 0.0 else 1.0))
		var ax := Vector3.UP.cross(flat).normalized()
		rb.angular_damp = 0.1
		rb.angular_velocity = ax * w + Vector3(0.0, randf_range(-0.5, 0.5), 0.0)
		rb.linear_velocity = flat * w * s.y * 0.5 + Vector3.UP * (4.5 * f * f)
	elif p.huge:
		# Container: werden angehoben und über die abgewandte Kante gekippt
		f = clampf(1.0 - p.dist / 12.0, 0.0, 1.0)
		rb.linear_velocity = flat * (1.5 + 6.5 * f) + Vector3.UP * (1.5 + 6.0 * f)
		rb.angular_velocity = Vector3.UP.cross(flat).normalized() * (0.4 + 1.9 * f) + Vector3(0.0, randf_range(-0.9, 0.9) * f, 0.0)
	else:
		var heavy := 1.0 / (1.0 + longest * 0.28)
		var dir := (away.normalized() + Vector3.UP * randf_range(0.35, 0.95) + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))).normalized()
		rb.linear_velocity = dir * (2.5 + 25.0 * f * f * randf_range(0.7, 1.2)) * heavy
		rb.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (2.0 + 13.0 * f) * heavy
	for o: Array in _props:
		if o[0] != null and ((o[1] as AABB).grow(0.15).has_point(c) or p.tall and (o[1] as AABB).grow(0.3).has_point(Vector3(c.x, (o[1] as AABB).get_center().y, c.z))):
			(o[0] as StaticBody3D).collision_layer = 0
			o[0] = null
	if _inside(c):
		p.ghost = true
		rb.collision_mask = 0
	_fly.append(p)


func _inside(at: Vector3) -> bool:
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = at
	pq.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_point(pq, 1).is_empty()


func _physics_process(_dt: float) -> void:
	if Engine.get_physics_frames() % 4 != 0:
		return
	for p in _fly:
		if p.ghost:
			var at := p.body.global_position
			var low := Maps.floor_at(at.x, at.y, at.z) + 0.15
			if at.y < low and p.body.linear_velocity.y < 0.0:
				p.body.global_position.y = low + 0.1
				p.ghost = false
			elif not _inside(at):
				p.ghost = false
			if not p.ghost:
				p.body.collision_mask = 1 | 4 | LAYER


func _process(dt: float) -> void:
	_t += dt
	var budget := 14  # nicht alle im selben Bild losreißen
	while not _wait.is_empty() and _wait[0].delay <= _t and budget > 0:
		_launch(_wait.pop_front())
		budget -= 1
	var moving := false
	for p in _fly:
		if p.body.sleeping:
			p.still += dt
			if p.still > 0.3:
				continue
		else:
			p.still = 0.0
		moving = true
		var xf := p.body.get_global_transform_interpolated()
		for i in p.refs.size():
			var r: Array = p.refs[i]
			var g: GeometryInstance3D = r[0]
			if r[1] < 0:
				g.global_transform = xf * p.rel[i]
			else:
				(g as MultiMeshInstance3D).multimesh.set_instance_transform(r[1], g.global_transform.affine_inverse() * xf * p.rel[i])
	for tr: Array in _trails:
		var p: Piece = tr[0]
		if p.body == null:
			continue
		var at := p.body.get_global_transform_interpolated().origin
		for k in [1, 2]:
			var e: GPUParticles3D = tr[k]
			e.global_position = at
			e.emitting = _t < float(tr[3]) + 2.0 * (k - 1)
	while not _bangs.is_empty() and float(_bangs[0][0]) <= _t:
		var p: Piece = _bangs.pop_front()[1]
		if p.body != null:
			_second(p.body.global_position)
	if _wait.is_empty() and _bangs.is_empty() and _t > 16.0 and (not moving or _t > 30.0):
		for p in _fly:
			p.body.queue_free()
		for tr: Array in _trails:
			(tr[1] as Node).queue_free()
			(tr[2] as Node).queue_free()
		_fly.clear()
		_trails.clear()
		set_process(false)
		set_physics_process(false)


# --- Zutaten ---------------------------------------------------------------------------------------

static func _ground_mat() -> Material:
	match Maps.current:
		Maps.HALL: return YardKit.pbr("conc", 0.6, Color(0.72, 0.72, 0.72), 1)
		Maps.MINE: return YardKit.pbr("rface", 0.5, Color(1.0, 0.80, 0.62), 1, 1.0, 0.0)
		Maps.VILLAGE: return YardKit.pbr("dry", 0.8, Color(0.95, 0.86, 0.78), 1, 1.0, 0.0)
	return YardKit.pbr("asph", 0.8, Color(0.75, 0.75, 0.75), 1)


## Abgebrochene Bodenplatte: unregelmäßiges Vieleck mit schrägen, rauen Bruchkanten.
static func _chunk_mesh(r: RandomNumberGenerator, s: Vector3) -> ArrayMesh:
	var n := r.randi_range(6, 8)
	var rows: Array = [[], [], []]
	for i in n:
		var a := TAU * (i + r.randf_range(-0.32, 0.32)) / n
		var k := r.randf_range(0.62, 1.12)
		var out := Vector3(cos(a) * s.x * 0.5 * k, 0.0, sin(a) * s.z * 0.5 * k)
		(rows[0] as Array).append(out + Vector3(0, s.y * r.randf_range(0.42, 0.55), 0))
		(rows[1] as Array).append(out * r.randf_range(0.92, 1.14) + Vector3(0, s.y * r.randf_range(-0.15, 0.2), 0))
		(rows[2] as Array).append(out * r.randf_range(0.55, 0.9) + Vector3(0, -s.y * r.randf_range(0.4, 0.7), 0))
	var g := Geo.new()
	var face := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var nn := (b - a).cross(c - a)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		g.tri(a, b, c, nn if nn.dot(a + b + c) > 0.0 else -nn)
	for i in n:
		var j := (i + 1) % n
		face.call(Vector3(0, s.y * 0.5, 0), rows[0][i], rows[0][j])
		face.call(Vector3(0, -s.y * 0.6, 0), rows[2][i], rows[2][j])
		for k in 2:
			face.call(rows[k][i], rows[k][j], rows[k + 1][j])
			face.call(rows[k][i], rows[k + 1][j], rows[k + 1][i])
	return g.commit(null, _ground_mat())


## Aus dem Boden gerissene Brocken.
func _chunks(pos: Vector3, count: int) -> void:
	var low := Maps.floor_at(pos.x, pos.y, pos.z)
	if pos.y - low > 2.5:
		return
	var r := RandomNumberGenerator.new()
	for i in count:
		var l := r.randf_range(0.3, 1.0) * (1.0 if i % 4 != 0 else 1.5)
		var mi := MeshInstance3D.new()
		mi.mesh = _chunk_mesh(r, Vector3(l, l * r.randf_range(0.2, 0.4), l * r.randf_range(0.6, 1.0)))
		add_child(mi)
		var a := TAU * (i + r.randf()) / count
		mi.global_transform = Transform3D(Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, 0.0)), Vector3(pos.x + cos(a) * r.randf_range(0.4, 2.0), low + 0.35, pos.z + sin(a) * r.randf_range(0.4, 2.0)))
		var p := Piece.new()
		p.refs.append([mi, -1, mi.global_transform])
		p.box = mi.global_transform * mi.get_aabb()
		p.dist = r.randf_range(0.5, 4.5)
		_wait.append(p)


## Brennende Trümmer mit Rauchfahne.
func _plan_trails(count: int) -> void:
	var from := _wait.filter(func(p: Piece) -> bool:
		var l := p.box.get_longest_axis_size()
		return l > 0.28 and l < 2.2 and p.dist < 9.0)
	from.shuffle()
	for p: Piece in from.slice(0, count):
		var hot := Fx.plume(18, 0.65, 0.32, 0.75, [[0.0, Color(1.7, 0.42, 0.05, 0.0)], [0.12, Color(1.7, 0.38, 0.04, 0.6)], [0.6, Color(0.9, 0.12, 0.01, 0.4)], [1.0, Color(0.1, 0.04, 0.03, 0.0)]], 1.5)
		hot.draw_pass_1 = Explosion._fire_quad()
		var smoke := Fx.plume(34, 3.0, 0.35, 2.1, [[0.0, Color(0.10, 0.09, 0.085, 0.0)], [0.08, Color(0.10, 0.09, 0.085, 0.6)], [0.5, Color(0.17, 0.16, 0.155, 0.3)], [1.0, Color(0.3, 0.29, 0.28, 0.0)]], 1.3)
		for e: GPUParticles3D in [hot, smoke]:
			e.emitting = false
			e.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(e)
		_trails.append([p, hot, smoke, randf_range(5.0, 9.0)])


## Fässer, Gasflaschen und Kisten, die unterwegs selbst noch hochgehen.
func _plan_bangs(count: int) -> void:
	var from := _wait.filter(func(p: Piece) -> bool: return p.dist > 3.5 and p.dist < 10.5 and p.box.get_longest_axis_size() > 0.35)
	from.shuffle()
	for i in mini(count, from.size()):
		_bangs.append([[0.42, 0.85, 1.5][i] + randf() * 0.1, from[i]])


func _second(at: Vector3) -> void:
	Explosion.spawn(get_parent(), at + Vector3(0, 0.2, 0), 2.3, false, false)
	for p in _fly:
		var d := p.body.global_position - at
		var f := 1.0 - d.length() / 6.0
		if f > 0.0:
			p.body.sleeping = false
			p.still = 0.0
			p.body.linear_velocity += (d.normalized() + Vector3.UP * 0.7) * 8.0 * f / (1.0 + p.box.get_longest_axis_size() * 0.3)
			p.body.angular_velocity += Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)) * f


## Lampen in der Nähe flackern und gehen aus.
func _blackout(pos: Vector3) -> void:
	for l in _lights:
		if not is_instance_valid(l):
			continue
		var d := l.global_position.distance_to(pos)
		if d > 16.0 or randf() < smoothstep(0.7, 1.0, d / 16.0):
			continue
		var e := l.light_energy
		var tw := l.create_tween()
		tw.tween_interval(d / 80.0)
		for k in randi_range(1, 4):
			tw.tween_property(l, "light_energy", 0.0, 0.02)
			tw.tween_interval(randf_range(0.02, 0.10))
			tw.tween_property(l, "light_energy", e * randf_range(0.3, 1.3), 0.02)
			tw.tween_interval(randf_range(0.02, 0.12))
		tw.tween_property(l, "light_energy", 0.0, 0.03)


## Aufgeworfener Krater: dunkle Mulde mit Wall und hochgeklappten Bodenplatten, folgt dem Gelände.
func _crater(pos: Vector3) -> void:
	var low := Maps.floor_at(pos.x, pos.y, pos.z)
	if pos.y - low > 2.5:
		return
	var r := RandomNumberGenerator.new()
	var big := 3.1
	var rings := 11
	var sides := 40
	var no := FastNoiseLite.new()
	no.seed = r.randi()
	no.frequency = 0.55
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings + 1:
		var k := float(i) / rings
		for j in sides:
			var a := TAU * j / sides
			var rough := no.get_noise_2d(cos(a) * 2.2, sin(a) * 2.2)
			var rad := big * k * (1.0 + 0.24 * rough)
			var x := cos(a) * rad
			var z := sin(a) * rad
			var f := Maps.floor_at(pos.x + x, low + 0.4, pos.z + z)
			if absf(f - low) > 0.7:
				f = low
			var wall := smoothstep(0.30, 0.70, k) * (1.0 - smoothstep(0.72, 1.0, k))
			var y := f - low + 0.02 + wall * (0.46 + 0.35 * rough) + 0.10 * no.get_noise_2d(x * 3.0 + 40.0, z * 3.0) * smoothstep(0.0, 0.3, k) * (1.0 - k) - 0.07 * smoothstep(0.9, 1.0, k)
			var dark := lerpf(0.10, 0.85, smoothstep(0.15, 0.75, k))
			st.set_color(Color(dark, dark, dark))
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, y, z))
	for i in rings:
		for j in sides:
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			for v: int in [a, b, a + sides, b, b + sides, a + sides]:
				st.add_index(v)
	st.generate_normals()
	st.generate_tangents()
	var m := YardKit.pbr("dry", 0.55, Color(0.62, 0.52, 0.44) if Maps.current != Maps.HALL else Color(0.55, 0.53, 0.5), 0, 1.0, 0.0).duplicate() as ORMMaterial3D
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var n := Node3D.new()
	add_child(n)
	n.global_position = Vector3(pos.x, low, pos.z)
	var bowl := YardKit.inst(n, st.commit(), Transform3D.IDENTITY)
	bowl.layers = 1 | 16
	# aufgebrochene Platten, nach außen gekippt
	for i in 20:
		var a := TAU * (i + r.randf_range(-0.35, 0.35)) / 20.0
		var rad := big * r.randf_range(0.62, 0.98)
		var l := r.randf_range(0.45, 1.15)
		var mi := YardKit.inst(n, _chunk_mesh(r, Vector3(l, l * r.randf_range(0.14, 0.26), l * r.randf_range(0.6, 1.0))), Transform3D.IDENTITY)
		var f := Maps.floor_at(pos.x + cos(a) * rad, low + 0.4, pos.z + sin(a) * rad)
		if absf(f - low) > 0.7:
			f = low
		mi.transform = Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, r.randf_range(0.25, 0.95)) * Basis(Vector3.UP, r.randf_range(-0.5, 0.5)), Vector3(cos(a) * rad, f - low + r.randf_range(0.12, 0.34), sin(a) * rad))
		mi.layers = 1 | 16
	n.scale = Vector3(0.3, 0.05, 0.3)
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.07)


## Ruß an Wänden und Regalen ringsum, im Dorf dazu Glassplitter.
func _soot(pos: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var left := 5
	var turn := randf() * TAU
	for i in 14:
		var a := turn + TAU * i / 14.0
		var from := pos + Vector3(0, 0.9, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0.12, sin(a)) * 9.0, 1))
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.4:
			continue
		if Maps.current == Maps.VILLAGE:
			_glass(hit["position"], hit["normal"], (hit["position"] as Vector3).distance_to(pos))
		var at: Vector3 = hit["position"]
		var free := true
		for o: Array in _props:
			if (o[1] as AABB).grow(0.2).has_point(at):
				free = false  # fliegt gleich weg
		if not free or left <= 0:
			continue
		left -= 1
		var up: Vector3 = hit["normal"]
		var d := Decal.new()
		d.texture_albedo = load("res://assets/t/yard/scorch.png")
		d.size = Vector3(1.0, 0.0, 1.0) * lerpf(6.0, 3.0, at.distance_to(pos) / 9.0) + Vector3(0, 1.2, 0)
		d.cull_mask = 1
		d.albedo_mix = 0.9
		add_child(d)
		var side := up.cross(Vector3.UP).normalized()
		d.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), at + Vector3(0, 0.5, 0))


func _glass(at: Vector3, out: Vector3, dist: float) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 40
	p.lifetime = 3.0
	p.fixed_fps = 60
	p.visibility_aabb = AABB(Vector3(-9, -5, -9), Vector3(18, 14, 18))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.4, 1.0, 1.4)
	pm.direction = out + Vector3.UP * 0.4
	pm.spread = 40.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.angular_velocity_min = -600.0
	pm.angular_velocity_max = 600.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.4
	pm.scale_max = 1.6
	pm.scale_curve = Fx.curve([Vector2(0, 1), Vector2(0.85, 1), Vector2(1, 0)])
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_bounce = 0.25
	pm.collision_friction = 0.5
	p.process_material = pm
	var g := Geo.new()
	g.box(Vector3.ZERO, Vector3(0.09, 0.006, 0.06))
	var m := Mats.std(Color(0.75, 0.88, 0.92), 0.04, 0.3)
	p.draw_pass_1 = g.commit(null, m)
	p.emitting = false
	add_child(p)
	p.global_position = at + Vector3(0, 1.0, 0) + out * 0.3
	var tw := p.create_tween()
	tw.tween_interval(dist / 70.0)
	tw.tween_property(p, "emitting", true, 0.0)
