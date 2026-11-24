class_name Parcel
extends Node3D
## Eine Lieferung: ein Lebensmittel (siehe Food) auf einer Palette, farbige Platte darunter, Leuchtstrahl und eine
## schwebende Zahl darüber (die Zielstation). Das Essen verdirbt mit der Zeit sichtbar (Milch wird sauer, Pizza kalt,
## Bananen braun ...). Verdorbene Lieferungen zählen trotzdem, sie sehen nur eklig aus.

const MODEL_SCALE_CARRIED := 0.8

static var _beam_shader: Shader

var number: int = 1
var value: int = 1
var kind: int = 0
var id: int = 0
var owner_id: int = 0
var beam_allowed: bool = true  ## Leuchtstrahl und Zahl nur für den Besitzer
var lock_t: float = 0.0  ## Sperrzeit nach Verlust: so lange nicht aufhebbar
var age: float = 0.0  ## Sekunden seit dem Erscheinen (bestimmt die Frische)
var carried: bool = false
var on_pallet: bool = true

var _body: Node3D
var _model: Node3D
var _pallet: MeshInstance3D
var _plate: MeshInstance3D
var _beam: MeshInstance3D
var _label: Label3D
var _mats: Array = []
var _tags: Dictionary = {}
var _steam: CPUParticles3D
var _gas: CPUParticles3D
var _flies: Node3D
var _puddle: MeshInstance3D
var _look_t: float = 1.0
var _last_fresh: float = -1.0
var _t: float = 0.0
var told_expired: bool = false  ## Host: Meldung "abgelaufen" schon gesendet


## Frische 1 (frisch) bis 0 (ganz verdorben)
func fresh() -> float:
	return clampf(1.0 - age / Food.LIFE[kind], 0.0, 1.0)


func is_expired() -> bool:
	return fresh() <= 0.0


func setup(num: int, food_kind: int, owner_color: Color) -> void:
	number = num
	kind = posmod(food_kind, Food.COUNT)
	value = 1
	if _beam_shader == null:
		_beam_shader = load("res://shaders/beam.gdshader")

	_pallet = MeshInstance3D.new()
	_pallet.mesh = HallBuilder.get_pallet_mesh()
	_pallet.material_override = Mats.photo("wood", Color(1.5, 1.38, 1.25), 1.0, false, 0.0, 1.0, 0.9)
	add_child(_pallet)

	_plate = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.72, 0.012, 0.9)
	_plate.mesh = pm
	var plate_mat := Mats.std(owner_color, 0.4)
	plate_mat.emission_enabled = true
	plate_mat.emission = owner_color
	plate_mat.emission_energy_multiplier = 0.9
	_plate.material_override = plate_mat
	_plate.position = Vector3(0.0, 0.146, 0.0)
	_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plate)

	_body = Node3D.new()
	add_child(_body)
	_build_model()

	# Die Zahl schwebt über dem Essen: Farbe der Zielstation, immer zur Kamera gedreht, auch durch Regale sichtbar
	_label = Label3D.new()
	_label.text = str(number)
	_label.font = UiKit.font(true)
	_label.font_size = 150
	_label.pixel_size = 0.0034
	_label.modulate = Station.station_color(number).lightened(0.3)
	_label.outline_size = 22
	_label.outline_modulate = Color(0.02, 0.02, 0.03, 0.95)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.shaded = false
	_label.double_sided = true
	_label.render_priority = 5
	_label.position = Vector3(0.0, 1.3, 0.0)
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_label)

	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 26.0
	cyl.radial_segments = 14
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam.mesh = cyl
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = _beam_shader
	beam_mat.set_shader_parameter("beam_color", Vector3(owner_color.r, owner_color.g, owner_color.b))
	beam_mat.set_shader_parameter("intensity", 1.15)
	_beam.material_override = beam_mat
	_beam.position = Vector3(0.0, 13.0, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_apply_mode()
	_update_look(true)


func _build_model() -> void:
	_model = Node3D.new()
	_body.add_child(_model)
	var spec := Food.spec(kind)
	var pivots: Dictionary = spec["pivots"]
	for part in spec["parts"]:
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"]
		var mat := StandardMaterial3D.new()
		mat.roughness = float(part["rough"])
		mat.metallic = float(part["metal"])
		mat.albedo_color = part["fresh"]
		if bool(part["overlay"]):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		var tag: String = part["tag"]
		if tag != "":
			if not _tags.has(tag):
				var n := Node3D.new()
				n.position = pivots.get(tag, Vector3.ZERO)
				_model.add_child(n)
				_tags[tag] = n
			mi.position = -(pivots.get(tag, Vector3.ZERO) as Vector3)
			(_tags[tag] as Node3D).add_child(mi)
		else:
			_model.add_child(mi)
		_mats.append({"mat": mat, "mi": mi, "fresh": part["fresh"], "spoil": part["spoil"], "rough": float(part["rough"]),
			"rough_spoil": float(part["rough_spoil"]), "overlay": bool(part["overlay"])})
	var h: float = spec["height"]
	if Food.HOT.has(kind):
		_steam = _make_particles(Color(1, 1, 1, 0.3), 0.045, 10, 1.9, Vector3(0, h + 0.03, 0))
	if Food.GAS.has(kind) or kind == Food.BREAD:
		_gas = _make_particles(Color(0.55, 0.8, 0.2, 0.32), 0.07, 8, 2.4, Vector3(0, h * 0.8, 0))
	if Food.FLIES.has(kind):
		_flies = Node3D.new()
		_flies.position = Vector3(0, h * 0.8, 0)
		for i in 3:
			var f := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.012
			sm.height = 0.024
			sm.radial_segments = 6
			sm.rings = 3
			f.mesh = sm
			f.material_override = Mats.std(Color(0.02, 0.02, 0.02), 0.5)
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_flies.add_child(f)
		_model.add_child(_flies)
	if kind == Food.ICE:
		_puddle = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.3
		cm.bottom_radius = 0.3
		cm.height = 0.004
		cm.radial_segments = 20
		cm.rings = 1
		_puddle.mesh = cm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.95, 0.66, 0.74, 0.8)
		pmat.roughness = 0.1
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puddle.material_override = pmat
		_puddle.position = Vector3(0.0, 0.004, 0.0)
		_puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_model.add_child(_puddle)


