class_name PlayerState
extends RefCounted
## Spielstand des Fahrers in der laufenden Runde.

var player_name: String = "Fahrer"
var cart: Cart
var carrying: Bomb
var delivered: int = 0
var points: int = 0
var streak: int = 0
var best_streak: int = 0
var freeze_t: float = 0.0  ## Restzeit des Kühlsprays (Zünder stehen still)


func reset() -> void:
	carrying = null
	delivered = 0
	points = 0
	streak = 0
	best_streak = 0
	freeze_t = 0.0


func world_pos() -> Vector3:
	return cart.global_position if is_instance_valid(cart) else Vector3.ZERO
