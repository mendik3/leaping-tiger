class_name GolfFuRice
extends GolfFuGimmick
## Sticky rice (glossary: Sticky rice; docs/golf-fu-course.md, Lacquer ice and
## sticky rice): white paste patches. A ball rolling into one keeps
## Rules.GOLF_FU_RICE_KEEP of its speed at once, then rolls at
## GOLF_FU_RICE_FRICTION times the felt's drag (it stops within about half a
## metre); struck out of it, it leaves at GOLF_FU_RICE_PACE. Fighters in it
## walk at GOLF_FU_RICE_WALK and can't sprint. Hole data "rice": [[s from,
## s to, across from, across to], ...] (GolfFuZones). Its look:
## arena_views/golf_fu/rice.gd. Events: golf_fu_rice_squelch (x, z, speed).

## Fighter ids whose balls are in the rice (on the ground), in the order they
## went in: entering is the moment the paste grabs it.
var stuck: Dictionary = {}
## Fighter ids whose ball was struck out of the rice and has not left it yet:
## it rolls out at its 0.6x pace, the rice's drag not holding it again.
var leaving: Dictionary = {}
## Fighter id -> animal (GolfFuStrike.note_animals), so a bot's harder shot
## out of the rice stays a legal Swing.
var animals: Dictionary = {}


## test_rice: the plain test hole, a patch across the middle (s 40 to 46, the
## right half) and one across the whole width at s 60 to 63.
static func test_holes() -> Dictionary:
	return {"test_rice": GolfFuZones.test_hole("Sticky rice (test)",
		{"rice": [[40.0, 46.0, 0.0, 5.0], [60.0, 63.0]]})}


func resolve(spec: Dictionary) -> void:
	var zones: Array = []
	for entry: Array in spec.get(key, []):
		zones.append(GolfFuZones.zone(entry))
	spec["rice_zones"] = zones


static func in_rice(course: GolfFu, at: Vector2) -> bool:
	var spec := course.layout()
	return GolfFuZones.index_at(spec, spec.get("rice_zones", []), at) >= 0


func after_roll(course: GolfFu, sim: RoundSim, id: int, shot: GongBall) -> void:
	var at := Vector2(shot.pos.x, shot.pos.z)
	if not GolfFuZones.grounded(shot) or not in_rice(course, at):
		stuck.erase(id)
		leaving.erase(id)
		return
	if leaving.has(id):
		# Give back what the rice's drag took this tick beyond the felt's.
		var flat := Vector2(shot.vel.x, shot.vel.z)
		if not flat.is_zero_approx():
			flat += flat.normalized() * Rules.GONG_BALL_FRICTION * (Rules.GOLF_FU_RICE_FRICTION - 1.0) * Rules.DT
			shot.vel.x = flat.x
			shot.vel.z = flat.y
		else:
			leaving.erase(id)
	if stuck.has(id):
		return
	stuck[id] = true
	var speed := Vector2(shot.vel.x, shot.vel.z).length()
	shot.vel.x *= Rules.GOLF_FU_RICE_KEEP
	shot.vel.z *= Rules.GOLF_FU_RICE_KEEP
	if speed > Rules.GOLF_FU_RICE_SQUELCH_SPEED:
		sim.events.append({"t": "golf_fu_rice_squelch", "x": at.x, "z": at.y, "speed": speed})


func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	return Rules.GOLF_FU_RICE_FRICTION if in_rice(course, at) else 1.0


func struck(course: GolfFu, _sim: RoundSim, id: int, shot: GongBall) -> void:
	if in_rice(course, Vector2(shot.pos.x, shot.pos.z)):
		shot.vel.x *= Rules.GOLF_FU_RICE_PACE
		shot.vel.z *= Rules.GOLF_FU_RICE_PACE
		stuck[id] = true  # still in it: no second grab on the way out
		leaving[id] = true


func walk_mult(course: GolfFu, _id: int, pos: Vector3) -> float:
	return Rules.GOLF_FU_RICE_WALK if in_rice(course, Vector2(pos.x, pos.z)) else 1.0


func sprint_ok(course: GolfFu, _id: int, pos: Vector3) -> bool:
	return not in_rice(course, Vector2(pos.x, pos.z))


func round_step(_course: GolfFu, sim: RoundSim) -> void:
	GolfFuStrike.note_animals(sim, animals)


## Bots: struck out of rice the ball leaves slower, so swing that much harder.
func bot_shot(course: GolfFu, id: int, ball: Vector2, _aim: Vector2, charge: float) -> Dictionary:
	if not in_rice(course, ball):
		return {}
	# Harder, never quite a full charge (a bot holds that for ever), and clear
	# of the projectile window (a Swing let go there fires instead).
	var hard := minf(charge / Rules.GOLF_FU_RICE_PACE, maxf(charge, Rules.GOLF_FU_BOT_CHARGE_MAX))
	return {"charge": GolfFuStrike.out_of_window(animals[id], hard) if animals.has(id) else hard}


func leave(id: int) -> void:
	stuck.erase(id)
	leaving.erase(id)
	animals.erase(id)


func to_array() -> Array:
	return []
