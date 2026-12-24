class_name Station
extends Node3D
## Sprengkammer 1-8: aufgemaltes 7 x 7 m Feld mit Nummer, Schildermast und Stahlkammer (Rückseite, lokal -Z).
## Abgelieferte Bomben fliegen im Bogen hinein, der Deckel schlägt zu und es rumst nur noch dumpf.

const SIZE := 7.0
const CHAMBER_Z := 5.0  ## Abstand der Kammer von der Feldmitte
const CHAMBER_R := 0.82
const COLORS: PackedStringArray = [
	"e5484d", "f5873b", "f2c230", "2fb67c", "35b6e8", "4a66f0", "9b5de5", "ee5fb0"]

var number: int = 1
var color: Color = Color.WHITE

var _lid: Node3D
var _body: Node3D
var _flash: OmniLight3D
var _beacon: Node3D
var _beacon_mat: StandardMaterial3D
var _dust: GPUParticles3D
var _sparks: GPUParticles3D
var _busy: int = 0
var _t: float = 0.0


static func station_color(n: int) -> Color:
	return Color.html(COLORS[posmod(n - 1, COLORS.size())])


func setup(n: int) -> void:
	number = n
	color = station_color(n)
	name = "Station%d" % n
	_paint_field()
	_build_chamber()
	_build_sign()
	_build_fx()


func _paint_field() -> void:
	var d := Decal.new()
	d.size = Vector3(SIZE + 0.6, 1.0, SIZE + 0.6)
	d.texture_albedo = load("res://assets/t/st/%d.png" % number)
	d.albedo_mix = 0.96
	d.cull_mask = 16
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	add_child(d)


func _build_chamber() -> void:
	_body = Node3D.new()
	_body.position = Vector3(0.0, 0.0, -CHAMBER_Z)
	add_child(_body)
	var c := Geo.new()  # Betonsockel
	c.box(Vector3(0.0, 0.2, 0.0), Vector3(2.8, 0.4, 1.95))
	YardKit.inst(_body, c.commit(null, YardKit.pbr("brush", 0.5, Color(1.1, 1.07, 1.0), 1, 1.0, 0.0)), Transform3D.IDENTITY)
	var r := CHAMBER_R
	var g := Geo.new()
	g.rust = 0.25
	var y0 := 0.4
	var y1 := 1.5
	g.lathe(PackedVector2Array([Vector2(r + 0.16, y0), Vector2(r + 0.16, y0 + 0.07), Vector2(r, y0 + 0.08), Vector2(r, y1 - 0.12), Vector2(r + 0.1, y1 - 0.11),
		Vector2(r + 0.1, y1), Vector2(r - 0.12, y1), Vector2(r - 0.12, y0 + 0.1)]), 40)
	g.disc(Vector3(0, y0 + 0.1, 0), Vector3.UP, r - 0.12, 32)
	for i in 14:  # Schrauben und Rippen
		var a := TAU * i / 14.0
		var d := Vector3(cos(a), 0, sin(a))
		g.tube(d * (r + 0.05) + Vector3(0, y1, 0), d * (r + 0.05) + Vector3(0, y1 + 0.03, 0), 0.026, 0.026, 6, true)
		g.tube(d * (r + 0.1) + Vector3(0, y0 + 0.07, 0), d * (r + 0.1) + Vector3(0, y0 + 0.11, 0), 0.026, 0.026, 6, true)
		if i % 2 == 0:
			g.box(d * (r + 0.035) + Vector3(0, (y0 + y1) * 0.5, 0), Vector3(0.07, y1 - y0 - 0.2, 0.03), Basis(Vector3.UP, -a))
	g.box(Vector3(0, y1 - 0.2, -r - 0.14), Vector3(0.7, 0.35, 0.18))
	for sx: float in [-1.0, 1.0]:  # Druckzylinder
		g.tube(Vector3(sx * 0.98, 0.4, -0.35), Vector3(sx * 0.98, 1.05, -0.62), 0.06, 0.06, 12, true)
	YardKit.paint(YardKit.inst(_body, g.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.17, 0.18, 0.18), 0.5, -1, Color.WHITE, number * 3.7, 1.2)
	var hz := Geo.new()  # Farbring in Stationsfarbe
	hz.lathe(PackedVector2Array([Vector2(r + 0.004, 0.98), Vector2(r + 0.004, 1.24)]), 40)
	YardKit.paint(YardKit.inst(_body, hz.commit(null, YardKit.painted()), Transform3D.IDENTITY), color.darkened(0.12), 0.3, -1, Color.WHITE, number * 1.9)
	# Deckel (Scharnier hinten), offen
	_lid = Node3D.new()
	_lid.position = Vector3(0.0, y1 + 0.02, -r - 0.1)
	_lid.set_meta("dynamic_gi", true)
	_body.add_child(_lid)
	var l := Geo.new()
	l.rust = 0.25
	var o := Vector3(0, 0, r + 0.1)
	l.lathe(PackedVector2Array([Vector2(r + 0.1, 0.0), Vector2(r + 0.1, 0.08), Vector2(r - 0.02, 0.1), Vector2(r * 0.8, 0.24), Vector2(r * 0.5, 0.34), Vector2(0.0, 0.38)]), 40, o)
	l.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(r + 0.1, 0.0)]), 40, o, false, true)
	l.box(Vector3(0, 0.1, 0.12), Vector3(0.5, 0.12, 0.5))
	l.tube(o + Vector3(-0.2, 0.42, 0), o + Vector3(0.2, 0.42, 0), 0.025, 0.025, 8)
	for sx: float in [-0.2, 0.2]:
		l.tube(o + Vector3(sx, 0.32, 0), o + Vector3(sx, 0.42, 0), 0.025, 0.025, 8)
	YardKit.paint(YardKit.inst(_lid, l.commit(null, YardKit.painted()), Transform3D.IDENTITY), Color(0.68, 0.43, 0.02), 0.45, -1, Color.WHITE, number * 5.1, 1.0)
	_lid.rotation.x = -deg_to_rad(108.0)
	# Rundumleuchte
	_beacon = Node3D.new()
	_beacon.position = Vector3(1.15, 0.4, 0.72)
	_body.add_child(_beacon)
	var b := Geo.new()
	b.tube(Vector3.ZERO, Vector3(0, 0.95, 0), 0.03, 0.03, 10)
	b.tube(Vector3(0, 0.95, 0), Vector3(0, 1.0, 0), 0.085, 0.085, 16, true)
	YardKit.inst(_beacon, b.commit(null, Mats.steel_dark()), Transform3D.IDENTITY)
	var gl := Geo.new()
	gl.lathe(PackedVector2Array([Vector2(0.07, 1.0), Vector2(0.07, 1.1), Vector2(0.055, 1.14), Vector2(0.0, 1.155)]), 18, Vector3.ZERO, true)
	_beacon_mat = Mats.std(Color(1.0, 0.42, 0.02), 0.15)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(1.0, 0.36, 0.02)
	_beacon_mat.emission_energy_multiplier = 0.6
	YardKit.inst(_beacon, gl.commit(null, _beacon_mat), Transform3D.IDENTITY)


