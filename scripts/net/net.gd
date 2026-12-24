extends Node
## Autoload "Net": Online-Mehrspieler über öffentliche MQTT-Broker (kein Router-Einstellen nötig).
##
## Host-Autorität für das Spiel (Lobby, Bomben, Punkte, Bots), jeder fährt seinen Wagen lokal.
## Spielcode = 1 Zeichen Server (H HiveMQ, E EMQX, M Mosquitto, L lokaler Testbroker) + 5 Zeichen.
## Themen: deliverychaos/v2/<code>/up (Mitspieler -> Host), .../dn/all (Host -> alle),
##         .../dn/<sitzung> (Host -> einer), deliverychaos/v2/rooms/<code> (retained, Liste offener Spiele).

signal lobby_changed
signal join_result(ok: bool, reason: String)
signal game_start(config: Dictionary)
signal returned_to_lobby
signal left(reason: String)
signal rooms_changed(rooms: Array)
signal snapshot_received(data: Array)
signal cart_received(data: Array)
signal impact_received(id: int, strength: float)
signal event_received(data: Array)
signal result_received(result: Dictionary)
signal client_left(id: int)

enum Role { OFFLINE, HOST, CLIENT }
enum Msg { HELLO, WELCOME, LOBBY, START, CART, SNAP, EVENT, IMPACT, RESULT, TOLOBBY, PING, PONG, BYE, PROFILE }
enum Mode { COOP, VERSUS }

const VERSION := 4
const MAX_PLAYERS := 5
const BOT_ID_BASE := 10
const ROOT := "deliverychaos/v2"
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
## 4 abgedrehte Computergegner-Namen, jeder höchstens einmal pro Lobby, Reihenfolge zufällig.
const BOT_NAMES: PackedStringArray = [
	"Kartoffel-Kommandant", "Turbo-Tante Trude", "Paketzilla 3000", "Wagi Wackelpudding"]
const SERVERS := {
	"H": ["broker.hivemq.com", 1883],
	"E": ["broker.emqx.io", 1883],
	"M": ["test.mosquitto.org", 1883],
}

var role: int = Role.OFFLINE
var code: String = ""
var my_id: int = 0
var lobby: Dictionary = {}
var game_config: Dictionary = {}
var in_game: bool = false
var broker_override: String = ""  ## "host:port" (nur Tests)
var test_fuse: float = 0.0  ## nur Tests: feste Zündzeit

var _mq: MqttClient
var _letter: String = ""
var _sid: String = ""
var _clients: Dictionary = {}  # sid -> {id, name, color, seen}
var _host_name: String = ""
var _host_color: int = 0
var _bot_order: Array[String] = []
var _bot_colors: Array[int] = [-1, -1, -1, -1]
var _t_room: float = 0.0
var _t_lobby: float = 0.0
var _t_ping: float = 0.0
var _last_host_msg: float = 0.0
var _joined: bool = false
var _welcome_result: Dictionary = {}
var _last_start_id: int = -1
var _browsers: Array[MqttClient] = []
var _rooms: Dictionary = {}
var _t_browse: float = 0.0
var _start_repeats: int = 0
var _t_start: float = 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--broker" and i + 1 < args.size():
			broker_override = args[i + 1]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# --- Hilfen -------------------------------------------------------------------

static func pack(arr: Array) -> PackedByteArray:
	return var_to_bytes(arr)


static func unpack(b: PackedByteArray) -> Array:
	if b.size() > 65536 or b.size() < 2:
		return []
	var v: Variant = bytes_to_var(b)  # ohne Objekte: sicher
	if v is Array and (v as Array).size() > 0 and (v as Array)[0] is int:
		return v
	return []


func _server_for(letter: String) -> Array:
	if broker_override != "" and letter == "L":
		var parts := broker_override.split(":")
		return [parts[0], int(parts[1]) if parts.size() > 1 else 1883]
	return SERVERS.get(letter, [])


func _random_code(letter: String) -> String:
	var s := letter
	for i in 5:
		s += CODE_CHARS[randi() % CODE_CHARS.length()]
	return s


