class_name UiNav
extends Node
## Bedienung aller Menüs mit Maus, Tastatur und Controller. Es gibt immer höchstens EINE Markierung:
##  - Maus: markiert ist, worüber der Zeiger steht. Daneben ist nichts markiert.
##  - Controller/Tastatur: markiert ist die Auswahl, der Mauszeiger verschwindet.
## Beim Start ist nichts markiert, auch wenn ein Controller angesteckt ist; der erste Druck zeigt die Auswahl.
## Gedrückt gehaltenes Steuerkreuz und der linke Stick laufen nach kurzer Pause von selbst weiter.

const FIRST_DELAY := 0.36
const REPEAT := 0.095
const DIRS := {JOY_BUTTON_DPAD_UP: &"ui_up", JOY_BUTTON_DPAD_DOWN: &"ui_down", JOY_BUTTON_DPAD_LEFT: &"ui_left", JOY_BUTTON_DPAD_RIGHT: &"ui_right"}

static var pad: bool = false      ## zuletzt den Controller benutzt?
static var pointer: bool = true   ## zuletzt die Maus benutzt?
static var _it: UiNav

var _dir: StringName = &""        ## gehaltene Richtung
var _dir_button: int = -1         ## vom Steuerkreuz (sonst -1 = Stick)
var _wait: float = 0.0
var _stick := Vector2.ZERO
var _quiet: bool = false
var _tick_at: int = 0
var _left: bool = false           ## dem Bild wurde gesagt, dass der Zeiger weg ist
var _marked: Control              ## gerade sichtbar markiert


func _ready() -> void:
	_it = self
	name = "UiNav"
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_watch)
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: _tick())
	Input.joy_connection_changed.connect(func(_d: int, _on: bool) -> void:
		Pads.update()
		get_tree().call_group(&"dc_glyph", &"refresh"))


## Menü öffnen: dieses Feld ist die Auswahl. Mit der Maus wird sie erst sichtbar, wenn man darüberfährt.
static func focus(c: Control) -> void:
	if not is_instance_valid(c):
		return
	if _it != null:
		_it._quiet = true
	c.grab_focus(pointer)
	if _it != null:
		_it._quiet = false
	_cursor()


## Oben und unten im Kreis verbinden.
static func ring(list: Array) -> void:
	for i in list.size():
		var c: Control = list[i]
		c.focus_neighbor_bottom = c.get_path_to(list[(i + 1) % list.size()])
		c.focus_neighbor_top = c.get_path_to(list[posmod(i - 1, list.size())])
		c.focus_next = c.focus_neighbor_bottom
		c.focus_previous = c.focus_neighbor_top


## Symbol am rechten Rand eines Knopfs, z. B. A auf dem markierten oder B auf dem Zurück-Knopf.
static func badge(b: Button, kind: String, only_marked: bool = false) -> void:
	var g := Glyph.pad(kind, 30.0, Glyph.When.PAD)
	var holder := Control.new()  # zeigt sich nur, solange der Knopf markiert ist
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	b.add_child(holder)
	g.position = Vector2(-g.custom_minimum_size.x - 16.0, -15.0)
	holder.add_child(g)
	if b.has_meta("dc_badge"):  # B ersetzt das A, das jeder große Knopf von sich aus hat
		(b.get_meta("dc_badge") as Node).queue_free()
		b.remove_meta("dc_badge")
	if only_marked:
		holder.visible = false
		b.set_meta("dc_badge", holder)


## Beim Markieren etwas tun, z. B. den Hilfetext zeigen: cb(an: bool)
static func on_mark(c: Control, cb: Callable) -> void:
	c.set_meta("dc_mark", cb)


func _owner() -> Control:
	var f := get_viewport().gui_get_focus_owner()
	return f if f != null and f.is_visible_in_tree() else null


# --- Maus ------------------------------------------------------------------------

func _watch(n: Node) -> void:
	if n is BaseButton or n is Slider:
		var c := n as Control
		c.mouse_entered.connect(_hover.bind(c))
		c.mouse_exited.connect(_unhover.bind(c))


func _hover(c: Control) -> void:
	if not pointer or c.focus_mode == Control.FOCUS_NONE or (c is BaseButton and (c as BaseButton).disabled):
		return
	var same := c.has_focus()
	c.grab_focus()
	if same:
		_tick()


