extends Node3D
## Spielmenü: Die UI liegt vor einer echten 3D-Ansicht der zuletzt gewählten Karte mit Kurier, Wagen und scharfen Bomben.

var _accent: Color
var _camera: Camera3D
var _bombs: Array[Bomb] = []
var _cargo: Bomb  ## Ladung auf dem Wagen
var _cart_pick: CartPicker
var _showcase: Node3D
var _rider: Rider
var _cart_model: Vehicle
var _swatches: Array[Button] = []
var _maps: Control
var _name_dialog: NameDialog
var _name_button: Button
var _ui: Control  ## alles, was zum Hauptmenü gehört; ausgeblendet, solange ein anderer Bildschirm offen ist
var _swatch_row: PanelContainer
var _pivot: Node3D
var _studio_label: Label
var _key_light: OmniLight3D
var _first_button: Button
var _board_button: Button
var _settings_button: Button
var _net_button: Button
var _lobby: Control
var _board: Control
var _settings_overlay: Control
var _hats: Control
var _gender: GenderRow
var _hat_button: Button
var _menu_time := 0.0
var _angle := 0.85  ## Stand des Drohnenflugs
var _orbit := 1.0  ## 0 = Kamera steht
var _zoom := 0.0  ## 1 = nah am Kopf (Kopfbedeckungen)

const MAP_TIME := 13.0  ## so lange steht die Figur in einer Karte, dazu kommen gut zwei Sekunden Übergang
var _world: WorldEnvironment
var _stage: Node3D
var _stages: Dictionary = {}  ## fertig gebaute Karten: Nummer -> {root, env}
var _thread: Thread
var _building := 0
var _stay := 0.0
var _switching := false
var _space: RID
var _leaving := false
var _todo: Dictionary = {}  ## aufgehobene Änderungen: was -> Aufruf

## Standplatz von Figur und Wagen je Karte
const SHOW_AT: Array[Vector3] = [Vector3(3.0, 0.0, 14.0), Vector3(3.0, 0.0, 14.0), Vector3(13.5, 0.0, 16.0), Vector3(5.6, 0.0, 14.4)]


func _ready() -> void:
	Settings.use_menu_quality()
	Maps.current = Settings.map
	_accent = PlayerColors.color(Settings.color_index)
	Audio.play_menu_ambience()
	_build_world()
	_build_interface()
	_after_ready.call_deferred()


func _show_at() -> Vector3:
	var p := SHOW_AT[Maps.current]
	return Vector3(p.x, Maps.height_at(p.x, p.z), p.z)


func _build_world() -> void:
	EnvKit.apply_viewport(get_viewport())
	_space = get_viewport().world_3d.space
	_world = WorldEnvironment.new()
	add_child(_world)
	_stages[Maps.current] = _make_stage(Maps.current)
	_enter_stage(Maps.current)

	_showcase = Node3D.new()
	_showcase.name = "MenuCartShowcase"
	_showcase.position = _show_at()
	add_child(_showcase)
	_make_rider()
	_place_bombs()
	_show_cart()

	# Drehpunkt in der Mitte von Figur + Wagen
	_pivot = Node3D.new()
	_pivot.name = "OrbitPivot"
	_pivot.position = _show_at() + Vector3(0.0, 1.0, 0.25)
	add_child(_pivot)
	# weiches Aufhelllicht von der Kamera aus, damit das Gesicht auch im Gegenlicht lesbar bleibt
	_key_light = _add_showcase_light(Vector3(-0.8, 1.2, 4.4), Color(1.0, 0.95, 0.88), 1.4, 9.0)
	_key_light.shadow_enabled = false

	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	_camera.current = true
	_camera.near = 0.03
	_camera.far = 700.0
	_camera.attributes = EnvKit.make_camera_attributes(true)
	add_child(_camera)
	_update_camera(0.0)


