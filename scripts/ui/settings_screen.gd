class_name SettingsScreen
extends Control
## Einstellungen mit drei Reitern: GRAFIK (jede Option einzeln, plus Voreinstellung), TON, STEUERUNG.
## Bedienung: Maus, Tastatur oder Controller (Steuerkreuz wählt, links/rechts ändert, LB/RB wechselt den Reiter, B zurück).

signal closed(graphics_changed: bool)

const TAB_NAMES: Array[String] = ["GRAFIK", "TON", "STEUERUNG"]

var _pages: Array[VBoxContainer] = []
var _tab_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _hint: Label
var _preset_row: ChoiceRow
var _rows: Dictionary = {}
var _tab := 0
var _start_gfx: Dictionary


func _ready() -> void:
	_start_gfx = Settings.gfx.duplicate()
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
	page.custom_minimum_size = Vector2(900.0, 0.0)
	frame.add_child(page)

	page.add_child(UiKit.label("EINSTELLUNGEN", 34, UiKit.PAPER, true))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	page.add_child(tabs)
	for i in TAB_NAMES.size():
		var b := UiKit.button(TAB_NAMES[i], UiKit.AUTO, 22, Vector2(0.0, 46.0))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show_tab.bind(i, true))
		tabs.add_child(b)
		_tab_buttons.append(b)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0.0, 540.0)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(_scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(holder)
	_pages = [_build_graphics(), _build_audio(), _build_controls()]
	for p in _pages:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(p)

	_hint = UiKit.label("", 17, UiKit.MUTED, false)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(0.0, 48.0)
	page.add_child(_hint)
	var done := UiKit.button("SPEICHERN UND ZURÜCK", UiKit.AUTO, 26, Vector2(0.0, 58.0))
	done.pressed.connect(close)
	page.add_child(done)
	page.add_child(UiKit.label("Steuerkreuz: wählen   ◀ ▶: ändern   LB / RB: Reiter   B: zurück", 15, UiKit.MUTED, false))
	_show_tab(0, false)


func _show_tab(index: int, focus_page: bool) -> void:
	_tab = index
	for i in _pages.size():
		_pages[i].visible = i == index
		var b := _tab_buttons[i]
		b.set_meta("dc_auto_accent", true)
		UiKit.style_button(b, UiKit.accent(), UiKit.on_accent())
		if i == index:
			b.add_theme_stylebox_override("normal", UiKit.box(UiKit.accent().darkened(0.15), 5, 1, Color.WHITE))
			b.add_theme_color_override("font_color", UiKit.on_accent())
	_scroll.scroll_vertical = 0
	_hint.text = ""
	if focus_page:
		_focus_first(_pages[index])
		var f := get_viewport().gui_get_focus_owner()
		if f is ChoiceRow:
			_hint.text = (f as ChoiceRow).hint


func _focus_first(node: Node) -> bool:
	for c in node.get_children():
		if c is ChoiceRow or c is HSlider:
			(c as Control).grab_focus()
			return true
		if _focus_first(c):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_LEFT_SHOULDER:
			get_viewport().set_input_as_handled()
			Audio.ui_click()
			_show_tab(posmod(_tab - 1, TAB_NAMES.size()), true)
		elif jb == JOY_BUTTON_RIGHT_SHOULDER:
			get_viewport().set_input_as_handled()
			Audio.ui_click()
			_show_tab(posmod(_tab + 1, TAB_NAMES.size()), true)


func start_focus() -> void:
	_focus_first(_pages[_tab])
	var f := get_viewport().gui_get_focus_owner()
	if f is ChoiceRow:
		_hint.text = (f as ChoiceRow).hint


func close() -> void:
	Audio.ui_confirm()
	Settings.save_settings()
	closed.emit(Settings.gfx != _start_gfx)
	queue_free()


# --- Reiter GRAFIK ---------------------------------------------------------------

func _build_graphics() -> VBoxContainer:
	var v := _page_box()
	var preset_names: Array = Settings.QUALITY_NAMES.duplicate()
	preset_names.append("Eigene")
	_preset_row = ChoiceRow.new().setup("Voreinstellung", preset_names, _preset_value(),
		"Setzt alle Optionen darunter auf einmal. Danach kannst du jede einzeln ändern, dann steht hier „Eigene“.")
	_preset_row.wrap = false
	_preset_row.value_changed.connect(_on_preset)
	_hook_hint(_preset_row)
	v.add_child(_preset_row)
	v.add_child(_section("ODER JEDES EINZELN"))
	for gi in Settings.GFX_GROUPS.size():
		var g: Dictionary = Settings.GFX_GROUPS[gi]
		var row := ChoiceRow.new().setup(g["title"], g["levels"], Settings.group_level(gi), g["hint"])
		row.value_changed.connect(_on_group.bind(gi))
		_hook_hint(row)
		v.add_child(row)
		_rows[gi] = row
	v.add_child(_section("FENSTER"))
	var full := ChoiceRow.new().setup("Vollbild", ["Aus", "An"], 1 if Settings.fullscreen else 0, "Spiel im ganzen Bildschirm statt im Fenster.")
	full.value_changed.connect(func(i: int) -> void:
		Settings.fullscreen = i == 1
		Settings.apply_window())
	_hook_hint(full)
	v.add_child(full)
	var vs := ChoiceRow.new().setup("Vertikale Synchronisierung", ["Aus", "An"], 1 if Settings.vsync else 0,
		"An: kein Bildreißen, die Bildrate richtet sich nach dem Monitor. Aus: so schnell wie möglich.")
	vs.value_changed.connect(func(i: int) -> void:
		Settings.vsync = i == 1
		Settings.apply_window())
	_hook_hint(vs)
	v.add_child(vs)
	var fps := ChoiceRow.new().setup("Bildrate anzeigen", ["Aus", "An"], 1 if Settings.show_fps else 0, "Zeigt oben rechts die Bilder pro Sekunde (auch mit F3).")
	fps.value_changed.connect(func(i: int) -> void: Settings.show_fps = i == 1)
	_hook_hint(fps)
	v.add_child(fps)
	return v


func _preset_value() -> int:
	var i := Settings.preset_index()
	return i if i >= 0 else Settings.QUALITY_NAMES.size()


func _on_preset(index: int) -> void:
	if index >= Settings.QUALITY_NAMES.size():
		return  # "Eigene" ist nur eine Anzeige
	Settings.apply_preset(index)
	for gi in _rows:
		(_rows[gi] as ChoiceRow).set_value(Settings.group_level(gi))


func _on_group(index: int, group: int) -> void:
	Settings.apply_group(group, index)
	_preset_row.set_value(_preset_value())


# --- Reiter TON --------------------------------------------------------------------

func _build_audio() -> VBoxContainer:
	var v := _page_box()
	v.add_child(_slider_row("Musik / Ambiente", Settings.vol_music, func(x: float) -> void:
		Settings.vol_music = x
		Audio.refresh_volumes(), "Lautstärke der Musik und der Hintergrundgeräusche."))
	v.add_child(_slider_row("Effekte", Settings.vol_sfx, func(x: float) -> void:
		Settings.vol_sfx = x
		Audio.refresh_volumes(), "Aufprall, Lieferung, Menü."))
	v.add_child(_slider_row("Wagen & Figur", Settings.vol_cart, func(x: float) -> void:
		Settings.vol_cart = x
		Audio.refresh_volumes(), "Räder, Klappern, Schritte."))
	return v


# --- Reiter STEUERUNG --------------------------------------------------------------

func _build_controls() -> VBoxContainer:
	var v := _page_box()
	v.add_child(_section("MINIKARTE"))
	var maprow := ChoiceRow.new().setup("Ansicht der Minikarte", ["Norden oben (ganze Karte)", "Drehend (Pfeil immer oben)"],
		1 if Settings.map_rotate else 0,
		"Norden oben zeigt die ganze Karte. Drehend hält deinen Pfeil in der Mitte, die Karte dreht sich mit. Im Spiel umschalten: N bzw. Back-Taste.")
	maprow.value_changed.connect(func(i: int) -> void: Settings.map_rotate = i == 1)
	_hook_hint(maprow)
	v.add_child(maprow)
	v.add_child(_section("CONTROLLER"))
	var rumble := ChoiceRow.new().setup("Vibration", ["Aus", "An"], 1 if Settings.rumble else 0,
		"Der Controller vibriert bei Aufprall, Landung, Boost, Lieferung, Explosion und verlorener Bombe.")
	rumble.value_changed.connect(func(i: int) -> void:
		Settings.rumble = i == 1
		Rumble.pulse(0.5, 0.5, 0.25))
	_hook_hint(rumble)
	v.add_child(rumble)
	v.add_child(_slider_row("Vibrationsstärke", Settings.rumble_strength, func(x: float) -> void:
		Settings.rumble_strength = x
		Rumble.pulse(0.6, 0.6, 0.2), "Wie kräftig der Controller vibriert."))
	v.add_child(_section("TASTATUR"))
	v.add_child(_info("W A S D / Pfeile", "Fahren und lenken"))
	v.add_child(_info("Leertaste", "Springen"))
	v.add_child(_info("C", "Kamera wechseln"))
	v.add_child(_info("N", "Minikarte umschalten"))
	v.add_child(_info("E / Q", "Bombe abstellen"))
	v.add_child(_info("R", "Wagen aufstellen"))
	v.add_child(_info("Esc", "Pause"))
	v.add_child(_section("CONTROLLER (XBOX)"))
	v.add_child(_info("RT / LT", "Gas / Bremse und Rückwärts"))
	v.add_child(_info("Linker Stick", "Lenken"))
	v.add_child(_info("A", "Springen / im Menü bestätigen"))
	v.add_child(_info("Y", "Kamera wechseln"))
	v.add_child(_info("Back (Ansicht-Taste)", "Minikarte umschalten"))
	v.add_child(_info("X", "Wagen zurücksetzen"))
	v.add_child(_info("Menü-Taste (drei Striche)", "Pause-Menü"))
	return v


# --- Hilfen -------------------------------------------------------------------------

func _page_box() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	return v


func _section(text: String) -> Label:
	var l := UiKit.label(text, 15, UiKit.MUTED, true)
	l.custom_minimum_size = Vector2(0.0, 26.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


func _info(keys: String, what: String) -> Control:
	var h := HBoxContainer.new()
	var a := UiKit.label(keys, 19, UiKit.accent(), true)
	a.custom_minimum_size = Vector2(300.0, 0.0)
	h.add_child(a)
	h.add_child(UiKit.label(what, 19, UiKit.PAPER, false))
	return h


func _hook_hint(row: ChoiceRow) -> void:
	row.focus_entered.connect(func() -> void: _hint.text = row.hint)
	row.mouse_entered.connect(func() -> void: _hint.text = row.hint)


func _slider_row(title: String, value: float, cb: Callable, hint_text: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.05, 0.09, 0.13, 0.78), 5, 1, Color(1, 1, 1, 0.1)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	panel.add_child(h)
	var l := UiKit.label(title, 21, UiKit.PAPER, true)
	l.custom_minimum_size = Vector2(300.0, 0.0)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0.0, 32.0)
	s.focus_mode = Control.FOCUS_ALL
	h.add_child(s)
	var pct := UiKit.label("%d %%" % roundi(value * 100.0), 20, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	pct.custom_minimum_size = Vector2(70.0, 0.0)
	h.add_child(pct)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = "%d %%" % roundi(x * 100.0)
		cb.call(x))
	s.focus_entered.connect(func() -> void:
		_hint.text = hint_text
		l.add_theme_color_override("font_color", UiKit.accent()))
	s.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", UiKit.PAPER))
	return panel
