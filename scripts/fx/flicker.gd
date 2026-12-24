extends OmniLight3D
## Flackerndes Licht (Lunte, Feuer).

var _e := -1.0
var _t := randf() * 9.0


func _process(dt: float) -> void:
	if _e < 0.0:
		_e = light_energy
	_t += dt
	light_energy = _e * (0.75 + 0.25 * sin(_t * 37.0) * sin(_t * 21.7) + randf_range(-0.12, 0.12))
