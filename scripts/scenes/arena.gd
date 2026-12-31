extends Node3D
## Eine Runde "Bombenkurier" auf der gewählten Karte (Settings.map), allein oder im Mehrspieler (Net.in_round).
## Im Mehrspieler fahren die Wagen der anderen mit; ihre Bomben sieht man nicht.

var cart: Cart
var game: DeliveryGame
var hud: GameHud
var rig: CameraRig
var wreck: Wreck
var info: Dictionary = {}
var others: Dictionary = {}  ## Mitspieler: id -> RemoteCart
var watching: int = 0  ## wem ich nach dem Ausscheiden zuschaue
var versus := false
var ready_to_show := false  ## App blendet erst auf, wenn alles vorgewärmt ist


func _ready() -> void:
	Settings.use_game_quality()
	EnvKit.apply_viewport(get_viewport())
	versus = Net.in_round
	Maps.current = Net.map if versus else Settings.map
	var env := WorldEnvironment.new()
	env.environment = EnvKit.make_environment()
	add_child(env)
	add_child(EnvKit.make_sun())
	info = Maps.build(self)
	wreck = Wreck.new()
	add_child(wreck)
	wreck.total = not versus
	var t0 := Time.get_ticks_msec()
	wreck.index(self)
	if App.test_mode:
		print("[WRECK] Verzeichnis in %d ms, %d Bauwerke" % [Time.get_ticks_msec() - t0, wreck._builds.size()])

	cart = Cart.new()
	cart.kind = Settings.cart
	cart.woman = Settings.woman
	cart.hat = Settings.hat
	cart.skin = Settings.skin
	cart.name = "Cart"
	add_child(cart)
	cart.set_color_index(Net.my_color if versus else Settings.color_index)
	await get_tree().physics_frame
	cart.teleport(info["spawn"], float(info.get("spawn_yaw", 0.0)))
	if versus:
		_add_others()
	cart.input_locked = true

	rig = CameraRig.new()
	add_child(rig)
	rig.bind(cart)
	rig.make_current()
	rig.camera.attributes = EnvKit.make_camera_attributes(false)

	game = VersusGame.new() if versus else DeliveryGame.new()
	game.name = "Game"
	add_child(game)
	game.setup(info, cart, float(OS.get_environment("DC_FUSE")) if App.test_mode and OS.get_environment("DC_FUSE") != "" else 0.0)

	var arrow := GuideArrow.new()
	arrow.game = game
	arrow.cart = cart
	add_child(arrow)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(game, cart, rig, info)
	if versus:
		_hook_net()

	Audio.use_arena_audio(cart, game)
	_hook_rumble()
	game.bomb_exploding.connect(_on_exploding)
	game.bomb_exploded.connect(_on_exploded)
	game.bomb_delivered.connect(func(_st, _p, close: bool, _o) -> void:
		cart.rider.cheer(close)
		if game.training:
			return
		for h in Progress.add():
			hud.show_unlock(h))
	if not App.headless():
		await Warmup.run(self, rig.camera, game.stations)
		if not is_inside_tree():
			return
	ready_to_show = true
	if not versus and (OS.get_environment("DC_INTRO") != "" if App.test_mode else not Settings.intro_done):
		var coach := Coach.new()
		hud.add_coach(coach)
		coach.setup(game, hud)
		coach.finished.connect(_after_intro)
	game.start_round()


## Einführung vorbei: zurück zum Start, ab jetzt zählt es.
func _after_intro() -> void:
	game.training = false
	game.hold_fuses = false
	cart.teleport(info["spawn"], float(info.get("spawn_yaw", 0.0)))
	rig.snap()
	game.start_round()


## Zünder abgelaufen: Kamera ausrichten und im Einzelspieler schon ausrechnen, was gleich alles zu Bruch geht.
func _on_exploding(first: Bomb) -> void:
	rig.cinematic(first.global_position, not versus)
	if versus:
		return
	wreck.index(game, false)  # auch die Schilder der Stationen
	wreck.arm(Shatter.Spot.new(first.global_position + Vector3(0, 0.35, 0), 32.0, 52.0, 80.0))


