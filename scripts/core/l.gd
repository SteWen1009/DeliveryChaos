class_name L
extends RefCounted
## Sprache des Spiels. Im Code stehen überall die deutschen Texte, LangEn enthält die englischen dazu.
## Beschriftungen (Label, Button, Label3D) übersetzt Godot von selbst; zusammengesetzte Texte laufen vorher durch L.t().


static var _en: Translation


## "de" oder "en". Beschriftungen, die schon zu sehen sind, stellt Godot dabei gleich mit um.
static func use(code: String) -> void:
	if code == "en" and _en == null:
		_en = Translation.new()
		_en.locale = "en"
		for k: String in LangEn.T:
			_en.add_message(k, LangEn.T[k])
		TranslationServer.add_translation(_en)
	TranslationServer.set_locale(code)


static func english() -> bool:
	return TranslationServer.get_locale().begins_with("en")


static func t(text: String) -> String:
	return TranslationServer.translate(text)
