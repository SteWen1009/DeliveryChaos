class_name DeliveryGame
extends Node
## Spielregeln "Lieferrausch" für Einzelspieler, Miteinander (Koop) und Gegeneinander (Versus).
##
## Host (auch im Einzelspieler): rechnet alle Regeln – Aufheben, Liefern, Punkte, Serie, Zeit,
## Verlust der Lieferung – für alle Teilnehmer (Menschen online + Bots) und schickt Snapshots.
## Mitspieler: fahren lokal, spiegeln nur die Snapshots des Hosts (Lieferungen, Punkte, Zeit, andere Wagen).
##
## Jeder hat genau 3 eigene Lebensmittel zur Auswahl (Strahl und schwebende Zahl nur für den Besitzer). Die Lebensmittel
## verderben mit der Zeit (Milch sauer, Pizza kalt, Banane braun ...), zählen aber immer einen Punkt. Koop: Teamwertung.

signal state_changed(new_state: int)
signal message(text: String, color: Color)
signal changed
signal parcel_picked(p: Parcel)
signal parcel_delivered(station: Station, spoiled: bool, pts: int, bonus: bool)
signal parcel_dropped
signal wrong_station(want: int)
signal countdown(n: int)
signal round_over(result: Dictionary)

enum State { INTRO, COUNTDOWN, RUNNING, ENDED }
enum Ev { MSG, PICK, DELIVER, WRONG, DROP }

const MODE_SOLO := -1
const ROUND_TIME := 120.0
const DROP_IMPACT := 8.0
const PICKUP_R := 1.8
const FOODS_PER_PLAYER := 3  ## so viele Lebensmittel liegen gleichzeitig zur Auswahl bereit
const SNAP_HZ := 20.0

var mode: int = MODE_SOLO
var is_host: bool = true
var online: bool = false
var state: int = State.INTRO
var time_left: float = ROUND_TIME
var round_sec: float = ROUND_TIME
var players: Dictionary = {}  # id -> PlayerState
var order: Array[int] = []
var local_id: int = 0
var parcels: Dictionary = {}  # id -> Parcel
var stations: Array[Station] = []
var new_record: bool = false
var board_result: Dictionary = {}  ## Ergebnis der Bestenliste (nur Einzelspieler)
var last_result: Dictionary = {}

# Werte des lokalen Spielers (für HUD und Ton)
var delivered: int:
	get: return players[local_id].delivered
var points: int:
	get: return players[local_id].points
var streak: int:
	get: return players[local_id].streak
var best_streak: int:
	get: return players[local_id].best_streak
var carrying: Parcel:
	get: return players[local_id].carrying
var color: Color:
	get: return players[local_id].color()

var _info: Dictionary = {}
var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _cd: float = 3.0
var _last_cd: int = 4
var _next_pid: int = 1
var _snap_t: float = 0.0
var _snap_seq: int = 0
var _cart_t: float = 0.0
var _result_repeats: int = 0
var _result_t: float = 0.0
var _last_snap_seq: int = -1
var _last_ranking_sig: String = ""


func setup(info: Dictionary, parcel_root: Node3D, cfg: Dictionary, carts: Dictionary) -> void:
	_info = info
	_root = parcel_root
	stations.assign(info["stations"])
	_rng.seed = int(cfg.get("seed", 1)) + 17
	mode = int(cfg.get("mode", MODE_SOLO))
	round_sec = float(cfg.get("round_sec", ROUND_TIME))
	time_left = round_sec
	online = Net.is_online() and mode != MODE_SOLO
	is_host = (not online) or Net.role == Net.Role.HOST
	local_id = Net.my_id if online else 0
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


## Rangliste: Punkte absteigend, bei Gleichstand wer zuerst auf diese Punktzahl kam.
func ranking() -> Array:
	var list: Array = []
	for id in players:
		list.append(players[id])
	list.sort_custom(func(a: PlayerState, b: PlayerState) -> bool:
		if a.points != b.points:
			return a.points > b.points
		if a.last_delivery_t != b.last_delivery_t:
			return a.last_delivery_t < b.last_delivery_t
		return order.find(a.id) < order.find(b.id))
	return list


func parcel_list() -> Array:
	return parcels.values()


# --- Rundenstart (Host) -------------------------------------------------------------------------

func start_round() -> void:
	if not is_host:
		return
	for pid in parcels:
		if is_instance_valid(parcels[pid]):
			(parcels[pid] as Parcel).queue_free()
	parcels.clear()
	for id in players:
		var p: PlayerState = players[id]
		p.carrying = null
		p.delivered = 0
		p.points = 0
		p.streak = 0
		p.best_streak = 0
		p.last_delivery_t = 999999.0
		_lock_cart(p, true)
	time_left = round_sec
	new_record = false
	_cd = 3.0
	_last_cd = 4
	for id in players:
		var p2: PlayerState = players[id]
		if p2.away:
			continue
		for i in FOODS_PER_PLAYER:
			_spawn_for(p2)
	_set_state(State.COUNTDOWN)
	changed.emit()


