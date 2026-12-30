class_name Pads
extends RefCounted
## Welcher Controller wird benutzt, und was steht auf seinen Knöpfen?
##
## Godot meldet Knöpfe immer nach ihrer LAGE (JOY_BUTTON_A = unten, B = rechts, X = links, Y = oben). Bei Xbox passen die
## Buchstaben dazu, bei Nintendo sind A/B und X/Y vertauscht. Darum gilt:
##  - Im Spiel zählt die Lage: Springen liegt immer unten, bei Nintendo steht dort B.
##  - Im Menü zählt der Buchstabe: A bestätigt, B geht zurück, egal wo der Knopf liegt.
## Erkannt wird automatisch; in den Einstellungen lässt es sich festlegen (Settings.pad_style).

enum Style { XBOX, NINTENDO }

const NINTENDO_VENDOR := 0x057e
const NAME_HINTS: PackedStringArray = ["nintendo", "switch", "joy-con", "joycon", "pro controller"]
const NINTENDO_LABELS := {"A": "B", "B": "A", "X": "Y", "Y": "X", "LB": "L", "RB": "R", "LT": "ZL", "RT": "ZR", "MENU": "+", "VIEW": "-"}

static var device: int = 0  ## zuletzt benutzter Controller
static var style: int = Style.XBOX
static var test_nintendo: bool = false  ## nur Tests: so tun, als wäre ein Nintendo-Controller angesteckt


## Beim Start, beim An- und Abstecken, beim Wechsel des Controllers und nach einer neuen Einstellung aufrufen.
static func update() -> void:
	var pads := Input.get_connected_joypads()
	if not pads.is_empty() and not pads.has(device):
		device = pads[0]
	match Settings.pad_style:
		1: style = Style.XBOX
		2: style = Style.NINTENDO
		_: style = Style.NINTENDO if is_nintendo(device) else Style.XBOX
	_bind_menu()


static func use(new_device: int) -> void:
	if new_device != device:
		device = new_device
		var was := style
		update()
		if was != style:
			(Engine.get_main_loop() as SceneTree).call_group(&"dc_glyph", &"refresh")


static func is_nintendo(d: int) -> bool:
	if test_nintendo:
		return true
	if not Input.get_connected_joypads().has(d):
		return false
	var info := Input.get_joy_info(d)
	if int(str(info.get("vendor_id", "0"))) == NINTENDO_VENDOR:
		return true
	# Nachbauten (HORI, PowerA, 8BitDo im Switch-Modus) melden sich mit eigenem Hersteller, nennen aber die Switch im Namen
	var n := (Input.get_joy_name(d) + " " + str(info.get("raw_name", ""))).to_lower()
	for h in NAME_HINTS:
		if n.contains(h):
			return true
	return false


static func nintendo() -> bool:
	return style == Style.NINTENDO


## Knopf mit diesem Buchstaben im Menü.
static func button(letter: String) -> int:
	match letter:
		"A": return JOY_BUTTON_B if nintendo() else JOY_BUTTON_A
		"B": return JOY_BUTTON_A if nintendo() else JOY_BUTTON_B
		"X": return JOY_BUTTON_Y if nintendo() else JOY_BUTTON_X
	return JOY_BUTTON_X if nintendo() else JOY_BUTTON_Y


## Was auf dem Controller steht. by_place = true: kind meint die Lage nach Xbox-Art (Spielsteuerung), sonst den Buchstaben.
static func label(kind: String, by_place: bool = true) -> String:
	if not nintendo() or (not by_place and kind in ["A", "B", "X", "Y"]):
		return kind
	return NINTENDO_LABELS.get(kind, kind)


## Bestätigen und Zurück im Menü auf den richtigen Knopf legen.
static func _bind_menu() -> void:
	for e: Array in [[&"ui_accept", "A"], [&"ui_cancel", "B"]]:
		for ev in InputMap.action_get_events(e[0]):
			if ev is InputEventJoypadButton:
				InputMap.action_erase_event(e[0], ev)
		var b := InputEventJoypadButton.new()
		b.device = -1
		b.button_index = button(e[1]) as JoyButton
		InputMap.action_add_event(e[0], b)
