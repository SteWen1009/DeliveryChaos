class_name LobbyScreen
extends Control
## Mehrspieler im Hauptmenü. Ohne Lobby: Runde erstellen oder bei Freunden beitreten. In der Lobby: wer dabei ist, Freunde über
## Steam einladen, Karte (Gastgeber), eigener Wagen und eigene Farbe, Start.

signal closed

const POLL := 2.0  ## so oft wird die Freundesliste neu gelesen

var _page: Control
var _in: bool = false  ## zeigt gerade die Lobby
var _status: Label
var _host: Button
var _retry: Button
var _back: Button
var _slots: VBoxContainer
var _count: Label
var _list: VBoxContainer
var _empty: Label
var _rows: Dictionary = {}  ## "f<id>" bzw. "i<lobby>" -> Button
var _map: ChoiceRow
var _pic: TextureRect
var _cart: ChoiceRow
var _figure: ChoiceRow
var _hat: ChoiceRow
var _hats: Array[int] = []  ## nur die freigeschalteten
var _color: ChoiceRow
var _start: Button
var _sent: Dictionary = {}  ## schon eingeladen
var _pics: Dictionary = {}
var _t: float = 0.0
var _why: String = ""  ## zuletzt gezeigtes Steam-Problem
var _dirty: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.005, 0.012, 0.02, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	Net.lobby_opened.connect(_rebuild)
	Net.lobby_closed.connect(func(_reason: String) -> void: _rebuild())
	Net.lobby_changed.connect(func() -> void: _dirty = true)
	Net.friends_changed.connect(func() -> void: _t = minf(_t, 0.3))
	Net.invited.connect(func(_l: int, _n: String) -> void: _t = 0.0)
	Net.trouble.connect(func(why: String) -> void:
		if _in:
			_rebuild()
		_say(why)
		_lock(false))
	Net.picture.connect(func(id: int, tex: Texture2D) -> void:
		_pics[id] = tex
		_dirty = true)
	_rebuild()