## Figur (Mann oder Frau) mit Farbe und Kopfbedeckung neu aufstellen.
func _make_rider() -> void:
	var old := _rider
	_rider = Rider.new(Settings.woman)
	_rider.position = Vector3(0.0, 0.0, Vehicle.STANCE_Z)
	_rider.set_color(_accent)
	_rider.set_hat(Settings.hat)
	_rider.model = _cart_model
	_showcase.add_child(_rider)
	if is_instance_valid(old):
		old.queue_free()
		_rider.cheer()


## Den gewählten Wagen vor die Figur stellen, mit dem C4-Paket als Ladung.
func _show_cart() -> void:
	if is_instance_valid(_cart_model):
		_cart_model.queue_free()
	var cart := Carts.make(Settings.cart)
	cart.set_color(_accent)
	cart.set_flag_visible(not is_instance_valid(_hats))
	_showcase.add_child(cart)
	_cart_model = cart
	_rider.model = cart
	if is_instance_valid(_cargo):
		_cargo.queue_free()
		_bombs.erase(_cargo)
	_cargo = Bomb.new()
	_cargo.silent = true
	cart.basket_anchor.add_child(_cargo)
	_cargo.setup(7, Bomb.C4, 99.0, false)
	_cargo.set_carried(true)
	_cargo.running = true
	_cargo.left = randf_range(70.0, 98.0)
	_bombs.append(_cargo)


## Dynamit, Seemine und Kugelbombe rund um den Wagen.
func _place_bombs() -> void:
	for e: Array in [[Bomb.DYNAMITE, Vector3(1.35, 0.0, -0.5), 0.5, 1], [Bomb.MINE, Vector3(-1.5, 0.0, -1.2), -0.4, 4], [Bomb.ROUND, Vector3(-1.7, 0.0, 1.5), 0.0, 3]]:
		var b := Bomb.new()
		b.silent = true
		_showcase.add_child(b)
		b.position = e[1]
		b.setup(int(e[3]), int(e[0]), 99.0, e[0] == Bomb.MINE or e[0] == Bomb.DYNAMITE)
		b.rotation.y = e[2]
		b.running = true
		b.left = randf_range(70.0, 98.0)
		_bombs.append(b)


