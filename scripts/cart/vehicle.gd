class_name Vehicle
extends Node3D
## Grundlage aller fünf Wagen (Einkaufswagen, Hubwagen, Schubkarre, Sackkarre, Bollerwagen): Räder, Griffpunkte für die
## Hände, Standplatz zum Mitfahren, Ladefläche mit rutschender Ladung, Fahne. Boden = y 0, vorne = -Z, Griff = +Z.
## Jeder Wagen baut in _build() seine Form und bewegt in _animate() seine eigenen losen Teile.

const STANCE_Z := 1.02  ## Fußmitte der Figur hinter dem Wagenmittelpunkt

static var _mesh: Dictionary = {}  ## fertige Formen, einmal je Sorte

var color_mat: StandardMaterial3D  ## Kunststoff in Spielerfarbe
var flag_mat: ShaderMaterial
var flag_root: Node3D
var grip_l: Node3D
var grip_r: Node3D
var grip_side: bool = false  ## true: zwei Griffe in Fahrtrichtung (Schubkarre) statt einer Querstange
var basket_anchor: Node3D
## Räder: {root, swivel, spin, pos, r, caster (Schwenkrolle), travel (Federweg 0..1)}
var wheels: Array[Dictionary] = []
var contacts: Array[Vector3] = []  ## Aufstandspunkte aller Räder
var marks: Array[Vector3] = [Vector3(-0.25, 0.0, 0.42), Vector3(0.25, 0.0, 0.42)]  ## hier qualmt es beim Driften
var load_pos := Vector3(0.0, 0.42, -0.1)
var load_tilt: float = 0.0  ## Neigung der Ladung (Sackkarre)
var flag_pos := Vector3(-0.335, 0.985, 0.60)
## Mitfahren: Standplatz der Knöchel im Raum der Figur (x = halbe Breite, y = Höhe, z = vor der Figur), Becken-Versatz
var ride_foot := Vector3(0.155, 0.335, 0.415)
var ride_shift := Vector3.ZERO

var _color: Color = Color(0.14, 0.4, 0.9)
var _painted: Array = []  ## [MeshInstance3D, Rost, Schmutz] in Spielerfarbe
var _load_p := Vector3.ZERO
var _load_v := Vector3.ZERO


func _init() -> void:
	color_mat = Mats.plastic_color(_color)
	basket_anchor = Node3D.new()
	basket_anchor.name = "BasketAnchor"
	add_child(basket_anchor)
	_build()
	basket_anchor.position = load_pos
	basket_anchor.rotation.x = load_tilt
	_add_flag()
	set_color(_color)


func _build() -> void:
	pass


func _animate(_dt: float, _acc: float, _lat: float, _steer: float, _on_ground: bool, _bump: float) -> void:
	pass


## Stoß (Landung, Aufprall): alles Lose am Wagen scheppert.
func jolt(strength: float) -> void:
	_load_v += Vector3(randf_range(-0.3, 0.3), 0.75, randf_range(-0.2, 0.3)) * clampf(strength / 8.0, 0.1, 1.4)


## Lose Teile und Ladung nachschwingen lassen. acc = Beschleunigung nach vorn, lat = in die Kurve (+ = links),
## bump = Unebenheit unter den Hinterrädern.
func update_loose(dt: float, acc: float, lat: float, steer: float, on_ground: bool, bump: float) -> void:
	# Ladung: rutscht hin und her, hebt im Sprung leicht ab und plumpst zurück
	var goal := Vector3(clampf(lat * 0.0035, -0.045, 0.045), 0.05 if not on_ground else 0.0, clampf(acc * 0.0035, -0.04, 0.04))
	_load_v += ((goal - _load_p) * 170.0 - _load_v * 13.0 + Vector3(0.0, bump * 900.0, 0.0)) * dt
	_load_p += _load_v * dt
	if _load_p.y < 0.0:
		_load_p.y = 0.0
		_load_v.y = absf(_load_v.y) * 0.3
	_load_p = _load_p.clamp(Vector3(-0.06, 0.0, -0.06), Vector3(0.06, 0.12, 0.06))
	basket_anchor.position = load_pos + _load_p
	basket_anchor.rotation = Vector3(load_tilt + _load_p.z * 1.6 + _load_v.y * 0.05, 0.0, -_load_p.x * 1.8)
	_animate(dt, acc, lat, steer, on_ground, bump)