func _rebuild() -> void:
	if is_instance_valid(_page):
		_page.queue_free()
	_rows.clear()
	_sent.clear()
	_in = Net.in_lobby()
	_page = CenterContainer.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_page.add_child(v)
	v.add_child(UiKit.label("MEHRSPIELER", 46, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiKit.label("5 Minuten  ·  Wer die meisten Bomben abliefert, gewinnt  ·  Geht dir eine hoch, bist du raus", 20, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	v.add_child(cols)
	var left := _panel(cols, 740.0)
	var right := _panel(cols, 560.0)
	if _in:
		_build_lobby(left)
	else:
		_build_start(left)
	_build_friends(right)
	_back = UiKit.button("RUNDE VERLASSEN" if _in else "ZURÜCK", UiKit.AUTO, 24, Vector2(340.0, 56.0))
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(_go_back)
	v.add_child(_back)
	UiNav.badge(_back, "B")
	_t = 0.0
	_refresh()
	_fill_friends()
	_wire()
	_focus_first.call_deferred()


func _focus_first() -> void:
	if not is_inside_tree():
		return
	if _in:
		UiNav.focus(_start if Net.is_owner() and not _start.disabled else (_map if Net.is_owner() else _cart))
	elif _retry.visible:
		UiNav.focus(_retry)
	else:
		UiNav.focus(_host)


func _panel(parent: Control, width: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.015, 0.034, 0.055, 0.92), 10, 1, Color(0.65, 0.78, 0.86, 0.2), 18.0))
	p.custom_minimum_size = Vector2(width, 0.0)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	return v


func _text(s: String, size_px: int, col: Color = UiKit.PAPER, bold: bool = false) -> Label:
	var l := UiKit.label(s, size_px, col, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(120.0, 0.0)
	return l


# --- Ohne Lobby ---------------------------------------------------------------------

func _build_start(v: VBoxContainer) -> void:
	_host = UiKit.button("NEUE RUNDE ERSTELLEN", UiKit.AUTO, 28, Vector2(0.0, 76.0))
	_host.pressed.connect(func() -> void:
		Audio.ui_confirm()
		_say("Runde wird erstellt …")
		_lock(true)
		Net.host())
	v.add_child(_host)
	_retry = UiKit.button("NOCHMAL VERSUCHEN", UiKit.AUTO, 24, Vector2(0.0, 60.0))
	_retry.pressed.connect(func() -> void:
		Audio.ui_click()
		Net.link.retry()
		_say(Net.link.problem())
		_t = 0.0
		_update_start())
	v.add_child(_retry)
	_status = _text("", 21, Color(1.0, 0.76, 0.4), true)
	v.add_child(_status)
	v.add_child(UiKit.label("SO GEHT'S", 17, UiKit.accent().lightened(0.3)))
	for s: String in ["1.  Alle starten Steam und Delivery Chaos (gleiche Version).", "2.  Einer erstellt eine Runde und lädt seine Steam-Freunde ein.",
			"3.  Die anderen nehmen die Einladung an, in Steam oder hier.", "4.  Jeder hat seine eigenen Bomben. Die der anderen siehst du nicht."]:
		v.add_child(_text(s, 20))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	v.add_child(_text("Steam zeigt währenddessen „Spacewar“ als laufendes Spiel an. Das ist normal: So heißt der kostenlose Testzugang von Steam.\nMehrspieler-Runden zählen nicht für die Bestenliste.", 16, UiKit.MUTED))
	_why = Net.link.problem()
	_say(Net.last_trouble if Net.last_trouble != "" else _why)
	_update_start()


func _update_start() -> void:
	var why := Net.link.problem()
	var bad := why != ""
	if why != _why:  # Steam braucht beim Start einen Moment: den Hinweis austauschen, sobald es so weit ist
		_why = why
		if bad or Net.last_trouble == "":
			_say(why)
	_host.visible = not bad
	_retry.visible = bad
	_wire()


func _say(s: String) -> void:
	if is_instance_valid(_status) and not _in:
		_status.text = s
		_status.visible = s != ""


func _lock(on: bool) -> void:
	if not _in and is_instance_valid(_host):
		_host.disabled = on
		for b: Button in _rows.values():
			b.disabled = on


# --- In der Lobby -------------------------------------------------------------------

func _build_lobby(v: VBoxContainer) -> void:
	_count = UiKit.label("", 17, UiKit.accent().lightened(0.3))
	v.add_child(_count)
	_slots = VBoxContainer.new()
	_slots.add_theme_constant_override("separation", 5)
	v.add_child(_slots)
	_pic = TextureRect.new()
	_pic.custom_minimum_size = Vector2(0.0, 74.0)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.clip_contents = true
	v.add_child(_pic)
	_map = ChoiceRow.new().setup("Karte", Maps.LIST.map(func(m: Dictionary) -> String: return str(m["name"])), Net.map)
	_map.value_changed.connect(func(i: int) -> void: Net.pick_map(i))
	v.add_child(_map)
	_cart = ChoiceRow.new().setup("Dein Wagen", Carts.LIST.map(func(c: Dictionary) -> String: return str(c["name"])), Settings.cart)
	_cart.value_changed.connect(func(i: int) -> void: Net.pick_cart(i))
	v.add_child(_cart)
	_figure = ChoiceRow.new().setup("Deine Figur", ["MANN", "FRAU"], int(Settings.woman))
	_figure.value_changed.connect(func(i: int) -> void: Net.pick_figure(i == 1))
	v.add_child(_figure)
	_hats.clear()
	for i in Hats.LIST.size():
		if Progress.is_open(i):
			_hats.append(i)
	_hat = ChoiceRow.new().setup("Kopfbedeckung", _hats.map(func(i: int) -> String: return str(Hats.LIST[i]["name"])), _hats.find(Settings.hat))
	_hat.value_changed.connect(func(i: int) -> void: Net.pick_hat(_hats[i]))
	v.add_child(_hat)
	_color = ChoiceRow.new().setup("Deine Farbe", Array(PlayerColors.NAMES), Net.my_color)
	_color.value_changed.connect(func(i: int) -> void:
		Net.pick_color(1 if posmod(i - Net.my_color, PlayerColors.COUNT) <= PlayerColors.COUNT / 2 else -1)
		_color.set_value(Net.my_color))
	v.add_child(_color)
	_start = UiKit.button("RUNDE STARTEN", UiKit.AUTO, 28, Vector2(0.0, 66.0))
	_start.pressed.connect(func() -> void:
		Audio.ui_confirm()
		_start.disabled = true
		Net.start_round())
	v.add_child(_start)


func _refresh() -> void:
	_dirty = false
	if not _in or not Net.in_lobby():
		return
	var people := Net.people()
	var own := Net.is_owner()
	_count.text = L.t("FAHRER  %d / %d") % [people.size(), Net.MAX_PLAYERS]
	for c in _slots.get_children():
		_slots.remove_child(c)
		c.queue_free()
	for i in Net.MAX_PLAYERS:
		_slots.add_child(_slot(people[i] if i < people.size() else {}))
	if not own:
		_map.set_value(Net.map)
	_map.focus_mode = Control.FOCUS_ALL if own else Control.FOCUS_NONE
	_map.disabled = not own
	_map.modulate.a = 1.0 if own else 0.75
	_pic.texture = load(str(Maps.LIST[_map.value]["picture"]))
	_color.set_value(Net.my_color)
	var busy := Net.round_running()
	_start.disabled = not own or people.size() < Net.MIN_PLAYERS or busy
	_start.text = "RUNDE STARTEN"
	if busy:
		_start.text = "DIE ANDEREN FAHREN GERADE …"
	elif people.size() < Net.MIN_PLAYERS:
		_start.text = "LADE NOCH JEMANDEN EIN"
	elif not own:
		_start.text = "DER GASTGEBER STARTET GLEICH"
	_start.focus_mode = Control.FOCUS_NONE if _start.disabled else Control.FOCUS_ALL
	_wire()
	if get_viewport().gui_get_focus_owner() == null:
		_focus_first()


func _slot(p: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var mine: bool = p.get("me", false)
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.accent(), 0.2) if mine else Color(0.05, 0.09, 0.13, 0.6 if not p.is_empty() else 0.25), 6, 0, Color.TRANSPARENT, 7.0))
	panel.custom_minimum_size = Vector2(0.0, 54.0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	panel.add_child(h)
	if p.is_empty():
		var free := UiKit.label("Platz frei", 19, Color(UiKit.MUTED, 0.6), false, HORIZONTAL_ALIGNMENT_CENTER)
		free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(free)
		return panel
	h.add_child(_avatar(p["id"], 40.0))
	var bar := ColorRect.new()
	bar.color = PlayerColors.color(p["color"])
	bar.custom_minimum_size = Vector2(10.0, 0.0)
	h.add_child(bar)
	var n := UiKit.label(p["name"] if p["known"] else L.t("Kommt gerade dazu …"), 24)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	h.add_child(n)
	if p["hat"] > 0:
		var ht := TextureRect.new()
		ht.custom_minimum_size = Vector2(38.0, 38.0)
		ht.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ht.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ht.texture = CharacterScreen.thumb(p["hat"])
		h.add_child(ht)
	h.add_child(UiKit.label(L.t(str(Carts.LIST[p["cart"]]["name"])) + (L.t("   ·   Gastgeber") if p["owner"] else ""), 17, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT))
	return panel


func _avatar(id: int, s: float) -> TextureRect:
	var t := TextureRect.new()
	t.custom_minimum_size = Vector2(s, s)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _pics.has(id):
		t.texture = _pics[id]
	else:
		_pics[id] = null
		Net.link.ask_picture(id)
	return t


# --- Freunde ------------------------------------------------------------------------

func _build_friends(v: VBoxContainer) -> void:
	v.add_child(UiKit.label("STEAM-FREUNDE EINLADEN" if _in else "BEI FREUNDEN MITFAHREN", 17, UiKit.accent().lightened(0.3)))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0.0, 560.0)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	_empty = _text("", 20, UiKit.MUTED)
	_list.add_child(_empty)


