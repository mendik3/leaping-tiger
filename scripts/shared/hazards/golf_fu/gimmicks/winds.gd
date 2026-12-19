class_name GolfFuWinds
extends GolfFuGimmick
## The Wind dragon (docs/golf-fu-course.md): a jade cloud-dragon beside a
## Plank inhales (its Telegraph, Rules.GOLF_FU_WIND_WARN s) and then breathes
## a gust (GOLF_FU_WIND_GUST s) across a zone, every GOLF_FU_WIND_CYCLE s, a
## pure function of the clock (no state). In a gust, a ball on the ground in
## the zone gains GOLF_FU_WIND_PUSH m/s per s across it (round_step, before
## balls roll); a fighter there drifts GOLF_FU_WIND_DRIFT m/s (fighter_drift,
## inside Fighter.step).
## Hole data "winds": [[where, side, phase], ...]:
## - where: an int, the index of a "bridges" entry (its void span is the
##   zone, the Plank's full width), or [s from, s to, across from, across to],
##   a patch of the band.
## - side: +1 blows toward the right of the Plank's a-to-b way (or of the
##   path's way), -1 toward the left. The dragon sits on the other side.
## - phase: s into the cycle at fight time 0.
## Its look: arena_views/golf_fu/winds.gd.


## test_winds: the U of proving_ground with a Plank across its gap and the
## dragon breathing across the Plank.
static func test_holes() -> Dictionary:
	return {"test_winds": {"title": "Wind dragon (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"bridges": [[35.0, 84.133, 1.4, "plank"]],
		"winds": [[0, 1.0, 0.0]]}}


## Each wind's zone, resolved: spec["wind_zones"] = [{"kind": "plank" or
## "band", "push": Vector2 (unit), "phase", "piece": the Plank (plank), "s0",
## "s1", "c0", "c1" (band), "mouth": where the dragon breathes from (x, z)}].
func resolve(spec: Dictionary) -> void:
	var zones := []
	var planks := []
	for entry: Array in spec.get("bridges", []):
		planks.append(GolfFuFloor.strip(spec, "bridges", String(entry[3]) if entry.size() > 3 else "bridge",
			float(entry[0]), float(entry[1]), float(entry[2]), false, false))
	for entry: Array in spec.get("winds", []):
		var side := signf(float(entry[1])) if float(entry[1]) != 0.0 else 1.0
		var zone := {"phase": float(entry[2]) if entry.size() > 2 else 0.0}
		if entry[0] is Array:
			var r: Array = entry[0]
			zone["kind"] = "band"
			zone["s0"] = float(r[0])
			zone["s1"] = float(r[1])
			zone["c0"] = minf(float(r[2]), float(r[3]))
			zone["c1"] = maxf(float(r[2]), float(r[3]))
			var mid := (float(zone["s0"]) + float(zone["s1"])) * 0.5
			var d: Vector2 = GolfFuPath.path_at(spec, mid)[1]
			zone["push"] = Vector2(-d.y, d.x) * side
			zone["mouth"] = GolfFuPath.path_point(spec, mid, float(zone["c0"] if side > 0.0 else zone["c1"]) - side * 4.0)
		else:
			var piece: Dictionary = planks[int(entry[0])]
			zone["kind"] = "plank"
			zone["piece"] = piece
			var dir: Vector2 = piece["dir"]
			zone["push"] = dir.orthogonal() * -side  # orthogonal() is the left of a-to-b
			var mid := (piece["a"] as Vector2).lerp(piece["b"], (float(piece["t0"]) + float(piece["t1"])) * 0.5)
			zone["mouth"] = mid - (zone["push"] as Vector2) * (float(piece["half"]) + 4.0)
		zones.append(zone)
	spec["wind_zones"] = zones


## Where in its cycle a wind is at time t (0 .. GOLF_FU_WIND_CYCLE): the
## inhale from 0, the gust from GOLF_FU_WIND_WARN, then calm.
static func cycle_at(zone: Dictionary, t: float) -> float:
	return fposmod(t + float(zone["phase"]), Rules.GOLF_FU_WIND_CYCLE)


## How far through its inhale (0..1, 0 when not inhaling).
static func inhale(zone: Dictionary, t: float) -> float:
	var c := cycle_at(zone, t)
	return c / Rules.GOLF_FU_WIND_WARN if c < Rules.GOLF_FU_WIND_WARN else 0.0


