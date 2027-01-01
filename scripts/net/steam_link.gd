class_name SteamLink
extends NetLink
## Lobby und Nachrichten über Steam. Mit Steam selbst spricht nur der Helfer (steam_host.gd), ein zweiter, unsichtbarer Prozess:
## Sonst hielte Steam das Spielfenster für "Spacewar" und würde den Controller abfangen. Hier wird er gestartet, bekommt Aufträge
## und meldet, was sich tut; der letzte Stand der Lobby liegt in _state.

const Pipe := preload("res://scripts/net/pipe.gd")
const FRIENDS_ONLY := 1
const PRIVATE := 0
const START_LIMIT := 25000  ## so lange (ms) darf der Helfer zum Starten brauchen
const WAITING := "Steam wird verbunden …"
const BROKEN := "Steam lässt sich nicht verbinden. Starte Steam neu und versuch es noch einmal."

var _server: TCPServer
var _pipe: Pipe
var _trusted: bool = false  ## das am anderen Ende ist wirklich unser Helfer
var _token: String = ""
var _since: int = 0
var _ok: bool = false
var _why: String = WAITING
var _lobby: int = 0
var _me: int = 0
var _state: Dictionary = {}
var _busy: bool = false
var _list: Array[Dictionary] = []
var _asked: int = -10000
var _pics: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	retry()


func problem() -> String:
	return "" if _ok else _why


func retry() -> void:
	if _ok or _server != null or _pipe != null:
		return
	if not Engine.has_singleton("Steam"):
		_why = "Auf diesem Computer gibt es den Mehrspieler nicht: Die Steam-Erweiterung läuft nur unter Windows."
		return
	_why = WAITING
	_server = TCPServer.new()
	if _server.listen(0, "127.0.0.1") != OK:
		_end(BROKEN)
		return
	_token = Crypto.new().generate_random_bytes(16).hex_encode()
	_since = Time.get_ticks_msec()
	var args := PackedStringArray(["--headless", "--log-file", OS.get_user_data_dir().path_join("logs/steam.log")])
	if not OS.has_feature("template"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://").trim_suffix("/")])
	args.append_array(["--", "--steam-helper", str(_server.get_local_port()), _token])
	if OS.create_process(OS.get_executable_path(), args) <= 0:
		_end(BROKEN)


## Verbindung zum Helfer beenden. Er merkt das und hört von selbst auf.
func _end(why: String) -> void:
	if _pipe != null:
		_pipe.tcp.disconnect_from_host()
	if _server != null:
		_server.stop()
	_pipe = null
	_server = null
	_trusted = false
	_why = why
	var was_in := _lobby != 0
	var was_busy := _busy
	_ok = false
	_busy = false
	_lobby = 0
	_list.clear()
	if was_in:
		closed.emit(why)
	elif was_busy:
		failed.emit(why)
	friends_changed.emit()


func _process(_dt: float) -> void:
	if _pipe == null:
		if _server != null:
			if _server.is_connection_available():
				var tcp := _server.take_connection()
				tcp.set_no_delay(true)
				_pipe = Pipe.new(tcp)
			elif Time.get_ticks_msec() - _since > START_LIMIT:
				_end(BROKEN)
		return
	for m in _pipe.poll():
		if _trusted:
			_got(m)
		elif m.get("t") == "hello" and m.get("token") == _token:
			_trusted = true
			_server.stop()
			_server = null
		else:
			_pipe.tcp.disconnect_from_host()
		if _pipe == null:
			return
	if not _pipe.alive():
		if not _trusted and _server != null:
			_pipe = null  # das war jemand anderes, weiter auf den Helfer warten
		else:
			_end("Du bist nicht mehr mit Steam verbunden." if _ok else BROKEN)


func _got(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"ready":
			if str(m["why"]) != "":
				_end(str(m["why"]))
				return
			_ok = true
			_me = int(m["me"])
			friends_changed.emit()
			# von Steam mit einer Einladung gestartet (geht nur mit eigener Steam-Nummer)
			var args := OS.get_cmdline_args()
			var i := args.find("+connect_lobby")
			if i >= 0 and i + 1 < args.size():
				join_asked.emit.call_deferred(int(args[i + 1]))
		"opened":
			if not _busy:
				_pipe.send({"t": "leave"})  # kam erst nach dem Aufgeben
				return
			_busy = false
			_lobby = int(m["lobby"])
			_state = m
			opened.emit()
		"lobby":
			if int(m["lobby"]) == _lobby:
				_state = m
				changed.emit()
		"pkt":
			if int(m["lobby"]) == _lobby:
				packet.emit(int(m["from"]), m["d"])
		"failed":
			_busy = false
			failed.emit(str(m["why"]))
		"closed":
			if _lobby != 0:
				_lobby = 0
				closed.emit(str(m["why"]))
		"invited":
			if int(m["lobby"]) != _lobby:
				invited.emit(int(m["lobby"]), str(m["name"]))
		"ask":
			join_asked.emit(int(m["lobby"]))
		"stir":
			_asked = -10000
			friends_changed.emit()
		"friends":
			var l: Array[Dictionary] = []
			l.assign(m["list"])
			if l != _list:
				_list = l
				friends_changed.emit()
		"pic":
			var size := int(m["size"])
			_pics[m["id"]] = ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, m["d"]))
			picture.emit(int(m["id"]), _pics[m["id"]])


