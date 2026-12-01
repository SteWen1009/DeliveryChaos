extends Node
## Automatischer Testlauf (Start: --test-shots <Ordner>): Menü, Autopilot-Runde, Lieferungen,
## Ergebnisbild. Speichert Screenshots und schreibt [WH]-Zeilen ins Log.

var _dir: String
var _arena: Node
var _fps_sum: float = 0.0
var _fps_n: int = 0


func _ready() -> void:
	_dir = App.test_dir if App.test_dir != "" else "user://shots"
	DirAccess.make_dir_recursive_absolute(_dir)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_dir, shot_name])
	print("[WH] screenshot ", shot_name)


func _perf() -> void:
	App.goto_arena()
	await get_tree().create_timer(float(OS.get_environment("DC_WAIT") if OS.get_environment("DC_WAIT") != "" else "6")).timeout
	var n := 0
	var sum := 0.0
	for i in 300:
		await get_tree().process_frame
		sum += Engine.get_frames_per_second()
		n += 1
	print("[WH] perf %s %s fps=%.1f" % [Settings.preset_name(), Settings.gfx, sum / float(n)])
	get_tree().quit(0)


func _look() -> void:
	App.goto_arena()
	await get_tree().create_timer(14.0).timeout
	var cart: Cart = get_tree().current_scene.cart
	cart.input_locked = true
	await _shot("look_a")
	# Nahaufnahmen von Figur und Wagen
	var rig: CameraRig = get_tree().current_scene.rig
	rig.set_process(false)
	var base := cart.global_position - Vector3(0.0, Cart.RIDE_H, 0.0)
	var fwd := cart.get_forward()
	var right := fwd.cross(Vector3.UP)
	var views := {
		"look_cart": [base + right * 2.4 + fwd * 0.2 + Vector3(0, 1.3, 0), base + Vector3(0, 0.6, 0)],
		"look_face": [base - fwd * 2.3 + right * 0.8 + Vector3(0, 1.75, 0), base - fwd * 1.0 + Vector3(0, 1.62, 0)],
	}
	# Eigene Ansichten: DC_VIEWS="name=x,y,z>tx,ty,tz|name2=..." (Weltkoordinaten, Kamera > Ziel)
	var custom := OS.get_environment("DC_VIEWS")
	if custom != "":
		views = {}
		for part in custom.split("|"):
			var kv := part.split("=")
			var ends := kv[1].split(">")
			var a3 := ends[0].split(",")
			var b3 := ends[1].split(",")
			views[kv[0]] = [Vector3(float(a3[0]), float(a3[1]), float(a3[2])), Vector3(float(b3[0]), float(b3[1]), float(b3[2]))]
	cart.rider.set_head_visible(true)
	cart.model.set_flag_visible(true)
	for k in views:
		rig.global_transform = Transform3D(Basis.looking_at(views[k][1] - views[k][0], Vector3.UP), views[k][0])
		rig.camera.fov = 38.0 if custom == "" else 62.0
		await _shot(k)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


func _mp_ui() -> void:
	await get_tree().create_timer(4.0).timeout
	var menu := get_tree().current_scene
	menu._open_multiplayer()
	await get_tree().create_timer(1.0).timeout
	await _shot("mp_1_home")
	var mp: MpScreens = menu._mp
	mp._show_join()
	await get_tree().create_timer(5.0).timeout
	await _shot("mp_2_join")
	mp._on_create()
	await get_tree().create_timer(3.0).timeout
	Net.set_bots(2)
	Net.set_mode(1)
	await get_tree().create_timer(1.0).timeout
	var old_clip := DisplayServer.clipboard_get()
	mp._copy_code()
	await get_tree().create_timer(0.3).timeout
	print("[NET] Zwischenablage nach Kopieren: '", DisplayServer.clipboard_get(), "' | Code: '", Net.code, "' | Knopf: ", mp._copy_btn.text)
	await _shot("mp_3_lobby")
	# Einfügen auf der Beitreten-Seite: Text mit Zusatzwörtern
	var code_before := Net.code
	DisplayServer.clipboard_set("Komm ins Spiel, mein Code: %s  bis gleich!" % Net.code.to_lower())
	Net.leave()
	mp._show_join()
	await get_tree().create_timer(0.5).timeout
	var dummy := Button.new()
	mp.add_child(dummy)
	mp._paste_code(dummy)
	print("[NET] Einfuegen ergibt: '", mp._code_edit.text, "' (Code war ", code_before, ")")
	DisplayServer.clipboard_set(old_clip)
	Net.leave()
	get_tree().quit(0)