func set_color(c: Color) -> void:
	_color = c
	color_mat.albedo_color = Color(c.r * 0.72, c.g * 0.72, c.b * 0.72)
	flag_mat.set_shader_parameter("flag_color", c)
	for p: Array in _painted:
		YardKit.paint(p[0], Color(c.r * 0.8, c.g * 0.8, c.b * 0.8), p[1], -1, Color.WHITE, 3.0, p[2])


func get_color() -> Color:
	return _color


func set_flag_visible(v: bool) -> void:
	flag_root.visible = v


# --- Bausteine --------------------------------------------------------------------

## Form einmal bauen und merken.
static func shape(key: String, builder: Callable) -> Mesh:
	if not _mesh.has(key):
		_mesh[key] = builder.call()
	return _mesh[key]


## Lackiertes Teil in Spielerfarbe.
func add_painted(mesh: Mesh, parent: Node3D = null, rust: float = 0.10, dirt: float = 0.25) -> MeshInstance3D:
	var mi := YardKit.inst(parent if parent != null else self, mesh, Transform3D.IDENTITY)
	_painted.append([mi, rust, dirt])
	return mi


func add_part(mesh: Mesh, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	return YardKit.inst(parent if parent != null else self, mesh, Transform3D.IDENTITY, mat)


func add_grips(at: Vector3, parent: Node3D = null) -> void:
	for sx: float in [-1.0, 1.0]:
		var n := Node3D.new()
		n.position = Vector3(at.x * sx, at.y, at.z)
		(parent if parent != null else self as Node3D).add_child(n)
		if sx < 0.0:
			grip_l = n
		else:
			grip_r = n


## Rad mit Lagerpunkt; body = feste Teile (Gabel), wheel = drehende Teile. Beide bekommen fertige Meshes.
func add_wheel(pos: Vector3, r: float, caster: bool, travel: float, wheel: Array, body: Array = [], parent: Node3D = null) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	(parent if parent != null else self as Node3D).add_child(root)
	var swivel := Node3D.new()
	root.add_child(swivel)
	for b: Array in body:
		YardKit.inst(swivel, b[0], Transform3D.IDENTITY, b[1])
	var spin := Node3D.new()
	swivel.add_child(spin)
	for w: Array in wheel:
		YardKit.inst(spin, w[0], w[2] if w.size() > 2 else Transform3D.IDENTITY, w[1])
	var d := {"root": root, "swivel": swivel, "spin": spin, "pos": pos, "r": r, "caster": caster, "travel": travel, "angle": 0.0, "yaw": 0.0}
	wheels.append(d)
	contacts.append(Vector3(pos.x, 0.0, pos.z) + (parent.position if parent != null else Vector3.ZERO))
	return d


## Luftreifen aus dem Fotoscan (Achse = X) auf Halbmesser r und Breite w gebracht.
static func tyre(r: float, w: float) -> Array:
	var p: Dictionary = Props.parts("tyre")[0]
	var b := Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(r / 0.30, r / 0.30, w / 0.165))
	return [p["mesh"], null, Transform3D(b, Vector3.ZERO) * (p["xf"] as Transform3D)]


