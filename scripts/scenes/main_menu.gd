extends Node3D
## Spielmenü: Die UI liegt vor einer echten 3D-Ansicht der zuletzt gewählten Karte mit Kurier, Wagen und scharfen Bomben.

const PAPER := Color("f3f6f8")
const MUTED := Color("afbdc8")
const INK := Color("071018")

var _accent: Color
var _camera: Camera3D
var _bombs: Array[Bomb] = []
var _cargo: Bomb  ## Ladung auf dem Wagen
var _cart_pick: CartPicker
var _showcase: Node3D
var _rider: Rider
var _cart_model: Vehicle
var _profile: Label
var _swatches: Array[Button] = []
var _maps: Control
var _name_dialog: NameDialog
var _name_edit: LineEdit
var _pivot: Node3D
var _studio_label: Label
var _key_light: OmniLight3D
var _first_button: Button
var _menu_buttons: Array[Button] = []
var _settings_button: Button
var _board: Control
var _notice: Label
var _settings_overlay: Control
var _menu_time := 0.0

## Standplatz von Figur und Wagen je Karte
const SHOW_AT: Array[Vector3] = [Vector3(3.0, 0.0, 14.0), Vector3(3.0, 0.0, 14.0)]


func _ready() -> void:
	Settings.use_menu_quality()
	Maps.current = Settings.map
	_accent = PlayerColors.color(Settings.color_index)
	Audio.play_menu_ambience()
	_build_world()
	_build_interface()
	_after_ready.call_deferred()


func _build_world() -> void:
	EnvKit.apply_viewport(get_viewport())

	var environment := WorldEnvironment.new()
	environment.environment = EnvKit.make_environment()
	add_child(environment)
	add_child(EnvKit.make_sun())

	Maps.build(self, {"full": false})

	_showcase = Node3D.new()
	_showcase.name = "MenuCartShowcase"
	_showcase.position = SHOW_AT[Maps.current]
	add_child(_showcase)
	_rider = Rider.new()
	_rider.position = Vector3(0.0, 0.0, Vehicle.STANCE_Z)
	_rider.set_color(_accent)
	_showcase.add_child(_rider)
	_place_bombs()
	_show_cart()

	# Drehpunkt in der Mitte von Figur + Wagen
	_pivot = Node3D.new()
	_pivot.name = "OrbitPivot"
	_pivot.position = SHOW_AT[Maps.current] + Vector3(0.0, 1.0, 0.25)
	add_child(_pivot)
	# weiches Aufhelllicht von der Kamera aus, damit das Gesicht auch im Gegenlicht lesbar bleibt
	_key_light = _add_showcase_light(Vector3(-0.8, 1.2, 4.4), Color(1.0, 0.95, 0.88), 1.4, 9.0)
	_key_light.shadow_enabled = false

	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	_camera.current = true
	_camera.fov = 44.0
	_camera.near = 0.03
	_camera.far = 700.0
	_camera.attributes = EnvKit.make_camera_attributes(true)
	_pivot.add_child(_camera)
	_update_camera(0.0)


## Den gewählten Wagen vor die Figur stellen, mit dem C4-Paket als Ladung.
func _show_cart() -> void:
	if is_instance_valid(_cart_model):
		_cart_model.queue_free()
	var cart := Carts.make(Settings.cart)
	cart.set_color(_accent)
	cart.set_flag_visible(true)
	_showcase.add_child(cart)
	_cart_model = cart
	_rider.model = cart
	if is_instance_valid(_cargo):
		_cargo.queue_free()
		_bombs.erase(_cargo)
	_cargo = Bomb.new()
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


## Langsamer Drohnenflug im Kreis um Figur und Wagen (eine Runde dauert gut eine Minute).
const ORBIT_SPEED := 0.095


