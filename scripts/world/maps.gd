class_name Maps
extends RefCounted
## Die Karten des Spiels. Jede hat einen Namen, ein Vorschaubild, eine eigene Bestenliste und eine Bauklasse
## (Yard = Industriehof, Warehouse = Lagerhalle). Hier liegt auch die gemeinsame Liste der Hindernisse
## (für Wegfindung, freie Bombenplätze und Minikarte).

const YARD := 0
const HALL := 1

const LIST: Array[Dictionary] = [
	{"id": "yard", "name": "INDUSTRIEHOF", "text": "Draußen in der Abendsonne: Containerplatz mit Kran, Tanklager, Baustelle, Rampen und Schanzen.",
		"picture": "res://assets/maps/yard.jpg", "board": "user://bombenliste.cfg"},
	{"id": "hall", "name": "LAGERHALLE", "text": "Drinnen im Logistikzentrum: Hochregale, Förderbänder, Kühlhaus, Laderampen und fahrende Roboter.",
		"picture": "res://assets/maps/hall.jpg", "board": "user://bombenliste_halle.cfg"},
]

static var current: int = YARD
static var info: Dictionary = {}
static var solids: Array = []


static func map_name(i: int = -1) -> String:
	return str(LIST[current if i < 0 else i]["name"])


## Baut die gewählte Karte. Liefert: stations, spots (freie Plätze für Bomben), pads, spawn, root.
static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	solids = []
	info = Warehouse.build(parent, opts) if current == HALL else Yard.build(parent, opts)
	return info


## Halbe Ausdehnung der Karte in x und z.
static func half() -> Vector2:
	return Vector2(Warehouse.HALF_X, Warehouse.HALF_Z) if current == HALL else Vector2(Yard.HALF_X, Yard.HALF_Z)


static func height_at(x: float, z: float) -> float:
	return Warehouse.height_at(x, z) if current == HALL else Yard.height_at(x, z)


## Haftung des Bodens (1 = normal, weniger = rutschig).
static func grip_at(x: float, z: float) -> float:
	return Warehouse.grip_at(x, z) if current == HALL else 1.0


## Wie stark der Boden rüttelt (m): rauer Asphalt draußen, geschliffener Beton in der Halle.
static func roughness() -> float:
	return 0.0014 if current == HALL else 0.0038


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
