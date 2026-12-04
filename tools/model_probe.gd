extends SceneTree
## Debugging: builds a fighter's model headless and prints its rig, parts and counts.
##   godot --headless --path . -s res://tools/model_probe.gd -- <animal> [<variant>]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var animal := a[0] if a.size() > 0 else "panda"
	var client: Node = load("res://scripts/client/client.gd").new()
	client.opts = {"model-variant": "%s:%s" % [animal, a[1] if a.size() > 1 else "code"]}
	var m: Node3D = client.build_fighter_model(animal, Color("e8574b"))
	var tris := 0
	var meshes := 0
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		meshes += 1
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			tris += ((idx as PackedInt32Array).size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	print("model %s: %d mesh instances, %d tris, head_top %.3f" % [animal, meshes, tris, float(m.get_meta("head_top"))])
	var rig: Dictionary = m.get_meta("rig")
	for k: String in rig:
		var n := (rig[k] as Array)[0] as Node3D
		print("  rig %s at %s basis %s" % [k, n.position, n.basis.get_euler()])
	for w: Dictionary in m.get_meta("wiggles"):
		print("  wiggle %s at %s" % [(w["node"] as Node3D).name, (w["node"] as Node3D).position])
	print("  fur %d mats; face eyes %d" % [(m.get_meta("fur") as Array).size(), ((m.get_meta("face_rig") as Dictionary).get("eyes", []) as Array).size()])
	var club := m.get_node("Club") as Node3D
	var lo := 0.0
	for n in club.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var t := Transform3D.IDENTITY
		var at: Node = mi
		while at != club:
			t = (at as Node3D).transform * t
			at = at.get_parent()
		lo = minf(lo, (t * mi.get_aabb()).position.z)
	print("  club min z %.3f" % lo)
	m.free()
	client.free()
	quit()
