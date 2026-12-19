class_name WaterWheelFx
extends GolfFuFx
## The Water wheel (client only, look only): water sheeting off each paddle all
## the way down as it comes round (the telegraph), a splash and ring where it
## meets the lane at the gate's edge, spray as it lifts away, and a wet slap
## burst when a paddle hits a ball or fighter.
##
##   var fx := WaterWheelFx.new(); view.add_child(fx)
##   fx.setup(prop.get_node("wheel"), 3.8, 2.7)   # GolfFuProps.water_wheel(gate, radius)'s "wheel"
##   fx.slap(at, dir)                               # a paddle slaps something at `at` along dir
##
## Nothing is called per frame: the effect reads the wheel's turn (rotation.x)
## and finds each paddle from it (paddle 0 straight down at rest, as the prop).
## Budget: about 40 drops live while turning (sheets at 5 drops a second per
## metre of gate on each descending paddle); a dip 8 bits, 2 rings; a lift 6;
## a slap at most 20 bits, 2 rings, 1 glow.

const SHEET_RATE := 5.0  ## drops a second per metre of gate off a descending paddle
const DOWN_ZONE := 0.5  ## rad either side of straight down where a paddle is "in" the lane
const SHEET_FROM := 2.4  ## rad before straight down a paddle starts to sheet
const WATER: Array[Color] = [Color("e9fbff"), Color("aee3e6"), Color("ffffff")]
const MIST := Color(0.9, 0.98, 1.0, 0.6)

var wheel: Node3D
var gate := 3.8
var radius := 2.7
var paddles := GolfFuProps.WHEEL_PADDLES
var _last := 0.0
var _speed := 0.0
var _in: Array[bool] = []
var _owed: Array[float] = []


func setup(wheel_node: Node3D, gate_width := 3.8, wheel_radius := 2.7, paddle_count := GolfFuProps.WHEEL_PADDLES) -> void:
	wheel = wheel_node
	gate = gate_width
	radius = wheel_radius
	paddles = paddle_count
	_last = wheel.rotation.x
	_in.resize(paddles)
	_in.fill(false)
	_owed.resize(paddles)
	_owed.fill(0.0)
	for k in paddles:
		_in[k] = absf(_from_down(k)) < DOWN_ZONE
	if wheel.is_inside_tree():
		place(wheel.global_position, radius * 2.0)


## A paddle slaps something at `at`, knocking it along dir: a fan of water and
## mist thrown along the blow, a ring standing across it.
func slap(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	spray("dot", 12, at, (d + Vector3.UP * 0.4).normalized(), 0.9, 4.0, 8.0, 0.6, 0.2, WATER, 12.0, 0.6, 0.05)
	spray("puff", 6, at, d, 1.0, 1.2, 2.6, 0.55, 0.6, [MIST], -0.3, 3.0, 0.0, 1.9)
	spray("dot", 2, at, d, 0.3, 9.0, 11.0, 0.3, 0.14, [Color.WHITE], 5.0, 1.0, 0.08)
	ring(at, Color(CREAM, 0.95), 0.3, 1.4, 0.3, 0.35, facing(d))
	ring(at, Color(WATER[1], 0.85), 0.25, 2.0, 0.45, 0.5, facing(d), 0.05)
	glow(at, Color(WATER[0], 0.75), 0.6, 2.0, 0.2)


## Paddle k's angle from straight down (rad, signed the way the wheel turns
## when rotation.x grows).
func _from_down(k: int) -> float:
	return wrapf(wheel.rotation.x + TAU * k / paddles, -PI, PI)


## Paddle k's tip centre (this node's parent space) and the wheel's axle direction.
func _tip(k: int) -> Vector3:
	var local := Vector3(0, -1, 0).rotated(Vector3.RIGHT, TAU * k / paddles) * (radius - 0.12)
	var p := wheel.global_transform * local
	return to_local(p) if is_inside_tree() else p


func _reset() -> void:
	_owed.fill(0.0)


func _tick(delta: float) -> void:
	if wheel == null or not is_instance_valid(wheel) or delta <= 0.0:
		return
	var raw := angle_difference(_last, wheel.rotation.x) / delta
	_last = wheel.rotation.x
	_speed = lerpf(_speed, clampf(raw, -4.0, 4.0), 1.0 - exp(-10.0 * delta))
	if absf(_speed) < 0.05:
		return
	var turning := signf(_speed)
	var across := wheel.global_transform.basis.x.normalized()
	for k in paddles:
		var a := _from_down(k) * turning  # negative while coming down, positive going up
		var inside := absf(a) < DOWN_ZONE
		var tip := _tip(k)
		# Which way along the lane the paddle's tip moves at the bottom.
		var lane := (wheel.global_transform.basis * Vector3.FORWARD).normalized() * turning
		if inside and not _in[k] and a < 0.0:
			_dip(tip, across, lane)
		elif not inside and _in[k] and a > 0.0:
			_lift(tip, across, lane)
		_in[k] = inside
		# Sheeting all the way down: the telegraph.
		if a < -DOWN_ZONE * 0.5 and a > -SHEET_FROM:
			_owed[k] += SHEET_RATE * gate * GameSettings.particle_density() * delta
			while _owed[k] >= 1.0:
				_owed[k] -= 1.0
				var along := across * _rng.randf_range(-0.5, 0.5) * gate
				bit("dot", tip + along, Vector3.DOWN * _rng.randf_range(0.2, 0.8), 0.6, _rng.randf_range(0.12, 0.17),
					WATER[_rng.randi() % WATER.size()], 12.0, 0.0, 0.12)


## A paddle meets the lane: a crown thrown out at the gate's downstream edge
## (the edge the camera sees past the wheel) and a ring.
func _dip(tip: Vector3, across: Vector3, lane: Vector3) -> void:
	var edge := Vector3(tip.x, tip.y - 0.1, tip.z) + lane * 0.5
	for side: float in [-0.35, 0.35]:
		ring(edge + across * side * gate + Vector3.UP * 0.03, Color(CREAM, 0.85), 0.3, 1.2, 0.45, 0.45)
	for i in _count(8):
		var along := across * _rng.randf_range(-0.5, 0.5) * gate
		var out := (_cone(Vector3.UP, 0.7) + lane * 0.6).normalized()
		bit("dot", edge + along, out * _rng.randf_range(2.2, 3.6), _rng.randf_range(0.4, 0.6), _rng.randf_range(0.13, 0.18),
			WATER[i % 3], 12.0, 0.3, 0.05)


## A paddle lifts away from the lane: a sheet of drops flung up after it.
func _lift(tip: Vector3, across: Vector3, lane: Vector3) -> void:
	for i in _count(6):
		var along := across * _rng.randf_range(-0.5, 0.5) * gate
		var v := lane * _rng.randf_range(1.0, 2.0) + Vector3.UP * _rng.randf_range(2.0, 3.0)
		bit("dot", tip + along, v, _rng.randf_range(0.45, 0.65), _rng.randf_range(0.12, 0.16), WATER[i % 3], 11.0, 0.3,
			0.05)
