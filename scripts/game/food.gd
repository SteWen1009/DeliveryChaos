class_name Food
extends RefCounted
## Katalog der Lebensmittel: Name, Haltbarkeit und ein kleines prozedurales Modell mit Farbverlauf frisch -> verdorben.
## Die Modelle werden einmal gebaut (Spec) und von Parcel pro Stück mit eigenen Materialien aufgesetzt.
##   Milch wird sauer (gelbgrün, bläht sich), Pizza/Burger/Hähnchen werden kalt (Dampf hört auf, Farben matt),
##   Bananen werden braun, Eis schmilzt, Salat welkt, Brot/Käse/Joghurt/Erdbeeren schimmeln, Fisch kippt (Fliegen).

const MILK := 0
const PIZZA := 1
const BANANA := 2
const ICE := 3
const BURGER := 4
const SALAD := 5
const BREAD := 6
const FISH := 7
const BERRY := 8
const CHICKEN := 9
const YOGURT := 10
const CHEESE := 11
const COUNT := 12

const NAMES: PackedStringArray = ["Milch", "Pizza", "Bananen", "Eis", "Burger", "Salat", "Brot", "Fisch", "Erdbeeren",
	"Hähnchen", "Joghurt", "Käse"]
## Sekunden, bis das Lebensmittel ganz verdorben ist
const LIFE: PackedFloat32Array = [70.0, 55.0, 90.0, 40.0, 55.0, 75.0, 100.0, 55.0, 70.0, 60.0, 80.0, 100.0]
## Was mit dem Lebensmittel passiert (für die Meldung "… zählt trotzdem")
const SPOIL_TEXT: PackedStringArray = [
	"Die Milch ist sauer", "Die Pizza ist kalt", "Die Bananen sind braun", "Das Eis ist geschmolzen",
	"Der Burger ist kalt", "Der Salat ist welk", "Das Brot ist verschimmelt", "Der Fisch ist verdorben",
	"Die Erdbeeren sind verschimmelt", "Das Hähnchen ist kalt", "Der Joghurt ist schlecht", "Der Käse ist verschimmelt"]
const HOT: Array[int] = [PIZZA, BURGER, CHICKEN]  ## dampfen, solange sie frisch sind
const FLIES: Array[int] = [BANANA, SALAD, BREAD, FISH, BERRY, CHEESE]  ## Fliegen, wenn sie verdorben sind
const GAS: Array[int] = [MILK, YOGURT, FISH]  ## grünliche Dunstwolke, wenn sie verdorben sind

static var _specs: Dictionary = {}


static func food_name(kind: int) -> String:
	return NAMES[posmod(kind, COUNT)]


## 0 frisch, 1 wird schlecht, 2 abgelaufen
static func state_of(fresh: float) -> int:
	if fresh > 0.62:
		return 0
	if fresh > 0.2:
		return 1
	return 2


static func fresh_color(fresh: float) -> Color:
	if fresh > 0.62:
		return Color(0.45, 0.9, 0.5)
	if fresh > 0.2:
		return Color(1.0, 0.78, 0.2)
	return Color(1.0, 0.35, 0.3)


# --- Modell-Spec -----------------------------------------------------------------------------------------------

## Teilliste: [{mesh, fresh, spoil, rough, rough_spoil, metal, tag, overlay}]; tags: pivots-Dictionary.
static func spec(kind: int) -> Dictionary:
	kind = posmod(kind, COUNT)
	if _specs.has(kind):
		return _specs[kind]
	var b := Builder.new()
	b.rng.seed = 9100 + kind * 31
	match kind:
		MILK: _milk(b)
		PIZZA: _pizza(b)
		BANANA: _banana(b)
		ICE: _ice(b)
		BURGER: _burger(b)
		SALAD: _salad(b)
		BREAD: _bread(b)
		FISH: _fish(b)
		BERRY: _berry(b)
		CHICKEN: _chicken(b)
		YOGURT: _yogurt(b)
		_: _cheese(b)
	_specs[kind] = {"parts": b.parts, "pivots": b.pivots, "height": b.height}
	return _specs[kind]


