class_name Rider
extends Node3D
## Der Paketbote: prozedural modellierter Mensch (ca. 1,78 m), steht hinter dem Griff.
## Alle Gelenke sind Node3D, Arme und Beine werden per Zwei-Knochen-IK gesetzt:
## die Hände greifen den Griff immer genau, die Füße laufen im Takt zum Tempo.
## Alles wird im lokalen Raum der Figur gerechnet (sicher mit Physik-Interpolation).
## Blickrichtung = -Z.

const HIP_Y := 0.92
const THIGH := 0.43
const SHIN := 0.41
const ANKLE_Y := 0.085
const UPPER_ARM := 0.30
const FOREARM := 0.30
const HIP_X := 0.078
const SHOULDER_X := 0.185
const SPINE_Y := 0.06  ## Wirbelsäulen-Drehpunkt über dem Becken
const SHOULDER_Y := 0.455  ## Schulter über dem Drehpunkt
const NECK_Y := 0.53
const HEAD_Y := 0.155
## Wo der Griff in der Handfläche liegt (Handrahmen: -Y Richtung Fingerspitzen, +Z Richtung Handfläche)
const HAND_GRIP := Vector3(0.0, -0.105, 0.0325)
const GRIP_R := 0.033  ## Fingerring um den Griff (Griffradius 0,0225 + Fingerdicke)

signal footstep(strength: float)

enum Role { JACKET, PANTS, SKIN, GLOVE, SHOE, SOLE, REFLECT, HAIR, EYE_W, IRIS, LIP, DARK, SCREEN, BROW, TRIM, PANEL }

static var _parts: Dictionary = {}

var model: CartModel  ## liefert die Griffpunkte
var body: Node3D
var hips: Node3D
var spine: Node3D
var neck: Node3D
var head: Node3D
var shoulders: Array[Node3D] = []
var arm_upper: Array[Node3D] = []
var arm_lower: Array[Node3D] = []
var hands: Array[Node3D] = []
var hip_joints: Array[Node3D] = []
var leg_upper: Array[Node3D] = []
var leg_lower: Array[Node3D] = []
var feet: Array[Node3D] = []
var head_meshes: Array[MeshInstance3D] = []

var mat_jacket: StandardMaterial3D
var mat_panel: StandardMaterial3D
var mat_skin: ShaderMaterial
var mat_neck: ShaderMaterial
var _role_mats: Dictionary = {}

var phase: float = 0.0
var air_t: float = 0.0
var lean: float = 0.12
var steer_smooth: float = 0.0
var _time: float = 0.0
var _color: Color = Color(0.14, 0.4, 0.9)
var _idle_offset: float = 0.0
var squat: float = 0.0  ## Federweg der Beine nach Landung (m, positiv = tiefer)
var squat_v: float = 0.0
var jolt: float = 0.0  ## Stoß durch Aufprall (0..1)
var accel_s: float = 0.0
var _prev_speed: float = 0.0


func _init() -> void:
	if _parts.is_empty():
		_build_parts()
	mat_jacket = Mats.fabric_color(_color)
	mat_panel = Mats.fabric_color(_color.lightened(0.18))
	mat_skin = Mats.skin_shader(Color(0.82, 0.6, 0.47), 1.0)
	mat_neck = Mats.skin_shader(Color(0.82, 0.6, 0.47), 0.0)
	_role_mats = {
		Role.JACKET: mat_jacket,
		Role.PANEL: mat_panel,
		Role.PANTS: Mats.fabric(Color(0.095, 0.105, 0.135), 0.88),
		Role.SKIN: mat_skin,
		Role.GLOVE: Mats.fabric(Color(0.1, 0.1, 0.11), 0.55),
		Role.SHOE: Mats.fabric(Color(0.07, 0.07, 0.08), 0.6),
		Role.SOLE: Mats.std(Color(0.78, 0.78, 0.75), 0.65),
		Role.REFLECT: Mats.reflective(),
		Role.HAIR: Mats.hair(Color(0.13, 0.085, 0.055)),
		Role.EYE_W: _eye_white(),
		Role.IRIS: _iris(),
		Role.LIP: Mats.std(Color(0.55, 0.3, 0.28), 0.45),
		Role.DARK: Mats.plastic_dark(),
		Role.SCREEN: Mats.glow(Color(0.55, 0.9, 1.0), 1.6),
		Role.BROW: Mats.std(Color(0.09, 0.06, 0.045), 0.7),
		Role.TRIM: Mats.fabric(Color(0.11, 0.115, 0.13), 0.88),
	}
	_idle_offset = randf() * 10.0
	_build_rig()


static func _eye_white() -> StandardMaterial3D:
	var m := Mats.std(Color(0.93, 0.9, 0.88), 0.18)
	m.clearcoat_enabled = true
	m.clearcoat = 0.9
	m.clearcoat_roughness = 0.04
	return m


static func _iris() -> StandardMaterial3D:
	var m := Mats.std(Color(0.28, 0.17, 0.09), 0.15)
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.03
	return m


func set_color(c: Color) -> void:
	_color = c
	mat_jacket.albedo_color = Color(c.r * 2.1, c.g * 2.1, c.b * 2.1)
	var lc := c.lightened(0.18)
	mat_panel.albedo_color = Color(lc.r * 2.1, lc.g * 2.1, lc.b * 2.1)


func get_color() -> Color:
	return _color


func set_skin_tone(c: Color) -> void:
	mat_skin.set_shader_parameter("tone", c)
	mat_neck.set_shader_parameter("tone", c)


## Kopf in der Ego-Ansicht unsichtbar machen (wirft weiter Schatten).
func set_head_visible(v: bool) -> void:
	for m in head_meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if v \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func eye_node() -> Node3D:
	return head


# --- Aufbau des Skeletts ---------------------------------------------------

