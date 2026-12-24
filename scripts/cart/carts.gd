class_name Carts
extends RefCounted
## Die fünf Wagen zur Auswahl. Jeder fährt sich etwas anders; insgesamt sind sie gleich stark, damit die Bestenliste fair bleibt.
##  speed = Höchsttempo m/s, force = Antrieb N, grip = Haftgrenze m/s², turn = Wendigkeit, jump = Sprunghöhe m,
##  lean = Kurvenlage Grad, hold = Aufprall (m/s), ab dem die Bombe herausfällt, track = halbe Spurweite

const LIST: Array[Dictionary] = [
	{"name": "EINKAUFSWAGEN", "text": "Der Klassiker. Kann alles gleich gut.",
		"speed": 21.0, "force": 260.0, "grip": 13.5, "turn": 1.0, "jump": 1.98, "lean": 20.0, "hold": 9.0, "brake": 14.0},
	{"name": "HUBWAGEN", "text": "Schwer und bissig: klebt am Boden, die Bombe sitzt fest auf der Palette.",
		"speed": 19.4, "force": 230.0, "grip": 15.4, "turn": 1.02, "jump": 1.55, "lean": 11.0, "hold": 13.0, "brake": 17.0},
	{"name": "SCHUBKARRE", "text": "Ein Rad, viel Schräglage. Kommt um jede Ecke, rutscht aber leichter.",
		"speed": 21.0, "force": 262.0, "grip": 12.2, "turn": 1.2, "jump": 1.9, "lean": 29.0, "hold": 8.3, "brake": 13.0},
	{"name": "SACKKARRE", "text": "Federleicht: beschleunigt am schnellsten, springt am höchsten. Lässt die Bombe schnell fallen.",
		"speed": 20.0, "force": 330.0, "grip": 13.0, "turn": 1.12, "jump": 2.45, "lean": 17.0, "hold": 7.8, "brake": 15.0},
	{"name": "BOLLERWAGEN", "text": "Rollt ewig und wird am schnellsten. Braucht Platz und driftet gern.",
		"speed": 22.8, "force": 246.0, "grip": 12.4, "turn": 0.94, "jump": 1.8, "lean": 15.0, "hold": 10.5, "brake": 12.0},
]


static func make(kind: int) -> Vehicle:
	match kind:
		1: return PalletJack.new()
		2: return Wheelbarrow.new()
		3: return HandTruck.new()
		4: return Wagon.new()
	return CartModel.new()


## Balken für die Auswahl (0..1): Tempo, Beschleunigung, Wendigkeit, wie fest die Bombe sitzt.
static func stats(kind: int) -> Array[float]:
	var c: Dictionary = LIST[kind]
	return [remap(c["speed"], 18.5, 23.0, 0.15, 1.0), remap(c["force"], 215.0, 335.0, 0.15, 1.0),
		remap(c["turn"], 0.85, 1.22, 0.15, 1.0), remap(c["hold"], 5.5, 13.5, 0.15, 1.0)]
