class_name CharacterScreen
extends Control
## Charakter: Mann oder Frau, Hautfarbe und Kopfbedeckung. Alles steht links, rechts sieht man die Änderung sofort an der Figur.
## Gesperrte sind nur Umrisse und verraten, wie viele Bomben noch fehlen. Wer die getragene noch einmal wählt, legt sie ab.

signal closed
signal shown(hat: int)  ## zum Anprobieren auf die Figur setzen
signal figure_changed
signal skin_changed

const COLS := 7
const TILE := Vector2(110.0, 98.0)

var _tiles: Array[Button] = []
var _name: Label
var _text: Label
var _state: Label
var _at: int = 0
var gender: GenderRow
var skin: SwatchRow


static func thumb(hat: int) -> Texture2D:
	var p := "res://assets/hats/%s.png" % str(Hats.LIST[hat]["id"])
	return load(p) if ResourceLoader.exists(p) else null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.012, 0.026, 0.042, 0.86), 12, 1, Color(0.65, 0.78, 0.86, 0.18), 24.0))
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.position.x = 62.0
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UiKit.label("CHARAKTER", 38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UiKit.button("ZURÜCK", UiKit.AUTO, 20, Vector2(190.0, 48.0))
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(close)
	head.add_child(back)
	UiNav.badge(back, "B")

	gender = GenderRow.new(Settings.woman)
	gender.picked.connect(func(w: bool) -> void:
		Settings.woman = w
		Settings.save_settings()
		figure_changed.emit())
	v.add_child(gender)
	var tones: Array[Color] = []
	var names: Array[String] = []
	for i in SkinTone.COUNT:
		tones.append(SkinTone.color(i))
		names.append(SkinTone.tone_name(i))
	skin = SwatchRow.new().setup("HAUTFARBE", tones, names, Settings.skin)
	skin.field_width = 76.0
	skin.picked.connect(func(i: int) -> void:
		Settings.skin = i
		Settings.save_settings()
		skin_changed.emit())
	v.add_child(skin)
	v.add_child(_progress())
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for i in Hats.LIST.size():
		grid.add_child(_tile(i))
	_wire()

	var foot := HBoxContainer.new()
	foot.custom_minimum_size.y = 58.0
	v.add_child(foot)
	var fv := VBoxContainer.new()
	fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fv.add_theme_constant_override("separation", 0)
	foot.add_child(fv)
	_name = UiKit.label("", 25)
	fv.add_child(_name)
	_text = UiKit.label("", 17, UiKit.MUTED, false)
	fv.add_child(_text)
	_state = UiKit.label("", 19, UiKit.accent().lightened(0.35), true, HORIZONTAL_ALIGNMENT_RIGHT)
	_state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_state)
	_at = Settings.hat
	_show(_at)
	UiNav.focus.call_deferred(gender)


## Wie weit ist es bis zur nächsten?
func _progress() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var n := Progress.next_hat()
	var all := Hats.LIST.size() - 1
	h.add_child(UiKit.label("KOPFBEDECKUNG", 18, UiKit.PAPER))
	h.add_child(UiKit.label(L.t("%d VON %d FREI") % [Progress.open_count(), all], 16, UiKit.accent().lightened(0.35)))
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0.0, 12.0)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.1), 6, 0, Color.TRANSPARENT, 0.0))
	pb.add_theme_stylebox_override("fill", UiKit.box(UiKit.accent(), 6, 0, Color.TRANSPARENT, 0.0))
	h.add_child(pb)
	var t := L.t("%d BOMBEN ABGELIEFERT") % Progress.delivered()
	if n == 0:
		pb.value = 100.0
	else:
		var need := int(Hats.LIST[n]["need"])
		var from := int(Hats.LIST[n - 1]["need"])
		pb.value = 100.0 * float(Progress.delivered() - from) / maxf(need - from, 1.0)
		var miss := need - Progress.delivered()
		t = L.t("NOCH %d %s BIS ZUR NÄCHSTEN") % [miss, L.t("BOMBE" if miss == 1 else "BOMBEN")]
	h.add_child(UiKit.label(t, 16, UiKit.MUTED))
	return h


