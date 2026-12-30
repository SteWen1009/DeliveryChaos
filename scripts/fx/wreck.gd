class_name Wreck
extends Node3D
## Verwüstung nach einer Explosion: reißt Kisten, Fässer, Laternen, Bäume, Schilder und Lampen aus der Karte und schleudert
## sie als echte Körper weg, dazu Krater, brennende Trümmer, Folgeexplosionen, Ruß an den Wänden und Stromausfall.
## Beim Laden merkt sich index(), was sich losreißen lässt; blast() wählt daraus, was in Reichweite steht.
## Die Teile bleiben in ihrem Netz (auch im MultiMesh), nur ihre Lage folgt dem Körper. Wagen stoßen nicht damit zusammen.
## Im Einzelspieler (total) ist die Runde danach vorbei, da darf die halbe Karte dran glauben: Ein riesiger Knall, Häuser,
## Regale, Tanks und Dächer zerbersten (Shatter). arm() rechnet das beim Ablaufen des Zünders in Arbeitsfäden vor.

const REACH := 14.0  ## so weit fliegen Kisten und Kleinkram
const TALL_REACH := 17.0  ## so weit knicken Laternen und Bäume um
const LAYER := 32
const GROUND := 64  ## im Einzelspieler: Boden, Rampen, Felsen und was stehen bleibt. Nur darauf bleiben Trümmer liegen, nicht auf den unsichtbaren Kästen der Häuser

class Piece:
	var refs: Array = []  ## [Netz, Nummer im MultiMesh oder -1, Lage in der Welt]
	var rel: Array[Transform3D] = []
	var box: AABB
	var dist: float
	var delay: float
	var org := Vector3.ZERO  ## Knall, der es wegschleudert
	var reach := REACH
	var tall := false
	var huge := false  ## Container
	var body: RigidBody3D
	var ghost := false  ## steckt noch in einem festen Körper (z. B. im Regal)
	var still := 0.0
	# fällt ohne Physik herunter (zu viele, zu klein oder nur angehängt)
	var vel := Vector3.ZERO
	var axis := Vector3.RIGHT
	var turn := 0.0
	var dur := 0.0
	var t0 := 0.0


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

# Einzelspieler
var total := false
var _xf: Array[Transform3D] = []
var _builds: Array[Shatter.Build] = []  ## alles, was zerbrechen kann
var _statics: Array = []  ## [fester Körper, Hülle]
var _spot: Shatter.Spot
var _plan: Array[Piece] = []
var _vanish: Array = []  ## [Netz, Nummer]: hängt in der Luft, ist aber zu viel für die Physik
var _left: Array[Piece] = []  ## in Reichweite, aber nicht im Plan
var _drops: Array[Piece] = []  ## davon hat den Halt verloren und fällt, nach Zeit sortiert
var _falling: Array[Piece] = []
var _drop_task := -1
var _movers: Array[Node3D] = []  ## was sich von selbst bewegt: Seilbahn, Förderband, Transportroboter, Klappen der Stationen
var _puffs: Array[GPUParticles3D] = []  ## Rauch und Dampf der Karte
var _was: Dictionary = {}  ## Körper -> [Lage beim letzten Nachsehen, wie oft schon ruhig, eigene Dämpfung]
var _adding := false  ## gerade kommen bewegte Teile ins Verzeichnis
var _todo: Array[Shatter.Build] = []  ## zerbricht gerade
var _step := 0  ## 0 nichts, 1 Teile sammeln, 2 Bauwerke zerlegen, 3 fertig
var _task := -1
var _bits: Array[Shatter.Bit] = []
var _litter: Array[ShaderMaterial] = []  ## Kleinkram, der im Shader fliegt
var _late: Array = []  ## [Zeit, Callable]
var _lit := false  ## es hat geknallt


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
	if total:
		_fire(at, 1.0, false)
		var buf := PackedFloat32Array([1, 0, 0, at.x, 0, 1, 0, at.y, 0, 0, 1, at.z, 1, 1, 0, 1, 0, 1, 0, 0])
		for k in [Shatter.Kind.PLANK, Shatter.Kind.STONE, Shatter.Kind.METAL, Shatter.Kind.SHINGLE, Shatter.Kind.SNOW, Shatter.Kind.GLASS]:
			_scatter(k, buf)
		_dust(AABB(at, Vector3.ONE), 0.0, 6)
		var mi := YardKit.inst(self, _chunk_mesh(RandomNumberGenerator.new(), Vector3.ONE), Transform3D(Basis.IDENTITY, at), _inner_mat("holz"))
		mi.set_surface_override_material(0, _inner_mat("holz"))
		YardKit.inst(self, mi.mesh, Transform3D(Basis.IDENTITY, at + Vector3.UP), _inner_mat("stahl"))
		YardKit.inst(self, mi.mesh, Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.0), _inner_mat("beton"))


func _exit_tree() -> void:
	_join()
	if _drop_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_drop_task)
		_drop_task = -1


## Auf die Arbeitsfäden warten.
func _join() -> void:
	if _task >= 0:
		if _step == 1:
			WorkerThreadPool.wait_for_task_completion(_task)
		else:
			WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1


# --- Verzeichnis -----------------------------------------------------------------------------------

func index(root: Node, skip_dynamic: bool = true) -> void:
	for c in root.get_children():
		_walk(c, skip_dynamic)


func _walk(n: Node, skip: bool) -> void:
	if total and n is GPUParticles3D and not n is Snowfall and (n as GPUParticles3D).visibility_aabb.size.x < 30.0:
		_puffs.append(n)
	if total and skip and (n is AnimatableBody3D or n is Node3D and n.has_meta("dynamic_gi")) and not (n is RigidBody3D or n is GPUParticles3D or n is Cart or n is Bomb or n == self):
		_movers.append(n)
	if n is PhysicsBody3D and not (n is StaticBody3D) or n is AnimatableBody3D or n is GPUParticles3D or n is CanvasLayer or n is Cart or n is Bomb or n == self:
		return
	if skip and n.has_meta("dynamic_gi"):
		return
	if total and n is Node3D and (n.name == &"Skyline" or n.name == &"Outside"):
		return
	if total and n is StaticBody3D and (n as StaticBody3D).collision_layer & 1:
		_statics.append([n, _body_box(n as StaticBody3D)])
	if n is MultiMeshInstance3D:
		var mi := n as MultiMeshInstance3D
		var mm := mi.multimesh
		if mm != null and mm.mesh != null:
			var bb := mm.mesh.get_aabb()
			var g := mi.global_transform
			var fir := total and mi.get_parent().name == &"Firs"
			for i in mm.instance_count:
				var xf := g * mm.get_instance_transform(i)
				_note(mi, i, xf, _trunk(xf * bb) if fir else xf * bb)
	elif n is MeshInstance3D or n is Label3D:
		var gi := n as GeometryInstance3D
		if gi.visible:
			var w := gi.global_transform * gi.get_aabb()
			if total and n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).mesh.get_surface_count() == 1:
				var m := (n as MeshInstance3D).get_active_material(0) as ShaderMaterial
				if m != null and m.shader != null and m.shader.resource_path.get_file().begins_with("fir"):
					w = _trunk(w)
			if not _note(gi, -1, gi.global_transform, w) and total and not _adding and n is MeshInstance3D:
				_note_build(n as MeshInstance3D, w)
	elif (n is OmniLight3D or n is SpotLight3D) and (n as Light3D).visible:
		_lights.append(n)
	for c in n.get_children():
		_walk(c, skip)


