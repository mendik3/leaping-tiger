@tool
extends EditorScenePostImport
## Post-import for octopus.glb. Blender needs every object's name unique, so the
## four held clubs are exported as club_0 .. club_3; the model's contract names
## each tentacle's club "club" (a descendant of tentacle_<k>), so this renames them.


func _post_import(scene: Node) -> Object:
	_fix(scene)
	return scene


func _fix(node: Node) -> void:
	for child in node.get_children():
		var n := String(child.name)
		if n.begins_with("club_") and n.trim_prefix("club_").is_valid_int():
			child.name = "club"
		_fix(child)
