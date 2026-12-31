class_name Bomb
extends Node3D
## Eine scharfe Bombe: sieben Bauarten mit Zünder (LED-Anzeige bzw. brennende Lunte), blinkender LED und Piepsen.
## Am Boden brennt daneben eine rote Signalfackel mit Rauch, damit man sie von weitem findet.
## left = Sekunden bis zur Explosion, number = Station, zu der sie muss.

enum { DYNAMITE, ROUND, AERIAL, GAS, MINE, FUEL, C4 }
const COUNT := 7
const NAMES: PackedStringArray = ["Dynamit", "Kugelbombe", "Fliegerbombe", "Gasflasche", "Seemine", "Benzinkanister", "C4-Paket"]
const NAMES_AKK: PackedStringArray = ["das Dynamit", "die Kugelbombe", "die Fliegerbombe", "die Gasflasche", "die Seemine", "den Benzinkanister", "das C4-Paket"]
const CARRY_SCALE: Array[float] = [0.92, 0.86, 0.80, 0.86, 0.80, 0.86, 0.95]
const URGENT := 12.0

static var _mesh: Dictionary = {}
static var _mat: Dictionary = {}

var number: int = 1
var kind: int = 0
var id: int = 0
var fuse: float = 60.0
var left: float = 60.0
var lock_t: float = 0.0  ## Sperrzeit nach Verlust: so lange nicht aufhebbar
var carried: bool = false
var exploded: bool = false
var frozen: bool = false  ## Zeit angehalten (Kühlspray)
var running: bool = false  ## Zünder tickt

var _model: Node3D
var _screen: MeshInstance3D
var _led_mat: StandardMaterial3D
var _led_light: OmniLight3D
var _flare: Node3D
var _flare_light: OmniLight3D
var _fuse_segs: Array[MeshInstance3D] = []
var _fuse_pts := PackedVector3Array()
var _spark: Node3D
var _hiss: AudioStreamPlayer3D
var _beep_t: float = 0.5
var silent: bool = false  ## im Hauptmenü blinkt der Zünder nur, gepiepst wird erst in der Runde
var _blink: float = 0.0
var _t: float = 0.0


static func kind_name(k: int) -> String:
	return L.t(NAMES[posmod(k, COUNT)])


func setup(num: int, k: int, fuse_s: float, flare: bool = true) -> void:
	number = num
	kind = posmod(k, COUNT)
	fuse = fuse_s
	left = fuse_s
	_t = randf() * 10.0
	set_meta("dynamic_gi", true)
	_model = Node3D.new()
	add_child(_model)
	_led_mat = Mats.std(Color(0.35, 0.01, 0.01), 0.25)
	_led_mat.emission_enabled = true
	_led_mat.emission = Color(1.0, 0.04, 0.02)
	_led_mat.emission_energy_multiplier = 0.0
	match kind:
		DYNAMITE: _build_dynamite()
		ROUND: _build_round()
		AERIAL: _build_aerial()
		GAS: _build_gas()
		MINE: _build_mine()
		FUEL: _build_fuel()
		C4: _build_c4()
	_led_light = OmniLight3D.new()
	_led_light.light_color = Color(1.0, 0.08, 0.04)
	_led_light.omni_range = 2.6
	_led_light.light_energy = 0.0
	_led_light.position = Vector3(0.0, 0.75, 0.25)
	_led_light.light_specular = 0.3
	add_child(_led_light)
	if flare:
		_build_flare()
	_apply_mode()


# --- Bausteine ------------------------------------------------------------------------

static func _m(key: String, builder: Callable) -> Material:
	if not _mat.has(key):
		_mat[key] = builder.call()
	return _mat[key]


static func _paper() -> Material:
	return _m("paper", func() -> Material: return Mats.photo("cardboard", Color(0.66, 0.065, 0.045), 2.2, false, 0.0, 0.85, 0.7))


static func _tape() -> Material:
	return _m("tape", func() -> Material: return Mats.std(Color(0.018, 0.018, 0.02), 0.38))


