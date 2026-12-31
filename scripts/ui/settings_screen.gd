class_name SettingsScreen
extends Control
## Einstellungen in vier Reitern: GRAFIK (jede Option einzeln, plus Voreinstellung), ANZEIGE, TON, STEUERUNG (mit Tastenübersicht).
## Bedienung: Maus, Tastatur oder Controller (Steuerkreuz wählt, links/rechts ändert, LB/RB bzw. Tab wechselt den Reiter, B bzw. Esc zurück).
## Aus der Pause heraus (in_game) fehlt GRAFIK, weil die Karte dafür neu aufgebaut werden müsste.

signal closed(graphics_changed: bool)

## Aktion, Tasten, Controller-Symbole
const CONTROLS: Array = [
	["Gas geben", ["W", "↑"], ["RT"]],
	["Bremsen / rückwärts", ["S", "↓"], ["LT"]],
	["Lenken", ["A", "D", "←", "→"], ["LS"]],
	["Springen", ["Leertaste"], ["A"]],
	["Bombe abstellen", ["E", "Q"], ["B"]],
	["Wagen aufstellen", ["R"], ["X"]],
	["Gemeinheit einsetzen", ["F"], ["RB"]],
	["Kamera wechseln", ["C"], ["Y"]],
	["Umschauen", ["Maus ziehen"], ["RS"]],
	["Minikarte umschalten", ["N"], ["VIEW"]],
	["Pause", ["Esc"], ["MENU"]],
	["Musik an / aus", ["M"], []],
	["FPS anzeigen", ["F3"], []],
]

var in_game: bool = false