func _build_sign() -> void:
	var g := Geo.new()
	var z := -CHAMBER_Z - 1.25
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(sx * 1.05, 3.3, z), Vector3(0.12, 6.6, 0.12))
		g.box(Vector3(sx * 1.05, 0.02, z), Vector3(0.35, 0.04, 0.35))
		g.tube(Vector3(sx * 1.05, 6.35, z + 0.06), Vector3(sx * 1.05, 6.95, z + 0.85), 0.018, 0.018, 6)
	for y: float in [4.2, 6.2]:
		g.box(Vector3(0, y, z), Vector3(2.2, 0.08, 0.08))
	g.box(Vector3(0, 6.95, z + 0.85), Vector3(2.2, 0.06, 0.1))
	YardKit.inst(self, g.commit(null, YardKit.galv()), Transform3D.IDENTITY)
	var p := Geo.new()
	p.box(Vector3(0, 5.2, z + 0.1), Vector3(2.7, 2.7, 0.05))
	YardKit.paint(YardKit.inst(self, p.commit(null, YardKit.painted(false, 0.35)), Transform3D.IDENTITY), color.darkened(0.08), 0.12, -1, Color.WHITE, number * 7.3, 0.5)
	var w := Geo.new()
	for e: float in [-1.0, 1.0]:
		w.box(Vector3(0, 5.2 + e * 1.22, z + 0.128), Vector3(2.55, 0.1, 0.012))
		w.box(Vector3(e * 1.22, 5.2, z + 0.128), Vector3(0.1, 2.35, 0.012))
	YardKit.inst(self, w.commit(null, Mats.std(Color(0.82, 0.82, 0.79), 0.4)), Transform3D.IDENTITY, null, false)
	var lb := Label3D.new()
	lb.text = str(number)
	lb.font = UiKit.font(true)
	lb.font_size = 400
	lb.pixel_size = 0.0056
	lb.modulate = Color(0.93, 0.93, 0.9)
	lb.outline_size = 0
	lb.shaded = true
	lb.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	lb.position = Vector3(0, 5.2, z + 0.14)
	add_child(lb)
	var lamp := Geo.new()
	lamp.box(Vector3(0, 6.915, z + 0.85), Vector3(2.0, 0.012, 0.06))
	YardKit.inst(self, lamp.commit(null, YardKit.glow(Color(1.0, 0.95, 0.85), 7.0)), Transform3D.IDENTITY, null, false)


