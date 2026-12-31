class_name RemoteCart
extends Cart
## Wagen eines Mitspielers: sieht aus und bewegt sich wie der eigene (gleiche Räder, Figur, Kurvenlage, Staub), fährt aber nicht
## selbst, sondern folgt weich den gemeldeten Positionen. Man kann dagegen fahren.

const GROUNDED := 1
const BRAKING := 2
const SLIDING := 4
const BOOSTING := 8
const TURBO := 16
const OILED := 32

var player: int = 0
var tag: Label3D

var _p := Vector3.ZERO
var _q := Quaternion.IDENTITY
var _v := Vector3.ZERO
var _w: float = 0.0
var _flags: int = GROUNDED
var _age: float = 0.0
var _vy: float = 0.0
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	use_player_input = false
	super()
	remove_from_group("carts")
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	model.set_flag_visible(false)
	_p = global_position
	_q = global_basis.get_rotation_quaternion()
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Synth.get_sound("roll")
	_hum.unit_size = 5.0
	_hum.max_distance = 45.0
	_hum.volume_db = -80.0
	add_child(_hum)
	_hum.play()


## Namensschild über dem Kopf.
func set_tag(text: String, c: Color) -> void:
	tag = Label3D.new()
	tag.text = text
	tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tag.font = UiKit.font(true)
	tag.font_size = 72
	tag.pixel_size = 0.0025
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = c.lightened(0.45)
	tag.outline_size = 16
	tag.outline_modulate = Color(0, 0, 0, 0.85)
	tag.shaded = false
	tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	tag.position = Vector3(0.0, 2.2 - RIDE_H, 0.75)
	add_child(tag)


## Zustand des eigenen Wagens zum Verschicken.
static func pack(c: Cart) -> PackedFloat32Array:
	var p := c.global_position
	var q := c.global_basis.get_rotation_quaternion()
	var v := c.linear_velocity
	var f := (GROUNDED if c.grounded_count >= 2 else 0) | (BRAKING if c.is_braking else 0) | (SLIDING if c.sliding else 0) | (BOOSTING if c.boost_left > 0.0 else 0) | (TURBO if c.turbo_t > 0.0 else 0) | (OILED if c.oil_t > 0.0 else 0)
	return PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, c.steer_smooth, c.yaw_rate, c.throttle, float(f)])


func apply(s: PackedFloat32Array) -> void:
	_p = Vector3(s[0], s[1], s[2])
	var q := Quaternion(s[3], s[4], s[5], s[6])
	if q.length() > 0.5:
		_q = q.normalized()
	_v = Vector3(s[7], s[8], s[9])
	steer_smooth = clampf(s[10], -1.0, 1.0)
	_w = clampf(s[11], -8.0, 8.0)
	throttle = clampf(s[12], -1.0, 1.0)
	_flags = int(s[13])
	_age = 0.0


func _physics_process(dt: float) -> void:
	_age += dt
	# ein Stück vorausrechnen, damit er dort steht, wo er beim anderen jetzt wirklich ist
	var ahead := minf(_age + 0.04, 0.35)
	var q := Quaternion(Vector3.UP, _w * ahead) * _q
	var p := _p + _v * ahead
	var here := global_position
	if here.distance_to(p) > 6.0:  # zurückgesetzt oder lange nichts gehört
		global_transform = Transform3D(Basis(q), p)
		reset_physics_interpolation()
	else:
		var k := 1.0 - exp(-dt * 11.0)  # mitfahren und den Rest weich ausgleichen
		global_transform = Transform3D(Basis(global_basis.get_rotation_quaternion().slerp(q, k)), (here + _v * dt).lerp(p, k))
	forward_speed = _v.dot(-global_basis.z)
	side_speed = _v.dot(global_basis.x)
	yaw_rate = _w
	var ground := (_flags & GROUNDED) != 0
	if ground and grounded_count == 0 and _vy < -2.5:
		landed.emit(-_vy)
	elif not ground and grounded_count > 0 and _v.y > 2.5:
		jumped.emit()
	_vy = _v.y
	grounded_count = 4 if ground else 0
	air_time = 0.0 if ground else air_time + dt
	is_braking = (_flags & BRAKING) != 0
	slick = 1.0 - smoothstep(0.06, 0.30, Maps.grip_at(global_position.x, global_position.z)) if ground else 0.0
	if (_flags & OILED) != 0 and ground:
		slick = 1.0
	sliding = (_flags & SLIDING) != 0
	turbo_t = 0.5 if (_flags & TURBO) != 0 else 0.0
	iced_t = maxf(iced_t - dt, 0.0)
	boost_left = 0.5 if (_flags & BOOSTING) != 0 else 0.0
	var l := RIDE_H - WHEEL_R if ground else SPRING_LEN
	_target_len = [l, l, l, l]
	var loud := smoothstep(0.5, 14.0, absf(forward_speed)) if ground else 0.0
	_hum.volume_db = linear_to_db(maxf(Settings.vol_cart, 0.0001)) - 26.0 + 20.0 * loud if loud > 0.02 else -80.0
	_hum.pitch_scale = 0.7 + 0.9 * smoothstep(0.0, 21.0, absf(forward_speed))


## Explosionen und Schub rechnet der Mitspieler selbst.
func blast(_v2: Vector3, _f: float) -> void:
	pass


func boost(_strength: float = 3.5) -> void:
	pass


func ice(sec: float) -> void:
	iced_t = sec  # nur der Eisblock, stehen bleibt er durch seine eigenen Meldungen


func oil(_sec: float) -> void:
	pass


func teleport(pos: Vector3, yaw: float) -> void:
	super(pos, yaw)
	_p = global_position
	_q = global_basis.get_rotation_quaternion()
	_v = Vector3.ZERO


## Ausgeschieden: verschwindet.
func vanish() -> void:
	collision_layer = 0
	collision_mask = 0
	queue_free()