static func _iron() -> Material:
	return _m("iron", func() -> Material: return YardKit.pbr("rm2", 1.6, Color(0.055, 0.056, 0.062), 1, 0.35, 0.62))


static func _putty() -> Material:
	return _m("putty", func() -> Material: return Mats.photo("fabric", Color(1.0, 0.94, 0.72), 3.0, false, 0.0, 0.8, 0.35))


static func _wire(c: Color) -> Material:
	return _m("wire%s" % c, func() -> Material: return Mats.std(c, 0.35))


static func _black() -> Material:
	return _m("black", func() -> Material: return Mats.std(Color(0.022, 0.023, 0.025), 0.42))


func _mi(mesh: Mesh, xf := Transform3D.IDENTITY, mat: Material = null) -> MeshInstance3D:
	return YardKit.inst(_model, mesh, xf, mat)


## Biegsames Kabel zwischen zwei Punkten (Bogen nach dir).
static func _cable(g: Geo, a: Vector3, b: Vector3, dir: Vector3, r: float = 0.0065) -> void:
	var pts := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		pts.append(a.lerp(b, t) + dir * 4.0 * t * (1.0 - t))
	g.path(pts, r, 6)


## Zünder: schwarzes Gehäuse mit LED-Anzeige, Leuchtdiode, Schalter. Vorderseite (Anzeige) zeigt nach +Z des Teils.
func _timer(xf: Transform3D, s: float = 1.0) -> void:
	if not _mesh.has("timer"):
		var g := Geo.new()
		g.box(Vector3(0, 0, 0), Vector3(0.27, 0.12, 0.075))
		g.box(Vector3(0, 0, 0.036), Vector3(0.235, 0.088, 0.014))
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				g.tube(Vector3(sx * 0.123, sy * 0.049, 0.03), Vector3(sx * 0.123, sy * 0.049, 0.041), 0.006, 0.006, 8, true)
		g.tube(Vector3(0.09, 0.05, 0), Vector3(0.09, 0.085, 0), 0.008, 0.006, 8, true)
		_mesh["timer"] = g.commit(null, _black())
		var q := QuadMesh.new()
		q.size = Vector2(0.21, 0.066)
		_mesh["screen"] = q
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/seg7.gdshader")
		_mat["seg"] = sm
	var b := xf * Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
	_mi(_mesh["timer"], b)
	_screen = _mi(_mesh["screen"], b * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0442)), _mat["seg"])
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp := SphereMesh.new()
	sp.radius = 0.0135
	sp.height = 0.027
	sp.radial_segments = 12
	sp.rings = 6
	_mi(sp, b * Transform3D(Basis.IDENTITY, Vector3(-0.09, 0.064, 0.0)), _led_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _wires(list: Array) -> void:
	for e: Array in list:
		var g := Geo.new()
		_cable(g, e[0], e[1], e[2])
		_mi(g.commit(null, _wire(e[3])))


const RED := Color(0.45, 0.02, 0.015)
const BLUE := Color(0.02, 0.06, 0.35)
const YELLOW := Color(0.62, 0.42, 0.02)
const GREEN := Color(0.03, 0.22, 0.05)


# --- Bauarten -------------------------------------------------------------------------

func _build_dynamite() -> void:
	if not _mesh.has("dyn"):
		var g := Geo.new()
		var tp := Geo.new()
		var wh := Geo.new()
		var r := 0.058
		var l := 0.27
		var row := r * 1.76
		for q: Array in [[-1.5, 0], [-0.5, 0], [0.5, 0], [1.5, 0], [-1.0, 1], [0.0, 1], [1.0, 1]]:
			var o := Vector3(q[0] * r * 2.03, r + q[1] * row, 0)
			var jit := 0.012 * sin(q[0] * 7.0 + q[1] * 3.0)
			g.tube(o + Vector3(0, 0, -l + jit), o + Vector3(0, 0, l + jit), r, r, 20)
			for sg: float in [-1.0, 1.0]:
				g.disc(o + Vector3(0, 0, sg * (l - 0.006) + jit), Vector3(0, 0, sg), r * 0.9, 20)
				g.tube(o + Vector3(0, 0, sg * l + jit), o + Vector3(0, 0, sg * (l + 0.006) + jit), r, r * 0.86, 20)
				wh.tube(o + Vector3(0, 0, sg * (l - 0.01) + jit), o + Vector3(0, 0, sg * (l + 0.03) + jit), 0.009, 0.009, 8, true)
		# Klebeband folgt der Trapezform des Bündels
		var prof: Array[Vector2] = [Vector2(-4.1 * r, r), Vector2(-3.7 * r, 0.12 * r), Vector2(-3.0 * r, -0.03 * r), Vector2(3.0 * r, -0.03 * r), Vector2(3.7 * r, 0.12 * r), Vector2(4.1 * r, r),
			Vector2(3.85 * r, 1.75 * r), Vector2(2.9 * r, r + row + 0.62 * r), Vector2(2.1 * r, 2.05 * r + row), Vector2(-2.1 * r, 2.05 * r + row), Vector2(-2.9 * r, r + row + 0.62 * r), Vector2(-3.85 * r, 1.75 * r)]
		for z: float in [-0.15, 0.13]:
			for i in prof.size():
				var a := prof[i]
				var b := prof[(i + 1) % prof.size()]
				var n := Vector3(-(b.y - a.y), b.x - a.x, 0).normalized()
				if n.dot(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5 - r * 1.5, 0)) < 0.0:
					n = -n
				tp.quad(Vector3(a.x, a.y, z - 0.032), Vector3(b.x, b.y, z - 0.032), Vector3(b.x, b.y, z + 0.032), Vector3(a.x, a.y, z + 0.032), n)
		var m := g.commit(null, _paper())
		tp.commit(m, _tape())
		wh.commit(m, _wire(Color(0.55, 0.5, 0.4)))
		_mesh["dyn"] = m
	_mi(_mesh["dyn"])
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.62), Vector3(0, 0.285, 0.02)), 1.15)
	_wires([[Vector3(-0.1, 0.27, -0.02), Vector3(-0.06, 0.16, -0.30), Vector3(-0.05, 0.12, -0.10), RED], [Vector3(0.0, 0.28, -0.03), Vector3(0.0, 0.16, -0.30), Vector3(0.0, 0.10, -0.10), BLUE],
		[Vector3(0.1, 0.27, -0.02), Vector3(0.115, 0.16, -0.30), Vector3(0.06, 0.12, -0.10), YELLOW], [Vector3(0.13, 0.25, 0.03), Vector3(0.175, 0.06, 0.30), Vector3(0.16, 0.04, 0.05), GREEN]])


