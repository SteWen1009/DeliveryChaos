class_name Synth
extends RefCounted
## Selbst erzeugte Töne (AudioStreamWAV): Glocken, Klicks, Schritte, Rollgeräusch ...
## Einmal erzeugt und dann zwischengespeichert.

const RATE := 32000

static var _cache: Dictionary = {}


static func get_sound(sound_name: String) -> AudioStreamWAV:
	if not _cache.has(sound_name):
		var w: AudioStreamWAV
		match sound_name:
			"deliver": w = _make_deliver()
			"express": w = _make_express()
			"pickup": w = _make_pickup()
			"wrong": w = _make_wrong()
			"tick": w = _make_tick()
			"go": w = _make_go()
			"ui_click": w = _make_ui_click()
			"boost": w = _make_boost()
			"fanfare": w = _make_fanfare()
			"step": w = _make_step()
			"roll": w = _make_roll()
			"rattle": w = _make_rattle()
			"power": w = _make_power()
			"glass": w = _make_glass()
			_: w = _make_tick()
		_cache[sound_name] = w
	return _cache[sound_name]


static func _wav(s: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _buf(seconds: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(seconds * RATE))
	return s


## Glocke: Grundton + Obertöne, exponentiell ausklingend, ab Zeit t0 (s) in den Puffer gemischt.
static func _bell(s: PackedFloat32Array, t0: float, freq: float, length: float, vol: float) -> void:
	var start := int(t0 * RATE)
	var n := mini(int(length * RATE), s.size() - start)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 5.5) * minf(t * 400.0, 1.0)
		var v := sin(TAU * freq * t) + 0.35 * sin(TAU * freq * 2.76 * t) * exp(-t * 9.0) \
			+ 0.18 * sin(TAU * freq * 5.4 * t) * exp(-t * 14.0)
		s[start + i] += v * env * vol


static func _make_deliver() -> AudioStreamWAV:
	var s := _buf(1.2)
	_bell(s, 0.0, 523.25, 0.9, 0.38)
	_bell(s, 0.09, 659.25, 0.9, 0.38)
	_bell(s, 0.18, 783.99, 1.0, 0.42)
	_bell(s, 0.18, 1567.98, 0.6, 0.12)
	return _wav(s)


static func _make_express() -> AudioStreamWAV:
	var s := _buf(1.0)
	_bell(s, 0.0, 880.0, 0.7, 0.35)
	_bell(s, 0.16, 1318.5, 0.8, 0.35)
	return _wav(s)


static func _make_pickup() -> AudioStreamWAV:
	var s := _buf(0.16)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		ph += TAU * lerpf(320.0, 760.0, minf(t / 0.08, 1.0)) / RATE
		s[i] = sin(ph) * exp(-t * 24.0) * 0.55
	return _wav(s)


static func _make_wrong() -> AudioStreamWAV:
	var s := _buf(0.34)
	for i in s.size():
		var t := float(i) / RATE
		var sq := signf(sin(TAU * 98.0 * t)) * 0.5 + signf(sin(TAU * 104.0 * t)) * 0.5
		s[i] = sq * exp(-t * 7.0) * 0.28 * minf(t * 300.0, 1.0)
	return _wav(s)


static func _make_tick() -> AudioStreamWAV:
	var s := _buf(0.12)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = sin(TAU * 660.0 * t) * exp(-t * 30.0) * 0.5
	return _wav(s)


static func _make_go() -> AudioStreamWAV:
	var s := _buf(0.55)
	for i in s.size():
		var t := float(i) / RATE
		var v := sin(TAU * 990.0 * t) + 0.4 * sin(TAU * 1980.0 * t)
		s[i] = v * exp(-t * 6.0) * 0.4 * minf(t * 500.0, 1.0)
	return _wav(s)


static func _make_ui_click() -> AudioStreamWAV:
	var s := _buf(0.09)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (sin(TAU * 520.0 * t) + 0.5 * sin(TAU * 1040.0 * t)) * exp(-t * 55.0) * 0.4
	return _wav(s)


