extends Node
## Updates für die .exe-Fassung: schaut beim Start auf GitHub nach, ob es eine neuere Version gibt, und lädt auf Knopfdruck nur die
## Dateien, die sich geändert haben. Jede Datei wird mit SHA-256 geprüft, bevor sie die alte ersetzt; danach startet das Spiel neu.
## Beim Start aus dem Ordner (DeliveryChaos.bat, Godot) ist das alles aus. Gebaut wird eine Version mit tools/release_bauen.py.

signal changed

enum State { OFF, FOUND, LOADING, CHECKING, READY, FAILED }

const REPO := "https://github.com/SteWen1009/DeliveryChaos"
const FEED := REPO + "/releases/latest/download/update.json"
const PAGE := REPO + "/releases/latest"
const FILES := REPO + "/releases/download/"
const STAGE := "update"
const AGAIN_SEC := 1800.0  ## so oft wird höchstens nachgesehen
const STALL_SEC := 30.0  ## so lange darf beim Laden nichts ankommen

var state := State.OFF
var version := ""  ## die neue Version
var notes := {}
var size := 0  ## Bytes, die geladen werden müssen
var progress := 0.0
var trouble := ""
var locked := false  ## der Spielordner ist schreibgeschützt

var _base := ""
var _feed := FEED
var _files_at := FILES
var _need: Array = []
var _asked := -INF
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_base = OS.get_executable_path().get_base_dir()
	var test := OS.get_environment("DC_UPDATE_URL")
	if App.test_mode and test.begins_with("http://127.0.0.1:"):
		_feed = test + "/update.json"
		_files_at = test + "/"
	elif App.test_mode:
		return
	if usable():
		_late_tidy()
		var clock := Timer.new()
		clock.wait_time = 2.0
		clock.timeout.connect(look)
		add_child(clock)
		clock.start()
	if Settings.last_version != current():
		if Settings.name_set and Settings.last_version != "":
			App.toast(L.t("Delivery Chaos ist jetzt auf Version %s.") % current())
		Settings.last_version = current()
		Settings.save_settings()


## Nur die exportierte .exe mit ihren Paketen kann sich selbst erneuern.
static func usable() -> bool:
	return OS.has_feature("template") and FileAccess.file_exists("res://packs.txt")


static func current() -> String:
	return FileAccess.get_file_as_string("res://version.txt").strip_edges()


static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false


## Beim ersten Mal kann die alte .exe noch laufen.
func _late_tidy() -> void:
	await get_tree().create_timer(6.0).timeout
	preload("res://scripts/core/boot.gd").tidy(_base)


## Alle paar Sekunden: im Hauptmenü nachsehen, ob es etwas Neues gibt, aber höchstens jede halbe Stunde (nach einem Fehler früher).
func look() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var sc := get_tree().current_scene
	if _busy or state != State.OFF or now - _asked < AGAIN_SEC or sc == null or sc.scene_file_path != App.SCENE_MENU:
		return
	_asked = now
	_busy = true
	var http := HTTPRequest.new()
	http.timeout = 20.0
	http.use_threads = true
	http.body_size_limit = 1 << 20
	add_child(http)
	var got: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
	if http.request(_feed) == OK:
		got = await http.request_completed
	http.queue_free()
	if got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 200:
		var d: Variant = JSON.parse_string((got[3] as PackedByteArray).get_string_from_utf8())
		if d is Dictionary and _valid(d) and newer(str(d["version"]), current()):
			var need: Array = await _in_thread(_compare.bind(d["files"]))
			if not need.is_empty():
				version = str(d["version"])
				notes = d["notes"] if d.get("notes") is Dictionary else {}
				_need = need
				size = 0
				for f: Dictionary in need:
					size += int(f["load"])
				_go_to(State.FOUND)
	else:
		_asked = now - AGAIN_SEC + 30.0  # kein Netz oder der Rechner war gerade zu beschäftigt
	_busy = false