## Zeilen bleiben bestehen, solange der Freund da ist: Sonst ginge beim Auffrischen die Auswahl verloren.
func _fill_friends() -> void:
	if Net.link.problem() != "":
		_empty.text = ""
		return
	var want: Array = []  # [schlüssel, id, name, zusatz, knopf, aktion]
	var here := Net.link.members()
	var friends := Net.friends()
	if _in:
		for f in friends:
			if not here.has(f["id"]):
				want.append(["f%d" % f["id"], f["id"], f["name"], "hat Delivery Chaos offen" if f["playing"] else "muss das Spiel erst starten", "EINGELADEN" if _sent.has(f["id"]) else "EINLADEN"])
		_empty.text = "Gerade ist keiner deiner Steam-Freunde online."
	else:
		var seen: Array = []
		for lobby: int in Net.invites:
			seen.append(lobby)
			want.append(["l%d" % lobby, 0, Net.invites[lobby], "hat dich eingeladen", "BEITRETEN"])
		for f in friends:
			if f["lobby"] != 0 and not seen.has(f["lobby"]):
				seen.append(f["lobby"])
				want.append(["l%d" % f["lobby"], f["id"], f["name"], "hat eine Runde offen", "BEITRETEN"])
		_empty.text = "Noch hat keiner deiner Freunde eine Runde offen. Sobald dich jemand einlädt, steht das hier."
	_empty.visible = want.is_empty()
	var keys: Array = want.map(func(w: Array) -> String: return w[0])
	var changed := false
	for k: String in _rows.keys():
		if not keys.has(k):
			(_rows[k] as Button).queue_free()
			_rows.erase(k)
			changed = true
	for i in want.size():
		var w: Array = want[i]
		if not _rows.has(w[0]):
			_rows[w[0]] = _friend_row(w)
			changed = true
		var b: Button = _rows[w[0]]
		_list.move_child(b, i)
		(b.get_meta("name") as Label).text = w[2]
		(b.get_meta("info") as Label).text = w[3]
		(b.get_meta("do") as Label).text = w[4]
		if _pics.get(w[1]) != null:
			(b.get_meta("pic") as TextureRect).texture = _pics[w[1]]
	if changed:
		_wire()