func _topic_up() -> String:
	return "%s/%s/up" % [ROOT, code]


func _topic_all() -> String:
	return "%s/%s/dn/all" % [ROOT, code]


func _topic_sid(sid: String) -> String:
	return "%s/%s/dn/%s" % [ROOT, code, sid]


func _topic_room(c: String) -> String:
	return "%s/rooms/%s" % [ROOT, c]


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _connect_mqtt(letter: String, will_topic: String = "") -> bool:
	var srv := _server_for(letter)
	if srv.is_empty():
		return false
	if _mq != null:
		_mq.queue_free()
	_mq = MqttClient.new()
	add_child(_mq)
	_mq.message.connect(_on_message)
	_mq.disconnected.connect(_on_mq_disconnected)
	var res := {"done": false, "ok": false}
	_mq.connected.connect(func() -> void:
		res["done"] = true
		res["ok"] = true, CONNECT_ONE_SHOT)
	var cid := "dc-%d-%d" % [randi() % 1000000, Time.get_ticks_msec() % 100000]
	# Verbindungsfehler während des Aufbaus beenden die Wartezeit
	var fail_cb := func(_r: String) -> void:
		res["done"] = true
	_mq.disconnected.connect(fail_cb, CONNECT_ONE_SHOT)
	_mq.connect_to(srv[0], int(srv[1]), cid, will_topic, PackedByteArray(), true)
	while not res["done"]:
		await get_tree().process_frame
	if res["ok"] and _mq.disconnected.is_connected(fail_cb):
		_mq.disconnected.disconnect(fail_cb)
	return res["ok"]


func _on_mq_disconnected(reason: String) -> void:
	if role == Role.OFFLINE or _mq == null:
		return
	if role == Role.CLIENT and _joined:
		_leave_internal("Verbindung zum Server verloren.")
	elif role == Role.HOST and _joined:
		_leave_internal("Verbindung zum Server verloren.")


# --- Host ---------------------------------------------------------------------

func host_game() -> void:
	_reset()
	role = Role.HOST
	my_id = 0
	_host_name = Settings.player_name
	_host_color = Settings.color_index
	_bot_order = []
	for n in BOT_NAMES:
		_bot_order.append(n)
	_bot_order.shuffle()
	_bot_colors = [-1, -1, -1, -1]
	lobby = {"mode": Mode.COOP, "level": Settings.level, "bots": Settings.bots, "state": 0, "players": []}
	var letters: Array = ["L"] if broker_override != "" else ["H", "E", "M"]
	var ok := false
	for letter in letters:
		code = _random_code(letter)
		_letter = letter
		ok = await _connect_mqtt(letter, _topic_room(code))
		if ok:
			break
	if not ok:
		role = Role.OFFLINE
		join_result.emit(false, "Kein Server erreichbar. Ist das Netzwerk gesperrt (Schule/Firma)?")
		return
	_mq.subscribe(_topic_up())
	_joined = true
	_rebuild_players()
	_publish_room()
	join_result.emit(true, "")


func _free_color(preferred: int, except_id: int) -> int:
	var used := {}
	for p in lobby.get("players", []):
		if int(p["id"]) != except_id:
			used[int(p["color"])] = true
	if preferred >= 0 and not used.has(preferred):
		return preferred
	for c in PlayerColors.COUNT:
		if not used.has(c):
			return c
	return 0


func _rebuild_players() -> void:
	var out: Array = []
	out.append({"id": 0, "name": _host_name, "color": _host_color, "bot": false})
	var ids: Array = []
	for sid in _clients:
		ids.append(sid)
	ids.sort_custom(func(a, b) -> bool: return int(_clients[a]["id"]) < int(_clients[b]["id"]))
	for sid in ids:
		var c: Dictionary = _clients[sid]
		out.append({"id": int(c["id"]), "name": c["name"], "color": int(c["color"]), "bot": false})
	var humans := out.size()
	var n_bots := clampi(int(lobby.get("bots", 0)), 0, MAX_PLAYERS - humans)
	lobby["bots"] = n_bots
	var used := {}
	for p in out:
		used[int(p["color"])] = true
	for k in n_bots:
		var col: int = _bot_colors[k]
		if col < 0 or used.has(col):
			col = -1
			for c in range(PlayerColors.COUNT - 1, -1, -1):
				if not used.has(c):
					col = c
					break
			_bot_colors[k] = col
		used[col] = true
		out.append({"id": BOT_ID_BASE + k, "name": _bot_order[k], "color": col, "bot": true})
	lobby["players"] = out
	lobby_changed.emit()
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	if role == Role.HOST and _joined:
		_mq.publish(_topic_all(), pack([Msg.LOBBY, lobby]))
		_t_lobby = 0.0


