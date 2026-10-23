class_name CameraRig
extends Node3D
## Kamera für den eigenen Wagen.
##  THIRD: über der Schulter (hinter/über dem Wagen, seitlich versetzt), Wandvermeidung per Kugel-Cast.
##  FIRST: Ego aus den Augen der Figur, Kopf unsichtbar, Kopfwippen, Rappeln, Kurven-Lehnen.
## Umsehen mit gedrückter Maustaste bzw. rechtem Stick; schwenkt nach dem Loslassen zurück.

enum Mode { THIRD, FIRST }

const THIRD_DIST := 3.9
const THIRD_HEIGHT := 3.2
const THIRD_SIDE := 1.2
const FOV_THIRD := 66.0
const FOV_FIRST := 76.0
const SMOOTH_TIME := 0.11

var target: Cart
var camera: Camera3D
var mode: int = Mode.THIRD
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var own_cart: bool = true

var _cam_yaw: float = 0.0
var _base_y: float = 0.0
var _wall_t: float = 1.0
var _shake: float = 0.0
var _fov_kick: float = 0.0
var _bob_t: float = 0.0
var _fov: float = FOV_THIRD
var _look_active: bool = false
var _sphere: SphereShape3D


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = 0.05
	camera.far = 400.0
	camera.fov = FOV_THIRD
	add_child(camera)
	_sphere = SphereShape3D.new()
	_sphere.radius = 0.35


func bind(cart: Cart) -> void:
	target = cart
	cart.impact.connect(_on_impact)
	cart.boosted.connect(func(): _fov_kick = 10.0)
	cart.landed.connect(func(s: float): _shake = maxf(_shake, clampf(s / 16.0, 0.0, 0.5)))
	snap()
	_apply_mode_visibility()


func make_current() -> void:
	camera.current = true


func toggle_mode() -> void:
	mode = Mode.FIRST if mode == Mode.THIRD else Mode.THIRD
	_apply_mode_visibility()


func set_mode(m: int) -> void:
	mode = m
	_apply_mode_visibility()


func _apply_mode_visibility() -> void:
	if target == null:
		return
	target.rider.set_head_visible(mode == Mode.THIRD)
	# Eigene Fahne bleibt für die eigene Kamera unsichtbar, fremde Wagen erkennt man an ihr
	target.model.set_flag_visible(not own_cart)
	_fov = FOV_FIRST if mode == Mode.FIRST else FOV_THIRD


func snap() -> void:
	if target == null:
		return
	var xf := target.get_global_transform_interpolated()
	var f := -xf.basis.z
	_cam_yaw = atan2(-f.x, -f.z)
	_base_y = xf.origin.y - Cart.RIDE_H
	_wall_t = 1.0
	_update(1.0 / 60.0, true)


