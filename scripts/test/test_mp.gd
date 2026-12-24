extends Node
## Netzwerktest (zwei Prozesse): Start mit
##   --mp-host <modus 0|1> <bots> <menschen> <ordner>   und   --mp-join <ordner>
## Host und Mitspieler fahren mit dem Bot-Fahrer automatisch, Ergebnis wird als [NET]-Zeile geloggt.

var _args: PackedStringArray


func _ready() -> void:
	_args = App.test_mp_args
	if App.test_mp == "host":
		_host()
	else:
		_join()


func _log(s: String) -> void:
	print("[NET] ", s)


func _wait_game() -> DeliveryGame:
	var guard := 0
	while guard < 1200:
		var sc := get_tree().current_scene
		if sc != null and sc.get("game") != null and sc.get("cart") != null:
			return sc.game
		guard += 1
		await get_tree().process_frame
	return null


func _attach_driver(game: DeliveryGame) -> void:
	var sc := get_tree().current_scene
	var nav := NavGrid.new()
	nav.build(sc.info["solids"], Yard.HALF_X, Yard.HALF_Z)
	var bd := BotDriver.new()
	sc.add_child(bd)
	bd.setup(sc.cart, game.local(), game, nav)
	bd.skill = 0.8


func _play(game: DeliveryGame, tag: String) -> void:
	_attach_driver(game)
	var t := 0.0
	var next_log := 10.0
	var moved_check := {}
	var shots := 0
	while game.state != DeliveryGame.State.ENDED and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if OS.get_environment("DC_SHOT") != "" and t >= 9.0 + 6.0 * shots:  # alle 6 s ein Bild (nur mit Fenster)
			get_viewport().get_texture().get_image().save_png(OS.get_environment("DC_SHOT").replace(".png", "_%s_%d.png" % [tag, shots]))
			shots += 1
		for id in game.players:
			var p: PlayerState = game.players[id]
			if not p.is_local and is_instance_valid(p.cart):
				var cp := p.cart.global_position
				if moved_check.has(id):
					moved_check[id] = maxf(moved_check[id], cp.distance_to(moved_check[id + 1000]))
				else:
					moved_check[id] = 0.0
					moved_check[id + 1000] = cp
		if t >= next_log:
			next_log += 10.0
			var s := ""
			for id in game.players:
				var p2: PlayerState = game.players[id]
				s += "%s=%dP/%dPkt " % [p2.player_name, p2.points, p2.delivered]
			_log("%s t=%ds state=%d zeit=%.0f | %s" % [tag, int(t), game.state, game.run_time, s])
	await get_tree().create_timer(4.5).timeout
	if OS.get_environment("DC_SHOT") != "" and tag == "CLIENT":
		get_viewport().get_texture().get_image().save_png(OS.get_environment("DC_SHOT").replace(".png", "_ende.png"))
	var out := ""
	for id in game.players:
		var p3: PlayerState = game.players[id]
		var mv := float(moved_check.get(id, -1.0))
		out += "%s: %d Punkte, %d Bomben, bewegt=%.0fm | " % [p3.player_name, p3.points, p3.delivered, mv]
	_log("%s ENDE state=%d modus=%d | %s" % [tag, game.state, game.mode, out])
	var res := game.last_result
	if not res.is_empty():
		var names := ""
		for e in res["ranking"]:
			names += "%s(%d Pkt, %.0fs) " % [e["name"], int(e["points"]), float(e["time"])]
		_log("%s ERGEBNIS: team=%d gewinner=%d rang: %s" % [tag, int(res["team_points"]), int(res["winner"]), names])
	else:
		_log("%s KEIN ERGEBNIS EMPFANGEN" % tag)
	Net.leave()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


func _host() -> void:
	var mode := int(_args[0])
	var bots := int(_args[1])
	var humans := int(_args[2])
	var dir := _args[3]
	Net.test_fuse = float(OS.get_environment("DC_FUSE")) if OS.get_environment("DC_FUSE") != "" else 26.0
	Net.game_start.connect(func(_c: Dictionary) -> void: App.goto_arena())
	Net.host_game()
	var r: Array = await Net.join_result
	_log("host: erstellt ok=%s code=%s grund=%s override=%s" % [str(r[0]), Net.code, str(r[1]), Net.broker_override])
	if not bool(r[0]):
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "/code.txt", FileAccess.WRITE)
	f.store_string(Net.code)
	f.close()
	Net.set_mode(mode)
	Net.set_bots(bots)
	var waited := 0.0
	while waited < 60.0:
		var n := (Net.lobby["players"] as Array).size() - int(Net.lobby["bots"])
		if n >= humans:
			break
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	var names := ""
	for p in Net.lobby["players"]:
		names += "%s[%s,farbe %d] " % [p["name"], "Bot" if bool(p["bot"]) else "Mensch", int(p["color"])]
	_log("host: lobby bereit: %s" % names)
	var extra := float(OS.get_environment("DC_HOSTWAIT")) if OS.get_environment("DC_HOSTWAIT") != "" else 0.0
	if extra > 0.0:
		await get_tree().create_timer(extra).timeout
		var cols := ""
		for p in Net.lobby["players"]:
			cols += "%s=farbe %d  " % [p["name"], int(p["color"])]
		_log("host: Lobby nach Wartezeit: %s (modus %d)" % [cols, int(Net.lobby["mode"])])
	await get_tree().create_timer(1.5).timeout
	Net.start_game_as_host()
	var game := await _wait_game()
	if game == null:
		_log("host: Arena nicht gestartet")
		get_tree().quit(1)
		return
	_log("host: runde laeuft, modus=%d spieler=%d" % [game.mode, game.players.size()])
	await _play(game, "HOST")


func _join() -> void:
	var dir := _args[0]
	Net.game_start.connect(func(_c: Dictionary) -> void: App.goto_arena())
	var code := ""
	var waited := 0.0
	while waited < 60.0:
		if FileAccess.file_exists(dir + "/code.txt"):
			code = FileAccess.get_file_as_string(dir + "/code.txt")
			if code.length() == 6:
				break
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	await get_tree().create_timer(1.0).timeout
	Net.join_game(code)
	var r: Array = await Net.join_result
	_log("client: beigetreten ok=%s id=%d grund=%s" % [str(r[0]), Net.my_id, str(r[1])])
	if not bool(r[0]):
		get_tree().quit(1)
		return
	var game := await _wait_game()
	if game == null:
		_log("client: Arena nicht gestartet")
		get_tree().quit(1)
		return
	_log("client: runde laeuft, modus=%d spieler=%d lokal=%d" % [game.mode, game.players.size(), game.local_id])
	await _play(game, "CLIENT")
