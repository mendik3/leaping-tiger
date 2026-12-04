extends SceneTree
## Debugging: builds every Fighter's code model and its Blender model headless and
## compares what the animation and effects look up (rig pivots, wiggles, face
## eyes, mouth and extras, head_top, the Club's length) and what they cost
## (triangles, mesh instances, surfaces = draw calls before shadows; only what is
## shown at rest, so the face's hidden expression shapes don't count).
##   godot --headless --path . -s res://tools/roster_probe.gd [-- <animal>,...]
## Prints one block per animal and a MISMATCH line for anything the Blender model lacks.

var _client: Node


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var animals: Array = Rules.ANIMALS.keys()
	if a.size() > 0:
		animals = Array(a[0].split(","))
	_client = load("res://scripts/client/client.gd").new()
	var tot := {"code": [0, 0], "blender": [0, 0]}
	var bad := 0
	for animal: String in animals:
		var c := _probe(animal, "code")
		var b := _probe(animal, "blender")
		var reach := float(Rules.archetype(Rules.archetype_of(animal))["reach"]) * Rules.trait_mod(animal, "reach")
		print("%-9s code: %6d tris %3d meshes %3d surfaces | blender(%s): %6d tris %3d meshes %3d surfaces | club %.3f/%.3f reach %.3f | head_top %.2f/%.2f" % [
			animal, c["tris"], c["meshes"], c["surfaces"], b["variant"], b["tris"], b["meshes"], b["surfaces"],
			c["club"], b["club"], reach, c["head_top"], b["head_top"]])
		tot["code"][0] += c["tris"]
		tot["code"][1] += c["surfaces"]
		tot["blender"][0] += b["tris"]
		tot["blender"][1] += b["surfaces"]
		for k: String in ["rig", "wiggles", "extras"]:
			for n: String in c[k]:
				if not (b[k] as Array).has(n):
					print("  MISMATCH %s: blender has no %s %s" % [animal, k, n])
					bad += 1
		for k: String in ["eyes", "mouth"]:
			if c[k] != b[k]:
				print("  NOTE %s: %s code %s, blender %s" % [animal, k, c[k], b[k]])
		if absf(float(b["club"]) + reach) > 0.03:
			print("  MISMATCH %s: club tip at %.3f, reach %.3f" % [animal, b["club"], reach])
			bad += 1
		print("  blender extras: rig %s wiggles %s extras %s" % [b["rig"], b["wiggles"], b["extras"]])
	print("TOTAL code %d tris %d surfaces; blender %d tris %d surfaces (%d animals); %d mismatches" % [
		tot["code"][0], tot["code"][1], tot["blender"][0], tot["blender"][1], animals.size(), bad])
	_client.free()
	quit()


## Shown at rest: it and every parent up to the view visible (hidden face shapes,
## gloves and canopies don't draw).
func _shown(n: Node, top: Node) -> bool:
	var at := n
	while at != null and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


func _probe(animal: String, variant: String) -> Dictionary:
	_client.set("opts", {"model-variant": "%s:%s" % [animal, variant]})
	var m: Node3D = _client.call("build_fighter_model", animal, Color("e8574b"))
	var out := {"variant": FighterGlb.variant_for(_client.get("opts"), animal), "tris": 0, "meshes": 0, "surfaces": 0}
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not _shown(mi, m):
			continue
		out["meshes"] += 1
		out["surfaces"] += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			out["tris"] += ((idx as PackedInt32Array).size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	out["head_top"] = float(m.get_meta("head_top"))
	out["rig"] = (m.get_meta("rig") as Dictionary).keys()
	var w: Array = []
	for d: Dictionary in m.get_meta("wiggles"):
		w.append(String((d["node"] as Node3D).name))
	out["wiggles"] = w
	var fr: Dictionary = m.get_meta("face_rig", {})
	out["eyes"] = (fr.get("eyes", []) as Array).size()
	out["mouth"] = fr.has("mouth")
	out["extras"] = (fr.get("extras", {}) as Dictionary).keys()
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
	out["club"] = lo
	m.free()
	return out
