extends Node
## Autoload "Online": gemeinsame Bestenliste im Internet (Firebase Realtime Database, Regeln in server/database.rules.json).
##  - Beim Start, nach jeder Runde und beim Öffnen der Bestenliste wird abgeglichen: Liste holen, bessere eigene Ergebnisse hochladen.
##  - Ohne Internet läuft alles lokal weiter; das Ergebnis geht beim nächsten Abgleich hinaus.
##  - Ein Name gehört dem, der ihn zuerst benutzt. Beweis ist ein zufälliges Geheimnis, das nur auf diesem Rechner liegt.
## Hochgeladen werden nur Name, Bomben, Punkte, Zeit und Rundenzahl.

signal updated

const URL := "https://delivery-chaos-bomben-default-rtdb.europe-west1.firebasedatabase.app"
const FILE := "user://online.cfg"
const MAX_ROWS := 500

enum State { OFF, WAITING, ONLINE, OFFLINE }
enum Claim { OK, TAKEN, OFFLINE }

var state: State = State.OFF

var _url: String = URL
var _secret: String = ""
var _lists: Dictionary = {}    ## Karte -> Name (klein) -> Eintrag
var _claims: Dictionary = {}   ## Name (klein) -> Claim, für diese Sitzung
var _busy: bool = false
var _again: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Tests dürfen nie etwas hochladen (außer ausdrücklich mit DC_ONLINE=1)
	if (App.test_mode or OS.get_environment("DC_NO_SAVE") != "") and OS.get_environment("DC_ONLINE") == "":
		return
	if OS.get_environment("DC_ONLINE") == "offline":  # Test: Server nicht erreichbar
		_url = "http://127.0.0.1:9"
	state = State.WAITING
	var cf := ConfigFile.new()
	cf.load(FILE)
	_secret = str(cf.get_value("online", "secret", ""))
	for i in Maps.LIST.size():
		var saved: Variant = cf.get_value("listen", str(Maps.LIST[i]["id"]), {})
		_lists[i] = saved if saved is Dictionary else {}
	if _secret.length() != 32:
		_secret = Crypto.new().generate_random_bytes(16).hex_encode()
		_save()
	refresh()


func enabled() -> bool:
	return state != State.OFF


func list(map: int) -> Dictionary:
	return _lists.get(map, {})


## Der Name gehört im Netz schon jemand anderem.
func is_taken(key: String) -> bool:
	return _claims.get(key, Claim.OK) == Claim.TAKEN


func status_text() -> String:
	match state:
		State.WAITING: return "Verbinde …"
		State.ONLINE: return "Online: alle Spieler, alle Rechner"
		State.OFFLINE: return "Keine Verbindung. Das ist der letzte bekannte Stand, dein Ergebnis wird später hochgeladen."
	return ""


## Abgleichen. Läuft schon einer, folgt danach noch ein Durchgang.
func refresh() -> void:
	if state == State.OFF:
		return
	if _busy:
		_again = true
		return
	_busy = true
	var ok := true
	for map in Maps.LIST.size():
		ok = ok and await _pull(map)
	if ok:
		if Settings.name_set:
			await claim(Settings.player_name)
		for map in Maps.LIST.size():
			if await _push(map):
				await _pull(map)
	state = State.ONLINE if ok else State.OFFLINE
	_busy = false
	updated.emit()
	if _again:
		_again = false
		refresh()


## Namen reservieren.
func claim(player_name: String) -> Claim:
	if state == State.OFF:
		return Claim.OK
	var key := Leaderboard.key_of(player_name)
	if _claims.get(key, Claim.OFFLINE) == Claim.OK:
		return Claim.OK
	var r := await _send(HTTPClient.METHOD_PATCH, "/.json?print=silent", {"owners/" + key: _proof()})
	var code: int = r[0]
	var c := Claim.OK if code == 200 or code == 204 else (Claim.TAKEN if code == 401 or code == 403 else Claim.OFFLINE)
	_claims[key] = c
	return c


func _proof() -> Dictionary:
	return {"k": _secret, "t": {".sv": "timestamp"}}


func _pull(map: int) -> bool:
	var r := await _send(HTTPClient.METHOD_GET, "/scores/%s.json?orderBy=%%22d%%22&limitToLast=%d" % [Maps.LIST[map]["id"], MAX_ROWS])
	if int(r[0]) != 200:
		return false
	var entries := {}
	if r[1] is Dictionary:
		var data: Dictionary = r[1]
		for key: String in data:
			var e: Variant = data[key]
			if e is Dictionary and e.has_all(["n", "d", "p", "z", "r", "w"]):
				entries[key] = {"name": str(e["n"]), "deliveries": int(e["d"]), "points": int(e["p"]), "time": float(e["z"]),
					"rounds": int(e["r"]), "when": float(e["w"]) / 1000.0}
	_lists[map] = entries
	_save()
	return true


## Eigene Ergebnisse hochladen, die besser sind als das, was online steht.
func _push(map: int) -> bool:
	var sent := false
	var local := Leaderboard.local(map).duplicate(true)
	for key: String in local:
		var e: Dictionary = local[key]
		var o: Dictionary = list(map).get(key, {})
		if int(e["deliveries"]) < 1:
			continue
		if not o.is_empty():
			var same := int(e["deliveries"]) == int(o["deliveries"]) and int(e["points"]) == int(o["points"])
			if not Leaderboard.beats(e, o) and not (same and int(e["rounds"]) > int(o["rounds"])):
				continue
		if await claim(str(e["name"])) != Claim.OK:
			continue
		var r := await _send(HTTPClient.METHOD_PATCH, "/.json?print=silent", {
			"owners/" + key: _proof(),
			"scores/%s/%s" % [Maps.LIST[map]["id"], key]: {"n": e["name"], "d": e["deliveries"], "p": e["points"],
				"z": snappedf(float(e["time"]), 0.1), "r": e["rounds"], "w": {".sv": "timestamp"}},
		})
		sent = sent or int(r[0]) == 200 or int(r[0]) == 204
	return sent


## Rückgabe: [HTTP-Code (0 = keine Verbindung), Daten]
func _send(method: HTTPClient.Method, path: String, body: Variant = null) -> Array:
	var http := HTTPRequest.new()
	http.timeout = 5.0
	add_child(http)
	var err := http.request(_url + path, ["Content-Type: application/json"], method, "" if body == null else JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return [0, null]
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return [0, null]
	return [int(res[1]), JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8()) if method == HTTPClient.METHOD_GET else null]


func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("online", "secret", _secret)
	for i in Maps.LIST.size():
		cf.set_value("listen", str(Maps.LIST[i]["id"]), list(i))
	cf.save(FILE)
