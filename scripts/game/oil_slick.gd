class_name OilSlick
extends Node3D
## Öllache einer Gemeinheit (Mehrspieler): liegt für alle sichtbar auf dem Boden, wer drüberfährt, dreht sich. Trocknet mit der Zeit.

const LIFE := 40.0
const R := 1.75
const SIZE := 256

static var _tex: Dictionary = {}

var age: float = 0.0
var owner_id: int = 0

var _decal: Decal


## Unregelmäßiger Fleck mit Spritzern; spiegelglatt und an den Rändern leicht schillernd.
static func prepare() -> void:
	if not _tex.is_empty():
		return
	var n := FastNoiseLite.new()
	n.frequency = 0.013
	n.fractal_octaves = 3
	n.seed = 7
	var c := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var m := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5) / SIZE * 2.0 - Vector2.ONE
			var d := p.length()
			var e := 0.66 + 0.30 * n.get_noise_2d(p.x * 90.0 + 40.0, p.y * 90.0) + 0.10 * n.get_noise_2d(x * 3.0, y * 3.0)
			var a := smoothstep(0.0, 0.05, e - d)
			if a <= 0.0 and d < 0.96:  # Spritzer rundherum
				a = smoothstep(0.47, 0.52, n.get_noise_2d(x * 5.0 + 900.0, y * 5.0)) * (1.0 - d)
			var film := smoothstep(0.30, 0.02, e - d)
			var hue := Color.from_hsv(fposmod(0.62 + 0.9 * (e - d) + 0.25 * n.get_noise_2d(x * 1.5, y * 1.5), 1.0), 0.6, 0.10)
			var k := Color(0.008, 0.007, 0.006).lerp(hue, film * 0.55)
			c.set_pixel(x, y, Color(k.r, k.g, k.b, a))
			m.set_pixel(x, y, Color(1.0, 0.035, 0.0, a))
	c.generate_mipmaps()
	m.generate_mipmaps()
	_tex["c"] = ImageTexture.create_from_image(c)
	_tex["m"] = ImageTexture.create_from_image(m)


static func spawn(parent: Node3D, at: Vector3, by: int, turn: float) -> OilSlick:
	prepare()
	var o := OilSlick.new()
	o.owner_id = by
	parent.add_child(o)
	o.global_position = Vector3(at.x, Maps.floor_at(at.x, at.y + 0.6, at.z), at.z)
	o.rotation.y = turn
	return o


func _ready() -> void:
	_decal = Decal.new()
	_decal.size = Vector3(R * 2.5, 1.4, R * 2.5)
	_decal.texture_albedo = _tex["c"]
	_decal.texture_orm = _tex["m"]
	_decal.cull_mask = 16
	_decal.scale = Vector3(0.15, 1.0, 0.15)
	add_child(_decal)
	var tw := create_tween()
	tw.tween_property(_decal, "scale", Vector3.ONE, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _process(dt: float) -> void:
	age += dt
	if age > LIFE - 4.0:
		_decal.modulate.a = clampf((LIFE - age) / 4.0, 0.0, 1.0)
	if age > LIFE:
		queue_free()


## Steht der Wagen im Öl? Der eigene Fleck wirkt erst, wenn man weg ist.
func catches(p: Vector3, me: bool) -> bool:
	return age > (1.2 if me else 0.25) and age < LIFE - 2.0 and absf(p.y - global_position.y) < 1.0 and Vector2(p.x - global_position.x, p.z - global_position.z).length() < R
