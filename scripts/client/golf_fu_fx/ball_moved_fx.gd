class_name BallMovedFx
extends GolfFuFx
## "Your ball went HERE" (docs/golf-fu-course.md, Engine changes item 8): after
## a ball is moved somewhere else (a Dunk put back, a trap-lantern throw-back,
## a mouth ride, a boat drop), an ink-brush streak flies in an arc from where it
## went to where it is now. For the own ball the streak is in the golfer's
## colour and the landing is marked: a column of light stands on the spot, a
## ring shrinks from 2 m onto the ball and a brush-stroke arrow over it bobs
## three times, about 1.5 s in all. A rival's ball gets a thin grey streak and a
## small ring. The puff where it vanished is the gimmick's own (the Dunk's
## ring, the lantern's paper). The camera never moves for it.
##
## Client only, look only (GolfFuBallWatch finds the moves):
##   var fx := BallMovedFx.new(); view.add_child(fx)
##   fx.moved(from, to, colour, own)   # from, to: on the floor, already lifted
##   fx.stop()                         # a move taken back (rollback): ends it now
##
## Budget: a streak's sparks (at most 10), 2 rings and 2 glows; one column and
## one arrow (own ball, one at a time).

const FLY_TIME := 0.6  ## s the streak takes (longer only past FLY_SPEED)
const FLY_SPEED := 90.0  ## m/s at most, so a long move's streak stays whole
const ARC := 0.3  ## the arc's height per metre flown
const ARC_MIN := 3.0
const ARC_MAX := 14.0
const MARK_TIME := 1.5  ## s the landing mark stands
const BOBS := 3
const RING_FROM := 2.0  ## m: the shrinking ring's start
const RING_TIME := 0.4
const COLUMN_HEIGHT := 7.0
const ARROW_SIZE := 1.6  ## the bobbing arrow, x its mesh
const RIVAL := Color(0.72, 0.72, 0.74)

## The streaks in flight: [runner node, from, to, time, age, own, colour].
var _flights: Array = []
var _column: MeshInstance3D
var _arrow: Node3D
var _mark_at := Vector3.ZERO
var _mark_age := -1.0
var _mark_colour := Color.WHITE


func _init() -> void:
	super()
	name = "BallMovedFx"


## A ball was moved from `from` to `to` (both on the floor, drawn height
## included). own: the player's own ball (streak in colour and the landing mark).
func moved(from: Vector3, to: Vector3, colour: Color, own: bool) -> void:
	place((from + to) * 0.5, maxf(12.0, from.distance_to(to)))
	var runner := Node3D.new()
	add_child(runner)
	runner.position = from + Vector3.UP * 0.3
	var time := maxf(FLY_TIME, from.distance_to(to) / FLY_SPEED)
	_flights.append([runner, from, to, time, 0.0, own, colour])
	speed_trail(runner, time + 0.05, colour if own else RIVAL, 10.0 if own else 0.0, 0.8 if own else 0.18)
	if own:
		later(time, func() -> void: _land(to, colour))
	else:
		later(time, func() -> void: ring(to + Vector3.UP * 0.05, Color(RIVAL, 0.8), 1.0, 0.3, 0.35, 0.3))


## Ends the own ball's mark and every streak now (the move was taken back).
func stop() -> void:
	for f: Array in _flights:
		if is_instance_valid(f[0]):
			(f[0] as Node).queue_free()
	_flights.clear()
	_later.clear()
	_end_mark()


## Whether the landing mark is standing (tests).
func marking() -> bool:
	return _mark_age >= 0.0


