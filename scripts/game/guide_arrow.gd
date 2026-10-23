class_name GuideArrow
extends Node3D
## Flacher Pfeil auf dem Boden kurz vor dem Wagen: zeigt zum nächsten Paket bzw. zur passenden Station.
## Dunkler Rand, leicht pulsierend. Farbe = Ziel (Spielerfarbe, Gold bei Express, Stationsfarbe bei Lieferung).

var game: DeliveryGame
var cart: Cart

var _arrow: MeshInstance3D
var _mat: StandardMaterial3D
var _t: float = 0.0


func _init() -> void:
	top_level = true
	_arrow = MeshInstance3D.new()
	var rim := MeshBuilder.new()
	var fill := MeshBuilder.new()
	_shape(rim, 1.0, 0.0)
	_shape(fill, 0.74, 0.004)
	var mesh := ArrayMesh.new()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.025, 0.03, 0.85)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim.commit(mesh, dark)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill.commit(mesh, _mat)
	_arrow.mesh = mesh
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)


## Pfeilumriss (Spitze zeigt nach -Z), s = Skalierung des Umrisses, y = Höhe.
func _shape(mb: MeshBuilder, s: float, y: float) -> void:
	var tip := Vector3(0.0, y, -0.62 * s)
	var hl := Vector3(-0.36 * s, y, -0.02 * s)
	var hr := Vector3(0.36 * s, y, -0.02 * s)
	mb.add_tri(tip, hr, hl, Vector3.UP)
	var sl := Vector3(-0.13 * s, y, -0.02 * s)
	var sr := Vector3(0.13 * s, y, -0.02 * s)
	var bl := Vector3(-0.13 * s, y, 0.5 * s)
	var br := Vector3(0.13 * s, y, 0.5 * s)
	mb.add_quad(sl, sr, br, bl, Vector3.UP)


func _process(delta: float) -> void:
	if game == null or cart == null:
		return
	_t += delta
	var target := game.get_target()
	if target.is_empty() or game.state != DeliveryGame.State.RUNNING:
		visible = false
		return
	visible = true
	var c: Color = target["color"]
	_mat.albedo_color = Color(c.r, c.g, c.b, 0.9)
	var xf := cart.get_global_transform_interpolated()
	var base := Vector3(xf.origin.x, 0.05, xf.origin.z)
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var to: Vector3 = (target["pos"] as Vector3) - base
	to.y = 0.0
	if to.length() < 0.1:
		visible = false
		return
	var yaw := atan2(-to.x, -to.z)
	global_position = base + f * 2.5
	rotation = Vector3(0.0, yaw, 0.0)
	var pulse := 1.0 + 0.07 * sin(_t * 5.0)
	scale = Vector3(pulse, 1.0, pulse)
