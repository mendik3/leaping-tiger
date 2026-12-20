class_name GolfFuLacquer
extends GolfFuGimmick
## Lacquer (glossary: Lacquer; docs/golf-fu-course.md, Lacquer ice and sticky
## rice): polished red floor. Balls roll at Rules.GOLF_FU_LACQUER_FRICTION of
## the felt's drag; fighters skid (their walk follows the stick over
## GOLF_FU_LACQUER_GRIP s, Fighter._slip through Hazard.grip) and knockback
## slides GOLF_FU_LACQUER_KNOCK times as far. All pure functions of where
## something is; the only state is each fighter's animal, for the bots. Hole data "lacquer": [[s from, s to, across from,
## across to], ...] (across optional: the whole width; GolfFuZones). Its look:
## arena_views/golf_fu/lacquer.gd.


## Fighter id -> animal (GolfFuStrike.note_animals), so a bot's softened
## putt stays a legal Swing.
var animals: Dictionary = {}


## test_lacquer: the plain test hole, lacquered from s 30 to 70 across the
## whole width.
static func test_holes() -> Dictionary:
	return {"test_lacquer": GolfFuZones.test_hole("Lacquer (test)", {"lacquer": [[30.0, 70.0]]})}


func resolve(spec: Dictionary) -> void:
	var zones: Array = []
	for entry: Array in spec.get(key, []):
		zones.append(GolfFuZones.zone(entry))
	spec["lacquer_zones"] = zones


## Whether this spot is lacquered.
static func on(course: GolfFu, at: Vector2) -> bool:
	var spec := course.layout()
	return GolfFuZones.index_at(spec, spec.get("lacquer_zones", []), at) >= 0


func ball_drag_mult(course: GolfFu, at: Vector2) -> float:
	return Rules.GOLF_FU_LACQUER_FRICTION if on(course, at) else 1.0


func grip(course: GolfFu, _id: int, pos: Vector3) -> float:
	return Rules.GOLF_FU_WALK / Rules.GOLF_FU_LACQUER_GRIP if on(course, Vector2(pos.x, pos.z)) else 0.0


func friction_mult(course: GolfFu, pos: Vector3) -> float:
	return 1.0 / Rules.GOLF_FU_LACQUER_KNOCK if on(course, Vector2(pos.x, pos.z)) else 1.0


func round_step(_course: GolfFu, sim: RoundSim) -> void:
	GolfFuStrike.note_animals(sim, animals)


func leave(id: int) -> void:
	animals.erase(id)


## Bots putt softer from the lacquer (kept a Swing that plays the ball: clear
## of the projectile window, where a Swing fires instead).
func bot_shot(course: GolfFu, id: int, ball: Vector2, _aim: Vector2, charge: float) -> Dictionary:
	if not on(course, ball):
		return {}
	var soft := charge * Rules.GOLF_FU_LACQUER_BOT_PACE
	return {"charge": GolfFuStrike.out_of_window(animals[id], soft) if animals.has(id) else soft}
