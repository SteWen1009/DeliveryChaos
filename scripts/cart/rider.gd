class_name Rider
extends Node3D
## Der Bombenkurier, als Mann oder Frau: fotogescannte Arbeiter (Microsoft Rocketbox, MIT-Lizenz) mit Warnweste in
## Spielerfarbe und auf Wunsch einer Kopfbedeckung (Hats).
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
const FOOT_Y := 0.088  ## Knöchelhöhe beim Stehen

const FILES: Array = [["res://assets/rider/", "man.fbx"], ["res://assets/rider_f/", "woman.fbx"]]
## Sitz der Kopfbedeckung in Ruhehaltung (Raum des Skeletts): Ursprung mitten im Kopf auf Höhe der Augenlider, y oben, z zum Gesicht
const HAT_SEAT: Array = [[Vector3(0.0, 1.648342, 0.033651), 1.0], [Vector3(0.0, 1.577326, -0.037877), 1.043]]

static var _kit: Array[Dictionary] = [{}, {}]  ## je Mann/Frau: scene, skin, body, head, hair
static var _lib: AnimationLibrary

var model: Vehicle  ## liefert Griffpunkte und Standplatz zum Mitfahren
var head: Node3D  ## Kopfposition und -richtung (Ego-Kamera)
var phase: float = 0.0
var slip: float = 0.0  ## 1 = blankes Eis: Beim Anschieben laufen die Beine auf der Stelle
var side_speed: float = 0.0  ## seitliches Tempo am Standplatz (m/s, + = rechts)
var climb: float = 0.0  ## senkrechtes Tempo (m/s)
var gas: float = 0.0  ## Gas -1 .. 1
var boosting: bool = false

var _who: int = 0  ## 0 = Mann, 1 = Frau
var _sk: Skeleton3D
var _mat: ShaderMaterial
var _face: ShaderMaterial
var _strands: ShaderMaterial  ## lange Haare (nur Frau)
var _hat: Hat
var _hat_id: int = 0
var _hat_rest := Transform3D.IDENTITY  ## vom Kopfknochen zum Sitz der Kopfbedeckung
var _head_mi: MeshInstance3D
var _hair_mi: MeshInstance3D
var _head_shown: bool = true
var _color := Color(0.14, 0.4, 0.9)
var _b: Dictionary = {}  ## Name ohne "Bip01 " -> Knochennummer
var _rest: Dictionary = {}
var _len: Dictionary = {}
var _tracks: Dictionary = {}  ## Aufnahme -> [[Spur, Knochen, Dreh?]...]
var _hand_k: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## Ellbogenrichtung im Handrahmen (unverdrehter Unterarm)

var _time: float = 0.0
var _off: float = 0.0
var _speed: float = 0.0
var _spin: float = 0.0
var _prev_speed: float = 0.0
var _accel: float = 0.0
var _steer: float = 0.0
var _lean: float = 0.1
var _ride: float = 0.0
var _air: float = 0.0
var _squat: float = 0.0
var _squat_v: float = 0.0
var _jolt: float = 0.0
var _jolt_v: float = 0.0
var _side: float = 0.0
var _dir: float = 1.0
var _warp: float = 0.0  ## Laufrichtung gegen die Blickrichtung (+ = nach links)
var _skid: float = 0.0
var _push: float = 0.0
var _kick: float = 0.0  ## Roller-Tritt 0..1
var _cheer: float = 0.0
var _blink: float = 0.0
var _blink_t: float = 2.0
var _riding: bool = false


