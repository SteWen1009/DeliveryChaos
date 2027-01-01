extends Node
## Muss der erste Autoload sein und darf keine anderen Klassen des Spiels benutzen.
## In der .exe-Fassung stecken Modelle, Texturen und Figuren in eigenen Paketen (data/*.pck), damit ein Update nur lädt, was sich
## geändert hat. Hier werden sie eingehängt, bevor irgendetwas anderes geladen wird. Beim Start aus dem Ordner (Godot) passiert nichts.

const LIST := "res://packs.txt"
const STEAM_HELPER := "res://scripts/net/steam_host.gd"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var h := args.find("--steam-helper")
	if h >= 0:  # kein Spiel, sondern der unsichtbare Steam-Helfer eines laufenden Spiels (siehe SteamLink)
		if h + 2 < args.size():
			((load(STEAM_HELPER) as GDScript).new() as RefCounted).call("run", int(args[h + 1]), args[h + 2])
		OS.kill(OS.get_process_id())
		return
	if not OS.has_feature("template") or not FileAccess.file_exists(LIST):
		return
	var base := OS.get_executable_path().get_base_dir()
	tidy(base)
	for n in FileAccess.get_file_as_string(LIST).split("\n", false):
		if not ProjectSettings.load_resource_pack(base.path_join(n.strip_edges()), false):
			var de := OS.get_locale_language() == "de"
			OS.alert(("Diese Datei fehlt oder ist kaputt:\n%s\n\nBitte lade Delivery Chaos noch einmal herunter und entpacke das ganze ZIP." if de
				else "This file is missing or damaged:\n%s\n\nPlease download Delivery Chaos again and extract the whole ZIP.") % n.strip_edges(), "Delivery Chaos")
			OS.kill(OS.get_process_id())
			return


## Reste des letzten Updates: Alte Dateien weg, und falls beim Tauschen etwas dazwischenkam, die alte Fassung zurück.
static func tidy(base: String) -> void:
	for dir: String in [base, base.path_join("data")]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".old"):
				if d.file_exists(f.trim_suffix(".old")):
					d.remove(f)  # die alte .exe läuft eventuell noch einen Moment, dann klappt es beim nächsten Mal
				else:
					d.rename(f, f.trim_suffix(".old"))
