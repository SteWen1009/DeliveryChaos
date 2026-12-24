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
var menu_notice: String = ""
var test_mp: String = ""
var test_mp_args: PackedStringArray = PackedStringArray()
var quality_override: int = -1

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _busy: bool = false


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
			"--mp-host":
				test_mp = "host"
				test_mp_args = args.slice(i + 1, i + 5)
				i += 4
			"--mp-join":
				test_mp = "join"
				test_mp_args = args.slice(i + 1, i + 2)
				i += 1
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

	if test_mp != "":
		var mp := Node.new()
		mp.name = "TestMp"
		mp.set_script(load("res://scripts/test/test_mp.gd"))
		add_child(mp)
	elif test_mode:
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
	get_tree().change_scene_to_file(path)
	# zwei Bilder warten, damit die neue Szene fertig aufgebaut ist
	await get_tree().process_frame
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade_rect, "modulate:a", 0.0, fade_time * 1.4)
	await tw2.finished
	_busy = false


func quit_game() -> void:
	get_tree().quit()
