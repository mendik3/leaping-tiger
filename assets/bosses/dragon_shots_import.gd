@tool
extends EditorScenePostImport
## Post-import for Lady Lung's shots (dragon_bolt.glb, dragon_imp_orb.glb, dragon_cloud_wave.glb,
## built by art/blender/bosses/dragon_shots.py): their "paint" material takes every colour from the
## vertex colour (dragon_kit.paint), which Godot's glTF import does not reliably turn on, so this does.
## dragon_bolt.glb: cycle flame_0..flame_2 (about 12 a second) for a flicker.
## The dark ink rim is an inverted hull: it needs back-face culling on (Godot's default).


func _post_import(scene: Node) -> Object:
	# The Pearl bolt's flame has FLAME_FRAMES flicker shapes: flame_0 shows, the rest start hidden.
	for n in ["flame_1", "flame_2"]:
		var f := scene.find_child(n, true, false) as Node3D
		if f != null:
			f.visible = false
	_paint(scene)
	return scene


func _paint(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and m.resource_name.begins_with("paint"):
				m.vertex_color_use_as_albedo = true
	for child in node.get_children():
		_paint(child)