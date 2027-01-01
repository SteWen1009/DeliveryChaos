extends RefCounted
## Der Steam-Helfer: dasselbe Programm noch einmal, aber ohne Fenster. Nur er meldet sich bei Steam an (GodotSteam) und reicht
## Lobby, Freunde und Nachrichten an das Spiel weiter (SteamLink, über pipe.gd).
##
## Warum getrennt? Unter der Nummer 480 ("Spacewar") verlangt Steam, dass jeder Controller über Steam Input läuft. Liegt die
## Anmeldung im Spiel selbst, fängt Steam den Controller ab, sobald das Spielfenster vorne ist, und macht Tasten daraus. So kennt
## Steam nur den Helfer, und der Controller bleibt beim Spiel.
##
## Läuft in Boot._init(), bevor das Spiel geladen ist: darf keine Autoloads und keine Klassen benutzen, die welche brauchen.
## Endet von selbst, sobald das Spiel weg ist.

const Pipe := preload("res://scripts/net/pipe.gd")
## "Spacewar", Valves offizielles Testspiel: Damit gehen Lobby, Einladungen und Verbindung ohne eigene Steam-Seite.
## Folgen: Steam zeigt "Spacewar" als laufendes Spiel an, und Eingeladene müssen Delivery Chaos schon offen haben, weil Steam sonst
## Spacewar starten würde. Gibt es einmal eine eigene Steam-Seite, muss nur diese Nummer geändert werden.
const APP_ID := 480
const SEND_FAST := 5  ## unzuverlässig, sofort (Positionen)
const SEND_SAFE := 40  ## kommt sicher an, Verbindung wird bei Bedarf neu aufgebaut
const JAM := 1 << 18  ## hängt das Spiel gerade, fallen Positionen weg
const JOIN_ERRORS := {2: "Diese Runde gibt es nicht mehr.", 3: "Du darfst dieser Runde nicht beitreten.", 4: "Die Runde ist schon voll.",
	7: "Dein Steam-Konto ist eingeschränkt und darf keinen Runden beitreten.", 10: "Jemand in der Runde hat dich blockiert.", 11: "Du hast jemanden in der Runde blockiert."}

var _s: Object
var _pipe: Pipe
var _lobby: int = 0
var _me: int = 0
var _wanted: Dictionary = {}  ## Daten für die Lobby, die gerade angelegt wird
var _busy: bool = false
var _busy_ms: int = 0
var _knocking: Array[int] = []  ## haben uns geschrieben, bevor wir sie in der Lobby gesehen haben


func run(port: int, token: String) -> void:
	var tcp := StreamPeerTCP.new()
	if port <= 0 or tcp.connect_to_host("127.0.0.1", port) != OK:
		return
	var t0 := Time.get_ticks_msec()
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t0 < 10000:
		tcp.poll()
		OS.delay_msec(5)
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	tcp.set_no_delay(true)
	_pipe = Pipe.new(tcp)
	_pipe.send({"t": "hello", "token": token})
	var why := _start()
	_pipe.send({"t": "ready", "why": why, "me": _me})
	while _pipe.alive():
		for m in _pipe.poll():
			if _me != 0:
				_order(m)
		if _me != 0:
			_work()
		OS.delay_msec(2 if _lobby != 0 else 12)
	if _me != 0:
		_leave()
		_s.call("steamShutdown")


func _start() -> String:
	if not Engine.has_singleton("Steam"):
		return "Auf diesem Computer gibt es den Mehrspieler nicht: Die Steam-Erweiterung läuft nur unter Windows."
	_s = Engine.get_singleton("Steam")
	var r: Dictionary = _s.call("steamInitEx", APP_ID, false)
	var status := int(r.get("status", 1))
	if status == 2 or not bool(_s.call("isSteamRunning")):
		return "Steam ist nicht offen. Starte Steam, melde dich an und versuch es noch einmal."
	if status != 0:
		return "Steam lässt sich nicht verbinden. Starte Steam neu und versuch es noch einmal."
	if not bool(_s.call("loggedOn")):
		_s.call("steamShutdown")
		return "Steam ist offline. Geh in Steam online und versuch es noch einmal."
	_s.connect("lobby_created", _on_created)
	_s.connect("lobby_joined", _on_joined)
	_s.connect("lobby_chat_update", _on_members)
	_s.connect("lobby_data_update", _on_data)
	_s.connect("lobby_invite", _on_invite)
	_s.connect("lobby_kicked", func(_l: int, _a: int, _d: int) -> void: _lost("Du bist nicht mehr mit Steam verbunden."))
	_s.connect("join_requested", func(lobby: int, _friend: int) -> void: _pipe.send({"t": "ask", "lobby": lobby}))
	_s.connect("network_messages_session_request", _on_knock)
	_s.connect("persona_state_change", func(_id: int, _flags: int) -> void: _pipe.send({"t": "stir"}))
	_s.connect("avatar_loaded", _on_avatar)
	_me = int(_s.call("getSteamID"))
	_s.call("initRelayNetworkAccess")
	_s.call("setRichPresence", "dc", "1")
	return ""


func _work() -> void:
	_s.call("run_callbacks")
	if _busy and Time.get_ticks_msec() - _busy_ms > 15000:  # Steam antwortet nicht: aufgeben, statt ewig zu warten
		_busy = false
		_pipe.send({"t": "failed", "why": "Steam antwortet nicht. Versuch es gleich noch einmal."})
	if _lobby == 0:
		return
	for m: Dictionary in _s.call("receiveMessagesOnChannel", 0, 128):
		var from := int(m.get("identity", 0))
		if from != 0 and from != _me and _members().has(from) and _pipe.waiting() < JAM:
			_pipe.send({"t": "pkt", "lobby": _lobby, "from": from, "d": m.get("payload", PackedByteArray())})


