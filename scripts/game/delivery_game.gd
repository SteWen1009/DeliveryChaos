class_name DeliveryGame
extends Node
## Spielregeln "Bombenkurier" für Einzelspieler, Miteinander (Koop) und Gegeneinander (Versus).
##
## Auf dem Hof liegen immer scharfe Bomben (3 pro Spieler; im Koop ein gemeinsamer Vorrat). Jede hat einen eigenen Zünder
## und eine Zielstation. Es gibt keine Rundenzeit: Gezählt wird, wie viele Bomben man abliefert, bis die erste hochgeht.
## Jede neue Bombe hat eine kürzere Zündzeit (fuse_for), man muss also immer die zuerst holen, die als nächste platzt.
##
## Host (auch im Einzelspieler): rechnet alle Regeln – Aufheben, Liefern, Zünder, Explosion, Punkte – für alle Teilnehmer
## (Menschen online + Bots) und schickt Snapshots. Mitspieler fahren lokal und spiegeln nur die Snapshots des Hosts.
## Koop: jede Explosion beendet die Runde. Versus: wer eine eigene Bombe hochgehen lässt, ist raus; der letzte gewinnt.

signal state_changed(new_state: int)
signal message(text: String, color: Color)
signal changed
signal bomb_picked(b: Bomb)
signal bomb_delivered(station: Station, pts: int, close: bool, in_order: bool)
signal bomb_dropped
signal bomb_exploding(b: Bomb, ends_run: bool)  ## Zünder abgelaufen; der Knall folgt nach BOOM_DELAY
signal bomb_exploded(pos: Vector3, ends_run: bool)
signal timers_frozen(sec: float)
signal countdown(n: int)
signal round_over(result: Dictionary)

enum State { INTRO, COUNTDOWN, RUNNING, BOOM, ENDED }
enum Ev { MSG, PICK, DELIVER, DROP, FREEZE }

const MODE_SOLO := -1
const DROP_IMPACT := 9.0
const PICKUP_R := 1.9
const BOMBS := 3  ## so viele Bomben liegen gleichzeitig für jeden bereit
const SNAP_HZ := 20.0
const BOOM_DELAY := 0.5
const OUTRO := 4.6  ## Sekunden vom Ablaufen des Zünders bis zum Ergebnis
const CLOSE_CALL := 5.0
const FREEZE_SEC := 6.0
const DROP_BY_HAND := 999.0
## Schwierigkeit: Zündzeit am Anfang, kürzeste Zündzeit, Faktor pro Lieferung
const LEVELS: Array = [["Leicht", 120.0, 36.0, 0.960], ["Normal", 95.0, 26.0, 0.945], ["Schwer", 68.0, 23.0, 0.925], ["Wahnsinn", 52.0, 20.0, 0.905]]

var mode: int = MODE_SOLO
var is_host: bool = true
var online: bool = false
var state: int = State.INTRO
var level: int = 1
var run_time: float = 0.0
var players: Dictionary = {}  # id -> PlayerState
var order: Array[int] = []
var local_id: int = 0
var bombs: Dictionary = {}  # id -> Bomb
var stations: Array[Station] = []
var cooler: Cooler
var new_record: bool = false
var board_result: Dictionary = {}  ## Ergebnis der Bestenliste (nur Einzelspieler)
var last_result: Dictionary = {}
var test_fuse: float = 0.0  ## nur Tests: feste Zündzeit

# Werte des lokalen Spielers (für HUD und Ton)
var delivered: int:
	get: return players[local_id].delivered
var points: int:
	get: return players[local_id].points
var streak: int:
	get: return players[local_id].streak
var best_streak: int:
	get: return players[local_id].best_streak
var carrying: Bomb:
	get: return players[local_id].carrying
var color: Color:
	get: return players[local_id].color()

var _info: Dictionary = {}
var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _cd: float = 3.0
var _last_cd: int = 4
var _next_id: int = 1
var _snap_t: float = 0.0
var _snap_seq: int = 0
var _cart_t: float = 0.0
var _result_repeats: int = 0
var _result_t: float = 0.0
var _last_snap_seq: int = -1
var _end_t: float = -1.0
var _cooler_t: float = 25.0
var _killer: Dictionary = {}


