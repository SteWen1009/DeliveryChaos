class_name Maps
extends RefCounted
## Die Karten des Spiels. Jede hat einen Namen, ein Vorschaubild, eine eigene Bestenliste und eine Bauklasse
## (Yard = Industriehof, Warehouse = Lagerhalle, Mine = Goldmine, Village = Bergdorf). Hier liegt auch die gemeinsame Liste der Hindernisse
## (für Wegfindung, freie Bombenplätze und Minikarte).

const YARD := 0
const HALL := 1
const MINE := 2
const VILLAGE := 3

const LIST: Array[Dictionary] = [
	{"id": "yard", "name": "INDUSTRIEHOF", "text": "Draußen in der Abendsonne: Containerplatz mit Kran, Tanklager, Baustelle, Rampen und Schanzen.",
		"picture": "res://assets/maps/yard.jpg", "board": "user://bombenliste.cfg"},
	{"id": "hall", "name": "LAGERHALLE", "text": "Drinnen im Logistikzentrum: Hochregale, Förderbänder, Kühlhaus, Laderampen und fahrende Roboter.",
		"picture": "res://assets/maps/hall.jpg", "board": "user://bombenliste_halle.cfg"},
	{"id": "mine", "name": "GOLDMINE", "text": "Ein ausgehöhlter Berg voller Goldadern: zwei riesige Hallen, Goldhaufen, Grubenbahn, Förderturm und Goldgräberstadt.",
		"picture": "res://assets/maps/mine.jpg", "board": "user://bombenliste_mine.cfg"},
	{"id": "dorf", "name": "BERGDORF", "text": "Winterabend in den Alpen: verwinkelte Gassen, Kirche, Seilbahn, Rodelhügel – und spiegelglattes Eis auf Teich und Bach.",
		"picture": "res://assets/maps/dorf.jpg", "board": "user://bombenliste_dorf.cfg"},
]

static var current: int = YARD
static var info: Dictionary = {}
static var solids: Array = []


static func map_name(i: int = -1) -> String:
	return L.t(str(LIST[current if i < 0 else i]["name"]))


## Baut die gewählte Karte. Liefert: stations, spots (freie Plätze für Bomben), pads, spawn, root.
static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	solids = []
	var t0 := Time.get_ticks_msec()
	match current:
		HALL: info = Warehouse.build(parent, opts)
		MINE: info = Mine.build(parent, opts)
		VILLAGE: info = Village.build(parent, opts)
		_: info = Yard.build(parent, opts)
	if App.test_mode:
		print("[KARTE] %s gebaut in %d ms" % [map_name(), Time.get_ticks_msec() - t0])
	return info


## Halbe Ausdehnung der Karte in x und z.
static func half() -> Vector2:
	match current:
		HALL: return Vector2(Warehouse.HALF_X, Warehouse.HALF_Z)
		MINE: return Vector2(Mine.HALF_X, Mine.HALF_Z)
		VILLAGE: return Vector2(Village.HALF_X, Village.HALF_Z)
	return Vector2(Yard.HALF_X, Yard.HALF_Z)


static func outline() -> PackedVector2Array:
	match current:
		HALL: return Warehouse.OUTLINE
		MINE: return Mine.OUTLINE
		VILLAGE: return Village.OUTLINE
	return Yard.OUTLINE


## Zeichnet die Flächen der Minikarte (Rechteck, Kreis, Vieleck in Weltmetern).
static func draw(rect: Callable, disc: Callable, poly: Callable) -> void:
	match current:
		HALL: Warehouse.draw_map(rect, disc)
		MINE: Mine.draw_map(rect, disc, poly)
		VILLAGE: Village.draw_map(rect, disc, poly)
		_: Yard.draw_map(rect, disc)


## Höhe des Geländes.
static func height_at(x: float, z: float) -> float:
	match current:
		HALL: return Warehouse.height_at(x, z)
		MINE: return Mine.height_at(x, z)
		VILLAGE: return Village.height_at(x, z)
	return Yard.height_at(x, z)


## Höhe dessen, worauf man an dieser Stelle steht: auf Brücken die Fahrbahn, sonst das Gelände.
static func floor_at(x: float, y: float, z: float) -> float:
	match current:
		MINE: return Mine.floor_at(x, y, z)
		VILLAGE: return Village.floor_at(x, y, z)
	return height_at(x, z)


## Haftung des Bodens (1 = normal, weniger = rutschig).
static func grip_at(x: float, z: float) -> float:
	match current:
		HALL: return Warehouse.grip_at(x, z)
		MINE: return 0.86
		VILLAGE: return Village.grip_at(x, z)
	return 1.0


## Umwege: In der Schlucht und im Dorf führt selten ein gerader Weg zum Ziel, darum brennen die Zünder dort etwas länger.
static func detour() -> float:
	return [1.0, 1.0, 1.22, 1.12][current]


## Wie stark der Boden rüttelt (m): rauer Asphalt draußen, geschliffener Beton in der Halle, Schotter, Schnee.
static func roughness() -> float:
	return [0.0038, 0.0014, 0.0058, 0.0030][current]


## Nummer der Betonplatte an einer Stelle (die Fugen liegen wie in hall_ground.gdshader alle 6 m).
static func slab(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + 2.0) / 6.0), floori((p.z + 1.0) / 6.0)) if current == HALL else Vector2i.ZERO


## Hindernis für Wegfindung und Minikarte. kind: "" | "cont" | "tank" | "rack" | "wall" | "low" | "edge"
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


static func nav() -> NavGrid:
	var n := NavGrid.new()
	n.build(solids, half().x, half().y)
	return n
