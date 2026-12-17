@tool
extends EditorScenePostImport
## Post-import for dragon_pearl.glb: the "glitch" node (the AI's green glyphs) starts
## hidden; the client shows it, and hides "pearl_body", for a flicker.


func _post_import(scene: Node) -> Object:
	var glitch := scene.find_child("glitch", true, false) as Node3D
	if glitch != null:
		glitch.visible = false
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