func _land(at: Vector3, colour: Color) -> void:
	_end_mark()
	_mark_at = at
	_mark_age = 0.0
	_mark_colour = colour
	ring(at + Vector3.UP * 0.06, Color(colour, 0.95), RING_FROM, Rules.GONG_BALL_RADIUS + 0.1, RING_TIME, 0.25)
	glow(at + Vector3.UP * 0.04, Color(colour.lightened(0.3), 0.8), 2.8, 0.8, RING_TIME + 0.2, false)
	glow(at + Vector3.UP * 0.8, Color(Color.WHITE, 0.7), 0.4, 2.2, 0.3)
	_column = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.18
	tube.bottom_radius = 0.42
	tube.height = COLUMN_HEIGHT
	tube.radial_segments = 16
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	_column.mesh = tube
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.albedo_color = Color(colour.lightened(0.25), 0.55)
	_column.material_override = light
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_column.position = at + Vector3.UP * COLUMN_HEIGHT * 0.5
	add_child(_column)
	_arrow = _make_arrow(colour)
	add_child(_arrow)
	_tick_mark(0.0)


## A fat brush-stroke arrow pointing down: a cone head and a short shaft in the
## colour, inside a dark ink outline (back faces, a little larger).
static func _make_arrow(colour: Color) -> Node3D:
	var root := Node3D.new()
	var fill := StandardMaterial3D.new()
	fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill.albedo_color = colour.lightened(0.15)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(0.09, 0.06, 0.05)
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	for pass_ink: bool in [true, false]:
		var grow := 0.08 if pass_ink else 0.0
		var head := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.42 + grow
		cone.bottom_radius = 0.0
		cone.height = 0.6 + grow * 2.0
		head.mesh = cone
		head.position = Vector3(0, 0.3, 0)
		var shaft := MeshInstance3D.new()
		var stick := CylinderMesh.new()
		stick.top_radius = 0.15 + grow
		stick.bottom_radius = 0.15 + grow
		stick.height = 0.6 + grow * 2.0
		shaft.mesh = stick
		shaft.position = Vector3(0, 0.85, 0)
		for part: MeshInstance3D in [head, shaft]:
			part.material_override = ink if pass_ink else fill
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(part)
	return root


func _end_mark() -> void:
	_mark_age = -1.0
	if is_instance_valid(_column):
		_column.queue_free()
	if is_instance_valid(_arrow):
		_arrow.queue_free()
	_column = null
	_arrow = null


func _tick(delta: float) -> void:
	for i in range(_flights.size() - 1, -1, -1):
		var f: Array = _flights[i]
		var runner := f[0] as Node3D
		f[4] = float(f[4]) + delta
		var u := clampf(float(f[4]) / float(f[3]), 0.0, 1.0)
		var from: Vector3 = f[1]
		var to: Vector3 = f[2]
		var e := u * u * (3.0 - 2.0 * u)
		var high := clampf(from.distance_to(to) * ARC, ARC_MIN, ARC_MAX)
		if is_instance_valid(runner):
			runner.position = from.lerp(to, e) + Vector3.UP * (0.3 + high * 4.0 * e * (1.0 - e))
		if u >= 1.0:
			if is_instance_valid(runner):
				runner.queue_free()
			_flights.remove_at(i)
	if _mark_age >= 0.0:
		_mark_age += delta
		_tick_mark(delta)


func _tick_mark(_delta: float) -> void:
	var u := clampf(_mark_age / MARK_TIME, 0.0, 1.0)
	if u >= 1.0:
		_end_mark()
		return
	var fade := 1.0 - smoothstep(0.7, 1.0, u)
	if is_instance_valid(_column):
		var m := _column.material_override as StandardMaterial3D
		m.albedo_color.a = 0.55 * fade * (0.8 + 0.2 * sin(_mark_age * 18.0))
		_column.scale = Vector3(1.0 + 0.4 * (1.0 - smoothstep(0.0, 0.15, u)), 1.0, 1.0 + 0.4 * (1.0 - smoothstep(0.0, 0.15, u)))
	if is_instance_valid(_arrow):
		var bob := absf(sin(u * PI * BOBS))
		_arrow.position = _mark_at + Vector3.UP * (1.8 + 0.8 * bob)
		_arrow.scale = Vector3.ONE * ARROW_SIZE * (1.0 if u < 0.85 else fade + 0.01)
		_arrow.rotation.y = _mark_age * 2.0