func _build_round() -> void:
	var r := 0.25
	if not _mesh.has("round"):
		var g := Geo.new()
		var prof := PackedVector2Array()
		for i in 25:
			var a := -PI * 0.5 + PI * 0.94 * i / 24.0
			prof.append(Vector2(cos(a) * r, r + sin(a) * r))
		g.lathe(prof, 48, Vector3.ZERO, true)
		g.lathe(PackedVector2Array([Vector2(0.075, r * 1.93), Vector2(0.075, r * 2.0 + 0.055), Vector2(0.066, r * 2.0 + 0.065), Vector2(0.018, r * 2.0 + 0.065)]), 28)
		_mesh["round"] = g.commit(null, _iron())
	_mi(_mesh["round"])
	# Lunte: brennt sichtbar ab
	var p := Vector3(0, r * 2.0 + 0.05, 0)
	for i in 23:
		var t := i / 22.0
		_fuse_pts.append(p + Vector3(sin(t * 5.2) * 0.07 * t, t * 0.24 + 0.05 * sin(t * PI), sin(t * 3.4 + 0.6) * 0.09 * t))
	var rope := Mats.photo("fabric", Color(1.05, 0.82, 0.52), 9.0, false, 0.0, 1.0, 1.0)
	for i in _fuse_pts.size() - 1:
		var g2 := Geo.new()
		g2.tube(_fuse_pts[i], _fuse_pts[i + 1], 0.0115, 0.0115, 8)
		_fuse_segs.append(_mi(g2.commit(null, rope)))
	_spark = Fx.fuse()
	_model.add_child(_spark)
	_hiss = AudioStreamPlayer3D.new()
	_hiss.stream = Audio.loop_file("fuse")
	_hiss.unit_size = 3.0
	_hiss.max_distance = 30.0
	_hiss.volume_db = linear_to_db(maxf(Settings.vol_sfx, 0.0001)) - 4.0
	add_child(_hiss)
	_hiss.ready.connect(_hiss.play)


