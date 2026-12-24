extends MeshInstance3D
## Streifenvorhang: die Streifen in der Nähe des Wagens werden in Fahrtrichtung aufgedrückt und schwingen aus.

var _push := 0.0
var _vel := 0.0
var _x := 0.0
var _swing := 0.0
var _cart: Node3D


func _process(dt: float) -> void:
	if not is_instance_valid(_cart):
		_cart = get_tree().get_first_node_in_group("carts") as Node3D
		if _cart == null:
			return
	var p := to_local(_cart.global_position)
	var near := absf(p.z) < 1.7 and absf(p.x) < 3.4 and p.y < 3.0
	var want := 0.0
	if near:
		_x = p.x
		var v: Vector3 = global_basis.inverse() * (_cart as RigidBody3D).linear_velocity
		var side := signf(v.z) if absf(v.z) > 0.3 else signf(_push)
		want = side * clampf(1.7 - absf(p.z), 0.0, 1.2)
		_swing = minf(_swing + absf(v.z) * dt * 0.4, 1.0)
	_vel += (want - _push) * 90.0 * dt - _vel * 6.0 * dt
	_push += _vel * dt
	_swing = move_toward(_swing, 0.0, dt * 0.25)
	var m := mesh.surface_get_material(0) as ShaderMaterial
	m.set_shader_parameter("push", _push)
	m.set_shader_parameter("push_x", _x)
	m.set_shader_parameter("swing", _swing)