func _init(woman: bool = false) -> void:
	name = "Rider"
	_who = 1 if woman else 0
	_load_shared(_who)
	var kit := _kit[_who]
	_off = randf() * 8.0
	var man := Node3D.new()  # Die Vorlage schaut nach +Z, das Spiel nach -Z
	man.rotation.y = PI
	add_child(man)
	var src := (kit["scene"] as PackedScene).instantiate()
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
		_mat.set_shader_parameter(k[0], load("%s%s.jpg" % [FILES[_who][0], k[1]]))
	_mat.set_shader_parameter("gloves", woman)
	_add_mesh(kit["body"], [_mat])
	_face = ShaderMaterial.new()
	_face.shader = load("res://shaders/face_glow.gdshader" if Settings.lvl("shadow") >= 2 else "res://shaders/face.gdshader")
	_face.set_shader_parameter("alb", load(str(FILES[_who][0]) + "head_c.jpg"))
	_face.set_shader_parameter("nrm", load(str(FILES[_who][0]) + "head_n.jpg"))
	_head_mi = _add_mesh(kit["head"], [_face])
	if woman:
		_strands = ShaderMaterial.new()
		_strands.shader = load("res://shaders/hair.gdshader")
		_strands.set_shader_parameter("alb", load(str(FILES[1][0]) + "hair.png"))
		_hair_mi = _add_mesh(kit["hair"], [_strands])
	set_skin(SkinTone.DEFAULT)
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
			if bi >= 0 and (bi == 0 or an.track_get_type(t) == Animation.TYPE_ROTATION_3D):
				list.append([t, bi, an.track_get_type(t) == Animation.TYPE_ROTATION_3D])
		_tracks[clip] = list
	var seat: Array = HAT_SEAT[_who]
	_hat_rest = _sk.get_bone_global_rest(_b["Head"]).affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * float(seat[1])), seat[0])
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.66, -0.05)
	add_child(head)
	_curl_fingers()
	set_color(_color)


static func _load_shared(who: int) -> void:
	var kit := _kit[who]
	if not kit.is_empty():
		return
	var dir: String = FILES[who][0]
	kit["scene"] = load(dir + str(FILES[who][1]))
	_lib = load(MOVES)
	var n := (kit["scene"] as PackedScene).instantiate()
	var mi: MeshInstance3D
	for m in n.find_children("*", "MeshInstance3D", true, false):
		mi = m
	kit["skin"] = mi.skin
	# Kopf getrennt vom Körper: In der Ego-Ansicht wirft er nur Schatten. Der Helm der Vorlage (Netz 2) ist eine Kopfbedeckung wie jede andere.
	# Bei der Frau kommen Körper, Kopf und Haare aus dem eigenen Netz (tools/frau_bauen.gd), aus der FBX-Datei nur das Skelett.
	var from: Mesh = load(dir + "woman.res") if who == 1 else mi.mesh
	for s in (3 if who == 1 else 2):
		var part := ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, from.surface_get_arrays(s))
		kit[["body", "head", "hair"][s]] = part
	n.free()


