class_name DeliveryGame
extends Node
## Einzelspieler-Modus "Paket-Rush": 2 Minuten, so viele Pakete wie möglich ausliefern.
## Regeln wie in der Angabe, nur ohne Mitspieler/Bots:
##  - immer 6 eigene Pakete im Lager (Zahl 1-8 = Zielstation, bevorzugt die seltenste Zahl),
##  - Express-Paket (golden, 3 Punkte) alle 35-55 s, verschwindet nach 40 s,
##  - jede 3. Lieferung in Folge: +1 Bonus, harter Aufprall (>= 8 m/s) lässt das Paket fallen.

signal state_changed(new_state: int)
signal message(text: String, color: Color)
signal changed
signal parcel_picked(p: Parcel)
signal parcel_delivered(station: Station, p: Parcel, pts: int, bonus: bool)
signal parcel_dropped
signal wrong_station(want: int)
signal express_appeared
signal countdown(n: int)
signal round_over(result: Dictionary)

enum State { INTRO, COUNTDOWN, RUNNING, ENDED }

const ROUND_TIME := 120.0
const PARCELS := 6
const DROP_IMPACT := 8.0
const PICKUP_R := 1.8
const EXPRESS_LIFETIME := 40.0

var state: int = State.INTRO
var time_left: float = ROUND_TIME
var delivered: int = 0
var points: int = 0
var streak: int = 0
var best_streak: int = 0
var carrying: Parcel
var parcels: Array[Parcel] = []
var stations: Array[Station] = []
var cart: Cart
var color: Color = Color(0.14, 0.4, 0.9)
var new_record: bool = false

var _info: Dictionary = {}
var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _cd: float = 3.0
var _last_cd: int = 4
var _express_timer: float = 25.0
var _wrong_cd: float = 0.0


func setup(c: Cart, info: Dictionary, parcel_root: Node3D) -> void:
	cart = c
	_info = info
	_root = parcel_root
	stations.assign(info["stations"])
	color = PlayerColors.color(Settings.color_index)
	_rng.randomize()
	cart.impact.connect(_on_impact)


func start_round() -> void:
	for p in parcels:
		if is_instance_valid(p):
			p.queue_free()
	parcels.clear()
	carrying = null
	delivered = 0
	points = 0
	streak = 0
	best_streak = 0
	time_left = ROUND_TIME
	new_record = false
	_cd = 3.0
	_last_cd = 4
	_express_timer = _rng.randf_range(18.0, 32.0)
	for i in PARCELS:
		_spawn(false)
	_set_state(State.COUNTDOWN)
	cart.input_locked = true
	changed.emit()


func _set_state(s: int) -> void:
	state = s
	state_changed.emit(s)


func _physics_process(dt: float) -> void:
	match state:
		State.COUNTDOWN:
			_cd -= dt
			var n := ceili(_cd)
			if n != _last_cd and n >= 1:
				_last_cd = n
				countdown.emit(n)
			if _cd <= 0.0:
				cart.input_locked = false
				_set_state(State.RUNNING)
				countdown.emit(0)
		State.RUNNING:
			_update_running(dt)


func _update_running(dt: float) -> void:
	time_left = maxf(time_left - dt, 0.0)
	_wrong_cd = maxf(_wrong_cd - dt, 0.0)

	# Express-Paket
	_express_timer -= dt
	if _express_timer <= 0.0:
		if _find_express() == null:
			_spawn(true)
			message.emit("EXPRESS-Paket aufgetaucht – zählt dreifach!", Color(1.0, 0.82, 0.2))
			express_appeared.emit()
			_express_timer = _rng.randf_range(35.0, 55.0)
		else:
			_express_timer = 4.0
	for p in parcels.duplicate():
		if p.express and not p.carried and p.age > EXPRESS_LIFETIME:
			parcels.erase(p)
			p.queue_free()
			message.emit("Das Express-Paket ist verschwunden.", Color(0.8, 0.8, 0.85))
			changed.emit()

	var cp := cart.global_position
	if carrying == null:
		for p in parcels:
			if p.carried or p.lock_t > 0.0:
				continue
			var d := Vector2(cp.x - p.global_position.x, cp.z - p.global_position.z).length()
			if d < PICKUP_R and cp.y < 1.6:
				_pick_up(p)
				break
	else:
		for st in stations:
			if st.contains(cp) and cp.y < 2.2:
				if st.number == carrying.number:
					_deliver(st)
				elif _wrong_cd <= 0.0:
					_wrong_cd = 1.5
					message.emit("Falsche Station! Dein Paket gehört zur %d" % carrying.number, Color(1.0, 0.45, 0.4))
					wrong_station.emit(carrying.number)
				break

	if time_left <= 0.0:
		_end_round()


