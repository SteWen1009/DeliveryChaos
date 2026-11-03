extends Node3D
## Runde "Lieferrausch": große Lagerhalle, 8 Stationen. Einzelspieler, Miteinander oder Gegeneinander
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
		"mode": DeliveryGame.MODE_SOLO, "round_sec": 120, "seed": randi() % 100000,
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

	var hall := HallBuilder.build({
		"half_x": ArenaProps.HALF_X,
		"half_z": ArenaProps.HALF_Z,
		"rows": [] if dbg.contains("noracks") else ArenaProps.ROWS,
		"row_len": ArenaProps.ROW_LEN,
		"colliders": true,
		"quality": Settings.lvl("detail"),
		"seed": 1234,
		"density": 0.8,
		"paint": ArenaProps.floor_paint(),
	})
	add_child(hall)
	info = ArenaProps.build(self)  # feste Zufallszahl: bei allen Spielern dieselbe Halle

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
		var sp := spawn + Vector3((float(i) - float(n - 1) * 0.5) * 4.6, 0.0, 0.0)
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
		nav.build(info["solids"], ArenaProps.HALF_X, ArenaProps.HALF_Z)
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
	if is_host:
		game.start_round()


func _hook_rumble() -> void:
	cart.impact.connect(func(s: float) -> void: Rumble.pulse(0.35, clampf(s / 10.0, 0.25, 1.0), 0.28))
	cart.landed.connect(func(s: float) -> void: Rumble.pulse(0.25, clampf(s / 12.0, 0.15, 0.9), 0.2))
	cart.jumped.connect(func() -> void: Rumble.pulse(0.3, 0.0, 0.08))
	cart.boosted.connect(func() -> void: Rumble.pulse(0.7, 0.45, 0.4))
	game.parcel_picked.connect(func(_p) -> void: Rumble.pulse(0.45, 0.2, 0.1))
	game.parcel_delivered.connect(func(_st, _e, _p, bonus: bool) -> void:
		Rumble.pulse(0.6, 0.3, 0.35 if bonus else 0.22))
	game.parcel_dropped.connect(func() -> void: Rumble.pulse(0.2, 0.8, 0.35))
	game.wrong_station.connect(func(_want) -> void: Rumble.pulse(0.1, 0.6, 0.25))
	game.countdown.connect(func(n: int) -> void:
		Rumble.pulse(0.4 if n == 0 else 0.0, 0.8 if n == 0 else 0.3, 0.14 if n == 0 else 0.08))
	game.round_over.connect(func(_r) -> void: Rumble.pulse(0.5, 0.5, 0.6))


func _physics_process(_delta: float) -> void:
	if cart != null and game != null and game.state == DeliveryGame.State.RUNNING:
		var ds := cart.debug_state()
		Rumble.drive(float(ds["speed"]), absf(float(ds["vr"])), int(ds["grounded"]) > 0)


func _exit_tree() -> void:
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