func _add_mesh(mesh: Mesh, mats: Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = _kit[_who]["skin"]
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	mi.extra_cull_margin = 0.6
	_sk.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi


func set_color(c: Color) -> void:
	_color = c
	_mat.set_shader_parameter("tint", c)
	if _hat != null:
		_hat.set_color(c)


func get_color() -> Color:
	return _color


## Hautfarbe (Nummer aus SkinTone).
func set_skin(i: int) -> void:
	_face.set_shader_parameter("tone", SkinTone.factor(i, _who))
	_face.set_shader_parameter("hair", SkinTone.hair(i))
	if _strands != null:
		_strands.set_shader_parameter("hair", SkinTone.hair(i))


## Kopf in der Ego-Ansicht unsichtbar machen (wirft weiter Schatten).
func set_head_visible(v: bool) -> void:
	_head_shown = v
	_head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if v \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if _hair_mi != null:
		_hair_mi.cast_shadow = _head_mi.cast_shadow
	if _hat != null:
		_hat.visible = v


## Kopfbedeckung aufsetzen (Nummer aus Hats.LIST, 0 = keine).
func set_hat(id: int) -> void:
	if id == _hat_id and (_hat != null or id == 0):
		return
	_hat_id = id
	if _hat != null:
		_hat.queue_free()
		_hat = null
	# Unter Löwenkopf, Discokugel und Co. schrumpft der Kopf in den Kragen, der Hals bleibt
	_sk.set_bone_pose_scale(_b["Head"], Vector3.ONE * (0.42 if Hats.hides_head(id) else 1.0))
	if id == 0:
		return
	_hat = Hats.make(id)
	_hat.set_color(_color)
	_hat.visible = _head_shown
	_sk.add_child(_hat)
	_place_hat()


func _place_hat() -> void:
	if _hat != null:
		var h := _sk.get_bone_global_pose(_b["Head"])
		_hat.transform = Transform3D(h.basis.orthonormalized(), h.origin) * _hat_rest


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

## Wie weit die Figur gerade auf dem Wagen steht (0 = läuft, 1 = fährt mit).
func ride_amount() -> float:
	return smoothstep(0.0, 1.0, _ride)


## Bremsen mit den Füßen (0..1).
## Lage eines Schuhs in der Welt (0 = links, 1 = rechts): Mitte der Sohle, z zeigt zur Spitze.
func foot_transform(i: int) -> Transform3D:
	var s := "L" if i == 0 else "R"
	var g := _sk.global_transform * _sk.get_bone_global_pose(_b[s + " Foot"])
	var t := (_sk.global_transform * _sk.get_bone_global_pose(_b[s + " Toe0"])).origin
	var d := (t - g.origin).normalized()
	return Transform3D(Basis(Vector3.UP.cross(d).normalized(), Vector3.UP, d), g.origin.lerp(t, 0.55))


func skid_amount() -> float:
	return _skid


## Jubel nach einer Lieferung: Faust hoch.
func cheer(big: bool = false) -> void:
	_cheer = 1.35 if big else 0.95


## fwd_speed: Tempo in Fahrtrichtung (m/s, negativ = rückwärts), steer_in: Lenkeinschlag -1 .. 1.
## Zusätzlich liest die Pose side_speed, climb, gas und boosting.
func update_pose(dt: float, fwd_speed: float, on_ground: bool, steer_in: float = 0.0, braking: bool = false) -> void:
	_time += dt
	var instant := dt <= 0.001
	_speed = fwd_speed if instant else lerpf(_speed, fwd_speed, 1.0 - exp(-14.0 * dt))
	_side = side_speed if instant else lerpf(_side, side_speed, 1.0 - exp(-10.0 * dt))
	_steer = lerpf(_steer, steer_in, 1.0 - exp(-8.0 * dt))
	_air = move_toward(_air, 0.0 if on_ground else 1.0, dt * (7.0 if not on_ground else 6.0))
	var acc := (fwd_speed - _prev_speed) / maxf(dt, 0.0001)
	_prev_speed = fwd_speed
	_accel = lerpf(_accel, clampf(acc, -25.0, 25.0), 1.0 - exp(-6.0 * dt))
	_squat_v += (-170.0 * _squat - 15.0 * _squat_v) * dt
	_squat = clampf(_squat + _squat_v * dt, -0.05, 0.30)
	_jolt_v += (-_jolt * 150.0 - _jolt_v * 13.0) * dt
	_jolt = clampf(_jolt + _jolt_v * dt, -0.4, 1.0)
	_cheer = maxf(_cheer - dt, 0.0)
	if fwd_speed > RIDE_IN:
		_riding = true
	elif fwd_speed < RIDE_OUT:
		_riding = false
	_ride = move_toward(_ride, 1.0 if _riding or not on_ground else 0.0, dt * (6.5 if not on_ground else 3.4))
	var ride := smoothstep(0.0, 1.0, _ride)

	# Laufrichtung: Beim Drehen auf der Stelle und Rangieren geht er seitlich mit, statt über den Boden zu gleiten
	var back := -1.0 if _speed < -0.35 or (_speed < 0.0 and _dir < 0.0) else 1.0
	_dir = back
	var side := _side * (1.0 - ride)
	var spd := Vector2(_speed, side).length() if absf(_speed) < 9.0 else absf(_speed)
	_spin = lerpf(_spin, slip * maxf(gas, 0.0) * (1.0 - ride) if on_ground else 0.0, 1.0 - exp(-7.0 * dt))
	spd = maxf(spd, 7.5 * _spin)
	var warp_goal := 0.0
	if spd > 0.25:
		warp_goal = clampf(atan2(-side * back, maxf(_speed * back, 0.0)), -1.35, 1.35)
	warp_goal *= 1.0 - _spin
	_warp = warp_goal if instant else lerp_angle(_warp, warp_goal, 1.0 - exp(-9.0 * dt))

	# Bremsen: Fersen in den Boden stemmen und rutschen
	var skid_on := braking and fwd_speed > 2.2 and on_ground and _ride < 0.5
	_skid = move_toward(_skid, 1.0 if skid_on else 0.0, dt * (7.0 if skid_on else 4.5))
	var skid := smoothstep(0.0, 1.0, _skid)
	# Kräftiges Anschieben aus dem Stand und beim Boost
	var push_goal := clampf(_accel / 7.0, 0.0, 1.0) * (1.0 - smoothstep(4.0, 10.0, spd)) * (1.0 if gas > 0.1 and _dir > 0.0 else 0.0)
	_push = lerpf(_push, maxf(push_goal, 0.6 if boosting else 0.0), 1.0 - exp(-7.0 * dt))

	# Takt: Schritte pro Sekunde wie in der Aufnahme, bei hohem Tempo gedeckelt (sonst Zeichentrick)
	var cyc: float
	if spd < 1.4:
		cyc = lerpf(0.62, 0.94, spd / 1.4)
	elif spd < 3.07:
		cyc = lerpf(0.94, 1.30, (spd - 1.4) / 1.67)
	elif spd < 5.84:
		cyc = lerpf(1.30, 1.67, (spd - 3.07) / 2.77)
	else:
		cyc = lerpf(1.67, 2.45, clampf((spd - 5.84) / 7.0, 0.0, 1.0))
	var move := smoothstep(0.12, 0.7, spd)
	if on_ground and dt > 0.0:
		var old := phase
		phase = fposmod(phase + back * cyc * dt * move * (1.0 - skid), 1.0)
		if move > 0.4 and _ride < 0.5 and _skid < 0.5 and (absf(phase - old) > 0.5 or (old < 0.5) != (phase < 0.5)):
			footstep.emit(clampf(spd / 10.0, 0.25, 1.0))

	# Gewichte der Aufnahmen
	var w := {"idle": 1.0 - move, "walk": 0.0, "run": 0.0, "runf": 0.0}
	var stride := 1.4 * float(_len["walk"])  # Weg pro Doppelschritt in der Aufnahme
	if spd < 2.0:
		w["walk"] = move
	elif spd < 3.6:
		var k := smoothstep(2.0, 3.4, spd)
		w["walk"] = 1.0 - k
		w["run"] = k
		stride = lerpf(stride, 3.07 * float(_len["run"]), k)
	else:
		var k2 := smoothstep(3.6, 6.4, spd)
		w["run"] = 1.0 - k2
		w["runf"] = k2
		stride = lerpf(3.07 * float(_len["run"]), 5.84 * float(_len["runf"]), k2)
	_blend(w)
	# Schrittlänge ans echte Tempo anpassen: der Fuß bleibt am Boden stehen, solange er aufsetzt
	var reach := lerpf(1.0, clampf(spd / maxf(cyc * stride, 0.1), 0.3, 1.28), move)

	# Wo die Füße in der Aufnahme sind (Boden = 0)
	var root_i: int = _b["Bip01"] if _b.has("Bip01") else 0
	var rp := _sk.get_bone_pose_position(root_i)
	var turn := Basis(Vector3.UP, _warp)
	var foot_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot_q: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	for i in 2:
		var g := _sk.get_bone_global_pose(_b[("L" if i == 0 else "R") + " Foot"])
		var p := g.origin - Vector3(0.0, 0.0, rp.z)
		p.z *= reach
		p.x *= 1.0 - 0.35 * absf(sin(_warp))
		if _who == 1:
			p.x *= 0.66  # die Frau setzt die Füße enger
		p.y = FOOT_Y + (p.y - FOOT_Y) * lerpf(0.55, 1.0, clampf(reach, 0.0, 1.0))
		foot_p[i] = turn * p - Vector3(0.0, 0.0, 0.11 * smoothstep(1.5, 6.0, spd))  # nicht in die Hinterräder treten
		foot_q[i] = Quaternion(Vector3.UP, _warp * 0.6) * g.basis.get_rotation_quaternion()

	# Haltung: Neigung nach vorn beim Schieben, nach hinten beim Bremsen und Mitfahren
	var push := lerpf(0.10, 0.42, smoothstep(0.5, 9.0, spd)) * cos(_warp) + clampf(_accel * 0.012, -0.12, 0.16) + 0.26 * _push
	push = lerpf(push, 0.10, skid)
	var tuck := smoothstep(16.5, 20.5, spd) * ride * (1.0 - _air)
	var rise := _air * smoothstep(-6.0, 0.5, climb)  # im Steigflug streckt er sich nach hinten, vor der Landung wieder auf den Wagen
	push = lerpf(push, 0.04 + 0.36 * tuck + 0.62 * rise, ride)
	_lean = push if instant else lerpf(_lean, push, 1.0 - exp(-7.5 * dt))
	var breathe := sin(_time * 1.6 + _off)
	var rattle := clampf(spd / 20.0, 0.0, 1.0) * 0.0022
	var shake := Vector3(sin(_time * 53.0), sin(_time * 61.0 + 1.3), 0.0) * rattle

	# Roller-Tritt: Beim Mitfahren stößt er sich mit dem rechten Bein ab, bis das Höchsttempo da ist
	var kicking := ride > 0.95 and on_ground and gas > 0.3 and spd < 19.6 and absf(_steer) < 0.55
	if _kick > 0.0 or kicking:
		_kick += dt / 0.95
		if _kick >= 1.0:
			_kick = 0.0
	var kick_w := _curve3(KICK_T, _kick) if _kick > 0.0 else Vector3.ZERO
	var kick_dip := sin(clampf((_kick - 0.15) / 0.5, 0.0, 1.0) * PI) if _kick > 0.0 else 0.0

	var hip := Vector3(rp.x, rp.y, 0.0)
	# hinter dem Griff bleiben: bei starker Neigung wandert das Becken zurück
	hip.z = -0.10 * smoothstep(0.1, 0.45, _lean) - 0.07 * _push
	hip.y -= _squat * 0.8 + 0.05 * _push
	hip.x += 0.018 * breathe * (1.0 - move) + _steer * -0.05 * move
	# Die Frau steht mit dem Gewicht auf einem Bein und geht mit mehr Hüftschwung
	var sway := 0.0
	if _who == 1:
		var stand := (1.0 - move) * (1.0 - ride) * (1.0 - skid) * sin(clampf(sin(_time * 0.21 + _off) * 4.0, -1.0, 1.0) * PI * 0.5)
		var gait := sin(phase * TAU) * move * (1.0 - ride) * (1.0 - skid) * (1.0 - smoothstep(4.0, 9.0, spd))
		hip.x += 0.045 * stand + 0.022 * gait
		sway = 0.085 * stand + 0.075 * gait
	hip = hip.lerp(Vector3(0.03 * sin(_time * 31.0) * 0.12, 0.80, -0.20), skid)
	var into := clampf(-_steer, -1.0, 1.0)  # + = nach links
	var ride_hip := Vector3(0.02 * sin(_time * 2.1) + 0.15 * into * (1.0 - _air), 1.075 - 0.10 * absf(into) * (1.0 - _air) - 0.15 * tuck + 0.13 * rise
		- _squat * 0.95 - 0.07 * kick_dip, 0.205 - 0.10 * tuck - 0.16 * rise)
	var foot := model.ride_foot if model != null else Vector3(0.155, 0.335, 0.415)
	if model != null:
		ride_hip += (model.ride_shift + Vector3(0.0, (foot.y - 0.335) * 0.75, 0.0)) * (1.0 - rise)
	hip = hip.lerp(ride_hip, ride) + shake
	hip.y += 0.10 * sin(ride * PI) * (1.0 if on_ground else 0.4)  # kleiner Satz beim Aufspringen
	hip.z += 0.05 * _jolt
	_sk.set_bone_pose_position(root_i, hip)
	var rr := _sk.get_bone_pose_rotation(root_i)
	var idle_r: Quaternion = _sk.get_bone_rest(root_i).basis.get_rotation_quaternion()
	rr = rr.slerp(idle_r, maxf(ride, skid * 0.85))
	var pelvis_yaw := _warp * 0.5 * (1.0 - ride)
	rr = Quaternion(Vector3.UP, pelvis_yaw) * Quaternion(Vector3.RIGHT, _lean * 0.30 * (1.0 - ride) + (0.10 + 0.45 * rise + 0.12 * tuck) * ride) \
		* Quaternion(Vector3.BACK, -into * 0.10 * ride + sway) * rr
	_sk.set_bone_pose_rotation(root_i, rr)

	# Rumpf: Neigung auf die Wirbelsäule verteilt, Kurvenlage, Atmung; er dreht gegen das Becken zurück zum Griff
	var bend := _lean * 0.80 + 0.55 * _jolt + _squat * 0.9
	var peek := smoothstep(0.4, 1.6, -_speed)  # Schulterblick beim Rückwärtsfahren
	for e: Array in [["Spine", 0.40], ["Spine1", 0.35], ["Spine2", 0.25]]:
		var f: float = e[1]
		if ride > 0.0:
			_sk.set_bone_pose_rotation(_b[e[0]], _sk.get_bone_pose_rotation(_b[e[0]]).slerp(_rest[e[0]], ride * 0.8))
		_tilt(e[0], (bend + 0.014 * breathe) * f, (-_steer * 0.20 - pelvis_yaw + 0.30 * peek) * f, (_steer * 0.12 - into * 0.16 * ride - sway * 1.1) * f)
	# Kopf bleibt ruhig, schaut nach vorn und in die Kurve
	var look := -_steer * 0.50 + sin(_time * 0.43 + _off) * 0.24 * (1.0 - move) + 1.05 * peek
	var up := (bend + _lean * 0.30 + (0.45 * rise + 0.1) * ride)
	_tilt("Neck", -up * 0.42, look * 0.4, 0.0)
	_tilt("Head", -up * 0.40 - 0.25 * _jolt, look * 0.6, -_steer * 0.05)
	_do_blink(dt)

	# Beine: Zielpunkte der Füße mischen (Laufen -> Bremsen -> Mitfahren) und per IK treffen
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var p := foot_p[i]
		var q := foot_q[i]
		var pole := Vector3(sin(_warp * 0.5) + 0.10 * sx, 0.12, cos(_warp * 0.5))
		if skid > 0.0:
			var jit := 0.006 * sin(_time * (71.0 + 13.0 * i))
			p = p.lerp(Vector3(0.14 * sx, FOOT_Y + 0.02 + absf(jit), (0.42 if i == 0 else 0.12) + jit), skid)
			q = q.slerp(_foot(sx, -0.34 if i == 0 else -0.10), skid)
		if ride > 0.0:
			var t := Vector3(foot.x * sx, foot.y, foot.z + 0.015 * sx)
			var pitch := -0.02
			if i == 1 and _kick > 0.0:
				t += Vector3(kick_w.x, kick_w.y * ((foot.y - 0.09) / 0.245 if kick_w.y < 0.0 else 1.0), kick_w.z)
				pitch = lerpf(-0.02, 0.75, smoothstep(0.35, 0.75, _kick) * (1.0 - smoothstep(0.8, 1.0, _kick)))
			t = t.lerp(Vector3((0.13 if i == 0 else 0.17) * sx, 0.80 if i == 0 else 0.66, -0.52 if i == 0 else -0.40), rise)
			pitch = lerpf(pitch, 1.15, rise)
			p = p.lerp(t, ride)
			p.y += 0.13 * sin(ride * PI) * (1.0 if i == 0 else 0.7) * (1.0 - _air)
			q = q.slerp(_foot(sx, pitch), ride)
			pole = pole.lerp(Vector3(sx * (0.35 + 0.5 * maxf(into * sx, 0.0)), 0.1 - 0.8 * rise, 1.0), ride)
		_leg(i, p, q, pole)
	_arms()
	_place_hat()
	var hx := _sk.get_bone_global_pose(_b["Head"])
	var m := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	head.position = m * (hx.origin + Vector3(0.0, 0.085, 0.06))


## Weg des Trittbeins relativ zum Stand auf dem Wagen: runter, nach hinten durchziehen, wieder rauf.
const KICK_T: Array = [[0.0, Vector3.ZERO], [0.16, Vector3(-0.09, 0.02, -0.12)], [0.30, Vector3(-0.10, -0.235, -0.10)],
	[0.55, Vector3(-0.08, -0.225, -0.72)], [0.72, Vector3(-0.06, 0.02, -0.85)], [0.88, Vector3(-0.04, 0.10, -0.25)], [1.0, Vector3.ZERO]]


static func _curve3(keys: Array, t: float) -> Vector3:
	for i in keys.size() - 1:
		var t0: float = keys[i][0]
		var t1: float = keys[i + 1][0]
		if t <= t1:
			var a: Vector3 = keys[i][1]
			var b: Vector3 = keys[i + 1][1]
			var pre: Vector3 = keys[maxi(i - 1, 0)][1]
			var post: Vector3 = keys[mini(i + 2, keys.size() - 1)][1]
			return a.cubic_interpolate(b, pre, post, (t - t0) / (t1 - t0))
	return Vector3.ZERO


## Ausrichtung eines Fußes: pitch > 0 = Zehen nach unten (0 = flach aufgesetzt).
static func _foot(sx: float, pitch: float) -> Quaternion:
	var b := _frame(Vector3(0.0, -1.0, 0.02), Vector3(0.24 * sx, 0.02, 0.97))
	return (Basis(Vector3.RIGHT, pitch) * b).get_rotation_quaternion()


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
		var up_k := 0.0
		if i == 1 and _cheer > 0.0:  # rechte Faust hoch und pumpen
			up_k = smoothstep(0.0, 0.22, _cheer) * (1.0 - smoothstep(0.75, 0.95, minf(_cheer, 0.95)) * float(_cheer < 0.95))
			up_k = clampf(up_k, 0.0, 1.0)
			var fist := shoulder + Vector3(-0.10, 0.44 + 0.07 * sin(_time * 19.0), 0.13)
			grip = grip.lerp(fist, up_k)
		var l1 := _sk.get_bone_pose_position(lo).length()
		var l2 := _sk.get_bone_pose_position(ha).length()
		var pole := Vector3(sx * (0.85 + 0.35 * sx * _steer), -0.55, -0.55)
		var side := model != null and model.grip_side
		var hb := Basis(Vector3(0, -0.28, 0.96), Vector3(0, -0.96, -0.28), Vector3(1, 0, 0))
		var res: Array = []
		for it in 2:
			res = _ik2(shoulder, grip - hb * PALM, l1, l2, pole)
			# Handrücken folgt dem Unterarm (Handgelenk nicht unnatürlich knicken)
			var fd := ((res[1] as Vector3) - (res[0] as Vector3)).normalized()
			var pitch := clampf(atan2(-fd.y, fd.z), 0.1, 1.15) * 0.62
			hb = Basis(Vector3(0, -sin(pitch), cos(pitch)), Vector3(0, -cos(pitch), -sin(pitch)), Vector3(1, 0, 0))
			if side:  # Schubkarre, Sackkarre: Faust um einen Griff in Fahrtrichtung, Handrücken nach außen
				var a := clampf(0.30 + 0.5 * (fd.z - 0.3), 0.05, 0.75)
				var xa := Vector3(0.0, -cos(a), sin(a))
				var ya := Vector3(-sx, 0.0, 0.0)
				hb = Basis(xa, ya, xa.cross(ya))
			if up_k > 0.0:
				hb = Basis(hb.get_rotation_quaternion().slerp(Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)).get_rotation_quaternion(), up_k))
		var elbow: Vector3 = res[0]
		var wrist: Vector3 = res[1]
		var pv: Vector3 = res[2]
		var ub := _frame(elbow - shoulder, pv)
		var fb := _frame(wrist - elbow, pv)
		fb = _frame(wrist - elbow, fb.y + (hb * _hand_k[i]) * 0.9)
		_set_global(up, cl.basis.orthonormalized(), ub)
		_set_global(lo, ub, fb)
		_set_global(ha, fb, hb)