func _add_showcase_light(pos: Vector3, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.7
	light.shadow_enabled = true
	_pivot.add_child(light)
	return light


func _process(delta: float) -> void:
	_menu_time += delta
	if is_instance_valid(_rider):
		_rider.update_pose(delta, 0.0, true, sin(_menu_time * 0.35) * 0.12)
	for b in _bombs:
		if b.left < 30.0:
			b.left = 99.0  # im Menü geht nichts hoch
	_update_camera(delta)
	_run_stages(delta)


## Langsamer Drohnenflug im Kreis um Figur und Wagen (eine Runde dauert gut eine Minute).
## Beim Aussuchen einer Kopfbedeckung fährt die Kamera nah an den Kopf und pendelt davor.
const ORBIT_SPEED := 0.095


func _update_camera(delta: float) -> void:
	if not is_instance_valid(_camera) or _pivot == null:
		return
	_orbit = move_toward(_orbit, 0.0 if _switching else 1.0, delta * 1.6)
	_angle += delta * ORBIT_SPEED * _orbit * (1.0 - _zoom)
	_zoom = move_toward(_zoom, 1.0 if is_instance_valid(_hats) else 0.0, delta * 1.25)
	_pivot.rotation.y = _angle
	var radius := 5.3 + sin(_angle * 1.8) * 0.5
	var height := 1.25 + sin(_angle * 2.4 + 1.0) * 0.32
	var mid := _pivot.position + Vector3(0.0, 0.05, 0.0)
	var from := _pivot.position + Basis(Vector3.UP, _angle) * Vector3(0.0, height, radius)
	var far := Transform3D(Basis.looking_at(mid - from), from)
	far.origin += far.basis.x * -0.10  # zwischen den beiden Feldern links und rechts
	var k := smoothstep(0.0, 1.0, _zoom)
	if k > 0.0:
		var head := _showcase.position + Vector3(0.0, 1.66 if not Settings.woman else 1.60, Vehicle.STANCE_Z - 0.02)
		var a := PI + 0.25 + 0.75 * sin(_menu_time * 0.42)
		var at := head + Basis(Vector3.UP, a) * Vector3(0.0, 0.10, 2.15)
		var near := Transform3D(Basis.looking_at(head - at), at)
		near.origin += near.basis.x * -0.66 + near.basis.y * 0.04  # rechts neben den Kacheln
		far = Transform3D(far.basis.slerp(near.basis, k), far.origin.lerp(near.origin, k))
	_key_light.global_position = (_pivot.global_transform * Vector3(-0.8, 1.2, 4.4)).lerp(far.origin + far.basis * Vector3(-0.5, 0.6, 0.0), k)
	_camera.fov = lerpf(44.0, 34.0, k)
	_camera.transform = far


# --- Kartenwechsel ---------------------------------------------------------------

## Karte samt Sonne und Umgebungslicht bauen, noch außerhalb des Szenenbaums. Läuft auch in einem Nebenfaden.
func _make_stage(map: int) -> Dictionary:
	var before := [Maps.current, Maps.info, Maps.solids]
	Maps.current = map
	var root := Node3D.new()
	root.name = "Stage%d" % map
	var env := EnvKit.make_environment()
	root.add_child(EnvKit.make_sun())
	Maps.build(root, {"full": false})
	Maps.current = before[0]
	Maps.info = before[1]
	Maps.solids = before[2]
	return {"root": root, "env": env}


func _enter_stage(map: int) -> void:
	Maps.current = map
	_stage = _stages[map]["root"]
	_world.environment = _stages[map]["env"]
	add_child(_stage)
	move_child(_stage, 0)


func _next_map() -> int:
	return (Maps.current + 1) % Maps.LIST.size()


## Hintergrund: rechtzeitig vor dem Wechsel die nächste Karte bauen, alle MAP_TIME Sekunden wechseln.
func _run_stages(delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_take_stage()
	if _switching or _leaving or not _ui.visible:
		return
	_stay += delta
	var next := _next_map()
	if not _stages.has(next):
		if _thread == null and _stay > 3.0:
			_building = next
			_thread = Thread.new()
			_thread.start(_make_stage.bind(next), Thread.PRIORITY_LOW)
	elif _stay >= MAP_TIME:
		_switch_to(next)


## App fragt vor jedem Szenenwechsel: Wird noch gebaut? Dann erst fertig werden lassen (Blockieren könnte beide Fäden verklemmen).
func still_building() -> bool:
	_leaving = true
	return _thread != null


func _take_stage() -> void:
	_stages[_building] = _thread.wait_to_finish()
	_thread = null
	var jobs := _todo.values()
	_todo.clear()
	for j: Callable in jobs:
		j.call()


## Figur, Wagen und Hüte benutzen dieselben Zwischenspeicher wie der Kartenbau im Nebenfaden: solange der läuft, kurz aufheben.
func _do(what: String, job: Callable) -> void:
	if _thread == null:
		job.call()
	else:
		_todo[what] = job


## Vor allem, was selbst Netze und Materialien baut: warten, bis der Nebenfaden fertig ist (beide nutzen dieselben Zwischenspeicher).
func _settle() -> void:
	while _thread != null and _thread.is_alive():
		# Der Nebenfaden wartet manchmal auf eine Antwort von Grafik oder Physik, und die gibt es nur, wenn der Hauptfaden sie abholt
		RenderingServer.force_sync()
		PhysicsServer3D.space_is_active(_space)
		OS.delay_msec(1)
	if _thread != null:
		_take_stage()


func _switch_to(map: int) -> void:
	_switching = true
	_stay = 0.0
	while _orbit > 0.0:  # die Kamera kommt weich zum Stehen
		await get_tree().process_frame
	# Standbild ohne Menü aufnehmen; der Bildschirm bekommt davon nichts mit
	var hidden: Array[CanvasLayer] = []
	for c in get_children():
		if c is CanvasLayer and (c as CanvasLayer).visible:
			hidden.append(c)
			(c as CanvasLayer).visible = false
	RenderingServer.force_draw(false)
	var still := get_viewport().get_texture().get_image()
	for c in hidden:
		c.visible = true
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var pic := TextureRect.new()
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = ImageTexture.create_from_image(still)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/map_wipe.gdshader")
	m.set_shader_parameter("glow", _accent.lerp(Color(1.0, 0.72, 0.4), 0.5))
	var size := get_viewport().get_visible_rect().size
	m.set_shader_parameter("center", _camera.unproject_position(_pivot.position) / size)
	pic.material = m
	layer.add_child(pic)

	var old := Maps.current
	remove_child(_stage)
	_enter_stage(map)
	_showcase.position = _show_at()
	_pivot.position = _show_at() + Vector3(0.0, 1.0, 0.25)
	_update_camera(0.0)
	if not _keep_all():
		(_stages[old]["root"] as Node).queue_free()
		_stages.erase(old)
	# Umgebungslicht neu einschwingen lassen, solange noch das Standbild zu sehen ist
	var env := _world.environment
	var gi := env.sdfgi_enabled
	env.sdfgi_enabled = false
	await get_tree().process_frame
	env.sdfgi_enabled = gi
	for i in 24:
		await get_tree().process_frame
	_studio_label.text = "KAMPFMITTELRÄUMDIENST  •  %s" % Maps.map_name()
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("progress", v), 0.0, 1.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	layer.queue_free()
	_switching = false


## Alle Karten im Speicher behalten? Nur wenn der PC auch sonst mit großen Texturen zurechtkommt.
func _keep_all() -> bool:
	return int(Settings.gfx["tex"]) >= 2


func _exit_tree() -> void:
	_todo.clear()
	_settle()
	for k: int in _stages:
		var r: Node = _stages[k]["root"]
		if is_instance_valid(r) and not r.is_inside_tree():
			r.free()
	_stages.clear()


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)

	# dunkler Verlauf links, damit Schrift und Knöpfe vor jeder Kulisse lesbar sind
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0.01, 0.015, 0.02, 0.82), Color(0.01, 0.015, 0.02, 0.45), Color(0.01, 0.015, 0.02, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	var shade := TextureRect.new()
	shade.texture = gt
	shade.anchor_bottom = 1.0
	shade.offset_right = 880.0
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(shade)

	var logo := VBoxContainer.new()
	logo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo.position = Vector2(62.0, 34.0)
	logo.add_theme_constant_override("separation", 0)
	_ui.add_child(logo)
	_studio_label = UiKit.label("KAMPFMITTELRÄUMDIENST  •  %s" % Maps.map_name(), 14, _accent)
	logo.add_child(_studio_label)
	logo.add_child(UiKit.label("DELIVERY CHAOS", 64))
	logo.add_child(UiKit.label("EIN KURIER, EIN WAGEN, DREI SCHARFE BOMBEN", 17, UiKit.MUTED))

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.position = Vector2(62.0, -52.0)
	column.custom_minimum_size = Vector2(424.0, 0.0)
	column.add_theme_constant_override("separation", 16)
	_ui.add_child(column)

	var menu := _panel(column)
	_first_button = _menu_button("SPIELEN", "Karte aussuchen und losfahren", _open_maps)
	_first_button.custom_minimum_size.y = 84.0
	menu.add_child(_first_button)
	_net_button = _menu_button("MEHRSPIELER", "5 Minuten gegen deine Steam-Freunde", open_lobby)
	menu.add_child(_net_button)
	_cart_pick = CartPicker.new()
	_cart_pick.picked.connect(func(kind: int) -> void:
		Settings.cart = kind
		Settings.save_settings()
		_do("wagen", _show_cart))
	menu.add_child(_cart_pick)
	_board_button = _menu_button("BESTENLISTE", "Eine für jede Karte", _open_leaderboard)
	menu.add_child(_board_button)
	_settings_button = _menu_button("EINSTELLUNGEN", "Grafik, Anzeige, Ton und Steuerung", _open_settings)
	menu.add_child(_settings_button)
	var quit := _menu_button("BEENDEN", "Spiel schließen", _quit_game)
	menu.add_child(quit)

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right.grow_vertical = Control.GROW_DIRECTION_BEGIN
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position = Vector2(-62.0, -52.0)
	_ui.add_child(right)
	var you := _panel(right)
	you.add_child(UiKit.label("DEIN KURIER", 15, UiKit.MUTED))
	_name_button = _menu_button("", "Name ändern", _open_name_dialog.bind(false))
	you.add_child(_name_button)
	_gender = GenderRow.new(Settings.woman)
	_gender.picked.connect(func(w: bool) -> void:
		Settings.woman = w
		Settings.save_settings()
		_do("figur", _make_rider))
	you.add_child(_gender)
	_build_swatches(you)
	_hat_button = _menu_button("KOPFBEDECKUNG", "", _open_hats)
	var pic := TextureRect.new()
	pic.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	pic.offset_left = -78.0
	pic.offset_right = -14.0
	pic.offset_top = 4.0
	pic.offset_bottom = -4.0
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hat_button.add_child(pic)
	_hat_button.set_meta("pic", pic)
	you.add_child(_hat_button)
	_update_name()
	_update_hat_button()
	UiNav.ring([_first_button, _net_button, _cart_pick, _board_button, _settings_button, quit, _name_button, _gender, _swatch_row, _hat_button])
	# mit links/rechts zwischen den beiden Feldern springen
	for b: Button in [_first_button, _net_button, _board_button, _settings_button, quit]:
		b.focus_neighbor_right = b.get_path_to(_name_button if b in [_first_button, _net_button] else _hat_button)
		b.focus_neighbor_left = b.focus_neighbor_right
	for b: Button in [_name_button, _hat_button]:
		b.focus_neighbor_left = b.get_path_to(_first_button if b == _name_button else quit)
		b.focus_neighbor_right = b.focus_neighbor_left


func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.015, 0.034, 0.055, 0.78), 10, 1, Color(0.65, 0.78, 0.86, 0.18), 12.0))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	return v