## Aufträge vom Spiel.
func _order(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"host":
			_leave()
			_begin(m["data"])
			_s.call("createLobby", int(m["type"]), int(m["max"]))
		"join":
			_leave()
			_begin({})
			_s.call("joinLobby", int(m["lobby"]))
		"leave":
			_leave()
		"data":
			if _lobby != 0:
				_s.call("setLobbyData", _lobby, str(m["k"]), str(m["v"]))
				_tell()
		"mine":
			if _lobby != 0:
				_s.call("setLobbyMemberData", _lobby, str(m["k"]), str(m["v"]))
				_tell()
		"send":
			if _lobby != 0 and int(m["lobby"]) == _lobby:
				_s.call("sendMessageToUser", int(m["to"]), m["d"], SEND_SAFE if m["r"] else SEND_FAST, 0)
		"friends":
			_pipe.send({"t": "friends", "list": _friends()})
		"invite":
			if _lobby != 0:
				_s.call("inviteUserToLobby", _lobby, int(m["to"]))
		"pic":
			_s.call("getPlayerAvatar", 2, int(m["id"]))


func _begin(data: Dictionary) -> void:
	_busy = true
	_busy_ms = Time.get_ticks_msec()
	_wanted = data


func _leave() -> void:
	if _lobby == 0:
		return
	for id in _members():
		if id != _me:
			_s.call("closeSessionWithUser", id)
	_s.call("leaveLobby", _lobby)
	_lobby = 0
	_knocking.clear()


func _lost(reason: String) -> void:
	if _lobby != 0:
		_leave()
		_pipe.send({"t": "closed", "why": reason})


## Der ganze Stand der Lobby. Das Spiel fragt nie nach, es benutzt immer den letzten.
func _tell(kind: String = "lobby") -> void:
	var here := _members()
	var mine := {}
	for id in here:
		mine[id] = {"p": str(_s.call("getLobbyMemberData", _lobby, id, "p"))}
	var data := {}
	for k: String in ["dc", "map", "ids"]:
		data[k] = str(_s.call("getLobbyData", _lobby, k))
	_pipe.send({"t": kind, "lobby": _lobby, "owner": int(_s.call("getLobbyOwner", _lobby)), "members": here, "data": data, "mine": mine})


func _members() -> Array[int]:
	var out: Array[int] = []
	if _lobby != 0:
		for i in int(_s.call("getNumLobbyMembers", _lobby)):
			out.append(int(_s.call("getLobbyMemberByIndex", _lobby, i)))
	return out


func _on_created(result: int, lobby: int) -> void:
	if result != 1:
		_busy = false
		_pipe.send({"t": "failed", "why": "Steam konnte die Runde nicht anlegen. Versuch es gleich noch einmal."})
		return
	for k: String in _wanted:
		_s.call("setLobbyData", lobby, k, str(_wanted[k]))


func _on_joined(lobby: int, _perm: int, _locked: bool, response: int) -> void:
	if not _busy:
		if response == 1 and lobby != _lobby:
			_s.call("leaveLobby", lobby)  # kam erst nach dem Aufgeben
		return
	_busy = false
	if response != 1:
		_pipe.send({"t": "failed", "why": JOIN_ERRORS.get(response, "Beitreten hat nicht geklappt. Versuch es noch einmal.")})
		return
	_lobby = lobby
	_tell("opened")


func _on_members(lobby: int, _who: int, _by: int, _state: int) -> void:
	if lobby != _lobby:
		return
	for id in _knocking.duplicate():
		if _members().has(id):
			_knocking.erase(id)
			_s.call("acceptSessionWithUser", id)
	_tell()


func _on_data(_success: int, lobby: int, _member: int) -> void:
	if lobby == _lobby:
		_tell()
	else:
		_pipe.send({"t": "stir"})


func _on_invite(inviter: int, lobby: int, game: int) -> void:
	if (game & 0xFFFFFF) == APP_ID and lobby != _lobby:
		_pipe.send({"t": "invited", "lobby": lobby, "name": str(_s.call("getFriendPersonaName", inviter))})


## Jemand will uns Nachrichten schicken: nur Leute aus der eigenen Lobby.
func _on_knock(id: int) -> void:
	if _lobby != 0 and _members().has(id):
		_s.call("acceptSessionWithUser", id)
	elif not _knocking.has(id):
		_knocking.append(id)


func _friends() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in _s.call("getUserSteamFriends"):
		if int(f.get("status", 0)) <= 0:
			continue
		var id := int(f["id"])
		var g: Dictionary = _s.call("getFriendGamePlayed", id)
		var here := int(g.get("id", 0)) == APP_ID
		if here and str(_s.call("getFriendRichPresence", id, "dc")) != "1":  # Spacewar benutzen auch andere Spiele
			_s.call("requestFriendRichPresence", id)
			here = false
		out.append({"id": id, "name": str(f["name"]), "playing": here, "lobby": int(g.get("lobby", 0)) if here else 0})
	return out


func _on_avatar(id: int, size: int, data: PackedByteArray) -> void:
	if size > 0 and data.size() == size * size * 4:
		_pipe.send({"t": "pic", "id": id, "size": size, "d": data})
