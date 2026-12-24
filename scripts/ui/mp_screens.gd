class_name MpScreens
extends Control
## Mehrspieler-Oberfläche: Startseite, Beitreten (Code + Liste offener Spiele), Warteraum (Lobby).
## Alles per Maus, Tastatur und Xbox-Controller bedienbar (Fokus, A = bestätigen, B = zurück).

signal closed
signal start_game
signal color_picked(index: int)

const MODE_NAMES: PackedStringArray = ["Miteinander", "Gegeneinander"]
const MODE_HINTS: PackedStringArray = [
	"Ihr räumt gemeinsam auf – geht eine Bombe hoch, ist für alle Schluss.",
	"Jeder hat seine eigenen Bomben – wem eine hochgeht, der ist raus. Der Letzte gewinnt."]

var _page: VBoxContainer
var _frame: PanelContainer
var _status: Label
var _code_edit: LineEdit
var _rooms_box: VBoxContainer
var _rooms_sig: String = ""
var _busy: bool = false
var _in_lobby: bool = false

# Lobby-Elemente
var _rows: Array = []
var _mode_btns: Array[Button] = []
var _bots_label: Label
var _time_label: Label
var _bots_minus: Button
var _bots_plus: Button
var _time_minus: Button
var _time_plus: Button
var _swatches: Array[Button] = []
var _start_btn: Button
var _wait_label: Label
var _code_label: Label
var _mode_hint: Label
var _count_label: Label
var _copy_btn: Button
var _copy_t: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_frame = UiKit.panel(Color(0.02, 0.035, 0.055, 0.96), 12, Color(UiKit.accent(), 0.4))
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_frame)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 10)
	_frame.add_child(_page)
	Net.lobby_changed.connect(_refresh_lobby)
	Net.game_start.connect(func(_cfg: Dictionary) -> void: start_game.emit())
	Net.left.connect(_on_left)
	Net.rooms_changed.connect(_on_rooms)
	if Net.is_online():
		_show_lobby()
	else:
		_show_home()


func _exit_tree() -> void:
	Net.stop_browse()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _busy:
		get_viewport().set_input_as_handled()
		if _in_lobby:
			_leave_lobby()
		elif _page.has_meta("page") and _page.get_meta("page") == "join":
			Net.stop_browse()
			_show_home()
		else:
			closed.emit()


func _clear() -> void:
	for c in _page.get_children():
		c.queue_free()
	_in_lobby = false
	_rows.clear()
	_mode_btns.clear()
	_swatches.clear()
	_rooms_sig = ""


func _title(text: String) -> Label:
	var l := UiKit.label(text, 40, UiKit.PAPER, true)
	return l


func _small(text: String) -> Label:
	return UiKit.label(text, 14, UiKit.MUTED, false)


# --- Startseite ---------------------------------------------------------------------------

func _show_home() -> void:
	_clear()
	_page.set_meta("page", "home")
	_page.custom_minimum_size = Vector2(560.0, 0.0)
	_page.add_child(_title("MEHRSPIELER"))
	_page.add_child(_small("Bis zu 5 Teilnehmer – Freunde online und Computergegner. Ohne Router-Einstellungen."))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 8.0)
	_page.add_child(sp)
	var create := UiKit.button("SPIEL ERSTELLEN", UiKit.AUTO, 26, Vector2(0.0, 64.0))
	create.pressed.connect(_on_create)
	_page.add_child(create)
	var join := UiKit.button("SPIEL BEITRETEN", UiKit.AUTO, 26, Vector2(0.0, 64.0))
	join.pressed.connect(_show_join)
	_page.add_child(join)
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 22, Vector2(0.0, 52.0))
	back.pressed.connect(func(): Audio.ui_click(); closed.emit())
	_page.add_child(back)
	_status = UiKit.label("", 16, Color(1.0, 0.5, 0.45), false)
	_page.add_child(_status)
	if App.menu_notice != "":
		_status.text = App.menu_notice
		App.menu_notice = ""
	create.grab_focus()
	for b in [create, join, back]:
		b.mouse_entered.connect(Audio.ui_hover)


func _on_create() -> void:
	Audio.ui_click()
	_show_connecting("Spiel wird erstellt …")
	Net.host_game()
	var r: Array = await Net.join_result
	_busy = false
	if bool(r[0]):
		_show_lobby()
	else:
		_show_home()
		_status.text = str(r[1])


