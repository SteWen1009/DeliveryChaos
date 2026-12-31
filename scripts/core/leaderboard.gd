class_name Leaderboard
extends RefCounted
## Bestenlisten, eine je Karte: Wie viele Bomben bis zur ersten Explosion? Jeder Fahrername ist eine eigene Person mit
## ihrem besten Ergebnis. Die eigenen Ergebnisse liegen lokal in user:// (Dateiname in Maps.LIST), nie im Repo;
## angezeigt werden sie zusammen mit der gemeinsamen Liste aus dem Netz (Autoload Online).
## Groß-/Kleinschreibung zählt nicht als anderer Name.

## Karte -> Name (klein) -> {name, deliveries, points, time, rounds, when}  (when = Zeitpunkt des besten Ergebnisses)
static var _boards: Dictionary = {}


## Schlüssel eines Namens: klein geschrieben, ohne die Zeichen, die in der Datenbank nicht erlaubt sind.
static func key_of(player_name: String) -> String:
	var k := player_name.strip_edges().to_lower()
	for c in [".", "$", "#", "[", "]", "/"]:
		k = k.replace(c, "_")
	return k


static func _load(map: int) -> Dictionary:
	if _boards.has(map):
		return _boards[map]
	var entries := {}
	_boards[map] = entries
	var cf := ConfigFile.new()
	if cf.load(str(Maps.LIST[map]["board"])) == OK:
		for section in cf.get_sections():
			var e := {
				"name": str(cf.get_value(section, "name", section)),
				"deliveries": int(cf.get_value(section, "deliveries", 0)),
				"points": int(cf.get_value(section, "points", 0)),
				"time": float(cf.get_value(section, "time", 0.0)),
				"rounds": int(cf.get_value(section, "rounds", 1)),
				"when": float(cf.get_value(section, "when", 0.0)),
			}
			entries[key_of(e["name"])] = e
	return entries


static func _save(map: int) -> void:
	# Automatische Tests dürfen die Bestenliste des Spielers nie verändern
	if App.test_mode or OS.get_environment("DC_NO_SAVE") != "":
		return
	var cf := ConfigFile.new()
	var i := 0
	for e: Dictionary in _load(map).values():
		var section := "fahrer%d" % i
		for key in ["name", "deliveries", "points", "time", "rounds", "when"]:
			cf.set_value(section, key, e[key])
		i += 1
	cf.save(str(Maps.LIST[map]["board"]))


## Besser = mehr Lieferungen, dann mehr Punkte, dann früher erreicht.
static func _better(a: Dictionary, b: Dictionary) -> bool:
	if a["deliveries"] != b["deliveries"]:
		return a["deliveries"] > b["deliveries"]
	if a["points"] != b["points"]:
		return a["points"] > b["points"]
	return a["when"] < b["when"]


## Nur die Ergebnisse von diesem Rechner: Name (klein) -> Eintrag
static func local(map: int) -> Dictionary:
	return _load(map)


## Mehr Bomben, oder gleich viele Bomben und mehr Punkte.
static func beats(a: Dictionary, b: Dictionary) -> bool:
	if a["deliveries"] != b["deliveries"]:
		return a["deliveries"] > b["deliveries"]
	return a["points"] > b["points"]


## Liste aus dem Netz, ergänzt um eigene Ergebnisse, die dort noch fehlen oder besser sind.
static func _all(map: int) -> Dictionary:
	var all: Dictionary = Online.list(map).duplicate()
	var mine := _load(map)
	for key: String in mine:
		if not Online.is_taken(key) and (not all.has(key) or beats(mine[key], all[key])):
			all[key] = mine[key]
	return all


## Name war im Netz schon vergeben: eigene Ergebnisse auf den neuen Namen umschreiben.
static func rename(old_name: String, new_name: String) -> void:
	for map in Maps.LIST.size():
		var entries := _load(map)
		var e: Dictionary = entries.get(key_of(old_name), {})
		if e.is_empty():
			continue
		entries.erase(key_of(old_name))
		e["name"] = new_name.strip_edges()
		var there: Dictionary = entries.get(key_of(new_name), {})
		if there.is_empty() or beats(e, there):
			entries[key_of(new_name)] = e
		_save(map)


## Alle Einträge, bester zuerst.
static func sorted(map: int) -> Array:
	var list: Array = _all(map).values()
	list.sort_custom(_better)
	return list


