class_name Warehouse
extends RefCounted

const HALF_X := 56.0
const HALF_Z := 40.0
const OUTLINE: PackedVector2Array = [Vector2(-56, -40), Vector2(56, -40), Vector2(56, 40), Vector2(-56, 40)]


static func height_at(_x: float, _z: float) -> float:
	return 0.0


static func draw_map(_rect: Callable, _disc: Callable) -> void:
	pass


static func build(parent: Node3D, opts: Dictionary = {}) -> Dictionary:
	return {}
