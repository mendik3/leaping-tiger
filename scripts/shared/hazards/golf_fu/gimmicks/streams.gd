class_name GolfFuStreams
extends GolfFuGimmick
## Stream channels (glossary: Stream channel; docs/golf-fu-course.md): running
## water along the fairway. The flow is a floor, not a brake: a ball on the
## ground in a stream never runs slower than its flow along it (eased in at
## GOLF_FU_STREAMS_GRIP; a struck ball keeps any extra pace), and fighters in
## it drift GOLF_FU_STREAMS_PUSH m/s downstream. A plain stream ends in its
## pool (a koi pond, GolfFuPonds): overshoot and it is Dunked.
## Pure functions of where things are: no state. Hole data "streams": [[s
## from, s to, across from, across to(, flow m/s)], ...] flowing from `s from`
## toward `s to` (GolfFuZones); the flow is GOLF_FU_STREAMS_SPEED unless the
## entry gives its own (a fast race, GOLF_FU_STREAMS_RACE, that boosts a ball
## on and need not end in a pool). Bots aim their putts clear of streams. Its
## look: arena_views/golf_fu/streams.gd.


## test_streams: the plain test hole with a stream along the first Leg's left
## side (s 12 to 44) pouring into a pond at s 46.
static func test_holes() -> Dictionary:
	return {"test_streams": GolfFuZones.test_hole("Stream channel (test)",
		{"streams": [[12.0, 44.0, -4.6, -2.4]], "ponds": [Vector3(46.0, -3.0, 2.0)]})}


func resolve(spec: Dictionary) -> void:
	var zones: Array = []
	var ways: Array = []
	var speeds: Array = []
	for entry: Array in spec.get(key, []):
		zones.append(GolfFuZones.zone(entry))
		ways.append(1.0 if float(entry[1]) >= float(entry[0]) else -1.0)
		speeds.append(float(entry[4]) if entry.size() > 4 else Rules.GOLF_FU_STREAMS_SPEED)
	spec["stream_zones"] = zones
	spec["stream_ways"] = ways
	spec["stream_speeds"] = speeds


## The flow (x z, its length the stream's m/s) of the stream this spot is in,
## or zero.
static func current_at(spec: Dictionary, at: Vector2) -> Vector2:
	var zones: Array = spec.get("stream_zones", [])
	if zones.is_empty():
		return Vector2.ZERO
	var pc := GolfFuPath.path_coords(spec, at)
	for i in zones.size():
		if GolfFuZones.has(zones[i] as Vector4, pc):
			return (GolfFuPath.path_at(spec, pc.x)[1] as Vector2) * float(spec["stream_ways"][i]) \
				* float(spec["stream_speeds"][i])
	return Vector2.ZERO


## The flow (unit, x z) of the stream this spot is in, or zero.
static func flow_at(spec: Dictionary, at: Vector2) -> Vector2:
	var zones: Array = spec.get("stream_zones", [])
	if zones.is_empty():
		return Vector2.ZERO
	var pc := GolfFuPath.path_coords(spec, at)
	for i in zones.size():
		if GolfFuZones.has(zones[i] as Vector4, pc):
			return (GolfFuPath.path_at(spec, pc.x)[1] as Vector2) * float(spec["stream_ways"][i])
	return Vector2.ZERO


func after_roll(course: GolfFu, _sim: RoundSim, _id: int, shot: GongBall) -> void:
	if not GolfFuZones.grounded(shot):
		return
	var current := current_at(course.layout(), Vector2(shot.pos.x, shot.pos.z))
	if current == Vector2.ZERO:
		return
	var speed := current.length()
	var flow := current / speed
	var v := Vector2(shot.vel.x, shot.vel.z)
	var along := v.dot(flow)
	if along < speed:
		v += flow * minf(speed - along, Rules.GOLF_FU_STREAMS_GRIP * Rules.DT)
		shot.vel.x = v.x
		shot.vel.z = v.y


func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	if pos.y > 0.001:
		return Vector2.ZERO
	return flow_at(course.layout(), Vector2(pos.x, pos.z)) * Rules.GOLF_FU_STREAMS_PUSH


## Bots: a putt whose line runs into a stream (from outside it) is moved
## across, away from the stream, until its line is clear.
func aim_goal(course: GolfFu, ball: Vector2, goal: Vector2) -> Vector2:
	var spec := course.layout()
	if flow_at(spec, ball) != Vector2.ZERO or not _crosses(spec, ball, goal):
		return goal
	var pc := GolfFuPath.path_coords(spec, goal)
	var w := GolfFuPath.width_at(spec, pc.x)
	for k in range(1, 12):
		for side: float in [1.0, -1.0]:
			var across := clampf(pc.y + side * k * 0.75, -w + 1.0, w - 1.0)
			var to := GolfFuPath.path_point(spec, pc.x, across)
			if not _crosses(spec, ball, to):
				return to
	return goal

## Bots (GolfFuGimmick.bot_shot): the putt turned onto aim_goal's line.
func bot_shot(course: GolfFu, _id: int, ball: Vector2, aim: Vector2, _charge: float) -> Dictionary:
	if aim.is_zero_approx():
		return {}
	return GolfFuZones.bot_aim(ball, aim, aim_goal(course, ball, GolfFuZones.bot_target(course, ball, aim)))



static func _crosses(spec: Dictionary, from: Vector2, to: Vector2) -> bool:
	var zones: Array = spec.get("stream_zones", [])
	var r := Rules.GONG_BALL_RADIUS
	var steps := maxi(1, ceili(from.distance_to(to) / 0.75))
	for k in steps + 1:
		var pc := GolfFuPath.path_coords(spec, from.lerp(to, float(k) / steps))
		for z: Vector4 in zones:
			if GolfFuZones.has(Vector4(z.x - r, z.y + r, z.z - r, z.w + r), pc):
				return true
	return false
