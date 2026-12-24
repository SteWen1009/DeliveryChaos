class_name Rider
extends Node3D
## Der Bombenkurier: fotogescannter Arbeiter (Microsoft Rocketbox, MIT-Lizenz) mit Helm und Warnweste in Spielerfarbe.
## Gehen, Laufen und Sprinten sind echte Bewegungsaufnahmen (Mocap), überblendet nach Tempo. Dazu kommen Rumpfneigung,
## Arme per Knochen-IK am Griff, und in der Luft oder bei Höchsttempo springt er hinten auf den Wagen auf und fährt mit.
## Blickrichtung = -Z. Alles wird im lokalen Raum der Figur gerechnet.

signal footstep(strength: float)

const MOVES := "res://assets/rider/moves.res"
## Aufnahme -> [Tempo m/s, Versatz der Phase (linker Fuß vorn)]
const CLIPS := {"walk": [1.40, 0.1875], "run": [3.07, 0.25], "runf": [5.84, 0.708]}
const PALM := Vector3(0.088, 0.036, 0.0)  ## Mitte der Griffstange in der Hand (Handknochen: x Finger, y Handfläche)
const RIDE_IN := 14.0  ## ab diesem Tempo (m/s) springt er auf
const RIDE_OUT := 12.0

static var _body_mesh: ArrayMesh
static var _head_mesh: ArrayMesh
static var _skin: Skin
static var _scene: PackedScene
static var _lib: AnimationLibrary
static var _head_mat: Material

var model: CartModel  ## liefert die Griffpunkte
var head: Node3D  ## Kopfposition und -richtung (Ego-Kamera)
var phase: float = 0.0

var _sk: Skeleton3D
var _mat: ShaderMaterial
var _helmet: ShaderMaterial
var _head_mi: MeshInstance3D
var _color := Color(0.14, 0.4, 0.9)
var _b: Dictionary = {}  ## Name ohne "Bip01 " -> Knochennummer
var _rest: Dictionary = {}
var _len: Dictionary = {}
var _tracks: Dictionary = {}  ## Aufnahme -> [[Spur, Knochen, Dreh?]...]
var _hand_k: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## Ellbogenrichtung im Handrahmen (unverdrehter Unterarm)

var _time: float = 0.0
var _off: float = 0.0
var _speed: float = 0.0
var _prev_speed: float = 0.0
var _accel: float = 0.0
var _steer: float = 0.0
var _lean: float = 0.1
var _ride: float = 0.0
var _air: float = 0.0
var _squat: float = 0.0
var _squat_v: float = 0.0
var _jolt: float = 0.0
var _blink: float = 0.0
var _blink_t: float = 2.0
var _riding: bool = false


func _init() -> void:
	name = "Rider"
	_load_shared()
	_off = randf() * 8.0
	var man := Node3D.new()  # Die Vorlage schaut nach +Z, das Spiel nach -Z
	man.rotation.y = PI
	add_child(man)
	var src := _scene.instantiate()
	_sk = src.find_children("*", "Skeleton3D", true, false)[0]
	_sk.get_parent().remove_child(_sk)
	_sk.owner = null
	for c in _sk.get_children():
		_sk.remove_child(c)
		c.queue_free()
	src.queue_free()
	man.add_child(_sk)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/rider.gdshader")
	for k: Array in [["alb", "body_c"], ["nrm", "body_n"], ["spc", "body_s"]]:
		_mat.set_shader_parameter(k[0], load("res://assets/rider/%s.jpg" % k[1]))
	_helmet = _mat.duplicate()
	_helmet.set_shader_parameter("helmet", true)
	for k: Array in [["alb", "helmet_c"], ["nrm", "helmet_n"], ["spc", "helmet_s"]]:
		_helmet.set_shader_parameter(k[0], load("res://assets/rider/%s.jpg" % k[1]))
	_add_mesh(_body_mesh, [_mat])
	_head_mi = _add_mesh(_head_mesh, [_head_mat, _helmet])
	for i in _sk.get_bone_count():
		var n := _sk.get_bone_name(i).trim_prefix("Bip01 ")
		_b[n] = i
		_rest[n] = _sk.get_bone_rest(i).basis.get_rotation_quaternion()
	for i in 2:
		var s := "L" if i == 0 else "R"
		var hb := _sk.get_bone_global_rest(_b[s + " Hand"]).basis.orthonormalized()
		var fb := _sk.get_bone_global_rest(_b[s + " Forearm"]).basis.orthonormalized()
		_hand_k[i] = hb.inverse() * fb.y
	for clip: String in ["idle", "walk", "run", "runf"]:
		var an := _lib.get_animation(clip)
		_len[clip] = an.length
		var list: Array = []
		for t in an.get_track_count():
			var bi := _sk.find_bone(str(an.track_get_path(t).get_concatenated_subnames()))
			if bi >= 0:
				list.append([t, bi, an.track_get_type(t) == Animation.TYPE_ROTATION_3D])
		_tracks[clip] = list
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.66, -0.05)
	add_child(head)
	_curl_fingers()
	set_color(_color)