## Zeitlupe kurz nach dem Knall, dann weich zurück.
func _on_exploded(pos: Vector3) -> void:
	rig.cinematic_boom()
	wreck.blast(pos)
	if not versus:
		for b: Bomb in game.bombs.values():  # die anderen Bomben fegt es einfach weg
			if b.global_position.distance_to(pos) < 40.0:
				b.visible = false
	Engine.time_scale = 0.22
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(0.75)
	tw.tween_property(Engine, "time_scale", 1.0, 0.7)


func _hook_rumble() -> void:
	cart.impact.connect(func(s: float) -> void: Rumble.pulse(0.35, clampf(s / 10.0, 0.25, 1.0), 0.28))
	cart.landed.connect(func(s: float) -> void: Rumble.pulse(0.25, clampf(s / 12.0, 0.15, 0.9), 0.2))
	cart.jumped.connect(func() -> void: Rumble.pulse(0.3, 0.0, 0.08))
	cart.boosted.connect(func() -> void: Rumble.pulse(0.7, 0.45, 0.4))
	game.bomb_picked.connect(func(_p) -> void: Rumble.pulse(0.45, 0.2, 0.1))
	game.bomb_delivered.connect(func(_st, _p, close: bool, _o) -> void:
		Rumble.pulse(0.6, 0.3, 0.35 if close else 0.22))
	game.bomb_exploded.connect(func(pos: Vector3) -> void:
		var f := clampf(1.0 - rig.camera.global_position.distance_to(pos) / 70.0, 0.15, 1.0)
		Rumble.pulse(f, f, 0.9))
	game.extra_taken.connect(func(_k: int) -> void: Rumble.pulse(0.4, 0.4, 0.18))
	game.shielded.connect(func(pos: Vector3) -> void:
		rig.shake(clampf(1.0 - rig.camera.global_position.distance_to(pos) / 45.0, 0.2, 0.8))
		Rumble.pulse(0.9, 0.8, 0.5))
	game.bomb_dropped.connect(func() -> void: Rumble.pulse(0.2, 0.8, 0.35))
	game.countdown.connect(func(n: int) -> void:
		Rumble.pulse(0.4 if n == 0 else 0.0, 0.8 if n == 0 else 0.3, 0.14 if n == 0 else 0.08))
	game.round_over.connect(func(_r) -> void: Rumble.pulse(0.5, 0.5, 0.6))


# --- Mehrspieler ------------------------------------------------------------------

