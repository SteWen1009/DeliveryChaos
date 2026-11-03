class_name ArenaProps
extends RefCounted
## Füllt die Halle: 8 Lieferstationen, Container, Gabelstapler, Palettenstapel, Absperrungen,
## Hütchen, Kistenpyramiden, Rampen und Boost-Felder. Liefert außerdem die Spawnplätze der Lebensmittel.
##
## Ergebnis (Dictionary): stations, spots (Vector3[]), blockers (Vector3(x, z, r)[]), pads, spawn.

const HALF_X := 78.0
const HALF_Z := 46.0
const ROWS: Array[float] = [-57.0, -51.0, -45.0, -39.0, -33.0, 33.0, 39.0, 45.0, 51.0, 57.0]
const ROW_LEN := 64.0
const PAD_RADIUS := 2.3  ## Boost-Felder sind rund und von allen Seiten befahrbar
const STATION_X: Array[float] = [-21.0, -7.0, 7.0, 21.0]
const STATION_Z: Array[float] = [-14.0, 14.0]

static var _container_shader: Shader
static var _solids: Array = []  ## Hindernisse für die Bot-Wegfindung


static func _solid(c: Vector3, half: Vector2, yaw: float = 0.0) -> void:
	_solids.append({"c": Vector2(c.x, c.z), "h": half, "yaw": yaw})


## Markierungen für den Hallenboden (Fußweg, Arena-Rand, Querwege).
static func floor_paint() -> Array:
	var out: Array = []
	var yellow := Color(0.95, 0.72, 0.05)
	var white := Color(0.9, 0.9, 0.88)
	# Arena-Rand
	for sx in [-1.0, 1.0]:
		out.append([Vector4(sx * 31.0 - 0.12, -HALF_Z + 4.0, sx * 31.0 + 0.12, HALF_Z - 4.0), yellow])
	# Querwege an den Regalenden (gestrichelt)
	for sz in [-1.0, 1.0]:
		var z0: float = sz * (ROW_LEN * 0.5 + 3.5)
		var x := -HALF_X + 6.0
		while x < HALF_X - 6.0:
			out.append([Vector4(x, z0 - 0.1, x + 2.4, z0 + 0.1), white])
			x += 4.8
			if out.size() > 34:
				break
	return out