## Sammelt Teile: jeder Aufruf von part() macht aus dem MeshBuilder eine Fläche mit Farbverlauf.
class Builder:
	var parts: Array = []
	var pivots: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	var height: float = 0.4

	func mb() -> MeshBuilder:
		return MeshBuilder.new()

	func part(m: MeshBuilder, fresh: Color, spoil: Color, rough: float = 0.6, tag: String = "", overlay: bool = false,
			rough_spoil: float = -1.0, metal: float = 0.0) -> void:
		if m.is_empty():
			return
		parts.append({"mesh": m.build(), "fresh": fresh, "spoil": spoil, "rough": rough,
			"rough_spoil": rough if rough_spoil < 0.0 else rough_spoil, "metal": metal, "tag": tag, "overlay": overlay})

	## Schimmel-/Fleckenpunkte als kleine Kugeln (Overlay: wird erst mit dem Verderben sichtbar).
	func spots(points: Array, color: Color, radius: float = 0.016) -> void:
		var m := MeshBuilder.new()
		for p in points:
			var r := radius * rng.randf_range(0.7, 1.3)
			m.add_ellipsoid(p, Vector3(r, r * 0.7, r), Basis.IDENTITY, 8, 3)
		part(m, color, color, 0.9, "", true)


static func _c(r: float, g: float, b: float) -> Color:
	return Color(r, g, b)


# --- die einzelnen Lebensmittel ------------------------------------------------------------------------------------

static func _milk(b: Builder) -> void:
	var carton := b.mb()
	var band := b.mb()
	var cap := b.mb()
	for sx in [-0.115, 0.115]:
		carton.add_box(Vector3(sx, 0.14, 0.0), Vector3(0.17, 0.28, 0.17))
		var y0 := 0.28
		var y1 := 0.37
		var h := 0.085
		carton.add_quad(Vector3(sx - h, y0, -h), Vector3(sx + h, y0, -h), Vector3(sx + h, y1, 0.0), Vector3(sx - h, y1, 0.0),
			Vector3(0.0, 0.6, -0.8))
		carton.add_quad(Vector3(sx + h, y0, h), Vector3(sx - h, y0, h), Vector3(sx - h, y1, 0.0), Vector3(sx + h, y1, 0.0),
			Vector3(0.0, 0.6, 0.8))
		carton.add_tri(Vector3(sx + h, y0, -h), Vector3(sx + h, y0, h), Vector3(sx + h, y1, 0.0), Vector3.RIGHT)
		carton.add_tri(Vector3(sx - h, y0, h), Vector3(sx - h, y0, -h), Vector3(sx - h, y1, 0.0), Vector3.LEFT)
		band.add_box(Vector3(sx, 0.16, 0.0), Vector3(0.176, 0.085, 0.176))
		cap.add_box(Vector3(sx, 0.375, 0.0), Vector3(0.05, 0.03, 0.05))
	b.part(carton, _c(0.96, 0.96, 0.94), _c(0.76, 0.8, 0.38), 0.5, "carton")
	b.part(band, _c(0.1, 0.32, 0.82), _c(0.2, 0.34, 0.45), 0.5, "carton")
	b.part(cap, _c(0.1, 0.32, 0.82), _c(0.2, 0.34, 0.45), 0.4, "carton")
	b.pivots["carton"] = Vector3(0.0, 0.0, 0.0)
	b.height = 0.4


