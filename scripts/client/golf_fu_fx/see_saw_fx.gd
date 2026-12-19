class_name SeeSawFx
extends GolfFuFx
## The See-saw bridge (client only, look only): as an end touches down, a puff
## of dust round it, a ring on the floor and a few splinters; a creak of motes at the pivot while it is moving fast.
##
##   var fx := SeeSawFx.new(); view.add_child(fx)
##   fx.attach(seesaw, 22.0, 1.2)    # GolfFuProps.seesaw_bridge(length, .., lift)'s root, in
##                                   # the tree; tilt() then also turns its "deck"
##   fx.setup(end_a, end_b, pivot)   # or: the floor under each end (where it lands), the pivot
##   fx.tilt(t)                      # every frame from the sim: -1 end a down .. 1 end b
##                                   # down (attached: a is the -Z end, b the +Z end)
##   fx.puff(at, power)              # one-shot, anywhere (power 0..1)
##
## An end "touches down" when the tilt reaches TOUCH towards it; it can again
## only once the tilt has come back under REARM.
## Budget: a touchdown 14 bits, 1 ring; the creak 4 motes a second.

const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")
const WOOD: Array[Color] = [Color("b98b55"), Color("8b5a2b")]
const TOUCH := 0.95
const REARM := 0.8

var ends: Array[Vector3] = [Vector3.ZERO, Vector3.RIGHT]
var pivot := Vector3.ZERO
var _tilt := 0.0
var _moved := 0.0  ## tilt moved since the last frame
var _speed := 0.0  ## tilt a second, smoothed
var _creak_owed := 0.0
var _started := false
var _armed_a := true
var _armed_b := true
var _deck: Node3D
var _full := 0.0  ## the deck's full tilt (rad)


func setup(end_a: Vector3, end_b: Vector3, pivot_at: Vector3) -> void:
	ends = [end_a, end_b]
	pivot = pivot_at
	_started = false
	_armed_a = true
	_armed_b = true
	place(pivot_at, end_a.distance_to(end_b) * 0.5 + 5.0)


func attach(seesaw: Node3D, length := 22.0, lift := 1.2) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * seesaw.global_transform
	_deck = seesaw.get_node_or_null("deck") as Node3D
	_full = GolfFuProps.seesaw_tilt(length, lift)
	setup(t * Vector3(0, -lift, -length * 0.5), t * Vector3(0, -lift, length * 0.5), t.origin)


func tilt(t: float) -> void:
	var now := clampf(t, -1.0, 1.0)
	if _deck != null and is_instance_valid(_deck):
		# rotation.x > 0 lowers the +Z end (b).
		_deck.rotation.x = now * _full
	if _started:
		var power := clampf(_speed * 0.5, 0.4, 1.0)
		if _armed_a and now <= -TOUCH:
			_armed_a = false
			puff(ends[0], power)
		if _armed_b and now >= TOUCH:
			_armed_b = false
			puff(ends[1], power)
		_moved += absf(now - _tilt)
	if now > -REARM:
		_armed_a = true
	if now < REARM:
		_armed_b = true
	_tilt = now
	_started = true


func puff(at: Vector3, power := 1.0) -> void:
	_need_place()
	var p := clampf(power, 0.3, 1.0)
	ring(at + Vector3.UP * 0.04, Color(DUST, 0.85), 0.4, 1.6 + p, 0.45, 0.55)
	var n := _count(int(12 * p) + 2)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		bit("puff", at + out * 0.5 + Vector3.UP * 0.1, out * _rng.randf_range(1.5, 3.0) * p
			+ Vector3.UP * _rng.randf_range(0.4, 1.0), _rng.randf_range(0.5, 0.8), _rng.randf_range(0.45, 0.65),
			Color(DUST if i % 3 else DUST_DARK, 0.75), -0.4, 3.0, 0.0, 1.9)
	spray("chip", 2, at + Vector3.UP * 0.2, Vector3.UP, 1.0, 1.5, 3.0, 0.6, 0.13, WOOD, 9.0)


func _reset() -> void:
	_started = false
	_moved = 0.0
	_speed = 0.0


func _tick(delta: float) -> void:
	# Fast tilting (over about 0.6 a second): creak motes at the pivot.
	if delta > 0.0:
		_speed = lerpf(_speed, _moved / delta, 0.3)
	_moved = 0.0
	if _speed > 0.6:
		_creak_owed += delta * 4.0 * GameSettings.particle_density()
		while _creak_owed >= 1.0:
			_creak_owed -= 1.0
			bit("puff", pivot + Vector3.UP * 0.3 + _cone(Vector3.ZERO, PI) * 0.3, Vector3.UP * 0.5, 0.5, 0.3,
				Color(DUST, 0.55), -0.2, 2.0, 0.0, 1.5)
