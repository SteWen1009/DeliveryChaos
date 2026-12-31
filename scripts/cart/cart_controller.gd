class_name Cart
extends RigidBody3D
## Der Wagen des Spielers (Einkaufswagen, Hubwagen ... siehe Carts) mit Eigenbau-Fahrwerk (kein VehicleBody3D):
##  - vier Raycast-Federbeine (Feder + Dämpfer + Anschlagpuffer) halten das Chassis schwebend,
##  - Collider-Reibung = 0, Seitenführung und Rollwiderstand kommen aus eigenem Code,
##  - Lenken auch im Stand (Drehung auf der Stelle), Driften bei hohem Tempo und vollem Einschlag,
##  - Springen, Boost, Zurücksetzen, Aufprall-Ereignis (für Paketverlust / Kamerawackeln),
##  - Kurvenneigung nur optisch: der ganze sichtbare Wagen samt Figur kippt um den Boden-Drehpunkt.
## Vorwärts = -Z. Der Ursprung des Körpers liegt in Ruhe RIDE_H über dem Boden.

signal impact(strength: float)
signal jumped
signal landed(strength: float)
signal boosted
signal blasted(v: Vector3, strength: float)

const WHEEL_R := 0.10
const RIDE_H := 0.32  ## Höhe des Körper-Ursprungs über dem Boden in Ruhe
const SPRING_LEN := 0.31  ## ausgefederter Weg Montagepunkt -> Radmitte
const RAY_LEN := SPRING_LEN + WHEEL_R
const BUMP_START := 0.20  ## ab dieser Einfederung steigt die Federrate stark an (Puffer)
const COM := Vector3(0.0, -0.07, -0.04)
const MOUNTS: Array[Vector3] = [
	Vector3(-0.25, 0.0, -0.50), Vector3(0.25, 0.0, -0.50),
	Vector3(-0.25, 0.0, 0.42), Vector3(0.25, 0.0, 0.42),
]
const GROUND_MASK := 1

# --- Fahrwerte (Vorbild: funktionierende Werte der Unity-Version) ---
var max_speed: float = 21.0  ## m/s, ca. 75 km/h
var max_reverse: float = 5.55  ## m/s, ca. 20 km/h
var engine_force: float = 260.0  ## Spitzenkraft in N
var launch_floor: float = 0.4  ## Anteil der Kraft im Stand: träge am Anfang, dann kräftig
var brake_decel: float = 14.0
var coast_decel: float = 1.7
var jump_height: float = 1.98
var grav_scale: float = 1.35
var lat_grip: float = 15.0  ## 1/s: wie schnell Seitenrutschen weggedämpft wird
var lat_max_accel: float = 13.5  ## m/s²: Haftgrenze, darüber rutscht der Wagen
var yaw_accel: float = 16.0
var lean_max: float = deg_to_rad(20.0)
var boost_duration: float = 0.9
var turn: float = 1.0  ## Wendigkeit
var hold: float = 9.0  ## Aufprall (m/s), ab dem die Bombe herausfällt

# Eingabe (vom Spieler, Bot oder Test gesetzt)
var throttle: float = 0.0
var steer: float = 0.0
var want_jump: bool = false
var want_reset: bool = false
var use_player_input: bool = true
var input_locked: bool = false

# Zustand zum Auslesen
var grounded_count: int = 0
var forward_speed: float = 0.0
var side_speed: float = 0.0
var yaw_rate: float = 0.0
var steer_smooth: float = 0.0
var sliding: bool = false
var air_time: float = 0.0
var boost_left: float = 0.0
var knocked: float = 0.0  ## Restzeit, in der der Wagen nach einer Explosion hilflos durch die Luft wirbelt
var lean: float = 0.0
var is_braking: bool = false
var slick: float = 0.0  ## 1 = blankes Eis unter den Rädern
var turbo_t: float = 0.0  ## Restzeit des Turbos (Extra)
var iced_t: float = 0.0  ## Restzeit im Eisblock (Gemeinheit im Mehrspieler)
var oil_t: float = 0.0  ## Restzeit auf der Ölspur

var kind: int = 0  ## Art des Wagens (Carts.LIST), vor dem Einfügen in den Baum setzen
var woman: bool = false  ## Figur und Kopfbedeckung, ebenfalls vor dem Einfügen setzen
var hat: int = 0
var skin: int = SkinTone.DEFAULT
var model: Vehicle
var rider: Rider
var visual: Node3D  ## Wagen mit Kurvenlage und Federn
var rider_root: Node3D  ## Standplatz der Figur
var fx: CartFx
var gear: CartGear  ## Schild, Turboflammen, Magnetfeld, Eisblock