var _names: Array[String] = []
var _pages: Array[VBoxContainer] = []
var _lists: Array = []  ## je Reiter die Zeilen, die man auswählen kann
var _tabs: Array[Button] = []
var _scroll: ScrollContainer
var _hint: Label
var _done: Button
var _preset_row: ChoiceRow
var _fps_row: ChoiceRow
var _rows: Dictionary = {}
var _pad_words: Array = []  ## [Label, Knopf] in der Tastenübersicht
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
	page.custom_minimum_size = Vector2(980.0, 0.0)
	frame.add_child(page)
	page.add_child(UiKit.label("EINSTELLUNGEN", 34, UiKit.PAPER, true))

	_names = ["ANZEIGE", "TON", "STEUERUNG"]
	if not in_game:
		_names.push_front("GRAFIK")
	var bar := UiKit.tab_bar(_names, _show_tab)
	_tabs = bar.get_meta("tabs")
	page.add_child(bar)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0.0, 572.0)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(_scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(holder)
	for n in _names:
		_lists.append([])
		var p: VBoxContainer
		match n:
			"GRAFIK": p = _build_graphics()
			"ANZEIGE": p = _build_display()
			"TON": p = _build_audio()
			_: p = _build_controls()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(p)
		_pages.append(p)

	_hint = UiKit.label("", 17, UiKit.MUTED, false)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(0.0, 48.0)
	page.add_child(_hint)
	_done = UiKit.button("SPEICHERN UND ZURÜCK", UiKit.AUTO, 26, Vector2(0.0, 58.0))
	_done.pressed.connect(close)
	UiNav.badge(_done, "B")
	page.add_child(_done)
	_show_tab(0)
	Settings.changed.connect(_on_settings_changed)


## F3 kann die Anzeige umschalten, während die Einstellungen offen sind.
func _on_settings_changed() -> void:
	_fps_row.set_value(1 if Settings.show_fps else 0)


func _show_tab(index: int) -> void:
	_tab = posmod(index, _names.size())
	for i in _pages.size():
		_pages[i].visible = i == _tab
		UiKit.style_tab(_tabs[i], i == _tab)
	_scroll.scroll_vertical = 0
	_hint.text = ""
	var list: Array = _lists[_tab].duplicate()
	list.append(_done)
	UiNav.ring(list)
	start_focus()


## Erste Zeile des Reiters auswählen.
func start_focus() -> void:
	if is_inside_tree():
		UiNav.focus(_lists[_tab][0])


func _input(event: InputEvent) -> void:
	var turn := UiKit.tab_step(event)
	if turn != 0:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
		Audio.ui_click()
		_show_tab(_tab + turn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_queued_for_deletion():
		return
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
	_add(v, _preset_row)
	v.add_child(_section("ODER JEDES EINZELN"))
	for gi in Settings.GFX_GROUPS.size():
		var g: Dictionary = Settings.GFX_GROUPS[gi]
		var row := ChoiceRow.new().setup(g["title"], g["levels"], Settings.group_level(gi), g["hint"])
		row.value_changed.connect(_on_group.bind(gi))
		_add(v, row)
		_rows[gi] = row
	return v


# --- Reiter ANZEIGE ----------------------------------------------------------------

func _build_display() -> VBoxContainer:
	var v := _page_box()
	v.add_child(_section("SPRACHE / LANGUAGE"))
	_switch(v, "Sprache", ["Deutsch", "English"], Settings.language == "en", "Alle Texte im Spiel, auf Deutsch oder Englisch.",
		func(on: bool) -> void:
			Settings.language = "en" if on else "de"
			L.use(Settings.language))
	v.add_child(_section("BILDSCHIRM"))
	_switch(v, "Anzeigemodus", ["Fenster", "Vollbild"], Settings.fullscreen,
		"Vollbild füllt den ganzen Bildschirm. Im Fenster kannst du nebenbei andere Programme sehen.",
		func(on: bool) -> void:
			Settings.fullscreen = on
			Settings.apply_window())
	_switch(v, "Vertikale Synchronisierung", ["Aus", "An"], Settings.vsync,
		"An: kein Bildreißen, die Bildrate richtet sich nach dem Monitor. Aus: so schnell wie möglich.",
		func(on: bool) -> void:
			Settings.vsync = on
			Settings.apply_window())
	_fps_row = _switch(v, "FPS anzeigen", ["Aus", "An"], Settings.show_fps,
		"Zeigt oben rechts die Bilder pro Sekunde, im Menü und im Spiel. Schnell umschalten geht mit F3.",
		func(on: bool) -> void: Settings.show_fps = on)
	v.add_child(_section("IM SPIEL"))
	_switch(v, "Minikarte", ["Norden oben (ganze Karte)", "Drehend (Pfeil oben)"], Settings.map_rotate,
		"Norden oben zeigt die ganze Karte. Drehend hält deinen Pfeil in der Mitte, die Karte dreht sich mit.",
		func(on: bool) -> void: Settings.map_rotate = on)
	_switch(v, "Einführung in der nächsten Runde", ["Aus", "An"], not Settings.intro_done,
		"Zeigt im Einzelspieler noch einmal Schritt für Schritt, wie das Spiel geht.",
		func(on: bool) -> void: Settings.intro_done = not on)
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
	v.add_child(_section("LAUTSTÄRKE"))
	_slider(v, "Gesamtlautstärke", Settings.vol_master, func(x: float) -> void:
		Settings.vol_master = x
		Audio.refresh_volumes(), "Macht alles zusammen lauter oder leiser. Bei 0 % ist das Spiel stumm.")
	v.add_child(_section("EINZELN"))
	_slider(v, "Musik / Ambiente", Settings.vol_music, func(x: float) -> void:
		Settings.vol_music = x
		Audio.refresh_volumes(), "Lautstärke der Musik und der Hintergrundgeräusche.")
	_slider(v, "Effekte", Settings.vol_sfx, func(x: float) -> void:
		Settings.vol_sfx = x
		Audio.refresh_volumes(), "Explosionen, Zünder, Aufprall, Lieferung und Menü.")
	_slider(v, "Wagen & Figur", Settings.vol_cart, func(x: float) -> void:
		Settings.vol_cart = x
		Audio.refresh_volumes(), "Räder, Klappern, Schritte.")
	return v


# --- Reiter STEUERUNG --------------------------------------------------------------

func _build_controls() -> VBoxContainer:
	var v := _page_box()
	v.add_child(_controls_table())
	v.add_child(_section("CONTROLLER"))
	var pad := ChoiceRow.new().setup("Knöpfe anzeigen wie", ["Automatisch", "Xbox", "Nintendo"], Settings.pad_style,
		"Automatisch erkennt Nintendo-Controller selbst. Bei Nintendo bestätigt im Menü der rechte Knopf (A), zurück geht der untere (B).")
	pad.value_changed.connect(func(i: int) -> void:
		Settings.pad_style = i
		Pads.update()
		get_tree().call_group(&"dc_glyph", &"refresh")
		_name_pads())
	_add(v, pad)
	_switch(v, "Vibration", ["Aus", "An"], Settings.rumble,
		"Der Controller vibriert bei Aufprall, Landung, Boost, Lieferung, Explosion und verlorener Bombe.",
		func(on: bool) -> void:
			Settings.rumble = on
			Rumble.pulse(0.5, 0.5, 0.25))
	_slider(v, "Vibrationsstärke", Settings.rumble_strength, func(x: float) -> void:
		Settings.rumble_strength = x
		Rumble.pulse(0.6, 0.6, 0.2), "Wie kräftig der Controller vibriert.")
	return v


## Übersicht: links die Aktion, daneben Tasten und Controller-Knöpfe als Symbole.
func _controls_table() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.05, 0.09, 0.13, 0.6), 6, 1, Color(1, 1, 1, 0.1), 14.0))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 3)
	panel.add_child(grid)
	for t: String in ["AKTION", "TASTATUR", "CONTROLLER"]:
		var l := UiKit.label(t, 15, UiKit.MUTED, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
	for e: Array in CONTROLS:
		grid.add_child(UiKit.label(str(e[0]), 19, UiKit.PAPER, true))
		for col in 2:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			for k: String in e[col + 1]:
				h.add_child(Glyph.key(k, 27.0) if col == 0 else Glyph.pad(k, 27.0, Glyph.When.ALWAYS, true))
			if col == 1:
				var l := UiKit.label("", 16, UiKit.MUTED, false)
				h.add_child(l)
				_pad_words.append([l, str(e[2][0]) if not (e[2] as Array).is_empty() else "–"])
			grid.add_child(h)
	_name_pads()
	return panel


## Wörter neben den Symbolen, passend zum Controller.
func _name_pads() -> void:
	var n := Pads.nintendo()
	var words := {"LS": "Linker Stick", "RS": "Rechter Stick", "VIEW": "Minus-Taste" if n else "Ansicht-Taste", "MENU": "Plus-Taste" if n else "Menü-Taste", "–": "–"}
	for w: Array in _pad_words:
		(w[0] as Label).text = words.get(w[1], "")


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


## Zeile einbauen: Sie ist auswählbar und zeigt markiert ihren Hilfetext.
func _add(v: VBoxContainer, row: ChoiceRow) -> void:
	v.add_child(row)
	_lists[-1].append(row)
	UiNav.on_mark(row, func(on: bool) -> void:
		row.mark(on)
		if on:
			_hint.text = row.hint)


## Zeile mit zwei Möglichkeiten: cb(an: bool)
func _switch(v: VBoxContainer, title: String, options: Array, on: bool, hint_text: String, cb: Callable) -> ChoiceRow:
	var row := ChoiceRow.new().setup(title, options, 1 if on else 0, hint_text)
	row.value_changed.connect(func(i: int) -> void: cb.call(i == 1))
	_add(v, row)
	return row


func _slider(v: VBoxContainer, title: String, value: float, cb: Callable, hint_text: String) -> void:
	var panel := PanelContainer.new()
	var plain := UiKit.box(Color(0.05, 0.09, 0.13, 0.78), 5, 1, Color(1, 1, 1, 0.1))
	var lit := UiKit.box(Color(UiKit.accent(), 0.22), 5, 2, UiKit.accent())
	panel.add_theme_stylebox_override("panel", plain)
	v.add_child(panel)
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
	var line := UiKit.box(Color(1, 1, 1, 0.16), 4, 0, Color.TRANSPARENT, 5.0)
	var fill := UiKit.box(UiKit.accent(), 4, 0, Color.TRANSPARENT, 5.0)
	s.add_theme_stylebox_override("slider", line)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	h.add_child(s)
	var pct := UiKit.label("%d %%" % roundi(value * 100.0), 20, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	pct.custom_minimum_size = Vector2(70.0, 0.0)
	h.add_child(pct)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = "%d %%" % roundi(x * 100.0)
		cb.call(x)
		Audio.ui_click())
	_lists[-1].append(s)
	UiNav.on_mark(s, func(on: bool) -> void:
		panel.add_theme_stylebox_override("panel", lit if on else plain)
		if on:
			_hint.text = hint_text)