func _build_fx() -> void:
	_flash = OmniLight3D.new()
	_flash.position = Vector3(0, 1.7, -CHAMBER_Z)
	_flash.light_color = Color(1.0, 0.62, 0.25)
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	_flash.visible = false
	add_child(_flash)
	_dust = GPUParticles3D.new()
	_dust.position = Vector3(0, 1.45, -CHAMBER_Z)
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 26
	_dust.lifetime = 1.9
	_dust.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.95
	pm.emission_ring_inner_radius = 0.85
	pm.emission_ring_height = 0.05
	pm.radial_velocity_min = 1.6
	pm.radial_velocity_max = 3.6
	pm.direction = Vector3.UP
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, 0.25, 0)
	pm.damping_min = 1.6
	pm.damping_max = 2.6
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	pm.scale_curve = Fx.curve([Vector2(0, 0.3), Vector2(1, 1)])
	pm.color_ramp = Fx.ramp([[0.0, Color(1, 1, 1, 0.75)], [0.4, Color(1, 1, 1, 0.4)], [1.0, Color(1, 1, 1, 0)]])
	pm.anim_offset_max = 1.0
	_dust.process_material = pm
	var q := QuadMesh.new()
	q.material = Fx.smoke_material(Color(0.42, 0.38, 0.33))
	_dust.draw_pass_1 = q
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)
	_sparks = Fx.sparks(30, 0.7, 5.5)
	_sparks.position = Vector3(0, 1.55, -CHAMBER_Z)
	add_child(_sparks)


func contains(p: Vector3) -> bool:
	var d := to_local(p)
	return absf(d.x) < SIZE * 0.5 and absf(d.z) < SIZE * 0.5 and absf(d.y) < 2.6


## Öffnung der Kammer in Weltkoordinaten.
func mouth() -> Vector3:
	return to_global(Vector3(0.0, 1.5, -CHAMBER_Z))


## Die sichtbare Bombe fliegt im Bogen in die Kammer; danach Deckel zu, dumpfer Knall, Deckel wieder auf.
func receive(bomb: Node3D, from: Transform3D) -> void:
	add_child(bomb)
	bomb.global_transform = from
	var a := from.origin
	var b := mouth() - Vector3(0, 0.7, 0)
	var spin := Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5))
	var h := maxf(a.y, b.y + 0.7) + 1.25
	var fly := func(t: float) -> void:
		if not is_instance_valid(bomb):
			return
		var p := a.lerp(b, t)
		var k := 4.0 * t * (1.0 - t)
		p.y = lerpf(a.y, b.y, t) + (h - (a.y + b.y) * 0.5) * k
		bomb.global_position = p
		bomb.rotation += spin * get_process_delta_time()
	var tw := create_tween()
	tw.tween_method(fly, 0.0, 1.0, 0.62)
	tw.tween_callback(func() -> void:
		if is_instance_valid(bomb):
			bomb.queue_free()
		_slam())


func _slam() -> void:
	_busy += 1
	var my := _busy
	var tw := create_tween()
	tw.tween_property(_lid, "rotation:x", 0.0, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void: Audio.play_at("clang", mouth(), 2.0))
	tw.tween_interval(0.12)
	tw.tween_callback(_thump)
	tw.tween_interval(0.9)
	tw.tween_callback(func() -> void:
		if my == _busy:
			var t2 := create_tween()
			t2.tween_property(_lid, "rotation:x", -deg_to_rad(108.0), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


func _thump() -> void:
	Audio.play_at("thump", mouth(), 5.0)
	_dust.restart()
	_dust.emitting = true
	_sparks.restart()
	_sparks.emitting = true
	_flash.visible = true
	_flash.light_energy = 14.0
	var tw := create_tween()
	tw.tween_property(_flash, "light_energy", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: _flash.visible = false)
	var hop := create_tween()
	hop.tween_property(_lid, "rotation:x", -0.16, 0.05)
	hop.tween_property(_lid, "rotation:x", 0.0, 0.09)
	hop.tween_property(_lid, "rotation:x", -0.05, 0.05)
	hop.tween_property(_lid, "rotation:x", 0.0, 0.07)
	var sh := create_tween()
	for i in 6:
		var a := 0.035 * (1.0 - i / 6.0)
		sh.tween_property(_body, "position", Vector3(randf_range(-a, a), randf_range(0, a), -CHAMBER_Z + randf_range(-a, a)), 0.04)
	sh.tween_property(_body, "position", Vector3(0, 0, -CHAMBER_Z), 0.05)


## Effekte einmal unsichtbar anwerfen, damit die Grafikkarte sie schon kennt (Ladebild).
func warm() -> void:
	for p: GPUParticles3D in [_dust, _sparks]:
		p.restart()
		p.emitting = true
	_flash.visible = true
	_flash.light_energy = 0.0


## Rundumleuchte blinkt, solange diese Station das Ziel des Spielers ist.
var active: bool = false


func _process(dt: float) -> void:
	_t += dt
	var on := active and fmod(_t, 0.7) < 0.3
	_beacon_mat.emission_energy_multiplier = 14.0 if on else 0.5
