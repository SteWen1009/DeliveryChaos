class_name GameHud
extends CanvasLayer
## Oberfläche der Runde: Punkte, Zeit, Auftrag mit Kompass, Minikarte, Meldungen, Countdown,
## Pause und Ergebnis. Alles auf Deutsch.

const MAP_SIZE := Vector2(300.0, 175.0)

var game: DeliveryGame
var cart: Cart
var rig: CameraRig

var _root: Control
var _delivered_label: Label
var _points_label: Label
var _streak_chip: PanelContainer
var _streak_label: Label
var _carry_caption: Label
var _carry_text: Label
var _carry_badge: Label
var _carry_badge_panel: PanelContainer
var _time_label: Label
var _speed_label: Label
var _fps_label: Label
var _msg_box: VBoxContainer
var _messages: Array = []
var _countdown_label: Label
var _hint: Label
var _pause: Control
var _result: Control
var _end_banner: Label
var _time_panel: PanelContainer
var _hint_t: float = 16.0
var _show_fps: bool = false
var _last_delivered: int = -1


func setup(g: DeliveryGame, c: Cart, r: CameraRig, info: Dictionary) -> void:
	game = g
	cart = c
	rig = r
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_show_fps = Settings.show_fps
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_bottom(info)
	_build_center()
	game.changed.connect(_refresh)
	game.message.connect(_add_message)
	game.countdown.connect(_on_countdown)
	game.round_over.connect(_on_round_over)
	game.parcel_delivered.connect(_on_delivered)
	_refresh()


# --- Aufbau -----------------------------------------------------------------