## Bäume zählen als schlanke Stämme, sonst gelten sie als Felsen und bleiben stehen.
static func _trunk(bb: AABB) -> AABB:
	var s := Vector3(bb.size.x * 0.4, bb.size.y, bb.size.z * 0.4)
	return AABB(bb.get_center() - s * 0.5, s)


func _note(n: GeometryInstance3D, i: int, xf: Transform3D, bb: AABB, force: bool = false) -> bool:
	var s := bb.size
	var big := i < 0 and _is_huge(n.get_aabb().size * n.global_basis.get_scale().abs())
	var longest := maxf(s.x, maxf(s.y, s.z))
	var mid := bb.get_center()
	# im Einzelspieler zählt auch Kleines und Flaches, das irgendwo oben liegt: Es darf nicht in der Luft hängen bleiben
	var up := total and longest > 0.015 and longest < 3.4 and bb.position.y > Maps.floor_at(mid.x, bb.position.y + 0.1, mid.z) + 0.3
	if not up:
		if longest < 0.05 and not n is Label3D or longest > 15.0 or (s.y < 0.02 and longest > 0.3 and not n is Label3D):
			return false
		if s.y < 0.3 and minf(s.x, s.z) > 1.5:  # Platten und Matten, über die man fährt
			return false
	if longest > 3.4 and not _is_tall(s) and not big and not force and not _adding and s.x * s.y * s.z > 16.0:
		return false
	_node.append(n)
	_num.append(i)
	_xf.append(xf)
	_org.append(xf.origin)
	_mid.append(bb.get_center())
	_dim.append(s)
	_gone.append(0)
	_big.append(1 if big or force else 0)
	return true


## Bauwerk, das beim Knall zerbricht: seine Dreiecke gleich beim Laden holen, das dauert von der Grafikkarte zu lange.
func _note_build(n: MeshInstance3D, bb: AABB) -> void:
	var mesh := n.mesh as ArrayMesh
	var s := bb.size
	var h := Maps.half()
	var c := bb.get_center()
	if mesh == null or absf(c.x) > h.x + 9.0 or absf(c.z) > h.y + 9.0 or maxf(s.x, maxf(s.y, s.z)) > 116.0:
		return
	if s.y < 1.7 and minf(s.x, s.z) > 1.5 and bb.position.y < Maps.floor_at(c.x, bb.position.y + 0.3, c.z) + 0.6:  # Boden, Rampen, Bahnsteig
		return
	var tris := 0
	for i in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return
		var k := mesh.surface_get_array_index_len(i)
		tris += (k if k > 0 else mesh.surface_get_array_len(i)) / 3
	if tris > 5000 and mesh.get_surface_count() == 1:  # gescannte Felsen
		return
	if tris > 15000:
		if maxf(s.x, maxf(s.y, s.z)) < 14.0:
			_note(n, -1, n.global_transform, bb, true)
		return
	var b := Shatter.Build.new()
	b.node = n
	b.xf = n.global_transform
	b.box = bb
	for i in mesh.get_surface_count():
		b.surfs.append([mesh.surface_get_arrays(i), n.get_active_material(i)])
	for p in n.get_property_list():
		var key := str(p["name"])
		if key.begins_with("instance_shader_parameters/"):
			b.params[key.get_slice("/", 1)] = n.get(key)
	var own := n.get_aabb().size * n.global_basis.get_scale().abs()
	b.slim = minf(own.x, own.z) < 3.6 and own.y > 3.0 and maxf(own.x, own.z) < 21.0
	var wood := 0
	for i in b.surfs.size():
		var k := _kind(b.surfs[i][1])
		b.kinds.append(k)
		if k == Shatter.Kind.PLANK or k == Shatter.Kind.SHINGLE:
			wood += 1
	b.house = wood >= 2 and minf(own.x, own.z) > 4.5 and own.y > 3.4 and not b.slim
	if n.name == &"Church":
		b.inner = _inner_mat("ziegel")
		b.grain = Vector3(1.9, 1.5, 1.9)
	elif b.house or wood > 0:
		b.inner = _inner_mat("holz")
		b.inner_stone = _inner_mat("ziegel")
		b.grain = Vector3(2.7, 0.95, 2.7)  # längs der Bretter
	elif b.slim or Maps.current == Maps.HALL or b.surfs[0][1] is ShaderMaterial or b.kinds.has(Shatter.Kind.METAL) and not b.kinds.has(Shatter.Kind.STONE):
		b.sheet = true
		b.inner = _inner_mat("stahl")
		b.grain = Vector3(2.8, 2.3, 2.8)
	else:
		b.inner = _inner_mat("beton")
	_builds.append(b)