func setup(info: Dictionary, bomb_root: Node3D, cfg: Dictionary, carts: Dictionary) -> void:
	_info = info
	_root = bomb_root
	stations.assign(info["stations"])
	_rng.seed = int(cfg.get("seed", 1)) + 17
	mode = int(cfg.get("mode", MODE_SOLO))
	level = clampi(int(cfg.get("level", 1)), 0, LEVELS.size() - 1)
	test_fuse = float(cfg.get("test_fuse", 0.0))
	online = Net.is_online() and mode != MODE_SOLO
	is_host = (not online) or Net.role == Net.Role.HOST
	local_id = Net.my_id if online else 0
	Explosion.prepare()
	cooler = Cooler.new()
	_root.add_child(cooler)
	for pd in cfg["players"]:
		var p := PlayerState.new()
		p.id = int(pd["id"])
		p.player_name = str(pd["name"])
		p.color_idx = int(pd["color"])
		p.is_bot = bool(pd["bot"])
		p.is_local = p.id == local_id
		p.cart = carts.get(p.id)
		players[p.id] = p
		order.append(p.id)
	for id in players:
		var p: PlayerState = players[id]
		if p.cart is Cart:
			var cid: int = id
			(p.cart as Cart).impact.connect(func(s: float) -> void: _on_cart_impact(cid, s))
	if online:
		if is_host:
			Net.cart_received.connect(_on_net_cart)
			Net.impact_received.connect(on_impact)
			Net.client_left.connect(_on_client_left)
		else:
			Net.snapshot_received.connect(_apply_snapshot)
			Net.event_received.connect(_on_net_event)
			Net.result_received.connect(_on_net_result)
			Net.left.connect(func(_r: String) -> void: pass)


func local() -> PlayerState:
	return players[local_id]


func is_coop() -> bool:
	return mode == Net.Mode.COOP


func team_points() -> int:
	var t := 0
	for id in players:
		t += (players[id] as PlayerState).points
	return t


func team_delivered() -> int:
	var t := 0
	for id in players:
		t += (players[id] as PlayerState).delivered
	return t


## Rangliste. Versus: wer noch lebt vor den Ausgeschiedenen, spät vor früh ausgeschieden; dann Punkte.
func ranking() -> Array:
	var list: Array = []
	for id in players:
		list.append(players[id])
	list.sort_custom(func(a: PlayerState, b: PlayerState) -> bool:
		if mode == Net.Mode.VERSUS and a.out_t != b.out_t:
			return a.out_t > b.out_t
		if a.points != b.points:
			return a.points > b.points
		return order.find(a.id) < order.find(b.id))
	return list


## Bomben, die dieser Spieler abliefern muss (Koop: alle).
func bombs_of(p: PlayerState) -> Array:
	var out: Array = []
	for bid in bombs:
		var b: Bomb = bombs[bid]
		if (is_coop() or b.owner_id == p.id) and not b.exploded:
			out.append(b)
	return out


## Die eigene Bombe, die als nächste hochgeht.
func most_urgent(p: PlayerState) -> Bomb:
	var best: Bomb = null
	for b: Bomb in bombs_of(p):
		if best == null or b.left < best.left:
			best = b
	return best


## Zündzeit der n-ten Bombe: fällt mit jeder Lieferung Richtung Minimum.
func fuse_for(n: int) -> float:
	var l: Array = LEVELS[level]
	return float(l[2]) + (float(l[1]) - float(l[2])) * pow(float(l[3]), n)


func progress(p: PlayerState) -> int:
	return int(ceil(float(team_delivered()) / maxf(1.0, players.size()))) if is_coop() else p.delivered


# --- Rundenstart (Host) -------------------------------------------------------------------------

