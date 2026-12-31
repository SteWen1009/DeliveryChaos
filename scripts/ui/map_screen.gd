class_name MapScreen
extends Control
## Kartenauswahl vor dem Losfahren: vier Karten (2 x 2) mit Bild, Beschreibung und dem besten Ergebnis.
## Klick bzw. A startet die Runde, Esc bzw. B geht zurück.

signal closed
signal chosen(map: int)

const CARD := Vector2(740.0, 262.0)

var _cards: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.005, 0.012, 0.02, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	center.add_child(page)
	page.add_child(UiKit.label("WO WILLST DU FAHREN?", 44, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 28)
	row.add_theme_constant_override("v_separation", 22)
	page.add_child(row)
	for i in Maps.LIST.size():
		row.add_child(_card(i))
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 24, Vector2(320.0, 56.0))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(close)
	page.add_child(back)
	UiNav.badge(back, "B")
	var n := _cards.size()
	for i in n:
		var beside := _cards[mini(i ^ 1, n - 1)].get_path()
		_cards[i].focus_neighbor_right = beside
		_cards[i].focus_neighbor_left = beside
		_cards[i].focus_neighbor_bottom = _cards[i + 2].get_path() if i + 2 < n else back.get_path()
		_cards[i].focus_neighbor_top = _cards[i - 2].get_path() if i >= 2 else back.get_path()
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
		back.set_focus_neighbor(side, _cards[Settings.map & 1].get_path())
	back.focus_neighbor_top = _cards[2 + (Settings.map & 1)].get_path()
	UiNav.focus.call_deferred(_cards[Settings.map])


func _card(i: int) -> Control:
	var m: Dictionary = Maps.LIST[i]
	var b := Button.new()
	b.custom_minimum_size = CARD + Vector2(0.0, 142.0)
	b.add_theme_stylebox_override("normal", UiKit.box(Color(0.02, 0.035, 0.055, 0.96), 12, 2, Color(0.7, 0.8, 0.9, 0.2), 0.0))
	b.add_theme_stylebox_override("hover", b.get_theme_stylebox("normal"))
	b.set_meta("dc_pop", "mid")
	for st: String in ["focus", "pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(Color(0.03, 0.05, 0.075, 0.98), 12, 5, UiKit.accent(), 0.0))
	b.pressed.connect(func() -> void:
		Audio.ui_confirm()
		chosen.emit(i))
	_cards.append(b)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(0.0, CARD.y)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.clip_contents = true
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(str(m["picture"])):
		pic.texture = load(str(m["picture"]))
	v.add_child(pic)
	var text := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		text.add_theme_constant_override(side, 18)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(text)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(tv)
	tv.add_child(UiKit.label(str(m["name"]), 34, UiKit.PAPER, true))
	var info := UiKit.label(str(m["text"]), 17, UiKit.MUTED, false)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(CARD.x - 60.0, 46.0)
	tv.add_child(info)
	var mine := Leaderboard.entry_of(i, Settings.player_name)
	var list := Leaderboard.sorted(i)
	var best := "Noch keine Runde gefahren"
	if not list.is_empty():
		var top: Dictionary = list[0]
		best = L.t("Rekord: %d Bomben von %s") % [int(top["deliveries"]), str(top["name"])]
		if not mine.is_empty():
			best = L.t("Dein Bestwert: %d Bomben  ·  Platz %d") % [int(mine["deliveries"]), Leaderboard.rank_of(i, Settings.player_name)]
	tv.add_child(UiKit.label(best, 20, Color(1.0, 0.82, 0.3), true))
	_ignore_mouse(v)
	UiNav.badge(b, "A", true)
	var h: Control = b.get_meta("dc_badge")
	h.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	h.position.y -= 40.0
	return b


func _ignore_mouse(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	Audio.ui_click()
	closed.emit()
	queue_free()
