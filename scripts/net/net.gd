extends Node
## Autoload "Net": Mehrspieler "Wer schafft mehr?". Bis zu fünf Leute fahren gleichzeitig auf einer Karte, jeder mit eigenen
## Bomben, die nur er selbst sieht. Nach fünf Minuten gewinnt, wer am meisten entschärft hat. Wem eine Bombe hochgeht, der ist
## raus; bleibt nur noch einer übrig, hat er sofort gewonnen. Diese Runden zählen nicht für die Bestenliste.
##
## Jeder rechnet seinen eigenen Wagen und seine eigenen Bomben und meldet nur Bewegung und Spielstand (Msg). Alle führen
## dieselbe Tabelle (players); einer leitet die Runde und gibt Start und Ergebnis bekannt. Geht er, macht das automatisch der
## nächste. Die Verbindung selbst steckt in NetLink (Steam oder Testprogramm).

signal lobby_opened
signal lobby_closed(reason: String)
signal lobby_changed
signal trouble(reason: String)
signal invited(lobby: int, from_name: String)
signal friends_changed
signal picture(id: int, tex: Texture2D)
signal round_started  ## Karte laden
signal go  ## alle sind da, der Countdown läuft
signal moved(id: int, s: PackedFloat32Array)
signal stats_changed
signal player_out(id: int, at: Vector3)  ## bei jemandem ist eine Bombe hochgegangen
signal player_left(id: int)
signal round_result(res: Dictionary)
signal tricked(from: int, kind: int, target: int, at: Vector3)  ## Gemeinheit: Ölfleck, Eisbombe oder Zeitdieb (Extra)

enum Msg { START, LOADED, GO, CART, STAT, RESULT, TRICK }
enum Life { RUN, OUT, DONE, LEFT }  ## fährt, geplatzt, Zeit um, hat aufgegeben oder die Verbindung verloren

const PROTOCOL := "6"  ## bei Änderungen an den Nachrichten erhöhen: Verschiedene Versionen können nicht zusammen spielen
const MAX_PLAYERS := 5
const MIN_PLAYERS := 2
const COUNTDOWN := 3.0
const LOAD_LIMIT := 60.0  ## so lange wird auf langsame Computer gewartet
const SEND_EVERY := 1.0 / 30.0
const STATE_SIZE := 14
const TRICK_PAUSE := 4000  ## so oft (ms) darf derselbe Fahrer höchstens eine Gemeinheit schicken

var link: NetLink
var round_sec: float = 300.0
var map: int = 0  ## Karte der laufenden bzw. nächsten Runde
var my_color: int = 0
var round_id: int = 0
var round_seed: int = 0
var in_round: bool = false  ## ich fahre (oder schaue) gerade mit
var players: Dictionary = {}  ## id -> {name, color, cart, woman, hat, delivered, points, life, time, loaded, slot}
var result: Dictionary = {}
var last_trouble: String = ""  ## Grund, der im Mehrspieler-Bildschirm stehen soll
var invites: Dictionary = {}  ## offene Einladungen: Lobby -> Name

var _go_ms: int = -1
var _start_ms: int = 0
var _last_ms: int = -1  ## seit wann höchstens noch einer übrig ist
var _judged: bool = false
var _want_color: int = 0
var _sent_profile: String = ""
var _send_t: float = 0.0
var _trick_ms: Dictionary = {}  ## id -> wann zuletzt


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var i := args.find("--relay")
	if i >= 0:
		var r := RelayLink.new()
		r.port = int(args[i + 1])
		r.id = int(args[args.find("--relay-id") + 1])
		link = r
	elif App.test_mode and OS.get_environment("DC_STEAM") == "":
		link = NetLink.new()
	else:
		link = SteamLink.new()
	if App.test_mode and OS.get_environment("DC_ROUND") != "":
		round_sec = float(OS.get_environment("DC_ROUND"))
	link.name = "Link"
	link.opened.connect(_on_opened)
	link.failed.connect(func(why: String) -> void:
		last_trouble = why
		trouble.emit(why))
	link.closed.connect(_on_closed)
	link.changed.connect(_on_changed)
	link.packet.connect(_on_packet)
	link.invited.connect(func(lobby: int, who: String) -> void:
		invites[lobby] = clean(who, 24)
		invited.emit(lobby, invites[lobby]))
	link.join_asked.connect(join)
	link.friends_changed.connect(func() -> void: friends_changed.emit())
	link.picture.connect(func(id: int, tex: Texture2D) -> void: picture.emit(id, tex))
	add_child(link)
	App.hook_net()