## Startaufstellung: für jeden der nächste freie, ebene Platz rund um den Startpunkt. Auf allen Computern dieselbe.
func _start_places(n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var at: Vector3 = info["spawn"]
	var b := Basis(Vector3.UP, float(info.get("spawn_yaw", 0.0)))
	for ring in 9:
		for side: float in [0.0, -1.0, 1.0, -2.0, 2.0]:
			var p := at + b * Vector3(side * 1.9, 0.0, ring * 1.4 * (1.0 if ring % 2 == 0 else -1.0))
			p.y = Maps.height_at(p.x, p.z)
			var ok := Maps.is_free(p.x, p.z, 1.1) and absf(p.y - at.y) < 0.7
			for q in out:
				var d := b.inverse() * (p - q)
				ok = ok and (absf(d.x) > 1.7 or absf(d.z) > 2.7)  # Wagen und Schieber sind zusammen gut 2 m lang
			if ok:
				out.append(p)
			if out.size() == n:
				return out
	while out.size() < n:
		out.append(at)
	return out


func _add_others() -> void:
	var places := _start_places(Net.players.size())
	var yaw := float(info.get("spawn_yaw", 0.0))
	for id: int in Net.players:
		var p: Dictionary = Net.players[id]
		if id == Net.my_id():
			cart.teleport(places[p["slot"]], yaw)
			continue
		if p["life"] == Net.Life.OUT or p["life"] == Net.Life.LEFT:
			continue
		var c := RemoteCart.new()
		c.player = id
		c.kind = p["cart"]
		c.woman = p["woman"]
		c.hat = p["hat"]
		c.skin = p["skin"]
		c.name = "Mitspieler%d" % int(p["slot"])
		add_child(c)
		c.set_color_index(p["color"])
		c.set_tag(p["name"], PlayerColors.color(p["color"]))
		c.teleport(places[p["slot"]], yaw)
		others[id] = c


func _hook_net() -> void:
	hud.set_others(others)
	Net.moved.connect(func(id: int, s: PackedFloat32Array) -> void:
		if others.has(id):
			(others[id] as RemoteCart).apply(s))
	Net.player_out.connect(_on_other_out)
	Net.tricked.connect(func(_from: int, kind: int, target: int, _at: Vector3) -> void:
		if kind == Extra.FREEZE and others.has(target):
			(others[target] as RemoteCart).ice(Extra.ICE_SEC))
	(game as VersusGame).hit.connect(func(_k: int, _by: String) -> void:
		rig.shake(0.35)
		Rumble.pulse(0.7, 0.7, 0.35))
	Net.player_left.connect(func(id: int) -> void: _remove(id))
	Net.lobby_closed.connect(func(why: String) -> void:
		if why != "":
			App.goto_menu())
	(game as VersusGame).out_now.connect(func() -> void:
		cart.visible = false
		cart.collision_layer = 0
		cart.collision_mask = 0
		cart.process_mode = Node.PROCESS_MODE_DISABLED
		cart.forward_speed = 0.0  # sonst rollt der Ton weiter
		for b: Bomb in game.bombs.values():
			b.visible = false
			b.process_mode = Node.PROCESS_MODE_DISABLED
		game.cooler.visible = false
		for x in game.extras:
			x.hide_it()
		watch_next(1))


## Bei einem Mitspieler ist es passiert: Knall an seiner Stelle, dann ist sein Wagen weg.
func _on_other_out(id: int, at: Vector3) -> void:
	await get_tree().create_timer(0.3, false).timeout
	if not is_inside_tree():
		return
	if at.is_finite() and at.length() < 400.0:
		Explosion.spawn(self, at + Vector3(0, 0.35, 0), 5.4, false, false)
		wreck.blast(at + Vector3(0, 0.35, 0), false)
		rig.shake(clampf(1.3 - rig.camera.global_position.distance_to(at) / 40.0, 0.0, 1.0))
	await get_tree().create_timer(0.15, false).timeout
	if is_inside_tree():
		_remove(id)


func _remove(id: int) -> void:
	if not others.has(id):
		return
	var c: RemoteCart = others[id]
	others.erase(id)
	if watching == id:
		watch_next(1)
	c.vanish()


## Dem nächsten Mitspieler zuschauen, der noch fährt.
func watch_next(step: int) -> void:
	if not versus or not (game as VersusGame).out:
		return
	var ids := others.keys()
	if ids.is_empty():
		watching = 0
		rig.watch(cart)
		return
	watching = ids[posmod(ids.find(watching) + step, ids.size())] if ids.has(watching) else ids[0]
	rig.watch(others[watching])
	hud.watch(others[watching], (Net.players[watching] as Dictionary)["name"])


func _process(_dt: float) -> void:
	if watching != 0 and not hud.is_paused() and Net.result.is_empty():
		var d := int(Input.is_action_just_pressed("cart_right")) - int(Input.is_action_just_pressed("cart_left"))
		if d != 0:
			watch_next(d)


func _physics_process(delta: float) -> void:
	if versus and game != null and not (game as VersusGame).out:
		Net.send_cart(delta, RemoteCart.pack(cart))
	if cart != null and game != null and game.state == DeliveryGame.State.RUNNING:
		Rumble.drive(cart.linear_velocity.length(), absf(cart.side_speed), cart.grounded_count > 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Rumble.stop()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and hud != null:
		get_viewport().set_input_as_handled()
		hud.toggle_pause()
