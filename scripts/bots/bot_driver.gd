class_name BotDriver
extends Node
## Computergegner: fährt den Wagen wie ein Spieler (gleiche Physik, gleiche Steuer-Eingabe, nur automatisch gesetzt).
## Ziele: ohne Paket das nächste eigene Paket (Express bevorzugt), mit Paket die passende Station.
## Wegfindung über das A*-Raster, Wunschtempo-Regelung, Steckenbleiben-Erkennung mit Zurücksetzen.
## Fähigkeit pro Bot zufällig (0,62 - 0,82), damit nicht alle gleich gut sind.

var cart: Cart
var player: PlayerState
var game: DeliveryGame
var nav: NavGrid
var skill: float = 0.72

var _path := PackedVector3Array()
var _wp: int = 0
var _repath_t: float = 0.0
var _goal := Vector3.INF
var _stuck_t: float = 0.0
var _rev_t: float = 0.0
var _rev_dir: float = 1.0
var _rng := RandomNumberGenerator.new()


func setup(c: Cart, p: PlayerState, g: DeliveryGame, n: NavGrid) -> void:
	cart = c
	player = p
	game = g
	nav = n
	_rng.randomize()
	skill = _rng.randf_range(0.62, 0.82)
	cart.use_player_input = false


func _physics_process(dt: float) -> void:
	if cart == null or game.state != DeliveryGame.State.RUNNING:
		if cart != null:
			cart.throttle = 0.0
			cart.steer = 0.0
		return
	var target := game.target_for(player)
	if target.is_empty():
		cart.throttle = 0.0
		cart.steer = 0.0
		return
	var goal: Vector3 = target["pos"]
	var pos := cart.global_position
	_repath_t -= dt
	if _repath_t <= 0.0 or _goal.distance_to(goal) > 2.5:
		_goal = goal
		_path = nav.find_path(pos, goal)
		_wp = 0
		_repath_t = 1.6

	# Rückwärtsmanöver beim Festfahren
	if _rev_t > 0.0:
		_rev_t -= dt
		cart.throttle = -1.0
		cart.steer = _rev_dir
		if _rev_t <= 0.0:
			_repath_t = 0.0
		return

	# Wegpunkt mit Vorlauf wählen
	var aim := goal
	if _path.size() > 1:
		while _wp < _path.size() - 1 and Vector2(pos.x - _path[_wp].x, pos.z - _path[_wp].z).length() < 2.4:
			_wp += 1
		var look := mini(_wp + 1, _path.size() - 1)
		aim = _path[look]
		if _wp >= _path.size() - 2:
			aim = goal
	var f := cart.get_forward()
	var fv := Vector2(f.x, f.z).normalized()
	var to := Vector2(aim.x - pos.x, aim.z - pos.z)
	var dist_goal := Vector2(goal.x - pos.x, goal.z - pos.z).length()
	var tv := to.normalized() if to.length() > 0.01 else fv
	var right := Vector2(-fv.y, fv.x)
	var ang := atan2(tv.dot(right), tv.dot(fv))
	cart.steer = clampf(ang * 2.0, -1.0, 1.0)

	# Wunschtempo: nach Ausrichtung und Abstand, rechtzeitig bremsen
	var v_max := 8.0 + 8.0 * skill
	var v_want := v_max * clampf(1.0 - absf(ang) / 1.4, 0.18, 1.0)
	v_want = minf(v_want, 3.0 + dist_goal * 0.6)
	var vf := cart.forward_speed
	if vf < v_want - 0.5:
		cart.throttle = 1.0 if absf(ang) < 1.0 else 0.5
	elif vf > v_want + 2.0:
		cart.throttle = -0.7
	else:
		cart.throttle = 0.0

	# Steckenbleiben
	if absf(vf) < 0.7 and cart.throttle > 0.4:
		_stuck_t += dt
		if _stuck_t > 1.3:
			_stuck_t = 0.0
			_rev_t = 0.9
			_rev_dir = -signf(cart.steer) if absf(cart.steer) > 0.2 else (1.0 if _rng.randf() < 0.5 else -1.0)
	else:
		_stuck_t = maxf(_stuck_t - dt * 2.0, 0.0)
