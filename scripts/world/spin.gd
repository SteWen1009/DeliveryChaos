extends Node3D
## Dreht sich gleichmäßig (Deckenventilator, Folienwickler, Lüfterräder).

@export var speed := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(dt: float) -> void:
	basis = basis * Basis.from_euler(speed * dt)
