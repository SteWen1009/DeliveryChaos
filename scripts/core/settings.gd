extends Node
## Autoload "Settings": Spielerdaten, Optionen, Eingabebelegung.
## Wird in user://settings.cfg gespeichert.

signal changed

const FILE := "user://settings.cfg"
const QUALITY_NAMES: PackedStringArray = ["Niedrig", "Mittel", "Hoch", "Ultra"]

## Einzeln einstellbare Grafikoptionen: [Schlüssel, Titel, Stufen, Erklärung]
## So kann der Laptop Texturen auf Hoch und Licht auf Niedrig fahren, der PC beides auf Ultra.
const GFX: Array = [
	["tex", "Texturen", ["Niedrig", "Mittel", "Hoch", "Ultra"],
		"Schärfe und Feinheit von Beton, Karton, Metall, Stoff und Haut. Kostet vor allem Grafikspeicher."],
	["detail", "Objekt-Details", ["Niedrig", "Mittel", "Hoch", "Ultra"],
		"Wie voll die Regale sind, wie viel Rauch und Trümmer fliegen."],
	["shadow", "Schatten", ["Niedrig", "Mittel", "Hoch", "Ultra"],
		"Schärfe und Reichweite der Schatten."],
	["gi", "Globale Beleuchtung (SDFGI)", ["Aus", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"Licht prallt von Wänden und Boden ab und färbt die Umgebung. Der größte Look-Sprung, aber teuer."],
	["fog", "Volumennebel", ["Aus", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"Dunst in der Luft: Sonnenstrahlen durch Dach und Regale werden sichtbar."],
	["ao", "Umgebungsverdeckung (SSAO)", ["Aus", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"Dunkle Kontaktschatten in Ecken, unter Regalen und unter dem Wagen."],
	["ssr", "Spiegelungen", ["Aus", "Niedrig", "Mittel", "Hoch"],
		"Pfützen und Metall spiegeln die Umgebung."],
	["bloom", "Bloom (Leuchten)", ["Aus", "An"],
		"Helle Lampen und Leuchtstreifen strahlen leicht aus."],
	["aa", "Kantenglättung", ["Aus", "FXAA", "MSAA 2x", "MSAA 4x", "MSAA 8x"],
		"Glättet Treppenstufen an Kanten. MSAA ist schärfer, aber teurer als FXAA."],
	["res", "Render-Auflösung", ["67 %", "77 %", "87 %", "100 %"],
		"Unter 100 % rechnet das Spiel kleiner und skaliert hoch (FSR). Bringt Bildrate auf schwachen Geräten."],
]

## Was der Spieler im Menü sieht: sechs zusammengefasste Zeilen. Jede Stufe setzt mehrere der Einzelwerte oben.
## sets[i] = Einzelwerte, die Stufe i setzt (Stufen aufsteigend; die Namen stehen in levels).
const GFX_GROUPS: Array = [
	{"title": "Texturen & Details", "levels": ["Niedrig", "Mittel", "Hoch", "Ultra"],
		"hint": "Schärfe von Beton, Karton, Metall und Stoff und wie voll die Regale sind. Höhere Stufen brauchen mehr Grafikspeicher.",
		"sets": [{"tex": 0, "detail": 0}, {"tex": 1, "detail": 1}, {"tex": 2, "detail": 2}, {"tex": 3, "detail": 3}]},
	{"title": "Schatten", "levels": ["Niedrig", "Mittel", "Hoch", "Ultra"],
		"hint": "Schärfe und Reichweite der Schatten. Ab Hoch kommen dunkle Kontaktschatten in Ecken und unter Regalen dazu.",
		"sets": [{"shadow": 0, "ao": 0}, {"shadow": 1, "ao": 0}, {"shadow": 2, "ao": 2}, {"shadow": 3, "ao": 4}]},
	{"title": "Globale Beleuchtung (SDFGI)", "levels": ["Aus", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"hint": "Sonnenlicht prallt von Wänden und Boden ab. Der größte Look-Sprung, aber teuer: auf schwachen Laptops Aus oder Niedrig.",
		"sets": [{"gi": 0}, {"gi": 1}, {"gi": 2}, {"gi": 3}, {"gi": 4}]},
	{"title": "Volumennebel", "levels": ["Aus", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"hint": "Dunst in der Luft: Sonnenstrahlen durch Dach und Regale werden sichtbar. Kostet wenig Leistung.",
		"sets": [{"fog": 0}, {"fog": 1}, {"fog": 2}, {"fog": 3}, {"fog": 4}]},
	{"title": "Reflexionen & Bloom", "levels": ["Aus", "Nur Bloom", "Spiegelung Niedrig", "Spiegelung Mittel", "Spiegelung Hoch"],
		"hint": "Bloom lässt Lampen und Leuchtstreifen strahlen. Spiegelung: Pfützen und Metall spiegeln die Umgebung.",
		"sets": [{"bloom": 0, "ssr": 0}, {"bloom": 1, "ssr": 0}, {"bloom": 1, "ssr": 1}, {"bloom": 1, "ssr": 2}, {"bloom": 1, "ssr": 3}]},
	{"title": "Bildschärfe", "levels": ["Sparsam", "Niedrig", "Mittel", "Hoch", "Ultra"],
		"hint": "Kantenglättung und Render-Auflösung. Sparsam/Niedrig rechnen kleiner und skalieren hoch (mehr Bildrate), Hoch/Ultra glätten mit MSAA.",
		"sets": [{"aa": 1, "res": 0}, {"aa": 1, "res": 1}, {"aa": 2, "res": 3}, {"aa": 3, "res": 3}, {"aa": 4, "res": 3}]},
]

## Die vier Voreinstellungen, in der Reihenfolge von GFX.
const PRESETS: Array = [
	{"tex": 0, "detail": 0, "shadow": 0, "gi": 0, "fog": 0, "ao": 0, "ssr": 0, "bloom": 0, "aa": 1, "res": 1},
	{"tex": 1, "detail": 1, "shadow": 1, "gi": 0, "fog": 1, "ao": 0, "ssr": 0, "bloom": 1, "aa": 2, "res": 3},
	{"tex": 2, "detail": 2, "shadow": 2, "gi": 2, "fog": 2, "ao": 2, "ssr": 1, "bloom": 1, "aa": 3, "res": 3},
	{"tex": 3, "detail": 3, "shadow": 3, "gi": 4, "fog": 4, "ao": 4, "ssr": 3, "bloom": 1, "aa": 4, "res": 3},
]
## Im Menü wird die Kulisse mindestens so schön gezeichnet (Licht/Nebel bleiben wie eingestellt).
const MENU_MIN := {"tex": 2, "detail": 2, "shadow": 2, "ao": 2, "bloom": 1, "aa": 3, "res": 3}

const VERSION := 2  ## Stand der Einstellungsdatei

var language: String = "de"  ## "de" oder "en"; beim ersten Start richtet es sich nach Windows
var player_name: String = "Fahrer"
## false = erster Start: der Fahrername wird abgefragt (steht nie im Repo, nur in der lokalen Einstellungsdatei)
var name_set: bool = false
var last_version: String = ""  ## mit dieser Version wurde zuletzt gespielt
var intro_done: bool = false  ## Einführung (Coach) gesehen oder übersprungen
var color_index: int = 0
var woman: bool = false  ## Figur: Mann oder Frau
var skin: int = SkinTone.DEFAULT  ## Hautfarbe (SkinTone)
var hat: int = 0  ## getragene Kopfbedeckung (Hats.LIST), 0 = keine
## Gespeicherte Grafikstufen (Schlüssel aus GFX -> Stufe)
var gfx: Dictionary = PRESETS[1].duplicate()
## Stufen, die gerade gerendert werden (Menü: mindestens Hoch für das Aussehen, Spiel: wie eingestellt).
var active: Dictionary = PRESETS[1].duplicate()
## Controller-Vibration an/aus und Stärke (0..1)
var rumble: bool = true
## Minikarte: false = Norden oben (ganze Karte), true = der Pfeil bleibt in der Mitte und zeigt nach oben, die Karte dreht sich
var map_rotate: bool = false
var rumble_strength: float = 1.0
var pad_style: int = 0  ## Knopfbeschriftung: 0 = automatisch erkennen, 1 = Xbox, 2 = Nintendo (siehe Pads)
var fullscreen: bool = true
var vsync: bool = true
var show_fps: bool = false
var vol_master: float = 1.0  ## Gesamtlautstärke, wirkt auf alles
var vol_music: float = 0.7
var vol_sfx: float = 0.8
var vol_cart: float = 0.8
var cart: int = 0  ## gewählter Wagen (Carts.LIST)
var map: int = 0  ## zuletzt gewählte Karte (Maps.LIST)
var best_deliveries: int = 0
var best_points: int = 0


func _ready() -> void:
	_setup_input()
	language = "de" if OS.get_locale_language() == "de" else "en"
	load_settings()
	if OS.get_environment("DC_LANG") != "":
		language = OS.get_environment("DC_LANG")  # nur Test
	L.use(language)
	Pads.test_nintendo = App.test_mode and OS.get_environment("DC_NINTENDO") != ""
	Pads.update()
	if App.quality_override >= 0:
		apply_preset(clampi(App.quality_override, 0, 3))
	_apply_env_levels()
	active = gfx.duplicate()
	if OS.get_environment("DC_FIRSTRUN") != "":
		name_set = false  # nur Test: so tun, als wäre es der erste Start
	elif OS.get_environment("DC_SKIPNAME") != "":
		name_set = true  # nur Test: Namensabfrage überspringen
	if OS.get_environment("DC_MAP") != "":
		map = clampi(int(OS.get_environment("DC_MAP")), 0, Maps.LIST.size() - 1)  # nur Test
	if OS.get_environment("DC_CART") != "":
		cart = clampi(int(OS.get_environment("DC_CART")), 0, Carts.LIST.size() - 1)  # nur Test
	if App.test_mode and OS.get_environment("DC_HAT") != "":
		hat = Hats.find(OS.get_environment("DC_HAT"))
	if App.test_mode and OS.get_environment("DC_WOMAN") != "":
		woman = true
	if App.test_mode and OS.get_environment("DC_SKIN") != "":
		skin = clampi(int(OS.get_environment("DC_SKIN")), 0, SkinTone.COUNT - 1)
	apply_window()


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(FILE) != OK:
		return
	language = "en" if str(cf.get_value("player", "language", language)) == "en" else "de"
	player_name = str(cf.get_value("player", "name", player_name)).substr(0, 14)
	name_set = bool(cf.get_value("player", "name_set", false))
	last_version = str(cf.get_value("meta", "played", ""))
	intro_done = bool(cf.get_value("player", "intro_done", Progress.delivered() > 0 or int(cf.get_value("record", "deliveries", 0)) > 0))  # wer schon gespielt hat, braucht sie nicht
	color_index = clampi(int(cf.get_value("player", "color", color_index)), 0, PlayerColors.COUNT - 1)
	woman = bool(cf.get_value("player", "woman", woman))
	skin = clampi(int(cf.get_value("player", "skin", skin)), 0, SkinTone.COUNT - 1)
	hat = Hats.find(str(cf.get_value("player", "hat", "ohne")))
	if not Progress.is_open(hat):
		hat = 0
	# Ältere Dateien kennen nur die eine Qualitätsstufe: daraus die Einzelwerte ableiten
	apply_preset(clampi(int(cf.get_value("video", "quality", 1)), 0, 3))
	for opt in GFX:
		var key: String = opt[0]
		gfx[key] = clampi(int(cf.get_value("graphics", key, gfx[key])), 0, (opt[2] as Array).size() - 1)
	rumble = bool(cf.get_value("input", "rumble", rumble))
	map_rotate = bool(cf.get_value("input", "map_rotate", map_rotate))
	pad_style = clampi(int(cf.get_value("input", "pad_style", pad_style)), 0, 2)
	rumble_strength = clampf(float(cf.get_value("input", "rumble_strength", rumble_strength)), 0.0, 1.0)
	# Bis Version 2.1 war das Fenster der Standard. Einmal auf Vollbild umstellen, danach gilt die eigene Wahl.
	if int(cf.get_value("meta", "version", 1)) >= VERSION:
		fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
	vsync = bool(cf.get_value("video", "vsync", vsync))
	show_fps = bool(cf.get_value("video", "show_fps", show_fps))
	vol_master = clampf(float(cf.get_value("audio", "master", vol_master)), 0.0, 1.0)
	vol_music = clampf(float(cf.get_value("audio", "music", vol_music)), 0.0, 1.0)
	vol_sfx = clampf(float(cf.get_value("audio", "sfx", vol_sfx)), 0.0, 1.0)
	vol_cart = clampf(float(cf.get_value("audio", "cart", vol_cart)), 0.0, 1.0)
	map = clampi(int(cf.get_value("game", "map", map)), 0, Maps.LIST.size() - 1)
	cart = clampi(int(cf.get_value("game", "cart", cart)), 0, Carts.LIST.size() - 1)
	best_deliveries = int(cf.get_value("record", "deliveries", 0))
	best_points = int(cf.get_value("record", "points", 0))


func save_settings() -> void:
	# Automatische Tests dürfen die Einstellungen des Spielers nie überschreiben
	if App.test_mode or OS.get_environment("DC_NO_SAVE") != "":
		changed.emit()
		return
	var cf := ConfigFile.new()
	cf.set_value("meta", "version", VERSION)
	cf.set_value("meta", "played", last_version)
	cf.set_value("player", "language", language)
	cf.set_value("player", "name", player_name)
	cf.set_value("player", "name_set", name_set)
	cf.set_value("player", "intro_done", intro_done)
	cf.set_value("player", "color", color_index)
	cf.set_value("player", "woman", woman)
	cf.set_value("player", "skin", skin)
	cf.set_value("player", "hat", str(Hats.LIST[hat]["id"]))
	cf.set_value("video", "quality", preset_index())
	for opt in GFX:
		cf.set_value("graphics", opt[0], gfx[opt[0]])
	cf.set_value("input", "rumble", rumble)
	cf.set_value("input", "map_rotate", map_rotate)
	cf.set_value("input", "rumble_strength", rumble_strength)
	cf.set_value("input", "pad_style", pad_style)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("video", "vsync", vsync)
	cf.set_value("video", "show_fps", show_fps)
	cf.set_value("audio", "master", vol_master)
	cf.set_value("audio", "music", vol_music)
	cf.set_value("audio", "sfx", vol_sfx)
	cf.set_value("audio", "cart", vol_cart)
	cf.set_value("game", "map", map)
	cf.set_value("game", "cart", cart)
	cf.set_value("record", "deliveries", best_deliveries)
	cf.set_value("record", "points", best_points)
	cf.save(FILE)
	changed.emit()


func apply_window() -> void:
	# Im Testlauf (--test-shots) bleibt das Fenster, wie es ist.
	if App.test_mode:
		return
	var now := DisplayServer.window_get_mode()
	var full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen and not full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif full and not fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# mittig auf dem Bildschirm, höchstens 1600 x 900 und mit Platz für Rahmen und Taskleiste
		var area := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var k := minf(1.0, minf(area.size.x * 0.92 / 1600.0, area.size.y * 0.86 / 900.0))
		var size := Vector2i(int(1600.0 * k), int(900.0 * k))
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(area.position + (area.size - size) / 2)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


# --- Eingabe ---------------------------------------------------------------

func _setup_input() -> void:
	# Menü-Bestätigung und Zurück am Controller legt Pads fest (Nintendo hat A und B vertauscht).
	# Die Knöpfe hier sind nach ihrer Lage benannt: A unten, B rechts, X links, Y oben.
	_action("cart_forward", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("cart_back", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("cart_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("cart_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("cart_jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_action("cart_reset", [KEY_R], [JOY_BUTTON_X], [])
	_action("bomb_drop", [KEY_E, KEY_Q], [JOY_BUTTON_B], [])
	_action("skip_intro", [KEY_TAB], [JOY_BUTTON_BACK], [])
	_action("use_trick", [KEY_F], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_action("cam_toggle", [KEY_C], [JOY_BUTTON_Y], [])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START], [])
	_action("map_toggle", [KEY_N], [JOY_BUTTON_BACK], [])
	_action("toggle_fps", [KEY_F3], [], [])
	_action("toggle_music", [KEY_M], [], [])


func _action(action: StringName, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for b in buttons:
		var evb := InputEventJoypadButton.new()
		evb.button_index = b
		InputMap.action_add_event(action, evb)
	for a in axes:
		var eva := InputEventJoypadMotion.new()
		eva.axis = a[0]
		eva.axis_value = a[1]
		InputMap.action_add_event(action, eva)


## Aktuell gerenderte Stufe einer Grafikoption (siehe GFX).
func lvl(key: String) -> int:
	return int(active[key])


func use_menu_quality() -> void:
	active = gfx.duplicate()
	for key in MENU_MIN:
		active[key] = maxi(int(active[key]), int(MENU_MIN[key]))


func use_game_quality() -> void:
	active = gfx.duplicate()


## Voreinstellung 0..3 auf alle Einzelwerte anwenden.
func apply_preset(index: int) -> void:
	gfx = (PRESETS[clampi(index, 0, PRESETS.size() - 1)] as Dictionary).duplicate()


## Stufe einer Gruppe: die, deren Einzelwerte am besten passen (bei gemischten Werten die nächste).
func group_level(group: int) -> int:
	var g: Dictionary = GFX_GROUPS[group]
	var best := 0
	var best_score := -1000
	var sets: Array = g["sets"]
	for i in sets.size():
		var score := 0
		for key in (sets[i] as Dictionary):
			score -= absi(int(gfx[key]) - int((sets[i] as Dictionary)[key]))
		if score > best_score:
			best_score = score
			best = i
	return best


func apply_group(group: int, level: int) -> void:
	var sets: Array = (GFX_GROUPS[group] as Dictionary)["sets"]
	var s: Dictionary = sets[clampi(level, 0, sets.size() - 1)]
	for key in s:
		gfx[key] = s[key]


## Welche Voreinstellung die Einzelwerte genau ergeben – oder -1 ("Eigene").
func preset_index() -> int:
	for i in PRESETS.size():
		var same := true
		for key in (PRESETS[i] as Dictionary):
			if int(gfx[key]) != int((PRESETS[i] as Dictionary)[key]):
				same = false
				break
		if same:
			return i
	return -1


func preset_name() -> String:
	var i := preset_index()
	return QUALITY_NAMES[i] if i >= 0 else "Eigene"


## Nur für Tests: DC_GFX="gi=3,fog=2" überschreibt einzelne Stufen, ohne zu speichern.
func _apply_env_levels() -> void:
	var spec := OS.get_environment("DC_GFX")
	if spec == "":
		return
	for part in spec.split(","):
		var kv := part.split("=")
		if kv.size() == 2 and gfx.has(kv[0].strip_edges()):
			gfx[kv[0].strip_edges()] = int(kv[1])