func _build_aerial() -> void:
	if not _mesh.has("aer"):
		var g := Geo.new()
		var b := Basis(Vector3.RIGHT, PI * 0.5)  # Y des Drehkörpers -> +Z
		var prof := PackedVector2Array([Vector2(0.0, -0.50), Vector2(0.035, -0.495), Vector2(0.075, -0.465), Vector2(0.115, -0.40), Vector2(0.143, -0.30), Vector2(0.152, -0.18), Vector2(0.152, 0.08),
			Vector2(0.140, 0.18), Vector2(0.110, 0.29), Vector2(0.075, 0.38), Vector2(0.058, 0.42), Vector2(0.0, 0.42)])
		g.rust = 0.35
		g.lathe(prof, 40, Vector3(0, 0.215, 0), true, false, Vector4(PI * 0.5 * 0.0 + 0.0, 0.62, -0.10, 0.10), b)
		for i in 4:
			var a := PI * 0.25 + i * PI * 0.5
			var d := Vector3(cos(a), sin(a), 0)
			g.box(Vector3(0, 0.215, 0.36) + d * 0.115, Vector3(0.15, 0.006, 0.20), Basis(Vector3.BACK, a))
		for i in 28:  # Leitring
			var a0 := TAU * i / 28.0
			var a1 := TAU * (i + 1) / 28.0
			var p0 := Vector3(cos(a0), sin(a0), 0) * 0.185
			var p1 := Vector3(cos(a1), sin(a1), 0) * 0.185
			g.quad(Vector3(p0.x, 0.215 + p0.y, 0.37), Vector3(p1.x, 0.215 + p1.y, 0.37), Vector3(p1.x, 0.215 + p1.y, 0.46), Vector3(p0.x, 0.215 + p0.y, 0.46), (p0 + p1).normalized())
		for z: float in [-0.14, 0.06]:
			g.tube(Vector3(0, 0.37, z - 0.02), Vector3(0, 0.40, z - 0.02), 0.012, 0.012, 8)
			g.tube(Vector3(0, 0.37, z + 0.02), Vector3(0, 0.40, z + 0.02), 0.012, 0.012, 8)
			g.tube(Vector3(0, 0.40, z - 0.03), Vector3(0, 0.40, z + 0.03), 0.012, 0.012, 8, true)
		_mesh["aer"] = g.commit(null, YardKit.painted(false, 0.5))
		var y := Geo.new()
		y.lathe(PackedVector2Array([Vector2(0.1445, -0.305), Vector2(0.1500, -0.255)]), 40, Vector3(0, 0.215, 0), true, false, Vector4(-1, 0, 0, 0), b)
		_mesh["aer_y"] = y.commit(null, YardKit.painted(false, 0.45))
		var w := Geo.new()  # Holzkufen
		for z: float in [-0.22, 0.17]:
			w.box(Vector3(0, 0.035, z), Vector3(0.36, 0.07, 0.07))
			for sx: float in [-1.0, 1.0]:
				w.box(Vector3(sx * 0.135, 0.085, z), Vector3(0.09, 0.07, 0.07), Basis(Vector3.BACK, sx * 0.55))
		_mesh["aer_w"] = w.commit(null, Mats.photo("wood", Color(1.25, 1.1, 0.95), 1.3, false, 0.0, 1.0, 0.9))
		var nose := Geo.new()
		nose.tube(Vector3(0, 0.215, -0.49), Vector3(0, 0.215, -0.555), 0.026, 0.02, 16, true)
		nose.box(Vector3(0, 0.215, -0.56), Vector3(0.13, 0.02, 0.006), Basis(Vector3.BACK, 0.4))
		_mesh["aer_n"] = nose.commit(null, _m("brass", func() -> Material: return Mats.std(Color(0.52, 0.36, 0.14), 0.32, 0.9)))
	YardKit.paint(_mi(_mesh["aer"]), Color(0.23, 0.25, 0.14), 0.42, 12, Color(0.85, 0.72, 0.2), 3.0, 0.8)
	YardKit.paint(_mi(_mesh["aer_y"]), Color(0.86, 0.62, 0.05), 0.3)
	_mi(_mesh["aer_w"])
	_mi(_mesh["aer_n"])
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.445, 0.13)), 1.05)
	_wires([[Vector3(-0.1, 0.43, 0.10), Vector3(-0.03, 0.23, -0.50), Vector3(-0.09, 0.14, 0.0), RED], [Vector3(0.1, 0.43, 0.10), Vector3(0.03, 0.23, -0.50), Vector3(0.09, 0.12, 0.0), BLUE]])


