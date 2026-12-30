extends SceneTree
## Baut das Netz der Frau (assets/rider_f/woman.res) aus zwei Vorlagen der Microsoft Rocketbox Library (MIT):
## Körper mit Warnweste von Construction_Female_01 (w.fbx), Kopf und lange Haare von Female_Adult_08 (f8.fbx).
## Dazu eine schmalere Taille, rundere Hüften und Haare, die auf der Weste liegen statt darin zu stecken.
## Aufruf in einem leeren Projekt mit beiden Dateien: godot --headless --path <Projekt> -s frau_bauen.gd
## Maße im Raum der Vorlage: x zur Seite, z nach oben, Blickrichtung -y.


func _init() -> void:
	var skins: Array[Skin] = []
	var meshes: Array[Mesh] = []
	for f: String in ["w", "f8"]:
		var n := (load("res://%s.fbx" % f) as PackedScene).instantiate()
		var m: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		skins.append(m.skin)
		meshes.append(m.mesh)
	# Beide haben dasselbe Skelett, aber eine andere Reihenfolge der Knochen
	var at := {}
	for i in skins[0].get_bind_count():
		at[skins[0].get_bind_name(i)] = i
	var out := ArrayMesh.new()
	var body := meshes[0].surface_get_arrays(0)
	_reshape(body)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body)
	for s: int in [1, 2]:
		var arr := meshes[1].surface_get_arrays(s)
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		for k in bo.size():
			bo[k] = at[skins[1].get_bind_name(bo[k])]
		arr[Mesh.ARRAY_BONES] = bo
		_lift_hair(arr, body, s == 2)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	print("gespeichert: ", ResourceSaver.save(out, "res://woman.res", ResourceSaver.FLAG_COMPRESS))
	quit()


static func bell(v: float, mid: float, wide: float) -> float:
	return exp(-pow((v - mid) / wide, 2.0))


static func shape(p: Vector3) -> Vector3:
	var q := p
	var torso := 1.0 - smoothstep(0.20, 0.27, absf(p.x))  # die Arme bleiben, wie sie sind
	var waist := bell(p.z, 1.115, 0.085) * torso
	var hip := bell(p.z, 0.945, 0.075) * torso
	q.x *= 1.0 - 0.20 * waist + 0.075 * hip
	q.y = 0.005 + (q.y - 0.005) * (1.0 - 0.15 * waist + (0.10 if p.y > 0.0 else 0.02) * hip)
	q.y -= 0.024 * bell(p.z, 1.265, 0.062) * bell(absf(p.x), 0.078, 0.062) * smoothstep(0.02, -0.05, p.y)
	# Hosenbeine etwas schmaler um die Beinachse
	var leg := smoothstep(0.86, 0.70, p.z) * smoothstep(0.08, 0.20, p.z) * torso
	if leg > 0.0:
		var axis := lerpf(0.118, 0.088, clampf(p.z / 0.92, 0.0, 1.0)) * signf(p.x)
		q.x = axis + (q.x - axis) * (1.0 - 0.13 * leg)
		q.y *= 1.0 - 0.09 * leg
	return q


func _reshape(arr: Array) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	const H := 0.002
	for i in v.size():
		var p := v[i]
		var q := shape(p)
		var j := Basis((shape(p + Vector3(H, 0, 0)) - q) / H, (shape(p + Vector3(0, H, 0)) - q) / H, (shape(p + Vector3(0, 0, H)) - q) / H)
		v[i] = q
		n[i] = (j.inverse().transposed() * n[i]).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n


## Alles unter dem Kinn, das im Kragen oder in der Weste steckt, waagrecht nach außen vor den Stoff schieben.
func _lift_hair(arr: Array, body: Array, strands: bool) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bv: PackedVector3Array = body[Mesh.ARRAY_VERTEX]
	var bi: PackedInt32Array = body[Mesh.ARRAY_INDEX]
	var moved := 0
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in v.size():
		var p := v[i]
		if strands and not (p.y < -0.02 and p.z > 1.55 and p.z < 1.625 and absf(p.x) < 0.06):  # Strähnen wie eine runde Fläche beleuchten (Wimpern nicht)
			nn[i] = (p - Vector3(0.0, 0.045, minf(p.z - 0.01, 1.62))).normalized()
		if p.z > 1.47 or (not strands and not _is_hair(uv[i])):
			continue
		var axis := Vector3(0.0, 0.05, p.z)
		var d := p - axis
		var r := d.length()
		d /= maxf(r, 0.001)
		var far := 0.0
		for t in range(0, bi.size(), 3):
			var a := bv[bi[t]]
			if absf(a.z - p.z) > 0.09 or absf(a.x) > 0.24:
				continue
			var hit: Variant = Geometry3D.ray_intersects_triangle(axis, d, a, bv[bi[t + 1]], bv[bi[t + 2]])
			if hit != null:
				far = maxf(far, (hit as Vector3).distance_to(axis))
		var goal := far + (0.018 if strands else 0.012)
		if far > 0.0 and r < goal and goal - r < 0.09:
			v[i] = axis + d * goal
			moved += 1
	print("Haarpunkte nach außen: ", moved)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn


## Haar oder Haut? Entscheidet das Farbbild des Kopfs.
var _img: Image


func _is_hair(uv: Vector2) -> bool:
	if _img == null:
		_img = Image.load_from_file("res://head_c.jpg")
	var c := _img.get_pixelv(Vector2i((uv * Vector2(_img.get_size())).clamp(Vector2.ZERO, Vector2(_img.get_size()) - Vector2.ONE)))
	return c.get_luminance() < 0.36
