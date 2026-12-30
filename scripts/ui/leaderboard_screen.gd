class_name LeaderboardScreen
extends Control
## Bestenlisten im Hauptmenü, ein Reiter je Karte (Klick, links/rechts oder LB/RB). Hoch/runter blättert, B bzw. Esc schließt.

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
	var names: Array = []
	for i in Maps.LIST.size():
		names.append(Maps.map_name(i))
	var tabs := UiKit.tab_bar(names, show_map)
	_tabs = tabs.get_meta("tabs")
	page.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 480.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_status = UiKit.label("", 16, UiKit.MUTED, false)
	page.add_child(_status)
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 26, Vector2(0.0, 58.0))
	back.pressed.connect(close)
	page.add_child(back)
	UiNav.badge(back, "B")
	_scroll = scroll
	show_map(Settings.map)
	Online.updated.connect(_fill)
	Online.refresh()
	UiNav.focus.call_deferred(back)


var _scroll: ScrollContainer
var _tabs: Array[Button] = []
var _map: int = 0
var _status: Label
var _to: float = 0.0  ## Ziel beim Blättern


func show_map(i: int) -> void:
	_map = posmod(i, Maps.LIST.size())
	for k in _tabs.size():
		UiKit.style_tab(_tabs[k], k == _map)
	_fill()
	_scroll.scroll_vertical = 0
	_to = 0.0


## Tabelle zeichnen; auch, sobald neue Daten aus dem Netz da sind.
func _fill() -> void:
	_status.text = Online.status_text()
	_status.visible = Online.enabled()
	for c in _scroll.get_children():
		c.queue_free()
	var table := Leaderboard.build_table(_map, 100, Settings.player_name)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(table)


func _process(delta: float) -> void:
	var end := maxf(0.0, _scroll.get_v_scroll_bar().max_value - _scroll.size.y)
	var stick := Input.get_joy_axis(Pads.device, JOY_AXIS_RIGHT_Y)
	if absf(stick) > 0.25:
		_to += stick * 1100.0 * delta
	_to = clampf(_to, 0.0, end)
	if UiNav.pointer:
		_to = _scroll.scroll_vertical  # Mausrad
	else:
		_scroll.scroll_vertical = roundi(lerpf(_scroll.scroll_vertical, _to, 1.0 - exp(-16.0 * delta)))


func _input(event: InputEvent) -> void:
	var turn := UiKit.tab_step(event)
	if turn != 0:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
		Audio.ui_click()
		show_map(_map + turn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		Audio.ui_click()
		show_map(_map + (1 if event.is_action_pressed("ui_right") else -1))
	elif event.is_action_pressed("ui_up", true):
		_to -= 90.0
	elif event.is_action_pressed("ui_down", true):
		_to += 90.0


func close() -> void:
	Audio.ui_click()
	closed.emit()
	queue_free()
