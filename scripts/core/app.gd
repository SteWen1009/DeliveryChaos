extends Node
## Autoload "App": Szenenwechsel mit Überblendung, Startparameter, Testmodus.
##
## Startparameter (nach "--"):
##   --test-shots <Ordner>   automatischer Testlauf mit Screenshots und [WH]-Log
##   --drive                 direkt in eine Runde starten

const SCENE_MENU := "res://scenes/main.tscn"
const SCENE_ARENA := "res://scenes/arena.tscn"

var test_mode: bool = false
var test_dir: String = ""
var start_in_arena: bool = false
var perf_only: bool = false
var look_only: bool = false
var quality_override: int = -1

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _busy: bool = false
var _loading: Control

const TIPS: PackedStringArray = [
	"Schau auf die Uhren oben: Die Bombe mit der kleinsten Zahl zuerst.",
	"Mit E stellst du eine Bombe ab, wenn eine andere dringender wird.",
	"Kühlspray friert alle Zünder für ein paar Sekunden ein.",
	"Drei Lieferungen in der richtigen Reihenfolge geben einen Bonus.",
	"Leuchtende Felder am Boden schieben dich an.",
	"Bei Vollgas springt der Kurier hinten auf und fährt mit.",
	"Zu harte Aufpralle werfen die Bombe aus dem Korb.",
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--test-shots":
				test_mode = true
				if i + 1 < args.size():
					test_dir = args[i + 1]
					i += 1
			"--drive":
				start_in_arena = true
			"--perf":
				perf_only = true
			"--look":
				look_only = true
			"--quality":
				if i + 1 < args.size():
					quality_override = int(args[i + 1])
					i += 1
		i += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Godot rechnet nur ausgewählte Körper zwischen den Physikschritten weich weiter (Wagen, lose Teile, Roboter);
	# alles andere bewegt sich ohnehin mit jedem Bild.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	EnvKit.watch_dynamic(get_tree())
	# überall Bahnschrift (sonst Segoe UI) statt der Standardschrift
	ThemeDB.get_default_theme().default_font = UiKit.font(true)
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.02, 0.025, 0.03, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.modulate.a = 0.0
	_fade_layer.add_child(_fade_rect)

	if test_mode:
		var runner := Node.new()
		runner.name = "TestRun"
		runner.set_script(load("res://scripts/test/test_run.gd"))
		add_child(runner)
	elif start_in_arena:
		call_deferred("goto_arena")


func goto_menu() -> void:
	change_scene(SCENE_MENU)


func goto_arena() -> void:
	change_scene(SCENE_ARENA)


func change_scene(path: String, fade_time: float = 0.28) -> void:
	if _busy:
		return
	_busy = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "modulate:a", 1.0, fade_time)
	await tw.finished
	get_tree().paused = false
	Engine.time_scale = 1.0
	if path == SCENE_ARENA:
		_show_loading()
		for i in 3:
			await get_tree().process_frame
	get_tree().change_scene_to_file(path)
	# zwei Bilder warten, damit die neue Szene fertig aufgebaut ist
	await get_tree().process_frame
	await get_tree().process_frame
	var guard := 0
	while guard < 600:
		var sc := get_tree().current_scene
		if sc != null and (not ("ready_to_show" in sc) or sc.ready_to_show):
			break
		guard += 1
		await get_tree().process_frame
	_hide_loading()
	var tw2 := create_tween()
	tw2.tween_property(_fade_rect, "modulate:a", 0.0, fade_time * 1.4)
	await tw2.finished
	_busy = false


static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Ladebild: Foto der Karte, Name und ein Tipp.
func _show_loading() -> void:
	_hide_loading()
	var m: Dictionary = Maps.LIST[Settings.map]
	_loading = Control.new()
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_loading)
	var pic := TextureRect.new()
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(str(m["picture"])):
		pic.texture = load(str(m["picture"]))
	pic.modulate = Color(0.42, 0.45, 0.50)
	_loading.add_child(pic)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 70)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.add_theme_constant_override("separation", 4)
	_loading.add_child(v)
	v.add_child(UiKit.label("WIRD GELADEN ...", 22, UiKit.accent(), true))
	v.add_child(UiKit.label(str(m["name"]), 84, UiKit.PAPER, true))
	v.add_child(UiKit.label("Tipp: " + TIPS[randi() % TIPS.size()], 24, UiKit.PAPER))


func _hide_loading() -> void:
	if is_instance_valid(_loading):
		_loading.queue_free()
	_loading = null


func quit_game() -> void:
	get_tree().quit()
