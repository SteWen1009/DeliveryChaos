class_name EffectsBar
extends Control
## Unten in der Mitte: welche Extras gerade wirken (Ring = Restzeit) und im Mehrspieler die Gemeinheit im Fach mit ihrer Taste.

const R := 27.0
const STEP := 118.0

var game: DeliveryGame

var _slot: HBoxContainer
var _keys: Glyph
var _pads: Glyph
var _pop: float = 0.0
var _had: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(700.0, 92.0)
	_slot = HBoxContainer.new()
	_slot.add_theme_constant_override("separation", 0)
	_slot.visible = false
	add_child(_slot)
	_keys = Glyph.key("F", 30.0)
	_pads = Glyph.pad("RB", 30.0, Glyph.When.ALWAYS, true)
	_slot.add_child(_keys)
	_slot.add_child(_pads)


## [Sorte, Restanteil, Restsekunden (-1 = bis er gebraucht wird), Gemeinheit]
func _list() -> Array:
	var out: Array = []
	if game.state != DeliveryGame.State.RUNNING:
		return out
	if game.me.cart.turbo_t > 0.0:
		out.append([Extra.TURBO, game.me.cart.turbo_t / Extra.TURBO_SEC, ceili(game.me.cart.turbo_t), -1])
	if game.me.magnet_t > 0.0:
		out.append([Extra.MAGNET, game.me.magnet_t / Extra.MAGNET_SEC, ceili(game.me.magnet_t), -1])
	if game.me.shield:
		out.append([Extra.SHIELD, 1.0, -1, -1])
	if game.me.trick >= 0:
		out.append([Extra.CRATE, 1.0, -1, game.me.trick])
	return out


func _process(dt: float) -> void:
	if game.me.trick != _had:
		_had = game.me.trick
		_pop = 1.0
	_pop = maxf(_pop - dt * 2.5, 0.0)
	_slot.visible = game.me.trick >= 0 and game.state == DeliveryGame.State.RUNNING
	if _slot.visible:
		_keys.visible = not UiNav.pad
		_pads.visible = UiNav.pad
		var n := _list().size()
		_slot.position = Vector2(size.x * 0.5 + (n - 1) * STEP * 0.5 + R + 9.0, size.y * 0.5 - 32.0)
	queue_redraw()


func _draw() -> void:
	var list := _list()
	var f := UiKit.font(true)
	for i in list.size():
		var e: Array = list[i]
		var c := Vector2(size.x * 0.5 + (i - (list.size() - 1) * 0.5) * STEP, size.y * 0.5 - 15.0)
		var col := Extra.COLORS[e[0]]
		var r := R + (7.0 * _pop if e[0] == Extra.CRATE else 0.0)
		draw_circle(c, r + 5.0, Color(0.01, 0.015, 0.02, 0.78), true, -1.0, true)
		draw_circle(c, r - 3.0, col.darkened(0.35), true, -1.0, true)
		draw_arc(c, r + 2.0, -PI * 0.5, -PI * 0.5 + TAU * float(e[1]), 48, col, 4.0, true)
		Extra.draw_icon(self, c, r * 0.72, e[0], e[3])
		var txt := L.t(Extra.TRICK_NAMES[e[3]] if e[3] >= 0 else Extra.NAMES[e[0]])
		if e[2] >= 0:
			txt = "%s  %d" % [txt, e[2]]
		var at := Vector2(c.x - 100.0, c.y + r + 24.0)
		draw_string_outline(f, at, txt, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 16, 6, Color(0, 0, 0, 0.75))
		draw_string(f, at, txt, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 16, col.lerp(Color.WHITE, 0.45))