func _publish_room() -> void:
	if role != Role.HOST or not _joined:
		return
	var humans := (lobby["players"] as Array).size() - int(lobby["bots"])
	_mq.publish(_topic_room(code), pack(["v2", _host_name, humans, int(lobby["bots"]),
		int(lobby["state"]), int(lobby["mode"]), Time.get_unix_time_from_system()]), true)
	_t_room = 0.0


func set_mode(m: int) -> void:
	if role == Role.HOST:
		lobby["mode"] = m
		_rebuild_players()
		_publish_room()


func set_bots(n: int) -> void:
	if role == Role.HOST:
		var humans := (lobby["players"] as Array).size() - int(lobby["bots"])
		lobby["bots"] = clampi(n, 0, MAX_PLAYERS - humans)
		Settings.bots = int(lobby["bots"])
		_rebuild_players()
		_publish_room()


## Schwierigkeit 0 Leicht .. 3 Wahnsinn (DeliveryGame.LEVELS)
func set_level(m: int) -> void:
	if role == Role.HOST:
		lobby["level"] = clampi(m, 0, 3)
		Settings.level = int(lobby["level"])
		lobby_changed.emit()
		_broadcast_lobby()


## Eigene Farbe wählen (Host direkt, Mitspieler per Anfrage an den Host).
func request_color(c: int) -> void:
	if role == Role.HOST:
		if _free_color(c, 0) == c:
			_host_color = c
			_rebuild_players()
	elif role == Role.CLIENT and _joined:
		_send_up([Msg.PROFILE, my_id, Settings.player_name, c])


func color_taken(c: int, by_other_than: int) -> bool:
	for p in lobby.get("players", []):
		if int(p["color"]) == c and int(p["id"]) != by_other_than:
			return true
	return false


func start_game_as_host() -> void:
	if role != Role.HOST or not _joined:
		return
	var mode: int = int(lobby["mode"])
	var cfg := {
		"mode": mode, "level": int(lobby["level"]), "test_fuse": test_fuse, "seed": randi() % 1000000,
		"start_id": randi() % 1000000, "players": (lobby["players"] as Array).duplicate(true),
	}
	game_config = cfg
	in_game = true
	lobby["state"] = 1
	_publish_room()
	_mq.publish(_topic_all(), pack([Msg.START, cfg]))
	_start_repeats = 3
	_t_start = 0.0
	game_start.emit(cfg)


func return_to_lobby_as_host() -> void:
	if role != Role.HOST or not _joined:
		return
	in_game = false
	lobby["state"] = 0
	_mq.publish(_topic_all(), pack([Msg.TOLOBBY]))
	_publish_room()
	_broadcast_lobby()