# --- Lobby ------------------------------------------------------------------------

func in_lobby() -> bool:
	return link.lobby_id() != 0


func is_owner() -> bool:
	return in_lobby() and link.owner_id() == link.my_id()


func my_id() -> int:
	return link.my_id()


func host() -> void:
	last_trouble = ""
	map = Settings.map
	link.host(MAX_PLAYERS, {"dc": PROTOCOL, "map": str(map), "ids": ""})


func join(lobby: int) -> void:
	if lobby == 0 or lobby == link.lobby_id():
		return
	last_trouble = ""
	invites.erase(lobby)
	if in_lobby():
		give_up()
		_forget_round()
	link.join(lobby)


func leave() -> void:
	give_up()
	_forget_round()
	link.leave()
	_sent_profile = ""
	lobby_closed.emit("")


func _on_opened() -> void:
	if link.get_data("dc") != PROTOCOL:
		var other := link.get_data("dc") == ""
		link.leave()
		last_trouble = "Das ist keine Runde von Delivery Chaos." if other else "Ihr habt verschiedene Versionen von Delivery Chaos. Nehmt alle das neueste ZIP."
		trouble.emit(last_trouble)
		return
	_forget_round()
	_sent_profile = ""
	_want_color = Settings.color_index
	my_color = _want_color
	_on_changed()
	lobby_opened.emit()


func _on_closed(why: String) -> void:
	_forget_round()
	_sent_profile = ""
	last_trouble = why
	lobby_closed.emit(why)


func _forget_round() -> void:
	round_id = 0
	in_round = false
	players = {}
	result = {}
	_go_ms = -1


