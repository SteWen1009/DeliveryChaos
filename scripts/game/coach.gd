class_name Coach
extends PanelContainer
## Kurze Einführung vor der allerersten Runde: fahren, Bombe holen, abliefern, auf die Uhren schauen, Extras. Jeder Schritt ist
## fertig, sobald man ihn wirklich gemacht hat. Danach beginnt die richtige Runde von vorn. Nochmal ansehen: Einstellungen > Steuerung.

signal finished

enum Step { DRIVE, FETCH, BRING, CLOCKS, EXTRAS, READY }

const TITLES: PackedStringArray = ["LOSFAHREN", "BOMBE HOLEN", "ABLIEFERN", "AUF DIE UHREN SCHAUEN", "EXTRAS EINSAMMELN", "ALLES KLAR!"]

var game: DeliveryGame
var hud: GameHud
var step: int = -1

var _count: Label
var _title: Label
var _text: Label
var _rows: Array[HBoxContainer] = [null, null]  ## Tasten, Controller
var _bar: ColorRect
var _way: float = 0.0
var _t: float = 0.0
var _good: bool = false  ## Schritt geschafft, gleich kommt der nächste
var _icons: Control


func setup(g: DeliveryGame, h: GameHud) -> void:
	game = g
	hud = h
	game.training = true
	game.hold_fuses = true
	add_theme_stylebox_override("panel", UiKit.box(Color(0.02, 0.035, 0.055, 0.90), 12, 2, Color(UiKit.accent(), 0.75), 22.0))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -34.0
	custom_minimum_size = Vector2(860.0, 0.0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_count = UiKit.label("", 16, UiKit.accent().lightened(0.25), true)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count)
	var skip := HBoxContainer.new()
	skip.add_theme_constant_override("separation", 7)
	top.add_child(skip)
	var k := Glyph.key("Tab", 22.0)
	var p := Glyph.pad("VIEW", 24.0, Glyph.When.ALWAYS, true)
	skip.add_child(k)
	skip.add_child(p)
	skip.add_child(UiKit.label("Überspringen", 16, UiKit.MUTED, false))
	skip.set_meta("pair", [k, p])
	_icons = skip
	_title = UiKit.label("", 36, UiKit.PAPER)
	v.add_child(_title)
	_text = UiKit.label("", 23, UiKit.PAPER, false)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(816.0, 0.0)
	v.add_child(_text)
	for i in 2:
		_rows[i] = HBoxContainer.new()
		_rows[i].add_theme_constant_override("separation", 8)
		v.add_child(_rows[i])
	var line := Control.new()
	line.custom_minimum_size = Vector2(0.0, 8.0)
	v.add_child(line)
	_bar = ColorRect.new()
	_bar.color = UiKit.accent()
	_bar.anchor_top = 0.5
	_bar.anchor_bottom = 1.0
	_bar.anchor_right = 0.0
	line.add_child(_bar)
	game.bomb_picked.connect(_on_picked)
	game.bomb_delivered.connect(func(_s: Station, _p: int, _c: bool, _o: bool) -> void:
		if step == Step.BRING:
			_done())
	game.bomb_dropped.connect(_on_dropped)
	game.extra_taken.connect(func(_k: int) -> void:
		if step == Step.EXTRAS:
			_done())
	_go(Step.DRIVE)


## Tastensymbole mit Beschriftung: [[Tasten], [Controller-Knöpfe], Text]
func _hints(list: Array) -> void:
	for i in 2:
		for c in _rows[i].get_children():
			c.queue_free()
		for h: Array in list:
			for g: String in h[i]:
				_rows[i].add_child(Glyph.key(g, 30.0) if i == 0 else Glyph.pad(g, 32.0, Glyph.When.ALWAYS, true))
			_rows[i].add_child(UiKit.label(h[2], 20, UiKit.MUTED, true))
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(16.0, 0.0)
			_rows[i].add_child(gap)


