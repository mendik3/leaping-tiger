@tool
extends EditorScenePostImport
## Post-import for the Giant Octopus fight's props (assets/bosses/octopus_props/*.glb
## and the crate, sailor, gull and lantern in assets/arenas/junk_deck/). Each of
## their meshes is one surface with one white material: the colours and a soft
## baked shading are in the vertex colour (art/blender/bosses/octopus_props.py),
## so every material here must take its albedo from it.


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
		_fix(child)