static func _pizza(b: Builder) -> void:
	var box := b.mb()
	box.add_box(Vector3(0.0, 0.012, 0.0), Vector3(0.5, 0.024, 0.5))
	for s in [-1.0, 1.0]:
		box.add_box(Vector3(s * 0.244, 0.03, 0.0), Vector3(0.012, 0.03, 0.5))
		box.add_box(Vector3(0.0, 0.03, s * 0.244), Vector3(0.5, 0.03, 0.012))
	var lid_basis := Basis(Vector3.RIGHT, deg_to_rad(72.0))
	box.add_box(Vector3(0.0, 0.024, -0.25) + lid_basis * Vector3(0.0, 0.0, -0.2), Vector3(0.5, 0.012, 0.4), lid_basis)
	b.part(box, _c(0.78, 0.62, 0.42), _c(0.7, 0.58, 0.42), 0.9)
	var dough := b.mb()
	dough.add_tube(Vector3(0.0, 0.026, 0.0), Vector3(0.0, 0.058, 0.0), 0.215, 0.215, 28, true)
	b.part(dough, _c(0.88, 0.64, 0.3), _c(0.64, 0.52, 0.36), 0.7)
	var cheese := b.mb()
	cheese.add_tube(Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.066, 0.0), 0.188, 0.188, 28, true)
	b.part(cheese, _c(1.0, 0.8, 0.28), _c(0.72, 0.66, 0.52), 0.25, "", false, 0.95)
	var pep := b.mb()
	var green := b.mb()
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.3
		var r := 0.11 if i > 0 else 0.0
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		pep.add_tube(p + Vector3(0.0, 0.064, 0.0), p + Vector3(0.0, 0.078, 0.0), 0.034, 0.034, 12, true)
	for i in 9:
		var a2 := b.rng.randf() * TAU
		var r2 := b.rng.randf_range(0.03, 0.17)
		green.add_box(Vector3(cos(a2) * r2, 0.07, sin(a2) * r2), Vector3(0.026, 0.01, 0.014), Basis(Vector3.UP, a2))
	b.part(pep, _c(0.74, 0.1, 0.07), _c(0.4, 0.2, 0.16), 0.35, "", false, 0.9)
	b.part(green, _c(0.18, 0.56, 0.15), _c(0.34, 0.4, 0.2), 0.6)
	b.height = 0.25


static func _banana(b: Builder) -> void:
	var fruit := b.mb()
	var tips := b.mb()
	var pts: Array = []
	var layout: Array = [[-0.07, 0.0], [0.07, 0.0], [0.0, 0.052]]
	for l in layout:
		var path := PackedVector3Array()
		for i in 10:
			var t := float(i) / 9.0
			var x := (t - 0.5) * 0.48
			var y := float(l[1]) + 0.04 + 0.085 * pow(2.0 * t - 1.0, 2.0)
			var z := float(l[0]) + 0.025 * sin(t * 3.2)
			path.push_back(Vector3(x, y, z))
			if i > 0 and i < 9 and i % 2 == 1:
				pts.append(Vector3(x, y + 0.026, z))
				pts.append(Vector3(x + 0.02, y + 0.012, z + 0.022))
		fruit.add_polyline_tube(path, 0.03, 8)
		tips.add_ellipsoid(path[0], Vector3(0.016, 0.014, 0.016))
		tips.add_ellipsoid(path[9], Vector3(0.014, 0.014, 0.014))
	b.part(fruit, _c(0.97, 0.8, 0.1), _c(0.3, 0.17, 0.06), 0.55)
	b.part(tips, _c(0.3, 0.24, 0.08), _c(0.12, 0.08, 0.04), 0.8)
	b.spots(pts, _c(0.14, 0.08, 0.03), 0.014)
	b.height = 0.25


static func _ice(b: Builder) -> void:
	var cup := b.mb()
	cup.add_tube(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.17, 0.0), 0.07, 0.1, 18, true)
	b.part(cup, _c(0.95, 0.95, 0.97), _c(0.95, 0.95, 0.97), 0.6)
	var band := b.mb()
	band.add_tube(Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.1, 0.0), 0.082, 0.0905, 18, false)
	b.part(band, _c(0.85, 0.15, 0.2), _c(0.85, 0.15, 0.2), 0.6)
	# Kugeln relativ zum Becherrand (Pivot), damit sie beim Schmelzen nach unten sacken
	var piv := Vector3(0.0, 0.17, 0.0)
	b.pivots["scoops"] = piv
	var choc := b.mb()
	choc.add_ellipsoid(Vector3(-0.05, 0.04, 0.0), Vector3(0.075, 0.07, 0.075), Basis.IDENTITY, 14, 6)
	b.part(choc, _c(0.34, 0.19, 0.11), _c(0.5, 0.36, 0.28), 0.5, "scoops")
	var straw := b.mb()
	straw.add_ellipsoid(Vector3(0.055, 0.04, 0.02), Vector3(0.075, 0.07, 0.075), Basis.IDENTITY, 14, 6)
	b.part(straw, _c(0.96, 0.5, 0.62), _c(0.9, 0.68, 0.72), 0.5, "scoops")
	var van := b.mb()
	van.add_ellipsoid(Vector3(0.0, 0.11, 0.0), Vector3(0.072, 0.065, 0.072), Basis.IDENTITY, 14, 6)
	b.part(van, _c(0.99, 0.93, 0.7), _c(0.96, 0.9, 0.78), 0.5, "scoops")
	var cherry := b.mb()
	cherry.add_ellipsoid(Vector3(0.0, 0.18, 0.0), Vector3(0.022, 0.022, 0.022))
	b.part(cherry, _c(0.8, 0.05, 0.1), _c(0.4, 0.1, 0.12), 0.3, "scoops")
	# Tropfen am Becher (wachsen beim Schmelzen)
	b.pivots["drips"] = piv
	var drips := b.mb()
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.5
		drips.add_ellipsoid(Vector3(cos(a) * 0.098, -0.05, sin(a) * 0.098), Vector3(0.016, 0.06, 0.016), Basis.IDENTITY, 8, 4)
	b.part(drips, _c(0.96, 0.62, 0.7), _c(0.96, 0.62, 0.7), 0.35, "drips")
	b.height = 0.36