func _friend_row(w: Array) -> Button:
	var b := UiKit.button("", UiKit.AUTO, 18, Vector2(0.0, 60.0))
	_list.add_child(b)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10.0
	h.offset_right = -52.0
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var pic := _avatar(w[1], 42.0) if w[1] != 0 else TextureRect.new()
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", -3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var n := UiKit.label("", 21)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.clip_text = true
	var info := UiKit.label("", 14, UiKit.MUTED, false)
	v.add_child(n)
	v.add_child(info)
	var act := UiKit.label("", 17)
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(act)
	b.set_meta("name", n)
	b.set_meta("title", n)
	b.set_meta("info", info)
	b.set_meta("do", act)
	b.set_meta("pic", pic)
	UiNav.on_mark(b, func(on: bool) -> void:
		for l: Label in [n, info, act]:
			l.add_theme_color_override("font_color", UiKit.on_accent() if on else (UiKit.MUTED if l == info else UiKit.PAPER))
			l.add_theme_constant_override("outline_size", 0 if on else 2))
	var key: String = w[0]
	b.pressed.connect(func() -> void:
		Audio.ui_confirm()
		if key.begins_with("l"):
			_say("Du kommst gleich dazu …")
			_lock(true)
			Net.join(int(key.substr(1)))
		else:
			var id := int(key.substr(1))
			act.text = "EINGELADEN" if Net.link.invite(id) else "GING NICHT"
			if act.text == "EINGELADEN":
				_sent[id] = true)
	return b


# --- Bedienung ----------------------------------------------------------------------

## Links und rechts zwischen den Spalten, oben und unten in der Spalte, ganz unten der Zurück-Knopf.
func _wire() -> void:
	if not is_instance_valid(_back):
		return
	var left: Array = []
	if _in:
		if Net.is_owner():
			left.append(_map)
		left.append_array([_cart, _figure, _hat, _color])
		if not _start.disabled:
			left.append(_start)
	else:
		left.append(_retry if _retry.visible else _host)
	var right: Array = []
	for c in _list.get_children():
		if c is Button and not c.is_queued_for_deletion():
			right.append(c)
	UiNav.ring(left + [_back])
	if not right.is_empty():
		UiNav.ring(right + [_back])
	for l: Control in left:
		var to: Control = right[0] if not right.is_empty() else l
		l.focus_neighbor_right = l.get_path_to(to)
		l.focus_neighbor_left = l.get_path_to(to)
	for r: Control in right:
		r.focus_neighbor_left = r.get_path_to(left[0])
		r.focus_neighbor_right = r.get_path_to(left[0])
	_back.focus_neighbor_top = _back.get_path_to(left[-1])
	_back.focus_neighbor_bottom = _back.get_path_to(left[0])
	_back.focus_neighbor_left = _back.get_path_to(left[-1])
	_back.focus_neighbor_right = _back.get_path_to(right[-1] if not right.is_empty() else left[-1])


func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = POLL
		_fill_friends()
		if not _in:
			_update_start()
	if _dirty:
		_refresh()
		_fill_friends()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		# In der Lobby fliegt man nicht aus Versehen raus: Der erste Druck wählt nur den Knopf
		if _in and get_viewport().gui_get_focus_owner() != _back:
			Audio.ui_click()
			UiNav.focus(_back)
		else:
			_go_back()


func _go_back() -> void:
	Audio.ui_click()
	if _in:
		Net.leave()  # baut die Seite über lobby_closed neu auf
	else:
		Net.last_trouble = ""
		closed.emit()
		queue_free()
