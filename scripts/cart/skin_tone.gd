class_name SkinTone
extends RefCounted
## Hautfarben für beide Figuren. Der Fotoscan wird im Shader umgefärbt: Poren, Röte und Schatten bleiben, nur der Ton ändert sich.

const HEX: PackedStringArray = ["e4b89b", "d6a481", "c48e69", "ad7752", "915f3e", "754930", "583626", "40281c"]
const NAMES: PackedStringArray = ["Porzellan", "Hell", "Beige", "Oliv", "Bronze", "Braun", "Dunkelbraun", "Tiefbraun"]
const COUNT := 8
const DEFAULT := 1

## Mittlere Hautfarbe der beiden Vorlagen (linear)
const BASE: Array[Color] = [Color(0.585, 0.278, 0.163), Color(0.584, 0.298, 0.175)]


static func color(i: int) -> Color:
	return Color.html(HEX[posmod(i, COUNT)])


static func tone_name(i: int) -> String:
	return NAMES[posmod(i, COUNT)]


## Faktor je Farbkanal für den Shader (Mann 0, Frau 1).
static func factor(i: int, who: int) -> Vector3:
	var c := color(i).srgb_to_linear()
	var b := BASE[who]
	return Vector3(c.r / b.r, c.g / b.g, c.b / b.b)


## Zu dunkler Haut gehören auch dunklere Haare und Brauen.
static func hair(i: int) -> float:
	return lerpf(1.0, 0.42, smoothstep(2.0, 6.0, float(posmod(i, COUNT))))
