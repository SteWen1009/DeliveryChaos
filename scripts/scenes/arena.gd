extends Node3D
## Eine Runde "Bombenkurier" auf der gewählten Karte (Settings.map).

var cart: Cart
var game: DeliveryGame
var hud: GameHud
var rig: CameraRig
var info: Dictionary = {}
var ready_to_show := false  ## App blendet erst auf, wenn alles vorgewärmt ist


func _ready() -> void:
	Settings.use_game_quality()
	EnvKit.apply_viewport(get_viewport())
	Maps.current = Settings.map
	var env := WorldEnvironment.new()
	env.environment = EnvKit.make_environment()
	add_child(env)
	add_child(EnvKit.make_sun())
	info = Maps.build(self)

	cart = Cart.new()
	cart.kind = Settings.cart
	cart.name = "Cart"
	add_child(cart)
	cart.set_color_index(Settings.color_index)
	await get_tree().physics_frame
	cart.teleport(info["spawn"], float(info.get("spawn_yaw", 0.0)))
	cart.input_locked = true

	rig = CameraRig.new()
	add_child(rig)
	rig.bind(cart)
	rig.make_current()
	rig.camera.attributes = EnvKit.make_camera_attributes(false)

	game = DeliveryGame.new()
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

	Audio.use_arena_audio(cart, game)
	_hook_rumble()
	game.bomb_exploding.connect(func(b: Bomb) -> void: rig.cinematic(b.global_position))
	game.bomb_exploded.connect(_on_exploded)
	game.bomb_delivered.connect(func(_st, _p, close: bool, _o) -> void: cart.rider.cheer(close))
	if not App.headless():
		await Warmup.run(self, rig.camera, game.stations)
		if not is_inside_tree():
			return
	ready_to_show = true
	game.start_round()


## Zeitlupe kurz nach dem Knall, dann weich zurück.
func _on_exploded(_pos: Vector3) -> void:
	rig.cinematic_boom()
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
	game.bomb_dropped.connect(func() -> void: Rumble.pulse(0.2, 0.8, 0.35))
	game.countdown.connect(func(n: int) -> void:
		Rumble.pulse(0.4 if n == 0 else 0.0, 0.8 if n == 0 else 0.3, 0.14 if n == 0 else 0.08))
	game.round_over.connect(func(_r) -> void: Rumble.pulse(0.5, 0.5, 0.6))


func _physics_process(_delta: float) -> void:
	if cart != null and game != null and game.state == DeliveryGame.State.RUNNING:
		Rumble.drive(cart.linear_velocity.length(), absf(cart.side_speed), cart.grounded_count > 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Rumble.stop()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and hud != null:
		get_viewport().set_input_as_handled()
		hud.toggle_pause()