func start_round() -> void:
	if not is_host:
		return
	for bid in bombs:
		if is_instance_valid(bombs[bid]):
			(bombs[bid] as Bomb).queue_free()
	bombs.clear()
	for id in players:
		var p: PlayerState = players[id]
		p.carrying = null
		p.delivered = 0
		p.points = 0
		p.streak = 0
		p.best_streak = 0
		p.out = false
		p.out_t = 999999.0
		p.freeze_t = 0.0
		_lock_cart(p, true)
	run_time = 0.0
	new_record = false
	_cd = 3.0
	_last_cd = 4
	_end_t = -1.0
	_killer = {}
	cooler.hide_it()
	_cooler_t = 25.0
	# Startbomben: deutlich verschiedene Restzeiten, damit die Reihenfolge von Anfang an zählt
	if is_coop():
		var n := BOMBS + players.size() - 1
		for i in n:
			_spawn_for(local(), lerpf(0.62, 1.05, float(i) / maxf(1.0, n - 1)))
	else:
		for id in players:
			var p2: PlayerState = players[id]
			if not p2.away:
				for f: float in [0.62, 0.84, 1.06]:
					_spawn_for(p2, f)
	_set_state(State.COUNTDOWN)
	changed.emit()


func _lock_cart(p: PlayerState, locked: bool) -> void:
	if p.cart is Cart:
		(p.cart as Cart).input_locked = locked


func _set_state(s: int) -> void:
	state = s
	for bid in bombs:
		(bombs[bid] as Bomb).running = s == State.RUNNING
	state_changed.emit(s)


# --- Takt ---------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_mark_station()
	if online and not is_host:
		_client_tick(dt)
		return
	match state:
		State.COUNTDOWN:
			_cd -= dt
			var n := ceili(_cd)
			if n != _last_cd and n >= 1:
				_last_cd = n
				countdown.emit(n)
			if _cd <= 0.0:
				for id in players:
					_lock_cart(players[id], false)
				_set_state(State.RUNNING)
				countdown.emit(0)
		State.RUNNING:
			_update_running(dt)
		State.BOOM:
			_end_t -= dt
			if _end_t <= 0.0:
				_end_round()
	if online:
		_snap_t += dt
		if _snap_t >= 1.0 / SNAP_HZ:
			_snap_t = 0.0
			Net.broadcast_snapshot(_make_snapshot())
		if _result_repeats > 0:
			_result_t += dt
			if _result_t >= 0.5:
				_result_t = 0.0
				_result_repeats -= 1
				Net.broadcast_result(last_result)


## An der Zielstation des lokalen Spielers blinkt die Rundumleuchte.
func _mark_station() -> void:
	var want := carrying.number if carrying != null and is_instance_valid(carrying) else -1
	for st in stations:
		st.active = st.number == want


func _update_running(dt: float) -> void:
	run_time += dt
	for id in players:
		var p: PlayerState = players[id]
		if p.away or p.out:
			continue
		p.freeze_t = maxf(p.freeze_t - dt, 0.0)
		_pickup_deliver_step(p)
		if cooler.active and cooler.position.distance_to(p.world_pos()) < 2.2:
			_use_cooler(p)
	if not cooler.active:
		_cooler_t -= dt
		if _cooler_t <= 0.0:
			var spots: PackedVector3Array = _info["spots"]
			cooler.show_at(spots[_rng.randi() % spots.size()])
	for bid in bombs.keys():
		if not bombs.has(bid):
			continue  # gehörte jemandem, der gerade ausgeschieden ist
		var b: Bomb = bombs[bid]
		var own: PlayerState = players.get(b.owner_id)
		b.frozen = own != null and own.freeze_t > 0.0
		if b.left <= 0.0 and not b.exploded:
			_blow(b)
			if state != State.RUNNING:
				return


func _use_cooler(p: PlayerState) -> void:
	cooler.hide_it()
	_cooler_t = _rng.randf_range(24.0, 38.0)
	for id in players:
		var q: PlayerState = players[id]
		if q == p or is_coop():
			q.freeze_t = FREEZE_SEC
			_notify(q, Ev.FREEZE, FREEZE_SEC)
	p.points += 1