func _lock_cart(p: PlayerState, locked: bool) -> void:
	if p.cart is Cart:
		(p.cart as Cart).input_locked = locked


func _set_state(s: int) -> void:
	state = s
	state_changed.emit(s)


# --- Takt ---------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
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


func _update_running(dt: float) -> void:
	time_left = maxf(time_left - dt, 0.0)
	for id in players:
		var p: PlayerState = players[id]
		if p.away:
			continue
		p.wrong_cd = maxf(p.wrong_cd - dt, 0.0)
		_pickup_deliver_step(p)
	# Getragenes Essen, das gerade verdorben ist: einmal Bescheid sagen (zählt trotzdem)
	for pid in parcels:
		var pc: Parcel = parcels[pid]
		if pc.carried and not pc.told_expired and pc.is_expired():
			pc.told_expired = true
			var own: PlayerState = players.get(pc.owner_id)
			if own != null:
				_notify(own, Ev.MSG, "%s – zählt trotzdem!" % Food.SPOIL_TEXT[pc.kind], "ff8c6e")
	if time_left <= 0.0:
		_end_round()


func _pickup_deliver_step(p: PlayerState) -> void:
	var cp := p.world_pos()
	if p.carrying == null:
		for pid in parcels:
			var pc: Parcel = parcels[pid]
			if pc.owner_id != p.id or pc.carried or pc.lock_t > 0.0:
				continue
			var d := Vector2(cp.x - pc.global_position.x, cp.z - pc.global_position.z).length()
			if d < PICKUP_R and cp.y < 1.6:
				_pick_up(p, pc)
				break
	else:
		for st in stations:
			if st.contains(cp) and cp.y < 2.2:
				if st.number == p.carrying.number:
					_deliver(p, st)
				break  # eine falsche Station zählt nicht und meldet nichts: man fährt oft nur darüber


func _attach(pc: Parcel, p: PlayerState) -> void:
	var anchor: Node3D = null
	if p.cart is Cart:
		anchor = (p.cart as Cart).model.basket_anchor
	elif p.cart is RemoteCart:
		anchor = (p.cart as RemoteCart).model.basket_anchor
	if anchor != null:
		pc.reparent(anchor, false)
		pc.position = Vector3.ZERO
		pc.rotation = Vector3.ZERO
	pc.set_carried(true)
	p.carrying = pc


func _pick_up(p: PlayerState, pc: Parcel) -> void:
	_attach(pc, p)
	_notify(p, Ev.PICK, pc.number, pc.kind)
	changed.emit()


func _deliver(p: PlayerState, st: Station) -> void:
	var pc := p.carrying
	p.carrying = null
	p.streak += 1
	p.best_streak = maxi(p.best_streak, p.streak)
	var pts := pc.value
	var bonus := p.streak % 3 == 0
	if bonus:
		pts += 1
	p.points += pts
	p.delivered += 1
	p.last_delivery_t = round_sec - time_left
	st.pulse(p.color())
	var code := pc.kind * 10 + Food.state_of(pc.fresh())  # Art und Zustand (0 frisch, 1 wird schlecht, 2 abgelaufen)
	parcels.erase(pc.id)
	pc.queue_free()
	_notify(p, Ev.DELIVER, pts, bonus, code, st.number)
	_spawn_for(p)
	changed.emit()


func _on_cart_impact(id: int, strength: float) -> void:
	if online and not is_host:
		Net.send_impact(strength)
		return
	on_impact(id, strength)


