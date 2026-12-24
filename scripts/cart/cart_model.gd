class_name CartModel
extends Node3D
## Drahtkorb-Einkaufswagen, komplett prozedural. Boden = y 0, vorne = -Z, hinten (Griff) = +Z.
## Maße: ca. 1,3 m lang, 0,72 m breit, Griff 0,985 m hoch.
##
## Oberfläche für die Fahrphysik: wheel_roots / wheel_swivels / wheel_spins.
## Oberfläche für die Figur: grip_l / grip_r (Griffpunkte), STANCE_Z (Standpunkt der Figur).

const WHEEL_R := 0.10
const HANDLE_Y := 0.985
const HANDLE_Z := 0.60
const GRIP_X := 0.21
const STANCE_Z := 1.02  ## Fußmitte der Figur hinter dem Wagenmittelpunkt

## Radmitten im Ruhezustand: vorn zwei Schwenkrollen, hinten zwei feste Rollen.
const WHEEL_POS: Array[Vector3] = [
	Vector3(-0.25, 0.10, -0.50), Vector3(0.25, 0.10, -0.50),
	Vector3(-0.25, 0.10, 0.42), Vector3(0.25, 0.10, 0.42),
]

static var _body_mesh: ArrayMesh
static var _wheel_mesh: ArrayMesh
static var _fork_mesh: ArrayMesh
static var _flag_mesh: ArrayMesh
static var _flag_shader: Shader

var color_mat: StandardMaterial3D
var flag_mat: ShaderMaterial
var wheel_roots: Array[Node3D] = []
var wheel_swivels: Array[Node3D] = []
var wheel_spins: Array[Node3D] = []
var grip_l: Node3D
var grip_r: Node3D
var basket_anchor: Node3D
var flag_root: Node3D
var body_instance: MeshInstance3D
var plate_labels: Array[Label3D] = []

var _color: Color = Color(0.14, 0.4, 0.9)


func _init() -> void:
	color_mat = Mats.plastic_color(_color)
	if _body_mesh == null:
		_body_mesh = _build_body_mesh()
		_wheel_mesh = _build_wheel_mesh()
		_fork_mesh = _build_fork_mesh()
		_flag_mesh = _build_flag_mesh()
		_flag_shader = load("res://shaders/flag.gdshader")

	body_instance = MeshInstance3D.new()
	body_instance.name = "Body"
	body_instance.mesh = _body_mesh
	body_instance.set_surface_override_material(0, Mats.zinc())
	body_instance.set_surface_override_material(1, Mats.steel_dark())
	body_instance.set_surface_override_material(2, Mats.plastic_dark())
	body_instance.set_surface_override_material(3, color_mat)
	add_child(body_instance)

	for i in 4:
		var root := Node3D.new()
		root.name = "Wheel%d" % i
		root.position = WHEEL_POS[i]
		add_child(root)
		var swivel := Node3D.new()
		swivel.name = "Swivel"
		root.add_child(swivel)
		var fork := MeshInstance3D.new()
		fork.mesh = _fork_mesh
		fork.set_surface_override_material(0, Mats.steel_dark())
		swivel.add_child(fork)
		var spin := Node3D.new()
		spin.name = "Spin"
		swivel.add_child(spin)
		var wheel := MeshInstance3D.new()
		wheel.mesh = _wheel_mesh
		wheel.set_surface_override_material(0, Mats.rubber())
		wheel.set_surface_override_material(1, Mats.hub_plastic())
		wheel.set_surface_override_material(2, color_mat)
		wheel.set_surface_override_material(3, Mats.plastic_dark())
		spin.add_child(wheel)
		wheel_roots.append(root)
		wheel_swivels.append(swivel)
		wheel_spins.append(spin)

	grip_l = Node3D.new()
	grip_l.name = "GripL"
	grip_l.position = Vector3(-GRIP_X, HANDLE_Y, HANDLE_Z)
	add_child(grip_l)
	grip_r = Node3D.new()
	grip_r.name = "GripR"
	grip_r.position = Vector3(GRIP_X, HANDLE_Y, HANDLE_Z)
	add_child(grip_r)
	basket_anchor = Node3D.new()
	basket_anchor.name = "BasketAnchor"
	basket_anchor.position = Vector3(0.0, 0.42, -0.1)
	add_child(basket_anchor)

	_add_plate_labels()
	_add_flag()
	set_color(_color)