## Woraus eine Fläche besteht, nach ihrer Textur: Davon hängt ab, was als Kleinkram wegfliegt.
static func _kind(m: Material) -> int:
	if Maps.current == Maps.VILLAGE and m == LandKit.mat("snow"):
		return Shatter.Kind.SNOW
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null:
		var key := (m as BaseMaterial3D).albedo_texture.resource_path.get_base_dir().get_file()
		if key in ["dpl", "mpl", "wpl", "raw", "log", "wbr", "wood", "boxw"]:
			return Shatter.Kind.PLANK
		if key == "shin":
			return Shatter.Kind.SHINGLE
		if key in ["brick", "brush", "stw", "plas", "conc", "cob", "cliff", "slab", "asph"]:
			return Shatter.Kind.STONE
		if key in ["corr", "rm2", "rm4", "cont", "boxp", "hang", "metal"]:
			return Shatter.Kind.METAL
	if m is BaseMaterial3D and (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		return Shatter.Kind.GLASS
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.resource_path.contains("painted"):
		return Shatter.Kind.METAL
	return Shatter.Kind.NONE


## Innenseite und Bruchkante der zerbrochenen Wände
static func _inner_mat(kind: String) -> Material:
	match kind:
		"holz": return YardKit.pbr("raw", 0.7, Color(0.50, 0.38, 0.28), 1, 1.0, 0.0)
		"ziegel": return YardKit.pbr("brick", 0.6, Color(0.8, 0.74, 0.7), 1, 1.0, 0.0)
		"stahl": return YardKit.pbr("rm4", 0.6, Color(0.62, 0.56, 0.52), 1, 1.0, 0.4)
	return YardKit.pbr("conc", 0.6, Color(0.62, 0.59, 0.56), 1, 1.0, 0.0)


static func _body_box(b: StaticBody3D) -> AABB:
	var bb := AABB()
	var first := true
	for c in b.get_children():
		if not c is CollisionShape3D:
			continue
		var s := (c as CollisionShape3D).shape
		var e := Vector3.ONE * 1000.0
		var o := Vector3.ZERO
		if s is BoxShape3D:
			e = (s as BoxShape3D).size
		elif s is CylinderShape3D:
			e = Vector3((s as CylinderShape3D).radius * 2.0, (s as CylinderShape3D).height, (s as CylinderShape3D).radius * 2.0)
		elif s is ConvexPolygonShape3D and not (s as ConvexPolygonShape3D).points.is_empty():
			var pb := AABB((s as ConvexPolygonShape3D).points[0], Vector3.ZERO)
			for p in (s as ConvexPolygonShape3D).points:
				pb = pb.expand(p)
			e = pb.size
			o = pb.get_center()
		var w := (c as CollisionShape3D).global_transform * AABB(o - e * 0.5, e)
		bb = w if first else bb.merge(w)
		first = false
	return bb


static func _is_tall(s: Vector3) -> bool:
	return s.y > 2.2 and maxf(s.x, s.z) < s.y * 0.62


## Container auf dem Industriehof
static func _is_huge(s: Vector3) -> bool:
	return Maps.current == Maps.YARD and s.y > 2.1 and s.y < 3.3 and minf(s.x, s.z) > 1.9 and minf(s.x, s.z) < 3.6 and maxf(s.x, s.z) > 5.0 and maxf(s.x, s.z) < 13.5


# --- Knall -----------------------------------------------------------------------------------------

## own = meine eigene Bombe (volles Programm); sonst die eines Mitspielers.
func blast(pos: Vector3, own: bool = true) -> void:
	if total:
		_blast_total(pos)
		return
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
		p.org = pos
		p.reach = TALL_REACH if p.tall else REACH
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


# --- Einzelspieler: die halbe Karte ----------------------------------------------------------------

## Zünder abgelaufen, gleich knallt es: Was fliegt und zerbricht wann?
func arm(spot: Shatter.Spot) -> void:
	_spot = spot
	_mark_ground()
	_freeze_movers()
	_step = 1
	_task = WorkerThreadPool.add_task(_make_plan, true, "Trümmer")
	set_process(true)


## Die Kästen, die Häuser, Regale und Wände für den Wagen fest machen, passen nach dem Knall nicht mehr zum Bild.
## Trümmer prallen darum nur noch von Boden, Rampen, Felsen und dem ab, was außer Reichweite steht.
func _mark_ground() -> void:
	for o: Array in _statics:
		if not is_instance_valid(o[0]):
			continue
		var bb: AABB = o[1]
		var c := bb.get_center()
		if bb.size.x > 900.0 or bb.end.y < Maps.floor_at(c.x, bb.end.y + 0.1, c.z) + 0.35 or Shatter.gap(bb, _spot) > _spot.r * 1.25:
			(o[0] as StaticBody3D).collision_layer |= GROUND


## Der Strom ist weg: Was sich in Reichweite bewegt, bleibt stehen und zählt ab jetzt zu den losen Teilen.
func _freeze_movers() -> void:
	_adding = true
	for n in _movers:
		if not is_instance_valid(n):
			continue
		var near := false
		for g: Node in [n] + n.find_children("*", "GeometryInstance3D", true, false):
			if g is MultiMeshInstance3D or g is GeometryInstance3D and Vector2((g as Node3D).global_position.x - _spot.pos.x, (g as Node3D).global_position.z - _spot.pos.z).length() < _spot.r * 1.2:
				near = true
				break
		if not near:
			continue
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if n.get_parent() is OreTrain:
			n.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
		if n is AnimatableBody3D:
			n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			for c in n.get_children():
				_walk(c, false)
		else:
			_walk(n, false)
	_adding = false


## Eigene Bewegung (Drehen, Schaukeln) abschalten, sonst zappelt das Teil weiter
static func _still(g: Node) -> void:
	for i in 3:
		if g == null:
			return
		var s := g.get_script() as Script
		if s != null and s.resource_path.get_file() in ["spin.gd", "bob.gd", "sway.gd", "curtain.gd"]:
			g.set_process(false)
			g.set_physics_process(false)
		g = g.get_parent()


## Läuft im Arbeitsfaden, wenn die Bauwerke zerlegt sind: Was hing oder stand dort, wo jetzt nichts mehr ist?
func _pick_drops() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var cap: int = [250, 450, 800, 1100][clampi(Settings.lvl("detail"), 0, 3)]
	var out: Array[Piece] = []
	var away_boxes: Dictionary = {}  # Feld (1,5 m) -> Hüllen von allem, was dort wegfliegt: Was darauf lag, fällt
	var note := func(b: AABB) -> void:
		for x in range(floori(b.position.x / 1.5), floori(b.end.x / 1.5) + 1):
			for z in range(floori(b.position.z / 1.5), floori(b.end.z / 1.5) + 1):
				var k := Vector2i(x, z)
				if not away_boxes.has(k):
					away_boxes[k] = []
				(away_boxes[k] as Array).append(b)
	for p in _plan:
		note.call(p.box)
	_left.sort_custom(func(a: Piece, b: Piece) -> bool: return a.box.position.y < b.box.position.y)
	for p in _left:
		var c := p.box.get_center()
		if Vector2(c.x - _spot.pos.x, c.z - _spot.pos.z).length() > _spot.r * 1.6:
			continue
		var s := p.box.size
		var falls := Shatter.hit(c, _spot) and p.box.position.y > Maps.floor_at(c.x, p.box.position.y + 0.05, c.z) + 0.25
		if not falls:
			for b in _todo:
				if not b.box.grow(0.6).has_point(c):
					continue
				var q := b.frame.affine_inverse() * c
				for z in b.zones:
					if z.grow(0.45).has_point(q):
						falls = true
						break
				if falls:
					break
		if not falls:
			for b: AABB in away_boxes.get(Vector2i(floori(c.x / 1.5), floori(c.z / 1.5)), []):
				if p.box.position.y > b.position.y + b.size.y * 0.5 and b.grow(0.1).intersects(p.box):
					falls = true
					break
		if not falls:
			continue
		note.call(p.box)
		var away := c - _spot.pos
		var d := away.length()
		away.y = maxf(away.y, 0.0)
		away = away.normalized() if d > 0.3 else Vector3.UP
		var f := clampf(1.0 - d / (_spot.r * 1.15), 0.0, 1.0)
		p.delay = _spot.delay(d) + rng.randf() * 0.12
		p.vel = (away + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.0, 0.5), rng.randf_range(-0.4, 0.4))).normalized() * (0.4 + 20.0 * pow(f, 1.7)) * rng.randf_range(0.5, 1.1)
		var lie := s.y > 1.4 * maxf(s.x, s.z)  # Schlankes bleibt nicht stehen, es liegt am Ende
		var half := minf(s.x, s.z) * 0.5 if lie else s.y * 0.5
		var low := Maps.floor_at(c.x, c.y, c.z)
		for i in 3:
			p.dur = (p.vel.y + sqrt(p.vel.y * p.vel.y + 19.6 * maxf(c.y - half - low, 0.0))) / 9.8
			low = Maps.floor_at(c.x + p.vel.x * p.dur, c.y + 0.5, c.z + p.vel.z * p.dur)
		p.axis = Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)).normalized()
		p.turn = (PI * 0.5 if lie else 0.0) + (TAU * float(int(p.dur * rng.randf_range(0.0, 2.2))))
		out.append(p)
	out.sort_custom(func(a: Piece, b: Piece) -> bool: return a.dist > b.dist)
	if out.size() > cap:  # zu viel auf einmal: am Knall verschluckt es der Feuerball
		_vanish.append_array(out.slice(cap))
		out.resize(cap)
	out.sort_custom(func(a: Piece, b: Piece) -> bool: return a.delay < b.delay)
	_drops = out


