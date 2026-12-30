extends SceneTree
## Zweiter Schritt zu tools/goldberg.py: macht aus den Rohdaten ein Netz mit Detailstufen und legt es unter assets/maps ab.


func _initialize() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.READ)
	var nv := f.get_32()
	var nt := f.get_32()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = f.get_buffer(nv * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = f.get_buffer(nv * 12).to_vector3_array()
	a[Mesh.ARRAY_COLOR] = f.get_buffer(nv * 16).to_color_array()
	a[Mesh.ARRAY_INDEX] = f.get_buffer(nt * 12).to_int32_array()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(25.0, 60.0, [])
	var m := im.get_mesh()
	print("Stufen: ", im.get_surface_lod_count(0), "  gespeichert: ", ResourceSaver.save(m, "res://assets/maps/goldberg.res", ResourceSaver.FLAG_COMPRESS))
	quit()
