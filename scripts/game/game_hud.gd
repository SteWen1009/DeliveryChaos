class_name GameHud
extends CanvasLayer
## Oberfläche der Runde: Zähler, die drei Bomben mit ihren Restzeiten, Marker in der Welt, Kompass zur Station,
## Minikarte, Gefahr-Rand, Meldungen, Countdown, Pause und Ergebnis. Alles auf Deutsch.

const MAP_SIZE := Vector2(300.0, 175.0)

var game: DeliveryGame
var cart: Cart
var rig: CameraRig

var _root: Control
var _delivered_label: Label
var _points_label: Label
var _streak_chip: PanelContainer
var _streak_label: Label
var _carry_text: Label
var _time_label: Label
var _level_label: Label
var _cards: HBoxContainer
var _chips: Array = []  ## Karten der Bomben: {panel, badge, num, name, time, fill}
var _edge: ColorRect
var _edge_mat: ShaderMaterial
var _flash: ColorRect
var _markers: Markers
var _minimap: MiniMap
var _center_box: CenterContainer
var _speed_label: Label
var _fps_label: Label
var _msg_box: VBoxContainer
var _messages: Array = []
var _countdown_label: Label
var _hint: Label
var _pause: Control
var _result: Control
var _end_banner: Label
var _hint_t: float = 16.0
var _show_fps: bool = false
var _last_delivered: int = -1
var _scoreboard: VBoxContainer
var _team_label: Label
var _sb_t: float = 0.0
var _using_pad: bool = false
var _freeze: float = 0.0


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
	_build_overlays()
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
	game.bomb_delivered.connect(_on_delivered)
	game.bomb_exploding.connect(_on_exploding)
	game.bomb_exploded.connect(_on_exploded)
	game.timers_frozen.connect(func(_s: float) -> void: _flash_screen(Color(0.6, 0.88, 1.0), 0.35, 0.5))
	_refresh()


# --- Aufbau -----------------------------------------------------------------

func _anchor(c: Control, preset: int, offset: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.position = offset


## Marker, Gefahr-Rand und Blitz liegen unter allen Anzeigen.
func _build_overlays() -> void:
	_edge = ColorRect.new()
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_mat = ShaderMaterial.new()
	_edge_mat.shader = load("res://shaders/edge.gdshader")
	_edge.material = _edge_mat
	_root.add_child(_edge)
	_markers = Markers.new()
	_markers.game = game
	_markers.rig = rig
	_markers.cart = cart
	_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_markers)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_root.add_child(_flash)


func _build_top_left() -> void:
	var p := UiKit.panel()
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.position = Vector2(36.0, 30.0)
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	p.add_child(v)
	v.add_child(UiKit.label("ENTSCHÄRFT", 15, UiKit.MUTED, false))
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