## Großer Menüknopf: Titel, darunter klein, was dahinter steckt. Gefüllt ist nur der, der gerade markiert ist.
func _menu_button(title: String, detail: String, action: Callable) -> Button:
	var b := UiKit.button("", UiKit.AUTO, 17, Vector2(400.0, 66.0))
	b.set_meta("dc_pop", "left")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var t := UiKit.label(title, 23)
	var d := UiKit.label(detail, 14, UiKit.MUTED, false)
	v.add_child(t)
	v.add_child(d)
	b.set_meta("title", t)
	b.set_meta("detail", d)
	UiNav.on_mark(b, func(on: bool) -> void:
		for l: Label in [t, d]:
			l.add_theme_color_override("font_color", UiKit.on_accent() if on else (UiKit.PAPER if l == t else UiKit.MUTED))
			l.add_theme_constant_override("outline_size", 0 if on else 2))
	b.pressed.connect(func() -> void:
		Audio.ui_confirm()
		action.call())
	return b


## Gewählte Spielerfarbe überall im Menü anwenden: Figur, Knöpfe, Lichter, Schriften.
func _apply_color_visual(i: int) -> void:
	_accent = PlayerColors.color(i)
	if _cart_model != null:
		_cart_model.set_color(_accent)
	if _rider != null:
		_rider.set_color(_accent)
	if is_instance_valid(_studio_label):
		_studio_label.add_theme_color_override("font_color", _accent)
	UiKit.restyle(self)
	_cart_pick.refresh()
	_gender.refresh()
	_update_swatches()