## Nur Dateien aus dem Spielordner und nur aus den eigenen GitHub-Releases annehmen.
func _valid(d: Dictionary) -> bool:
	var path_ok := RegEx.create_from_string("^(data/)?[A-Za-z0-9_][A-Za-z0-9_.-]*\\.(exe|pck|dll)$")
	var sha_ok := RegEx.create_from_string("^[0-9a-f]{64}$")
	if not RegEx.create_from_string("^[0-9]+(\\.[0-9]+)*$").search(str(d.get("version", ""))) or not d.get("files") is Array:
		return false
	for f: Variant in d["files"]:
		if not f is Dictionary or not path_ok.search(str(f.get("path", ""))) or not sha_ok.search(str(f.get("sha256", ""))) \
				or not str(f.get("url", "")).begins_with(_files_at) or str(f["url"]).contains("..") or int(f.get("size", 0)) <= 0 or int(f.get("load", 0)) <= 0:
			return false
	return not (d["files"] as Array).is_empty()


## Welche Dateien sind anders als auf diesem Rechner? (läuft nebenher, die Pakete sind groß)
func _compare(files: Array) -> Array:
	return files.filter(func(f: Dictionary) -> bool:
		return not _same(_base.path_join(f["path"]), f))


static func _same(path: String, f: Dictionary) -> bool:
	var a := FileAccess.open(path, FileAccess.READ)
	if a == null or a.get_length() != int(f["size"]):
		return false
	a.close()
	return FileAccess.get_sha256(path) == str(f["sha256"])


func _in_thread(job: Callable) -> Variant:
	var t := Thread.new()
	t.start(job)
	while t.is_alive():
		await get_tree().process_frame
	return t.wait_to_finish()


# --- Laden --------------------------------------------------------------------------

## Der Knopf im Hauptmenü.
func go() -> void:
	match state:
		State.FOUND:
			_load()
		State.FAILED:
			if locked:
				OS.shell_open(PAGE)
			else:
				_load()
		State.READY:
			apply()


func _load() -> void:
	if _busy:
		return
	_busy = true
	trouble = ""
	progress = 0.0
	_go_to(State.LOADING)
	var stage := _base.path_join(STAGE)
	DirAccess.make_dir_recursive_absolute(stage.path_join("data"))
	var probe := FileAccess.open(stage.path_join("probe.tmp"), FileAccess.WRITE)
	if probe == null:
		locked = true
		_fail("Der Spielordner ist schreibgeschützt. Hier geht es zum Download.")
		return
	probe.close()
	DirAccess.remove_absolute(stage.path_join("probe.tmp"))
	var done := 0
	for f: Dictionary in _need:
		var target := stage.path_join(f["path"])
		if not await _in_thread(_same.bind(target, f)):  # nach einem Abbruch schon geladene Dateien behalten
			var ok := false
			for i in 3:
				if await _fetch(str(f["url"]), target + ".gz", done):
					ok = await _in_thread(_unpack.bind(target + ".gz", target, f))
				DirAccess.remove_absolute(target + ".gz")
				if ok:
					break
				await get_tree().create_timer(1.5).timeout
			if not ok:
				_fail("Der Download ist abgebrochen. Drück noch einmal, dann geht es weiter.")
				return
		done += int(f["load"])
		progress = float(done) / size
	_busy = false
	_go_to(State.READY)
	var sc := get_tree().current_scene
	if sc != null and sc.scene_file_path == App.SCENE_MENU and not Net.in_lobby():
		await get_tree().create_timer(0.8).timeout
		apply()


func _fetch(url: String, to: String, done: int) -> bool:
	var http := HTTPRequest.new()
	http.download_file = to
	http.use_threads = true
	http.download_chunk_size = 1 << 18
	add_child(http)
	var got: Array = []
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void: got.append_array([result, code]))
	if http.request(url) != OK:
		http.queue_free()
		return false
	var last := 0
	var quiet := 0.0
	while got.is_empty():
		await get_tree().process_frame
		var now := http.get_downloaded_bytes()
		quiet = 0.0 if now != last else quiet + get_process_delta_time()
		last = now
		progress = clampf(float(done + now) / size, 0.0, 1.0)
		if quiet > STALL_SEC:
			http.cancel_request()
			break
	http.queue_free()
	return got.size() == 2 and got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 200


