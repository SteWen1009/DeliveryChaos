class_name GenderRow
extends PanelContainer
## Mann oder Frau: zwei Felder mit dem Zeichen ♂ bzw. ♀. Links/rechts wechselt, A schaltet um, Maus klickt direkt darauf.

signal picked(woman: bool)

var woman: bool = false
var _on: bool = false
var _tiles: Array[Button] = []


func _init(start: bool = false) -> void:
	woman = start
	focus_mode = Control.FOCUS_ALL


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for i in 2:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0.0, 58.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = ["Mann", "Frau"][i]
		b.pressed.connect(func() -> void: pick(i == 1))
		b.draw.connect(_draw_tile.bind(b, i == 1))
		row.add_child(b)
		_tiles.append(b)
	UiNav.on_mark(self, func(on: bool) -> void:
		_on = on
		refresh())
	refresh()


func pick(w: bool) -> void:
	if w == woman:
		return
	woman = w
	Audio.ui_click()
	refresh()
	picked.emit(w)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		accept_event()
		pick(event.is_action_pressed("ui_right"))
	elif event.is_action_pressed("ui_accept"):
		accept_event()
		pick(not woman)


func refresh() -> void:
	var acc := UiKit.accent()
	add_theme_stylebox_override("panel", UiKit.box(Color(acc, 0.16) if _on else Color(0.05, 0.09, 0.13, 0.85), 5, 2, acc if _on else Color(1, 1, 1, 0.12), 8.0))
	for i in _tiles.size():
		var sel := (i == 1) == woman
		var bg := acc if sel else Color(1, 1, 1, 0.05)
		_tiles[i].add_theme_stylebox_override("normal", UiKit.box(bg, 6, 0))
		_tiles[i].add_theme_stylebox_override("hover", UiKit.box(bg.lightened(0.12) if sel else Color(1, 1, 1, 0.14), 6, 0))
		_tiles[i].add_theme_stylebox_override("pressed", UiKit.box(bg.darkened(0.15), 6, 0))
		_tiles[i].queue_redraw()


## Kreis mit Pfeil nach rechts oben (♂) oder Kreuz nach unten (♀), gezeichnet, damit es überall gleich scharf ist.
func _draw_tile(b: Button, w: bool) -> void:
	var c := UiKit.on_accent() if w == woman else UiKit.MUTED
	var m := Vector2(b.size.x * 0.5 - 38.0, b.size.y * 0.5)
	var r := 9.5
	var t := 3.6
	if w:
		var k := m + Vector2(0.0, -6.0)
		b.draw_arc(k, r, 0.0, TAU, 40, c, t, true)
		b.draw_line(k + Vector2(0, r), k + Vector2(0, r + 15.0), c, t, true)
		b.draw_line(k + Vector2(-6.5, r + 8.0), k + Vector2(6.5, r + 8.0), c, t, true)
	else:
		var k := m + Vector2(-4.0, 4.0)
		var d := Vector2(0.7071, -0.7071)
		var tip := k + d * (r + 14.0)
		b.draw_arc(k, r, 0.0, TAU, 40, c, t, true)
		b.draw_line(k + d * r, tip - d * 1.0, c, t, true)
		b.draw_line(tip + Vector2(-10.0, 0.0), tip + Vector2(t * 0.5, 0.0), c, t, true)
		b.draw_line(tip, tip + Vector2(0.0, 10.0), c, t, true)
	var f := UiKit.font(true)
	b.draw_string(f, m + Vector2(24.0, 8.0), L.t("FRAU" if w else "MANN"), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, c)
