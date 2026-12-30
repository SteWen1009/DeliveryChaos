class_name Progress
extends RefCounted
## Spielstand auf diesem PC: Wie viele Bomben wurden insgesamt abgeliefert? Danach richtet sich, welche Kopfbedeckungen frei sind.
## Liegt in user://fortschritt.cfg, also nie im Repo oder im ZIP. Neue Spieler fangen bei 0 an.

const FILE := "user://fortschritt.cfg"

static var total: int = 0
static var all_open: bool = false  ## alles frei, egal wie viele Bomben
static var _loaded: bool = false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(FILE) == OK:
		total = maxi(int(cf.get_value("bomben", "gesamt", 0)), 0)
		all_open = bool(cf.get_value("bomben", "alles_frei", false))
	if App.test_mode and OS.get_environment("DC_TOTAL") != "":
		total = int(OS.get_environment("DC_TOTAL"))
		all_open = false


static func delivered() -> int:
	_load()
	return total


## Eine Bombe mehr abgeliefert. Liefert die Kopfbedeckungen, die gerade dadurch frei geworden sind.
static func add() -> Array[int]:
	_load()
	total += 1
	var fresh: Array[int] = []
	if not all_open:
		for i in Hats.LIST.size():
			if int(Hats.LIST[i]["need"]) == total:
				fresh.append(i)
	if not App.test_mode and OS.get_environment("DC_NO_SAVE") == "":
		var cf := ConfigFile.new()
		cf.load(FILE)
		cf.set_value("bomben", "gesamt", total)
		cf.save(FILE)
	return fresh


static func is_open(hat: int) -> bool:
	_load()
	return all_open or total >= int(Hats.LIST[hat]["need"])


static func open_count() -> int:
	var n := 0
	for i in range(1, Hats.LIST.size()):
		n += int(is_open(i))
	return n


## Die nächste Kopfbedeckung, die noch fehlt (0 = alle frei).
static func next_hat() -> int:
	for i in range(1, Hats.LIST.size()):
		if not is_open(i):
			return i
	return 0
