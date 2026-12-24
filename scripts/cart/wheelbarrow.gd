class_name Wheelbarrow
extends Vehicle
## Schubkarre: ein Luftrad vorn, lackierte Blechmulde, Rohrrahmen mit zwei Gummigriffen. Sie balanciert auf dem einen Rad
## und legt sich deshalb am weitesten in die Kurve.


func _build() -> void:
	marks = [Vector3(0.0, 0.0, -0.63)]
	load_pos = Vector3(0.0, 0.45, -0.18)
	basket_anchor.scale = Vector3.ONE * 0.84
	flag_pos = Vector3(-0.27, 0.70, 0.30)
	ride_foot = Vector3(0.175, 0.255, 0.63)
	ride_shift = Vector3(0.0, -0.02, 0.13)
	grip_side = true
	add_part(shape("wb_frame", _frame_shape), Mats.zinc())
	add_painted(shape("wb_tray", _tray_shape), null, 0.13, 0.45)
	add_part(shape("wb_step", _step_shape), YardKit.pbr("mpl", 1.6, Color(0.7, 0.71, 0.73), 1, 0.7, 0.9))
	var grips := Geo.new()
	for sx: float in [-1.0, 1.0]:
		grips.tube(Vector3(0.287 * sx, 0.768, 0.505), Vector3(0.287 * sx, 0.797, 0.69), 0.0205, 0.0215, 14, true)
		for k in 5:
			var p := Vector3(0.287 * sx, 0.768, 0.52).lerp(Vector3(0.287 * sx, 0.797, 0.69), k / 5.0)
			grips.tube(p, p + Vector3(0, 0.0015, 0.0095), 0.0235, 0.0235, 14, true)
	add_part(grips.commit(), color_mat)
	add_wheel(Vector3(0.0, 0.19, -0.63), 0.19, false, 0.0, [tyre(0.19, 0.095), [rim(0.19, 0.085), Mats.zinc()]])
	add_grips(Vector3(0.287, 0.783, 0.60))
	for side: float in [-1.0, 1.0]:
		var n := Vector3(0.90 * side, -0.43, 0.0).normalized()
		add_sign(Vector3(0.293 * side, 0.545, -0.19) + n * 0.004, n, Vector3(0.43 * side, 0.90, 0.0).normalized(), 0.00055)


static func _frame_shape() -> Mesh:
	var g := Geo.new()
	for sx: float in [-1.0, 1.0]:
		# durchgehendes Rohr: Radachse -> unter der Mulde -> Griff
		g.path(curve_pts(PackedVector3Array([Vector3(0.075 * sx, 0.19, -0.64), Vector3(0.078 * sx, 0.215, -0.50), Vector3(0.12 * sx, 0.315, -0.34), Vector3(0.185 * sx, 0.375, -0.12),
			Vector3(0.235 * sx, 0.50, 0.14), Vector3(0.275 * sx, 0.69, 0.33), Vector3(0.287 * sx, 0.765, 0.48), Vector3(0.287 * sx, 0.795, 0.675)]), 7), 0.0165, 12)
		# Standbein mit Kufe
		g.path(curve_pts(PackedVector3Array([Vector3(0.215 * sx, 0.42, 0.02), Vector3(0.205 * sx, 0.24, 0.10), Vector3(0.200 * sx, 0.168, 0.19), Vector3(0.200 * sx, 0.166, 0.40),
			Vector3(0.215 * sx, 0.24, 0.455), Vector3(0.262 * sx, 0.62, 0.30)]), 7), 0.0135, 10)
		# Strebe von der Achse zur Muldenfront
		g.path(curve_pts(PackedVector3Array([Vector3(0.068 * sx, 0.19, -0.64), Vector3(0.085 * sx, 0.40, -0.665), Vector3(0.150 * sx, 0.60, -0.655)]), 6), 0.0095, 8)
		g.box(Vector3(0.066 * sx, 0.19, -0.635), Vector3(0.008, 0.05, 0.055))
	g.tube(Vector3(-0.20, 0.168, 0.24), Vector3(0.20, 0.168, 0.24), 0.0115, 0.0115, 10, true)
	g.tube(Vector3(-0.20, 0.375, -0.10), Vector3(0.20, 0.375, -0.10), 0.0115, 0.0115, 10, true)
	g.tube(Vector3(-0.085, 0.19, -0.63), Vector3(0.085, 0.19, -0.63), 0.0095, 0.0095, 10, true)
	return g.commit()


static func _step_shape() -> Mesh:
	var g := Geo.new()
	g.box(Vector3(0, 0.184, 0.37), Vector3(0.42, 0.008, 0.12))
	return g.commit()


## Tiefgezogene Mulde: außen hoch, Bördelrand, innen wieder runter.
static func _tray_shape() -> Mesh:
	var m := MeshBuilder.new()
	var rings: Array = [Vector4(0.385, 0.0, 0.0, -0.17), Vector4(0.385, 0.185, 0.245, -0.17), Vector4(0.392, 0.202, 0.268, -0.172), Vector4(0.420, 0.218, 0.295, -0.176),
		Vector4(0.560, 0.283, 0.408, -0.192), Vector4(0.682, 0.338, 0.500, -0.206), Vector4(0.690, 0.356, 0.520, -0.207), Vector4(0.700, 0.358, 0.522, -0.207), Vector4(0.704, 0.350, 0.514, -0.207),
		Vector4(0.700, 0.338, 0.500, -0.206), Vector4(0.560, 0.279, 0.404, -0.192), Vector4(0.424, 0.213, 0.290, -0.176), Vector4(0.399, 0.196, 0.262, -0.172), Vector4(0.391, 0.180, 0.240, -0.17), Vector4(0.391, 0.0, 0.0, -0.17)]
	m.add_loft(rings, Transform3D.IDENTITY, 56, 3.4)
	return to_geo(m, Vector2(2.6, 1.0)).commit(null, YardKit.painted(false, 0.38))
