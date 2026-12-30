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

var _cam_yaw: float = 0.0
var _base_y: float = 0.0
var _wall_t: float = 1.0
var _shake: float = 0.0
var _fov_kick: float = 0.0
var _bob_t: float = 0.0
var _fov: float = FOV_THIRD
var _look_active: bool = false
var _sphere: SphereShape3D
var _cine_t: float = -1.0  ## >= 0: Filmkamera auf eine explodierende Bombe
var _cine_at := Vector3.ZERO
var _cine_yaw: float = 0.0
var _cine_r: float = 12.0
var _cine_lift: float = 0.2
var _cine_big := false
var _cine_fly := Vector3.ZERO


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
	cart.blasted.connect(func(_v: Vector3, f: float): _shake = maxf(_shake, 0.6 + 0.6 * f))
	cart.landed.connect(func(s: float): _shake = maxf(_shake, clampf(s / 16.0, 0.0, 0.5)))
	snap()
	_apply_mode_visibility()


## Einem anderen Wagen folgen (Zuschauen im Mehrspieler).
func watch(cart: Cart) -> void:
	target = cart
	_cine_t = -1.0
	mode = Mode.THIRD
	look_yaw = 0.0
	look_pitch = 0.0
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
	target.model.set_flag_visible(false)  # die Fahne ist nur im Menü zu sehen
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


## Filmkamera: probiert Winkel, Höhen und Abstände rund um die Bombe durch und nimmt den Platz mit der
## freiesten Sicht auf den ganzen Feuerball (auch noch am Ende der langsamen Kreisfahrt).
## big = Einzelspieler: weiter weg, danach steigt die Kamera auf und zeigt die ganze Verwüstung.
func cinematic(at: Vector3, big: bool = false) -> void:
	_cine_at = at
	_cine_big = big
	_cine_t = 0.0
	target.rider.set_head_visible(true)
	var space := get_world_3d().direct_space_state
	var me := target.global_position - at
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = _sphere
	probe.collision_mask = 1 | 4
	var best := -INF
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(sin(a), 0.0, cos(a))
		var side := Vector3(d.z, 0.0, -d.x)
		# Sonne im Rücken und den eigenen Wagen im Bild bevorzugen
		var taste := 1.2 * d.dot(EnvKit.sun_dir()) + (1.2 * d.dot(-me.normalized()) if me.length() < 25.0 else 0.0)
		for lift: float in ([0.2, 0.42, 0.75] if not big else [0.22, 0.36, 0.55]):
			for r: float in ([17.0, 13.0, 9.5, 7.0] if not big else [33.0, 28.0, 23.0, 16.0]):
				var score := taste + r * 0.12 - lift * 2.0
				for drift: float in [0.0, 0.2]:
					var cam := _cine_pos(a + drift, r, lift)
					probe.transform = Transform3D(Basis.IDENTITY, cam)
					if not space.intersect_shape(probe, 1).is_empty():
						score -= 20.0
						continue
					if _in_hall(cam) != cam:
						score -= 40.0  # nie von draußen auf das Hallendach schauen
						continue
					for to: Vector3 in [Vector3(0, 0.7, 0), Vector3(0, 3.0, 0), Vector3(0, 5.5, 0), side * 2.6 + Vector3(0, 1.5, 0), side * -2.6 + Vector3(0, 1.5, 0)]:
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam, at + to, 1))
						if hit.is_empty() or (hit.position as Vector3).distance_to(at + to) < 0.8:
							score += 2.0
				if score > best:
					best = score
					_cine_yaw = a
					_cine_r = r
					_cine_lift = lift
	_wall_t = 1.0
	_shake = 0.0
	if big:  # wie weit kann sie nach hinten oben wegfliegen, ohne irgendwo hineinzugeraten?
		var from := _cine_pos(_cine_yaw + 0.1, _cine_r, _cine_lift)
		var top := -INF
		_cine_fly = Vector3.ZERO
		for turn: float in [0.25, 0.7, -0.3, 1.2, -0.8]:
			for up: float in [1.0, 0.6, 1.4]:
				var y := _cine_yaw + turn
				var to := _in_hall(_cine_at + Vector3(sin(y) * _cine_r * 1.45, 1.5 + _cine_r * (_cine_lift + 0.65 * up), cos(y) * _cine_r * 1.45))
				probe.transform = Transform3D(Basis.IDENTITY, from)
				probe.motion = to - from
				var way := (to - from) * maxf(space.cast_motion(probe)[0] - 0.06, 0.0)
				var score := way.length() * 0.08 - absf(turn) * 1.5 - absf(up - 1.0) * 1.5
				for part: float in [0.1, 0.2, 0.35, 0.65, 1.0]:  # unterwegs darf kein Dach die Sicht verdecken
					for h: float in [0.7, 3.5, 7.0]:
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + way * part, at + Vector3(0, h, 0), 1))
						if not hit.is_empty() and (hit.position as Vector3).distance_to(at + Vector3(0, h, 0)) > 6.0:
							score -= 2.0
				if score > top:
					top = score
					_cine_fly = way


## In der Lagerhalle bleibt die Filmkamera zwischen den Wänden und unter den Dachträgern.
func _in_hall(p: Vector3) -> Vector3:
	if Maps.current != Maps.HALL:
		return p
	return p.clamp(Vector3(1.4 - Warehouse.HALF_X, -INF, Warehouse.Z0 + 1.4), Vector3(Warehouse.HALF_X - 1.4, Warehouse.ROOF - 2.9, Warehouse.Z1 - 1.4))


func _cine_pos(yaw: float, r: float, lift: float) -> Vector3:
	return _cine_at + Vector3(sin(yaw) * r, 1.5 + r * lift, cos(yaw) * r)


func cinematic_boom() -> void:
	_shake = 1.5


func shake(s: float) -> void:
	_shake = maxf(_shake, s)


func _update_cinematic(dt: float) -> void:
	_cine_t += dt
	_shake = maxf(_shake - dt * 0.9, 0.0)
	var a := _cine_yaw + minf(0.05 * _cine_t, 0.22)
	var pos := _cine_pos(a, _cine_r * minf(0.86 + 0.05 * _cine_t, 1.0), _cine_lift)
	var amp := _shake * _shake * 0.16
	if _cine_big:
		pos = _in_hall(pos + _cine_fly * smoothstep(1.1, 7.5, _cine_t))
	pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * amp
	var look := _cine_at + Vector3(0, 0.9 + minf(_cine_t, 3.0) * 0.55, 0)
	var b := Basis.looking_at((look - pos).normalized(), Vector3.UP) * Basis(Vector3.BACK, randf_range(-1, 1) * amp * 0.25)
	camera.fov = lerpf(46.0, 62.0, smoothstep(0.3, 1.2, _cine_t))
	global_transform = Transform3D(b, pos)
	camera.transform = Transform3D.IDENTITY


func _process(dt: float) -> void:
	if target == null:
		return
	if _cine_t >= 0.0:
		_update_cinematic(dt)
		return
	_update(dt, false)


func _update(dt: float, instant: bool) -> void:
	# Rechter Stick
	var sx := Input.get_joy_axis(Pads.device, JOY_AXIS_RIGHT_X)
	var sy := Input.get_joy_axis(Pads.device, JOY_AXIS_RIGHT_Y)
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
	var eye := head_xf * Vector3(0.0, 0.03, -0.05)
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