# --- Andere Bildschirme --------------------------------------------------------

## Bildschirm über das Hauptmenü legen; das Menü selbst verschwindet so lange.
func _open(screen: Control) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_ui.visible = false
	layer.add_child(screen)


## Zurück zum Hauptmenü, die Auswahl steht wieder dort, wo man hergekommen ist.
func _close(screen: Control, back_to: Control) -> void:
	screen.get_parent().queue_free()
	_ui.visible = true
	UiNav.focus(back_to)


func _open_maps() -> void:
	if is_instance_valid(_maps):
		return
	var screen := MapScreen.new()
	_maps = screen
	_open(screen)
	screen.closed.connect(func() -> void:
		_maps = null
		_close(screen, _first_button))
	screen.chosen.connect(func(map: int) -> void:
		Settings.map = map
		Settings.save_settings()
		App.goto_arena())


## Mehrspieler-Bildschirm. Kommt man über eine Einladung oder nach einer Runde hierher, geht er von selbst auf.
func open_lobby() -> void:
	if is_instance_valid(_lobby) or is_instance_valid(_name_dialog):
		return
	for other: Control in [_maps, _board, _settings_overlay, _hats]:
		if is_instance_valid(other):
			other.get_parent().queue_free()
	_hats = null
	_cart_model.set_flag_visible(true)
	_maps = null
	_board = null
	_settings_overlay = null
	var screen := LobbyScreen.new()
	_lobby = screen
	_open(screen)
	screen.closed.connect(func() -> void:
		_lobby = null
		_cart_pick.kind = Settings.cart
		_cart_pick.refresh()
		_gender.woman = Settings.woman
		_gender.refresh()
		_do("wagen", _show_cart)
		_do("figur", _make_rider)
		_update_hat_button()
		_close(screen, _net_button))