## Bein per IK: Knöchel nach p, Fuß nach q ausgerichtet, Knie zeigt nach pole.
func _leg(i: int, p: Vector3, q: Quaternion, pole: Vector3) -> void:
	var s := "L" if i == 0 else "R"
	var th: int = _b[s + " Thigh"]
	var ca: int = _b[s + " Calf"]
	var fo: int = _b[s + " Foot"]
	var pg := _sk.get_bone_global_pose(_sk.get_bone_parent(th))
	var hipj := pg * _sk.get_bone_pose_position(th)
	var l1 := _sk.get_bone_pose_position(ca).length()
	var l2 := _sk.get_bone_pose_position(fo).length()
	var res := _ik2(hipj, p, l1, l2, pole)
	var knee: Vector3 = res[0]
	var pv: Vector3 = res[2]
	var tb := _frame(knee - hipj, pv)
	var cb := _frame((res[1] as Vector3) - knee, pv)
	_set_global(th, pg.basis.orthonormalized(), tb)
	_set_global(ca, tb, cb)
	_sk.set_bone_pose_rotation(fo, cb.get_rotation_quaternion().inverse() * q)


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
	_squat_v += clampf(strength * 0.46, 0.4, 3.9)


## Absprung: kurzes Strecken.
func on_jump() -> void:
	_squat_v -= 0.9


## Aufprall (z. B. gegen einen Container): Oberkörper zuckt.
func on_impact(strength: float) -> void:
	_jolt_v += clampf(strength * 0.9, 2.0, 9.0)
