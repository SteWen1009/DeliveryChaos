class_name DeliveryGame
extends Node
## Spielregeln "Bombenkurier".
##
## Auf der Karte liegen immer drei scharfe Bomben. Jede hat einen eigenen Zünder und eine Zielstation. Es gibt keine
## Rundenzeit: Gezählt wird, wie viele Bomben man abliefert, bis die erste hochgeht. Jede neue Bombe hat eine kürzere
## Zündzeit (fuse_for), man muss also immer die zuerst holen, die als nächste platzt.

signal state_changed(new_state: int)
signal message(text: String, color: Color)
signal changed
signal bomb_picked(b: Bomb)
signal bomb_delivered(station: Station, pts: int, close: bool, in_order: bool)
signal bomb_dropped
signal bomb_exploding(b: Bomb)  ## Zünder abgelaufen; der Knall folgt nach BOOM_DELAY
signal bomb_exploded(pos: Vector3)
signal timers_frozen(sec: float)
signal extra_taken(kind: int)
signal shielded(pos: Vector3)  ## der Schutzschild hat eine Explosion geschluckt
signal countdown(n: int)
signal round_over(result: Dictionary)

enum State { INTRO, COUNTDOWN, RUNNING, BOOM, ENDED }

const PICKUP_R := 1.9
const BOMBS := 3  ## so viele Bomben liegen gleichzeitig bereit
const BOOM_DELAY := 0.5
const OUTRO := 4.6  ## Sekunden vom Ablaufen des Zünders bis zum Ergebnis
const OUTRO_BIG := 8.2  ## im Einzelspieler: Da fliegt die halbe Karte in die Luft, das will man sehen
const CLOSE_CALL := 5.0
const FREEZE_SEC := 6.0
const DROP_BY_HAND := 999.0
const FUSE_START := 95.0  ## Zündzeit am Anfang
const FUSE_MIN := 26.0  ## kürzeste Zündzeit
const FUSE_STEP := 0.945  ## Faktor pro Lieferung

var state: int = State.INTRO
var run_time: float = 0.0
var me: PlayerState
var bombs: Dictionary = {}  # id -> Bomb
var stations: Array[Station] = []
var cooler: Cooler
var extras: Array[Extra] = []  ## höchstens eines je Sorte, sichtbar ist immer nur eines (im Mehrspieler dazu die Kiste)
var new_record: bool = false
var board_result: Dictionary = {}  ## Ergebnis der Bestenliste
var last_result: Dictionary = {}
var test_fuse: float = 0.0  ## nur Tests: feste Zündzeit
var training: bool = false  ## Einführung (Coach): nichts zählt, nichts explodiert
var hold_fuses: bool = false  ## Zünder stehen still, solange der Coach erklärt

# Kurzform für HUD und Ton
var delivered: int:
	get: return me.delivered
var points: int:
	get: return me.points
var streak: int:
	get: return me.streak
var best_streak: int:
	get: return me.best_streak
var carrying: Bomb:
	get: return me.carrying

var _info: Dictionary = {}
var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _cd: float = 3.0
var _last_cd: int = 4
var _next_id: int = 1
var _end_t: float = -1.0
var _cooler_t: float = 25.0
var _killer: Dictionary = {}
var _extra_t: float = 12.0
var _extra_bag: Array[int] = []
var _pulled: Bomb  ## fliegt gerade zum Magneten
var _pull_v: float = 0.0


func setup(info: Dictionary, cart: Cart, fuse_override: float = 0.0) -> void:
	_info = info
	_root = info["root"]
	stations.assign(info["stations"])
	_rng.randomize()
	test_fuse = fuse_override
	Explosion.prepare()
	cooler = Cooler.new()
	_root.add_child(cooler)
	for k in _extra_kinds():
		var x := Extra.new(k)
		_root.add_child(x)
		extras.append(x)
	me = PlayerState.new()
	me.player_name = Settings.player_name
	me.cart = cart
	cart.impact.connect(on_impact)


## Alle scharfen Bomben, die noch nicht hochgegangen sind.
func live_bombs() -> Array:
	var out: Array = []
	for bid in bombs:
		var b: Bomb = bombs[bid]
		if not b.exploded:
			out.append(b)
	return out


## Die Bombe, die als nächste hochgeht.
func most_urgent() -> Bomb:
	var best: Bomb = null
	for b: Bomb in live_bombs():
		if best == null or b.left < best.left:
			best = b
	return best


