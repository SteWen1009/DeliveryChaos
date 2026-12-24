extends Node3D
## Runde "Bombenkurier": Industriehof mit 8 Sprengkammern. Einzelspieler, Miteinander oder Gegeneinander
## (online, mit Computergegnern). Die Konfiguration kommt aus Net.game_config bzw. wird für Einzelspieler gebaut.

var cart: Cart  ## eigener Wagen
var game: DeliveryGame
var hud: GameHud
var rig: CameraRig
var info: Dictionary = {}
var carts: Dictionary = {}  # id -> Cart | RemoteCart
var bots: Array[BotDriver] = []
var nav: NavGrid

var _tags: Dictionary = {}  # id -> Label3D (Namensschilder an Bots auf dem Host)
var _tag_t: float = 0.0


func _solo_config() -> Dictionary:
	return {
		"mode": DeliveryGame.MODE_SOLO, "level": 1, "seed": randi() % 100000,
		"test_fuse": float(OS.get_environment("DC_FUSE")) if App.test_mode and OS.get_environment("DC_FUSE") != "" else 0.0,
		"players": [{"id": 0, "name": Settings.player_name, "color": Settings.color_index, "bot": false}],
	}


func _ready() -> void:
	Settings.use_game_quality()
	EnvKit.apply_viewport(get_viewport())

	var dbg := OS.get_environment("DC_DEBUG")
	var env := WorldEnvironment.new()
	env.environment = EnvKit.make_environment()
	if dbg.contains("noenv"):
		env.environment.ssao_enabled = false
		env.environment.glow_enabled = false
		env.environment.fog_enabled = false
	add_child(env)
	var sun := EnvKit.make_sun()
	if dbg.contains("noshadow"):
		sun.shadow_enabled = false
	add_child(sun)

	info = Yard.build(self)  # feste Zufallszahl: bei allen Spielern derselbe Hof

	var online := Net.is_online() and not Net.game_config.is_empty() and Net.in_game
	var cfg: Dictionary = Net.game_config if online else _solo_config()
	var local_id: int = Net.my_id if online else 0
	var is_host: bool = (not online) or Net.role == Net.Role.HOST
	var plist: Array = cfg["players"]

	# --- Wagen: eigener (Physik), Bots auf dem Host (Physik), alle anderen als Proxy ---
	var spawn: Vector3 = info["spawn"]
	var n := plist.size()
	var spawn_at := {}
	for i in n:
		var pd: Dictionary = plist[i]
		var id := int(pd["id"])
		var sp := spawn + Vector3((float(i) - float(n - 1) * 0.5) * 3.2, 0.0, 0.0)
		spawn_at[id] = sp
		var col := PlayerColors.color(int(pd["color"]))
		if id == local_id or (bool(pd["bot"]) and is_host):
			var c := Cart.new()
			c.name = "Cart%d" % id
			add_child(c)
			carts[id] = c
			c.set_color(col)
			if id != local_id:
				c.use_player_input = false
				var tag := RemoteCart.make_tag(str(pd["name"]), col)
				c.visual.add_child(tag)
				_tags[id] = tag
				c.model.set_flag_visible(true)
		else:
			var rc := RemoteCart.new()
			rc.name = "Remote%d" % id
			add_child(rc)
			rc.setup(col, str(pd["name"]))
			carts[id] = rc
	await get_tree().physics_frame
	for id in carts:
		var sp2: Vector3 = spawn_at[id]
		if carts[id] is Cart:
			(carts[id] as Cart).teleport(sp2, 0.0)
		else:
			(carts[id] as RemoteCart).place(sp2 + Vector3(0.0, Cart.RIDE_H, 0.0), 0.0)
	cart = carts[local_id]
	cart.input_locked = true

	rig = CameraRig.new()
	add_child(rig)
	rig.bind(cart)
	rig.make_current()
	rig.camera.attributes = EnvKit.make_camera_attributes(false)

	game = DeliveryGame.new()
	game.name = "Game"
	add_child(game)
	game.setup(info, info["root"], cfg, carts)

	# Computergegner (nur auf dem Host)
	var has_bots := false
	for pd in plist:
		if bool(pd["bot"]):
			has_bots = true
	if is_host and has_bots:
		nav = NavGrid.new()
		nav.build(info["solids"], Yard.HALF_X, Yard.HALF_Z)
		for pd in plist:
			if bool(pd["bot"]):
				var id2 := int(pd["id"])
				var bd := BotDriver.new()
				add_child(bd)
				bd.setup(carts[id2] as Cart, game.players[id2], game, nav)
				bots.append(bd)

	var arrow := GuideArrow.new()
	arrow.game = game
	arrow.cart = cart
	add_child(arrow)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(game, cart, rig, info)

	Audio.use_arena_audio(cart, game)
	_hook_rumble()
	game.bomb_exploding.connect(_on_exploding)
	game.bomb_exploded.connect(_on_exploded)
	if is_host:
		game.start_round()