func _unhover(c: Control) -> void:
	if pointer and c.has_focus() and not (c is Slider and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		c.grab_focus(true)


## Ein Klick versteckt die Markierung (so macht es Godot von sich aus); steht der Zeiger noch auf dem Feld, kommt sie zurück.
func _after_click() -> void:
	var h := get_viewport().gui_get_hovered_control()
	if h != null and h == _owner() and (h is BaseButton or h is Slider) and not h.has_focus(true):
		h.grab_focus()


# --- Gerät wechseln ----------------------------------------------------------------

func _use(new_pointer: bool, new_pad: bool) -> void:
	if pointer == new_pointer and pad == new_pad:
		return
	var was := pointer
	pointer = new_pointer
	pad = new_pad
	_cursor()
	get_tree().call_group(&"dc_glyph", &"refresh")
	if was != pointer:  # der versteckte Zeiger darf nichts mehr hervorheben
		if pointer and _left:
			_left = false
			get_viewport().notify_mouse_entered()
		elif not pointer and get_viewport().gui_get_hovered_control() != null:
			_left = true
			get_viewport().notify_mouse_exited()
	if was == pointer:
		return
	var f := _owner()
	if pointer:
		var h := get_viewport().gui_get_hovered_control()
		if h is BaseButton or h is Slider:
			_hover(h)
		elif f != null and not f is LineEdit:
			f.grab_focus(true)
	elif f != null:
		f.grab_focus()


static func _cursor() -> void:
	if pointer and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not pointer and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > 2.0:
			_use(true, false)
	elif event is InputEventMouseButton:
		_use(true, false)
		_after_click.call_deferred()
	elif event is InputEventKey:
		_key(event as InputEventKey)
	elif event is InputEventJoypadButton:
		_joy_button(event as InputEventJoypadButton)
	elif event is InputEventJoypadMotion:
		_joy_motion(event as InputEventJoypadMotion)


## true = die Auswahl war bisher unsichtbar: Der erste Druck zeigt sie nur, er bewegt oder bestätigt noch nichts.
func _reveal(new_pad: bool) -> bool:
	var f := _owner()
	var hidden := f != null and not f.has_focus(true) and not f is LineEdit
	_use(false, new_pad)
	return hidden


func _key(k: InputEventKey) -> void:
	if not k.pressed or _owner() is LineEdit:
		return
	for a: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept", &"ui_focus_next", &"ui_focus_prev"]:
		if k.is_action_pressed(a, true):
			if _reveal(false):
				get_viewport().set_input_as_handled()
			return


func _joy_button(b: InputEventJoypadButton) -> void:
	Pads.use(b.device)
	if DIRS.has(b.button_index):
		var f := _owner()
		if not b.pressed:
			if _dir_button == b.button_index:
				_dir = &""
				_dir_button = -1
			return
		if f == null:
			_use(false, true)
			return
		get_viewport().set_input_as_handled()
		if not _reveal(true):
			_hold(DIRS[b.button_index], b.button_index)
	elif b.pressed:
		if _reveal(true) and b.is_action(&"ui_accept"):
			get_viewport().set_input_as_handled()


func _joy_motion(m: InputEventJoypadMotion) -> void:
	if absf(m.axis_value) > 0.5:
		Pads.use(m.device)
		if not pad:
			_reveal(true)
	if m.axis != JOY_AXIS_LEFT_X and m.axis != JOY_AXIS_LEFT_Y:
		return
	if m.axis == JOY_AXIS_LEFT_X:
		_stick.x = m.axis_value
	else:
		_stick.y = m.axis_value
	if _owner() == null:
		if _dir_button < 0:
			_dir = &""
		return
	get_viewport().set_input_as_handled()  # sonst löst jede kleine Stickbewegung einen weiteren Schritt aus
	if _dir_button >= 0:
		return
	var on := 0.35 if _dir != &"" else 0.55
	var d: StringName = &""
	if _stick.length() > on:
		if absf(_stick.x) > absf(_stick.y):
			d = &"ui_right" if _stick.x > 0.0 else &"ui_left"
		else:
			d = &"ui_down" if _stick.y > 0.0 else &"ui_up"
	if d != _dir:
		_dir = &""
		if d != &"":
			_hold(d, -1)


func _hold(d: StringName, button: int) -> void:
	_dir = d
	_dir_button = button
	_wait = FIRST_DELAY
	_step(d)


func _step(d: StringName) -> void:
	for down: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = d
		ev.pressed = down
		ev.strength = 1.0 if down else 0.0
		Input.parse_input_event(ev)


func _process(delta: float) -> void:
	_update_mark()
	if _dir == &"":
		return
	if _owner() == null:
		_dir = &""
		_dir_button = -1
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = REPEAT
		_step(_dir)


## Die sichtbare Markierung verfolgen: Schriftfarbe unter dem Zeiger, A-Symbol, kleiner Sprung nach vorn.
func _update_mark() -> void:
	var f := _owner()
	if f != null and not f.has_focus(true):
		f = null
	if f == _marked:
		return
	if is_instance_valid(_marked):
		_mark(_marked, false)
	_marked = f
	if f != null:
		_mark(f, true)


func _mark(c: Control, on: bool) -> void:
	if c is Button:
		c.add_theme_color_override("font_hover_color", c.get_theme_color("font_focus_color" if on else "font_color"))
	if c.has_meta("dc_badge"):
		(c.get_meta("dc_badge") as Control).visible = on
	if c.has_meta("dc_mark"):
		(c.get_meta("dc_mark") as Callable).call(on)
	if c.has_meta("dc_pop"):
		c.pivot_offset = Vector2(0.0 if c.get_meta("dc_pop") == "left" else c.size.x * 0.5, c.size.y * 0.5)
		var tw := c.create_tween().set_trans(Tween.TRANS_BACK if on else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "scale", Vector2.ONE * (1.035 if on else 1.0), 0.16 if on else 0.1)


## Winziger Stups im Controller, wenn die Markierung weiterwandert. Bewusst ohne Ton.
func _tick() -> void:
	var f := _owner()
	var now := Time.get_ticks_msec()
	if _quiet or f == null or not f.has_focus(true) or f is LineEdit or now - _tick_at < 35:
		return
	_tick_at = now
	if pad:
		Rumble.pulse(0.22, 0.0, 0.03)
