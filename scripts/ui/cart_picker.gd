class_name CartPicker
extends Button
## Wagenauswahl im Hauptmenü: "◀ SCHUBKARRE ▶" mit kurzer Beschreibung und Balken für die Fahrwerte.
## Links/rechts (Tasten, Steuerkreuz, Stick) wechselt, Klick oder A schaltet weiter, Klick auf die Pfeile geht vor und zurück.

signal picked(kind: int)

const STAT_NAMES: PackedStringArray = ["TEMPO", "BESCHLEUNIGUNG", "WENDIGKEIT", "BOMBE SITZT"]

var kind: int = 0
var _on: bool = false  ## gerade markiert

var _name: Label
var _text: Label
var _dots: Label
var _arrows: Array[Label] = []
var _bars: Array[ColorRect] = []
var _shown: Array[float] = [0.0, 0.0, 0.0, 0.0]


func _ready() -> void:
	kind = Settings.cart
	custom_minimum_size = Vector2(362.0, 176.0)
	focus_mode = Control.FOCUS_ALL
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	v.add_theme_constant_override("separation", 5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	_arrows.append(UiKit.label("◀", 24, UiKit.PAPER, true))
	top.add_child(_arrows[0])
	_name = UiKit.label("", 24, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name)
	_arrows.append(UiKit.label("▶", 24, UiKit.PAPER, true))
	top.add_child(_arrows[1])
	_text = UiKit.label("", 14, UiKit.PAPER, false, HORIZONTAL_ALIGNMENT_CENTER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(0.0, 40.0)
	v.add_child(_text)
	for i in 4:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		var l := UiKit.label(STAT_NAMES[i], 12, UiKit.PAPER, true)
		l.custom_minimum_size = Vector2(124.0, 0.0)
		row.add_child(l)
		var back := ColorRect.new()
		back.color = Color(1, 1, 1, 0.13)
		back.custom_minimum_size = Vector2(0.0, 6.0)
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(back)
		var bar := ColorRect.new()
		bar.anchor_bottom = 1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(bar)
		_bars.append(bar)
	UiNav.on_mark(self, func(on: bool) -> void:
		_on = on
		refresh())
	pressed.connect(func() -> void: step(1))
	refresh()


func step(d: int) -> void:
	kind = posmod(kind + d, Carts.LIST.size())
	Audio.ui_click()
	refresh()
	# Name rutscht kurz aus der Richtung herein, in die man geblättert hat
	_name.modulate.a = 0.2
	_name.create_tween().tween_property(_name, "modulate:a", 1.0, 0.18)
	picked.emit(kind)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		accept_event()
		step(-1)
	elif event.is_action_pressed("ui_right"):
		accept_event()
		step(1)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.position.x < size.x * 0.25):
			accept_event()
			step(-1)


func refresh() -> void:
	var acc := UiKit.accent()
	_name.text = str(Carts.LIST[kind]["name"])
	_text.text = str(Carts.LIST[kind]["text"])
	for a in _arrows:
		a.add_theme_color_override("font_color", acc if _on else UiKit.PAPER)
	for b in _bars:
		b.color = acc
	add_theme_stylebox_override("normal", UiKit.box(Color(0.04, 0.09, 0.13, 0.68), 5, 0, Color.TRANSPARENT))
	add_theme_stylebox_override("hover", UiKit.box(Color(0.04, 0.09, 0.13, 0.68), 5, 0, Color.TRANSPARENT))
	add_theme_stylebox_override("pressed", UiKit.box(Color(0.06, 0.12, 0.17, 0.9), 5, 1, acc))
	add_theme_stylebox_override("focus", UiKit.box(Color(acc, 0.12), 5, 2, acc))


func _process(dt: float) -> void:
	var goal := Carts.stats(kind)
	for i in 4:
		_shown[i] = lerpf(_shown[i], goal[i], 1.0 - exp(-10.0 * dt))
		_bars[i].anchor_right = _shown[i]
