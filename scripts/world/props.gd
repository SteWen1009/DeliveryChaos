class_name Props
extends RefCounted
## Fotogescannte Modelle (Poly Haven, CC0) aus assets/m/<Kürzel>/x.gltf aufstellen.
## Die importierten Meshes behalten ihre LOD-Stufen; gleiche Meshes zeichnet Godot in einem Rutsch.

static var _parts: Dictionary = {}  # Schlüssel -> [{name, mesh, xf}]
static var _aabb: Dictionary = {}


static func parts(key: String) -> Array:
	if _parts.has(key):
		return _parts[key]
	var out: Array = []
	var inst := (load("res://assets/m/%s/x.gltf" % key) as PackedScene).instantiate()
	_collect(inst, Transform3D.IDENTITY, out)
	inst.free()
	_parts[key] = out
	return out


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out.append({"name": str(n.name), "mesh": (n as MeshInstance3D).mesh, "xf": xf})
	for c in n.get_children():
		_collect(c, xf, out)


## Teile, deren Name mit einem der (durch | getrennten) Muster beginnt; "" = alle.
static func pick(key: String, sel: String = "") -> Array:
	if sel == "":
		return parts(key)
	var out: Array = []
	for p in parts(key):
		for s in sel.split("|"):
			if (p["name"] as String).begins_with(s):
				out.append(p)
				break
	return out


static func aabb(key: String, sel: String = "") -> AABB:
	var k := key + "/" + sel
	if not _aabb.has(k):
		var bb := AABB()
		var first := true
		for p in pick(key, sel):
			var b: AABB = (p["xf"] as Transform3D) * (p["mesh"] as Mesh).get_aabb()
			bb = b if first else bb.merge(b)
			first = false
		_aabb[k] = bb
	return _aabb[k]


## Hängt das Modell an parent: Mitte unten im Ursprung (center = false lässt den Ursprung des Modells).
static func add(parent: Node3D, key: String, xf: Transform3D = Transform3D.IDENTITY, sel: String = "", center: bool = true,
		shadow: bool = true, view_range: float = 0.0) -> void:
	var off := Transform3D.IDENTITY
	if center:
		var bb := aabb(key, sel)
		off.origin = -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	for p in pick(key, sel):
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		mi.transform = xf * off * (p["xf"] as Transform3D)
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if view_range > 0.0:
			mi.visibility_range_end = view_range
			mi.visibility_range_end_margin = view_range * 0.1
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		parent.add_child(mi)


## Viele Einzelteile (Fassade) zu einem Mesh je Material verschmelzen.
class Merger:
	var st: Dictionary = {}  # Material -> SurfaceTool

	func add_mesh(mesh: Mesh, xf: Transform3D) -> void:
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			if not st.has(m):
				var t := SurfaceTool.new()
				t.begin(Mesh.PRIMITIVE_TRIANGLES)
				st[m] = t
			(st[m] as SurfaceTool).append_from(mesh, s, xf)

	func add_part(key: String, name: String, xf: Transform3D) -> void:
		for p in Props.parts(key):
			if p["name"] == name:
				# Lage im Baukasten ignorieren, nur Drehung/Skalierung behalten
				add_mesh(p["mesh"], xf * Transform3D((p["xf"] as Transform3D).basis, Vector3.ZERO))
				return
		push_warning("Props: %s/%s fehlt" % [key, name])

	func build() -> ArrayMesh:
		var out := ArrayMesh.new()
		for m in st:
			(st[m] as SurfaceTool).commit(out)
			out.surface_set_material(out.get_surface_count() - 1, m)
		return out