func _update_camera(_delta: float) -> void:
	if not is_instance_valid(_camera) or _pivot == null:
		return
	_pivot.rotation.y = 0.85 + _menu_time * ORBIT_SPEED
	var radius := 5.3 + sin(_menu_time * 0.17) * 0.5
	var height := 1.25 + sin(_menu_time * 0.23 + 1.0) * 0.32
	_camera.position = Vector3(0.0, height, radius)
	_camera.look_at(_pivot.global_position + Vector3(0.0, 0.05, 0.0), Vector3.UP)
	_camera.h_offset = -1.2  # Figur etwas nach rechts schieben, links ist das Menü


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	# dunkler Verlauf links, damit Schrift und Knöpfe vor jeder Kulisse lesbar sind
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0.01, 0.015, 0.02, 0.82), Color(0.01, 0.015, 0.02, 0.45), Color(0.01, 0.015, 0.02, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	var shade := TextureRect.new()
	shade.texture = gt
	shade.anchor_bottom = 1.0
	shade.offset_right = 860.0
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)

	var logo := VBoxContainer.new()
	logo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo.position = Vector2(62.0, 40.0)
	logo.add_theme_constant_override("separation", 0)
	layer.add_child(logo)
	var studio := Label.new()
	studio.text = "KAMPFMITTELRÄUMDIENST  •  %s" % Maps.map_name() + ""
	studio.add_theme_color_override("font_color", _accent)
	_studio_label = studio
	studio.add_theme_font_size_override("font_size", 14)
	logo.add_child(studio)
	var title := Label.new()
	title.text = "DELIVERY CHAOS"
	title.add_theme_color_override("font_color", PAPER)
	title.add_theme_font_size_override("font_size", 64)
	logo.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "EIN KURIER, EIN WAGEN, DREI SCHARFE BOMBEN"
	subtitle.add_theme_color_override("font_color", MUTED)
	subtitle.add_theme_font_size_override("font_size", 17)
	logo.add_child(subtitle)

	var menu_panel := PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	menu_panel.position = Vector2(62.0, -250.0)
	menu_panel.size = Vector2(392.0, 318.0)
	menu_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.015, 0.034, 0.055, 0.78), 8, 1, Color(0.65, 0.78, 0.86, 0.18)))
	layer.add_child(menu_panel)
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 7)
	menu_panel.add_child(menu)
	menu.add_child(_menu_button("SPIELEN", "Karte aussuchen und losfahren", true, _open_maps))
	_cart_pick = CartPicker.new()
	_cart_pick.picked.connect(func(kind: int) -> void:
		Settings.cart = kind
		Settings.save_settings()
		_show_cart())
	menu.add_child(_cart_pick)
	menu.add_child(_menu_button("BESTENLISTE", "Eine für jede Karte", false, _open_leaderboard))
	var settings_button := _menu_button("EINSTELLUNGEN", "Grafik, Ton & Steuerung", false, _open_settings)
	_settings_button = settings_button
	menu.add_child(settings_button)
	menu.add_child(_menu_button("BEENDEN", "Spiel schließen", false, _quit_game))

	_notice = Label.new()
	_notice.text = "AUSWAHL TREFFEN"
	_notice.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_notice.position = Vector2(64.0, -48.0)
	_notice.add_theme_color_override("font_color", Color(0.82, 0.88, 0.92, 0.75))
	_notice.add_theme_font_size_override("font_size", 12)
	layer.add_child(_notice)

	var profile := Label.new()
	_profile = profile
	profile.text = "%s  •  %s" % [Settings.player_name.to_upper(), PlayerColors.color_name(Settings.color_index)]
	profile.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	profile.position = Vector2(-310.0, 56.0)
	profile.size = Vector2(250.0, 26.0)
	profile.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	profile.add_theme_color_override("font_color", PAPER)
	profile.add_theme_font_size_override("font_size", 14)
	layer.add_child(profile)
	_build_customizer(layer)