static func _burger(b: Builder) -> void:
	var bun := b.mb()
	bun.add_ellipsoid(Vector3(0.0, 0.04, 0.0), Vector3(0.2, 0.05, 0.2), Basis.IDENTITY, 20, 6)
	bun.add_ellipsoid(Vector3(0.0, 0.215, 0.0), Vector3(0.205, 0.095, 0.205), Basis.IDENTITY, 24, 8)
	b.part(bun, _c(0.86, 0.58, 0.26), _c(0.7, 0.6, 0.44), 0.7)
	var patty := b.mb()
	patty.add_tube(Vector3(0.0, 0.075, 0.0), Vector3(0.0, 0.115, 0.0), 0.2, 0.2, 22, true)
	b.part(patty, _c(0.3, 0.16, 0.09), _c(0.32, 0.28, 0.24), 0.8)
	var cheese := b.mb()
	cheese.add_box(Vector3(0.0, 0.124, 0.0), Vector3(0.33, 0.012, 0.33), Basis(Vector3.UP, 0.785))
	b.part(cheese, _c(1.0, 0.7, 0.1), _c(0.74, 0.5, 0.15), 0.5)
	var leaf := b.mb()
	for i in 9:
		var a := TAU * float(i) / 9.0
		leaf.add_ellipsoid(Vector3(cos(a) * 0.18, 0.138, sin(a) * 0.18), Vector3(0.07, 0.02, 0.05), Basis(Vector3.UP, -a), 10, 3)
	b.part(leaf, _c(0.3, 0.72, 0.2), _c(0.46, 0.38, 0.14), 0.6)
	var tom := b.mb()
	tom.add_tube(Vector3(0.0, 0.14, 0.0), Vector3(0.0, 0.158, 0.0), 0.15, 0.15, 20, true)
	b.part(tom, _c(0.86, 0.14, 0.1), _c(0.4, 0.13, 0.1), 0.4)
	var sesame := b.mb()
	for i in 14:
		var a2 := b.rng.randf() * TAU
		var r2 := b.rng.randf_range(0.02, 0.16)
		var y2 := 0.215 + 0.095 * sqrt(maxf(1.0 - pow(r2 / 0.205, 2.0), 0.0))
		sesame.add_ellipsoid(Vector3(cos(a2) * r2, y2, sin(a2) * r2), Vector3(0.011, 0.005, 0.007), Basis(Vector3.UP, a2), 6, 3)
	b.part(sesame, _c(0.97, 0.9, 0.7), _c(0.8, 0.76, 0.62), 0.6)
	b.height = 0.33