static func build(parent: Node3D, seed_v: int = 4711) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_solids = []
	for cx in ROWS:
		_solid(Vector3(cx, 0.0, 0.0), Vector2(1.3, ROW_LEN * 0.5 + 0.2))
	var root := Node3D.new()
	root.name = "ArenaProps"
	parent.add_child(root)
	if _container_shader == null:
		_container_shader = load("res://shaders/container.gdshader")

	var blockers: Array[Vector3] = []
	var pads: Array[Node3D] = []

	# --- Stationen ---
	var stations: Array[Station] = []
	var n := 1
	for z in STATION_Z:
		for x in STATION_X:
			var st := Station.new()
			root.add_child(st)
			st.setup(n)
			st.position = Vector3(x, 0.0, z)
			stations.append(st)
			blockers.append(Vector3(x, z, 6.2))
			n += 1

	# --- Container in den Ecken der Arena (zweilagig) ---
	var colors: Array[Color] = [Color(0.12, 0.3, 0.7), Color(0.72, 0.16, 0.14), Color(0.16, 0.5, 0.3),
		Color(0.85, 0.5, 0.1), Color(0.35, 0.37, 0.4), Color(0.2, 0.2, 0.55)]
	var grain := HallBuilder.noise_tex(0.05, 3, false, 9, 256)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var base := Vector3(sx * 24.0, 0.0, sz * 31.0)
			for k in 3:
				var c := base + Vector3(0.0, 0.0, -sz * float(k) * 2.7)
				_container(root, c, 0.0, colors[rng.randi() % colors.size()], grain)
				if rng.randf() < 0.65:
					_container(root, c + Vector3(0.0, 2.62, 0.0), 0.0, colors[rng.randi() % colors.size()], grain, false)
				blockers.append(Vector3(c.x, c.z, 3.8))
	# kleinere Containerreihe an den Arena-Seiten
	for sx in [-1.0, 1.0]:
		for k in 2:
			var c := Vector3(sx * 28.0, 0.0, -6.0 + float(k) * 12.0)
			_container(root, c, PI * 0.5, colors[rng.randi() % colors.size()], grain)
			blockers.append(Vector3(c.x, c.z, 3.8))

	# --- Ausstattung der Halle: Rolltore, Laderampen, Förderbänder, Gitterboxen, Säulen, Schilder ... ---
	HallDetails.build(root, HALF_X, HALF_Z, ROWS, ROW_LEN, rng, blockers)

	# --- Gabelstapler ---
	var fork_pos: Array[Vector3] = [Vector3(-14.0, 0.0, -30.0), Vector3(15.0, 0.0, -28.0),
		Vector3(-27.0, 0.0, 14.0), Vector3(27.0, 0.0, -14.0)]
	var fi := 0
	for p in fork_pos:
		_forklift(root, p, rng.randf_range(-PI, PI) if fi > 0 else 0.4)
		blockers.append(Vector3(p.x, p.z, 2.6))
		fi += 1

	# --- Palettenstapel (Ware auf dem Boden) ---
	_pallet_stacks(root, rng, blockers)

	# --- Absperrungen (Betonblöcke mit Warnstreifen) als Schikane ---
	var haz := ShaderMaterial.new()
	haz.shader = load("res://shaders/hazard.gdshader")
	for line in [[Vector3(-11.0, 0.0, -24.0), 0.0], [Vector3(11.0, 0.0, -26.0), 0.0],
			[Vector3(-17.0, 0.0, -9.0), PI * 0.5], [Vector3(17.0, 0.0, 9.0), PI * 0.5]]:
		var p: Vector3 = line[0]
		var rot: float = line[1]
		for k in 3:
			var off := Vector3(0.0, 0.0, float(k - 1) * 2.1).rotated(Vector3.UP, rot)
			_solid(p + off, Vector2(0.35, 1.0), rot)
			_static_box(root, p + off + Vector3(0.0, 0.45, 0.0), Vector3(0.7, 0.9, 2.0), rot, haz)
		blockers.append(Vector3(p.x, p.z, 3.4))

	# --- Rampen ---
	_ramp(root, Vector3(-14.0, 0.0, 3.0), 0.0)
	_ramp(root, Vector3(14.0, 0.0, -3.0), PI)
	_solid(Vector3(-14.0, 0.0, 3.0), Vector2(2.1, 3.1))
	_solid(Vector3(14.0, 0.0, -3.0), Vector2(2.1, 3.1))
	blockers.append(Vector3(-14.0, 3.0, 4.8))
	blockers.append(Vector3(14.0, -3.0, 4.8))

	# --- Slalom aus Pollern (umwerfbar) ---
	for k in 9:
		var x := -16.0 + float(k) * 4.0
		_cone(root, Vector3(x, 0.0, -34.0))
	# lose Hütchen-Gruppen
	for k in 17:
		var p := Vector3(rng.randf_range(-28.0, 28.0), 0.0, rng.randf_range(-34.0, 34.0))
		if _free(p, blockers, 3.0):
			_cone(root, p)

	# --- Kistenpyramiden zum Umfahren ---
	for p in [Vector3(0.0, 0.0, -24.0), Vector3(-2.0, 0.0, 18.0)]:
		_crate_pyramid(root, p)
		_solid(p, Vector2(1.5, 0.8))
		blockers.append(Vector3(p.x, p.z, 2.5))

	# --- Boost-Felder: 10 in der Arena, 8 in den Regalgängen ---
	var pad_pos: Array = [[0.0, -29.5, 0.0], [0.0, -8.0, 0.0], [0.0, 10.0, 0.0], [0.0, 26.0, PI],
		[-14.0, -24.0, 0.0], [14.0, -22.0, PI], [-14.0, 22.0, 0.0], [14.0, 22.0, PI],
		[-3.0, 34.0, 0.0], [10.0, -38.0, 0.0]]
	for r in [-1.0, 1.0]:
		for aisle in [36.0, 42.0, 48.0, 54.0]:
			pad_pos.append([r * aisle, rng.randf_range(-18.0, 18.0), 0.0, 1.6])  # in den schmalen Regalgängen kleiner
	for pp in pad_pos:
		pads.append(_boost_pad(root, Vector3(pp[0], 0.0, pp[1]), pp[2], float(pp[3]) if pp.size() > 3 else PAD_RADIUS))

	# --- Spawnplätze der Lebensmittel: Raster in der Arena + Regalgänge ---
	var spots := PackedVector3Array()
	var xx := -29.0
	while xx <= 29.0:
		var zz := -35.0
		while zz <= 35.0:
			var p := Vector3(xx + rng.randf_range(-1.2, 1.2), 0.0, zz + rng.randf_range(-1.2, 1.2))
			if _free(p, blockers, 2.2) and _clear_of_pads(p, pads):
				spots.push_back(p)
			zz += 5.5
		xx += 5.5
	for r in [-1.0, 1.0]:
		for aisle in [36.0, 42.0, 48.0, 54.0]:
			var zz := -26.0
			while zz <= 26.0:
				var p := Vector3(r * aisle, 0.0, zz + rng.randf_range(-0.8, 0.8))
				if _clear_of_pads(p, pads):
					spots.push_back(p)
				zz += 5.0

	# Seitenzonen (Förderbänder) bekommen auch Lebensmittel
	for sx in [-1.0, 1.0]:
		var sxx := 62.0
		while sxx <= 75.0:
			var szz := -40.0
			while szz <= 40.0:
				var sp := Vector3(sx * sxx + rng.randf_range(-1.0, 1.0), 0.0, szz + rng.randf_range(-1.0, 1.0))
				if _free(sp, blockers, 1.7):
					spots.push_back(sp)
				szz += 6.0
			sxx += 6.5

	return {
		"stations": stations, "spots": spots, "blockers": blockers, "pads": pads,
		"spawn": Vector3(0.0, 0.0, 34.0), "root": root, "solids": _solids,
	}


