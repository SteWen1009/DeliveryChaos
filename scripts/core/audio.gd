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
var _wind: AudioStreamPlayer
var _heart_cd: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var v := AudioStreamPlayer.new()
		v.name = "Voice%d" % i
		add_child(v)
		_voices.append(v)
	_roll = _loop_player("Roll", Synth.get_sound("roll"))
	_rattle = _loop_player("Rattle", Synth.get_sound("rattle"))
	_wind = _loop_player("Wind", loop_file("wind"))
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
	_wind.volume_db = linear_to_db(maxf(Settings.vol_sfx, 0.0001)) - [19.0, 27.0, 17.0, 16.0][Maps.current]  # in der Halle zieht es kaum, in Schlucht und Bergen pfeift es
	if _in_arena and is_instance_valid(_cart):
		_update_cart_loops(delta)
		_update_heart(delta)
	else:
		_roll.volume_db = -80.0
		_rattle.volume_db = -80.0


func refresh_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.vol_master, 0.0001)))
	AudioServer.set_bus_mute(0, Settings.vol_master <= 0.001 or App.test_mode and OS.get_environment("DC_SOUND") == "")  # Testläufe sind immer stumm (außer beim Filmen)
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
		game.bomb_picked.connect(func(_b):
			sfx_synth("pickup", -5.0, 0.9, Settings.vol_sfx)
			sfx_file("can", -10.0, randf_range(0.8, 0.95), Settings.vol_sfx))
		game.bomb_delivered.connect(func(_st, _pts, close: bool, in_order: bool):
			sfx_synth("express" if close else "deliver", -3.0, 1.0 if in_order else 0.82, Settings.vol_sfx))
		game.bomb_dropped.connect(func():
			sfx_file("canFall", -6.0, 0.8, Settings.vol_sfx)
			sfx_file("canBounce", -10.0, randf_range(0.8, 0.95), Settings.vol_sfx))
		game.extra_taken.connect(func(kind: int):
			sfx_synth("power", -4.0, [1.0, 0.8, 0.9, 1.25][kind], Settings.vol_sfx))
		game.shielded.connect(func(_p): sfx_file("clang", -3.0, 0.7, Settings.vol_sfx))
		game.timers_frozen.connect(func(_s): sfx_file("freeze", -3.0, 1.0, Settings.vol_sfx))
		game.bomb_exploding.connect(func(b: Bomb):
			for i in 4:
				play_at("beep", b.global_position, 2.0, 1.25 + 0.06 * i, 30.0)
				await get_tree().create_timer(0.09).timeout)
		game.countdown.connect(func(n: int):
			if n > 0:
				sfx_synth("tick", -4.0, 0.9 + 0.1 * float(4 - n), Settings.vol_sfx)
			else:
				sfx_synth("go", -3.0, 1.0, Settings.vol_sfx))
		game.round_over.connect(func(r: Dictionary):
			if bool(r.get("record", false)):
				sfx_synth("fanfare", -3.0, 1.0, Settings.vol_sfx))


## Herzschlag, wenn eine eigene Bombe gleich hochgeht: wird schneller und lauter.
func _update_heart(delta: float) -> void:
	_heart_cd -= delta
	if not is_instance_valid(_game) or _game.state != DeliveryGame.State.RUNNING or _heart_cd > 0.0:
		return
	var b := _game.most_urgent()
	if b == null or b.left > 11.0 or b.frozen:
		return
	var k := clampf(1.0 - b.left / 11.0, 0.0, 1.0)
	_heart_cd = lerpf(0.95, 0.46, k)
	sfx_file("heart", lerpf(-12.0, 0.0, k), lerpf(0.95, 1.2, k), Settings.vol_sfx)


func _update_cart_loops(delta: float) -> void:
	var speed := absf(_cart.forward_speed)
	var on_ground := _cart.grounded_count >= 2
	var r := smoothstep(0.3, 14.0, speed) if on_ground else 0.0
	var g := linear_to_db(maxf(Settings.vol_cart, 0.0001))
	_roll.volume_db = (g - 30.0 + 22.0 * r) if r > 0.01 else -80.0
	_roll.pitch_scale = 0.7 + 0.9 * smoothstep(0.0, 21.0, speed)
	var rr := smoothstep(5.0, 19.0, speed) * (1.0 - 0.8 * _cart.slick) if on_ground else 0.0  # auf Eis gleitet er fast lautlos
	_rattle.volume_db = (g - 38.0 + 20.0 * rr) if rr > 0.01 else -80.0
	_rattle.pitch_scale = 0.9 + 0.25 * rr
	_breath_cd = maxf(_breath_cd - delta, 0.0)
	if speed > 15.0 and _breath_cd <= 0.0:
		_breath_cd = randf_range(7.0, 12.0)
		sfx_file("breath", -15.0, randf_range(0.95, 1.05), Settings.vol_cart)


# --- Abspielen -------------------------------------------------------------------

func _file(sfx_name: String) -> AudioStream:
	if not _cache.has(sfx_name):
		_cache[sfx_name] = null
		for ext: String in [".mp3", ".ogg", ".wav"]:
			if ResourceLoader.exists(SFX_DIR + sfx_name + ext):
				_cache[sfx_name] = load(SFX_DIR + sfx_name + ext)
				break
	return _cache[sfx_name]


## Beim Laden schon einmal in den Speicher holen (sonst stockt das Bild beim ersten Abspielen).
func preload_file(sfx_name: String) -> void:
	if _file(sfx_name) == null:
		Synth.get_sound(sfx_name)


## Datei als Schleife (eigene Kopie).
func loop_file(sfx_name: String) -> AudioStream:
	var st := _file(sfx_name)
	if st == null:
		return null
	st = st.duplicate()
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	elif st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	elif st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(st as AudioStreamWAV).loop_end = int((st as AudioStreamWAV).get_length() * (st as AudioStreamWAV).mix_rate)
	return st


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


## Klang an einer Stelle in der Welt (Datei, sonst Synth). Räumt sich selbst auf.
func play_at(sfx_name: String, pos: Vector3, db: float = 0.0, pitch: float = 1.0, unit: float = 9.0) -> void:
	var st := _file(sfx_name)
	if st == null:
		st = Synth.get_sound(sfx_name)
	var scene := get_tree().current_scene
	if st == null or scene == null or Settings.vol_sfx <= 0.001:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.unit_size = unit
	p.max_db = 6.0
	p.volume_db = db + linear_to_db(Settings.vol_sfx)
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.attenuation_filter_cutoff_hz = 9000.0
	scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func ui_click() -> void:
	sfx_synth("ui_click", -6.0, 1.0, Settings.vol_sfx)


func ui_confirm() -> void:
	ui_click()
