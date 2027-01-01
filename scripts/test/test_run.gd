extends Node
## Automatischer Testlauf (Start: --test-shots <Ordner>): Menü, Autopilot-Runde, Lieferungen,
## Ergebnisbild. Speichert Screenshots und schreibt [WH]-Zeilen ins Log.

var _dir: String
var _arena: Node
var _fps_sum: float = 0.0
var _fps_n: int = 0


func _ready() -> void:
	_dir = App.test_dir if App.test_dir != "" else "user://shots"
	DirAccess.make_dir_recursive_absolute(_dir)
	# Das Testfenster nimmt niemandem den Fokus weg und reagiert nicht auf die echte Maus
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_dir, shot_name])
	print("[WH] screenshot ", shot_name)


## Was steht alles auf der Karte? Größen, Dreiecke, Körper.
func _inventory() -> void:
	App.goto_arena()
	await get_tree().create_timer(1.0).timeout
	while not (get_tree().current_scene.get("ready_to_show") as bool):
		await get_tree().process_frame
	var arena := get_tree().current_scene
	var rows: Array = []
	for n: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
		if not (n is MeshInstance3D or n is MultiMeshInstance3D) or not n.is_visible_in_tree():
			continue
		var mm := n is MultiMeshInstance3D
		var mesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh if mm else (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		var s := (n.global_transform * n.get_aabb()).size if not mm else mesh.get_aabb().size
		var tris := 0
		for i in mesh.get_surface_count():
			tris += (mesh.surface_get_array_index_len(i) if mesh.surface_get_array_index_len(i) > 0 else mesh.surface_get_array_len(i)) / 3 if mesh is ArrayMesh else 0
		if maxf(s.x, maxf(s.y, s.z)) > 3.4:
			rows.append([tris, "%s%s < %s | %s | %.1f %.1f %.1f | %d Dreiecke, %d Fl. | bei %s" % [n.name, " x%d" % (n as MultiMeshInstance3D).multimesh.instance_count if mm else "", n.get_parent().name, mesh.resource_path.get_file(), s.x, s.y, s.z, tris, mesh.get_surface_count(), (n.global_transform * n.get_aabb()).get_center().round()]])
	for r: Array in rows:
		print("[INV] ", r[1])
	print("[INV] gesamt %d" % rows.size())


## Verwüstung: Bombe am dichtesten (oder am angegebenen) Platz zünden, Bilder vom Ablauf. DC_WRECK = Platznummer in der Rangliste.
## Hängt es an einem Bauwerk, das noch steht (oder an dessen Rest)?
func _touches(w: Wreck, bb: AABB) -> bool:
	var c := bb.get_center()
	var reach := bb.size.length() * 0.5 + 0.35
	for b in w._builds:
		if not is_instance_valid(b.node) or not b.box.grow(reach).has_point(c):
			continue
		var list: Array = []
		var xf := b.xf
		if b.swapped:
			xf = b.frame
			list.append(b.rest.get_faces())
		else:
			for s: Array in b.surfs:
				var v: PackedVector3Array = s[0][Mesh.ARRAY_VERTEX]
				if s[0][Mesh.ARRAY_INDEX] == null:
					list.append(v)
					continue
				var f := PackedVector3Array()
				for i: int in s[0][Mesh.ARRAY_INDEX]:
					f.append(v[i])
				list.append(f)
		var q := xf.affine_inverse() * c
		for f: PackedVector3Array in list:
			for i in range(0, f.size() - 2, 3):
				var a := f[i]
				var u := f[i + 1] - a
				var v := f[i + 2] - a
				var n := u.cross(v)
				if n.length_squared() < 1e-12:
					continue
				var d := q - a
				if absf(d.dot(n)) / n.length() > reach:
					continue
				var k := n.dot(n)
				var s1 := clampf(d.cross(v).dot(n) / k, 0.0, 1.0)
				var s2 := clampf(u.cross(d).dot(n) / k, 0.0, 1.0 - s1)
				if (a + u * s1 + v * s2).distance_to(q) < reach:
					return true
	return false


## Zappelt nach dem Knall etwas auf der Stelle? Verfolgt 3 s lang jedes sichtbare Teil in Reichweite.
func _find_jitter(arena: Node, w: Wreck) -> void:
	var list: Array = []  # [Netz, Nummer, letzte Lage, Weg, Drehweg, tiefster, höchster Punkt, Anfang, Umkehrungen, letzte Bewegung]
	for g in arena.find_children("*", "GeometryInstance3D", true, false):
		if g is Label3D or g is GPUParticles3D or not (g as Node3D).is_visible_in_tree():
			continue
		var n := 1
		if g is MultiMeshInstance3D:
			n = (g as MultiMeshInstance3D).multimesh.instance_count
			if (g as GeometryInstance3D).material_override is ShaderMaterial and w._litter.has((g as GeometryInstance3D).material_override) or n > 4000:
				continue
		elif not g is MeshInstance3D or (g as MeshInstance3D).get_aabb().size.length() > 40.0:
			continue
		for i in n:
			var xf := _where(g, i)
			if Vector2(xf.origin.x - w._pos.x, xf.origin.z - w._pos.z).length() < 45.0:
				list.append([g, i, xf, 0.0, 0.0, xf.origin, xf.origin, xf, 0, Vector3.ZERO])
	var t0 := w._t
	while w._t < t0 + 1.6:
		await get_tree().process_frame
		for e: Array in list:
			if not is_instance_valid(e[0]):
				continue
			var xf := _where(e[0], e[1])
			var old: Transform3D = e[2]
			if xf == old:
				continue
			var d := xf.origin - old.origin
			e[3] += d.length()
			e[4] += old.basis.orthonormalized().get_rotation_quaternion().angle_to(xf.basis.orthonormalized().get_rotation_quaternion()) if absf(xf.basis.determinant()) > 1e-9 and absf(old.basis.determinant()) > 1e-9 else 0.0
			e[5] = (e[5] as Vector3).min(xf.origin)
			e[6] = (e[6] as Vector3).max(xf.origin)
			if d.dot(e[9]) < 0.0:
				e[8] += 1
			e[9] = d
			e[2] = xf
	var out: Dictionary = {}
	var high: Array = []
	for e: Array in list:
		if not is_instance_valid(e[0]) or e[3] < 0.12 and e[4] < 0.5:
			continue
		var g: GeometryInstance3D = e[0]
		var span: float = ((e[6] as Vector3) - (e[5] as Vector3)).length()
		var c: Vector3 = (e[2] as Transform3D).origin
		if e[3] < span * 1.8 and e[8] < 4 or c.y < -20.0:
			continue
		var k := "%s/%s/%s" % [g.get_parent().get_parent().name, g.get_parent().name, g.name]
		k = RegEx.create_from_string("@[0-9]+").sub(k, "", true)
		if not out.has(k):
			out[k] = [0, "Weg %.2f m in %.2f m, gedreht %.1f, %d Umkehrungen, bei %s, %.1f m über Grund" % [e[3], span, e[4], e[8], c.snapped(Vector3.ONE * 0.1), c.y - Maps.floor_at(c.x, c.y, c.z)], g, c]
		out[k][0] += 1
		var up := c.y - Maps.floor_at(c.x, c.y, c.z)
		if up > 0.8 and high.size() < 400:
			high.append([up, e])
	high.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var cam := Camera3D.new()
	arena.add_child(cam)
	cam.current = true
	cam.fov = 50.0
	var seen: Array = []
	for h: Array in high:
		var c: Vector3 = (h[1][2] as Transform3D).origin
		if seen.size() >= 6:
			break
		if seen.any(func(o: Vector3) -> bool: return o.distance_to(c) < 4.0):
			continue
		seen.append(c)
		var to := (w._pos - c) * Vector3(1, 0, 1)
		cam.global_position = c + to.normalized().rotated(Vector3.UP, 0.5) * 6.5 + Vector3(0, 1.6, 0)
		cam.look_at(c + Vector3(0, -0.6, 0))
		for i in 6:
			await get_tree().process_frame
		await _shot("j_%d" % seen.size())
		var rb := (h[1][0] as Node).get_parent() as RigidBody3D
		if rb != null:
			for o in (arena as Node3D).get_world_3d().direct_space_state.intersect_shape(_grown(rb), 6):
				var cb := o["collider"] as Node3D
				if cb is RigidBody3D and cb.get_child_count() > 1:
					var vm := cb.get_child(1) as MeshInstance3D
					var hw: AABB = cb.global_transform * (cb.get_child(0) as CollisionShape3D).shape.get_debug_mesh().get_aabb()
					var mw: AABB = vm.global_transform * vm.get_aabb()
					print("[ZAPPEL]        sichtbar %s, eingefroren %s, Form %s bis %s, Netz %s bis %s, Balken %s bis %s, Maske %d" % [vm.is_visible_in_tree(), cb.freeze, hw.position.snapped(Vector3.ONE * 0.1), hw.end.snapped(Vector3.ONE * 0.1), mw.position.snapped(Vector3.ONE * 0.1), mw.end.snapped(Vector3.ONE * 0.1), (rb.global_transform * (h[1][0] as GeometryInstance3D).transform * (h[1][0] as GeometryInstance3D).get_aabb()).position.snapped(Vector3.ONE * 0.1), (rb.global_transform * (h[1][0] as GeometryInstance3D).transform * (h[1][0] as GeometryInstance3D).get_aabb()).end.snapped(Vector3.ONE * 0.1), cb.collision_mask])
				print("[ZAPPEL]      liegt an %s (%s), Kasten %s, schläft %s" % [cb.name, cb.get_parent().name, w._body_box(cb).size.snapped(Vector3.ONE * 0.1) if cb is StaticBody3D else ((cb.get_child(0) as CollisionShape3D).shape.get_debug_mesh().get_aabb().size).snapped(Vector3.ONE * 0.1), (cb as RigidBody3D).sleeping if cb is RigidBody3D else true])
		print("[ZAPPEL] Bild %d: %s bei %s, %.1f m hoch, Weg %.2f, %d Umkehrungen" % [seen.size(), (h[1][0] as Node).get_path().get_concatenated_names().right(60), c.snapped(Vector3.ONE * 0.1), h[0], h[1][3], h[1][8]])
	cam.queue_free()
	print("[ZAPPEL] %d Arten zappeln, %d Teile verfolgt" % [out.size(), list.size()])
	for k: String in out:
		var body := (out[k][2] as Node).get_parent() as RigidBody3D
		var hits: Array = []
		if body != null:
			for h in (arena as Node3D).get_world_3d().direct_space_state.intersect_shape(_grown(body), 6):
				hits.append("%s %s" % [h["collider"].get_parent().name, w._body_box(h["collider"]).size.snapped(Vector3.ONE * 0.1) if h["collider"] is StaticBody3D else h["collider"].name])
		print("[ZAPPEL]   %d x %s: %s %s" % [out[k][0], k, out[k][1], hits])


func _grown(b: RigidBody3D) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var cs := b.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	q.shape = cs.shape
	q.margin = 0.05
	q.transform = cs.global_transform
	q.collision_mask = b.collision_mask
	q.exclude = [b.get_rid()]
	return q


func _where(g: GeometryInstance3D, i: int) -> Transform3D:
	if g is MultiMeshInstance3D:
		return g.global_transform * (g as MultiMeshInstance3D).multimesh.get_instance_transform(i)
	return g.global_transform * Transform3D(Basis.IDENTITY, g.get_aabb().get_center())


## Hängt nach dem Knall noch etwas in der Luft? Alles Sichtbare im zerstörten Bereich, unter dem nichts Festes mehr ist.
func _find_floating(arena: Node, w: Wreck) -> void:
	var space := (arena as Node3D).get_world_3d().direct_space_state
	var fly: Dictionary = {}
	for p in w._fly:
		for r: Array in p.refs:
			fly["%d/%d" % [r[0].get_instance_id(), r[1]]] = p
	var noted: Dictionary = {}
	for i in w._node.size():
		if is_instance_valid(w._node[i]):
			noted["%d/%d" % [w._node[i].get_instance_id(), w._num[i]]] = i
	# Kleinkram, den die Grafikkarte bewegt: Wie viel ist jetzt noch unterwegs, und wo hört seine Bahn auf?
	for m: ShaderMaterial in w._litter:
		for mi in w.find_children("*", "MultiMeshInstance3D", true, false):
			var g := mi as MultiMeshInstance3D
			if g.material_override != m and g.multimesh.mesh.surface_get_material(0) != m:
				continue
			var mm := g.multimesh
			var busy := 0
			var high := 0
			for i in mm.instance_count:
				var c := mm.get_instance_color(i) * Color(16, 1, 1, 1)
				var v := mm.get_instance_custom_data(i)
				var p := g.global_transform * mm.get_instance_transform(i).origin
				var e := p + Vector3(v.r, v.g, v.b) * c.r - Vector3(0, 4.9 * c.r * c.r, 0)
				if w._t - v.a < c.r:
					busy += 1
				if e.y > Maps.floor_at(e.x, e.y + 0.5, e.z) + 0.3:
					high += 1
			print("[LUFT] Kleinkram: %d Stück, %d noch unterwegs bei %.1f s, %d enden in der Luft" % [mm.instance_count, busy, w._t, high])
	var found: Dictionary = {}
	var group: Dictionary = {}  # was zusammengehört, steht auch zusammen
	for p in w._left:
		for r: Array in p.refs:
			group["%d/%d" % [r[0].get_instance_id(), r[1]]] = p
	var dead: Dictionary = {}
	for b in w._todo:
		if b.swapped:
			for o: Array in w._statics:
				var c := (o[1] as AABB).get_center()
				if is_instance_valid(o[0]) and (o[0] as StaticBody3D).collision_layer & 1 and c.y > Maps.floor_at(c.x, c.y, c.z) + 0.6 and b.box.grow(0.3).has_point(c) and Shatter.hit(c, w._spot, 0.9 * b.grow) and (o[1] as AABB).size.length() < b.box.size.length() * 1.2:
					dead[o[0]] = b
	print("[LUFT] %d feste Körper stehen noch unsichtbar in eingestürzten Bauwerken: %s" % [dead.size(), dead.keys().slice(0, 6).map(func(x: Node) -> String: return "%s/%s" % [x.get_parent().name, w._body_box(x)])])
	var check := func(n: GeometryInstance3D, i: int, bb: AABB) -> void:
		var c := bb.get_center()
		if maxf(bb.size.x, maxf(bb.size.y, bb.size.z)) > 6.0 or not Shatter.hit(c, w._spot, 1.12) or bb.size.length() < 0.01:
			return
		var q := PhysicsRayQueryParameters3D.create(c + Vector3(0, 0.05, 0), c - Vector3(0, 40, 0), 1 | Wreck.GROUND | Wreck.LAYER)
		q.hit_from_inside = true
		var key := "%d/%d" % [n.get_instance_id(), i]
		if fly.has(key):
			q.exclude = [fly[key].body.get_rid()]
		var hit := space.intersect_ray(q)
		var ghost := false
		while not hit.is_empty() and hit["collider"] is StaticBody3D and dead.has(hit["collider"]):  # unsichtbare Reste eingestürzter Häuser zählen nicht
			q.exclude = q.exclude + [hit["rid"]]
			hit = space.intersect_ray(q)
			ghost = true
		var low := Maps.floor_at(c.x, c.y, c.z)
		if not hit.is_empty():
			low = maxf(low, hit["position"].y)
		var gap := bb.position.y - low
		if group.has(key) and not w._drops.has(group[key]) and (group[key] as Wreck.Piece).dur == 0.0:
			gap = (group[key] as Wreck.Piece).box.position.y - low
		if fly.has(key):
			for r: Array in fly[key].refs:
				var o: GeometryInstance3D = r[0]
				gap = minf(gap, (o.global_transform * o.get_aabb()).position.y - low if r[1] < 0 else gap)
		if gap < 0.45 or _touches(w, bb):
			return
		var kind := "fliegt%s" % (" SCHLÄFT" if fly[key].body.sleeping else " v=%.1f" % fly[key].body.linear_velocity.length()) if fly.has(key) else ("im Verzeichnis, gone=%d" % w._gone[noted[key]] if noted.has(key) else "UNBEKANNT")
		if ghost:
			kind += " auf unsichtbarem Rest"
		if not Shatter.hit(c, w._spot, 0.95):
			kind += " AM RAND"
		var up := str(arena.get_path_to(n))
		up = RegEx.create_from_string("@\\d+").sub(up, "", true).replace("@", "")
		var k := "%s [%s]" % [up, kind if not kind.contains("v=") else "fliegt noch"]
		if fly.has(key):
			var rb: RigidBody3D = fly[key].body
			print("[LUFT]     fliegt: %s bei %s v=%s Maske %d Geist %s seit Start %.1f m gefallen, Netz bei %s" % [n.name, rb.global_position.snapped(Vector3.ONE * 0.1), rb.linear_velocity.snapped(Vector3.ONE * 0.1), rb.collision_mask, fly[key].ghost, (fly[key] as Wreck.Piece).box.get_center().y - rb.global_position.y, c.snapped(Vector3.ONE * 0.1)])
		if not found.has(k):
			found[k] = [0, bb.size.snapped(Vector3.ONE * 0.01), c.snapped(Vector3.ONE * 0.1), snappedf(gap, 0.1)]
		found[k][0] += 1
	var total := 0
	for n in arena.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g is GPUParticles3D or w.is_ancestor_of(g) or g is Label3D:
			continue
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null and (g as MultiMeshInstance3D).multimesh.mesh != null:
			var mm := (g as MultiMeshInstance3D).multimesh
			var own := mm.mesh.get_aabb()
			for i in mm.instance_count:
				check.call(g, i, g.global_transform * mm.get_instance_transform(i) * own)
		elif g is MeshInstance3D:
			check.call(g, -1, g.global_transform * g.get_aabb())
	var stuck := 0
	for b in w.get_children():
		if b is RigidBody3D and (b as RigidBody3D).visible and ((b as RigidBody3D).sleeping or (b as RigidBody3D).freeze):
			var q := PhysicsRayQueryParameters3D.create(b.global_position, b.global_position - Vector3(0, 40, 0), Wreck.GROUND | Wreck.LAYER)
			q.exclude = [b.get_rid()]
			q.hit_from_inside = true
			var hit := space.intersect_ray(q)
			if b.global_position.y - (hit["position"].y if not hit.is_empty() else Maps.floor_at(b.global_position.x, b.global_position.y, b.global_position.z)) > 2.5:
				# liegt es irgendwo auf (Förderband, Träger, andere Trümmer)?
				var sq := PhysicsShapeQueryParameters3D.new()
				var cs := b.get_child(0) as CollisionShape3D
				if cs == null:
					continue
				sq.shape = cs.shape
				sq.margin = 0.08
				sq.transform = cs.global_transform
				sq.collision_mask = Wreck.GROUND | 4 | Wreck.LAYER
				sq.exclude = [b.get_rid()]
				var at := space.intersect_shape(sq, 4)
				if at.any(func(h: Dictionary) -> bool: return not dead.has(h["collider"])):
					continue
				stuck += 1
				print("[LUFT]   frei in der Luft: %s bei %s, schläft=%s fest=%s" % [(cs.shape as BoxShape3D).size.snapped(Vector3.ONE * 0.1) if cs.shape is BoxShape3D else cs.shape, b.global_position.snapped(Vector3.ONE * 0.1), b.sleeping, b.freeze])
	for k: String in found:
		total += found[k][0]
	print("[LUFT] fallen gelassen: noch %d unterwegs, %d warten" % [w._falling.size(), w._drops.size()])
	print("[LUFT] %d Teile schweben, %d Bruchstücke stecken fest, %d Bauwerke unzerlegt" % [total, stuck, w._todo.filter(func(b: Shatter.Build) -> bool: return not b.swapped).size()])
	var names := found.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return found[a][0] > found[b][0])
	for k: String in names.slice(0, 22):
		print("[LUFT]   %d x %s, Größe %s, z. B. bei %s, %.1f m über Grund" % [found[k][0], k, found[k][1], found[k][2], found[k][3]])