func set_color(c: Color) -> void:
	_color = c
	color_mat.albedo_color = Color(c.r * 0.72, c.g * 0.72, c.b * 0.72)
	flag_mat.set_shader_parameter("flag_color", c)


func get_color() -> Color:
	return _color


func set_flag_visible(v: bool) -> void:
	flag_root.visible = v


## Die Beschriftung auf den Seitenplatten (Label3D) ein-/ausschalten (Leistung auf kleinen Stufen).
func set_labels_visible(v: bool) -> void:
	for l in plate_labels:
		l.visible = v


# --- Zubehör -------------------------------------------------------------------

func _add_plate_labels() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift SemiBold", "Bahnschrift", "Segoe UI Semibold", "Arial"])
	for side in [-1.0, 1.0]:
		var n := Vector3(0.97 * side, -0.243, 0.0)
		var d := Vector3(0.243 * side, 0.97, 0.0)
		var lab := Label3D.new()
		lab.text = "DELIVERY CHAOS"
		lab.font = font
		lab.font_size = 96
		lab.pixel_size = 0.00072
		lab.outline_size = 0
		lab.modulate = Color(1, 1, 1)
		lab.shaded = true
		lab.double_sided = false
		lab.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		var xb := d.cross(n)
		lab.transform = Transform3D(Basis(xb.normalized(), d, n), Vector3(0.3 * side, 0.64, -0.1) + n * 0.0045)
		add_child(lab)
		plate_labels.append(lab)


func _add_flag() -> void:
	flag_root = Node3D.new()
	flag_root.name = "Flag"
	add_child(flag_root)
	var mast := MeshInstance3D.new()
	var mb := MeshBuilder.new()
	mb.add_tube(Vector3(-0.335, 0.985, 0.60), Vector3(-0.335, 2.24, 0.60), 0.0075, 0.005, 6, true)
	mast.mesh = mb.build(Mats.steel_dark())
	flag_root.add_child(mast)
	var cloth := MeshInstance3D.new()
	cloth.mesh = _flag_mesh
	flag_mat = ShaderMaterial.new()
	flag_mat.shader = _flag_shader
	cloth.material_override = flag_mat
	cloth.position = Vector3(-0.335, 2.08, 0.60)
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flag_root.add_child(cloth)


# --- Geometrie ----------------------------------------------------------------

## Rechteck mit runden Ecken (von oben gesehen), Start vorne links, einmal herum, geschlossen.
static func _outline(hw: float, z0: float, z1: float, y: float, cr: float, arc_n: int = 4) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var centers: Array[Vector2] = [
		Vector2(-hw + cr, z0 + cr), Vector2(hw - cr, z0 + cr),
		Vector2(hw - cr, z1 - cr), Vector2(-hw + cr, z1 - cr)]
	var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
	for c in 4:
		for k in arc_n + 1:
			var t: float = starts[c] + (PI * 0.5) * float(k) / float(arc_n)
			pts.push_back(Vector3(centers[c].x + cr * cos(t), y, centers[c].y + cr * sin(t)))
	pts.push_back(pts[0])
	return pts


## Punkt auf der Umrisslinie bei Bogenlänge u (0..1).
static func _sample(outline: PackedVector3Array, u: float) -> Vector3:
	var total := 0.0
	for i in outline.size() - 1:
		total += outline[i].distance_to(outline[i + 1])
	var want := u * total
	var acc := 0.0
	for i in outline.size() - 1:
		var seg := outline[i].distance_to(outline[i + 1])
		if acc + seg >= want:
			return outline[i].lerp(outline[i + 1], (want - acc) / maxf(seg, 1e-6))
		acc += seg
	return outline[0]


