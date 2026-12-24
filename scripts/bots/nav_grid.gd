class_name NavGrid
extends RefCounted
## Wegfindung für Computergegner: A*-Raster (1 m Zellen) über die Halle. Hindernisse sind aufgeblasen
## (Wagenbreite + Rand), sonst bleiben Bots an Kanten und Stapeln hängen.

const CELL := 1.0

var w: int = 0
var h: int = 0
var ox: float = 0.0
var oz: float = 0.0
var astar := AStarGrid2D.new()


## solids: Array von {c: Vector2 (x,z), h: Vector2 (halbe Maße), yaw: float}
func build(solids: Array, half_x: float, half_z: float, inflate: float = 1.0, wall_margin: float = 1.6) -> void:
	ox = -half_x
	oz = -half_z
	w = int(half_x * 2.0 / CELL)
	h = int(half_z * 2.0 / CELL)
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	# Wände
	var wm := int(ceil(wall_margin / CELL))
	for x in w:
		for z in h:
			if x < wm or z < wm or x >= w - wm or z >= h - wm:
				astar.set_point_solid(Vector2i(x, z), true)
	for s in solids:
		var c: Vector2 = s["c"]
		var hh: Vector2 = s["h"] + Vector2(inflate, inflate)
		var yaw: float = s["yaw"]
		var r := hh.length()
		var cx0 := int(floor((c.x - r - ox) / CELL))
		var cx1 := int(ceil((c.x + r - ox) / CELL))
		var cz0 := int(floor((c.y - r - oz) / CELL))
		var cz1 := int(ceil((c.y + r - oz) / CELL))
		var cs := cos(yaw)
		var sn := sin(yaw)
		for x in range(maxi(cx0, 0), mini(cx1, w - 1) + 1):
			for z in range(maxi(cz0, 0), mini(cz1, h - 1) + 1):
				var wp := Vector2(ox + (float(x) + 0.5) * CELL, oz + (float(z) + 0.5) * CELL) - c
				# ins lokale Rechteck drehen
				var lx := wp.x * cs - wp.y * sn
				var lz := wp.x * sn + wp.y * cs
				if absf(lx) <= hh.x and absf(lz) <= hh.y:
					astar.set_point_solid(Vector2i(x, z), true)


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int((p.x - ox) / CELL), 0, w - 1), clampi(int((p.z - oz) / CELL), 0, h - 1))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(ox + (float(c.x) + 0.5) * CELL, 0.0, oz + (float(c.y) + 0.5) * CELL)


func nearest_free(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 12):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var n := Vector2i(c.x + dx, c.y + dz)
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and not astar.is_point_solid(n):
					return n
	return c


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := nearest_free(world_to_cell(from))
	var b := nearest_free(world_to_cell(to))
	var ids := astar.get_id_path(a, b)
	for c in ids:
		out.append(cell_to_world(c))
	return out


## Nur die Punkte, zu denen man vom Start aus wirklich hinfahren kann (keine zugestellten Ecken).
func reachable_only(from: Vector3, points: PackedVector3Array) -> PackedVector3Array:
	var seen := PackedByteArray()
	seen.resize(w * h)
	var todo: Array[Vector2i] = [nearest_free(world_to_cell(from))]
	seen[todo[0].y * w + todo[0].x] = 1
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h or seen[n.y * w + n.x] == 1 or astar.is_point_solid(n):
				continue
			seen[n.y * w + n.x] = 1
			todo.append(n)
	var out := PackedVector3Array()
	for p in points:
		var c := world_to_cell(p)
		if seen[c.y * w + c.x] == 1:
			out.append(p)
	return out