func _tile(i: int) -> Button:
	var b := Button.new()
	var open := Progress.is_open(i)
	b.custom_minimum_size = TILE
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("dc_pop", "mid")
	b.clip_contents = true
	var pic := TextureRect.new()
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	pic.offset_bottom = -7.0 if open else -20.0  # Gesperrte verraten unten, ab wann es sie gibt
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = thumb(i)
	if not open:
		pic.modulate = Color(0.0, 0.0, 0.0, 0.75)
	b.add_child(pic)
	if i == 0:
		b.draw.connect(func() -> void:  # durchgestrichener Kreis = nichts auf dem Kopf
			var c := b.size * 0.5
			b.draw_arc(c, 30.0, 0.0, TAU, 48, UiKit.MUTED, 6.0, true)
			b.draw_line(c + Vector2(-21.0, 21.0), c + Vector2(21.0, -21.0), UiKit.MUTED, 6.0, true))
	if not open:
		var l := UiKit.label(L.t("AB %d BOMBEN") % int(Hats.LIST[i]["need"]), 12, UiKit.MUTED, true, HORIZONTAL_ALIGNMENT_CENTER)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = -21.0
		l.offset_bottom = -4.0
		b.add_child(l)
		b.draw.connect(func() -> void:  # kleines Schloss
			var c := Vector2(b.size.x - 20.0, 23.0)
			b.draw_arc(c + Vector2(0.0, -3.0), 5.0, PI, TAU, 16, UiKit.MUTED, 2.4, true)
			b.draw_rect(Rect2(c + Vector2(-7.5, -2.0), Vector2(15.0, 11.0)), UiKit.MUTED))
	b.pressed.connect(_choose.bind(i))
	UiNav.on_mark(b, func(on: bool) -> void:
		if on:
			_show(i)
		else:
			_back_to_worn.call_deferred())
	_tiles.append(b)
	_style(i)
	return b


func _style(i: int) -> void:
	var b := _tiles[i]
	var worn := i == Settings.hat
	var acc := UiKit.accent()
	var bg := Color(acc, 0.30) if worn else (Color(0.10, 0.15, 0.20, 0.72) if Progress.is_open(i) else Color(0.04, 0.06, 0.08, 0.6))
	b.add_theme_stylebox_override("normal", UiKit.box(bg, 8, 2, acc if worn else Color(1, 1, 1, 0.08), 0.0))
	b.add_theme_stylebox_override("hover", b.get_theme_stylebox("normal"))
	for st: String in ["focus", "pressed"]:
		b.add_theme_stylebox_override(st, UiKit.box(Color(acc, 0.18), 8, 4, acc.lightened(0.25), 0.0))


func _wire() -> void:
	var n := _tiles.size()
	for i in n:
		var row := i / COLS
		var rows := (n + COLS - 1) / COLS
		var left := i - 1 if i % COLS > 0 else mini(i + COLS - 1, n - 1)
		var right := i + 1 if i % COLS < COLS - 1 and i + 1 < n else row * COLS
		var up := (posmod(row - 1, rows)) * COLS + i % COLS
		var down := ((row + 1) % rows) * COLS + i % COLS
		_tiles[i].focus_neighbor_left = _tiles[i].get_path_to(_tiles[left])
		_tiles[i].focus_neighbor_right = _tiles[i].get_path_to(_tiles[right])
		_tiles[i].focus_neighbor_top = _tiles[i].get_path_to(_tiles[mini(up, n - 1)])
		_tiles[i].focus_neighbor_bottom = _tiles[i].get_path_to(_tiles[mini(down, n - 1)])
		if row == 0:
			_tiles[i].focus_neighbor_top = _tiles[i].get_path_to(skin)
		if row == rows - 1:
			_tiles[i].focus_neighbor_bottom = _tiles[i].get_path_to(gender)
	for c: Control in [gender, skin]:
		c.focus_neighbor_bottom = c.get_path_to(skin if c == gender else _tiles[0])
		c.focus_neighbor_top = c.get_path_to(_tiles[n - COLS] if c == gender else gender)


func _show(i: int) -> void:
	_at = i
	var h: Dictionary = Hats.LIST[i]
	if Progress.is_open(i):
		_name.text = str(h["name"]) if i > 0 else "OHNE KOPFBEDECKUNG"
		_text.text = str(h["text"])
		_state.text = "" if i == 0 and Settings.hat == 0 else ("NOCH MAL DRÜCKEN: ABLEGEN" if i == Settings.hat and i > 0 else "AUFSETZEN" if i > 0 else "ABLEGEN")
		shown.emit(i)
	else:
		var miss := int(h["need"]) - Progress.delivered()
		_name.text = "NOCH GESPERRT"
		_text.text = L.t("Liefere insgesamt %d Bomben ab, dann gehört sie dir.") % int(h["need"])
		_state.text = L.t("NOCH %d") % miss
		shown.emit(Settings.hat)


## Keine Kachel mehr markiert: wieder zeigen, was wirklich getragen wird.
func _back_to_worn() -> void:
	if is_inside_tree() and _at != Settings.hat and not _tiles.any(func(b: Button) -> bool: return b.has_focus(true)):
		_show(Settings.hat)


func _choose(i: int) -> void:
	if not Progress.is_open(i):
		Audio.ui_click()
		var b := _tiles[i]
		var tw := b.create_tween()
		for d: float in [-6.0, 6.0, -3.0, 0.0]:
			tw.tween_property(b, "rotation_degrees", d * 0.4, 0.04)
		return
	Audio.ui_confirm()
	var old := Settings.hat
	Settings.hat = 0 if i == old else i
	Settings.save_settings()
	_style(old)
	_style(i)
	_style(Settings.hat)
	_show(i)
	shown.emit(Settings.hat)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	Audio.ui_click()
	shown.emit(Settings.hat)
	closed.emit()
	queue_free()
