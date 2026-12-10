@tool
extends EditorScenePostImport
## Post-import for ai_wall.glb. Godot's glTF importer makes every node name unique
## across the whole file (Face, Face2, Face3 ...), but the wall's contract names
## each screen's quad "Face" and each part's children "Intact", "Broken" and
## "Blades": names only need to be unique among siblings, so this strips the
## numbers the importer added to those.

const KEEP := ["Face", "Intact", "Broken", "Blades", "BentBlades"]


func _post_import(scene: Node) -> Object:
	_fix(scene)
	return scene


func _fix(node: Node) -> void:
	for child in node.get_children():
		var base := String(child.name).rstrip("0123456789")
		if base in KEEP and String(child.name) != base:
			child.name = base
		_fix(child)