static func _salad(b: Builder) -> void:
	var bowl := b.mb()
	bowl.add_tube(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.15, 0.0), 0.1, 0.22, 24, true)
	b.part(bowl, _c(0.94, 0.94, 0.9), _c(0.94, 0.94, 0.9), 0.35)
	b.pivots["leaves"] = Vector3(0.0, 0.13, 0.0)
	var leaves := b.mb()
	for i in 12:
		var a := b.rng.randf() * TAU
		var r := b.rng.randf_range(0.02, 0.16)
		var h := b.rng.randf_range(0.01, 0.1) * (1.0 - r * 2.0)
		leaves.add_ellipsoid(Vector3(cos(a) * r, h, sin(a) * r), Vector3(0.09, 0.03, 0.06),
			Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, b.rng.randf_range(-0.5, 0.5)), 10, 4)
	b.part(leaves, _c(0.32, 0.72, 0.2), _c(0.56, 0.42, 0.14), 0.55, "leaves")
	var tom := b.mb()
	for i in 5:
		var a2 := TAU * float(i) / 5.0 + 0.4
		tom.add_ellipsoid(Vector3(cos(a2) * 0.1, 0.075, sin(a2) * 0.1), Vector3(0.036, 0.03, 0.036), Basis.IDENTITY, 10, 4)
	b.part(tom, _c(0.86, 0.12, 0.08), _c(0.34, 0.12, 0.1), 0.3, "leaves")
	var cuc := b.mb()
	for i in 4:
		var a3 := TAU * float(i) / 4.0 + 1.1
		cuc.add_tube(Vector3(cos(a3) * 0.06, 0.088, sin(a3) * 0.06), Vector3(cos(a3) * 0.06, 0.098, sin(a3) * 0.06), 0.034, 0.034, 12, true)
	b.part(cuc, _c(0.66, 0.84, 0.46), _c(0.5, 0.52, 0.28), 0.5, "leaves")
	b.height = 0.3


static func _bread(b: Builder) -> void:
	var loaf := b.mb()
	loaf.add_ellipsoid(Vector3(0.0, 0.07, 0.0), Vector3(0.25, 0.105, 0.135), Basis.IDENTITY, 26, 9)
	b.part(loaf, _c(0.76, 0.46, 0.2), _c(0.56, 0.48, 0.4), 0.85)
	var cuts := b.mb()
	for i in 4:
		var x := -0.12 + 0.08 * float(i)
		var y := 0.07 + 0.105 * sqrt(maxf(1.0 - pow(x / 0.25, 2.0), 0.0)) - 0.004
		cuts.add_box(Vector3(x, y, 0.0), Vector3(0.012, 0.01, 0.1), Basis(Vector3.UP, 0.5) * Basis(Vector3.FORWARD, 0.0))
	b.part(cuts, _c(0.9, 0.7, 0.4), _c(0.66, 0.6, 0.5), 0.9)
	var pts: Array = []
	for i in 14:
		var x2 := b.rng.randf_range(-0.2, 0.2)
		var z2 := b.rng.randf_range(-0.09, 0.09)
		var top := 0.07 + 0.105 * sqrt(maxf(1.0 - pow(x2 / 0.25, 2.0) - pow(z2 / 0.135, 2.0), 0.0))
		pts.append(Vector3(x2, top, z2))
	b.spots(pts, _c(0.4, 0.62, 0.42), 0.02)
	b.height = 0.2


static func _fish(b: Builder) -> void:
	var tray := b.mb()
	tray.add_box(Vector3(0.0, 0.012, 0.0), Vector3(0.46, 0.024, 0.32))
	for s in [-1.0, 1.0]:
		tray.add_box(Vector3(s * 0.225, 0.03, 0.0), Vector3(0.012, 0.03, 0.32))
		tray.add_box(Vector3(0.0, 0.03, s * 0.155), Vector3(0.46, 0.03, 0.012))
	b.part(tray, _c(0.94, 0.94, 0.92), _c(0.9, 0.9, 0.86), 0.7)
	var fillet := b.mb()
	fillet.add_ellipsoid(Vector3(0.0, 0.05, 0.0), Vector3(0.2, 0.028, 0.08), Basis.IDENTITY, 20, 6)
	fillet.add_ellipsoid(Vector3(-0.19, 0.045, 0.0), Vector3(0.05, 0.016, 0.04), Basis(Vector3.UP, 0.4), 12, 4)
	b.part(fillet, _c(0.96, 0.48, 0.38), _c(0.52, 0.58, 0.42), 0.3, "", false, 0.85)
	var lemon := b.mb()
	lemon.add_tube(Vector3(0.12, 0.06, 0.1), Vector3(0.12, 0.072, 0.1), 0.045, 0.045, 14, true)
	lemon.add_tube(Vector3(0.19, 0.055, 0.075), Vector3(0.19, 0.067, 0.075), 0.04, 0.04, 14, true)
	b.part(lemon, _c(0.96, 0.86, 0.22), _c(0.52, 0.38, 0.12), 0.5)
	var dill := b.mb()
	dill.add_tube(Vector3(-0.1, 0.07, -0.1), Vector3(0.05, 0.085, -0.11), 0.008, 0.005, 5)
	dill.add_tube(Vector3(-0.05, 0.075, -0.12), Vector3(0.08, 0.09, -0.09), 0.006, 0.004, 5)
	b.part(dill, _c(0.25, 0.58, 0.2), _c(0.36, 0.3, 0.14), 0.7)
	b.height = 0.12


