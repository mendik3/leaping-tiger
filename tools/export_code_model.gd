extends SceneTree
## Art pipeline helper: exports a Fighter's code model (client.gd build_fighter_model)
## as a .glb with its rig pivots named, plus a .json of its pivots and metas, so the
## Blender accessory builds (art/blender/parts/) can fit parts to the body the game
## shows today and render them on it. Never used by the game.
##   godot --headless --path . -s res://tools/export_code_model.gd -- <out dir> <animal> [<animal> ...]

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://code_models"
	DirAccess.make_dir_recursive_absolute(out)
	var client: Node = (load("res://scripts/client/client.gd") as GDScript).new()
	for i in range(1, a.size()):
		_export(client, a[i], out)
	client.free()
	quit()


func _export(client: Node, animal: String, out: String) -> void:
	client.opts = {"model-variant": "%s:code" % animal}
	var m: Node3D = client.build_fighter_model(animal, Color("e8574b"))
	m.name = "Fighter"
	var body := m.get_node("Body") as Node3D
	var info := {"animal": animal, "h": m.get_meta("h"), "r": m.get_meta("r"), "head_top": m.get_meta("head_top"),
		"club_y": m.get_meta("club_y"), "pivots": {}, "wiggles": []}
	var rig: Dictionary = m.get_meta("rig")
	for k: String in rig:
		var n := (rig[k] as Array)[0] as Node3D
		n.name = k
		info["pivots"][k] = _pos(n, body)
	var wi := 0
	for w: Dictionary in m.get_meta("wiggles"):
		var n := w["node"] as Node3D
		n.name = "wiggle_%d" % wi
		info["wiggles"].append(_pos(n, body))
		wi += 1
	# Drop what is hidden at rest (dizzy stars, Signature-only parts).
	for n in m.find_children("*", "Node3D", true, false):
		if not (n as Node3D).visible and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(m, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out.path_join(animal + "_code.glb"))
	var f := FileAccess.open(out.path_join(animal + "_code.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info, " "))
	f.close()
	print("exported %s code model (err %d)" % [animal, err])
	m.free()


func _pos(n: Node3D, body: Node3D) -> Array:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != body:
		t = (at as Node3D).transform * t
		at = at.get_parent()
	return [t.origin.x, t.origin.y, t.origin.z]