func _joint(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


func _mesh_on(parent: Node3D, part_key: String) -> MeshInstance3D:
	var part: Dictionary = _parts[part_key]
	var mi := MeshInstance3D.new()
	mi.name = part_key
	mi.mesh = part["mesh"]
	var roles: Array = part["roles"]
	for s in roles.size():
		var role_mat: Material = _role_mats[roles[s]]
		if part_key == "neck" and roles[s] == Role.SKIN:
			role_mat = mat_neck
		mi.set_surface_override_material(s, role_mat)
	parent.add_child(mi)
	return mi


func _build_rig() -> void:
	body = _joint(self, "Body", Vector3.ZERO)
	hips = _joint(body, "Hips", Vector3(0.0, HIP_Y, 0.0))
	_mesh_on(hips, "pelvis")
	spine = _joint(hips, "Spine", Vector3(0.0, SPINE_Y, 0.0))
	_mesh_on(spine, "torso")
	neck = _joint(spine, "Neck", Vector3(0.0, NECK_Y, 0.0))
	_mesh_on(neck, "neck")
	head = _joint(neck, "Head", Vector3(0.0, HEAD_Y, 0.0))
	head.scale = Vector3(1.08, 1.08, 1.08)
	head_meshes.append(_mesh_on(head, "head"))
	head_meshes.append(_mesh_on(head, "face_details"))
	head_meshes.append(_mesh_on(head, "cap"))

	for i in 2:
		var s: float = -1.0 if i == 0 else 1.0
		var tag := "L" if i == 0 else "R"
		# Arm
		var sh := _joint(spine, "Shoulder" + tag, Vector3(s * SHOULDER_X, SHOULDER_Y, 0.0))
		var up := _joint(sh, "ArmUpper" + tag, Vector3.ZERO)
		_mesh_on(up, "arm_upper_" + tag)
		var lo := _joint(up, "ArmLower" + tag, Vector3(0.0, -UPPER_ARM, 0.0))
		_mesh_on(lo, "arm_lower_" + tag)
		var hand := _joint(lo, "Hand" + tag, Vector3(0.0, -FOREARM, 0.0))
		_mesh_on(hand, "glove_" + tag)
		shoulders.append(sh)
		arm_upper.append(up)
		arm_lower.append(lo)
		hands.append(hand)
		# Bein
		var hj := _joint(hips, "Hip" + tag, Vector3(s * HIP_X, -0.03, 0.0))
		var th := _joint(hj, "LegUpper" + tag, Vector3.ZERO)
		_mesh_on(th, "leg_upper_" + tag)
		var sn := _joint(th, "LegLower" + tag, Vector3(0.0, -THIGH, 0.0))
		_mesh_on(sn, "leg_lower_" + tag)
		var ft := _joint(sn, "Foot" + tag, Vector3(0.0, -SHIN, 0.0))
		_mesh_on(ft, "shoe_" + tag)
		hip_joints.append(hj)
		leg_upper.append(th)
		leg_lower.append(sn)
		feet.append(ft)


# --- Animation -------------------------------------------------------------

## fwd_speed: Tempo in Fahrtrichtung (m/s, negativ = rückwärts)
## steer_in: Lenkeinschlag -1 (links) .. 1 (rechts)
func update_pose(dt: float, fwd_speed: float, on_ground: bool, steer_in: float = 0.0,
		braking: bool = false) -> void:
	_time += dt
	var spd := absf(fwd_speed)
	var ratio := clampf(spd / 21.0, 0.0, 1.0)
	var run_t := smoothstep(1.2, 7.0, spd)
	var move_t := smoothstep(0.2, 1.4, spd)
	steer_smooth = lerpf(steer_smooth, steer_in, 1.0 - exp(-8.0 * dt))

	air_t = move_toward(air_t, 0.0 if on_ground else 1.0, dt * (10.0 if not on_ground else 7.0))

	# Schritt-Takt: Schrittlänge wächst mit dem Tempo, die Schrittfrequenz ist begrenzt
	# "stride" = Weg, den der Fuß am Boden zurücklegt (Landung vor, Absprung hinter der Hüfte): beim Sprint nie mehr als
	# etwa 0,7 m, sonst würde das Bein überstrecken. Bei hohem Tempo wird der Bodenkontakt kürzer und der Takt schneller.
	var stride := clampf(0.22 + 0.085 * spd, 0.0, 0.85)
	var duty := lerpf(0.64, 0.27, smoothstep(1.2, 10.0, spd))
	var cadence := minf(duty * maxf(spd, 0.01) / maxf(stride, 0.05), 3.4)
	if on_ground:
		var old_phase := phase
		phase = fposmod(phase + signf(fwd_speed) * cadence * dt * move_t, 1.0)
		# Fußaufsetzer: Phase läuft über 0 (rechts) bzw. 0,5 (links)
		if move_t > 0.4 and (absf(phase - old_phase) > 0.5 or (old_phase < 0.5) != (phase < 0.5)):
			footstep.emit(clampf(spd / 12.0, 0.25, 1.0))
	var dirn := 1.0 if fwd_speed >= -0.05 else -1.0

	# Beschleunigung glätten (Anfahren: Körper kippt nach vorn, Bremsen: nach hinten)
	var accel_raw := (fwd_speed - _prev_speed) / maxf(dt, 0.0001)
	_prev_speed = fwd_speed
	accel_s = lerpf(accel_s, clampf(accel_raw, -25.0, 25.0), 1.0 - exp(-7.0 * dt))
	# Federung der Beine (Landung, Absprung) und Aufprall-Zucken
	squat_v += (-170.0 * squat - 15.0 * squat_v) * dt
	squat = clampf(squat + squat_v * dt, -0.05, 0.2)
	jolt = move_toward(jolt, 0.0, dt * 3.2)

	# Oberkörper: 7° im Stand bis ca. 20° bei Höchsttempo, dazu die Beschleunigung
	var lean_target := deg_to_rad(lerpf(14.0, 40.0, smoothstep(0.0, 0.5, ratio))) + clampf(accel_s * 0.0055, -0.06, 0.08)
	if braking and fwd_speed > 3.0:
		lean_target = deg_to_rad(4.0)
	lean = lerpf(lean, lean_target, 1.0 - exp(-6.0 * dt))

	var breathe := sin(_time * 1.7 + _idle_offset) * 0.5 + 0.5
	var bob := -0.032 * run_t * (0.5 + 0.5 * cos(TAU * 2.0 * phase)) * move_t
	# Becken: seitlich über das Standbein, kippt auf der Schwungbeinseite ab, dreht gegen die Schultern
	var sway := sin(TAU * phase) * move_t
	var rough := ratio * 0.0016
	var shake := Vector3(sin(_time * 53.0), sin(_time * 61.0 + 1.3), sin(_time * 47.0 + 0.4)) * rough
	hips.position = Vector3(
		0.006 * sin(_time * 0.8 + _idle_offset) * (1.0 - move_t) + 0.011 * run_t * sway + shake.x,
		HIP_Y - 0.055 * (1.0 - move_t) - 0.01 - 0.04 * run_t - 0.045 * smoothstep(3.0, 11.0, spd) - 0.06 * air_t + bob + 0.002 * breathe - squat * 0.85
			- 0.012 * jolt * sin(_time * 38.0) + shake.y,
		clampf((lean - 0.25) * 0.3, 0.0, 0.12))  # Becken etwas nach hinten, damit die Arme den Griff erreichen
	var pelvis_roll := 0.042 * run_t * sway
	# Der ganze Körper lehnt sich um die Füße nach vorn (nicht nur der Oberkörper): die Beine laufen schräg nach hinten
	body.rotation.x = -lean * 0.38
	hips.rotation = Vector3(-lean * 0.12 + 0.02 * run_t * cos(TAU * 2.0 * phase) * move_t, 0.07 * run_t * sin(TAU * phase) * move_t,
		pelvis_roll)
	spine.rotation = Vector3(-lean * 0.5 - 0.012 * breathe - 0.05 * jolt - squat * 0.5,
		-0.5 * hips.rotation.y - steer_smooth * 0.06, steer_smooth * 0.05 - pelvis_roll * 0.75)
	spine.scale = Vector3(1.0 + 0.006 * breathe, 1.0 + 0.003 * breathe, 1.0 + 0.01 * breathe)
	neck.rotation = Vector3(lean * 0.35, 0.0, 0.0)
	# Kopf bleibt ruhig: gleicht Rumpfneigung und Beckenkippen teilweise aus, schaut in die Kurve
	var glance := sin(_time * 0.45 + _idle_offset) * 0.22 * (1.0 - move_t) * (1.0 - ratio)
	head.rotation = Vector3(lean * 0.65 + 0.03 - 0.1 * air_t + 0.04 * jolt,
		-steer_smooth * 0.3 + glance, -(spine.rotation.z + pelvis_roll) * 0.45)
	head.position = Vector3(-shake.x * 0.6, HEAD_Y - shake.y * 0.6, 0.0)

	# --- IK: Arme zum Griff, Beine zum Boden ---
	var inv := global_transform.affine_inverse()
	var gb := global_transform.basis
	for i in 2:
		var s: float = -1.0 if i == 0 else 1.0
		var root_pos: Vector3 = inv * shoulders[i].global_position
		var grip: Vector3 = Vector3(s * 0.21, 0.985, 0.60)
		if model != null:
			var g: Node3D = model.grip_l if i == 0 else model.grip_r
			grip = inv * g.global_position
		# Ellbogen zeigen etwas nach außen, beim Lenken noch mehr
		var pole := Vector3(s * (0.55 + 0.25 * absf(steer_smooth)), -0.45, 0.75)
		# Handgelenk so setzen, dass der Griff in der Handfläche liegt (Handrahmen hängt vom Unterarm ab)
		var wrist := grip
		var res: Array = _ik2(root_pos, wrist, UPPER_ARM, FOREARM, pole)
		var ref_x := Vector3(1.0, 0.0, 0.0)
		for it in 3:
			var dd: Vector3 = ((res[1] as Vector3) - (res[0] as Vector3)).normalized()
			var hb := _basis_from_dir(dd, ref_x)
			var gp := Vector3(HAND_GRIP.x, HAND_GRIP.y, HAND_GRIP.z)
			wrist = grip - hb * gp
			res = _ik2(root_pos, wrist, UPPER_ARM, FOREARM, pole)
		var mid: Vector3 = res[0]
		var tip: Vector3 = res[1]
		var u_dir := (mid - root_pos).normalized()
		var l_dir := (tip - mid).normalized()
		_aim(arm_upper[i], gb * _basis_from_dir(u_dir, ref_x))
		_aim(arm_lower[i], gb * _basis_from_dir(l_dir, ref_x))
		_aim(hands[i], gb * _basis_from_dir(l_dir, ref_x))

		# Bein
		var ft := _foot_target(s, stride, duty, run_t, move_t, dirn, spd)
		var foot_pos: Vector3 = ft[0]
		var foot_pitch: float = ft[1]
		var hip_pos: Vector3 = inv * hip_joints[i].global_position
		var kpole := Vector3(s * 0.12, 0.05, -1.0)
		var lres := _ik2(hip_pos, foot_pos, THIGH, SHIN, kpole)
		var kmid: Vector3 = lres[0]
		var kend: Vector3 = lres[1]
		var t_dir := (kmid - hip_pos).normalized()
		var sh_dir := (kend - kmid).normalized()
		_aim(leg_upper[i], gb * _basis_from_dir(t_dir, ref_x))
		_aim(leg_lower[i], gb * _basis_from_dir(sh_dir, ref_x))
		# Fußspitzen leicht nach außen
		_aim(feet[i], gb * Basis(Vector3.UP, -s * 0.11 * (1.0 - air_t)) * Basis(Vector3.RIGHT, foot_pitch))


## Landung: Beine federn ein (strength = Aufprallgeschwindigkeit in m/s).
func on_landed(strength: float) -> void:
	squat_v += clampf(strength * 0.42, 0.35, 3.0)


## Absprung: kurzes Strecken.
func on_jump() -> void:
	squat_v -= 0.9


## Aufprall (z. B. gegen ein Regal): Oberkörper zuckt.
func on_impact(strength: float) -> void:
	jolt = clampf(strength / 9.0, 0.25, 1.0)


func _foot_target(s: float, stride: float, duty: float, run_t: float, move_t: float,
		dirn: float, spd: float) -> Array:
	# Stand
	var idle_pos := Vector3(s * 0.13, ANKLE_Y, 0.17 if s > 0.0 else -0.1)  # Schrittstellung: rechter Fuß hinten
	# Gehen/Laufen
	var t := fposmod(phase + (0.0 if s > 0.0 else 0.5), 1.0)
	var z := 0.0
	var y := 0.0
	var pitch := 0.0
	var lift := lerpf(0.10, 0.36, run_t)
	if t < duty:
		# Standphase: Fuß landet etwas vor der Hüfte, rollt über die Sohle und stößt sich hinter der Hüfte ab
		var u := t / duty
		z = lerpf(-stride * 0.42, stride * 0.58, u)
		pitch = lerpf(0.25, -0.65, smoothstep(0.5, 1.0, u))
		y = 0.012 * (1.0 - u) * run_t
	else:
		# Schwungphase: erst Ferse zum Gesäß (Knie knickt stark), dann Knie nach vorn und Fuß streckt sich zur Landung
		var u := (t - duty) / (1.0 - duty)
		var e := u * u * (3.0 - 2.0 * u)
		z = lerpf(stride * 0.58, -stride * 0.42, e)
		y = lift * sin(PI * pow(u, 0.72))
		pitch = lerpf(-0.75, 0.3, smoothstep(0.1, 0.95, u))
	var gait_pos := Vector3(s * lerpf(0.115, 0.085, run_t), ANKLE_Y + y, z * dirn)
	var pos := idle_pos.lerp(gait_pos, move_t)
	var pit := lerpf(0.0, pitch, move_t)
	# Luft: Beine anziehen
	var air_pos := Vector3(s * 0.11, ANKLE_Y + 0.27, -0.14 if s > 0.0 else -0.02)
	pos = pos.lerp(air_pos, air_t)
	pit = lerpf(pit, -0.45, air_t)
	return [pos, pit]


## Zwei-Knochen-IK. Rückgabe: [Gelenk (Ellbogen/Knie), Ende (Hand/Fuß)].
func _ik2(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := target - root
	var dist := clampf(d.length(), absf(l1 - l2) + 0.005, l1 + l2 - 0.002)
	var u := d.normalized() if d.length() > 1e-5 else Vector3.DOWN
	var x := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var pv := pole - u * pole.dot(u)
	pv = pv.normalized() if pv.length() > 1e-4 else Vector3.UP
	return [root + u * x + pv * h, root + u * dist]


## Basis, deren -Y-Achse in Richtung dir zeigt, +X möglichst entlang ref_x.
func _basis_from_dir(dir: Vector3, ref_x: Vector3) -> Basis:
	var y := -dir
	var x := ref_x - y * ref_x.dot(y)
	if x.length() < 1e-4:
		x = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


func _aim(node: Node3D, global_basis_wanted: Basis) -> void:
	node.global_transform = Transform3D(global_basis_wanted.orthonormalized(), node.global_position)


# --- Modell: Teile bauen (einmal, danach gemeinsam genutzt) -------------------

static func _bld(d: Dictionary, role: int) -> MeshBuilder:
	if not d.has(role):
		d[role] = MeshBuilder.new()
	return d[role]


static func _finish(d: Dictionary) -> Dictionary:
	var keys: Array = d.keys()
	keys.sort()
	var mesh := ArrayMesh.new()
	var roles: Array = []
	for r in keys:
		var mb: MeshBuilder = d[r]
		if mb.is_empty():
			continue
		mb.commit(mesh)
		roles.append(r)
	return {"mesh": mesh, "roles": roles}


static func _torso_rings() -> Array:
	# schlanker V-Oberkörper: schmale Taille, volle Brust, abfallende Schultern
	return [
		Vector4(-0.1205, 0.001, 0.001, 0.0),
		Vector4(-0.12, 0.164, 0.108, 0.0),
		Vector4(-0.10, 0.168, 0.111, 0.0),
		Vector4(-0.04, 0.154, 0.103, 0.0),
		Vector4(0.06, 0.147, 0.098, 0.0),
		Vector4(0.18, 0.159, 0.106, -0.004),
		Vector4(0.30, 0.18, 0.118, -0.010),
		Vector4(0.38, 0.19, 0.115, -0.006),
		Vector4(0.44, 0.194, 0.105, 0.0),
		Vector4(0.475, 0.176, 0.094, 0.0),
		Vector4(0.505, 0.122, 0.079, 0.0),
		Vector4(0.53, 0.07, 0.062, 0.0),
		Vector4(0.545, 0.062, 0.058, 0.0),
		Vector4(0.5455, 0.001, 0.001, 0.0),
	]


## Stoffwülste: zwischen y0 und y1 zusätzliche Ringe mit leicht schwankendem Radius (Knitter am Bund der Jacke).
static func _wrinkled(rings: Array, y0: float, y1: float, waves: int, amp: float) -> Array:
	var out: Array = []
	var inserted := false
	for r in rings:
		var v: Vector4 = r
		if v.x > y0 and v.x < y1:
			continue
		if v.x >= y1 and not inserted:
			inserted = true
			for k in range(waves * 4 + 1):
				var t := float(k) / float(waves * 4)
				var y := lerpf(y0, y1, t)
				var base := MeshBuilder.ring_at(rings, y)
				var mod := 1.0 + amp * sin(TAU * float(waves) * t) * sin(PI * t)
				out.append(Vector4(y, base.y * mod, base.z * mod, base.w))
		out.append(v)
	return out


## Ringe per Catmull-Rom glätten (jeder Abschnitt wird in per_seg Teile geteilt): runde statt kantige Übergänge.
static func _smooth_rings(rings: Array, per_seg: int = 3) -> Array:
	var n := rings.size()
	var out: Array = []
	for i in n - 1:
		var p0: Vector4 = rings[maxi(i - 1, 0)]
		var p1: Vector4 = rings[i]
		var p2: Vector4 = rings[i + 1]
		var p3: Vector4 = rings[mini(i + 2, n - 1)]
		for k in per_seg:
			var t := float(k) / float(per_seg)
			var t2 := t * t
			var t3 := t2 * t
			var v := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			v.y = maxf(v.y, 0.001)
			v.z = maxf(v.z, 0.001)
			out.append(v)
	out.append(rings[n - 1])
	return out


## Breite/Tiefe der Ringe skalieren (Schuhe, Körperteile).
static func _scaled(rings: Array, kx: float, kz: float) -> Array:
	var out: Array = []
	for r in rings:
		var v: Vector4 = r
		out.append(Vector4(v.x, v.y * kx, v.z * kz, v.w))
	return out


static func _skull_rings() -> Array:
	return [
		Vector4(-0.116, 0.002, 0.002, -0.050),
		Vector4(-0.112, 0.024, 0.032, -0.049),
		Vector4(-0.095, 0.046, 0.056, -0.040),
		Vector4(-0.068, 0.061, 0.074, -0.024),
		Vector4(-0.036, 0.072, 0.083, -0.012),
		Vector4(-0.012, 0.078, 0.09, -0.007),
		Vector4(0.000, 0.077, 0.093, -0.005),
		Vector4(0.032, 0.077, 0.095, -0.004),
		Vector4(0.063, 0.074, 0.093, 0.002),
		Vector4(0.090, 0.063, 0.086, 0.011),
		Vector4(0.108, 0.043, 0.069, 0.015),
		Vector4(0.117, 0.020, 0.040, 0.017),
		Vector4(0.1215, 0.002, 0.002, 0.017),
	]


## Glied mit eigenem Radienverlauf (Muskelform): radii von oben (Gelenk) nach unten.
## folds: [[Position 0..1 von oben, Breite, Stärke, Anzahl Falten], ...] – Stoffwülste (Ellbogen, Knie, Saum).
static func _limb(length: float, radii: Array, flat: float = 0.93, folds: Array = []) -> Array:
	var n := radii.size()
	var rb: float = radii[n - 1]
	var rings: Array = []
	for k in 6:
		var a := -PI * 0.5 + (PI * 0.5) * float(k) / 5.0
		rings.append(Vector4(-length + rb * sin(a), rb * cos(a), rb * cos(a) * flat, 0.0))
	if folds.is_empty():
		for i in range(n - 2, 0, -1):
			var r: float = radii[i]
			rings.append(Vector4(-length * float(i) / float(n - 1), r, r * flat, 0.0))
	else:
		var samples := 18
		for k in range(samples, 0, -1):
			var t := float(k) / float(samples + 1)  # 0 oben .. 1 unten
			var fi := t * float(n - 1)
			var i0 := mini(int(floor(fi)), n - 2)
			var r := lerpf(float(radii[i0]), float(radii[i0 + 1]), fi - float(i0))
			var mod := 1.0
			for f in folds:
				var dd: float = (t - float(f[0])) / float(f[1])
				mod += float(f[2]) * exp(-dd * dd) * sin(PI * float(f[3]) * dd)
			rings.append(Vector4(-length * t, r * mod, r * mod * flat, 0.0))
	var r0: float = radii[0]
	for k in 6:
		var a := (PI * 0.5) * float(k) / 5.0
		rings.append(Vector4(r0 * sin(a), r0 * cos(a), r0 * cos(a) * flat, 0.0))
	return rings


## Hand im Griff: Handfläche, Handrücken, vier Finger und Daumen, die sich um den Griff legen.
## Handrahmen: -Y zeigt zu den Fingerspitzen, +Z zur Handfläche, Griffmitte bei HAND_GRIP.
static func _build_hand(d: Dictionary, s: float) -> void:
	var R = Role
	# Handfläche und Handrücken
	_bld(d, R.GLOVE).add_ellipsoid(Vector3(0.0, -0.046, 0.003), Vector3(0.042, 0.05, 0.0155), Basis.IDENTITY, 20, 8)
	_bld(d, R.GLOVE).add_ellipsoid(Vector3(0.0, -0.05, -0.0105), Vector3(0.04, 0.047, 0.0125), Basis.IDENTITY, 18, 7)
	# Handschuh-Stulpe am Handgelenk
	var gauntlet: Array = [
		Vector4(0.0, 0.04, 0.037, 0.0),
		Vector4(0.055, 0.0365, 0.034, 0.0),
		Vector4(0.1, 0.041, 0.038, 0.0),
	]
	_bld(d, R.GLOVE).add_loft(gauntlet, Transform3D.IDENTITY, 20)
	_bld(d, R.DARK).add_ellipsoid(Vector3(0.0, 0.032, 0.0), Vector3(0.0485, 0.011, 0.0445), Basis.IDENTITY, 18, 4)
	# Finger: Zeigefinger (innen, beim Daumen) bis kleiner Finger (außen)
	var yc := HAND_GRIP.y
	var zc := HAND_GRIP.z
	var end_deg: Array[float] = [40.0, 32.0, 42.0, 78.0]
	var thick: Array[float] = [0.0105, 0.0108, 0.0102, 0.0092]
	for k in 4:
		var xk := s * (-0.0295 + 0.0197 * float(k))
		var pts := PackedVector3Array()
		pts.push_back(Vector3(xk, -0.075, 0.0))
		var deg := 280.0
		var splay := s * (-0.0035 + 0.0023 * float(k))
		while deg >= end_deg[k] - 0.01:
			var ang := deg_to_rad(deg)
			pts.push_back(Vector3(xk + splay, yc + GRIP_R * cos(ang), zc + GRIP_R * sin(ang)))
			deg -= 40.0
		_bld(d, R.GLOVE).add_polyline_tube(pts, thick[k], 7)
		var last: Vector3 = pts[pts.size() - 1]
		_bld(d, R.GLOVE).add_ellipsoid(last, Vector3(thick[k], thick[k], thick[k]) * 1.02, Basis.IDENTITY, 8, 4)
		# Fingerknöchel
		_bld(d, R.GLOVE).add_ellipsoid(Vector3(xk, -0.081, -0.006), Vector3(0.0125, 0.0125, 0.0115), Basis.IDENTITY, 8, 4)
	# Daumen: kommt von der Innenseite, legt sich unter den Griff
	var xt := -s * 0.044
	var tp := PackedVector3Array()
	tp.push_back(Vector3(xt, -0.018, 0.008))
	tp.push_back(Vector3(xt - s * 0.002, -0.04, 0.02))
	for deg2 in [35.0, 75.0, 115.0, 150.0]:
		var ang2 := deg_to_rad(deg2)
		tp.push_back(Vector3(xt + s * 0.006, yc + (GRIP_R + 0.009) * cos(ang2), zc + (GRIP_R + 0.009) * sin(ang2)))
	_bld(d, R.GLOVE).add_polyline_tube(tp, 0.0118, 7)
	var tl: Vector3 = tp[tp.size() - 1]
	_bld(d, R.GLOVE).add_ellipsoid(tl, Vector3(0.0118, 0.0118, 0.0118), Basis.IDENTITY, 8, 4)
	_bld(d, R.GLOVE).add_ellipsoid(Vector3(xt, -0.03, 0.004), Vector3(0.017, 0.028, 0.014), Basis.IDENTITY, 10, 5)


static func _build_parts() -> void:
	var R = Role
	# --- Becken (Hose + Gürtel + Scanner) ---
	var d := {}
	var pelvis_rings: Array = [
		Vector4(-0.145, 0.001, 0.001, 0.0),
		Vector4(-0.14, 0.07, 0.065, 0.0),
		Vector4(-0.115, 0.135, 0.092, 0.0),
		Vector4(-0.08, 0.158, 0.101, 0.0),
		Vector4(-0.02, 0.16, 0.1, 0.0),
		Vector4(0.04, 0.154, 0.096, 0.0),
		Vector4(0.065, 0.02, 0.02, 0.0),
	]
	_bld(d, R.PANTS).add_loft(_smooth_rings(_scaled(pelvis_rings, 0.95, 0.98), 3), Transform3D.IDENTITY, 32, 2.0)
	_bld(d, R.DARK).add_loft(MeshBuilder.band_rings(_scaled(pelvis_rings, 0.95, 0.98), -0.07, -0.045, 0.004, 2), Transform3D.IDENTITY, 32, 2.0)
	_bld(d, R.REFLECT).add_ellipsoid(Vector3(0.0, -0.058, -0.103), Vector3(0.018, 0.013, 0.005), Basis.IDENTITY, 12, 4)
	_bld(d, R.DARK).add_ellipsoid(Vector3(0.172, -0.085, -0.03), Vector3(0.017, 0.05, 0.028), Basis.IDENTITY, 12, 5)
	_bld(d, R.SCREEN).add_box(Vector3(0.188, -0.072, -0.03), Vector3(0.0035, 0.042, 0.034))
	_parts["pelvis"] = _finish(d)

	# --- Oberkörper: Jacke ---
	d = {}
	var base_torso := _scaled(_torso_rings(), 1.09, 1.2)
	# Saum liegt eng an der Hüfte an (kein ausgestellter "Rock")
	# Der Saum läuft nach unten nach innen in die Hose (liegt innerhalb der Hüfte), damit keine Platte absteht
	# Der Jackenboden ist OFFEN (kein Deckel): die Jacke ist nur ein Schlauch bis zur Hüfte. Ein Deckel unten würde als
	# flache Scheibe unter dem Shirt abstehen, weil die Jacke breiter ist als die Hose.
	base_torso.pop_front()  # winziger Abschlussring unten
	base_torso.push_front(Vector4(-0.15, 0.172, 0.122, 0.0))
	var torso := _smooth_rings(_wrinkled(base_torso, -0.1, 0.05, 3, 0.012), 3)
	_bld(d, R.JACKET).add_loft(torso, Transform3D.IDENTITY, 44, 2.0)
	# dunkler Saum und Schulterpasse (zweifarbige Arbeitsjacke)
	# Schulterpasse und Brustpartie in hellerem Ton, unten bleibt die Jacke einfarbig (kein Streifen)
	_bld(d, R.PANEL).add_loft(MeshBuilder.band_rings(torso, 0.33, 0.5, 0.0035, 5), Transform3D.IDENTITY, 44, 2.0)
	# flacher Jackenkragen, der den Hals frei lässt (statt hohem Wulst)
	var collar: Array = [
		Vector4(0.495, 0.088, 0.078, 0.0),
		Vector4(0.52, 0.074, 0.068, 0.004),
		Vector4(0.533, 0.066, 0.062, 0.006),
		Vector4(0.535, 0.058, 0.055, 0.006),
		Vector4(0.52, 0.056, 0.052, 0.004),
		Vector4(0.495, 0.058, 0.054, 0.002),
	]
	_bld(d, R.JACKET).add_loft(collar, Transform3D.IDENTITY, 32, 2.0)
	_bld(d, R.REFLECT).add_loft(MeshBuilder.band_rings(torso, 0.085, 0.108, 0.0035, 2), Transform3D.IDENTITY, 44, 2.2)
	_bld(d, R.REFLECT).add_loft(MeshBuilder.band_rings(torso, 0.2, 0.223, 0.0035, 2), Transform3D.IDENTITY, 44, 2.2)
	var zip := PackedVector3Array()
	for k in 16:
		var y := lerpf(-0.11, 0.52, float(k) / 15.0)
		var r := MeshBuilder.ring_at(torso, y)
		zip.push_back(Vector3(0.0, y, r.w - r.z + 0.001))
	_bld(d, R.DARK).add_polyline_tube(zip, 0.0045, 6)
	# Seitentaschen
	for s in [-1.0, 1.0]:
		_bld(d, R.TRIM).add_ellipsoid(Vector3(s * 0.07, -0.02, -0.103), Vector3(0.045, 0.034, 0.009), Basis(Vector3(0, 0, 1), s * -0.15), 12, 4)
	# gerollte Kapuze im Nacken und Mittelnaht am Rücken
	_bld(d, R.JACKET).add_ellipsoid(Vector3(0.0, 0.49, 0.082), Vector3(0.056, 0.02, 0.028), Basis.IDENTITY, 18, 6)
	_bld(d, R.TRIM).add_ellipsoid(Vector3(0.0, 0.5, 0.093), Vector3(0.044, 0.008, 0.014), Basis.IDENTITY, 14, 4)
	var seam := PackedVector3Array()
	for k in 14:
		var y2 := lerpf(-0.1, 0.44, float(k) / 13.0)
		var r2 := MeshBuilder.ring_at(torso, y2)
		seam.push_back(Vector3(0.0, y2, r2.w + r2.z + 0.0012))
	_bld(d, R.DARK).add_polyline_tube(seam, 0.0035, 5)
	_parts["torso"] = _finish(d)

	# --- Hals ---
	d = {}
	var neck_rings: Array = [
		Vector4(-0.03, 0.001, 0.001, 0.0),
		Vector4(-0.02, 0.052, 0.05, 0.0),
		Vector4(0.06, 0.046, 0.048, 0.0),
		Vector4(0.11, 0.045, 0.047, -0.004),
		Vector4(0.112, 0.001, 0.001, -0.004),
	]
	_bld(d, R.SKIN).add_loft(neck_rings, Transform3D.IDENTITY, 24, 2.0)
	_parts["neck"] = _finish(d)

	# --- Kopf ---
	d = {}
	var skull := _skull_rings()
	_bld(d, R.SKIN).add_loft(skull, Transform3D.IDENTITY, 40, 2.0)
	_parts["head"] = _finish(d)

	d = {}
	for s in [-1.0, 1.0]:
		_bld(d, R.EYE_W).add_ellipsoid(Vector3(s * 0.032, 0.012, -0.0865), Vector3(0.0155, 0.0118, 0.0095), Basis.IDENTITY, 14, 6)
		_bld(d, R.IRIS).add_ellipsoid(Vector3(s * 0.0325, 0.012, -0.0932), Vector3(0.0075, 0.0075, 0.0042), Basis.IDENTITY, 12, 5)
		_bld(d, R.SKIN).add_ellipsoid(Vector3(s * 0.032, 0.0215, -0.0855), Vector3(0.0155, 0.0055, 0.0085), Basis.IDENTITY, 12, 4)
		_bld(d, R.SKIN).add_ellipsoid(Vector3(s * 0.032, 0.0025, -0.0855), Vector3(0.0145, 0.0045, 0.0075), Basis.IDENTITY, 12, 4)
		_bld(d, R.BROW).add_tube(Vector3(s * 0.014, 0.0365, -0.0955), Vector3(s * 0.052, 0.0395, -0.0745), 0.0044, 0.0034, 8, true)
		_bld(d, R.SKIN).add_ellipsoid(Vector3(s * 0.0775, -0.006, 0.004), Vector3(0.0085, 0.026, 0.017), Basis.IDENTITY, 12, 6)
		_bld(d, R.HAIR).add_ellipsoid(Vector3(s * 0.0715, 0.012, -0.012), Vector3(0.008, 0.03, 0.02), Basis.IDENTITY, 10, 5)
		_bld(d, R.SKIN).add_ellipsoid(Vector3(s * 0.0105, -0.039, -0.0985), Vector3(0.0075, 0.0085, 0.0085), Basis.IDENTITY, 10, 5)
	_bld(d, R.SKIN).add_ellipsoid(Vector3(0.0, -0.02, -0.0985), Vector3(0.0085, 0.024, 0.0115), Basis(Vector3.RIGHT, 0.12), 12, 6)
	_bld(d, R.SKIN).add_ellipsoid(Vector3(0.0, -0.037, -0.1055), Vector3(0.0105, 0.0095, 0.0095), Basis.IDENTITY, 12, 5)
	# Gesichtsformen: Stirn-/Brauenwulst, Nasenrücken, Wangenknochen, Kinn, Unterkieferlinie
	_bld(d, R.SKIN).add_ellipsoid(Vector3(0.0, 0.037, -0.0925), Vector3(0.05, 0.008, 0.01), Basis(Vector3.RIGHT, 0.15), 18, 5)
	_bld(d, R.SKIN).add_tube(Vector3(0.0, 0.026, -0.093), Vector3(0.0, -0.028, -0.1065), 0.0105, 0.0125, 8, true)
	_bld(d, R.SKIN).add_ellipsoid(Vector3(0.0, -0.054, -0.0925), Vector3(0.02, 0.0105, 0.012), Basis.IDENTITY, 12, 4)
	_bld(d, R.SKIN).add_ellipsoid(Vector3(0.0, -0.091, -0.071), Vector3(0.024, 0.016, 0.013), Basis(Vector3.RIGHT, 0.2), 14, 5)
	for fs in [-1.0, 1.0]:
		_bld(d, R.BROW).add_tube(Vector3(fs * 0.01, 0.0415, -0.099), Vector3(fs * 0.056, 0.0445, -0.083), 0.0062, 0.0046, 8, true)
		_bld(d, R.BROW).add_ellipsoid(Vector3(fs * 0.032, 0.0205, -0.0892), Vector3(0.0155, 0.0022, 0.005), Basis.IDENTITY, 10, 3)
	_bld(d, R.LIP).add_ellipsoid(Vector3(0.0, -0.0615, -0.0925), Vector3(0.0195, 0.0042, 0.0046), Basis.IDENTITY, 14, 5)
	_bld(d, R.LIP).add_ellipsoid(Vector3(0.0, -0.0695, -0.0915), Vector3(0.0165, 0.0048, 0.0048), Basis.IDENTITY, 14, 5)
	# Haare: Hinterkopf und Nacken unter der Mütze, kurzer Haaransatz (Fade), Koteletten
	_bld(d, R.HAIR).add_ellipsoid(Vector3(0.0, -0.004, 0.036), Vector3(0.0715, 0.063, 0.062), Basis.IDENTITY, 28, 10)
	_bld(d, R.HAIR).add_ellipsoid(Vector3(0.0, -0.058, 0.052), Vector3(0.05, 0.022, 0.034), Basis.IDENTITY, 18, 6)
	for hs in [-1.0, 1.0]:
		_bld(d, R.HAIR).add_ellipsoid(Vector3(hs * 0.066, 0.0, -0.034), Vector3(0.0105, 0.034, 0.014), Basis(Vector3(0, 0, 1), hs * 0.1), 10, 5)
		_bld(d, R.BROW).add_ellipsoid(Vector3(hs * 0.032, 0.0225, -0.0887), Vector3(0.0165, 0.0017, 0.006), Basis.IDENTITY, 12, 3)
		_bld(d, R.BROW).add_ellipsoid(Vector3(hs * 0.0325, 0.012, -0.0969), Vector3(0.0036, 0.0036, 0.0018), Basis.IDENTITY, 8, 3)
		_bld(d, R.SCREEN).add_ellipsoid(Vector3(hs * 0.0325 + 0.0026, 0.0152, -0.0966), Vector3(0.0013, 0.0013, 0.0008), Basis.IDENTITY, 6, 3)
		_bld(d, R.LIP).add_ellipsoid(Vector3(hs * 0.0752, -0.006, -0.0015), Vector3(0.0032, 0.016, 0.009), Basis.IDENTITY, 8, 4)
		_bld(d, R.DARK).add_ellipsoid(Vector3(hs * 0.0082, -0.0455, -0.1032), Vector3(0.0042, 0.0028, 0.004), Basis.IDENTITY, 8, 3)
	_parts["face_details"] = _finish(d)

	# Mütze
	d = {}
	var cap_rings: Array = MeshBuilder.band_rings(skull, 0.036, 0.117, 0.0065, 10)
	cap_rings.append(Vector4(0.1255, 0.002, 0.002, 0.017))
	_bld(d, R.JACKET).add_loft(cap_rings, Transform3D.IDENTITY, 40, 2.0)
	_bld(d, R.JACKET).add_ellipsoid(Vector3(0.0, 0.036, -0.108), Vector3(0.064, 0.0045, 0.062), Basis(Vector3.RIGHT, -0.2), 24, 6)
	_bld(d, R.TRIM).add_loft(MeshBuilder.band_rings(skull, 0.036, 0.046, 0.0085, 2), Transform3D.IDENTITY, 40, 2.0)
	_bld(d, R.REFLECT).add_ellipsoid(Vector3(0.0, 0.07, -0.0985), Vector3(0.02, 0.011, 0.004), Basis(Vector3.RIGHT, 0.12), 12, 4)
	_bld(d, R.TRIM).add_ellipsoid(Vector3(0.0, 0.1235, 0.017), Vector3(0.011, 0.007, 0.011), Basis.IDENTITY, 8, 3)
	_parts["cap"] = _finish(d)

	# --- Arme ---
	for i in 2:
		var s: float = -1.0 if i == 0 else 1.0
		var tag := "L" if i == 0 else "R"
		d = {}
		var up_rings := _limb(UPPER_ARM, [0.064, 0.06, 0.054, 0.048, 0.044], 0.95, [[0.9, 0.09, 0.045, 3.0]])
		_bld(d, R.JACKET).add_loft(up_rings, Transform3D.IDENTITY, 28)
		_bld(d, R.REFLECT).add_loft(MeshBuilder.band_rings(up_rings, -0.185, -0.162, 0.0032, 2), Transform3D.IDENTITY, 28)
		_parts["arm_upper_" + tag] = _finish(d)

		d = {}
		var lo_rings := _limb(FOREARM, [0.046, 0.05, 0.044, 0.038, 0.035], 0.93, [[0.1, 0.1, 0.05, 3.0]])
		_bld(d, R.TRIM).add_loft(lo_rings, Transform3D.IDENTITY, 28)
		_bld(d, R.JACKET).add_loft(MeshBuilder.band_rings(lo_rings, -0.09, -0.02, 0.0035, 4), Transform3D.IDENTITY, 28)
		_bld(d, R.DARK).add_loft(MeshBuilder.band_rings(lo_rings, -0.262, -0.222, 0.0035, 2), Transform3D.IDENTITY, 28)
		_parts["arm_lower_" + tag] = _finish(d)

		d = {}
		_build_hand(d, s)
		_parts["glove_" + tag] = _finish(d)

		# --- Beine ---
		d = {}
		var th_rings := _limb(THIGH, [0.082, 0.095, 0.09, 0.078, 0.068], 0.98, [[0.5, 0.2, 0.02, 2.0], [0.92, 0.07, 0.04, 3.0]])
		_bld(d, R.PANTS).add_loft(th_rings, Transform3D.IDENTITY, 28)
		_bld(d, R.PANTS).add_ellipsoid(Vector3(s * 0.092, -0.2, -0.002), Vector3(0.024, 0.08, 0.056), Basis(Vector3(0, 0, 1), s * 0.05), 14, 6)
		_bld(d, R.DARK).add_ellipsoid(Vector3(s * 0.098, -0.15, -0.002), Vector3(0.004, 0.011, 0.034), Basis.IDENTITY, 8, 3)
		_parts["leg_upper_" + tag] = _finish(d)

		d = {}
		var sn_rings := _limb(SHIN, [0.07, 0.074, 0.07, 0.058, 0.05, 0.05, 0.058, 0.056], 0.98, [[0.06, 0.07, 0.04, 3.0], [0.86, 0.1, 0.05, 3.0]])
		_bld(d, R.PANTS).add_loft(sn_rings, Transform3D.IDENTITY, 28)
		_bld(d, R.REFLECT).add_loft(MeshBuilder.band_rings(sn_rings, -0.345, -0.322, 0.0035, 2), Transform3D.IDENTITY, 28)
		_bld(d, R.TRIM).add_loft(MeshBuilder.band_rings(sn_rings, -0.405, -0.37, 0.004, 3), Transform3D.IDENTITY, 28)
		_parts["leg_lower_" + tag] = _finish(d)

		# Schuh
		d = {}
		var rot := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		var upper_rings: Array = [
			Vector4(-0.078, 0.002, 0.002, -0.02),
			Vector4(-0.074, 0.03, 0.034, -0.018),
			Vector4(-0.055, 0.037, 0.043, -0.016),
			Vector4(-0.02, 0.039, 0.046, -0.015),
			Vector4(0.03, 0.043, 0.039, -0.021),
			Vector4(0.09, 0.046, 0.03, -0.03),
			Vector4(0.15, 0.043, 0.024, -0.036),
			Vector4(0.195, 0.034, 0.018, -0.042),
			Vector4(0.222, 0.018, 0.012, -0.047),
			Vector4(0.23, 0.002, 0.003, -0.049),
		]
		_bld(d, R.SHOE).add_loft(_smooth_rings(_scaled(upper_rings, 1.12, 1.14), 2), rot, 28, 2.0)
		var sole_rings: Array = [
			Vector4(-0.082, 0.002, 0.002, -0.0725),
			Vector4(-0.077, 0.034, 0.02, -0.065),
			Vector4(-0.02, 0.044, 0.02, -0.065),
			Vector4(0.12, 0.048, 0.02, -0.064),
			Vector4(0.2, 0.039, 0.02, -0.06),
			Vector4(0.238, 0.018, 0.017, -0.054),
			Vector4(0.2405, 0.002, 0.002, -0.052),
		]
		_bld(d, R.SOLE).add_loft(_scaled(sole_rings, 1.12, 1.35), rot, 28, 2.2)
		var lace_y: Array[float] = [0.027, 0.0166, 0.0037, -0.0078]
		for k in 4:
			var dd := 0.045 * float(k)
			_bld(d, R.REFLECT).add_tube(Vector3(-0.017, lace_y[k], -dd), Vector3(0.017, lace_y[k], -dd), 0.0032, 0.0032, 6, true)
		_parts["shoe_" + tag] = _finish(d)
