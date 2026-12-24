class_name UiKit
extends RefCounted
## Gemeinsame Oberflächen-Helfer: Schrift (Bahnschrift, sonst Segoe UI), Beschriftungen, Rahmen.

const ACCENT := Color("ffc20e")
const INK := Color("0b1118")
const PAPER := Color("f3f6f8")
const MUTED := Color("aab6c2")

static var _fonts: Dictionary = {}


static func font(bold: bool = true) -> Font:
	var key := "b" if bold else "r"
	if not _fonts.has(key):
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(
			["Bahnschrift SemiBold", "Bahnschrift", "Segoe UI Semibold", "Segoe UI", "Arial"] if bold
			else ["Bahnschrift", "Segoe UI", "Arial"])
		_fonts[key] = sf
	return _fonts[key]


static func label(text: String, size: int, color: Color = PAPER, bold: bool = true,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", maxi(2, size / 14))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func box(color: Color, radius: int = 6, border: int = 0, border_color: Color = Color.TRANSPARENT,
		margin: float = 14.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_border_width_all(border)
	b.border_color = border_color
	b.content_margin_left = margin
	b.content_margin_right = margin
	b.content_margin_top = margin * 0.6
	b.content_margin_bottom = margin * 0.6
	b.anti_aliasing = true
	return b


static func panel(color: Color = Color(0.02, 0.035, 0.055, 0.72), radius: int = 8,
		border_color: Color = Color(0.7, 0.8, 0.9, 0.16)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, radius, 1, border_color))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


const AUTO := Color(0.0, 0.0, 0.0, 0.0)  ## "Akzentfarbe automatisch = gewählte Spielerfarbe"


## Aktuelle Akzentfarbe = die Farbe, die der Spieler gewählt hat.
static func accent() -> Color:
	return PlayerColors.color(Settings.color_index)


## Lesbare Schriftfarbe auf der Akzentfarbe (dunkel auf hellen, hell auf dunklen Farben).
static func on_accent() -> Color:
	return PlayerColors.on_color(Settings.color_index)


## Markiert (Maus darüber oder mit Controller/Tastatur ausgewählt) ist immer genau EIN Knopf; darum kümmert sich UiNav.
## Deshalb sieht "hover" hier aus wie der normale Zustand, hervorgehoben wird nur "focus".
static func style_button(b: Button, acc: Color, on: Color) -> void:
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", on if b.has_focus() else PAPER)
	b.add_theme_color_override("font_hover_pressed_color", on)
	b.add_theme_color_override("font_focus_color", on)
	b.add_theme_color_override("font_pressed_color", on)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.55, 0.62))
	b.add_theme_stylebox_override("normal", box(Color(0.05, 0.09, 0.13, 0.85), 5, 1, Color(1, 1, 1, 0.12)))
	b.add_theme_stylebox_override("hover", box(Color(0.05, 0.09, 0.13, 0.85), 5, 1, Color(1, 1, 1, 0.12)))
	b.add_theme_stylebox_override("focus", box(acc, 5, 2, Color.WHITE))
	b.add_theme_stylebox_override("pressed", box(acc.darkened(0.25), 5, 1, Color.WHITE))
	b.add_theme_stylebox_override("disabled", box(Color(0.04, 0.06, 0.09, 0.7), 5, 1, Color(1, 1, 1, 0.06)))


## Knopf im Spiel-Stil. Ohne Farbangabe (AUTO) folgt er der gewählten Spielerfarbe, auch live (restyle).
static func button(text: String, accent_arg: Color = AUTO, size: int = 24, min_size: Vector2 = Vector2(320, 58)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", font(true))
	b.add_theme_font_size_override("font_size", size)
	if min_size.x == 0.0 or min_size.x >= 300.0:  # große Knöpfe, nicht die Bildschirmtastatur
		b.set_meta("dc_pop", "mid")
		UiNav.badge(b, "A", true)
	if accent_arg.a <= 0.0:
		b.set_meta("dc_auto_accent", true)
		style_button(b, accent(), on_accent())
	else:
		style_button(b, accent_arg, INK)
	return b


## Reiter: der gewählte ist gefüllt. Reiter sind nie die Auswahl; gewechselt wird mit LB/RB, Tab oder der Maus.
static func style_tab(b: Button, on: bool) -> void:
	b.focus_mode = Control.FOCUS_NONE
	var bg := accent().darkened(0.1) if on else Color(0.05, 0.09, 0.13, 0.85)
	b.add_theme_stylebox_override("normal", box(bg, 5, 1, Color(1, 1, 1, 0.55 if on else 0.12)))
	b.add_theme_stylebox_override("hover", box(bg if on else Color(0.1, 0.16, 0.22, 0.95), 5, 1, Color(1, 1, 1, 0.55)))
	b.add_theme_stylebox_override("pressed", box(accent().darkened(0.3), 5, 1, Color.WHITE))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, on_accent() if on else (MUTED if c == "font_color" else PAPER))


## Reiterleiste mit den Schulterknöpfen links und rechts daneben (nur sichtbar, wenn der Controller benutzt wird).
static func tab_bar(names: Array, picked: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(Glyph.pad("LB", 30.0, Glyph.When.PAD))
	var tabs: Array[Button] = []
	for i in names.size():
		var b := Button.new()
		b.text = str(names[i])
		b.custom_minimum_size = Vector2(0.0, 48.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", font(true))
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func() -> void:
			Audio.ui_click()
			picked.call(i))
		row.add_child(b)
		tabs.append(b)
	row.add_child(Glyph.pad("RB", 30.0, Glyph.When.PAD))
	row.add_child(Glyph.key("Tab", 30.0, Glyph.When.KEYS))
	row.set_meta("tabs", tabs)
	return row


## LB/RB, Bild auf/ab oder Tab: -1, 0 oder 1
static func tab_step(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER: return -1
			JOY_BUTTON_RIGHT_SHOULDER: return 1
	elif event is InputEventKey and event.pressed:
		match (event as InputEventKey).keycode:
			KEY_PAGEUP: return -1
			KEY_PAGEDOWN: return 1
			KEY_TAB: return -1 if (event as InputEventKey).shift_pressed else 1
			KEY_BACKTAB: return -1
	return 0


## Alle automatisch gefärbten Knöpfe unter root auf die aktuelle Spielerfarbe umstellen.
static func restyle(root: Node) -> void:
	for c in root.get_children():
		if c is Button and c.has_meta("dc_auto_accent"):
			style_button(c as Button, accent(), on_accent())
		restyle(c)
