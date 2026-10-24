class_name Rumble
extends RefCounted
## Controller-Vibration (Xbox): kurze Impulse bei Aufprall, Landung, Boost und Lieferung.


static func pulse(weak: float, strong: float, seconds: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	Input.start_joy_vibration(pads[0], clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)