static func _build_body_mesh() -> ArrayMesh:
	var zinc := MeshBuilder.new()
	var steel := MeshBuilder.new()
	var dark := MeshBuilder.new()
	var col := MeshBuilder.new()

	var rim := _outline(0.36, -0.66, 0.46, 0.88, 0.10)
	var bot := _outline(0.235, -0.52, 0.34, 0.40, 0.06)

	# Korb: Rand, Boden-Rahmen, Querringe, senkrechte Stäbe
	zinc.add_polyline_tube(rim, 0.0085, 8)
	zinc.add_polyline_tube(bot, 0.0065, 6)
	for s in [0.27, 0.54, 0.79]:
		var ring := PackedVector3Array()
		for i in rim.size():
			ring.push_back(bot[i].lerp(rim[i], s))
		zinc.add_polyline_tube(ring, 0.0042, 5)
	var n_wires := 38
	for k in n_wires:
		var u := float(k) / float(n_wires)
		zinc.add_tube(_sample(bot, u), _sample(rim, u), 0.0042, 0.0042, 5)

	# Korbboden: Gitter
	for k in 6:
		var x := -0.19 + 0.076 * float(k)
		zinc.add_tube(Vector3(x, 0.40, -0.46), Vector3(x, 0.40, 0.28), 0.0042, 0.0042, 5)
	for k in 7:
		var z := -0.46 + 0.123 * float(k)
		zinc.add_tube(Vector3(-0.235, 0.40, z), Vector3(0.235, 0.40, z), 0.0042, 0.0042, 5)

	# Chassis: Längsholme, Querholme, Ablageboden
	for side in [-1.0, 1.0]:
		steel.add_tube(Vector3(0.27 * side, 0.27, -0.54), Vector3(0.27 * side, 0.27, 0.46), 0.0115, 0.0115, 8, true)
		# Streben Chassis -> Korbboden
		for z in [-0.40, 0.28]:
			steel.add_tube(Vector3(0.27 * side, 0.27, z), Vector3(0.235 * side, 0.40, z), 0.008, 0.008, 6)
	steel.add_tube(Vector3(-0.27, 0.27, -0.54), Vector3(0.27, 0.27, -0.54), 0.0105, 0.0105, 8, true)
	steel.add_tube(Vector3(-0.27, 0.27, 0.46), Vector3(0.27, 0.27, 0.46), 0.0105, 0.0105, 8, true)
	steel.add_tube(Vector3(-0.27, 0.27, -0.05), Vector3(0.27, 0.27, -0.05), 0.0095, 0.0095, 8, true)
	for k in 7:
		var x := -0.225 + 0.075 * float(k)
		zinc.add_tube(Vector3(x, 0.27, -0.53), Vector3(x, 0.27, 0.45), 0.0042, 0.0042, 5)
	for k in 8:
		var z := -0.48 + 0.13 * float(k)
		zinc.add_tube(Vector3(-0.27, 0.272, z), Vector3(0.27, 0.272, z), 0.0042, 0.0042, 5)

	# Griffbügel: von den hinteren Chassisecken über die Korbecken zum Griff
	for side in [-1.0, 1.0]:
		var path := PackedVector3Array([
			Vector3(0.27 * side, 0.27, 0.46), Vector3(0.352 * side, 0.86, 0.46),
			Vector3(0.335 * side, HANDLE_Y, HANDLE_Z)])
		zinc.add_polyline_tube(path, 0.0105, 8)
		zinc.add_tube(Vector3(0.352 * side, 0.86, 0.46), Vector3(0.352 * side, 0.88, 0.40), 0.0095, 0.0095, 6)
	zinc.add_tube(Vector3(-0.335, HANDLE_Y, HANDLE_Z), Vector3(0.335, HANDLE_Y, HANDLE_Z), 0.0115, 0.0115, 8)
	# Handgriff in Spielerfarbe + Münzschloss
	col.add_tube(Vector3(-0.27, HANDLE_Y, HANDLE_Z), Vector3(0.27, HANDLE_Y, HANDLE_Z), 0.0225, 0.0225, 14, true)
	col.add_ellipsoid(Vector3(-0.27, HANDLE_Y, HANDLE_Z), Vector3(0.012, 0.0225, 0.0225))
	col.add_ellipsoid(Vector3(0.27, HANDLE_Y, HANDLE_Z), Vector3(0.012, 0.0225, 0.0225))
	dark.add_box(Vector3(0.0, HANDLE_Y - 0.045, HANDLE_Z - 0.01), Vector3(0.085, 0.05, 0.06))
	dark.add_box(Vector3(0.0, HANDLE_Y - 0.02, HANDLE_Z - 0.01), Vector3(0.065, 0.02, 0.05))

	# Randschützer an den Korbecken (Spielerfarbe)
	var corner_c: Array[Vector2] = [Vector2(-0.26, -0.56), Vector2(0.26, -0.56), Vector2(0.26, 0.36), Vector2(-0.26, 0.36)]
	var corner_d: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k in 4:
		var p := Vector3(corner_c[k].x + 0.0707 * corner_d[k].x, 0.88, corner_c[k].y + 0.0707 * corner_d[k].y)
		col.add_ellipsoid(p, Vector3(0.026, 0.02, 0.026), Basis.IDENTITY, 12, 5)

	# Stoßfänger vorn (dunkler Kunststoff)
	dark.add_tube(Vector3(-0.27, 0.335, -0.575), Vector3(0.27, 0.335, -0.575), 0.019, 0.019, 10, true)
	dark.add_ellipsoid(Vector3(-0.27, 0.335, -0.575), Vector3(0.024, 0.024, 0.024), Basis.IDENTITY, 10, 5)
	dark.add_ellipsoid(Vector3(0.27, 0.335, -0.575), Vector3(0.024, 0.024, 0.024), Basis.IDENTITY, 10, 5)
	for side in [-1.0, 1.0]:
		steel.add_tube(Vector3(0.22 * side, 0.335, -0.575), Vector3(0.27 * side, 0.27, -0.54), 0.008, 0.008, 6)

	# Radführungen (Hülsen) am Chassis
	for p in WHEEL_POS:
		dark.add_box(Vector3(p.x, 0.28, p.z), Vector3(0.056, 0.12, 0.056))

	# Seitenplatten mit Beschriftung
	for side in [-1.0, 1.0]:
		var nrm := Vector3(0.97 * side, -0.243, 0.0)
		var up := Vector3(0.243 * side, 0.97, 0.0)
		var basis := Basis(nrm, up, nrm.cross(up))
		col.add_box(Vector3(0.3 * side, 0.64, -0.1), Vector3(0.006, 0.17, 0.88), basis)

	var mesh := ArrayMesh.new()
	zinc.commit(mesh)
	steel.commit(mesh)
	dark.commit(mesh)
	col.commit(mesh)
	return mesh