func _move_drops() -> void:
	while not _drops.is_empty() and _drops[0].delay <= _t:
		var p: Piece = _drops.pop_front()
		p.t0 = _t
		for r: Array in p.refs:
			_still(r[0])
			(r[0] as Node3D).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_falling.append(p)
	var go: Array[Piece] = []
	for p in _falling:
		var t := minf(_t - p.t0, p.dur)
		var c := p.box.get_center()
		var xf := Transform3D(Basis(p.axis, p.turn * t / maxf(p.dur, 0.01)), c + p.vel * t - Vector3(0, 4.9 * t * t, 0)) * Transform3D(Basis.IDENTITY, -c)
		var there := t >= p.dur
		var gone: bool = there and p.refs[0][0].name == &"Icicles"  # Eis zerspringt
		for r: Array in p.refs:
			var g: GeometryInstance3D = r[0]
			if not is_instance_valid(g):
				continue
			var to := xf * (r[2] as Transform3D)
			if gone:
				to = to.scaled_local(Vector3.ONE * 0.001)
			if r[1] < 0:
				g.global_transform = to
			else:
				(g as MultiMeshInstance3D).multimesh.set_instance_transform(r[1], g.global_transform.affine_inverse() * to)
		if not there:
			go.append(p)
	_falling = go


## Schlafende Körper wecken: Worauf sie lagen, das gibt es vielleicht nicht mehr.
func _wake() -> void:
	for n: Node in get_children() + get_tree().get_nodes_in_group("loose"):
		var rb := n as RigidBody3D
		if rb != null and rb.sleeping and not rb.freeze and rb.global_position.distance_to(_pos) < 70.0:
			rb.sleeping = false


static func _bit_cap() -> int:
	var cap: int = [120, 230, 460, 760][clampi(Settings.lvl("detail"), 0, 3)]
	return cap * 6 / 10 if Maps.current == Maps.HALL else cap  # die Halle hat schon Tausende Kartons


func _make_plan() -> void:
	var q := clampi(Settings.lvl("detail"), 0, 3)
	var near: Array = []
	for b in _builds:
		var d := Shatter.gap(b.box, _spot)
		if d > _spot.r * 1.1 or not is_instance_valid(b.node):
			continue
		b.delay = _spot.delay(d)
		b.size = [1.7, 1.4, 1.12, 1.0][q]
		var long := maxf(b.box.size.x, b.box.size.z)
		if long > 30.0:
			b.size *= 1.9
			b.grow = 0.6
			d = 0.0
		elif long < 7.0:
			b.size *= 0.8
		near.append([d, b])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for e: Array in near.slice(0, [10, 18, 30, 48][q]):
		_todo.append(e[1])
	var cap: int = [110, 190, 320, 400][q]
	var all := _collect(_spot.pos, _spot)
	var first := all.filter(func(p: Piece) -> bool: return (p.tall or p.huge) and p.dist < _spot.r * 1.25)  # Laternen, Bäume, Container zuerst
	for p: Piece in first.slice(0, cap / 3) + all.filter(func(p: Piece) -> bool: return not (p.tall or p.huge)):
		for r: Array in p.refs:
			if r.size() > 3:
				_gone[r[3]] = 1
		p.org = _spot.pos
		p.reach = _spot.reach * (1.15 if p.tall else 1.0)
		p.delay = _spot.delay(p.dist)
		if _plan.size() < cap:
			_plan.append(p)
		else:
			_left.append(p)
	for p: Piece in first.slice(cap / 3) + all.filter(func(p: Piece) -> bool: return (p.tall or p.huge) and p.dist >= _spot.r * 1.25):
		_left.append(p)
	_plan.sort_custom(func(x: Piece, y: Piece) -> bool: return x.delay < y.delay)


## Arbeitsfäden weiterreichen; fertige Bruchstücke nach und nach schon unsichtbar aufstellen.
func _advance() -> void:
	if _step == 1 and WorkerThreadPool.is_task_completed(_task):
		_join()
		_wait.append_array(_plan)
		_wait.sort_custom(func(a: Piece, b: Piece) -> bool: return a.delay < b.delay)
		_step = 2
		_task = WorkerThreadPool.add_group_task(func(i: int) -> void: Shatter.cut(_todo[i], _spot), _todo.size(), clampi(OS.get_processor_count() / 2 - 1, 1, 8), true, "Bruchstücke") if not _todo.is_empty() else -1
	elif _step == 2 and (_task < 0 or WorkerThreadPool.is_group_task_completed(_task)):
		_join()
		_step = 3
		_sort_out()
		_drop_task = WorkerThreadPool.add_task(_pick_drops, true, "Was fällt")
	elif _step == 3 and _drop_task >= 0 and WorkerThreadPool.is_task_completed(_drop_task):
		WorkerThreadPool.wait_for_task_completion(_drop_task)
		_drop_task = -1
	if _step < 3:
		return
	var budget := 18
	for b in _todo:
		while b.made < b.bits.size() and budget > 0:
			_stage(b, b.bits[b.made])
			b.made += 1
			budget -= 1
		if budget <= 0:
			break