static func _free(p: Vector3, blockers: Array[Vector3], margin: float) -> bool:
	for b in blockers:
		if Vector2(p.x - b.x, p.z - b.y).length() < b.z + margin:
			return false
	return true


static func _clear_of_pads(p: Vector3, pads: Array[Node3D]) -> bool:
	for pd in pads:
		if Vector2(p.x - pd.position.x, p.z - pd.position.z).length() < float(pd.get_meta("r", PAD_RADIUS)) + 1.6:
			return false
	return true


static func _body(root: Node3D, pos: Vector3, size: Vector3, yaw: float) -> StaticBody3D:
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
	root.add_child(body)
	return body


static func _static_box(root: Node3D, pos: Vector3, size: Vector3, yaw: float, mat: Material) -> void:
	var body := _body(root, pos, size, yaw)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)


static func _container(root: Node3D, pos: Vector3, yaw: float, c: Color, grain: Texture2D, collide: bool = true) -> void:
	var size := Vector3(6.06, 2.6, 2.44)
	var mat := ShaderMaterial.new()
	mat.shader = _container_shader
	mat.set_shader_parameter("paint", Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("grain", grain)
	mat.set_shader_parameter("detail", HallBuilder.detail_amount())
	var yaw_use := yaw
	if collide:
		_solid(pos, Vector2(size.x * 0.5, size.z * 0.5), yaw_use)
		_static_box(root, pos + Vector3(0.0, 1.3, 0.0), size, yaw_use, mat)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos + Vector3(0.0, 1.3, 0.0)
		mi.rotation.y = yaw_use
		root.add_child(mi)


static func _forklift(root: Node3D, pos: Vector3, yaw: float) -> void:
	var paint := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var steel := MeshBuilder.new()
	# Rumpf (Front = -Z)
	paint.add_box(Vector3(0.0, 0.62, 0.35), Vector3(1.0, 0.7, 1.3))
	paint.add_box(Vector3(0.0, 0.95, 0.75), Vector3(0.95, 0.5, 0.65))  # Gegengewicht
	dark.add_box(Vector3(0.0, 0.3, 0.35), Vector3(1.04, 0.22, 1.2))
	dark.add_box(Vector3(0.0, 1.0, 0.1), Vector3(0.6, 0.12, 0.55))  # Sitz
	dark.add_box(Vector3(0.0, 1.32, 0.3), Vector3(0.58, 0.46, 0.1))
	# Fahrerschutzdach
	for sx in [-0.42, 0.42]:
		steel.add_tube(Vector3(sx, 0.9, -0.15), Vector3(sx, 2.05, -0.15), 0.035, 0.035, 6, true)
		steel.add_tube(Vector3(sx, 0.9, 0.62), Vector3(sx, 2.05, 0.62), 0.035, 0.035, 6, true)
	paint.add_box(Vector3(0.0, 2.08, 0.24), Vector3(1.0, 0.07, 0.92))
	# Hubgerüst + Gabeln
	for sx in [-0.28, 0.28]:
		steel.add_box(Vector3(sx, 1.1, -0.62), Vector3(0.08, 2.2, 0.1))
	steel.add_box(Vector3(0.0, 2.1, -0.62), Vector3(0.64, 0.08, 0.1))
	steel.add_box(Vector3(0.0, 0.75, -0.68), Vector3(0.7, 0.1, 0.08))
	for sx in [-0.28, 0.28]:
		steel.add_box(Vector3(sx, 0.1, -1.25), Vector3(0.12, 0.05, 1.15))
		steel.add_box(Vector3(sx, 0.4, -0.7), Vector3(0.12, 0.65, 0.04))
	# Räder
	for sx in [-0.5, 0.5]:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.27
		cyl.bottom_radius = 0.27
		cyl.height = 0.22
		cyl.radial_segments = 14
		cyl.rings = 1
		dark.add_mesh(cyl, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx, 0.27, -0.2)))
		dark.add_mesh(cyl, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx * 0.9, 0.24, 0.8)))
	var mesh := ArrayMesh.new()
	paint.commit(mesh, Mats.std(Color(0.95, 0.68, 0.05), 0.4, 0.2))
	dark.commit(mesh, Mats.std(Color(0.05, 0.05, 0.055), 0.7, 0.0))
	steel.commit(mesh, Mats.std(Color(0.15, 0.16, 0.18), 0.45, 0.8))
	_solid(pos, Vector2(0.6, 1.3), yaw)
	var body := _body(root, pos + Vector3(0.0, 1.0, 0.0), Vector3(1.2, 2.0, 2.6), yaw)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(0.0, -1.0, 0.25)
	body.add_child(mi)


