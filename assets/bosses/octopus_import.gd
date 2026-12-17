@tool
extends EditorScenePostImport
## Post-import for octopus.glb. Blender needs every object's name unique, so the
## four held clubs are exported as club_0 .. club_3; the model's contract names
## each tentacle's club "club" (a descendant of tentacle_<k>), so this renames them.
## Its soft shading is baked into the vertex colour (art/blender/bosses/octopus.py,
## bake_ao), so every material takes its albedo times it, as in the review sheets.


func _post_import(scene: Node) -> Object:
	_fix(scene)
	return scene


func _fix(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null:
				mat.vertex_color_use_as_albedo = true
	for child in node.get_children():
		var n := String(child.name)
		if n.begins_with("club_") and n.trim_prefix("club_").is_valid_int():
			child.name = "club"
		_fix(child)
