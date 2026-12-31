extends SceneTree
## Hilfe für tools/release_bauen.py: exportierte .pck auspacken und Dateien in neue Pakete verteilen.
## --script res://tools/pakete.gd -- auspacken <pck> <ordner>   |   -- packen <plan.json>


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var ok := _pack(a[1]) if a[0] == "packen" else _unpack(a[1], a[2])
	quit(0 if ok else 1)


func _pack(plan_file: String) -> bool:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plan_file))
	for out: String in plan["packs"]:
		var p := PCKPacker.new()
		if p.pck_start(out) != OK:
			return false
		for n: String in plan["packs"][out]:
			if p.add_file("res://" + n, str(plan["root"]).path_join(n)) != OK:
				return false
		if p.flush() != OK:
			return false
	return true


## Liest das Verzeichnis der .pck selbst: Beim Einhängen würden sich ihre Dateien mit denen des Projekts mischen.
func _unpack(pck: String, to: String) -> bool:
	var f := FileAccess.open(pck, FileAccess.READ)
	if f.get_32() != 0x43504447:
		return false
	var format := f.get_32()
	f.get_32()
	f.get_32()
	f.get_32()
	var flags := f.get_32()
	var base := f.get_64()
	if format >= 3:
		f.seek(f.get_64())
	else:
		for i in 16:
			f.get_32()
	if flags & 1:
		return false  # verschlüsselt
	var list: Array = []
	for i in f.get_32():
		var n := f.get_buffer(f.get_32()).get_string_from_utf8()
		var at := f.get_64()
		var size := f.get_64()
		var md5 := f.get_buffer(16)
		if f.get_32() == 0:
			list.append([n.trim_prefix("res://"), at + base, size, md5])
	for e: Array in list:
		f.seek(e[1])
		var data := f.get_buffer(e[2])
		var h := HashingContext.new()
		h.start(HashingContext.HASH_MD5)
		if not data.is_empty():
			h.update(data)
		if h.finish() != e[3]:
			printerr("Cannot read ", e[0])
			return false
		var path := to.path_join(e[0])
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var o := FileAccess.open(path, FileAccess.WRITE)
		o.store_buffer(data)
		o.close()
	return not list.is_empty()
