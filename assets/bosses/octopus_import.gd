@tool
extends EditorScenePostImport
## Post-import for octopus.glb. Blender needs every object's name unique, so the
## four held clubs are exported as club_0 .. club_3; the model's contract names
## each tentacle's club "club" (a descendant of tentacle_<k>), so this renames them.
## Its soft shading is baked into the vertex colour (art/blender/bosses/octopus.py,
## bake_ao), so every material takes its albedo times it, as in the review sheets.
## Its skin is wet (glossy, with a soft rim of light against the deck and sea),
## its eyes glassy and its monocle and trim gold.

## resource_name: [roughness, metallic, rim]
const FINISH := {"skin": [0.36, 0.0, 0.35], "skin_dark": [0.4, 0.0, 0.3], "belly": [0.36, 0.0, 0.3],
	"sucker": [0.45, 0.0, 0.0], "lips": [0.35, 0.0, 0.0], "eye": [0.12, 0.0, 0.0], "iris_l": [0.12, 0.0, 0.0],
	"iris_r": [0.12, 0.0, 0.0], "gold": [0.3, 0.85, 0.0], "shell": [0.45, 0.0, 0.0]}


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
				if FINISH.has(mat.resource_name):
					var f: Array = FINISH[mat.resource_name]
					mat.roughness = float(f[0])
					mat.metallic = float(f[1])
					mat.rim_enabled = float(f[2]) > 0.0
					mat.rim = float(f[2])
					mat.rim_tint = 0.6
	for child in node.get_children():
		var n := String(child.name)
		if n.begins_with("club_") and n.trim_prefix("club_").is_valid_int():
			child.name = "club"
		_fix(child)
