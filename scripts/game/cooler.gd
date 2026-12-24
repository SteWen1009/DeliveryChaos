class_name Cooler
extends Node3D
## Kühlspray (CO2-Löscher): einsammeln friert die eigenen Zünder für ein paar Sekunden ein. Steht mal hier, mal dort.

var active: bool = false

var _light: OmniLight3D
var _mist: GPUParticles3D
var _t: float = 0.0


func _init() -> void:
	name = "Cooler"
	visible = false
	set_meta("dynamic_gi", true)


func _ready() -> void:
	Props.add(self, "ext", YardKit.at(0, 0, 0, 0.4, 1.35))
	var g := Geo.new()  # Frostplatte aus Riffelblech
	g.lathe(PackedVector2Array([Vector2(0.42, 0.0), Vector2(0.42, 0.03), Vector2(0.0, 0.03)]), 32)
	YardKit.inst(self, g.commit(null, YardKit.pbr("mpl", 1.2, Color(0.75, 0.9, 1.0), 1, 0.6, 0.8)), Transform3D.IDENTITY)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.35, 0.72, 1.0)
	_light.omni_range = 6.0
	_light.position = Vector3(0.2, 0.7, 0.35)
	_light.light_volumetric_fog_energy = 2.0
	add_child(_light)
	_mist = Fx.plume(26, 2.4, 0.5, 1.5, [[0.0, Color(0.8, 0.92, 1.0, 0.0)], [0.2, Color(0.8, 0.92, 1.0, 0.34)], [1.0, Color(0.8, 0.9, 1.0, 0.0)]], 0.35)
	(_mist.process_material as ParticleProcessMaterial).spread = 60.0
	_mist.position.y = 0.15
	_mist.emitting = false
	add_child(_mist)


func show_at(p: Vector3) -> void:
	if active and position.distance_to(p) < 0.2:
		return
	position = p
	active = true
	visible = true
	_mist.emitting = true


func hide_it() -> void:
	active = false
	visible = false
	if _mist != null:
		_mist.emitting = false


func _process(dt: float) -> void:
	_t += dt
	if active:
		_light.light_energy = 2.6 + 0.9 * sin(_t * 2.6)
