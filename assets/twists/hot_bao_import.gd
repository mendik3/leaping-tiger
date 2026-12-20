@tool
extends EditorScenePostImport
## Post-import for the Hot Bao props (art/blender/props/hot_bao.py): hot_bao.glb and
## bao_steamer.glb. Their colours are in the vertex colour (white materials), so every
## material takes its albedo from it. The bun starts with only face_grumpy showing; the
## client swaps to face_furious for the panic and face_deflated after the blast, and drives
## the "swell" and "deflate" blend shapes on every mesh of the bun.


func _post_import(scene: Node) -> Object:
	for n in ["face_furious", "face_deflated"]:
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
			if m != null:
				m.vertex_color_use_as_albedo = true
	for child in node.get_children():
		_paint(child)