## Aufprall eines Wagens: ab 8 m/s fällt das getragene Essen herunter (Host entscheidet).
func on_impact(id: int, strength: float) -> void:
	if state != State.RUNNING or strength < DROP_IMPACT or not players.has(id):
		return
	var p: PlayerState = players[id]
	var pc := p.carrying
	if pc == null:
		return
	p.carrying = null
	var fwd := Vector3.FORWARD
	if p.cart is Cart:
		fwd = (p.cart as Cart).get_forward()
	fwd.y = 0.0
	var cp := p.world_pos()
	pc.reparent(_root, true)
	pc.global_position = Vector3(cp.x, 0.5, cp.z) - fwd.normalized() * 0.3
	pc.rotation = Vector3(0.0, _rng.randf() * TAU, 0.0)
	pc.drop_to_floor()
	pc.lock_t = 1.5
	var tw := pc.create_tween()
	tw.tween_property(pc, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	p.streak = 0
	_notify(p, Ev.MSG, "%s fallen gelassen! Serie zurückgesetzt." % Food.food_name(pc.kind), "ff8066")
	_notify(p, Ev.DROP)
	changed.emit()


func _on_client_left(id: int) -> void:
	if not players.has(id):
		return
	var p: PlayerState = players[id]
	p.away = true
	if p.carrying != null:
		parcels.erase(p.carrying.id)
		p.carrying.queue_free()
		p.carrying = null
	for pid in parcels.keys():
		if (parcels[pid] as Parcel).owner_id == id:
			(parcels[pid] as Parcel).queue_free()
			parcels.erase(pid)
	changed.emit()


func _on_net_cart(a: Array) -> void:
	var id := int(a[1])
	var p: PlayerState = players.get(id)
	if p != null and p.cart is RemoteCart:
		(p.cart as RemoteCart).apply_state(a, 2)


# --- Ende -----------------------------------------------------------------------------------------

func _end_round() -> void:
	for id in players:
		var p: PlayerState = players[id]
		_lock_cart(p, true)
		if p.carrying != null:
			p.carrying.set_carried(true)
	var me := local()
	board_result = {}
	new_record = false
	if mode == MODE_SOLO:
		board_result = Leaderboard.submit(me.player_name, me.delivered, me.points)
		new_record = bool(board_result["improved"])
		if me.delivered > Settings.best_deliveries or (me.delivered == Settings.best_deliveries and me.points > Settings.best_points):
			Settings.best_deliveries = me.delivered
			Settings.best_points = me.points
			Settings.save_settings()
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
			"delivered": p.delivered, "best_streak": p.best_streak, "bot": p.is_bot})
	var winner := -1
	var draw := false
	if mode == Net.Mode.VERSUS and rank.size() > 0:
		winner = int(rank[0]["id"])
		if rank.size() > 1 and int(rank[0]["points"]) == int(rank[1]["points"]) and \
				(players[int(rank[0]["id"])] as PlayerState).last_delivery_t == (players[int(rank[1]["id"])] as PlayerState).last_delivery_t:
			draw = true
	var me := local()
	return {
		"delivered": me.delivered, "points": me.points, "best_streak": me.best_streak,
		"mode": mode, "ranking": rank, "team_points": team_points(), "team_delivered": team_delivered(),
		"winner": winner, "draw": draw, "record": new_record, "board": board_result, "player_name": me.player_name,
	}


# --- Lieferungen (Lebensmittel) ----------------------------------------------------------------------

## Art des nächsten Lebensmittels: eine, die der Besitzer gerade am seltensten zur Auswahl hat (also drei verschiedene).
func _pick_kind(owner: int) -> int:
	var counts: Array[int] = []
	counts.resize(Food.COUNT)
	counts.fill(0)
	for pid in parcels:
		var pc: Parcel = parcels[pid]
		if pc.owner_id == owner:
			counts[pc.kind] += 1
	var low := 999
	for c in counts:
		low = mini(low, c)
	var options: Array[int] = []
	for i in Food.COUNT:
		if counts[i] == low:
			options.append(i)
	return options[_rng.randi() % options.size()]


func _pick_number(owner: int) -> int:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	for pid in parcels:
		var pc: Parcel = parcels[pid]
		if pc.owner_id == owner:
			counts[pc.number - 1] += 1
	var low := 999
	for c in counts:
		low = mini(low, c)
	var options: Array[int] = []
	for i in 8:
		if counts[i] == low:
			options.append(i + 1)
	return options[_rng.randi() % options.size()]


func _spawn_for(p: PlayerState) -> void:
	var spots: PackedVector3Array = _info["spots"]
	var cp := p.world_pos()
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
	var pc := Parcel.new()
	_root.add_child(pc)
	pc.id = _next_pid
	_next_pid += 1
	pc.owner_id = p.id
	pc.setup(_pick_number(p.id), _pick_kind(p.id), p.color())
	pc.set_beam_allowed(p.id == local_id)
	pc.position = spot
	pc.rotation.y = _rng.randf_range(-0.3, 0.3)
	parcels[pc.id] = pc


func _near_other(pos: Vector3) -> bool:
	for pid in parcels:
		var pc: Parcel = parcels[pid]
		if not pc.carried and Vector2(pc.position.x - pos.x, pc.position.z - pos.z).length() < 3.0:
			return true
	return false


# --- Ziele (Pfeil, Kompass, Bots) ------------------------------------------------------------------

func target_for(p: PlayerState) -> Dictionary:
	if p.carrying != null:
		for st in stations:
			if st.number == p.carrying.number:
				return {"pos": st.global_position, "color": st.color, "kind": "station", "number": st.number}
	var best: Parcel
	var best_d := INF
	var cp := p.world_pos()
	for pid in parcels:
		var pc: Parcel = parcels[pid]
		if pc.owner_id != p.id or pc.carried or pc.lock_t > 0.0:
			continue
		var d := Vector2(cp.x - pc.global_position.x, cp.z - pc.global_position.z).length()
		if d < best_d:
			best_d = d
			best = pc
	if best != null:
		return {"pos": best.global_position, "color": p.color(), "kind": "parcel", "number": best.number, "food": best.kind}
	return {}


