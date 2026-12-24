class_name Agv
extends AnimatableBody3D
## Fahrerloser Transportroboter: fährt eine Rundstrecke ab, bremst vor dem Wagen und vor dem Vordermann.

const TOP_SPEED := 1.7

static var fleet: Array = []

var _path := PackedVector3Array()
var _len := 0.0
var _s := 0.0
var _v := 0.0
var _led: StandardMaterial3D
var _cart: Node3D


## pts = geschlossener Linienzug mit gleichmäßigen Schritten von 0,25 m
func setup(pts: PackedVector3Array, start: float, rng: RandomNumberGenerator, load_kind: int) -> void:
	_path = pts
	_len = pts.size() * 0.25
	_s = start * _len
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	set_meta("dynamic_gi", true)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.98, 1.7 if load_kind > 0 else 0.4, 1.6)
	cs.shape = bs
	cs.position.y = bs.size.y * 0.5
	add_child(cs)
	_led = Mats.glow(Color(0.10, 0.75, 1.0), 4.0)
	HallKit.agv_model(self, _led)
	if load_kind > 0:
		var pal: Array[Transform3D] = []
		var boxes: Array[Transform3D] = []
		var cols := PackedColorArray()
		Yard._pallet_load(self, Vector3(0, 0.36, 0), 0.0, rng, pal, boxes, cols, load_kind == 2, 1.4)
		Yard._flush_pallets(self, pal, boxes, cols)
	transform = _at(_s)
	fleet.append(self)


func _at(s: float) -> Transform3D:
	var n := _path.size()
	var f := fposmod(s, _len) / 0.25
	var i := int(f) % n
	var p := _path[i].lerp(_path[(i + 1) % n], f - floorf(f))
	var d := _path[(i + 3) % n] - _path[(i + n - 2) % n]
	return Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), p)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_cart):
		_cart = get_tree().get_first_node_in_group("carts") as Node3D
	var want := TOP_SPEED
	if _cart != null:
		var q := to_local(_cart.global_position)
		if absf(q.x) < 1.5 and q.z < 0.6 and q.z > -3.6 and q.y < 2.0:
			want = 0.0
	for o in fleet:
		if o != self and is_instance_valid(o):
			var gap := fposmod((o as Agv)._s - _s, _len)
			if gap < 3.6:
				want = minf(want, maxf(gap - 2.6, 0.0) * 1.2)
	_v = move_toward(_v, want, dt * (4.0 if want < _v else 1.1))
	_s += _v * dt
	transform = _at(_s)
	_led.emission = _led.emission.lerp(Color(0.10, 0.75, 1.0) if want > 0.2 else Color(1.0, 0.30, 0.02), minf(dt * 6.0, 1.0))


func _exit_tree() -> void:
	fleet.erase(self)