func _go(s: int) -> void:
	step = s
	_t = 0.0
	_good = false
	_count.text = L.t("EINFÜHRUNG  ·  %d VON %d") % [mini(s + 1, 5), 5]
	_title.text = TITLES[s]
	_title.add_theme_color_override("font_color", UiKit.PAPER)
	hud.spot_cards = s == Step.CLOCKS
	match s:
		Step.DRIVE:
			_text.text = "Schieb deinen Wagen ein paar Meter durch die Gegend."
			_hints([[["W", "S"], ["RT", "LT"], "Gas und Bremse"], [["A", "D"], ["LS"], "Lenken"], [["Leer"], ["A"], "Springen"]])
		Step.FETCH:
			_text.text = "Fahr einfach über eine Bombe, dann liegt sie auf deinem Wagen. Die runden Marken zeigen dir, wo sie sind."
			_hints([])
		Step.BRING:
			_text.text = L.t("Diese Bombe muss zu Station %d. Folge dem Pfeil am Boden und fahr auf das Feld mit der %d.") % [game.carrying.number, game.carrying.number]
			_hints([])
		Step.CLOCKS:
			game.hold_fuses = false
			_text.text = "Ab jetzt laufen die Zünder! Oben siehst du alle drei Uhren. Hol immer zuerst die Bombe mit der kleinsten Zahl."
			_hints([])
			if game.carrying != null:
				_on_picked(game.carrying)
		Step.EXTRAS:
			game.hold_fuses = true
			var at := game.me.world_pos()
			var best := Vector3.INF
			for q: Vector3 in game.spots():
				var d := q.distance_to(at)
				if d > 9.0 and (best == Vector3.INF or d < best.distance_to(at)) and not game.taken(q):
					best = q
			game.show_extra(Extra.TURBO, best)
			_text.text = "Auf leuchtenden Tellern stehen Extras: Turbo, Magnet und Schutzschild. Das Kühlspray hält alle Uhren an. Hol dir den Turbo!"
			_hints([])
		Step.READY:
			_text.text = "Platzt eine Bombe, ist die Runde vorbei. Jetzt zählt es, viel Glück!"
			_hints([])
			Settings.intro_done = true
			Settings.save_settings()


func _done() -> void:
	if _good:
		return
	_good = true
	_t = 0.0
	_title.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	Audio.sfx_synth("deliver", -8.0, 1.2, Settings.vol_sfx)


func _on_picked(b: Bomb) -> void:
	if step == Step.FETCH:
		_done()
	elif step == Step.DRIVE and not _good:  # gleich eine erwischt: auch gut
		_go(Step.FETCH)
		_done()
	elif step == Step.CLOCKS:
		if game.most_urgent() == b:
			_done()
		else:
			_text.text = "Eine andere Bombe platzt früher! Stell diese hier ab und hol zuerst die mit der kleinsten Zahl."
			_hints([[["E"], ["B"], "Bombe abstellen"]])


func _on_dropped() -> void:
	if step == Step.BRING:
		_go(Step.FETCH)
	elif step == Step.CLOCKS and not _good:
		_text.text = "Gut! Jetzt die Bombe mit der kleinsten Zahl holen."
		_hints([])


func _process(dt: float) -> void:
	_rows[0].visible = not UiNav.pad and _rows[0].get_child_count() > 0
	_rows[1].visible = UiNav.pad and _rows[1].get_child_count() > 0
	var pair: Array = _icons.get_meta("pair")
	(pair[0] as Control).visible = not UiNav.pad
	(pair[1] as Control).visible = UiNav.pad
	visible = game.state == DeliveryGame.State.RUNNING and not hud.is_paused()
	if not visible:
		return
	_t += dt
	_bar.anchor_right = lerpf(_bar.anchor_right, (step + (1.0 if _good else 0.0)) / 5.0, 1.0 - exp(-dt * 7.0))
	if Input.is_action_just_pressed("skip_intro"):
		Settings.intro_done = true
		Settings.save_settings()
		_end()
		return
	if step == Step.DRIVE and not _good:
		_way += game.me.cart.linear_velocity.length() * dt
		if _way > 14.0:
			_done()
	elif step == Step.EXTRAS and not _good and _t > 25.0:
		_done()
	elif step == Step.READY and _t > 3.4:
		_end()
	if _good and _t > 0.9:
		if step == Step.FETCH and game.carrying == null:  # gleich wieder verloren
			_go(Step.FETCH)
		else:
			_go(step + 1)


func _end() -> void:
	set_process(false)
	hud.spot_cards = false
	finished.emit()
	queue_free()