## Eine Explosion fürs Video, mit --write-movie: DC_AT=x,z der Bombe. Der Wagen kommt von dort, wo der Weg frei ist.
## Meldet, bei welchem Bild der Ausschnitt anfängt und aufhört.
func _film() -> void:
	Settings.vol_master = 0.75
	Settings.vol_sfx = 1.0
	Settings.vol_music = minf(Settings.vol_music, 0.5)
	App.goto_arena()
	await _arena_ready(true)
	Audio.refresh_volumes()
	var arena := get_tree().current_scene
	var game: DeliveryGame = arena.game
	var cart: Cart = arena.cart
	var xz := OS.get_environment("DC_AT").split_floats(",")
	var at := Vector3(xz[0], Maps.floor_at(xz[0], 1.0, xz[1]) + 0.3, xz[1])
	var from := at + Vector3(0, 0, 11)
	var space := cart.get_world_3d().direct_space_state
	var best := -INF
	for i in 32:
		var d := Vector3(sin(TAU * i / 32.0), 0, cos(TAU * i / 32.0))
		var p := at + d * 12.0
		p.y = Maps.floor_at(p.x, at.y + 0.5, p.z) + 0.3
		var free := 12.0
		for side: float in [-0.6, 0.0, 0.6]:
			var o := Vector3(d.z, 0, -d.x) * side + Vector3(0, 0.5, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + o, p + o + d * 2.0, 1 | 4))
			if not hit.is_empty():
				free = minf(free, (hit.position as Vector3).distance_to(at + o) - 2.0)
		var score := free - absf(p.y - at.y) * 4.0 + 0.8 * d.dot(EnvKit.sun_dir())
		if score > best:
			best = score
			from = at + d * maxf(free, 3.0)
			from.y = Maps.floor_at(from.x, at.y + 0.5, from.z) + 0.3
	var bomb: Bomb = null
	for b: Bomb in game.bombs.values():
		b.left = 60.0
		bomb = b
	bomb.global_position = at
	bomb.left = 1.9
	var to := (at - from) * Vector3(1, 0, 1)
	cart.teleport(from, atan2(-to.x, -to.z))
	cart.linear_velocity = to.normalized() * 6.0
	var bot := BotDriver.new()
	arena.add_child(bot)
	bot.setup(cart, game, Maps.nav())
	while bomb.left > 0.6:
		await get_tree().process_frame
	print("[FILM] an %d" % Engine.get_process_frames())
	await game.bomb_exploded
	print("[FILM] knall %d" % Engine.get_process_frames())
	while game.state != DeliveryGame.State.ENDED and (arena.wreck as Wreck)._t < 7.6:
		await get_tree().process_frame
	print("[FILM] aus %d" % Engine.get_process_frames())
	get_tree().quit(0)


