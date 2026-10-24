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


static func style_button(b: Button, acc: Color, on: Color) -> void:
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", on)
	b.add_theme_color_override("font_focus_color", on)
	b.add_theme_color_override("font_pressed_color", on)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.55, 0.62))
	b.add_theme_stylebox_override("normal", box(Color(0.05, 0.09, 0.13, 0.85), 5, 1, Color(1, 1, 1, 0.12)))
	b.add_theme_stylebox_override("hover", box(acc, 5, 1, Color.WHITE))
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
	if accent_arg.a <= 0.0:
		b.set_meta("dc_auto_accent", true)
		style_button(b, accent(), on_accent())
	else:
		style_button(b, accent_arg, INK)
	return b


## Alle automatisch gefärbten Knöpfe unter root auf die aktuelle Spielerfarbe umstellen.
static func restyle(root: Node) -> void:
	for c in root.get_children():
		if c is Button and c.has_meta("dc_auto_accent"):
			style_button(c as Button, accent(), on_accent())
		restyle(c)
