class_name Parcel
extends Node3D
## Ein Paket: Karton mit Zahl (1-8) auf einer Palette, farbige Platte darunter und Leuchtstrahl.
## Express-Pakete sind golden, zählen 3 Punkte und verschwinden nach einer Weile.

const SIZE := Vector3(0.46, 0.36, 0.40)

static var _grain: Texture2D
static var _beam_shader: Shader
static var _card_shader: Shader

var number: int = 1
var value: int = 1
var express: bool = false
var id: int = 0
var owner_id: int = 0
var beam_allowed: bool = true  ## Leuchtstrahl nur für den Besitzer
var lock_t: float = 0.0  ## Sperrzeit nach Verlust: so lange nicht aufhebbar
var age: float = 0.0
var carried: bool = false
var on_pallet: bool = true
var tint: Color = Color.WHITE

var _body: Node3D
var _pallet: MeshInstance3D
var _plate: MeshInstance3D
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial


func setup(num: int, is_express: bool, owner_color: Color) -> void:
	number = num
	express = is_express
	value = 3 if is_express else 1
	var accent := Color(1.0, 0.8, 0.15) if is_express else owner_color
	if _beam_shader == null:
		_beam_shader = load("res://shaders/beam.gdshader")
		_card_shader = load("res://shaders/cardboard.gdshader")
		_grain = HallBuilder.noise_tex(0.05, 3, false, 5, 256)

	_pallet = MeshInstance3D.new()
	_pallet.mesh = HallBuilder.get_pallet_mesh()
	_pallet.material_override = Mats.photo("wood", Color(1.5, 1.38, 1.25), 1.0, false, 0.0, 1.0, 0.9)
	add_child(_pallet)

	_plate = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.72, 0.012, 0.9)
	_plate.mesh = pm
	var plate_mat := Mats.std(accent, 0.4)
	plate_mat.emission_enabled = true
	plate_mat.emission = accent
	plate_mat.emission_energy_multiplier = 0.9
	_plate.material_override = plate_mat
	_plate.position = Vector3(0.0, 0.146, 0.0)
	_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plate)

	_body = Node3D.new()
	add_child(_body)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = SIZE
	box.mesh = bm
	var cm := HallBuilder.make_carton_material()
	tint = Color(1.0, 0.86, 0.5) if is_express else Color(1, 1, 1)
	cm.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	box.material_override = cm
	box.position = Vector3(0.0, SIZE.y * 0.5, 0.0)
	_body.add_child(box)
	# Die Zahl auf Deckel und vier Seiten
	var lab_color := Color(0.06, 0.06, 0.07)
	_add_label(Vector3(0.0, SIZE.y + 0.003, 0.0), Vector3(-90, 0, 0), lab_color)
	_add_label(Vector3(0.0, SIZE.y * 0.52, SIZE.z * 0.5 + 0.003), Vector3(0, 0, 0), lab_color)
	_add_label(Vector3(0.0, SIZE.y * 0.52, -SIZE.z * 0.5 - 0.003), Vector3(0, 180, 0), lab_color)
	_add_label(Vector3(SIZE.x * 0.5 + 0.003, SIZE.y * 0.52, 0.0), Vector3(0, 90, 0), lab_color)
	_add_label(Vector3(-SIZE.x * 0.5 - 0.003, SIZE.y * 0.52, 0.0), Vector3(0, -90, 0), lab_color)

	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34 if is_express else 0.22
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 26.0
	cyl.radial_segments = 14
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam.mesh = cyl
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = _beam_shader
	_beam_mat.set_shader_parameter("beam_color", Vector3(accent.r, accent.g, accent.b))
	_beam_mat.set_shader_parameter("intensity", 1.6 if is_express else 1.15)
	_beam.material_override = _beam_mat
	_beam.position = Vector3(0.0, 13.0, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_apply_mode()


func _add_label(pos: Vector3, rot_deg: Vector3, color: Color) -> void:
	var l := Label3D.new()
	l.text = str(number)
	l.font = UiKit.font(true)
	l.font_size = 160
	l.pixel_size = 0.0018
	l.modulate = color
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation_degrees = rot_deg
	_body.add_child(l)


func _apply_mode() -> void:
	_pallet.visible = on_pallet and not carried
	_plate.visible = on_pallet and not carried
	_beam.visible = not carried and beam_allowed
	_body.position = Vector3(0.0, 0.152 if (on_pallet and not carried) else 0.0, 0.0)


## Im Korb: sitzt am Korbanker und kippt mit dem Wagen.
func set_carried(v: bool) -> void:
	carried = v
	_apply_mode()


## Auf den Boden gefallen (ohne Palette).
func drop_to_floor() -> void:
	carried = false
	on_pallet = false
	_apply_mode()


func _process(delta: float) -> void:
	lock_t = maxf(lock_t - delta, 0.0)
	age += delta
	if not carried and on_pallet and express:
		_body.rotation.y += delta * 0.9
	if not carried and not on_pallet:
		# gelandetes Paket: zusätzlich Strahl dünn halten
		pass


func set_beam_allowed(v: bool) -> void:
	beam_allowed = v
	if _beam != null:
		_beam.visible = not carried and beam_allowed
