extends Node3D
## Hängende Last am Portalkran: pendelt leicht im Wind.

var _t := 0.0


func _process(dt: float) -> void:
	_t += dt
	rotation = Vector3(sin(_t * 0.83) * 0.018, sin(_t * 0.21) * 0.10, sin(_t * 0.71 + 1.0) * 0.022)
