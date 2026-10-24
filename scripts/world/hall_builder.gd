class_name HallBuilder
extends RefCounted
## Baut die Hochregal-Lagerhalle: Betonboden, Wände, Dach mit Oberlichtern und Stahlträgern,
## Hochregale (MultiMesh: Pfosten, Traversen, Paletten, Kartons) samt einfachen Kollisionsquadern.
## Nur ein Aufruf: HallBuilder.build({...}).

const RACK_H := 10.0
const LEVELS := 5
const BAY_LEN := 2.7
const ROOF_Y := 14.0

static var _pallet_mesh: ArrayMesh


## cfg: half_x, half_z, rows (x-Mitten der Regalreihen), row_len, colliders, quality, seed, density
static func build(cfg: Dictionary) -> Node3D:
	var half_x: float = cfg.get("half_x", 45.0)
	var half_z: float = cfg.get("half_z", 32.0)
	var rows: Array = cfg.get("rows", [-39.0, -33.0, -27.0, -21.0, 21.0, 27.0, 33.0, 39.0])
	var row_len: float = cfg.get("row_len", 52.0)
	var colliders: bool = cfg.get("colliders", true)
	var quality: int = cfg.get("quality", 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1234))

	var root := Node3D.new()
	root.name = "Hall"
	_add_floor(root, half_x, half_z, rows, row_len, colliders, cfg.get("paint", []))
	_add_walls(root, half_x, half_z, colliders)
	_add_roof(root, half_x, half_z)
	_add_racks(root, rows, row_len, colliders, rng, float(cfg.get("density", 0.86)), quality)
	return root


static var _tex_cache: Dictionary = {}


## Detailstufe der Materialien: 0/1 = einfach (wie bisher), 2 = Hoch, 3 = Ultra.
static func detail_amount() -> float:
	var q := clampi(Settings.lvl("tex"), 0, 3)
	return [0.0, 1.7, 2.2, 2.8][q]


## Karton-Material mit Foto-Textur (Helligkeit/Rauheit), Farbe kommt aus der Instanz.
static func make_carton_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/cardboard.gdshader")
	m.set_shader_parameter("tex_color", load("res://assets/textures/cardboard/color.jpg"))
	m.set_shader_parameter("tex_rough", load("res://assets/textures/cardboard/rough.jpg"))
	return m


## Erzeugt alle Rauschtexturen einer Stufe schon vorab (im Menü), damit die Runde ohne Wartezeit startet.
static func warm_textures(q: int) -> void:
	var saved := Settings.lvl("tex")
	Settings.active["tex"] = q
	noise_tex(0.012, 3, false, 11)
	noise_tex(0.03, 4, false, 23)
	noise_tex(0.045, 4, true, 37)
	noise_tex(0.11, 4, true, 41, 512, false, 5.0)
	noise_tex(0.02, 1, false, 53, 512, true)
	noise_tex(0.05, 3, false, 5, 256)
	noise_tex(0.05, 3, false, 9, 256)
	for k in ["scratch", "grain", "pores"]:
		Mats.add_detail(StandardMaterial3D.new(), k)
	Mats.fabric(Color.WHITE)
	Settings.active["tex"] = saved