func _menu_button(title: String, detail: String, primary: bool, action: Callable) -> Button:
	var button := Button.new()
	button.text = "%s\n%s" % [title, detail]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(362.0, 66.0)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", PAPER)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.set_meta("primary", primary)
	_style_menu_button(button)
	button.mouse_entered.connect(Audio.ui_hover)
	button.pressed.connect(Audio.ui_confirm)
	button.pressed.connect(action)
	if _first_button == null:
		_first_button = button
	_menu_buttons.append(button)
	return button


func _style_menu_button(button: Button) -> void:
	var primary: bool = button.get_meta("primary", false)
	var on := UiKit.on_accent()
	button.add_theme_color_override("font_hover_color", on)
	button.add_theme_color_override("font_focus_color", on)
	button.add_theme_color_override("font_pressed_color", on)
	if primary:
		button.add_theme_color_override("font_color", on)
	var normal_color := Color(0.04, 0.09, 0.13, 0.68) if not primary else Color(_accent, 0.9)
	button.add_theme_stylebox_override("normal", _panel_style(normal_color, 5, 0, Color.TRANSPARENT))
	button.add_theme_stylebox_override("hover", _panel_style(Color(_accent, 0.95), 5, 1, Color.WHITE))
	button.add_theme_stylebox_override("pressed", _panel_style(_accent.darkened(0.38), 5, 1, Color.WHITE))
	button.add_theme_stylebox_override("focus", _panel_style(Color(_accent, 0.95), 5, 2, Color.WHITE))


## Gewählte Spielerfarbe überall im Menü anwenden: Figur, Knöpfe, Lichter, Schriften.
func _apply_color_visual(i: int) -> void:
	_accent = PlayerColors.color(i)
	if _cart_model != null:
		_cart_model.set_color(_accent)
	if _rider != null:
		_rider.set_color(_accent)
	for b in _menu_buttons:
		_style_menu_button(b)
	if is_instance_valid(_studio_label):
		_studio_label.add_theme_color_override("font_color", _accent)
	UiKit.restyle(self)
	_cart_pick.refresh()
	_update_swatches()
	_update_profile()


func _panel_style(color: Color, radius: int, border: int, border_color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.border_width_left = border
	box.border_width_top = border
	box.border_width_right = border
	box.border_width_bottom = border
	box.border_color = border_color
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


func _open_maps() -> void:
	if is_instance_valid(_maps):
		return
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var screen := MapScreen.new()
	_maps = screen
	layer.add_child(screen)
	screen.closed.connect(func() -> void:
		layer.queue_free()
		_maps = null
		_first_button.grab_focus())
	screen.chosen.connect(func(map: int) -> void:
		Settings.map = map
		Settings.save_settings()
		_notice.text = "%s WIRD GELADEN …" % Maps.map_name(map)
		App.goto_arena())


func _open_leaderboard() -> void:
	if is_instance_valid(_board):
		return
	var screen := LeaderboardScreen.new()
	_board = screen
	screen.closed.connect(func() -> void:
		_board = null
		_menu_buttons[1].grab_focus())
	add_child(screen)


func _open_settings() -> void:
	if is_instance_valid(_settings_overlay):
		return
	var screen := SettingsScreen.new()
	_settings_overlay = screen
	screen.closed.connect(_on_settings_closed)
	add_child(screen)
	screen.start_focus()


func _setting_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MUTED)
	label.add_theme_font_size_override("font_size", 12)
	return label


## Controller: Wenn nichts den Fokus hat, ersten Knopf fokussieren (sonst reagiert A/Steuerkreuz nicht).
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6):
		if get_viewport().gui_get_focus_owner() == null and _first_button != null and not is_instance_valid(_maps) and not is_instance_valid(_settings_overlay) and not is_instance_valid(_name_dialog) and not is_instance_valid(_board):
			_first_button.grab_focus()


func _on_settings_closed(graphics_changed: bool) -> void:
	_settings_overlay = null
	if graphics_changed:
		# Kulisse neu aufbauen, damit Texturen, Licht und Nebel sofort zu sehen sind
		App.goto_menu()
		return
	if _settings_button != null:
		_settings_button.grab_focus()
	_notice.text = "EINSTELLUNGEN GESPEICHERT"


