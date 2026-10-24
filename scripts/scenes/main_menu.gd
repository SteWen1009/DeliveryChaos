extends Node3D
## Spielmenü: Die UI liegt vor einer echten 3D-Ansicht der Lagerhalle.

const PAPER := Color("f3f6f8")
const MUTED := Color("afbdc8")
const INK := Color("071018")

var _accent: Color
var _camera: Camera3D
var _showcase: Node3D
var _rider: Rider
var _cart_model: CartModel
var _profile: Label
var _swatches: Array[Button] = []
var _mp: MpScreens
var _name_dialog: NameDialog
var _name_edit: LineEdit
var _pivot: Node3D
var _studio_label: Label
var _key_light: OmniLight3D
var _first_button: Button
var _menu_buttons: Array[Button] = []
var _notice: Label
var _settings_overlay: ColorRect
var _menu_time := 0.0


func _ready() -> void:
	Settings.use_menu_quality()
	_accent = PlayerColors.color(Settings.color_index)
	Audio.play_menu_ambience()
	_build_world()
	# Texturen für die Runde schon jetzt vorbereiten (falls anders als die Menü-Stufe)
	if Settings.quality != Settings.active_quality:
		HallBuilder.warm_textures(Settings.quality)
	_build_interface()
	_after_ready.call_deferred()


func _build_world() -> void:
	EnvKit.apply_viewport(get_viewport(), Settings.active_quality)

	var environment := WorldEnvironment.new()
	environment.environment = EnvKit.make_environment(Settings.active_quality)
	add_child(environment)
	add_child(EnvKit.make_sun(Settings.active_quality))

	# Echte, kleinere Lagerhalle als ruhige Menü-Kulisse.
	var hall := HallBuilder.build({
		"half_x": 31.0,
		"half_z": 27.0,
		"rows": [-25.0, -19.0, 19.0, 25.0],
		"row_len": 48.0,
		"colliders": false,
		"quality": Settings.active_quality,
		"seed": 7307,
		"density": 0.72,
	})
	add_child(hall)

	_showcase = Node3D.new()
	_showcase.name = "MenuCartShowcase"
	_showcase.position = Vector3(0.0, 0.0, 3.0)
	add_child(_showcase)
	var cart := CartModel.new()
	cart.set_color(_accent)
	cart.set_flag_visible(true)
	_showcase.add_child(cart)
	_cart_model = cart
	_rider = Rider.new()
	_rider.position = Vector3(0.0, 0.0, CartModel.STANCE_Z)
	_rider.model = cart
	_rider.set_color(_accent)
	_showcase.add_child(_rider)

	# Drehpunkt in der Mitte von Figur + Wagen: Kamera und Lichter kreisen gemeinsam darum
	_pivot = Node3D.new()
	_pivot.name = "OrbitPivot"
	_pivot.position = Vector3(0.0, 1.0, 3.25)
	add_child(_pivot)
	_key_light = _add_showcase_light(Vector3(-3.0, 3.4, 3.6), _accent, 5.0, 11.0)
	_add_showcase_light(Vector3(3.0, 2.2, -3.4), Color("f29b4b"), 3.6, 9.0)

	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	_camera.current = true
	_camera.fov = 44.0
	_camera.near = 0.03
	_camera.far = 180.0
	_camera.attributes = EnvKit.make_camera_attributes(Settings.active_quality, true)
	_pivot.add_child(_camera)
	_update_camera(0.0)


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

	var logo := VBoxContainer.new()
	logo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo.position = Vector2(62.0, 48.0)
	logo.add_theme_constant_override("separation", 0)
	layer.add_child(logo)
	var studio := Label.new()
	studio.text = "NACHTSCHICHT  •  LAGER 07"
	studio.add_theme_color_override("font_color", _accent)
	_studio_label = studio
	studio.add_theme_font_size_override("font_size", 14)
	logo.add_child(studio)
	var title := Label.new()
	title.text = "DELIVERY CHAOS"
	title.add_theme_color_override("font_color", PAPER)
	title.add_theme_font_size_override("font_size", 42)
	logo.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "EINKAUFSWAGEN-RENNEN"
	subtitle.add_theme_color_override("font_color", MUTED)
	subtitle.add_theme_font_size_override("font_size", 13)
	logo.add_child(subtitle)

	var menu_panel := PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	menu_panel.position = Vector2(62.0, -166.0)
	menu_panel.size = Vector2(392.0, 332.0)
	menu_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.015, 0.034, 0.055, 0.78), 8, 1, Color(0.65, 0.78, 0.86, 0.18)))
	layer.add_child(menu_panel)
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 7)
	menu_panel.add_child(menu)
	menu.add_child(_menu_button("EINZELSPIELER", "Fahrhalle starten", true, _start_singleplayer))
	menu.add_child(_menu_button("MEHRSPIELER", "Online mit Freunden und Computern", false, _open_multiplayer))
	menu.add_child(_menu_button("EINSTELLUNGEN", "Grafik, Ton & Steuerung", false, _open_settings))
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
	button.custom_minimum_size = Vector2(362.0, 71.0)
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
	if is_instance_valid(_key_light):
		_key_light.light_color = _accent
	UiKit.restyle(self)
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