func _anchor(c: Control, preset: int, offset: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.position = offset


func _build_top_left() -> void:
	var p := UiKit.panel()
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.position = Vector2(36.0, 30.0)
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	p.add_child(v)
	v.add_child(UiKit.label("PAKETE GELIEFERT", 15, UiKit.MUTED, false))
	_delivered_label = UiKit.label("0", 76, PlayerColors.color(Settings.color_index).lightened(0.15))
	v.add_child(_delivered_label)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	_points_label = UiKit.label("PUNKTE 0", 24, UiKit.PAPER)
	h.add_child(_points_label)
	_streak_chip = UiKit.panel(Color(1.0, 0.76, 0.1, 0.92), 12, Color.TRANSPARENT)
	_streak_label = UiKit.label("SERIE x0", 17, UiKit.INK, true)
	_streak_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	_streak_chip.add_child(_streak_label)
	_streak_chip.visible = false
	h.add_child(_streak_chip)


func _build_top_center() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	row.add_theme_constant_override("separation", 14)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.position = Vector2(-330.0, 30.0)
	_root.add_child(row)
	var p := UiKit.panel()
	p.custom_minimum_size = Vector2(560.0, 104.0)
	row.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_carry_caption = UiKit.label("AUFTRAG", 15, UiKit.MUTED, false)
	v.add_child(_carry_caption)
	_carry_text = UiKit.label("Hol dir ein Paket in deiner Farbe!", 28, UiKit.PAPER)
	v.add_child(_carry_text)
	_carry_badge_panel = UiKit.panel(Color(0.5, 0.5, 0.5, 1.0), 10, Color.WHITE)
	_carry_badge_panel.custom_minimum_size = Vector2(84.0, 84.0)
	_carry_badge = UiKit.label("", 60, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_carry_badge_panel.add_child(_carry_badge)
	_carry_badge_panel.visible = false
	h.add_child(_carry_badge_panel)
	var compass := Compass.new()
	compass.game = game
	compass.rig = rig
	compass.cart = cart
	compass.custom_minimum_size = Vector2(104.0, 104.0)
	row.add_child(compass)


func _build_top_right() -> void:
	_time_panel = UiKit.panel()
	_time_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_time_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_time_panel.position = Vector2(-36.0, 30.0)
	_root.add_child(_time_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	_time_panel.add_child(v)
	v.add_child(UiKit.label("ZEIT", 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT))
	_time_label = UiKit.label("2:00", 72, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_time_label.custom_minimum_size = Vector2(190.0, 0.0)
	v.add_child(_time_label)
	_fps_label = UiKit.label("", 16, Color(0.7, 1.0, 0.7), false, HORIZONTAL_ALIGNMENT_RIGHT)
	_fps_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps_label.position = Vector2(-36.0, 150.0)
	_root.add_child(_fps_label)


func _build_bottom(info: Dictionary) -> void:
	var mp := UiKit.panel(Color(0.02, 0.03, 0.045, 0.78))
	mp.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	mp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	mp.position = Vector2(36.0, -36.0)
	_root.add_child(mp)
	var mm := MiniMap.new()
	mm.game = game
	mm.cart = cart
	mm.custom_minimum_size = MAP_SIZE
	mp.add_child(mm)

	var sp := VBoxContainer.new()
	sp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	sp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sp.position = Vector2(-44.0, -36.0)
	sp.add_theme_constant_override("separation", -10)
	_root.add_child(sp)
	_speed_label = UiKit.label("0", 84, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	sp.add_child(_speed_label)
	sp.add_child(UiKit.label("KM/H", 16, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT))

	_hint = UiKit.label("WASD fahren   ·   Leertaste springen   ·   C Kamera   ·   R zurücksetzen   ·   Esc Pause   ·   M Musik",
		17, Color(0.9, 0.94, 0.98, 0.9), false, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.position = Vector2(0.0, -30.0)
	_root.add_child(_hint)


func _build_center() -> void:
	_msg_box = VBoxContainer.new()
	_msg_box.anchor_left = 0.5
	_msg_box.anchor_right = 0.5
	_msg_box.offset_left = -600.0
	_msg_box.offset_right = 600.0
	_msg_box.offset_top = 250.0
	_msg_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_msg_box.add_theme_constant_override("separation", 2)
	_root.add_child(_msg_box)

	_countdown_label = UiKit.label("", 240, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown_label.custom_minimum_size = Vector2(700.0, 300.0)
	_countdown_label.pivot_offset = Vector2(350.0, 150.0)
	_countdown_label.position = Vector2(-350.0, -190.0)
	_countdown_label.visible = false
	_root.add_child(_countdown_label)

	_end_banner = UiKit.label("ZEIT ABGELAUFEN!", 120, Color(1.0, 0.8, 0.15), true, HORIZONTAL_ALIGNMENT_CENTER)
	_end_banner.set_anchors_preset(Control.PRESET_CENTER)
	_end_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end_banner.custom_minimum_size = Vector2(1400.0, 160.0)
	_end_banner.position = Vector2(-700.0, -100.0)
	_end_banner.visible = false
	_root.add_child(_end_banner)


# --- Laufende Aktualisierung ----------------------------------------------------

func _process(delta: float) -> void:
	if game == null:
		return
	_time_label.text = "%d:%02d" % [int(ceil(game.time_left)) / 60, int(ceil(game.time_left)) % 60]
	if game.state == DeliveryGame.State.RUNNING and game.time_left <= 15.0:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		_time_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25).lerp(Color(1, 0.7, 0.6), pulse))
	else:
		_time_label.add_theme_color_override("font_color", UiKit.PAPER)
	_speed_label.text = "%d" % roundi(absf(cart.forward_speed) * 3.6)

	if Input.is_action_just_pressed("toggle_fps"):
		_show_fps = not _show_fps
	_fps_label.text = ("%d FPS  ·  %.1f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)]) if _show_fps else ""

	_hint_t = maxf(_hint_t - delta, 0.0)
	_hint.modulate.a = clampf(_hint_t / 2.0, 0.0, 1.0)

	for m in _messages.duplicate():
		m["ttl"] -= delta
		var lab: Label = m["label"]
		lab.modulate.a = clampf(m["ttl"] / 0.6, 0.0, 1.0)
		if m["ttl"] <= 0.0:
			lab.queue_free()
			_messages.erase(m)


func _refresh() -> void:
	_delivered_label.text = str(game.delivered)
	_points_label.text = "PUNKTE %d" % game.points
	_streak_chip.visible = game.streak >= 2
	_streak_label.text = "SERIE x%d" % game.streak
	if game.delivered != _last_delivered:
		_last_delivered = game.delivered
		var tw := create_tween()
		_delivered_label.pivot_offset = Vector2(40.0, 40.0)
		tw.tween_property(_delivered_label, "scale", Vector2(1.25, 1.25), 0.08)
		tw.tween_property(_delivered_label, "scale", Vector2.ONE, 0.25)
	if game.carrying != null:
		var n := game.carrying.number
		var sc := Station.station_color(n)
		_carry_caption.text = "AUFTRAG" if not game.carrying.express else "EXPRESS  ·  ZÄHLT DREIFACH"
		_carry_text.text = "Bring es zu Station %d" % n
		_carry_badge.text = str(n)
		_carry_badge_panel.add_theme_stylebox_override("panel", UiKit.box(sc, 10, 2, Color.WHITE, 6.0))
		_carry_badge_panel.visible = true
	else:
		_carry_caption.text = "AUFTRAG"
		_carry_text.text = "Hol dir ein Paket in deiner Farbe!"
		_carry_badge_panel.visible = false


func _add_message(text: String, color: Color) -> void:
	var lab := UiKit.label(text, 34, color, true, HORIZONTAL_ALIGNMENT_CENTER)
	lab.custom_minimum_size = Vector2(1200.0, 0.0)
	_msg_box.add_child(lab)
	_messages.append({"label": lab, "ttl": 3.4})
	while _messages.size() > 4:
		var old: Dictionary = _messages.pop_front()
		(old["label"] as Label).queue_free()


func _on_delivered(_st: Station, _p: Parcel, pts: int, _bonus: bool) -> void:
	var pop := UiKit.label("+%d" % pts, 120, Color(0.6, 1.0, 0.7), true, HORIZONTAL_ALIGNMENT_CENTER)
	pop.anchor_left = 0.5
	pop.anchor_right = 0.5
	pop.anchor_top = 0.5
	pop.anchor_bottom = 0.5
	pop.offset_left = -200.0
	pop.offset_right = 200.0
	pop.offset_top = 40.0
	pop.offset_bottom = 180.0
	pop.pivot_offset = Vector2(200.0, 70.0)
	_root.add_child(pop)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(pop, "offset_top", -120.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "offset_bottom", 20.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "scale", Vector2(1.25, 1.25), 0.25)
	tw.tween_property(pop, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(pop.queue_free)


func _on_countdown(n: int) -> void:
	_countdown_label.visible = true
	_countdown_label.text = str(n) if n > 0 else "LOS!"
	_countdown_label.modulate = Color(1, 1, 1, 1) if n > 0 else Color(0.5, 1.0, 0.6, 1)
	_countdown_label.scale = Vector2(1.7, 1.7)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_countdown_label, "scale", Vector2.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_countdown_label, "modulate:a", 0.0, 0.5).set_delay(0.5 if n > 0 else 0.7)
	if n == 0:
		tw.chain().tween_callback(func(): _countdown_label.visible = false)


func _on_round_over(result: Dictionary) -> void:
	_end_banner.visible = true
	_end_banner.scale = Vector2(1.3, 1.3)
	_end_banner.pivot_offset = Vector2(700.0, 80.0)
	var tw := create_tween()
	tw.tween_property(_end_banner, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(2.0)
	tw.tween_callback(func():
		_end_banner.visible = false
		_show_result(result))


func _show_result(result: Dictionary) -> void:
	_result = _overlay()
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(1.0, 0.76, 0.1, 0.5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(640.0, 0.0)
	_result.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UiKit.label("RUNDE VORBEI", 26, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER))
	var big := UiKit.label("%d" % int(result["delivered"]), 150, PlayerColors.color(Settings.color_index).lightened(0.2), true, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(big)
	v.add_child(UiKit.label("PAKETE IN 2 MINUTEN GELIEFERT", 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(0.0, 12.0)
	v.add_child(sep)
	v.add_child(UiKit.label("Punkte: %d     ·     Beste Serie: %d" % [int(result["points"]), int(result["best_streak"])],
		24, UiKit.PAPER, false, HORIZONTAL_ALIGNMENT_CENTER))
	if bool(result["record"]):
		v.add_child(UiKit.label("NEUER REKORD!", 34, Color(1.0, 0.8, 0.15), true, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		v.add_child(UiKit.label("Dein Rekord: %d Pakete" % int(result["best_deliveries"]), 22, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_CENTER))
	var sep2 := Control.new()
	sep2.custom_minimum_size = Vector2(0.0, 14.0)
	v.add_child(sep2)
	var again := UiKit.button("NOCHMAL", UiKit.ACCENT, 28, Vector2(0.0, 64.0))
	again.pressed.connect(func(): Audio.ui_click(); App.goto_arena())
	v.add_child(again)
	var menu := UiKit.button("HAUPTMENÜ", UiKit.ACCENT, 24, Vector2(0.0, 54.0))
	menu.pressed.connect(func(): Audio.ui_click(); App.goto_menu())
	v.add_child(menu)
	again.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _overlay() -> Control:
	var o := Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	add_child(o)
	return o


# --- Pause ---------------------------------------------------------------------

func toggle_pause() -> void:
	if game.state == DeliveryGame.State.ENDED:
		return
	if _pause != null:
		_pause.queue_free()
		_pause = null
		get_tree().paused = false
		return
	get_tree().paused = true
	_pause = _overlay()
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(1.0, 0.76, 0.1, 0.45))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiKit.label("PAUSE", 54, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UiKit.button("WEITER", UiKit.ACCENT, 26, Vector2(360.0, 60.0))
	resume.pressed.connect(func(): Audio.ui_click(); toggle_pause())
	v.add_child(resume)
	var restart := UiKit.button("NEUSTART", UiKit.ACCENT, 26, Vector2(360.0, 60.0))
	restart.pressed.connect(func(): Audio.ui_click(); App.goto_arena())
	v.add_child(restart)
	var menu := UiKit.button("HAUPTMENÜ", UiKit.ACCENT, 26, Vector2(360.0, 60.0))
	menu.pressed.connect(func(): Audio.ui_click(); App.goto_menu())
	v.add_child(menu)
	resume.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_paused() -> bool:
	return _pause != null


# --- Kompass ---------------------------------------------------------------------

class Compass extends Control:
	var game: DeliveryGame
	var cart: Cart
	var rig: CameraRig

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 50.0, Color(0.02, 0.035, 0.055, 0.72))
		draw_arc(c, 50.0, 0.0, TAU, 48, Color(0.7, 0.8, 0.9, 0.2), 2.0)
		if game == null or rig == null:
			return
		var target := game.get_target()
		if target.is_empty():
			return
		var cam_f := -rig.camera.global_transform.basis.z
		var f := Vector2(cam_f.x, cam_f.z).normalized()
		var right := Vector2(-f.y, f.x)
		var cp := cart.global_position
		var to := Vector2((target["pos"] as Vector3).x - cp.x, (target["pos"] as Vector3).z - cp.z)
		var dist := to.length()
		if dist < 0.01:
			return
		var ang := atan2(to.normalized().dot(right), to.normalized().dot(f))
		var dir := Vector2(sin(ang), -cos(ang))
		var perp := Vector2(-dir.y, dir.x)
		var col: Color = target["color"]
		var pts := PackedVector2Array([
			c + dir * 34.0, c - dir * 16.0 + perp * 16.0, c - dir * 6.0, c - dir * 16.0 - perp * 16.0])
		draw_colored_polygon(pts, col)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.6), 2.0)
		var txt := "%d m" % roundi(dist)
		draw_string(UiKit.font(true), Vector2(0.0, size.y + 16.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color.WHITE)


# --- Minikarte -------------------------------------------------------------------

class MiniMap extends Control:
	var game: DeliveryGame
	var cart: Cart

	func _process(_d: float) -> void:
		queue_redraw()

	func _w2m(x: float, z: float) -> Vector2:
		return Vector2((x + ArenaProps.HALF_X) / (ArenaProps.HALF_X * 2.0) * size.x,
			(z + ArenaProps.HALF_Z) / (ArenaProps.HALF_Z * 2.0) * size.y)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.045, 0.065, 0.9))
		for cx in ArenaProps.ROWS:
			var a := _w2m(cx - 1.25, -ArenaProps.ROW_LEN * 0.5)
			var b := _w2m(cx + 1.25, ArenaProps.ROW_LEN * 0.5)
			draw_rect(Rect2(a, b - a), Color(0.2, 0.32, 0.5, 0.95))
		if game == null:
			return
		var want := -1
		if game.carrying != null:
			want = game.carrying.number
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		for st in game.stations:
			var a := _w2m(st.position.x - 3.5, st.position.z - 3.5)
			var b := _w2m(st.position.x + 3.5, st.position.z + 3.5)
			var r := Rect2(a, b - a)
			draw_rect(r, st.color.darkened(0.2))
			if st.number == want:
				draw_rect(r.grow(2.0 + 2.0 * pulse), Color(1, 1, 1, 0.5 + 0.5 * pulse), false, 2.0)
			draw_string(UiKit.font(true), r.position + Vector2(0.0, r.size.y * 0.5 + 8.0), str(st.number),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color.WHITE)
		for p in game.parcels:
			if p.carried:
				continue
			var m := _w2m(p.global_position.x, p.global_position.z)
			if p.express:
				draw_circle(m, 6.5, Color(1.0, 0.82, 0.2))
				draw_arc(m, 8.5, 0.0, TAU, 20, Color(1, 1, 1, 0.9), 1.5)
			else:
				draw_circle(m, 4.0, game.color.lightened(0.1))
				draw_arc(m, 4.0, 0.0, TAU, 12, Color(0, 0, 0, 0.7), 1.0)
		var cp := _w2m(cart.global_position.x, cart.global_position.z)
		var fwd := cart.get_forward()
		var f := Vector2(fwd.x, fwd.z).normalized()
		var perp := Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([cp + f * 10.0, cp - f * 6.0 + perp * 6.0, cp - f * 6.0 - perp * 6.0]), Color.WHITE)
