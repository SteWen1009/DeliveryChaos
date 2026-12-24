class_name CartModel
extends Vehicle
## Drahtkorb-Einkaufswagen, komplett prozedural. Maße: ca. 1,3 m lang, 0,72 m breit, Griff 0,985 m hoch.

const WHEEL_R := 0.10
const HANDLE_Y := 0.985
const HANDLE_Z := 0.60
const FLAP_REST := -0.10  ## die Klappe lehnt leicht an der Rückwand

## Radmitten im Ruhezustand: vorn zwei Schwenkrollen, hinten zwei feste Rollen.
const WHEEL_POS: Array[Vector3] = [
	Vector3(-0.25, 0.10, -0.50), Vector3(0.25, 0.10, -0.50),
	Vector3(-0.25, 0.10, 0.42), Vector3(0.25, 0.10, 0.42),
]

var flap: Node3D  ## Klappe am Kindersitz, schwingt lose
var chain: Node3D  ## Pfandkette mit Schlüssel am Griff

var _flap_a: float = 0.0
var _flap_v: float = 0.0
var _chain_a := Vector2.ZERO
var _chain_v := Vector2.ZERO


func _build() -> void:
	var body := add_part(shape("cart_body", _build_body_mesh), null)
	body.name = "Body"
	body.set_surface_override_material(0, Mats.zinc())
	body.set_surface_override_material(1, Mats.steel_dark())
	body.set_surface_override_material(2, Mats.plastic_dark())
	body.set_surface_override_material(3, color_mat)
	for i in 4:
		var w := add_wheel(WHEEL_POS[i], WHEEL_R, i < 2, 0.35, [[shape("cart_wheel", _build_wheel_mesh), null]],
			[[shape("cart_fork", _build_fork_mesh), Mats.steel_dark()]])
		var tyre_mi: MeshInstance3D = (w["spin"] as Node3D).get_child(0)
		tyre_mi.set_surface_override_material(0, Mats.rubber())
		tyre_mi.set_surface_override_material(1, Mats.hub_plastic())
		tyre_mi.set_surface_override_material(2, color_mat)
		tyre_mi.set_surface_override_material(3, Mats.plastic_dark())
	add_grips(Vector3(0.21, HANDLE_Y, HANDLE_Z))
	_add_flap()
	_add_chain()
	for side: float in [-1.0, 1.0]:
		add_sign(Vector3(0.3 * side, 0.64, -0.1) + Vector3(0.97 * side, -0.243, 0.0) * 0.0015, Vector3(0.97 * side, -0.243, 0.0), Vector3(0.243 * side, 0.97, 0.0))


# --- Zubehör -------------------------------------------------------------------

## Lose Kunststoffklappe hinten im Korb: hängt an zwei Ösen und klappert bei jedem Stoß.
func _add_flap() -> void:
	var made := shape("cart_flap", func() -> Mesh:
		var p := MeshBuilder.new()
		p.add_box(Vector3(0.0, -0.125, 0.0), Vector3(0.50, 0.19, 0.007))
		for x: float in [-0.16, 0.0, 0.16]:  # Rippen
			p.add_box(Vector3(x, -0.125, -0.006), Vector3(0.012, 0.16, 0.006))
		p.add_tube(Vector3(-0.25, -0.03, 0.0), Vector3(0.25, -0.03, 0.0), 0.0085, 0.0085, 8, true)
		p.add_tube(Vector3(-0.25, -0.22, 0.0), Vector3(0.25, -0.22, 0.0), 0.0085, 0.0085, 8, true)
		var z := MeshBuilder.new()
		for x: float in [-0.2, 0.2]:
			z.add_tube(Vector3(x, 0.0, 0.0), Vector3(x, -0.035, 0.0), 0.005, 0.005, 6)
		var m := ArrayMesh.new()
		p.commit(m)
		z.commit(m)
		return m)
	flap = Node3D.new()
	flap.name = "Flap"
	flap.position = Vector3(0.0, 0.872, 0.435)
	flap.rotation.x = FLAP_REST
	add_child(flap)
	var mi := MeshInstance3D.new()
	mi.mesh = made
	mi.set_surface_override_material(0, color_mat)
	mi.set_surface_override_material(1, Mats.zinc())
	flap.add_child(mi)


## Pfandkette: vier Glieder und ein Schlüssel, pendelt unter dem Münzschloss.
func _add_chain() -> void:
	var made := shape("cart_chain", func() -> Mesh:
		var m := MeshBuilder.new()
		for i in 5:
			var y := -0.014 - 0.026 * i
			var pts := PackedVector3Array()
			for k in 13:
				var a := TAU * k / 12.0
				var o := Vector3(cos(a) * 0.0065, y + sin(a) * 0.0165, 0.0)
				pts.append(o if i % 2 == 0 else Vector3(0.0, o.y, o.x))
			m.add_polyline_tube(pts, 0.0019, 5)
		var out := ArrayMesh.new()
		m.commit(out)
		var key := MeshBuilder.new()
		key.add_box(Vector3(0.0, -0.158, 0.0), Vector3(0.026, 0.03, 0.010))
		key.add_box(Vector3(0.0, -0.186, 0.0), Vector3(0.011, 0.03, 0.003))
		key.commit(out)
		return out)
	chain = Node3D.new()
	chain.name = "Chain"
	chain.position = Vector3(0.030, HANDLE_Y - 0.068, HANDLE_Z - 0.01)
	add_child(chain)
	var mi := MeshInstance3D.new()
	mi.mesh = made
	mi.set_surface_override_material(0, Mats.zinc())
	mi.set_surface_override_material(1, color_mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chain.add_child(mi)


func jolt(strength: float) -> void:
	super(strength)
	var k := clampf(strength / 8.0, 0.1, 1.4)
	_flap_v += (3.0 + 5.0 * randf()) * k
	_chain_v += Vector2(randf_range(-7, 7), randf_range(-7, 7)) * k


func _animate(dt: float, acc: float, lat: float, _steer: float, on_ground: bool, bump: float) -> void:
	var g := 9.8 if on_ground else 1.5  # im freien Fall hängt nichts mehr nach unten
	# Klappe: Pendel mit Anschlag
	_flap_a += _flap_v * dt
	_flap_v += (-sin(_flap_a) * g * 7.0 - acc * 4.2 - _flap_v * 2.6 + bump * 9000.0 * randf_range(-1.0, 1.0)) * dt
	if _flap_a < -0.10:
		_flap_a = -0.10
		_flap_v = absf(_flap_v) * 0.35
	elif _flap_a > 1.1:
		_flap_a = 1.1
		_flap_v = -absf(_flap_v) * 0.3
	flap.rotation.x = FLAP_REST - _flap_a
	# Kette
	_chain_v += (-Vector2(sin(_chain_a.x), sin(_chain_a.y)) * g * 8.0 + Vector2(-acc, -lat) * 5.5 - _chain_v * 1.6) * dt
	_chain_a = (_chain_a + _chain_v * dt).clampf(-1.2, 1.2)
	chain.rotation = Vector3(-_chain_a.x, 0.0, _chain_a.y)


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
