class_name Warmup
extends Node3D
## Baut beim Laden (hinter dem Ladebild) einmal alles auf, was später mitten im Spiel zum ersten Mal erscheint:
## alle Bombenarten, Explosion, Kühlspray, Funken, Klänge. So bleibt das Bild beim ersten Abliefern oder beim Knall nicht hängen.

const SOUNDS: PackedStringArray = ["deliver", "express", "pickup", "tick", "go", "boost", "fanfare", "step", "ui_click", "power", "glass"]
const FILES: PackedStringArray = ["jump", "bump", "can", "canFall", "canBounce", "freeze", "beep", "heart", "breath", "boom", "boom_low", "clang", "thump"]


static func run(parent: Node3D, cam: Camera3D, stations: Array) -> void:
	for s in SOUNDS:
		Synth.get_sound(s)
	for f in FILES:
		Audio.preload_file(f)
	var w := Warmup.new()
	parent.add_child(w)
	var at := cam.global_transform * Vector3(0.0, -1.0, -9.0)
	for k in Bomb.COUNT:
		var b := Bomb.new()
		w.add_child(b)
		b.setup(k + 1, k, 60.0)
		b.global_position = at + cam.global_basis.x * (k - 3) * 1.1
	var c := Cooler.new()
	w.add_child(c)
	c.show_at(at)
	for k in Extra.CRATE + (1 if Net.in_round else 0):
		var x := Extra.new(k)
		w.add_child(x)
		x.show_at(at + cam.global_basis.x * (k - 1.5) * 1.3)
	if Net.in_round:
		OilSlick.spawn(w, at, 0, 0.0)
	var gear := CartGear.new(parent.get("cart"))
	w.add_child(gear)
	gear.global_position = at
	gear.process_mode = Node.PROCESS_MODE_DISABLED
	gear.warm()
	var fx := CartFx.new()
	w.add_child(fx)
	fx.global_position = at
	fx.test_all()
	# Der Brandfleck bleibt unter dem Boden liegen: So steckt sein Bild schon im gemeinsamen Decal-Atlas
	var d := Decal.new()
	d.texture_albedo = load("res://assets/t/yard/scorch.png")
	d.size = Vector3.ONE
	d.position = Vector3(0.0, -30.0, 0.0)
	parent.add_child(d)
	var e := Explosion.spawn(w, at, 5.4 if Net.in_round else 12.7, true)
	Explosion.spawn(w, at + cam.global_basis.x * 2.0, 2.3, true)
	var wreck := Wreck.new()
	wreck.total = not Net.in_round
	w.add_child(wreck)
	wreck.warm(Vector3(at.x, Maps.floor_at(at.x, at.y, at.z) + 0.3, at.z))
	for st: Station in stations:
		st.warm()
		break
	# Lose Teile brauchen in Bewegung eine eigene Grafik-Pipeline: von jeder Sorte wackelt eine Kopie vor der Kamera
	var moving := Node3D.new()
	w.add_child(moving)
	var seen: Dictionary = {}
	for rb in parent.get_tree().get_nodes_in_group("loose"):
		for mi: MeshInstance3D in rb.find_children("*", "MeshInstance3D", true, false):
			var key := [mi.mesh, mi.material_override, mi.get_surface_override_material(0) if mi.get_surface_override_material_count() > 0 else null]
			if seen.has(key):
				continue
			seen[key] = true
			var c2 := mi.duplicate(0) as MeshInstance3D
			c2.set_meta("dynamic_gi", true)
			moving.add_child(c2)
			c2.global_transform = Transform3D(Basis.IDENTITY, at + cam.global_basis.x * (float(seen.size() % 9) - 4.0) + Vector3(0, 0.5 * floorf(seen.size() / 9.0), 0))
	for i in 10:
		await parent.get_tree().process_frame
		if not is_instance_valid(w):
			return
		moving.position.x += 0.02 if i % 2 == 0 else -0.02
	e.queue_free()
	w.queue_free()
	for i in 2:
		await parent.get_tree().process_frame
