class_name Rumble
extends RefCounted
## Controller-Vibration (Xbox) bei Aufprall, Landung, Sprung, Boost, Paket aufnehmen/abliefern/verlieren,
## falscher Station, Countdown und Rundenende. Dazu ein leises Rattern beim Fahren (schneller = stärker,
## Driften = zusätzlich). Stärke und An/Aus stehen in den Einstellungen (Reiter Steuerung).

static var _event_until: float = 0.0


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Kurzer Impuls: weak = hochfrequenter (rechter) Motor, strong = tiefer (linker) Motor, jeweils 0..1.
static func pulse(weak: float, strong: float, seconds: float) -> void:
	if not Settings.rumble or Settings.rumble_strength <= 0.01:
		return
	_event_until = _now() + seconds
	_send(weak, strong, seconds)


## Dauer-Rattern beim Fahren; wird jedes Physikbild mit der aktuellen Lage aufgerufen.
static func drive(speed: float, slip: float, grounded: bool) -> void:
	if not Settings.rumble or Settings.rumble_strength <= 0.01 or _now() < _event_until:
		return
	if not grounded:
		return
	var fast := clampf((speed - 6.0) / 14.0, 0.0, 1.0)
	var weak := fast * 0.16 + clampf(slip / 5.0, 0.0, 1.0) * 0.32
	var strong := clampf(slip / 6.0, 0.0, 1.0) * 0.18
	if weak + strong < 0.04:
		return
	_send(weak, strong, 0.12)


static func stop() -> void:
	_event_until = 0.0
	for pad in Input.get_connected_joypads():
		Input.stop_joy_vibration(pad)


static func _send(weak: float, strong: float, seconds: float) -> void:
	var k := Settings.rumble_strength
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, clampf(weak * k, 0.0, 1.0), clampf(strong * k, 0.0, 1.0), seconds)
