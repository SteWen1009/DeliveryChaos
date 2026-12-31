class_name RelayLink
extends NetLink
## Ersatz für Steam in den automatischen Tests: tools/lobby_test.py spielt Lobby und Leitung (mit Verzögerung und Aussetzern).
## Start mit "--relay <port> --relay-id <nummer>" hinter dem "--".

var port: int = 0
var id: int = 1

var _tcp := StreamPeerTCP.new()
var _buf := PackedByteArray()
var _lobby: int = 0
var _state: Dictionary = {}
var _friends: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tcp.connect_to_host("127.0.0.1", port)
	while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		_tcp.poll()
		OS.delay_msec(2)
	_tcp.set_no_delay(true)
	_put({"t": "hello", "id": id, "name": L.t("Freund %d") % id})


func _put(d: Dictionary) -> void:
	_tcp.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())


func _process(_dt: float) -> void:
	_tcp.poll()
	var n := _tcp.get_available_bytes()
	if n > 0:
		_buf.append_array(_tcp.get_data(n)[1])
	while true:
		var i := _buf.find(10)
		if i < 0:
			break
		var line := _buf.slice(0, i).get_string_from_utf8()
		_buf = _buf.slice(i + 1)
		_got(JSON.parse_string(line))


func _got(d: Dictionary) -> void:
	match str(d["t"]):
		"joined":
			_lobby = int(d["lobby"])
			_state = d
			opened.emit()
		"failed":
			failed.emit(str(d["why"]))
		"lobby":
			_state = d
			changed.emit()
		"pkt":
			packet.emit(int(d["from"]), Marshalls.base64_to_raw(str(d["d"])))
		"invited":
			invited.emit(int(d["lobby"]), str(d["name"]))
		"friends":
			_friends.clear()
			for f: Dictionary in d["list"]:
				_friends.append({"id": int(f["id"]), "name": str(f["name"]), "playing": true, "lobby": int(f["lobby"])})
			friends_changed.emit()


func problem() -> String:
	return "" if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED else "Testprogramm nicht erreichbar."


func host(max_players: int, data: Dictionary) -> void:
	_put({"t": "host", "max": max_players, "data": data})


func join(lobby: int) -> void:
	_put({"t": "join", "lobby": lobby})


func leave() -> void:
	if _lobby != 0:
		_put({"t": "leave"})
	_lobby = 0


func lobby_id() -> int:
	return _lobby


func my_id() -> int:
	return id


func owner_id() -> int:
	return int(_state.get("owner", 0)) if _lobby != 0 else 0


func members() -> Array[int]:
	var out: Array[int] = []
	if _lobby != 0:
		for m: Variant in _state.get("members", []):
			out.append(int(m))
	return out


func set_data(key: String, value: String) -> void:
	_put({"t": "data", "k": key, "v": value})


func get_data(key: String) -> String:
	return str((_state.get("data", {}) as Dictionary).get(key, ""))


func set_mine(key: String, value: String) -> void:
	_put({"t": "mine", "k": key, "v": value})


func get_of(who: int, key: String) -> String:
	return str(((_state.get("mine", {}) as Dictionary).get(str(who), {}) as Dictionary).get(key, ""))


func send(to: int, data: PackedByteArray, reliable: bool) -> void:
	_put({"t": "send", "to": to, "d": Marshalls.raw_to_base64(data), "r": reliable})


func friends() -> Array[Dictionary]:
	return _friends


func invite(friend: int) -> bool:
	_put({"t": "invite", "to": friend})
	return true


func ask_picture(who: int) -> void:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color.from_hsv(fposmod(who * 0.27, 1.0), 0.6, 0.8))
	picture.emit.call_deferred(who, ImageTexture.create_from_image(img))