func _pick_up(p: Parcel) -> void:
	carrying = p
	p.reparent(cart.model.basket_anchor, false)
	p.position = Vector3.ZERO
	p.rotation = Vector3.ZERO
	p.set_carried(true)
	message.emit("Paket aufgehoben – bring es zu Station %d" % p.number, Station.station_color(p.number).lightened(0.2))
	parcel_picked.emit(p)
	changed.emit()


func _deliver(st: Station) -> void:
	var p := carrying
	carrying = null
	streak += 1
	best_streak = maxi(best_streak, streak)
	var pts := p.value
	var bonus := streak % 3 == 0
	if bonus:
		pts += 1
	points += pts
	delivered += 1
	st.pulse(color)
	parcels.erase(p)
	var was_express := p.express
	p.queue_free()
	message.emit("Geliefert! +%d" % pts, Color(0.55, 1.0, 0.65))
	if bonus:
		message.emit("Serie x%d: +1 Bonus!" % streak, Color(1.0, 0.82, 0.2))
	if not was_express:
		_spawn(false)
	parcel_delivered.emit(st, p, pts, bonus)
	changed.emit()


func _on_impact(strength: float) -> void:
	if state != State.RUNNING or carrying == null or strength < DROP_IMPACT:
		return
	var p := carrying
	carrying = null
	var fwd := cart.get_forward()
	fwd.y = 0.0
	var cp := cart.global_position
	p.reparent(_root, true)
	p.global_position = Vector3(cp.x, 0.5, cp.z) - fwd.normalized() * 0.3
	p.rotation = Vector3(0.0, _rng.randf() * TAU, 0.0)
	p.drop_to_floor()
	p.lock_t = 1.5
	var tw := p.create_tween()
	tw.tween_property(p, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	streak = 0
	message.emit("Paket verloren! Serie zurückgesetzt.", Color(1.0, 0.5, 0.4))
	parcel_dropped.emit()
	changed.emit()


func _end_round() -> void:
	cart.input_locked = true
	if carrying != null:
		carrying.set_carried(true)
	new_record = delivered > Settings.best_deliveries or (delivered == Settings.best_deliveries and points > Settings.best_points)
	if new_record and delivered > 0:
		Settings.best_deliveries = delivered
		Settings.best_points = points
		Settings.save_settings()
	else:
		new_record = false
	_set_state(State.ENDED)
	round_over.emit({
		"delivered": delivered, "points": points, "best_streak": best_streak,
		"record": new_record, "best_deliveries": Settings.best_deliveries,
	})


# --- Paket-Spawn -----------------------------------------------------------------

func _find_express() -> Parcel:
	for p in parcels:
		if p.express:
			return p
	return null


func _pick_number() -> int:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	for p in parcels:
		counts[p.number - 1] += 1
	var low := 999
	for c in counts:
		low = mini(low, c)
	var options: Array[int] = []
	for i in 8:
		if counts[i] == low:
			options.append(i + 1)
	return options[_rng.randi() % options.size()]


func _spawn(express: bool) -> void:
	var spots: PackedVector3Array = _info["spots"]
	var cp := cart.global_position
	var good: Array[int] = []
	var okay: Array[int] = []
	for i in spots.size():
		var s := spots[i]
		var d := Vector2(cp.x - s.x, cp.z - s.z).length()
		if d < 6.0 or _near_other(s):
			continue
		okay.append(i)
		if d >= 10.0 and d <= 70.0:
			good.append(i)
	var pool := good if not good.is_empty() else okay
	var spot := spots[pool[_rng.randi() % pool.size()]] if not pool.is_empty() else spots[_rng.randi() % spots.size()]
	var p := Parcel.new()
	_root.add_child(p)
	p.setup(_pick_number(), express, color)
	p.position = spot
	p.rotation.y = _rng.randf_range(-0.3, 0.3)
	parcels.append(p)


func _near_other(pos: Vector3) -> bool:
	for p in parcels:
		if not p.carried and Vector2(p.position.x - pos.x, p.position.z - pos.z).length() < 3.0:
			return true
	return false


## Wohin soll der Spieler? Station (mit Paket) oder nächstes eigenes Paket (Express zählt doppelt so nah).
func get_target() -> Dictionary:
	if carrying != null:
		for st in stations:
			if st.number == carrying.number:
				return {"pos": st.global_position, "color": st.color, "kind": "station", "number": st.number}
	var best: Parcel
	var best_d := INF
	var cp := cart.global_position
	for p in parcels:
		if p.carried or p.lock_t > 0.0:
			continue
		var d := Vector2(cp.x - p.global_position.x, cp.z - p.global_position.z).length()
		if p.express:
			d *= 0.25
		if d < best_d:
			best_d = d
			best = p
	if best != null:
		var c := Color(1.0, 0.82, 0.2) if best.express else color
		return {"pos": best.global_position, "color": c, "kind": "parcel", "number": best.number}
	return {}
