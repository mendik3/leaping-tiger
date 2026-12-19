class_name GongWallFx
extends GolfFuFx
## A Gong wall's ring (client only, look only): when a ball (or a fighter)
## hits one of its gongs, rings of shimmer roll out across the gong's face and
## off it, a bronze glow blooms and fades over the gong's rest, a few gold
## motes jump off; and if the gong's node is given, it shivers.
##
##   var fx := GongWallFx.new(); view.add_child(fx)
##   fx.setup(wall_middle, 30.0)             # the wall's middle and half length (first)
##   fx.hit(at, normal, gong, 0.5)           # one-shot: struck at `at`, face normal (towards
##                                           # the lane), the prop's "gong_<i>" (pivot at its
##                                           # hang point; it swings about X) or null,
##                                           # its pitch 0 low .. 1 high (bigger gongs ring longer)
##
## Budget: a hit 8 bits, 3 rings, 2 glows; at most SHIVERS gongs shivering.

const BRONZE := Color("e3ab3c")
const SHIMMER := Color("fff1c0")
const SHIVER_TIME := 0.6
const SHIVER_ANGLE := 0.2  ## rad at the start of a shiver
const SHIVERS := 8


class Shiver:
	var node: Node3D
	var rest: Basis
	var axis := Vector3.RIGHT
	var age := 0.0
	var rate := 40.0
	var mat: StandardMaterial3D


var _shivers: Array[Shiver] = []


func setup(middle: Vector3, size := 30.0) -> void:
	place(middle, size)


func hit(at: Vector3, normal: Vector3, gong: Node3D = null, pitch := 0.5) -> void:
	_need_place()
	var n := normal.normalized() if not normal.is_zero_approx() else Vector3.BACK
	var face := facing(n)
	var ring_life := lerpf(0.7, 0.4, pitch)
	ring(at + n * 0.05, Color(SHIMMER, 0.95), 0.15, 1.1, ring_life * 0.8, 0.25, face)
	ring(at + n * 0.08, Color(BRONZE, 0.9), 0.2, 1.7, ring_life, 0.4, face, 0.07)
	ring(at + n * 0.12, Color(SHIMMER, 0.6), 0.3, 2.4, ring_life * 1.2, 0.6, face, 0.15)
	glow(at + n * 0.15, Color(BRONZE, 0.75), 1.2, 2.4, 0.3)
	glow(at + n * 0.2, Color(SHIMMER, 0.9), 0.6, 1.4, 0.14)
	spray("dot", 8, at + n * 0.15, n + Vector3.UP * 0.4, 0.9, 2.0, 4.0, 0.5, 0.13, [GOLD, SHIMMER], 4.0, 1.5)
	if gong != null and is_instance_valid(gong):
		for s in _shivers:
			if s.node == gong:
				s.age = 0.0
				return

		if _shivers.size() >= SHIVERS:
			_end_shiver(0)
		var s := Shiver.new()
		s.node = gong
		s.rest = gong.basis
		s.axis = Vector3.RIGHT  # the prop's gongs swing about X from their hang point
		s.rate = lerpf(22.0, 40.0, pitch)
		# The prop's gong_<i> sits in a frame under the wall's root, whose
		# "gong_mats" holds each gong's bronze: it glows through the shiver.
		var wall := gong.get_parent().get_parent() if gong.get_parent() != null else null
		var idx := gong.name.get_slice("_", 1).to_int()
		if wall != null and wall.has_meta("gong_mats"):
			var mats: Array = wall.get_meta("gong_mats")
			if idx >= 0 and idx < mats.size():
				s.mat = mats[idx] as StandardMaterial3D
		_shivers.append(s)


func _end_shiver(i: int) -> void:
	var s := _shivers[i]
	if is_instance_valid(s.node):
		s.node.basis = s.rest
	if s.mat != null:
		s.mat.emission_energy_multiplier = 0.0
	_shivers.remove_at(i)


func _reset() -> void:
	for i in range(_shivers.size() - 1, -1, -1):
		_end_shiver(i)


func _tick(delta: float) -> void:
	for i in range(_shivers.size() - 1, -1, -1):
		var s := _shivers[i]
		s.age += delta
		if not is_instance_valid(s.node):
			_shivers.remove_at(i)
			continue
		if s.age >= SHIVER_TIME:
			_end_shiver(i)
			continue
		var a := SHIVER_ANGLE * sin(s.age * s.rate) * pow(1.0 - s.age / SHIVER_TIME, 2.0)
		s.node.basis = s.rest * Basis(s.axis, a)
		if s.mat != null:
			s.mat.emission_energy_multiplier = 3.0 * (1.0 - s.age / SHIVER_TIME)