func _pickup_deliver_step(p: PlayerState) -> void:
	var cp := p.world_pos()
	if p.carrying == null:
		for b: Bomb in bombs_of(p):
			if b.carried or b.lock_t > 0.0:
				continue
			var d := Vector2(cp.x - b.global_position.x, cp.z - b.global_position.z).length()
			if d < PICKUP_R and absf(cp.y - b.global_position.y) < 1.7:
				_pick_up(p, b)
				break
	else:
		for st in stations:
			if st.contains(cp):
				if st.number == p.carrying.number:
					_deliver(p, st)
				break  # eine falsche Station zählt nicht: man fährt oft nur darüber


func _attach(b: Bomb, p: PlayerState) -> void:
	var anchor: Node3D = null
	if p.cart is Cart:
		anchor = (p.cart as Cart).model.basket_anchor
	elif p.cart is RemoteCart:
		anchor = (p.cart as RemoteCart).model.basket_anchor
	if anchor != null:
		b.reparent(anchor, false)
		b.position = Vector3.ZERO
		b.rotation = Vector3.ZERO
		# kurzer Hüpfer in den Korb
		b.position.y = 0.55
		b.rotation.x = -0.5
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "position:y", 0.0, 0.30).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "rotation:x", 0.0, 0.22)
	b.set_carried(true)
	p.carrying = b


func _pick_up(p: PlayerState, b: Bomb) -> void:
	_attach(b, p)
	_notify(p, Ev.PICK, b.number, b.kind)
	changed.emit()


func _deliver(p: PlayerState, st: Station) -> void:
	var b := p.carrying
	var urgent := most_urgent(p)
	var in_order := urgent == b
	var close := b.left < CLOSE_CALL
	p.carrying = null
	p.streak = p.streak + 1 if in_order else 0
	p.best_streak = maxi(p.best_streak, p.streak)
	var pts := 1 + (1 if close else 0) + (1 if in_order and p.streak % 3 == 0 else 0)
	p.points += pts
	p.delivered += 1
	bombs.erase(b.id)
	_throw_in(b, st)
	_notify(p, Ev.DELIVER, pts, (1 if close else 0) | (2 if in_order else 0), b.kind, st.number)
	_spawn_for(p, _rng.randf_range(0.70, 1.10))
	changed.emit()


## Das Modell fliegt in die Sprengkammer, die Bombe selbst ist weg.
func _throw_in(b: Bomb, st: Station) -> void:
	var m := b.detach_model()
	st.receive(m, m.get_meta("from"))
	b.queue_free()


func _on_cart_impact(id: int, strength: float) -> void:
	if online and not is_host:
		Net.send_impact(strength)
		return
	on_impact(id, strength)


## Bombe von Hand abstellen (Taste E / B): erlaubt es, erst eine dringendere zu holen.
func request_drop() -> void:
	if carrying == null or state != State.RUNNING:
		return
	_on_cart_impact(local_id, DROP_BY_HAND)


## Aufprall eines Wagens: ab 9 m/s fällt die Bombe heraus (Host entscheidet).
func on_impact(id: int, strength: float) -> void:
	if state != State.RUNNING or strength < DROP_IMPACT or not players.has(id):
		return
	var p: PlayerState = players[id]
	var b := p.carrying
	if b == null:
		return
	p.carrying = null
	var yaw := float(cart_fields(p.cart)[3])
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	var cp := p.world_pos()
	var at := cp + side * 1.5 if strength >= DROP_BY_HAND else cp + back * 1.2 + side * _rng.randf_range(-0.8, 0.8)
	b.reparent(_root, true)
	b.global_position = Vector3(at.x, cp.y + 0.4, at.z)
	b.rotation = Vector3(0.0, _rng.randf() * TAU, 0.0)
	b.set_carried(false)
	b.lock_t = 1.6
	var tw := b.create_tween()
	tw.tween_property(b, "position:y", Yard.height_at(at.x, at.z), 0.38).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if strength < DROP_BY_HAND:
		p.streak = 0
		_notify(p, Ev.MSG, "%s verloren! Sie tickt weiter ..." % Bomb.kind_name(b.kind), "ff8066")
	_notify(p, Ev.DROP)
	changed.emit()