func _quit_game() -> void:
	App.quit_game()


# --- Figur anpassen: Name und Farbe --------------------------------------------

func _build_customizer(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.position = Vector2(62.0, -250.0)
	panel.size = Vector2(392.0, 168.0)
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.015, 0.034, 0.055, 0.78), 8, 1, Color(0.65, 0.78, 0.86, 0.18)))
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_setting_label("DEIN NAME"))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	box.add_child(name_row)
	var name_edit := LineEdit.new()
	_name_edit = name_edit
	name_edit.text = Settings.player_name
	name_edit.max_length = 14
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.custom_minimum_size = Vector2(0.0, 36.0)
	name_edit.text_changed.connect(func(t: String) -> void:
		Settings.player_name = t
		Settings.name_set = not t.strip_edges().is_empty()
		_update_profile())
	name_edit.focus_exited.connect(Settings.save_settings)
	name_edit.text_submitted.connect(func(_t: String) -> void:
		Settings.save_settings()
		name_edit.release_focus())
	name_row.add_child(name_edit)
	var name_btn := Button.new()
	name_btn.text = "ÄNDERN"
	name_btn.custom_minimum_size = Vector2(96.0, 36.0)
	name_btn.pressed.connect(func() -> void:
		Audio.ui_click()
		_open_name_dialog(false))
	name_row.add_child(name_btn)
	box.add_child(_setting_label("FARBE"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for i in PlayerColors.COUNT:
		var b := Button.new()
		b.custom_minimum_size = Vector2(36.0, 36.0)
		b.tooltip_text = PlayerColors.color_name(i)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(_pick_color.bind(i))
		b.mouse_entered.connect(Audio.ui_hover)
		row.add_child(b)
		_swatches.append(b)
	_update_swatches()


func _pick_color(i: int) -> void:
	Settings.color_index = i
	Settings.save_settings()
	Audio.ui_click()
	_apply_color_visual(i)


func _update_swatches() -> void:
	for i in _swatches.size():
		var col := PlayerColors.color(i)
		var sel := i == Settings.color_index
		_swatches[i].add_theme_stylebox_override("normal", _panel_style(col, 6, 3 if sel else 0, Color.WHITE))
		_swatches[i].add_theme_stylebox_override("hover", _panel_style(col.lightened(0.2), 6, 2, Color.WHITE))
		_swatches[i].add_theme_stylebox_override("pressed", _panel_style(col.darkened(0.2), 6, 3, Color.WHITE))
		_swatches[i].add_theme_stylebox_override("focus", _panel_style(col, 6, 3, Color.WHITE))


func _update_profile() -> void:
	_profile.text = "%s  •  %s" % [Settings.player_name.to_upper(), PlayerColors.color_name(Settings.color_index)]


func _open_name_dialog(mandatory: bool) -> void:
	if is_instance_valid(_name_dialog):
		return
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	_name_dialog = NameDialog.new()
	layer.add_child(_name_dialog)
	_name_dialog.setup(mandatory, Settings.player_name)
	_name_dialog.confirmed.connect(func(n: String) -> void:
		Settings.player_name = n
		Settings.name_set = true
		Settings.save_settings()
		if is_instance_valid(_name_edit):
			_name_edit.text = n
		_update_profile()
		layer.queue_free()
		_name_dialog = null
		if _first_button != null:
			_first_button.grab_focus())
	_name_dialog.cancelled.connect(func() -> void:
		layer.queue_free()
		_name_dialog = null
		if _first_button != null:
			_first_button.grab_focus())


func _after_ready() -> void:
	if not Settings.name_set:
		_open_name_dialog(true)  # erster Start: Name ist Pflicht
		return
	if _first_button != null:
		_first_button.grab_focus()
