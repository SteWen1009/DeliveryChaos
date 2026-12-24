class_name LeaderboardScreen
extends Control
## Bestenlisten im Hauptmenü, ein Reiter je Karte (Klick, Links/Rechts oder Schulterknöpfe). B bzw. Esc schließt.

signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.005, 0.012, 0.02, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := UiKit.panel(Color(0.02, 0.035, 0.055, 0.97), 12, Color(UiKit.accent(), 0.6))
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(frame)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.custom_minimum_size = Vector2(760.0, 0.0)
	frame.add_child(page)
	page.add_child(UiKit.label("BESTENLISTE", 34, UiKit.PAPER, true))
	page.add_child(UiKit.label("Wie viele Bomben bis zur ersten Explosion? Jeder Fahrername zählt mit seinem besten Ergebnis.",
		17, UiKit.MUTED, false))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	page.add_child(tabs)
	for i in Maps.LIST.size():
		var t := UiKit.button(Maps.map_name(i), UiKit.AUTO, 24, Vector2(0.0, 54.0))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.pressed.connect(func() -> void:
			Audio.ui_click()
			show_map(i))
		tabs.add_child(t)
		_tabs.append(t)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 480.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	page.add_child(scroll)
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 26, Vector2(0.0, 58.0))
	back.pressed.connect(close)
	page.add_child(back)
	page.add_child(UiKit.label("LB / RB: Karte wechseln   ·   Steuerkreuz hoch/runter: scrollen   ·   B: zurück", 15, UiKit.MUTED, false))
	back.grab_focus()
	_scroll = scroll
	show_map(Settings.map)


var _scroll: ScrollContainer
var _tabs: Array[Button] = []
var _map: int = 0


func show_map(i: int) -> void:
	_map = posmod(i, Maps.LIST.size())
	for k in _tabs.size():
		var on := k == _map
		_tabs[k].add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.accent(), 0.85) if on else Color(0.05, 0.09, 0.13, 0.85), 5, 2 if on else 1, Color.WHITE if on else Color(1, 1, 1, 0.12)))
		_tabs[k].add_theme_color_override("font_color", UiKit.on_accent() if on else UiKit.MUTED)
	for c in _scroll.get_children():
		c.queue_free()
	var table := Leaderboard.build_table(_map, 100, Settings.player_name)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(table)
	_scroll.scroll_vertical = 0


func _process(delta: float) -> void:
	if _scroll == null:
		return
	var dir := Input.get_axis("ui_up", "ui_down")
	if absf(dir) > 0.3:
		_scroll.scroll_vertical += int(dir * 700.0 * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_LEFT_SHOULDER or jb == JOY_BUTTON_RIGHT_SHOULDER:
			Audio.ui_click()
			show_map(_map + (1 if jb == JOY_BUTTON_RIGHT_SHOULDER else -1))
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	Audio.ui_click()
	closed.emit()
	queue_free()