func _host_handle(a: Array) -> void:
	var t: int = a[0]
	match t:
		Msg.HELLO:
			if a.size() < 5:
				return
			var sid := str(a[1])
			if sid.length() > 40:
				return
			if int(a[3]) != VERSION:
				_mq.publish(_topic_sid(sid), pack([Msg.WELCOME, false, "Unterschiedliche Spielversionen", -1, {}]))
				return
			if _clients.has(sid):
				_clients[sid]["seen"] = _now()
				_mq.publish(_topic_sid(sid), pack([Msg.WELCOME, true, "", int(_clients[sid]["id"]), lobby]))
				return
			if int(lobby["state"]) == 1:
				_mq.publish(_topic_sid(sid), pack([Msg.WELCOME, false, "Die Runde läuft schon.", -1, {}]))
				return
			var humans := (lobby["players"] as Array).size() - int(lobby["bots"])
			if humans >= MAX_PLAYERS:
				_mq.publish(_topic_sid(sid), pack([Msg.WELCOME, false, "Das Spiel ist voll (max. 5).", -1, {}]))
				return
			var new_id := 1
			var taken := {}
			for s in _clients:
				taken[int(_clients[s]["id"])] = true
			while taken.has(new_id):
				new_id += 1
			var nm := _unique_name(_clean_name(str(a[2])))
			_clients[sid] = {"id": new_id, "name": nm, "color": -1, "seen": _now()}
			# Farbe nach Wunsch, sonst erste freie (Bots weichen bei Bedarf aus)
			_clients[sid]["color"] = _color_for_new(int(a[4]))
			_rebuild_players()
			_mq.publish(_topic_sid(sid), pack([Msg.WELCOME, true, "", new_id, lobby]))
			_publish_room()
		Msg.PROFILE:
			if a.size() < 4:
				return
			var cl := _client_by_id(int(a[1]))
			if cl.is_empty():
				return
			cl["name"] = _unique_name(_clean_name(str(a[2])), int(a[1]))
			var want := int(a[3])
			if want >= 0 and want < PlayerColors.COUNT and not _human_color_taken(want, int(a[1])):
				cl["color"] = want
			cl["seen"] = _now()
			_rebuild_players()
		Msg.CART:
			if a.size() >= 12:
				var cl2 := _client_by_id(int(a[1]))
				if not cl2.is_empty():
					cl2["seen"] = _now()
					cart_received.emit(a)
		Msg.IMPACT:
			if a.size() >= 3:
				impact_received.emit(int(a[1]), float(a[2]))
		Msg.PING:
			if a.size() >= 3:
				var cl3 := _client_by_id(int(a[1]))
				if not cl3.is_empty():
					cl3["seen"] = _now()
					for s in _clients:
						if _clients[s] == cl3:
							_mq.publish(_topic_sid(s), pack([Msg.PONG, a[2]]))
		Msg.BYE:
			if a.size() >= 2:
				_remove_client(int(a[1]))


func _client_by_id(id: int) -> Dictionary:
	for s in _clients:
		if int(_clients[s]["id"]) == id:
			return _clients[s]
	return {}


func _remove_client(id: int) -> void:
	for s in _clients.keys():
		if int(_clients[s]["id"]) == id:
			_clients.erase(s)
			client_left.emit(id)
			if not in_game:
				_rebuild_players()
				_publish_room()
			return


func _clean_name(n: String) -> String:
	var s := n.strip_edges().substr(0, 14)
	return s if s != "" else "Fahrer"


func _unique_name(n: String, except_id: int = -99) -> String:
	var names := {}
	names[_host_name.to_lower()] = true
	for s in _clients:
		if int(_clients[s]["id"]) != except_id:
			names[str(_clients[s]["name"]).to_lower()] = true
	for b in _bot_order:
		names[b.to_lower()] = true
	var out := n
	var k := 2
	while names.has(out.to_lower()):
		out = "%s %d" % [n.substr(0, 11), k]
		k += 1
	return out


func _human_color_taken(c: int, except_id: int) -> bool:
	if except_id != 0 and _host_color == c:
		return true
	for s in _clients:
		if int(_clients[s]["id"]) != except_id and int(_clients[s]["color"]) == c:
			return true
	return false


func _color_for_new(preferred: int) -> int:
	if preferred >= 0 and preferred < PlayerColors.COUNT and not _human_color_taken(preferred, -1):
		return preferred
	for c in PlayerColors.COUNT:
		if not _human_color_taken(c, -1):
			return c
	return 0


# --- Mitspieler ------------------------------------------------------------------