var _spring_k: float
var _bump_k: float = 26000.0
var _damp_comp: float = 95.0
var _damp_reb: float = 140.0
var _wheel_len: Array[float] = [SPRING_LEN, SPRING_LEN, SPRING_LEN, SPRING_LEN]
var _thr_smooth: float = 0.0
var _lean_vel: float = 0.0
var _pitch: float = 0.0
var _pitch_vel: float = 0.0
var _prev_hvel: Vector3 = Vector3.ZERO
var _expected_dv: Vector3 = Vector3.ZERO
var _prev_vf: float = 0.0
var _long_acc: float = 0.0
var _jump_cd: float = 0.0
var _coyote: float = 0.0
var _slide_t: float = 0.0
var _jump_held: bool = false
var _prev_grounded: bool = true
var _prev_vy: float = 0.0
var _color: Color = Color(0.14, 0.4, 0.9)
var _target_len: Array[float] = [RIDE_H - WHEEL_R, RIDE_H - WHEEL_R, RIDE_H - WHEEL_R, RIDE_H - WHEEL_R]
var _vt: float = 0.0
var _heave: float = 0.0
var _heave_vel: float = 0.0
var _trail: float = 0.0
var _slab: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]


func _ready() -> void:
	_apply_kind()
	mass = 25.0
	gravity_scale = grav_scale
	can_sleep = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	continuous_cd = true
	linear_damp = 0.0
	angular_damp = 0.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = COM
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0  # wichtig: sonst blockiert die Physik das Lenken
	pm.bounce = 0.0
	physics_material_override = pm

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

	# Federrate so wählen, dass der Wagen in Ruhe genau auf RIDE_H steht
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * grav_scale
	_spring_k = (mass * g * 0.25) / (RAY_LEN - RIDE_H)

	visual = Node3D.new()
	visual.name = "Visual"
	visual.position = Vector3(0.0, -RIDE_H, 0.0)
	visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(visual)
	model = Carts.make(kind)
	visual.add_child(model)
	rider = Rider.new(woman)
	rider.set_skin(skin)
	rider.set_hat(hat)
	rider.position = Vector3(0.0, 0.0, Vehicle.STANCE_Z)
	rider.model = model
	rider_root = Node3D.new()
	rider_root.name = "RiderRoot"
	rider_root.position = Vector3(0.0, -RIDE_H, 0.0)
	rider_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rider_root)
	rider_root.add_child(rider)
	fx = CartFx.new()
	fx.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(fx)
	gear = CartGear.new(self)
	gear.position = Vector3(0.0, -RIDE_H, 0.0)
	gear.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(gear)
	var shade := ContactShadow.new()
	add_child(shade)
	shade.setup(self)
	add_to_group("carts")
	EnvKit.add_character_fill(visual)
	landed.connect(rider.on_landed)
	jumped.connect(rider.on_jump)
	impact.connect(rider.on_impact)
	landed.connect(_on_landed)
	impact.connect(_on_impact)
	set_color(_color)


## Fahrwerte des gewählten Wagens übernehmen.
func _apply_kind() -> void:
	var c: Dictionary = Carts.LIST[kind]
	max_speed = c["speed"]
	engine_force = c["force"]
	lat_max_accel = c["grip"]
	turn = c["turn"]
	jump_height = c["jump"]
	lean_max = deg_to_rad(c["lean"])
	brake_decel = c["brake"]
	hold = c["hold"]


func set_color(c: Color) -> void:
	_color = c
	if model != null:
		model.set_color(c)
	if rider != null:
		rider.set_color(c)


## Spielerfarbe als Index (PlayerColors).
func set_color_index(i: int) -> void:
	set_color(PlayerColors.color(i))


func _on_landed(strength: float) -> void:
	_heave_vel -= clampf(strength * 0.10, 0.15, 0.9)
	_pitch_vel -= clampf(strength * 0.09, 0.1, 0.8)
	model.jolt(strength)
	fx.land(strength)


func _on_impact(strength: float) -> void:
	_pitch_vel -= clampf(strength * 0.12, 0.2, 1.3)
	_lean_vel += randf_range(-1.0, 1.0) * clampf(strength * 0.12, 0.2, 1.2)
	model.jolt(strength)
	fx.crash(strength)


