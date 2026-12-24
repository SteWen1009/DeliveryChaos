extends Node3D
## Folienkopf des Palettenwicklers: fährt langsam auf und ab.

var _t := 0.0
var _y := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_y = position.y


func _process(dt: float) -> void:
	_t += dt
	position.y = _y + sin(_t * 0.35) * 0.55
