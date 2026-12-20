class_name GolfFuTempleBells
extends GolfFuGimmick
## The temple bell (docs/golf-fu-course.md, Bell Temple): a great bronze bell
## hung in a frame, solid to fighters and balls. A fighter knocked into it at
## GOLF_FU_BELL_KNOCK m/s or more (walking never rings it) rings it: a BOOM
## that gives every ball resting within GOLF_FU_BELL_RADIUS m a push of
## GOLF_FU_BELL_SHAKE m/s, each ball's way drawn in turn (by fighter id) from
## a generator seeded from the Round. The fighter knocked into it is Stunned
## GOLF_FU_BELL_STUN s (Fighter.stun). Then it rests GOLF_FU_BELL_COOLDOWN s.
## Nearby fighters only hear it.
## Hole data "temple_bells": [[s, across], ...]. Resolved:
## spec["temple_bells_at"], {at, along} each (along: the frame's beam).
## State: when each bell may ring again, each knocked fighter's flat
## velocity at the end of the last tick (a knock into the bell is stopped by it inside
## Fighter.step before round_step sees it), and the generator.
## Look: arena_views/golf_fu/temple_bells.gd.

## Per bell: fight_time from which it may ring again.
var ready_at: Array[float] = []
## Fighter id -> its flat velocity (x, z) at the end of the last tick.
var last_vel: Dictionary = {}
var rng := RandomNumberGenerator.new()


## test_temple_bells: a straight hole with the bell off centre half way.
static func test_holes() -> Dictionary:
	return {"test_temple_bells": {"title": "Temple bell (test)",
		"path": [Vector2(-40, 0), Vector2(40, 0)], "width": 6.0, "bend": 8.0, "heights": [0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(74, 0)},
		"temple_bells": [[36.0, 2.4]]}}


func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("temple_bells", []):
		var s := float(entry[0])
		out.append({"at": GolfFuPath.path_point(spec, s, float(entry[1])), "along": GolfFuPath.path_at(spec, s)[1]})
	spec["temple_bells_at"] = out


static func bells(spec: Dictionary) -> Array:
	return spec.get("temple_bells_at", [])


## The generator is seeded from the Round itself: the hole and who plays it,
## the same on every peer.
func setup(course: GolfFu, sim: RoundSim) -> void:
	ready_at.clear()
	for b: Dictionary in bells(course.layout()):
		ready_at.append(0.0)
	last_vel.clear()
	var ids: Array = sim.fighters.keys()
	ids.sort()
	rng.seed = hash([course.arena_id, ids])


## The frame's posts of bell b, either side of it along the path.
static func posts(b: Dictionary) -> Array[Vector2]:
	var at: Vector2 = b["at"]
	var along: Vector2 = b["along"]
	return [at - along * Rules.GOLF_FU_BELL_POSTS, at + along * Rules.GOLF_FU_BELL_POSTS]


func solids(course: GolfFu, _t: float, out: Array) -> void:
	var list := bells(course.layout())
	for i in list.size():
		var b: Dictionary = list[i]
		out.append(GolfFuSolids.disc(b["at"], Rules.GOLF_FU_BELL_SOLID, INF, Vector2.ZERO, key, i))
		for p: Vector2 in posts(b):
			out.append(GolfFuSolids.disc(p, Rules.GOLF_FU_BELL_POST, INF, Vector2.ZERO, key, i))


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var list := bells(course.layout())
	var t := sim.fight_time
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var was: Vector2 = last_vel.get(id, Vector2.ZERO)
		if not f.is_in() or f.pos.y > Rules.GOLF_FU_BELL_TOP:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		for i in list.size():
			var c: Vector2 = (list[i] as Dictionary)["at"]
			var gap := p.distance_to(c) - Rules.GOLF_FU_BELL_SOLID - f.stat("radius")
			if gap > Rules.GOLF_FU_STRIKE_MARGIN + was.length() * Rules.DT:
				continue
			if was.dot(p.direction_to(c)) < Rules.GOLF_FU_BELL_KNOCK or t < ready_at[i] - 0.0001:
				continue
			_boom(course, sim, i, id)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		# Only a knock counts (walking never rings it): the bell may stop the
		# knock outright inside Fighter.step, so it is judged from this.
		last_vel[id] = Vector2(f.vel.x, f.vel.z) if f.state == Fighter.State.KNOCKBACK else Vector2.ZERO


## Bell i rings (struck by fighter `by`): every ball at rest within reach
## is shaken loose, in fighter-id order.
func _boom(course: GolfFu, sim: RoundSim, i: int, by: int) -> void:
	var c: Vector2 = (bells(course.layout())[i] as Dictionary)["at"]
	ready_at[i] = sim.fight_time + Rules.GOLF_FU_BELL_COOLDOWN
	sim.events.append({"t": "golf_fu_temple_bells_boom", "i": i, "by": by, "x": c.x, "z": c.y})
	if sim.fighters.has(by):
		(sim.fighters[by] as Fighter).stun(Rules.GOLF_FU_BELL_STUN)  # rung like a bell itself
	var ids: Array = course.balls.keys()
	ids.sort()
	for id: int in ids:
		var shot: GongBall = course.balls[id]
		var at := Vector2(shot.pos.x, shot.pos.z)
		if course.is_lost(id) or shot.pos.y > 0.01 or Vector2(shot.vel.x, shot.vel.z).length() >= Rules.GOLF_FU_BELL_REST \
				or at.distance_to(c) > Rules.GOLF_FU_BELL_RADIUS:
			continue
		var way := Vector2.from_angle(rng.randf() * TAU)
		shot.vel.x = way.x * Rules.GOLF_FU_BELL_SHAKE
		shot.vel.z = way.y * Rules.GOLF_FU_BELL_SHAKE
		sim.events.append({"t": "golf_fu_temple_bells_jolt", "i": i, "id": id, "x": at.x, "z": at.y})


func leave(id: int) -> void:
	last_vel.erase(id)


func to_array() -> Array:
	return [ready_at.duplicate()]


func apply_array(view: Array) -> void:
	if view.size() >= 1:
		ready_at.assign(view[0])
