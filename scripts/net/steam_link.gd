class_name SteamLink
extends NetLink
## Lobby und Nachrichten über Steam (GodotSteam). Die Klasse "Steam" wird nur über ihren Namen angesprochen, damit das Spiel
## auch ohne die Erweiterung (z. B. auf dem Mac) startet.
##
## APP_ID 480 ist "Spacewar", Valves offizielles Testspiel: Damit gehen Lobby, Einladungen und Verbindung ohne eigene Steam-Seite.
## Folgen: Steam zeigt "Spacewar" als laufendes Spiel an, und Eingeladene müssen Delivery Chaos schon offen haben, weil Steam sonst
## Spacewar starten würde. Gibt es einmal eine eigene Steam-Seite, muss nur diese Nummer geändert werden.
const APP_ID := 480
const SEND_FAST := 5  ## unzuverlässig, sofort (Positionen)
const SEND_SAFE := 40  ## kommt sicher an, Verbindung wird bei Bedarf neu aufgebaut
const FRIENDS_ONLY := 1
const PRIVATE := 0
const JOIN_ERRORS := {2: "Diese Runde gibt es nicht mehr.", 3: "Du darfst dieser Runde nicht beitreten.", 4: "Die Runde ist schon voll.",
	7: "Dein Steam-Konto ist eingeschränkt und darf keinen Runden beitreten.", 10: "Jemand in der Runde hat dich blockiert.", 11: "Du hast jemanden in der Runde blockiert."}

var _s: Object
var _ok: bool = false
var _why: String = ""
var _lobby: int = 0
var _me: int = 0
var _wanted: Dictionary = {}  ## Daten für die Lobby, die gerade angelegt wird
var _busy: bool = false
var _try: int = 0
var _knocking: Array[int] = []  ## haben uns geschrieben, bevor wir sie in der Lobby gesehen haben
var _pics: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton("Steam"):
		_s = Engine.get_singleton("Steam")
		_s.connect("lobby_created", _on_created)
		_s.connect("lobby_joined", _on_joined)
		_s.connect("lobby_chat_update", _on_members)
		_s.connect("lobby_data_update", _on_data)
		_s.connect("lobby_invite", _on_invite)
		_s.connect("lobby_kicked", func(_l: int, _a: int, _d: int) -> void: _lost("Du bist nicht mehr mit Steam verbunden."))
		_s.connect("join_requested", func(lobby: int, _friend: int) -> void: join_asked.emit(lobby))
		_s.connect("network_messages_session_request", _on_knock)
		_s.connect("persona_state_change", func(_id: int, _flags: int) -> void: friends_changed.emit())
		_s.connect("avatar_loaded", _on_avatar)
	retry()
	# von Steam mit einer Einladung gestartet (geht nur mit eigener Steam-Nummer)
	var args := OS.get_cmdline_args()
	var i := args.find("+connect_lobby")
	if _ok and i >= 0 and i + 1 < args.size():
		join_asked.emit.call_deferred(int(args[i + 1]))


func _process(_dt: float) -> void:
	if not _ok:
		return
	_s.call("run_callbacks")
	if _lobby == 0:
		return
	for m: Dictionary in _s.call("receiveMessagesOnChannel", 0, 128):
		var from := int(m.get("identity", 0))
		if from != 0 and from != _me and members().has(from):
			packet.emit(from, m.get("payload", PackedByteArray()))


func problem() -> String:
	return "" if _ok else _why


func retry() -> void:
	if _ok:
		return
	if _s == null:
		_why = "Auf diesem Computer gibt es den Mehrspieler nicht: Die Steam-Erweiterung läuft nur unter Windows."
		return
	var r: Dictionary = _s.call("steamInitEx", APP_ID, false)
	_ok = int(r.get("status", 1)) == 0 and bool(_s.call("loggedOn"))
	if _ok:
		_me = int(_s.call("getSteamID"))
		_s.call("initRelayNetworkAccess")
		_s.call("setRichPresence", "dc", "1")
		friends_changed.emit()
	elif int(r.get("status", 1)) == 2 or not bool(_s.call("isSteamRunning")):
		_why = "Steam ist nicht offen. Starte Steam, melde dich an und versuch es noch einmal."
	elif int(r.get("status", 1)) == 0:
		_s.call("steamShutdown")
		_why = "Steam ist offline. Geh in Steam online und versuch es noch einmal."
	else:
		_why = "Steam lässt sich nicht verbinden. Starte Steam neu und versuch es noch einmal."