func _on_impact(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength / 12.0, 0.25, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_look_active = mb.pressed
			if not App.test_mode:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mb.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _look_active:
		var mm := event as InputEventMouseMotion
		look_yaw = clampf(look_yaw - mm.relative.x * 0.004, -PI, PI)
		look_pitch = clampf(look_pitch - mm.relative.y * 0.003, -0.6, 0.7)
	elif event.is_action_pressed("cam_toggle"):
		toggle_mode()


func _process(dt: float) -> void:
	if target == null:
		return
	_update(dt, false)


func _update(dt: float, instant: bool) -> void:
	# Rechter Stick
	var sx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var sy := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(sx) > 0.2 or absf(sy) > 0.2:
		look_yaw = clampf(look_yaw - sx * 2.4 * dt, -PI, PI)
		look_pitch = clampf(look_pitch - sy * 1.6 * dt, -0.6, 0.7)
		_look_active = true
	elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look_active = false
	if not _look_active:
		var back := 1.0 - exp(-4.0 * dt)
		look_yaw = lerpf(look_yaw, 0.0, back)
		look_pitch = lerpf(look_pitch, 0.0, back)

	var ratio := clampf(target.speed_ratio(), 0.0, 1.0)
	_shake = maxf(_shake - dt * 3.2, 0.0)
	_fov_kick = maxf(_fov_kick - dt * 28.0, 0.0)
	var fov_goal := (FOV_FIRST if mode == Mode.FIRST else FOV_THIRD) + 9.0 * ratio + _fov_kick
	_fov = fov_goal if instant else lerpf(_fov, fov_goal, 1.0 - exp(-8.0 * dt))
	camera.fov = _fov

	if mode == Mode.THIRD:
		_update_third(dt, instant, ratio)
	else:
		_update_first(dt, ratio)


func _update_third(dt: float, instant: bool, ratio: float) -> void:
	var xf := target.get_global_transform_interpolated()
	var f := -xf.basis.z
	var yaw_goal := atan2(-f.x, -f.z)
	_cam_yaw = yaw_goal if instant else lerp_angle(_cam_yaw, yaw_goal, 1.0 - exp(-dt / (SMOOTH_TIME * 1.5)))
	var base_goal := xf.origin.y - Cart.RIDE_H
	_base_y = base_goal if instant else lerpf(_base_y, base_goal, 1.0 - exp(-dt / 0.16))
	var base := Vector3(xf.origin.x, _base_y, xf.origin.z)

	var heading := Basis(Vector3.UP, _cam_yaw + look_yaw)
	var pitch_basis := Basis(Vector3.RIGHT, look_pitch)
	var offset := heading * (pitch_basis * Vector3(THIRD_SIDE, 0.0, THIRD_DIST) + Vector3(0.0, THIRD_HEIGHT, 0.0))
	var pivot := base + Vector3(0.0, 1.3, 0.0)
	var desired := base + offset

	# Wandvermeidung: Kugel-Cast vom Wagen zur Wunschposition
	var motion := desired - pivot
	var want_t := 1.0
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _sphere
	params.transform = Transform3D(Basis.IDENTITY, pivot)
	params.motion = motion
	params.collision_mask = 1 | 4
	params.exclude = [target.get_rid()]
	var res := space.cast_motion(params)
	if res.size() >= 2:
		want_t = clampf(res[0], 0.12, 1.0)
	_wall_t = want_t if (want_t < _wall_t or instant) else lerpf(_wall_t, want_t, 1.0 - exp(-4.0 * dt))
	var cam_pos := pivot + motion * _wall_t

	# Blick leicht vor den Wagen
	var look_at_pt := base + heading * Vector3(0.0, 0.85, -3.4)
	var cb := Basis.looking_at((look_at_pt - cam_pos).normalized(), Vector3.UP)
	cb = cb * Basis(Vector3.BACK, -target.lean * 0.22)

	# Wackeln: Aufprall + leises Rappeln bei hohem Tempo
	var amp := _shake * _shake * 0.14 + ratio * ratio * 0.004
	cam_pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * amp
	cb = cb * Basis(Vector3.RIGHT, randf_range(-1, 1) * amp * 0.12) * Basis(Vector3.UP, randf_range(-1, 1) * amp * 0.12)
	global_transform = Transform3D(cb, cam_pos)
	camera.transform = Transform3D.IDENTITY


func _update_first(dt: float, ratio: float) -> void:
	var rider := target.rider
	var head_xf := rider.head.get_global_transform_interpolated()
	var vis_xf := target.visual.get_global_transform_interpolated()
	var eye := head_xf * Vector3(0.0, 0.025, -0.075)
	_bob_t += dt * (3.0 + 7.0 * ratio) * (1.0 if absf(target.forward_speed) > 0.3 else 0.0)
	var move := clampf(absf(target.forward_speed) / 3.0, 0.0, 1.0)
	var bob := Vector3(sin(_bob_t * 0.5) * 0.012, absf(sin(_bob_t)) * 0.02, 0.0) * move
	var rattle := ratio * ratio * 0.006
	bob += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * (rattle + _shake * _shake * 0.05)

	# Blick geneigt: 36° im Stand, 21° bei Tempo
	var down := deg_to_rad(lerpf(36.0, 21.0, ratio))
	var b := vis_xf.basis * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, -down + look_pitch)
	# Kurven-Lehnen: Kamera rollt mit dem Wagen (das sitzt schon in vis_xf), dazu etwas Zusatz
	b = b * Basis(Vector3.BACK, -target.lean * 0.35)
	global_transform = Transform3D(b.orthonormalized(), eye + vis_xf.basis * bob)
	camera.transform = Transform3D.IDENTITY
