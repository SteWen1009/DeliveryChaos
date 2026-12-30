class_name SwatchRow
extends PanelContainer
## Eine Zeile mit Farbfeldern (Spielerfarbe, Hautfarbe): links/rechts wechselt sofort, mit der Maus anklicken.

signal picked(index: int)

var index: int = 0
var _title: String
var _colors: Array[Color] = []
var _names: Array[String] = []
var _fields: Array[Button] = []
var _on: bool = false
var field_width: float = 34.0


func setup(title: String, colors: Array[Color], names: Array[String], start: int) -> SwatchRow:
	_title = title
	_colors = colors
	_names = names
	index = start
	return self


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	add_child(row)
	var l := UiKit.label(_title, 15, UiKit.MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	for i in _colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(field_width, 34.0)
		b.tooltip_text = _names[i]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(pick.bind(i))
		row.add_child(b)
		_fields.append(b)
	UiNav.on_mark(self, func(on: bool) -> void:
		_on = on
		refresh())
	refresh()


func pick(i: int) -> void:
	index = i
	Audio.ui_click()
	refresh()
	picked.emit(i)


func _gui_input(event: InputEvent) -> void:
	var d := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
	if d != 0:
		accept_event()
		pick(posmod(index + d, _colors.size()))


func refresh() -> void:
	var acc := UiKit.accent()
	add_theme_stylebox_override("panel", UiKit.box(Color(acc, 0.16) if _on else Color(0.05, 0.09, 0.13, 0.85), 5, 2,
		acc if _on else Color(1, 1, 1, 0.12), 10.0))
	for i in _fields.size():
		var sel := i == index
		_fields[i].add_theme_stylebox_override("normal", UiKit.box(_colors[i], 6, 3 if sel else 0, Color.WHITE))
		_fields[i].add_theme_stylebox_override("hover", UiKit.box(_colors[i].lightened(0.2), 6, 3 if sel else 2, Color.WHITE))
		_fields[i].add_theme_stylebox_override("pressed", UiKit.box(_colors[i].darkened(0.2), 6, 3, Color.WHITE))
