extends Node3D
## Einzelspieler-Runde "Paket-Rush": große Lagerhalle, 8 Stationen, 2 Minuten.

var cart: Cart
var game: DeliveryGame
var hud: GameHud
var rig: CameraRig
var info: Dictionary = {}


func _ready() -> void:
	Settings.use_game_quality()
	EnvKit.apply_viewport(get_viewport(), Settings.active_quality)

	var dbg := OS.get_environment("DC_DEBUG")
	var env := WorldEnvironment.new()
	env.environment = EnvKit.make_environment(Settings.active_quality)
	if dbg.contains("noenv"):
		env.environment.ssao_enabled = false
		env.environment.glow_enabled = false
		env.environment.fog_enabled = false
	add_child(env)
	var sun := EnvKit.make_sun(Settings.active_quality)
	if dbg.contains("noshadow"):
		sun.shadow_enabled = false
	add_child(sun)

	var hall := HallBuilder.build({
		"half_x": ArenaProps.HALF_X,
		"half_z": ArenaProps.HALF_Z,
		"rows": [] if dbg.contains("noracks") else ArenaProps.ROWS,
		"row_len": ArenaProps.ROW_LEN,
		"colliders": true,
		"quality": Settings.active_quality,
		"seed": 1234,
		"density": 0.8,
		"paint": ArenaProps.floor_paint(),
	})
	add_child(hall)
	info = ArenaProps.build(self)

	cart = Cart.new()
	cart.name = "Cart"
	add_child(cart)
	await get_tree().physics_frame
	cart.set_color_index(Settings.color_index)
	var spawn: Vector3 = info["spawn"]
	cart.teleport(spawn, 0.0)

	rig = CameraRig.new()
	add_child(rig)
	rig.bind(cart)
	rig.make_current()
	var cam_attr := EnvKit.make_camera_attributes(Settings.active_quality, false)
	rig.camera.attributes = cam_attr

	game = DeliveryGame.new()
	game.name = "Game"
	add_child(game)
	game.setup(cart, info, info["root"])

	var arrow := GuideArrow.new()
	arrow.game = game
	arrow.cart = cart
	add_child(arrow)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(game, cart, rig, info)

	Audio.use_arena_audio(cart, game)
	game.start_round()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and hud != null:
		get_viewport().set_input_as_handled()
		hud.toggle_pause()
