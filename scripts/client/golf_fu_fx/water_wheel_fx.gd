class_name WaterWheelFx
extends GolfFuFx
## The bamboo water-wheel (client only, look only): water spraying off each
## paddle as it leaves the stream, dripping from it as it lifts, a splash where
## it dips back in, and a wet slap burst when a paddle hits a ball or fighter.
##
##   var fx := WaterWheelFx.new(); view.add_child(fx)
##   fx.setup(axle, axis, 1.6, 8, water_y, 0.8)   # radius, paddles, water height, paddle width
##   fx.turn(angle)          # every frame: the wheel's turn about its axis (rad)
##   fx.slap(at, dir)        # a paddle slaps something at `at` along dir
##
## Paddle k's tip is at axle + UP rotated about `axis` by angle + k * TAU / n,
## times the radius (axis level, so UP is across it). The drips, spray and dips
## follow from turn(); slap() works without setup().
## Budget: the turning wheel keeps at most ~40 drops alive (drips 8/s per
## lifting paddle, 7 a spray, 6 a dip plus a ring); a slap at most 26 bits,
## 2 rings, 1 glow. Hard cap 64 per kind.

const DRIP_RATE := 8.0  ## drops a second off a lifting paddle
const DRIP_TIME := 0.9  ## s a paddle keeps dripping after it leaves the water
const WATER: Array[Color] = [Color("e9fbff"), Color("aee3e6"), Color("ffffff")]
const MIST := Color(0.9, 0.98, 1.0, 0.6)

var axle := Vector3.ZERO
var axis := Vector3.RIGHT
var radius := 1.6
var paddles := 8
var water_y := 0.0
var width := 0.8
var _angle := 0.0
var _last_y: Array[float] = []
var _last_tip: Array[Vector3] = []
var _dry: Array[float] = []  ## s since each paddle left the water (or -1 in it)
var _owed: Array[float] = []
var _ready_tips := false


func setup(wheel_axle: Vector3, wheel_axis: Vector3, wheel_radius: float, paddle_count: int, water_level: float,
		paddle_width := 0.8) -> void:
	axle = wheel_axle
	axis = wheel_axis.normalized()
	radius = wheel_radius
	paddles = paddle_count
	water_y = water_level
	width = paddle_width
	_last_y.resize(paddles)
	_last_tip.resize(paddles)
	_dry.resize(paddles)
	_owed.resize(paddles)
	_dry.fill(-1.0)
	_owed.fill(0.0)
	_ready_tips = false


## The wheel's turn about its axis now (rad).
func turn(angle: float) -> void:
	_angle = angle


## Where paddle k's tip is at the current turn.
func tip(k: int) -> Vector3:
	return axle + Vector3.UP.rotated(axis, _angle + TAU * k / paddles) * radius


## A paddle slaps something at `at`, knocking it along dir: a fan of water and
## mist thrown along the blow, a ring standing across it.
func slap(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	spray("dot", 16, at, (d + Vector3.UP * 0.4).normalized(), 0.9, 4.0, 8.0, 0.6, 0.16, WATER, 12.0, 0.6, 0.06)
	spray("dot", 4, at, d, 0.4, 8.0, 11.0, 0.3, 0.09, [Color.WHITE], 5.0, 1.0, 0.1)
	spray("puff", 6, at, d, 1.0, 1.2, 2.6, 0.5, 0.5, [MIST], -0.3, 3.0, 0.0, 1.9)
	ring(at, Color(CREAM, 0.95), 0.25, 1.2, 0.28, 0.35, facing(d))
	ring(at, Color(WATER[1], 0.8), 0.2, 1.7, 0.42, 0.55, facing(d), 0.05)
	glow(at, Color(WATER[0], 0.7), 0.5, 1.8, 0.18)


func _tick(delta: float) -> void:
	if _last_y.is_empty() or delta <= 0.0:
		return
	for k in paddles:
		var p := tip(k)
		if not _ready_tips:
			_last_tip[k] = p
			_last_y[k] = p.y
			_dry[k] = -1.0 if p.y < water_y else DRIP_TIME
			continue
		var vel := (p - _last_tip[k]) / delta
		var was := _last_y[k]
		if was < water_y and p.y >= water_y:
			_lift_out(Vector3(p.x, water_y, p.z), vel)
			_dry[k] = 0.0
		elif was >= water_y and p.y < water_y:
			_dip(Vector3(p.x, water_y, p.z), vel)
			_dry[k] = -1.0
		if _dry[k] >= 0.0:
			_dry[k] += delta
			if _dry[k] < DRIP_TIME:
				_owed[k] += DRIP_RATE * GameSettings.particle_density() * delta * (1.0 - _dry[k] / DRIP_TIME)
				while _owed[k] >= 1.0:
					_owed[k] -= 1.0
					var along := axis * _rng.randf_range(-0.5, 0.5) * width
					bit("dot", p + along, vel * 0.25 + Vector3.DOWN * 0.3, 0.7, _rng.randf_range(0.06, 0.1),
						WATER[_rng.randi() % WATER.size()], 11.0, 0.0, 0.08)
		_last_tip[k] = p
		_last_y[k] = p.y
	_ready_tips = true


## A paddle comes up out of the stream: a sheet of drops flung up with it.
func _lift_out(at: Vector3, vel: Vector3) -> void:
	for i in _count(7):
		var along := axis * _rng.randf_range(-0.5, 0.5) * width
		var v := vel * _rng.randf_range(0.6, 1.0) + Vector3.UP * _rng.randf_range(1.0, 2.5) + \
			_cone(Vector3.ZERO, PI) * 0.6
		bit("dot", at + along, v, _rng.randf_range(0.45, 0.7), _rng.randf_range(0.08, 0.13), WATER[i % 3], 11.0, 0.3,
			0.06)


## A paddle slaps down into the stream: a small crown and a ring.
func _dip(at: Vector3, vel: Vector3) -> void:
	var fwd := Vector3(vel.x, 0, vel.z)
	for i in _count(6):
		var along := axis * _rng.randf_range(-0.5, 0.5) * width
		var out := _cone(Vector3.UP, 0.9)
		bit("dot", at + along, out * _rng.randf_range(1.8, 3.2) + fwd * 0.3, _rng.randf_range(0.35, 0.55),
			_rng.randf_range(0.07, 0.11), WATER[i % 3], 12.0, 0.3, 0.06)
	ring(at + Vector3.UP * 0.02, Color(CREAM, 0.8), 0.25, width * 1.3, 0.45, 0.5)
	bit("puff", at + Vector3.UP * 0.1, Vector3.UP * 0.6, 0.45, 0.45, MIST, -0.2, 2.0, 0.0, 1.6)