func _build_gas() -> void:
	Props.add(_model, "prop", Transform3D(Basis.from_scale(Vector3.ONE * 1.1), Vector3(-0.0, 0, -0.06)))
	var g := Geo.new()
	for y: float in [0.17, 0.33]:
		g.lathe(PackedVector2Array([Vector2(0.1865, y), Vector2(0.1865, y + 0.05)]), 36, Vector3(0, 0, -0.06))
	_mi(g.commit(null, _tape()))
	var st := Geo.new()  # zwei Dynamitstangen am Bauch
	for sx: float in [-1.0, 1.0]:
		st.tube(Vector3(sx * 0.06, 0.06, 0.17), Vector3(sx * 0.06, 0.47, 0.17), 0.045, 0.045, 18, true)
	_mi(st.commit(null, _paper()))
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.29, 0.245)), 0.95)
	_wires([[Vector3(-0.08, 0.35, 0.22), Vector3(-0.06, 0.47, 0.17), Vector3(-0.09, 0.09, 0.05), RED], [Vector3(0.08, 0.35, 0.22), Vector3(0.06, 0.47, 0.17), Vector3(0.09, 0.09, 0.05), BLUE],
		[Vector3(0.0, 0.35, 0.21), Vector3(0.02, 0.56, -0.04), Vector3(0.0, 0.10, 0.10), YELLOW]])


func _build_mine() -> void:
	var r := 0.26
	if not _mesh.has("mine"):
		var g := Geo.new()
		g.rust = 0.6
		var prof := PackedVector2Array()
		for i in 25:
			var a := -PI * 0.5 + PI * i / 24.0
			prof.append(Vector2(cos(a) * r, 0.30 + sin(a) * r))
		g.lathe(prof, 48, Vector3.ZERO, true)
		g.lathe(PackedVector2Array([Vector2(r + 0.002, 0.285), Vector2(r + 0.012, 0.29), Vector2(r + 0.012, 0.31), Vector2(r + 0.002, 0.315)]), 48)
		var phi := (1.0 + sqrt(5.0)) * 0.5
		var h := Geo.new()
		h.rust = 0.4
		for s1: float in [-1.0, 1.0]:
			for s2: float in [-1.0, 1.0]:
				for v: Vector3 in [Vector3(0, s1, s2 * phi), Vector3(s1, s2 * phi, 0), Vector3(s1 * phi, 0, s2)]:
					var d := v.normalized()
					if d.y < -0.6:
						continue
					var o := Vector3(0, 0.30, 0)
					g.tube(o + d * (r - 0.01), o + d * (r + 0.022), 0.047, 0.042, 16, true)
					h.tube(o + d * (r + 0.02), o + d * (r + 0.085), 0.021, 0.018, 14, true)
		for sx: float in [-1.0, 1.0]:  # Standfüße
			for sz: float in [-1.0, 1.0]:
				g.tube(Vector3(sx * 0.12, 0.09, sz * 0.12), Vector3(sx * 0.17, 0.0, sz * 0.17), 0.018, 0.018, 8, true)
		_mesh["mine"] = g.commit(null, YardKit.painted(false, 0.6))
		_mesh["mine_h"] = h.commit(null, _m("brass", func() -> Material: return Mats.std(Color(0.52, 0.36, 0.14), 0.32, 0.9)))
	YardKit.paint(_mi(_mesh["mine"]), Color(0.10, 0.11, 0.12), 0.75, -1, Color.WHITE, 5.0, 1.2)
	_mi(_mesh["mine_h"])
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.78), Vector3(0, 0.515, 0.225)), 1.0)
	_wires([[Vector3(-0.09, 0.53, 0.18), Vector3(-0.1, 0.55, -0.02), Vector3(-0.05, 0.08, 0.0), RED], [Vector3(0.09, 0.53, 0.18), Vector3(0.1, 0.55, -0.02), Vector3(0.05, 0.08, 0.0), YELLOW]])


