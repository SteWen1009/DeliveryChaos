class_name NameDialog
extends Control
## Fahrername eingeben. Beim ersten Start Pflicht (kein Abbrechen), später über "Name ändern" mit Abbrechen.
## Tastatur: einfach tippen. Controller: Bildschirmtastatur (Steuerkreuz, A tippt, B löscht den letzten Buchstaben).

signal confirmed(player_name: String)
signal cancelled

const MAX_LEN := 14
const ACCENT := Color("ffc20e")
const ROWS: Array[String] = ["1234567890", "QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNMß"]

var mandatory: bool = true
var _edit: LineEdit
var _ok: Button
var _hint: Label


func setup(is_mandatory: bool, current: String) -> void:
	mandatory = is_mandatory
	_build(current)


func _build(current: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := UiKit.panel(Color(0.02, 0.035, 0.055, 0.97), 12, Color(1.0, 0.76, 0.1, 0.5))
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(frame)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.custom_minimum_size = Vector2(900.0, 0.0)
	frame.add_child(page)

	page.add_child(UiKit.label("WILLKOMMEN BEI DELIVERY CHAOS!" if mandatory else "NAME ÄNDERN", 36, UiKit.PAPER, true))
	_hint = UiKit.label("Wie heißt du? Diesen Namen sehen deine Mitspieler (höchstens %d Zeichen)." % MAX_LEN, 18, UiKit.MUTED, false)
	page.add_child(_hint)

	_edit = LineEdit.new()
	_edit.max_length = MAX_LEN
	_edit.placeholder_text = "Dein Fahrername"
	_edit.custom_minimum_size = Vector2(0.0, 66.0)
	_edit.add_theme_font_size_override("font_size", 34)
	_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit.text = current if current != "Fahrer" or not mandatory else ""
	_edit.text_changed.connect(func(_t: String) -> void: _update_ok())
	_edit.text_submitted.connect(func(_t: String) -> void: _confirm())
	page.add_child(_edit)

	# Bildschirmtastatur für den Controller
	var board := VBoxContainer.new()
	board.add_theme_constant_override("separation", 5)
	page.add_child(board)
	var first_key: Button = null
	for row_chars in ROWS:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 5)
		board.add_child(row)
		for ch in row_chars:
			var b := UiKit.button(ch, ACCENT, 22, Vector2(64.0, 52.0))
			var c: String = ch
			b.pressed.connect(func(): _type(c))
			row.add_child(b)
			if first_key == null:
				first_key = b
		if row_chars == ROWS[ROWS.size() - 1]:
			var back := UiKit.button("⌫", ACCENT, 22, Vector2(96.0, 52.0))
			back.pressed.connect(_backspace)
			row.add_child(back)
	var space := UiKit.button("LEERZEICHEN", ACCENT, 20, Vector2(0.0, 52.0))
	space.pressed.connect(func(): _type(" "))
	board.add_child(space)

	_ok = UiKit.button("LOS GEHT'S" if mandatory else "ÜBERNEHMEN", ACCENT, 30, Vector2(0.0, 68.0))
	_ok.pressed.connect(_confirm)
	page.add_child(_ok)
	if not mandatory:
		var cancel := UiKit.button("ABBRECHEN", ACCENT, 22, Vector2(0.0, 52.0))
		cancel.pressed.connect(func(): Audio.ui_click(); cancelled.emit())
		page.add_child(cancel)
	_update_ok()
	if Input.get_connected_joypads().is_empty():
		_edit.grab_focus()
		_edit.caret_column = _edit.text.length()
	else:
		first_key.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not mandatory:
			cancelled.emit()
		elif event is InputEventJoypadButton:
			_backspace()  # B am Controller löscht den letzten Buchstaben


func _type(ch: String) -> void:
	Audio.ui_click()
	if _edit.text.length() >= MAX_LEN:
		return
	var t := _edit.text
	var capital := t.is_empty() or t.ends_with(" ")
	_edit.text = t + (ch.to_upper() if capital else ch.to_lower() if ch != "ß" else ch)
	_edit.caret_column = _edit.text.length()
	_update_ok()


func _backspace() -> void:
	Audio.ui_click()
	_edit.text = _edit.text.substr(0, maxi(_edit.text.length() - 1, 0))
	_edit.caret_column = _edit.text.length()
	_update_ok()


func _update_ok() -> void:
	_ok.disabled = _edit.text.strip_edges().is_empty()


func _confirm() -> void:
	var n := _edit.text.strip_edges()
	if n.is_empty():
		_hint.text = "Bitte gib einen Namen ein."
		return
	Audio.ui_click()
	confirmed.emit(n.substr(0, MAX_LEN))