## Rauschtextur. Auflösung und Feinheit wachsen mit der Qualitätsstufe (Niedrig wie angegeben,
## ab Mittel vierfach bis 2048 und mit immer mehr feinen Oktaven) – die Strukturgröße bleibt gleich, es kommen
## nur feinere Details dazu.
static func noise_tex(freq: float, octaves: int, normal: bool, seed_v: int = 1, size: int = 512,
		cellular: bool = false, bump: float = 4.0) -> Texture2D:
	var q := clampi(Settings.lvl("tex"), 0, 3)
	var key := "%s|%s|%s|%s|%s|%s|%s|%d" % [freq, octaves, normal, seed_v, size, cellular, bump, q]
	if _tex_cache.has(key):
		return _tex_cache[key]
	# Schon einmal erzeugt? Dann von der Festplatte laden (sofort statt ~2 s pro Textur).
	var path := "user://texcache/v2_%s.png" % key.sha1_text()
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			img.generate_mipmaps(normal)
			var cached := ImageTexture.create_from_image(img)
			_tex_cache[key] = cached
			return cached
	var mult: Array[float] = [1.0, 4.0, 4.0, 4.0]
	var extra: Array[int] = [0, 4, 6, 8]
	var eff := mini(int(float(size) * mult[q]), 2048)
	var n := FastNoiseLite.new()
	if cellular:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	else:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = octaves + extra[q]
	n.frequency = freq * float(size) / float(eff)
	n.seed = seed_v
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = eff
	t.height = eff
	t.seamless = true
	t.as_normal_map = normal
	if normal:
		t.bump_strength = bump
	_tex_cache[key] = t
	var state := {"saved": false}
	t.changed.connect(func() -> void:
		if state["saved"]:
			return
		var im := t.get_image()
		if im == null or im.is_empty():
			return
		state["saved"] = true
		if OS.get_environment("DC_DEBUG").contains("texlog"):
			print("[WH] textur %dx%d erzeugt (%s)" % [eff, eff, key])
		var copy := im.duplicate() as Image
		WorkerThreadPool.add_task(func() -> void:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://texcache"))
			copy.save_png(path)))
	return t


# --- Boden -------------------------------------------------------------------

static func _add_floor(root: Node3D, hx: float, hz: float, rows: Array, row_len: float, colliders: bool,
		extra: Array = []) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Floor"
	# Dicker Quader statt Fläche: SDFGI braucht ein Volumen, sonst "leckt" Licht von unten durch den Boden
	var pm := BoxMesh.new()
	pm.size = Vector3(hx * 2.0, 0.4, hz * 2.0)
	mi.mesh = pm
	mi.position = Vector3(0.0, -0.2, 0.0)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/concrete_floor.gdshader")
	sm.set_shader_parameter("noise_a", noise_tex(0.012, 3, false, 11))
	sm.set_shader_parameter("noise_b", noise_tex(0.03, 4, false, 23))
	sm.set_shader_parameter("noise_n", noise_tex(0.045, 4, true, 37))
	sm.set_shader_parameter("noise_n2", noise_tex(0.11, 4, true, 41, 512, false, 5.0))
	sm.set_shader_parameter("noise_c", noise_tex(0.02, 1, false, 53, 512, true))
	sm.set_shader_parameter("detail", detail_amount())
	sm.set_shader_parameter("gloss_floor", 0.32 if Settings.lvl("gi") == 0 else 0.5)
	sm.set_shader_parameter("gloss_oil", 0.18 if Settings.lvl("gi") == 0 else 0.42)
	sm.set_shader_parameter("tex_color", load("res://assets/textures/concrete/color.jpg"))
	sm.set_shader_parameter("tex_normal", load("res://assets/textures/concrete/normal.jpg"))
	sm.set_shader_parameter("tex_rough", load("res://assets/textures/concrete/rough.jpg"))

	# Markierungen: gelbe Linien an den Regalgängen, weißer Fußweg an den Wänden
	var rects := PackedVector4Array()
	var cols := PackedVector4Array()
	var yellow := Color(0.95, 0.72, 0.05).srgb_to_linear()
	var white := Color(0.88, 0.88, 0.86).srgb_to_linear()
	for cx in rows:
		for s in [-1.0, 1.0]:
			var x0: float = cx + s * 1.6
			rects.push_back(Vector4(minf(x0, x0 + s * 0.14), -row_len * 0.5 - 0.5, maxf(x0, x0 + s * 0.14), row_len * 0.5 + 0.5))
			cols.push_back(Vector4(yellow.r, yellow.g, yellow.b, 1.0))
	var m := 3.9
	rects.push_back(Vector4(-hx + m, -hz + m, hx - m, -hz + m + 0.15))
	rects.push_back(Vector4(-hx + m, hz - m - 0.15, hx - m, hz - m))
	rects.push_back(Vector4(-hx + m, -hz + m, -hx + m + 0.15, hz - m))
	rects.push_back(Vector4(hx - m - 0.15, -hz + m, hx - m, hz - m))
	for i in 4:
		cols.push_back(Vector4(white.r, white.g, white.b, 0.9))
	# zusätzliche Markierungen von außen: [Vector4(minx, minz, maxx, maxz), Color]
	for e in extra:
		var ec: Color = (e[1] as Color).srgb_to_linear()
		rects.push_back(e[0])
		cols.push_back(Vector4(ec.r, ec.g, ec.b, ec.a))
	var n_paint := mini(rects.size(), 64)
	rects.resize(64)
	cols.resize(64)
	sm.set_shader_parameter("paint_rects", rects)
	sm.set_shader_parameter("paint_colors", cols)
	sm.set_shader_parameter("paint_count", n_paint)
	mi.material_override = sm
	root.add_child(mi)

	if colliders:
		_static_box(root, "FloorBody", Vector3(0.0, -1.0, 0.0), Vector3(hx * 2.0 + 4.0, 2.0, hz * 2.0 + 4.0))