static func _make_boost() -> AudioStreamWAV:
	var s := _buf(0.9)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in s.size():
		var t := float(i) / RATE
		var a := lerpf(0.05, 0.5, minf(t / 0.45, 1.0))
		lp += (rng.randf_range(-1.0, 1.0) - lp) * a
		var env := minf(t * 12.0, 1.0) * exp(-maxf(t - 0.25, 0.0) * 3.2)
		s[i] = lp * env * 0.9
	return _wav(s)


## Extra eingesammelt: aufsteigender Klang mit etwas Knistern.
static func _make_power() -> AudioStreamWAV:
	var s := _buf(0.75)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		ph += TAU * (180.0 + 620.0 * pow(minf(t / 0.32, 1.0), 1.6)) / RATE
		var env := minf(t * 60.0, 1.0) * exp(-maxf(t - 0.22, 0.0) * 7.0)
		s[i] = (sin(ph) + 0.45 * sin(ph * 2.01) + 0.2 * sin(ph * 3.02)) * env * 0.30
	_bell(s, 0.24, 1174.7, 0.5, 0.20)
	return _wav(s)


## Eis zerspringt: viele kurze, helle Splitterklänge.
static func _make_glass() -> AudioStreamWAV:
	var s := _buf(0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for k in 26:
		_bell(s, pow(rng.randf(), 2.0) * 0.45, rng.randf_range(1900.0, 6200.0), 0.22, rng.randf_range(0.04, 0.13))
	for i in 1800:
		s[i] += rng.randf_range(-1.0, 1.0) * exp(-i / 420.0) * 0.45
	return _wav(s)


static func _make_fanfare() -> AudioStreamWAV:
	var s := _buf(2.2)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for k in notes.size():
		var start := int(float(k) * 0.14 * RATE)
		var f := notes[k]
		var n := mini(int((0.6 if k < 3 else 1.5) * RATE), s.size() - start)
		for i in n:
			var t := float(i) / RATE
			var saw := fposmod(f * t, 1.0) * 2.0 - 1.0
			s[start + i] += (saw * 0.35 + sin(TAU * f * t) * 0.5) * exp(-t * (3.0 if k < 3 else 1.7)) * 0.32
	_bell(s, 0.42, 2093.0, 1.2, 0.12)
	return _wav(s)


## Schritt: kurzer, tiefer Aufprall auf Hallenboden.
static func _make_step() -> AudioStreamWAV:
	var s := _buf(0.13)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.22
		s[i] = (lp * 0.9 + sin(TAU * 78.0 * t) * 0.8) * exp(-t * 42.0) * 0.8
	return _wav(s)


## Rollgeräusch der Wagenräder (nahtlose Schleife): tiefes Brummen + Rauschen.
static func _make_roll() -> AudioStreamWAV:
	var n := int(1.6 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var a := 0.0
	var b := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		a += (w - a) * 0.07
		b += (w - b) * 0.45
		var t := float(i) / RATE
		raw[i] = a * 1.4 + (b - a) * 0.35 * (0.7 + 0.3 * sin(TAU * 23.0 * t)) + sin(TAU * 62.0 * t) * 0.05
	return _wav(_loop_fade(raw), true)


## Gitterrappeln (hohe, klappernde Schleife).
static func _make_rattle() -> AudioStreamWAV:
	var n := int(1.3 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var prev := 0.0
	var env := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		var hp := w - prev
		prev = w
		if rng.randf() < 0.0035:
			env = 1.0
		env *= 0.992
		raw[i] = hp * env * 0.55
	return _wav(_loop_fade(raw), true)


## Letztes Fünftel mit dem Anfang überblenden, damit die Schleife nicht knackt.
static func _loop_fade(raw: PackedFloat32Array) -> PackedFloat32Array:
	var n := raw.size()
	var fade := n / 5
	var out := PackedFloat32Array()
	out.resize(n - fade)
	for i in n - fade:
		out[i] = raw[i]
	for i in fade:
		var k := float(i) / float(fade)
		out[i] = raw[i] * k + raw[n - fade + i] * (1.0 - k)
	return out