func _on_client_left(id: int) -> void:
	if not players.has(id):
		return
	var p: PlayerState = players[id]
	p.away = true
	p.out = true
	p.out_t = minf(p.out_t, run_time)
	if p.carrying != null:
		bombs.erase(p.carrying.id)
		p.carrying.queue_free()
		p.carrying = null
	if not is_coop():
		_remove_bombs(p)
	changed.emit()
	if mode == Net.Mode.VERSUS and state == State.RUNNING and _alive() <= 1:
		_finish()


func _remove_bombs(p: PlayerState) -> void:
	for bid in bombs.keys():
		var b: Bomb = bombs[bid]
		if b.owner_id == p.id and not b.exploded:
			b.queue_free()
			bombs.erase(bid)


func _alive() -> int:
	var n := 0
	for id in players:
		if not (players[id] as PlayerState).out:
			n += 1
	return n


func _on_net_cart(a: Array) -> void:
	var id := int(a[1])
	var p: PlayerState = players.get(id)
	if p != null and p.cart is RemoteCart:
		(p.cart as RemoteCart).apply_state(a, 2)


# --- Explosion --------------------------------------------------------------------------------------

func _blow(b: Bomb) -> void:
	var own: PlayerState = players.get(b.owner_id)
	_killer = {"kind": b.kind, "number": b.number, "carried": b.carried, "owner": b.owner_id}
	if mode == Net.Mode.VERSUS and own != null:
		own.out = true
		own.out_t = run_time
		_lock_cart(own, true)
		for id in players:
			_notify(players[id], Ev.MSG, "%s ist in die Luft geflogen!" % own.player_name, "ff8066")
		_boom_fx(b, own.is_local or _alive() <= 1)
		_remove_bombs(own)
		if _alive() <= 1:
			_finish()
		return
	_boom_fx(b, true)
	_finish()


func _finish() -> void:
	_end_t = OUTRO
	for id in players:
		_lock_cart(players[id], true)
	_set_state(State.BOOM)


## Zünder abgelaufen: Dauerton, dann der Knall. Läuft auf jedem Rechner für sich.
func _boom_fx(b: Bomb, ends_run: bool) -> void:
	b.exploded = true
	bomb_exploding.emit(b, ends_run)
	get_tree().create_timer(BOOM_DELAY, false).timeout.connect(func() -> void:
		if not is_instance_valid(b):
			return
		var pos := b.global_position
		var carrier: PlayerState = null
		for id in players:
			if (players[id] as PlayerState).carrying == b:
				carrier = players[id]
				carrier.carrying = null
		b.visible = false
		Explosion.spawn(_root, pos + Vector3(0, 0.35, 0))
		bomb_exploded.emit(pos, ends_run)
		bombs.erase(b.id)
		b.queue_free()
		changed.emit())


# --- Ende -----------------------------------------------------------------------------------------

func _end_round() -> void:
	var me := local()
	board_result = {}
	new_record = false
	if mode == MODE_SOLO:
		board_result = Leaderboard.submit(me.player_name, me.delivered, me.points, run_time)
		new_record = bool(board_result["improved"])
	last_result = _build_result()
	_set_state(State.ENDED)
	round_over.emit(last_result)
	if online:
		Net.broadcast_snapshot(_make_snapshot())
		Net.broadcast_result(last_result)
		_result_repeats = 4
		_result_t = 0.0


func _build_result() -> Dictionary:
	var rank: Array = []
	for p in ranking():
		rank.append({"id": p.id, "name": p.player_name, "color": p.color_idx, "points": p.points,
			"delivered": p.delivered, "best_streak": p.best_streak, "bot": p.is_bot, "time": minf(p.out_t, run_time)})
	var winner := -1
	if mode == Net.Mode.VERSUS and rank.size() > 0:
		winner = int(rank[0]["id"])
	var me := local()
	return {
		"delivered": me.delivered, "points": me.points, "best_streak": me.best_streak, "time": run_time,
		"mode": mode, "ranking": rank, "team_points": team_points(), "team_delivered": team_delivered(), "killer": _killer,
		"winner": winner, "draw": false, "record": new_record, "board": board_result, "player_name": me.player_name,
	}


# --- Bomben ----------------------------------------------------------------------------------------

