class_name HallDetails
extends RefCounted
## Ausstattung der Lagerhalle: Rolltore, Laderampen mit Rampen, Förderbänder, Hubwagen, Folienwickel-Paletten,
## Gitterboxen, Säulen mit Anfahrschutz, Gangschilder, Warnstreifen, Wandpfeiler, Rohre, Hallenleuchten, Notausgänge.
## Wird von ArenaProps.build() aufgerufen; Hindernisse landen in ArenaProps._solids (Wegfindung) und blockers.

const PLAT_H := 1.15       ## Höhe der Laderampe
const PLAT_DEPTH := 4.6
const DOCK_X: Array[float] = [-42.0, -30.0, -18.0, -6.0, 6.0, 18.0, 30.0, 42.0]
const DOCK_RAMP_X: Array[float] = [-36.0, -12.0, 12.0, 36.0]
const GATE_X: Array[float] = [-36.0, -18.0, 0.0, 18.0, 36.0]
const COL_X := 29.6
const COL_Z: Array[float] = [-30.0, -20.0, 0.0, 20.0, 30.0]

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


# --- Material- und Hilfsfunktionen ---------------------------------------------------------------

static func _mat(key: String, builder: Callable) -> Material:
	var k := key + "#" + str(Settings.lvl("tex")) + "g" + str(Settings.lvl("gi"))
	if not _mats.has(k):
		_mats[k] = builder.call()
	return _mats[k]


static func steel(tint: Color = Color(0.6, 0.62, 0.66)) -> Material:
	return _mat("steel%s" % tint.to_html(), func(): return Mats.photo("metal", tint, 1.2, true, 0.8, 0.5, 0.6))


static func paint(c: Color, rough: float = 0.45, metal: float = 0.25) -> Material:
	return _mat("paint%s%s%s" % [c.to_html(), rough, metal], func(): return Mats.std(c, rough, metal))


static func hazard() -> Material:
	return _mat("hazard", func():
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/hazard.gdshader")
		return m)


static func concrete(tint: Color = Color(0.5, 0.5, 0.52)) -> Material:
	return _mat("concrete%s" % tint.to_html(), func(): return Mats.photo("concrete", tint, 0.55, true, 0.0, 0.95, 0.9))


static func rubber() -> Material:
	return paint(Color(0.03, 0.03, 0.035), 0.9, 0.0)


static func _inst(parent: Node3D, mesh: Mesh, pos: Vector3, yaw: float = 0.0, mat: Material = null,
		shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = yaw
	if mat != null:
		mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _box_inst(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0,
		shadow: bool = true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _inst(parent, bm, pos, yaw, mat, shadow)


## Quader mit Kollision (und Eintrag für die Wegfindung). pos = Mitte.
static func _collider(parent: Node3D, pos: Vector3, size: Vector3, yaw: float = 0.0, nav: bool = true) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)
	if nav:
		ArenaProps._solid(Vector3(pos.x, 0.0, pos.z), Vector2(size.x * 0.5, size.z * 0.5), yaw)


static func _label(parent: Node3D, text: String, pos: Vector3, yaw: float, size: int, col: Color = Color(0.96, 0.97, 0.98),
		outline: int = 6) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiKit.font(true)
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = outline
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.modulate = col
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	parent.add_child(l)
	return l


static func _mm(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D],
		colors: PackedColorArray = PackedColorArray(), shadow: bool = true, view_range: float = 0.0) -> void:
	HallBuilder._mm(parent, node_name, mesh, mat, xfs, colors, shadow, view_range)


# --- Gesamtaufbau ---------------------------------------------------------------------------------