static func _build_wheel_mesh() -> ArrayMesh:
	var rot := Basis(Vector3.BACK, PI * 0.5)  # Y-Achse -> X-Achse (Radachse)
	var tire := MeshBuilder.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.06
	torus.outer_radius = 0.1
	torus.rings = 28
	torus.ring_segments = 10
	tire.add_mesh(torus, Transform3D(rot, Vector3.ZERO))

	var hub := MeshBuilder.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.064
	cyl.bottom_radius = 0.064
	cyl.height = 0.036
	cyl.radial_segments = 18
	cyl.rings = 1
	hub.add_mesh(cyl, Transform3D(rot, Vector3.ZERO))

	var cap := MeshBuilder.new()
	var capm := CylinderMesh.new()
	capm.top_radius = 0.027
	capm.bottom_radius = 0.027
	capm.height = 0.043
	capm.radial_segments = 14
	capm.rings = 1
	cap.add_mesh(capm, Transform3D(rot, Vector3.ZERO))

	var holes := MeshBuilder.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0105
	hm.bottom_radius = 0.0105
	hm.height = 0.0372
	hm.radial_segments = 8
	hm.rings = 1
	for k in 5:
		var a := TAU * float(k) / 5.0
		holes.add_mesh(hm, Transform3D(rot, Vector3(0.0, sin(a) * 0.043, cos(a) * 0.043)))

	var mesh := ArrayMesh.new()
	tire.commit(mesh)
	hub.commit(mesh)
	cap.commit(mesh)
	holes.commit(mesh)
	return mesh


static func _build_fork_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	for side in [-1.0, 1.0]:
		b.add_box(Vector3(0.034 * side, 0.07, 0.0), Vector3(0.007, 0.15, 0.052))
	b.add_box(Vector3(0.0, 0.147, 0.0), Vector3(0.076, 0.01, 0.062))
	b.add_tube(Vector3(0.0, 0.147, 0.0), Vector3(0.0, 0.26, 0.0), 0.0105, 0.0105, 8, true)
	b.add_tube(Vector3(-0.045, 0.0, 0.0), Vector3(0.045, 0.0, 0.0), 0.0065, 0.0065, 8, true)
	return b.build()


## Wimpel: Gitter in der YZ-Ebene (x = 0), UV.x = Länge, UV.y = Höhe.
static func _build_flag_mesh() -> ArrayMesh:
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
