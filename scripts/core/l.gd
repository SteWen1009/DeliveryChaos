class_name L
extends RefCounted
## Sprache des Spiels. Im Code stehen überall die deutschen Texte, LangEn enthält die englischen dazu.
## Beschriftungen (Label, Button, Label3D) übersetzt Godot von selbst; zusammengesetzte Texte laufen vorher durch L.t().


static func t(text: String) -> String:
	return TranslationServer.translate(text)
