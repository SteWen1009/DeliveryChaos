class_name Extra
extends Node3D
## Extras zum Einsammeln: Turbo (Lachgasflasche), Magnet und Schutzschild wirken sofort. Im Mehrspieler gibt es dazu die
## Gemeinheiten-Kiste: Was drin ist, landet im Fach und wird mit einer Taste gegen die anderen eingesetzt.

enum { TURBO, MAGNET, SHIELD, CRATE }
enum { OIL, FREEZE, STEAL }

const NAMES: PackedStringArray = ["TURBO", "MAGNET", "SCHUTZSCHILD", "GEMEINHEIT"]
const COLORS: Array[Color] = [Color(1.0, 0.52, 0.16), Color(1.0, 0.30, 0.26), Color(0.36, 0.95, 0.62), Color(0.80, 0.46, 1.0)]
const TRICK_NAMES: PackedStringArray = ["ÖLFLECK", "EISBOMBE", "ZEITDIEB"]
const TRICK_HINTS: PackedStringArray = ["legt eine Ölspur hinter dich", "friert den Führenden ein", "klaut dem Führenden Zündzeit"]

const TURBO_SEC := 6.0
const MAGNET_SEC := 14.0
const MAGNET_R := 15.0
const ICE_SEC := 3.0
const STEAL_SEC := 7.0
const STEAL_FLOOR := 10.0  ## weniger bleibt dem Bestohlenen nie: Ein Dieb allein lässt niemanden platzen

static var _mesh: Dictionary = {}

var kind: int = TURBO
var active: bool = false

var _turn: Node3D
var _light: OmniLight3D
var _t: float = 0.0


func _init(k: int = TURBO) -> void:
	kind = k
	name = "Extra%d" % k
	visible = false
	set_meta("dynamic_gi", true)


func _ready() -> void:
	# Drehteller aus Riffelblech mit leuchtendem Ring
	var g := Geo.new()
	g.lathe(PackedVector2Array([Vector2(0.50, 0.0), Vector2(0.50, 0.035), Vector2(0.46, 0.05), Vector2(0.0, 0.05)]), 40)
	YardKit.inst(self, g.commit(null, YardKit.pbr("mpl", 1.2, Color(0.55, 0.56, 0.58), 1, 0.6, 0.8)), Transform3D.IDENTITY)
	var r := Geo.new()
	r.lathe(PackedVector2Array([Vector2(0.515, 0.012), Vector2(0.515, 0.028), Vector2(0.50, 0.028)]), 40)
	YardKit.inst(self, r.commit(null, YardKit.glow(COLORS[kind], 5.0)), Transform3D.IDENTITY, null, false)
	_turn = Node3D.new()
	_turn.position.y = 0.05
	add_child(_turn)
	_turn.add_child(make_model(kind))
	_turn.scale = Vector3.ONE * 1.3
	_light = OmniLight3D.new()
	_light.light_color = COLORS[kind]
	_light.omni_range = 6.0
	_light.position = Vector3(0.0, 1.25, 0.6)
	_light.light_volumetric_fog_energy = 1.6
	add_child(_light)
	var halo := Fx.glow_dot(1.9, COLORS[kind], 0.42)
	halo.position.y = 0.6
	add_child(halo)


## Das Modell allein (auch für Bilder und die Einführung).
static func make_model(k: int) -> Node3D:
	var n := Node3D.new()
	match k:
		TURBO: _build_turbo(n)
		MAGNET: _build_magnet(n)
		SHIELD: _build_shield(n)
		_: _build_crate(n)
	return n


static func _part(key: String, mat: Material, build: Callable) -> Mesh:
	if not _mesh.has(key):
		var g := Geo.new()
		build.call(g)
		_mesh[key] = g.commit(null, mat)
	return _mesh[key]


