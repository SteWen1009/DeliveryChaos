extends Node
## Autoload "Audio": Musik, Wagen-/Figurengeräusche und Spielklänge.
## Eigene Dateien: assets/audio/Music.mp3 (Musik, nicht im Repo) und assets/audio/sfx/*.mp3.
## Fehlt eine Datei, wird nichts abgespielt; die meisten Klänge sind selbst erzeugt (Synth).

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_FILE := "res://assets/audio/Music.mp3"

var _cache: Dictionary = {}
var _music: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _roll: AudioStreamPlayer
var _rattle: AudioStreamPlayer
var _cart: Cart
var _game: DeliveryGame
var _music_muted: bool = false
var _in_arena: bool = false
var _breath_cd: float = 8.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var v := AudioStreamPlayer.new()
		v.name = "Voice%d" % i
		add_child(v)
		_voices.append(v)
	_roll = _loop_player("Roll", Synth.get_sound("roll"))
	_rattle = _loop_player("Rattle", Synth.get_sound("rattle"))
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	add_child(_music)
	if ResourceLoader.exists(MUSIC_FILE):
		var m := load(MUSIC_FILE)
		if m is AudioStreamMP3:
			(m as AudioStreamMP3).loop = true
		_music.stream = m
	refresh_volumes()
	if _music.stream != null:
		_music.play()


func _loop_player(node_name: String, stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_music"):
		_music_muted = not _music_muted
		refresh_volumes()
	if _in_arena and is_instance_valid(_cart):
		_update_cart_loops(delta)
	else:
		_roll.volume_db = -80.0
		_rattle.volume_db = -80.0


func refresh_volumes() -> void:
	var m := 0.0 if _music_muted else Settings.vol_music
	_music.volume_db = linear_to_db(maxf(m, 0.0001)) - (14.0 if _in_arena else 9.0)
	if m <= 0.001:
		_music.volume_db = -80.0


# --- Szenen ----------------------------------------------------------------------

func play_menu_ambience() -> void:
	_in_arena = false
	_cart = null
	_game = null
	refresh_volumes()


func use_arena_audio(cart: Cart, game: DeliveryGame = null) -> void:
	_in_arena = true
	_cart = cart
	_game = game
	refresh_volumes()
	cart.jumped.connect(func(): sfx_file("jump", -7.0, randf_range(0.97, 1.04), Settings.vol_sfx))
	cart.landed.connect(func(s: float):
		if s > 2.5:
			sfx_file("bump", lerpf(-22.0, -9.0, clampf(s / 12.0, 0.0, 1.0)), randf_range(0.85, 1.0), Settings.vol_sfx))
	cart.impact.connect(func(s: float):
		sfx_file("bump", lerpf(-16.0, -2.0, clampf(s / 12.0, 0.0, 1.0)), randf_range(0.9, 1.1), Settings.vol_sfx))
	cart.boosted.connect(func(): sfx_synth("boost", -4.0, 1.0, Settings.vol_sfx))
	cart.rider.footstep.connect(func(strength: float):
		sfx_synth("step", lerpf(-22.0, -11.0, strength), randf_range(0.85, 1.2), Settings.vol_cart))
	if game != null:
		game.parcel_picked.connect(func(_p):
			sfx_synth("pickup", -4.0, 1.0, Settings.vol_sfx)
			sfx_file("can", -14.0, randf_range(1.0, 1.15), Settings.vol_sfx))
		game.parcel_delivered.connect(func(_st, express, _pts, _bonus):
			sfx_synth("deliver", -2.0, 1.0 if not express else 1.12, Settings.vol_sfx))
		game.parcel_dropped.connect(func():
			sfx_file("canFall", -6.0, 1.0, Settings.vol_sfx)
			sfx_file("canBounce", -10.0, randf_range(0.95, 1.1), Settings.vol_sfx))
		game.wrong_station.connect(func(_n): sfx_synth("wrong", -4.0, 1.0, Settings.vol_sfx))
		game.express_appeared.connect(func(): sfx_synth("express", -3.0, 1.0, Settings.vol_sfx))
		game.countdown.connect(func(n: int):
			if n > 0:
				sfx_synth("tick", -4.0, 0.9 + 0.1 * float(4 - n), Settings.vol_sfx)
			else:
				sfx_synth("go", -3.0, 1.0, Settings.vol_sfx))
		game.round_over.connect(func(_r): sfx_synth("fanfare", -3.0, 1.0, Settings.vol_sfx))


func _update_cart_loops(delta: float) -> void:
	var speed := absf(_cart.forward_speed)
	var on_ground := _cart.grounded_count >= 2
	var r := smoothstep(0.3, 14.0, speed) if on_ground else 0.0
	var g := linear_to_db(maxf(Settings.vol_cart, 0.0001))
	_roll.volume_db = (g - 30.0 + 22.0 * r) if r > 0.01 else -80.0
	_roll.pitch_scale = 0.7 + 0.9 * smoothstep(0.0, 21.0, speed)
	var rr := smoothstep(5.0, 19.0, speed) if on_ground else 0.0
	_rattle.volume_db = (g - 38.0 + 20.0 * rr) if rr > 0.01 else -80.0
	_rattle.pitch_scale = 0.9 + 0.25 * rr
	_breath_cd = maxf(_breath_cd - delta, 0.0)
	if speed > 15.0 and _breath_cd <= 0.0:
		_breath_cd = randf_range(7.0, 12.0)
		sfx_file("breath", -15.0, randf_range(0.95, 1.05), Settings.vol_cart)


# --- Abspielen -------------------------------------------------------------------

func _file(sfx_name: String) -> AudioStream:
	if not _cache.has(sfx_name):
		var path := SFX_DIR + sfx_name + ".mp3"
		_cache[sfx_name] = load(path) if ResourceLoader.exists(path) else null
	return _cache[sfx_name]


func sfx_file(sfx_name: String, db: float, pitch: float = 1.0, volume: float = 1.0) -> void:
	_play(_file(sfx_name), db, pitch, volume)


func sfx_synth(sfx_name: String, db: float, pitch: float = 1.0, volume: float = 1.0) -> void:
	_play(Synth.get_sound(sfx_name), db, pitch, volume)


func _play(stream: AudioStream, db: float, pitch: float, volume: float) -> void:
	if stream == null or volume <= 0.001:
		return
	var voice: AudioStreamPlayer = null
	for v in _voices:
		if not v.playing:
			voice = v
			break
	if voice == null:
		voice = _voices[0]
	voice.stream = stream
	voice.volume_db = db + linear_to_db(volume)
	voice.pitch_scale = pitch
	voice.play()


func ui_hover() -> void:
	sfx_synth("ui_hover", -10.0, 1.0, Settings.vol_sfx)


func ui_click() -> void:
	sfx_synth("ui_click", -6.0, 1.0, Settings.vol_sfx)


func ui_confirm() -> void:
	ui_click()