static func build(root: Node3D, hx: float, hz: float, rows: Array, row_len: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var node := Node3D.new()
	node.name = "HallDetails"
	root.add_child(node)
	_wall_pilasters(node, hx, hz)
	_wall_pipes(node, hx, hz)
	_docks(node, hz)
	_gates(node, hz)
	_side_doors(node, hx)
	_columns(node, blockers)
	_aisle_signs(node, rows, row_len)
	_lamps(node, hx, hz)
	_ducts(node, hx, hz)
	_safety(node, hx, hz)
	var batch := PalletBatch.new()
	_staging(node, batch, hz, rng, blockers)
	_side_zones(node, batch, hx, rng, blockers)
	batch.flush(node)
	_floor_marks(node, hx, hz, rng)
	_floor_texts(node, rows, hz)


# --- Rolltor --------------------------------------------------------------------------------------

static func _door_shader_material() -> ShaderMaterial:
	return _mat("door", func():
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/roller_door.gdshader")
		return m) as ShaderMaterial


## Rolltor in der Hallenwand. base = Mitte der Unterkante an der Wandinnenfläche, yaw: +Z des Tors zeigt in die Halle.
static func _roller_door(parent: Node3D, base: Vector3, yaw: float, w: float, h: float, open: float, col: Color,
		trailer: bool, text: String, traffic: bool) -> void:
	var d := Node3D.new()
	d.position = base
	d.rotation.y = yaw
	parent.add_child(d)
	# Öffnung dahinter: dunkle Halle bzw. heller LKW-Innenraum
	var inner := Color(0.62, 0.64, 0.66) if trailer else Color(0.015, 0.016, 0.02)
	var opening := _box_inst(d, Vector3(0.0, h * 0.5, 0.03), Vector3(w, h, 0.06), paint(inner, 0.9, 0.0), 0.0, false)
	opening.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	# Torblatt
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	var door := _inst(d, qm, Vector3(0.0, h * 0.5, 0.075), 0.0, _door_shader_material(), false)
	door.set_instance_shader_parameter("open_amount", open)
	door.set_instance_shader_parameter("door_col", col)
	# Zarge, Kasten, Führungen
	var key := "doorframe_%s_%s" % [w, h]
	if not _meshes.has(key):
		var yel := MeshBuilder.new()
		var gry := MeshBuilder.new()
		for sx in [-1.0, 1.0]:
			yel.add_box(Vector3(sx * (w * 0.5 + 0.13), (h + 0.55) * 0.5, 0.12), Vector3(0.26, h + 0.55, 0.22))
			gry.add_box(Vector3(sx * (w * 0.5 - 0.02), (h) * 0.5, 0.1), Vector3(0.08, h, 0.12))
		gry.add_box(Vector3(0.0, h + 0.38, 0.22), Vector3(w + 0.8, 0.62, 0.46))
		yel.add_box(Vector3(0.0, h + 0.04, 0.12), Vector3(w + 0.6, 0.1, 0.2))
		var m := ArrayMesh.new()
		yel.commit(m, paint(Color(0.9, 0.62, 0.05), 0.5, 0.2))
		gry.commit(m, steel(Color(0.5, 0.52, 0.56)))
		_meshes[key] = m
	_inst(d, _meshes[key], Vector3.ZERO, 0.0, null, false)
	if text != "":
		var plate := _box_inst(d, Vector3(0.0, h + 1.15, 0.06), Vector3(2.4, 0.62, 0.08), paint(Color(0.05, 0.12, 0.3), 0.6, 0.0), 0.0, false)
		plate.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		_label(d, text, Vector3(0.0, h + 1.15, 0.11), 0.0, 120, Color(1, 1, 1), 5)
	if traffic:
		var tl := MeshBuilder.new()
		tl.add_box(Vector3(w * 0.5 + 0.6, h * 0.62, 0.1), Vector3(0.22, 0.55, 0.14))
		var tm := ArrayMesh.new()
		tl.commit(tm, rubber())
		_inst(d, tm, Vector3.ZERO, 0.0, null, false)
		var red := _box_inst(d, Vector3(w * 0.5 + 0.6, h * 0.62 + 0.14, 0.19), Vector3(0.14, 0.14, 0.03), Mats.glow(Color(1.0, 0.1, 0.05), 2.0), 0.0, false)
		var green := _box_inst(d, Vector3(w * 0.5 + 0.6, h * 0.62 - 0.14, 0.19), Vector3(0.14, 0.14, 0.03), Mats.glow(Color(0.1, 1.0, 0.25), 0.4), 0.0, false)
		red.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		green.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC


# --- Laderampen (Süden) ---------------------------------------------------------------------------

static func _docks(parent: Node3D, hz: float) -> void:
	var node := Node3D.new()
	node.name = "Docks"
	parent.add_child(node)
	var z_front := hz - PLAT_DEPTH
	var plat_len := 98.0
	# Rampenplattform
	_box_inst(node, Vector3(0.0, PLAT_H * 0.5, hz - PLAT_DEPTH * 0.5), Vector3(plat_len, PLAT_H, PLAT_DEPTH), concrete(Color(0.55, 0.55, 0.57)))
	_collider(node, Vector3(0.0, PLAT_H * 0.5, hz - PLAT_DEPTH * 0.5), Vector3(plat_len, PLAT_H, PLAT_DEPTH))
	# Kantenwinkel mit Warnstreifen an der Oberkante
	_box_inst(node, Vector3(0.0, PLAT_H + 0.006, z_front + 0.2), Vector3(plat_len, 0.012, 0.4), hazard(), 0.0, false)
	_box_inst(node, Vector3(0.0, PLAT_H - 0.07, z_front - 0.02), Vector3(plat_len, 0.14, 0.05), steel(Color(0.3, 0.32, 0.36)), 0.0, false)
	for bx in range(-46, 47, 6):
		_box_inst(node, Vector3(float(bx), 0.35, z_front - 0.1), Vector3(0.5, 0.5, 0.18), rubber(), 0.0, false)
	var trailer_pick := [false, true, false, false, true, false, true, false]
	var opens := [0.0, 0.62, 0.0, 0.85, 0.0, 0.4, 0.95, 0.0]
	var cols: Array[Color] = [Color(0.62, 0.64, 0.68), Color(0.7, 0.72, 0.74), Color(0.55, 0.6, 0.66), Color(0.64, 0.66, 0.7)]
	var i := 0
	for x in DOCK_X:
		_roller_door(node, Vector3(x, PLAT_H, hz - 0.02), PI, 3.2, 3.3, opens[i], cols[i % cols.size()],
			trailer_pick[i], "RAMPE %d" % (i + 1), true)
		# Überladebrücke und Anfahrpuffer
		_box_inst(node, Vector3(x, PLAT_H + 0.025, hz - 1.15), Vector3(2.5, 0.05, 1.9), paint(Color(0.82, 0.62, 0.06), 0.55, 0.3), 0.0, false)
		for sx in [-1.0, 1.0]:
			_box_inst(node, Vector3(x + sx * 2.1, PLAT_H + 0.8, hz - 0.2), Vector3(0.34, 0.6, 0.3), rubber(), 0.0, false)
			_box_inst(node, Vector3(x + sx * 2.1, PLAT_H + 0.4, z_front + 0.9), Vector3(0.18, 0.8, 0.18), hazard(), 0.0, false)
		i += 1
	# Auffahrrampen für Wagen (Tempo ist Pflicht, sonst bleibt man hängen)
	for rx in DOCK_RAMP_X:
		ArenaProps._ramp(node, Vector3(rx, 0.0, z_front - 2.5), 0.0, 3.6, 5.0, PLAT_H)
		ArenaProps._solid(Vector3(rx, 0.0, z_front - 2.5), Vector2(1.8, 2.5))
		# Seitenwangen als Geländer
		for sx in [-1.0, 1.0]:
			_box_inst(node, Vector3(rx + sx * 1.9, 0.14, z_front - 2.5), Vector3(0.1, 0.28, 5.0), hazard(), 0.0, false)


# --- Wareneingang (Norden): große Rolltore am Boden ---------------------------------------------------

static func _gates(parent: Node3D, hz: float) -> void:
	var node := Node3D.new()
	node.name = "Gates"
	parent.add_child(node)
	var opens := [0.0, 0.3, 0.0, 0.6, 0.0]
	var cols: Array[Color] = [Color(0.3, 0.45, 0.62), Color(0.3, 0.45, 0.62), Color(0.62, 0.64, 0.68), Color(0.3, 0.45, 0.62), Color(0.62, 0.64, 0.68)]
	var i := 0
	for x in GATE_X:
		_roller_door(node, Vector3(x, 0.0, -hz + 0.02), 0.0, 5.2, 4.6, opens[i], cols[i], false, "TOR A%d" % (i + 1), true)
		# Anfahrschutz-Poller links und rechts
		for sx in [-1.0, 1.0]:
			var pos := Vector3(x + sx * 3.4, 0.0, -hz + 1.4)
			_bollard(node, pos)
		i += 1


static func _bollard(parent: Node3D, pos: Vector3) -> void:
	if not _meshes.has("bollard"):
		var cm := CylinderMesh.new()
		cm.top_radius = 0.11
		cm.bottom_radius = 0.11
		cm.height = 1.15
		cm.radial_segments = 12
		cm.rings = 1
		_meshes["bollard"] = cm
	var mi := _inst(parent, _meshes["bollard"], pos + Vector3(0.0, 0.575, 0.0), 0.0, hazard())
	mi.set_meta("bollard", true)
	_collider(parent, pos + Vector3(0.0, 0.575, 0.0), Vector3(0.26, 1.15, 0.26))


# --- Seitentore (Osten/Westen) und Förderband-Durchreichen -------------------------------------------------

static func _side_doors(parent: Node3D, hx: float) -> void:
	var node := Node3D.new()
	node.name = "SideDoors"
	parent.add_child(node)
	var opens := [0.0, 0.45, 0.0, 0.0]
	var n := 0
	for sx in [-1.0, 1.0]:
		var yaw := PI * 0.5 if sx < 0.0 else -PI * 0.5
		for z in [-33.0, 33.0]:
			_roller_door(node, Vector3(sx * (hx - 0.02), 0.0, z), yaw, 4.6, 4.2, opens[n % opens.size()],
				Color(0.62, 0.64, 0.68), false, "TOR %s%d" % ["W" if sx < 0.0 else "O", 1 if z < 0.0 else 2], true)
			n += 1


# --- Wandpfeiler, Rohre ------------------------------------------------------------------------------------

static func _beam_mesh(height: float, flange: float, web: float, depth: float) -> ArrayMesh:
	var key := "beam_%s_%s_%s_%s" % [height, flange, web, depth]
	if not _meshes.has(key):
		var b := MeshBuilder.new()
		for s in [-1.0, 1.0]:
			b.add_box(Vector3(0.0, height * 0.5, s * (depth * 0.5 - 0.02)), Vector3(flange, height, 0.04))
		b.add_box(Vector3(0.0, height * 0.5, 0.0), Vector3(web, height, depth))
		var m := ArrayMesh.new()
		b.commit(m, steel(Color(0.45, 0.5, 0.58)))
		_meshes[key] = m
	return _meshes[key]


static func _wall_pilasters(parent: Node3D, hx: float, hz: float) -> void:
	var xfs: Array[Transform3D] = []
	var guards: Array[Transform3D] = []
	var plates: Array[Transform3D] = []
	var north_mid: Array[float] = [-54.0, -27.0, -9.0, 9.0, 27.0, 54.0]
	var south_mid: Array[float] = [-48.0, -36.0, -24.0, -12.0, 0.0, 12.0, 24.0, 36.0, 48.0]
	for x in north_mid:
		_pilaster(xfs, guards, plates, Vector3(x, 0.0, -hz + 0.22), 0.0)
	for x in south_mid:
		_pilaster(xfs, guards, plates, Vector3(x, 0.0, hz - 0.22), PI)
	var side_z: Array[float] = [-42.0, -21.0, -9.0, 9.0, 21.0, 42.0]
	for z in side_z:
		_pilaster(xfs, guards, plates, Vector3(-hx + 0.22, 0.0, z), PI * 0.5)
		_pilaster(xfs, guards, plates, Vector3(hx - 0.22, 0.0, z), -PI * 0.5)
	_mm(parent, "Pilasters", _beam_mesh(14.2, 0.34, 0.03, 0.4), steel(Color(0.45, 0.5, 0.58)), xfs, PackedColorArray(), false, 260.0)
	var gm := BoxMesh.new()
	_mm(parent, "PilasterGuards", gm, hazard(), guards, PackedColorArray(), false, 120.0)


static func _pilaster(xfs: Array[Transform3D], guards: Array[Transform3D], _plates: Array[Transform3D], pos: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	xfs.append(Transform3D(b, pos))
	guards.append(Transform3D(b * Basis.from_scale(Vector3(0.62, 0.9, 0.5)), pos + b * Vector3(0.0, 0.45, 0.04)))


static func _wall_pipes(parent: Node3D, hx: float, hz: float) -> void:
	var red := MeshBuilder.new()
	var blue := MeshBuilder.new()
	var grey := MeshBuilder.new()
	var brackets := MeshBuilder.new()
	# lange Rohre an den vier Wänden (Brandschutz rot, Druckluft blau, Kabeltrasse grau)
	var runs: Array = [
		[Vector3(-hx + 0.4, 0, -hz + 0.5), Vector3(hx - 0.4, 0, -hz + 0.5), Vector3(0, 0, 1)],
		[Vector3(-hx + 0.4, 0, hz - 0.5), Vector3(hx - 0.4, 0, hz - 0.5), Vector3(0, 0, -1)],
		[Vector3(-hx + 0.5, 0, -hz + 0.4), Vector3(-hx + 0.5, 0, hz - 0.4), Vector3(1, 0, 0)],
		[Vector3(hx - 0.5, 0, -hz + 0.4), Vector3(hx - 0.5, 0, hz - 0.4), Vector3(-1, 0, 0)],
	]
	for r in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var inward: Vector3 = r[2]
		red.add_tube(a + Vector3(0, 8.6, 0), b + Vector3(0, 8.6, 0), 0.1, 0.1, 10)
		blue.add_tube(a + Vector3(0, 9.3, 0) + inward * 0.12, b + Vector3(0, 9.3, 0) + inward * 0.12, 0.075, 0.075, 10)
		var span_x := absf(b.x - a.x)
		var span_z := absf(b.z - a.z)
		grey.add_box((a + b) * 0.5 + Vector3(0, 10.0, 0) + inward * 0.1,
			Vector3(span_x + 0.1 if span_x > 0.1 else 0.4, 0.16, span_z + 0.1 if span_z > 0.1 else 0.4))
		var steps := int((a.distance_to(b)) / 6.0)
		for k in steps + 1:
			var p := a.lerp(b, float(k) / float(maxi(steps, 1)))
			brackets.add_box(p + Vector3(0, 9.3, 0) + inward * 0.04, Vector3(0.1, 1.8, 0.1))
	var m := ArrayMesh.new()
	red.commit(m, paint(Color(0.72, 0.08, 0.06), 0.4, 0.3))
	blue.commit(m, paint(Color(0.08, 0.28, 0.7), 0.4, 0.3))
	grey.commit(m, steel(Color(0.5, 0.52, 0.55)))
	brackets.commit(m, steel(Color(0.3, 0.32, 0.36)))
	var mi := _inst(parent, m, Vector3.ZERO, 0.0, null, false)
	mi.name = "WallPipes"
	mi.visibility_range_end = 220.0


# --- Säulen mit Anfahrschutz ---------------------------------------------------------------------------------

static func _columns(parent: Node3D, blockers: Array[Vector3]) -> void:
	var node := Node3D.new()
	node.name = "Columns"
	parent.add_child(node)
	if not _meshes.has("guard"):
		var yel := MeshBuilder.new()
		var haz := MeshBuilder.new()
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				haz.add_box(Vector3(sx * 0.62, 0.42, sz * 0.62), Vector3(0.16, 0.84, 0.16))
		for hgt in [0.3, 0.66]:
			yel.add_tube(Vector3(-0.62, hgt, -0.62), Vector3(0.62, hgt, -0.62), 0.04, 0.04, 6)
			yel.add_tube(Vector3(-0.62, hgt, 0.62), Vector3(0.62, hgt, 0.62), 0.04, 0.04, 6)
			yel.add_tube(Vector3(-0.62, hgt, -0.62), Vector3(-0.62, hgt, 0.62), 0.04, 0.04, 6)
			yel.add_tube(Vector3(0.62, hgt, -0.62), Vector3(0.62, hgt, 0.62), 0.04, 0.04, 6)
		var gm := ArrayMesh.new()
		haz.commit(gm, hazard())
		yel.commit(gm, paint(Color(0.9, 0.62, 0.05), 0.45, 0.3))
		_meshes["guard"] = gm
	var beam := _beam_mesh(14.2, 0.42, 0.03, 0.42)
	for sx in [-1.0, 1.0]:
		for z in COL_Z:
			var pos := Vector3(sx * COL_X, 0.0, z)
			_inst(node, beam, pos, 0.0, null, true)
			_inst(node, _meshes["guard"], pos, 0.0, null, true)
			_collider(node, pos + Vector3(0.0, 0.45, 0.0), Vector3(1.4, 0.9, 1.4))
			blockers.append(Vector3(pos.x, pos.z, 2.0))
			# Feuerlöscher an der Säule
			if absf(z) < 25.0 and absf(z) > 1.0:
				_extinguisher(node, pos + Vector3(-sx * 0.0, 0.0, 0.0) + Vector3(0.0, 0.0, 0.28), 0.0)


static func _extinguisher(parent: Node3D, pos: Vector3, yaw: float) -> void:
	if not _meshes.has("ext"):
		var red := MeshBuilder.new()
		var blk := MeshBuilder.new()
		red.add_tube(Vector3(0, 1.0, 0), Vector3(0, 1.5, 0), 0.085, 0.085, 10, true)
		blk.add_tube(Vector3(0, 1.5, 0), Vector3(0, 1.58, 0), 0.03, 0.03, 8, true)
		blk.add_tube(Vector3(0.0, 1.45, 0.03), Vector3(0.0, 1.28, 0.1), 0.012, 0.012, 5)
		var sign := MeshBuilder.new()
		sign.add_box(Vector3(0, 1.95, 0), Vector3(0.36, 0.36, 0.02))
		var m := ArrayMesh.new()
		red.commit(m, paint(Color(0.8, 0.06, 0.04), 0.35, 0.4))
		blk.commit(m, rubber())
		sign.commit(m, Mats.glow(Color(0.85, 0.08, 0.05), 0.5))
		_meshes["ext"] = m
	_inst(parent, _meshes["ext"], pos, yaw, null, false)


# --- Gangschilder ----------------------------------------------------------------------------------------------

static func _aisle_signs(parent: Node3D, rows: Array, row_len: float) -> void:
	var node := Node3D.new()
	node.name = "AisleSigns"
	parent.add_child(node)
	var bays := int(floor(row_len / HallBuilder.BAY_LEN))
	var z_end := float(bays) * HallBuilder.BAY_LEN * 0.5 + 1.0
	var sorted_rows: Array = rows.duplicate()
	sorted_rows.sort()
	var plate_mat := paint(Color(0.04, 0.16, 0.42), 0.6, 0.0)
	var aisle := 0
	for ri in sorted_rows.size() - 1:
		var a: float = sorted_rows[ri]
		var b: float = sorted_rows[ri + 1]
		if b - a > 8.0:
			continue
		aisle += 1
		var cx := (a + b) * 0.5
		for s in [-1.0, 1.0]:
			var z: float = s * z_end
			var yaw := 0.0 if s > 0.0 else PI  # Schild zeigt zur Querstraße
			var board := MeshBuilder.new()
			board.add_box(Vector3(0.0, 0.0, 0.0), Vector3(2.1, 1.1, 0.07))
			board.add_box(Vector3(-0.85, 3.0, 0.0), Vector3(0.025, 5.6, 0.025))
			board.add_box(Vector3(0.85, 3.0, 0.0), Vector3(0.025, 5.6, 0.025))
			var m := ArrayMesh.new()
			board.commit(m, plate_mat)
			var pos := Vector3(cx, 7.2, z)
			var mi := _inst(node, m, pos, yaw, null, false)
			mi.visibility_range_end = 150.0
			var fwd := Vector3(0.0, 0.0, 1.0 if s > 0.0 else -1.0)
			_label(node, str(aisle), pos + fwd * 0.045 + Vector3(0.0, 0.05, 0.0), yaw, 190, Color(1, 1, 1), 6)
	# Regalbeschriftung an den Zeilenenden
	var ri2 := 0
	for cx in sorted_rows:
		ri2 += 1
		for s in [-1.0, 1.0]:
			var z: float = s * (z_end - 0.4)
			var yaw := 0.0 if s > 0.0 else PI
			var fwd := Vector3(0.0, 0.0, 1.0 if s > 0.0 else -1.0)
			var plate := _box_inst(node, Vector3(cx, 2.2, z), Vector3(1.0, 0.5, 0.04), paint(Color(0.95, 0.95, 0.9), 0.7, 0.0), 0.0, false)
			plate.visibility_range_end = 90.0
			var l := _label(node, "R-%02d" % ri2, Vector3(cx, 2.2, z) + fwd * 0.025, yaw, 80, Color(0.05, 0.08, 0.15), 0)
			l.visibility_range_end = 90.0


# --- Hallenleuchten, Lüftungsrohre -----------------------------------------------------------------------------

static func _lamps(parent: Node3D, hx: float, hz: float) -> void:
	var shade := MeshBuilder.new()
	var glow := MeshBuilder.new()
	shade.add_tube(Vector3(0, 0.55, 0), Vector3(0, 0.08, 0), 0.12, 0.62, 16, false)
	shade.add_tube(Vector3(0, 1.4, 0), Vector3(0, 0.55, 0), 0.02, 0.02, 4)
	glow.add_tube(Vector3(0, 0.07, 0), Vector3(0, 0.05, 0), 0.52, 0.52, 16, true)
	var m := ArrayMesh.new()
	shade.commit(m, steel(Color(0.34, 0.37, 0.42)))
	glow.commit(m, Mats.glow(Color(1.0, 0.95, 0.85), 3.0))
	var xfs: Array[Transform3D] = []
	for x in [-72.0, -56.0, -42.0, -28.0, -14.0, 0.0, 14.0, 28.0, 42.0, 56.0, 72.0]:
		for z in [-40.0, -26.0, -13.0, 0.0, 13.0, 26.0, 38.0]:
			if absf(x) > hx - 4.0 or absf(z) > hz - 3.0:
				continue
			# über den Regalen wären sie verdeckt: dort nur jede zweite Lampe
			if absf(x) > 31.0 and absf(x) < 60.0 and (int(absf(x)) + int(absf(z))) % 2 == 0:
				continue
			xfs.append(Transform3D(Basis.IDENTITY, Vector3(x, 12.6, z)))
	_mm(parent, "Lamps", m, null, xfs, PackedColorArray(), false, 200.0)


static func _ducts(parent: Node3D, hx: float, hz: float) -> void:
	var duct := MeshBuilder.new()
	var hang := MeshBuilder.new()
	for z in [-24.0, 24.0]:
		duct.add_tube(Vector3(-hx + 3.0, 11.6, z), Vector3(hx - 3.0, 11.6, z), 0.55, 0.55, 14)
		var x := -hx + 4.0
		while x < hx - 3.0:
			hang.add_box(Vector3(x, 12.9, z), Vector3(0.06, 2.5, 0.06))
			hang.add_box(Vector3(x, 11.0, z), Vector3(0.1, 0.06, 1.2))
			x += 11.25
	var m := ArrayMesh.new()
	duct.commit(m, steel(Color(0.72, 0.74, 0.78)))
	hang.commit(m, steel(Color(0.3, 0.32, 0.36)))
	_inst(parent, m, Vector3.ZERO, 0.0, null, true).name = "Ducts"


# --- Notausgänge ---------------------------------------------------------------------------------------------------

static func _safety(parent: Node3D, hx: float, hz: float) -> void:
	var spots: Array = [
		[Vector3(-hx + 0.5, 3.4, -24.0), PI * 0.5], [Vector3(hx - 0.5, 3.4, 24.0), -PI * 0.5],
		[Vector3(-24.0, 3.4, -hz + 0.5), 0.0], [Vector3(24.0, 3.4, hz - 0.5), PI],
		[Vector3(-hx + 0.5, 3.4, 22.0), PI * 0.5], [Vector3(hx - 0.5, 3.4, -22.0), -PI * 0.5],
	]
	var plate := MeshBuilder.new()
	plate.add_box(Vector3.ZERO, Vector3(1.7, 0.46, 0.05))
	var m := ArrayMesh.new()
	plate.commit(m, Mats.glow(Color(0.05, 0.62, 0.25), 1.6))
	for s in spots:
		var p: Vector3 = s[0]
		var yaw: float = s[1]
		var mi := _inst(parent, m, p, yaw, null, false)
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		_label(parent, "NOTAUSGANG", p + fwd * 0.03, yaw, 50, Color(1, 1, 1), 0)
		var cab_pos := p + fwd * 0.2 + Vector3(0.0, -2.0, 0.0)
		_extinguisher(parent, Vector3(cab_pos.x, 0.0, cab_pos.z) + Vector3(sin(yaw + PI * 0.5), 0.0, cos(yaw + PI * 0.5)) * 1.8, yaw)


# --- Staging: Folienpaletten, Gitterboxen, Hubwagen vor den Rampen --------------------------------------------------

## Sammelt Paletten, Kartons und Folien und baut daraus MultiMeshes.
class PalletBatch:
	var pallets: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var box_cols := PackedColorArray()
	var wraps: Array[Transform3D] = []
	var wrap_cols := PackedColorArray()
	var crates: Array[Transform3D] = []
	var crate_cols := PackedColorArray()
	var carton: Array[Color] = [Color(0.64, 0.47, 0.31), Color(0.58, 0.42, 0.27), Color(0.7, 0.53, 0.35),
		Color(0.52, 0.38, 0.25), Color(0.74, 0.6, 0.42)]

	func add_pallet(pos: Vector3, yaw: float, layers: int, rng: RandomNumberGenerator, wrap_col: Color = Color(0, 0, 0, 0)) -> float:
		var basis := Basis(Vector3.UP, yaw)
		pallets.append(Transform3D(basis, pos))
		var top := 0.14
		for l in layers:
			var h := rng.randf_range(0.36, 0.56)
			var c: Color = carton[rng.randi() % carton.size()].lightened(rng.randf_range(-0.05, 0.08))
			boxes.append(Transform3D(basis * Basis.from_scale(Vector3(0.76, h, 1.12)), pos + basis * Vector3(0.0, top + h * 0.5, 0.0)))
			box_cols.push_back(c)
			top += h
		if wrap_col.a > 0.0:
			var hh := top - 0.02
			wraps.append(Transform3D(basis * Basis.from_scale(Vector3(0.805, hh, 1.165)), pos + basis * Vector3(0.0, 0.06 + hh * 0.5, 0.0)))
			wrap_cols.push_back(wrap_col)
		return top

	func flush(parent: Node3D) -> void:
		var node := Node3D.new()
		node.name = "StagingGoods"
		parent.add_child(node)
		HallBuilder._mm(node, "Pallets", HallBuilder.get_pallet_mesh(), Mats.photo("wood", Color(1.5, 1.38, 1.25), 1.0, false, 0.0, 1.0, 0.9), pallets, PackedColorArray(), true, 120.0)
		HallBuilder._mm(node, "Boxes", BoxMesh.new(), HallBuilder.make_carton_material(), boxes, box_cols, true, 120.0)
		var film := ShaderMaterial.new()
		film.shader = load("res://shaders/stretch_film.gdshader")
		HallBuilder._mm(node, "Wrap", BoxMesh.new(), film, wraps, wrap_cols, false, 90.0)
		var crate_mat := StandardMaterial3D.new()
		crate_mat.vertex_color_use_as_albedo = true
		crate_mat.roughness = 0.55
		HallBuilder._mm(node, "Crates", HallDetails._crate_mesh(), crate_mat, crates, crate_cols, true, 100.0)


## Euro-Kunststoffkiste 0,6 x 0,4 x 0,4 m, oben offen, mit Griffmulden und Rippen.
static func _crate_mesh() -> ArrayMesh:
	if _meshes.has("crate"):
		return _meshes["crate"]
	var b := MeshBuilder.new()
	var w := 0.6
	var d := 0.4
	var h := 0.4
	var t := 0.022
	b.add_box(Vector3(0.0, t * 0.5, 0.0), Vector3(w, t, d))
	for sz in [-1.0, 1.0]:
		b.add_box(Vector3(0.0, h * 0.5, sz * (d * 0.5 - t * 0.5)), Vector3(w, h, t))
	for sx in [-1.0, 1.0]:
		b.add_box(Vector3(sx * (w * 0.5 - t * 0.5), h * 0.5, 0.0), Vector3(t, h, d - t * 2.0))
	# umlaufender Rand und Stapelrippen
	b.add_box(Vector3(0.0, h - 0.012, d * 0.5 - 0.004), Vector3(w + 0.012, 0.024, 0.016))
	b.add_box(Vector3(0.0, h - 0.012, -d * 0.5 + 0.004), Vector3(w + 0.012, 0.024, 0.016))
	for sx in [-1.0, 1.0]:
		b.add_box(Vector3(sx * (w * 0.5 - 0.004), h - 0.012, 0.0), Vector3(0.016, 0.024, d + 0.012))
	for k in 3:
		for sz in [-1.0, 1.0]:
			b.add_box(Vector3((float(k) - 1.0) * 0.18, h * 0.5, sz * (d * 0.5 + 0.002)), Vector3(0.03, h - 0.06, 0.008))
	var m := b.build()
	_meshes["crate"] = m
	return m


static func _crate_stack(parent: Node3D, batch: PalletBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var basis := Basis(Vector3.UP, yaw)
	batch.pallets.append(Transform3D(basis, pos))
	var cols: Array[Color] = [Color(0.1, 0.28, 0.75), Color(0.75, 0.12, 0.1), Color(0.14, 0.14, 0.15),
		Color(0.9, 0.62, 0.08), Color(0.12, 0.5, 0.25), Color(0.55, 0.57, 0.6)]
	var col: Color = cols[rng.randi() % cols.size()]
	var levels := rng.randi_range(3, 6)
	for k in levels:
		var jitter := Vector3(rng.randf_range(-0.012, 0.012), 0.0, rng.randf_range(-0.012, 0.012))
		var rot := Basis(Vector3.UP, yaw + (PI * 0.5 if k % 2 == 1 and false else 0.0))
		batch.crates.append(Transform3D(rot, pos + jitter + Vector3(0.0, 0.14 + 0.4 * float(k), 0.0)))
		batch.crate_cols.push_back(col.lightened(rng.randf_range(-0.04, 0.04)))
	var top := 0.14 + 0.4 * float(levels)
	_collider(parent, pos + Vector3(0.0, top * 0.5, 0.0), Vector3(0.84, top, 1.24), yaw)
	blockers.append(Vector3(pos.x, pos.z, 1.3))


## Aufgemalter Text (Kreidespray/Lack) flach auf dem Boden; yaw 0 = von +Z aus lesbar.
static func _floor_text(parent: Node3D, text: String, pos: Vector3, yaw: float, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UiKit.font(true)
	l.font_size = size
	l.pixel_size = 0.0065
	l.modulate = col
	l.shaded = true
	l.double_sided = false
	l.outline_size = 0
	l.rotation = Vector3(-PI * 0.5, yaw, 0.0)
	l.position = Vector3(pos.x, 0.013, pos.z)
	l.visibility_range_end = 70.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)


static func _floor_texts(parent: Node3D, rows: Array, hz: float) -> void:
	var node := Node3D.new()
	node.name = "FloorText"
	parent.add_child(node)
	var sorted_rows: Array = rows.duplicate()
	sorted_rows.sort()
	var white := Color(0.9, 0.9, 0.86, 0.8)
	var aisle := 0
	for ri in sorted_rows.size() - 1:
		var a: float = sorted_rows[ri]
		var b: float = sorted_rows[ri + 1]
		if b - a > 8.0:
			continue
		aisle += 1
		var cx := (a + b) * 0.5
		_floor_text(node, "GANG %d" % aisle, Vector3(cx, 0.0, 37.4), 0.0, 90, white)
		_floor_text(node, "GANG %d" % aisle, Vector3(cx, 0.0, -37.4), PI, 90, white)
	for gx in GATE_X:
		_floor_text(node, "TOR FREIHALTEN", Vector3(gx, 0.0, -hz + 6.8), 0.0, 90, Color(0.95, 0.72, 0.05, 0.85))
	for dx in DOCK_X:
		_floor_text(node, "RAMPE", Vector3(dx, 0.0, hz - PLAT_DEPTH - 8.4), PI, 80, Color(0.9, 0.9, 0.86, 0.7))


static func _wrap_color(rng: RandomNumberGenerator) -> Color:
	var r := rng.randf()
	if r < 0.55:
		return Color(0.92, 0.96, 1.0, 1.0)   # klar
	if r < 0.8:
		return Color(0.15, 0.3, 0.85, 1.0)   # blau
	return Color(0.05, 0.05, 0.06, 1.0)      # schwarz


static func _wrapped_stack(parent: Node3D, batch: PalletBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var top := batch.add_pallet(pos, yaw, rng.randi_range(2, 4), rng, _wrap_color(rng))
	_collider(parent, pos + Vector3(0.0, top * 0.5, 0.0), Vector3(0.86, top, 1.26), yaw)
	blockers.append(Vector3(pos.x, pos.z, 1.3))


static func _cage_mesh() -> ArrayMesh:
	if _meshes.has("cage"):
		return _meshes["cage"]
	var frame := MeshBuilder.new()
	var wire := MeshBuilder.new()
	var w := 1.25
	var d := 0.85
	var h := 0.95
	var y0 := 0.15
	# Rahmen und Füße
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			frame.add_box(Vector3(sx * w * 0.5, y0 + h * 0.5, sz * d * 0.5), Vector3(0.04, h, 0.04))
			frame.add_box(Vector3(sx * w * 0.5, y0 * 0.5, sz * d * 0.5), Vector3(0.05, y0, 0.05))
	for y in [y0, y0 + h]:
		frame.add_box(Vector3(0, y, d * 0.5), Vector3(w, 0.04, 0.04))
		frame.add_box(Vector3(0, y, -d * 0.5), Vector3(w, 0.04, 0.04))
		frame.add_box(Vector3(w * 0.5, y, 0), Vector3(0.04, 0.04, d))
		frame.add_box(Vector3(-w * 0.5, y, 0), Vector3(0.04, 0.04, d))
	# Gitterdraht auf den vier Seitenflächen und dem Boden
	var step := 0.1
	var x := -w * 0.5 + step
	while x < w * 0.5 - 0.02:
		for sz in [-1.0, 1.0]:
			wire.add_tube(Vector3(x, y0, sz * d * 0.5), Vector3(x, y0 + h, sz * d * 0.5), 0.007, 0.007, 4)
		wire.add_tube(Vector3(x, y0 + 0.02, -d * 0.5), Vector3(x, y0 + 0.02, d * 0.5), 0.007, 0.007, 4)
		x += step
	var z := -d * 0.5 + step
	while z < d * 0.5 - 0.02:
		for sx in [-1.0, 1.0]:
			wire.add_tube(Vector3(sx * w * 0.5, y0, z), Vector3(sx * w * 0.5, y0 + h, z), 0.007, 0.007, 4)
		wire.add_tube(Vector3(-w * 0.5, y0 + 0.02, z), Vector3(w * 0.5, y0 + 0.02, z), 0.007, 0.007, 4)
		z += step
	var y := y0 + step
	while y < y0 + h - 0.02:
		for sz in [-1.0, 1.0]:
			wire.add_tube(Vector3(-w * 0.5, y, sz * d * 0.5), Vector3(w * 0.5, y, sz * d * 0.5), 0.007, 0.007, 4)
		for sx in [-1.0, 1.0]:
			wire.add_tube(Vector3(sx * w * 0.5, y, -d * 0.5), Vector3(sx * w * 0.5, y, d * 0.5), 0.007, 0.007, 4)
		y += step
	var m := ArrayMesh.new()
	frame.commit(m, steel(Color(0.78, 0.8, 0.84)))
	wire.commit(m, steel(Color(0.85, 0.87, 0.9)))
	_meshes["cage"] = m
	return m


static func _wire_cage(parent: Node3D, batch: PalletBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3], filled: bool, levels: int = 1) -> void:
	for lv in levels:
		var p := pos + Vector3(0.0, float(lv) * 1.1, 0.0)
		_inst(parent, _cage_mesh(), p, yaw, null, true)
		if filled:
			var b := Basis(Vector3.UP, yaw)
			var n := rng.randi_range(2, 4)
			for k in n:
				var sz := Vector3(rng.randf_range(0.35, 0.55), rng.randf_range(0.28, 0.42), rng.randf_range(0.3, 0.5))
				var off := Vector3(rng.randf_range(-0.35, 0.35), 0.17 + sz.y * 0.5 + float(k % 2) * 0.0, rng.randf_range(-0.2, 0.2))
				batch.boxes.append(Transform3D(b * Basis.from_scale(sz), p + b * off))
				batch.box_cols.push_back(batch.carton[rng.randi() % batch.carton.size()])
	var sz2 := Vector3(1.3, 0.15 + 0.95 + float(levels - 1) * 1.1, 0.9)
	_collider(parent, pos + Vector3(0.0, sz2.y * 0.5, 0.0), sz2, yaw)
	blockers.append(Vector3(pos.x, pos.z, 1.4))


static func _jack_mesh() -> ArrayMesh:
	if _meshes.has("jack"):
		return _meshes["jack"]
	var red := MeshBuilder.new()
	var steel_b := MeshBuilder.new()
	var blk := MeshBuilder.new()
	# Vorne (-Z) die Gabeln, hinten (+Z) Deichsel und Griff
	for sx in [-1.0, 1.0]:
		steel_b.add_box(Vector3(sx * 0.27, 0.06, -0.62), Vector3(0.16, 0.06, 1.15))
		steel_b.add_box(Vector3(sx * 0.27, 0.075, -1.2), Vector3(0.14, 0.045, 0.1))
		blk.add_box(Vector3(sx * 0.27, 0.035, -1.08), Vector3(0.1, 0.06, 0.1))
	red.add_box(Vector3(0.0, 0.2, 0.02), Vector3(0.7, 0.2, 0.2))
	red.add_box(Vector3(0.0, 0.34, 0.05), Vector3(0.3, 0.14, 0.2))
	red.add_tube(Vector3(0.0, 0.34, 0.1), Vector3(0.0, 1.0, 0.82), 0.024, 0.024, 6)
	red.add_tube(Vector3(-0.2, 1.0, 0.82), Vector3(0.2, 1.0, 0.82), 0.02, 0.02, 6)
	blk.add_tube(Vector3(-0.27, 1.0, 0.82), Vector3(-0.14, 1.0, 0.82), 0.032, 0.032, 8)
	blk.add_tube(Vector3(0.14, 1.0, 0.82), Vector3(0.27, 1.0, 0.82), 0.032, 0.032, 8)
	for sx in [-1.0, 1.0]:
		blk.add_tube(Vector3(sx * 0.13, 0.1, 0.0), Vector3(sx * 0.13 + sx * 0.06, 0.1, 0.0), 0.1, 0.1, 10, true)
	var m := ArrayMesh.new()
	red.commit(m, paint(Color(0.78, 0.08, 0.06), 0.4, 0.3))
	steel_b.commit(m, steel(Color(0.55, 0.57, 0.6)))
	blk.commit(m, rubber())
	_meshes["jack"] = m
	return m


static func _pallet_jack(parent: Node3D, batch: PalletBatch, pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		loaded: bool, blockers: Array[Vector3]) -> void:
	_inst(parent, _jack_mesh(), pos, yaw, null, true)
	var b := Basis(Vector3.UP, yaw)
	if loaded:
		var top := batch.add_pallet(pos + b * Vector3(0.0, 0.09, -0.62), yaw, rng.randi_range(1, 3), rng, _wrap_color(rng) if rng.randf() < 0.5 else Color(0, 0, 0, 0))
		_collider(parent, pos + b * Vector3(0.0, (top + 0.09) * 0.5, -0.62), Vector3(0.86, top + 0.09, 1.26), yaw)
		blockers.append(Vector3(pos.x, pos.z, 1.6))
	else:
		_collider(parent, pos + b * Vector3(0.0, 0.25, -0.35), Vector3(0.7, 0.5, 1.9), yaw)
		blockers.append(Vector3(pos.x, pos.z, 1.2))


static func _staging(parent: Node3D, batch: PalletBatch, hz: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var node := Node3D.new()
	node.name = "Staging"
	parent.add_child(node)
	var z_front := hz - PLAT_DEPTH
	# vor den Laderampen (Süden): Folienpaletten, Gitterboxen, Hubwagen
	var x := -46.0
	while x <= 46.0:
		var near_ramp := false
		for rx in DOCK_RAMP_X:
			if absf(x - rx) < 3.6:
				near_ramp = true
		if not near_ramp and absf(x) > 9.0 and rng.randf() > 0.3:
			var r := rng.randf()
			var z := z_front - 4.6 + rng.randf_range(-0.4, 0.4)
			if r < 0.45:
				_wrapped_stack(node, batch, Vector3(x, 0.0, z), rng.randf_range(-0.15, 0.15), rng, blockers)
				if rng.randf() < 0.6:
					_wrapped_stack(node, batch, Vector3(x + 1.1, 0.0, z + rng.randf_range(-0.2, 0.2)), rng.randf_range(-0.15, 0.15), rng, blockers)
			elif r < 0.7:
				_wire_cage(node, batch, Vector3(x, 0.0, z), rng.randf_range(-0.2, 0.2), rng, blockers, rng.randf() < 0.6, 2 if rng.randf() < 0.4 else 1)
			elif r < 0.78:
				_crate_stack(node, batch, Vector3(x, 0.0, z), rng.randf_range(-0.2, 0.2), rng, blockers)
			elif r < 0.9:
				_pallet_jack(node, batch, Vector3(x, 0.0, z), rng.randf_range(-PI, PI), rng, rng.randf() < 0.5, blockers)
		x += 4.4
	# Ware direkt auf der Rampe an den Toren
	for dx in DOCK_X:
		if rng.randf() < 0.55:
			var top := batch.add_pallet(Vector3(dx + rng.randf_range(-0.6, 0.6), PLAT_H, hz - 2.8), rng.randf_range(-0.3, 0.3), rng.randi_range(1, 3), rng, _wrap_color(rng))
			_collider(node, Vector3(dx, PLAT_H + top * 0.5, hz - 2.8), Vector3(0.86, top, 1.26), 0.0, false)
	# Wareneingang (Norden): Paletten und Hubwagen vor den Toren
	for gx in GATE_X:
		for k in rng.randi_range(0, 1):
			var p := Vector3(gx + rng.randf_range(-3.0, 3.0), 0.0, -hz + 6.5 + rng.randf_range(-0.5, 1.5))
			if rng.randf() < 0.65:
				_wrapped_stack(node, batch, p, rng.randf_range(-0.3, 0.3), rng, blockers)
			else:
				_pallet_jack(node, batch, p, rng.randf_range(-PI, PI), rng, rng.randf() < 0.5, blockers)


# --- Seitenzonen (Osten/Westen): Förderbänder, Folienwickler ---------------------------------------------------------

static func _conveyor_mesh(length: float, belt: bool) -> ArrayMesh:
	var key := "conv_%s_%s" % [length, belt]
	if _meshes.has(key):
		return _meshes[key]
	var frame := MeshBuilder.new()
	var legs := MeshBuilder.new()
	var rolls := MeshBuilder.new()
	var surf := MeshBuilder.new()
	var hw := 0.43
	for sz in [-1.0, 1.0]:
		frame.add_box(Vector3(0.0, 0.66, sz * hw), Vector3(length, 0.16, 0.05))
		frame.add_box(Vector3(0.0, 0.76, sz * hw), Vector3(length, 0.03, 0.09))
	var lx := -length * 0.5 + 0.35
	while lx < length * 0.5:
		for sz in [-1.0, 1.0]:
			legs.add_box(Vector3(lx, 0.31, sz * hw), Vector3(0.06, 0.62, 0.06))
			legs.add_box(Vector3(lx, 0.03, sz * hw), Vector3(0.16, 0.03, 0.16))
		legs.add_box(Vector3(lx, 0.34, 0.0), Vector3(0.04, 0.04, hw * 2.0))
		lx += 1.4
	if belt:
		surf.add_box(Vector3(0.0, 0.72, 0.0), Vector3(length - 0.05, 0.04, hw * 2.0 - 0.1))
		# Antriebstrommel und Motor am Ende
		legs.add_box(Vector3(length * 0.5 - 0.15, 0.5, 0.0), Vector3(0.3, 0.26, 0.5))
	else:
		var rx := -length * 0.5 + 0.1
		while rx < length * 0.5:
			rolls.add_tube(Vector3(rx, 0.72, -hw + 0.03), Vector3(rx, 0.72, hw - 0.03), 0.032, 0.032, 6)
			rx += 0.14
	var m := ArrayMesh.new()
	frame.commit(m, paint(Color(0.1, 0.32, 0.72), 0.45, 0.35))
	legs.commit(m, steel(Color(0.4, 0.42, 0.46)))
	if belt:
		surf.commit(m, paint(Color(0.04, 0.04, 0.045), 0.85, 0.0))
	else:
		rolls.commit(m, steel(Color(0.85, 0.87, 0.9)))
	_meshes[key] = m
	return m


static func _conveyor(parent: Node3D, batch: PalletBatch, pos: Vector3, yaw: float, length: float, belt: bool,
		rng: RandomNumberGenerator, blockers: Array[Vector3]) -> void:
	_inst(parent, _conveyor_mesh(length, belt), pos, yaw, null, true)
	var b := Basis(Vector3.UP, yaw)
	_collider(parent, pos + Vector3(0.0, 0.42, 0.0), Vector3(length, 0.85, 0.95), yaw)
	var k := -length * 0.5 + 0.6
	while k < length * 0.5 - 0.5:
		if rng.randf() < 0.65:
			var sz := Vector3(rng.randf_range(0.42, 0.65), rng.randf_range(0.26, 0.4), rng.randf_range(0.38, 0.55))
			batch.boxes.append(Transform3D(b * Basis.from_scale(sz), pos + b * Vector3(k, 0.74 + sz.y * 0.5, rng.randf_range(-0.05, 0.05))))
			batch.box_cols.push_back(batch.carton[rng.randi() % batch.carton.size()])
		k += rng.randf_range(0.8, 1.4)
	var s := -length * 0.5
	while s <= length * 0.5:
		blockers.append(Vector3(pos.x + b.x.x * s, pos.z + b.x.z * s, 1.5))
		s += 2.0


static func _wrapper_machine(parent: Node3D, batch: PalletBatch, pos: Vector3, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var m := MeshBuilder.new()
	var y := MeshBuilder.new()
	m.add_tube(Vector3(0, 0.0, 0), Vector3(0, 0.12, 0), 0.95, 0.95, 20, true)
	y.add_box(Vector3(-1.45, 1.35, 0.0), Vector3(0.22, 2.7, 0.3))
	y.add_box(Vector3(-1.2, 2.55, 0.0), Vector3(0.4, 0.14, 0.26))
	y.add_tube(Vector3(-1.2, 1.25, 0.0), Vector3(-1.2, 1.95, 0.0), 0.11, 0.11, 10, true)
	var mesh := ArrayMesh.new()
	m.commit(mesh, paint(Color(0.2, 0.22, 0.26), 0.5, 0.5))
	y.commit(mesh, paint(Color(0.9, 0.62, 0.05), 0.45, 0.3))
	_inst(parent, mesh, pos, 0.0, null, true)
	batch.add_pallet(pos + Vector3(0.0, 0.12, 0.0), 0.4, 3, rng, Color(0.92, 0.96, 1.0, 1.0))
	_collider(parent, pos + Vector3(-0.2, 1.0, 0.0), Vector3(3.2, 2.0, 2.0))
	blockers.append(Vector3(pos.x, pos.z, 2.4))


static func _side_zones(parent: Node3D, batch: PalletBatch, hx: float, rng: RandomNumberGenerator,
		blockers: Array[Vector3]) -> void:
	var node := Node3D.new()
	node.name = "SideZones"
	parent.add_child(node)
	for sx in [-1.0, 1.0]:
		var yaw := 0.0 if sx > 0.0 else PI  # Förderbänder laufen quer zur Wand
		# drei Förderbandlinien: je 6,5 m am Regal, Lücke zum Durchfahren, 5 m an der Wand
		var line_z: Array[float] = [-24.0, -6.0, 12.0]
		var li := 0
		for z in line_z:
			_conveyor(node, batch, Vector3(sx * 64.4, 0.0, z), yaw, 6.0, li != 1, rng, blockers)
			_conveyor(node, batch, Vector3(sx * 73.0, 0.0, z), yaw, 6.0, li != 1, rng, blockers)
			# Durchreiche in der Wand am Ende des Bandes
			var door := Node3D.new()
			door.position = Vector3(sx * (hx - 0.03), 0.0, z)
			door.rotation.y = PI * 0.5 if sx < 0.0 else -PI * 0.5
			node.add_child(door)
			_box_inst(door, Vector3(0.0, 1.0, 0.04), Vector3(1.5, 1.2, 0.08), paint(Color(0.01, 0.01, 0.015), 0.9, 0.0), 0.0, false)
			_box_inst(door, Vector3(0.0, 1.62, 0.1), Vector3(1.8, 0.14, 0.2), paint(Color(0.9, 0.62, 0.05), 0.45, 0.3), 0.0, false)
			li += 1
		# Staugut, Folienwickler, Gitterboxen
		_wrapper_machine(node, batch, Vector3(sx * 68.0, 0.0, 30.0), rng, blockers)
		_wrapper_machine(node, batch, Vector3(sx * 68.0, 0.0, -38.0), rng, blockers)
		for k in 4:
			var p := Vector3(sx * rng.randf_range(62.0, 75.0), 0.0, rng.randf_range(-18.0, 28.0))
			var ok := true
			for bl in blockers:
				if Vector2(p.x - bl.x, p.z - bl.y).length() < bl.z + 1.6:
					ok = false
					break
			if not ok:
				continue
			var r := rng.randf()
			if r < 0.4:
				_wrapped_stack(node, batch, p, rng.randf_range(-0.4, 0.4), rng, blockers)
			elif r < 0.62:
				_wire_cage(node, batch, p, rng.randf_range(-0.3, 0.3), rng, blockers, rng.randf() < 0.65, 2 if rng.randf() < 0.35 else 1)
			elif r < 0.82:
				_crate_stack(node, batch, p, rng.randf_range(-0.3, 0.3), rng, blockers)
			else:
				_pallet_jack(node, batch, p, rng.randf_range(-PI, PI), rng, rng.randf() < 0.5, blockers)


# --- Bodenmarkierungen: Warnstreifen, Fahrspuren, Reifenspuren ---------------------------------------------------------

static func _floor_marks(parent: Node3D, hx: float, hz: float, rng: RandomNumberGenerator) -> void:
	var node := Node3D.new()
	node.name = "FloorMarks"
	parent.add_child(node)
	var lines: Array[Transform3D] = []
	var line_cols := PackedColorArray()
	var yellow := Color(0.95, 0.72, 0.05).srgb_to_linear()
	var white := Color(0.88, 0.88, 0.86).srgb_to_linear()
	var green := Color(0.1, 0.55, 0.2).srgb_to_linear()
	# Gefahrenzone vor den Rampen
	var z_front := hz - PLAT_DEPTH
	lines.append(Transform3D(Basis.from_scale(Vector3(98.0, 1.0, 0.2)), Vector3(0.0, 0.0, z_front - 6.4)))
	line_cols.push_back(Color(yellow.r, yellow.g, yellow.b, 1.0))
	# Fußweg an den Seitenwänden (grün) und Zonenränder an den Förderbändern
	for sx in [-1.0, 1.0]:
		lines.append(Transform3D(Basis.from_scale(Vector3(0.2, 1.0, 74.0)), Vector3(sx * 60.2, 0.0, -4.0)))
		line_cols.push_back(Color(yellow.r, yellow.g, yellow.b, 1.0))
		lines.append(Transform3D(Basis.from_scale(Vector3(1.4, 1.0, 74.0)), Vector3(sx * (hx - 1.2), 0.0, -4.0)))
		line_cols.push_back(Color(green.r, green.g, green.b, 0.9))
	# Warnstreifen vor den Nordtoren (gelb/schwarz)
	for gx in GATE_X:
		var hz_mesh := BoxMesh.new()
		hz_mesh.size = Vector3(6.6, 0.012, 0.9)
		_inst(node, hz_mesh, Vector3(gx, 0.007, -hz + 2.4), 0.0, hazard(), false)
	_mm(node, "Lines", BoxMesh.new(), _marks_mat(false), _flatten(lines), line_cols, false, 160.0)
	# Reifenspuren (dunkel, durchscheinend)
	var tracks: Array[Transform3D] = []
	var tcols := PackedColorArray()
	for k in 46:
		var horizontal := rng.randf() < 0.5
		var cx := rng.randf_range(-hx + 8.0, hx - 8.0)
		var cz := rng.randf_range(-hz + 5.0, hz - 5.0)
		var l := rng.randf_range(4.0, 11.0)
		var yaw := rng.randf_range(-0.2, 0.2) + (0.0 if horizontal else PI * 0.5)
		var b := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(l, 1.0, 0.16))
		for s in [-1.0, 1.0]:
			var off := Vector3(0.0, 0.0, s * 0.3).rotated(Vector3.UP, yaw)
			tracks.append(Transform3D(b, Vector3(cx, 0.0, cz) + off))
			tcols.push_back(Color(0.02, 0.02, 0.025, rng.randf_range(0.1, 0.22)))
	_mm(node, "TireTracks", BoxMesh.new(), _marks_mat(true), _flatten(tracks), tcols, false, 90.0)


static func _flatten(xfs: Array[Transform3D]) -> Array[Transform3D]:
	# Linienstärke 0,012 m über dem Boden: BoxMesh hat Höhe 1 -> y-Skalierung 0,012
	var out: Array[Transform3D] = []
	for t in xfs:
		var b := t.basis
		b.y = Vector3(0.0, 0.012, 0.0)
		out.append(Transform3D(b, t.origin + Vector3(0.0, 0.007, 0.0)))
	return out


static func _marks_mat(alpha: bool) -> Material:
	return _mat("marks%s" % alpha, func():
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.8
		if alpha:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return m)