static func _static_box(root: Node3D, node_name: String, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	root.add_child(body)
	return body


# --- Wände & Dach ------------------------------------------------------------

static func _add_walls(root: Node3D, hx: float, hz: float, colliders: bool) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cladding.gdshader")
	var specs: Array = [
		[Vector3(0.0, 7.5, -hz - 0.5), Vector3(hx * 2.0 + 2.0, 15.0, 1.0)],
		[Vector3(0.0, 7.5, hz + 0.5), Vector3(hx * 2.0 + 2.0, 15.0, 1.0)],
		[Vector3(-hx - 0.5, 7.5, 0.0), Vector3(1.0, 15.0, hz * 2.0)],
		[Vector3(hx + 0.5, 7.5, 0.0), Vector3(1.0, 15.0, hz * 2.0)],
	]
	var i := 0
	for s in specs:
		var mi := MeshInstance3D.new()
		mi.name = "Wall%d" % i
		var bm := BoxMesh.new()
		bm.size = s[1]
		mi.mesh = bm
		mi.position = s[0]
		mi.material_override = mat
		root.add_child(mi)
		if colliders:
			_static_box(root, "WallBody%d" % i, s[0], s[1])
		i += 1


const PURLIN_STEP := 11.25
const SKYLIGHT_W := 3.4


## Dach: Blechfelder mit offenen Oberlicht-Streifen dazwischen. Durch die Streifen fallen Sonne und Himmelslicht
## als helle Bahnen in die Halle (mit Volumennebel sichtbar, mit SDFGI prallt das Licht von Boden und Wänden ab).
static func _add_roof(root: Node3D, hx: float, hz: float) -> void:
	var sheet := Mats.photo("metal", Color(0.50, 0.52, 0.56), 0.5, true, 0.7, 0.55, 0.5)
	var centers: Array[float] = []
	var c := -hx + 4.0 + PURLIN_STEP * 0.5
	while c < hx - 2.0:
		centers.append(c)
		c += PURLIN_STEP
	# Felder zwischen den Oberlichtern (auch außen bis zur Wand)
	var edges: Array[Vector2] = []
	var left := -hx - 1.0
	for cx in centers:
		edges.append(Vector2(left, cx - SKYLIGHT_W * 0.5))
		left = cx + SKYLIGHT_W * 0.5
	edges.append(Vector2(left, hx + 1.0))
	var panel_centers: Array[float] = []
	var i := 0
	for e in edges:
		var w := e.y - e.x
		if w <= 0.3:
			continue
		var deck := MeshInstance3D.new()
		deck.name = "RoofDeck%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(w, 0.4, hz * 2.0 + 2.0)
		deck.mesh = bm
		deck.position = Vector3((e.x + e.y) * 0.5, ROOF_Y + 0.4, 0.0)
		deck.material_override = sheet
		root.add_child(deck)
		panel_centers.append((e.x + e.y) * 0.5)
		i += 1

	# Stahlbinder (quer) und Pfetten (längs): werfen Schattenmuster auf den Boden
	var steel := Mats.photo("metal", Color(0.30, 0.32, 0.36), 1.4, true, 0.7, 0.55, 0.6)
	var trusses: Array[Transform3D] = []
	var z := -hz + 3.0
	while z < hz:
		trusses.append(Transform3D(Basis.from_scale(Vector3(hx * 2.0, 0.5, 0.22)), Vector3(0.0, ROOF_Y - 0.5, z)))
		z += 7.5
	var x := -hx + 4.0
	while x < hx:
		trusses.append(Transform3D(Basis.from_scale(Vector3(0.2, 0.32, hz * 2.0)), Vector3(x, ROOF_Y - 0.2, 0.0)))
		x += PURLIN_STEP
	_mm(root, "Trusses", BoxMesh.new(), steel, trusses)

	# Leuchtbänder unter den Dachfeldern
	var lights: Array[Transform3D] = []
	for px in panel_centers:
		if absf(px) > hx - 5.0:
			continue
		var lz := -hz + 5.0
		while lz < hz - 5.0:
			lights.append(Transform3D(Basis.from_scale(Vector3(0.55, 0.1, 7.5)), Vector3(px, ROOF_Y - 0.05, lz)))
			lz += 10.0
	var lamp := Mats.glow(Color(0.86, 0.93, 1.0), 3.2)
	_mm(root, "Lights", BoxMesh.new(), lamp, lights, PackedColorArray(), false)


# --- Regale ------------------------------------------------------------------

static func _add_racks(root: Node3D, rows: Array, row_len: float, colliders: bool,
		rng: RandomNumberGenerator, density: float, quality: int = 1) -> void:
	var bays := int(floor(row_len / BAY_LEN))
	var length := float(bays) * BAY_LEN
	var carton: Array[Color] = [
		Color(0.64, 0.47, 0.31), Color(0.58, 0.42, 0.27), Color(0.70, 0.53, 0.35),
		Color(0.52, 0.38, 0.25), Color(0.74, 0.60, 0.42)]

	var post_mat := Mats.photo("metal", Color(0.12, 0.34, 1.0), 1.4, true, 0.25, 0.75, 0.7)
	var beam_mat := Mats.photo("metal", Color(1.0, 0.52, 0.12), 1.4, true, 0.25, 0.7, 0.7)
	var wood := Mats.photo("wood", Color(1.5, 1.38, 1.25), 1.0, false, 0.0, 1.0, 0.9)
	var carton_mat := make_carton_material()
	var hazard := ShaderMaterial.new()
	hazard.shader = load("res://shaders/hazard.gdshader")
	var box_material: Material = carton_mat
	if OS.get_environment("DC_DEBUG").contains("simplebox"):
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.9
		box_material = sm

	var rack_node := Node3D.new()
	rack_node.name = "Racks"
	root.add_child(rack_node)

	# Jede Reihe bekommt eigene MultiMeshes: so kann die Engine ganze Reihen ausblenden (Culling).
	for cx in rows:
		var posts: Array[Transform3D] = []
		var beams: Array[Transform3D] = []
		var pallets: Array[Transform3D] = []
		var boxes: Array[Transform3D] = []
		var box_cols := PackedColorArray()
		var guards: Array[Transform3D] = []
		var z0 := -length * 0.5
		for k in bays + 1:
			var z := z0 + float(k) * BAY_LEN
			for px in [-1.15, -0.04, 0.04, 1.15]:
				posts.append(Transform3D(Basis.from_scale(Vector3(0.1, RACK_H, 0.1)), Vector3(cx + px, RACK_H * 0.5, z)))
			for px in [-1.15, 1.15]:
				guards.append(Transform3D(Basis.from_scale(Vector3(0.22, 0.45, 0.22)), Vector3(cx + px, 0.225, z)))
		for side in [-1.0, 1.0]:
			for lv in LEVELS:
				var y := 0.35 + float(lv) * 1.95
				for b in bays:
					var zc := z0 + (float(b) + 0.5) * BAY_LEN
					for bx in [side * 1.1, side * 0.09]:
						beams.append(Transform3D(Basis.from_scale(Vector3(0.06, 0.14, BAY_LEN - 0.1)), Vector3(cx + bx, y, zc)))
					for slot in 2:
						if rng.randf() > density:
							continue
						var pz := zc + (float(slot) - 0.5) * 1.3
						var px: float = cx + side * 0.6
						pallets.append(Transform3D(Basis.IDENTITY, Vector3(px, y + 0.07, pz)))
						var top := y + 0.07 + 0.14
						var layers := rng.randi_range(1, 3 if quality >= 2 else 2)
						for l in layers:
							var h := rng.randf_range(0.36, 0.56)
							var c: Color = carton[rng.randi() % carton.size()]
							c = c.lightened(rng.randf_range(-0.06, 0.08))
							if quality < 2 or rng.randf() < 0.45:
								boxes.append(Transform3D(Basis.from_scale(Vector3(0.76, h, 1.12)), Vector3(px, top + h * 0.5, pz)))
								box_cols.push_back(c)
							else:
								for half in [-1.0, 1.0]:
									var cc := c.lightened(rng.randf_range(-0.04, 0.04))
									boxes.append(Transform3D(Basis.from_scale(Vector3(0.76, h, 0.55)), Vector3(px, top + h * 0.5, pz + half * 0.29)))
									box_cols.push_back(cc)
							top += h
		var row_node := Node3D.new()
		row_node.name = "Row"
		rack_node.add_child(row_node)
		var small_shadow := quality >= 2
		_mm(row_node, "Posts", BoxMesh.new(), post_mat, posts, PackedColorArray(), true, 150.0)
		_mm(row_node, "Beams", BoxMesh.new(), beam_mat, beams, PackedColorArray(), quality >= 2, 110.0)
		_mm(row_node, "Guards", BoxMesh.new(), hazard, guards, PackedColorArray(), false, 60.0)
		_mm(row_node, "Pallets", get_pallet_mesh(), wood, pallets, PackedColorArray(), small_shadow, 70.0)
		_mm(row_node, "Boxes", BoxMesh.new(), box_material, boxes, box_cols, small_shadow, 70.0 if quality < 3 else 110.0)
		if colliders:
			_static_box(root, "RackBody", Vector3(cx, RACK_H * 0.5, 0.0), Vector3(2.5, RACK_H, length + 0.2))


static func get_pallet_mesh() -> ArrayMesh:
	if _pallet_mesh == null:
		var b := MeshBuilder.new()
		for z in [-0.54, -0.27, 0.0, 0.27, 0.54]:
			b.add_box(Vector3(0.0, 0.129, z), Vector3(0.8, 0.022, 0.1))
		for z in [-0.5, 0.0, 0.5]:
			b.add_box(Vector3(0.0, 0.011, z), Vector3(0.8, 0.022, 0.1))
			for x in [-0.35, 0.0, 0.35]:
				b.add_box(Vector3(x, 0.07, z), Vector3(0.1, 0.096, 0.1))
		# Mesh-Ursprung = Unterkante Palette; Instanz sitzt auf Traversenoberkante (y + 0.07)
		_pallet_mesh = b.build()
	return _pallet_mesh


static func _mm(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D],
		colors: PackedColorArray = PackedColorArray(), cast_shadow: bool = true, view_range: float = 0.0) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