static func _berry(b: Builder) -> void:
	var punnet := b.mb()
	punnet.add_tube(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.1, 0.0), 0.11, 0.16, 18, true)
	b.part(punnet, _c(0.9, 0.9, 0.9), _c(0.9, 0.9, 0.9), 0.6)
	var stripe := b.mb()
	stripe.add_tube(Vector3(0.0, 0.035, 0.0), Vector3(0.0, 0.06, 0.0), 0.1275, 0.1385, 18, false)
	b.part(stripe, _c(0.85, 0.12, 0.18), _c(0.85, 0.12, 0.18), 0.6)
	var fruit := b.mb()
	var tops := b.mb()
	var pts: Array = []
	for i in 9:
		var a := TAU * float(i) / 9.0 + b.rng.randf() * 0.4
		var r := 0.085 if i > 0 else 0.0
		var h := 0.1 + (0.075 if i == 0 else b.rng.randf_range(0.03, 0.06))
		var p := Vector3(cos(a) * r, h, sin(a) * r)
		fruit.add_ellipsoid(p, Vector3(0.042, 0.055, 0.042), Basis(Vector3.RIGHT, b.rng.randf_range(-0.3, 0.3)), 10, 5)
		tops.add_ellipsoid(p + Vector3(0.0, 0.05, 0.0), Vector3(0.03, 0.01, 0.03), Basis.IDENTITY, 8, 3)
		pts.append(p + Vector3(b.rng.randf_range(-0.02, 0.02), 0.025, b.rng.randf_range(-0.02, 0.02)))
	b.part(fruit, _c(0.84, 0.07, 0.12), _c(0.26, 0.1, 0.14), 0.35)
	b.part(tops, _c(0.2, 0.56, 0.14), _c(0.3, 0.28, 0.12), 0.7)
	b.spots(pts, _c(0.82, 0.82, 0.76), 0.017)
	b.height = 0.24


static func _chicken(b: Builder) -> void:
	var tray := b.mb()
	tray.add_box(Vector3(0.0, 0.012, 0.0), Vector3(0.5, 0.024, 0.34))
	for s in [-1.0, 1.0]:
		tray.add_box(Vector3(s * 0.244, 0.03, 0.0), Vector3(0.012, 0.03, 0.34))
		tray.add_box(Vector3(0.0, 0.03, s * 0.164), Vector3(0.5, 0.03, 0.012))
	b.part(tray, _c(0.82, 0.83, 0.86), _c(0.82, 0.83, 0.86), 0.3, "", false, -1.0, 0.85)
	var meat := b.mb()
	meat.add_ellipsoid(Vector3(0.0, 0.13, 0.0), Vector3(0.16, 0.1, 0.115), Basis(Vector3.BACK, 0.0), 22, 8)
	meat.add_ellipsoid(Vector3(-0.15, 0.15, 0.0), Vector3(0.05, 0.05, 0.05), Basis.IDENTITY, 12, 5)
	for s in [-1.0, 1.0]:
		meat.add_tube(Vector3(0.1, 0.09, s * 0.07), Vector3(0.21, 0.05, s * 0.115), 0.034, 0.022, 10, true)
		meat.add_ellipsoid(Vector3(0.225, 0.045, s * 0.12), Vector3(0.022, 0.022, 0.022), Basis.IDENTITY, 8, 3)
		meat.add_ellipsoid(Vector3(0.0, 0.17, s * 0.12), Vector3(0.1, 0.035, 0.03), Basis(Vector3.UP, s * 0.2), 10, 4)
	b.part(meat, _c(0.8, 0.46, 0.16), _c(0.64, 0.52, 0.4), 0.4, "", false, 0.9)
	var pot := b.mb()
	for i in 4:
		pot.add_ellipsoid(Vector3(-0.2 + 0.04 * float(i % 2), 0.045, -0.1 + 0.07 * float(i)), Vector3(0.035, 0.03, 0.03), Basis.IDENTITY, 8, 4)
	b.part(pot, _c(0.9, 0.68, 0.28), _c(0.62, 0.54, 0.34), 0.6)
	b.height = 0.28