## Zündzeit der n-ten Bombe: fällt mit jeder Lieferung Richtung Minimum.
func fuse_for(n: int) -> float:
	return (FUSE_MIN + (FUSE_START - FUSE_MIN) * pow(FUSE_STEP, n)) * Maps.detour()


# --- Rundenstart -------------------------------------------------------------------------------

func start_round() -> void:
	_reset_round()
	_set_state(State.COUNTDOWN)
	changed.emit()


func _reset_round() -> void:
	for bid in bombs:
		if is_instance_valid(bombs[bid]):
			(bombs[bid] as Bomb).queue_free()
	bombs.clear()
	me.reset()
	me.cart.input_locked = true
	run_time = 0.0
	new_record = false
	_cd = 3.0
	_last_cd = 4
	_end_t = -1.0
	_killer = {}
	cooler.hide_it()
	_cooler_t = 25.0
	for x in extras:
		x.hide_it()
	_extra_t = 12.0
	_pulled = null
	me.cart.turbo_t = 0.0
	me.cart.gear.shield = false
	me.cart.gear.magnet = false
	# Startbomben: deutlich verschiedene Restzeiten, damit die Reihenfolge von Anfang an zählt
	for f: float in [0.62, 0.84, 1.06]:
		_spawn(f)


func _set_state(s: int) -> void:
	state = s
	for bid in bombs:
		(bombs[bid] as Bomb).running = s == State.RUNNING
	state_changed.emit(s)


# --- Takt ---------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if me == null:
		return
	_mark_station()
	match state:
		State.COUNTDOWN:
			_cd -= dt
			var n := ceili(_cd)
			if n != _last_cd and n >= 1:
				_last_cd = n
				countdown.emit(n)
			if _cd <= 0.0:
				me.cart.input_locked = false
				_set_state(State.RUNNING)
				countdown.emit(0)
		State.RUNNING:
			_update_running(dt)
		State.BOOM:
			_end_t -= dt
			if not Net.in_round and _end_t < OUTRO_BIG - 2.0 and (Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("cart_jump")):
				_end_t = 0.0  # überspringen
			if _end_t <= 0.0:
				_end_round()


## An der Zielstation blinkt die Rundumleuchte.
func _mark_station() -> void:
	var want := carrying.number if carrying != null and is_instance_valid(carrying) else -1
	for st in stations:
		st.active = st.number == want


func _update_running(dt: float) -> void:
	run_time += dt
	me.freeze_t = maxf(me.freeze_t - dt, 0.0)
	_magnet_step(dt)
	_pickup_deliver_step()
	_extras_step(dt)
	if training:
		for b: Bomb in live_bombs():
			b.frozen = hold_fuses or me.freeze_t > 0.0 or b.left < 9.0
		return
	if cooler.active and cooler.position.distance_to(me.world_pos()) < 2.2:
		_use_cooler()
	if not cooler.active:
		_cooler_t -= dt
		if _cooler_t <= 0.0:
			var spots: PackedVector3Array = _info["spots"]
			cooler.show_at(spots[_rng.randi() % spots.size()])
	for bid in bombs.keys():
		var b: Bomb = bombs[bid]
		b.frozen = me.freeze_t > 0.0
		if b.left <= 0.0 and not b.exploded:
			if me.shield:
				_absorb(b)
				continue
			_blow(b)
			return


# --- Extras -----------------------------------------------------------------------------------------

func _extra_kinds() -> Array[int]:
	return [Extra.TURBO, Extra.MAGNET, Extra.SHIELD]


func _extras_step(dt: float) -> void:
	var help := false
	for x in extras:
		if not x.active:
			continue
		if x.kind != Extra.CRATE:
			help = true
		if x.position.distance_to(me.world_pos()) < 2.2 and _can_take(x.kind):
			x.hide_it()
			_take(x.kind)
	if not help and not training:
		_extra_t -= dt
		if _extra_t <= 0.0:
			_extra_t = _rng.randf_range(14.0, 24.0)
			if _extra_bag.is_empty():  # der Schild ist seltener als die anderen
				_extra_bag = [Extra.TURBO, Extra.MAGNET, Extra.TURBO, Extra.SHIELD, Extra.MAGNET]
				for i in range(_extra_bag.size() - 1, 0, -1):
					var j := _rng.randi() % (i + 1)
					var t := _extra_bag[i]
					_extra_bag[i] = _extra_bag[j]
					_extra_bag[j] = t
			show_extra(_extra_bag.pop_back())


func _can_take(kind: int) -> bool:
	return kind != Extra.SHIELD or not me.shield


func spots() -> PackedVector3Array:
	return _info["spots"]