func get_forward() -> Vector3:
	return -global_transform.basis.z


func speed_ratio() -> float:
	return clampf(absf(forward_speed) / max_speed, 0.0, 1.5)


## Schub in Fahrtrichtung (Boost-Feld).
func boost(strength: float = 3.5) -> void:
	var fwd := get_forward()
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	linear_velocity += fwd * strength
	_prev_hvel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)  # kein Aufprall melden
	boost_left = boost_duration
	boosted.emit()


## Turbo gezündet: kräftiger Schub, danach einige Sekunden deutlich schneller.
func ignite(sec: float) -> void:
	turbo_t = sec
	boost(5.0)


## In Eis gepackt: Der Wagen bleibt stehen und nimmt keine Eingaben an.
func ice(sec: float) -> void:
	iced_t = sec
	turbo_t = 0.0


## Auf Öl geraten: keine Haftung mehr, und der Wagen dreht sich.
func oil(sec: float) -> void:
	oil_t = sec
	angular_velocity.y += 6.5 if yaw_rate >= 0.0 else -6.5


## Von einer Explosion getroffen: Wagen wird weggeschleudert und überschlägt sich, solange knocked > 0.
func blast(v: Vector3, f: float) -> void:
	linear_velocity += v
	_prev_hvel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if f > 0.25:
		knocked = 6.0
		physics_material_override.friction = 0.6
		physics_material_override.bounce = 0.25
		var ax := v.cross(Vector3.UP).normalized()
		angular_velocity = -ax * (5.0 + 7.0 * f) + Vector3(randf_range(-2, 2), randf_range(-3, 3), randf_range(-2, 2))
	blasted.emit(v, f)


func teleport(pos: Vector3, yaw: float) -> void:
	knocked = 0.0
	if physics_material_override != null:
		physics_material_override.friction = 0.0
		physics_material_override.bounce = 0.0
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, RIDE_H, 0.0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_hvel = Vector3.ZERO
	_lean_vel = 0.0
	lean = 0.0
	_prev_vf = 0.0
	_heave = 0.0
	reset_physics_interpolation()


func debug_state() -> Dictionary:
	return {
		"speed": linear_velocity.length(), "vf": forward_speed, "vr": side_speed,
		"yaw": yaw_rate, "lean_deg": rad_to_deg(lean), "grounded": grounded_count,
		"y": global_position.y, "slide": sliding,
	}


func _gather_input() -> void:
	if not use_player_input:
		return
	if input_locked:
		throttle = 0.0
		steer = 0.0
		want_jump = false
		return
	throttle = Input.get_action_strength("cart_forward") - Input.get_action_strength("cart_back")
	steer = Input.get_axis("cart_left", "cart_right")
	want_jump = Input.is_action_pressed("cart_jump")
	if Input.is_action_just_pressed("cart_reset"):
		want_reset = true


func _yaw_rate_for(speed: float) -> float:
	# Lenkeinschlag wird mit Tempo begrenzt: im Stand dreht sich der Wagen auf der Stelle.
	var pts: Array[Vector2] = [Vector2(0.0, 2.6), Vector2(4.0, 2.3), Vector2(9.0, 1.55),
		Vector2(14.0, 1.1), Vector2(21.0, 0.86), Vector2(32.0, 0.7)]
	for i in pts.size() - 1:
		if speed <= pts[i + 1].x:
			var t := (speed - pts[i].x) / (pts[i + 1].x - pts[i].x)
			return lerpf(pts[i].y, pts[i + 1].y, t)
	return pts[pts.size() - 1].y