## Alles zerlegt: Was davon passt in die Physik? Kleinkram an die Grafikkarte übergeben.
func _sort_out() -> void:
	var left := _bit_cap()
	var keep: Array[Shatter.Build] = []
	var spray: Array[PackedFloat32Array] = []
	for k in Shatter.Kind.size():
		spray.append(PackedFloat32Array())
	# Zu viele? Dann überall die kleinsten weglassen, unter den Trümmern fehlen sie niemandem
	var sizes := PackedFloat32Array()
	for b in _todo:
		for bit in b.bits:
			sizes.append((bit.hi - bit.lo).length() / (1.0 + bit.dist * 0.012))
	var least := 0.0
	if sizes.size() > left:
		sizes.sort()
		least = sizes[sizes.size() - left]
	for b in _todo:
		if least > 0.0:
			b.bits = b.bits.filter(func(x: Shatter.Bit) -> bool: return (x.hi - x.lo).length() / (1.0 + x.dist * 0.012) >= least)
		if b.bits.size() > left or b.rest.get_surface_count() > 0 and b.bits.is_empty() and b.spray.all(func(a: PackedFloat32Array) -> bool: return a.is_empty()):
			continue
		left -= b.bits.size()
		keep.append(b)
		for k in spray.size():
			spray[k].append_array(b.spray[k])
	if App.test_mode:
		var by := _todo.duplicate()
		by.sort_custom(func(x: Shatter.Build, y: Shatter.Build) -> bool: return x.took > y.took)
		for b: Shatter.Build in by.slice(0, 4):
			print("[WRECK]   %.0f ms %s für %s, %d Stücke, %s" % [b.took, Array(b.clock).map(func(x: int) -> int: return x / 1000), b.node.get_parent().name, b.bits.size(), b.box.size.round()])
		print("[WRECK] %d von %d Bauwerken in %d Bruchstücken (von %d), %d lose Teile, %d verschwinden, Kleinkram %s, fertig bei %.2f s" % [keep.size(), _todo.size(), _bit_cap() - left, sizes.size(), _plan.size(), _vanish.size(), spray.map(func(a: PackedFloat32Array) -> int: return a.size() / 20), _t])
	_todo = keep
	for k in range(1, spray.size()):
		_scatter(k, spray[k])


## Bretter, Steine, Blech und Schindeln zu Hunderten: Flug und Liegenbleiben rechnet debris.gdshader.
func _scatter(kind: int, buf: PackedFloat32Array) -> void:
	var n := buf.size() / 20
	if n == 0:
		return
	var top: int = [500, 1200, 2600, 4200][clampi(Settings.lvl("detail"), 0, 3)]
	if n > top:  # gleichmäßig ausdünnen
		var thin := PackedFloat32Array()
		for i in top:
			var j := int(float(i) * n / top) * 20
			thin.append_array(buf.slice(j, j + 20))
		buf = thin
		n = top
	var key: String = ["", "raw", "stw" if Maps.current == Maps.VILLAGE else "conc", "corr", "shin", "snow", "plas"][kind]
	var mesh: ArrayMesh
	if kind == Shatter.Kind.STONE or kind == Shatter.Kind.SNOW:
		var r := RandomNumberGenerator.new()
		r.seed = 4
		mesh = _colorless(_chunk_mesh(r, Vector3(0.26, 0.17, 0.2) * (1.15 if kind == Shatter.Kind.SNOW else 1.0)))
	else:
		var g := Geo.new()
		g.box(Vector3.ZERO, [Vector3.ZERO, Vector3(0.95, 0.035, 0.13), Vector3.ZERO, Vector3(0.55, 0.012, 0.34), Vector3(0.3, 0.018, 0.2), Vector3.ZERO, Vector3(0.24, 0.006, 0.15)][kind])
		mesh = _colorless(g.commit())
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/debris.gdshader")
	m.set_shader_parameter("tex_c", YardKit.tex(key, "c"))
	m.set_shader_parameter("tex_n", YardKit.tex(key, "n"))
	m.set_shader_parameter("tint", [Vector3.ONE, Vector3(0.50, 0.38, 0.29), Vector3(0.8, 0.72, 0.66) if Maps.current == Maps.VILLAGE else Vector3(2.5, 2.35, 2.2), Vector3(0.36, 0.35, 0.35), Vector3(0.55, 0.48, 0.43), Vector3(1.75, 1.95, 2.25), Vector3(1.3, 1.55, 1.6)][kind])
	m.set_shader_parameter("uv_scale", [1.0, 0.8, 0.9, 1.0, 1.6, 0.6, 1.0][kind])
	m.set_shader_parameter("metal", 0.5 if kind == Shatter.Kind.METAL else 0.0)
	m.set_shader_parameter("rough", 0.55 if kind == Shatter.Kind.METAL else (0.08 if kind == Shatter.Kind.GLASS else 0.95))
	m.set_shader_parameter("glow", 0.22 if kind == Shatter.Kind.SNOW else 0.0)
	m.set_shader_parameter("age", _t)
	_litter.append(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-90, -8, -80), Vector3(180, 70, 160))
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Settings.lvl("detail") >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## In den Farben steckt beim Kleinkram die Flugbahn. Eigene Farben des Netzes würden sie verfälschen:
## Die Stücke blieben dann einfach in der Luft stehen.
static func _colorless(m: ArrayMesh) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	a[Mesh.ARRAY_COLOR] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


func _stage(b: Shatter.Build, bit: Shatter.Bit) -> void:
	var rb := RigidBody3D.new()
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.freeze = true
	rb.collision_layer = 0
	rb.collision_mask = 0
	rb.angular_damp = 0.6
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # sonst ruckeln sie in der Zeitlupe
	var s := bit.hi - bit.lo
	var cs := CollisionShape3D.new()
	if bit.hull.is_empty():
		var bs := BoxShape3D.new()
		bs.size = (s * 0.9).max(Vector3.ONE * 0.08)
		cs.shape = bs
	else:
		var ch := ConvexPolygonShape3D.new()
		ch.points = bit.hull
		cs.shape = ch
	rb.add_child(cs)
	rb.mass = clampf(s.x * s.y * s.z * 110.0, 4.0, 900.0)
	var mid := (bit.lo + bit.hi) * 0.5
	var mi := YardKit.inst(rb, bit.mesh, Transform3D(Basis.IDENTITY, Vector3.ZERO if bit.own else -mid))
	_dress(b, mi)
	if s.length() < 2.0 or bit.shade != null:  # kleine Splitter ohne Schatten
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if s.length() >= 2.0 and bit.shade != null:
		var sh := YardKit.inst(rb, bit.shade, mi.transform)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		sh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	rb.visible = false
	add_child(rb)
	rb.global_transform = b.frame * Transform3D(bit.turn, mid)
	rb.reset_physics_interpolation()
	bit.body = rb


func _dress(b: Shatter.Build, mi: MeshInstance3D) -> void:
	mi.layers = b.node.layers
	mi.cast_shadow = b.node.cast_shadow
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	for k: String in b.params:
		if b.params[k] != null:
			mi.set_instance_shader_parameter(k, b.params[k])