static func _load_shared() -> void:
	if _scene != null:
		return
	_scene = load("res://assets/rider/man.fbx")
	_lib = load(MOVES)
	var n := _scene.instantiate()
	var mi: MeshInstance3D
	for m in n.find_children("*", "MeshInstance3D", true, false):
		mi = m
	_skin = mi.skin
	# Kopf und Helm getrennt vom Körper: In der Ego-Ansicht werfen sie nur Schatten
	_body_mesh = ArrayMesh.new()
	_head_mesh = ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var target := _body_mesh if s == 0 else _head_mesh
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(s))
	n.free()
	var h := StandardMaterial3D.new()
	h.albedo_texture = load("res://assets/rider/head_c.jpg")
	h.normal_enabled = true
	h.normal_texture = load("res://assets/rider/head_n.jpg")
	h.roughness = 0.52
	h.metallic_specular = 0.42
	h.subsurf_scatter_enabled = Settings.lvl("shadow") >= 2
	h.subsurf_scatter_strength = 0.35
	h.subsurf_scatter_skin_mode = true
	h.rim_enabled = true
	h.rim = 0.12
	_head_mat = h


func _add_mesh(mesh: Mesh, mats: Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = _skin
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	mi.extra_cull_margin = 0.6
	_sk.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi


func set_color(c: Color) -> void:
	_color = c
	_mat.set_shader_parameter("tint", c)
	_helmet.set_shader_parameter("tint", c)


func get_color() -> Color:
	return _color


## Kopf in der Ego-Ansicht unsichtbar machen (wirft weiter Schatten).
func set_head_visible(v: bool) -> void:
	_head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if v \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func eye_node() -> Node3D:
	return head


## Finger umschließen die Griffstange (feste Haltung).
func _curl_fingers() -> void:
	for s: String in ["L", "R"]:
		for f in range(1, 5):
			var spread := 0.04 * (f - 2.5)
			_bend("%s Finger%d" % [s, f], 0.98 + spread)
			_bend("%s Finger%d1" % [s, f], 1.30)
			_bend("%s Finger%d2" % [s, f], 0.75)
		var th := "%s Finger0" % s
		var side := 1.0 if s == "L" else -1.0
		_sk.set_bone_pose_rotation(_b[th], Quaternion(Vector3(0, 0, 1), 0.62) * Quaternion(Vector3(1, 0, 0), -0.25 * side) * (_rest[th] as Quaternion))
		_bend(th + "1", 0.45)
		_bend(th + "2", 0.55)


func _bend(bone: String, a: float) -> void:
	_sk.set_bone_pose_rotation(_b[bone], (_rest[bone] as Quaternion) * Quaternion(Vector3(0, 0, 1), a))


# --- Animation -------------------------------------------------------------

## fwd_speed: Tempo in Fahrtrichtung (m/s, negativ = rückwärts), steer_in: Lenkeinschlag -1 .. 1
func update_pose(dt: float, fwd_speed: float, on_ground: bool, steer_in: float = 0.0, braking: bool = false) -> void:
	_time += dt
	_speed = lerpf(_speed, fwd_speed, 1.0 - exp(-14.0 * dt)) if dt > 0.001 else fwd_speed
	var spd := absf(_speed)
	_steer = lerpf(_steer, steer_in, 1.0 - exp(-8.0 * dt))
	_air = move_toward(_air, 0.0 if on_ground else 1.0, dt * (9.0 if not on_ground else 6.0))
	var acc := (fwd_speed - _prev_speed) / maxf(dt, 0.0001)
	_prev_speed = fwd_speed
	_accel = lerpf(_accel, clampf(acc, -25.0, 25.0), 1.0 - exp(-6.0 * dt))
	_squat_v += (-190.0 * _squat - 17.0 * _squat_v) * dt
	_squat = clampf(_squat + _squat_v * dt, -0.05, 0.24)
	_jolt = move_toward(_jolt, 0.0, dt * 3.0)
	if fwd_speed > RIDE_IN:
		_riding = true
	elif fwd_speed < RIDE_OUT:
		_riding = false
	_ride = move_toward(_ride, 1.0 if _riding or not on_ground else 0.0, dt * (6.5 if not on_ground else 4.2))
	var ride := smoothstep(0.0, 1.0, _ride)

	# Takt: Schritte pro Sekunde wie in der Aufnahme, bei hohem Tempo gedeckelt (sonst Zeichentrick)
	var cyc: float
	if spd < 1.4:
		cyc = lerpf(0.55, 0.94, spd / 1.4)
	elif spd < 3.07:
		cyc = lerpf(0.94, 1.30, (spd - 1.4) / 1.67)
	elif spd < 5.84:
		cyc = lerpf(1.30, 1.67, (spd - 3.07) / 2.77)
	else:
		cyc = lerpf(1.67, 2.45, clampf((spd - 5.84) / 7.0, 0.0, 1.0))
	var move := smoothstep(0.12, 0.9, spd)
	if on_ground and dt > 0.0:
		var old := phase
		phase = fposmod(phase + signf(_speed) * cyc * dt * move, 1.0)
		if move > 0.4 and _ride < 0.5 and (absf(phase - old) > 0.5 or (old < 0.5) != (phase < 0.5)):
			footstep.emit(clampf(spd / 10.0, 0.25, 1.0))

	# Gewichte der Aufnahmen
	var w := {"idle": 1.0 - move, "walk": 0.0, "run": 0.0, "runf": 0.0}
	if spd < 2.0:
		w["walk"] = move
	elif spd < 3.6:
		var k := smoothstep(2.0, 3.4, spd)
		w["walk"] = 1.0 - k
		w["run"] = k
	else:
		var k2 := smoothstep(3.6, 6.4, spd)
		w["run"] = 1.0 - k2
		w["runf"] = k2
	_blend(w)

	# Haltung: Neigung nach vorn beim Schieben, nach hinten beim Bremsen und Mitfahren
	var push := lerpf(0.10, 0.42, smoothstep(0.5, 9.0, spd)) + clampf(_accel * 0.012, -0.12, 0.20)
	if braking and fwd_speed > 3.0:
		push = -0.10
	push = lerpf(push, 0.02 + 0.10 * _squat * 4.0, ride)
	_lean = lerpf(_lean, push, 1.0 - exp(-7.0 * dt)) if dt > 0.001 else push
	var breathe := sin(_time * 1.6 + _off)
	var rattle := clampf(spd / 20.0, 0.0, 1.0) * 0.0022
	var shake := Vector3(sin(_time * 53.0), sin(_time * 61.0 + 1.3), 0.0) * rattle

	var root_i: int = _b["Bip01"] if _b.has("Bip01") else 0
	var rp := _sk.get_bone_pose_position(root_i)
	var hip := Vector3(rp.x, rp.y, 0.0)
	# hinter dem Griff bleiben: bei starker Neigung wandert das Becken zurück
	hip.z = -0.10 * smoothstep(0.1, 0.45, _lean)
	hip.y -= _squat * 0.8 + 0.012 * _jolt * sin(_time * 38.0)
	var ride_hip := Vector3(0.02 * sin(_time * 2.1) - 0.05 * _steer, 1.075 + 0.05 * _air - _squat * 0.9, 0.205)
	hip = hip.lerp(ride_hip, ride) + shake
	_sk.set_bone_pose_position(root_i, hip)
	var rr := _sk.get_bone_pose_rotation(root_i)
	var idle_r: Quaternion = _sk.get_bone_rest(root_i).basis.get_rotation_quaternion()
	rr = rr.slerp(idle_r, ride)
	rr = Quaternion(Vector3.RIGHT, _lean * 0.30 * (1.0 - ride) + 0.10 * ride) * Quaternion(Vector3.BACK, _steer * 0.06 * ride) * rr
	_sk.set_bone_pose_rotation(root_i, rr)

	# Rumpf: Neigung auf die Wirbelsäule verteilt, Kurvenlage, Atmung
	var bend := _lean * 0.80 + 0.10 * _jolt + _squat * 0.9
	for e: Array in [["Spine", 0.40], ["Spine1", 0.35], ["Spine2", 0.25]]:
		var f: float = e[1]
		if ride > 0.0:
			_sk.set_bone_pose_rotation(_b[e[0]], _sk.get_bone_pose_rotation(_b[e[0]]).slerp(_rest[e[0]], ride * 0.8))
		_tilt(e[0], (bend + 0.012 * breathe) * f, -_steer * 0.16 * f, _steer * 0.12 * f)
	# Kopf bleibt ruhig, schaut nach vorn und in die Kurve
	var look := -_steer * 0.42 + sin(_time * 0.43 + _off) * 0.20 * (1.0 - move)
	_tilt("Neck", -(bend + _lean * 0.30) * 0.42, look * 0.4, 0.0)
	_tilt("Head", -(bend + _lean * 0.30) * 0.40 - 0.05 * _jolt, look * 0.6, -_steer * 0.05)
	_do_blink(dt)

	if ride > 0.001:
		_legs_on_cart(ride)
	_arms()
	var hx := _sk.get_bone_global_pose(_b["Head"])
	var m := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	head.position = m * (hx.origin + Vector3(0.0, 0.085, 0.06))


## Mischt die Aufnahmen gewichtet auf das Skelett.
func _blend(w: Dictionary) -> void:
	var total := 0.0
	for clip: String in ["idle", "walk", "run", "runf"]:
		var k: float = w[clip]
		if k < 0.001:
			continue
		total += k
		var f := k / total
		var an := _lib.get_animation(clip)
		var l: float = _len[clip]
		var at: float
		var drift := 0.0
		if clip == "idle":
			at = pingpong(_time + _off, l)
		else:
			at = fposmod(phase + float(CLIPS[clip][1]), 1.0) * l
			drift = at * float(CLIPS[clip][0])
		for e: Array in _tracks[clip]:
			var bi: int = e[1]
			if e[2]:
				var q := an.rotation_track_interpolate(e[0], at)
				_sk.set_bone_pose_rotation(bi, q if f > 0.999 else _sk.get_bone_pose_rotation(bi).slerp(q, f))
			else:
				var p := an.position_track_interpolate(e[0], at)
				if bi == 0:
					p.z -= drift
				_sk.set_bone_pose_position(bi, p if f > 0.999 else _sk.get_bone_pose_position(bi).lerp(p, f))


## Dreht einen Knochen zusätzlich im Raum der Figur (nicken, drehen, kippen).
func _tilt(bone: String, nod: float, yaw: float, roll: float) -> void:
	var i: int = _b[bone]
	var pg := _sk.get_bone_global_pose(_sk.get_bone_parent(i)).basis.get_rotation_quaternion()
	var add := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, nod) * Quaternion(Vector3.BACK, roll)
	_sk.set_bone_pose_rotation(i, pg.inverse() * add * pg * _sk.get_bone_pose_rotation(i))