## Liegt dort schon eine Bombe?
func taken(p: Vector3) -> bool:
	return _near_other(p)


## Freier Platz, nicht direkt beim Fahrer und nicht auf einer Bombe.
func _extra_spot() -> Vector3:
	var spots: PackedVector3Array = _info["spots"]
	var best := spots[_rng.randi() % spots.size()]
	for i in 24:
		var s := spots[_rng.randi() % spots.size()]
		var busy := cooler.active and cooler.position.distance_to(s) < 4.0
		for x in extras:
			busy = busy or x.active and x.position.distance_to(s) < 4.0
		if not busy and s.distance_to(me.world_pos()) > 12.0 and not _near_other(s):
			return s
	return best


func show_extra(kind: int, at := Vector3.INF) -> void:
	for x in extras:
		if x.kind == kind:
			x.show_at(_extra_spot() if at == Vector3.INF else at)


func _take(kind: int) -> void:
	match kind:
		Extra.TURBO:
			me.cart.ignite(Extra.TURBO_SEC)
			message.emit(L.t("TURBO: %d Sekunden Vollgas!") % int(Extra.TURBO_SEC), Extra.COLORS[kind])
		Extra.MAGNET:
			me.magnet_t = Extra.MAGNET_SEC
			me.cart.gear.magnet = true
			message.emit(L.t("MAGNET: Bomben in der Nähe fliegen dir zu!"), Extra.COLORS[kind])
		Extra.SHIELD:
			me.shield = true
			me.cart.gear.shield = true
			message.emit(L.t("SCHUTZSCHILD: Die nächste Explosion kann dir nichts anhaben!"), Extra.COLORS[kind])
	extra_taken.emit(kind)
	changed.emit()


## Der Magnet holt die dringendste Bombe in Reichweite, sobald der Wagen leer ist.
func _magnet_step(dt: float) -> void:
	if me.magnet_t > 0.0:
		me.magnet_t -= dt
		if me.magnet_t <= 0.0:
			me.magnet_t = 0.0
			me.cart.gear.magnet = false
	if _pulled != null and (not is_instance_valid(_pulled) or _pulled.exploded or _pulled.carried):
		_pulled = null
	var cp := me.world_pos()
	if _pulled == null:
		if me.magnet_t <= 0.0 or me.carrying != null:
			return
		for b: Bomb in live_bombs():
			if not b.carried and b.lock_t <= 0.0 and b.global_position.distance_to(cp) < Extra.MAGNET_R and (_pulled == null or b.left < _pulled.left):
				_pulled = b
		if _pulled == null:
			return
		_pull_v = 2.0
	if me.carrying != null:
		_pulled = null
		return
	# in flachem Bogen zum Korb, immer schneller
	_pull_v += dt * 38.0
	var goal := me.cart.model.basket_anchor.global_position
	var to := goal - _pulled.global_position
	var flat := Vector2(to.x, to.z).length()
	var step := (_pull_v + me.cart.linear_velocity.length()) * dt
	if flat < maxf(1.1, step):
		var b := _pulled
		_pulled = null
		_pick_up(b)
		return
	var dir := Vector3(to.x, 0.0, to.z) / flat
	_pulled.global_position += dir * step
	var high := goal.y + 0.25 + minf(flat * 0.16, 1.5)
	_pulled.global_position.y = move_toward(_pulled.global_position.y, high, dt * (3.0 + _pull_v))
	_pulled.rotate_y(dt * 5.0)


## Eine Bombe geht hoch, aber der Schild fängt sie ab: dumpfer Knall, nichts passiert, eine neue Bombe kommt.
func _absorb(b: Bomb) -> void:
	var pos := b.global_position
	b.exploded = true
	me.shield = false
	me.streak = 0
	me.cart.gear.shield = false
	me.cart.gear.absorb()
	if me.carrying == b:
		me.carrying = null
	Explosion.spawn(_root, pos + Vector3(0, 0.35, 0), 2.9, false, false)
	bombs.erase(b.id)
	b.queue_free()
	message.emit(L.t("SCHILD WEG! Er hat den Knall geschluckt."), Extra.COLORS[Extra.SHIELD])
	shielded.emit(pos)
	_spawn(_rng.randf_range(0.80, 1.10))
	changed.emit()


func _use_cooler() -> void:
	cooler.hide_it()
	_cooler_t = _rng.randf_range(24.0, 38.0)
	me.freeze_t = FREEZE_SEC
	me.points += 1
	message.emit(L.t("KÜHLSPRAY: alle Zünder eingefroren!"), Color(0.55, 0.88, 1.0))
	timers_frozen.emit(FREEZE_SEC)
	changed.emit()


