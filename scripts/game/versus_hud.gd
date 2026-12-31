class_name VersusHud
extends Control
## Zusätzliche Anzeigen im Mehrspieler: Restzeit, Zwischenstand aller Fahrer, Meldungen, Zuschauen und das Ergebnis.

const RED := Color(1.0, 0.42, 0.32)
const GOLD := Color(1.0, 0.82, 0.25)

var hud: GameHud
var game: VersusGame

var _table: VBoxContainer
var _panel: PanelContainer
var _wait: PanelContainer
var _wait_text: Label
var _watch: PanelContainer
var _watch_text: Label
var _last_sec: int = 999
var _again: Button
var _note: Label


func setup(h: GameHud, g: VersusGame) -> void:
	hud = h
	game = g
	name = "Versus"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._time_title.text = "NOCH"
	_panel = UiKit.panel()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.position = Vector2(-36.0, 166.0)
	add_child(_panel)
	_table = VBoxContainer.new()
	_table.add_theme_constant_override("separation", 4)
	_panel.add_child(_table)

	_wait = _banner(-130.0)
	_wait_text = _wait.get_child(0)
	_watch = _banner(-64.0)
	_watch.anchor_top = 1.0
	_watch.anchor_bottom = 1.0
	_watch.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_watch_text = _watch.get_child(0)
	_watch.visible = false

	Net.stats_changed.connect(_fill)
	Net.player_out.connect(func(id: int, _at: Vector3) -> void: _tell(id, "ist geplatzt!"))
	Net.player_left.connect(func(id: int) -> void: _tell(id, "ist ausgestiegen."))
	Net.lobby_changed.connect(_refresh_again)
	game.time_up.connect(func() -> void: _big("ZEIT UM!"))
	game.out_now.connect(func() -> void: watch(""))
	game.bomb_exploding.connect(func(_b: Bomb) -> void: hud.close_pause())
	_fill()


