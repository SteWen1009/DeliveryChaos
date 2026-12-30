extends SceneTree
## Zeichnet die Vorschaubilder aller Kopfbedeckungen nach assets/hats. Aufruf (mit Fenster, nicht headless):
## godot --path . -s tools/hut_bilder.gd

func _initialize() -> void:
	await process_frame
	var hats: Script = load("res://scripts/cart/hats.gd")
	var st: Node = root.get_node("Settings")
	st.call("apply_preset", 3)
	st.set("active", (st.get("gfx") as Dictionary).duplicate())
	DirAccess.make_dir_recursive_absolute("res://assets/hats")
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load(OS.get_environment("SKY"))
	sky.sky_material = pm
	env.sky = sky
	env.sky_rotation = Vector3(0, 2.4, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for q: Array in [[Vector3(-0.7, -0.75, -0.8), 1.7, Color(1.0, 0.96, 0.9)], [Vector3(0.9, -0.3, 0.2), 0.9, Color(0.75, 0.85, 1.0)]]:
		var l := DirectionalLight3D.new()
		l.light_energy = q[1]
		l.light_color = q[2]
		l.shadow_enabled = true
		vp.add_child(l)
		l.look_at_from_position(Vector3.ZERO, q[0])
	var cam := Camera3D.new()
	cam.fov = 18.0
	cam.near = 0.05
	vp.add_child(cam)
	cam.current = true
	var list: Array = hats.get_script_constant_map()["LIST"]
	for i in range(1, list.size()):
		var h: Node3D = hats.call("make", i)
		vp.add_child(h)
		h.call("set_color", Color(0.05, 0.36, 0.80))
		for f in 14:
			await process_frame
		var bb := AABB()
		var first := true
		for mi: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
			var b := h.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			bb = b if first else bb.merge(b)
			first = false
		var dir := Vector3(0.42, 0.30, 0.86).normalized()
		var c := bb.get_center()
		# eng einpassen: größter Abstand der Ecken von der Blickachse
		cam.look_at_from_position(c + dir * 3.0, c)
		var r := 0.0
		for k in 8:
			var e := cam.global_basis.inverse() * (bb.get_endpoint(k) - c)
			r = maxf(r, maxf(absf(e.x), absf(e.y)))
		r *= 0.98
		cam.look_at_from_position(c + dir * (r / tan(deg_to_rad(9.0)) + bb.size.z * 0.2), c)
		for f in 4:
			await process_frame
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		var used := im.get_used_rect()
		var s := maxi(used.size.x, used.size.y) + 14
		var sq := Image.create(s, s, false, Image.FORMAT_RGBA8)
		sq.blit_rect(im, used, Vector2i((s - used.size.x) / 2, (s - used.size.y) / 2))
		sq.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		sq.save_png("res://assets/hats/%s.png" % str(list[i]["id"]))
		h.queue_free()
		await process_frame
	quit()
