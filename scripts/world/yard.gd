class_name Yard
extends RefCounted
## Der Industriehof (124 x 88 m, Norden = -Z): Kreisverkehr mit Wasserturm, offene Halle mit drei Regalreihen (NW),
## Containerplatz mit Portalkran und Durchfahr-Container (NO), erhöhte Betonrampe (S), Tanklager (SW),
## Baustelle mit Schikane und Betonrohr (SO), Backsteinfabrik als Rand. 8 nummerierte Sprengkammern.
##
## build() liefert: stations, spots (Vector3[] freie Plätze für Bomben), pads, spawn, root, solids (Wegfindung/Minikarte).

const HALF_X := 62.0
const HALF_Z := 44.0
const DECK_H := 1.5
const DECK := Rect2(-12.0, 24.0, 24.0, 14.0)       ## Oberfläche der Rampe (x, z, Breite, Tiefe)
const RAMP_Z0 := 26.0
const RAMP_Z1 := 33.0
const RAMP_X := 22.0                               ## Fuß der Auffahrten bei x = ±22
const ISLAND := Vector2(0.0, -3.0)
const ISLAND_R := 5.6
const GROUND_LAYER := 1 | 16                       ## Ebene 16: Boden, nimmt Decals (Stationsfelder, Brandflecken) an

## Station -> [x, z, Drehung]; Rückseite (Sprengkammer) zeigt nach lokal -Z
const STATIONS: Array = [
	[-31.0, -33.5, 0.0], [-4.0, -36.0, 0.0], [54.0, -34.0, -PI * 0.5], [54.0, -3.5, -PI * 0.5],
	[48.0, 34.0, PI], [0.0, 30.6, PI], [-31.5, 36.5, PI], [-54.0, -3.0, PI * 0.5]]

const TANKS: Array = [[-47.0, 19.0, 5.5, 9.4], [-30.0, 20.0, 4.0, 7.6], [-49.0, 35.0, 4.2, 8.4]]

## Außenkante des befahrbaren Bereichs (für die Minikarte)
const OUTLINE: PackedVector2Array = [Vector2(-62, -44), Vector2(62, -44), Vector2(62, 35), Vector2(53, 44), Vector2(-52, 44), Vector2(-62, 34)]

static var solids: Array = []
static var ground_mats: Array = []


static func height_at(x: float, z: float) -> float:
	if x >= DECK.position.x and x <= DECK.end.x and z >= DECK.position.y and z <= DECK.end.y:
		return DECK_H
	if z > RAMP_Z0 and z < RAMP_Z1:
		var ax := absf(x)
		if ax < RAMP_X and ax > DECK.end.x:
			return DECK_H * (RAMP_X - ax) / (RAMP_X - DECK.end.x)
	return 0.0


## Hindernis für Wegfindung und Minikarte. kind: "" | "cont" | "tank" | "rack" | "wall" | "low"
static func solid(x: float, z: float, hx: float, hz: float, yaw: float = 0.0, kind: String = "", col := Color(0.45, 0.47, 0.5)) -> void:
	solids.append({"c": Vector2(x, z), "h": Vector2(hx, hz), "yaw": yaw, "kind": kind, "col": col})


static func is_free(x: float, z: float, margin: float) -> bool:
	for s in solids:
		var d := Vector2(x, z) - (s["c"] as Vector2)
		var hh: Vector2 = s["h"]
		if d.length() > hh.length() + margin:
			continue
		var cs := cos(float(s["yaw"]))
		var sn := sin(float(s["yaw"]))
		var l := Vector2(d.x * cs - d.y * sn, d.x * sn + d.y * cs).abs()
		var q := Vector2(maxf(l.x - hh.x, 0.0), maxf(l.y - hh.y, 0.0))
		if q.length() < margin:
			return false
	return true


static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	solids = []
	ground_mats = []
	var root := Node3D.new()
	root.name = "Yard"
	parent.add_child(root)
	var full: bool = opts.get("full", true)  # false = Menükulisse ohne lose Teile

	_ground(root)
	_perimeter(root)
	_skyline(root)
	_roundabout(root)
	_hall(root, rng)
	_north(root, rng)
	_containers(root, rng)
	_east(root, rng)
	_deck(root)
	_tank_farm(root, rng)
	_construction(root, rng)
	_west(root, rng)
	var stations := _stations(root)
	var pads: Array[Node3D] = []
	_jumps(root, pads)
	if full:
		_loose_props(root, rng)
	_lights(root)

	var spawn := Vector3(0.0, 0.0, 16.5)
	var spots := _spots(rng, pads)
	if full:
		var nav := NavGrid.new()
		nav.build(solids, HALF_X, HALF_Z)
		spots = nav.reachable_only(spawn, spots)
	return {"stations": stations, "spots": spots, "pads": pads, "spawn": spawn,
		"root": root, "solids": solids, "height": height_at}


# --- Boden ------------------------------------------------------------------------

