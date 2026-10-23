class_name Station
extends Node3D
## Lieferstation mit Zahl 1-8: 7 x 7 m Bodenfläche, Leuchtsäule und hohes Schild über Regalhöhe.

const SIZE := 7.0
const COLORS: PackedStringArray = [
	"e5484d", "f5873b", "f2c230", "2fb67c", "35b6e8", "4a66f0", "9b5de5", "ee5fb0"]

static var _beam_shader: Shader

var number: int = 1
var color: Color = Color.WHITE

var _sign: Node3D
var _sign_mat: StandardMaterial3D
var _sparks: CPUParticles3D
var _column_mat: StandardMaterial3D


static func station_color(n: int) -> Color:
	return Color.html(COLORS[posmod(n - 1, COLORS.size())])


func setup(n: int) -> void:
	number = n
	color = station_color(n)
	name = "Station%d" % n
	if _beam_shader == null:
		_beam_shader = load("res://shaders/beam.gdshader")

	# Bodenfläche + leuchtender Rand
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(SIZE - 0.2, 0.03, SIZE - 0.2)
	floor_mi.mesh = fm
	var fmat := Mats.std(color.darkened(0.45), 0.45, 0.0)
	fmat.emission_enabled = true
	fmat.emission = color
	fmat.emission_energy_multiplier = 0.22
	floor_mi.material_override = fmat
	floor_mi.position = Vector3(0.0, 0.015, 0.0)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)
	var edge_mat := Mats.glow(color, 1.8)
	for e in 4:
		var em := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(SIZE, 0.04, 0.22) if e < 2 else Vector3(0.22, 0.04, SIZE)
		em.mesh = bm
		var off := (SIZE * 0.5 - 0.11) * (1.0 if e % 2 == 0 else -1.0)
		em.position = Vector3(0.0, 0.02, off) if e < 2 else Vector3(off, 0.02, 0.0)
		em.material_override = edge_mat
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em)

	# riesige Zahl auf dem Boden
	var fl := Label3D.new()
	fl.text = str(number)
	fl.font = UiKit.font(true)
	fl.font_size = 420
	fl.pixel_size = 0.0105
	fl.modulate = color.lightened(0.35)
	fl.outline_size = 0
	fl.shaded = false
	fl.double_sided = false
	fl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	fl.position = Vector3(0.0, 0.05, 0.0)
	add_child(fl)

	# Leuchtsäule in einer Ecke
	_column_mat = Mats.glow(color, 2.6)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = 0.2
	cm.height = 6.5
	cm.radial_segments = 12
	col.mesh = cm
	col.material_override = _column_mat
	col.position = Vector3(SIZE * 0.5 - 0.5, 3.25, -SIZE * 0.5 + 0.5)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(col)
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = 2.2
	lamp.omni_range = 13.0
	lamp.position = Vector3(0.0, 4.0, 0.0)
	lamp.shadow_enabled = false
	add_child(lamp)

	# Leuchtstrahl in der Mitte (dünn, weit sichtbar)
	var beam := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.9
	bcyl.bottom_radius = 0.9
	bcyl.height = 24.0
	bcyl.radial_segments = 16
	bcyl.rings = 1
	bcyl.cap_top = false
	bcyl.cap_bottom = false
	beam.mesh = bcyl
	var bm2 := ShaderMaterial.new()
	bm2.shader = _beam_shader
	bm2.set_shader_parameter("beam_color", Vector3(color.r, color.g, color.b))
	bm2.set_shader_parameter("intensity", 0.7)
	beam.material_override = bm2
	beam.position = Vector3(0.0, 12.0, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

	# Hängendes Schild über Regalhöhe
	_sign = Node3D.new()
	_sign.position = Vector3(0.0, 11.6, 0.0)
	add_child(_sign)
	var board := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(4.6, 3.2, 0.22)
	board.mesh = sm
	_sign_mat = Mats.std(Color(0.035, 0.04, 0.05), 0.45, 0.4)
	_sign_mat.emission_enabled = true
	_sign_mat.emission = color
	_sign_mat.emission_energy_multiplier = 0.12
	board.material_override = _sign_mat
	_sign.add_child(board)
	var frame_mat := Mats.glow(color, 2.4)
	for k in 4:
		var fr := MeshInstance3D.new()
		var frm := BoxMesh.new()
		var horiz := k < 2
		frm.size = Vector3(4.6, 0.14, 0.26) if horiz else Vector3(0.14, 3.2, 0.26)
		fr.mesh = frm
		var sgn := 1.0 if k % 2 == 0 else -1.0
		fr.position = Vector3(0.0, 1.53 * sgn, 0.0) if horiz else Vector3(2.23 * sgn, 0.0, 0.0)
		fr.material_override = frame_mat
		fr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sign.add_child(fr)
	for side in [1.0, -1.0]:
		var sl := Label3D.new()
		sl.text = str(number)
		sl.font = UiKit.font(true)
		sl.font_size = 520
		sl.pixel_size = 0.0052
		sl.modulate = color.lightened(0.25)
		sl.outline_size = 0
		sl.shaded = false
		sl.double_sided = false
		sl.position = Vector3(0.0, 0.0, 0.13 * side)
		sl.rotation_degrees = Vector3(0.0, 0.0 if side > 0.0 else 180.0, 0.0)
		_sign.add_child(sl)
	for cx in [-1.8, 1.8]:
		var cable := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.03
		cc.bottom_radius = 0.03
		cc.height = 1.2
		cc.radial_segments = 5
		cable.mesh = cc
		cable.material_override = Mats.steel_dark()
		cable.position = Vector3(cx, 13.8, 0.0)
		cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cable)

	# Funkenregen bei erfolgreicher Lieferung
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 56
	_sparks.lifetime = 1.1
	_sparks.explosiveness = 0.95
	_sparks.direction = Vector3.UP
	_sparks.spread = 28.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 7.0
	_sparks.gravity = Vector3(0.0, -9.0, 0.0)
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.0
	var spm := SphereMesh.new()
	spm.radius = 0.05
	spm.height = 0.1
	spm.radial_segments = 6
	spm.rings = 3
	_sparks.mesh = spm
	_sparks.position = Vector3(0.0, 0.6, 0.0)
	add_child(_sparks)


func contains(p: Vector3) -> bool:
	var d := p - global_position
	return absf(d.x) < SIZE * 0.5 and absf(d.z) < SIZE * 0.5


## Schild pulsiert, Funken in Spielerfarbe.
func pulse(player_color: Color) -> void:
	var m := Mats.glow(player_color.lightened(0.3), 3.0)
	m.vertex_color_use_as_albedo = false
	_sparks.mesh.material = m
	_sparks.color = player_color.lightened(0.2)
	_sparks.restart()
	_sparks.emitting = true
	var tw := create_tween()
	tw.tween_property(_sign, "scale", Vector3(1.14, 1.14, 1.14), 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(_sign, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_IN_OUT)
	var tw2 := create_tween()
	tw2.tween_property(_sign_mat, "emission_energy_multiplier", 1.2, 0.1)
	tw2.tween_property(_sign_mat, "emission_energy_multiplier", 0.12, 0.6)
