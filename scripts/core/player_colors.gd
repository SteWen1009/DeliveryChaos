class_name PlayerColors
extends RefCounted
## Die 8 Spielerfarben. Jede Farbe gibt es pro Runde nur einmal.

const NAMES: PackedStringArray = ["Blau", "Rot", "Gelb", "Grün", "Orange", "Braun", "Lila", "Pink"]
const HEX: PackedStringArray = [
	"2468e8", # Blau
	"e32b35", # Rot
	"f5c518", # Gelb
	"21b24f", # Grün
	"f46d12", # Orange
	"8a5430", # Braun
	"8f45dc", # Lila
	"f0589f", # Pink
]
const COUNT := 8


static func color(i: int) -> Color:
	return Color.html(HEX[posmod(i, COUNT)])


static func color_name(i: int) -> String:
	return NAMES[posmod(i, COUNT)]


## Dunklere Variante (Schatten, Rand, vergebene Farbfelder).
static func dark(i: int) -> Color:
	return color(i).darkened(0.55)


## Lesbarer Text auf der Farbe: hell oder dunkel.
static func on_color(i: int) -> Color:
	var c := color(i)
	return Color(0.08, 0.09, 0.11) if c.get_luminance() > 0.5 else Color(0.96, 0.97, 0.98)
