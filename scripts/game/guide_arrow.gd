class_name GuideArrow
extends Node3D
## Lichtprojektor am Wagen: wirft mit geladener Bombe einen Pfeil auf den Boden, der zur Zielstation zeigt.
## Ohne Bombe bleibt er aus – welche zuerst dran ist, muss man an den Zündern selbst ablesen.

var game: DeliveryGame
var cart: Cart

var _decal: Decal
var _t: float = 0.0
var _show: float = 0.0


func _init() -> void:
	top_level = true
	_decal = Decal.new()
	_decal.size = Vector3(1.5, 1.6, 2.1)
	_decal.texture_albedo = load("res://assets/t/yard/arrow.png")
	_decal.texture_emission = load("res://assets/t/yard/arrow.png")
	_decal.albedo_mix = 0.0
	_decal.cull_mask = 16
	_decal.upper_fade = 0.05
	_decal.lower_fade = 0.05
	add_child(_decal)


func _process(delta: float) -> void:
	if game == null or cart == null:
		return
	_t += delta
	var target := game.get_target()
	var on := not target.is_empty() and game.state == DeliveryGame.State.RUNNING
	_show = move_toward(_show, 1.0 if on else 0.0, delta * 6.0)
	visible = _show > 0.01
	if not on:
		_decal.emission_energy = 3.0 * _show
		return
	var c: Color = target["color"]
	_decal.modulate = c.lightened(0.1)
	var xf := cart.get_global_transform_interpolated()
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var base := Vector3(xf.origin.x, 0.0, xf.origin.z) + f * 2.9
	var to: Vector3 = (target["pos"] as Vector3) - base
	to.y = 0.0
	if to.length() < 0.1:
		visible = false
		return
	global_position = Vector3(base.x, Maps.floor_at(base.x, xf.origin.y, base.z), base.z)
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 14.0))
	_decal.emission_energy = _show * (3.2 + 0.9 * sin(_t * 5.0))
