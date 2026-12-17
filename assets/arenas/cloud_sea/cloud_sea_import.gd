@tool
extends EditorScenePostImport
## Post-import for the Sea of Clouds pieces (floor.glb, drift_0..2.glb).


func _post_import(scene: Node) -> Object:
	_paint(scene)
	return scene


## Every colour of this model is in its vertex colour (dragon_kit.paint: one white material
## per mesh, so one draw call each). Godot's glTF import does not reliably turn
## "vertex colour as albedo" on (the file's first material is left without it), so this does.
func _paint(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null:
				m.vertex_color_use_as_albedo = true
	for child in node.get_children():
		_paint(child)
