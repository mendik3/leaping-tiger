extends SceneTree
## Exports halfway-charge projectile models (ChargeProjectileFx's Art) as .glb, headless,
## for review renders in Blender (art/blender/projectile_review.py). Review only; the
## game builds them itself.
##   godot --headless --path . --script res://tools/projectile_export.gd -- <out dir> unicorn,tiger
## Writes <out dir>/projectile_<animal>.glb (vertex colours, the glow flag dropped, no ink
## hulls: the renders draw their own outline) and projectile_bit_<kind>.glb for the
## animal's particle.


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var animals := (args[1] if args.size() > 1 else "unicorn").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var fx := ChargeProjectileFx.new()
	get_root().add_child(fx)
	for a in animals:
		var art: Node3D = fx.call("_make", a)
		_write(art, out.path_join("projectile_%s.glb" % a))
		var kind := String(ChargeProjectileFx.ELEMENTS[a]["bits"])
		var bit := MeshInstance3D.new()
		bit.mesh = fx.call("_bit_mesh", kind)
		var holder := Node3D.new()
		holder.add_child(bit)
		_write(holder, out.path_join("projectile_bit_%s.glb" % kind))
	quit()


func _write(art: Node3D, path: String) -> void:
	for n in art.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == "Ink":
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		mi.material_override = null
		mi.mesh = mi.mesh.duplicate()
		for s in mi.mesh.get_surface_count():
			mi.mesh.surface_set_material(s, m)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(art, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("projectile_export: %s %s" % [path, "ok" if err == OK else "failed %d" % err])