## Alle in der Lobby, der Gastgeber zuerst: {id, name, color, cart, woman, hat, me, owner}
func people() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var own := link.owner_id()
	for id in link.members():
		var p := _profile(id)
		p["me"] = id == link.my_id()
		p["owner"] = id == own
		out.append(p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"] if a["owner"] == b["owner"] else a["owner"])
	return out


func _profile(id: int) -> Dictionary:
	var raw := link.get_of(id, "p")
	var d: Variant = JSON.parse_string(raw) if raw != "" and raw.length() < 400 else null
	var q: Dictionary = d if d is Dictionary else {}
	return {"id": id, "name": clean(str(q.get("n", "")), NameDialog.MAX_LEN), "known": not q.is_empty(),
		"color": clampi(int(q.get("c", 0)), 0, PlayerColors.COUNT - 1), "cart": clampi(int(q.get("k", 0)), 0, Carts.LIST.size() - 1),
		"woman": int(q.get("g", 0)) == 1, "hat": clampi(int(q.get("h", 0)), 0, Hats.LIST.size() - 1),
		"skin": clampi(int(q.get("t", SkinTone.DEFAULT)), 0, SkinTone.COUNT - 1)}


## Text von anderen: ohne Steuerzeichen und nicht länger als erlaubt.
static func clean(s: String, longest: int) -> String:
	var t := ""
	for i in mini(s.length(), 64):
		if s.unicode_at(i) >= 32:
			t += s[i]
	t = t.strip_edges().substr(0, longest)
	return t if t != "" else "Fahrer"


func _publish() -> void:
	var p := JSON.stringify({"n": Settings.player_name, "c": my_color, "k": Settings.cart, "g": int(Settings.woman), "h": Settings.hat, "t": Settings.skin})
	if in_lobby() and p != _sent_profile:
		_sent_profile = p
		link.set_mine("p", p)


## Farbe wechseln: jede gibt es nur einmal, vergebene werden übersprungen.
func pick_color(step: int) -> void:
	var c := my_color
	for i in PlayerColors.COUNT:
		c = posmod(c + step, PlayerColors.COUNT)
		if not _color_taken(c, true):
			break
	_want_color = c
	my_color = c
	_publish()
	lobby_changed.emit()


func pick_cart(kind: int) -> void:
	Settings.cart = kind
	Settings.save_settings()
	_publish()
	lobby_changed.emit()


func pick_figure(woman: bool) -> void:
	Settings.woman = woman
	Settings.save_settings()
	_publish()
	lobby_changed.emit()


func pick_hat(hat: int) -> void:
	Settings.hat = hat
	Settings.save_settings()
	_publish()
	lobby_changed.emit()


func pick_map(m: int) -> void:
	if is_owner():
		map = m
		link.set_data("map", str(m))


func _color_taken(c: int, by_anyone: bool) -> bool:
	for p in people():
		if p["me"]:
			if not by_anyone:
				return false  # ab hier kommen nur noch Leute, die nach mir dran sind
		elif p["known"] and p["color"] == c:
			return true
	return false


func _on_changed() -> void:
	if not in_lobby():
		return
	# Farbe doppelt? Wer in der Liste weiter hinten steht, weicht aus.
	if _color_taken(my_color, false):
		for c in PlayerColors.COUNT:
			if not _color_taken(c, true):
				my_color = c
				break
	_publish()
	if round_id == 0 or not result.is_empty():
		map = clampi(int(link.get_data("map")), 0, Maps.LIST.size() - 1)
	# Mitten in der Runde ausgestiegen?
	var here := link.members()
	for id: int in players:
		var p: Dictionary = players[id]
		if not here.has(id) and (p["life"] == Life.RUN or p["life"] == Life.DONE):
			p["life"] = Life.LEFT
			p["time"] = maxf(clock(), 0.0)
			player_left.emit(id)
			stats_changed.emit()
	lobby_changed.emit()


## Läuft in der Lobby gerade eine Runde (vielleicht ohne mich)?
func round_running() -> bool:
	if not in_lobby() or link.get_data("ids") == "":
		return false
	var here := link.members()
	return Array(link.get_data("ids").split(",")).any(func(s: String) -> bool: return here.has(int(s)))


# --- Runde ------------------------------------------------------------------------

func start_round() -> void:
	if not is_owner() or link.members().size() < MIN_PLAYERS:
		return
	var ids: Array = []
	for p in people():
		ids.append(p["id"])
	var msg: Array = [Msg.START, randi_range(1, 0x7fffffff), map, randi() & 0x7fffffff, ids]
	link.set_data("ids", ",".join(ids.map(func(i: int) -> String: return str(i))))
	_send_all(msg)
	_begin(msg)


func _begin(m: Array) -> void:
	var ids: Array = m[4]
	round_id = int(m[1])
	map = clampi(int(m[2]), 0, Maps.LIST.size() - 1)
	round_seed = int(m[3])
	players = {}
	result = {}
	_go_ms = -1
	_last_ms = -1
	_judged = false
	_trick_ms = {}
	_start_ms = Time.get_ticks_msec()
	for i in mini(ids.size(), MAX_PLAYERS):
		var p := _profile(int(ids[i]))
		p.merge({"delivered": 0, "points": 0, "life": Life.RUN, "time": 0.0, "loaded": false, "slot": i})
		players[int(ids[i])] = p
	in_round = players.has(link.my_id())
	if in_round:
		(players[link.my_id()] as Dictionary)["color"] = my_color
		round_started.emit()


func _send_all(msg: Array, reliable: bool = true) -> void:
	var b := var_to_bytes(msg)
	for id in link.members():
		if id != link.my_id():
			link.send(id, b, reliable)


## Meine Karte ist fertig geladen.
func loaded() -> void:
	if in_round:
		(players[link.my_id()] as Dictionary)["loaded"] = true
		_send_all([Msg.LOADED, round_id])
		stats_changed.emit()


func loaded_count() -> int:
	return players.values().filter(func(p: Dictionary) -> bool: return p["loaded"]).size()


## Sekunden seit dem LOS! (davor negativ)
func clock() -> float:
	return -COUNTDOWN if _go_ms < 0 else (Time.get_ticks_msec() - _go_ms) / 1000.0 - COUNTDOWN


func gone() -> bool:
	return _go_ms >= 0


func time_left() -> float:
	return clampf(round_sec - clock(), 0.0, round_sec)


## Eigener Spielstand: sofort an alle.
func report(delivered: int, points: int) -> void:
	_set_mine(Life.RUN, delivered, points, Vector3.INF)


func report_out(at: Vector3) -> void:
	_set_mine(Life.OUT, -1, -1, at)


func report_done() -> void:
	_set_mine(Life.DONE, -1, -1, Vector3.INF)


## Gemeinheit einsetzen. target = 0: trifft, wer hineinfährt (Öl). Jeder rechnet selbst aus, was sie bei ihm bewirkt.
func send_trick(kind: int, target: int, at: Vector3) -> void:
	if in_round:
		_send_all([Msg.TRICK, round_id, kind, target, at])
		tricked.emit(link.my_id(), kind, target, at)


## Wen es trifft: den Besten der anderen, die noch fahren (0 = keiner mehr da).
func victim() -> int:
	for r: Dictionary in ranking():
		if r["id"] != link.my_id() and r["life"] == Life.RUN:
			return r["id"]
	return 0


func _on_trick(from: int, m: Array) -> void:
	if m.size() != 5 or not players.has(from) or not m[2] is int or not m[3] is int or not m[4] is Vector3:
		return
	var at: Vector3 = m[4]
	var now := Time.get_ticks_msec()
	if (players[from] as Dictionary)["life"] != Life.RUN or m[2] < 0 or m[2] > 2 or m[3] != 0 and not players.has(m[3]) or not at.is_finite() or at.length() > 400.0:
		return
	if now - int(_trick_ms.get(from, -TRICK_PAUSE)) < TRICK_PAUSE:
		return
	_trick_ms[from] = now
	tricked.emit(from, m[2], m[3], at)


## Runde verlassen, die anderen fahren weiter.
func give_up() -> void:
	if in_round and result.is_empty():
		_set_mine(Life.LEFT, -1, -1, Vector3.INF)
	in_round = false


func _set_mine(life: int, delivered: int, points: int, at: Vector3) -> void:
	if not in_round or not players.has(link.my_id()):
		return
	var p: Dictionary = players[link.my_id()]
	if p["life"] == Life.OUT or p["life"] == Life.LEFT:
		return
	p["life"] = life
	p["time"] = maxf(clock(), 0.0)
	if delivered >= 0:
		p["delivered"] = delivered
		p["points"] = points
	_send_all([Msg.STAT, round_id, life, p["delivered"], p["points"], p["time"], at])
	stats_changed.emit()


## Bewegung des eigenen Wagens, 30-mal in der Sekunde.
func send_cart(dt: float, s: PackedFloat32Array) -> void:
	_send_t -= dt
	if _send_t > 0.0 or not in_round:
		return
	_send_t = maxf(_send_t + SEND_EVERY, 0.0)
	var b := var_to_bytes([Msg.CART, round_id, s])
	for id: int in players:
		if id != link.my_id() and (players[id] as Dictionary)["life"] != Life.LEFT:
			link.send(id, b, false)


func _on_packet(from: int, data: PackedByteArray) -> void:
	if data.size() < 8 or data.size() > 8192:
		return
	var v: Variant = bytes_to_var(data)  # ohne Objekte, also ungefährlich
	if not v is Array or (v as Array).size() < 2 or not v[0] is int or not v[1] is int:
		return
	var m: Array = v
	if m[0] == Msg.START:
		if m.size() == 5 and m[2] is int and m[3] is int and m[4] is Array and (m[4] as Array).has(link.my_id()):
			_begin(m)
		return
	if m[0] == Msg.RESULT and is_owner():
		link.set_data("ids", "")  # auch wenn der Gastgeber selbst nicht mitgefahren ist
	if m[1] != round_id or round_id == 0:
		return
	match int(m[0]):
		Msg.LOADED:
			if players.has(from):
				(players[from] as Dictionary)["loaded"] = true
				stats_changed.emit()
		Msg.GO:
			_go()
		Msg.CART:
			if m.size() == 3 and m[2] is PackedFloat32Array and players.has(from) and _sane(m[2]):
				moved.emit(from, m[2])
		Msg.STAT:
			_on_stat(from, m)
		Msg.TRICK:
			_on_trick(from, m)
		Msg.RESULT:
			if m.size() == 4 and m[2] is String and m[3] is Array:
				_finish(m[2], m[3])


static func _sane(s: PackedFloat32Array) -> bool:
	if s.size() != STATE_SIZE:
		return false
	for f in s:
		if not is_finite(f) or absf(f) > 1000.0:
			return false
	return true


func _on_stat(from: int, m: Array) -> void:
	if m.size() != 7 or not players.has(from) or not m[2] is int or not m[3] is int or not m[4] is int or not m[5] is float or not m[6] is Vector3:
		return
	var p: Dictionary = players[from]
	if p["life"] == Life.OUT or p["life"] == Life.LEFT:
		return
	p["life"] = clampi(m[2], 0, Life.LEFT)
	p["delivered"] = clampi(m[3], 0, 999)
	p["points"] = clampi(m[4], 0, 9999)
	p["time"] = clampf(m[5], 0.0, round_sec)
	if p["life"] == Life.OUT:
		player_out.emit(from, m[6])
	elif p["life"] == Life.LEFT:
		player_left.emit(from)
	stats_changed.emit()


func _go() -> void:
	if _go_ms < 0:
		_go_ms = Time.get_ticks_msec()
		go.emit()


func _process(_dt: float) -> void:
	if round_id != 0 and not _judged and result.is_empty() and _is_judge():
		_judge()


## Die Runde leitet der erste Fahrer der Startliste, der noch in der Lobby ist (am Anfang der Gastgeber).
func _is_judge() -> bool:
	var here := link.members()
	for id: int in players:
		if here.has(id):
			return id == link.my_id()
	return false


## Nur beim Leiter: Startet, wenn alle geladen haben, und stellt fest, wann die Runde vorbei ist und wer gewonnen hat.
func _judge() -> void:
	var now := Time.get_ticks_msec()
	var alive: Array = players.values().filter(func(p: Dictionary) -> bool: return p["life"] == Life.RUN or p["life"] == Life.DONE)
	if _go_ms < 0 and alive.size() > 1:
		if alive.all(func(p: Dictionary) -> bool: return p["loaded"]) or now - _start_ms > LOAD_LIMIT * 1000.0:
			_send_all([Msg.GO, round_id])
			_go()
		return
	var why := ""
	if alive.size() <= 1:
		if _last_ms < 0:
			_last_ms = now
		if now - _last_ms > 600:  # kurz warten: Vielleicht platzt es beim Letzten im selben Moment
			why = "last"
	elif clock() > round_sec and (alive.all(func(p: Dictionary) -> bool: return p["life"] == Life.DONE) or clock() > round_sec + 3.0):
		why = "time"
	if why == "":
		return
	_judged = true
	var rows := ranking()
	# Bei Gleichstand nach Ablauf der Zeit gewinnen mehrere
	for i in rows.size():
		var r: Dictionary = rows[i]
		r["won"] = i == 0 or (why == "time" and (r["life"] == Life.RUN or r["life"] == Life.DONE) and r["delivered"] == rows[0]["delivered"] and r["points"] == rows[0]["points"])
	_send_all([Msg.RESULT, round_id, why, rows])
	_finish(why, rows)


## Tabelle: Wer noch dabei ist, steht vor allen Geplatzten. Danach zählen Bomben, Punkte und wie lange man durchgehalten hat.
## Ist keiner mehr übrig, steht der Letzte vorn.
func ranking() -> Array:
	var rows: Array = []
	for id: int in players:
		var p: Dictionary = players[id]
		rows.append({"id": id, "name": p["name"], "color": p["color"], "delivered": p["delivered"], "points": p["points"], "life": p["life"], "time": p["time"], "won": false})
	var alive := rows.any(func(r: Dictionary) -> bool: return r["life"] == Life.RUN or r["life"] == Life.DONE)
	var latest := 0.0
	for r: Dictionary in rows:
		if r["life"] != Life.LEFT:
			latest = maxf(latest, r["time"])
	var rank := func(r: Dictionary) -> Array:
		var top: bool = (r["life"] == Life.RUN or r["life"] == Life.DONE) if alive else (r["life"] == Life.OUT and r["time"] >= latest)
		return [2 if top else (1 if r["life"] == Life.OUT else 0), r["delivered"], r["points"], r["time"] if r["life"] >= Life.OUT and r["life"] != Life.DONE else 0.0, -r["id"]]
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) > rank.call(b))
	return rows