## Das heile Bauwerk gegen Rest und Bruchstücke tauschen.
func _swap(b: Shatter.Build) -> void:
	b.swapped = true
	if not is_instance_valid(b.node):
		return
	b.node.visible = false
	if b.rest.get_surface_count() > 0:
		_dress(b, YardKit.inst(self, b.rest, b.frame))
	for bit in b.bits:
		bit.body.visible = true
		_bits.append(bit)
	_bits.sort_custom(func(x: Shatter.Bit, y: Shatter.Bit) -> bool: return x.delay < y.delay)
	var zone := b.box.grow(0.6)
	for o: Array in _statics:
		var sb := o[0] as StaticBody3D
		var bb: AABB = o[1]
		if is_instance_valid(sb) and sb.collision_layer != 0 and zone.has_point(bb.get_center()) and zone.intersection(bb).get_volume() > bb.get_volume() * 0.6 and Shatter.gap(bb, _spot) < _spot.r * 1.05 * b.grow:
			sb.collision_layer = 0


## Losgelassen: Nah am Knall reißt es die Stücke weg, weiter draußen verlieren sie nur den Halt und stürzen ein.
## Nachbarn bekommen fast dieselbe Bewegung, so bricht das Haus als Ganzes weg und zerfällt erst dabei.
func _throw(bit: Shatter.Bit) -> void:
	var rb := bit.body
	var c := rb.global_position
	var out := c - _spot.pos
	var flat := Vector3(out.x, 0.0, out.z)
	flat = flat.normalized() if flat.length() > 0.2 else Vector3.RIGHT
	var f := clampf(1.0 - bit.dist / (_spot.r * 1.05), 0.0, 1.0)
	var high := maxf(c.y - Maps.floor_at(c.x, _spot.pos.y, c.z), 0.0)
	var wave := 1.0 + 0.32 * sin(c.x * 0.7 + c.y * 0.5) * sin(c.z * 0.63 - c.y * 0.4)
	rb.freeze = false
	rb.collision_layer = 0 if bit.airy else LAYER
	rb.collision_mask = GROUND if bit.airy else GROUND | LAYER
	var hard := pow(f, 1.9)
	rb.linear_velocity = (flat * (26.0 * hard + high * 0.30 * f) + Vector3.UP * (11.0 * hard * (0.4 + 0.12 * high))) * wave * randf_range(0.92, 1.08)
	rb.angular_velocity = Vector3.UP.cross(flat) * (0.08 + 1.5 * f * wave) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.12 + 3.2 * hard)


func _blast_total(pos: Vector3) -> void:
	_lit = true
	_pos = pos
	_t = 0.0
	var q := clampi(Settings.lvl("detail"), 0, 3)
	_props = _statics.filter(func(o: Array) -> bool:
		var s := (o[1] as AABB).size
		return is_instance_valid(o[0]) and (_is_tall(s) or _is_huge(Vector3(s.x, 2.5, s.z)) or maxf(s.x, maxf(s.y, s.z)) < 3.8))
	_chunks(pos, [8, 14, 26, 40][q])
	_crater(pos, 7.0)
	_soot(pos, 22, 26.0, 10)
	_blackout(pos, 60.0)
	_late.clear()
	_front(pos)
	for i: int in [3, 5, 7, 9][q]:  # hier und da brennt es danach
		var a := TAU * (i * 0.382 + randf() * 0.1)
		var d := 4.0 + 24.0 * sqrt((i + 0.3) / 9.0)
		var at := Vector3(pos.x + cos(a) * d, pos.y, pos.z + sin(a) * d)
		at.y = Maps.floor_at(at.x, pos.y + 1.0, at.z)
		if absf(at.x) < Maps.half().x - 1.0 and absf(at.z) < Maps.half().y - 1.0 and absf(at.y - pos.y) < 6.0:
			_late.append([1.4 + d * 0.04 + randf(), _fire.bind(at, randf_range(0.6, 1.1), i % 4 == 0)])
	for n in get_tree().get_nodes_in_group("loose"):
		if n is RigidBody3D and Shatter.hit((n as RigidBody3D).global_position, _spot, 1.05):
			(n as RigidBody3D).collision_mask = GROUND | 2 | 4 | LAYER
	for t: float in [0.7, 1.4, 2.6, 4.0]:
		_late.append([t, _wake])
	for p in _puffs:  # Kamine, Fackeln und Dampf hören auf
		if is_instance_valid(p) and Shatter.hit(p.global_position, _spot, 1.1):
			_late.append([_spot.delay(p.global_position.distance_to(_spot.pos)), p.set_emitting.bind(false)])
	_late.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	RenderingServer.global_shader_parameter_set("blast", Vector4(pos.x, pos.y, pos.z, 60.0))
	get_tree().create_timer(0.03, false).timeout.connect(func() -> void: _plan_trails([2, 4, 6, 8][q]))
	set_process(true)
	set_physics_process(true)


## Bodenfeuer mit Rauchsäule; light = mit flackerndem Schein.
func _fire(at: Vector3, s: float, light: bool) -> void:
	var hot := Fx.plume(26, 0.9, 0.55 * s, 1.35 * s, [[0.0, Color(1.8, 0.48, 0.07, 0.0)], [0.14, Color(1.8, 0.42, 0.05, 0.6)], [0.6, Color(1.0, 0.14, 0.01, 0.4)], [1.0, Color(0.1, 0.04, 0.03, 0.0)]], 2.1)
	(hot.process_material as ParticleProcessMaterial).emission_sphere_radius = 0.75 * s
	hot.draw_pass_1 = Explosion._fire_quad()
	var smoke := Fx.plume(22, 6.5, 0.9 * s, 4.6 * s, [[0.0, Color(0.09, 0.085, 0.08, 0.0)], [0.1, Color(0.09, 0.085, 0.08, 0.55)], [0.5, Color(0.16, 0.155, 0.15, 0.3)], [1.0, Color(0.3, 0.29, 0.28, 0.0)]], 2.6)
	for e: GPUParticles3D in [hot, smoke]:
		add_child(e)
		e.global_position = at + Vector3(0, 0.15, 0)
	if light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.5, 0.18)
		l.omni_range = 11.0
		l.light_specular = 0.2
		l.position = at + Vector3(0, 1.3, 0)
		add_child(l)
		var tw := l.create_tween().set_loops(60)
		for k in 6:
			tw.tween_property(l, "light_energy", randf_range(2.0, 4.6), randf_range(0.05, 0.14))