## Platz (1 = erster) eines Namens, 0 wenn nicht in der Liste.
static func rank_of(map: int, player_name: String) -> int:
	var list := sorted(map)
	for i in list.size():
		if key_of(list[i]["name"]) == key_of(player_name):
			return i + 1
	return 0


static func entry_of(map: int, player_name: String) -> Dictionary:
	return _all(map).get(key_of(player_name), {})


## Ergebnis einer Runde eintragen. Rückgabe: {improved, first, best, previous, rank}
static func submit(map: int, player_name: String, deliveries: int, points: int, time: float = 0.0) -> Dictionary:
	var entries := _load(map)
	var key := key_of(player_name)
	var now := Time.get_unix_time_from_system()
	var old: Dictionary = entries.get(key, {})
	var improved := false
	var first := old.is_empty()
	var previous := int(old.get("deliveries", 0))
	if first:
		if deliveries > 0:
			entries[key] = {"name": player_name.strip_edges(), "deliveries": deliveries, "points": points, "time": time, "rounds": 1, "when": now}
			improved = true
	else:
		old["rounds"] = int(old["rounds"]) + 1
		old["name"] = player_name.strip_edges()
		if deliveries > int(old["deliveries"]) or (deliveries == int(old["deliveries"]) and points > int(old["points"])):
			old["deliveries"] = deliveries
			old["points"] = points
			old["time"] = time
			old["when"] = now
			improved = true
	_save(map)
	Online.refresh()
	var e: Dictionary = entries.get(key, {})
	return {"improved": improved, "first": first, "previous": previous, "best": int(e.get("deliveries", 0)),
		"best_points": int(e.get("points", 0)), "rank": rank_of(map, player_name)}


## Tabelle als Oberfläche (für Menü und Ergebnisbild). highlight = Name, der hervorgehoben wird.
static func build_table(map: int, max_rows: int, highlight: String, font_size: int = 22) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var list := sorted(map)
	if list.is_empty():
		v.add_child(UiKit.label("Noch keine Ergebnisse. Fahr eine Runde auf dieser Karte!", font_size, UiKit.MUTED, false,
			HORIZONTAL_ALIGNMENT_CENTER))
		return v
	v.add_child(_row("PLATZ", L.t("FAHRER"), "BOMBEN", "PUNKTE", "ZEIT", "RUNDEN", UiKit.MUTED, font_size - 6, false))
	var shown := mini(max_rows, list.size())
	var my_rank := rank_of(map, highlight)
	for i in shown:
		var e: Dictionary = list[i]
		var rank := i + 1
		# liegt der eigene Platz weiter hinten, ersetzt er die letzte Zeile
		if i == shown - 1 and my_rank > shown:
			rank = my_rank
			e = list[my_rank - 1]
		var mine := key_of(e["name"]) == key_of(highlight)
		var color := UiKit.PAPER
		if rank == 1:
			color = Color(1.0, 0.82, 0.25)
		elif rank == 2:
			color = Color(0.82, 0.86, 0.9)
		elif rank == 3:
			color = Color(0.9, 0.62, 0.38)
		v.add_child(_row("%d." % rank, e["name"], str(e["deliveries"]), str(e["points"]), clock(float(e["time"])), str(e["rounds"]), color, font_size, mine))
	return v


static func clock(sec: float) -> String:
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]


static func _row(a: String, b: String, c: String, d: String, e: String, f: String, color: Color, size: int, mine: bool) -> Control:
	var panel := PanelContainer.new()
	var bg := Color(UiKit.accent(), 0.3) if mine else Color(0.05, 0.09, 0.13, 0.55)
	panel.add_theme_stylebox_override("panel", UiKit.box(bg, 5, 2 if mine else 0, UiKit.accent(), 10.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	panel.add_child(h)
	var widths: Array[float] = [70.0, 236.0, 100.0, 90.0, 84.0, 90.0]
	var texts: Array[String] = [a, b, c, d, e, f]
	for i in 6:
		var l := UiKit.label(texts[i], size, color, true,
			HORIZONTAL_ALIGNMENT_LEFT if i < 2 else HORIZONTAL_ALIGNMENT_RIGHT)
		l.custom_minimum_size = Vector2(widths[i], 0.0)
		l.clip_text = true
		if i == 1:
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # ein Name wie "Hai" bleibt, wie er ist
		h.add_child(l)
	return panel