func _show_connecting(text: String) -> void:
	_busy = true
	_clear()
	_page.set_meta("page", "connecting")
	_page.custom_minimum_size = Vector2(560.0, 0.0)
	_page.add_child(_title("MEHRSPIELER"))
	_status = UiKit.label(text, 24, UiKit.PAPER, false)
	_page.add_child(_status)
	_page.add_child(_small("Das kann bis zu 25 Sekunden dauern (öffentliche Server antworten manchmal langsam)."))


# --- Beitreten -----------------------------------------------------------------------------------

func _show_join() -> void:
	Audio.ui_click()
	_clear()
	_busy = false
	_page.set_meta("page", "join")
	_page.custom_minimum_size = Vector2(820.0, 0.0)
	_page.add_child(_title("SPIEL BEITRETEN"))
	_page.add_child(_small("Spielcode eingeben (z. B. HK7Q2D) oder ein offenes Spiel aus der Liste wählen."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_page.add_child(row)
	_code_edit = LineEdit.new()
	_code_edit.max_length = 6
	_code_edit.placeholder_text = "SPIELCODE"
	_code_edit.custom_minimum_size = Vector2(300.0, 60.0)
	_code_edit.add_theme_font_size_override("font_size", 32)
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.text_changed.connect(func(t: String) -> void:
		var up := t.to_upper()
		if up != t:
			var pos := _code_edit.caret_column
			_code_edit.text = up
			_code_edit.caret_column = pos)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _join(_code_edit.text))
	row.add_child(_code_edit)
	var go := UiKit.button("VERBINDEN", UiKit.AUTO, 24, Vector2(220.0, 60.0))
	go.pressed.connect(func(): _join(_code_edit.text))
	row.add_child(go)
	var paste := UiKit.button("EINFÜGEN", UiKit.AUTO, 20, Vector2(170.0, 60.0))
	paste.pressed.connect(func(): _paste_code(go))
	row.add_child(paste)
	_status = UiKit.label("", 16, Color(1.0, 0.5, 0.45), false)
	_page.add_child(_status)
	# Bildschirmtastatur: der Code lässt sich auch nur mit dem Controller eintippen
	var keys := GridContainer.new()
	keys.columns = 11
	keys.add_theme_constant_override("h_separation", 5)
	keys.add_theme_constant_override("v_separation", 5)
	_page.add_child(keys)
	var first_key: Button = null
	for ch in Net.CODE_CHARS:
		var kb := UiKit.button(ch, UiKit.AUTO, 20, Vector2(56.0, 44.0))
		var c: String = ch
		kb.pressed.connect(func():
			Audio.ui_click()
			if _code_edit.text.length() < 6:
				_code_edit.text += c
				_code_edit.caret_column = _code_edit.text.length()
			if _code_edit.text.length() == 6:
				go.grab_focus())
		keys.add_child(kb)
		if first_key == null:
			first_key = kb
	var del := UiKit.button("⌫", UiKit.AUTO, 20, Vector2(56.0, 44.0))
	del.pressed.connect(func():
		Audio.ui_click()
		_code_edit.text = _code_edit.text.substr(0, maxi(_code_edit.text.length() - 1, 0))
		_code_edit.caret_column = _code_edit.text.length())
	keys.add_child(del)
	_page.add_child(UiKit.label("OFFENE SPIELE", 16, UiKit.MUTED, true))
	_rooms_box = VBoxContainer.new()
	_rooms_box.custom_minimum_size = Vector2(0.0, 130.0)
	_rooms_box.add_theme_constant_override("separation", 6)
	_page.add_child(_rooms_box)
	_rooms_box.add_child(_small("Suche läuft …"))
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 22, Vector2(0.0, 52.0))
	back.pressed.connect(func():
		Audio.ui_click()
		Net.stop_browse()
		_show_home())
	_page.add_child(back)
	_rooms_sig = "?"
	Net.start_browse()
	if Input.get_connected_joypads().is_empty():
		_code_edit.grab_focus()
	else:
		first_key.grab_focus()