static func _ik2(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := target - root
	var dist := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.003)
	var u := d.normalized()
	var x := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var pv := (pole - u * pole.dot(u)).normalized()
	return [root + u * x + pv * h, root + u * dist, pv]


## Knochenrahmen: x entlang des Knochens, y möglichst nach side.
static func _frame(x: Vector3, side: Vector3) -> Basis:
	var xn := x.normalized()
	var y := (side - xn * side.dot(xn)).normalized()
	return Basis(xn, y, xn.cross(y))


func _set_global(bone: int, parent: Basis, want: Basis) -> void:
	_sk.set_bone_pose_rotation(bone, (parent.inverse() * want).get_rotation_quaternion())


## Hände umfassen den Griff: Oberarm und Unterarm per IK, die Hand liegt von oben auf der Stange.
func _arms() -> void:
	var inv := _sk.global_transform.affine_inverse() if is_inside_tree() else Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	for i in 2:
		var s := "L" if i == 0 else "R"
		var sx := 1.0 if i == 0 else -1.0
		var up: int = _b[s + " UpperArm"]
		var lo: int = _b[s + " Forearm"]
		var ha: int = _b[s + " Hand"]
		var cl := _sk.get_bone_global_pose(_b[s + " Clavicle"])
		var shoulder := cl * _sk.get_bone_pose_position(up)
		var grip := Vector3(sx * 0.21, 0.985, 0.42)
		if model != null and model.is_inside_tree():
			grip = inv * (model.grip_l if i == 0 else model.grip_r).global_position
		var l1 := _sk.get_bone_pose_position(lo).length()
		var l2 := _sk.get_bone_pose_position(ha).length()
		var pole := Vector3(sx * (0.85 + 0.35 * sx * _steer), -0.55, -0.55)
		var hb := Basis(Vector3(0, -0.28, 0.96), Vector3(0, -0.96, -0.28), Vector3(1, 0, 0))
		var res: Array = []
		for it in 2:
			res = _ik2(shoulder, grip - hb * PALM, l1, l2, pole)
			# Handrücken folgt dem Unterarm (Handgelenk nicht unnatürlich knicken)
			var fd := ((res[1] as Vector3) - (res[0] as Vector3)).normalized()
			var pitch := clampf(atan2(-fd.y, fd.z), 0.1, 1.15) * 0.62
			hb = Basis(Vector3(0, -sin(pitch), cos(pitch)), Vector3(0, -cos(pitch), -sin(pitch)), Vector3(1, 0, 0))
		var elbow: Vector3 = res[0]
		var wrist: Vector3 = res[1]
		var pv: Vector3 = res[2]
		var ub := _frame(elbow - shoulder, pv)
		var fb := _frame(wrist - elbow, pv)
		fb = _frame(wrist - elbow, fb.y + (hb * _hand_k[i]) * 0.9)
		_set_global(up, cl.basis.orthonormalized(), ub)
		_set_global(lo, ub, fb)
		_set_global(ha, fb, hb)


