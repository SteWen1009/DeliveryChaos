extends SceneTree
## Vorschau von Wagen + Figur: Screenshots aus mehreren Blickwinkeln.
## Start: Godot --path . --script res://scripts/test/preview.gd -- <Ausgabeordner> [farbindex] [tempo]

var out_dir := "res://_shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	var color_idx := int(args[1]) if args.size() > 1 else 0
	var speed := float(args[2]) if args.size() > 2 else 0.0
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(1280, 800)
	call_deferred("_run", color_idx, speed)


func _run(color_idx: int, speed: float) -> void:
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(_floor())

	var we := WorldEnvironment.new()
	we.environment = EnvKit.make_environment(1)
	world.add_child(we)
	var sun := EnvKit.make_sun(1)
	world.add_child(sun)

	var model := CartModel.new()
	world.add_child(model)
	var rider := Rider.new()
	rider.position = Vector3(0, 0, CartModel.STANCE_Z)
	rider.model = model
	world.add_child(rider)
	var c := PlayerColors.color(color_idx)
	model.set_color(c)
	rider.set_color(c)

	var cam := Camera3D.new()
	cam.fov = 45.0
	cam.attributes = EnvKit.make_camera_attributes(1, false)
	world.add_child(cam)
	cam.current = true
	EnvKit.apply_viewport(root, 1)

	await process_frame
	await process_frame
	for i in 6:
		rider.update_pose(1.0 / 60.0, speed, true, 0.0)
	# Gang-Animation einlaufen lassen
	for i in 120:
		rider.update_pose(1.0 / 60.0, speed, true, 0.0)
		await process_frame

	var views := {
		"side": [Vector3(3.6, 1.2, 0.5), Vector3(0, 0.95, 0.35)],
		"three_quarter": [Vector3(2.7, 1.9, 3.3), Vector3(0, 0.95, 0.5)],
		"rear": [Vector3(0.9, 1.5, 4.3), Vector3(0, 1.0, 0.8)],
		"front": [Vector3(-2.2, 1.3, -2.8), Vector3(0, 0.8, 0.2)],
		"closeup": [Vector3(1.1, 1.75, 2.35), Vector3(0, 1.5, 1.0)],
	}
	for key in views:
		var v: Array = views[key]
		cam.global_position = v[0]
		cam.look_at(v[1], Vector3.UP)
		for i in 4:
			rider.update_pose(1.0 / 60.0, speed, true, 0.0)
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png("%s/model_%s.png" % [out_dir, key])
		print("[WH] gespeichert: ", key)
	quit()


func _floor() -> Node3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	mi.mesh = pm
	var m := Mats.std(Color(0.28, 0.28, 0.3), 0.6, 0.0)
	mi.material_override = m
	return mi
