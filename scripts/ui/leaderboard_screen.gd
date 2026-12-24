class_name LeaderboardScreen
extends Control
## Bestenliste im Hauptmenü. B bzw. Esc oder "Zurück" schließt.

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
	page.add_child(UiKit.label("Einzelspieler: Wie viele Bomben bis zur ersten Explosion? Jeder Fahrername zählt mit seinem besten Ergebnis.",
		17, UiKit.MUTED, false))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 480.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	page.add_child(scroll)
	var table := Leaderboard.build_table(100, Settings.player_name)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(table)
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 26, Vector2(0.0, 58.0))
	back.pressed.connect(close)
	page.add_child(back)
	page.add_child(UiKit.label("Steuerkreuz hoch/runter: scrollen   B: zurück", 15, UiKit.MUTED, false))
	back.grab_focus()
	_scroll = scroll


var _scroll: ScrollContainer


func _process(delta: float) -> void:
	if _scroll == null:
		return
	var dir := Input.get_axis("ui_up", "ui_down")
	if absf(dir) > 0.3:
		_scroll.scroll_vertical += int(dir * 700.0 * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	Audio.ui_click()
	closed.emit()
	queue_free()