static func _pallet_stacks(root: Node3D, rng: RandomNumberGenerator, blockers: Array[Vector3]) -> void:
	var pallets: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var cols := PackedColorArray()
	var carton: Array[Color] = [Color(0.64, 0.47, 0.31), Color(0.58, 0.42, 0.27), Color(0.7, 0.53, 0.35),
		Color(0.52, 0.38, 0.25)]
	var placed := 0
	var tries := 0
	while placed < 28 and tries < 500:
		tries += 1
		var p := Vector3(rng.randf_range(-29.0, 29.0), 0.0, rng.randf_range(-35.0, 28.0))
		if not _free(p, blockers, 1.8):
			continue
		var yaw := rng.randf_range(-0.25, 0.25) + (PI * 0.5 if rng.randf() < 0.3 else 0.0)
		var basis := Basis(Vector3.UP, yaw)
		var layers := rng.randi_range(1, 4)
		var top := 0.14
		pallets.append(Transform3D(basis, p))
		for l in layers:
			var h := rng.randf_range(0.38, 0.6)
			var c: Color = carton[rng.randi() % carton.size()].lightened(rng.randf_range(-0.05, 0.08))
			boxes.append(Transform3D(basis * Basis.from_scale(Vector3(0.76, h, 1.12)), p + basis * Vector3(0.0, top + h * 0.5, 0.0)))
			cols.push_back(c)
			top += h
		var sz := Vector3(0.84, top, 1.24)
		_solid(p, Vector2(0.42, 0.62), yaw)
		_body(root, p + Vector3(0.0, top * 0.5, 0.0), sz, yaw)
		blockers.append(Vector3(p.x, p.z, 1.3))
		placed += 1
	var carton_mat := HallBuilder.make_carton_material()
	var node := Node3D.new()
	node.name = "Stacks"
	root.add_child(node)
	HallBuilder._mm(node, "Pallets", HallBuilder.get_pallet_mesh(), Mats.photo("wood", Color(1.5, 1.38, 1.25), 1.0, false, 0.0, 1.0, 0.9), pallets)
	HallBuilder._mm(node, "Boxes", BoxMesh.new(), carton_mat, boxes, cols)