## Oben in der Mitte: eine Karte pro Bombe. Die Reihenfolge der Karten bleibt fest, man muss die Zeiten also wirklich lesen.
func _build_top_center() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_TOP)
	col.add_theme_constant_override("separation", 8)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.position = Vector2(0.0, 26.0)
	_root.add_child(col)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 12)
	col.add_child(_cards)
	var n := DeliveryGame.BOMBS + (game.players.size() - 1 if game.is_coop() else 0)
	var small := n > 4
	for i in n:
		_chips.append(_make_card(small))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	var p := UiKit.panel(Color(0.02, 0.03, 0.045, 0.62))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(p)
	_carry_text = UiKit.label("", 23, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_carry_text.custom_minimum_size = Vector2(500.0, 0.0)
	p.add_child(_carry_text)
	var compass := Compass.new()
	compass.game = game
	compass.rig = rig
	compass.cart = cart
	compass.custom_minimum_size = Vector2(84.0, 84.0)
	row.add_child(compass)


func _make_card(small: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(152.0 if small else 212.0, 0.0)
	_cards.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(44.0, 44.0) if small else Vector2(56.0, 56.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var num := UiKit.label("1", 32 if small else 42, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(num)
	h.add_child(badge)
	var time := UiKit.label("00.0", 34 if small else 50, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(time)
	var nm := UiKit.label("", 14 if small else 16, UiKit.MUTED, true)
	nm.clip_text = true
	v.add_child(nm)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0.0, 6.0)
	var bg := ColorRect.new()
	bg.color = Color(1, 1, 1, 0.14)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(bg)
	var fill := ColorRect.new()
	fill.anchor_bottom = 1.0
	bar.add_child(fill)
	v.add_child(bar)
	return {"panel": panel, "badge": badge, "num": num, "name": nm, "fill": fill, "time": time, "key": ""}


func _build_top_right() -> void:
	var tp := UiKit.panel()
	tp.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tp.position = Vector2(-36.0, 30.0)
	_root.add_child(tp)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	tp.add_child(v)
	v.add_child(UiKit.label("ÜBERLEBT", 15, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT))
	_time_label = UiKit.label("0:00", 54, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_time_label.custom_minimum_size = Vector2(190.0, 0.0)
	v.add_child(_time_label)
	_level_label = UiKit.label("", 17, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_RIGHT)
	v.add_child(_level_label)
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
		sbp.position = Vector2(-36.0, 172.0)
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
	_minimap = mm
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

	_hint = UiKit.label("WASD fahren   ·   Leertaste springen   ·   E Bombe abstellen   ·   C Kamera   ·   R aufstellen   ·   Esc Pause",
		17, Color(0.9, 0.94, 0.98, 0.9), false, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.add_theme_stylebox_override("normal", UiKit.box(Color(0.02, 0.035, 0.055, 0.6), 6, 0, Color.TRANSPARENT, 14.0))
	var hint_box := CenterContainer.new()
	hint_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_box.offset_top = -58.0
	hint_box.offset_bottom = -14.0
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.add_child(_hint)
	_root.add_child(hint_box)
	_using_pad = not Input.get_connected_joypads().is_empty()
	if _using_pad:
		_update_hint()


func _build_center() -> void:
	_msg_box = VBoxContainer.new()
	_msg_box.anchor_left = 0.5
	_msg_box.anchor_right = 0.5
	_msg_box.offset_left = -600.0
	_msg_box.offset_right = 600.0
	_msg_box.offset_top = 262.0
	_msg_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_msg_box.add_theme_constant_override("separation", 6)
	_root.add_child(_msg_box)

	# Beide Texte liegen in einem Container, der den ganzen Bildschirm füllt und sie genau in die Mitte setzt
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.offset_bottom = -60.0  # etwas über der Bildmitte
	_root.add_child(center)
	_center_box = center
	_countdown_label = UiKit.label("", 240, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_countdown_label.custom_minimum_size = Vector2(700.0, 300.0)
	_countdown_label.pivot_offset = Vector2(350.0, 150.0)
	_countdown_label.visible = false
	center.add_child(_countdown_label)

	_end_banner = UiKit.label("BUMM!", 170, Color(1.0, 0.72, 0.2), true, HORIZONTAL_ALIGNMENT_CENTER)
	_end_banner.custom_minimum_size = Vector2(1300.0, 160.0)
	_end_banner.pivot_offset = Vector2(650.0, 80.0)
	_end_banner.visible = false
	# unten im Bild, damit man die Explosion sieht
	_end_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_end_banner.position = Vector2(-650.0, -270.0)
	_root.add_child(_end_banner)


# --- Laufende Aktualisierung ----------------------------------------------------

func _process(delta: float) -> void:
	if game == null:
		return
	_time_label.text = Leaderboard.clock(game.run_time)
	_level_label.text = "ZÜNDZEIT  ~%d s" % roundi(game.fuse_for(game.progress(game.local())) * 0.9)
	_speed_label.text = "%d" % roundi(absf(cart.forward_speed) * 3.6)
	_update_cards()
	_update_danger(delta)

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
	if game.local().out:
		_carry_text.text = "Du bist raus – schau zu, wer übrig bleibt"
	elif game.carrying != null and is_instance_valid(game.carrying):
		_carry_text.text = "Bring %s zu Station %d!" % [Bomb.NAMES_AKK[game.carrying.kind], game.carrying.number]
	else:
		_carry_text.text = "Hol die Bombe, die als nächste hochgeht!"


static func heat_color(left: float) -> Color:
	if left > 25.0:
		return Color(0.55, 0.95, 0.6)
	if left > Bomb.URGENT:
		return Color(1.0, 0.82, 0.3)
	return Color(1.0, 0.27, 0.2)


func _update_cards() -> void:
	var mine: Array = game.bombs_of(game.local())
	mine.sort_custom(func(a: Bomb, b: Bomb) -> bool: return a.id < b.id)
	# Eine neue Bombe übernimmt den Platz der gerade abgelieferten, damit die anderen Karten nicht springen
	var ids: Array = mine.map(func(b: Bomb) -> int: return b.id)
	var free: Array = mine.filter(func(b: Bomb) -> bool: return not _chips.any(func(c: Dictionary) -> bool: return int(c.get("id", -1)) == b.id))
	for chip in _chips:
		if not ids.has(int(chip.get("id", -1))):
			chip["id"] = (free.pop_front() as Bomb).id if not free.is_empty() else -1
		var b: Bomb = game.bombs.get(chip["id"])
		var panel: PanelContainer = chip["panel"]
		if b == null or not is_instance_valid(b):
			panel.modulate.a = 0.0
			continue
		panel.modulate.a = 1.0
		var hot := b.left < Bomb.URGENT and not b.frozen
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * (0.012 if b.left > 5.0 else 0.024))
		var col := Color(0.5, 0.85, 1.0) if b.frozen else heat_color(b.left)
		(chip["time"] as Label).text = "%.1f" % b.left if b.left < 100.0 else "%d" % int(b.left)
		(chip["time"] as Label).add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.6 * pulse) if hot else col)
		var fill: ColorRect = chip["fill"]
		fill.anchor_right = b.fuse_ratio()
		fill.color = col
		var key := "%d|%s|%s|%d" % [b.id, b.carried, hot, int(pulse * 6.0) if hot else 0]
		if chip["key"] == key:
			continue
		chip["key"] = key
		(chip["num"] as Label).text = str(b.number)
		(chip["badge"] as PanelContainer).add_theme_stylebox_override("panel", UiKit.box(Station.station_color(b.number), 8, 0, Color.WHITE, 4.0))
		(chip["name"] as Label).text = "IM WAGEN  ·  " + Bomb.kind_name(b.kind) if b.carried else Bomb.kind_name(b.kind)
		(chip["name"] as Label).add_theme_color_override("font_color", UiKit.PAPER if b.carried else UiKit.MUTED)
		var bg := Color(0.02, 0.03, 0.045, 0.74)
		if hot:
			bg = bg.lerp(Color(0.55, 0.03, 0.02, 0.86), 0.25 + 0.55 * pulse)
		panel.add_theme_stylebox_override("panel", UiKit.box(bg, 9, 3 if b.carried else 1, Color.WHITE if b.carried else Color(0.7, 0.8, 0.9, 0.18), 12.0))


## Roter Rand, wenn eine Bombe gleich hochgeht; blauer Reif, solange das Kühlspray wirkt.
func _update_danger(delta: float) -> void:
	var u := game.most_urgent(game.local()) if game.state == DeliveryGame.State.RUNNING else null
	var danger := 0.0
	if u != null and not u.frozen:
		danger = clampf(1.0 - u.left / 11.0, 0.0, 1.0)
	var beat := 0.55 + 0.45 * pow(maxf(sin(Time.get_ticks_msec() * 0.001 * (6.0 + 6.0 * danger)), 0.0), 2.0)
	_freeze = move_toward(_freeze, 1.0 if game.local().freeze_t > 0.0 else 0.0, delta * 2.5)
	_edge_mat.set_shader_parameter("danger", danger * beat)
	_edge_mat.set_shader_parameter("frost", _freeze)
	_edge.visible = danger > 0.001 or _freeze > 0.001


func _flash_screen(c: Color, a: float, sec: float) -> void:
	_flash.color = Color(c, a)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _on_exploding(_b: Bomb, ends_run: bool) -> void:
	if ends_run and (game.mode != Net.Mode.VERSUS or game.local().out):
		_markers.visible = false
		for m in _messages:  # alte Meldungen räumen das Bild für den Knall
			m["ttl"] = minf(m["ttl"], 0.25)
		var tw := create_tween()
		for c in _root.get_children():
			if c is Control and c != _flash and c != _end_banner and c != _center_box and c != _edge and c != _msg_box:
				tw.parallel().tween_property(c, "modulate:a", 0.0 if game.mode != Net.Mode.VERSUS else 1.0, 0.25)


func _on_exploded(pos: Vector3, ends_run: bool) -> void:
	var cam := rig.camera.global_position
	var d := cam.distance_to(pos)
	_flash_screen(Color(1.0, 0.93, 0.8), clampf(0.9 - d / 45.0, 0.0, 0.6), 0.22)
	if ends_run and (game.mode != Net.Mode.VERSUS or game.local().out):
		_end_banner.visible = true
		_end_banner.modulate.a = 0.0
		_end_banner.scale = Vector2(2.2, 2.2)
		var tw := create_tween()
		tw.tween_interval(0.12)
		tw.tween_property(_end_banner, "modulate:a", 1.0, 0.06)
		tw.parallel().tween_property(_end_banner, "scale", Vector2.ONE, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_interval(0.9)
		tw.tween_property(_end_banner, "modulate:a", 0.0, 0.5)


func _add_message(text: String, color: Color) -> void:
	var lab := UiKit.label(text, 30, color.lerp(Color.WHITE, 0.45), true, HORIZONTAL_ALIGNMENT_CENTER)
	var bg := UiKit.box(Color(0.02, 0.035, 0.055, 0.7), 6, 0, Color.TRANSPARENT, 18.0)
	bg.border_width_left = 5
	bg.border_color = color
	lab.add_theme_stylebox_override("normal", bg)
	lab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_msg_box.add_child(lab)
	_messages.append({"label": lab, "ttl": 3.4})
	while _messages.size() > 4:
		var old: Dictionary = _messages.pop_front()
		(old["label"] as Label).queue_free()


func _on_delivered(_st: Station, pts: int, close: bool, in_order: bool) -> void:
	var pop := UiKit.label("+%d" % pts, 120, Color(1.0, 0.62, 0.3) if close else (Color(0.6, 1.0, 0.7) if in_order else Color(1.0, 0.85, 0.45)), true, HORIZONTAL_ALIGNMENT_CENTER)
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
	_end_banner.visible = false
	_markers.visible = false
	_show_result(result)


func _killer_text(result: Dictionary) -> String:
	var k: Dictionary = result.get("killer", {})
	if k.is_empty():
		return "DIE LETZTE BOMBE IST HOCHGEGANGEN"
	var txt := "%s FÜR STATION %d IST EXPLODIERT" % [Bomb.kind_name(int(k["kind"])).to_upper(), int(k["number"])]
	return txt + ("  ·  DIREKT IM WAGEN!" if bool(k["carried"]) else "")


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
	v.add_child(UiKit.label(_killer_text(result), 21, Color(1.0, 0.55, 0.4), true, HORIZONTAL_ALIGNMENT_CENTER))
	var big := UiKit.label("%d" % int(result["delivered"]), 100, PlayerColors.color(Settings.color_index).lightened(0.2), true, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(big)
	v.add_child(UiKit.label("BOMBE ENTSCHÄRFT" if int(result["delivered"]) == 1 else "BOMBEN ENTSCHÄRFT", 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiKit.label("Überlebt: %s     ·     Punkte: %d     ·     Beste Serie: %d" % [Leaderboard.clock(float(result.get("time", 0.0))), int(result["points"]), int(result["best_streak"])],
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
			headline = "%s: Bestwert bleibt %d Bomben, Platz %d" % [driver, int(board["best"]), int(board["rank"])]
			hcol = UiKit.MUTED
	else:
		headline = "Keine Bombe entschärft – kein Eintrag in der Bestenliste"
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
	if game.state == DeliveryGame.State.ENDED or game.state == DeliveryGame.State.BOOM:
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
		visible = game != null and not game.get_target().is_empty()
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 40.0, Color(0.02, 0.035, 0.055, 0.72))
		draw_arc(c, 40.0, 0.0, TAU, 48, Color(0.7, 0.8, 0.9, 0.2), 2.0)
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
			c + dir * 28.0, c - dir * 14.0 + perp * 13.0, c - dir * 5.0, c - dir * 14.0 - perp * 13.0])
		draw_colored_polygon(pts, col)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.6), 2.0)
		var txt := "%d m" % roundi(dist)
		draw_string(UiKit.font(true), Vector2(0.0, size.y + 14.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color.WHITE)


# --- Marker in der Welt ------------------------------------------------------------

class Markers extends Control:
	## Runde Marken über den eigenen Bomben: Nummer der Station, Restzeit, Entfernung. Außerhalb des Bildes wandern sie
	## an den Rand und zeigen mit einer Spitze in die Richtung.
	var game: DeliveryGame
	var rig: CameraRig
	var cart: Cart

	func _process(_d: float) -> void:
		queue_redraw()

	## [Bildschirmposition, außerhalb?, Richtung]
	func _place(world: Vector3) -> Array:
		var cam := rig.camera
		var v := cam.get_viewport().get_visible_rect().size
		var scale_f := size / v
		var l := cam.global_transform.affine_inverse() * world
		var m := Vector2(74.0, 74.0)
		var c := size * 0.5
		var p := cam.unproject_position(world) * scale_f if l.z < -0.05 else Vector2.INF
		var top := 250.0
		if p != Vector2.INF and p.x > m.x and p.x < size.x - m.x and p.y > top and p.y < size.y - 150.0:
			return [p, false, Vector2.ZERO]
		var d := Vector2(l.x, -l.y)
		if l.z >= -0.05:
			d = Vector2(l.x, absf(l.y) + 0.35 * absf(l.z))
		elif p != Vector2.INF:
			d = p - c
		d = d.normalized() if d.length() > 0.001 else Vector2.DOWN
		var lo := Vector2(m.x, top) - c
		var hi := size - Vector2(74.0, 150.0) - c
		var t := INF
		if absf(d.x) > 0.0001:
			t = minf(t, (hi.x if d.x > 0.0 else lo.x) / d.x)
		if absf(d.y) > 0.0001:
			t = minf(t, (hi.y if d.y > 0.0 else lo.y) / d.y)
		return [c + d * t, true, d]

	func _text(at: Vector2, txt: String, fs: int, col: Color) -> void:
		var f := UiKit.font(true)
		draw_string_outline(f, at + Vector2(-70.0, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 140.0, fs, 6, Color(0, 0, 0, 0.75))
		draw_string(f, at + Vector2(-70.0, 0.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 140.0, fs, col)

	func _draw() -> void:
		if game == null or game.state != DeliveryGame.State.RUNNING:
			return
		var t := Time.get_ticks_msec() * 0.001
		var me := cart.global_position
		if game.cooler.active:
			var k := _place(game.cooler.position + Vector3(0, 1.5, 0))
			var kp: Vector2 = k[0]
			var kc := Color(0.45, 0.82, 1.0)
			draw_circle(kp, 15.0, Color(0.02, 0.05, 0.08, 0.8))
			draw_arc(kp, 15.0, 0.0, TAU, 28, kc, 2.0, true)
			for i in 3:
				var dd := Vector2.from_angle(PI / 3.0 * i + PI / 6.0) * 9.0
				draw_line(kp - dd, kp + dd, kc, 2.0, true)
			_text(kp + Vector2(0, 32), "%d m" % roundi(me.distance_to(game.cooler.position)), 14, kc)
		var list: Array = game.bombs_of(game.local())
		list.sort_custom(func(a: Bomb, b: Bomb) -> bool: return a.left > b.left)
		var used := PackedVector2Array()
		for b: Bomb in list:
			if b.carried or b.is_queued_for_deletion():
				continue
			var d := me.distance_to(b.global_position)
			var pl := _place(b.global_position + Vector3(0, 1.25, 0))
			var p: Vector2 = pl[0]
			for q in used:  # Marken, die übereinander liegen würden, nebeneinander stellen
				if absf(p.x - q.x) < 66.0 and absf(p.y - q.y) < 60.0:
					p.x = q.x + (66.0 if p.x >= q.x and q.x < size.x - 150.0 or q.x < 150.0 else -66.0)
			used.append(p)
			var hot := b.left < Bomb.URGENT and not b.frozen
			var pulse := 0.5 + 0.5 * sin(t * (12.0 if b.left > 5.0 else 24.0))
			var r := 21.0 + (4.0 * pulse if hot else 0.0)
			var col := Station.station_color(b.number)
			var heat := Color(0.5, 0.85, 1.0) if b.frozen else GameHud.heat_color(b.left)
			if pl[1]:
				var dir: Vector2 = pl[2]
				var side := Vector2(-dir.y, dir.x)
				draw_colored_polygon(PackedVector2Array([p + dir * (r + 19.0), p + dir * (r + 5.0) + side * 9.0, p + dir * (r + 5.0) - side * 9.0]), heat)
			draw_circle(p, r + 5.0, Color(0.01, 0.015, 0.02, 0.78))
			draw_arc(p, r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * b.fuse_ratio(), 48, heat, 4.0, true)
			draw_circle(p, r - 2.0, col.darkened(0.08))
			draw_string(UiKit.font(true), p + Vector2(-20.0, 10.0), str(b.number), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 28, Color.WHITE)
			_text(p + Vector2(0, r + 28.0), "%.1f" % b.left, 26 if not hot else 30, heat.lerp(Color.WHITE, 0.5 * pulse) if hot else heat)
			_text(p + Vector2(0, r + 47.0), "%d m" % roundi(d), 17, Color(0.9, 0.93, 0.96, 0.85))
		var tg := game.get_target()
		if not tg.is_empty():
			var c2: Color = tg["color"]
			var at: Vector3 = tg["pos"]
			var pl2 := _place(at + Vector3(0, 2.6, 0))
			var p2: Vector2 = pl2[0]
			var bob := Vector2(0, 4.0 * sin(t * 4.0)) if not pl2[1] else Vector2.ZERO
			p2 += bob
			if pl2[1]:
				var dir2: Vector2 = pl2[2]
				var side2 := Vector2(-dir2.y, dir2.x)
				draw_colored_polygon(PackedVector2Array([p2 + dir2 * 46.0, p2 + dir2 * 30.0 + side2 * 10.0, p2 + dir2 * 30.0 - side2 * 10.0]), Color.WHITE)
			else:
				draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, 42), p2 + Vector2(-11, 25), p2 + Vector2(11, 25)]), Color.WHITE)
			draw_rect(Rect2(p2 - Vector2(27, 27), Vector2(54, 54)), Color.WHITE)
			draw_rect(Rect2(p2 - Vector2(23, 23), Vector2(46, 46)), c2)
			draw_string(UiKit.font(true), p2 + Vector2(-25.0, 13.0), str(tg["number"]), HORIZONTAL_ALIGNMENT_CENTER, 50.0, 36, Color.WHITE)
			_text(p2 + Vector2(0, 62), "%d m" % roundi(me.distance_to(at)), 20, Color.WHITE)


# --- Minikarte -------------------------------------------------------------------

class MiniMap extends Control:
	## Zwei Ansichten (Einstellung Settings.map_rotate, Umschalten mit N bzw. Back/Ansicht-Taste am Controller):
	##  - Norden oben: der ganze Hof, der Pfeil wandert über die Karte
	##  - Drehend: der Pfeil bleibt in der Mitte und zeigt nach oben, die Karte dreht und verschiebt sich (wie im Landwirtschafts-Simulator)
	const ROT_SCALE := 3.2  ## Pixel pro Meter in der drehenden Ansicht

	var game: DeliveryGame
	var cart: Cart
	var rotating: bool = false

	var _f := Vector2(0.0, -1.0)  ## Fahrtrichtung in Weltkoordinaten (x, z)
	var _r := Vector2(1.0, 0.0)  ## "rechts" davon

	var _yard: MeshInstance2D

	func _ready() -> void:
		clip_contents = true
		_build_yard()

	func _process(_d: float) -> void:
		queue_redraw()

	func _w2m(x: float, z: float) -> Vector2:
		if not rotating:
			return Vector2((x + Yard.HALF_X) / (Yard.HALF_X * 2.0) * size.x,
				(z + Yard.HALF_Z) / (Yard.HALF_Z * 2.0) * size.y)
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

	## Der Hof selbst ändert sich nie: einmal in Metern als ein einziges Mesh gebaut und danach nur noch
	## verschoben, gedreht und skaliert (jedes Bild neu zu zeichnen kostete mehr als die ganze 3D-Szene).
	func _build_yard() -> void:
		var v := PackedVector2Array()
		var cols := PackedColorArray()
		var add := func(poly: PackedVector2Array, col: Color) -> void:
			for k in Geometry2D.triangulate_polygon(poly):
				v.append(poly[k])
				cols.append(col)
		var rect := func(x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
			add.call(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]), col)
		var disc := func(c: Vector2, r: float, col: Color) -> void:
			var q := PackedVector2Array()
			for k in 28:
				q.append(c + Vector2.from_angle(TAU * k / 28.0) * r)
			add.call(q, col)
		var o := PackedVector2Array(Yard.OUTLINE)
		add.call(o, Color(0.075, 0.09, 0.11, 0.95))
		rect.call(-61.5, -43.6, -23.5, -13.6, Color(0.13, 0.15, 0.17))
		rect.call(-Yard.RAMP_X, Yard.RAMP_Z0, Yard.RAMP_X, Yard.RAMP_Z1, Color(0.16, 0.17, 0.18))
		rect.call(Yard.DECK.position.x, Yard.DECK.position.y, Yard.DECK.end.x, Yard.DECK.end.y, Color(0.21, 0.22, 0.23))
		disc.call(Vector2(Yard.ISLAND.x, Yard.ISLAND.y), Yard.ISLAND_R, Color(0.36, 0.33, 0.28))
		for t: Array in Yard.TANKS:
			disc.call(Vector2(t[0], t[1]), float(t[2]), Color(0.46, 0.45, 0.42))
		for s: Dictionary in Yard.solids:
			var kind: String = s["kind"]
			if kind == "" or kind == "tank" and (s["h"] as Vector2).x > 3.4 or kind == "wall" or kind == "edge":
				continue
			var hh: Vector2 = s["h"]
			var c: Vector2 = s["c"]
			var cs := cos(float(s["yaw"]))
			var sn := sin(float(s["yaw"]))
			var q := PackedVector2Array()
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var l := k * hh
				q.append(Vector2(c.x + l.x * cs + l.y * sn, c.y - l.x * sn + l.y * cs))
			var col: Color = s["col"]
			add.call(q, col.lerp(Color(0.5, 0.55, 0.6), 0.35) if kind != "low" else col.darkened(0.3))
		for k in o.size():
			var a := o[k]
			var b := o[(k + 1) % o.size()]
			var nrm := (b - a).orthogonal().normalized() * 0.35
			add.call(PackedVector2Array([a + nrm, b + nrm, b - nrm, a - nrm]), Color(0.75, 0.8, 0.85, 0.55))
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = cols
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var bg := ColorRect.new()
		bg.color = Color(0.015, 0.02, 0.03, 0.92)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.show_behind_parent = true
		add_child(bg)
		_yard = MeshInstance2D.new()
		_yard.mesh = mesh
		_yard.show_behind_parent = true
		add_child(_yard)

	func _draw() -> void:
		rotating = Settings.map_rotate and cart != null
		if rotating:
			var fwd := cart.get_forward()
			_f = Vector2(fwd.x, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else _f
			_r = Vector2(-_f.y, _f.x)
		var o := _w2m(0.0, 0.0)
		_yard.transform = Transform2D(_w2m(1.0, 0.0) - o, _w2m(0.0, 1.0) - o, o)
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
		if game.cooler.active:
			var km := _w2m(game.cooler.position.x, game.cooler.position.z)
			draw_circle(km, 5.0, Color(0.4, 0.8, 1.0))
			draw_arc(km, 5.0, 0.0, TAU, 14, Color.WHITE, 1.2)
		for b: Bomb in game.bombs_of(game.local()):
			if b.carried:
				continue
			var m := _w2m(b.global_position.x, b.global_position.z)
			var hot := b.left < Bomb.URGENT
			draw_circle(m, 7.5 + (2.5 * pulse if hot else 0.0), Color(1.0, 0.15, 0.1) if hot else Color(0.05, 0.05, 0.07))
			draw_circle(m, 6.0, Station.station_color(b.number))
			draw_string(UiKit.font(true), m + Vector2(-6.0, 5.0), str(b.number), HORIZONTAL_ALIGNMENT_CENTER, 12.0, 13, Color(0.03, 0.03, 0.05))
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
			# Nordmarke am Kartenrand (Norden = -Z)
			var n := Vector2(Vector2(0.0, -1.0).dot(_r), -Vector2(0.0, -1.0).dot(_f))
			var half := size * 0.5 - Vector2(13.0, 13.0)
			var t := minf(half.x / maxf(absf(n.x), 0.001), half.y / maxf(absf(n.y), 0.001))
			var np := size * 0.5 + n * t
			draw_circle(np, 9.0, Color(0.02, 0.03, 0.05, 0.9))
			draw_arc(np, 9.0, 0.0, TAU, 16, Color(1, 1, 1, 0.8), 1.2)
			draw_string(UiKit.font(true), np + Vector2(-8.0, 6.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 16.0, 15, Color(1.0, 0.82, 0.3))


func _update_scoreboard() -> void:
	if game.mode == Net.Mode.COOP:
		_team_label.text = "TEAM  %d Bomben  ·  %d Punkte" % [game.team_delivered(), game.team_points()]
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
		var nm := UiKit.label(ps.player_name + (" (weg)" if ps.away else (" (raus)" if ps.out else "")), 20, UiKit.PAPER if not ps.is_local else Color(1.0, 0.9, 0.4), true)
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
	if event.is_action_pressed("bomb_drop") and not event.is_echo() and _pause == null and _result == null:
		game.request_drop()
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
	_hint.text = "RT Gas  ·  LT Bremse/Rückwärts  ·  Stick lenken  ·  A springen  ·  B Bombe abstellen  ·  Y Kamera  ·  X aufstellen  ·  Menü-Taste Pause" if _using_pad \
		else "WASD fahren   ·   Leertaste springen   ·   E Bombe abstellen   ·   C Kamera   ·   R aufstellen   ·   Esc Pause"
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
	v.add_child(UiKit.label(_killer_text(result), 22, Color(1.0, 0.55, 0.4), true, HORIZONTAL_ALIGNMENT_CENTER))
	var rank: Array = result["ranking"]
	if int(result["mode"]) == Net.Mode.COOP:
		v.add_child(UiKit.label("%d" % int(result["team_delivered"]), 140, Color(0.6, 1.0, 0.7), true, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UiKit.label("BOMBEN ALS TEAM  ·  %d PUNKTE" % int(result["team_points"]), 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		var head := "Unentschieden!"
		var hc := Color(1.0, 0.8, 0.15)
		if not bool(result["draw"]) and int(result["winner"]) >= 0:
			var w: Dictionary = rank[0]
			head = "%s überlebt!" % str(w["name"])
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
		row.add_child(UiKit.label("%d Bomben   %s" % [int(e["delivered"]), Leaderboard.clock(float(e.get("time", 0.0)))], 22, UiKit.PAPER, false, HORIZONTAL_ALIGNMENT_RIGHT))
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