## Entpacken und dabei prüfen (läuft nebenher). Nur wenn Größe und Prüfsumme stimmen, bleibt die Datei liegen.
static func _unpack(from: String, to: String, f: Dictionary) -> bool:
	var a := FileAccess.open(from, FileAccess.READ)
	var b := FileAccess.open(to, FileAccess.WRITE)
	if a == null or b == null:
		return false
	var gz := StreamPeerGZIP.new()
	gz.start_decompression(false, 1 << 20)
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	var n := 0
	var ok := true
	while ok and a.get_position() < a.get_length():
		var part := a.get_buffer(1 << 18)
		var at := 0
		while ok and at < part.size():
			var put: Array = gz.put_partial_data(part.slice(at))
			at += int(put[1])
			var have := gz.get_available_bytes()
			if have > 0:
				var out: Array = gz.get_partial_data(have)
				sha.update(out[1])
				b.store_buffer(out[1])
				n += (out[1] as PackedByteArray).size()
			ok = put[0] == OK and n <= int(f["size"]) and (int(put[1]) > 0 or have > 0)
	a.close()
	ok = b.get_error() == OK and ok and n == int(f["size"]) and sha.finish().hex_encode() == str(f["sha256"])
	b.close()
	if not ok:
		DirAccess.remove_absolute(to)
	return ok


# --- Tauschen -----------------------------------------------------------------------

## Alte Dateien umbenennen (Windows erlaubt das auch bei der laufenden .exe), neue an ihre Stelle, Spiel neu starten.
func apply() -> void:
	if _busy or state != State.READY:
		return
	_busy = true
	var stage := _base.path_join(STAGE)
	var moved: Array[String] = []
	var ok := true
	var files := _need.duplicate()
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a["path"]) < _rank(b["path"]))
	for f: Dictionary in files:
		var target := _base.path_join(f["path"])
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if FileAccess.file_exists(target + ".old"):
			DirAccess.remove_absolute(target + ".old")
		if FileAccess.file_exists(target) and DirAccess.rename_absolute(target, target + ".old") != OK:
			ok = false
			break
		moved.append(target)
		if DirAccess.rename_absolute(stage.path_join(f["path"]), target) != OK:
			ok = false
			break
	if not ok:
		for target in moved:  # alles zurück, die alte Version bleibt spielbar
			if FileAccess.file_exists(target + ".old"):
				DirAccess.remove_absolute(target)
				DirAccess.rename_absolute(target + ".old", target)
		_fail("Eine Datei ist gerade gesperrt. Schließ das Spiel, starte es neu und versuch es noch einmal.")
		return
	for d: String in [stage.path_join("data"), stage]:
		DirAccess.remove_absolute(d)
	var args := PackedStringArray()
	if App.test_mode:
		args = OS.get_cmdline_args() + PackedStringArray(["--"]) + OS.get_cmdline_user_args()
	OS.create_process(OS.get_executable_path(), args)
	App.quit_game()


## Erst die Daten, dann der Programmcode, zuletzt die .exe.
static func _rank(path: String) -> int:
	return 0 if path.begins_with("data/") else (2 if path.ends_with(".exe") else 1)


func _fail(why: String) -> void:
	trouble = why
	_busy = false
	_go_to(State.FAILED)


func _go_to(s: State) -> void:
	state = s
	changed.emit()


func megabytes() -> String:
	var mb := size / 1e6
	return "%.1f MB" % mb if mb < 10.0 else "%d MB" % roundi(mb)


func note() -> String:
	return str(notes.get("en" if L.english() else "de", ""))
