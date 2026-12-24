class_name Warehouse
extends RefCounted
## Die Lagerhalle (112 x 66 m, Norden = -Z, dazu Auflieger an den Toren im Süden): Hochregale mit Durchfahrten (NW),
## Förderstrecke mit Wendel und großem Bogen (Mitte), Verladebühne mit Rampen (NO), Kühlhaus mit Eisboden (O),
## Packplätze (SW), Tore mit offenen Aufliegern (S), Roboterstrecke (W). 8 nummerierte Sprengkammern.

const HALF_X := 56.0
const HALF_Z := 40.0
const Z0 := -38.0            ## Nordwand
const Z1 := 28.0             ## Südwand; dahinter stehen die Auflieger
const ROOF := 11.8
const OUTSIDE_Y := -1.2      ## Der Lkw-Hof liegt tiefer als der Hallenboden
const GROUND_LAYER := 1 | 16

const DECK_H := 1.2
const DECK := Rect2(32.0, -38.0, 24.0, 18.0)
const RAMP_W := Rect2(24.0, -35.0, 8.0, 6.0)     ## Auffahrt von Westen
const RAMP_S := Rect2(40.0, -20.0, 6.0, 8.0)     ## Auffahrt von Süden
const COLD := Rect2(35.0, -5.0, 21.0, 19.0)      ## Kühlhaus
const COLD_H := 7.6

const STATIONS: Array = [
	[-51.0, -31.3, 0.0], [4.0, -31.3, 0.0], [49.4, -29.5, -PI * 0.5], [49.4, 5.0, -PI * 0.5],
	[47.0, 21.4, PI], [14.5, 0.0, -PI * 0.5], [-6.0, 21.4, PI], [-49.4, 5.0, PI * 0.5]]

## Verladetore an der Südwand: [x, Art] 0 = zu, 1 = offener Auflieger, 2 = offen mit Blick auf den Hof
const DOCKS: Array = [[-45.0, 0], [-37.5, 1], [-30.0, 2], [-18.5, 1], [5.0, 2], [12.5, 1], [20.0, 0], [27.5, 2], [35.0, 0]]
const DOCK_W := 3.0
const DOCK_H := 3.6
const TRAILER_L := 9.6

const OUTLINE: PackedVector2Array = [Vector2(-56, -38), Vector2(56, -38), Vector2(56, 28), Vector2(-56, 28)]
const FRAMES: Array[float] = [-48.0, -32.0, -16.0, 0.0, 16.0, 32.0, 48.0]
const LEVELS: PackedFloat32Array = [0.32, 2.2, 4.1, 5.9, 7.6]


static func height_at(x: float, z: float) -> float:
	if x >= DECK.position.x and z <= DECK.end.y:
		return DECK_H
	if x > RAMP_W.position.x and x < RAMP_W.end.x and z > RAMP_W.position.y and z < RAMP_W.end.y:
		return DECK_H * (x - RAMP_W.position.x) / RAMP_W.size.x
	if x > RAMP_S.position.x and x < RAMP_S.end.x and z >= RAMP_S.position.y and z < RAMP_S.end.y:
		return DECK_H * (RAMP_S.end.y - z) / RAMP_S.size.y
	return 0.0


## Haftung der Räder: auf dem Eis im Kühlhaus rutscht der Wagen.
static func grip_at(x: float, z: float) -> float:
	return 0.32 if COLD.grow(-0.4).has_point(Vector2(x, z)) else 1.0


static func draw_map(rect: Callable, _disc: Callable) -> void:
	for d: Array in DOCKS:
		if d[1] == 1:
			rect.call(d[0] - 1.35, Z1, d[0] + 1.35, Z1 + 10.0, Color(0.20, 0.21, 0.22))
	rect.call(RAMP_W.position.x, RAMP_W.position.y, RAMP_W.end.x, RAMP_W.end.y, Color(0.16, 0.17, 0.18))
	rect.call(RAMP_S.position.x, RAMP_S.position.y, RAMP_S.end.x, RAMP_S.end.y, Color(0.16, 0.17, 0.18))
	rect.call(DECK.position.x, DECK.position.y, DECK.end.x, DECK.end.y, Color(0.21, 0.22, 0.23))
	rect.call(COLD.position.x, COLD.position.y, COLD.end.x, COLD.end.y, Color(0.20, 0.33, 0.40))


static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	Agv.fleet.clear()
	var root := Node3D.new()
	root.name = "Warehouse"
	parent.add_child(root)
	var full: bool = opts.get("full", true)

	_ground(root)
	_outside(root)
	_shell(root)
	_steel(root)
	_docks(root, rng)
	_racks(root, rng)
	_conveyor(root)
	_deck(root, rng)
	_cold_store(root, rng)
	_office(root)
	_packing(root, rng)
	_staging(root, rng)
	_robots(root, rng)
	_services(root)
	var stations := _stations(root)
	var pads: Array[Node3D] = []
	_jumps(root, pads)
	if full:
		_loose_props(root, rng)
	_lights(root)

	var spawn := Vector3(-1.0, 0.0, 1.0)
	var spots := _spots(rng, pads)
	if full:
		spots = Maps.nav().reachable_only(spawn, spots)
	return {"stations": stations, "spots": spots, "pads": pads, "spawn": spawn, "spawn_yaw": PI * 0.5, "root": root}


# --- Boden und Umgebung ------------------------------------------------------------------

static func floor_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hall_ground.gdshader")
	for a: Array in [["c_c", "gar", "c"], ["c_n", "gar", "n"], ["c_r", "gar", "r"], ["g_c", "green", "c"]]:
		m.set_shader_parameter(a[0], YardKit.tex(a[1], a[2]))
	m.set_shader_parameter("mask", load("res://assets/t/hall/mask.png"))
	m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
	m.set_shader_parameter("half_size", Vector2(HALF_X, HALF_Z))
	m.set_shader_parameter("ice_rect", Vector4(COLD.position.x, COLD.position.y, COLD.end.x, COLD.end.y))
	m.set_shader_parameter("simple", Settings.lvl("tex") == 0)
	return m


static func _ground(root: Node3D) -> void:
	var g := MeshInstance3D.new()
	g.name = "Floor"
	var bm := BoxMesh.new()
	bm.size = Vector3(HALF_X * 2 + 0.6, 1.3, Z1 - Z0 + 0.6)
	g.mesh = bm
	g.position = Vector3(0, -0.65, (Z0 + Z1) * 0.5)
	g.material_override = floor_material()
	g.layers = GROUND_LAYER
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(g)
	YardKit.box_body(root, Vector3(0, -1.0, 0), Vector3(HALF_X * 2 + 8, 2.0, HALF_Z * 2 + 8))


