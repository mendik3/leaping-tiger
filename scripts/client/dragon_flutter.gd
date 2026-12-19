extends SkeletonModifier3D
## The Pearl Dragon's whiskers, mane, beard and jaw rippling on top of her
## head clips (view only): a wave running down each whisker chain, the mane
## and beard streaming, faster and wider the faster she flies, drooping and
## slow while she lies Stunned, and the jaw opened by the view's poses. It
## runs after the AnimationPlayer has posed the bones, each frame afresh.

var speed := 0.0  ## 0 hovering, 1 or more racing: faster, wider flutter
var limp := 0.0   ## 0 to 1, lying Stunned: droop, slow and small
var jaw := 0.0    ## rad the jaw opens past its clip
var hurt := 0.0   ## her head's flinch (rad): the whiskers and mane whip with it
var _t := 0.0
var _whisk: Array[PackedInt32Array] = []
var _mane := PackedInt32Array()
var _jaw := -1
var _beard := -1


func _find(sk: Skeleton3D) -> void:
	for side: String in ["wl_", "wr_"]:
		var chain := PackedInt32Array()
		for j in 5:
			chain.append(sk.find_bone("%s%d" % [side, j]))
		_whisk.append(chain)
	for m: String in ["h_mane_c", "h_mane_l", "h_mane_r"]:
		_mane.append(sk.find_bone(m))
	_jaw = sk.find_bone("h_jaw")
	_beard = sk.find_bone("h_beard")


func _turn(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	if b >= 0:
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * q)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _whisk.is_empty():
		_find(sk)
	var fast := clampf(speed, 0.0, 1.6)
	_t += delta * lerpf(1.0 + 0.9 * fast, 0.3, limp)
	var amp := lerpf(0.12 + 0.2 * fast, 0.04, limp) + 0.5 * clampf(hurt, 0.0, 0.8)
	for side in _whisk.size():
		var chain := _whisk[side]
		for j in chain.size():
			# Each link a beat behind the last: a ripple running out to the tip.
			var ph := _t * 5.5 - float(j) * 0.95 + float(side) * 1.9
			var a := amp * (0.45 + 0.3 * float(j))
			_turn(sk, chain[j], Quaternion(Vector3.RIGHT, a * sin(ph) + limp * 0.1 * float(j))
				* Quaternion(Vector3.BACK, 0.6 * a * sin(ph * 0.73 + 1.1)))
	for k in _mane.size():
		var ph := _t * 4.2 - float(k) * 1.3
		_turn(sk, _mane[k], Quaternion(Vector3.RIGHT, (0.08 + 0.14 * fast) * sin(ph) * (1.0 - 0.7 * limp) - 0.12 * limp)
			* Quaternion(Vector3.BACK, 0.06 * sin(ph * 0.6)))
	_turn(sk, _beard, Quaternion(Vector3.RIGHT, (0.1 + 0.1 * fast) * sin(_t * 3.6 + 0.7)))
	_turn(sk, _jaw, Quaternion(Vector3.RIGHT, -jaw))