static func _cone(root: Node3D, pos: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.mass = 1.6
	rb.collision_layer = 4
	rb.collision_mask = 1 | 2 | 4
	rb.position = pos + Vector3(0.0, 0.3, 0.0)
	var cs := CollisionShape3D.new()
	var cap := CylinderShape3D.new()
	cap.radius = 0.17
	cap.height = 0.6
	cs.shape = cap
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.19
	cm.height = 0.6
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	var mat := Mats.std(Color(0.95, 0.3, 0.05), 0.5, 0.0)
	mi.material_override = mat
	rb.add_child(mi)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.1
	bm.bottom_radius = 0.125
	bm.height = 0.1
	bm.radial_segments = 12
	bm.rings = 1
	band.mesh = bm
	band.material_override = Mats.std(Color(0.92, 0.92, 0.9), 0.5)
	band.position = Vector3(0.0, 0.08, 0.0)
	rb.add_child(band)
	root.add_child(rb)


static func _crate_pyramid(root: Node3D, pos: Vector3) -> void:
	var mat := HallBuilder.make_carton_material()
	mat.set_shader_parameter("tint", Vector3(1.0, 0.95, 0.88))
	var s := 0.62
	for row in 4:
		var count := 4 - row
		for k in count:
			var rb := RigidBody3D.new()
			rb.mass = 5.0
			rb.collision_layer = 4
			rb.collision_mask = 1 | 2 | 4
			rb.position = pos + Vector3((float(k) - float(count - 1) * 0.5) * (s + 0.02), s * 0.5 + float(row) * s, 0.0)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(s, s, s)
			cs.shape = bs
			rb.add_child(cs)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(s, s, s)
			mi.mesh = bm
			mi.material_override = mat
			rb.add_child(mi)
			root.add_child(rb)


static func _ramp(root: Node3D, pos: Vector3, yaw: float, w: float = 4.0, l: float = 6.0, h: float = 1.25) -> void:
	var a := Vector3(-w * 0.5, 0.0, -l * 0.5)
	var b := Vector3(w * 0.5, 0.0, -l * 0.5)
	var c := Vector3(w * 0.5, 0.0, l * 0.5)
	var d := Vector3(-w * 0.5, 0.0, l * 0.5)
	var e := Vector3(-w * 0.5, h, l * 0.5)
	var f := Vector3(w * 0.5, h, l * 0.5)
	var mb := MeshBuilder.new()
	mb.add_quad(a, b, f, e, Vector3(0.0, l, -h).normalized())
	mb.add_quad(d, c, f, e, Vector3.BACK)
	mb.add_tri(a, d, e, Vector3.LEFT)
	mb.add_tri(b, c, f, Vector3.RIGHT)
	var haz := ShaderMaterial.new()
	haz.shader = load("res://shaders/hazard.gdshader")
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	cv.points = PackedVector3Array([a, b, c, d, e, f])
	cs.shape = cv
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mb.build(haz)
	body.add_child(mi)
	root.add_child(body)


static func _boost_pad(root: Node3D, pos: Vector3, yaw: float, radius: float = PAD_RADIUS) -> Node3D:
	var pad := Area3D.new()
	pad.set_meta("r", radius)
	pad.position = pos + Vector3(0.0, 0.02, 0.0)
	pad.rotation.y = yaw
	pad.collision_layer = 8
	pad.collision_mask = 2
	var cs := CollisionShape3D.new()
	var bs := CylinderShape3D.new()
	bs.radius = radius
	bs.height = 1.2
	cs.shape = bs
	cs.position = Vector3(0.0, 0.5, 0.0)
	pad.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = radius
	bm.bottom_radius = radius
	bm.height = 0.04
	bm.radial_segments = 48
	bm.rings = 1
	mi.mesh = bm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boost_pad.gdshader")
	mat.set_shader_parameter("pad_radius", radius)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC  # leuchtet, strahlt aber nicht ins SDFGI
	pad.add_child(mi)
	pad.body_entered.connect(func(b: Node3D) -> void:
		if b is Cart:
			(b as Cart).boost())
	root.add_child(pad)
	return pad