## Wert 0..n-1, den die liegenden Bomben des Spielers gerade am seltensten haben (also möglichst drei verschiedene).
func _rare(p: PlayerState, n: int, field: String, first: int) -> int:
	var counts: Array[int] = []
	counts.resize(n)
	counts.fill(0)
	for b: Bomb in bombs_of(p):
		counts[int(b.get(field)) - first] += 1
	var low: int = counts.min()
	var options: Array[int] = []
	for i in n:
		if counts[i] == low:
			options.append(i + first)
	return options[_rng.randi() % options.size()]


func _spawn_for(p: PlayerState, factor: float) -> void:
	var spots: PackedVector3Array = _info["spots"]
	var cp := p.world_pos()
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
	var num := _rare(p, 8, "number", 1)
	var sp: Array = Yard.STATIONS[num - 1]
	# fair bleiben: der Weg zur Bombe und weiter zur Station muss in jedem Fall zu schaffen sein
	var way := Vector2(cp.x - spot.x, cp.z - spot.z).length() + Vector2(float(sp[0]) - spot.x, float(sp[1]) - spot.z).length()
	var secs := maxf(fuse_for(progress(p)) * factor, way / 8.0 + 8.0)
	if test_fuse > 0.0:
		secs = test_fuse * factor
	var b := _add_bomb(_next_id, p.id, num, _rare(p, Bomb.COUNT, "kind", 0), secs)
	_next_id += 1
	b.position = spot
	b.rotation.y = _rng.randf() * TAU


func _add_bomb(bid: int, owner: int, num: int, kind: int, secs: float) -> Bomb:
	var b := Bomb.new()
	_root.add_child(b)
	b.id = bid
	b.owner_id = owner
	b.setup(num, kind, secs, is_coop() or owner == local_id)
	b.running = state == State.RUNNING
	bombs[bid] = b
	return b


func _near_other(pos: Vector3) -> bool:
	for bid in bombs:
		var b: Bomb = bombs[bid]
		if not b.carried and Vector2(b.position.x - pos.x, b.position.z - pos.z).length() < 9.0:
			return true
	return false


# --- Ziele (Pfeil, Kompass, Bots) ------------------------------------------------------------------

func _station_target(p: PlayerState) -> Dictionary:
	for st in stations:
		if st.number == p.carrying.number:
			return {"pos": st.global_position, "color": st.color, "kind": "station", "number": st.number}
	return {}


## Ziel für Computergegner: mit Bombe zur Station, sonst die dringendste Bombe (Koop: die noch niemand holt).
func target_for(p: PlayerState) -> Dictionary:
	if p.out:
		return {}
	if p.carrying != null:
		return _station_target(p)
	var best: Bomb = null
	for b: Bomb in bombs_of(p):
		if b.carried or b.lock_t > 0.0:
			continue
		var taken := false
		if is_coop():
			for id in players:
				var q: PlayerState = players[id]
				if q != p and q.is_bot and q.carrying == null and q.claim == b.id:
					taken = true
		if not taken and (best == null or b.left < best.left):
			best = b
	p.claim = best.id if best != null else -1
	if best != null:
		return {"pos": best.global_position, "color": p.color(), "kind": "bomb", "number": best.number}
	return {}


## Ziel für Pfeil und Kompass des Spielers: nur die Station. Welche Bombe zuerst dran ist, muss er selbst sehen.
func get_target() -> Dictionary:
	return _station_target(local()) if carrying != null and is_instance_valid(carrying) else {}


# --- Meldungen an Spieler --------------------------------------------------------------------------------