func _wreck_test() -> void:
	App.goto_arena()
	await get_tree().create_timer(1.0).timeout
	while not (get_tree().current_scene.get("ready_to_show") as bool):
		await get_tree().process_frame
	var arena := get_tree().current_scene
	var game: DeliveryGame = arena.game
	while game.state != DeliveryGame.State.RUNNING:
		await get_tree().process_frame
	var w: Wreck = arena.wreck
	var spots: PackedVector3Array = arena.info["spots"]
	var rank: Array = []
	for s in spots:
		var n := 0
		for m in w._mid:
			if m.distance_to(s) < 9.0:
				n += 1
		rank.append([n, s])
	rank.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var at: Vector3 = rank[int(OS.get_environment("DC_WRECK")) * rank.size() / 10][1]
	if OS.get_environment("DC_AT") != "":
		var xz := OS.get_environment("DC_AT").split_floats(",")
		at = Vector3(xz[0], Maps.floor_at(xz[0], 1.0, xz[1]) + 0.3, xz[1])
	arena.cart.teleport(at + Vector3(2.4, 0.0, 1.2), 0.4)
	for b: Bomb in game.bombs.values():
		b.global_position = at
		b.left = 0.4
		break
	await get_tree().create_timer(0.3).timeout
	arena.hud.visible = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	while game.state != DeliveryGame.State.BOOM:
		await get_tree().process_frame
	print("[WRECK] vorher: %d Zeichenaufrufe, GPU %.1f ms, %.0f fps" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), Engine.get_frames_per_second()])
	await _shot("w_0")
	var t0 := Time.get_ticks_msec()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var k := 0
	var when := [0.03, 0.12, 0.3, 0.55, 0.9, 1.4, 2.1, 3.2, 4.6, 6.4]  # Spielzeit nach dem Knall
	if OS.get_environment("DC_JIT") != "":
		when = [0.9, 2.1, 5.0]
	if OS.get_environment("DC_LATE") != "":
		when = [1.4, 3.2, 5.0, 6.0, 7.0, 7.2, 7.4, 7.7, 8.5, 9.5]
	var slow: Array = []
	var pics: Array = []
	var count := 0
	var sum := 0.0
	while k < when.size():
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		if w._t > 0.0:
			count += 1
			sum += ms
			worst = maxf(worst, ms)
			if ms > 24.0:
				slow.append("%.2fs:%.0f(ph%.0f)" % [w._t, ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		if w._t > when[k]:
			arena.hud.visible = false
			if k == 7:
				print("[WRECK] bei 3,2 s: %d Zeichenaufrufe, %d Objekte, %.1f Mio Dreiecke, Skript %.1f ms, Physik %.1f ms, GPU %.1f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())])
			pics.append(get_viewport().get_texture().get_image())
			last = Time.get_ticks_usec()
			k += 1
	print("[WRECK] im Schnitt %.0f fps in %.1f s" % [1000.0 * count / sum, (Time.get_ticks_msec() - t0) / 1000.0])
	for n in pics.size():
		(pics[n] as Image).save_jpg("%s/w_%d.jpg" % [_dir, n + 1], 0.9)
	for i in w._mid.size():
		if w._gone[i] == 0 and w._dim[i].y > 1.6 and w._mid[i].distance_to(at) < 20.0:
			print("[WRECK] steht noch: %s (%s), %s, %.0f m" % [w._node[i].name, w._node[i].get_parent().name, w._dim[i].snapped(Vector3.ONE * 0.1), w._mid[i].distance_to(at)])
	if OS.get_environment("DC_JIT") != "":
		await _find_jitter(arena, w)
	if OS.get_environment("DC_EYE") != "":  # eine Stelle aus der Nähe
		var e := OS.get_environment("DC_EYE").split_floats(",")
		var ec := Camera3D.new()
		arena.add_child(ec)
		ec.look_at_from_position(Vector3(e[0], e[1], e[2]) + Vector3(2.5, 2.0, 3.0), Vector3(e[0], e[1], e[2]))
		ec.current = true
		await _shot("eye")
		ec.queue_free()
	_find_floating(arena, w)
	# Trümmerfeld von schräg oben, ohne Rauch
	for e in get_tree().current_scene.find_children("*", "GPUParticles3D", true, false):
		(e as Node3D).visible = false
	for e in arena.get_children():
		if e is Explosion:
			e.visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.attributes = EnvKit.make_camera_attributes(false)
	arena.add_child(cam)
	cam.look_at_from_position(at + Vector3(24.0, 30.0, 30.0), at)
	cam.make_current()
	await get_tree().create_timer(0.8).timeout
	await _shot("w_x")
	print("[WRECK] Bildzeiten über 20 ms: ", slow)
	print("[WRECK] %s bei %s, längstes Bild %.0f ms, fliegend %d" % [Maps.map_name(), at.snapped(Vector3.ONE * 0.1), worst, w._fly.size()])


## Kartenwechsel im Menü: Bilder von jedem Übergang und die längsten Bildpausen.
func _map_changes(m: Node) -> void:
	for n in 4:
		var t0 := Time.get_ticks_msec()
		var worst := 0.0
		var last := Time.get_ticks_usec()
		while not m._switching:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			if now - last > 60000:
				print("[WECHSEL] Bild mit %.0f ms bei %.1f s, Faden %s" % [(now - last) / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, m._thread != null])
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			if Time.get_ticks_msec() - t0 > 40000:
				print("[WECHSEL] kam nicht")
				return
		var to := (Maps.current + 1) % 4
		print("[WECHSEL] nach %.1f s zu %s, längstes Bild davor %.0f ms" % [(Time.get_ticks_msec() - t0) / 1000.0, Maps.map_name(to), worst])
		var k := 0
		worst = 0.0
		last = Time.get_ticks_usec()
		t0 = Time.get_ticks_msec()
		while m._switching:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			var layer := 0.0
			for c in m.get_children():
				if c is CanvasLayer and (c as CanvasLayer).layer == 2:
					layer = float(((c.get_child(0) as TextureRect).material as ShaderMaterial).get_shader_parameter("progress") if ((c.get_child(0) as TextureRect).material as ShaderMaterial).get_shader_parameter("progress") != null else 0.0)
			if OS.get_environment("DC_SHOTS") != "0" and k < 4 and layer > [0.12, 0.32, 0.55, 0.8][k]:
				await _shot("wechsel_%d_%d" % [n, k])
				last = Time.get_ticks_usec()
				k += 1
		print("[WECHSEL] fertig in %.1f s, längstes Bild %.0f ms" % [(Time.get_ticks_msec() - t0) / 1000.0, worst])
		await get_tree().create_timer(1.0).timeout
		await _shot("wechsel_%d_9" % n)


func _perf() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	App.goto_arena()
	await get_tree().create_timer(float(OS.get_environment("DC_WAIT") if OS.get_environment("DC_WAIT") != "" else "6")).timeout
	var n := 0
	var sum := 0.0
	for i in 300:
		await get_tree().process_frame
		sum += Engine.get_frames_per_second()
		n += 1
	var vp := get_viewport().get_viewport_rid()
	print("[WH] last: zeichenaufrufe=%d objekte=%d dreiecke=%dk knoten=%d prozess=%.2fms physik=%.2fms render-cpu=%.2fms gpu=%.2fms" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
	print("[WH] perf %s %s fps=%.1f" % [Settings.preset_name(), Settings.gfx, sum / float(n)])
	if OS.get_environment("DC_PROF") != "":
		await _prof()
	get_tree().quit(0)


## Was kostet wie viel? Schaltet nacheinander Teile ab und misst die Bildzeit neu.
func _prof() -> void:
	var a := get_tree().current_scene
	if OS.get_environment("DC_PROF") == "dreiecke":
		_count_tris(Maps.info["root"])
		return
	if OS.get_environment("DC_PROF") == "gpu":
		await _prof_gpu(a)
		return
	var steps: Array = [["alles an", func() -> void: pass],
		["ohne HUD-Rechnen", func() -> void: a.hud.set_process(false)],
		["ohne Minikarte", func() -> void: a.hud._minimap.visible = false],
		["ohne Marker", func() -> void: a.hud._markers.visible = false],
		["ohne Rand", func() -> void: a.hud._edge.visible = false],
		["ohne HUD", func() -> void: a.hud.visible = false],
		["ohne Bomben-Skript", func() -> void:
			for b in a.game.bombs.values(): (b as Node).process_mode = Node.PROCESS_MODE_DISABLED],
		["ohne Wagen/Figur-Skript", func() -> void: a.cart.process_mode = Node.PROCESS_MODE_DISABLED],
		["ohne Figur", func() -> void: a.cart.rider.visible = false],
		["ohne Ton", func() -> void: Audio.process_mode = Node.PROCESS_MODE_DISABLED],
		["ohne Spielregeln", func() -> void: a.game.process_mode = Node.PROCESS_MODE_DISABLED],
		["alle Skripte aus", func() -> void:
			for n in a.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED],
		["Welt unsichtbar", func() -> void:
			for n in a.get_children():
				if n is Node3D and n != a.rig: (n as Node3D).visible = false]]
	for st: Array in steps:
		(st[1] as Callable).call()
		await _frames(20)
		var t := Time.get_ticks_usec()
		await _frames(150)
		print("[WH] %-26s %.2f ms" % [st[0], float(Time.get_ticks_usec() - t) / 150000.0])


## Dreiecke je Netz (volle Stufe) – läuft auch ohne Bild.
func _count_tris(root: Node) -> void:
	var sum: Dictionary = {}
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var m: Mesh = null
		var c := 1
		if n is MeshInstance3D:
			m = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D:
			m = (n as MultiMeshInstance3D).multimesh.mesh
			c = (n as MultiMeshInstance3D).multimesh.instance_count
		if m == null:
			continue
		var t := 0
		for i in m.get_surface_count():
			var a := m.surface_get_arrays(i)
			var ix: Variant = a[Mesh.ARRAY_INDEX]
			t += (ix as PackedInt32Array).size() / 3 if ix != null and (ix as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var k := "%s %s" % [m.resource_path.get_file() if m.resource_path != "" else str(n.name).left(10), str(m.get_instance_id()).right(5)]
		var e: Array = sum.get(k, [0, 0, n.get_parent().name])
		sum[k] = [int(e[0]) + t * c, int(e[1]) + c, e[2]]
	var keys := sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sum[a][0] > sum[b][0])
	var all := 0
	for k: String in keys:
		all += int(sum[k][0])
	print("[TRI] zusammen %dk" % (all / 1000))
	for k: String in keys.slice(0, 26):
		print("[TRI] %8dk  %4d x  %s (%s)" % [int(sum[k][0]) / 1000, sum[k][1], k, sum[k][2]])


## Grafikzeit je Bestandteil (DC_PROF=gpu): schaltet jeden Teil einzeln aus und wieder ein.
func _prof_gpu(a: Node) -> void:
	var vp := get_viewport().get_viewport_rid()
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for n in a.get_children():
		if n is WorldEnvironment:
			env = (n as WorldEnvironment).environment
		if n is DirectionalLight3D:
			sun = n
	# abwechselnd mit und ohne messen, damit andere Programme auf der Grafikkarte das Ergebnis nicht verfälschen
	var one := func() -> float:
		await _frames(6)
		var q: Array[float] = []
		for i in 9:
			await get_tree().process_frame
			q.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		q.sort()
		return q[4]
	var test := func(title: String, off: Callable, on: Callable) -> void:
		var d: Array[float] = []
		for i in 5:
			var x: float = await one.call()
			off.call()
			var y: float = await one.call()
			on.call()
			d.append(x - y)
		d.sort()
		print("[GPU] ohne %-26s spart %.2f ms" % [title, d[2]])
	print("[GPU] alles an %.2f ms" % float(await one.call()))
	for k: String in ["sdfgi_enabled", "volumetric_fog_enabled", "ssr_enabled", "ssao_enabled", "ssil_enabled"]:
		if env.get(k):
			await test.call(k, func() -> void: env.set(k, false), func() -> void: env.set(k, true))
	await test.call("Sonnenschatten", func() -> void: sun.shadow_enabled = false, func() -> void: sun.shadow_enabled = true)
	var root: Node3D = Maps.info["root"]
	var omnis := root.find_children("*", "Light3D", true, false)
	await test.call("%d Lampen" % omnis.size(), func() -> void:
		for o in omnis: (o as Light3D).visible = false, func() -> void:
		for o in omnis: (o as Light3D).visible = true)
	var caps: Array = root.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool: return g.material_overlay != null)
	if not caps.is_empty():
		var mt: Dictionary = {}
		for g: GeometryInstance3D in caps:
			mt[g] = g.material_overlay
		await test.call("%d Schneehauben" % caps.size(), func() -> void:
			for g: GeometryInstance3D in caps: g.material_overlay = null, func() -> void:
			for g: GeometryInstance3D in caps: g.material_overlay = mt[g])
	for nm: String in ["Ground", "Umland", "Cliffs", "Plants", "Firs", "Square", "Lamps", "Details"]:
		var c := root.get_node_or_null(nm) as Node3D
		if c != null:
			await test.call(nm, func() -> void: c.visible = false, func() -> void: c.visible = true)
	for f in root.get_children():
		if f is Snowfall:
			await test.call("Schneefall", func() -> void: (f as Node3D).visible = false, func() -> void: (f as Node3D).visible = true)
	a.hud.visible = false


func _look() -> void:
	App.goto_arena()
	await get_tree().create_timer(14.0).timeout
	var cart: Cart = get_tree().current_scene.cart
	cart.input_locked = true
	await _shot("look_a")
	# Nahaufnahmen von Figur und Wagen
	var rig: CameraRig = get_tree().current_scene.rig
	rig.set_process(false)
	var base := cart.global_position - Vector3(0.0, Cart.RIDE_H, 0.0)
	var fwd := cart.get_forward()
	var right := fwd.cross(Vector3.UP)
	var views := {
		"look_cart": [base + right * 2.4 + fwd * 0.2 + Vector3(0, 1.3, 0), base + Vector3(0, 0.6, 0)],
		"look_face": [base - fwd * 2.3 + right * 0.8 + Vector3(0, 1.75, 0), base - fwd * 1.0 + Vector3(0, 1.62, 0)],
	}
	# Eigene Ansichten: DC_VIEWS="name=x,y,z>tx,ty,tz|name2=..." (Weltkoordinaten, Kamera > Ziel)
	var custom := OS.get_environment("DC_VIEWS")
	if custom != "":
		views = {}
		for part in custom.split("|"):
			var kv := part.split("=")
			var ends := kv[1].split(">")
			var a3 := ends[0].split(",")
			var b3 := ends[1].split(",")
			views[kv[0]] = [Vector3(float(a3[0]), float(a3[1]), float(a3[2])), Vector3(float(b3[0]), float(b3[1]), float(b3[2]))]
	cart.rider.set_head_visible(true)
	cart.model.set_flag_visible(true)
	if OS.get_environment("DC_NOHUD") != "":  # Vorschaubilder der Karten
		(get_tree().current_scene.hud as CanvasLayer).visible = false
	for k in views:
		rig.global_transform = Transform3D(Basis.looking_at(views[k][1] - views[k][0], Vector3.UP), views[k][0])
		rig.camera.fov = 38.0 if custom == "" else 62.0
		await _shot(k)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


func _pad_btn(button: int, pressed: bool = true) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)


## Mit DC_NINTENDO=1 wird im Menü der Knopf gedrückt, auf dem bei Nintendo dieser Buchstabe steht.
func _pad_tap(button: int) -> void:
	if Pads.test_nintendo and get_tree().current_scene.name != "Arena":
		button = {JOY_BUTTON_A: JOY_BUTTON_B, JOY_BUTTON_B: JOY_BUTTON_A, JOY_BUTTON_X: JOY_BUTTON_Y, JOY_BUTTON_Y: JOY_BUTTON_X}.get(button, button)
	_pad_btn(button, true)
	await get_tree().create_timer(0.12).timeout
	_pad_btn(button, false)
	await get_tree().create_timer(0.25).timeout


## Name dessen, was gerade markiert ist (mit "unsichtbar", wenn die Markierung wegen der Maus nicht gezeigt wird).
func _focus_name() -> String:
	var f := get_viewport().gui_get_focus_owner()
	if f == null:
		return "KEINER"
	var t := str(f.name)
	if f.has_meta("title"):
		t = (f.get_meta("title") as Label).text
	elif f is ChoiceRow:
		t = "%s = %s" % [(f as ChoiceRow)._title.text, (f as ChoiceRow)._value_label.text]
	elif f is HSlider:
		t = "Regler %.2f" % (f as HSlider).value
	elif f is CartPicker:
		t = "Wagen %d" % (f as CartPicker).kind
	elif f is Button:
		t = (f as Button).text
	return t if f.has_focus(true) else t + " (unsichtbar)"


## Online-Bestenliste (DC_NET=1 mit DC_ONLINE=1|offline und eigenem APPDATA): Name vergeben, Ergebnis hochladen, Liste ansehen.
func _net() -> void:
	await _wait(4.0)
	var menu := get_tree().current_scene
	print("[NET] erster Start, Name Pflicht: ", is_instance_valid(menu._name_dialog), " | Vorschlag: '", menu._name_dialog._edit.text, "'")
	await _shot("net_name")
	for n: String in ["zzTest", "zzFreund"]:
		if not is_instance_valid(menu._name_dialog):
			break
		menu._name_dialog._edit.text = n
		menu._name_dialog._confirm()
		await _wait(3.0)
		print("[NET] Name ", n, " -> ", menu._name_dialog._hint.text if is_instance_valid(menu._name_dialog) else "angenommen: " + Settings.player_name)
	await _shot("net_name2")
	print("[NET] Ergebnis: ", Leaderboard.submit(0, Settings.player_name, 6, 8, 70.0))
	await _wait(4.0)
	print("[NET] ", Online.status_text(), " | online: ", Online.list(0).keys(), " | Platz ", Leaderboard.rank_of(0, Settings.player_name))
	menu._open_leaderboard()
	menu._board.show_map(0)
	await _wait(2.5)
	await _shot("net_liste")
	get_tree().quit(0)


func _pad_stick(axis: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 0
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Menü nur mit simuliertem Xbox-Controller bedienen.
func _pad_menu() -> void:
	await _wait(4.5)
	var menu := get_tree().current_scene
	print("[PAD] Start mit Maus: ", _focus_name())
	await _shot("pad_0_maus")
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] erster Druck zeigt nur die Auswahl: ", _focus_name())
	await _shot("pad_1_spielen")
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.8)
	print("[PAD] A auf Spielen -> Kartenauswahl offen: ", is_instance_valid(menu._maps), " | Karte ", menu._maps._cards.find(get_viewport().gui_get_focus_owner()))
	await _shot("maps_a")
	await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	print("[PAD] rechts -> Karte ", menu._maps._cards.find(get_viewport().gui_get_focus_owner()))
	await _shot("maps_b")
	await _pad_tap(JOY_BUTTON_B)
	await _wait(0.4)
	print("[PAD] B -> Kartenauswahl zu: ", not is_instance_valid(menu._maps), " | ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	print("[PAD] 2x rechts -> ", _focus_name(), " im Bild: ", menu._cart_model is Wheelbarrow)
	await _shot("pad_2_wagen")
	await _pad_tap(JOY_BUTTON_DPAD_LEFT)
	await _pad_tap(JOY_BUTTON_A)
	print("[PAD] links, A -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.6)
	print("[PAD] A auf Bestenliste -> offen: ", is_instance_valid(menu._board), " | Karte ", menu._board._map, " | ", _focus_name())
	await _shot("board_a")
	await _pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	print("[PAD] RB -> Karte ", menu._board._map)
	await _pad_tap(JOY_BUTTON_DPAD_LEFT)
	print("[PAD] links -> Karte ", menu._board._map)
	await _shot("board_b")
	await _pad_tap(JOY_BUTTON_B)
	await _wait(0.4)
	print("[PAD] B -> Bestenliste zu: ", not is_instance_valid(menu._board), " | ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.6)
	print("[PAD] A auf Einstellungen -> offen: ", is_instance_valid(menu._settings_overlay), " | ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] Einstellungen: unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_B)
	await _wait(0.4)
	print("[PAD] B -> Einstellungen zu: ", not is_instance_valid(menu._settings_overlay), " | ", _focus_name())
	# linker Stick: einmal antippen = ein Schritt, halten = läuft weiter
	_pad_stick(JOY_AXIS_LEFT_Y, 0.4)
	_pad_stick(JOY_AXIS_LEFT_Y, 0.8)
	_pad_stick(JOY_AXIS_LEFT_Y, 1.0)
	await _wait(0.15)
	_pad_stick(JOY_AXIS_LEFT_Y, 0.0)
	await _wait(0.2)
	print("[PAD] Stick kurz unten (ein Schritt) -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] unten -> ", _focus_name())
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	var col := Settings.color_index
	await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	print("[PAD] unten, rechts -> Farbe ", col, " > ", Settings.color_index)
	await _shot("pad_3_farbe")
	_pad_stick(JOY_AXIS_LEFT_X, 1.0)
	await _wait(0.75)
	_pad_stick(JOY_AXIS_LEFT_X, 0.0)
	print("[PAD] Stick 0,75 s rechts gehalten -> Farbe ", Settings.color_index)
	await _wait(0.3)
	await _pad_tap(JOY_BUTTON_DPAD_UP)
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.6)
	print("[PAD] A auf Name -> Dialog offen: ", is_instance_valid(menu._name_dialog), " | ", _focus_name())
	await _shot("pad_4_name")
	await _pad_tap(JOY_BUTTON_X)
	await _pad_tap(JOY_BUTTON_A)
	print("[PAD] X, A -> Text: ", menu._name_dialog._edit.text)
	await _pad_tap(JOY_BUTTON_B)
	await _wait(0.4)
	print("[PAD] B -> Dialog zu: ", not is_instance_valid(menu._name_dialog), " | ", _focus_name())
	# im Kreis: von der Farbe weiter nach unten landet man wieder bei SPIELEN
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	await _pad_tap(JOY_BUTTON_DPAD_DOWN)
	print("[PAD] 2x unten (im Kreis) -> ", _focus_name())
	# Maus dazwischen: Markierung verschwindet, mit dem Controller kommt sie zurück
	var mm := InputEventMouseMotion.new()
	mm.position = Vector2(1500.0, 300.0)
	mm.global_position = mm.position
	mm.relative = Vector2(30.0, 0.0)
	Input.parse_input_event(mm)
	await _wait(0.2)
	print("[PAD] Maus bewegt -> ", _focus_name(), " | Zeiger sichtbar: ", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	await _pad_tap(JOY_BUTTON_A)
	print("[PAD] A -> ", _focus_name(), " | Kartenauswahl noch zu: ", not is_instance_valid(menu._maps), " | Zeiger versteckt: ", Input.mouse_mode == Input.MOUSE_MODE_HIDDEN)
	# Karte 2 starten
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.8)
	await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await _pad_tap(JOY_BUTTON_A)
	await _arena_ready()
	print("[PAD] Runde gestartet auf: ", Maps.map_name(), " mit ", Carts.LIST[(get_tree().current_scene.cart as Cart).kind]["name"])
	get_tree().quit(0)


## Menü mit der Maus: Es darf immer nur der Knopf unter dem Zeiger markiert sein (DC_MOUSE=1).
func _mouse_menu() -> void:
	await _wait(4.5)
	var menu := get_tree().current_scene
	print("[MAUS] Start: ", _focus_name())
	for b: Control in [menu._board_button, menu._settings_button, menu._first_button, menu._cart_pick]:
		await _mouse_to(b.get_global_rect().get_center())
		print("[MAUS] ueber -> ", _focus_name())
	await _mouse_to(menu._board_button.get_global_rect().get_center())
	await _shot("maus_1_bestenliste")
	await _mouse_to(Vector2(1500.0, 300.0))
	print("[MAUS] daneben -> ", _focus_name())
	await _shot("maus_2_daneben")
	await _mouse_to(menu._settings_button.get_global_rect().get_center())
	await _mouse_click()
	await _wait(0.6)
	var scr: SettingsScreen = menu._settings_overlay
	print("[MAUS] Klick -> Einstellungen offen: ", is_instance_valid(scr))
	await _mouse_to(scr._tabs[1].get_global_rect().get_center())
	await _mouse_click()
	print("[MAUS] Reiter ", scr._names[scr._tab], " | ", _focus_name())
	var row: ChoiceRow = scr._fps_row
	await _mouse_to(row.get_global_rect().get_center())
	await _mouse_click()
	await _wait(0.5)
	print("[MAUS] Klick auf ", _focus_name(), " | Anzeige: ", App._fps.visible, " ", App._fps.text)
	await _shot("maus_3_fps")
	await _mouse_to(row._arrows[0].get_global_rect().get_center())
	await _mouse_click()
	print("[MAUS] Klick auf Pfeil links -> ", _focus_name(), " | Anzeige: ", App._fps.visible)
	await _mouse_to(scr._tabs[2].get_global_rect().get_center())
	await _mouse_click()
	var sl: HSlider = scr._lists[2][0]
	var r := sl.get_global_rect()
	await _mouse_to(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.5))
	await _mouse_click()
	print("[MAUS] Gesamtlautstaerke auf ", Settings.vol_master, " -> Master %.1f dB" % AudioServer.get_bus_volume_db(0))
	sl.value = 0.0
	print("[MAUS] Gesamtlautstaerke 0 -> stumm: ", AudioServer.is_bus_mute(0))
	sl.value = 1.0
	print("[MAUS] Gesamtlautstaerke 1 -> stumm: ", AudioServer.is_bus_mute(0), " %.1f dB" % AudioServer.get_bus_volume_db(0))
	get_tree().quit(0)


func _mouse_to(canvas_pos: Vector2) -> void:
	var p := get_viewport().get_screen_transform() * canvas_pos
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	mm.relative = Vector2(20.0, 5.0)
	Input.parse_input_event(mm)
	_mouse_at = p
	await _wait(0.25)


var _mouse_at := Vector2.ZERO


func _mouse_click() -> void:
	for down: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = down
		mb.position = _mouse_at
		mb.global_position = _mouse_at
		Input.parse_input_event(mb)
		await _wait(0.1)
	await _wait(0.15)


## Alle sieben Bomben auf dem Hof aufstellen und einzeln fotografieren (DC_BOMBS=1).
func _bomb_sheet() -> void:
	App.goto_arena()
	await _arena_ready()
	var arena := get_tree().current_scene
	var cart: Cart = arena.cart
	cart.input_locked = true
	arena.game.set_physics_process(false)
	arena.hud.visible = false
	var rig: CameraRig = arena.rig
	rig.set_process(false)
	for k in Bomb.COUNT:
		var b := Bomb.new()
		arena.add_child(b)
		b.setup(k % 8 + 1, k, 60.0)
		b.left = 47.3 - k * 6.0
		b.position = Vector3(-6.0 + float(k) * 2.0, 0.0, 12.0)
		b.rotation.y = 0.35
	await get_tree().create_timer(2.0).timeout
	rig.global_transform = Transform3D(Basis.looking_at(Vector3(0, -0.32, -1.0), Vector3.UP), Vector3(0, 2.6, 18.6))
	rig.camera.fov = 60.0
	await _shot("bombs_all")
	for k in Bomb.COUNT:
		var x := -6.0 + float(k) * 2.0
		var from := Vector3(x + 0.35, 0.85, 13.35)
		rig.global_transform = Transform3D(Basis.looking_at(Vector3(x, 0.22, 12.0) - from, Vector3.UP), from)
		rig.camera.fov = 40.0
		await _frames(20)
		await _shot("bomb_%d" % k)
	get_tree().quit(0)


## Wartet, bis die Arena aufgebaut ist und die Runde läuft bzw. der Countdown gestartet hat.
func _arena_ready(running: bool = false) -> void:
	var guard := 0
	while guard < 6000:
		var a := get_tree().current_scene
		if a != null and "game" in a and a.game != null and a.hud != null:
			if not running or a.game.state == DeliveryGame.State.RUNNING:
				return
		await get_tree().process_frame
		guard += 1


## Der Autopilot spielt die Runde des Spielers. DC_PLAY=Sekunden, DC_EVERY=Bildabstand,
## DC_FUSE=feste Zündzeit. Endet nach einer Explosion mit dem Ergebnisbild.
func _play() -> void:
	App.goto_arena()
	await _arena_ready(true)
	var arena := get_tree().current_scene
	var game: DeliveryGame = arena.game
	var cart: Cart = arena.cart
	var bot := BotDriver.new()
	arena.add_child(bot)
	bot.setup(cart, game, Maps.nav())
	if OS.get_environment("DC_SKILL") != "":
		bot.skill = float(OS.get_environment("DC_SKILL"))
	var total := float(OS.get_environment("DC_PLAY"))
	var every := float(OS.get_environment("DC_EVERY")) if OS.get_environment("DC_EVERY") != "" else 8.0
	game.bomb_delivered.connect(func(st: Station, pts: int, close: bool, ok: bool) -> void:
		print("[PLAY] %.1fs geliefert Station %d +%d knapp=%s reihenfolge=%s gesamt=%d" % [game.run_time, st.number, pts, close, ok, game.delivered]))
	game.bomb_picked.connect(func(b: Bomb) -> void: print("[PLAY] %.1fs geladen %s -> %d, Rest %.1f" % [game.run_time, Bomb.kind_name(b.kind), b.number, b.left]))
	game.timers_frozen.connect(func(_s: float) -> void: print("[PLAY] %.1fs Kuehlspray" % game.run_time))
	if OS.get_environment("DC_DELIVERSHOT") != "":
		game.bomb_delivered.connect(func(_st, _p, _c, _o) -> void:
			for i in 5:
				await get_tree().create_timer(0.16).timeout
				await _shot("deliver_%d_%d" % [game.delivered, i]), CONNECT_ONE_SHOT)
	if OS.get_environment("DC_INTRO") in ["ganz", "tab", "pad"]:  # Einführung bis zum Ende oder überspringen: Beginnt danach die richtige Runde?
		var coach: Coach = arena.find_children("*", "Coach", true, false)[0]
		var was := -1
		var t0 := 0.0
		while is_instance_valid(coach) and t0 < 150.0:
			if coach.step != was:
				was = coach.step
				print("[INTRO] %.1fs Schritt %d" % [t0, was])
			if t0 > 4.0 and OS.get_environment("DC_INTRO") != "ganz":
				if OS.get_environment("DC_INTRO") == "pad":
					await _pad_tap(JOY_BUTTON_BACK)
				else:
					for down: bool in [true, false]:
						var ev := InputEventKey.new()
						ev.physical_keycode = KEY_TAB
						ev.keycode = KEY_TAB
						ev.pressed = down
						Input.parse_input_event(ev)
						await get_tree().process_frame
						await get_tree().process_frame
				t0 += 1.0
			t0 += get_process_delta_time()
			await get_tree().process_frame
		print("[INTRO] %.1fs vorbei=%s" % [t0, not is_instance_valid(coach)])
		await get_tree().create_timer(6.0).timeout
		print("[INTRO] Runde: zustand=%d uebung=%s halt=%s zeit=%.1f geliefert=%d punkte=%d bomben=%s" % [game.state, game.training, game.hold_fuses, game.run_time, game.delivered, game.points, game.bombs.values().map(func(b: Bomb) -> String: return "%.0f" % b.left)])
		get_tree().quit(0)
		return
	if OS.get_environment("DC_SIM") != "":
		# Schwierigkeit messen: ohne Bilder bis zur Explosion durchspielen (schnell mit --headless --fixed-fps 60)
		var last := cart.global_position
		var check := 4.0
		while game.state == DeliveryGame.State.RUNNING and game.run_time < total:
			await get_tree().process_frame
			if game.run_time > check:
				check += 4.0
				if cart.global_position.distance_to(last) < 2.5:
					var tg := game.auto_target()
					print("[SIM] haengt bei %s yaw=%.1f ziel=%s boden=%d" % [cart.global_position.snapped(Vector3.ONE * 0.1), cart.rotation.y, (tg.get("pos", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.1), cart.debug_state()["grounded"]])
				last = cart.global_position
		print("[SIM] karte=%s koennen=%.2f geliefert=%d punkte=%d zeit=%.0fs letzte zuendzeit=%.0fs" % [Maps.map_name(), bot.skill, game.delivered, game.points, game.run_time, game.fuse_for(game.delivered)])
		get_tree().quit(0)
		return
	if OS.get_environment("DC_CAM") != "":
		arena.rig.set_mode(CameraRig.Mode.FIRST)
	if OS.get_environment("DC_COOL") != "":
		# Kühlspray direkt vor den Wagen stellen, ansehen, einsammeln, Wirkung ansehen
		bot.process_mode = Node.PROCESS_MODE_DISABLED
		cart.set_physics_process(false)
		var at: Vector3 = cart.global_position + cart.get_forward() * 4.5 + Vector3(0, -Cart.RIDE_H, 0)
		game.cooler.show_at(at)
		await get_tree().create_timer(1.5).timeout
		await _shot("cool_0")
		cart.set_physics_process(true)
		bot.process_mode = Node.PROCESS_MODE_INHERIT
		game.cooler.show_at(cart.global_position)
		for i in 3:
			await get_tree().create_timer(0.5).timeout
			await _shot("cool_%d" % (i + 1))
	if OS.get_environment("DC_EXTRAS") != "":
		await _extras(arena, cart, game, bot)
		return
	var side: Camera3D = null
	if OS.get_environment("DC_SIDE") != "":  # Kamera schräg neben dem Wagen, um die Bewegungen zu prüfen
		side = Camera3D.new()
		side.fov = 42.0
		side.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		arena.add_child(side)
		arena.hud.visible = false
	var next := every
	var k := 0
	while game.run_time < total and game.state == DeliveryGame.State.RUNNING:
		await get_tree().process_frame
		if side != null:
			var xf := cart.get_global_transform_interpolated()
			var sgn := 1.0 if (k / 3) % 2 == 0 else -1.0
			side.global_position = xf * Vector3(3.3 * sgn, 0.75, [0.4, -2.4, 3.0][k % 3])
			side.look_at(xf * Vector3(0.0, 0.35, 0.35))
			side.make_current()
		_fps_sum += Engine.get_frames_per_second()
		_fps_n += 1
		if game.run_time > next:
			next += every
			await _shot("play_%02d" % k)
			k += 1
	print("[PLAY] nach %.1fs: geliefert=%d punkte=%d zustand=%d mittlere fps=%.0f" % [game.run_time, game.delivered, game.points, game.state, _fps_sum / maxf(_fps_n, 1)])
	if game.state == DeliveryGame.State.RUNNING:
		if OS.get_environment("DC_BLASTME") != "":
			while game.carrying == null:
				await get_tree().process_frame
			await get_tree().create_timer(0.6).timeout
			game.carrying.left = 0.05
		else:
			game.most_urgent().left = 0.05
	var t0 := Time.get_ticks_msec()
	var times: Array[float] = [0.35, 0.62, 0.75, 1.0, 1.4, 2.0, 2.8, 3.6, 4.4]
	for i in times.size():
		while (Time.get_ticks_msec() - t0) / 1000.0 < times[i]:
			await get_tree().process_frame
		await _shot("boom_%d" % i)
	while game.state != DeliveryGame.State.ENDED:
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	await _shot("result")
	print("[PLAY] ergebnis ", game.last_result)
	get_tree().quit(0)


## Extras der Reihe nach vor den Wagen stellen, ansehen, einsammeln und die Wirkung prüfen.
func _extras(arena: Node, cart: Cart, game: DeliveryGame, bot: Node) -> void:
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	cart.set_physics_process(false)
	var ahead := cart.global_position + cart.get_forward() * 4.2 + Vector3(0, -Cart.RIDE_H, 0)
	var right := cart.global_basis.x
	for i in 3:
		game.extras[i].show_at(ahead + right * (i - 1) * 1.6)
	await _wait(1.2)
	await _shot("extra_teller")
	var near := Camera3D.new()
	near.fov = 40.0
	near.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	arena.add_child(near)
	arena.hud.visible = false
	near.global_position = ahead - cart.get_forward() * 4.6 + Vector3(0, 1.5, 0)
	near.look_at(ahead + Vector3(0, 0.55, 0))
	near.make_current()
	await _shot("extra_nah")
	for i in 3:
		game.extras[i].visible = false
	var kiste := Extra.new(Extra.CRATE)
	arena.add_child(kiste)
	kiste.show_at(ahead - right * 1.5)
	OilSlick.spawn(arena, ahead + right * 1.0, 1, 0.3)
	await _wait(1.0)
	await _shot("extra_kiste")
	kiste.queue_free()
	near.queue_free()
	arena.rig.make_current()
	arena.hud.visible = true
	for i in 3:
		game.extras[i].hide_it()
	cart.set_physics_process(true)
	# Magnet: Bombe in 9 m Abstand kommt angeflogen
	var b := game.most_urgent()
	b.global_position = ahead + cart.get_forward() * 5.0
	game.show_extra(Extra.MAGNET, cart.global_position)
	for i in 60:
		await get_tree().process_frame
		if b.carried:
			break
		if i == 14:
			await _shot("extra_magnet")
	print("[EXTRA] Magnet: getragen=%s" % b.carried)
	# Schild
	game.show_extra(Extra.SHIELD, cart.global_position)
	await _wait(1.0)
	await _shot("extra_schild")
	var n := game.delivered
	b.left = 0.05
	await _wait(0.45)
	await _shot("extra_schild_knall")
	await _wait(0.6)
	print("[EXTRA] Schild: zustand=%d bomben=%d getragen=%s schild=%s geliefert=%d/%d" % [game.state, game.live_bombs().size(), game.carrying, game.me.shield, game.delivered, n])
	bot.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(1.0)
	game.show_extra(Extra.TURBO, cart.global_position)
	var top := 0.0
	var t := 0.0
	var shot := false
	while t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		top = maxf(top, cart.forward_speed)
		if t > 1.6 and not shot:
			shot = true
			await _shot("extra_turbo")
	print("[EXTRA] Turbo: Spitze %.1f m/s (normal %.1f)" % [top, cart.max_speed])
	cart.ice(3.0)
	await _wait(1.0)
	await _shot("extra_eis")
	print("[EXTRA] Eis: Tempo %.2f" % cart.linear_velocity.length())
	await _wait(2.25)
	await _shot("extra_eis_weg")
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	cart.throttle = 1.0
	cart.steer = 0.0
	await _wait(1.5)
	cart.oil(1.7)
	var turned := 0.0
	var v0 := cart.linear_velocity.length()
	for i in 100:
		await get_tree().physics_frame
		turned += absf(cart.yaw_rate) / 120.0
	print("[EXTRA] Oel: %.1f m/s -> %.1f m/s, gedreht %d Grad" % [v0, cart.linear_velocity.length(), rad_to_deg(turned)])
	get_tree().quit(0)


## Bildzeiten einer Autopilot-Runde (DC_FT=Sekunden): Verteilung, Ausreißer mit Zeitpunkt und wie gleichmäßig
## der Wagen auf dem Bildschirm vorankommt (Zittern = Streuung des Tempos von Bild zu Bild).
func _frametimes() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	App.goto_arena()
	await _arena_ready()
	var arena := get_tree().current_scene
	var game: DeliveryGame = arena.game
	var cart: Cart = arena.cart
	var bot := BotDriver.new()
	arena.add_child(bot)
	bot.setup(cart, game, Maps.nav())
	var ev: Array[String] = []
	var t0 := Time.get_ticks_usec()
	var now := func() -> float: return float(Time.get_ticks_usec() - t0) / 1e6
	game.bomb_picked.connect(func(b: Bomb) -> void: ev.append("%.2f geladen %s" % [now.call(), Bomb.kind_name(b.kind)]))
	game.bomb_delivered.connect(func(_a, _b, _c, _d) -> void: ev.append("%.2f geliefert" % now.call()))
	game.bomb_exploding.connect(func(_b) -> void: ev.append("%.2f zuendet" % now.call()))
	game.bomb_exploded.connect(func(_b) -> void: ev.append("%.2f explodiert" % now.call()))
	cart.jumped.connect(func() -> void: ev.append("%.2f sprung" % now.call()))
	cart.boosted.connect(func() -> void: ev.append("%.2f boost" % now.call()))
	var total := float(OS.get_environment("DC_FT"))
	var ft: Array[float] = []
	var jit: Array[float] = []
	var last := Time.get_ticks_usec()
	var pp := cart.get_global_transform_interpolated().origin
	var pv := 0.0
	var fired := false
	while float(now.call()) < total + 7.0:
		await get_tree().process_frame
		var n := Time.get_ticks_usec()
		var d := float(n - last) / 1000.0
		last = n
		ft.append(d)
		if d > 14.0:
			ev.append("%.2f     BILD %.1f ms (skripte %.1f, physik %.1f, zeichnen-cpu %.1f, pipelines %d)" % [now.call(), d,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu(),
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)])
		var p := cart.get_global_transform_interpolated().origin
		var v := (p - pp).length() / maxf(get_process_delta_time(), 0.0001)
		if pv > 5.0 and v > 5.0:
			jit.append(absf(v - pv) / pv)
		pp = p
		pv = v
		if not fired and float(now.call()) > total and game.state == DeliveryGame.State.RUNNING:
			fired = true
			game.most_urgent().left = 0.05
	var srt := ft.duplicate()
	srt.sort()
	var sum := 0.0
	for x in ft: sum += x
	var js := 0.0
	for x in jit: js += x
	print("[FT] %s %s Bilder=%d mittel=%.2f p50=%.2f p95=%.2f p99=%.2f p99.9=%.2f max=%.1f zittern=%.2f%%" % [Maps.map_name(), Settings.preset_name(), ft.size(), sum / ft.size(),
		srt[srt.size() / 2], srt[int(srt.size() * 0.95)], srt[int(srt.size() * 0.99)], srt[int(srt.size() * 0.999)], srt[-1], 100.0 * js / maxf(jit.size(), 1)])
	for l in ev:
		print("[FT]   ", l)
	get_tree().quit(0)


## Alle Menüs nacheinander zeigen (DC_LANG=en: auf Englisch) und Texte melden, die noch deutsch sind.
func _tour() -> void:
	await _wait(3.0)
	var m := get_tree().current_scene
	Settings.player_name = "Alex"
	m._update_name()
	await _shot("tour_menu")
	_german(m)
	m._open_maps()
	await _wait(0.6)
	await _shot("tour_karten")
	_german(m)
	m._close(m._maps, m._first_button)
	await _wait(0.2)
	m._open_figure()
	await _wait(1.2)
	await _shot("tour_charakter")
	_german(m)
	m._figure.close()
	await _wait(0.6)
	m._open_leaderboard()
	await _wait(0.6)
	await _shot("tour_liste")
	_german(m)
	m._close(m._board, m._first_button)
	await _wait(0.2)
	m._open_settings()
	var scr: SettingsScreen = m._settings_overlay
	for i in 4:
		scr._show_tab(i)
		await _wait(0.3)
		await _shot("tour_einst_%d" % i)
		_german(m)
	m._close(scr, m._first_button)
	await _wait(0.2)
	m._open_name_dialog(true)
	await _wait(0.4)
	await _shot("tour_name")
	_german(m)


func _german(n: Node) -> void:
	if (n is Label or n is Button or n is Label3D) and n.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED and not n is LineEdit:
		var seen: String = n.atr(n.text)
		var rx := RegEx.create_from_string("[ÄÖÜäöüß„]|\\b(der|die|das|und|ist|nicht|von|zu|mit|BOMBEN|PUNKTE|Bombe)\\b")
		if L.english() and rx.search(seen) != null and seen.length() > 1:
			print("[DEUTSCH] ", seen)
	for c in n.get_children():
		_german(c)


## Mehrspieler über tools/lobby_test.py. DC_LOBBY=host:<anzahl> erstellt eine Runde und startet, sobald alle da sind;
## DC_LOBBY=join tritt bei, DC_WAITINVITE=1 wartet dabei auf eine Einladung. DC_ACTS="12:boom,20:leave" löst zu einer Zeit in der Runde etwas aus. DC_SHOTS=1: Bilder.
func _lobby() -> void:
	var job := OS.get_environment("DC_LOBBY").split(":")
	var pics := OS.get_environment("DC_SHOTS") != ""
	await _wait(1.5)
	Settings.player_name = OS.get_environment("DC_NAME")
	Settings.color_index = 0
	Settings.cart = Net.my_id() % Carts.LIST.size()
	var menu := get_tree().current_scene
	menu.open_lobby()
	await _frames(3)
	if job[0] == "host":
		if pics:
			await _shot("mp_0_start")
		menu._lobby._host.pressed.emit()
		var need := int(job[1])
		if job.size() > 2:  # die Letzten per Einladung holen
			await _wait(4.0)
			if pics:
				await _shot("mp_1_freunde")
			for b: Button in menu._lobby._rows.values():
				b.pressed.emit()
			await _wait(0.5)
			if pics:
				await _shot("mp_1_eingeladen")
		while Net.people().filter(func(p: Dictionary) -> bool: return p["known"]).size() < need:
			await get_tree().process_frame
		await _wait(0.8)
		if pics:
			await _shot("mp_1_lobby")
		print("[MP] Lobby: ", Net.people().map(func(p: Dictionary) -> String: return "%s/%s/%s" % [p["name"], PlayerColors.color_name(p["color"]), Carts.LIST[p["cart"]]["name"]]))
		if OS.get_environment("DC_PADNAV") != "":
			for b: Array in [["runter", JOY_BUTTON_DPAD_DOWN], ["runter", JOY_BUTTON_DPAD_DOWN], ["rechts (Farbe)", JOY_BUTTON_DPAD_RIGHT], ["runter", JOY_BUTTON_DPAD_DOWN], ["rechts", JOY_BUTTON_DPAD_RIGHT],
					["runter", JOY_BUTTON_DPAD_DOWN], ["links", JOY_BUTTON_DPAD_LEFT], ["B", JOY_BUTTON_B]]:
				await _pad_tap(b[1])
				print("[MP] pad %s -> %s" % [b[0], _focus_name()])
			if pics:
				await _shot("mp_1_pad")
		if OS.get_environment("DC_NETMAP") != "":
			Net.pick_map(int(OS.get_environment("DC_NETMAP")))
			await _wait(0.3)
		menu._lobby._start.pressed.emit()
	else:
		while Net.friends().all(func(f: Dictionary) -> bool: return f["lobby"] == 0):
			await _wait(0.1)
		if OS.get_environment("DC_WAITINVITE") != "":
			while Net.invites.is_empty():
				await get_tree().process_frame
			await _wait(0.3)
			print("[MP] eingeladen von ", Net.invites.values())
			if pics:
				await _shot("mp_0_einladung")
		await _wait(0.2 + 0.15 * Net.my_id())
		for f in Net.friends():
			if f["lobby"] != 0:
				Net.join(f["lobby"])
				break
		while not Net.in_lobby():
			await get_tree().process_frame
		await _wait(0.6)
		if pics:
			await _shot("mp_1_gast")
	for r in int(OS.get_environment("DC_ROUNDS")) if OS.get_environment("DC_ROUNDS") != "" else 1:
		while not Net.in_round or not Net.result.is_empty():
			await get_tree().process_frame
		await _lobby_round(r, pics)
		if r + 1 < int(OS.get_environment("DC_ROUNDS")) and Net.is_owner():
			await _wait(1.0)
			get_tree().current_scene.hud._versus._again.pressed.emit()
	await _wait(0.5)
	Net.back_to_lobby()
	App.goto_menu()
	await _wait(2.0)
	print("[MP] zurueck: lobby offen=", is_instance_valid(get_tree().current_scene._lobby), " leute=", Net.people().size())
	if pics:
		await _shot("mp_9_zurueck")
	get_tree().quit(0)


func _lobby_round(r: int, pics: bool) -> void:
	await _arena_ready()
	if pics:
		await _wait(0.6)
		await _shot("mp_%d_warten" % r)
	await _arena_ready(true)
	var arena := get_tree().current_scene
	var game: VersusGame = arena.game
	if pics:
		await _shot("mp_%d_los" % r)
	var bot := BotDriver.new()
	arena.add_child(bot)
	bot.setup(arena.cart, game, Maps.nav())
	bot.skill = float(OS.get_environment("DC_SKILL")) if OS.get_environment("DC_SKILL") != "" else 0.8
	game.hit.connect(func(kind: int, by: String) -> void:
		print("[MP] %.1f GETROFFEN %s von %s, Uhren %s" % [Net.clock(), Extra.TRICK_NAMES[kind], by, game.live_bombs().map(func(b: Bomb) -> int: return int(b.left))])
		if pics:
			await _wait(0.5)
			await _shot("mp_treffer%d" % kind))
	print("[MP] los auf %s, andere=%d, uhr=%.2f" % [Maps.map_name(), arena.others.size(), Net.clock()])
	var acts := Array(OS.get_environment("DC_ACTS").split(",", false))
	var next := 3.0
	var k := 0
	var off := 0.0
	var off_n := 0
	var was_out := false
	var frames := Engine.get_frames_drawn()
	var t_start := Time.get_ticks_msec()
	while Net.result.is_empty() and arena == get_tree().current_scene:
		await get_tree().process_frame
		if arena != get_tree().current_scene:
			break
		for id: int in arena.others:  # Wie weit steht der fremde Wagen neben der gemeldeten Stelle?
			var c: RemoteCart = arena.others[id]
			off += c.global_position.distance_to(c._p + c._v * minf(c._age + 0.04, 0.35))
			off_n += 1
		while not acts.is_empty() and Net.clock() > float(str(acts[0]).split(":")[0]):
			var what := str(acts.pop_front()).split(":")[1]
			print("[MP] %.1f %s" % [Net.clock(), what])
			match what:
				"boom":
					game.most_urgent().left = 0.05
				"oel", "eis", "dieb":
					game.me.trick = ["oel", "eis", "dieb"].find(what)
					if pics:
						await _shot("mp_%s_fach" % what)
					game.use_trick()
					await _wait(0.8)
					if pics:
						await _shot("mp_%s" % what)
				"leave":
					Net.back_to_lobby()
					App.goto_menu()
				"quit":
					get_tree().quit(0)
					return
				"pause":
					arena.hud.toggle_pause()
					if pics:
						await _shot("mp_pause")
					arena.hud.toggle_pause()
		if game.out and not was_out and game.state == DeliveryGame.State.ENDED:
			was_out = true
			print("[MP] %.1f raus, schaue zu: %s" % [Net.clock(), arena.watching])
			await _wait(1.0)
			if pics:
				await _shot("mp_%d_zuschauen" % r)
			arena.watch_next(1)
		if pics and Net.clock() > next:
			next += 4.0
			k += 1
			if k < 14:
				await _shot("mp_%d_spiel%02d" % [r, k])
	print("[MP] bilder/s %.0f" % ((Engine.get_frames_drawn() - frames) * 1000.0 / (Time.get_ticks_msec() - t_start)))
	print("[MP] tabelle: ", Net.ranking().map(func(p: Dictionary) -> String: return "%s:%d/%d/%d" % [p["name"], p["delivered"], p["points"], p["life"]]))
	print("[MP] ERGEBNIS %.1fs %s: %s | abstand %.2f m" % [Net.clock(), Net.result.get("why", "-"), (Net.result.get("rows", []) as Array).map(func(p: Dictionary) -> String:
		return "%s%s:%d/%d/%d/%.0fs" % ["*" if p["won"] else "", p["name"], p["delivered"], p["points"], p["life"], p["time"]]), off / maxi(off_n, 1)])
	var g := 0
	while is_instance_valid(arena) and arena == get_tree().current_scene and arena.hud._result == null and g < 900:
		await get_tree().process_frame
		g += 1
	if pics:
		await _wait(0.8)
		await _shot("mp_%d_ergebnis" % r)


## Echtes Steam (DC_STEAM=1): private Lobby anlegen, Angaben setzen, wieder verlassen. Lädt niemanden ein.
func _steam() -> void:
	await _wait(3.0)
	var menu := get_tree().current_scene
	Net.friends()
	await _wait(1.5)
	print("[STEAM] problem='%s' freunde online=%d" % [Net.link.problem(), Net.friends().size()])
	menu.open_lobby()
	await _wait(1.0)
	menu._lobby._host.pressed.emit()
	var t := Time.get_ticks_msec()
	while not Net.in_lobby() and Time.get_ticks_msec() - t < 16000:
		await get_tree().process_frame
	await _wait(1.5)
	Net.pick_map(3)
	Net.pick_color(1)
	await _wait(1.0)
	print("[STEAM] lobby=%s nach %d ms, ich=%s, karte=%d, version=%s, zeilen=%d" % [Net.in_lobby(), Time.get_ticks_msec() - t, Net.people().map(func(p: Dictionary) -> Array: return [p["known"], p["owner"], p["color"], p["cart"]]), Net.map, Net.link.get_data("dc"), menu._lobby._rows.size()])
	await _shot("steam_lobby")
	menu._lobby._go_back()
	await _wait(1.0)
	print("[STEAM] verlassen, lobby=", Net.in_lobby(), " knopf=", menu._lobby._host.visible)
	Net.join(109775240000000001)  # gibt es nicht
	t = Time.get_ticks_msec()
	while Net.last_trouble == "" and Time.get_ticks_msec() - t < 17000:
		await get_tree().process_frame
	print("[STEAM] falsche Lobby: '%s'" % Net.last_trouble)
	get_tree().quit(0)


func _run() -> void:
	if OS.get_environment("DC_STEAM") != "":
		await _steam()
		return
	if OS.get_environment("DC_LOBBY") != "":
		await _lobby()
		return
	if OS.get_environment("DC_FT") != "":
		await _frametimes()
		return
	if OS.get_environment("DC_PAD") != "":
		await _pad_menu()
		return
	if OS.get_environment("DC_GAIT") != "":
		# Laufzyklus einfrieren: acht Phasen bei einem Tempo (DC_GAIT=Tempo in m/s), Seitenansicht
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ga := get_tree().current_scene
		var gc: Cart = ga.cart
		gc.input_locked = true
		gc.set_physics_process(false)
		var grig: CameraRig = ga.rig
		grig.set_process(false)
		gc.rider.set_head_visible(true)
		var gspd := float(OS.get_environment("DC_GAIT"))
		var gbase := gc.global_position - Vector3(0.0, Cart.RIDE_H, 0.0)
		var gfwd := gc.get_forward()
		var gright := gfwd.cross(Vector3.UP)
		for w in 60:
			gc.rider.update_pose(0.05, gspd, true, 0.0, false)  # Vorlehnung einschwingen lassen
		for i in 8:
			gc.rider.phase = float(i) / 8.0
			for k in 4:
				gc.rider.phase = float(i) / 8.0
				gc.rider.update_pose(0.0001, gspd, true, 0.0, false)
				await get_tree().process_frame
			var from := gbase + gright * 5.2 + Vector3(0.0, 1.0, 0.9)
			grig.global_transform = Transform3D(Basis.looking_at(gbase + Vector3(0.0, 0.9, 0.9) - from, Vector3.UP), from)
			grig.camera.fov = 30.0
			await _shot("gait_%d" % i)
		get_tree().quit(0)
		return
	if OS.get_environment("DC_BOARD") != "":
		# Bestenliste prüfen (speichert nichts): mehrere Namen, Verbesserung, Gleichstand, Groß-/Kleinschreibung
		await get_tree().create_timer(4.0).timeout
		var bk := Settings.map
		Leaderboard._boards[bk] = {}
		print("[LB] Anna 5: ", Leaderboard.submit(bk, "Anna", 5, 7))
		print("[LB] Ben 8: ", Leaderboard.submit(bk, "Ben", 8, 10))
		print("[LB] anna 3 (schlechter): ", Leaderboard.submit(bk, "anna", 3, 4))
		print("[LB] ANNA 9 (besser): ", Leaderboard.submit(bk, "ANNA", 9, 12))
		print("[LB] Cleo 0: ", Leaderboard.submit(bk, "Cleo", 0, 0))
		print("[LB] Ben 8 gleich: ", Leaderboard.submit(bk, "Ben", 8, 10))
		for extra in ["Dora", "Emil", "Fiona", "Gustav", "Hanna"]:
			Leaderboard.submit(bk, extra, 2 + extra.length() % 4, 3 + extra.length())
		for e in Leaderboard.sorted(bk):
			print("[LB] ", e["name"], " ", e["deliveries"], "/", e["points"], " Runden ", e["rounds"])
		var bm := get_tree().current_scene
		bm._open_leaderboard()
		await get_tree().create_timer(0.8).timeout
		await _shot("board_menu")
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ba := get_tree().current_scene
		var bg: DeliveryGame = ba.game
		while bg.state != DeliveryGame.State.RUNNING:
			await get_tree().physics_frame
		bg.me.delivered = 4
		bg.me.points = 5
		bg.most_urgent().left = 0.1
		await get_tree().create_timer(4.0).timeout
		await get_tree().create_timer(4.0).timeout
		await _shot("board_result")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_CARRY") != "":
		# Bombe aufnehmen und Bilder machen: stehend und im Lauf
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var cr := get_tree().current_scene
		var ccart: Cart = cr.cart
		var cgame: DeliveryGame = cr.game
		while cgame.state != DeliveryGame.State.RUNNING:
			await get_tree().physics_frame
		for t in 40:
			var tg := cgame.auto_target()
			if tg.is_empty() or str(tg["kind"]) != "bomb":
				break
			ccart.teleport(Vector3(tg["pos"].x, 0.0, tg["pos"].z), 0.0)
			await _phys(40)
			if cgame.carrying != null:
				break
		print("[CARRY] traegt: ", cgame.carrying != null)
		await get_tree().create_timer(0.8).timeout
		await _shot("carry_a")
		ccart.input_locked = false
		ccart.use_player_input = false
		for i in 150:
			ccart.throttle = 1.0
			await get_tree().physics_frame
		await _shot("carry_b")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_ICE") != "":  # Rutschprobe auf dem Teich im Bergdorf, daneben dieselbe Fahrt auf Schnee
		App.goto_arena()
		await get_tree().create_timer(7.0).timeout
		var ic: Cart = get_tree().current_scene.cart
		ic.use_player_input = false
		for job: Array in [["eis", Vector3(19.0, 0, 16.0), -PI * 0.5], ["schnee", Vector3(-9.0, 0, -7.0), -PI * 0.5]]:
			ic.teleport(job[1] + Vector3(0, Maps.height_at(job[1].x, job[1].z), 0), job[2])
			ic.linear_velocity = Vector3(7.0, 0, 0)
			var p0 := ic.global_position
			var turned := 0.0
			for i in 60 * 5:
				ic.throttle = 1.0 if i < 60 else -1.0 if i > 110 else 0.0
				ic.steer = 1.0 if i > 50 and i < 110 else 0.0
				await get_tree().physics_frame
				await get_tree().physics_frame
				turned += absf(ic.yaw_rate) / 60.0
				if i % 30 == 0:
					print("[EIS] %s t=%.1f weg=%.1f tempo=%.1f quer=%.1f gedreht=%.0f grad glatt=%.2f" % [job[0], i / 60.0, p0.distance_to(ic.global_position), ic.linear_velocity.length(), ic.side_speed, rad_to_deg(turned), ic.slick])
				if job[0] == "eis" and i in [70, 110, 160, 220]:
					await _shot("eis_%d" % i)
		for i in 10:  # aus dem Stand vom Teich herunter, in alle Richtungen
			var at := Vector3(30.0, 0, 17.0) if i < 8 else Vector3(27.0, 0, -20.0)
			ic.teleport(at + Vector3(0, Maps.height_at(at.x, at.z), 0), TAU * i / 8.0 if i < 8 else PI * (0.5 + i - 8))
			ic.throttle = 1.0
			ic.steer = 0.0
			var n := 0
			while n < 120 * 12 and (Maps.grip_at(ic.global_position.x, ic.global_position.z) < 0.6 or n < 60):
				await get_tree().physics_frame
				n += 1
			print("[EIS] Richtung %d: herunter nach %.1f s, %.1f m" % [i, n / 120.0, at.distance_to(ic.global_position)])
		get_tree().quit(0)
		return
	if OS.get_environment("DC_MAPTEST") != "":
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var arm := get_tree().current_scene
		var cm: Cart = arm.cart
		cm.teleport(Vector3(-22.0, 0.0, 8.0), 2.2)
		await get_tree().create_timer(1.2).timeout
		for rot in [false, true]:
			Settings.map_rotate = rot
			await get_tree().create_timer(0.5).timeout
			print("[MAP] rot=", rot, " forward=", cm.get_forward(), " pos=", cm.global_position)
			await _shot("map_%s" % ("dreh" if rot else "norden"))
		get_tree().quit(0)
		return
	if OS.get_environment("DC_PADGAME") != "":
		# Controller im Spiel: Menü-Taste (Start) öffnet/schließt das Pause-Menü, X setzt den Wagen zurück
		App.goto_arena()
		await get_tree().create_timer(9.0).timeout
		var ar := get_tree().current_scene
		var hud: GameHud = ar.hud
		var c: Cart = ar.cart
		await _pad_tap(JOY_BUTTON_START)
		print("[PAD] Start -> Pause offen: ", hud._pause != null)
		await _shot("pause")
		await _pad_tap(JOY_BUTTON_DPAD_UP)
		await _pad_tap(JOY_BUTTON_DPAD_UP)
		await _pad_tap(JOY_BUTTON_A)
		await _wait(0.3)
		print("[PAD] Einstellungen in der Pause: ", is_instance_valid(hud._settings), " | ", _focus_name())
		await _pad_tap(JOY_BUTTON_B)
		await _wait(0.3)
		print("[PAD] B -> zurueck in der Pause: ", hud._pause != null and hud._pause.visible, " | ", _focus_name())
		await _pad_tap(JOY_BUTTON_START)
		print("[PAD] Start nochmal -> Pause zu: ", hud._pause == null)
		Settings.show_fps = true
		await _wait(0.5)
		await _shot("spiel_fps")
		# Wagen umkippen, dann mit X wieder aufstellen
		c.global_transform = Transform3D(c.global_transform.basis.rotated(Vector3.FORWARD, PI * 0.9), c.global_position + Vector3(0.0, 1.0, 0.0))
		c.linear_velocity = Vector3.ZERO
		print("[PAD] Wagen gekippt: Oben-Achse y=%.2f" % c.global_transform.basis.y.y)
		await _pad_tap(JOY_BUTTON_X)
		await get_tree().create_timer(0.4).timeout
		print("[PAD] X -> Wagen steht wieder: ", c.global_transform.basis.y.y > 0.8, " (y=%.2f)" % c.global_transform.basis.y.y)
		get_tree().quit(0)
		return
	if OS.get_environment("DC_BOMBS") != "":
		await _bomb_sheet()
		return
	if OS.get_environment("DC_FILM") != "":
		await _film()
		return
	if OS.get_environment("DC_PLAY") != "":
		await _play()
		return
	if OS.get_environment("DC_NET") != "":
		await _net()
		return
	if OS.get_environment("DC_MOUSE") != "":
		await _mouse_menu()
		return
	if OS.get_environment("DC_SETTINGS") != "":
		await get_tree().create_timer(4.0).timeout
		var sm := get_tree().current_scene
		sm._open_settings()
		await get_tree().create_timer(0.8).timeout
		var scr: SettingsScreen = sm._settings_overlay
		if OS.get_environment("DC_SETTINGS") != "maus":
			await _pad_tap(JOY_BUTTON_DPAD_UP)  # Controller benutzen, damit die Symbole zu sehen sind
		for i in 4:
			scr._show_tab(i)
			await get_tree().create_timer(0.5).timeout
			await _shot("settings_%d" % i)
		# Controller: Wert mit Steuerkreuz ändern, Reiter mit Schulterknopf, B schließt
		scr._show_tab(0)
		await get_tree().create_timer(0.3).timeout
		print("[PAD] Fokus Grafik: ", _focus_name())
		await _pad_tap(JOY_BUTTON_DPAD_DOWN)
		await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
		print("[PAD] nach unten+rechts: ", _focus_name(), " | Voreinstellung: ", Settings.preset_name(), " | ", Settings.gfx)
		await _pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
		print("[PAD] RB -> Reiter ", scr._tab, " Fokus: ", _focus_name())
		await _pad_tap(JOY_BUTTON_B)
		await get_tree().create_timer(0.6).timeout
		print("[PAD] B -> zu (Menue wird neu geladen, weil sich die Grafik geaendert hat): ", not is_instance_valid(scr))
		get_tree().quit(0)
		return
	if OS.get_environment("DC_INV") != "":
		await _inventory()
		get_tree().quit(0)
		return
	if OS.get_environment("DC_WRECK") != "":
		await _wreck_test()
		get_tree().quit(0)
		return
	if OS.get_environment("DC_HATS") != "":  # Kopfbedeckungen, Figur und Kartenwechsel im Menü
		var hm := get_tree().current_scene
		if OS.get_environment("DC_NAME") != "":  # Bilder für die Anleitung ohne echten Namen
			while hm._name_button == null:
				await get_tree().process_frame
			Settings.player_name = OS.get_environment("DC_NAME")
			hm._update_name()
		if OS.get_environment("DC_HATS") == "schnell":  # mitten im Bauen der nächsten Karte weiterklicken
			for step in 2:
				var t2 := Time.get_ticks_msec()
				while hm._thread == null:
					await get_tree().process_frame
					if Time.get_ticks_msec() - t2 > 2000:
						t2 = Time.get_ticks_msec()
						print("[SCHNELL] warte: karte=%d wechsel=%s steht=%.1f fertig=%s kreis=%.2f bilder=%d" % [Maps.current, hm._switching, hm._stay, hm._stages.keys(), hm._orbit, Engine.get_frames_per_second()])
				await get_tree().create_timer(0.25).timeout
				var t1 := Time.get_ticks_msec()
				if step == 0:
					Settings.woman = not Settings.woman
					hm._do("figur", hm._make_rider)
					print("[SCHNELL] Figur gewechselt nach %d ms, Faden noch da: %s" % [Time.get_ticks_msec() - t1, hm._thread != null])
					hm._stay = 99.0
					while hm._stages.has(hm._next_map()):
						await get_tree().process_frame
				else:
					App.goto_arena()
					while not (get_tree().current_scene != null and get_tree().current_scene.get("ready_to_show") == true):
						await get_tree().process_frame
					print("[SCHNELL] in der Runde auf %s nach %d ms" % [Maps.map_name(), Time.get_ticks_msec() - t1])
					await get_tree().create_timer(1.5).timeout
					await _shot("schnell")
			get_tree().quit(0)
			return
		if OS.get_environment("DC_HATS") == "wechsel":
			await _map_changes(hm)
			get_tree().quit(0)
			return
		await get_tree().create_timer(2.0).timeout
		await _shot("hut_0_menu")
		await _pad_tap(JOY_BUTTON_DPAD_UP)
		hm._figure_button.grab_focus()
		await _pad_tap(JOY_BUTTON_A)
		await get_tree().create_timer(1.3).timeout
		await _shot("hut_1_charakter")
		await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
		print("[HUT] Frau: ", Settings.woman)
		await get_tree().create_timer(1.0).timeout
		await _shot("hut_2_frau")
		await _pad_tap(JOY_BUTTON_DPAD_DOWN)
		for i in 4:
			await _pad_tap(JOY_BUTTON_DPAD_RIGHT)
		print("[HUT] Hautfarbe: ", Settings.skin)
		await get_tree().create_timer(0.3).timeout
		await _shot("hut_2b_haut")
		await _pad_tap(JOY_BUTTON_DPAD_DOWN)
		for step: Array in [[JOY_BUTTON_DPAD_DOWN, 4], [JOY_BUTTON_DPAD_LEFT, 2]]:
			for i in int(step[1]):
				await _pad_tap(step[0])
		await get_tree().create_timer(0.5).timeout
		print("[HUT] markiert: ", (hm._figure as CharacterScreen)._at, " ", (hm._figure as CharacterScreen)._name.text)
		await _pad_tap(JOY_BUTTON_A)
		print("[HUT] getragen: ", Hats.LIST[Settings.hat]["name"])
		await _shot("hut_3_gewaehlt")
		await _pad_tap(JOY_BUTTON_A)
		print("[HUT] noch mal A: ", Hats.LIST[Settings.hat]["name"])
		await _pad_tap(JOY_BUTTON_A)
		await _pad_tap(JOY_BUTTON_B)
		await get_tree().create_timer(1.3).timeout
		print("[HUT] zu: ", not is_instance_valid(hm._figure), " Fokus: ", _focus_name())
		await _shot("hut_4_zurueck")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_UPDATE") != "":  # Update der .exe-Fassung über einen eigenen Server (DC_UPDATE_URL)
		var t := 0.0
		print("[UPD] Steam-Erweiterung: ", ClassDB.class_exists("Steam"))
		print("[UPD] Version ", Updater.current(), " ", OS.get_executable_path().get_file())
		while Updater.state != Updater.State.FOUND and t < 18.0:
			await _wait(0.25)
			t += 0.25
		print("[UPD] ", Updater.State.keys()[Updater.state], " ", Updater.version, " ", Updater.megabytes(), " ", Updater._need.map(func(f: Dictionary) -> String: return f["path"]))
		if Updater.state != Updater.State.FOUND:
			await _wait(1.0)
			await _shot("upd_neu")
			get_tree().quit(0)
			return
		await _shot("upd_da")
		Updater.go()
		await _wait(0.1)
		await _shot("upd_laden")
		while Updater.state != Updater.State.FAILED:
			await get_tree().process_frame
		print("[UPD] Fehler: ", Updater.trouble)
		await _shot("upd_fehler")
		get_tree().quit(0)
		return
	if OS.get_environment("DC_HERO") != "":  # Titelbilder ohne Menü
		await _wait(3.0)
		var hero := get_tree().current_scene
		hero._ui.visible = false
		Settings.hat = 0
		hero._make_rider()
		await _wait(2.5)
		for i in 9:
			hero._angle = 0.35 + 0.7 * i
			await _wait(0.4)
			await _shot("hero_%d" % i)
		get_tree().quit(0)
		return
	if OS.get_environment("DC_TOUR") != "":
		await _tour()
		get_tree().quit(0)
		return
	if OS.get_environment("DC_MENU") != "":
		await get_tree().create_timer(5.0).timeout
		await _shot("menu_hoch")
		var m := get_tree().current_scene
		UiNav.focus(m._cart_pick)
		for k in Carts.LIST.size():
			m._cart_pick.step(1)
			m._menu_time = [2.0, 12.0, 30.0, 46.0, 60.0][k]
			await get_tree().create_timer(0.9).timeout
			await _shot("menu_wagen_%d" % m._cart_pick.kind)
		get_tree().quit(0)
		return
	if App.look_only:
		await _look()
		return
	if App.perf_only:
		await _perf()
		return
	await get_tree().create_timer(2.5).timeout
	await _shot("01_menu")
	var menu := get_tree().current_scene
	if menu.has_method("_pick_color"):
		menu._pick_color(3)
		await get_tree().create_timer(0.8).timeout
		await _shot("01b_menu_gruen")
		menu._pick_color(0)
	App.goto_arena()
	await get_tree().create_timer(3.0).timeout
	_arena = get_tree().current_scene
	var guard := 0
	while _arena.get("game") == null and guard < 600:
		await get_tree().process_frame
		guard += 1
	var game: DeliveryGame = _arena.game
	var cart: Cart = _arena.cart
	print("[WH] arena bereit, bomben=", game.bombs.size(), " stations=", game.stations.size())
	await _shot("02_countdown")
	while game.state != DeliveryGame.State.RUNNING:
		await get_tree().physics_frame
	await _shot("03_go")

	cart.use_player_input = false
	await _physics_sheet(cart, game)

	# --- Autopilot: echtes Fahren zum Ziel ---
	var t := 0
	var stuck := 0
	var shots := {600: "04_drive_a", 1500: "05_drive_b"}
	while t < 2400 and game.state == DeliveryGame.State.RUNNING:
		var target := game.auto_target()
		if not target.is_empty():
			_steer_to(cart, target["pos"])
		if cart.linear_velocity.length() < 0.6 and t > 240:
			stuck += 1
			if stuck > 240:
				cart.want_reset = true
				stuck = 0
		else:
			stuck = max(stuck - 2, 0)
		t += 1
		_fps_sum += Engine.get_frames_per_second()
		_fps_n += 1
		if shots.has(t):
			await _shot(shots[t])
		if t % 600 == 0:
			var ds := cart.debug_state()
			print("[WH] t=%ds geliefert=%d punkte=%d speed=%.1f lean=%.1f fps=%.0f" % [
				t / 120, game.delivered, game.points, ds["speed"], ds["lean_deg"], _fps_sum / maxf(_fps_n, 1)])
		await get_tree().physics_frame
	print("[WH] autopilot: geliefert=%d, mittlere FPS=%.1f" % [game.delivered, _fps_sum / maxf(_fps_n, 1)])

	# --- Regel-Test per Teleport: Aufheben, falsche Station, Lieferung, Serie ---
	cart.input_locked = true
	for i in 7:
		if game.state != DeliveryGame.State.RUNNING:
			break
		var tgt := game.auto_target()
		if tgt.is_empty():
			break
		cart.teleport(_ground(tgt["pos"]), 0.0)
		await _phys(60)
		if game.carrying != null:
			var carried_num := game.carrying.number
			if i == 2:
				# falsche Station: eine andere als die richtige anfahren
				for st in game.stations:
					if st.number != carried_num:
						cart.teleport(_ground(st.position), 0.0)
						break
				await _phys(40)
				print("[WH] falsche Station getestet, traegt noch=", game.carrying != null)
			var tgt2 := game.auto_target()
			cart.teleport(_ground(tgt2["pos"]), 0.0)
			await _phys(60)
			if i == 3:
				await _shot("06_delivered")
		print("[WH] test %d: geliefert=%d punkte=%d serie=%d" % [i, game.delivered, game.points, game.streak])

	# --- Ende ---
	if game.state == DeliveryGame.State.RUNNING:
		game.most_urgent().left = 0.3
	await get_tree().create_timer(1.5).timeout
	await _shot("07_boom")
	while game.state != DeliveryGame.State.ENDED:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	await _shot("08_result")
	print("[WH] ende: geliefert=%d punkte=%d beste serie=%d rekord=%s" % [
		game.delivered, game.points, game.best_streak, str(game.new_record)])
	get_tree().quit(0)


## Punkt auf dem Boden der Karte (Goldmine und Bergdorf sind nicht eben).
func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, Maps.height_at(p.x, p.z), p.z)


## Einfache Zielsteuerung für den Autopiloten.
func _steer_to(cart: Cart, target: Vector3) -> void:
	var f := cart.get_forward()
	var fv := Vector2(f.x, f.z).normalized()
	var to := Vector2(target.x - cart.global_position.x, target.z - cart.global_position.z)
	var d := to.length()
	var tv := to.normalized()
	var right := Vector2(-fv.y, fv.x)
	var a := atan2(tv.dot(right), tv.dot(fv))
	cart.steer = clampf(a * 1.8, -1.0, 1.0)
	cart.throttle = 1.0 if absf(a) < 0.7 else 0.35
	if d < 8.0:
		cart.throttle = 0.45
	cart.want_jump = false


## Messwerte der Fahrphysik auf einer freien Gasse: Beschleunigung, Kurve, Bremsen, Sprung, Drehen.
func _physics_sheet(cart: Cart, game: DeliveryGame) -> void:
	# freie Strecke nach Norden, je Karte eine andere
	var start := _ground([Vector3(20, 0, 22), Vector3(20, 0, 22), Vector3(20, 0, 22), Vector3(5.6, 0, 14.4)][Maps.current])
	var goal := _ground(Vector3(0, 0, 34) if Maps.current < Maps.VILLAGE else Vector3(5.6, 0, 14.4))
	for pad in _arena.info["pads"]:
		pad.queue_free()
	# Boost-Test: aus 8 m/s einmal boosten, Spitzentempo messen
	cart.teleport(start, 0.0)
	await _phys(120)
	cart.throttle = 0.6
	await _phys(180)
	var v_before := cart.forward_speed
	cart.boost()
	var v_peak := v_before
	for i in 150:
		await get_tree().physics_frame
		v_peak = maxf(v_peak, cart.forward_speed)
	print("[WH] boost: %.1f -> %.1f m/s (+%.1f)" % [v_before, v_peak, v_peak - v_before])
	cart.teleport(start, 0.0)
	await _phys(120)
	cart.throttle = 1.0
	cart.steer = 0.0
	var top := 0.0
	for i in 600:
		await get_tree().physics_frame
		top = maxf(top, cart.forward_speed)
		if i % 120 == 119:
			print("[WH] gas t=%ds v=%.1f m/s (%.0f km/h) z=%.1f" % [(i + 1) / 120, cart.forward_speed, cart.forward_speed * 3.6, cart.global_position.z])
		if cart.global_position.z < -26.0:
			break
	print("[WH] hoechsttempo=%.1f m/s (%.0f km/h)" % [top, top * 3.6])
	# Kurve mit vollem Einschlag
	cart.steer = 1.0
	var max_lean := 0.0
	var slid := false
	for i in 90:
		await get_tree().physics_frame
		max_lean = maxf(max_lean, absf(cart.lean))
		slid = slid or cart.sliding
	print("[WH] kurve: lean=%.1f grad, rutscht=%s, yaw=%.2f rad/s, seitlich=%.1f m/s" % [rad_to_deg(max_lean), str(slid), cart.yaw_rate, cart.side_speed])
	await _shot("04a_kurve")
	cart.steer = 0.0
	cart.throttle = -1.0
	var brake_ticks := 0
	while cart.forward_speed > 0.8 and brake_ticks < 600:
		await get_tree().physics_frame
		brake_ticks += 1
	print("[WH] bremsen: %.2f s bis Stillstand" % (float(brake_ticks) / 120.0))
	cart.throttle = 0.0
	await _phys(120)
	# Sprung aus dem Stand
	var y0 := cart.global_position.y
	var apex := y0
	cart.want_jump = true
	await _phys(2)
	cart.want_jump = false
	for i in 300:
		await get_tree().physics_frame
		apex = maxf(apex, cart.global_position.y)
	print("[WH] sprung: %.2f m hoch" % (apex - y0))
	await _shot("04b_nach_sprung")
	# Drehen auf der Stelle
	await _phys(60)
	cart.steer = 1.0
	await _phys(30)
	print("[WH] drehen im Stand: %.2f rad/s bei v=%.2f" % [cart.yaw_rate, cart.linear_velocity.length()])
	cart.steer = 0.0
	cart.throttle = 0.0
	cart.teleport(goal, 0.0)
	await _phys(60)
