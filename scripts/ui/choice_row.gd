class_name ChoiceRow
extends Button
## Eine Einstellungszeile: links der Titel, rechts "◀ Wert ▶".
## Controller/Tastatur: links/rechts ändert, A/Enter schaltet weiter. Maus: Linksklick weiter, Rechtsklick zurück.

signal value_changed(index: int)

var options: Array = []
var value: int = 0
var wrap: bool = true
var hint: String = ""

var _title: Label
var _value_label: Label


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
	_value_label = UiKit.label("", 21, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value_label.custom_minimum_size = Vector2(230.0, 0.0)
	row.add_child(_value_label)
	_style()
	_refresh()
	mouse_entered.connect(Audio.ui_hover)
	pressed.connect(func() -> void: step(1))
	focus_entered.connect(_style)
	focus_exited.connect(_style)
	return self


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
	value_changed.emit(value)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		accept_event()
		step(-1)
	elif event.is_action_pressed("ui_right"):
		accept_event()
		step(1)
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		step(-1)


func _refresh() -> void:
	if options.is_empty():
		return
	var left := "◀  " if value > 0 or wrap else "    "
	var right := "  ▶" if value < options.size() - 1 or wrap else "    "
	_value_label.text = "%s%s%s" % [left, str(options[value]), right]


func _style() -> void:
	var acc := UiKit.accent()
	var focused := has_focus()
	add_theme_stylebox_override("normal", UiKit.box(Color(0.05, 0.09, 0.13, 0.78), 5, 1, Color(1, 1, 1, 0.1)))
	add_theme_stylebox_override("hover", UiKit.box(Color(0.08, 0.13, 0.18, 0.9), 5, 1, Color(acc, 0.6)))
	add_theme_stylebox_override("pressed", UiKit.box(Color(0.08, 0.13, 0.18, 0.9), 5, 1, Color(acc, 0.8)))
	add_theme_stylebox_override("focus", UiKit.box(Color(acc, 0.22), 5, 2, acc))
	if _title != null:
		_title.add_theme_color_override("font_color", acc if focused else UiKit.PAPER)
		_value_label.add_theme_color_override("font_color", acc if focused else UiKit.PAPER)
