class_name VersusGame
extends DeliveryGame
## Mehrspieler-Runde: dieselben Regeln wie allein, aber mit fünf Minuten auf der Uhr. Die Bomben gehören nur mir und liegen nur
## auf meinem Bildschirm. Geht eine hoch, bin ich raus und schaue den anderen zu. Start, Uhr und Ergebnis kommen von Net.

signal out_now  ## ausgeschieden, ab jetzt zuschauen
signal time_up
signal hit(kind: int, by: String)  ## eine Gemeinheit hat mich erwischt

const ICE_PAUSE := 9.0  ## so lange ist man nach dem Auftauen sicher

var out: bool = false
var over: bool = false  ## Zeit um oder Ergebnis da

var _crate_t: float = 9.0
var _safe_t: float = 0.0
var _oil_t: float = 0.0
var _slicks: Array[OilSlick] = []


func setup(info: Dictionary, cart: Cart, fuse_override: float = 0.0) -> void:
	super(info, cart, fuse_override)
	_rng.seed = Net.round_seed  # alle bekommen die gleiche Folge von Zufallszahlen
	OilSlick.prepare()
	Net.tricked.connect(_on_trick)


## Erst laden alle fertig, dann läuft für alle zugleich der Countdown.
func start_round() -> void:
	_reset_round()
	_set_state(State.INTRO)
	Net.round_result.connect(_on_result)
	if Net.gone():
		_on_go()
	else:
		Net.go.connect(_on_go, CONNECT_ONE_SHOT)
		Net.loaded()
	if not Net.result.is_empty():
		_on_result(Net.result)


func _on_go() -> void:
	if state == State.INTRO:
		_cd = -minf(Net.clock(), 0.0) + 0.001
		_set_state(State.COUNTDOWN)


func _extra_kinds() -> Array[int]:
	return [Extra.TURBO, Extra.MAGNET, Extra.SHIELD, Extra.CRATE]


func _extras_step(dt: float) -> void:
	super(dt)
	_safe_t -= dt
	_oil_t -= dt
	if me.trick < 0 and not extras.any(func(x: Extra) -> bool: return x.kind == Extra.CRATE and x.active):
		_crate_t -= dt
		if _crate_t <= 0.0:
			_crate_t = _rng.randf_range(12.0, 20.0)
			show_extra(Extra.CRATE)
	if me.trick >= 0 and me.cart.use_player_input and not me.cart.input_locked and Input.is_action_just_pressed("use_trick"):
		use_trick()
	_slicks = _slicks.filter(func(o: OilSlick) -> bool: return is_instance_valid(o) and not o.is_queued_for_deletion())
	if _oil_t <= 0.0 and me.cart.grounded_count > 0:
		for o in _slicks:
			if o.catches(me.world_pos(), o.owner_id == Net.my_id()):
				_oil_t = 3.0
				me.cart.oil(1.7)
				_got_hit(Extra.OIL, "")
				break


func _can_take(kind: int) -> bool:
	return me.trick < 0 if kind == Extra.CRATE else super(kind)


func _take(kind: int) -> void:
	if kind == Extra.CRATE:
		me.trick = _rng.randi() % 3
		message.emit("%s: %s" % [L.t(Extra.TRICK_NAMES[me.trick]), L.t(Extra.TRICK_HINTS[me.trick])], Extra.COLORS[kind])
	super(kind)


## Die Gemeinheit aus dem Fach einsetzen: Öl hinter den Wagen, die anderen beiden treffen den Führenden.
func use_trick() -> void:
	var k := me.trick
	var who := 0
	if k != Extra.OIL:
		who = Net.victim()
		if who == 0:
			return
	me.trick = -1
	Net.send_trick(k, who, me.world_pos() - me.cart.get_forward() * 2.6)
	if k == Extra.STEAL:
		for b: Bomb in live_bombs():
			b.left += Extra.STEAL_SEC
			b.fuse = maxf(b.fuse, b.left)
	extra_taken.emit(Extra.CRATE)
	changed.emit()


func _on_trick(from: int, kind: int, target: int, at: Vector3) -> void:
	var mine := from == Net.my_id()
	var who := str((Net.players[from] as Dictionary)["name"]) if Net.players.has(from) else ""
	if kind == Extra.OIL:
		_slicks.append(OilSlick.spawn(_root, at, from, float(from % 7)))
		if mine:
			message.emit(L.t("Ölfleck gelegt. Wer drüberfährt, dreht sich!"), Extra.COLORS[Extra.CRATE])
		return
	if mine and Net.players.has(target):
		var victim := str((Net.players[target] as Dictionary)["name"])
		message.emit(L.t("Du hast %s eingefroren!") % victim if kind == Extra.FREEZE else L.t("Du hast %s %d Sekunden geklaut!") % [victim, int(Extra.STEAL_SEC)], Extra.COLORS[Extra.CRATE])
	if target != Net.my_id() or out or state != State.RUNNING:
		return
	if kind == Extra.FREEZE:
		if _safe_t > 0.0:
			return
		_safe_t = Extra.ICE_SEC + ICE_PAUSE
		me.cart.ice(Extra.ICE_SEC)
	else:
		for b: Bomb in live_bombs():
			b.left = minf(b.left, maxf(b.left - Extra.STEAL_SEC, Extra.STEAL_FLOOR))
	_got_hit(kind, who)


func _got_hit(kind: int, who: String) -> void:
	var red := Color(1.0, 0.45, 0.38)
	match kind:
		Extra.OIL: message.emit(L.t("ÖL! Du drehst dich!"), red)
		Extra.FREEZE: message.emit(L.t("%s hat dich eingefroren!") % who, red)
		_: message.emit(L.t("%s klaut dir %d Sekunden Zündzeit!") % [who, int(Extra.STEAL_SEC)], red)
	hit.emit(kind, who)


func _physics_process(dt: float) -> void:
	super(dt)
	if state == State.RUNNING and Net.time_left() <= 0.0:
		over = true
		me.cart.input_locked = true
		_set_state(State.ENDED)
		Net.report_done()
		time_up.emit()


func _deliver(st: Station) -> void:
	super(st)
	Net.report(me.delivered, me.points)


func _use_cooler() -> void:
	super()
	Net.report(me.delivered, me.points)


func _blow(b: Bomb) -> void:
	out = true
	Net.report_out(b.global_position)
	super(b)


## Nach der eigenen Explosion: zuschauen, oder gleich das Ergebnis, wenn es schon da ist.
func _end_round() -> void:
	_set_state(State.ENDED)
	if Net.result.is_empty():
		out_now.emit()
	else:
		_show(Net.result)


func _on_result(res: Dictionary) -> void:
	over = true
	if state != State.BOOM:  # sonst erst die Explosion zu Ende zeigen
		me.cart.input_locked = true
		_set_state(State.ENDED)
		_show(res)


func _show(res: Dictionary) -> void:
	last_result = res.duplicate()
	last_result["record"] = i_won(res)
	round_over.emit(last_result)


static func i_won(res: Dictionary) -> bool:
	return (res["rows"] as Array).any(func(r: Dictionary) -> bool: return r["id"] == Net.my_id() and r["won"])