func _pickup_deliver_step() -> void:
	var cp := me.world_pos()
	if me.carrying == null:
		for b: Bomb in live_bombs():
			if b.carried or b.lock_t > 0.0 or b == _pulled:
				continue
			var d := Vector2(cp.x - b.global_position.x, cp.z - b.global_position.z).length()
			if d < PICKUP_R and absf(cp.y - b.global_position.y) < 1.7:
				_pick_up(b)
				break
	else:
		for st in stations:
			if st.contains(cp):
				if st.number == me.carrying.number:
					_deliver(st)
				break  # eine falsche Station zählt nicht: man fährt oft nur darüber


func _pick_up(b: Bomb) -> void:
	b.reparent(me.cart.model.basket_anchor, false)
	b.position = Vector3.ZERO
	b.rotation = Vector3.ZERO
	# kurzer Hüpfer in den Korb
	b.position.y = 0.55
	b.rotation.x = -0.5
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "position:y", 0.0, 0.30).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "rotation:x", 0.0, 0.22)
	b.set_carried(true)
	me.carrying = b
	message.emit(L.t("%s geladen – ab zu Station %d!") % [Bomb.kind_name(b.kind), b.number], Station.station_color(b.number).lightened(0.25))
	bomb_picked.emit(b)
	changed.emit()


func _deliver(st: Station) -> void:
	var b := me.carrying
	var in_order := most_urgent() == b
	var close := b.left < CLOSE_CALL
	me.carrying = null
	me.streak = me.streak + 1 if in_order else 0
	me.best_streak = maxi(me.best_streak, me.streak)
	var bonus := in_order and me.streak % 3 == 0
	var pts := 1 + (1 if close else 0) + (1 if bonus else 0)
	me.points += pts
	me.delivered += 1
	bombs.erase(b.id)
	_throw_in(b, st)
	if close:
		message.emit(L.t("DAS WAR KNAPP!  +%d") % pts, Color(1.0, 0.62, 0.3))
	elif not in_order:
		message.emit(L.t("Entschärft! Aber eine andere war dringender ..."), Color(1.0, 0.85, 0.45))
	elif bonus:
		message.emit(L.t("Perfekte Reihenfolge x%d:  +%d") % [me.streak, pts], Color(1.0, 0.82, 0.2))
	else:
		message.emit(L.t("Entschärft!  +%d") % pts, Color(0.55, 1.0, 0.65))
	bomb_delivered.emit(st, pts, close, in_order)
	_spawn(_rng.randf_range(0.70, 1.10))
	changed.emit()


## Das Modell fliegt in die Sprengkammer, die Bombe selbst ist weg.
func _throw_in(b: Bomb, st: Station) -> void:
	var m := b.detach_model()
	st.receive(m, m.get_meta("from"))
	b.queue_free()


## Bombe von Hand abstellen (Taste E / B): erlaubt es, erst eine dringendere zu holen.
func request_drop() -> void:
	if carrying != null and state == State.RUNNING:
		on_impact(DROP_BY_HAND)


## Aufprall des Wagens: Ist er zu hart (je nach Wagen 7 bis 13 m/s), fällt die Bombe heraus.
func on_impact(strength: float) -> void:
	if state != State.RUNNING or strength < me.cart.hold or me.carrying == null:
		return
	if me.magnet_t > 0.0 and strength < DROP_BY_HAND:
		return  # der Magnet hält sie fest
	var b := me.carrying
	me.carrying = null
	var f := me.cart.get_forward()
	var yaw := atan2(-f.x, -f.z)
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	var cp := me.world_pos()
	var at := cp + side * 1.5 if strength >= DROP_BY_HAND else cp + back * 1.2 + side * _rng.randf_range(-0.8, 0.8)
	b.reparent(_root, true)
	b.global_position = Vector3(at.x, cp.y + 0.4, at.z)
	b.rotation = Vector3(0.0, _rng.randf() * TAU, 0.0)
	b.set_carried(false)
	b.lock_t = 1.6
	var tw := b.create_tween()
	tw.tween_property(b, "position:y", Maps.floor_at(at.x, cp.y, at.z), 0.38).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if strength < DROP_BY_HAND:
		me.streak = 0
		message.emit(L.t("%s verloren! Sie tickt weiter ...") % Bomb.kind_name(b.kind), Color.html("ff8066"))
	bomb_dropped.emit()
	changed.emit()


# --- Explosion und Ende ----------------------------------------------------------------------------