func _notify(p: PlayerState, kind: int, a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
	if p.is_bot:
		return
	if p.is_local:
		_apply_event(kind, a, b, c, d)
	elif online:
		Net.send_event(p.id, [Net.Msg.EVENT, kind, a, b, c, d])


func _apply_event(kind: int, a: Variant, b: Variant, c: Variant, d: Variant) -> void:
	match kind:
		Ev.MSG:
			message.emit(str(a), Color.html(str(b)))
		Ev.PICK:
			var n := int(a)
			message.emit("%s geladen – ab zu Station %d!" % [Bomb.kind_name(int(b)), n], Station.station_color(n).lightened(0.25))
			bomb_picked.emit(local().carrying)
		Ev.DELIVER:
			var pts := int(a)
			var close := (int(b) & 1) != 0
			var in_order := (int(b) & 2) != 0
			if close:
				message.emit("DAS WAR KNAPP!  +%d" % pts, Color(1.0, 0.62, 0.3))
			elif not in_order:
				message.emit("Entschärft! Aber eine andere war dringender ...", Color(1.0, 0.85, 0.45))
			elif local().streak >= 3 and local().streak % 3 == 0:
				message.emit("Perfekte Reihenfolge x%d:  +%d" % [local().streak, pts], Color(1.0, 0.82, 0.2))
			else:
				message.emit("Entschärft!  +%d" % pts, Color(0.55, 1.0, 0.65))
			var st: Station = null
			for s in stations:
				if s.number == int(d):
					st = s
			bomb_delivered.emit(st, pts, close, in_order)
		Ev.DROP:
			bomb_dropped.emit()
		Ev.FREEZE:
			message.emit("KÜHLSPRAY: alle Zünder eingefroren!", Color(0.55, 0.88, 1.0))
			timers_frozen.emit(float(a))
	changed.emit()


func _on_net_event(a: Array) -> void:
	if a.size() >= 6:
		_apply_event(int(a[1]), a[2], a[3], a[4], a[5])


# --- Netzwerk: Snapshots (Host) ------------------------------------------------------------------------------

static func cart_fields(c: Node3D) -> Array:
	## [x, y, z, yaw, vx, vy, vz, steer, lean, grounded]
	if c is Cart:
		var ct := c as Cart
		var f := ct.get_forward()
		return [ct.global_position.x, ct.global_position.y, ct.global_position.z, atan2(-f.x, -f.z),
			ct.linear_velocity.x, ct.linear_velocity.y, ct.linear_velocity.z, ct.steer_smooth, ct.lean,
			1 if ct.grounded_count >= 2 else 0]
	if c is RemoteCart:
		return (c as RemoteCart).state_fields()
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1]


func _make_snapshot() -> Array:
	_snap_seq += 1
	var carts: Array = []
	var scores: Array = []
	for id in players:
		var p: PlayerState = players[id]
		carts.append([id] + cart_fields(p.cart))
		scores.append([id, p.delivered, p.points, p.streak, (1 if p.away else 0) | (2 if p.out else 0), p.out_t, p.freeze_t])
	var list: Variant = null
	if _snap_seq % 4 == 0 or state != State.RUNNING:
		var arr: Array = []
		for bid in bombs:
			var b: Bomb = bombs[bid]
			var flags := (2 if b.carried else 0) | (8 if b.exploded else 0)
			var carrier := -1
			if b.carried:
				for id in players:
					if (players[id] as PlayerState).carrying == b:
						carrier = id
			var gp := b.global_position if not b.carried else Vector3.ZERO
			arr.append([b.id, b.owner_id, b.number, flags, carrier, gp.x, gp.z, b.lock_t, b.kind, b.left, b.fuse])
		list = [arr, 1 if cooler.active else 0, cooler.position.x, cooler.position.z]
	return [Net.Msg.SNAP, _snap_seq, state, run_time, maxf(_cd, 0.0), carts, scores, list]


# --- Netzwerk: Mitspieler ---------------------------------------------------------------------------------------

func _client_tick(dt: float) -> void:
	_cart_t += dt
	var me := local()
	if state == State.RUNNING:
		run_time += dt
	for bid in bombs:
		var b: Bomb = bombs[bid]
		var own: PlayerState = players.get(b.owner_id)
		b.frozen = own != null and own.freeze_t > 0.0
	if me.cart is Cart:
		var cart := me.cart as Cart
		cart.input_locked = state != State.RUNNING or me.out
		if _cart_t >= 1.0 / 20.0:
			_cart_t = 0.0
			Net.send_cart_state([Net.Msg.CART, local_id] + cart_fields(cart))


