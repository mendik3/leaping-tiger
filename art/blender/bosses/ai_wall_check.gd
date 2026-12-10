extends SceneTree
## Checks assets/bosses/ai_wall.glb against the contract the game relies on, as Godot
## loads it (run after an import):
##   godot --headless --path . --script res://art/blender/bosses/ai_wall_check.gd
## Prints every named node and FAIL lines; exits 1 on a failure.

const PATH := "res://assets/bosses/ai_wall.glb"
var _fails := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL ", msg)


func _run() -> void:
	var ps := load(PATH) as PackedScene
	if ps == null:
		_fail("does not load")
		quit(1)
		return
	var root := ps.instantiate() as Node3D
	get_root().add_child(root)
	if root.name != "AiWall" and root.get_node_or_null("AiWall") == null:
		_fail("no AiWall root (got %s)" % root.name)
	var wall: Node3D = root if root.name == "AiWall" else root.get_node("AiWall")
	var screens := 0
	while wall.get_node_or_null("Screen_%02d" % screens) != null:
		var s := wall.get_node("Screen_%02d" % screens) as MeshInstance3D
		var face := s.get_node_or_null("Face") as MeshInstance3D
		var muzzle := wall.get_node_or_null("Muzzle_%02d" % screens) as Node3D
		if s == null or face == null or muzzle == null:
			_fail("Screen_%02d: mesh %s, Face %s, Muzzle %s" % [screens, s != null, face != null, muzzle != null])
		else:
			var arrays := face.mesh.surface_get_arrays(0)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var top_left := Vector2(INF, INF)
			for i in verts.size():
				# The vertex at local top-left (-x, +y) should have UV (0, 0).
				if verts[i].x < 0 and verts[i].y > 0:
					top_left = uv[i]
			var normal := face.global_transform.basis.z.normalized()
			var to_centre := (Vector3(0, 0, 19.5) - face.global_position).normalized()
			if top_left != Vector2.ZERO:
				_fail("Screen_%02d Face: top-left UV %s" % [screens, top_left])
			if normal.dot(to_centre) < 0.8:
				_fail("Screen_%02d Face: local +Z %s does not face the arena" % [screens, normal])
			var size := face.mesh.get_aabb().size
			print("Screen_%02d  face %.2f x %.2f  at %s  muzzle %s" % [screens, size.x, size.y,
				face.global_position.snapped(Vector3.ONE * 0.01), muzzle.global_position.snapped(Vector3.ONE * 0.01)])
		screens += 1
	print("screens: %d" % screens)
	for part in ["Part_fan_l", "Part_fan_r", "Part_antenna", "Part_screen_l", "Part_screen_r"]:
		var p := wall.get_node_or_null(part)
		if p == null or p.get_node_or_null("Intact") == null or p.get_node_or_null("Broken") == null:
			_fail("%s: missing, or no Intact/Broken" % part)
		elif part.begins_with("Part_fan") and p.get_node_or_null("Intact/Blades") == null:
			_fail("%s: no Intact/Blades" % part)
		else:
			print("%s at %s" % [part, (p as Node3D).global_position.snapped(Vector3.ONE * 0.01)])
	for i in 4:
		var s := wall.get_node_or_null("Socket_%d" % i) as Node3D
		if s == null:
			_fail("Socket_%d missing" % i)
		else:
			print("Socket_%d at %s" % [i, s.global_position.snapped(Vector3.ONE * 0.01)])
	var box := AABB()
	var first := true
	var tris := 0
	var surfaces := 0
	for n in wall.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for k in mi.mesh.get_surface_count():
			surfaces += 1
			var idx: PackedInt32Array = mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
	print("bounds %s  tris (all, intact + broken) %d  surfaces %d" % [box, tris, surfaces])
	print("ALL CHECKS PASSED" if _fails == 0 else "%d FAILURES" % _fails)
	quit(0 if _fails == 0 else 1)