func _pad_btn(button: int, pressed: bool = true) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _pad_tap(button: int) -> void:
	_pad_btn(button, true)
	await get_tree().create_timer(0.12).timeout
	_pad_btn(button, false)
	await get_tree().create_timer(0.25).timeout


func _focus_name() -> String:
	var f := get_viewport().gui_get_focus_owner()
	if f == null:
		return "KEINER"
	var t: Variant = f.text if "text" in f else f.name
	return "%s: %s" % [f.get_class(), str(t).replace("
", " | ")]


## Menü nur mit simuliertem Xbox-Controller bedienen.
func _pad_menu() -> void:
	await get_tree().create_timer(4.5).timeout
	var menu := get_tree().current_scene
	print("[PAD] Start-Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] nach Steuerkreuz unten: ", _focus_name())
	await _pad_tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.8).timeout
	print("[PAD] A auf Mehrspieler -> Fenster offen: ", is_instance_valid(menu._mp), " | Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] Mehrspieler: unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_B)
	await get_tree().create_timer(0.6).timeout
	print("[PAD] B -> Mehrspieler zu: ", not is_instance_valid(menu._mp) or menu._mp == null, " | Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _pad_tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.8).timeout
	print("[PAD] A auf Bestenliste -> offen: ", is_instance_valid(menu._board), " | Fokus: ", _focus_name())
	await _shot("board_empty_or_filled")
	await _pad_tap(JOY_BUTTON_B)
	await get_tree().create_timer(0.5).timeout
	print("[PAD] B -> Bestenliste zu: ", not is_instance_valid(menu._board), " | Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _pad_tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.8).timeout
	print("[PAD] A auf Einstellungen -> offen: ", is_instance_valid(menu._settings_overlay), " | Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] Einstellungen: unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_B)
	await get_tree().create_timer(0.6).timeout
	print("[PAD] B -> Einstellungen zu: ", not is_instance_valid(menu._settings_overlay), " | Fokus: ", _focus_name())
	print("[PAD] Einstellungen: Fokus nach Schliessen: ", _focus_name())
	# Beitreten-Seite: Bildschirmtastatur
	await _pad_tap(JOY_BUTTON_DPAD_UP)
	await _pad_tap(JOY_BUTTON_DPAD_UP)
	await _pad_tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.8).timeout
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _pad_tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.8).timeout
	print("[PAD] Beitreten-Seite, Fokus: ", _focus_name())
	for i in 3:
		await _pad_tap(JOY_BUTTON_A)
		await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	var code_edit: LineEdit = menu._mp._code_edit
	print("[PAD] Code getippt: '", code_edit.text, "' | Fokus: ", _focus_name())
	await _pad_tap(JOY_BUTTON_B)
	await get_tree().create_timer(0.5).timeout
	print("[PAD] B auf Beitreten -> Startseite, Fokus: ", _focus_name())
	get_tree().quit(0)


func _mp_client_ui(dir: String) -> void:
	await get_tree().create_timer(4.0).timeout
	var menu := get_tree().current_scene
	var code := ""
	var waited := 0.0
	while waited < 40.0:
		if FileAccess.file_exists(dir + "/code.txt"):
			code = FileAccess.get_file_as_string(dir + "/code.txt")
			if code.length() == 6:
				break
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	menu._open_multiplayer()
	await get_tree().create_timer(0.8).timeout
	var mp: MpScreens = menu._mp
	mp._join(code)
	await get_tree().create_timer(6.0).timeout
	await _shot("mp_client_lobby")
	print("[NET] client lobby: modus=", Net.lobby.get("mode"), " ich=", Net.my_id)
	mp._pick_color(3)
	await get_tree().create_timer(2.5).timeout
	print("[CT] e fertig")
	var mine := -1
	for p in Net.lobby["players"]:
		if int(p["id"]) == Net.my_id:
			mine = int(p["color"])
	print("[NET] client: Farbe nach Wunsch grün(3) -> Lobby sagt ", mine)
	await _shot("mp_client_color")
	Net.leave()
	get_tree().quit(0)


func _colortest() -> void:
	await get_tree().create_timer(4.0).timeout
	var menu := get_tree().current_scene
	print("[CT] 1 restyle")
	UiKit.restyle(menu)
	await get_tree().create_timer(0.3).timeout
	print("[CT] 2 cart model")
	menu._cart_model.set_color(PlayerColors.color(3))
	await get_tree().create_timer(0.3).timeout
	print("[CT] 3 rider")
	menu._rider.set_color(PlayerColors.color(3))
	await get_tree().create_timer(0.3).timeout
	print("[CT] 4 light")
	menu._key_light.light_color = PlayerColors.color(3)
	await get_tree().create_timer(0.3).timeout
	print("[CT] 5 buttons")
	for b in menu._menu_buttons:
		menu._style_menu_button(b)
	await get_tree().create_timer(0.3).timeout
	print("[CT] 6 apply all")
	Settings.color_index = 3
	menu._apply_color_visual(3)
	await get_tree().create_timer(1.0).timeout
	print("[CT] fertig")
	get_tree().quit(0)


## Alle Lebensmittel in zwei Reihen (frisch / verdorben) in der Arena aufstellen und fotografieren.
func _food_sheet() -> void:
	App.goto_arena()
	await get_tree().create_timer(8.0).timeout
	var arena := get_tree().current_scene
	var game: DeliveryGame = arena.game
	var cart: Cart = arena.cart
	cart.input_locked = true
	var rig: CameraRig = arena.rig
	rig.set_process(false)
	var items: Array[Parcel] = []
	for k in Food.COUNT:
		for row in 2:
			var pc := Parcel.new()
			arena.add_child(pc)
			pc.setup(k % 8 + 1, k, Color(0.14, 0.4, 0.9))
			pc.set_process(false)
			pc.set_beam_allowed(false)
			pc.on_pallet = true
			pc.position = Vector3(-8.0 + float(k) * 1.5, 0.0, 40.0 - float(row) * 1.6 - 14.0)
			pc.age = 0.0 if row == 0 else Food.LIFE[k] * 1.01
			pc._update_look(true)
			pc._model.rotation.y = 0.5
			items.append(pc)
	await get_tree().create_timer(1.0).timeout
	for k in Food.COUNT:
		var x := -8.0 + float(k) * 1.5
		var from := Vector3(x + 0.35, 0.95, 28.2)
		var to := Vector3(x, 0.15, 25.4)
		rig.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
		rig.camera.fov = 38.0
		await _shot("food_%02d" % k)
	get_tree().quit(0)


func _run() -> void:
	if OS.get_environment("DC_COLORTEST") != "":
		await _colortest()
		return
	if OS.get_environment("DC_MPCLIENT") != "":
		await _mp_client_ui(OS.get_environment("DC_MPCLIENT"))
		return
	if OS.get_environment("DC_PAD") != "":
		await _pad_menu()
		return
	if OS.get_environment("DC_MPUI") != "":
		await _mp_ui()
		return
	if OS.get_environment("DC_GAIT") != "":
		# Laufzyklus einfrieren: acht Phasen bei einem Tempo (DC_GAIT=Tempo in m/s), Seitenansicht
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ga := get_tree().current_scene
		var gc: Cart = ga.cart
		gc.input_locked = true
		gc.set_physics_process(false)
		var grig: CameraRig = ga.rig
		grig.set_process(false)
		gc.rider.set_head_visible(true)
		var gspd := float(OS.get_environment("DC_GAIT"))
		var gbase := gc.global_position - Vector3(0.0, Cart.RIDE_H, 0.0)
		var gfwd := gc.get_forward()
		var gright := gfwd.cross(Vector3.UP)
		for w in 60:
			gc.rider.update_pose(0.05, gspd, true, 0.0, false)  # Vorlehnung einschwingen lassen
		for i in 8:
			gc.rider.phase = float(i) / 8.0
			for k in 4:
				gc.rider.phase = float(i) / 8.0
				gc.rider.update_pose(0.0001, gspd, true, 0.0, false)
				await get_tree().process_frame
			var from := gbase + gright * 5.2 + Vector3(0.0, 1.0, 0.9)
			grig.global_transform = Transform3D(Basis.looking_at(gbase + Vector3(0.0, 0.9, 0.9) - from, Vector3.UP), from)
			grig.camera.fov = 30.0
			await _shot("gait_%d" % i)
		get_tree().quit(0)
		return
	if OS.get_environment("DC_BOARD") != "":
		# Bestenliste prüfen (speichert nichts): mehrere Namen, Verbesserung, Gleichstand, Groß-/Kleinschreibung
		await get_tree().create_timer(4.0).timeout
		Leaderboard._loaded = true
		Leaderboard._entries = {}
		print("[LB] Anna 5: ", Leaderboard.submit("Anna", 5, 7))
		print("[LB] Ben 8: ", Leaderboard.submit("Ben", 8, 10))
		print("[LB] anna 3 (schlechter): ", Leaderboard.submit("anna", 3, 4))
		print("[LB] ANNA 9 (besser): ", Leaderboard.submit("ANNA", 9, 12))
		print("[LB] Cleo 0: ", Leaderboard.submit("Cleo", 0, 0))
		print("[LB] Ben 8 gleich: ", Leaderboard.submit("Ben", 8, 10))
		for extra in ["Dora", "Emil", "Fiona", "Gustav", "Hanna"]:
			Leaderboard.submit(extra, 2 + extra.length() % 4, 3 + extra.length())
		for e in Leaderboard.sorted():
			print("[LB] ", e["name"], " ", e["deliveries"], "/", e["points"], " Runden ", e["rounds"])
		var bm := get_tree().current_scene
		bm._open_leaderboard()
		await get_tree().create_timer(0.8).timeout
		await _shot("board_menu")
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ba := get_tree().current_scene
		var bg: DeliveryGame = ba.game
		while bg.state != DeliveryGame.State.RUNNING:
			await get_tree().physics_frame
		bg.local().delivered = 4
		bg.local().points = 5
		bg.time_left = 0.2
		await get_tree().create_timer(4.0).timeout
		await _shot("board_result")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_CARRY") != "":
		# Essen aufnehmen und Bilder machen: stehend und im Lauf
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var cr := get_tree().current_scene
		var ccart: Cart = cr.cart
		var cgame: DeliveryGame = cr.game
		while cgame.state != DeliveryGame.State.RUNNING:
			await get_tree().physics_frame
		for t in 40:
			var tg := cgame.get_target()
			if tg.is_empty() or str(tg["kind"]) != "parcel":
				break
			ccart.teleport(Vector3(tg["pos"].x, 0.0, tg["pos"].z), 0.0)
			await _phys(40)
			if cgame.carrying != null:
				break
		print("[CARRY] traegt: ", cgame.carrying != null)
		await get_tree().create_timer(0.8).timeout
		await _shot("carry_a")
		ccart.input_locked = false
		ccart.use_player_input = false
		for i in 150:
			ccart.throttle = 1.0
			await get_tree().physics_frame
		await _shot("carry_b")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_MAPTEST") != "":
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var arm := get_tree().current_scene
		var cm: Cart = arm.cart
		cm.teleport(Vector3(-22.0, 0.0, 8.0), 2.2)
		await get_tree().create_timer(1.2).timeout
		for rot in [false, true]:
			Settings.map_rotate = rot
			await get_tree().create_timer(0.5).timeout
			print("[MAP] rot=", rot, " forward=", cm.get_forward(), " pos=", cm.global_position)
			await _shot("map_%s" % ("dreh" if rot else "norden"))
		get_tree().quit(0)
		return
	if OS.get_environment("DC_PADGAME") != "":
		# Controller im Spiel: Menü-Taste (Start) öffnet/schließt das Pause-Menü, X setzt den Wagen zurück
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ar := get_tree().current_scene
		var hud: GameHud = ar.hud
		var c: Cart = ar.cart
		await _pad_tap(JOY_BUTTON_START)
		print("[PAD] Start -> Pause offen: ", hud._pause != null)
		await _pad_tap(JOY_BUTTON_START)
		print("[PAD] Start nochmal -> Pause zu: ", hud._pause == null)
		# Wagen umkippen, dann mit X wieder aufstellen
		c.global_transform = Transform3D(c.global_transform.basis.rotated(Vector3.FORWARD, PI * 0.9), c.global_position + Vector3(0.0, 1.0, 0.0))
		c.linear_velocity = Vector3.ZERO
		print("[PAD] Wagen gekippt: Oben-Achse y=%.2f" % c.global_transform.basis.y.y)
		await _pad_tap(JOY_BUTTON_X)
		await get_tree().create_timer(0.4).timeout
		print("[PAD] X -> Wagen steht wieder: ", c.global_transform.basis.y.y > 0.8, " (y=%.2f)" % c.global_transform.basis.y.y)
		get_tree().quit(0)
		return
	if OS.get_environment("DC_FOOD") != "":
		await _food_sheet()
		return
	if OS.get_environment("DC_SETTINGS") != "":
		await get_tree().create_timer(4.0).timeout
		var sm := get_tree().current_scene
		sm._open_settings()
		await get_tree().create_timer(0.8).timeout
		var scr: SettingsScreen = sm._settings_overlay
		for i in 3:
			scr._show_tab(i, true)
			await get_tree().create_timer(0.5).timeout
			await _shot("settings_%d" % i)
		# Controller: Wert mit Steuerkreuz ändern, Reiter mit Schulterknopf, B schließt
		scr._show_tab(0, true)
		await get_tree().create_timer(0.3).timeout
		print("[PAD] Fokus Grafik: ", _focus_name())
		await _pad_tap(JOY_BUTTON_DPAD_DOWN)
		await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
		print("[PAD] nach unten+rechts: ", _focus_name(), " | Voreinstellung: ", Settings.preset_name(), " | ", Settings.gfx)
		await _pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
		print("[PAD] RB -> Reiter ", scr._tab, " Fokus: ", _focus_name())
		await _pad_tap(JOY_BUTTON_B)
		await get_tree().create_timer(0.6).timeout
		print("[PAD] B -> zu (Menue wird neu geladen, weil sich die Grafik geaendert hat): ", not is_instance_valid(scr))
		get_tree().quit(0)
		return
	if OS.get_environment("DC_MENU") != "":
		await get_tree().create_timer(5.0).timeout
		await _shot("menu_hoch")
		var m := get_tree().current_scene
		for t in [14.0, 28.0, 42.0]:
			m._menu_time = t
			await get_tree().create_timer(0.6).timeout
			await _shot("menu_orbit_%d" % int(t))
		get_tree().quit(0)
		return
	if App.look_only:
		await _look()
		return
	if App.perf_only:
		await _perf()
		return
	await get_tree().create_timer(2.5).timeout
	await _shot("01_menu")
	var menu := get_tree().current_scene
	if menu.has_method("_pick_color"):
		menu._pick_color(3)
		await get_tree().create_timer(0.8).timeout
		await _shot("01b_menu_gruen")
		menu._pick_color(0)
	App.goto_arena()
	await get_tree().create_timer(3.0).timeout
	_arena = get_tree().current_scene
	var guard := 0
	while _arena.get("game") == null and guard < 600:
		await get_tree().process_frame
		guard += 1
	var game: DeliveryGame = _arena.game
	var cart: Cart = _arena.cart
	print("[WH] arena bereit, parcels=", game.parcels.size(), " stations=", game.stations.size())
	await _shot("02_countdown")
	while game.state != DeliveryGame.State.RUNNING:
		await get_tree().physics_frame
	await _shot("03_go")

	cart.use_player_input = false
	await _physics_sheet(cart, game)

	# --- Autopilot: echtes Fahren zum Ziel ---
	var t := 0
	var stuck := 0
	var shots := {600: "04_drive_a", 1500: "05_drive_b"}
	while t < 2400 and game.state == DeliveryGame.State.RUNNING:
		var target := game.get_target()
		if not target.is_empty():
			_steer_to(cart, target["pos"])
		if cart.linear_velocity.length() < 0.6 and t > 240:
			stuck += 1
			if stuck > 240:
				cart.want_reset = true
				stuck = 0
		else:
			stuck = max(stuck - 2, 0)
		t += 1
		_fps_sum += Engine.get_frames_per_second()
		_fps_n += 1
		if shots.has(t):
			await _shot(shots[t])
		if t % 600 == 0:
			var ds := cart.debug_state()
			print("[WH] t=%ds geliefert=%d punkte=%d speed=%.1f lean=%.1f fps=%.0f" % [
				t / 120, game.delivered, game.points, ds["speed"], ds["lean_deg"], _fps_sum / maxf(_fps_n, 1)])
		await get_tree().physics_frame
	print("[WH] autopilot: geliefert=%d, mittlere FPS=%.1f" % [game.delivered, _fps_sum / maxf(_fps_n, 1)])

	# --- Regel-Test per Teleport: Aufheben, falsche Station, Lieferung, Serie ---
	cart.input_locked = true
	for i in 7:
		if game.state != DeliveryGame.State.RUNNING:
			break
		var tgt := game.get_target()
		if tgt.is_empty():
			break
		cart.teleport(Vector3(tgt["pos"].x, 0.0, tgt["pos"].z), 0.0)
		await _phys(60)
		if game.carrying != null:
			var carried_num := game.carrying.number
			if i == 2:
				# falsche Station: eine andere als die richtige anfahren
				for st in game.stations:
					if st.number != carried_num:
						cart.teleport(Vector3(st.position.x, 0.0, st.position.z), 0.0)
						break
				await _phys(40)
				print("[WH] falsche Station getestet, traegt noch=", game.carrying != null)
			var tgt2 := game.get_target()
			cart.teleport(Vector3(tgt2["pos"].x, 0.0, tgt2["pos"].z), 0.0)
			await _phys(60)
			if i == 3:
				await _shot("06_delivered")
		print("[WH] test %d: geliefert=%d punkte=%d serie=%d" % [i, game.delivered, game.points, game.streak])

	# --- Ende ---
	game.time_left = 0.5
	await get_tree().create_timer(1.5).timeout
	await _shot("07_time_up")
	await get_tree().create_timer(2.6).timeout
	await _shot("08_result")
	print("[WH] ende: geliefert=%d punkte=%d beste serie=%d rekord=%s" % [
		game.delivered, game.points, game.best_streak, str(game.new_record)])
	get_tree().quit(0)


## Einfache Zielsteuerung für den Autopiloten.
func _steer_to(cart: Cart, target: Vector3) -> void:
	var f := cart.get_forward()
	var fv := Vector2(f.x, f.z).normalized()
	var to := Vector2(target.x - cart.global_position.x, target.z - cart.global_position.z)
	var d := to.length()
	var tv := to.normalized()
	var right := Vector2(-fv.y, fv.x)
	var a := atan2(tv.dot(right), tv.dot(fv))
	cart.steer = clampf(a * 1.8, -1.0, 1.0)
	cart.throttle = 1.0 if absf(a) < 0.7 else 0.35
	if d < 8.0:
		cart.throttle = 0.45
	cart.want_jump = false


## Messwerte der Fahrphysik auf einer freien Gasse: Beschleunigung, Kurve, Bremsen, Sprung, Drehen.
func _physics_sheet(cart: Cart, game: DeliveryGame) -> void:
	for pad in _arena.info["pads"]:
		pad.queue_free()
	# Boost-Test: aus 8 m/s einmal boosten, Spitzentempo messen
	cart.teleport(Vector3(-42.0, 0.0, 27.0), 0.0)
	await _phys(120)
	cart.throttle = 0.6
	await _phys(180)
	var v_before := cart.forward_speed
	cart.boost()
	var v_peak := v_before
	for i in 150:
		await get_tree().physics_frame
		v_peak = maxf(v_peak, cart.forward_speed)
	print("[WH] boost: %.1f -> %.1f m/s (+%.1f)" % [v_before, v_peak, v_peak - v_before])
	cart.teleport(Vector3(-42.0, 0.0, 27.0), 0.0)
	await _phys(120)
	cart.throttle = 1.0
	cart.steer = 0.0
	var top := 0.0
	for i in 600:
		await get_tree().physics_frame
		top = maxf(top, cart.forward_speed)
		if i % 120 == 119:
			print("[WH] gas t=%ds v=%.1f m/s (%.0f km/h) z=%.1f" % [(i + 1) / 120, cart.forward_speed, cart.forward_speed * 3.6, cart.global_position.z])
		if cart.global_position.z < -24.0:
			break
	print("[WH] hoechsttempo=%.1f m/s (%.0f km/h)" % [top, top * 3.6])
	# Kurve mit vollem Einschlag
	cart.steer = 1.0
	var max_lean := 0.0
	var slid := false
	for i in 90:
		await get_tree().physics_frame
		max_lean = maxf(max_lean, absf(cart.lean))
		slid = slid or cart.sliding
	print("[WH] kurve: lean=%.1f grad, rutscht=%s, yaw=%.2f rad/s, seitlich=%.1f m/s" % [rad_to_deg(max_lean), str(slid), cart.yaw_rate, cart.side_speed])
	await _shot("04a_kurve")
	cart.steer = 0.0
	cart.throttle = -1.0
	var brake_ticks := 0
	while cart.forward_speed > 0.8 and brake_ticks < 600:
		await get_tree().physics_frame
		brake_ticks += 1
	print("[WH] bremsen: %.2f s bis Stillstand" % (float(brake_ticks) / 120.0))
	cart.throttle = 0.0
	await _phys(120)
	# Sprung aus dem Stand
	var y0 := cart.global_position.y
	var apex := y0
	cart.want_jump = true
	await _phys(2)
	cart.want_jump = false
	for i in 300:
		await get_tree().physics_frame
		apex = maxf(apex, cart.global_position.y)
	print("[WH] sprung: %.2f m hoch" % (apex - y0))
	await _shot("04b_nach_sprung")
	# Drehen auf der Stelle
	await _phys(60)
	cart.steer = 1.0
	await _phys(30)
	print("[WH] drehen im Stand: %.2f rad/s bei v=%.2f" % [cart.yaw_rate, cart.linear_velocity.length()])
	cart.steer = 0.0
	cart.throttle = 0.0
	cart.teleport(Vector3(0.0, 0.0, 34.0), 0.0)
	await _phys(60)
