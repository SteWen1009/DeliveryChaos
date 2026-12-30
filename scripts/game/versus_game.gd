class_name VersusGame
extends DeliveryGame
## Mehrspieler-Runde: dieselben Regeln wie allein, aber mit fünf Minuten auf der Uhr. Die Bomben gehören nur mir und liegen nur
## auf meinem Bildschirm. Geht eine hoch, bin ich raus und schaue den anderen zu. Start, Uhr und Ergebnis kommen von Net.

signal out_now  ## ausgeschieden, ab jetzt zuschauen
signal time_up

var out: bool = false
var over: bool = false  ## Zeit um oder Ergebnis da


func setup(info: Dictionary, cart: Cart, fuse_override: float = 0.0) -> void:
	super(info, cart, fuse_override)
	_rng.seed = Net.round_seed  # alle bekommen die gleiche Folge von Zufallszahlen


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