func _open_hats() -> void:
	if is_instance_valid(_hats):
		return
	_cart_model.set_flag_visible(false)  # die Stange steht sonst vor dem Gesicht
	var screen := HatScreen.new()
	_hats = screen
	screen.shown.connect(func(hat: int) -> void: _do("hut", func() -> void: _rider.set_hat(hat)))
	_open(screen)
	screen.closed.connect(func() -> void:
		_hats = null
		_cart_model.set_flag_visible(true)
		_update_hat_button()
		_close(screen, _hat_button))


func _update_hat_button() -> void:
	(_hat_button.get_meta("detail") as Label).text = "%s  ·  %d von %d frei" % [
		str(Hats.LIST[Settings.hat]["name"]).capitalize() if Settings.hat > 0 else "Keine", Progress.open_count(), Hats.LIST.size() - 1]
	(_hat_button.get_meta("pic") as TextureRect).texture = HatScreen.thumb(Settings.hat)


func _open_leaderboard() -> void:
	if is_instance_valid(_board):
		return
	var screen := LeaderboardScreen.new()
	_board = screen
	_open(screen)
	screen.closed.connect(func() -> void:
		_board = null
		_close(screen, _board_button))


func _open_settings() -> void:
	if is_instance_valid(_settings_overlay):
		return
	var screen := SettingsScreen.new()
	_settings_overlay = screen
	_open(screen)
	screen.closed.connect(func(graphics_changed: bool) -> void:
		_settings_overlay = null
		if graphics_changed:
			App.goto_menu()  # Kulisse neu aufbauen, damit Texturen, Licht und Nebel sofort zu sehen sind
		else:
			_close(screen, _settings_button))


func _quit_game() -> void:
	App.quit_game()


