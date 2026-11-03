class_name RemoteCart
extends AnimatableBody3D
## Fremder Wagen (Mitspieler oder, bei Mitspielern, Computergegner): kinematischer Proxy, der weich zur
## gemeldeten Position geführt wird. Räder, Figur und Neigung animieren mit. Andere Wagen können
## dagegen fahren (Kollision), die Physik des Fremden läuft aber bei ihm selbst.

var model: CartModel
var rider: Rider
var visual: Node3D
var tag: Label3D

var target_pos: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var vel: Vector3 = Vector3.ZERO
var steer: float = 0.0
var lean_target: float = 0.0
var grounded: bool = true

var _age: float = 0.0
var _got: bool = false
var _lean: float = 0.0
var _spin: float = 0.0
var _yaw: float = 0.0


func _init() -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.72, 0.66, 1.12)
	shape.shape = box
	shape.position = Vector3(0.0, 0.21, -0.10)
	add_child(shape)
	var handle := CollisionShape3D.new()
	var hbox := BoxShape3D.new()
	hbox.size = Vector3(0.7, 0.1, 0.1)
	handle.shape = hbox
	handle.position = Vector3(0.0, 0.665, 0.56)
	add_child(handle)

	visual = Node3D.new()
	visual.position = Vector3(0.0, -Cart.RIDE_H, 0.0)
	add_child(visual)
	model = CartModel.new()
	visual.add_child(model)
	rider = Rider.new()
	rider.position = Vector3(0.0, 0.0, CartModel.STANCE_Z)
	rider.model = model
	visual.add_child(rider)
	EnvKit.add_character_fill(visual)
	model.set_flag_visible(true)


func setup(c: Color, display_name: String) -> void:
	model.set_color(c)
	rider.set_color(c)
	tag = make_tag(display_name, c)
	visual.add_child(tag)


## Namensschild über dem Wagen (auch für Bots auf dem Host).
static func make_tag(display_name: String, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = display_name
	l.font = UiKit.font(true)
	l.font_size = 72
	l.pixel_size = 0.0034
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = c.lightened(0.35)
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.no_depth_test = false
	l.shaded = false
	l.position = Vector3(0.0, 2.55, 0.7)
	return l


func set_tag_text(t: String) -> void:
	if tag != null:
		tag.text = t


func apply_state(a: Array, off: int) -> void:
	if a.size() < off + 10:
		return
	var np := Vector3(float(a[off]), float(a[off + 1]), float(a[off + 2]))
	if not np.is_finite():
		return
	target_pos = np
	target_yaw = float(a[off + 3])
	vel = Vector3(float(a[off + 4]), float(a[off + 5]), float(a[off + 6]))
	steer = clampf(float(a[off + 7]), -1.0, 1.0)
	lean_target = clampf(float(a[off + 8]), -0.5, 0.5)
	grounded = int(a[off + 9]) == 1
	_age = 0.0
	if not _got:
		_got = true
		_yaw = target_yaw
		global_transform = Transform3D(Basis(Vector3.UP, _yaw), target_pos)


func state_fields() -> Array:
	return [target_pos.x, target_pos.y, target_pos.z, target_yaw, vel.x, vel.y, vel.z, steer, lean_target,
		1 if grounded else 0]


func _physics_process(dt: float) -> void:
	if not _got:
		return
	_age += dt
	var pred := target_pos + vel * minf(_age, 0.3)
	var k := 1.0 - exp(-dt * 14.0)
	var np := global_position.lerp(pred, k)
	_yaw = lerp_angle(_yaw, target_yaw, k)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), np)

	_lean = lerpf(_lean, lean_target, 1.0 - exp(-dt * 10.0))
	visual.rotation = Vector3(0.0, 0.0, _lean)
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var v_f := vel.dot(fwd)
	_spin -= v_f * dt / Cart.WHEEL_R
	for i in 4:
		model.wheel_roots[i].position.y = Cart.RIDE_H - (0.22 if grounded else Cart.SPRING_LEN)
		model.wheel_spins[i].rotation.x = fposmod(_spin, TAU)
		if i < 2:
			model.wheel_swivels[i].rotation.y = lerpf(model.wheel_swivels[i].rotation.y, -steer * 0.35, 1.0 - exp(-dt * 10.0))
	rider.update_pose(dt, v_f, grounded, steer, false)


## Startposition setzen (vor dem ersten Netzwerkzustand).
func place(pos: Vector3, yaw: float) -> void:
	target_pos = pos
	target_yaw = yaw
	_yaw = yaw
	_got = true
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
