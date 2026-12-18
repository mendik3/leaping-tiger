extends SkeletonModifier3D
## OctopusBossView's touches on Master Eight-Iron's body bones, laid over
## whatever clip plays (a SkeletonModifier3D runs after the AnimationPlayer
## each frame and its changes last only that frame, so nothing builds up and
## the clip runs on untouched underneath). The view sets the amounts each
## frame; this only bends the bones:
## - `recoil` (radians): the head snaps back, away from the deck;
## - `squash` (of 1): the head flattens and widens (negative: stretches up);
## - `wobble` (of 1): the mantle jiggles wider and shorter (or the reverse);
## - `squeeze` (0..1): the eyes screw shut, the brows crunch down, the mouth puckers.
## Bone axes, as the clips key them: a bone's local X is the model's X; +X
## rotation tips back; local scale is (x, depth, up).

var recoil := 0.0
var squash := 0.0
var wobble := 0.0
var squeeze := 0.0

var _bones := {}


func _bone(sk: Skeleton3D, bone_name: String) -> int:
	if not _bones.has(bone_name):
		_bones[bone_name] = sk.find_bone(bone_name)
	return int(_bones[bone_name])


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or (absf(recoil) < 0.001 and absf(squash) < 0.001 and absf(wobble) < 0.001 and squeeze < 0.001):
		return
	var head := _bone(sk, "head")
	if head >= 0:
		var p := sk.get_bone_pose(head)
		var wide := 1.0 + 0.12 * squash
		p.basis = p.basis * Basis(Vector3.RIGHT, recoil) * Basis.from_scale(Vector3(wide, wide, 1.0 - 0.18 * squash))
		sk.set_bone_pose(head, p)
	var mantle := _bone(sk, "mantle")
	if mantle >= 0:
		var p := sk.get_bone_pose(mantle)
		var w := 1.0 + 0.1 * wobble
		p.basis = p.basis * Basis.from_scale(Vector3(w, w, 1.0 - 0.14 * wobble))
		sk.set_bone_pose(mantle, p)
	if squeeze < 0.001:
		return
	for side: String in ["l", "r"]:
		var lid := _bone(sk, "lid_" + side)
		if lid >= 0:
			var p := sk.get_bone_pose(lid)
			p.basis = p.basis * Basis(Vector3.RIGHT, deg_to_rad(-44.0) * squeeze)
			sk.set_bone_pose(lid, p)
		var eye := _bone(sk, "eye_" + side)
		if eye >= 0:
			var p := sk.get_bone_pose(eye)
			p.basis = p.basis * Basis.from_scale(Vector3(1.0 + 0.08 * squeeze, 1.0, 1.0 - 0.22 * squeeze))
			sk.set_bone_pose(eye, p)
		var brow := _bone(sk, "brow_" + side)
		if brow >= 0:
			var p := sk.get_bone_pose(brow)
			p.origin += Vector3(0.0, 0.0, -0.22 * squeeze)  # down (bone-local z is the model's up)
			p.basis = p.basis * Basis(Vector3.RIGHT, deg_to_rad(12.0) * squeeze)
			sk.set_bone_pose(brow, p)
	var mouth := _bone(sk, "mouth")
	if mouth >= 0:
		var p := sk.get_bone_pose(mouth)
		p.basis = p.basis * Basis.from_scale(Vector3(1.0 - 0.3 * squeeze, 1.0, 1.0 - 0.25 * squeeze))
		sk.set_bone_pose(mouth, p)