static func _yogurt(b: Builder) -> void:
	var cups := b.mb()
	var labels := b.mb()
	var lids := b.mb()
	var pts: Array = []
	for pos in [Vector3(-0.12, 0.0, -0.07), Vector3(0.12, 0.0, -0.07), Vector3(0.0, 0.0, 0.12)]:
		cups.add_tube(pos, pos + Vector3(0.0, 0.11, 0.0), 0.05, 0.065, 16, true)
		labels.add_tube(pos + Vector3(0.0, 0.03, 0.0), pos + Vector3(0.0, 0.08, 0.0), 0.0545, 0.0602, 16, false)
		lids.add_tube(pos + Vector3(0.0, 0.11, 0.0), pos + Vector3(0.0, 0.122, 0.0), 0.067, 0.067, 16, true)
		pts.append(pos + Vector3(0.02, 0.126, 0.01))
		pts.append(pos + Vector3(-0.025, 0.126, -0.02))
		pts.append(pos + Vector3(0.0, 0.126, 0.03))
	b.part(cups, _c(0.97, 0.97, 0.97), _c(0.85, 0.85, 0.8), 0.45)
	b.part(labels, _c(0.9, 0.28, 0.45), _c(0.62, 0.3, 0.38), 0.5)
	b.part(lids, _c(0.92, 0.92, 0.94), _c(0.78, 0.76, 0.5), 0.3)
	b.spots(pts, _c(0.42, 0.62, 0.38), 0.02)
	b.height = 0.2


static func _cheese(b: Builder) -> void:
	var m := b.mb()
	var x0 := -0.18
	var x1 := 0.18
	var z := 0.13
	var h0 := 0.04
	var h1 := 0.17
	# Keil: links niedrig, rechts hoch
	m.add_quad(Vector3(x0, 0.0, -z), Vector3(x1, 0.0, -z), Vector3(x1, h1, -z), Vector3(x0, h0, -z), Vector3.FORWARD)
	m.add_quad(Vector3(x1, 0.0, z), Vector3(x0, 0.0, z), Vector3(x0, h0, z), Vector3(x1, h1, z), Vector3.BACK)
	m.add_quad(Vector3(x0, h0, -z), Vector3(x1, h1, -z), Vector3(x1, h1, z), Vector3(x0, h0, z), Vector3(-0.3, 1.0, 0.0).normalized())
	m.add_quad(Vector3(x1, 0.0, -z), Vector3(x1, 0.0, z), Vector3(x1, h1, z), Vector3(x1, h1, -z), Vector3.RIGHT)
	m.add_quad(Vector3(x0, 0.0, z), Vector3(x0, 0.0, -z), Vector3(x0, h0, -z), Vector3(x0, h0, z), Vector3.LEFT)
	m.add_quad(Vector3(x0, 0.0, -z), Vector3(x0, 0.0, z), Vector3(x1, 0.0, z), Vector3(x1, 0.0, -z), Vector3.DOWN)
	b.part(m, _c(1.0, 0.82, 0.28), _c(0.68, 0.56, 0.22), 0.5, "", false, 0.9)
	var holes := b.mb()
	var pts: Array = []
	for i in 6:
		var x := b.rng.randf_range(-0.12, 0.14)
		var y := b.rng.randf_range(0.03, 0.1)
		var s := -1.0 if i % 2 == 0 else 1.0
		holes.add_ellipsoid(Vector3(x, y, s * (z + 0.001)), Vector3(0.026, 0.024, 0.006), Basis.IDENTITY, 8, 3)
		pts.append(Vector3(b.rng.randf_range(-0.14, 0.16), 0.0, b.rng.randf_range(-0.1, 0.1)))
	b.part(holes, _c(0.82, 0.58, 0.1), _c(0.5, 0.4, 0.14), 0.7)
	var spot_pts: Array = []
	for p in pts:
		var px: float = p.x
		spot_pts.append(Vector3(px, h0 + (h1 - h0) * ((px - x0) / (x1 - x0)) + 0.004, p.z))
	b.spots(spot_pts, _c(0.4, 0.6, 0.4), 0.02)
	b.height = 0.2
