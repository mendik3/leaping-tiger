@tool
extends EditorScenePostImport
## Post-import for octopus.glb. Blender needs every object's name unique, so the
## four held clubs are exported as club_0 .. club_3; the model's contract names
## each tentacle's club "club" (a descendant of tentacle_<k>), so this renames them.
## The tongue (v6: a mesh "tongue" on the body's skeleton, bones tongue_0..2, clips TongueOut and
## TongueLoll) starts hidden: the game shows it while the octopus lies Stunned.
## Its soft shading is baked into the vertex colour (art/blender/bosses/octopus.py,
## bake_ao), so every material takes its albedo times it, as in the review sheets.


## The tongue's clips: they alone key its bones (the exporter samples every bone into every
## clip, so the tongue's tracks are taken out of the others and the rest out of these), so the
## game can play them on a second AnimationPlayer over Stunned.
const TONGUE_CLIPS := ["TongueOut", "TongueLoll"]


func _post_import(scene: Node) -> Object:
	_fix(scene)
	var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		for clip: StringName in ap.get_animation_list():
			var a := ap.get_animation(clip)
			var tongue_clip := TONGUE_CLIPS.has(String(clip))
			for i in range(a.get_track_count() - 1, -1, -1):
				if String(a.track_get_path(i)).contains(":tongue_") != tongue_clip:
					a.remove_track(i)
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
		if n == "tongue" and child is Node3D:
			(child as Node3D).visible = false
		_fix(child)