## Lkw-Hof und Gewerbegebiet: durch Tore, Fenster und Lichtbänder zu sehen.
static func _outside(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Outside"
	n.position.y = OUTSIDE_Y
	root.add_child(n)
	var gm := Yard.ground_material()
	gm.set_shader_parameter("half_size", Vector2(0.001, 0.001))
	gm.set_shader_parameter("dry_rect", Vector4(-56, -38, 56, 28))
	for q: Array in [[0.0, 129.0, 420.0, 201.0], [0.0, -124.0, 420.0, 171.0], [-133.5, -5.0, 154.0, 67.0], [133.5, -5.0, 154.0, 67.0]]:
		var g := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(q[2], 0.6, q[3])
		g.mesh = bm
		g.position = Vector3(q[0], -0.3, q[1])
		g.material_override = gm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(g)
	Yard._skyline(n)
	Yard._slab_wall(n, Vector2(-80, 54), Vector2(80, 54), 2.6)
	var cols: Array[Color] = [Color(0.05, 0.13, 0.25), Color(0.50, 0.49, 0.46), Color(0.35, 0.06, 0.04), Color(0.09, 0.22, 0.16)]
	for q: Array in [[-86.0, 6.0, 1.2, 0, 9], [-78.0, -14.0, 1.5, 1, 0], [-84.0, 26.0, 1.0, 2, 3], [-8.0, 46.0, 0.2, 3, 5], [27.0, 47.0, 0.05, 0, 12], [52.0, 45.0, -0.2, 1, 1]]:
		var t := Node3D.new()
		t.position = Vector3(q[0], 0, q[1])
		t.rotation.y = q[2]
		n.add_child(t)
		_truck_trailer(t, cols[q[3]], q[4], float(q[0]))


static func _truck_trailer(t: Node3D, c: Color, logo: int, seed_v: float) -> void:
	var g := Geo.new()
	for sz: float in [-0.45, 0.45]:
		g.box(Vector3(0, 0.98, sz), Vector3(6.6, 0.24, 0.12))
	for sz: float in [-0.7, 0.7]:
		g.box(Vector3(-2.3, 0.5, sz), Vector3(0.14, 1.0, 0.14))
	for ax: float in [1.3, 2.55]:
		for sz: float in [-1.0, 1.0]:
			g.tube(Vector3(ax, 0.5, sz * 0.8), Vector3(ax, 0.5, sz * 1.12), 0.5, 0.5, 20, true)
	YardKit.inst(t, g.commit(null, Mats.std(Color(0.03, 0.03, 0.033), 0.7)), Transform3D.IDENTITY)
	YardKit.container(t, YardKit.at(0, 1.1, 0), c, logo, seed_v, 0.25)


# --- Hülle: Wände, Dach, Lichtbänder ---------------------------------------------------------

## Wand entlang lokal X (0..l), Innenseite = lokal +Z. openings = [[Mitte, Breite, Höhe], ...] nach x sortiert.
static func _wall(root: Node3D, xf: Transform3D, l: float, openings: Array) -> void:
	var pl := Geo.new()    # Betonsockel
	var pn := Geo.new()    # Sandwichpaneele
	var fr := Geo.new()    # Fensterband: Rahmen
	var gl := Geo.new()
	var ph := 1.1
	var b0 := 8.2
	var b1 := 9.8
	var seg := func(x0: float, x1: float, y0: float) -> void:
		if x1 - x0 < 0.02:
			return
		var cx := (x0 + x1) * 0.5
		if y0 < ph:
			pl.box(Vector3(cx, ph * 0.5, -0.14), Vector3(x1 - x0, ph, 0.36), Basis.IDENTITY, Vector2(x0, 0))
			y0 = ph
		pn.box(Vector3(cx, (y0 + b0) * 0.5, -0.15), Vector3(x1 - x0, b0 - y0, 0.24), Basis.IDENTITY, Vector2(x0, y0))
	var x := 0.0
	for o: Array in openings:
		seg.call(x, o[0] - o[1] * 0.5, 0.0)
		seg.call(o[0] - o[1] * 0.5, o[0] + o[1] * 0.5, o[2])
		x = o[0] + o[1] * 0.5
	seg.call(x, l, 0.0)
	pn.box(Vector3(l * 0.5, (b1 + ROOF + 0.3) * 0.5, -0.15), Vector3(l, ROOF + 0.3 - b1, 0.24), Basis.IDENTITY, Vector2(0, b1))
	gl.box(Vector3(l * 0.5, (b0 + b1) * 0.5, -0.15), Vector3(l, b1 - b0, 0.03))
	var cnt := int(l / 2.0)
	for i in cnt + 1:
		fr.box(Vector3(l * i / cnt, (b0 + b1) * 0.5, -0.13), Vector3(0.06, b1 - b0, 0.1))
	for y: float in [b0, (b0 + b1) * 0.5, b1]:
		fr.box(Vector3(l * 0.5, y, -0.13), Vector3(l, 0.06, 0.12))
	var bd := Geo.new()  # Farbband in Firmenblau über den Toren
	bd.box(Vector3(l * 0.5, 7.55, -0.022), Vector3(l, 0.55, 0.03))
	HallKit.paint_mesh(root, bd, Color(0.02, 0.09, 0.24), 0.02, xf, 0.3, false)
	bd = Geo.new()
	bd.box(Vector3(l * 0.5, 7.15, -0.022), Vector3(l, 0.14, 0.03))
	HallKit.paint_mesh(root, bd, Color(0.66, 0.30, 0.01), 0.02, xf, 0.3, false)
	YardKit.inst(root, pl.commit(null, YardKit.pbr("brush", 0.4, Color(1.7, 1.75, 1.8), 0, 1.0, 0.0)), xf)
	YardKit.inst(root, pn.commit(null, HallKit.panel(0.42, Color(0.86, 0.89, 0.92))), xf)
	YardKit.inst(root, fr.commit(null, Mats.std(Color(0.30, 0.32, 0.34), 0.5, 0.3)), xf)
	YardKit.inst(root, gl.commit(null, glass()), xf, null, false)


static func glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.80, 0.86, 0.88, 0.16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.12
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _shell(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Shell"
	root.add_child(n)
	var w := HALF_X * 2.0
	var d := Z1 - Z0
	_wall(n, Transform3D(Basis.IDENTITY, Vector3(-HALF_X, 0, Z0)), w, [])
	var ops: Array = []
	for k in range(DOCKS.size() - 1, -1, -1):
		ops.append([HALF_X - float(DOCKS[k][0]), DOCK_W, DOCK_H])
	_wall(n, Transform3D(Basis(Vector3.UP, PI), Vector3(HALF_X, 0, Z1)), w, ops)
	_wall(n, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF_X, 0, Z1)), d, [[Z1 - 19.0, 7.0, 5.2]])  # großes Tor im Westen
	_wall(n, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF_X, 0, Z0)), d, [])
	# Kollision
	var t := 1.0
	YardKit.box_body(n, Vector3(0, 6, Z0 - t * 0.5), Vector3(w + 4, 14, t))
	YardKit.box_body(n, Vector3(-HALF_X - t * 0.5, 6, 0), Vector3(t, 14, HALF_Z * 2 + 4))
	YardKit.box_body(n, Vector3(HALF_X + t * 0.5, 6, 0), Vector3(t, 14, HALF_Z * 2 + 4))
	var x := -HALF_X
	for q: Array in DOCKS + [[HALF_X + DOCK_W * 0.5, 1]]:
		if q[1] != 1:
			continue
		var x1: float = float(q[0]) - DOCK_W * 0.5
		YardKit.box_body(n, Vector3((x + x1) * 0.5, 6, Z1 + 0.5), Vector3(x1 - x, 14, 1.0))
		Maps.solid((x + x1) * 0.5, Z1 + 6.0, (x1 - x) * 0.5 + 0.1, 6.0, 0.0, "wall")
		if q[0] < HALF_X:
			YardKit.box_body(n, Vector3(q[0], DOCK_H + 4.7, Z1 + 0.5), Vector3(DOCK_W, 9.0, 1.0))
		x = float(q[0]) + DOCK_W * 0.5
	# Dach mit sechs Lichtbändern
	var rf := Geo.new()
	var gl := Geo.new()
	var cb := Geo.new()
	var sw := 2.6
	var zs: Array = [[-34.5, -8.0], [-2.0, 24.5]]
	var xa := -HALF_X - 0.5
	for i in 7:
		var xc := -40.0 + i * 16.0
		var xb := xc - sw * 0.5 if i < 6 else HALF_X + 0.5
		rf.box(Vector3((xa + xb) * 0.5, ROOF + 0.2, (Z0 + Z1) * 0.5), Vector3(xb - xa, 0.36, d + 1.0), Basis.IDENTITY, Vector2(xa, 0))
		if i < 6:
			var za := Z0 - 0.5
			for q: Array in zs + [[Z1 + 0.5, Z1 + 0.5]]:
				rf.box(Vector3(xc, ROOF + 0.2, (za + float(q[0])) * 0.5), Vector3(sw, 0.36, float(q[0]) - za), Basis.IDENTITY, Vector2(xb, za))
				za = q[1]
				if q[1] > Z1:
					break
				var zc := (float(q[0]) + float(q[1])) * 0.5
				var zl := float(q[1]) - float(q[0])
				gl.box(Vector3(xc, ROOF + 0.55, zc), Vector3(sw + 0.2, 0.03, zl))
				for s: float in [-1.0, 1.0]:
					cb.box(Vector3(xc + s * (sw * 0.5 + 0.03), ROOF + 0.28, zc), Vector3(0.06, 0.6, zl))
					cb.box(Vector3(xc, ROOF + 0.28, zc + s * zl * 0.5), Vector3(sw, 0.6, 0.06))
				for k in 11:
					cb.box(Vector3(xc, ROOF + 0.55, float(q[0]) + zl * k / 10.0), Vector3(sw + 0.1, 0.07, 0.05))
		xa = xb + sw
	YardKit.inst(n, rf.commit(null, YardKit.pbr("corr", 0.5, Color(0.80, 0.84, 0.92), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	YardKit.inst(n, cb.commit(null, Mats.std(Color(0.62, 0.64, 0.66), 0.5)), Transform3D.IDENTITY)
	YardKit.inst(n, gl.commit(null, glass()), Transform3D.IDENTITY, null, false)
	# Großes Tor im Westen: hochgezogen, Schranke davor
	HallKit.dock_door(n, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF_X, 0, 19.0)), 7.0, 5.2, 0.97, 0)
	var bar := Geo.new()
	for z: float in [15.8, 22.2]:
		bar.box(Vector3(-55.3, 0.5, z), Vector3(0.16, 1.0, 0.16))
	bar.box(Vector3(-55.3, 0.9, 19.0), Vector3(0.08, 0.14, 6.6))
	bar.box(Vector3(-55.3, 0.5, 19.0), Vector3(0.05, 0.08, 6.4))
	HallKit.paint_mesh(n, bar, Color(0.55, 0.04, 0.03), 0.2)
	Maps.solid(-55.3, 19.0, 0.5, 3.6, 0.0, "low")


## Stützen, Fachwerkträger, Pfetten.
static func _steel(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Steel"
	root.add_child(n)
	var g := Geo.new()
	g.rust = 0.05
	var gd := Geo.new()
	gd.rust = 0.35
	var bot := ROOF - 1.75
	var top := ROOF - 0.16
	for x in FRAMES:
		for z: float in [Z0 + 0.3, -16.0, 14.0, Z1 - 0.3]:
			var on_deck := height_at(x, z) > 0.5
			Yard._hbeam(g, Vector3(x, 0, z), bot + 0.1, 0.34)
			if z == -16.0 or z == 14.0:
				YardKit.box_body(n, Vector3(x, 4, z), Vector3(0.44, 8, 0.44))
				if not (x == 48.0 and z == 14.0):
					Maps.solid(x, z, 0.3, 0.3, 0.0, "low", Color(0.7, 0.55, 0.2))
				gd.box(Vector3(x, 0.6, z), Vector3(0.52, 1.2, 0.52))
			elif on_deck:
				pass
		for y: float in [bot, top]:
			g.box(Vector3(x, y, (Z0 + Z1) * 0.5), Vector3(0.22, 0.16, Z1 - Z0))
		var cnt := 30
		for i in cnt:
			var za := lerpf(Z0, Z1, float(i) / cnt)
			var zb := lerpf(Z0, Z1, float(i + 1) / cnt)
			var up := i % 2 == 0
			g.tube(Vector3(x, bot if up else top, za), Vector3(x, top if up else bot, zb), 0.05, 0.05, 4)
	for i in 15:
		var z := lerpf(Z0 + 0.6, Z1 - 0.6, i / 14.0)
		g.box(Vector3(0, ROOF - 0.07, z), Vector3(HALF_X * 2, 0.16, 0.08))
	for z: float in [-16.0, 14.0]:
		g.box(Vector3(0, bot + 0.02, z), Vector3(HALF_X * 2, 0.24, 0.14))
	HallKit.paint_mesh(n, g, Color(0.40, 0.43, 0.46), 0.1)
	HallKit.paint_mesh(n, gd, HallKit.YELLOW, 0.4)


# --- Süden: Verladetore mit Aufliegern ------------------------------------------------------------

static func _docks(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Docks"
	root.add_child(n)
	for i in DOCKS.size():
		var x: float = DOCKS[i][0]
		var kind: int = DOCKS[i][1]
		var xf := Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, Z1))
		HallKit.dock_door(n, xf, DOCK_W, DOCK_H, 0.0 if kind == 0 else 0.97, i + 1)
		if kind == 1:
			HallKit.trailer_box(n, xf, TRAILER_L, 2.6, 2.9)
			for s: float in [-1.0, 1.0]:
				Maps.solid(x + s * 1.42, Z1 + 5.0, 0.08, 5.0, 0.0, "cont", Color(0.5, 0.52, 0.54))
			var fillg := Geo.new()  # Blech zwischen Tor und Aufliegerdach
			fillg.box(Vector3(x, 3.25, Z1 + 0.2), Vector3(DOCK_W, 0.72, 0.1))
			YardKit.inst(n, fillg.commit(null, Mats.rubber()), Transform3D.IDENTITY)
			var pal: Array[Transform3D] = []
			var boxes: Array[Transform3D] = []
			var cols := PackedColorArray()
			for sx: float in [-0.62, 0.62]:
				Yard._pallet_load(n, Vector3(x + sx, 0, Z1 + 9.2), rng.randf_range(-0.05, 0.05), rng, pal, boxes, cols, false, 1.9)
			Yard._flush_pallets(n, pal, boxes, cols)
			YardKit.box_body(n, Vector3(x, 0.9, Z1 + 9.3), Vector3(2.4, 1.8, 1.3))
			Maps.solid(x, Z1 + 9.3, 1.3, 0.7, 0.0, "low")
		elif kind == 2:  # offen: Absturzsicherung
			var bar := Geo.new()
			for y: float in [0.45, 0.95]:
				bar.tube(Vector3(x - 1.75, y, Z1 - 0.34), Vector3(x + 1.75, y, Z1 - 0.34), 0.035, 0.035, 10)
			for s: float in [-1.75, 1.75]:
				bar.box(Vector3(x + s, 0.55, Z1 - 0.34), Vector3(0.1, 1.1, 0.1))
			HallKit.paint_mesh(n, bar, Color(0.60, 0.05, 0.03), 0.15)


# --- Nordwesten: Hochregale ------------------------------------------------------------------------

static func _racks(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Racks"
	root.add_child(n)
	var top := 8.9
	var list: Array = []
	list.append([HallKit.rack(n, Vector2(-45.0, -24.5), 0.0, 7, LEVELS, top, [3]), 7, [3]])
	list.append([HallKit.rack(n, Vector2(-37.5, -24.5), 0.0, 7, LEVELS, top, [3]), 7, [3]])
	list.append([HallKit.rack(n, Vector2(-41.5, -10.0), PI * 0.5, 6, LEVELS, top, [1, 4]), 6, [1, 4]])
	HallKit.stock(list, LEVELS, rng)
	# Gassenschilder
	for q: Array in [["A", -45.0, -14.6], ["B", -37.5, -14.6]]:
		var g := Geo.new()
		g.box(Vector3(q[1], 6.6, q[2]), Vector3(1.1, 1.3, 0.05))
		HallKit.paint_mesh(n, g, HallKit.BLUE, 0.05, Transform3D.IDENTITY, 0.3)
		HallKit.label(n, q[0], Transform3D(Basis.IDENTITY, Vector3(q[1], 6.6, float(q[2]) + 0.035)), 0.95, Color(0.9, 0.9, 0.88))


# --- Mitte: Förderstrecke mit Wendel ------------------------------------------------------------------

const BELT_W := 0.78
const BELT_LOW := 0.86
const BELT_HIGH := 4.9


static func _conveyor(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Conveyor"
	root.add_child(n)
	var ln := HallKit.Line.new()
	ln.start(Vector3(-14.0, BELT_HIGH, Z0 - 1.2)).to(Vector3(-14.0, BELT_HIGH, -14.0)).arc(-10.0, -14.0, 4.0, 180.0, 90.0, BELT_HIGH).to(Vector3(0.0, BELT_HIGH, -10.0))
	var s0 := ln.pts.size()
	ln.arc(0.0, -8.0, 2.0, -90.0, -90.0 + 360.0 * 4, BELT_LOW)
	var s1 := ln.pts.size()
	ln.to(Vector3(18.0, BELT_LOW, -10.0)).arc(18.0, 0.0, 10.0, -90.0, 90.0, BELT_LOW).to(Vector3(-2.0, BELT_LOW, 10.0))
	ln.to(Vector3(-16.0, BELT_HIGH, 10.0)).to(Vector3(-21.0, BELT_HIGH, 10.0)).arc(-21.0, 14.0, 4.0, -90.0, -180.0, BELT_HIGH).to(Vector3(-25.0, BELT_HIGH, Z1 + 1.2))
	HallKit.conveyor(n, ln, BELT_W, ROOF - 0.2, Vector2i(s0 - 1, s1 - 1))
	var pc := Parcels.new()
	n.add_child(pc)
	pc.setup(ln.pts, BELT_W)

	# Mast der Wendel, Grundrahmen, Schutzgitter
	var g := Geo.new()
	g.tube(Vector3(0, 0, -8), Vector3(0, 6.0, -8), 0.34, 0.34, 28, true)
	g.lathe(PackedVector2Array([Vector2(1.1, 0.0), Vector2(1.1, 0.08), Vector2(0.5, 0.14), Vector2(0.36, 0.5)]), 28, Vector3(0, 0, -8))
	g.box(Vector3(0, 6.1, -8), Vector3(0.7, 0.5, 0.7))
	for i in 16:  # Ausleger unter den Lagen
		var a := deg_to_rad(-90.0 + i * 90.0)
		var y := lerpf(BELT_HIGH, BELT_LOW, i / 16.0) - 0.17
		var d := Vector3(cos(a), 0, sin(a))
		g.box(Vector3(0, y, -8) + d * 1.3, Vector3(2.3, 0.07, 0.07), Basis(Vector3.UP, -a))
	HallKit.paint_mesh(n, g, Color(0.62, 0.63, 0.62), 0.08)
	YardKit.cyl_body(n, Vector3(0, 0, -8), 2.55, 5.4)
	for k in 2:
		Maps.solid(0, -8, 2.45, 1.4, k * PI * 0.5, "tank" if k == 0 else "", Color(0.35, 0.42, 0.52))
	Maps.solid(0, -8, 1.95, 1.95, PI * 0.25, "", Color(0.35, 0.42, 0.52))

	# Kollision der bodennahen Strecke
	var col := Color(0.16, 0.33, 0.55)
	var hh := 1.02
	YardKit.box_body(n, Vector3(9.5, hh * 0.5, -10.0), Vector3(17.4, hh, 0.95))
	Maps.solid(9.5, -10.0, 8.7, 0.5, 0.0, "low", col)
	for i in 14:
		var a := deg_to_rad(-90.0 + (i + 0.5) * 180.0 / 14.0)
		var c := Vector3(18.0 + cos(a) * 10.0, hh * 0.5, sin(a) * 10.0)
		YardKit.box_body(n, c, Vector3(0.95, hh, 2.36), -a)
		Maps.solid(c.x, c.z, 0.5, 1.18, -a, "low", col)
	YardKit.box_body(n, Vector3(8.0, hh * 0.5, 10.0), Vector3(20.4, hh, 0.95))
	Maps.solid(5.0, 10.0, 13.4, 0.5, 0.0, "low", col)
	# ansteigendes Stück: bis dort, wo man darunter durchpasst
	for i in 4:
		var xa := -2.0 - i * 1.6
		var y := lerpf(BELT_LOW, BELT_HIGH, (i + 0.8) * 1.6 / 14.0) + 0.1
		YardKit.box_body(n, Vector3(xa - 0.8, y * 0.5, 10.0), Vector3(1.62, y, 0.95))

	# Scannertor über dem Band
	for q: Array in [[7.0, -10.0], [4.0, 10.0]]:
		var p := Geo.new()
		for s: float in [-1.0, 1.0]:
			p.box(Vector3(q[0], 0.95, q[1] + s * 0.56), Vector3(0.7, 1.9, 0.1))
		p.box(Vector3(q[0], 1.86, q[1]), Vector3(0.7, 0.16, 1.22))
		HallKit.paint_mesh(n, p, Color(0.60, 0.33, 0.02), 0.05, Transform3D.IDENTITY, 0.4)
		var e := Geo.new()
		e.box(Vector3(q[0], 1.775, q[1]), Vector3(0.025, 0.012, 0.95))
		YardKit.inst(n, e.commit(null, YardKit.glow(Color(1.0, 0.03, 0.02), 9.0)), Transform3D.IDENTITY, null, false)
		var sc := Geo.new()
		sc.box(Vector3(q[0], 1.45, float(q[1]) + (0.63 if q[1] > 0 else -0.63)), Vector3(0.42, 0.28, 0.03))
		YardKit.inst(n, sc.commit(null, YardKit.glow(Color(0.10, 0.45, 0.30), 1.4)), Transform3D.IDENTITY, null, false)
	# Wandausschnitte
	for q: Array in [[-14.0, Z0 + 0.03], [-25.0, Z1 - 0.03]]:
		var h := Geo.new()
		h.box(Vector3(q[0], BELT_HIGH + 0.25, q[1]), Vector3(1.3, 1.1, 0.04))
		YardKit.inst(n, h.commit(null, Mats.std(Color(0.012, 0.012, 0.014), 0.95)), Transform3D.IDENTITY)
		var fr := Geo.new()
		for s: float in [-1.0, 1.0]:
			fr.box(Vector3(q[0] + s * 0.68, BELT_HIGH + 0.25, q[1]), Vector3(0.1, 1.3, 0.16))
			fr.box(Vector3(q[0], BELT_HIGH + 0.25 + s * 0.6, q[1]), Vector3(1.46, 0.1, 0.16))
		HallKit.paint_mesh(n, fr, HallKit.YELLOW, 0.2)


# --- Nordosten: Verladebühne --------------------------------------------------------------------------

static func _deck(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Deck"
	root.add_child(n)
	var h := DECK_H
	var x0 := DECK.position.x
	var x1 := DECK.end.x
	var z0 := DECK.position.y
	var z1 := DECK.end.y
	var top := Geo.new()
	var side := Geo.new()
	top.quad(Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3.UP)
	side.quad(Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(x0, h, z1), Vector3(x0, h, z0), Vector3.LEFT)
	side.quad(Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, h, z1), Vector3(x0, h, z1), Vector3.BACK)
	# Auffahrt West
	var a := RAMP_W
	top.quad(Vector3(a.position.x, 0, a.position.y), Vector3(a.position.x, 0, a.end.y), Vector3(a.end.x, h, a.end.y), Vector3(a.end.x, h, a.position.y), Vector3(-h, a.size.x, 0).normalized())
	for z: float in [a.position.y, a.end.y]:
		side.tri(Vector3(a.position.x, 0, z), Vector3(a.end.x, 0, z), Vector3(a.end.x, h, z), Vector3.FORWARD if z == a.position.y else Vector3.BACK)
	YardKit.wedge_collider(PackedVector3Array([Vector3(a.position.x, 0, a.position.y), Vector3(a.position.x, 0, a.end.y), Vector3(a.end.x, h, a.position.y), Vector3(a.end.x, h, a.end.y), Vector3(a.end.x, 0, a.position.y), Vector3(a.end.x, 0, a.end.y)]), n)
	# Auffahrt Süd
	var b := RAMP_S
	top.quad(Vector3(b.position.x, 0, b.end.y), Vector3(b.end.x, 0, b.end.y), Vector3(b.end.x, h, b.position.y), Vector3(b.position.x, h, b.position.y), Vector3(0, b.size.y, h).normalized())
	for x: float in [b.position.x, b.end.x]:
		side.tri(Vector3(x, 0, b.end.y), Vector3(x, 0, b.position.y), Vector3(x, h, b.position.y), Vector3.LEFT if x == b.position.x else Vector3.RIGHT)
	YardKit.wedge_collider(PackedVector3Array([Vector3(b.position.x, 0, b.end.y), Vector3(b.end.x, 0, b.end.y), Vector3(b.position.x, h, b.position.y), Vector3(b.end.x, h, b.position.y), Vector3(b.position.x, 0, b.position.y), Vector3(b.end.x, 0, b.position.y)]), n)
	var tm := YardKit.inst(n, top.commit(null, floor_material()), Transform3D.IDENTITY)
	tm.layers = GROUND_LAYER
	YardKit.inst(n, side.commit(null, YardKit.pbr("slab", 0.42, Color(0.92, 0.91, 0.89), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	YardKit.box_body(n, Vector3((x0 + x1) * 0.5, h * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, h, z1 - z0))
	# Kanten für Wegfindung und Karte
	Maps.solid(x0, (z0 + a.position.y) * 0.5, 0.06, (a.position.y - z0) * 0.5, 0.0, "edge")
	Maps.solid(x0, (a.end.y + z1) * 0.5, 0.06, (z1 - a.end.y) * 0.5, 0.0, "edge")
	Maps.solid((x0 + b.position.x) * 0.5, z1, (b.position.x - x0) * 0.5, 0.06, 0.0, "edge")
	Maps.solid((b.end.x + x1) * 0.5, z1, (x1 - b.end.x) * 0.5, 0.06, 0.0, "edge")
	for z: float in [a.position.y, a.end.y]:
		Maps.solid(a.get_center().x, z, a.size.x * 0.5, 0.06, 0.0, "edge")
	for x: float in [b.position.x, b.end.x]:
		Maps.solid(x, b.get_center().y, 0.06, b.size.y * 0.5, 0.0, "edge")
	# Stahlkante mit Warnfarbe, Rammpuffer
	var st := Geo.new()
	st.rust = 0.5
	st.box(Vector3((x0 + b.position.x) * 0.5, h - 0.07, z1 + 0.006), Vector3(b.position.x - x0, 0.15, 0.02))
	st.box(Vector3((b.end.x + x1) * 0.5, h - 0.07, z1 + 0.006), Vector3(x1 - b.end.x, 0.15, 0.02))
	st.box(Vector3(x0 - 0.006, h - 0.07, (a.end.y + z1) * 0.5), Vector3(0.02, 0.15, z1 - a.end.y))
	HallKit.paint_mesh(n, st, HallKit.YELLOW, 0.4)
	var ru := Geo.new()
	for x: float in [33.5, 35.5, 37.5, 48.5, 50.5, 52.5, 54.5]:
		ru.box(Vector3(x, 0.7, z1 + 0.08), Vector3(0.26, 0.46, 0.14))
	YardKit.inst(n, ru.commit(null, Mats.rubber()), Transform3D.IDENTITY)
	# Geländer an den Auffahrten
	var rl := Geo.new()
	for z: float in [a.position.y - 0.05, a.end.y + 0.05]:
		for i in 5:
			var f := i / 4.0
			var p := Vector3(lerpf(a.position.x, a.end.x, f), h * f, z)
			rl.tube(p, p + Vector3(0, 1.0, 0), 0.024, 0.024, 8)
		for y: float in [0.5, 1.0]:
			rl.tube(Vector3(a.position.x, y, z), Vector3(a.end.x, h + y, z), 0.022, 0.022, 8)
	HallKit.paint_mesh(n, rl, HallKit.YELLOW, 0.15)
	# Ware auf der Bühne: Rollwagen, Paletten, Hubwagen
	var cages: Array[Transform3D] = []
	for i in 6:
		cages.append(YardKit.at(34.0 + i * 0.92, h, -37.0 + (i % 2) * 0.05, PI + 0.04 * sin(i * 3.0)))
	YardKit.multi(n, "Cages", HallKit.cage_mesh(), null, cages)
	YardKit.box_body(n, Vector3(36.3, h + 0.85, -37.0), Vector3(5.6, 1.7, 0.8))
	Maps.solid(36.3, -37.0, 2.8, 0.45, 0.0, "low")
	_pallets(n, rng, [[54.9, -37.0, 0.0], [53.9, -37.0, 0.05], [52.9, -37.1, 0.0], [54.8, -21.4, 1.57], [53.2, -21.3, 1.6], [33.4, -26.6, 0.1], [33.5, -25.0, 0.0]], h)
	Yard._place(n, "htruck", 41.0, -36.6, 0.3, "", 1.0, h)
	Yard._place(n, "scart", 45.0, -36.9, 0.05, "", 1.0, h)
	_forklift(n, 39.4, -23.2, 1.1, Color(0.62, 0.22, 0.01), h, 0.5)
	# Podest vor der Auffahrt: Batterieladestation
	for i in 3:
		var bx := Geo.new()
		bx.box(Vector3(15.0 + i * 1.5, 0.8, Z0 + 0.45), Vector3(0.75, 1.6, 0.55))
		HallKit.paint_mesh(n, bx, Color(0.10, 0.28, 0.12), 0.08)
		var sc := Geo.new()
		sc.box(Vector3(15.0 + i * 1.5, 1.3, Z0 + 0.73), Vector3(0.4, 0.2, 0.01))
		YardKit.inst(n, sc.commit(null, YardKit.glow(Color(0.15, 0.9, 0.35) if i != 1 else Color(1.0, 0.55, 0.05), 1.6)), Transform3D.IDENTITY, null, false)
	YardKit.box_body(n, Vector3(16.5, 0.8, Z0 + 0.45), Vector3(3.9, 1.6, 0.6))
	Maps.solid(16.5, Z0 + 0.45, 2.0, 0.35, 0.0, "low")
	_forklift(n, 15.4, -34.6, 0.05, Color(0.72, 0.42, 0.01), 0.0, 0.1)
	_forklift(n, 20.6, -34.4, -0.35, Color(0.72, 0.42, 0.01), 0.0, 0.1)


static func _forklift(n: Node3D, x: float, z: float, yaw: float, c: Color, y: float, lift: float) -> void:
	HallKit.forklift(n, YardKit.at(x, y, z, yaw), c, lift)
	var b := Basis(Vector3.UP, yaw)
	var c1 := b * Vector3(0, 0, 0.05)
	YardKit.box_body(n, Vector3(x, y + 1.0, z) + c1, Vector3(1.15, 2.0, 2.6), yaw)
	var c2 := b * Vector3(0, 0, -1.75)
	YardKit.box_body(n, Vector3(x, y + 0.2 + lift, z) + c2, Vector3(0.75, 0.4, 1.1), yaw)
	var c3 := b * Vector3(0, 0, -0.5)
	Maps.solid(x + c3.x, z + c3.z, 0.65, 1.85, yaw, "low", Color(0.75, 0.42, 0.05))


## Paletten auf dem Boden (y = Standhöhe): Kollision, Karte, gesammelte Kartons. list = [[x, z, Drehung], ...]
static func _pallets(n: Node3D, rng: RandomNumberGenerator, list: Array, y: float = 0.0, max_h: float = 1.7) -> void:
	var pal: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var cols := PackedColorArray()
	var film: Array[Transform3D] = []
	for q: Array in list:
		var wrapped := rng.randf() < 0.5
		var h := Yard._pallet_load(n, Vector3(q[0], y, q[1]), q[2], rng, pal, boxes, cols, not wrapped, max_h)
		YardKit.box_body(n, Vector3(q[0], y + h * 0.5, q[1]), Vector3(0.84, h, 1.24), q[2])
		Maps.solid(q[0], q[1], 0.42, 0.62, q[2], "low", Color(0.62, 0.46, 0.3))
		if wrapped:
			film.append(Transform3D(Basis(Vector3.UP, q[2]) * Basis.from_scale(Vector3(0.80, h - 0.10, 1.18)), Vector3(q[0], y + (h + 0.11) * 0.5, q[1])))
	Yard._flush_pallets(n, pal, boxes, cols)
	if not film.is_empty() and Settings.lvl("detail") >= 1:
		var fm := ShaderMaterial.new()
		fm.shader = load("res://shaders/stretch_film.gdshader")
		YardKit.multi(n, "Film", BoxMesh.new(), fm, film, PackedColorArray(), false, 45.0)


# --- Osten: Kühlhaus --------------------------------------------------------------------------------------

static func _cold_store(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "ColdStore"
	root.add_child(n)
	var x0 := COLD.position.x
	var x1 := COLD.end.x
	var z0 := COLD.position.y
	var z1 := COLD.end.y
	var g := Geo.new()
	var t := 0.24
	var h := COLD_H
	# Westwand mit Tor (z 1..7), Südwand mit Tor (x 40..45), Nordwand, Decke
	var dh := 4.3
	g.box(Vector3(x0, h * 0.5, (z0 + 1.0) * 0.5), Vector3(t, h, 1.0 - z0))
	g.box(Vector3(x0, h * 0.5, (7.0 + z1) * 0.5), Vector3(t, h, z1 - 7.0))
	g.box(Vector3(x0, (dh + h) * 0.5, 4.0), Vector3(t, h - dh, 6.0))
	g.box(Vector3((x0 + 40.0) * 0.5, h * 0.5, z1), Vector3(40.0 - x0, h, t))
	g.box(Vector3((45.0 + x1) * 0.5, h * 0.5, z1), Vector3(x1 - 45.0, h, t))
	g.box(Vector3(42.5, (dh + h) * 0.5, z1), Vector3(5.0, h - dh, t))
	g.box(Vector3((x0 + x1) * 0.5, h * 0.5, z0), Vector3(x1 - x0, h, t))
	g.box(Vector3((x0 + x1) * 0.5, h + 0.12, (z0 + z1) * 0.5), Vector3(x1 - x0 + t, t, z1 - z0 + t))
	var wm := HallKit.panel(0.30, Color(0.98, 1.0, 1.0), 0.35)
	YardKit.inst(n, g.commit(null, wm), Transform3D.IDENTITY)
	for q: Array in [[Vector3(x0, 4, (z0 + 1.0) * 0.5), Vector3(0.4, 8, 1.0 - z0)], [Vector3(x0, 4, (7.0 + z1) * 0.5), Vector3(0.4, 8, z1 - 7.0)],
			[Vector3((x0 + 40.0) * 0.5, 4, z1), Vector3(40.0 - x0, 8, 0.4)], [Vector3((45.0 + x1) * 0.5, 4, z1), Vector3(x1 - 45.0, 8, 0.4)], [Vector3((x0 + x1) * 0.5, 4, z0), Vector3(x1 - x0, 8, 0.4)],
			[Vector3(x0, 6.2, 4.0), Vector3(0.4, 3.6, 6.0)], [Vector3(42.5, 6.2, z1), Vector3(5.0, 3.6, 0.4)], [Vector3((x0 + x1) * 0.5, h + 0.2, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.4, z1 - z0)]]:
		var c: Vector3 = q[0]
		var s: Vector3 = q[1]
		YardKit.box_body(n, c, s)
		if s.y == 8.0:
			Maps.solid(c.x, c.z, s.x * 0.5, s.z * 0.5, 0.0, "wall", Color(0.75, 0.82, 0.86))
	# Torrahmen, Vorhänge, Schriftzug
	var fr := Geo.new()
	for z: float in [1.0, 7.0]:
		fr.box(Vector3(x0, dh * 0.5, z), Vector3(0.42, dh, 0.2))
	fr.box(Vector3(x0, dh + 0.08, 4.0), Vector3(0.42, 0.2, 6.2))
	for x: float in [40.0, 45.0]:
		fr.box(Vector3(x, dh * 0.5, z1), Vector3(0.2, dh, 0.42))
	fr.box(Vector3(42.5, dh + 0.08, z1), Vector3(5.2, 0.2, 0.42))
	YardKit.inst(n, fr.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	HallKit.curtain(n, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x0, 0, 4.0)), 5.8, dh)
	HallKit.curtain(n, Transform3D(Basis.IDENTITY, Vector3(42.5, 0, z1)), 4.8, dh)
	HallKit.label(n, "KÜHLHAUS  -18°", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(x0 - 0.13, 5.7, 4.0)), 1.15, Color(0.03, 0.12, 0.32))
	HallKit.label(n, "KÜHLHAUS", Transform3D(Basis.IDENTITY, Vector3(42.5, 5.7, z1 + 0.13)), 0.95, Color(0.03, 0.12, 0.32))
	# Regal an der Nordwand (einseitig gefüllt), Kühlaggregate mit Lüftern
	var r := HallKit.rack(n, Vector2(44.2, z0 + 1.45), PI * 0.5, 5, PackedFloat32Array([0.32, 2.2, 4.1]), 5.6, [])
	HallKit.stock([[r, 5, []]], PackedFloat32Array([0.32, 2.2, 4.1]), rng)
	for i in 2:
		var ax := 39.5 + i * 8.0
		var ev := Geo.new()
		ev.box(Vector3(ax, h - 1.05, z1 - 1.0), Vector3(3.6, 1.0, 0.9))
		HallKit.paint_mesh(n, ev, Color(0.70, 0.73, 0.75), 0.03, Transform3D.IDENTITY, 0.2)
		for k in 3:
			var fx := ax - 1.15 + k * 1.15
			var ring := Geo.new()
			ring.lathe(PackedVector2Array([Vector2(0.46, 0.0), Vector2(0.46, 0.10), Vector2(0.42, 0.10), Vector2(0.42, 0.0)]), 28, Vector3(fx, h - 1.05, z1 - 1.45), false, false, Vector4(-1, 0, 0, 0), Basis(Vector3.RIGHT, -PI * 0.5))
			for j in 5:
				ring.lathe(PackedVector2Array([Vector2(0.08 * (j + 1), 0.10), Vector2(0.08 * (j + 1) + 0.008, 0.10)]), 24, Vector3(fx, h - 1.05, z1 - 1.45), false, false, Vector4(-1, 0, 0, 0), Basis(Vector3.RIGHT, -PI * 0.5))
			YardKit.inst(n, ring.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
			var bl := Node3D.new()
			bl.position = Vector3(fx, h - 1.05, z1 - 1.49)
			bl.set_script(load("res://scripts/world/spin.gd"))
			bl.set("speed", Vector3(0, 0, 14.0))
			bl.set_meta("dynamic_gi", true)
			n.add_child(bl)
			var bg := Geo.new()
			for j in 4:
				var rb := Basis(Vector3.BACK, j * PI * 0.5)
				bg.box(rb * Vector3(0.2, 0, 0), Vector3(0.36, 0.15, 0.015), rb * Basis(Vector3.RIGHT, 0.5))
			YardKit.inst(bl, bg.commit(null, Mats.std(Color(0.10, 0.11, 0.12), 0.5)), Transform3D.IDENTITY)
	_pallets(n, rng, [[37.0, 12.2, 0.0], [38.2, 12.3, 0.08], [54.6, 12.4, 0.0], [53.4, 12.4, -0.06]])
	# Leuchten
	var tb := Geo.new()
	for x: float in [40.0, 46.0, 52.0]:
		for z: float in [1.5, 8.0]:
			tb.box(Vector3(x, h - 0.08, z), Vector3(0.24, 0.06, 2.4))
	YardKit.inst(n, tb.commit(null, YardKit.glow(Color(0.80, 0.93, 1.0), 6.0)), Transform3D.IDENTITY, null, false)
	for x: float in [40.5, 50.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 6.4, 4.8)
		l.omni_range = 15.0
		l.omni_attenuation = 0.9
		l.light_color = Color(0.70, 0.88, 1.0)
		l.light_energy = 3.0
		l.light_size = 0.5
		l.light_volumetric_fog_energy = 0.6
		n.add_child(l)
	if Settings.lvl("fog") >= 1:
		var fv := FogVolume.new()
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fv.size = Vector3(x1 - x0 - 0.6, 2.2, z1 - z0 - 0.6)
		fv.position = Vector3((x0 + x1) * 0.5, 0.9, (z0 + z1) * 0.5)
		var fm := FogMaterial.new()
		fm.density = 0.05
		fm.albedo = Color(0.85, 0.93, 1.0)
		fm.height_falloff = 0.9
		fm.edge_fade = 0.35
		fv.material = fm
		n.add_child(fv)
	n.add_child(_cold_mist(Vector3(x0 - 0.1, 0.25, 4.0), Vector3(0.15, 0.1, 2.7), Vector3(-1, 0, 0)))
	n.add_child(_cold_mist(Vector3(42.5, 0.25, z1 + 0.1), Vector3(2.2, 0.1, 0.15), Vector3(0, 0, 1)))


## Kalter Dunst, der unter den Vorhängen herausquillt.
static func _cold_mist(pos: Vector3, ext: Vector3, dir: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 26
	p.lifetime = 4.5
	p.preprocess = 4.5
	p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = dir
	pm.spread = 14.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0, -0.02, 0)
	pm.damping_min = 0.08
	pm.damping_max = 0.16
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -10.0
	pm.angular_velocity_max = 10.0
	pm.scale_min = 1.0
	pm.scale_max = 2.0
	pm.scale_curve = Fx.curve([Vector2(0, 0.4), Vector2(1, 1.0)])
	pm.color_ramp = Fx.ramp([[0.0, Color(1, 1, 1, 0)], [0.2, Color(1, 1, 1, 0.20)], [0.6, Color(1, 1, 1, 0.10)], [1.0, Color(1, 1, 1, 0)]])
	pm.anim_offset_max = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = Fx.smoke_material(Color(0.85, 0.92, 1.0, 0.9), true, true, 0.9)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_meta("dynamic_gi", true)
	return p


# --- Norden: Meisterbüro auf Stelzen --------------------------------------------------------------------------

static func _office(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Office"
	root.add_child(n)
	var x0 := -30.0
	var x1 := -17.0
	var z0 := Z0
	var z1 := -31.6
	var y := 3.5
	var hh := 2.8
	var st := Geo.new()
	for x: float in [x0 + 0.2, (x0 + x1) * 0.5, x1 - 0.2]:
		Yard._hbeam(st, Vector3(x, 0, z1 - 0.2), y - 0.1, 0.22)
		YardKit.box_body(n, Vector3(x, 1.7, z1 - 0.2), Vector3(0.3, 3.4, 0.3))
		Maps.solid(x, z1 - 0.2, 0.2, 0.2, 0.0, "low")
	for z: float in [z1 - 0.2, z0 + 0.4]:
		st.box(Vector3((x0 + x1) * 0.5, y - 0.12, z), Vector3(x1 - x0, 0.24, 0.16))
	HallKit.paint_mesh(n, st, Color(0.10, 0.17, 0.22), 0.1)
	var fl := Geo.new()
	fl.box(Vector3((x0 + x1) * 0.5, y + 0.05, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.12, z1 - z0))
	fl.box(Vector3((x0 + x1) * 0.5, y + hh + 0.1, (z0 + z1) * 0.5 - 0.1), Vector3(x1 - x0 + 0.1, 0.14, z1 - z0 + 0.2))
	fl.box(Vector3((x0 + x1) * 0.5, y + 0.5, z1), Vector3(x1 - x0, 0.9, 0.12))
	for x: float in [x0, x1]:
		fl.box(Vector3(x, y + 0.5, (z0 + z1) * 0.5), Vector3(0.12, 0.9, z1 - z0))
	YardKit.inst(n, fl.commit(null, HallKit.panel(0.30, Color(0.80, 0.80, 0.78), 0.4)), Transform3D.IDENTITY)
	YardKit.box_body(n, Vector3((x0 + x1) * 0.5, y + 1.5, (z0 + z1) * 0.5), Vector3(x1 - x0, 3.1, z1 - z0))
	var fr := Geo.new()
	var gl := Geo.new()
	for i in 7:
		fr.box(Vector3(lerpf(x0, x1, i / 6.0), y + 1.9, z1), Vector3(0.08, 2.0, 0.1))
	for x: float in [x0, x1]:
		for i in 4:
			fr.box(Vector3(x, y + 1.9, lerpf(z0, z1, i / 3.0)), Vector3(0.1, 2.0, 0.08))
		gl.box(Vector3(x, y + 1.9, (z0 + z1) * 0.5), Vector3(0.02, 1.9, z1 - z0))
	gl.box(Vector3((x0 + x1) * 0.5, y + 1.9, z1), Vector3(x1 - x0, 1.9, 0.02))
	YardKit.inst(n, fr.commit(null, Mats.std(Color(0.05, 0.055, 0.06), 0.45, 0.3)), Transform3D.IDENTITY)
	YardKit.inst(n, gl.commit(null, glass()), Transform3D.IDENTITY, null, false)
	# Einrichtung und warmes Licht hinter den Scheiben
	var bw := Geo.new()
	bw.box(Vector3((x0 + x1) * 0.5, y + 1.4, z0 + 0.1), Vector3(x1 - x0, hh, 0.1))
	YardKit.inst(n, bw.commit(null, Mats.std(Color(0.66, 0.62, 0.55), 0.9)), Transform3D.IDENTITY)
	for x: float in [-27.4, -23.6, -19.6]:
		Props.add(n, "desk", YardKit.at(x, y + 0.11, z1 - 1.5, PI))
		var mo := Geo.new()
		mo.box(Vector3(x, y + 1.25, z1 - 1.35), Vector3(0.58, 0.36, 0.03))
		mo.box(Vector3(x, y + 0.98, z1 - 1.35), Vector3(0.05, 0.2, 0.05))
		YardKit.inst(n, mo.commit(null, Mats.std(Color(0.03, 0.03, 0.035), 0.4)), Transform3D.IDENTITY)
		var sc := Geo.new()
		sc.box(Vector3(x, y + 1.25, z1 - 1.37), Vector3(0.54, 0.32, 0.004))
		YardKit.inst(n, sc.commit(null, YardKit.glow(Color(0.30, 0.55, 0.9), 1.6)), Transform3D.IDENTITY, null, false)
	for x: float in [-29.0, -25.6, -21.6, -18.0]:
		Props.add(n, "wrack", YardKit.at(x, y + 0.11, z0 + 0.5, 0))
	var ce := Geo.new()
	for x: float in [-27.0, -23.5, -20.0]:
		ce.box(Vector3(x, y + hh + 0.01, (z0 + z1) * 0.5), Vector3(1.4, 0.03, 0.5))
	YardKit.inst(n, ce.commit(null, YardKit.glow(Color(1.0, 0.86, 0.66), 6.0)), Transform3D.IDENTITY, null, false)
	for x: float in [-26.6, -20.4]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, y + 2.3, (z0 + z1) * 0.5)
		l.omni_range = 7.0
		l.light_color = Color(1.0, 0.82, 0.6)
		l.light_energy = 2.2
		n.add_child(l)
	HallKit.label(n, "LEITSTAND", Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, y + 0.5, z1 + 0.07)), 0.55, Color(0.05, 0.07, 0.10))
	# Treppe an der Ostseite
	var tr := Geo.new()
	var steps := 17
	for i in steps:
		tr.box(Vector3(x1 + 0.75, y * (i + 1) / steps - 0.02, -33.0 - i * 0.27), Vector3(1.0, 0.035, 0.28))
	for sx: float in [0.22, 1.28]:
		tr.tube(Vector3(x1 + sx, 0.0, -32.8), Vector3(x1 + sx, y, -33.0 - steps * 0.27), 0.05, 0.05, 4)
		tr.tube(Vector3(x1 + sx, 1.0, -32.8), Vector3(x1 + sx, y + 1.0, -33.0 - steps * 0.27), 0.022, 0.022, 8)
		for i in 5:
			var f := i / 4.0
			var p := Vector3(x1 + sx, y * f, lerpf(-32.8, -33.0 - steps * 0.27, f))
			tr.tube(p, p + Vector3(0, 1.0, 0), 0.02, 0.02, 6)
	HallKit.paint_mesh(n, tr, HallKit.YELLOW, 0.15)
	YardKit.box_body(n, Vector3(x1 + 0.75, 1.2, -35.3), Vector3(1.2, 2.4, 5.2))
	Maps.solid(x1 + 0.75, -35.3, 0.65, 2.7, 0.0, "low")
	# Darunter: Spinde, Tisch, Getränkeautomat
	var lk := Geo.new()
	for i in 8:
		lk.box(Vector3(-29.3 + i * 0.42, 0.95, z0 + 0.35), Vector3(0.40, 1.85, 0.5))
	HallKit.paint_mesh(n, lk, Color(0.20, 0.30, 0.36), 0.1)
	var vm := Geo.new()
	vm.box(Vector3(-24.6, 0.95, z0 + 0.5), Vector3(0.95, 1.9, 0.75))
	HallKit.paint_mesh(n, vm, Color(0.40, 0.03, 0.03), 0.04, Transform3D.IDENTITY, 0.2)
	var vs := Geo.new()
	vs.box(Vector3(-24.7, 1.15, z0 + 0.88), Vector3(0.62, 1.2, 0.01))
	YardKit.inst(n, vs.commit(null, YardKit.glow(Color(0.85, 0.93, 1.0), 2.2)), Transform3D.IDENTITY, null, false)
	YardKit.box_body(n, Vector3(-27.0, 0.95, z0 + 0.45), Vector3(6.0, 1.9, 0.8))
	Maps.solid(-27.0, z0 + 0.45, 3.0, 0.45, 0.0, "low")
	Yard._place(n, "desk", -21.4, z0 + 0.9, 0.0)
	Props.add(n, "chest", YardKit.at(-21.9, 0.79, z0 + 0.8, 0.1))


# --- Südwesten: Packplätze ---------------------------------------------------------------------------------------

static func _packing(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Packing"
	root.add_child(n)
	# Packtische mit Aufsatz, Kartons, Bildschirm
	for q: Array in [[-54.2, 25.6, 0.0], [-51.6, 25.6, 0.0], [-49.0, 25.6, 0.0]]:
		var t := Node3D.new()
		t.transform = YardKit.at(q[0], 0, q[1], PI + float(q[2]))
		n.add_child(t)
		var f := Geo.new()
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				f.box(Vector3(sx * 0.98, 0.43 if sz > 0 else 1.0, sz * 0.36), Vector3(0.05, 0.86 if sz > 0 else 2.0, 0.05))
		for y: float in [1.35, 1.95]:
			f.box(Vector3(0, y, -0.36), Vector3(2.0, 0.05, 0.05))
		f.box(Vector3(0, 1.36, -0.24), Vector3(1.96, 0.03, 0.3))
		HallKit.paint_mesh(t, f, Color(0.08, 0.20, 0.38), 0.05)
		var tp := Geo.new()
		tp.box(Vector3(0, 0.885, 0), Vector3(2.05, 0.05, 0.82))
		YardKit.inst(t, tp.commit(null, Mats.photo("wood", Color(0.95, 0.80, 0.62), 0.6, false, 0.0, 0.7)), Transform3D.IDENTITY)
		var lt := Geo.new()
		lt.box(Vector3(0, 1.92, -0.12), Vector3(1.6, 0.03, 0.08))
		YardKit.inst(t, lt.commit(null, YardKit.glow(Color(1.0, 0.95, 0.86), 5.0)), Transform3D.IDENTITY, null, false)
		Props.add(t, "cbox", YardKit.at(-0.5, 0.91, 0.05, 0.2))
		Props.add(t, "cbox", YardKit.at(0.25, 0.91, 0.02, -0.1, 0.8))
		Props.add(t, "pcr3", YardKit.at(0.7, 1.375, -0.24, 0.0))
		Props.add(t, "pcr3", YardKit.at(-0.3, 1.375, -0.24, 0.05))
		YardKit.box_body(n, Vector3(q[0], 0.7, q[1]), Vector3(2.1, 1.4, 0.85))
		Maps.solid(q[0], q[1], 1.05, 0.45, 0.0, "low")
	Yard._place(n, "tcart", -47.2, 25.8, 0.4)
	Yard._place(n, "scart", -54.6, 12.0, 1.57)
	# Folienwickler: Drehteller mit Palette
	var c := Vector3(-25.5, 0, -24.2)
	var g := Geo.new()
	g.lathe(PackedVector2Array([Vector2(0.98, 0.0), Vector2(0.98, 0.07), Vector2(0.92, 0.09), Vector2(0.0, 0.09)]), 40, c)
	g.box(c + Vector3(-1.45, 1.2, 0), Vector3(0.36, 2.4, 0.42))
	g.box(c + Vector3(-1.2, 0.04, 0), Vector3(1.0, 0.08, 0.8))
	HallKit.paint_mesh(n, g, Color(0.60, 0.33, 0.02), 0.08)
	var hd := Node3D.new()
	hd.position = c + Vector3(-1.14, 0.9, 0)
	hd.set_script(load("res://scripts/world/bob.gd"))
	hd.set_meta("dynamic_gi", true)
	n.add_child(hd)
	var hg := Geo.new()
	hg.box(Vector3(0, 0, 0), Vector3(0.24, 0.62, 0.5))
	YardKit.inst(hd, hg.commit(null, Mats.std(Color(0.05, 0.05, 0.055), 0.5)), Transform3D.IDENTITY)
	var hr := Geo.new()
	hr.tube(Vector3(0.18, -0.25, 0.1), Vector3(0.18, 0.25, 0.1), 0.09, 0.09, 16, true)
	YardKit.inst(hd, hr.commit(null, Mats.std(Color(0.72, 0.78, 0.80), 0.12)), Transform3D.IDENTITY)
	var tt := Node3D.new()
	tt.position = c + Vector3(0, 0.09, 0)
	tt.set_script(load("res://scripts/world/spin.gd"))
	tt.set("speed", Vector3(0, 1.1, 0))
	tt.set_meta("dynamic_gi", true)
	n.add_child(tt)
	var pal: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var cols := PackedColorArray()
	Yard._pallet_load(tt, Vector3.ZERO, 0.0, rng, pal, boxes, cols, false, 1.7)
	Yard._flush_pallets(tt, pal, boxes, cols)
	YardKit.cyl_body(n, c, 1.0, 1.7)
	YardKit.box_body(n, c + Vector3(-1.45, 1.2, 0), Vector3(0.5, 2.4, 0.6))
	Maps.solid(c.x - 0.35, c.z, 1.4, 0.98, 0.0, "low", Color(0.75, 0.42, 0.05))
	_pallets(n, rng, [[-22.4, -26.8, 0.3], [-21.6, -22.2, 1.4], [-28.6, -27.0, 0.0]])


## Bereitstellung vor den Toren: schräg gestellte Paletten als Slalom, Rollwagen, Bänder.
static func _staging(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Staging"
	root.add_child(n)
	var list: Array = []
	for i in 5:
		list.append([-40.5 + i * 3.4, 22.6 - (i % 2) * 0.6, 0.5])
	list += [[-32.6, 19.2, 0.0], [1.6, 19.0, 0.4], [2.4, 24.2, 0.0], [8.8, 24.4, 0.1], [9.0, 22.9, 0.0], [23.6, 25.6, 0.0], [31.0, 25.4, 0.1], [32.0, 25.5, 0.0], [38.6, 25.8, 1.57], [38.6, 24.9, 1.6]]
	_pallets(n, rng, list)
	# hohe Paletten am Bogen außen
	_pallets(n, rng, [[27.0, -17.6, 0.1], [28.2, -17.5, 0.0], [27.6, -19.0, 1.5], [30.6, 10.6, 0.0]])
	var cages: Array[Transform3D] = []
	for q: Array in [[16.2, 25.9, 0.0], [17.1, 25.8, 0.05], [18.0, 25.95, -0.04], [-13.4, 25.8, 0.1], [-12.5, 25.7, 0.0], [54.9, -9.0, -PI * 0.5], [54.8, -10.0, -PI * 0.5], [54.9, -11.0, -PI * 0.5]]:
		cages.append(YardKit.at(q[0], 0, q[1], q[2]))
		Maps.solid(q[0], q[1], 0.45, 0.45, q[2], "low", Color(0.6, 0.62, 0.65))
		YardKit.box_body(n, Vector3(q[0], 0.85, q[1]), Vector3(0.84, 1.7, 0.74), q[2])
	YardKit.multi(n, "Cages", HallKit.cage_mesh(), null, cages)
	_forklift(n, -10.2, -22.6, 2.5, Color(0.62, 0.22, 0.01), 0.0, 0.14)
	_pallets(n, rng, [[22.6, -13.2, 0.0], [23.8, -13.4, 0.1]])
	_forklift(n, 38.4, -9.0, 1.57, Color(0.72, 0.42, 0.01), 0.0, 0.1)
	# Leitplanken: S-Form zwischen Regalen und Roboterstrecke
	for q: Array in [[-33.5, 0.5, 3.2, 0.0], [-36.6, 9.6, 2.4, 0.6], [-20.0, -11.6, 3.0, 0.0]]:
		_guard(n, q[0], q[1], q[2], q[3])


## Gelbe Leitplanke auf Pfosten, Länge 2*hl entlang lokal X.
static func _guard(n: Node3D, x: float, z: float, hl: float, yaw: float) -> void:
	var g := Geo.new()
	g.rust = 0.3
	var c := maxi(2, int(round(hl * 2.0 / 1.4)))
	for i in c + 1:
		g.box(Vector3(-hl + 2.0 * hl * i / c, 0.32, 0), Vector3(0.12, 0.64, 0.12))
	for y: float in [0.26, 0.54]:
		g.prism(PackedVector2Array([Vector2(0.06, y - 0.11), Vector2(0.10, y - 0.11), Vector2(0.13, y - 0.05), Vector2(0.13, y + 0.05), Vector2(0.10, y + 0.11), Vector2(0.06, y + 0.11)]), hl * 2.0 + 0.2)
		g.prism(PackedVector2Array([Vector2(-0.06, y - 0.11), Vector2(-0.10, y - 0.11), Vector2(-0.13, y - 0.05), Vector2(-0.13, y + 0.05), Vector2(-0.10, y + 0.11), Vector2(-0.06, y + 0.11)]), hl * 2.0 + 0.2)
	HallKit.paint_mesh(n, g, HallKit.YELLOW, 0.35, YardKit.at(x, 0, z, yaw))
	YardKit.box_body(n, Vector3(x, 0.35, z), Vector3(hl * 2 + 0.2, 0.7, 0.28), yaw)
	Maps.solid(x, z, hl + 0.1, 0.18, yaw, "low", Color(0.8, 0.6, 0.15))


# --- Roboter -----------------------------------------------------------------------------------------------------

static func _robots(root: Node3D, rng: RandomNumberGenerator) -> void:
	var pts := PackedVector3Array()
	var r := 2.6
	var x0 := -30.0
	var x1 := -6.0
	var z0 := -4.6
	var z1 := 6.4
	var ln := HallKit.Line.new()
	ln.start(Vector3(x0 + r, 0, z0)).to(Vector3(x1 - r, 0, z0)).arc(x1 - r, z0 + r, r, -90, 0, 0).to(Vector3(x1, 0, z1 - r)).arc(x1 - r, z1 - r, r, 0, 90, 0)
	ln.to(Vector3(x0 + r, 0, z1)).arc(x0 + r, z1 - r, r, 90, 180, 0).to(Vector3(x0, 0, z0 + r)).arc(x0 + r, z0 + r, r, 180, 270, 0)
	pts = ln.pts.slice(0, ln.pts.size() - 1)
	for i in 4:
		var a := Agv.new()
		a.setup(pts, i / 4.0 + 0.04 * (i % 2), rng, [1, 0, 2, 1][i])
		root.add_child(a)  # erst jetzt: Sonst springt er vom Nullpunkt an seinen Platz und rammt dabei den Wagen weg


# --- Haustechnik: Lüftung, Sprinkler, Kabel, Feuerlöscher ----------------------------------------------------------

static func _services(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Services"
	root.add_child(n)
	# Lüftungsrohre
	var g := Geo.new()
	for z: float in [-22.0, 19.5]:
		var y := 9.35
		g.tube(Vector3(-54.0, y, z), Vector3(54.0, y, z), 0.42, 0.42, 24, true)
		for i in 37:
			g.tube(Vector3(-54.0 + i * 3.0, y, z), Vector3(-53.95 + i * 3.0, y, z), 0.45, 0.45, 24, true)
		for i in 12:
			var x := -49.5 + i * 9.0
			g.tube(Vector3(x, y - 0.3, z), Vector3(x, y - 0.72, z), 0.17, 0.24, 16)
		for x in FRAMES:
			g.tube(Vector3(x, y + 0.4, z), Vector3(x, ROOF - 1.7, z), 0.012, 0.012, 5)
	YardKit.inst(n, g.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	# Sprinkler: rote Leitungen mit Köpfen
	var s := Geo.new()
	for z: float in [-32.0, -12.0, 4.0, 24.0]:
		s.tube(Vector3(-55.6, 10.35, z), Vector3(55.6, 10.35, z), 0.045, 0.045, 8)
		for i in 28:
			s.tube(Vector3(-54.0 + i * 4.0, 10.35, z), Vector3(-54.0 + i * 4.0, 10.12, z), 0.014, 0.014, 5)
	s.tube(Vector3(-55.6, 10.35, -32.0), Vector3(-55.6, 10.35, 24.0), 0.08, 0.08, 10)
	s.tube(Vector3(-55.6, 0.0, -20.0), Vector3(-55.6, 10.35, -20.0), 0.08, 0.08, 12)
	for y: float in [0.6, 1.1]:
		s.tube(Vector3(-55.6, y, -20.0), Vector3(-55.6, y + 0.06, -20.0), 0.14, 0.14, 14, true)
	s.tube(Vector3(-55.6, 1.3, -20.0), Vector3(-55.25, 1.3, -20.0), 0.03, 0.03, 8)
	HallKit.paint_mesh(n, s, Color(0.45, 0.025, 0.02), 0.08, Transform3D.IDENTITY, 0.4)
	# Kabeltrassen
	var k := Geo.new()
	for z: float in [-5.0, 9.0]:
		for sz: float in [-0.15, 0.15]:
			k.box(Vector3(0, 10.0, z + sz), Vector3(108.0, 0.06, 0.012))
		for i in 90:
			k.box(Vector3(-53.4 + i * 1.2, 9.98, z), Vector3(0.025, 0.012, 0.3))
	YardKit.inst(n, k.commit(null, YardKit.galv()), Transform3D.IDENTITY, null, false)
	# Kästen und Feuerlöscher an Wänden und Stützen
	for q: Array in [[-55.75, -24.0, PI * 0.5], [-55.75, -8.0, PI * 0.5], [-34.0, Z0 + 0.25, 0.0], [10.5, Z0 + 0.25, 0.0], [55.75, 17.5, -PI * 0.5], [-41.4, Z1 - 0.25, PI], [1.2, Z1 - 0.25, PI], [31.2, Z1 - 0.25, PI]]:
		Props.add(n, "ext", YardKit.at(q[0], 0.35, q[1], q[2]))
		var b := Basis(Vector3.UP, q[2])
		var sg := Geo.new()
		sg.box(Vector3(0, 1.75, -0.02), Vector3(0.36, 0.36, 0.02))
		HallKit.paint_mesh(n, sg, Color(0.55, 0.02, 0.02), 0.0, Transform3D(b, Vector3(q[0], 0, q[1])), 0.1)
		HallKit.label(n, "F", Transform3D(b, Vector3(q[0], 1.75, q[1])), 0.24, Color(0.9, 0.9, 0.88))
	for q: Array in [[-33.0, Z0 + 0.12, 0.0, "ub2"], [11.6, Z0 + 0.12, 0.0, "ub2"], [-55.9, -10.2, PI * 0.5, "ub2"]]:
		Props.add(n, q[3], YardKit.at(q[0], 0.9, q[1], q[2]))
	for q: Array in [[-55.4, 7.4, PI * 0.5 + 0.5], [55.4, 26.0, -PI * 0.5 - 0.5], [-32.0, 27.4, PI], [30.6, Z0 + 0.5, 0.0]]:
		Props.add(n, "camc", YardKit.at(q[0], 5.2, q[1], float(q[2]) + PI, 1.3))
	# Schriftzüge an der Nord- und Westwand
	HallKit.label(n, "LAGER 07", Transform3D(Basis.IDENTITY, Vector3(-3.0, 5.6, Z0 + 0.02)), 1.9, Color(0.03, 0.10, 0.26))
	HallKit.label(n, "SICHERHEIT ZUERST", Transform3D(Basis.IDENTITY, Vector3(18.0, 6.4, Z0 + 0.02)), 0.9, Color(0.45, 0.05, 0.03))
	HallKit.label(n, "SEIT 0 TAGEN OHNE EXPLOSION", Transform3D(Basis.IDENTITY, Vector3(18.0, 5.2, Z0 + 0.02)), 0.6, Color(0.06, 0.07, 0.08))
	# Deckenventilatoren
	for q: Array in [[-18.0, 1.0], [18.0, -24.0], [16.0, 1.0]]:
		HallKit.fan(n, Vector3(q[0], 8.9, q[1]), 3.4)


# --- Stationen, Sprünge, lose Teile, Licht ---------------------------------------------------------------------------

static func _stations(root: Node3D) -> Array[Station]:
	var out: Array[Station] = []
	for i in STATIONS.size():
		var s: Array = STATIONS[i]
		var st := Station.new()
		root.add_child(st)
		var y := height_at(s[0], s[1])
		st.position = Vector3(s[0], y, s[1])
		st.rotation.y = s[2]
		st.setup(i + 1)
		out.append(st)
		var back := Basis(Vector3.UP, s[2]) * Vector3(0, 0, -Station.CHAMBER_Z)
		Maps.solid(s[0] + back.x, s[1] + back.z, 1.5, 1.05, s[2], "low", Color(0.35, 0.36, 0.38))
		YardKit.box_body(root, Vector3(s[0] + back.x, y + 0.85, s[1] + back.z), Vector3(2.9, 1.7, 2.0), s[2])
	return out


static func _jumps(root: Node3D, pads: Array[Node3D]) -> void:
	# über das Förderband in den Bogen hinein; über eine Kistenreihe Richtung Westen
	for k: Array in [[10.0, -14.6, PI], [25.6, 21.0, PI * 0.5]]:
		YardKit.kicker(root, Vector3(k[0], 0, k[1]), k[2])
		Maps.solid(k[0], k[1], 1.9, 2.8, k[2], "low", Color(0.8, 0.5, 0.1))
		var d := Vector3(-sin(k[2]), 0, -cos(k[2]))
		pads.append(YardKit.booster(root, Vector3(k[0], 0, k[1]) - d * 6.6, k[2]))
	for i in 5:
		var z := 21.0 + (i - 2) * 0.72
		Props.add(root, "pcon", YardKit.at(21.2, 0, z, 0.03 * sin(i * 5.0)))
		Props.add(root, "pcon", YardKit.at(21.2, 0.43, z, -0.04 * sin(i * 3.0)))
	YardKit.box_body(root, Vector3(21.2, 0.43, 21.0), Vector3(0.95, 0.86, 3.6))
	Maps.solid(21.2, 21.0, 0.5, 1.8, 0.0, "low", Color(0.75, 0.2, 0.15))
	for q: Array in [[20.6, -32.0, -PI * 0.5], [-52.0, -19.0, PI], [31.3, 2.0, 0.0], [-19.0, 14.75, -PI * 0.5], [43.0, -8.9, 0.0]]:
		pads.append(YardKit.booster(root, Vector3(q[0], 0, q[1]), q[2]))


static func _loose_props(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Loose"
	root.add_child(n)
	for q: Array in [[-31.0, -20.0], [-31.4, -14.0], [-22.6, -20.8], [-28.4, -21.6], [7.6, -17.6], [12.4, -17.6], [22.6, -27.0], [23.4, -37.0], [33.8, 0.2], [33.8, 7.8], [39.4, 15.2], [45.6, 15.2],
			[-13.0, 18.0], [0.6, 17.6], [-2.8, 6.0], [-3.0, -4.0], [28.6, 18.6], [28.6, 23.4], [-46.0, 12.0], [-43.6, 18.0], [-45.2, 14.6], [-20.0, 24.8], [-17.0, 24.8]]:
		YardKit.cone(n, q[0], q[1])
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.39, 0.34, 0.52)
	for base: Array in [[-20.0, -15.8, 0.2], [8.4, 5.4, 1.2], [31.8, -14.0, 0.5], [-42.0, 3.0, 0.7], [-8.6, -27.6, 1.0], [40.0, 20.6, 0.3], [-44.0, 20.0, 0.9]]:
		var b := Basis(Vector3.UP, base[2])
		for r in 3:
			for k in 3 - r:
				var p := Vector3(base[0], 0.01 + r * 0.345, base[1]) + b * Vector3((k - (2 - r) * 0.5) * 0.42, 0, 0)
				Props.add(YardKit.loose(n, p, base[2] + rng.randf_range(-0.06, 0.06), 3.0, bx, 0.17), "cbox", Transform3D.IDENTITY, "", true, true, 90.0)
	var cr := BoxShape3D.new()
	cr.size = Vector3(0.48, 0.27, 0.26)
	for base: Array in [[7.0, 4.0], [-34.6, -4.6], [24.0, -9.0 + 24.6], [-52.6, 10.6]]:
		for k in 6:
			var p := Vector3(base[0] + (k % 2) * 0.52, 0.005 + (k / 2) * 0.272, base[1])
			Props.add(YardKit.loose(n, p, rng.randf_range(-0.05, 0.05), 1.6, cr, 0.135), "pcr3", Transform3D.IDENTITY, "", true, true, 80.0)
	var cy := CylinderShape3D.new()
	cy.radius = 0.29
	cy.height = 0.88
	for q: Array in [[-40.0, -5.2], [-39.3, -4.8], [-39.5, -5.7], [36.0, 19.0], [36.7, 19.4], [-11.6, -34.8], [-10.9, -34.4]]:
		var rb := YardKit.loose(n, Vector3(q[0], 0, q[1]), rng.randf() * TAU, 9.0, cy, 0.44)
		Props.add(rb, "bar2")


static func _lights(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Lights"
	root.add_child(n)
	var xfs: Array[Transform3D] = []
	for z: float in [-34.0, -28.0, -13.0, -1.0, 7.0, 22.5]:
		for i in 14:
			xfs.append(YardKit.at(-52.0 + i * 8.0, 9.75, z))
	YardKit.multi(n, "Highbays", HallKit.highbay_mesh(), null, xfs, PackedColorArray(), false)
	var sh := Settings.lvl("shadow")
	for z: float in [-31.0, -14.5, 3.0, 20.0]:
		for i in 7:
			var l := SpotLight3D.new()
			l.position = Vector3(-48.0 + i * 16.0, 9.6, z)
			l.rotation.x = -PI * 0.5
			l.spot_range = 21.0
			l.spot_angle = 74.0
			l.spot_angle_attenuation = 0.7
			l.spot_attenuation = 0.8
			l.light_color = Color(0.92, 0.96, 1.0)
			l.light_energy = 5.4
			l.light_size = 0.6
			l.light_volumetric_fog_energy = 0.25
			l.distance_fade_enabled = true
			l.distance_fade_begin = 85.0
			l.distance_fade_length = 20.0
			if sh >= 2:  # nur die Lampen in der Nähe werfen Schatten
				l.shadow_enabled = true
				l.distance_fade_shadow = 16.0
				l.shadow_blur = 2.0
				l.shadow_bias = 0.05
				l.shadow_opacity = 0.75
			n.add_child(l)
	for q: Array in [[-41.25, -29.5], [-41.25, -19.5], [-51.5, -22.0], [-41.5, -6.2]]:  # Regalgassen
		var a := OmniLight3D.new()
		a.position = Vector3(q[0], 6.8, q[1])
		a.omni_range = 13.0
		a.omni_attenuation = 0.8
		a.light_color = Color(0.94, 0.96, 1.0)
		a.light_energy = 1.7
		a.light_volumetric_fog_energy = 0.2
		n.add_child(a)
	# weiches Fülllicht, damit senkrechte Flächen in Bodennähe nicht absaufen
	for q: Array in [[-42.0, -26.0], [-40.0, 12.0], [-8.0, -26.0], [-8.0, 12.0], [26.0, -20.0], [26.0, 18.0], [47.0, -14.0], [48.0, 22.0]]:
		var o := OmniLight3D.new()
		o.position = Vector3(q[0], 4.2, q[1])
		o.omni_range = 34.0
		o.omni_attenuation = 0.6
		o.light_color = Color(0.92, 0.95, 1.0)
		o.light_energy = 0.26
		o.light_specular = 0.0
		o.light_volumetric_fog_energy = 0.0
		n.add_child(o)
	# Spiegelungen: die Halle statt des Himmels
	var rp := ReflectionProbe.new()
	rp.position = Vector3(0, 3.0, -5.0)
	rp.size = Vector3(HALF_X * 2 + 2, 24.0, Z1 - Z0 + 2)
	rp.box_projection = true
	rp.interior = true
	rp.max_distance = 140.0
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	rp.intensity = 0.9
	n.add_child(rp)


## Freie Plätze für Bomben: Raster über die ganze Halle.
static func _spots(rng: RandomNumberGenerator, pads: Array[Node3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var x := -52.5
	while x <= 53.0:
		var z := -35.0
		while z <= 25.0:
			var p := Vector2(x + rng.randf_range(-1.2, 1.2), z + rng.randf_range(-1.2, 1.2))
			var y := height_at(p.x, p.y)
			var ok := Maps.is_free(p.x, p.y, 1.6) and absf(p.x) < HALF_X - 2.6 and p.y > Z0 + 2.4 and p.y < Z1 - 2.4
			if ok and y > 0.02 and y < DECK_H:
				ok = false
			for s: Array in STATIONS:
				if ok and Vector2(s[0], s[1]).distance_to(p) < 6.5:
					ok = false
			for pd in pads:
				if ok and Vector2(pd.position.x, pd.position.z).distance_to(p) < 4.0:
					ok = false
			if ok:
				out.push_back(Vector3(p.x, y, p.y))
			z += 4.8
		x += 4.8
	return out