func _build_fuel() -> void:
	for sx: float in [-1.0, 1.0]:
		Props.add(_model, "jerry", Transform3D(Basis(Vector3.UP, PI * 0.5 + sx * 0.02), Vector3(sx * 0.093, 0, 0)))
	var g := Geo.new()
	for y: float in [0.12, 0.27]:
		g.box(Vector3(0, y, 0), Vector3(0.372, 0.05, 0.352))
	_mi(g.commit(null, _tape()))
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.05), Vector3(0, 0.235, 0.205)), 1.1)
	_wires([[Vector3(-0.1, 0.31, 0.2), Vector3(-0.09, 0.44, -0.08), Vector3(-0.06, 0.14, 0.08), RED], [Vector3(0.1, 0.31, 0.2), Vector3(0.09, 0.44, -0.08), Vector3(0.06, 0.14, 0.08), BLUE]])


func _build_c4() -> void:
	if not _mesh.has("c4"):
		var g := Geo.new()
		var t := Geo.new()
		for ix in 2:
			for iz in 3:
				for iy in 2:
					var c := Vector3((ix - 0.5) * 0.235, 0.05 + iy * 0.092, (iz - 1.0) * 0.165)
					var b := Basis(Vector3.UP, 0.02 * sin(ix * 3.0 + iz * 5.0 + iy))
					g.box(c, Vector3(0.222, 0.086, 0.152), b)
					for sx: float in [-0.085, 0.085]:
						t.box(c + b * Vector3(sx, 0, 0), Vector3(0.02, 0.0875, 0.1535), b)
		var tp := Geo.new()
		for z: float in [-0.13, 0.12]:
			tp.box(Vector3(0, 0.097, z), Vector3(0.468, 0.194, 0.055))
		var m := g.commit(null, _putty())
		t.commit(m, _m("olive", func() -> Material: return Mats.std(Color(0.13, 0.14, 0.07), 0.6)))
		tp.commit(m, _tape())
		_mesh["c4"] = m
	_mi(_mesh["c4"])
	_timer(Transform3D(Basis(Vector3.RIGHT, -0.75), Vector3(0, 0.262, 0.03)), 1.15)
	_wires([[Vector3(-0.12, 0.27, -0.03), Vector3(-0.13, 0.19, -0.19), Vector3(-0.02, 0.07, 0.0), RED], [Vector3(0.0, 0.28, -0.05), Vector3(-0.02, 0.19, -0.2), Vector3(0, 0.07, 0.0), YELLOW],
		[Vector3(0.12, 0.27, -0.03), Vector3(0.13, 0.19, -0.19), Vector3(0.02, 0.07, 0.0), BLUE], [Vector3(0.14, 0.24, 0.05), Vector3(0.16, 0.19, 0.19), Vector3(0.05, 0.06, 0.0), GREEN]])