func _open_name_dialog(mandatory: bool) -> void:
	if is_instance_valid(_name_dialog):
		return
	var dialog := NameDialog.new()
	_name_dialog = dialog
	_open(dialog)
	dialog.setup(mandatory, Settings.player_name)
	var taken := Settings.name_set and Online.is_taken(Leaderboard.key_of(Settings.player_name))
	if taken:
		dialog.explain_taken(Settings.player_name)
	dialog.confirmed.connect(func(n: String) -> void:
		if taken:
			Leaderboard.rename(Settings.player_name, n)
		Settings.player_name = n
		Settings.name_set = true
		Settings.save_settings()
		_update_name()
		Online.refresh()
		_name_dialog = null
		_close(dialog, _first_button if mandatory else _name_button)
		if Net.in_lobby():
			open_lobby.call_deferred())
	dialog.cancelled.connect(func() -> void:
		_name_dialog = null
		_close(dialog, _name_button))


func _update_name() -> void:
	(_name_button.get_meta("title") as Label).text = Settings.player_name.to_upper()


# --- Spielerfarbe --------------------------------------------------------------

## Eine Zeile mit allen Farben: links/rechts wechselt sofort, mit der Maus anklicken.
func _build_swatches(parent: Control) -> void:
	_swatch_row = PanelContainer.new()
	_swatch_row.focus_mode = Control.FOCUS_ALL
	parent.add_child(_swatch_row)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_swatch_row.add_child(row)
	var l := UiKit.label("FARBE", 15, UiKit.MUTED)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	for i in PlayerColors.COUNT:
		var b := Button.new()
		b.custom_minimum_size = Vector2(34.0, 34.0)
		b.tooltip_text = PlayerColors.color_name(i)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick_color.bind(i))
		row.add_child(b)
		_swatches.append(b)
	UiNav.on_mark(_swatch_row, _mark_swatches)
	_mark_swatches(false)
	_swatch_row.gui_input.connect(func(event: InputEvent) -> void:
		var d := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
		if d != 0:
			_swatch_row.accept_event()
			_pick_color(posmod(Settings.color_index + d, PlayerColors.COUNT)))


func _mark_swatches(on: bool) -> void:
	_swatch_row.add_theme_stylebox_override("panel", UiKit.box(Color(_accent, 0.16) if on else Color(0.05, 0.09, 0.13, 0.85), 5, 2,
		_accent if on else Color(1, 1, 1, 0.12), 12.0))
	_update_swatches()


func _pick_color(i: int) -> void:
	Settings.color_index = i
	Settings.save_settings()
	Audio.ui_click()
	_apply_color_visual(i)
	_mark_swatches(_swatch_row.has_focus(true))


func _update_swatches() -> void:
	for i in _swatches.size():
		var col := PlayerColors.color(i)
		var sel := i == Settings.color_index
		_swatches[i].add_theme_stylebox_override("normal", UiKit.box(col, 6, 3 if sel else 0, Color.WHITE))
		_swatches[i].add_theme_stylebox_override("hover", UiKit.box(col.lightened(0.2), 6, 3 if sel else 2, Color.WHITE))
		_swatches[i].add_theme_stylebox_override("pressed", UiKit.box(col.darkened(0.2), 6, 3, Color.WHITE))


func _after_ready() -> void:
	if not Settings.name_set:
		_open_name_dialog(true)  # erster Start: Name ist Pflicht
		return
	Net.lobby_opened.connect(open_lobby)
	if Net.in_lobby() or Net.last_trouble != "":
		open_lobby()
	else:
		UiNav.focus(_first_button)
	Online.updated.connect(_check_name)
	Online.refresh()


## Der Name wurde ohne Internet gewählt und gehört inzwischen jemand anderem: einmal neu fragen.
func _check_name() -> void:
	if _ui.visible and Online.is_taken(Leaderboard.key_of(Settings.player_name)):
		_open_name_dialog(true)