func _apply_snapshot(a: Array) -> void:
	if a.size() < 8:
		return
	var seq := int(a[1])
	if seq <= _last_snap_seq and seq > _last_snap_seq - 1000:
		return
	_last_snap_seq = seq
	var st := int(a[2])
	run_time = float(a[3])
	var cdv := float(a[4])
	if st != state:
		if st == State.COUNTDOWN:
			_last_cd = 4
		_set_state(st)
		if st == State.RUNNING:
			countdown.emit(0)
	if st == State.COUNTDOWN:
		var n := ceili(cdv)
		if n != _last_cd and n >= 1:
			_last_cd = n
			countdown.emit(n)
	var dirty := false
	for c in a[5]:
		var id := int(c[0])
		if id == local_id:
			continue
		var p: PlayerState = players.get(id)
		if p != null and p.cart is RemoteCart:
			(p.cart as RemoteCart).apply_state(c, 1)
	for sc in a[6]:
		var p2: PlayerState = players.get(int(sc[0]))
		if p2 == null:
			continue
		if p2.delivered != int(sc[1]) or p2.points != int(sc[2]) or p2.streak != int(sc[3]):
			dirty = true
		p2.delivered = int(sc[1])
		p2.points = int(sc[2])
		p2.streak = int(sc[3])
		p2.best_streak = maxi(p2.best_streak, p2.streak)
		p2.away = (int(sc[4]) & 1) != 0
		p2.out = (int(sc[4]) & 2) != 0
		p2.out_t = float(sc[5])
		p2.freeze_t = float(sc[6])
	if a[7] != null:
		_sync_bombs(a[7][0])
		if int(a[7][1]) == 1:
			var cx := float(a[7][2])
			var cz := float(a[7][3])
			cooler.show_at(Vector3(cx, Yard.height_at(cx, cz), cz))
		else:
			cooler.hide_it()
		dirty = true
	if dirty:
		changed.emit()


func _sync_bombs(list: Array) -> void:
	var seen := {}
	var was: Dictionary = {}  # Bombe -> Träger vor diesem Snapshot
	for id in players:
		var q: PlayerState = players[id]
		if q.carrying != null and is_instance_valid(q.carrying):
			was[q.carrying] = q
			if not q.carrying.exploded:
				q.carrying = null
	for e in list:
		var bid := int(e[0])
		seen[bid] = true
		var b: Bomb = bombs.get(bid)
		var flags := int(e[3])
		if b == null:
			if (flags & 8) != 0:
				continue
			b = _add_bomb(bid, int(e[1]), int(e[2]), int(e[8]), float(e[10]))
			b.rotation.y = float(bid) * 1.7
		if b.exploded:
			continue
		b.lock_t = float(e[7])
		b.left = float(e[9])
		var carrier := int(e[4])
		if (flags & 2) != 0 and players.has(carrier):
			var cp: PlayerState = players[carrier]
			if not b.carried or was.get(b) != cp:
				_attach(b, cp)
			cp.carrying = b
		else:
			if b.carried:
				b.reparent(_root, true)
				b.rotation = Vector3(0, b.rotation.y, 0)
				b.set_carried(false)
			b.global_position = Vector3(float(e[5]), Yard.height_at(float(e[5]), float(e[6])), float(e[6]))
		if (flags & 8) != 0:
			_boom_fx(b, mode != Net.Mode.VERSUS or b.owner_id == local_id or state == State.BOOM)
	for bid in bombs.keys():
		if seen.has(bid):
			continue
		var b2: Bomb = bombs[bid]
		bombs.erase(bid)
		if not is_instance_valid(b2) or b2.exploded:
			continue  # verschwindet mit der Explosion
		var by: PlayerState = was.get(b2)
		var target: Station = null
		if by != null:
			for s in stations:
				if s.number == b2.number and s.contains(by.world_pos()):
					target = s
		if target != null:
			_throw_in(b2, target)
		else:
			b2.queue_free()


func _on_net_result(result: Dictionary) -> void:
	if state == State.ENDED and not last_result.is_empty():
		return
	last_result = result
	_set_state(State.ENDED)
	round_over.emit(result)
