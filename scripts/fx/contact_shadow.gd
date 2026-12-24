class_name ContactShadow
extends Node3D
## Weiche Kontaktschatten unter Wagen und Schuhen. In diffusem Licht (Halle, Schattenseite) wirft nichts einen harten
## Schatten; ohne diese Abdunklung am Boden sähe es aus, als würden Wagen und Figur schweben.

static var _tex: Dictionary = {}

var _cart: Cart
var _body: Decal
var _feet: Array[Decal] = []
var _wheels: Array[Decal] = []
var _strength: float = 0.5
var _ground: float = 0.0  ## Bodenhöhe unter dem Wagen
var _normal := Vector3.UP


func setup(cart: Cart) -> void:
	_cart = cart
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_strength = 0.96 if Maps.current == Maps.HALL else 0.62
	var lo := Vector2(INF, INF)
	var hi := -lo
	for c in cart.model.contacts:
		lo = lo.min(Vector2(c.x, c.z))
		hi = hi.max(Vector2(c.x, c.z))
	lo = lo.min(Vector2(-0.24, -0.5))
	hi = hi.max(Vector2(0.24, 0.3))
	_body = _decal(Vector2(hi.x - lo.x + 0.55, hi.y - lo.y + 0.60), true)
	_body.set_meta("at", Vector3((lo.x + hi.x) * 0.5, 0.0, (lo.y + hi.y) * 0.5))
	for c in cart.model.contacts:
		var w := _decal(Vector2(0.17, 0.27), false)
		w.set_meta("at", c)
		_wheels.append(w)
	for i in 2:
		_feet.append(_decal(Vector2(0.24, 0.46), false))


func _decal(size: Vector2, box: bool) -> Decal:
	var d := Decal.new()
	d.texture_albedo = _soft(box)
	d.size = Vector3(size.x, 0.5, size.y)
	d.cull_mask = 16
	d.upper_fade = 0.02
	d.lower_fade = 0.02
	d.distance_fade_enabled = true
	d.distance_fade_begin = 40.0
	d.distance_fade_length = 10.0
	d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(d)
	return d


## Schwarzer Fleck mit weichem Rand: rechteckig (Wagen) oder rund (Räder, Schuhe).
static func _soft(box: bool) -> Texture2D:
	if not _tex.has(box):
		var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var p := Vector2(absf(x - 31.5), absf(y - 31.5)) / 32.0
				var a := (1.0 - smoothstep(0.35, 0.98, p.x)) * (1.0 - smoothstep(0.45, 0.98, p.y)) if box else pow(maxf(1.0 - p.length(), 0.0), 0.8)
				img.set_pixel(x, y, Color(0, 0, 0, a))
		img.generate_mipmaps()
		_tex[box] = ImageTexture.create_from_image(img)
	return _tex[box]


func _physics_process(_dt: float) -> void:
	if not is_instance_valid(_cart):
		return
	var from := _cart.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 7.0, 1, [_cart.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		_ground = -100.0
	else:
		_ground = (hit["position"] as Vector3).y
		_normal = hit["normal"]


func _process(_dt: float) -> void:
	if not is_instance_valid(_cart) or not visible:
		return
	var xf := _cart.get_global_transform_interpolated()
	var base := Vector3(xf.origin.x, _ground, xf.origin.z)
	var fwd := -xf.basis.z
	var z := -(fwd - _normal * fwd.dot(_normal)).normalized()
	var b := Basis(_normal.cross(z).normalized(), _normal, z)
	var h := maxf(xf.origin.y - Cart.RIDE_H - _ground, 0.0)
	var near := clampf(1.0 - h / 1.6, 0.0, 1.0)
	var vis := _cart.visual.global_transform
	for d: Decal in [_body] + _wheels:
		var at: Vector3 = d.get_meta("at")
		var p := vis * at if d != _body else xf * at
		var rel := p - base
		d.global_transform = Transform3D(b, base + rel - _normal * rel.dot(_normal))
	_body.modulate = Color(1, 1, 1, _strength * near)
	for d in _wheels:
		d.modulate = Color(1, 1, 1, clampf(1.0 - h / 0.35, 0.0, 1.0) * minf(_strength * 1.35, 0.97))
	for i in 2:
		var f := _cart.rider.foot_transform(i)
		var rel := f.origin - base
		var up := rel.dot(_normal)
		var dir := f.basis.z - _normal * f.basis.z.dot(_normal)
		var fb := Basis(_normal.cross(dir.normalized()).normalized(), _normal, dir.normalized()) if dir.length() > 0.05 else b
		_feet[i].global_transform = Transform3D(fb, base + rel - _normal * up)
		_feet[i].modulate = Color(1, 1, 1, clampf(1.0 - (up - 0.10) / 0.30, 0.0, 1.0) * minf(_strength * 1.35, 0.97))
