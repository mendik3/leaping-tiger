@tool
extends EditorScenePostImport
## Post-import for nian.glb. Godot's glTF importer gives every clip a track for
## every node any clip animates (holding its rest pose). The LimbCut_<limb> and
## LimbLimp_<limb> clips are overlays that must key only their own limb's nodes
## (they play over the main clip when that limb's string is cut), so this strips
## the other tracks from them.

const LIMBS := {
	"fl": ["leg_fl", "shin_fl", "paw_fl"], "fr": ["leg_fr", "shin_fr", "paw_fr"],
	"hl": ["leg_hl", "shin_hl", "paw_hl"], "hr": ["leg_hr", "shin_hr", "paw_hr"],
	"head": ["head", "jaw", "ear_l", "ear_r"],
}


func _post_import(scene: Node) -> Object:
	for n in scene.find_children("*", "AnimationPlayer", true, false):
		var player := n as AnimationPlayer
		for clip in player.get_animation_list():
			for prefix: String in ["LimbCut_", "LimbLimp_"]:
				if clip.begins_with(prefix) and LIMBS.has(clip.trim_prefix(prefix)):
					_keep_only(player.get_animation(clip), LIMBS[clip.trim_prefix(prefix)])
	return scene


func _keep_only(anim: Animation, nodes: Array) -> void:
	for t in range(anim.get_track_count() - 1, -1, -1):
		var last := StringName(String(anim.track_get_path(t).get_name(anim.track_get_path(t).get_name_count() - 1)))
		if not nodes.has(String(last)):
			anim.remove_track(t)
