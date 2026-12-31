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
var _fps: Label
var _fps_t: float = 0.0
var _toast: PanelContainer
var _toast_text: Label
var _toast_n: int = 0

const TIPS: PackedStringArray = [
	"Schau auf die Uhren oben: Die Bombe mit der kleinsten Zahl zuerst.",
	"Mit E bzw. {B} am Controller stellst du eine Bombe ab, wenn eine andere dringender wird.",
	"Kühlspray friert alle Zünder für ein paar Sekunden ein.",
	"Drei Lieferungen in der richtigen Reihenfolge geben einen Bonus.",
	"Leuchtende Felder am Boden schieben dich an.",
	"Bei Vollgas springt der Kurier hinten auf und fährt mit.",
	"Zu harte Aufpralle werfen die Bombe vom Wagen.",
	"Der Schutzschild fängt genau eine Explosion ab. Danach ist er weg.",
	"Mit dem Magnet fliegen dir Bomben in der Nähe von selbst auf den Wagen.",
	"Im Mehrspieler steckt in den lila Kisten eine Gemeinheit. {RB} oder F setzt sie ein.",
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
	get_tree().auto_accept_quit = false  # erst quit_game() räumt auf
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Godot rechnet nur ausgewählte Körper zwischen den Physikschritten weich weiter (Wagen, lose Teile, Roboter);
	# alles andere bewegt sich ohnehin mit jedem Bild.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	EnvKit.watch_dynamic(get_tree())
	# überall Bahnschrift (sonst Segoe UI) statt der Standardschrift
	ThemeDB.get_default_theme().default_font = UiKit.font(true)
	add_child(UiNav.new())
	_build_fps()
	_build_toast()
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


## Kleine Bildrate oben rechts, im Menü wie im Spiel (Einstellungen > Anzeige oder F3).
func _build_fps() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 99
	add_child(layer)
	_fps = UiKit.label("", 16, Color(0.6, 1.0, 0.6), true, HORIZONTAL_ALIGNMENT_RIGHT)
	_fps.add_theme_stylebox_override("normal", UiKit.box(Color(0.02, 0.035, 0.055, 0.8), 4, 0, Color.TRANSPARENT, 8.0))
	_fps.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.position = Vector2(-36.0, 0.0)
	_fps.visible = false
	layer.add_child(_fps)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_fps"):
		Settings.show_fps = not Settings.show_fps
		Settings.save_settings()
	_fps.visible = Settings.show_fps
	_fps_t -= delta
	if Settings.show_fps and _fps_t <= 0.0:
		_fps_t = 0.25
		_fps.text = "%d FPS" % roundi(Engine.get_frames_per_second())


# --- Mehrspieler --------------------------------------------------------------------

## Kleine Nachricht oben in der Mitte, in jedem Bildschirm (Einladungen).
func _build_toast() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 98
	add_child(layer)
	_toast = UiKit.panel(Color(0.02, 0.035, 0.055, 0.95), 10, Color(UiKit.accent(), 0.8))
	_toast.visible = false
	var wide := CenterContainer.new()
	wide.anchor_right = 1.0
	wide.offset_top = 24.0
	wide.offset_bottom = 70.0
	wide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(wide)
	wide.add_child(_toast)
	_toast_text = UiKit.label("", 22, UiKit.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.add_child(_toast_text)


func toast(text: String, seconds: float = 7.0) -> void:
	_toast_text.text = text
	_toast.visible = true
	_toast_n += 1
	var n := _toast_n
	await get_tree().create_timer(seconds, true, false, true).timeout
	if n == _toast_n:
		_toast.visible = false


## Net steht in der Autoload-Reihe nach App und meldet sich hier an.
func hook_net() -> void:
	Net.round_started.connect(_on_net_round)
	Net.lobby_opened.connect(func() -> void:
		_toast.visible = false
		if get_tree().current_scene == null or get_tree().current_scene.scene_file_path != SCENE_MENU:
			_go_when_free(SCENE_MENU))  # das Menü öffnet die Lobby dann selbst
	Net.invited.connect(func(_lobby: int, who: String) -> void:
		toast(L.t("%s lädt dich zu einer Runde ein!   Hauptmenü  >  MEHRSPIELER  >  BEITRETEN") % who))


func _on_net_round() -> void:
	var id := Net.round_id
	while _busy:
		await get_tree().process_frame
	if Net.in_round and Net.round_id == id:
		change_scene(SCENE_ARENA)


func _go_when_free(path: String) -> void:
	while _busy:
		await get_tree().process_frame
	change_scene(path)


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
	await _scene_done()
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
	var m: Dictionary = Maps.LIST[Net.map if Net.in_round else Settings.map]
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
	v.add_child(UiKit.label(L.t("Tipp: ") + L.t(TIPS[randi() % TIPS.size()]).replace("{B}", Pads.label("B")).replace("{RB}", Pads.label("RB")), 24, UiKit.PAPER))


func _hide_loading() -> void:
	if is_instance_valid(_loading):
		_loading.queue_free()
	_loading = null


func quit_game() -> void:
	await _scene_done()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Das Menü baut im Hintergrund die nächste Karte: vor dem Wechsel kurz darauf warten.
func _scene_done() -> void:
	var t0 := Time.get_ticks_msec()
	var sc := get_tree().current_scene
	while is_instance_valid(sc) and sc.has_method("still_building") and sc.call("still_building") and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