func join_game(code_in: String) -> void:
	_reset()
	role = Role.CLIENT
	code = code_in.strip_edges().to_upper()
	if code.length() != 6 or _server_for(code[0]).is_empty():
		role = Role.OFFLINE
		join_result.emit(false, "Der Spielcode ist ungültig.")
		return
	_letter = code[0]
	_sid = "%d%d" % [randi() % 100000000, Time.get_ticks_msec() % 1000]
	var ok := false
	for attempt in 2:
		ok = await _connect_mqtt(_letter)
		if ok:
			break
		await get_tree().create_timer(1.0).timeout
	if not ok:
		role = Role.OFFLINE
		join_result.emit(false, "Keine Verbindung zum Server. Ist Port 1883 gesperrt?")
		return
	_mq.subscribe(_topic_all())
	_mq.subscribe(_topic_sid(_sid))
	_welcome_result = {}
	var reason := "Keine Antwort vom Host. Stimmt der Spielcode?"
	for attempt in 3:
		_mq.publish(_topic_up(), pack([Msg.HELLO, _sid, Settings.player_name, VERSION, Settings.color_index]))
		var waited := 0.0
		while waited < 7.0 and _welcome_result.is_empty():
			await get_tree().process_frame
			waited += get_process_delta_time()
			if role != Role.CLIENT:
				return
		if not _welcome_result.is_empty():
			break
	if _welcome_result.is_empty():
		_leave_internal("")
		join_result.emit(false, reason)
		return
	if not bool(_welcome_result["ok"]):
		var why := str(_welcome_result["reason"])
		_leave_internal("")
		join_result.emit(false, why)
		return
	my_id = int(_welcome_result["id"])
	_joined = true
	_last_host_msg = _now()
	join_result.emit(true, "")


func _client_handle(a: Array) -> void:
	_last_host_msg = _now()
	match int(a[0]):
		Msg.WELCOME:
			if a.size() >= 5 and _welcome_result.is_empty():
				_welcome_result = {"ok": bool(a[1]), "reason": str(a[2]), "id": int(a[3])}
				if bool(a[1]) and a[4] is Dictionary:
					lobby = a[4]
					lobby_changed.emit()
		Msg.LOBBY:
			if a.size() >= 2 and a[1] is Dictionary and _joined:
				lobby = a[1]
				lobby_changed.emit()
		Msg.START:
			if a.size() >= 2 and a[1] is Dictionary and _joined:
				var cfg: Dictionary = a[1]
				var sid := int(cfg.get("start_id", -1))
				if sid != _last_start_id:
					_last_start_id = sid
					game_config = cfg
					in_game = true
					game_start.emit(cfg)
		Msg.SNAP:
			if in_game:
				snapshot_received.emit(a)
		Msg.EVENT:
			if in_game:
				event_received.emit(a)
		Msg.RESULT:
			if a.size() >= 2 and a[1] is Dictionary:
				result_received.emit(a[1])
		Msg.TOLOBBY:
			if in_game:
				in_game = false
				returned_to_lobby.emit()


func _on_message(topic: String, payload: PackedByteArray) -> void:
	var a := unpack(payload)
	if a.is_empty():
		return
	if role == Role.HOST and topic == _topic_up():
		_host_handle(a)
	elif role == Role.CLIENT and (topic == _topic_all() or topic == _topic_sid(_sid)):
		_client_handle(a)


func _send_up(a: Array) -> void:
	if _mq != null and _mq.is_connected_mqtt:
		_mq.publish(_topic_up(), pack(a))


# --- Spiel-Nachrichten --------------------------------------------------------------

func send_cart_state(a: Array) -> void:  # Mitspieler -> Host
	if role == Role.CLIENT and _joined:
		_send_up(a)


func send_impact(strength: float) -> void:
	if role == Role.CLIENT and _joined:
		_send_up([Msg.IMPACT, my_id, strength])


func broadcast_snapshot(a: Array) -> void:  # Host -> alle
	if role == Role.HOST and _joined:
		_mq.publish(_topic_all(), pack(a))


func broadcast_result(result: Dictionary) -> void:
	if role == Role.HOST and _joined:
		_mq.publish(_topic_all(), pack([Msg.RESULT, result]))


