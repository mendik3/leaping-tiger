class_name GolfFuCarry
extends GolfFuGimmick
## Carry zones (docs/golf-fu-course.md, Carry the ball): in one, walking over
## your own ball (resting, or slower than Rules.GOLF_FU_CARRY_PICKUP m/s)
## picks it up, and it rides in your arms (ball_step). Carrying, you walk at
## GOLF_FU_CARRY_WALK with no sprint (walk_mult, sprint_ok). Starting a Swing
## or a Combo hit sets it down in front of you (so the Swing then plays it);
## Dodge and Parry keep it. Any hit (knocked back, stunned, out) knocks it
## loose at your feet at GOLF_FU_CARRY_KNOCK m/s along the knock. Leaving the
## zone sets it down in front of you, where you left (at your feet if that
## is off the floor). Own ball only.
## Hole data "carry": [[s from, s to, across from, across to, bots carry
## (optional, true)], ...] (path coordinates). A zone with bots carry false
## (River Festival's, where bots putt onto the boats) gets no say in bots'
## play: a bot that picked its ball up there just plays it. Its look: arena_views/golf_fu/carry.gd.

## Fighter ids carrying their ball, in the order they picked it up.
var carriers: Array[int] = []


## test_carry: the U of proving_ground with a carry zone on its first Leg.
static func test_holes() -> Dictionary:
	return {"test_carry": {"title": "Carry zone (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"carry": [[12.0, 33.0, -5.0, 5.0]]}}


## The zone this spot is in (its index in the data), or -1.
static func zone_at(spec: Dictionary, at: Vector2) -> int:
	var zones: Array = spec.get("carry", [])
	if zones.is_empty():
		return -1
	var pc := GolfFuPath.path_coords(spec, at)
	for i in zones.size():
		var z: Array = zones[i]
		if pc.x >= float(z[0]) and pc.x <= float(z[1]) and pc.y >= minf(float(z[2]), float(z[3])) \
				and pc.y <= maxf(float(z[2]), float(z[3])):
			return i
	return -1


func carrying(id: int) -> bool:
	return carriers.has(id)


## Whether a fighter in this state lets go of a carried ball: struck or out
## (knocked loose), or starting to strike (set down in front).
static func _lets_go(f: Fighter) -> int:
	if not f.is_in() or f.state in [Fighter.State.KNOCKBACK, Fighter.State.FALLING, Fighter.State.OUT,
			Fighter.State.LEDGE] or f.parry_stun_left > 0.0:
		return 2  # knocked loose
	if f.state in [Fighter.State.CHARGING, Fighter.State.SWING, Fighter.State.COMBO, Fighter.State.SIGNATURE,
			Fighter.State.PROJECTILE, Fighter.State.FLASH_CUT]:
		return 1  # set down to play it
	return 0


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	for id: int in carriers.duplicate():
		var f: Fighter = sim.fighters.get(id)
		var shot := course.ball_for(id)
		if f == null or shot == null:
			carriers.erase(id)
			continue
		var at := Vector2(f.pos.x, f.pos.z)
		var how := _lets_go(f)
		if how == 0 and zone_at(spec, at) < 0:
			how = 3  # out of the zone: set down where it left
		if how == 0:
			continue
		carriers.erase(id)
		var spot := at
		var vel := Vector2.ZERO
		if how == 1 or how == 3:
			var ahead := at + f.facing * (f.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.GOLF_FU_CARRY_SET_GAP)
			if course.on_floor(ahead, Rules.GOLF_FU_HALF.y, Rules.GONG_BALL_RADIUS):
				spot = ahead
		elif how == 2:
			var knock := Vector2(f.vel.x, f.vel.z)
			vel = knock.normalized() * Rules.GOLF_FU_CARRY_KNOCK if knock.length() > 0.1 else Vector2.ZERO
		shot.pos = Vector3(spot.x, 0.0, spot.y)
		shot.vel = Vector3(vel.x, 0.0, vel.y)
		sim.events.append({"t": "golf_fu_carry_drop", "id": id, "x": spot.x, "z": spot.y, "knocked": how == 2})
	for id: int in sim.fighters:
		if carriers.has(id):
			continue
		var f: Fighter = sim.fighters[id]
		var shot := course.ball_for(id)
		if shot == null or course.is_lost(id) or f.state != Fighter.State.NORMAL or not f.is_in() or f.pos.y > 0.05:
			continue
		var at := Vector2(f.pos.x, f.pos.z)
		var ball := Vector2(shot.pos.x, shot.pos.z)
		if shot.pos.y > 0.05 or Vector2(shot.vel.x, shot.vel.z).length() >= Rules.GOLF_FU_CARRY_PICKUP \
				or at.distance_to(ball) > f.stat("radius") + Rules.GONG_BALL_RADIUS:
			continue
		if zone_at(spec, at) < 0 or zone_at(spec, ball) < 0:
			continue
		carriers.append(id)
		sim.events.append({"t": "golf_fu_carry_pickup", "id": id, "x": ball.x, "z": ball.y})


## A carried ball rides in its fighter's arms.
func ball_step(_course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> bool:
	if not carriers.has(id):
		return false
	var f: Fighter = sim.fighters.get(id)
	if f == null:
		return false
	shot.pos = Vector3(f.pos.x, f.pos.y + Rules.GOLF_FU_CARRY_HEIGHT, f.pos.z)
	shot.vel = Vector3(f.vel.x, 0.0, f.vel.z)
	return true


## Struck in the arms anyhow (it should not be): it is played from there.
func struck(_course: GolfFu, _sim: RoundSim, id: int, shot: GongBall) -> void:
	if carriers.has(id):
		carriers.erase(id)
		shot.pos.y = 0.0


func walk_mult(_course: GolfFu, id: int, _pos: Vector3) -> float:
	return Rules.GOLF_FU_CARRY_WALK if carriers.has(id) else 1.0


func sprint_ok(_course: GolfFu, id: int, _pos: Vector3) -> bool:
	return not carriers.has(id)


func leave(id: int) -> void:
	carriers.erase(id)


## Bots: their ball at rest in a carry zone with its top end ahead is picked
## up, carried up the middle and set down past the top.
func bot_shot(course: GolfFu, id: int, ball: Vector2, _aim: Vector2, _charge: float) -> Dictionary:
	if not _bots_carry(course.layout(), ball):
		return {}
	return {"wait": true} if carriers.has(id) or _to_carry(course, ball) >= 0 else {}


## Whether bots carry in the zone at this spot (none there: no say).
static func _bots_carry(spec: Dictionary, at: Vector2) -> bool:
	var zone := zone_at(spec, at)
	if zone < 0:
		return true
	var z: Array = spec["carry"][zone]
	return bool(z[4]) if z.size() > 4 else true


func bot_goal(course: GolfFu, id: int, _at: Vector2, to: Vector2) -> Vector2:
	var spec := course.layout()
	var shot := course.ball_for(id)
	if shot == null:
		return to
	var ball := Vector2(shot.pos.x, shot.pos.z)
	if not _bots_carry(spec, ball):
		return to
	if carriers.has(id):
		var zone := zone_at(spec, ball)
		if zone < 0:
			return to
		var z: Array = spec["carry"][zone]
		return GolfFuPath.path_point(spec, float(z[1]) + Rules.GONG_BALL_RADIUS + 1.0, 0.0)
	if Vector2(shot.vel.x, shot.vel.z).length() < Rules.GOLF_FU_CARRY_PICKUP and _to_carry(course, ball) >= 0:
		return ball
	return to


## The zone a ball here is worth carrying up (its top still ahead), or -1.
func _to_carry(course: GolfFu, ball: Vector2) -> int:
	var spec := course.layout()
	var zone := zone_at(spec, ball)
	if zone < 0:
		return -1
	var top := float(spec["carry"][zone][1])
	return zone if top - course.progress_at(ball) > Rules.GONG_BALL_RADIUS + 0.5 else -1


func to_array() -> Array:
	return [carriers.duplicate()]


func apply_array(view: Array) -> void:
	carriers.clear()
	if not view.is_empty():
		for v: Variant in view[0]:
			carriers.append(int(v))
