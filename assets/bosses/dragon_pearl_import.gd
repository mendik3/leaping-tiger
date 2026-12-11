@tool
extends EditorScenePostImport
## Post-import for dragon_pearl.glb: the "glitch" node (the AI's green glyphs) starts
## hidden; the client shows it, and hides "pearl_body", for a flicker.


func _post_import(scene: Node) -> Object:
	var glitch := scene.find_child("glitch", true, false) as Node3D
	if glitch != null:
		glitch.visible = false
	return scene