## Zwei Lachgasflaschen mit Ventil, Druckanzeige und Halteband.
static func _build_turbo(n: Node3D) -> void:
	var body := Mats.std(Color(0.03, 0.12, 0.42), 0.24, 0.55)
	body.clearcoat_enabled = true
	body.clearcoat_roughness = 0.12
	var chrome := Mats.std(Color(0.88, 0.89, 0.90), 0.14, 1.0)
	var band := Mats.std(Color(0.93, 0.42, 0.05), 0.4)
	var bottle := _part("t_body", body, func(g: Geo) -> void:
		g.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.085, 0.0), Vector2(0.112, 0.018), Vector2(0.115, 0.05), Vector2(0.115, 0.56), Vector2(0.108, 0.62), Vector2(0.085, 0.67), Vector2(0.05, 0.70), Vector2(0.032, 0.72)]), 36, Vector3.ZERO, true))
	var valve := _part("t_valve", chrome, func(g: Geo) -> void:
		g.lathe(PackedVector2Array([Vector2(0.032, 0.71), Vector2(0.034, 0.77), Vector2(0.022, 0.775), Vector2(0.022, 0.83), Vector2(0.0, 0.83)]), 20)
		g.tube(Vector3(0.0, 0.79, 0.0), Vector3(0.09, 0.79, 0.0), 0.014, 0.014, 12, true)
		g.tube(Vector3(0.075, 0.79, 0.0), Vector3(0.095, 0.79, 0.0), 0.022, 0.022, 6, true)
		g.lathe(PackedVector2Array([Vector2(0.0, 0.832), Vector2(0.042, 0.832), Vector2(0.046, 0.842), Vector2(0.042, 0.852), Vector2(0.0, 0.852)]), 24)
		g.lathe(PackedVector2Array([Vector2(0.1165, 0.14), Vector2(0.119, 0.143), Vector2(0.119, 0.167), Vector2(0.1165, 0.17)]), 36)
		g.lathe(PackedVector2Array([Vector2(0.1165, 0.46), Vector2(0.119, 0.463), Vector2(0.119, 0.487), Vector2(0.1165, 0.49)]), 36))
	var label := _part("t_band", band, func(g: Geo) -> void:
		g.lathe(PackedVector2Array([Vector2(0.1157, 0.22), Vector2(0.1162, 0.221), Vector2(0.1162, 0.409), Vector2(0.1157, 0.41)]), 36))
	for s: float in [-1.0, 1.0]:
		var b := Node3D.new()
		b.position = Vector3(0.13 * s, 0.0, 0.0)
		b.rotation = Vector3(0.0, 0.5 * s, -0.05 * s)
		n.add_child(b)
		for m: Mesh in [bottle, valve, label]:
			YardKit.inst(b, m, Transform3D.IDENTITY)
		for back: float in [0.0, PI]:
			var l := Label3D.new()
			l.text = "TURBO"
			l.font = UiKit.font(true)
			l.font_size = 64
			l.pixel_size = 0.0011
			l.outline_size = 0
			l.modulate = Color(1.0, 0.97, 0.92)
			l.shaded = true
			l.rotation = Vector3(0.0, back, PI * 0.5)
			l.position = Vector3(0.0, 0.315, 0.1185 * cos(back))
			b.add_child(l)


