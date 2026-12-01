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
var _scoreboard: VBoxContainer
var _team_label: Label
var _sb_t: float = 0.0
var _using_pad: bool = false
var _chips: Array = []  ## die drei Lebensmittel zur Auswahl: {panel, num, name, fill}
var _food_t: float = 0.0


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
	if game.online and not game.is_host:
		Net.returned_to_lobby.connect(func() -> void: App.goto_menu())
		Net.left.connect(func(reason: String) -> void:
			App.menu_notice = reason
			App.goto_menu())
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
	v.add_child(UiKit.label("LIEFERUNGEN", 15, UiKit.MUTED, false))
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
	_team_label = UiKit.label("", 22, Color(0.75, 1.0, 0.8))
	_team_label.visible = game.mode == Net.Mode.COOP
	v.add_child(_team_label)


func _build_top_center() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_TOP)
	col.add_theme_constant_override("separation", 10)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.position = Vector2(-330.0, 30.0)
	_root.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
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
	_carry_text = UiKit.label("Hol dir eines deiner 3 Lebensmittel!", 28, UiKit.PAPER)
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
	_build_food_chips(col)


## Die drei Lebensmittel zur Auswahl: Zielzahl, Name, Frischebalken (die Zahl steht auch schwebend über dem Essen).
func _build_food_chips(col: VBoxContainer) -> void:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 10)
	col.add_child(holder)
	for i in DeliveryGame.FOODS_PER_PLAYER:
		var panel := UiKit.panel(Color(0.02, 0.035, 0.055, 0.78), 8, Color(0.7, 0.8, 0.9, 0.16))
		panel.custom_minimum_size = Vector2(176.0, 0.0)
		holder.add_child(panel)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		panel.add_child(h)
		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(46.0, 46.0)
		var num := UiKit.label("1", 34, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_child(num)
		h.add_child(badge)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var nm := UiKit.label("", 18, UiKit.PAPER, true)
		v.add_child(nm)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(96.0, 8.0)
		var bg := ColorRect.new()
		bg.color = Color(1, 1, 1, 0.14)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bar.add_child(bg)
		var fill := ColorRect.new()
		fill.color = Color(0.45, 0.9, 0.5)
		fill.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		fill.offset_right = 96.0
		bar.add_child(fill)
		v.add_child(bar)
		_chips.append({"panel": panel, "badge": badge, "num": num, "name": nm, "fill": fill})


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
	_fps_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fps_label.position = Vector2(-44.0, -170.0)
	_root.add_child(_fps_label)
	if game.mode != DeliveryGame.MODE_SOLO:
		var sbp := UiKit.panel(Color(0.02, 0.035, 0.055, 0.72))
		sbp.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		sbp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		sbp.position = Vector2(-36.0, 158.0)
		_root.add_child(sbp)
		_scoreboard = VBoxContainer.new()
		_scoreboard.add_theme_constant_override("separation", 2)
		sbp.add_child(_scoreboard)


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

	_hint = UiKit.label("WASD fahren   ·   Leertaste springen   ·   C Kamera   ·   R zurücksetzen   ·   N Karte   ·   Esc Pause   ·   M Musik",
		17, Color(0.9, 0.94, 0.98, 0.9), false, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.position = Vector2(0.0, -30.0)
	_root.add_child(_hint)
	_using_pad = not Input.get_connected_joypads().is_empty()
	if _using_pad:
		_update_hint()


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

	# Beide Texte liegen in einem Container, der den ganzen Bildschirm füllt und sie genau in die Mitte setzt
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.offset_bottom = -180.0  # etwas über der Bildmitte
	_root.add_child(center)
	_countdown_label = UiKit.label("", 240, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_countdown_label.custom_minimum_size = Vector2(700.0, 300.0)
	_countdown_label.pivot_offset = Vector2(350.0, 150.0)
	_countdown_label.visible = false
	center.add_child(_countdown_label)

	_end_banner = UiKit.label("ZEIT ABGELAUFEN!", 112, Color(1.0, 0.8, 0.15), true, HORIZONTAL_ALIGNMENT_CENTER)
	_end_banner.custom_minimum_size = Vector2(1300.0, 160.0)
	_end_banner.pivot_offset = Vector2(650.0, 80.0)
	_end_banner.visible = false
	center.add_child(_end_banner)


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

	_food_t += delta
	if _food_t >= 0.2:
		_food_t = 0.0
		_update_food_ui()

	_sb_t += delta
	if _sb_t >= 0.25:
		_sb_t = 0.0
		_update_scoreboard()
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
		_carry_text.text = "Bring %s zu Station %d" % [Food.food_name(game.carrying.kind), n]
		_carry_badge.text = str(n)
		_carry_badge_panel.add_theme_stylebox_override("panel", UiKit.box(sc, 10, 2, Color.WHITE, 6.0))
		_carry_badge_panel.visible = true
	else:
		_carry_text.text = "Hol dir eines deiner 3 Lebensmittel!"
		_carry_badge_panel.visible = false
	_update_food_ui()


## Frische des getragenen Essens in der Auftragsüberschrift und die drei Auswahl-Chips aktualisieren.
func _update_food_ui() -> void:
	if game == null or _chips.is_empty():
		return
	if game.carrying != null and is_instance_valid(game.carrying):
		var fr := game.carrying.fresh()
		var st := Food.state_of(fr)
		_carry_caption.text = "AUFTRAG  ·  %s" % ["FRISCH", "WIRD SCHLECHT", "ABGELAUFEN – ZÄHLT TROTZDEM"][st]
		_carry_caption.add_theme_color_override("font_color", Food.fresh_color(fr))
	else:
		_carry_caption.text = "AUFTRAG"
		_carry_caption.add_theme_color_override("font_color", UiKit.MUTED)
	var mine: Array = []
	for pid in game.parcels:
		var pc: Parcel = game.parcels[pid]
		if is_instance_valid(pc) and pc.owner_id == game.local_id:
			mine.append(pc)
	mine.sort_custom(func(a: Parcel, b: Parcel) -> bool: return a.id < b.id)
	for i in _chips.size():
		var chip: Dictionary = _chips[i]
		var panel: Control = chip["panel"]
		if i >= mine.size():
			panel.visible = false
			continue
		var pc2: Parcel = mine[i]
		panel.visible = true
		var fr2 := pc2.fresh()
		(chip["num"] as Label).text = str(pc2.number)
		(chip["badge"] as PanelContainer).add_theme_stylebox_override("panel",
			UiKit.box(Station.station_color(pc2.number), 8, 2 if pc2.carried else 0, Color.WHITE, 4.0))
		(chip["name"] as Label).text = ("▶ " if pc2.carried else "") + Food.food_name(pc2.kind)
		var fill: ColorRect = chip["fill"]
		fill.offset_right = 96.0 * fr2
		fill.color = Food.fresh_color(fr2)


func _add_message(text: String, color: Color) -> void:
	var lab := UiKit.label(text, 34, color, true, HORIZONTAL_ALIGNMENT_CENTER)
	lab.custom_minimum_size = Vector2(1200.0, 0.0)
	_msg_box.add_child(lab)
	_messages.append({"label": lab, "ttl": 3.4})
	while _messages.size() > 4:
		var old: Dictionary = _messages.pop_front()
		(old["label"] as Label).queue_free()


func _on_delivered(_st: Station, _spoiled: bool, pts: int, _bonus: bool) -> void:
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
	var tw := create_tween()
	tw.tween_property(_end_banner, "scale", Vector2.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(2.0)
	tw.tween_callback(func():
		_end_banner.visible = false
		_show_result(result))


func _show_result(result: Dictionary) -> void:
	if game.mode != DeliveryGame.MODE_SOLO:
		_show_result_mp(result)
		return
	_result = _overlay()
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(UiKit.accent(), 0.5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(760.0, 0.0)
	_result.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	v.add_child(UiKit.label("RUNDE VORBEI", 24, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER))
	var big := UiKit.label("%d" % int(result["delivered"]), 100, PlayerColors.color(Settings.color_index).lightened(0.2), true, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(big)
	v.add_child(UiKit.label("LIEFERUNGEN IN 2 MINUTEN", 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiKit.label("Punkte: %d     ·     Beste Serie: %d" % [int(result["points"]), int(result["best_streak"])],
		22, UiKit.PAPER, false, HORIZONTAL_ALIGNMENT_CENTER))
	var driver := str(result.get("player_name", Settings.player_name))
	var board: Dictionary = result.get("board", {})
	var headline := ""
	var hcol := Color(1.0, 0.8, 0.15)
	if not board.is_empty() and int(board["rank"]) > 0:
		if bool(board["first"]):
			headline = "%s steht neu in der Bestenliste: Platz %d" % [driver, int(board["rank"])]
		elif bool(board["improved"]):
			headline = "%s hat sich verbessert (vorher %d)! Platz %d" % [driver, int(board["previous"]), int(board["rank"])]
		else:
			headline = "%s: Bestwert bleibt %d Lieferungen, Platz %d" % [driver, int(board["best"]), int(board["rank"])]
			hcol = UiKit.MUTED
	else:
		headline = "Noch keine Lieferung – kein Eintrag in der Bestenliste"
		hcol = UiKit.MUTED
	v.add_child(UiKit.label(headline, 24, hcol, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(Leaderboard.build_table(5, driver, 20))
	var sep2 := Control.new()
	sep2.custom_minimum_size = Vector2(0.0, 6.0)
	v.add_child(sep2)
	var again := UiKit.button("NOCHMAL", UiKit.AUTO, 26, Vector2(0.0, 54.0))
	again.pressed.connect(func(): Audio.ui_click(); App.goto_arena())
	v.add_child(again)
	var menu := UiKit.button("HAUPTMENÜ", UiKit.AUTO, 22, Vector2(0.0, 46.0))
	menu.pressed.connect(func(): Audio.ui_click(); _leave_to_menu())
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
		cart.input_locked = game.state != DeliveryGame.State.RUNNING
		return
	get_tree().paused = not game.online
	if game.online:
		cart.input_locked = true
	_pause = _overlay()
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(UiKit.accent(), 0.5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiKit.label("PAUSE", 54, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UiKit.button("WEITER", UiKit.AUTO, 26, Vector2(360.0, 60.0))
	resume.pressed.connect(func(): Audio.ui_click(); toggle_pause())
	v.add_child(resume)
	var restart := UiKit.button("NEUSTART", UiKit.AUTO, 26, Vector2(360.0, 60.0))
	restart.pressed.connect(func(): Audio.ui_click(); App.goto_arena())
	if not game.online:
		v.add_child(restart)
	var menu := UiKit.button("HAUPTMENÜ", UiKit.AUTO, 26, Vector2(360.0, 60.0))
	menu.pressed.connect(func(): Audio.ui_click(); _leave_to_menu())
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
	## Zwei Ansichten (Einstellung Settings.map_rotate, Umschalten mit N bzw. Back/Ansicht-Taste am Controller):
	##  - Norden oben: die ganze Halle, der Pfeil wandert über die Karte
	##  - Drehend: der Pfeil bleibt in der Mitte und zeigt nach oben, die Karte dreht und verschiebt sich (wie im Landwirtschafts-Simulator)
	const ROT_SCALE := 3.2  ## Pixel pro Meter in der drehenden Ansicht

	var game: DeliveryGame
	var cart: Cart
	var rotating: bool = false

	var _f := Vector2(0.0, -1.0)  ## Fahrtrichtung in Weltkoordinaten (x, z)
	var _r := Vector2(1.0, 0.0)  ## "rechts" davon

	func _ready() -> void:
		clip_contents = true

	func _process(_d: float) -> void:
		queue_redraw()

	func _w2m(x: float, z: float) -> Vector2:
		if not rotating:
			return Vector2((x + ArenaProps.HALF_X) / (ArenaProps.HALF_X * 2.0) * size.x,
				(z + ArenaProps.HALF_Z) / (ArenaProps.HALF_Z * 2.0) * size.y)
		var cp := cart.global_position
		var d := Vector2(x - cp.x, z - cp.z)
		return size * 0.5 + Vector2(d.dot(_r), -d.dot(_f)) * ROT_SCALE

	## Weltrechteck als (in der drehenden Ansicht gedrehtes) Viereck.
	func _quad(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
		return PackedVector2Array([_w2m(x0, z0), _w2m(x1, z0), _w2m(x1, z1), _w2m(x0, z1)])

	func _fill(x0: float, z0: float, x1: float, z1: float, color: Color) -> void:
		draw_colored_polygon(_quad(x0, z0, x1, z1), color)

	func _outline(x0: float, z0: float, x1: float, z1: float, color: Color, width: float) -> void:
		var q := _quad(x0, z0, x1, z1)
		q.append(q[0])
		draw_polyline(q, color, width)

	func _draw() -> void:
		rotating = Settings.map_rotate and cart != null
		if rotating:
			var fwd := cart.get_forward()
			_f = Vector2(fwd.x, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else _f
			_r = Vector2(-_f.y, _f.x)
		# Hintergrund außerhalb der Halle dunkler, die Halle selbst etwas heller
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.02, 0.03, 0.92))
		_fill(-ArenaProps.HALF_X, -ArenaProps.HALF_Z, ArenaProps.HALF_X, ArenaProps.HALF_Z, Color(0.03, 0.045, 0.065, 0.95))
		for cx in ArenaProps.ROWS:
			_fill(cx - 1.25, -ArenaProps.ROW_LEN * 0.5, cx + 1.25, ArenaProps.ROW_LEN * 0.5, Color(0.2, 0.32, 0.5, 0.95))
		if game == null:
			return
		var want := -1
		if game.carrying != null:
			want = game.carrying.number
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		for st in game.stations:
			var x0: float = st.position.x - 3.5
			var z0: float = st.position.z - 3.5
			_fill(x0, z0, x0 + 7.0, z0 + 7.0, st.color.darkened(0.2))
			if st.number == want:
				_outline(x0 - 0.8 - pulse, z0 - 0.8 - pulse, x0 + 7.8 + pulse, z0 + 7.8 + pulse, Color(1, 1, 1, 0.5 + 0.5 * pulse), 2.0)
			var c := _w2m(st.position.x, st.position.z)
			draw_string(UiKit.font(true), c + Vector2(-20.0, 7.0), str(st.number), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 18, Color.WHITE)
		for pid2 in game.parcels:
			var p: Parcel = game.parcels[pid2]
			if p.carried or p.owner_id != game.local_id:
				continue
			var m := _w2m(p.global_position.x, p.global_position.z)
			var sc := Station.station_color(p.number)
			draw_circle(m, 6.0, sc)
			draw_arc(m, 6.0, 0.0, TAU, 16, Color(1, 1, 1, 0.9), 1.5)
			draw_string(UiKit.font(true), m + Vector2(-5.0, 5.0), str(p.number), HORIZONTAL_ALIGNMENT_CENTER, 10.0, 12, Color(0.05, 0.05, 0.08))
		for pid3 in game.players:
			var other: PlayerState = game.players[pid3]
			if other.is_local or other.away or not is_instance_valid(other.cart):
				continue
			var om := _w2m(other.cart.global_position.x, other.cart.global_position.z)
			draw_circle(om, 5.0, other.color())
			draw_arc(om, 5.0, 0.0, TAU, 14, Color(0, 0, 0, 0.8), 1.5)
		# der eigene Pfeil: in der drehenden Ansicht fest in der Mitte und nach oben
		var cp := _w2m(cart.global_position.x, cart.global_position.z)
		var f := Vector2(0.0, -1.0)
		if not rotating:
			var fwd2 := cart.get_forward()
			f = Vector2(fwd2.x, fwd2.z).normalized()
		var perp := Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([cp + f * 10.0, cp - f * 6.0 + perp * 6.0, cp - f * 6.0 - perp * 6.0]), Color.WHITE)
		if rotating:
			# Nordmarke am Kartenrand (Norden = -Z der Halle)
			var n := Vector2(Vector2(0.0, -1.0).dot(_r), -Vector2(0.0, -1.0).dot(_f))
			var half := size * 0.5 - Vector2(13.0, 13.0)
			var t := minf(half.x / maxf(absf(n.x), 0.001), half.y / maxf(absf(n.y), 0.001))
			var np := size * 0.5 + n * t
			draw_circle(np, 9.0, Color(0.02, 0.03, 0.05, 0.9))
			draw_arc(np, 9.0, 0.0, TAU, 16, Color(1, 1, 1, 0.8), 1.2)
			draw_string(UiKit.font(true), np + Vector2(-8.0, 6.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 15, Color(1.0, 0.82, 0.3))


func _update_scoreboard() -> void:
	if game.mode == Net.Mode.COOP:
		_team_label.text = "TEAM  %d Lieferungen  ·  %d Punkte" % [game.team_delivered(), game.team_points()]
	if _scoreboard == null:
		return
	for c in _scoreboard.get_children():
		c.queue_free()
	var coop := game.mode == Net.Mode.COOP
	var list: Array = game.ranking()
	if coop:
		list.sort_custom(func(a: PlayerState, b: PlayerState) -> bool: return a.delivered > b.delivered)
	for p in list:
		var ps := p as PlayerState
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var bar := ColorRect.new()
		bar.color = ps.color()
		bar.custom_minimum_size = Vector2(6.0, 22.0)
		row.add_child(bar)
		var nm := UiKit.label(ps.player_name + (" (weg)" if ps.away else ""), 20, UiKit.PAPER if not ps.is_local else Color(1.0, 0.9, 0.4), true)
		nm.custom_minimum_size = Vector2(190.0, 0.0)
		row.add_child(nm)
		var val := UiKit.label(str(ps.delivered) if coop else str(ps.points), 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
		val.custom_minimum_size = Vector2(46.0, 0.0)
		row.add_child(val)
		_scoreboard.add_child(row)


## Controller oder Tastatur zuletzt benutzt? Steuert den Hinweistext unten.
func _input(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	var kb := event is InputEventKey or event is InputEventMouseButton
	if event.is_action_pressed("map_toggle") and not event.is_echo():
		Settings.map_rotate = not Settings.map_rotate
		Settings.save_settings()
		_add_message("Karte: Pfeil immer oben (Karte dreht sich)" if Settings.map_rotate else "Karte: Norden oben", Color(0.8, 0.92, 1.0))
	if pad and not _using_pad:
		_using_pad = true
		_update_hint()
	elif kb and _using_pad:
		_using_pad = false
		_update_hint()


func _update_hint() -> void:
	if _hint == null:
		return
	_hint.text = "RT Gas  ·  LT Bremse/Rückwärts  ·  Stick lenken  ·  A springen  ·  Y Kamera  ·  X zurücksetzen  ·  Back Karte  ·  Menü-Taste Pause" if _using_pad \
		else "WASD fahren   ·   Leertaste springen   ·   C Kamera   ·   R zurücksetzen   ·   N Karte   ·   Esc Pause   ·   M Musik"
	_hint_t = 8.0


func _leave_to_menu() -> void:
	if game.online:
		Net.leave()
	App.goto_menu()


func _show_result_mp(result: Dictionary) -> void:
	_result = _overlay()
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(UiKit.accent(), 0.5))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(720.0, 0.0)
	_result.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UiKit.label("RUNDE VORBEI", 26, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER))
	var rank: Array = result["ranking"]
	if int(result["mode"]) == Net.Mode.COOP:
		v.add_child(UiKit.label("%d" % int(result["team_delivered"]), 140, Color(0.6, 1.0, 0.7), true, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UiKit.label("LIEFERUNGEN ALS TEAM  ·  %d PUNKTE" % int(result["team_points"]), 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		var head := "Unentschieden!"
		var hc := Color(1.0, 0.8, 0.15)
		if not bool(result["draw"]) and int(result["winner"]) >= 0:
			var w: Dictionary = rank[0]
			head = "%s gewinnt!" % str(w["name"])
			hc = PlayerColors.color(int(w["color"])).lightened(0.3)
		v.add_child(UiKit.label(head, 64, hc, true, HORIZONTAL_ALIGNMENT_CENTER))
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(0.0, 10.0)
	v.add_child(sep)
	var place := 1
	for e in rank:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		var medal := UiKit.label("%d." % place, 26, Color(1.0, 0.82, 0.2) if place == 1 else UiKit.MUTED, true)
		medal.custom_minimum_size = Vector2(40.0, 0.0)
		row.add_child(medal)
		var bar := ColorRect.new()
		bar.color = PlayerColors.color(int(e["color"]))
		bar.custom_minimum_size = Vector2(8.0, 30.0)
		row.add_child(bar)
		var nm := UiKit.label(str(e["name"]) + ("  (Computer)" if bool(e["bot"]) else ""), 26, UiKit.PAPER, true)
		nm.custom_minimum_size = Vector2(300.0, 0.0)
		row.add_child(nm)
		row.add_child(UiKit.label("%d Lieferungen   %d Punkte" % [int(e["delivered"]), int(e["points"])], 22, UiKit.PAPER, false, HORIZONTAL_ALIGNMENT_RIGHT))
		v.add_child(row)
		place += 1
	var sep2 := Control.new()
	sep2.custom_minimum_size = Vector2(0.0, 14.0)
	v.add_child(sep2)
	var first: Button
	if not game.online or Net.role == Net.Role.HOST:
		first = UiKit.button("ZUR LOBBY", UiKit.AUTO, 28, Vector2(0.0, 64.0))
		first.pressed.connect(func():
			Audio.ui_click()
			Net.return_to_lobby_as_host()
			App.goto_menu())
		v.add_child(first)
	else:
		v.add_child(UiKit.label("Warte auf den Host …", 22, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_CENTER))
	var leave := UiKit.button("VERLASSEN", UiKit.AUTO, 24, Vector2(0.0, 54.0))
	leave.pressed.connect(func(): Audio.ui_click(); _leave_to_menu())
	v.add_child(leave)
	(first if first != null else leave).grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if _pause != null and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		toggle_pause()