func _build_flare() -> void:
	_flare = Node3D.new()
	_flare.position = Vector3(0.62, 0.02, -0.25)
	_flare.rotation.y = randf() * TAU
	add_child(_flare)
	var g := Geo.new()
	g.tube(Vector3(-0.17, 0.02, 0), Vector3(0.05, 0.02, 0), 0.016, 0.016, 12, true)
	YardKit.inst(_flare, g.commit(null, _paper()), Transform3D.IDENTITY)
	_flare.add_child(Fx.flare(Vector3(0.07, 0.025, 0)))
	_flare_light = OmniLight3D.new()
	_flare_light.position = Vector3(0.08, 0.35, 0)
	_flare_light.light_color = Color(1.0, 0.13, 0.07)
	_flare_light.light_energy = 1.6
	_flare_light.light_specular = 0.1
	_flare_light.light_cull_mask = 0xFFFFF & ~Fx.SMOKE_LAYER
	_flare_light.omni_range = 5.5
	_flare_light.omni_attenuation = 1.3
	_flare_light.light_volumetric_fog_energy = 0.8
	_flare_light.shadow_enabled = Settings.lvl("shadow") >= 3
	_flare.add_child(_flare_light)


# --- Zustand ----------------------------------------------------------------------------

func _apply_mode() -> void:
	_model.scale = Vector3.ONE * (CARRY_SCALE[kind] if carried else 1.0)
	if _flare != null:
		_flare.visible = not carried
		for p in _flare.find_children("*", "GPUParticles3D", true, false):
			(p as GPUParticles3D).emitting = not carried


func set_carried(v: bool) -> void:
	carried = v
	_apply_mode()


## Nur das sichtbare Modell (fliegt in die Sprengkammer); die Bombe selbst verschwindet.
func detach_model() -> Node3D:
	var xf := _model.global_transform
	remove_child(_model)
	var m := _model
	_model = null
	m.set_meta("from", xf)
	return m


func fuse_ratio() -> float:
	return clampf(left / maxf(fuse, 0.01), 0.0, 1.0)


func _process(dt: float) -> void:
	lock_t = maxf(lock_t - dt, 0.0)
	_t += dt
	if running and not frozen and not exploded:
		left = maxf(left - dt, 0.0)
	if _model == null:
		return
	if _screen != null:
		_screen.set_instance_shader_parameter("secs", left)
		_screen.set_instance_shader_parameter("on", 1.0 if left > 10.0 or fmod(_t, 0.3) < 0.2 else 0.25)
	# Lunte: das vorderste Segment verschwindet, der Funke wandert hinunter
	if not _fuse_segs.is_empty():
		var f := fuse_ratio() * _fuse_segs.size()
		for i in _fuse_segs.size():
			_fuse_segs[i].visible = i < f
		var k := clampi(int(f), 0, _fuse_segs.size() - 1)
		_spark.position = _fuse_pts[k].lerp(_fuse_pts[k + 1], clampf(f - k, 0.0, 1.0))
	# Piepsen und Blinken: je näher die Explosion, desto schneller
	_blink = maxf(_blink - dt * 5.0, 0.0)
	if running and not exploded and not frozen:
		_beep_t -= dt
		if _beep_t <= 0.0:
			_beep_t = 1.2 if left > 25.0 else (0.8 if left > URGENT else (0.4 if left > 5.0 else 0.16))
			_blink = 1.0
			if carried or left < 25.0:
				if not silent:
					Audio.play_at("beep", global_position + Vector3(0, 0.4, 0), -7.0 if left > URGENT else -1.0, 1.0 if left > 5.0 else 1.25, 7.0)
	_led_mat.emission_energy_multiplier = 0.4 + 16.0 * _blink
	_led_light.light_energy = _blink * (0.9 if left > URGENT else 2.2)
	if _flare != null and _flare.visible:
		_flare_light.light_energy = 1.5 + 0.5 * sin(_t * 31.0) * sin(_t * 17.3) + randf_range(-0.2, 0.2)
