extends Node
## Autoload "Settings": Spielerdaten, Optionen, Eingabebelegung.
## Wird in user://settings.cfg gespeichert.

signal changed

const FILE := "user://settings.cfg"
const QUALITY_NAMES: PackedStringArray = ["Niedrig", "Mittel", "Hoch", "Ultra"]

var player_name: String = "Fahrer"
## false = erster Start: der Fahrername wird abgefragt (steht nie im Repo, nur in der lokalen Einstellungsdatei)
var name_set: bool = false
var color_index: int = 0
var quality: int = 1
## Qualität, die gerade gerendert wird (Menü: mindestens Hoch, Spiel: wie eingestellt).
var active_quality: int = 1
var fullscreen: bool = false
var vsync: bool = true
var show_fps: bool = false
var vol_music: float = 0.7
var vol_sfx: float = 0.8
var vol_cart: float = 0.8
var round_minutes: int = 3
var bots: int = 2
var best_deliveries: int = 0
var best_points: int = 0


func _ready() -> void:
	_setup_input()
	load_settings()
	if App.quality_override >= 0:
		quality = clampi(App.quality_override, 0, 3)
	active_quality = quality
	if OS.get_environment("DC_FIRSTRUN") != "":
		name_set = false  # nur Test: so tun, als wäre es der erste Start
	elif OS.get_environment("DC_SKIPNAME") != "":
		name_set = true  # nur Test: Namensabfrage überspringen
	apply_window()


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(FILE) != OK:
		return
	player_name = str(cf.get_value("player", "name", player_name)).substr(0, 14)
	name_set = bool(cf.get_value("player", "name_set", false))
	color_index = clampi(int(cf.get_value("player", "color", color_index)), 0, PlayerColors.COUNT - 1)
	quality = clampi(int(cf.get_value("video", "quality", quality)), 0, 3)
	fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
	vsync = bool(cf.get_value("video", "vsync", vsync))
	show_fps = bool(cf.get_value("video", "show_fps", show_fps))
	vol_music = clampf(float(cf.get_value("audio", "music", vol_music)), 0.0, 1.0)
	vol_sfx = clampf(float(cf.get_value("audio", "sfx", vol_sfx)), 0.0, 1.0)
	vol_cart = clampf(float(cf.get_value("audio", "cart", vol_cart)), 0.0, 1.0)
	round_minutes = clampi(int(cf.get_value("game", "round_minutes", round_minutes)), 2, 5)
	bots = clampi(int(cf.get_value("game", "bots", bots)), 0, 4)
	best_deliveries = int(cf.get_value("record", "deliveries", 0))
	best_points = int(cf.get_value("record", "points", 0))


func save_settings() -> void:
	# Automatische Tests dürfen die Einstellungen des Spielers nie überschreiben
	if App.test_mode or App.test_mp != "" or OS.get_environment("DC_NO_SAVE") != "":
		changed.emit()
		return
	var cf := ConfigFile.new()
	cf.set_value("player", "name", player_name)
	cf.set_value("player", "name_set", name_set)
	cf.set_value("player", "color", color_index)
	cf.set_value("video", "quality", quality)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("video", "vsync", vsync)
	cf.set_value("video", "show_fps", show_fps)
	cf.set_value("audio", "music", vol_music)
	cf.set_value("audio", "sfx", vol_sfx)
	cf.set_value("audio", "cart", vol_cart)
	cf.set_value("game", "round_minutes", round_minutes)
	cf.set_value("game", "bots", bots)
	cf.set_value("record", "deliveries", best_deliveries)
	cf.set_value("record", "points", best_points)
	cf.save(FILE)
	changed.emit()


func apply_window() -> void:
	# Im Testlauf (--test-shots) bleibt das Fenster, wie es ist.
	if App.test_mode:
		return
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


# --- Eingabe ---------------------------------------------------------------

func _setup_input() -> void:
	# Godot belegt Menü-Bestätigung/Zurück nur mit Tastatur: Xbox A bestätigt, B geht zurück.
	_add_joy_button_if_missing(&"ui_accept", JOY_BUTTON_A)
	_add_joy_button_if_missing(&"ui_cancel", JOY_BUTTON_B)
	_action("cart_forward", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("cart_back", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("cart_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("cart_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("cart_jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_action("cart_reset", [KEY_R], [JOY_BUTTON_START], [])
	_action("cam_toggle", [KEY_C], [JOY_BUTTON_Y], [])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_BACK], [])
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


func use_menu_quality() -> void:
	active_quality = maxi(quality, 2)


func use_game_quality() -> void:
	active_quality = quality


func _add_joy_button_if_missing(action: StringName, button: int) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
