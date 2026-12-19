extends SceneTree
## Checks the round-2 octopus props and the octopus's travel clips load in Godot with the
## nodes and clips the game looks up, and that each prop stays inside its draw-call budget
## (one surface per mesh, its colours in the vertex colour):
##     godot --headless --path . --script res://art/blender/bosses/octopus_props_check.gd

## path: [nodes, clips, the most surfaces (draw calls) it may have; 0: not checked]
const WANT := {
	"res://assets/bosses/octopus_props/crab.glb": [["body", "eyes", "claw_l", "claw_r", "leg_l0", "leg_r2", "club"],
			["Scuttle", "Carry", "Launched", "Deliver"], 12],
	"res://assets/bosses/octopus_props/grab_wrap.glb": [["coil", "stub"], ["Squeeze"], 2],
	"res://assets/bosses/octopus_props/putter.glb": [["putter", "tip"], ["Putt"], 2],
	"res://assets/bosses/octopus_props/barrel.glb": [["barrel"], [], 1],
	"res://assets/bosses/octopus_props/tee.glb": [["tee", "seat"], [], 1],
	"res://assets/arenas/junk_deck/crate.glb": [["crate", "lashing"], [], 2],
	"res://assets/arenas/junk_deck/sailor.glb": [["body", "head", "arm_l", "arm_r", "leg_l", "leg_r"], ["Cower", "Flee", "Cheer"], 9],
	"res://assets/arenas/junk_deck/gull.glb": [["body", "wing_l", "wing_r"], ["Fly", "Scatter"], 3],
	"res://assets/arenas/junk_deck/lantern.glb": [["pivot"], [], 1],
	"res://assets/bosses/octopus.glb": [["tentacle_0", "tentacle_3", "club", "head_top"],
			["Idle", "Swing", "Regrip", "Defeated", "Sink", "Slither", "Rise"], 0],
}


func _init() -> void:
	var ok := true
	for path: String in WANT:
		var ps := load(path) as PackedScene
		if ps == null:
			print("FAIL load ", path)
			ok = false
			continue
		var inst := ps.instantiate()
		for n: String in WANT[path][0]:
			if inst.find_child(n, true, false) == null:
				print("FAIL ", path, " has no ", n)
				ok = false
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for c: String in WANT[path][1]:
			if ap == null or not ap.has_animation(c):
				print("FAIL ", path, " has no clip ", c)
				ok = false
			else:
				print("  ", path.get_file(), " ", c, " ", snappedf(ap.get_animation(c).length, 0.01), " s")
		var budget: int = WANT[path][2]
		var surfaces := 0
		var tris := 0
		for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			surfaces += mi.mesh.get_surface_count()
			for s in mi.mesh.get_surface_count():
				tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if budget > 0 and (mat == null or not mat.vertex_color_use_as_albedo):
					print("FAIL ", path, " ", mi.name, ": its material does not take the vertex colour")
					ok = false
		print("  ", path.get_file(), ": ", tris, " triangles, ", surfaces, " surfaces (draw calls)",
				"" if budget == 0 else ", budget %d" % budget)
		if budget > 0 and surfaces > budget:
			print("FAIL ", path, " has ", surfaces, " surfaces, over its budget of ", budget)
			ok = false
		inst.free()
	print("PROPS OK" if ok else "PROPS FAILED")
	quit(0 if ok else 1)