func _make_particles(color: Color, radius: float, amount: int, life: float, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.2
	p.gravity = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	p.mesh = m
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, color.a))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	p.position = pos
	p.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 3, 2))
	_model.add_child(p)
	return p


## Farben, Formen und Effekte passend zur Frische (1 frisch .. 0 verdorben) setzen.
func _update_look(force: bool = false) -> void:
	var f := fresh()
	if not force and absf(f - _last_fresh) < 0.008:
		return
	_last_fresh = f
	var t := smoothstep(0.0, 1.0, 1.0 - f)
	for e in _mats:
		var mat: StandardMaterial3D = e["mat"]
		var c: Color = (e["fresh"] as Color).lerp(e["spoil"], t)
		if bool(e["overlay"]):
			c.a = smoothstep(0.25, 0.75, 1.0 - f)
			(e["mi"] as MeshInstance3D).visible = c.a > 0.02
		mat.albedo_color = c
		mat.roughness = lerpf(float(e["rough"]), float(e["rough_spoil"]), t)
	match kind:
		Food.MILK:
			if _tags.has("carton"):
				(_tags["carton"] as Node3D).scale = Vector3(1.0 + 0.1 * t, 1.0 + 0.07 * t, 1.0 + 0.1 * t)
		Food.ICE:
			if _tags.has("scoops"):
				(_tags["scoops"] as Node3D).scale = Vector3(lerpf(1.0, 1.14, t), lerpf(1.0, 0.5, t), lerpf(1.0, 1.14, t))
			if _tags.has("drips"):
				(_tags["drips"] as Node3D).scale = Vector3(1.0, maxf(t * 1.4, 0.001), 1.0)
			if _puddle != null:
				_puddle.scale = Vector3(maxf(t, 0.001), 1.0, maxf(t, 0.001))
				_puddle.visible = t > 0.05
		Food.SALAD:
			if _tags.has("leaves"):
				(_tags["leaves"] as Node3D).scale = Vector3(lerpf(1.0, 1.12, t), lerpf(1.0, 0.55, t), lerpf(1.0, 1.12, t))
	if _steam != null:
		_steam.emitting = f > 0.5
	if _gas != null:
		_gas.emitting = f < 0.3
	if _flies != null:
		_flies.visible = f < 0.25


func _apply_mode() -> void:
	_pallet.visible = on_pallet and not carried
	_plate.visible = on_pallet and not carried
	_beam.visible = not carried and beam_allowed
	_body.position = Vector3(0.0, 0.152 if (on_pallet and not carried) else 0.0, 0.0)
	_body.scale = Vector3.ONE * (MODEL_SCALE_CARRIED if carried else 1.0)
	if carried:
		_model.rotation.y = 0.0
	_label.visible = beam_allowed
	_label.position.y = 0.75 if carried else 1.3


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
	_t += delta
	_look_t += delta
	if _look_t >= 0.2:
		_look_t = 0.0
		_update_look()
	if not carried and _model != null:
		_model.rotation.y += delta * 0.45
	if _flies != null and _flies.visible:
		for i in _flies.get_child_count():
			var a := _t * (2.6 + 0.7 * float(i)) + float(i) * 2.1
			var r := 0.2 + 0.05 * float(i)
			(_flies.get_child(i) as Node3D).position = Vector3(cos(a) * r, 0.1 * sin(_t * 6.0 + float(i)) + 0.06 * float(i), sin(a) * r)
	# Zahl bleibt auch aus der Ferne gut lesbar: wächst mit dem Abstand zur Kamera.
	# Im Korb ist sie klein (ein Drittel), sonst verdeckt sie die Sicht.
	if _label.visible:
		if carried:
			_label.pixel_size = 0.0012
		else:
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				var d := cam.global_position.distance_to(_label.global_position)
				_label.pixel_size = 0.0036 * clampf(d / 5.0, 1.0, 9.0)


func set_beam_allowed(v: bool) -> void:
	beam_allowed = v
	if _beam != null:
		_beam.visible = not carried and beam_allowed
	if _label != null:
		_label.visible = beam_allowed