func _start_singleplayer() -> void:
	_notice.text = "FAHRHALLE WIRD GELADEN …"
	App.goto_arena()


func _open_multiplayer() -> void:
	if is_instance_valid(_mp):
		return
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_mp = MpScreens.new()
	layer.add_child(_mp)
	_mp.closed.connect(func() -> void:
		layer.queue_free()
		_mp = null
		if _menu_buttons.size() > 1:
			_menu_buttons[1].grab_focus())
	_mp.color_picked.connect(_apply_color_visual)
	_mp.start_game.connect(func() -> void:
		_notice.text = "RUNDE WIRD GELADEN …"
		App.goto_arena())


func _open_settings() -> void:
	if is_instance_valid(_settings_overlay):
		return
	_settings_overlay = ColorRect.new()
	_settings_overlay.color = Color(0.005, 0.012, 0.02, 0.72)
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_settings_overlay)

	var window := PanelContainer.new()
	window.set_anchors_preset(Control.PRESET_CENTER)
	window.position = Vector2(-270.0, -300.0)
	window.size = Vector2(540.0, 600.0)
	window.add_theme_stylebox_override("panel", _panel_style(Color("102030"), 10, 1, Color(_accent, 0.75)))
	_settings_overlay.add_child(window)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 13)
	window.add_child(content)

	var heading := Label.new()
	heading.text = "EINSTELLUNGEN"
	heading.add_theme_color_override("font_color", PAPER)
	heading.add_theme_font_size_override("font_size", 26)
	content.add_child(heading)
	content.add_child(_setting_label("GRAFIKQUALITÄT"))
	var quality := OptionButton.new()
	quality.custom_minimum_size = Vector2(0.0, 40.0)
	for name in Settings.QUALITY_NAMES:
		quality.add_item(name)
	quality.select(Settings.quality)
	quality.item_selected.connect(_set_quality)
	content.add_child(quality)

	var fullscreen := CheckButton.new()
	fullscreen.text = "Vollbild"
	fullscreen.button_pressed = Settings.fullscreen
	fullscreen.toggled.connect(_set_fullscreen)
	content.add_child(fullscreen)
	var vsync := CheckButton.new()
	vsync.text = "Vertikale Synchronisierung"
	vsync.button_pressed = Settings.vsync
	vsync.toggled.connect(_set_vsync)
	content.add_child(vsync)
	content.add_child(_setting_label("MUSIK / AMBIENTE"))
	content.add_child(_volume_slider(Settings.vol_music, _set_music_volume))
	content.add_child(_setting_label("EFFEKTE"))
	content.add_child(_volume_slider(Settings.vol_sfx, _set_sfx_volume))
	content.add_child(_setting_label("WAGEN & FIGUR"))
	content.add_child(_volume_slider(Settings.vol_cart, _set_cart_volume))

	var close := Button.new()
	close.text = "SPEICHERN UND ZURÜCK"
	close.custom_minimum_size = Vector2(0.0, 45.0)
	close.add_theme_color_override("font_color", INK)
	close.add_theme_stylebox_override("normal", _panel_style(_accent, 5, 0, Color.TRANSPARENT))
	close.pressed.connect(Audio.ui_confirm)
	close.pressed.connect(_close_settings)
	content.add_child(close)
	quality.grab_focus()


func _setting_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MUTED)
	label.add_theme_font_size_override("font_size", 12)
	return label


func _volume_slider(value: float, callback: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.value_changed.connect(callback)
	return slider


func _set_quality(index: int) -> void:
	Settings.quality = index


func _set_fullscreen(enabled: bool) -> void:
	Settings.fullscreen = enabled
	Settings.apply_window()


func _set_vsync(enabled: bool) -> void:
	Settings.vsync = enabled
	Settings.apply_window()


func _set_music_volume(value: float) -> void:
	Settings.vol_music = value
	Audio.refresh_volumes()


func _set_sfx_volume(value: float) -> void:
	Settings.vol_sfx = value
	Audio.refresh_volumes()


func _set_cart_volume(value: float) -> void:
	Settings.vol_cart = value
	Audio.refresh_volumes()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_instance_valid(_settings_overlay):
		get_viewport().set_input_as_handled()
		_close_settings()


## Controller: Wenn nichts den Fokus hat, ersten Knopf fokussieren (sonst reagiert A/Steuerkreuz nicht).
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6):
		if get_viewport().gui_get_focus_owner() == null and _first_button != null and not is_instance_valid(_mp) and not is_instance_valid(_settings_overlay) and not is_instance_valid(_name_dialog):
			_first_button.grab_focus()


func _close_settings() -> void:
	Settings.save_settings()
	_settings_overlay.queue_free()
	_settings_overlay = null
	if _menu_buttons.size() > 2:
		_menu_buttons[2].grab_focus()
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


## Nach einer Online-Runde zurück im Menü: Warteraum wieder öffnen bzw. Hinweis zeigen.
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
	if _first_button != null and not Net.is_online():
		_first_button.grab_focus()
	if Net.is_online():
		_open_multiplayer()
	elif App.menu_notice != "":
		_notice.text = App.menu_notice.to_upper()
		App.menu_notice = ""
