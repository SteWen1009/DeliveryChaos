class_name ChoiceRow
extends Button
## Eine Einstellungszeile: links der Titel, rechts "◀ Wert ▶".
## Controller/Tastatur: links/rechts ändert, A/Enter schaltet weiter. Maus: Klick weiter, Klick auf ◀ oder Rechtsklick zurück.

signal value_changed(index: int)

var options: Array = []
var value: int = 0
var wrap: bool = true
var hint: String = ""

var _title: Label
var _value_label: Label
var _arrows: Array[Label] = []
var _on: bool = false


func setup(title_text: String, option_names: Array, start: int, hint_text: String = "") -> ChoiceRow:
	options = option_names
	value = clampi(start, 0, maxi(options.size() - 1, 0))
	hint = hint_text
	custom_minimum_size = Vector2(0.0, 46.0)
	focus_mode = Control.FOCUS_ALL
	text = ""
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 16.0
	row.offset_right = -16.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_title = UiKit.label(title_text, 21, UiKit.PAPER, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_title)
	_arrows.append(UiKit.label("◀", 21, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(_arrows[0])
	_value_label = UiKit.label("", 21, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value_label.custom_minimum_size = Vector2(290.0, 0.0)
	row.add_child(_value_label)
	_arrows.append(UiKit.label("▶", 21, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(_arrows[1])
	for a in _arrows:
		a.custom_minimum_size = Vector2(28.0, 0.0)
		a.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style()
	_refresh()
	pressed.connect(func() -> void: step(1))
	UiNav.on_mark(self, mark)
	return self


## Zeile hervorheben oder wieder normal zeichnen.
func mark(on: bool) -> void:
	_on = on
	_style()


## Von außen gesetzter Wert (z. B. Voreinstellung) ohne value_changed.
func set_value(index: int) -> void:
	value = clampi(index, 0, maxi(options.size() - 1, 0))
	_refresh()


func step(direction: int) -> void:
	if options.is_empty():
		return
	var n := options.size()
	var nv := value + direction
	if wrap:
		nv = posmod(nv, n)
	else:
		nv = clampi(nv, 0, n - 1)
	if nv == value:
		return
	value = nv
	Audio.ui_click()
	_refresh()
	# der Pfeil in diese Richtung blinkt kurz auf
	var a := _arrows[0 if direction < 0 else 1]
	a.self_modulate = Color(2.2, 2.2, 2.2)
	a.create_tween().tween_property(a, "self_modulate", Color.WHITE, 0.25)
	value_changed.emit(value)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		accept_event()
		step(-1)
	elif event.is_action_pressed("ui_right"):
		accept_event()
		step(1)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		var at_left := absf(mb.global_position.x - _arrows[0].get_global_rect().get_center().x) < 34.0
		if mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and at_left):
			accept_event()
			step(-1)


func _refresh() -> void:
	if options.is_empty():
		return
	_value_label.text = str(options[value])
	_arrows[0].modulate.a = 1.0 if value > 0 or wrap else 0.15
	_arrows[1].modulate.a = 1.0 if value < options.size() - 1 or wrap else 0.15


func _style() -> void:
	var acc := UiKit.accent()
	add_theme_stylebox_override("normal", UiKit.box(Color(0.05, 0.09, 0.13, 0.78), 5, 1, Color(1, 1, 1, 0.1)))
	add_theme_stylebox_override("hover", UiKit.box(Color(0.05, 0.09, 0.13, 0.78), 5, 1, Color(1, 1, 1, 0.1)))
	add_theme_stylebox_override("pressed", UiKit.box(Color(0.08, 0.13, 0.18, 0.9), 5, 1, Color(acc, 0.8)))
	add_theme_stylebox_override("focus", UiKit.box(Color(acc, 0.22), 5, 2, acc))
	if _title != null:
		for a in _arrows:
			a.add_theme_color_override("font_color", acc.lightened(0.45) if _on else UiKit.MUTED)