## Zünder abgelaufen: Dauerton, dann der Knall, kurz darauf das Ergebnis.
func _blow(b: Bomb) -> void:
	_killer = {"kind": b.kind, "number": b.number, "carried": b.carried}
	b.exploded = true
	_end_t = OUTRO_BIG if not Net.in_round else OUTRO
	me.cart.input_locked = true
	_set_state(State.BOOM)
	bomb_exploding.emit(b)
	await get_tree().create_timer(BOOM_DELAY, false).timeout
	if not is_inside_tree() or not is_instance_valid(b):
		return
	var pos := b.global_position
	if me.carrying == b:
		me.carrying = null
	b.visible = false
	Explosion.spawn(_root, pos + Vector3(0, 0.35, 0), 12.7 if not Net.in_round else 5.4)
	bomb_exploded.emit(pos)
	bombs.erase(b.id)
	b.queue_free()
	changed.emit()


func _end_round() -> void:
	board_result = Leaderboard.submit(Maps.current, me.player_name, me.delivered, me.points, run_time)
	new_record = bool(board_result["improved"])
	last_result = {
		"delivered": me.delivered, "points": me.points, "best_streak": me.best_streak, "time": run_time, "killer": _killer,
		"record": new_record, "board": board_result, "player_name": me.player_name,
	}
	_set_state(State.ENDED)
	round_over.emit(last_result)


# --- Bomben ----------------------------------------------------------------------------------------

## Wert 0..n-1, den die liegenden Bomben gerade am seltensten haben (also möglichst drei verschiedene).
func _rare(n: int, field: String, first: int) -> int:
	var counts: Array[int] = []
	counts.resize(n)
	counts.fill(0)
	for b: Bomb in live_bombs():
		counts[int(b.get(field)) - first] += 1
	var low: int = counts.min()
	var options: Array[int] = []
	for i in n:
		if counts[i] == low:
			options.append(i + first)
	return options[_rng.randi() % options.size()]


func _spawn(factor: float) -> void:
	var spots: PackedVector3Array = _info["spots"]
	var cp := me.world_pos()
	var good: Array[int] = []
	var okay: Array[int] = []
	for i in spots.size():
		var s := spots[i]
		var d := Vector2(cp.x - s.x, cp.z - s.z).length()
		if d < 8.0 or _near_other(s):
			continue
		okay.append(i)
		if d >= 16.0 and d <= 75.0:
			good.append(i)
	var pool := good if not good.is_empty() else okay
	var spot := spots[pool[_rng.randi() % pool.size()]] if not pool.is_empty() else spots[_rng.randi() % spots.size()]
	var num := _rare(8, "number", 1)
	var sp := stations[num - 1].global_position
	# fair bleiben: der Weg zur Bombe und weiter zur Station muss in jedem Fall zu schaffen sein
	var way := Vector2(cp.x - spot.x, cp.z - spot.z).length() + Vector2(sp.x - spot.x, sp.z - spot.z).length()
	var secs := maxf(fuse_for(me.delivered) * factor, way * Maps.detour() / 8.0 + 8.0)
	if test_fuse > 0.0:
		secs = test_fuse * factor
	var b := Bomb.new()
	_root.add_child(b)
	b.id = _next_id
	_next_id += 1
	b.setup(num, _rare(Bomb.COUNT, "kind", 0), secs)
	b.running = state == State.RUNNING
	b.position = spot
	b.rotation.y = _rng.randf() * TAU
	bombs[b.id] = b


func _near_other(pos: Vector3) -> bool:
	for bid in bombs:
		var b: Bomb = bombs[bid]
		if not b.carried and Vector2(b.position.x - pos.x, b.position.z - pos.z).length() < 9.0:
			return true
	return false


# --- Ziele (Pfeil, Kompass, Autopilot) ------------------------------------------------------------------

## Ziel für Pfeil und Kompass: nur die Station. Welche Bombe zuerst dran ist, muss der Spieler selbst sehen.
func get_target() -> Dictionary:
	if carrying == null or not is_instance_valid(carrying):
		return {}
	var st := stations[carrying.number - 1]
	return {"pos": st.global_position, "color": st.color, "kind": "station", "number": st.number}


## Ziel für den Autopiloten der Tests: mit Bombe zur Station, sonst die dringendste Bombe.
func auto_target() -> Dictionary:
	if me.carrying != null:
		return get_target()
	var best: Bomb = null
	for b: Bomb in live_bombs():
		if not b.carried and b.lock_t <= 0.0 and (best == null or b.left < best.left):
			best = b
	return {"pos": best.global_position, "kind": "bomb", "number": best.number} if best != null else {}