func _on_rooms(list: Array) -> void:
	if _rooms_box == null or not is_instance_valid(_rooms_box) or _page.get_meta("page", "") != "join":
		return
	var sig := ""
	for r in list:
		sig += "%s%d%d%d;" % [r["code"], int(r["humans"]), int(r["bots"]), 1 if r["running"] else 0]
	if sig == _rooms_sig:
		return
	_rooms_sig = sig
	for c in _rooms_box.get_children():
		c.queue_free()
	if list.is_empty():
		_rooms_box.add_child(_small("Gerade ist kein offenes Spiel zu sehen."))
		return
	for r in list:
		var b := UiKit.button("%s   ·   %d Spieler%s   ·   %s   ·   %s%s" % [
			str(r["host"]), int(r["humans"]), (" + %d Bot%s" % [int(r["bots"]), "s" if int(r["bots"]) != 1 else ""]) if int(r["bots"]) > 0 else "",
			MODE_NAMES[clampi(int(r["mode"]), 0, 1)], str(r["code"]), "   (läuft schon)" if r["running"] else ""],
			UiKit.accent(), 20, Vector2(0.0, 48.0))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = bool(r["running"])
		var code := str(r["code"])
		b.pressed.connect(func(): _join(code))
		_rooms_box.add_child(b)


func _join(code_text: String) -> void:
	if _busy:
		return
	var code := code_text.strip_edges().to_upper()
	if code.length() != 6:
		if _status != null:
			_status.text = "Der Spielcode hat 6 Zeichen."
		return
	Audio.ui_click()
	Net.stop_browse()
	_show_connecting("Verbinde mit Spiel %s …" % code)
	Net.join_game(code)
	var r: Array = await Net.join_result
	_busy = false
	if bool(r[0]):
		_show_lobby()
	else:
		_show_join()
		_status.text = str(r[1])


# --- Warteraum -------------------------------------------------------------------------------------