## Blechfelge mit Nabe für einen Luftreifen (Achse = X).
static func rim(r: float, w: float) -> Mesh:
	return shape("rim%.3f_%.3f" % [r, w], func() -> Mesh:
		var g := Geo.new()
		var ax := Basis(Vector3.BACK, -PI * 0.5)
		var h := w * 0.5
		g.lathe(PackedVector2Array([Vector2(r * 0.18, -h * 0.55), Vector2(r * 0.52, -h * 0.35), Vector2(r * 0.60, -h * 0.85), Vector2(r * 0.68, -h * 0.9)]), 28, Vector3.ZERO, true, false, Vector4(-1, 0, 0, 0), ax)
		g.lathe(PackedVector2Array([Vector2(r * 0.68, h * 0.9), Vector2(r * 0.60, h * 0.85), Vector2(r * 0.52, h * 0.35), Vector2(r * 0.18, h * 0.55)]), 28, Vector3.ZERO, true, false, Vector4(-1, 0, 0, 0), ax)
		g.tube(Vector3(-h * 1.25, 0, 0), Vector3(h * 1.25, 0, 0), r * 0.18, r * 0.18, 16, true)
		for i in 5:
			var a := TAU * i / 5.0
			var o := Vector3(0, sin(a), cos(a)) * r * 0.36
			g.tube(o - Vector3(h * 0.52, 0, 0), o + Vector3(h * 0.52, 0, 0), 0.0055, 0.0055, 6, true)
		return g.commit())


## Weiche Rohrführung durch die Punkte.
static func curve_pts(pts: PackedVector3Array, n: int = 6) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[i]
		var c := pts[i + 1]
		var d := pts[mini(i + 2, pts.size() - 1)]
		for k in n:
			out.append(b.cubic_interpolate(c, a, d, float(k) / n))
	out.append(pts[-1])
	return out


## MeshBuilder-Form (Lofts) in eine Geo übernehmen, damit Lackierung und Fototexturen passen.
static func to_geo(m: MeshBuilder, uv_scale := Vector2.ONE) -> Geo:
	var g := Geo.new()
	g.verts = m.verts.duplicate()
	g.norms = m.norms.duplicate()
	g.idx = m.idx.duplicate()
	for uv in m.uvs:
		g.uvs.append(uv * uv_scale)
		g.uv2s.append(Vector2(-1, -1))
		g.cols.append(Color(0, 0, 0))
	return g


## Schild "DELIVERY CHAOS" auf eine Fläche (Mitte at, Fläche zeigt nach n, up = oben).
func add_sign(at: Vector3, n: Vector3, up: Vector3, size: float = 0.00072) -> void:
	var lab := Label3D.new()
	lab.text = "DELIVERY CHAOS"
	lab.font = UiKit.font(true)
	lab.font_size = 96
	lab.pixel_size = size
	lab.outline_size = 0
	lab.shaded = true
	lab.double_sided = false
	lab.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	lab.transform = Transform3D(Basis(up.cross(n).normalized(), up, n), at + n * 0.003)
	add_child(lab)


func _add_flag() -> void:
	flag_root = Node3D.new()
	flag_root.name = "Flag"
	flag_root.position = flag_pos
	add_child(flag_root)
	var mb := MeshBuilder.new()
	mb.add_tube(Vector3.ZERO, Vector3(0.0, 2.24 - flag_pos.y, 0.0), 0.0075, 0.005, 6, true)
	var mast := MeshInstance3D.new()
	mast.mesh = mb.build(Mats.steel_dark())
	flag_root.add_child(mast)
	var cloth := MeshInstance3D.new()
	cloth.mesh = shape("flag", _flag_shape)
	flag_mat = ShaderMaterial.new()
	flag_mat.shader = load("res://shaders/flag.gdshader")
	cloth.material_override = flag_mat
	cloth.position = Vector3(0.0, 2.08 - flag_pos.y, 0.0)
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flag_root.add_child(cloth)


## Wimpel: Gitter in der YZ-Ebene (x = 0), UV.x = Länge, UV.y = Höhe.
static func _flag_shape() -> ArrayMesh:
	var nz := 14
	var ny := 4
	var length := 0.62
	var height := 0.26
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var ind := PackedInt32Array()
	for iy in ny + 1:
		for iz in nz + 1:
			var fz := float(iz) / float(nz)
			var fy := float(iy) / float(ny)
			v.push_back(Vector3(0.0, (fy - 0.5) * height, fz * length))
			n.push_back(Vector3.RIGHT)
			u.push_back(Vector2(fz, fy))
	for iy in ny:
		for iz in nz:
			var a := iy * (nz + 1) + iz
			var b := a + 1
			var c := a + nz + 1
			var d := c + 1
			ind.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = u
	arrays[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
