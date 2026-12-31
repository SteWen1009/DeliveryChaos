class_name Glyph
extends Control
## Gezeichnete Tastensymbole: Controller-Knöpfe (A, B, X, Y, LB, RB, LT, RT, Sticks, Steuerkreuz, Menü, Ansicht) und Tastenkappen.
## Bei einem Nintendo-Controller zeigen sie dessen Beschriftung (Pads).
## Mit when = PAD oder KEYS erscheint das Symbol nur, solange dieses Gerät benutzt wird.

enum When { ALWAYS, PAD, KEYS }

const FACE := {"A": Color("5cc02f"), "B": Color("e8443a"), "X": Color("2f86e0"), "Y": Color("f0b41c")}

var kind: String = "A"
var is_key: bool = false
var when: When = When.ALWAYS
var by_place: bool = false  ## kind meint die Lage des Knopfs (Spielsteuerung), nicht den Buchstaben (Menü)
var _h: float = 28.0


static func pad(name_text: String, height: float = 28.0, show_when: When = When.ALWAYS, place: bool = false) -> Glyph:
	var g := Glyph.new()
	g.kind = name_text
	g.by_place = place
	g._setup(height, show_when)
	return g


static func key(name_text: String, height: float = 28.0, show_when: When = When.ALWAYS) -> Glyph:
	var g := Glyph.new()
	g.kind = L.t(name_text)  # "Leer", "Leertaste", "Maus ziehen"
	g.is_key = true
	g._setup(height, show_when)
	return g


func _setup(height: float, show_when: When) -> void:
	_h = height
	when = show_when
	var w := height
	if is_key:
		w = maxf(height, _text_width(kind, _font_size()) + height * 0.62)
	elif kind in ["LB", "RB", "LT", "RT"]:
		w = height * 1.45
	custom_minimum_size = Vector2(w, height)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	add_to_group(&"dc_glyph")
	refresh()


## Von UiNav aufgerufen, sobald das Gerät wechselt.
func refresh() -> void:
	visible = when == When.ALWAYS or (when == When.PAD and UiNav.pad) or (when == When.KEYS and not UiNav.pad and not UiNav.pointer)
	queue_redraw()


func _font_size() -> int:
	return int(_h * (0.56 if is_key else 0.62))


func _text_width(t: String, fs: int) -> float:
	return UiKit.font(true).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x


func _text(t: String, col: Color, fs: int, at: Vector2) -> void:
	var f := UiKit.font(true)
	var w := _text_width(t, fs)
	draw_string(f, at + Vector2(-w * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)


func _rounded(r: Rect2, col: Color, border: Color, radius: float, bottom: float = 0.0) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.border_color = border
	b.set_border_width_all(1)
	b.border_width_bottom = 1 + int(bottom)
	b.set_corner_radius_all(int(radius))
	b.anti_aliasing = true
	draw_style_box(b, r)


func _draw() -> void:
	var c := size * 0.5
	var r := _h * 0.47
	var full := Rect2(Vector2(0.0, (size.y - _h) * 0.5), Vector2(size.x, _h))
	if is_key:
		_rounded(full, Color("dfe6ec"), Color("8b98a5"), _h * 0.2, _h * 0.08)
		_text(kind, Color("111a22"), _font_size(), c - Vector2(0.0, _h * 0.04))
		return
	if Pads.nintendo() and kind in Pads.NINTENDO_LABELS:
		_nintendo(full, c, r)
		return
	match kind:
		"A", "B", "X", "Y":
			var col: Color = FACE[kind]
			draw_circle(c, r, col.darkened(0.45), true, -1.0, true)
			draw_circle(c, r * 0.88, col, true, -1.0, true)
			_text(kind, Color.WHITE, _font_size(), c)
		"LB", "RB", "LT", "RT":
			_rounded(full, Color("35414d"), Color("93a2b0"), _h * (0.26 if kind.ends_with("B") else 0.42))
			_text(kind, Color.WHITE, int(_h * 0.52), c)
		"LS", "RS":
			draw_circle(c, r, Color("93a2b0"), true, -1.0, true)
			draw_circle(c, r * 0.9, Color("232c35"), true, -1.0, true)
			draw_circle(c, r * 0.62, Color("4a5866"), true, -1.0, true)
			_text(kind.left(1), Color.WHITE, int(_h * 0.5), c)
		"DPAD":
			var a := r * 0.34
			for box: Rect2 in [Rect2(c - Vector2(r, a), Vector2(r * 2.0, a * 2.0)), Rect2(c - Vector2(a, r), Vector2(a * 2.0, r * 2.0))]:
				draw_rect(box, Color("cdd6de"))
		"MENU", "VIEW":
			draw_circle(c, r, Color("93a2b0"), true, -1.0, true)
			draw_circle(c, r * 0.9, Color("35414d"), true, -1.0, true)
			if kind == "MENU":
				for i in 3:
					var y := c.y + (float(i) - 1.0) * r * 0.36
					draw_line(Vector2(c.x - r * 0.45, y), Vector2(c.x + r * 0.45, y), Color.WHITE, maxf(1.5, _h * 0.07))
			else:
				var s := Vector2(r * 0.62, r * 0.5)
				draw_rect(Rect2(c - Vector2(r * 0.5, r * 0.42), s), Color.WHITE, false, 1.6)
				draw_rect(Rect2(c - Vector2(r * 0.12, r * 0.08), s), Color.WHITE, true)


## Nintendo: dunkle Knöpfe mit weißer Schrift, Plus und Minus statt Menü und Ansicht.
func _nintendo(full: Rect2, c: Vector2, r: float) -> void:
	var t := Pads.label(kind, by_place)
	match t:
		"L", "R", "ZL", "ZR":
			_rounded(full, Color("35414d"), Color("93a2b0"), _h * (0.42 if t.length() > 1 else 0.26))
			_text(t, Color.WHITE, int(_h * 0.52), c)
		"+", "-":
			draw_circle(c, r, Color("93a2b0"), true, -1.0, true)
			draw_circle(c, r * 0.9, Color("35414d"), true, -1.0, true)
			var a := Vector2(r * 0.5, 0.0)
			draw_line(c - a, c + a, Color.WHITE, maxf(2.0, _h * 0.11))
			if t == "+":
				draw_line(c - Vector2(0.0, a.x), c + Vector2(0.0, a.x), Color.WHITE, maxf(2.0, _h * 0.11))
		_:
			draw_circle(c, r, Color("c9d2da"), true, -1.0, true)
			draw_circle(c, r * 0.88, Color("2b333b"), true, -1.0, true)
			_text(t, Color.WHITE, _font_size(), c)