func send_event(id: int, a: Array) -> void:  # Host -> einer
	if role != Role.HOST or not _joined:
		return
	for s in _clients:
		if int(_clients[s]["id"]) == id:
			_mq.publish(_topic_sid(s), pack(a))
			return


func is_online() -> bool:
	return role != Role.OFFLINE and _joined


# --- Verlassen / Aufräumen -----------------------------------------------------------------

func leave() -> void:
	if role == Role.CLIENT and _joined and _mq != null:
		_send_up([Msg.BYE, my_id])
	elif role == Role.HOST and _joined and _mq != null:
		_mq.publish(_topic_room(code), PackedByteArray(), true)
	_leave_internal("")


func _leave_internal(reason: String) -> void:
	var was := role
	if _mq != null:
		_mq.close()
		_mq.queue_free()
		_mq = null
	role = Role.OFFLINE
	_joined = false
	in_game = false
	_clients.clear()
	lobby = {}
	if was != Role.OFFLINE and reason != "":
		left.emit(reason)


func _reset() -> void:
	_leave_internal("")
	code = ""
	_last_start_id = -1
	_welcome_result = {}
	game_config = {}


func _process(delta: float) -> void:
	if role == Role.HOST and _joined:
		_t_room += delta
		_t_lobby += delta
		if _t_room >= 4.0:
			_publish_room()
		if _t_lobby >= 1.5 and not in_game:
			_broadcast_lobby()
		if _start_repeats > 0:
			_t_start += delta
			if _t_start >= 0.4:
				_t_start = 0.0
				_start_repeats -= 1
				_mq.publish(_topic_all(), pack([Msg.START, game_config]))
		# Mitspieler, die sich nicht mehr melden
		for s in _clients.keys():
			if _now() - float(_clients[s]["seen"]) > 10.0:
				_remove_client(int(_clients[s]["id"]))
	elif role == Role.CLIENT and _joined:
		_t_ping += delta
		if _t_ping >= 2.0:
			_t_ping = 0.0
			_send_up([Msg.PING, my_id, _now()])
		if _now() - _last_host_msg > 10.0:
			_leave_internal("Der Host antwortet nicht mehr.")
	if not _browsers.is_empty():
		_t_browse += delta
		if _t_browse >= 1.0:
			_t_browse = 0.0
			_emit_rooms()


# --- Liste offener Spiele ------------------------------------------------------------------

func start_browse() -> void:
	stop_browse()
	_rooms.clear()
	var letters: Array = ["L"] if broker_override != "" else ["H", "E", "M"]
	for letter in letters:
		var srv := _server_for(letter)
		var mq := MqttClient.new()
		add_child(mq)
		mq.message.connect(func(topic: String, payload: PackedByteArray) -> void:
			_on_room_message(letter, topic, payload))
		mq.disconnected.connect(func(_r: String) -> void: pass)
		mq.connect_to(srv[0], int(srv[1]), "dcb-%d" % (randi() % 1000000))
		mq.subscribe("%s/rooms/+" % ROOT)  # nach connect_to: wird beim Verbinden nachgeholt
		_browsers.append(mq)


func stop_browse() -> void:
	for mq in _browsers:
		mq.close()
		mq.queue_free()
	_browsers.clear()


func _on_room_message(_letter_s: String, topic: String, payload: PackedByteArray) -> void:
	var c := topic.get_slice("/", topic.get_slice_count("/") - 1)
	if payload.is_empty():
		_rooms.erase(c)
		return
	var a: Variant = bytes_to_var(payload)
	if a is Array and (a as Array).size() >= 7 and (a as Array)[0] == "v2":
		var arr: Array = a
		_rooms[c] = {"code": c, "host": str(arr[1]), "humans": int(arr[2]), "bots": int(arr[3]),
			"running": int(arr[4]) == 1, "mode": int(arr[5]), "ts": float(arr[6])}


func _emit_rooms() -> void:
	var now := Time.get_unix_time_from_system()
	var list: Array = []
	for c in _rooms:
		if absf(now - float(_rooms[c]["ts"])) < 25.0:
			list.append(_rooms[c])
	rooms_changed.emit(list)