## Hufeisenmagnet aus lackiertem Stahl, blanke Pole, dazwischen knistert es.
static func _build_magnet(n: Node3D) -> void:
	var red := Mats.std(Color(0.62, 0.025, 0.02), 0.32, 0.1)
	red.clearcoat_enabled = true
	red.clearcoat_roughness = 0.2
	var tip := YardKit.pbr("mpl", 0.8, Color(0.86, 0.87, 0.88), 1, 0.45, 1.0)
	var arc := func(g: Geo, a0: float, a1: float, legs: Vector2) -> void:
		var pts := PackedVector2Array()
		for i in 25:
			pts.append(Vector2.from_angle(lerpf(a0, a1, i / 24.0)) * 0.30 + Vector2(0.0, 0.34))
		for i in 25:
			pts.append(Vector2.from_angle(lerpf(a1, a0, i / 24.0)) * 0.165 + Vector2(0.0, 0.34))
		g.prism(pts, 0.13)
		for s: float in [-1.0, 1.0]:
			g.box(Vector3(0.0, 0.34 + (legs.x + legs.y) * 0.5, 0.2325 * s), Vector3(0.13, legs.y - legs.x, 0.135))
	YardKit.inst(n, _part("m_red", red, func(g: Geo) -> void: arc.call(g, PI, TAU, Vector2(0.0, 0.26))), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	YardKit.inst(n, _part("m_tip", tip, func(g: Geo) -> void:
		for s: float in [-1.0, 1.0]:
			g.box(Vector3(0.0, 0.67, 0.2325 * s), Vector3(0.131, 0.14, 0.136))), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	var sp := Fx.sparks(26, 0.35, 1.0, 180.0)
	sp.one_shot = false
	sp.explosiveness = 0.0
	sp.emitting = true
	sp.position.y = 0.76
	var pm := sp.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.28, 0.03, 0.05)
	pm.scale_min = 0.2
	pm.scale_max = 0.45
	pm.gravity = Vector3.ZERO
	pm.color_ramp = Fx.ramp([[0.0, Color(0.8, 0.9, 1.0, 1)], [0.5, Color(0.35, 0.6, 1.0, 1)], [1.0, Color(0.1, 0.2, 1.0, 0)]])
	n.add_child(sp)


## Gewölbter Schutzschild der Bombenentschärfer: schwarzer Panzer, Sehschlitz aus Glas, Griffe.
static func _build_shield(n: Node3D) -> void:
	var shell := Mats.std(Color(0.035, 0.04, 0.042), 0.42, 0.25)
	shell.clearcoat_enabled = true
	shell.clearcoat = 0.5
	var glass := Mats.std(Color(0.16, 0.30, 0.26, 0.62), 0.05, 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var steel := YardKit.pbr("mpl", 0.8, Color(0.74, 0.76, 0.78), 1, 0.5, 1.0)
	var curve := func(g: Geo, y0: float, y1: float, half: float, r0: float, r1: float) -> void:
		var pts := 14
		for i in pts:
			var a := lerpf(-half, half, float(i) / pts)
			var b := lerpf(-half, half, float(i + 1) / pts)
			var pa := Vector3(sin(a), 0.0, cos(a))
			var pb := Vector3(sin(b), 0.0, cos(b))
			var o := Vector3(0.0, 0.0, -0.62)
			var y := Vector3.UP
			g.quad(o + pa * r1 + y * y0, o + pb * r1 + y * y0, o + pb * r1 + y * y1, o + pa * r1 + y * y1, (pa + pb).normalized())
			g.quad(o + pb * r0 + y * y0, o + pa * r0 + y * y0, o + pa * r0 + y * y1, o + pb * r0 + y * y1, -(pa + pb).normalized())
			g.quad(o + pa * r0 + y * y1, o + pa * r1 + y * y1, o + pb * r1 + y * y1, o + pb * r0 + y * y1, y)
			g.quad(o + pa * r0 + y * y0, o + pb * r0 + y * y0, o + pb * r1 + y * y0, o + pa * r1 + y * y0, -y)
		for s: float in [-half, half]:
			var p := Vector3(sin(s), 0.0, cos(s))
			var o2 := Vector3(0.0, 0.0, -0.62)
			g.quad(o2 + p * r0 + Vector3.UP * y0, o2 + p * r1 + Vector3.UP * y0, o2 + p * r1 + Vector3.UP * y1, o2 + p * r0 + Vector3.UP * y1, Vector3(signf(s) * cos(s), 0.0, -signf(s) * sin(s)))
	YardKit.inst(n, _part("s_shell", shell, func(g: Geo) -> void:
		curve.call(g, 0.02, 0.66, 0.47, 0.600, 0.628)
		curve.call(g, 0.80, 0.90, 0.47, 0.600, 0.628)), Transform3D.IDENTITY)
	YardKit.inst(n, _part("s_glass", glass, func(g: Geo) -> void: curve.call(g, 0.66, 0.80, 0.45, 0.606, 0.622)), Transform3D.IDENTITY)
	YardKit.inst(n, _part("s_steel", steel, func(g: Geo) -> void:
		curve.call(g, 0.645, 0.665, 0.475, 0.598, 0.632)
		curve.call(g, 0.795, 0.815, 0.475, 0.598, 0.632)
		curve.call(g, 0.0, 0.03, 0.475, 0.597, 0.633)
		for s: float in [-1.0, 1.0]:
			g.path(PackedVector3Array([Vector3(0.13 * s, 0.52, -0.03), Vector3(0.13 * s, 0.52, -0.09), Vector3(0.13 * s, 0.32, -0.09), Vector3(0.13 * s, 0.32, -0.03)]), 0.011, 10)
			for y: float in [0.10, 0.36, 0.58, 0.85]:
				var a := 0.42 * s
				g.tube(Vector3(sin(a) * 0.627, y, cos(a) * 0.627 - 0.62), Vector3(sin(a) * 0.637, y, cos(a) * 0.637 - 0.62), 0.011, 0.009, 10, true)), Transform3D.IDENTITY)
	var l := Label3D.new()
	l.text = "BOMB SQUAD"
	l.font = UiKit.font(true)
	l.font_size = 64
	l.pixel_size = 0.00115
	l.outline_size = 0
	l.modulate = Color(0.9, 0.92, 0.9)
	l.shaded = true
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.position = Vector3(0.0, 0.46, 0.0165)
	n.add_child(l)


## Holzkiste mit Eisenecken und Fragezeichen.
static func _build_crate(n: Node3D) -> void:
	var wood := YardKit.pbr("raw", 1.6, Color(0.82, 0.68, 0.52), 1, 0.9, 0.0)
	var dark := YardKit.pbr("wbr", 1.8, Color(0.60, 0.46, 0.36), 1, 0.9, 0.0)
	var iron := YardKit.pbr("rm4", 1.4, Color(0.50, 0.48, 0.47), 1, 0.7, 0.8)
	YardKit.inst(n, _part("c_wood", wood, func(g: Geo) -> void: g.box(Vector3(0.0, 0.31, 0.0), Vector3(0.58, 0.58, 0.58))), Transform3D.IDENTITY)
	YardKit.inst(n, _part("c_frame", dark, func(g: Geo) -> void:
		for y: float in [0.045, 0.575]:
			for q in 4:
				g.box(Basis(Vector3.UP, PI * 0.5 * q) * Vector3(0.0, 0.0, 0.295) + Vector3(0.0, y, 0.0), Vector3(0.62, 0.08, 0.03), Basis(Vector3.UP, PI * 0.5 * q))
		for q in 4:
			var bs := Basis(Vector3.UP, PI * 0.5 * q)
			for e: float in [-1.0, 1.0]:
				g.box(bs * Vector3(0.27 * e, 0.31, 0.2945), Vector3(0.08, 0.46, 0.029), bs)), Transform3D.IDENTITY)
	YardKit.inst(n, _part("c_iron", iron, func(g: Geo) -> void:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				for y: float in [0.03, 0.59]:
					g.box(Vector3(0.285 * sx, y, 0.285 * sz), Vector3(0.075, 0.075, 0.075))), Transform3D.IDENTITY)
	var h := Vector3(0.58, 0.62, 0.58)
	for i in 4:
		var l := Label3D.new()
		l.text = "?"
		l.font = UiKit.font(true)
		l.font_size = 200
		l.pixel_size = 0.0019
		l.outline_size = 0
		l.modulate = Color(0.85, 0.55, 1.0)
		l.shaded = false
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var a := PI * 0.5 * i
		l.rotation.y = a
		l.position = Vector3(sin(a), 0.0, cos(a)) * ((h.z if i % 2 == 0 else h.x) * 0.5 + 0.012) + Vector3(0.0, h.y * 0.5, 0.0)
		n.add_child(l)


func show_at(p: Vector3) -> void:
	position = p
	active = true
	visible = true


func hide_it() -> void:
	active = false
	visible = false


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_turn.rotation.y = _t * 1.1
	_light.light_energy = 2.2 + 0.7 * sin(_t * 2.8)


## Kleines Zeichen für Anzeige, Karte und Marken: c = Mitte, r = Radius. trick >= 0 zeichnet das Zeichen der Gemeinheit.
static func draw_icon(on: CanvasItem, c: Vector2, r: float, k: int, trick: int = -1) -> void:
	var w := maxf(1.6, r * 0.16)
	var col := Color.WHITE
	if trick == OIL:
		on.draw_circle(c + Vector2(0.0, r * 0.18), r * 0.46, col, true, -1.0, true)
		on.draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -r * 0.78), c + Vector2(r * 0.40, -r * 0.02), c + Vector2(-r * 0.40, -r * 0.02)]), col)
		return
	if trick == FREEZE:
		for i in 3:
			var d := Vector2.from_angle(PI / 3.0 * i + PI / 6.0) * r * 0.72
			on.draw_line(c - d, c + d, col, w, true)
			for s: float in [-1.0, 1.0]:
				for e: float in [-1.0, 1.0]:
					on.draw_line(c + d * 0.62 * s, c + d * 0.62 * s + (d * s).rotated(0.8 * e) * 0.34, col, w * 0.8, true)
		return
	if trick == STEAL:
		on.draw_arc(c, r * 0.62, 0.0, TAU, 28, col, w, true)
		on.draw_line(c, c + Vector2(0.0, -r * 0.42), col, w, true)
		on.draw_line(c, c + Vector2(r * 0.30, r * 0.12), col, w, true)
		return
	match k:
		TURBO:
			for i in 2:
				var x := c.x + (float(i) - 0.65) * r * 0.62
				on.draw_polyline(PackedVector2Array([Vector2(x - r * 0.16, c.y - r * 0.55), Vector2(x + r * 0.36, c.y), Vector2(x - r * 0.16, c.y + r * 0.55)]), col, w * 1.3, true)
		MAGNET:
			on.draw_arc(c + Vector2(0.0, r * 0.05), r * 0.46, 0.0, PI, 18, col, w * 1.9, true)
			for s: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(r * 0.46 * s, r * 0.05), c + Vector2(r * 0.46 * s, -r * 0.30), col, w * 1.9, true)
				on.draw_line(c + Vector2(r * 0.46 * s, -r * 0.42), c + Vector2(r * 0.46 * s, -r * 0.62), col, w * 1.9, true)
		SHIELD:
			var p := PackedVector2Array([Vector2(0.0, -0.70), Vector2(0.55, -0.48), Vector2(0.52, 0.10), Vector2(0.28, 0.48), Vector2(0.0, 0.72), Vector2(-0.28, 0.48), Vector2(-0.52, 0.10), Vector2(-0.55, -0.48)])
			for i in p.size():
				p[i] = c + p[i] * r
			on.draw_colored_polygon(p, col)
		_:
			var f := UiKit.font(true)
			var fs := int(r * 1.5)
			on.draw_string(f, c + Vector2(-r, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5), "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, col)