func get_target() -> Dictionary:
	return target_for(local())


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
			message.emit("%s eingeladen – ab zu Station %d!" % [Food.food_name(int(b)), n], Station.station_color(n).lightened(0.2))
			parcel_picked.emit(local().carrying)
		Ev.DELIVER:
			var pts := int(a)
			var bonus := bool(b)
			var food_state := int(c) % 10
			var food_kind := int(c) / 10
			match food_state:
				0:
					message.emit("Frisch geliefert! +%d" % pts, Color(0.55, 1.0, 0.65))
				1:
					message.emit("Geliefert! +%d" % pts, Color(1.0, 0.85, 0.4))
				_:
					message.emit("%s – zählt trotzdem! +%d" % [Food.SPOIL_TEXT[posmod(food_kind, Food.COUNT)], pts], Color(1.0, 0.6, 0.45))
			if bonus:
				message.emit("Serie x%d: +1 Bonus!" % local().streak, Color(1.0, 0.82, 0.2))
			var st: Station = null
			for s in stations:
				if s.number == int(d):
					st = s
			if st != null and not is_host:
				st.pulse(local().color())
			parcel_delivered.emit(st, food_state == 2, pts, bonus)
		Ev.WRONG:
			wrong_station.emit(int(a))
		Ev.DROP:
			parcel_dropped.emit()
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
		var f := cart_fields(p.cart)
		carts.append([id] + f)
		scores.append([id, p.delivered, p.points, p.streak, 1 if p.away else 0])
	var plist: Variant = null
	if _snap_seq % 4 == 0 or state != State.RUNNING:
		var arr: Array = []
		for pid in parcels:
			var pc: Parcel = parcels[pid]
			var flags := (2 if pc.carried else 0) | (4 if pc.on_pallet else 0)
			var carrier := -1
			if pc.carried:
				for id in players:
					if (players[id] as PlayerState).carrying == pc:
						carrier = id
			var gp := pc.global_position if not pc.carried else Vector3.ZERO
			arr.append([pc.id, pc.owner_id, pc.number, flags, carrier, gp.x, gp.z, pc.lock_t, pc.kind, pc.age])
		plist = arr
	return [Net.Msg.SNAP, _snap_seq, state, time_left, maxf(_cd, 0.0), carts, scores, plist]


# --- Netzwerk: Mitspieler ---------------------------------------------------------------------------------------

func _client_tick(dt: float) -> void:
	_cart_t += dt
	var me := local()
	if me.cart is Cart:
		var cart := me.cart as Cart
		cart.input_locked = state != State.RUNNING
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
	time_left = float(a[3])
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
		p2.away = int(sc[4]) == 1
		if p2.points > 0 and p2.last_delivery_t > 99999.0:
			p2.last_delivery_t = round_sec - time_left
	if a[7] != null:
		_sync_parcels(a[7])
		dirty = true
	if dirty:
		changed.emit()


func _sync_parcels(list: Array) -> void:
	var seen := {}
	for p in players:
		(players[p] as PlayerState).carrying = null
	for e in list:
		var pid := int(e[0])
		seen[pid] = true
		var pc: Parcel = parcels.get(pid)
		var owner: PlayerState = players.get(int(e[1]))
		if owner == null:
			continue
		var flags := int(e[3])
		if pc == null:
			pc = Parcel.new()
			_root.add_child(pc)
			pc.id = pid
			pc.owner_id = owner.id
			pc.setup(int(e[2]), int(e[8]), owner.color())
			pc.set_beam_allowed(owner.id == local_id)
			parcels[pid] = pc
		pc.lock_t = float(e[7])
		pc.age = float(e[9])  # Frische vom Host übernehmen
		var carrier := int(e[4])
		if (flags & 2) != 0 and players.has(carrier):
			var cp: PlayerState = players[carrier]
			if cp.carrying != pc:
				_attach(pc, cp)
			cp.carrying = pc
		else:
			if pc.carried:
				pc.reparent(_root, true)
				pc.set_carried(false)
			pc.on_pallet = (flags & 4) != 0
			if not pc.on_pallet:
				pc.drop_to_floor()
			pc.global_position = Vector3(float(e[5]), 0.0, float(e[6]))
	for pid in parcels.keys():
		if not seen.has(pid):
			(parcels[pid] as Parcel).queue_free()
			parcels.erase(pid)


func _on_net_result(result: Dictionary) -> void:
	if state == State.ENDED and not last_result.is_empty():
		return
	last_result = result
	_set_state(State.ENDED)
	round_over.emit(result)