# --- Lobby -----------------------------------------------------------------------

func host(max_players: int, data: Dictionary) -> void:
	if not _ok or _busy:
		return
	leave()
	_busy = true
	_wanted = data
	_s.call("createLobby", PRIVATE if App.test_mode else FRIENDS_ONLY, max_players)
	_watchdog()


func join(lobby: int) -> void:
	if not _ok or _busy or lobby == _lobby:
		return
	leave()
	_busy = true
	_wanted = {}
	_s.call("joinLobby", lobby)
	_watchdog()


## Steam antwortet nicht: nach einer Weile aufgeben, statt ewig zu warten.
func _watchdog() -> void:
	_try += 1
	var n := _try
	await get_tree().create_timer(15.0, true, false, true).timeout
	if _busy and n == _try:
		_busy = false
		failed.emit("Steam antwortet nicht. Versuch es gleich noch einmal.")


func leave() -> void:
	if _lobby == 0:
		return
	for id in members():
		if id != _me:
			_s.call("closeSessionWithUser", id)
	_s.call("leaveLobby", _lobby)
	_lobby = 0
	_knocking.clear()


func _lost(reason: String) -> void:
	if _lobby != 0:
		leave()
		closed.emit(reason)


func _on_created(result: int, lobby: int) -> void:
	if result != 1:
		_busy = false
		failed.emit("Steam konnte die Runde nicht anlegen. Versuch es gleich noch einmal.")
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
		failed.emit(JOIN_ERRORS.get(response, "Beitreten hat nicht geklappt. Versuch es noch einmal."))
		return
	_lobby = lobby
	opened.emit()


func _on_members(lobby: int, _who: int, _by: int, _state: int) -> void:
	if lobby != _lobby:
		return
	for id in _knocking.duplicate():
		if members().has(id):
			_knocking.erase(id)
			_s.call("acceptSessionWithUser", id)
	changed.emit()


func _on_data(_success: int, lobby: int, _member: int) -> void:
	if lobby == _lobby:
		changed.emit()
	else:
		friends_changed.emit()


func _on_invite(inviter: int, lobby: int, game: int) -> void:
	if (game & 0xFFFFFF) == APP_ID and lobby != _lobby:
		invited.emit(lobby, str(_s.call("getFriendPersonaName", inviter)))


## Jemand will uns Nachrichten schicken: nur Leute aus der eigenen Lobby.
func _on_knock(id: int) -> void:
	if _lobby != 0 and members().has(id):
		_s.call("acceptSessionWithUser", id)
	elif not _knocking.has(id):
		_knocking.append(id)


func lobby_id() -> int:
	return _lobby


func my_id() -> int:
	return _me


func owner_id() -> int:
	return int(_s.call("getLobbyOwner", _lobby)) if _lobby != 0 else 0


func members() -> Array[int]:
	var out: Array[int] = []
	if _lobby != 0:
		for i in int(_s.call("getNumLobbyMembers", _lobby)):
			out.append(int(_s.call("getLobbyMemberByIndex", _lobby, i)))
	return out


func set_data(key: String, value: String) -> void:
	if _lobby != 0:
		_s.call("setLobbyData", _lobby, key, value)


func get_data(key: String) -> String:
	return str(_s.call("getLobbyData", _lobby, key)) if _lobby != 0 else ""


func set_mine(key: String, value: String) -> void:
	if _lobby != 0:
		_s.call("setLobbyMemberData", _lobby, key, value)


func get_of(id: int, key: String) -> String:
	return str(_s.call("getLobbyMemberData", _lobby, id, key)) if _lobby != 0 else ""


func send(to: int, data: PackedByteArray, reliable: bool) -> void:
	if _lobby != 0:
		_s.call("sendMessageToUser", to, data, SEND_SAFE if reliable else SEND_FAST, 0)


# --- Freunde -----------------------------------------------------------------------

func friends() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _ok:
		return out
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


func invite(friend: int) -> bool:
	return _lobby != 0 and bool(_s.call("inviteUserToLobby", _lobby, friend))


func ask_picture(id: int) -> void:
	if _pics.has(id):
		picture.emit(id, _pics[id])
	elif _ok:
		_s.call("getPlayerAvatar", 2, id)


func _on_avatar(id: int, size: int, data: PackedByteArray) -> void:
	if size <= 0 or data.size() != size * size * 4:
		return
	_pics[id] = ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data))
	picture.emit(id, _pics[id])


func _exit_tree() -> void:
	if _ok:
		leave()
		_s.call("steamShutdown")
		_ok = false
