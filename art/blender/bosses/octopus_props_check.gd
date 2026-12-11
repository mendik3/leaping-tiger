extends SceneTree
## Checks the round-2 octopus props and the octopus's travel clips load in Godot with the
## nodes and clips the game looks up:
##     godot --headless --path . --script res://art/blender/bosses/octopus_props_check.gd

const WANT := {
	"res://assets/bosses/octopus_props/crab.glb": [["body", "eyes", "claw_l", "claw_r", "leg_l0", "leg_r2", "club"],
			["Scuttle", "Carry", "Launched", "Deliver"]],
	"res://assets/bosses/octopus_props/barrel.glb": [["barrel"], []],
	"res://assets/bosses/octopus_props/tee.glb": [["tee", "seat"], []],
	"res://assets/arenas/junk_deck/crate.glb": [["crate", "lashing"], []],
	"res://assets/arenas/junk_deck/sailor.glb": [["body", "head", "arm_l", "arm_r", "leg_l", "leg_r"], ["Cower", "Flee", "Cheer"]],
	"res://assets/arenas/junk_deck/gull.glb": [["body", "wing_l", "wing_r"], ["Fly", "Scatter"]],
	"res://assets/arenas/junk_deck/lantern.glb": [["pivot"], []],
	"res://assets/bosses/octopus.glb": [["tentacle_0", "tentacle_3", "club", "head_top"],
			["Idle", "Swing", "Regrip", "Defeated", "Sink", "Slither", "Rise"]],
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
		inst.free()
	print("PROPS OK" if ok else "PROPS FAILED")
	quit(0 if ok else 1)