func _physics_process(dt: float) -> void:
	if knocked > 0.0:
		knocked -= dt
		grounded_count = 0
		forward_speed = linear_velocity.dot(get_forward())
		_prev_hvel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		_expected_dv = Vector3.ZERO
		if knocked <= 0.0:
			var fk := get_forward()
			var gp := global_position
			teleport(Vector3(gp.x, maxf(gp.y - RIDE_H, Maps.floor_at(gp.x, gp.y, gp.z)) + 0.3, gp.z), atan2(-fk.x, -fk.z))
		return
	_gather_input()
	turbo_t = maxf(turbo_t - dt, 0.0)
	oil_t = maxf(oil_t - dt, 0.0)
	if iced_t > 0.0:
		iced_t = maxf(iced_t - dt, 0.0)
		throttle = 0.0
		steer = 0.0
		want_jump = false
		want_reset = false
		var stop := exp(-dt * 5.0)
		linear_velocity = Vector3(linear_velocity.x * stop, linear_velocity.y, linear_velocity.z * stop)
		_prev_hvel = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		_expected_dv = Vector3.ZERO
	if Maps.current >= Maps.MINE:  # durch das Gelände gerutscht? Dann zurück nach oben
		var low := Maps.height_at(global_position.x, global_position.z)
		if global_position.y < low - 1.0:
			var fl := get_forward()
			teleport(Vector3(global_position.x, low + 0.3, global_position.z), atan2(-fl.x, -fl.z))
	if want_reset:
		want_reset = false
		var f := get_forward()
		teleport(global_position - Vector3(0.0, RIDE_H, 0.0) + Vector3(0.0, 0.9, 0.0), atan2(-f.x, -f.z))

	var xf := global_transform
	var up := xf.basis.y
	var com_w: Vector3 = xf * center_of_mass
	var vel := linear_velocity
	var angv := angular_velocity
	var space := get_world_3d().direct_space_state

	# --- Stoßerkennung: Geschwindigkeitsverlust, den die eigenen Kräfte nicht erklären ---
	var cur_h := Vector3(vel.x, 0.0, vel.z)
	var residual := (cur_h - _prev_hvel - _expected_dv).length()
	if residual > 2.2 and _prev_hvel.length() > 2.5:
		impact.emit(residual)

	# --- Federbeine ---
	var total_force := Vector3.ZERO
	var total_torque := Vector3.ZERO
	var n_sum := Vector3.ZERO
	var grounded := 0
	var target_len: Array[float] = [SPRING_LEN, SPRING_LEN, SPRING_LEN, SPRING_LEN]
	for i in 4:
		var mount_w := xf * MOUNTS[i]
		var q := PhysicsRayQueryParameters3D.create(mount_w, mount_w - up * RAY_LEN, GROUND_MASK, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var dist := mount_w.distance_to(hit.position as Vector3)
		var comp := RAY_LEN - dist
		var arm := mount_w - com_w
		var v_up := (vel + angv.cross(arm)).dot(up)
		var f_spring := _spring_k * comp
		if comp > BUMP_START:
			f_spring += _bump_k * (comp - BUMP_START)
		var f_damp := -v_up * (_damp_comp if v_up < 0.0 else _damp_reb)
		var f := up * maxf(f_spring + f_damp, 0.0)
		total_force += f
		total_torque += arm.cross(f)
		n_sum += hit.normal as Vector3
		grounded += 1
		target_len[i] = dist - WHEEL_R
	grounded_count = grounded
	var ground_n := (n_sum / float(grounded)).normalized() if grounded > 0 else Vector3.UP

	# --- Boden-Bezugssystem ---
	var fwd := -xf.basis.z
	var fwd_g := (fwd - ground_n * fwd.dot(ground_n)).normalized()
	var right_g := fwd_g.cross(ground_n).normalized()
	var v_f := vel.dot(fwd_g)
	var v_r := vel.dot(right_g)
	forward_speed = v_f
	side_speed = v_r
	var drive_auth := clampf(float(grounded) / 2.0, 0.0, 1.0)
	var grip_auth := float(grounded) / 4.0

	# --- Antrieb / Bremse ---
	var thr := throttle
	_thr_smooth = move_toward(_thr_smooth, thr, dt * (3.2 if absf(thr) > absf(_thr_smooth) else 7.0))
	boost_left = maxf(boost_left - dt, 0.0)
	var boost_k := smoothstep(0.0, 1.0, boost_left / boost_duration)
	var turbo := smoothstep(0.0, 0.8, turbo_t)
	var vmax_eff := max_speed * (1.0 + 0.12 * boost_k + 0.42 * turbo)
	var f_long := 0.0
	is_braking = false
	if thr > 0.05:
		if v_f < -0.5:
			f_long = brake_decel * mass * thr
			is_braking = true
		else:
			var r := clampf(v_f / vmax_eff, 0.0, 1.0)
			var launch := lerpf(launch_floor, 1.0, smoothstep(0.0, 6.0, v_f))
			f_long = engine_force * (1.0 + 0.9 * turbo) * maxf(_thr_smooth, 0.0) * launch * (1.0 - r * r)
	elif thr < -0.05:
		if v_f > 0.5:
			f_long = -brake_decel * mass * -thr
			is_braking = true
		else:
			var r := clampf(-v_f / max_reverse, 0.0, 1.0)
			f_long = -engine_force * 0.6 * maxf(-_thr_smooth, 0.0) * (1.0 - r * r)
	else:
		f_long = -mass * coast_decel * clampf(v_f / 0.8, -1.0, 1.0)
	# Tempolimit (nach Boost fällt das Tempo weich zurück)
	if v_f > vmax_eff:
		f_long -= mass * 5.0 * clampf((v_f - vmax_eff) / 2.0, 0.0, 1.0)
	elif v_f < -max_reverse:
		f_long += mass * 8.0
	f_long *= drive_auth
	# Blankes Eis: Die Schuhe finden kaum Halt, Bremsen und Ausrollen wirken fast nicht mehr
	var grip := Maps.grip_at(global_position.x, global_position.z)
	if grip < 0.3 and grounded > 0:  # am schrägen Ufer liegt Schnee auf dem Eis: Dort kommt man wieder heraus
		grip = lerpf(0.65, grip, smoothstep(0.972, 0.992, ground_n.y))
	if oil_t > 0.0:
		grip = minf(grip, 0.05)
	slick = (1.0 - smoothstep(0.06, 0.30, grip)) if grounded > 0 else move_toward(slick, 0.0, dt * 2.0)
	if slick > 0.0:
		var push := absf(thr) > 0.05 and not is_braking
		f_long *= lerpf(1.0, 0.30 if push else 0.05, slick)
	total_force += fwd_g * f_long

	# --- Seitenführung: Haftgrenze, darüber rutscht der Wagen ---
	var a_need := -v_r * lat_grip * grip
	var cap := lat_max_accel * grip * (0.8 if _slide_t > 0.0 else 1.0)
	if absf(a_need) > cap:
		_slide_t = 0.16
	else:
		_slide_t = maxf(_slide_t - dt, 0.0)
	sliding = _slide_t > 0.0 and absf(v_r) > 1.5
	var a_lat := clampf(a_need, -cap, cap)
	total_force += right_g * (mass * a_lat * grip_auth)

	# --- Lenken (auch im Stand) ---
	steer_smooth = move_toward(steer_smooth, steer, dt * (6.0 if absf(steer) > absf(steer_smooth) else 9.0))
	var rev := 1.0
	if v_f < -0.5:
		rev = lerpf(1.0, -1.0, smoothstep(0.5, 3.0, -v_f))
	var yaw_target := -steer_smooth * _yaw_rate_for(absf(v_f)) * turn * rev
	var w := angv.dot(up)
	if grounded > 0:
		# auf Eis kommt der Wagen träge ins Drehen und hört dann nicht mehr auf: Pirouette
		var new_w := move_toward(w, yaw_target * lerpf(1.0, 1.45, slick), yaw_accel * lerpf(1.0, 0.16 if absf(steer) > 0.1 else 0.05, slick) * dt * drive_auth)
		angv += up * (new_w - w)
	else:
		var new_w := move_toward(w, yaw_target * 0.45, 4.0 * dt)
		angv += up * (new_w - w)
	yaw_rate = angv.dot(up)

	# --- Aufrichten (Wagen kippt nicht um) ---
	var target_up := Vector3.UP.lerp(ground_n, float(grounded) / 4.0).normalized()
	var err := up.cross(target_up)
	var ang_xy := angv - up * angv.dot(up)
	total_torque += err * (130.0 if grounded > 0 else 75.0) - ang_xy * 22.0

	# --- Springen ---
	_jump_cd = maxf(_jump_cd - dt, 0.0)
	_coyote = 0.13 if grounded >= 2 else maxf(_coyote - dt, 0.0)
	var jump_edge := want_jump and not _jump_held
	_jump_held = want_jump
	var velocity_changed := false
	if jump_edge and _coyote > 0.0 and _jump_cd <= 0.0:
		var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * grav_scale
		vel.y = sqrt(2.0 * g * jump_height)
		velocity_changed = true
		_jump_cd = 0.3
		_coyote = 0.0
		jumped.emit()
	# Landung
	var now_grounded := grounded >= 2
	if now_grounded and not _prev_grounded and air_time > 0.18:
		landed.emit(maxf(-_prev_vy, 0.0))
	air_time = 0.0 if grounded >= 1 else air_time + dt
	_prev_grounded = now_grounded
	_prev_vy = vel.y

	apply_central_force(total_force)
	apply_torque(total_torque)
	angular_velocity = angv
	if velocity_changed:
		linear_velocity = vel

	_expected_dv = Vector3(total_force.x, 0.0, total_force.z) / mass * dt
	var after := linear_velocity
	_prev_hvel = Vector3(after.x, 0.0, after.z)

	_target_len = target_len


# --- Optik: Räder, Neigung, Figur -------------------------------------------
# Läuft mit jedem Bild (nicht im Physiktakt). Der Körper selbst wird von Godot zwischen den Physikschritten
# weich weitergerechnet, darum bewegt sich alles gleichmäßig, egal wie viele Bilder pro Sekunde laufen.

func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	if knocked > 0.0:
		visual.rotation = visual.rotation.lerp(Vector3.ZERO, 1.0 - exp(-dt * 6.0))
		visual.position = visual.position.lerp(Vector3(0.0, -RIDE_H, 0.0), 1.0 - exp(-dt * 6.0))
		return
	_update_visuals(minf(dt, 0.05))


## Unebenheit des Bodens an einer Stelle (m): feines Rütteln, dazu Kanten an den Betonfugen.
func _rough(p: Vector3) -> float:
	var a := sin(p.x * 7.3 + p.z * 3.1) * sin(p.z * 6.7 - p.x * 2.3) + 0.6 * sin(p.x * 13.7 - p.z * 11.9)
	return a * Maps.roughness()


func _update_visuals(dt: float) -> void:
	_vt += dt
	var v_f := forward_speed
	var v_r := side_speed
	var spd := absf(v_f)
	var on_ground := grounded_count >= 2
	# Fahrbahn unter den vier Rädern
	var xf := get_global_transform_interpolated()
	var rough: Array[float] = [0.0, 0.0, 0.0, 0.0]
	if grounded_count > 0:
		var amp := smoothstep(0.2, 6.0, spd)
		for i in 4:
			rough[i] = _rough(xf * MOUNTS[i]) * amp

		# Betonfugen: erst die Vorderräder, dann die Hinterräder – tack-tack
		for ax in 2:
			var cell := Maps.slab(xf * Vector3(0.0, 0.0, MOUNTS[ax * 2].z))
			if cell != _slab[ax]:
				_slab[ax] = cell
				_pitch_vel += (0.16 if ax == 0 else -0.16) * amp
				_heave_vel += 0.10 * amp

	# Neigung in die Kurve (Fliehkraft ~ Tempo x Drehgeschwindigkeit), weich nachziehend
	var lat_acc := v_f * yaw_rate
	var lean_target := clampf(lat_acc * lean_max / 15.0, -lean_max, lean_max)
	if not on_ground:
		lean_target = clampf(yaw_rate * 0.14, -0.22, 0.22)  # in der Luft legt sich der Wagen quer
	_lean_vel += ((lean_target - lean) * 95.0 - _lean_vel * 12.0) * dt
	lean += _lean_vel * dt
	# Nicken: Anschieben hebt die Nase, Bremsen drückt sie runter, im Sprung folgt sie der Flugbahn
	var acc := clampf((v_f - _prev_vf) / maxf(dt, 0.0001), -30.0, 30.0)
	_prev_vf = v_f
	_long_acc = lerpf(_long_acc, acc, 1.0 - exp(-9.0 * dt))
	var pitch_target := clampf(_long_acc * 0.0075, -0.085, 0.10)
	if not on_ground:
		pitch_target = clampf(linear_velocity.y * 0.028, -0.17, 0.19)
	_pitch_vel += ((pitch_target - _pitch) * 105.0 - _pitch_vel * 10.5) * dt
	_pitch += _pitch_vel * dt
	# Aufbau federt nach (Landung, Bodenwellen)
	_heave_vel += (-_heave * 420.0 - _heave_vel * 15.0) * dt
	_heave = clampf(_heave + _heave_vel * dt, -0.05, 0.05)
	var wave_pitch := ((rough[0] + rough[1]) - (rough[2] + rough[3])) * 0.5 / 0.92
	var wave_roll := ((rough[1] + rough[3]) - (rough[0] + rough[2])) * 0.5 / 0.5
	var wave_y := (rough[0] + rough[1] + rough[2] + rough[3]) * 0.25
	var roll := lean + wave_roll
	# gekippt steht der Wagen auf den zwei inneren Rädern, statt im Boden zu versinken
	var tilt := Basis.from_euler(Vector3(_pitch, 0.0, roll))
	var low := INF
	for c in model.contacts:
		low = minf(low, (tilt * c).y)
	visual.transform = Transform3D(Basis.from_euler(Vector3(_pitch + wave_pitch, 0.0, roll)), Vector3(0.0, -RIDE_H - low + _heave + wave_y, 0.0))

	# Räder: Höhe aus der Federung, Rollen nach Boden-Tempo, Schwenkrollen folgen der Bewegung und flattern bei Tempo
	for i in 4:
		_wheel_len[i] = lerpf(_wheel_len[i], _target_len[i], 1.0 - exp(-28.0 * dt))
	for i in model.wheels.size():
		var w: Dictionary = model.wheels[i]
		var at: Vector3 = model.contacts[i]
		var r: float = w["r"]
		if float(w["travel"]) > 0.0:
			var side := clampf(at.x / 0.5 + 0.5, 0.0, 1.0)
			var rear := clampf((at.z + 0.5) / 0.92, 0.0, 1.0)
			var spring := lerpf(lerpf(_wheel_len[0], _wheel_len[1], side), lerpf(_wheel_len[2], _wheel_len[3], side), rear)
			var ground := lerpf(lerpf(rough[0], rough[1], side), lerpf(rough[2], rough[3], side), rear)
			var hang := clampf(0.5 * ((tilt * at).y - low), 0.0, 0.022)
			(w["root"] as Node3D).position.y = r + (RIDE_H - WHEEL_R - spring) * float(w["travel"]) - hang + ground - wave_y
		var v_right_w := v_r + yaw_rate * at.z
		var v_fwd_w := v_f + yaw_rate * at.x
		var roll_speed := v_fwd_w
		if w["caster"]:
			var yaw: float = w["yaw"]
			var yaw_goal := yaw
			if Vector2(v_right_w, v_fwd_w).length() > 0.25:
				var a := atan2(v_right_w, v_fwd_w)
				if a > PI * 0.5:
					a -= PI
				elif a < -PI * 0.5:
					a += PI
				yaw_goal = -a
				roll_speed = v_fwd_w * cos(a) + v_right_w * sin(a)
			yaw = lerp_angle(yaw, clampf(yaw_goal, -1.35, 1.35), 1.0 - exp(-(16.0 if on_ground else 2.0) * dt))
			w["yaw"] = yaw
			var burst := clampf(0.55 + 0.75 * sin(_vt * (1.9 + 0.7 * i) + i * 2.1), 0.0, 1.0)
			var flutter := smoothstep(6.0, 15.0, spd) * (0.30 if on_ground else 0.10) * burst
			(w["swivel"] as Node3D).rotation.y = yaw + flutter * sin(_vt * (52.0 + 9.0 * i) + i)
		w["angle"] = fposmod(float(w["angle"]) - (roll_speed if grounded_count > 0 else v_f * 0.9) * dt / r, TAU)
		(w["spin"] as Node3D).rotation.x = w["angle"]

	# Lose Teile am Wagen und die Ladung
	model.update_loose(dt, _long_acc, lat_acc, steer_smooth, on_ground, rough[2] + rough[3])

	# Figur: läuft auf dem Boden hinter dem Wagen, beim Mitfahren steht sie auf ihm
	var ride := rider.ride_amount()
	var v_lat := v_r + yaw_rate * Vehicle.STANCE_Z
	_trail = lerpf(_trail, clampf(-v_lat * 0.045, -0.12, 0.12) if on_ground else 0.0, 1.0 - exp(-7.0 * dt))
	var run_xf := Transform3D(Basis(Vector3.BACK, clampf(lean, -0.38, 0.38)), Vector3(_trail, -RIDE_H, 0.0))
	rider_root.transform = run_xf.interpolate_with(visual.transform, ride)
	rider.side_speed = v_lat
	rider.climb = linear_velocity.y
	rider.gas = throttle
	rider.boosting = boost_left > 0.0 or turbo_t > 0.0
	rider.slip = slick
	rider.update_pose(dt, v_f, on_ground or air_time < 0.08, steer_smooth, is_braking)
	fx.update(dt, self)