## Zünder abgelaufen: Beendet das die eigene Runde, schneidet die Kamera zur Bombe.
func _on_exploding(b: Bomb, ends_run: bool) -> void:
	if ends_run and (game.mode != Net.Mode.VERSUS or game.local().out):
		rig.cinematic(b.global_position)


func _on_exploded(pos: Vector3, ends_run: bool) -> void:
	if ends_run and (game.mode != Net.Mode.VERSUS or game.local().out):
		rig.cinematic_boom()
		if not game.online:
			# Zeitlupe kurz nach dem Knall, dann weich zurück
			Engine.time_scale = 0.22
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_interval(0.75)
			tw.tween_property(Engine, "time_scale", 1.0, 0.7)
		if game.mode == Net.Mode.VERSUS and game.state == DeliveryGame.State.RUNNING:
			for p: PlayerState in game.ranking():
				if not p.out:
					rig.watch(p.cart)
					break
	else:
		rig.shake(clampf(1.2 - rig.camera.global_position.distance_to(pos) / 60.0, 0.0, 1.0))


func _hook_rumble() -> void:
	cart.impact.connect(func(s: float) -> void: Rumble.pulse(0.35, clampf(s / 10.0, 0.25, 1.0), 0.28))
	cart.landed.connect(func(s: float) -> void: Rumble.pulse(0.25, clampf(s / 12.0, 0.15, 0.9), 0.2))
	cart.jumped.connect(func() -> void: Rumble.pulse(0.3, 0.0, 0.08))
	cart.boosted.connect(func() -> void: Rumble.pulse(0.7, 0.45, 0.4))
	game.bomb_picked.connect(func(_p) -> void: Rumble.pulse(0.45, 0.2, 0.1))
	game.bomb_delivered.connect(func(_st, _p, close: bool, _o) -> void:
		Rumble.pulse(0.6, 0.3, 0.35 if close else 0.22))
	game.bomb_exploded.connect(func(pos: Vector3, _e) -> void:
		var f := clampf(1.0 - rig.camera.global_position.distance_to(pos) / 70.0, 0.15, 1.0)
		Rumble.pulse(f, f, 0.9))
	game.bomb_dropped.connect(func() -> void: Rumble.pulse(0.2, 0.8, 0.35))
	game.countdown.connect(func(n: int) -> void:
		Rumble.pulse(0.4 if n == 0 else 0.0, 0.8 if n == 0 else 0.3, 0.14 if n == 0 else 0.08))
	game.round_over.connect(func(_r) -> void: Rumble.pulse(0.5, 0.5, 0.6))


func _physics_process(_delta: float) -> void:
	if cart != null and game != null and game.state == DeliveryGame.State.RUNNING:
		var ds := cart.debug_state()
		Rumble.drive(float(ds["speed"]), absf(float(ds["vr"])), int(ds["grounded"]) > 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Rumble.stop()


func _process(delta: float) -> void:
	if game == null:
		return
	_tag_t += delta
	if _tag_t >= 0.4:
		_tag_t = 0.0
		for id in game.players:
			var p: PlayerState = game.players[id]
			if p.is_local:
				continue
			var txt := "%s\n%d" % [p.player_name, p.points if game.mode != Net.Mode.COOP else p.delivered]
			if p.out:
				txt = "%s\nraus" % p.player_name
			if p.away:
				txt = "%s (weg)" % p.player_name
			if _tags.has(id):
				(_tags[id] as Label3D).text = txt
			elif carts[id] is RemoteCart:
				(carts[id] as RemoteCart).set_tag_text(txt)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and hud != null:
		get_viewport().set_input_as_handled()
		hud.toggle_pause()