## Mitfahren: beide Füße stehen hinten auf dem Fahrgestell des Wagens.
func _legs_on_cart(k: float) -> void:
	for i in 2:
		var s := "L" if i == 0 else "R"
		var sx := 1.0 if i == 0 else -1.0
		var th: int = _b[s + " Thigh"]
		var ca: int = _b[s + " Calf"]
		var fo: int = _b[s + " Foot"]
		var pg := _sk.get_bone_global_pose(_sk.get_bone_parent(th))
		var hipj := pg * _sk.get_bone_pose_position(th)
		var l1 := _sk.get_bone_pose_position(ca).length()
		var l2 := _sk.get_bone_pose_position(fo).length()
		var foot := Vector3(sx * 0.155, 0.335, 0.43 if i == 0 else 0.40)
		if i == 1:
			foot = foot.lerp(Vector3(sx * 0.17, 0.42, 0.05), 0.55 * _air)  # ein Bein schwingt beim Sprung frei nach hinten
		var res := _ik2(hipj, foot, l1, l2, Vector3(sx * 0.35, 0.1, 1.0))
		var knee: Vector3 = res[0]
		var pv: Vector3 = res[2]
		var tb := _frame(knee - hipj, pv)
		var cb := _frame((res[1] as Vector3) - knee, pv)
		var tq := (pg.basis.orthonormalized().inverse() * tb).get_rotation_quaternion()
		var cq := (tb.inverse() * cb).get_rotation_quaternion()
		var fb := Basis(Vector3(0, -1, 0.02).normalized(), Vector3(0.24 * sx, 0.02, 0.97).normalized(), Vector3.ZERO)
		fb = _frame(fb.x, fb.y)
		var fq := (cb.inverse() * fb).get_rotation_quaternion()
		_sk.set_bone_pose_rotation(th, _sk.get_bone_pose_rotation(th).slerp(tq, k))
		_sk.set_bone_pose_rotation(ca, _sk.get_bone_pose_rotation(ca).slerp(cq, k))
		_sk.set_bone_pose_rotation(fo, _sk.get_bone_pose_rotation(fo).slerp(fq, k))


func _do_blink(dt: float) -> void:
	_blink_t -= dt
	if _blink_t <= 0.0:
		_blink_t = randf_range(1.8, 5.0)
		_blink = 1.0
	_blink = maxf(_blink - dt * 7.0, 0.0)
	var c := sin(_blink * PI)
	for s: String in ["L", "R"]:
		var i: int = _b[s + "EyeBlinkTop"]
		var r := _sk.get_bone_rest(i)
		var pg := _sk.get_bone_global_rest(_sk.get_bone_parent(i)).basis.inverse()
		_sk.set_bone_pose_position(i, r.origin + pg * Vector3(0.0, -0.0125 * c, 0.001 * c))


## Landung: Beine federn ein (strength = Aufprallgeschwindigkeit in m/s).
func on_landed(strength: float) -> void:
	_squat_v += clampf(strength * 0.42, 0.35, 3.2)


## Absprung: kurzes Strecken.
func on_jump() -> void:
	_squat_v -= 0.9


## Aufprall (z. B. gegen einen Container): Oberkörper zuckt.
func on_impact(strength: float) -> void:
	_jolt = clampf(strength / 9.0, 0.25, 1.0)