func _show_lobby() -> void:
	_clear()
	_busy = false
	_in_lobby = true
	_page.set_meta("page", "lobby")
	_page.custom_minimum_size = Vector2(1120.0, 0.0)
	var is_host := Net.role == Net.Role.HOST
	var head := HBoxContainer.new()
	_page.add_child(head)
	var t := _title("WARTERAUM")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_code_label = UiKit.label("", 40, UiKit.accent(), true, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(_code_label)
	head.add_theme_constant_override("separation", 18)
	_copy_btn = UiKit.button("CODE KOPIEREN", UiKit.AUTO, 20, Vector2(230.0, 52.0))
	_copy_btn.pressed.connect(_copy_code)
	head.add_child(_copy_btn)
	_page.add_child(_small("Gib deinen Freunden den Spielcode: Sie wählen „Spiel beitreten“ und tippen ihn ein (oder suchen dein Spiel in der Liste)."
		if is_host else "Warte, bis der Host die Runde startet. Du kannst deine Farbe wählen."))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	_page.add_child(cols)

	# links: Teilnehmer
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(500.0, 0.0)
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	_count_label = UiKit.label("TEILNEHMER", 16, UiKit.MUTED, true)
	left.add_child(_count_label)
	for i in Net.MAX_PLAYERS:
		var pan := UiKit.panel(Color(0.05, 0.08, 0.11, 0.9), 6, Color(1, 1, 1, 0.08))
		pan.custom_minimum_size = Vector2(0.0, 58.0)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		pan.add_child(hb)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(14.0, 36.0)
		hb.add_child(bar)
		var nm := UiKit.label("", 26, UiKit.PAPER, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nm)
		var tg := UiKit.label("", 16, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT)
		hb.add_child(tg)
		left.add_child(pan)
		_rows.append({"bar": bar, "name": nm, "tag": tg})

	# rechts: Einstellungen
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(520.0, 0.0)
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	right.add_child(UiKit.label("MODUS", 16, UiKit.MUTED, true))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 10)
	right.add_child(mrow)
	for m in 2:
		var b := UiKit.button(MODE_NAMES[m].to_upper(), UiKit.AUTO, 22, Vector2(250.0, 56.0))
		b.disabled = not is_host
		var mi := m
		b.pressed.connect(func(): Audio.ui_click(); Net.set_mode(mi))
		mrow.add_child(b)
		_mode_btns.append(b)
	_mode_hint = _small("")
	right.add_child(_mode_hint)

	right.add_child(UiKit.label("COMPUTERGEGNER", 16, UiKit.MUTED, true))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	right.add_child(brow)
	_bots_minus = UiKit.button("−", UiKit.AUTO, 28, Vector2(64.0, 52.0))
	_bots_minus.pressed.connect(func(): Audio.ui_click(); Net.set_bots(int(Net.lobby.get("bots", 0)) - 1))
	brow.add_child(_bots_minus)
	_bots_label = UiKit.label("0", 28, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_bots_label.custom_minimum_size = Vector2(240.0, 0.0)
	brow.add_child(_bots_label)
	_bots_plus = UiKit.button("+", UiKit.AUTO, 28, Vector2(64.0, 52.0))
	_bots_plus.pressed.connect(func(): Audio.ui_click(); Net.set_bots(int(Net.lobby.get("bots", 0)) + 1))
	brow.add_child(_bots_plus)

	right.add_child(UiKit.label("SCHWIERIGKEIT  (wie schnell die Zünder laufen)", 16, UiKit.MUTED, true))
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	right.add_child(trow)
	_time_minus = UiKit.button("−", UiKit.AUTO, 28, Vector2(64.0, 52.0))
	_time_minus.pressed.connect(func(): Audio.ui_click(); Net.set_level(int(Net.lobby.get("level", 1)) - 1))
	trow.add_child(_time_minus)
	_time_label = UiKit.label("Normal", 28, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_time_label.custom_minimum_size = Vector2(240.0, 0.0)
	trow.add_child(_time_label)
	_time_plus = UiKit.button("+", UiKit.AUTO, 28, Vector2(64.0, 52.0))
	_time_plus.pressed.connect(func(): Audio.ui_click(); Net.set_level(int(Net.lobby.get("level", 1)) + 1))
	trow.add_child(_time_plus)
	for b in [_bots_minus, _bots_plus, _time_minus, _time_plus]:
		b.disabled = not is_host

	right.add_child(UiKit.label("DEINE FARBE  (graue Farben hat schon jemand)", 16, UiKit.MUTED, true))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	right.add_child(crow)
	for i in PlayerColors.COUNT:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(52.0, 52.0)
		sw.tooltip_text = PlayerColors.color_name(i)
		var ci := i
		sw.pressed.connect(func(): Audio.ui_click(); _pick_color(ci))
		crow.add_child(sw)
		_swatches.append(sw)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	_page.add_child(bottom)
	_start_btn = UiKit.button("RUNDE STARTEN", UiKit.AUTO, 28, Vector2(420.0, 66.0))
	_start_btn.pressed.connect(func(): Audio.ui_click(); Net.start_game_as_host())
	_wait_label = UiKit.label("Warte auf den Host …", 24, UiKit.MUTED, false)
	if is_host:
		bottom.add_child(_start_btn)
	else:
		bottom.add_child(_wait_label)
	var leave := UiKit.button("VERLASSEN", UiKit.AUTO, 24, Vector2(260.0, 66.0))
	leave.pressed.connect(func(): Audio.ui_click(); _leave_lobby())
	bottom.add_child(leave)
	_status = UiKit.label("", 16, Color(1.0, 0.5, 0.45), false)
	_page.add_child(_status)
	_refresh_lobby()
	(_start_btn if is_host else leave).grab_focus()


func _pick_color(i: int) -> void:
	Settings.color_index = i
	Settings.save_settings()
	Net.request_color(i)
	UiKit.restyle(self)
	color_picked.emit(i)
	_refresh_lobby()


func _leave_lobby() -> void:
	Net.leave()
	_in_lobby = false
	_show_home()


func _on_left(reason: String) -> void:
	if reason != "":
		_show_home()
		_status.text = reason


func _refresh_lobby() -> void:
	if not _in_lobby or Net.lobby.is_empty():
		return
	var lob := Net.lobby
	var players: Array = lob.get("players", [])
	var is_host := Net.role == Net.Role.HOST
	_code_label.text = "CODE  %s" % Net.code
	_code_label.add_theme_color_override("font_color", UiKit.accent())
	_count_label.text = "TEILNEHMER  %d / %d" % [players.size(), Net.MAX_PLAYERS]
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		if i < players.size():
			var p: Dictionary = players[i]
			(r["bar"] as ColorRect).color = PlayerColors.color(int(p["color"]))
			(r["name"] as Label).text = str(p["name"])
			(r["name"] as Label).add_theme_color_override("font_color", UiKit.PAPER)
			var tag := "Mitspieler"
			if bool(p["bot"]):
				tag = "Computer"
			elif int(p["id"]) == 0:
				tag = "Host"
			if int(p["id"]) == Net.my_id:
				tag = "Du" + (" · Host" if int(p["id"]) == 0 else "")
			(r["tag"] as Label).text = tag
		else:
			(r["bar"] as ColorRect).color = Color(0.2, 0.22, 0.26)
			(r["name"] as Label).text = "wartet auf Mitspieler …"
			(r["name"] as Label).add_theme_color_override("font_color", Color(0.5, 0.55, 0.6))
			(r["tag"] as Label).text = ""
	var mode := int(lob.get("mode", 0))
	for m in _mode_btns.size():
		var sel := m == mode
		var sel_box := UiKit.box(UiKit.accent(), 5, 3, Color.WHITE)
		var off_box := UiKit.box(Color(0.05, 0.09, 0.13, 0.85), 5, 1, Color(1, 1, 1, 0.12))
		_mode_btns[m].add_theme_stylebox_override("normal", sel_box if sel else off_box)
		_mode_btns[m].add_theme_stylebox_override("disabled", sel_box if sel else UiKit.box(Color(0.04, 0.06, 0.09, 0.7), 5, 1, Color(1, 1, 1, 0.06)))
		_mode_btns[m].add_theme_color_override("font_color", UiKit.on_accent() if sel else UiKit.PAPER)
		_mode_btns[m].add_theme_color_override("font_disabled_color", UiKit.on_accent() if sel else Color(0.45, 0.5, 0.56))
		_mode_btns[m].text = ("●  " if sel else "") + MODE_NAMES[m].to_upper()
	_mode_hint.text = MODE_HINTS[clampi(mode, 0, 1)]
	var bots := int(lob.get("bots", 0))
	_bots_label.text = "%d Computergegner" % bots if bots != 1 else "1 Computergegner"
	var humans := players.size() - bots
	_bots_plus.disabled = not is_host or players.size() >= Net.MAX_PLAYERS
	_bots_minus.disabled = not is_host or bots <= 0
	var lvl := clampi(int(lob.get("level", 1)), 0, 3)
	_time_label.text = str(DeliveryGame.LEVELS[lvl][0])
	_time_minus.disabled = not is_host or lvl <= 0
	_time_plus.disabled = not is_host or lvl >= 3
	for i in _swatches.size():
		var col := PlayerColors.color(i)
		var taken := Net.color_taken(i, Net.my_id)
		var mine := false
		for p in players:
			if int(p["id"]) == Net.my_id and int(p["color"]) == i:
				mine = true
		var c := col.darkened(0.6) if taken else col
		_swatches[i].disabled = taken
		_swatches[i].text = "×" if taken else ""
		_swatches[i].add_theme_font_size_override("font_size", 30)
		_swatches[i].add_theme_stylebox_override("normal", UiKit.box(c, 6, 3 if mine else 0, Color.WHITE, 4.0))
		_swatches[i].add_theme_stylebox_override("disabled", UiKit.box(c, 6, 0, Color.WHITE, 4.0))
		_swatches[i].add_theme_stylebox_override("hover", UiKit.box(col.lightened(0.2), 6, 2, Color.WHITE, 4.0))
		_swatches[i].add_theme_stylebox_override("focus", UiKit.box(col, 6, 3, Color.WHITE, 4.0))
		_swatches[i].add_theme_stylebox_override("pressed", UiKit.box(col.darkened(0.2), 6, 3, Color.WHITE, 4.0))
	if is_host:
		_start_btn.text = "RUNDE STARTEN" if humans + bots >= 1 else "…"


## Spielcode in die Zwischenablage kopieren (zum Einfügen in Discord & Co.).
func _copy_code() -> void:
	if Net.code == "":
		return
	DisplayServer.clipboard_set(Net.code)
	Audio.ui_click()
	_copy_btn.text = "KOPIERT!"
	_copy_t = 1.8
	var tw := create_tween()
	tw.tween_interval(1.8)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_copy_btn):
			_copy_btn.text = "CODE KOPIEREN")


## Code aus der Zwischenablage holen (z. B. aus Discord kopiert): erstes Wort aus 6 gültigen Zeichen,
## dessen erster Buchstabe ein Server ist (H, E, M oder L).
func _paste_code(go_button: Button) -> void:
	Audio.ui_click()
	var clip := DisplayServer.clipboard_get().to_upper()
	var code := ""
	var word := ""
	for ch in clip + " ":
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			word += ch
			continue
		if word.length() == 6 and "HEML".contains(word[0]):
			var ok := true
			for c in word:
				if not Net.CODE_CHARS.contains(c):
					ok = false
			if ok and code == "":
				code = word
		word = ""
	_code_edit.text = code
	_code_edit.caret_column = code.length()
	if code != "":
		_status.text = ""
		if go_button.is_inside_tree():
			go_button.grab_focus()
	else:
		_status.text = "In der Zwischenablage ist kein Spielcode."
