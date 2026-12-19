class_name OctopusBodyTouch
extends SkeletonModifier3D
## OctopusBossView's touches on Master Eight-Iron's body bones, laid over
## whatever clip plays (a SkeletonModifier3D runs after the AnimationPlayer
## each frame and its changes last only that frame, so nothing builds up and
## the clip runs on untouched underneath). The view sets the amounts each
## frame; this only bends the bones:
## - `recoil` (radians): the head snaps back, away from the deck;
## - `squash` (of 1): the head flattens and widens (negative: stretches up);
## - `wobble` (of 1): the mantle jiggles wider and shorter (or the reverse);
## - `squeeze` (0..1): the eyes screw shut, the brows crunch down, the mouth puckers;
## - `monocle_off`: its monocle is gone from its face (flung off by a big clash).
## Bone axes, as the clips key them: a bone's local X is the model's X; +X
## rotation tips back; local scale is (x, depth, up).

## How far a full squash widens and flattens the head, and a full wobble the mantle.
const HEAD_WIDEN := 0.12
const HEAD_FLATTEN := 0.18
const MANTLE_WIDEN := 0.1
const MANTLE_FLATTEN := 0.14
## A full squeeze: the lids shut this far, the eyes squint, the brows drop
## and tip, the mouth puckers.
const LID_SHUT_DEG := -44.0
const EYE_WIDEN := 0.08
const EYE_SQUINT := 0.22
const BROW_DROP := 0.22
const BROW_TIP_DEG := 12.0
const MOUTH_NARROW := 0.3
const MOUTH_SHUT := 0.25
## The monocle bone's scale while it is off its face (its skinned glass and rim vanish).
const MONOCLE_GONE := 0.001

var recoil := 0.0
var squash := 0.0
var wobble := 0.0
var squeeze := 0.0
var monocle_off := false

var _found := false
var _head := -1
var _mantle := -1
var _lids := PackedInt32Array()
var _eyes := PackedInt32Array()
var _brows := PackedInt32Array()
var _mouth := -1
var _monocle := -1


func _find(sk: Skeleton3D) -> void:
	_found = true
	_head = sk.find_bone("head")
	_mantle = sk.find_bone("mantle")
	_mouth = sk.find_bone("mouth")
	_monocle = sk.find_bone("monocle")
	for side: String in ["l", "r"]:
		_lids.append(sk.find_bone("lid_" + side))
		_eyes.append(sk.find_bone("eye_" + side))
		_brows.append(sk.find_bone("brow_" + side))


## Its monocle's place in the world now (for the one flung off), or the skeleton's if it has none.
func monocle_position() -> Vector3:
	var sk := get_skeleton()
	if sk == null:
		return Vector3.ZERO
	if not _found:
		_find(sk)
	if _monocle < 0:
		return sk.global_position
	return sk.global_transform * sk.get_bone_global_pose(_monocle).origin


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _found:
		_find(sk)
	if monocle_off and _monocle >= 0:
		var mp := sk.get_bone_pose(_monocle)
		mp.basis = mp.basis.scaled(Vector3.ONE * MONOCLE_GONE)
		sk.set_bone_pose(_monocle, mp)
	if absf(recoil) < 0.001 and absf(squash) < 0.001 and absf(wobble) < 0.001 and squeeze < 0.001:
		return
	if _head >= 0:
		var p := sk.get_bone_pose(_head)
		var wide := 1.0 + HEAD_WIDEN * squash
		p.basis = p.basis * Basis(Vector3.RIGHT, recoil) * Basis.from_scale(Vector3(wide, wide, 1.0 - HEAD_FLATTEN * squash))
		sk.set_bone_pose(_head, p)
	if _mantle >= 0:
		var p := sk.get_bone_pose(_mantle)
		var w := 1.0 + MANTLE_WIDEN * wobble
		p.basis = p.basis * Basis.from_scale(Vector3(w, w, 1.0 - MANTLE_FLATTEN * wobble))
		sk.set_bone_pose(_mantle, p)
	if squeeze < 0.001:
		return
	for i in _lids.size():
		if _lids[i] >= 0:
			var p := sk.get_bone_pose(_lids[i])
			p.basis = p.basis * Basis(Vector3.RIGHT, deg_to_rad(LID_SHUT_DEG) * squeeze)
			sk.set_bone_pose(_lids[i], p)
		if _eyes[i] >= 0:
			var p := sk.get_bone_pose(_eyes[i])
			p.basis = p.basis * Basis.from_scale(Vector3(1.0 + EYE_WIDEN * squeeze, 1.0, 1.0 - EYE_SQUINT * squeeze))
			sk.set_bone_pose(_eyes[i], p)
		if _brows[i] >= 0:
			var p := sk.get_bone_pose(_brows[i])
			p.origin += Vector3(0.0, 0.0, -BROW_DROP * squeeze)  # down (bone-local z is the model's up)
			p.basis = p.basis * Basis(Vector3.RIGHT, deg_to_rad(BROW_TIP_DEG) * squeeze)
			sk.set_bone_pose(_brows[i], p)
	if _mouth >= 0:
		var p := sk.get_bone_pose(_mouth)
		p.basis = p.basis * Basis.from_scale(Vector3(1.0 - MOUTH_NARROW * squeeze, 1.0, 1.0 - MOUTH_SHUT * squeeze))
		sk.set_bone_pose(_mouth, p)
