class_name NameDialog
extends Control
## Fahrername eingeben. Beim ersten Start Pflicht (kein Abbrechen), später über "Name ändern" mit Abbrechen.
## Tastatur: einfach tippen. Controller: Bildschirmtastatur (Steuerkreuz wählt, A tippt, X löscht, Y Leerzeichen, Menü-Taste fertig).

signal confirmed(player_name: String)
signal cancelled

const MAX_LEN := 14
const ROWS: Array[String] = ["1234567890", "QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNMß"]

var mandatory: bool = true
var _before: String = ""
var _checking: bool = false
var _edit: LineEdit
var _ok: Button
var _hint: Label


func setup(is_mandatory: bool, current: String) -> void:
	mandatory = is_mandatory
	_before = current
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
	var frame := UiKit.panel(Color(0.02, 0.035, 0.055, 0.97), 12, Color(UiKit.accent(), 0.5))
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(frame)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.custom_minimum_size = Vector2(900.0, 0.0)
	frame.add_child(page)

	page.add_child(UiKit.label("WILLKOMMEN BEI DELIVERY CHAOS!" if mandatory else "NAME ÄNDERN", 36, UiKit.PAPER, true))
	_hint = UiKit.label(L.t("Wie heißt du? Mit diesem Namen stehst du für alle sichtbar in der Online-Bestenliste (höchstens %d Zeichen).") % MAX_LEN, 18, UiKit.MUTED, false)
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
			var b := UiKit.button(ch, UiKit.AUTO, 22, Vector2(64.0, 52.0))
			var c: String = ch
			b.pressed.connect(func(): _type(c))
			row.add_child(b)
			if first_key == null:
				first_key = b
		if row_chars == ROWS[ROWS.size() - 1]:
			var back := UiKit.button("⌫", UiKit.AUTO, 22, Vector2(96.0, 52.0))
			back.pressed.connect(_backspace)
			back.add_child(_corner("X"))
			row.add_child(back)
	var space := UiKit.button("LEERZEICHEN", UiKit.AUTO, 20, Vector2(0.0, 52.0))
	space.pressed.connect(func(): _type(" "))
	UiNav.badge(space, "Y")
	board.add_child(space)

	_ok = UiKit.button("LOS GEHT'S" if mandatory else "ÜBERNEHMEN", UiKit.AUTO, 30, Vector2(0.0, 68.0))
	_ok.pressed.connect(_confirm)
	UiNav.badge(_ok, "MENU")
	page.add_child(_ok)
	if not mandatory:
		var cancel := UiKit.button("ABBRECHEN", UiKit.AUTO, 22, Vector2(0.0, 52.0))
		cancel.pressed.connect(func() -> void:
			if not _checking:
				Audio.ui_click()
				cancelled.emit())
		UiNav.badge(cancel, "B")
		page.add_child(cancel)
	_update_ok()
	if not UiNav.pad:
		_edit.grab_focus()
		_edit.caret_column = _edit.text.length()
	else:
		_edit.focus_mode = Control.FOCUS_CLICK  # mit dem Steuerkreuz nicht ins Textfeld geraten
		UiNav.focus(first_key)


## Kleines Controller-Symbol in der Ecke einer Taste.
func _corner(kind: String) -> Glyph:
	var g := Glyph.pad(kind, 20.0, Glyph.When.PAD)
	g.position = Vector2(4.0, 4.0)
	return g


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _checking:
			return
		if not mandatory:
			Audio.ui_click()
			cancelled.emit()
		elif event is InputEventJoypadButton:
			_backspace()  # B löscht den letzten Buchstaben, Abbrechen gibt es hier nicht
	elif event is InputEventJoypadButton and event.pressed:
		var b := (event as InputEventJoypadButton).button_index
		if b == Pads.button("X"):
			_backspace()
		elif b == Pads.button("Y"):
			_type(" ")
		elif b == JOY_BUTTON_START:
			_confirm()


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


## Dein bisheriger Name ist online schon vergeben: gleich dazuschreiben, warum gefragt wird.
func explain_taken(old_name: String) -> void:
	_hint.text = L.t("„%s“ gehört online schon jemand anderem. Such dir einen anderen Namen aus, deine Ergebnisse bleiben.") % old_name


func _confirm() -> void:
	var n := _edit.text.strip_edges().substr(0, MAX_LEN).strip_edges()
	if _checking:
		return
	if n.is_empty():
		_hint.text = "Bitte gib einen Namen ein."
		return
	Audio.ui_click()
	if mandatory or Leaderboard.key_of(n) != Leaderboard.key_of(_before):
		_checking = true
		_hint.text = "Einen Moment, der Name wird geprüft …"
		var c := await Online.claim(n)
		_checking = false
		if is_queued_for_deletion():
			return
		if c == Online.Claim.TAKEN:
			_hint.text = L.t("„%s“ ist schon vergeben. Bitte nimm einen anderen Namen.") % n
			_hint.add_theme_color_override("font_color", Color(1.0, 0.6, 0.35))
			return
	confirmed.emit(n)
