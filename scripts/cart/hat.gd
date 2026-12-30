class_name Hat
extends Node3D
## Eine Kopfbedeckung auf dem Kopf der Figur: Farbe, wackelnde Teile (Bommel, Rüssel, Ente), Propeller. Gebaut von Hats.

var tints: Array[Material] = []  ## Materialien, die die Spielerfarbe annehmen
var swim: Array = []  ## Fische im Glas: [Knoten, Radius, Tempo, Phase, Höhe]
var spin: Node3D  ## dreht sich, bei Tempo schneller
var spin_speed := Vector2(2.0, 1.6)  ## Grundtempo, zusätzlich je m/s
var _sway: Array[Dictionary] = []
var _wave: Array = []  ## Rüssel und Ohren: [Knoten, Ruhelage, Achse, Ausschlag, Tempo, Phase]
var _t: float = 0.0
var _p := Vector3.ZERO
var _v := Vector3.ZERO
var _acc := Vector3.ZERO
var _known := false
var _turn: float = 0.0


func _ready() -> void:
	set_meta("dynamic_gi", true)
	_t = randf() * 10.0


func set_color(c: Color) -> void:
	for m in tints:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("tint", c)
		else:
			(m as BaseMaterial3D).albedo_color = Color(c.r * 0.72, c.g * 0.72, c.b * 0.72)


## n schwingt um seinen Ursprung nach. soft: wie weit, k: wie schnell es zurückfedert, damp: wie bald es ruhig ist.
func sway(n: Node3D, soft: float = 0.02, k: float = 120.0, damp: float = 5.0, most: float = 0.5) -> void:
	_sway.append({"n": n, "b": n.basis, "soft": soft, "k": k, "d": damp, "max": most, "a": Vector2.ZERO, "v": Vector2.ZERO})


## n bewegt sich von selbst hin und her (Rüssel, Ohren).
func wave(n: Node3D, axis: Vector3, amount: float, speed: float, phase: float = 0.0) -> void:
	_wave.append([n, n.basis, axis, amount, speed, phase])


func _process(dt: float) -> void:
	if dt <= 0.0 or not is_visible_in_tree():
		return
	_t += dt
	var xf := get_global_transform_interpolated()
	if not _known or xf.origin.distance_to(_p) > 3.0:
		_known = true
		_p = xf.origin
		_v = Vector3.ZERO
	var v := (xf.origin - _p) / dt
	_p = xf.origin
	_acc = _acc.lerp(((v - _v) / dt).limit_length(60.0), 1.0 - exp(-18.0 * dt))
	_v = v
	var a := xf.basis.orthonormalized().inverse() * _acc
	var speed := v.length()
	var step := minf(dt, 0.02)
	for s in _sway:
		var ang: Vector2 = s["a"]
		var vel: Vector2 = s["v"]
		var goal := Vector2(-a.z, a.x) * float(s["soft"])
		for i in 2:
			vel += ((goal - ang) * float(s["k"]) - vel * float(s["d"])) * step * 0.5
			ang += vel * step * 0.5
		ang = ang.limit_length(float(s["max"]))
		s["a"] = ang
		s["v"] = vel
		(s["n"] as Node3D).basis = Basis(Vector3.RIGHT, ang.x) * Basis(Vector3.BACK, ang.y) * (s["b"] as Basis)
	for w: Array in _wave:
		var k := float(w[3]) * (1.0 + minf(speed * 0.06, 0.8))
		(w[0] as Node3D).basis = (w[1] as Basis) * Basis(w[2], k * sin(_t * float(w[4]) * (1.0 + minf(speed * 0.05, 0.9)) + float(w[5])))
	if spin != null:
		_turn = lerpf(_turn, spin_speed.x + spin_speed.y * speed, 1.0 - exp(-2.5 * dt))
		spin.rotate_object_local(Vector3.UP, _turn * dt)
	for f: Array in swim:
		var ph := _t * float(f[2]) + float(f[3])
		var n: Node3D = f[0]
		n.position = Vector3(sin(ph) * float(f[1]), float(f[4]) + 0.012 * sin(ph * 1.7), cos(ph) * float(f[1]))
		n.rotation = Vector3(0.0, ph + PI * 0.5 * signf(float(f[2])) + 0.22 * sin(_t * 9.0 + float(f[3])), 0.0)