## Whether the gust blows at time t.
static func gusting(zone: Dictionary, t: float) -> bool:
	var c := cycle_at(zone, t)
	return c >= Rules.GOLF_FU_WIND_WARN and c < Rules.GOLF_FU_WIND_WARN + Rules.GOLF_FU_WIND_GUST


## Seconds from t until the next gust blows (0 while it blows; its inhale
## still counts as calm).
static func calm_left(zone: Dictionary, t: float) -> float:
	var c := cycle_at(zone, t)
	if c < Rules.GOLF_FU_WIND_WARN:
		return Rules.GOLF_FU_WIND_WARN - c
	if c < Rules.GOLF_FU_WIND_WARN + Rules.GOLF_FU_WIND_GUST:
		return 0.0
	return Rules.GOLF_FU_WIND_CYCLE - c + Rules.GOLF_FU_WIND_WARN


## Whether a spot is in a wind's zone: on the Plank over its void span, or
## in the band patch.
static func in_zone(spec: Dictionary, zone: Dictionary, at: Vector2) -> bool:
	if String(zone["kind"]) == "plank":
		var piece: Dictionary = zone["piece"]
		if GolfFuFloor.room_on(piece, at) < -Rules.GONG_BALL_RADIUS:
			return false
		var u := GolfFuFloor.along(piece, at)
		return u >= float(piece["t0"]) and u <= float(piece["t1"])
	var pc := GolfFuPath.path_coords(spec, at)
	return pc.x >= float(zone["s0"]) and pc.x <= float(zone["s1"]) and pc.y >= float(zone["c0"]) \
		and pc.y <= float(zone["c1"])


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	for zone: Dictionary in spec.get("wind_zones", []):
		if not gusting(zone, sim.fight_time):
			continue
		var push: Vector2 = zone["push"]
		for id: int in course.balls:
			var shot: GongBall = course.balls[id]
			if course.is_lost(id) or shot.pos.y > 0.05 or not in_zone(spec, zone, Vector2(shot.pos.x, shot.pos.z)):
				continue
			# Only its speed across is capped: a putt along the Plank keeps its pace.
			var v := Vector2(shot.vel.x, shot.vel.z)
			var across := minf(v.dot(push) + Rules.GOLF_FU_WIND_PUSH * Rules.DT, Rules.GOLF_FU_WIND_BALL_MAX)
			v += push * (across - v.dot(push)) if across > v.dot(push) else Vector2.ZERO
			shot.vel.x = v.x
			shot.vel.z = v.y


func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	var spec := course.layout()
	var out := Vector2.ZERO
	for zone: Dictionary in spec.get("wind_zones", []):
		if pos.y < Rules.SWING_MAX_HEIGHT_DIFF and gusting(zone, course.clock) and in_zone(spec, zone, Vector2(pos.x, pos.z)):
			out += (zone["push"] as Vector2) * Rules.GOLF_FU_WIND_DRIFT
	return out


## Bots take a windy Plank only when the calm left covers the walk over its
## void span (at a walk, with GOLF_FU_WIND_BOT_SLACK to spare) and no rival is
## on it; once on, they keep going.
func bot_keep_off(course: GolfFu, _id: int, at: Vector2, rivals: Array) -> Array:
	var out := []
	var spec := course.layout()
	var floors: Array = spec["floors"]
	for zone: Dictionary in spec.get("wind_zones", []):
		if String(zone["kind"]) != "plank":
			continue
		var piece: Dictionary = zone["piece"]
		var k := -1
		for i in floors.size():
			var other: Dictionary = floors[i]
			if String(other["family"]) == "bridges" and (other["a"] as Vector2).is_equal_approx(piece["a"]) \
					and (other["b"] as Vector2).is_equal_approx(piece["b"]):
				k = i
		if k < 0 or GolfFuFloor.room_on(piece, at) >= 0.0:
			continue
		var cross := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"]) / Rules.GOLF_FU_WALK \
			+ Rules.GOLF_FU_WIND_BOT_SLACK
		var keep := calm_left(zone, course.clock) < cross
		for spot: Vector2 in rivals:
			if GolfFuFloor.room_on(piece, spot) >= 0.0 and GolfFuPath.edge_room(spec, spot) < 0.0:
				keep = true
		if keep:
			out.append(k)
	return out