static func ground_material(concrete: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/yard_ground.gdshader")
	for a: Array in [["a_c", "asph", "c"], ["a_n", "asph", "n"], ["a_r", "asph", "r"], ["a_h", "asph", "h"], ["c_c", "conc", "c"], ["c_n", "conc", "n"], ["c_r", "conc", "r"]]:
		m.set_shader_parameter(a[0], YardKit.tex(a[1], a[2]))
	m.set_shader_parameter("mask", load("res://assets/t/yard/mask.png"))
	m.set_shader_parameter("noise", load("res://assets/t/yard/noise.png"))
	m.set_shader_parameter("ripple", load("res://assets/t/yard/ripple.png"))
	m.set_shader_parameter("half_size", Vector2(HALF_X, HALF_Z))
	m.set_shader_parameter("only_concrete", 1.0 if concrete else 0.0)
	m.set_shader_parameter("simple", Settings.lvl("tex") == 0)
	ground_mats.append(m)
	return m


static func _ground(root: Node3D) -> void:
	var g := MeshInstance3D.new()
	g.name = "Ground"
	var bm := BoxMesh.new()  # Quader statt Fläche: SDFGI braucht ein Volumen
	bm.size = Vector3(420.0, 0.6, 420.0)
	g.mesh = bm
	g.position.y = -0.3
	g.material_override = ground_material()
	g.layers = GROUND_LAYER
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(g)
	YardKit.box_body(root, Vector3(0, -1.0, 0), Vector3(HALF_X * 2 + 8, 2.0, HALF_Z * 2 + 8))


# --- Rand: Fabrik, Betonwand, Zaun ------------------------------------------------------

## Backsteinfassade aus dem Baukasten. xf: Ursprung links unten, Fassade läuft nach +X, Vorderseite +Z.
## floors: Array von Stockwerken, jedes = Array von Modul-Nummern (Breite 1 oder 2 Felder zu 3 m)
static func _facade(root: Node3D, xf: Transform3D, n: int, floors: int, rng: RandomNumberGenerator, garages: Array = []) -> void:
	var mg := Props.Merger.new()
	var add := func(name: String, i: float, y: float, w: float = 3.0) -> void:
		mg.add_part("fac", name, xf * Transform3D(Basis.IDENTITY, Vector3(i * 3.0 + w, y, 0.0)))
	var i := 0
	while i < n:
		if garages.has(i) and i + 1 < n:
			var dbl: String = ["centered_01", "door_01", "door_02"][rng.randi() % 3]
			add.call("wall_door_garage_" + dbl, i, 0.0, 6.0)
			add.call("door_garage_" + dbl, i, 0.0, 6.0)
			add.call("dado_garage_" + dbl, i, 0.0, 6.0)
			i += 2
			continue
		var r := rng.randf()
		if r < 0.2:
			var v := "0%d" % rng.randi_range(1, 4)
			add.call("wall_door_window_small_" + v, i, 0.0)
			add.call("door_window_small_" + v, i, 0.0)
		elif r < 0.8:
			var v2 := "0%d" % [2, 4][rng.randi() % 2]
			add.call("wall_window_centered_large_" + v2, i, 0.0)
			add.call("window_centered_large_" + v2, i, 0.0)
			add.call("dado_standard_standard_01", i, 0.0)
		else:
			add.call("wall_standard_standard_01", i, 0.0)
			add.call("dado_standard_standard_01", i, 0.0)
		i += 1
	for k in n:
		add.call("cornice01_standard_standard_01", k, 3.0)
		if k % 3 == 0:
			for f in floors:
				mg.add_part("fac", "wall_pier_standard_01", xf * Transform3D(Basis.IDENTITY, Vector3(k * 3.0, f * 3.0, 0.0)))
			mg.add_part("fac", "crown_pier_pedestal_01", xf * Transform3D(Basis.IDENTITY, Vector3(k * 3.0, floors * 3.0, 0.0)))
		for f in range(1, floors):
			var big := f == 1
			if big:
				add.call("wall_window_tall_large_03", k, f * 3.0)
				add.call("window_tall_large_03", k, f * 3.0)
			else:
				add.call("wall_window_centered_double_01", k, f * 3.0)
				add.call("window_centered_double_01", k, f * 3.0)
			if f < floors - 1:
				add.call("cornice02_standard_standard_01", k, (f + 1) * 3.0)
		add.call("crown_standard_standard_01", k, floors * 3.0)
	var mi := YardKit.inst(root, mg.build(), Transform3D.IDENTITY)
	mi.name = "Facade"
	# Gebäudekörper dahinter (Dach, Lichtdichtheit)
	var g := Geo.new()
	g.box(Vector3(n * 1.5, floors * 1.5 + 0.1, -5.6), Vector3(n * 3.0, floors * 3.0 + 0.2, 10.0))
	YardKit.inst(root, g.commit(null, YardKit.pbr("hang", 0.3, Color(0.8, 0.75, 0.7), 1, 1.0, 0.0)), xf)


static func _slab_wall(root: Node3D, a: Vector2, b: Vector2, h: float = 3.2) -> void:
	var d := b - a
	var l := d.length()
	var yaw := -atan2(d.y, d.x)
	var g := Geo.new()
	var n := maxi(1, int(round(l / 3.0)))
	for i in n:
		var x := (i + 0.5) * l / n
		for k in 3:
			g.box(Vector3(x, (k + 0.5) * h / 3.0, 0.0), Vector3(l / n - 0.1, h / 3.0 - 0.015, 0.12), Basis.IDENTITY, Vector2(i * 1.37, k * 1.07))
	for i in n + 1:
		g.box(Vector3(i * l / n, h * 0.5 + 0.1, 0.0), Vector3(0.24, h + 0.2, 0.26), Basis.IDENTITY, Vector2(i * 0.7, 0.0))
	YardKit.inst(root, g.commit(null, YardKit.pbr("slab", 0.36, Color(0.80, 0.79, 0.77), 0, 1.0, 0.0)), Transform3D(Basis(Vector3.UP, yaw), Vector3(a.x, 0, a.y)))
	# Stacheldraht
	var w := Geo.new()
	for i in n + 1:
		w.tube(Vector3(i * l / n, h + 0.1, 0), Vector3(i * l / n, h + 0.55, 0.22), 0.018, 0.018, 5)
	for k in 3:
		w.tube(Vector3(0, h + 0.22 + k * 0.15, 0.05 + k * 0.075), Vector3(l, h + 0.22 + k * 0.15, 0.05 + k * 0.075), 0.006, 0.006, 3)
	YardKit.inst(root, w.commit(null, YardKit.galv()), Transform3D(Basis(Vector3.UP, yaw), Vector3(a.x, 0, a.y)), null, false)


static func _fence(root: Node3D, x0: float, x1: float, z: float) -> void:
	var n := int(round((x1 - x0) / 1.9))
	var step := (x1 - x0) / n
	for i in n:
		var xf := Transform3D(Basis.from_scale(Vector3(step / 1.9, 1.1, 1.0)), Vector3(x0 + (i + 0.5) * step, 0.0, z))
		Props.add(root, "fence", xf, "modular_chainlink_fence_double", true)
	for i in range(0, n + 1):
		Props.add(root, "fence", Transform3D(Basis.from_scale(Vector3(1, 1.08, 1)), Vector3(x0 + i * step, 0.0, z)), "modular_chainlink_post_middle", true)
	# Betonsockel
	var g := Geo.new()
	g.box(Vector3((x0 + x1) * 0.5, 0.09, z), Vector3(x1 - x0, 0.18, 0.3))
	YardKit.inst(root, g.commit(null, YardKit.pbr("brush", 0.4, Color(1.1, 1.08, 1.0), 1, 1.0, 0.0)), Transform3D.IDENTITY)


static func _perimeter(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	# Nordseite: x -21 .. 63, Ostseite: z -44 .. 13
	_facade(root, YardKit.at(-21.0, 0, -HALF_Z), 12, 4, rng, [1, 5, 8])
	_facade(root, YardKit.at(15.0, 0, -HALF_Z), 16, 3, rng, [3, 9])
	_facade(root, YardKit.at(HALF_X, 0, -HALF_Z, -PI * 0.5), 19, 3, rng, [5, 9, 13])
	_slab_wall(root, Vector2(HALF_X, 13), Vector2(HALF_X, 35))
	_slab_wall(root, Vector2(HALF_X, 35), Vector2(53, HALF_Z))
	_slab_wall(root, Vector2(-52, HALF_Z), Vector2(-HALF_X, 34))
	_slab_wall(root, Vector2(-HALF_X, 34), Vector2(-HALF_X, -13.5))
	_fence(root, -52.0, 53.0, HALF_Z)
	# Unsichtbare hohe Wände dahinter
	var t := 1.0
	YardKit.box_body(root, Vector3(0, 6, -HALF_Z - t * 0.5), Vector3(HALF_X * 2 + 4, 14, t))
	YardKit.box_body(root, Vector3(0, 6, HALF_Z + t * 0.5 + 0.1), Vector3(HALF_X * 2 + 4, 14, t))
	YardKit.box_body(root, Vector3(-HALF_X - t * 0.5, 6, 0), Vector3(t, 14, HALF_Z * 2 + 4))
	YardKit.box_body(root, Vector3(HALF_X + t * 0.5, 6, 0), Vector3(t, 14, HALF_Z * 2 + 4))
	for c: Array in [[57.8, 39.8, 9.0, 9.0], [-57.3, 39.3, -10.0, 10.0]]:
		var yaw := atan2(9.0, 9.0) if c[0] > 0 else -PI * 0.25
		YardKit.box_body(root, Vector3(c[0], 6, c[1]) + Vector3(signf(c[0]) * 0.35, 0, 0.35), Vector3(15.0, 14, 1.0), yaw)
		solid(c[0] + signf(c[0]) * 2.0, c[1] + 2.0, 7.5, 2.6, yaw, "wall")


# --- Umland ---------------------------------------------------------------------------

static func _skyline(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Skyline"
	root.add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var clad: Array[Material] = [YardKit.pbr("boxp", 0.34, Color(0.75, 0.9, 1.0), 1, 1.0, 0.1), YardKit.pbr("corr", 0.4, Color(0.62, 0.66, 0.70), 1, 1.2, 0.2), YardKit.pbr("slab", 0.3, Color(0.7, 0.68, 0.66), 1, 1.0, 0.0)]
	# Lagerhallen rundum (Süden und Westen niedriger, damit die Sonne hereinkommt)
	var halls: Array = [[-30, 78, 46, 7, 26, 1], [34, 84, 54, 9, 30, 0], [92, 60, 30, 8, 40, 2], [-104, 26, 40, 8, 46, 1], [-96, -40, 40, 12, 44, 0],
		[-46, -76, 60, 13, 34, 2], [24, -82, 66, 17, 34, 1], [96, -34, 36, 15, 60, 0], [4, 128, 90, 12, 30, 1], [-120, 90, 50, 14, 40, 2], [110, 112, 60, 16, 40, 1]]
	for h: Array in halls:
		var g := Geo.new()
		g.box(Vector3(0, h[3] * 0.5, 0), Vector3(h[2], h[3], h[4]))
		YardKit.inst(n, g.commit(null, clad[h[5]]), YardKit.at(h[0], 0, h[1]))
		var r := Geo.new()  # Satteldach und Lüfter
		var a := float(h[3])
		var w := float(h[2]) * 0.5 + 0.4
		var d := float(h[4]) * 0.5 + 0.4
		for s: float in [-1.0, 1.0]:
			r.quad(Vector3(-w, a, s * d), Vector3(w, a, s * d), Vector3(w, a + d * 0.16, 0), Vector3(-w, a + d * 0.16, 0), Vector3(0, 1, s * 0.16).normalized())
			r.tri(Vector3(s * w, a, -d), Vector3(s * w, a, d), Vector3(s * w, a + d * 0.16, 0), Vector3(s, 0, 0))
		for i in 5:
			r.tube(Vector3(-w * 0.8 + w * 0.4 * i, a + 0.5, d * 0.4), Vector3(-w * 0.8 + w * 0.4 * i, a + 2.0, d * 0.4), 0.45, 0.5, 12, true)
		YardKit.inst(n, r.commit(null, YardKit.pbr("corr", 0.3, Color(0.42, 0.44, 0.47), 1, 1.2, 0.2)), YardKit.at(h[0], 0, h[1]))
	# Containerstapel hinter dem Südzaun
	var cols: Array[Color] = [Color(0.05, 0.13, 0.25), Color(0.35, 0.06, 0.04), Color(0.09, 0.22, 0.16), Color(0.55, 0.25, 0.04), Color(0.35, 0.36, 0.36), Color(0.52, 0.5, 0.45)]
	for i in 15:
		for l in rng.randi_range(1, 2):
			var x := -50.0 + i * 7.0 + rng.randf_range(-0.2, 0.2)
			YardKit.container(n, YardKit.at(x, l * YardKit.CH, 58.5 + rng.randf_range(-0.1, 0.1)), cols[rng.randi() % cols.size()], rng.randi_range(0, 13) if rng.randf() < 0.6 else -1, rng.randf() * 40.0, 0.35)
	# Kühlturm und Schornsteine
	var ct := Geo.new()
	var prof := PackedVector2Array()
	for i in 17:
		var f := i / 16.0
		prof.append(Vector2(17.0 * sqrt(0.36 + pow((f - 0.72) / 0.9, 2.0)) * 1.05, f * 52.0))
	ct.lathe(prof, 56, Vector3.ZERO, true)
	ct.lathe(prof, 56, Vector3.ZERO, true, true)
	YardKit.inst(n, ct.commit(null, YardKit.pbr("brush", 0.05, Color(1.35, 1.3, 1.25), 0, 1.0, 0.0)), YardKit.at(-150, 0, -120))
	YardKit.inst(n, ct.commit(), YardKit.at(-196, 0, -104)).material_override = YardKit.pbr("brush", 0.05, Color(1.35, 1.3, 1.25), 0, 1.0, 0.0)
	var ch := Geo.new()
	for q: Array in [[60, -112, 46, 2.2], [72, -118, 38, 1.8], [-70, 150, 34, 1.7]]:
		ch.lathe(PackedVector2Array([Vector2(q[3], 0), Vector2(q[3] * 0.62, q[2]), Vector2(q[3] * 0.72, q[2] + 0.3), Vector2(q[3] * 0.72, q[2] + 1.6), Vector2(q[3] * 0.5, q[2] + 1.6)]), 24, Vector3(q[0], 0, q[1]))
	YardKit.inst(n, ch.commit(null, YardKit.pbr("brick", 0.25, Color(0.72, 0.66, 0.62), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	# Hafenkräne im Gegenlicht
	for q: Array in [[-78, 118, 0.3], [-130, 160, 0.1], [70, 150, -0.4]]:
		var k := Geo.new()
		var hh := 34.0
		for sx: float in [-6.0, 6.0]:
			for sz: float in [-7.0, 7.0]:
				k.tube(Vector3(sx, 0, sz), Vector3(sx, hh, sz * 0.8), 0.55, 0.45, 4)
			k.tube(Vector3(sx, hh, -14), Vector3(sx, hh, 34), 0.6, 0.6, 4)
			k.tube(Vector3(sx, hh + 13, 0), Vector3(sx, hh, 30), 0.14, 0.14, 4)
			k.tube(Vector3(sx, hh + 13, 0), Vector3(sx, hh, -13), 0.14, 0.14, 4)
			k.tube(Vector3(sx, hh, -4), Vector3(sx, hh + 13, 0), 0.35, 0.35, 4)
			k.tube(Vector3(sx, hh, 4), Vector3(sx, hh + 13, 0), 0.35, 0.35, 4)
			k.tube(Vector3(sx, 10, -7), Vector3(sx, 10, 7), 0.4, 0.4, 4)
		for z: float in [-14.0, -7.0, 0.0, 7.0, 14.0, 21.0, 28.0, 34.0]:
			k.tube(Vector3(-6, hh, z), Vector3(6, hh, z), 0.3, 0.3, 4)
		YardKit.paint(YardKit.inst(n, k.commit(null, YardKit.painted()), YardKit.at(q[0], 0, q[1], q[2])), Color(0.18, 0.24, 0.32), 0.2)
	# Dampf aus den Türmen
	for q: Array in [[-150, 54, -120, 13.0], [-196, 54, -104, 13.0], [60, 48, -112, 2.6]]:
		n.add_child(Fx.steam(Vector3(q[0], q[1], q[2]), q[3]))
	# Straßenlaternen und Strommasten hinter dem Zaun
	for i in 6:
		YardKit.light_mast(n, Vector3(-45.0 + i * 19.0, 0, 48.5), PI, 8.0, i % 2 == 0)


# --- Mitte: Kreisverkehr mit Wasserturm ----------------------------------------------------

static func _roundabout(root: Node3D) -> void:
	var c := Vector3(ISLAND.x, 0, ISLAND.y)
	var g := Geo.new()
	# Bordstein in Segmenten + Kiesbett aus Beton
	g.lathe(PackedVector2Array([Vector2(ISLAND_R, 0.0), Vector2(ISLAND_R - 0.02, 0.13), Vector2(ISLAND_R - 0.06, 0.16), Vector2(ISLAND_R - 0.3, 0.16)]), 72, c)
	YardKit.inst(root, g.commit(null, YardKit.pbr("brush", 0.5, Color(1.25, 1.22, 1.15), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	var top := Geo.new()
	top.disc(c + Vector3(0, 0.15, 0), Vector3.UP, ISLAND_R - 0.28, 64)
	YardKit.inst(root, top.commit(null, YardKit.pbr("pit", 0.45, Color(1.25, 1.12, 1.0), 2, 1.0, 0.0)), Transform3D.IDENTITY)
	YardKit.water_tower(root, c + Vector3(0, 0.15, 0))
	YardKit.cyl_body(root, c, ISLAND_R, 0.16)
	YardKit.cyl_body(root, c, 3.9, 12.0)
	for k in 4:
		solid(c.x, c.z, ISLAND_R * 0.93, ISLAND_R * 0.38, k * PI * 0.25, "tank" if k == 0 else "", Color(0.55, 0.53, 0.48))
	# Reifen als Prallschutz rund um den Sockel
	for i in 18:
		var a := TAU * i / 18.0
		for l in 2:
			var p := c + Vector3(cos(a) * 4.3, 0.15 + 0.16 * l, sin(a) * 4.3)
			Props.add(root, "tyre", Transform3D(Basis(Vector3.UP, a * 2.3 + l) * Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0, 0.08, 0)), "", false, true, 90.0)


# --- Nordwest: offene Halle mit drei Regalreihen ---------------------------------------------

const RACK_X: Array[float] = [-53.0, -46.5, -40.0]
const RACK_Z0 := -37.4
const RACK_BAYS := 6
const RACK_BAY := 2.75


static func _hall(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Hall"
	root.add_child(n)
	var x0 := -61.5
	var x1 := -23.5
	var z0 := -43.6
	var z1 := -13.6
	var eave := 8.6
	var st := Geo.new()
	st.rust = 0.15
	var cols_x: Array[float] = [x0 + 0.4, -52.0, -42.5, -33.0, x1]
	for x in cols_x:
		for z: float in [z0 + 0.4, z1]:
			_hbeam(st, Vector3(x, 0, z), eave, 0.32)
			if z == z1 or x == x1:
				YardKit.box_body(n, Vector3(x, 4, z), Vector3(0.4, 8, 0.4))
				solid(x, z, 0.25, 0.25, 0.0, "low")
				var gd := Geo.new()
				gd.box(Vector3(x, 0.55, z), Vector3(0.5, 1.1, 0.5))
				YardKit.paint(YardKit.inst(n, gd.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.75, 0.48, 0.03), 0.5)
		# Fachwerkbinder
		var zc := (z0 + z1) * 0.5
		var half := (z1 - z0) * 0.5
		for sg: float in [-1.0, 1.0]:
			st.box(Vector3(x, eave + 0.1 + 0.75, zc + sg * half * 0.5), Vector3(0.18, 0.2, half * 1.02), Basis(Vector3.RIGHT, sg * atan(1.5 / half)))
			st.tube(Vector3(x, eave + 0.05, zc + sg * half), Vector3(x, eave + 0.05, zc), 0.08, 0.08, 4)
			for i in 6:
				var f0 := i / 6.0
				var f1 := (i + 1) / 6.0
				var a := Vector3(x, eave + 0.05, zc + sg * half * (1.0 - f0))
				var b := Vector3(x, eave + 0.1 + 1.5 * f1, zc + sg * half * (1.0 - f1))
				st.tube(a, b, 0.045, 0.045, 4)
				st.tube(Vector3(x, eave + 0.05, b.z), b, 0.045, 0.045, 4)
	for i in 9:  # Pfetten
		var f := i / 8.0
		var z := lerpf(z0, z1, f)
		var y := eave + 0.25 + 1.5 * (1.0 - absf(f * 2.0 - 1.0))
		st.box(Vector3((x0 + x1) * 0.5, y, z), Vector3(x1 - x0 + 1.2, 0.16, 0.08))
	for z: float in [z0 + 0.4, z1]:
		st.box(Vector3((x0 + x1) * 0.5, eave - 0.15, z), Vector3(x1 - x0, 0.35, 0.2))
	YardKit.paint(YardKit.inst(n, st.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.10, 0.17, 0.20), 0.3, -1, Color.WHITE, 1.0, 0.7)
	# Dach: Trapezblech mit Lichtbändern
	var roof := Geo.new()
	var sky := Geo.new()
	var zc2 := (z0 + z1) * 0.5
	var bays := 9
	var bw := (x1 - x0 + 1.6) / bays
	for i in bays:
		var xa := x0 - 0.8 + i * bw
		var lit := i % 2 == 1
		for sg: float in [-1.0, 1.0]:
			var ze := zc2 + sg * ((z1 - z0) * 0.5 + 0.7)
			var nn := Vector3(0, 1, sg * 0.1).normalized()
			var gg: Geo = roof
			var parts: Array = [[0.0, 1.0]]
			if lit:
				parts = [[0.0, 0.3], [0.3, 0.85], [0.85, 1.0]]
			for pt: Array in parts:
				gg = sky if lit and pt[0] == 0.3 else roof
				var za := lerpf(ze, zc2, pt[0])
				var zb := lerpf(ze, zc2, pt[1])
				var ya: float = eave + 0.36 + 1.55 * float(pt[0])
				var yb: float = eave + 0.36 + 1.55 * float(pt[1])
				gg.quad(Vector3(xa, ya, za), Vector3(xa + bw, ya, za), Vector3(xa + bw, yb, zb), Vector3(xa, yb, zb), nn, Vector2(i * bw, za), Vector2((i + 1) * bw, za + absf(zb - za)))
				gg.quad(Vector3(xa, ya - 0.06, za), Vector3(xa + bw, ya - 0.06, za), Vector3(xa + bw, yb - 0.06, zb), Vector3(xa, yb - 0.06, zb), -nn, Vector2(i * bw, za), Vector2((i + 1) * bw, za + absf(zb - za)))
	YardKit.inst(n, roof.commit(null, YardKit.pbr("corr", 0.55, Color(0.50, 0.55, 0.58), 0, 1.0, 0.3)), Transform3D.IDENTITY)
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.75, 0.82, 0.86, 0.38)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.35
	gl.cull_mode = BaseMaterial3D.CULL_DISABLED
	YardKit.inst(n, sky.commit(null, gl), Transform3D.IDENTITY, null, false)
	# Rück- und Seitenwand: Blech auf Betonsockel
	var wl := Geo.new()
	var so := Geo.new()
	wl.box(Vector3((x0 + x1) * 0.5, 1.2 + (eave - 1.0) * 0.5, z0), Vector3(x1 - x0 + 1.0, eave - 1.0, 0.12))
	wl.box(Vector3(x0, 1.2 + (eave - 1.0) * 0.5, (z0 + z1) * 0.5), Vector3(0.12, eave - 1.0, z1 - z0))
	for sg: float in [-1.0, 1.0]:  # Giebel im Westen
		wl.tri(Vector3(x0, eave + 0.2, zc2), Vector3(x0, eave + 0.2, zc2 + sg * 15.0), Vector3(x0, eave + 1.8, zc2), Vector3.RIGHT)
		wl.tri(Vector3(x0 - 0.1, eave + 0.2, zc2), Vector3(x0 - 0.1, eave + 0.2, zc2 + sg * 15.0), Vector3(x0 - 0.1, eave + 1.8, zc2), Vector3.LEFT)
	so.box(Vector3((x0 + x1) * 0.5, 0.6, z0 + 0.05), Vector3(x1 - x0 + 1.0, 1.2, 0.3))
	so.box(Vector3(x0 + 0.05, 0.6, (z0 + z1) * 0.5), Vector3(0.3, 1.2, z1 - z0))
	YardKit.inst(n, wl.commit(null, YardKit.pbr("boxp", 0.42, Color(0.62, 1.05, 1.45), 0, 1.0, 0.2)), Transform3D.IDENTITY)
	YardKit.inst(n, so.commit(null, YardKit.pbr("brush", 0.4, Color(1.1, 1.08, 1.02), 1, 1.0, 0.0)), Transform3D.IDENTITY)
	YardKit.box_body(n, Vector3((x0 + x1) * 0.5, 4, z0), Vector3(x1 - x0, 8, 0.4))

	# --- Regale mit Ware ---
	var levels := PackedFloat32Array([0.32, 2.15, 3.95, 5.75])
	var top := 7.1
	var goods := RandomNumberGenerator.new()
	goods.seed = 99
	for x in RACK_X:
		YardKit.rack_frame(n, x, RACK_Z0, RACK_BAYS, RACK_BAY, levels, top)
		var l := RACK_BAYS * RACK_BAY
		var zc := RACK_Z0 + l * 0.5
		YardKit.box_body(n, Vector3(x, top * 0.5, zc), Vector3(2.44, top, l + 0.2))
		solid(x, zc, 1.25, l * 0.5 + 0.1, 0.0, "rack", Color(0.78, 0.40, 0.12))
	_stock(n, goods, levels)

	# --- Kranbahn, Lampen, Kleinkram ---
	Props.add(n, "crane", YardKit.at(-31.0, 5.05, -26.0), "", true)
	var tb := Geo.new()  # Kranbahnträger auf Konsolen
	for x: float in [-36.9, -25.1]:
		tb.box(Vector3(x, 6.0, -28.6), Vector3(0.22, 0.4, 29.6))
	YardKit.paint(YardKit.inst(n, tb.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.10, 0.17, 0.20), 0.3)
	for x: float in [-49.8, -43.2, -31.0]:
		for z: float in [-36.0, -28.0, -20.0]:
			Props.add(n, "hlamp", YardKit.at(x, 6.9, z, x), "", true, false)
			var b := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.13
			sm.height = 0.26
			b.mesh = sm
			b.material_override = YardKit.glow(Color(1.0, 0.86, 0.62), 9.0)
			b.position = Vector3(x, 7.05, z)
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(b)
	for it: Array in [["scart", -58.8, -38.0, 0.3], ["tcart", -59.0, -31.0, 1.5], ["weld", -59.6, -25.6, 1.9], ["gen", -59.6, -22.8, 0.4], ["ext", -60.9, -28.0, 1.57],
			["htruck", -25.0, -41.6, 0.4], ["tcan", -26.4, -42.2, 0.0], ["ub2", -36.0, -42.8, 0.0], ["ext", -34.0, -43.0, 0.0]]:
		var kk: String = it[0]
		Props.add(n, kk, YardKit.at(it[1], 0, it[2], it[3]), "metal_trash_can_rust" if kk == "tcan" else "")
		var bb := Props.aabb(kk, "metal_trash_can_rust" if kk == "tcan" else "")
		YardKit.box_body(n, Vector3(it[1], bb.size.y * 0.5, it[2]), bb.size, it[3])
		solid(it[1], it[2], bb.size.x * 0.5, bb.size.z * 0.5, it[3], "low")


static func _hbeam(g: Geo, p: Vector3, h: float, s: float) -> void:
	g.box(p + Vector3(0, h * 0.5, 0), Vector3(0.02, h, s - 0.04))
	for sg: float in [-1.0, 1.0]:
		g.box(p + Vector3(0, h * 0.5, sg * (s * 0.5 - 0.01)), Vector3(s, h, 0.025))
	g.box(p + Vector3(0, 0.02, 0), Vector3(s + 0.18, 0.04, s + 0.18))


## Paletten mit echten Kartons, Fässern, Säcken und Kisten in die Regale stellen.
static func _stock(n: Node3D, rng: RandomNumberGenerator, levels: PackedFloat32Array) -> void:
	var dens: float = [0.55, 0.7, 0.82, 0.88][clampi(Settings.lvl("detail"), 0, 3)]
	var pal: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var cols := PackedColorArray()
	for x in RACK_X:
		for side: float in [-1.0, 1.0]:
			for li in levels.size():
				var y := levels[li]
				for b in RACK_BAYS:
					for slot in 2:
						if rng.randf() > dens:
							continue
						var p := Vector3(x + side * 0.6, y, RACK_Z0 + (b + 0.5) * RACK_BAY + (slot - 0.5) * 1.3)
						_pallet_load(n, p, rng.randf_range(-0.04, 0.04), rng, pal, boxes, cols, li <= 1 and Settings.lvl("detail") >= 1, 1.5)
	_flush_pallets(n, pal, boxes, cols)


static func _flush_pallets(n: Node3D, pal: Array[Transform3D], boxes: Array[Transform3D], cols: PackedColorArray) -> void:
	YardKit.multi(n, "Pallets", YardKit.pallet_mesh(), null, pal)
	YardKit.multi(n, "Boxes", carton_mesh(), YardKit.make_carton_material(), boxes, cols)


static func carton_mesh() -> Mesh:
	return BoxMesh.new()


## Eine beladene Palette (Unterkante bei p). Karton-Quader sammeln, echte Modelle direkt hinstellen. Liefert die Höhe.
static func _pallet_load(n: Node3D, p: Vector3, yaw: float, rng: RandomNumberGenerator, pal: Array[Transform3D], boxes: Array[Transform3D],
		cols: PackedColorArray, models: bool, max_h: float) -> float:
	var b := Basis(Vector3.UP, yaw)
	pal.append(Transform3D(b, p))
	var top := 0.145
	var r := rng.randf()
	if models and r < 0.55:
		var o := Transform3D(b, p + Vector3(0, top, 0))
		if r < 0.12:
			for i in 2:
				Props.add(n, ["bar1", "bar3", "bar2"][rng.randi() % 3], o * YardKit.at(0, 0, (i - 0.5) * 0.62, rng.randf() * TAU, 0.95), "", true, true, 80.0)
			return top + 0.88
		if r < 0.24:
			for l in 4:
				for i in 2:
					Props.add(n, "cbag", o * YardKit.at(0, l * 0.155, (i - 0.5) * 0.56, PI * 0.5 + (PI if l % 2 == 0 else 0.0), 0.95), "", true, true, 60.0)
			return top + 0.65
		if r < 0.34:
			Props.add(n, "mcr2", o * YardKit.at(0, 0, 0, PI * 0.5, 0.9), "", true, true, 80.0)
			Props.add(n, "mcr1", o * YardKit.at(0, 0.42, 0.0, PI * 0.5 + 0.05, 0.9), "old_military_crate_a|old_military_crate_lid_a|old_military_crate_latch_a", true, true, 80.0)
			return top + 0.72
		if r < 0.44:
			for i in 2:
				for l in 2:
					Props.add(n, "pbox", o * YardKit.at(0, l * 0.44, (i - 0.5) * 0.56, PI * 0.5), "", true, true, 60.0)
			return top + 0.88
		for i in 4:
			Props.add(n, "cbox", o * YardKit.at((i % 2 - 0.5) * 0.4, 0, (i / 2 - 0.5) * 0.55, rng.randf_range(-0.05, 0.05) + (PI if rng.randf() < 0.5 else 0.0), 0.98), "", true, true, 60.0)
		if rng.randf() < 0.6:
			Props.add(n, "cbox", o * YardKit.at(0.05, 0.335, rng.randf_range(-0.2, 0.2), rng.randf_range(-0.4, 0.4), 0.98), "", true, true, 60.0)
			return top + 0.68
		return top + 0.35
	var tone := Color(0.60, 0.44, 0.29).lightened(rng.randf_range(-0.08, 0.10))
	var layers := rng.randi_range(2, 4)
	var h := rng.randf_range(0.26, 0.42)
	for l in layers:
		if top + h > max_h:
			break
		var nx := 2
		var nz := 2 if h > 0.32 else 3
		for ix in nx:
			for iz in nz:
				if l == layers - 1 and rng.randf() < 0.15:
					continue
				var s := Vector3(0.78 / nx - 0.012, h - 0.006, 1.16 / nz - 0.012)
				boxes.append(Transform3D(b * Basis(Vector3.UP, rng.randf_range(-0.02, 0.02)) * Basis.from_scale(s), p + b * Vector3((ix + 0.5) * 0.78 / nx - 0.39, top + h * 0.5, (iz + 0.5) * 1.16 / nz - 0.58)))
				cols.push_back(tone.lightened(rng.randf_range(-0.05, 0.05)))
		top += h
	return top


# --- Norden: Ladezone vor der Fabrik ----------------------------------------------------------

static func _place(n: Node3D, key: String, x: float, z: float, yaw: float, sel: String = "", s: float = 1.0, y: float = 0.0, col: bool = true) -> void:
	Props.add(n, key, YardKit.at(x, y, z, yaw, s), sel)
	if col:
		var bb := Props.aabb(key, sel)
		var sz := bb.size * s
		YardKit.box_body(n, Vector3(x, y + sz.y * 0.5, z), sz, yaw)
		solid(x, z, sz.x * 0.5, sz.z * 0.5, yaw, "low")


static func _trailer(n: Node3D, x: float, z: float, yaw: float, c: Color, logo: int) -> void:
	var t := Node3D.new()
	t.transform = YardKit.at(x, 0, z, yaw)
	n.add_child(t)
	var g := Geo.new()
	g.rust = 0.4
	for sz: float in [-0.45, 0.45]:
		g.box(Vector3(0, 0.98, sz), Vector3(6.6, 0.24, 0.12))
	for i in 5:
		g.box(Vector3(-2.9 + i * 1.45, 1.02, 0), Vector3(0.12, 0.14, 2.3))
	for sz: float in [-0.7, 0.7]:
		g.box(Vector3(-2.3, 0.55, sz), Vector3(0.14, 1.0, 0.14))
		g.box(Vector3(-2.3, 0.05, sz), Vector3(0.3, 0.06, 0.3))
	g.box(Vector3(3.25, 0.75, 0), Vector3(0.08, 0.14, 2.3))
	YardKit.paint(YardKit.inst(t, g.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.05, 0.05, 0.055), 0.4)
	for ax: float in [1.3, 2.55]:
		for sz: float in [-1.02, 1.02]:
			for k: float in [0.0, 0.27]:
				Props.add(t, "tyre", Transform3D(Basis.from_scale(Vector3(1.68, 1.68, 1.6)), Vector3(ax, 0.5, sz - signf(sz) * k)), "", false)
		var rim := Geo.new()
		for sz: float in [-1.0, 1.0]:
			rim.tube(Vector3(ax, 0.5, sz * 0.5), Vector3(ax, 0.5, sz * 1.08), 0.29, 0.29, 20, true)
			rim.tube(Vector3(ax, 0.5, sz * 1.08), Vector3(ax, 0.5, sz * 1.14), 0.1, 0.08, 12, true)
		YardKit.inst(t, rim.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
	var lm := Geo.new()
	for sz: float in [-0.95, 0.95]:
		lm.box(Vector3(3.3, 0.76, sz), Vector3(0.03, 0.09, 0.3))
	YardKit.inst(t, lm.commit(null, Mats.std(Color(0.45, 0.01, 0.01), 0.2)), Transform3D.IDENTITY)
	YardKit.container(t, YardKit.at(0, 1.1, 0), c, logo, x * 1.7, 0.25)
	YardKit.box_body(n, Vector3(x, 1.9, z), Vector3(6.6, 3.8, 2.5), yaw)
	solid(x, z, 3.35, 1.3, yaw, "cont", c)


static func _north(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "North"
	root.add_child(n)
	_trailer(n, 6.1, -39.6, -PI * 0.5, Color(0.50, 0.49, 0.46), 12)
	_trailer(n, 10.3, -39.4, -PI * 0.5, Color(0.04, 0.12, 0.22), 9)
	_place(n, "car", -18.4, -40.0, 0.03)
	_place(n, "car", -15.2, -40.1, 0.0)
	_place(n, "ub1", -21.8, -30.6, PI * 0.5)
	_place(n, "ub2", -10.6, -43.3, 0.0)
	_place(n, "aircon", 1.0, -43.55, 0.0, "exterior_aircon_unit_rusted", 1.0, 1.9, false)
	_place(n, "aircon", -13.0, -43.55, 0.0, "exterior_aircon_unit_rusted", 1.0, 3.4, false)
	for q: Array in [[-1.2, -43.0], [0.0, -42.8], [-0.6, -42.2]]:
		_place(n, "tbag", q[0], q[1], q[0] * 7.0, "", 1.3)
	_place(n, "tcan", 0.9, -42.9, 0.2, "metal_trash_can")
	_ground_pallets(n, rng, [[13.8, -30.2, 0.1], [12.2, -29.6, 1.6], [-20.0, -26.6, 0.2], [-18.4, -27.4, 1.7]])
	# Straßeninsel mit Betonleitwand Richtung Kreisverkehr
	_barrier_line(n, [Vector2(-13.5, -24.6), Vector2(-13.5, -18.2)], "rb1")
	_barrier_line(n, [Vector2(11.5, -26.0), Vector2(11.5, -19.8)], "rb1")


static func _ground_pallets(n: Node3D, rng: RandomNumberGenerator, list: Array) -> void:
	var pal: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var cols := PackedColorArray()
	for q: Array in list:
		var h := _pallet_load(n, Vector3(q[0], 0, q[1]), q[2], rng, pal, boxes, cols, true, 1.7)
		YardKit.box_body(n, Vector3(q[0], h * 0.5, q[1]), Vector3(0.84, h, 1.24), q[2])
		solid(q[0], q[1], 0.42, 0.62, q[2], "low", Color(0.62, 0.46, 0.3))
	_flush_pallets(n, pal, boxes, cols)


## Betonleitwand entlang eines Linienzugs; jedes Element 1,55 m lang.
static func _barrier_line(n: Node3D, pts: Array, key: String = "rb1", gap: float = 0.04) -> void:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var l := a.distance_to(b)
		var c := maxi(1, int(round(l / (1.56 + gap))))
		var d := (b - a) / l
		var yaw := -atan2(d.y, d.x)
		for k in c:
			var p := a + d * (k + 0.5) * l / c
			var h := 0.83 if key == "rb1" else 1.11
			Props.add(n, key, YardKit.at(p.x, 0, p.y, yaw + (PI if k % 2 == 1 else 0.0)), "")
			YardKit.box_body(n, Vector3(p.x, h * 0.5, p.y), Vector3(l / c, h, 0.55), yaw)
		var m := (a + b) * 0.5
		solid(m.x, m.y, l * 0.5, 0.32, yaw, "low", Color(0.75, 0.74, 0.7))


static func _arc_pts(c: Vector2, r: float, a0: float, a1: float) -> Array:
	var out: Array = []
	var n := maxi(1, int(round(absf(deg_to_rad(a1 - a0)) * r / 1.62)))
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


# --- Nordost: Containerplatz -----------------------------------------------------------------

static func _containers(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Containers"
	root.add_child(n)
	var c: Array[Color] = [Color(0.035, 0.10, 0.20), Color(0.36, 0.05, 0.03), Color(0.06, 0.18, 0.12), Color(0.60, 0.24, 0.02), Color(0.33, 0.35, 0.36), Color(0.50, 0.47, 0.41), Color(0.05, 0.24, 0.30)]
	var a := deg_to_rad(60.0)
	# [x, z, Drehung, [Farben der Lagen], Aufschriften]
	var rows: Array = [
		[20.0, -35.0, a, [0, 5], [5, -1]], [28.0, -35.0, a, [1], [3]], [36.0, -35.0, a, [4, 6, 1], [9, 0, -1]], [44.0, -35.0, a, [2, 3], [13, -1]],
		[24.0, -20.0, -a, [3, 0], [2, 5]], [40.0, -20.0, -a, [6], [0]], [48.0, -20.0, -a, [5, 2], [1, 14]]]
	for r: Array in rows:
		for l in (r[3] as Array).size():
			YardKit.container(n, YardKit.at(r[0] + l * 0.06, l * YardKit.CH, r[1] - l * 0.05, r[2] + (PI if (int(r[0]) + l) % 3 == 0 else 0.0) + l * 0.012), c[r[3][l]], r[4][l], float(r[0]) * 1.3 + l * 9.0, rng.randf_range(0.22, 0.5))
		var h := YardKit.CH * (r[3] as Array).size()
		YardKit.box_body(n, Vector3(r[0], h * 0.5, r[1]), Vector3(YardKit.CL, h, YardKit.CW), r[2])
		solid(r[0], r[1], YardKit.CL * 0.5, YardKit.CW * 0.5, r[2], "cont", c[r[3][0]])
	# Durchfahr-Container: beidseitig offen
	var tx := 32.0
	var tz := -20.0
	YardKit.container(n, YardKit.at(tx, 0, tz, -a), c[1], 11, 5.0, 0.45, true)
	var b := Basis(Vector3.UP, -a)
	for s: float in [-1.0, 1.0]:
		var o := b * Vector3(0, 0, s * (YardKit.CW * 0.5 - 0.03))
		YardKit.box_body(n, Vector3(tx, 1.3, tz) + o, Vector3(YardKit.CL, 2.6, 0.14), -a)
		solid(tx + o.x, tz + o.z, YardKit.CL * 0.5, 0.1, -a, "cont", c[1])
	YardKit.box_body(n, Vector3(tx, YardKit.CH - 0.04, tz), Vector3(YardKit.CL, 0.1, YardKit.CW), -a)
	# flache Auffahrbleche, damit die Bodenbretter nicht stoßen
	for s: float in [-1.0, 1.0]:
		var e := Geo.new()
		e.quad(Vector3(-1.1, 0.005, 0.75), Vector3(1.1, 0.005, 0.75), Vector3(1.1, 0.165, 0), Vector3(-1.1, 0.165, 0), Vector3(0, 1, 0.2).normalized())
		var xf := Transform3D(b * Basis(Vector3.UP, PI * 0.5 * s), Vector3(tx, 0, tz) + b * Vector3(s * YardKit.CL * 0.5, 0, 0))
		YardKit.inst(n, e.commit(null, YardKit.pbr("mpl", 0.9, Color(0.8, 0.8, 0.8), 0, 0.85, 0.7)), xf)
		var w := Node3D.new()
		w.transform = xf
		n.add_child(w)
		YardKit.wedge_collider(PackedVector3Array([Vector3(-1.1, 0, 0.75), Vector3(1.1, 0, 0.75), Vector3(1.1, 0.165, 0), Vector3(-1.1, 0.165, 0), Vector3(1.1, 0, 0), Vector3(-1.1, 0, 0)]), w)
	YardKit.box_body(n, Vector3(tx, 0.082, tz), Vector3(YardKit.CL, 0.165, YardKit.CW), -a)
	# Portalkran über dem Platz
	var load_n := YardKit.gantry(n, 15.0, 49.8, -27.6, 2.6, 11.5)
	load_n.set_script(load("res://scripts/world/sway.gd"))
	for x: float in [15.0, 49.8]:
		for s: float in [-1.0, 1.0]:
			YardKit.box_body(n, Vector3(x, 1.5, -27.6 + s * 2.4), Vector3(0.7, 3.0, 1.4))
			solid(x, -27.6 + s * 2.4, 0.4, 0.75, 0.0, "low", Color(0.8, 0.45, 0.1))
	_ground_pallets(n, rng, [[57.0, -26.0, 0.1], [58.6, -26.2, 0.0], [57.6, -24.2, 1.5]])
	_place(n, "scart", 59.6, -20.0, 1.57)
	_place(n, "mcr2", 59.8, -41.8, 0.3)
	_place(n, "mcr1", 58.0, -42.4, 0.1)


# --- Osten ------------------------------------------------------------------------------------

static func _east(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "East"
	root.add_child(n)
	_place(n, "car", 57.4, 8.6, 1.52)
	_place(n, "ub2", 61.2, -11.5, -PI * 0.5)
	_place(n, "ub1", 61.2, -13.0, -PI * 0.5)
	_place(n, "tcan", 60.9, 4.9, 1.1)
	_ground_pallets(n, rng, [[58.8, -15.4, 0.05], [57.6, -15.2, -0.1]])
	# Leitwände: Straße zum Kreisverkehr hin leicht versetzt
	_barrier_line(n, [Vector2(26.0, -10.2), Vector2(32.5, -10.2)], "rb2")
	_barrier_line(n, [Vector2(38.0, 3.6), Vector2(44.4, 3.6)], "rb2")


# --- Süden: erhöhte Betonrampe ------------------------------------------------------------------

static func _deck(root: Node3D) -> void:
	var n := Node3D.new()
	n.name = "Deck"
	root.add_child(n)
	var x0 := DECK.position.x
	var x1 := DECK.end.x
	var z0 := DECK.position.y
	var z1 := DECK.end.y
	var h := DECK_H
	var top := Geo.new()
	top.quad(Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3.UP)
	var side := Geo.new()
	side.quad(Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3.FORWARD)
	side.quad(Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, h, z1), Vector3(x0, h, z1), Vector3.BACK)
	for s: float in [-1.0, 1.0]:
		var xd := s * x1
		var xf := s * RAMP_X
		for r: Array in [[z0, RAMP_Z0], [RAMP_Z1, z1]]:
			side.quad(Vector3(xd, 0, r[0]), Vector3(xd, 0, r[1]), Vector3(xd, h, r[1]), Vector3(xd, h, r[0]), Vector3(s, 0, 0))
		top.quad(Vector3(xf, 0.0, RAMP_Z0), Vector3(xf, 0.0, RAMP_Z1), Vector3(xd, h, RAMP_Z1), Vector3(xd, h, RAMP_Z0), Vector3(s * h, RAMP_X - x1, 0).normalized())
		side.tri(Vector3(xf, 0, RAMP_Z0), Vector3(xd, 0, RAMP_Z0), Vector3(xd, h, RAMP_Z0), Vector3.FORWARD)
		side.tri(Vector3(xf, 0, RAMP_Z1), Vector3(xd, 0, RAMP_Z1), Vector3(xd, h, RAMP_Z1), Vector3.BACK)
		YardKit.wedge_collider(PackedVector3Array([Vector3(xf, 0, RAMP_Z0), Vector3(xf, 0, RAMP_Z1), Vector3(xd, h, RAMP_Z0), Vector3(xd, h, RAMP_Z1), Vector3(xd, 0, RAMP_Z0), Vector3(xd, 0, RAMP_Z1)]), n)
		# Hindernislinien (Kanten sind nicht befahrbar)
		solid(s * (RAMP_X + x1) * 0.5, RAMP_Z0 - 0.05, (RAMP_X - x1) * 0.5, 0.06, 0.0, "edge")
		solid(s * (RAMP_X + x1) * 0.5, RAMP_Z1 + 0.05, (RAMP_X - x1) * 0.5, 0.06, 0.0, "edge")
		solid(xd, (z0 + RAMP_Z0) * 0.5, 0.06, (RAMP_Z0 - z0) * 0.5, 0.0, "edge")
		solid(xd, (z1 + RAMP_Z1) * 0.5, 0.06, (z1 - RAMP_Z1) * 0.5, 0.0, "edge")
	solid(0, z0, x1, 0.06, 0.0, "edge")
	solid(0, z1, x1, 0.06, 0.0, "edge")
	var tm := YardKit.inst(n, top.commit(null, ground_material(true)), Transform3D.IDENTITY)
	tm.layers = GROUND_LAYER
	YardKit.inst(n, side.commit(null, YardKit.pbr("slab", 0.42, Color(0.72, 0.71, 0.69), 0, 1.0, 0.0)), Transform3D.IDENTITY)
	YardKit.box_body(n, Vector3(0, h * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, h, z1 - z0))
	# Stahlkante, Rammpuffer, Geländer im Süden
	var st := Geo.new()
	st.rust = 0.8
	st.box(Vector3(0, h - 0.06, z0 - 0.005), Vector3(x1 - x0, 0.13, 0.02))
	st.box(Vector3(0, h - 0.06, z1 + 0.005), Vector3(x1 - x0, 0.13, 0.02))
	YardKit.paint(YardKit.inst(n, st.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.66, 0.42, 0.03), 0.5)
	var ru := Geo.new()
	for i in 7:
		ru.box(Vector3(-10.5 + i * 3.5, 0.95, z0 - 0.07), Vector3(0.28, 0.5, 0.13))
	YardKit.inst(n, ru.commit(null, Mats.rubber()), Transform3D.IDENTITY)
	var rl := Geo.new()
	for i in 13:
		if absf(-12.0 + i * 2.0) < 3.0:
			continue
		rl.tube(Vector3(-12.0 + i * 2.0, h, z1 - 0.12), Vector3(-12.0 + i * 2.0, h + 1.1, z1 - 0.12), 0.025, 0.025, 8)
	for y: float in [0.55, 1.1]:
		for s: float in [-1.0, 1.0]:
			rl.tube(Vector3(s * 4.0, h + y, z1 - 0.12), Vector3(s * 12.0, h + y, z1 - 0.12), 0.022, 0.022, 8)
	YardKit.inst(n, rl.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	YardKit.box_body(n, Vector3(0, h + 0.6, z1 - 0.1), Vector3(24, 1.2, 0.16))
	# Ladung auf der Rampe und im Durchgang dahinter
	Props.add(n, "bar3", YardKit.at(-10.6, h, 36.8, 0.4))
	Props.add(n, "bar3", YardKit.at(-10.0, h, 37.3, 1.4))
	Props.add(n, "jerry", YardKit.at(-9.4, h, 37.3, 0.3))
	Props.add(n, "mcr2", YardKit.at(10.5, h, 37.0, 0.08))
	YardKit.box_body(n, Vector3(-10.2, h + 0.45, 37.0), Vector3(1.4, 0.9, 1.0))
	YardKit.box_body(n, Vector3(10.5, h + 0.25, 37.0), Vector3(1.3, 0.5, 0.6))
	solid(-10.2, 37.0, 0.8, 0.5, 0.0, "low")
	solid(10.5, 37.0, 0.7, 0.35, 0.0, "low")
	_place(n, "tcan", 13.4, 37.0, 0.4, "metal_trash_can_rust")
	_place(n, "tyre", 14.8, 36.2, 0.0, "", 1.0, 0.0, false)


# --- Südwesten: Tanklager --------------------------------------------------------------------------

static func _tank_farm(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Tanks"
	root.add_child(n)
	var tc: Array[Color] = [Color(0.60, 0.59, 0.55), Color(0.52, 0.50, 0.44), Color(0.58, 0.58, 0.56)]
	for i in TANKS.size():
		var t: Array = TANKS[i]
		var p := Vector3(t[0], 0, t[1])
		YardKit.tank(n, p, t[2], t[3], tc[i], 6 + i, [2.4, 1.6, 0.4][i], 10.0 + i * 7.0)
		YardKit.cyl_body(n, p, t[2] + 0.45, t[3])
		for k in 4:
			solid(p.x, p.z, (t[2] + 0.45) * 0.94, (t[2] + 0.45) * 0.4, k * PI * 0.25, "tank" if k == 0 else "", Color(0.62, 0.61, 0.57))
	# Rohrbrücke zwischen den Tanks (4,6 m hoch, darunter frei)
	var g := Geo.new()
	g.rust = 0.45
	var pts: Array = [Vector3(-47, 4.9, 19), Vector3(-38.2, 4.9, 19.4), Vector3(-30, 4.9, 20)]
	for o: float in [-0.35, 0.0, 0.35]:
		var pr := 0.13 if o != 0.0 else 0.17
		g.tube(Vector3(-41.8, 4.9 + o * 0.2, 19.3 + o), Vector3(-33.6, 4.9 + o * 0.2, 19.3 + o), pr, pr, 16)
		g.tube(Vector3(-38.0 + o, 4.7, 19.3), Vector3(-38.0 + o, 4.7, 42.9), pr, pr, 16)
		g.tube(Vector3(-48.6 + o, 4.7, 24.4), Vector3(-48.6 + o, 4.7, 30.9), pr, pr, 16)
		for z: float in [23.0, 28.5, 34.0, 39.5]:
			g.tube(Vector3(-38.0 + o, 4.7, z - 0.04), Vector3(-38.0 + o, 4.7, z + 0.04), pr + 0.07, pr + 0.07, 16, true)
	YardKit.paint(YardKit.inst(n, g.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.40, 0.42, 0.42), 0.55, -1, Color.WHITE, 6.0)
	var s := Geo.new()
	s.rust = 0.4
	for z: float in [25.5, 42.3]:
		for sx: float in [-0.75, 0.75]:
			_hbeam(s, Vector3(-38.0 + sx, 0, z), 4.55, 0.18)
		s.box(Vector3(-38.0, 4.45, z), Vector3(1.9, 0.16, 0.16))
		YardKit.box_body(n, Vector3(-38.0, 2.2, z), Vector3(1.8, 4.4, 0.3))
		solid(-38.0, z, 0.95, 0.2, 0.0, "low")
	YardKit.paint(YardKit.inst(n, s.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.10, 0.17, 0.20), 0.4)
	# Ventilgruppe aus dem Rohrbaukasten
	for i in 3:
		Props.add(n, "pipe", YardKit.at(-41.0 + i * 0.75, 0.0, 14.6, 0.0, 1.5), "modular_industrial_pipes_01_pipe08")
		Props.add(n, "pipe", YardKit.at(-41.0 + i * 0.75, 0.55, 14.6, 0.0, 1.5), "modular_industrial_pipes_01_pipe01")
	YardKit.box_body(n, Vector3(-40.2, 0.8, 14.6), Vector3(2.4, 1.6, 0.6))
	solid(-40.2, 14.6, 1.25, 0.35, 0.0, "low")
	# Fässergruppen
	for q: Array in [[-57.6, 26.4, "bar1"], [-58.2, 25.8, "bar1"], [-57.5, 25.6, "bar3"], [-58.4, 26.6, "bar3"], [-24.6, 41.6, "bar1"], [-24.0, 41.0, "bar1"], [-25.2, 41.0, "bar3"]]:
		_place(n, q[2], q[0], q[1], rng.randf() * TAU)
	Props.add(n, "bar1", YardKit.at(-57.9, 0.88, 26.0, 0.6))
	_place(n, "lpg", -56.4, 27.0, 0.6)
	_place(n, "prop", -55.8, 26.4, 1.9)
	# niedrige Auffangmauer (Bögen mit Lücken)
	for arc: Array in [[-47.0, 19.0, 8.6, 200.0, 262.0], [-47.0, 19.0, 8.6, 318.0, 372.0]]:
		_barrier_line(n, _arc_pts(Vector2(arc[0], arc[1]), arc[2], arc[3], arc[4]), "rb2", 0.02)


# --- Südosten: Baustelle ---------------------------------------------------------------------------

static func _construction(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Construction"
	root.add_child(n)
	# Schikane aus zwei Bögen: dazwischen eine S-Kurve
	_barrier_line(n, _arc_pts(Vector2(33.0, 19.0), 7.0, -75.0, 78.0), "rb1", 0.02)
	_barrier_line(n, _arc_pts(Vector2(52.5, 21.0), 7.6, 112.0, 248.0), "rb1", 0.02)
	# Betonrohr zum Durchfahren + Rohrstapel
	YardKit.big_pipe(n, Vector3(33.0, 0, 34.0), 0.12, 6.4)
	for s: float in [-1.0, 1.0]:
		var o := Basis(Vector3.UP, 0.12) * Vector3(0, 0, s * 2.0)
		solid(33.0 + o.x, 34.0 + o.z, 3.2, 0.35, 0.12, "tank", Color(0.66, 0.65, 0.61))
	var g := Geo.new()
	var b := Basis(Vector3.BACK, -PI * 0.5)
	for q: Array in [[0.0, 0.82], [1.72, 0.82], [3.44, 0.82], [0.86, 2.30], [2.58, 2.30], [1.72, 3.78]]:
		var oo := Vector3(0, q[1], q[0])
		g.lathe(PackedVector2Array([Vector2(0.82, 0), Vector2(0.82, 4.4)]), 32, oo, false, false, Vector4(-1, 0, 0, 0), b)
		g.lathe(PackedVector2Array([Vector2(0.68, 0), Vector2(0.68, 4.4)]), 32, oo, false, true, Vector4(-1, 0, 0, 0), b)
		g.disc(oo, Vector3.LEFT, 0.82, 32, 0.68)
		g.disc(oo + Vector3(4.4, 0, 0), Vector3.RIGHT, 0.82, 32, 0.68)
	YardKit.inst(n, g.commit(null, YardKit.pbr("brush", 0.45, Color(1.15, 1.12, 1.05), 0, 1.0, 0.0)), YardKit.at(29.4, 0, 14.0 + 1.6, 0.0))
	YardKit.box_body(n, Vector3(31.6, 2.0, 17.3), Vector3(4.4, 4.0, 5.2))
	solid(31.6, 17.3, 2.3, 2.7, 0.0, "tank", Color(0.66, 0.65, 0.61))
	# Gerüst vor der Betonwand
	YardKit.scaffold(n, Vector3(60.9, 0, 29.8), PI * 0.5, 5, 3)
	YardKit.box_body(n, Vector3(61.3, 3, 23.4), Vector3(1.2, 6, 13.0))
	solid(61.3, 23.4, 0.7, 6.5, 0.0, "low")
	# Baumaterial
	for q: Array in [[54.0, 20.0, 0.2], [55.4, 21.6, 1.4], [54.2, 23.2, 0.1]]:
		_ground_pallets(n, rng, [q])
	_place(n, "gen", 52.0, 18.6, 0.5)
	_place(n, "weld", 30.0, 21.8, 2.4)
	_place(n, "tcart", 33.8, 22.4, 0.3)
	for q: Array in [[50.6, 24.4, 0.4], [57.0, 13.8, 2.4], [28.2, 25.4, 3.6]]:
		Props.add(n, "flood", YardKit.at(q[0], 0, q[1], q[2], 1.15), "flood_lights_stand_double_a|flood_lights_standing_double_a|flood_lights_tripod_double_a")
	_place(n, "wcr", 51.2, 22.6, 0.8)
	_place(n, "jerry", 52.9, 18.3, 0.2)
	# Reifenstapel als Prallschutz an der Ausfahrt der Schikane
	for q: Array in [[40.4, 29.6], [41.3, 29.9], [42.2, 29.7], [44.4, 11.8], [45.3, 11.6]]:
		for l in 4:
			Props.add(n, "tyre", Transform3D(Basis(Vector3.UP, l * 1.7 + q[0]) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * 1.35), Vector3(q[0] + rng.randf_range(-0.04, 0.04), 0.11 + l * 0.215, q[1])), "", false)
		YardKit.cyl_body(n, Vector3(q[0], 0, q[1]), 0.42, 0.9)
		solid(q[0], q[1], 0.36, 0.36, 0.0, "low", Color(0.2, 0.2, 0.22))
	# Schilder und Absperrgitter
	_place(n, "wsign", 26.6, 27.6, 0.4, "", 1.2, 0.0, false)


# --- Westen ------------------------------------------------------------------------------------------

static func _west(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "West"
	root.add_child(n)
	_place(n, "ub1", -61.2, 4.6, PI * 0.5)
	_ground_pallets(n, rng, [[-58.6, -10.6, 0.1], [-57.0, -10.8, 0.0], [-58.0, 5.6, 1.4]])
	_barrier_line(n, [Vector2(-33.0, 4.4), Vector2(-26.6, 4.4)], "rb1")
	_barrier_line(n, [Vector2(-42.6, -9.6), Vector2(-36.2, -9.6)], "rb1")
	_place(n, "scart", -44.0, 5.2, 0.1)


# --- Stationen, Sprünge, lose Teile, Licht -----------------------------------------------------------------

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
		solid(s[0] + back.x, s[1] + back.z, 1.5, 1.05, s[2], "low", Color(0.35, 0.36, 0.38))
		YardKit.box_body(root, Vector3(s[0] + back.x, y + 0.85, s[1] + back.z), Vector3(2.9, 1.7, 2.0), s[2])
	return out


static func _jumps(root: Node3D, pads: Array[Node3D]) -> void:
	# [x, z, Drehung]: Fahrtrichtung -Z gedreht
	for k: Array in [[17.6, 8.0, -PI * 0.5], [-17.0, 10.0, PI * 0.5]]:
		YardKit.kicker(root, Vector3(k[0], 0, k[1]), k[2])
		solid(k[0], k[1], 1.9, 2.8, k[2], "low", Color(0.8, 0.5, 0.1))
		var d := Vector3(-sin(k[2]), 0, -cos(k[2]))
		var p := Vector3(k[0], 0, k[1]) - d * 6.6
		pads.append(YardKit.booster(root, p, k[2]))
		# Fässerreihe hinter der Schanze zum Drüberspringen
		for i in 6:
			var q := Vector3(k[0], 0, k[1]) + d * 4.4 + Vector3(-d.z, 0, d.x) * (i - 2.5) * 0.66
			Props.add(root, "bar3" if i % 2 == 0 else "bar1", YardKit.at(q.x, 0, q.z, i * 1.3))
			YardKit.cyl_body(root, q, 0.31, 0.9)
		var qc := Vector3(k[0], 0, k[1]) + d * 4.4
		solid(qc.x, qc.z, 2.0, 0.32, k[2], "low", Color(0.75, 0.2, 0.15))
	for s: float in [-1.0, 1.0]:  # Anlauf zu den Auffahrten der Rampe
		pads.append(YardKit.booster(root, Vector3(s * 25.2, 0, 29.5), s * PI * 0.5))
	pads.append(YardKit.booster(root, Vector3(-20.5, 0, -14.8), 0.0))
	pads.append(YardKit.booster(root, Vector3(55.5, 0, 14.6), 0.0))


static func _loose_props(root: Node3D, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.name = "Loose"
	root.add_child(n)
	# Leitkegel: Slalom am Containerplatz, Trichter vor dem Rohr, Baustelle
	for i in 7:
		YardKit.cone(n, 21.0 + i * 4.2, -27.5 + (0.9 if i % 2 == 0 else -0.9))
	for q: Array in [[26.4, 31.4], [26.0, 33.0], [26.2, 36.6], [39.4, 31.6], [39.8, 36.4], [44.0, 24.0], [43.2, 18.0], [43.6, 14.0], [-24.5, 25.0], [-24.8, 34.2], [24.5, 25.0], [24.8, 34.2],
			[-8.6, -30.0], [-8.4, -33.4], [0.6, -30.2], [47.0, -8.4], [47.0, 1.4], [-46.6, -7.6], [-46.4, 2.0], [-21.4, -21.0], [-40.6, 9.4], [-35.0, 11.6]]:
		YardKit.cone(n, q[0], q[1])
	# umwerfbare Fässer und Kisten
	var cy := CylinderShape3D.new()
	cy.radius = 0.29
	cy.height = 0.88
	for q: Array in [[-27.6, -10.6], [-26.9, -10.2], [-27.2, -11.2], [16.0, 17.0], [16.6, 17.5], [16.1, 18.0], [-16.8, 20.6], [-17.4, 20.0], [44.8, -12.0], [45.4, -12.5]]:
		var rb := YardKit.loose(n, Vector3(q[0], 0, q[1]), rng.randf() * TAU, 9.0, cy, 0.44)
		Props.add(rb, "bar2")
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.39, 0.34, 0.52)
	for base: Array in [[-10.0, -18.6, 0.2], [20.6, -6.0, 1.3], [-22.6, 15.4, 0.7], [44.0, -29.0, 0.4]]:
		var b := Basis(Vector3.UP, base[2])
		for r in 3:
			for k in 3 - r:
				var p := Vector3(base[0], 0.01 + r * 0.345, base[1]) + b * Vector3((k - (2 - r) * 0.5) * 0.42, 0, 0)
				Props.add(YardKit.loose(n, p, base[2] + rng.randf_range(-0.06, 0.06), 3.0, bx, 0.17), "cbox", Transform3D.IDENTITY, "", true, true, 90.0)
	var cr := BoxShape3D.new()
	cr.size = Vector3(0.51, 0.25, 0.41)
	for base: Array in [[-12.0, 14.0, 0.5], [22.8, 24.4, 0.1], [-50.4, 9.4, 0.9]]:
		for k in 6:
			var p := Vector3(base[0] + (k % 2) * 0.55, 0.005 + (k / 2) * 0.255, base[1])
			Props.add(YardKit.loose(n, p, rng.randf_range(-0.05, 0.05), 1.6, cr, 0.125), "pcr2" if k % 3 else "pcr1", Transform3D.IDENTITY, "", true, true, 80.0)


static func _lights(root: Node3D) -> void:
	for q: Array in [[-22.0, -11.6, 0.6], [22.0, -11.6, -0.6], [-22.6, 12.6, 2.6], [23.0, 12.4, -2.6], [13.4, 40.6, 0.1], [-13.4, 40.6, -0.1], [50.0, -42.6, PI], [60.6, 12.4, 1.2]]:
		YardKit.light_mast(root, Vector3(q[0], 0, q[1]), q[2])
		solid(q[0], q[1], 0.2, 0.2, 0.0, "low")
	# Wandlampen an der Fabrik
	for x: float in [-17.0, -8.0, 0.4, 24.4, 33.4, 42.4, 51.4]:
		Props.add(root, "wlamp", YardKit.at(x, 2.55, -HALF_Z + 0.12), "", true, false)
	if Settings.lvl("shadow") < 1:
		return
	for q: Array in [[-49.8, 6.6, -28.0, 13.0, 3.4], [-43.2, 6.6, -28.0, 13.0, 3.4], [-31.0, 6.6, -30.0, 14.0, 4.2], [-31.0, 6.6, -20.0, 13.0, 3.2]]:
		var l := OmniLight3D.new()
		l.position = Vector3(q[0], q[1], q[2])
		l.omni_range = q[3]
		l.light_energy = q[4]
		l.light_color = Color(1.0, 0.80, 0.55)
		l.omni_attenuation = 1.2
		l.light_size = 0.3
		l.light_volumetric_fog_energy = 0.4
		root.add_child(l)


## Freie Plätze für Bomben: Raster über den ganzen Hof, frei von Hindernissen, Stationen und Boostern.
static func _spots(rng: RandomNumberGenerator, pads: Array[Node3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var x := -57.0
	while x <= 57.0:
		var z := -39.0
		while z <= 40.0:
			var p := Vector2(x + rng.randf_range(-1.3, 1.3), z + rng.randf_range(-1.3, 1.3))
			var ok := is_free(p.x, p.y, 1.7) and absf(p.x) < HALF_X - 3.5 and absf(p.y) < HALF_Z - 3.0
			if ok and absf(p.x) + absf(p.y) > 91.0:
				ok = false
			for s: Array in STATIONS:
				if ok and Vector2(s[0], s[1]).distance_to(p) < 7.0:
					ok = false
			for pd in pads:
				if ok and Vector2(pd.position.x, pd.position.z).distance_to(p) < 4.0:
					ok = false
			if ok and height_at(p.x, p.y) > 0.02 and height_at(p.x, p.y) < DECK_H:
				ok = false  # nicht auf den Schrägen
			if ok:
				out.push_back(Vector3(p.x, height_at(p.x, p.y), p.y))
			z += 5.2
		x += 5.2
	return out
