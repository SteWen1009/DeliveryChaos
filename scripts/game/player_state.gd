class_name PlayerState
extends RefCounted
## Ein Teilnehmer der Runde (Mensch lokal/online oder Computergegner).

var id: int = 0
var player_name: String = "Fahrer"
var color_idx: int = 0
var is_bot: bool = false
var is_local: bool = false
var away: bool = false  ## Mitspieler hat die Runde verlassen
var cart: Node3D  ## Cart (Physik, lokal/Bot auf dem Host) oder RemoteCart (Proxy)
var carrying: Bomb
var delivered: int = 0
var points: int = 0
var streak: int = 0
var best_streak: int = 0
var out: bool = false  ## Versus: eigene Bombe explodiert
var out_t: float = 999999.0  ## Zeitpunkt des Ausscheidens
var freeze_t: float = 0.0  ## Restzeit des Kühlsprays (Zünder stehen still)
var claim: int = -1  ## Bot: Bombe, die er gerade holt


func color() -> Color:
	return PlayerColors.color(color_idx)


func world_pos() -> Vector3:
	return cart.global_position if is_instance_valid(cart) else Vector3.ZERO