func _finish(why: String, rows: Array) -> void:
	if not result.is_empty() or rows.size() > MAX_PLAYERS or rows.is_empty():
		return
	var tidy: Array = []
	for r: Variant in rows:
		if not r is Dictionary:
			return
		tidy.append({"id": int(r.get("id", 0)), "name": clean(str(r.get("name", "")), NameDialog.MAX_LEN), "color": clampi(int(r.get("color", 0)), 0, PlayerColors.COUNT - 1),
			"delivered": int(r.get("delivered", 0)), "points": int(r.get("points", 0)), "life": clampi(int(r.get("life", 0)), 0, Life.LEFT), "time": float(r.get("time", 0.0)), "won": bool(r.get("won", false))})
	result = {"why": why, "rows": tidy}
	if is_owner():
		link.set_data("ids", "")
	round_result.emit(result)
	lobby_changed.emit()


## Runde vorbei und gesehen: zurück in die Lobby.
func back_to_lobby() -> void:
	give_up()


# --- Freunde ----------------------------------------------------------------------

## Freunde mit offener Runde zuerst, dann wer das Spiel offen hat, dann alle anderen, die online sind.
func friends() -> Array[Dictionary]:
	var out := link.friends()
	for f in out:
		f["name"] = clean(f["name"], 24)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := 2 if a["lobby"] != 0 else (1 if a["playing"] else 0)
		var y := 2 if b["lobby"] != 0 else (1 if b["playing"] else 0)
		return x > y if x != y else str(a["name"]).naturalnocasecmp_to(b["name"]) < 0)
	return out