## Staubwalze, die mit der Druckwelle über den Boden nach außen rollt und sich dann langsam legt.
func _front(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.94
	p.amount = [26, 40, 56, 72][clampi(Settings.lvl("detail"), 0, 3)]
	p.lifetime = 5.5
	p.visibility_aabb = AABB(Vector3(-60, -6, -60), Vector3(120, 40, 120))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 6.0
	pm.emission_ring_inner_radius = 3.0
	pm.emission_ring_height = 1.5
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 2.6
	pm.radial_velocity_min = 13.0
	pm.radial_velocity_max = 42.0
	pm.radial_velocity_curve = Fx.curve([Vector2(0, 1.0), Vector2(0.06, 0.6), Vector2(0.15, 0.2), Vector2(0.3, 0.05), Vector2(1, 0.01)])
	pm.damping_min = 12.0
	pm.damping_max = 20.0
	pm.gravity = Vector3(0.12, 0.10, 0.0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -12.0
	pm.angular_velocity_max = 12.0
	pm.scale_min = 7.0
	pm.scale_max = 15.0
	pm.scale_curve = Fx.curve([Vector2(0, 0.22), Vector2(0.18, 0.7), Vector2(1, 1)])
	pm.color_ramp = _dust_ramp(0.42)
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = Fx.dust_material()
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos + Vector3(0, 1.0, 0)
	p.emitting = true


static func _dust_ramp(a: float, white: bool = false) -> GradientTexture1D:
	var c: Color = [Color(0.30, 0.27, 0.24), Color(0.30, 0.29, 0.28), Color(0.42, 0.32, 0.22), Color(0.27, 0.25, 0.25)][Maps.current]
	if white:  # aufgewirbelter Schnee
		c = Color(0.80, 0.86, 0.96)
	return Fx.ramp([[0.0, Color(c.r, c.g, c.b, 0.0)], [0.05, Color(c.r, c.g, c.b, a)], [0.3, Color(c.r, c.g, c.b, a * 0.55)], [0.65, Color(c.r, c.g, c.b, a * 0.18)], [1.0, Color(c.r, c.g, c.b, 0.0)]])


## Staubwolke, wenn ein Bauwerk zusammenfällt.
func _dust(box: AABB, wait: float, amount: int, white: bool = false) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 4.5
	p.emitting = false
	p.visibility_aabb = AABB(-box.size - Vector3.ONE * 8.0, box.size * 2.0 + Vector3.ONE * 20.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(minf(box.size.x * 0.5, 9.0), minf(box.size.y * 0.3, 3.0), minf(box.size.z * 0.5, 9.0))
	pm.direction = Vector3.UP
	pm.spread = 85.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 8.0
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.gravity = Vector3(0.15, 0.12, 0.0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -14.0
	pm.angular_velocity_max = 14.0
	pm.scale_min = 5.0
	pm.scale_max = 10.0
	pm.scale_curve = Fx.curve([Vector2(0, 0.4), Vector2(0.12, 0.7), Vector2(1, 1)])
	pm.color_ramp = _dust_ramp(0.32 if white else 0.40, white)
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = Fx.dust_material()
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	var at := box.get_center()
	p.global_position = Vector3(at.x, box.position.y + minf(box.size.y * 0.35, 3.0), at.z)
	if box.size.x > 18.0 or box.size.z > 18.0:  # vom langen Dach nur das Stück am Knall
		p.global_position = _pos.clamp(box.position, box.end)
		p.global_position.y = maxf(p.global_position.y, box.position.y) + 1.0
	if wait <= 0.0:
		p.emitting = true
	else:
		get_tree().create_timer(wait, false).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.emitting = true)


func _process_total(dt: float) -> void:
	_advance()
	if not _lit:
		return
	_t += dt
	for m in _litter:
		m.set_shader_parameter("age", _t)
	while not _late.is_empty() and float(_late[0][0]) <= _t:
		(_late.pop_front()[1] as Callable).call()
	if _drop_task < 0:
		_move_drops()
	for r: Piece in (_vanish if _drop_task < 0 else []):
		for e: Array in r.refs:
			if e[1] >= 0:
				(e[0] as MultiMeshInstance3D).multimesh.set_instance_transform(e[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))
			else:
				(e[0] as Node3D).visible = false
	if _drop_task < 0:
		_vanish.clear()
	if _step == 3:
		var clouds := 0
		for b in _todo:
			if not b.swapped and b.delay <= _t and b.made >= b.bits.size():
				_swap(b)
				clouds += 1
				if b.box.size.y > 2.5 and clouds < 5 and b.bits.size() > 6:
					_dust(b.box, 0.0, [5, 7, 10, 13][clampi(Settings.lvl("detail"), 0, 3)])
					if b.snow > 20.0:
						var top := b.box
						top.position.y += top.size.y * 0.45
						_dust(top, 0.0, [4, 6, 9, 12][clampi(Settings.lvl("detail"), 0, 3)], true)
	var budget := 40
	while not _bits.is_empty() and _bits[0].delay <= _t and budget > 0:
		_throw(_bits.pop_front())
		budget -= 1


## Alles in Reichweite einsammeln, Zusammengehöriges bündeln, nach Entfernung sortiert.
## Mit spot (Einzelspieler) gelten dessen Reichweiten; läuft dann im Arbeitsfaden.
func _collect(pos: Vector3, spot: Shatter.Spot = null) -> Array[Piece]:
	var far := spot.reach if spot != null else REACH
	var far_tall := far * 1.15 if spot != null else TALL_REACH
	var far_long := spot.r if spot != null else 8.5
	var far_big := spot.r if spot != null else 11.0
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
		if d > (far_tall if tall else far):
			continue
		if not tall and maxf(s.x, maxf(s.y, s.z)) > 3.4 and d > (far_big if big else far_long):
			continue
		var n := _node[i]
		if not is_instance_valid(n):
			continue
		var xf := _xf[i]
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
	var huges := out.filter(func(p: Piece) -> bool: return p.huge)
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
				for h: Piece in (out if p.refs[0][0] is Label3D else huges):  # Aufschriften und Anbauteile gehen mit ihrem Schild oder Container mit
					if h == p or h.refs[0][0] is Label3D:
						continue
					if p.refs[0][0] is Label3D and h.box.grow(0.25).has_point(c) or h.huge and h.box.grow(0.12).encloses(p.box):
						host = h
						break
			if host != null:
				host.refs.append_array(p.refs)
				continue
			if p.refs[0][0] is Label3D:
				if spot != null:
					_left.append(p)
				continue
			# zum Rand hin bleibt immer mehr stehen
			if spot != null:
				# gestapelte Sachen gemeinsam, sonst schwebt das Obere
				if not p.huge and p.dist > spot.r and absf(sin(floorf(c.x / 3.0) * 12.9 + floorf(c.z / 3.0) * 78.2)) < smoothstep(0.65, 1.1, p.dist / far):
					_left.append(p)
					continue
			elif not p.huge and randf() < smoothstep(0.65, 1.1, p.dist / far):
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
	rb.collision_mask = (GROUND if total else 1) | 4 | LAYER
	rb.can_sleep = true
	if total:
		rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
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
	if total:
		for r: Array in p.refs:
			_still(r[0])
	var inv := rb.global_transform.affine_inverse()
	for r: Array in p.refs:
		p.rel.append(inv * (r[2] as Transform3D))
		var g: GeometryInstance3D = r[0]
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if r[1] < 0:
			g.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

	var away := c - p.org
	away.y = maxf(away.y, 0.0)
	var flat := Vector3(away.x, 0.0, away.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
	var f := clampf(1.0 - p.dist / p.reach, 0.0, 1.0)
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
		if total:
			var hard := pow(clampf(1.0 - p.dist / 26.0, 0.0, 1.0), 1.6)
			rb.linear_velocity += flat * 15.0 * hard + Vector3.UP * 7.0 * hard
			rb.angular_velocity *= 1.0 + 0.8 * hard
	elif p.huge:
		# Container: werden angehoben und über die abgewandte Kante gekippt
		f = clampf(1.0 - p.dist / (12.0 if not total else 36.0), 0.0, 1.0)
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


## Was sich 0,8 s lang kaum vom Fleck bewegt, wird gebremst und schlafen gelegt. Ohne das zittern Haufen ewig weiter.
func _settle() -> void:
	for n in get_children():
		var rb := n as RigidBody3D
		if rb == null or rb.freeze or rb.sleeping:
			continue
		var xf := rb.global_transform
		if not _was.has(rb):
			_was[rb] = [xf, 0, rb.angular_damp]
			continue
		var e: Array = _was[rb]
		var old: Transform3D = e[0]
		var calm := old.origin.distance_to(xf.origin) < 0.05 and old.basis.x.distance_to(xf.basis.x) + old.basis.y.distance_to(xf.basis.y) < 0.12
		e[0] = xf
		e[1] = int(e[1]) + 1 if calm else 0
		if e[1] == 1:
			rb.linear_damp = 3.0
			rb.angular_damp = 5.0
		elif e[1] >= 2:
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			rb.sleeping = true
			if e[1] >= 4 and _t > 4.5:  # verkeilt und wird immer wieder wach gestoßen: bleibt jetzt liegen
				rb.freeze = true
		elif rb.linear_damp > 2.0:  # rutscht doch wieder ab
			rb.linear_damp = 0.0
			rb.angular_damp = e[2]


func _inside(at: Vector3) -> bool:
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = at
	pq.collision_mask = GROUND if total else 1
	return not get_world_3d().direct_space_state.intersect_point(pq, 1).is_empty()


func _physics_process(_dt: float) -> void:
	if Engine.get_physics_frames() % 4 != 0:
		return
	if total and _lit and Engine.get_physics_frames() % 48 == 0:
		_settle()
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
				p.body.collision_mask = (GROUND if total else 1) | 4 | LAYER


func _process(dt: float) -> void:
	if total:
		_process_total(dt)
		if not _lit:
			return
	else:
		_t += dt
	var budget := 14 if not total else 22  # nicht alle im selben Bild losreißen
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
	if _wait.is_empty() and _bangs.is_empty() and _late.is_empty() and _bits.is_empty() and _t > 16.0 and (not moving or _t > 30.0):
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
		p.org = pos
		p.delay = _t if total else 0.0
		_wait.append(p)
	if total:
		_wait.sort_custom(func(a: Piece, b: Piece) -> bool: return a.delay < b.delay)


## Brennende Trümmer mit Rauchfahne.
func _plan_trails(count: int) -> void:
	var from := _wait.filter(func(p: Piece) -> bool:
		var l := p.box.get_longest_axis_size()
		return l > 0.28 and l < 2.2 and p.dist < (9.0 if not total else 18.0))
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
func _blackout(pos: Vector3, reach: float = 16.0) -> void:
	for l in _lights:
		if not is_instance_valid(l):
			continue
		var d := l.global_position.distance_to(pos)
		if d > reach or randf() < smoothstep(0.7, 1.0, d / reach):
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
func _crater(pos: Vector3, big: float = 3.1) -> void:
	var low := Maps.floor_at(pos.x, pos.y, pos.z)
	if pos.y - low > 2.5 or total and absf(low - Maps.height_at(pos.x, pos.z)) > 0.6:  # auf der Brücke
		return
	var r := RandomNumberGenerator.new()
	var lift := lerpf(1.0, big / 3.1, 0.7)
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
			var y := f - low + 0.02 + wall * (0.46 + 0.35 * rough) * lift + 0.10 * no.get_noise_2d(x * 3.0 + 40.0, z * 3.0) * smoothstep(0.0, 0.3, k) * (1.0 - k) - 0.07 * smoothstep(0.9, 1.0, k)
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
	var slabs := roundi(6.5 * big)
	for i in slabs:
		var a := TAU * (i + r.randf_range(-0.35, 0.35)) / slabs
		var rad := big * r.randf_range(0.62, 0.98)
		var l := r.randf_range(0.45, 1.15) * lift
		var mi := YardKit.inst(n, _chunk_mesh(r, Vector3(l, l * r.randf_range(0.14, 0.26), l * r.randf_range(0.6, 1.0))), Transform3D.IDENTITY)
		var f := Maps.floor_at(pos.x + cos(a) * rad, low + 0.4, pos.z + sin(a) * rad)
		if absf(f - low) > 0.7:
			f = low
		mi.transform = Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, r.randf_range(0.25, 0.95)) * Basis(Vector3.UP, r.randf_range(-0.5, 0.5)), Vector3(cos(a) * rad, f - low + r.randf_range(0.12, 0.34) * lift, sin(a) * rad))
		mi.layers = 1 | 16
	n.scale = Vector3(0.3, 0.05, 0.3)
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.07)


## Ruß an Wänden und Regalen ringsum, im Dorf dazu Glassplitter.
func _soot(pos: Vector3, rays: int = 14, far: float = 9.0, left: int = 5) -> void:
	var space := get_world_3d().direct_space_state
	var turn := randf() * TAU
	for i in rays:
		var a := turn + TAU * i / float(rays)
		var from := pos + Vector3(0, 0.9, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0.12, sin(a)) * far, 1))
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.4:
			continue
		if Maps.current == Maps.VILLAGE:
			_glass(hit["position"], hit["normal"], (hit["position"] as Vector3).distance_to(pos))
		var at: Vector3 = hit["position"]
		var free := true
		for o: Array in _props:
			if (o[1] as AABB).grow(0.2).has_point(at):
				free = false  # fliegt gleich weg
		if total and Shatter.hit(at, _spot, 0.95) and at.y > Maps.floor_at(at.x, at.y, at.z) + 0.6:
			free = false  # bricht gleich weg
		if not free or left <= 0:
			continue
		left -= 1
		var up: Vector3 = hit["normal"]
		var d := Decal.new()
		d.texture_albedo = load("res://assets/t/yard/scorch.png")
		d.size = Vector3(1.0, 0.0, 1.0) * lerpf(6.0, 3.0, at.distance_to(pos) / far) + Vector3(0, 1.2, 0)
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
