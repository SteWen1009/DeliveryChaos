class_name NetLink
extends Node
## Verbindung zu den Mitspielern: eine Lobby mit gemeinsamen Daten und direkte Nachrichten zwischen allen.
## SteamLink macht das über Steam, RelayLink über ein kleines Testprogramm auf dem eigenen PC (nur für Tests).

signal opened  ## ich bin jetzt in einer Lobby
signal failed(reason: String)
signal closed(reason: String)
signal changed  ## Mitglieder oder Daten der Lobby haben sich geändert
signal packet(from: int, data: PackedByteArray)
signal invited(lobby: int, from_name: String)
signal join_asked(lobby: int)  ## in Steam auf "Beitreten" geklickt
signal friends_changed
signal picture(id: int, tex: Texture2D)


## "" = bereit, sonst der Grund, warum es gerade nicht geht.
func problem() -> String:
	return "Der Mehrspieler braucht Steam."


## Noch einmal versuchen, sich anzumelden.
func retry() -> void:
	pass


func host(_max_players: int, _data: Dictionary) -> void:
	pass


func join(_lobby: int) -> void:
	pass


func leave() -> void:
	pass


func lobby_id() -> int:
	return 0


func my_id() -> int:
	return 0


func owner_id() -> int:
	return 0


func members() -> Array[int]:
	return []


func set_data(_key: String, _value: String) -> void:
	pass


func get_data(_key: String) -> String:
	return ""


## Eigene Angaben, die alle in der Lobby sehen.
func set_mine(_key: String, _value: String) -> void:
	pass


func get_of(_id: int, _key: String) -> String:
	return ""


func send(_to: int, _data: PackedByteArray, _reliable: bool) -> void:
	pass


## Freunde, die online sind: {id, name, lobby (offene Runde oder 0), playing (hat das Spiel offen)}
func friends() -> Array[Dictionary]:
	return []


func invite(_friend: int) -> bool:
	return false


func ask_picture(_id: int) -> void:
	pass
