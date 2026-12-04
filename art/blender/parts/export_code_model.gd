extends SceneTree
## Exports the current code-built Fighter model (client.gd build_fighter_model) as
## a .glb, for the accessory detailers to place their parts on in Blender:
##   godot --headless --path . --script res://art/blender/parts/export_code_model.gd -- <out dir> tiger,monkey
## Writes <out dir>/<animal>_code.glb and <animal>_code_pivots.json (each rig
## pivot's rest position in the Body frame). Review only; nothing in the game
## reads them.


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var animals := (args[1] if args.size() > 1 else "tiger").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var client: Node = (load("res://scripts/client/client.gd") as GDScript).new()
	for a in animals:
		client.set("opts", {"model-variant": "%s:code" % a})
		var m: Node3D = client.call("build_fighter_model", a, Color("8a8a8a"))
		get_root().add_child(m)
		var body := m.get_node("Body") as Node3D
		var pivots := {}
		var rig: Dictionary = m.get_meta("rig", {})
		for k: String in rig:
			var n: Node3D = (rig[k] as Array)[0]
			var p := body.global_transform.affine_inverse() * n.global_position
			pivots[k] = [p.x, p.y, p.z]
		var club := m.get_node_or_null("Club") as Node3D
		if club != null:
			pivots["Club"] = [club.position.x, club.position.y, club.position.z]
		pivots["_h"] = m.get_meta("h")
		pivots["_r"] = m.get_meta("r")
		pivots["_head_top"] = m.get_meta("head_top")
		# Show the hidden rig parts (gloves) too, so they can be checked against.
		for k: String in rig:
			var n: Node3D = (rig[k] as Array)[0]
			n.visible = true
		# Drop what stays hidden at rest (face extras, dizzy stars): Blender's glTF
		# importer refuses KHR_node_visibility.
		_drop_hidden(m)
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(m, state)
		if err == OK:
			err = doc.write_to_filesystem(state, out.path_join(a + "_code.glb"))
		var f := FileAccess.open(out.path_join(a + "_code_pivots.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(pivots, " ", true))
		f.close()
		print("exported ", a, " err=", err)
		m.queue_free()
	quit()


func _drop_hidden(n: Node) -> void:
	for c in n.get_children():
		if c is Node3D and not (c as Node3D).visible:
			n.remove_child(c)
			c.queue_free()
		else:
			_drop_hidden(c)