# --- Lobby -----------------------------------------------------------------------

func host(max_players: int, data: Dictionary) -> void:
	if not _ok or _busy:
		return
	_lobby = 0
	_busy = true
	_pipe.send({"t": "host", "type": PRIVATE if App.test_mode else FRIENDS_ONLY, "max": max_players, "data": data})


func join(lobby: int) -> void:
	if not _ok or _busy or lobby == _lobby:
		return
	_lobby = 0
	_busy = true
	_pipe.send({"t": "join", "lobby": lobby})


func leave() -> void:
	if _lobby != 0:
		_lobby = 0
		_pipe.send({"t": "leave"})


func lobby_id() -> int:
	return _lobby


func my_id() -> int:
	return _me


func owner_id() -> int:
	return int(_state.get("owner", 0)) if _lobby != 0 else 0


func members() -> Array[int]:
	var out: Array[int] = []
	if _lobby != 0:
		out.assign(_state.get("members", []))
	return out


func set_data(key: String, value: String) -> void:
	if _lobby != 0:
		(_state["data"] as Dictionary)[key] = value
		_pipe.send({"t": "data", "k": key, "v": value})


func get_data(key: String) -> String:
	return str((_state["data"] as Dictionary).get(key, "")) if _lobby != 0 else ""


func set_mine(key: String, value: String) -> void:
	if _lobby != 0:
		_pipe.send({"t": "mine", "k": key, "v": value})


func get_of(id: int, key: String) -> String:
	return str(((_state["mine"] as Dictionary).get(id, {}) as Dictionary).get(key, "")) if _lobby != 0 else ""


func send(to: int, data: PackedByteArray, reliable: bool) -> void:
	if _lobby != 0:
		_pipe.send({"t": "send", "lobby": _lobby, "to": to, "d": data, "r": reliable})


# --- Freunde -----------------------------------------------------------------------

## Der letzte bekannte Stand; gleichzeitig wird ein neuer geholt (meldet sich mit friends_changed, wenn sich etwas geändert hat).
func friends() -> Array[Dictionary]:
	if _ok and Time.get_ticks_msec() - _asked > 1000:
		_asked = Time.get_ticks_msec()
		_pipe.send({"t": "friends"})
	return _list.duplicate(true)


func invite(friend: int) -> bool:
	if _lobby == 0:
		return false
	_pipe.send({"t": "invite", "to": friend})
	return true


func ask_picture(id: int) -> void:
	if _pics.has(id):
		picture.emit(id, _pics[id])
	elif _ok:
		_pipe.send({"t": "pic", "id": id})


func _exit_tree() -> void:
	if _pipe != null:
		_pipe.tcp.disconnect_from_host()