func _banner(y: float) -> PanelContainer:
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.86), 10)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.position.y = y
	add_child(p)
	p.add_child(UiKit.label("", 28, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	return p


func _process(_dt: float) -> void:
	_wait.visible = game.state == DeliveryGame.State.INTRO
	if _wait.visible:
		_wait_text.text = L.t("Warte auf die anderen …  %d von %d sind bereit") % [Net.loaded_count(), Net.players.size()]
	if hud.is_paused():
		game.me.cart.input_locked = true
	var left := Net.time_left() if Net.clock() > 0.0 else Net.round_sec
	var sec := ceili(left)
	hud._time_label.text = Leaderboard.clock(sec)
	hud._time_label.add_theme_color_override("font_color", RED if sec <= 30 else UiKit.PAPER)
	if sec == _last_sec or not Net.gone() or not Net.result.is_empty():
		return
	_last_sec = sec
	if sec == 60:
		hud._add_message("Noch eine Minute!", GOLD)
	elif sec <= 10 and sec > 0:
		Audio.sfx_synth("tick", -4.0, 1.0 + 0.03 * (10 - sec), Settings.vol_sfx)


func _big(text: String) -> void:
	var l := hud._countdown_label
	l.text = text
	l.visible = true
	l.modulate = Color(1.0, 0.85, 0.4)
	l.scale = Vector2(0.62, 0.62)
	var tw := l.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	Audio.sfx_synth("go", -3.0, 0.7, Settings.vol_sfx)


func _tell(id: int, what: String) -> void:
	if Net.players.has(id) and Net.result.is_empty():
		var p: Dictionary = Net.players[id]
		hud._add_message("%s %s" % [p["name"], L.t(what)], PlayerColors.color(p["color"]))


## Zwischenstand, Führender oben.
func _fill() -> void:
	for c in _table.get_children():
		c.queue_free()
	var rows := Net.ranking()
	for r: Dictionary in rows:
		var mine: bool = r["id"] == Net.my_id()
		var gone: bool = r["life"] == Net.Life.OUT or r["life"] == Net.Life.LEFT
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiKit.box(Color(1, 1, 1, 0.12) if mine else Color.TRANSPARENT, 5, 0, Color.TRANSPARENT, 7.0))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		row.add_child(h)
		var dot := ColorRect.new()
		dot.color = PlayerColors.color(r["color"])
		dot.custom_minimum_size = Vector2(14.0, 14.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dot)
		var n := UiKit.label(r["name"], 20, UiKit.PAPER, mine)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		n.custom_minimum_size = Vector2(170.0, 0.0)
		n.clip_text = true
		h.add_child(n)
		var v := UiKit.label("RAUS" if r["life"] == Net.Life.OUT else ("WEG" if r["life"] == Net.Life.LEFT else str(r["delivered"])), 24 if not gone else 18, RED if gone else UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
		v.custom_minimum_size = Vector2(56.0, 0.0)
		h.add_child(v)
		if gone:
			row.modulate.a = 0.6
		_table.add_child(row)


## Ausgeschieden: Zwischenstand wieder zeigen und sagen, wem man zuschaut.
func watch(player_name: String) -> void:
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
	_watch.visible = player_name != "" and Net.result.is_empty()
	_watch_text.text = L.t("DU BIST RAUS  ·  Du schaust %s zu%s") % [player_name, L.t("     ◀ ▶ wechseln") if hud._minimap.others.size() > 1 else ""]


# --- Ergebnis -----------------------------------------------------------------------

func fill_result(over: Control, res: Dictionary) -> void:
	_watch.visible = false
	_panel.visible = false
	hud._countdown_label.visible = false
	var rows: Array = res["rows"]
	var winners := rows.filter(func(r: Dictionary) -> bool: return r["won"])
	var won := VersusGame.i_won(res)
	if won:
		game.me.cart.rider.cheer(true)
	var p := UiKit.panel(Color(0.02, 0.035, 0.055, 0.94), 12, Color(GOLD if won else UiKit.accent(), 0.6))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(820.0, 0.0)
	over.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	var title := "DU HAST GEWONNEN!" if won else L.t("%s HAT GEWONNEN") % str(winners[0]["name"] if not winners.is_empty() else L.t("NIEMAND")).to_upper()
	if winners.size() > 1:
		title = "UNENTSCHIEDEN!"
	v.add_child(UiKit.label(title, 56, GOLD if won else UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiKit.label(_reason(res, winners), 21, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_row("", Color.TRANSPARENT, L.t("FAHRER"), "BOMBEN", "PUNKTE", "", UiKit.MUTED, 16, false))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var state := "durchgehalten"
		if r["life"] == Net.Life.OUT:
			state = L.t("geplatzt nach %s") % Leaderboard.clock(r["time"])
		elif r["life"] == Net.Life.LEFT:
			state = "ausgestiegen"
		var place := 1 if r["won"] else i + 1
		v.add_child(_row("%d." % place, PlayerColors.color(r["color"]), r["name"], str(r["delivered"]), str(r["points"]), state, GOLD if r["won"] else UiKit.PAPER, 23, r["id"] == Net.my_id()))
	v.add_child(UiKit.label("Mehrspieler-Runden zählen nicht für die Bestenliste.", 16, UiKit.MUTED, false, HORIZONTAL_ALIGNMENT_CENTER))
	_note = UiKit.label("", 20, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_note)
	_again = UiKit.button("NOCHMAL AUF DIESER KARTE", UiKit.AUTO, 26, Vector2(0.0, 56.0))
	_again.pressed.connect(func() -> void:
		Audio.ui_confirm()
		_again.disabled = true
		Net.start_round())
	v.add_child(_again)
	var lobby := UiKit.button("ZURÜCK ZUR LOBBY", UiKit.AUTO, 24, Vector2(0.0, 52.0))
	lobby.pressed.connect(func() -> void:
		Audio.ui_click()
		Net.back_to_lobby()
		App.goto_menu())
	v.add_child(lobby)
	_refresh_again()
	UiNav.ring([_again, lobby] if _again.visible else [lobby])
	UiNav.focus(_again if _again.visible and not _again.disabled else lobby)


## Nur der Gastgeber kann gleich weitermachen; geht er, übernimmt der Nächste.
func _refresh_again() -> void:
	if not is_instance_valid(_again):
		return
	_again.visible = Net.is_owner()
	_again.disabled = Net.link.members().size() < Net.MIN_PLAYERS
	var boss := Net.people().filter(func(p: Dictionary) -> bool: return p["owner"])
	_note.text = "Sonst ist niemand mehr in der Lobby." if _again.disabled else ("" if Net.is_owner() or boss.is_empty() else L.t("%s kann gleich die nächste Runde starten.") % boss[0]["name"])
	_note.visible = _note.text != ""


func _reason(res: Dictionary, winners: Array) -> String:
	if res["why"] == "time":
		return L.t("Die Zeit ist um. ") + L.t("Gleich viele Bomben, gleich viele Punkte." if winners.size() > 1 else "Niemand hat mehr Bomben entschärft.")
	if not winners.is_empty() and winners[0]["life"] == Net.Life.OUT:
		return "Alle sind geplatzt, hier hat es am längsten gedauert."
	return "Alle anderen sind raus."


func _row(a: String, c: Color, who: String, bombs: String, pts: String, state: String, col: Color, fs: int, mine: bool) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.accent(), 0.3) if mine else Color(0.05, 0.09, 0.13, 0.55), 5, 2 if mine else 0, UiKit.accent(), 10.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	panel.add_child(h)
	var dot := ColorRect.new()
	dot.color = c
	dot.custom_minimum_size = Vector2(16.0, 16.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var texts: Array = [[a, 44.0, 0], [who, 250.0, 0], [bombs, 110.0, 2], [pts, 110.0, 2], [state, 220.0, 2]]
	for i in texts.size():
		if i == 1:
			h.add_child(dot)
		var l := UiKit.label(texts[i][0], fs if i < 4 else mini(fs, 18), col if i < 4 else UiKit.MUTED, true, texts[i][2])
		l.custom_minimum_size = Vector2(texts[i][1], 0.0)
		l.clip_text = true
		if i == 1:
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		h.add_child(l)
	return panel
