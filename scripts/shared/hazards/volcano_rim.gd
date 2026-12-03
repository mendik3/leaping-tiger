extends Hazard
## Volcano Rim: lava cracks. Standing on a crack drains balance, so a fighter
## who lingers there flies further from the next swing.
##
## Draining balance is a server-only effect (ADR 0003: balance is not
## predicted), so this hazard has no movement hooks and nothing to sync. It
## depends only on the fixed crack lines in Rules and on fight_time.

## Ids of fighters standing on a crack last tick, to send one "lava" event
## when a fighter steps onto one.
var _on_lava: Dictionary = {}


## Whether the point (x, z) of pos is on a crack.
static func on_crack(pos: Vector3) -> bool:
	return crack_distance(Vector2(pos.x, pos.z)) <= Rules.VOLCANO_CRACK_HALF_WIDTH


## Distance from p to the nearest crack line.
static func crack_distance(p: Vector2) -> float:
	var best := INF
	for crack: Array in Rules.VOLCANO_CRACKS:
		for i in crack.size() - 1:
			var a: Vector2 = crack[i]
			var b: Vector2 = crack[i + 1]
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## Whether the cracks are flaring at this fight time.
static func is_pulsing(fight_time: float) -> bool:
	return fmod(fight_time, Rules.VOLCANO_PULSE_PERIOD) >= Rules.VOLCANO_PULSE_PERIOD - Rules.VOLCANO_PULSE_TIME


## Balance drained per second on a crack at this fight time.
static func drain_rate(fight_time: float) -> float:
	var mult := Rules.VOLCANO_PULSE_MULT if is_pulsing(fight_time) else 1.0
	return Rules.VOLCANO_DRAIN_PER_SEC * mult


func round_step(sim: RoundSim) -> void:
	var amount := drain_rate(sim.fight_time) * Rules.DT
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var burning := f.is_in() and f.pos.y <= Rules.VOLCANO_GROUND_HEIGHT and on_crack(f.pos)
		if burning:
			f.drain_balance(amount)
			if not _on_lava.has(id):
				sim.events.append({"t": "lava", "id": id, "x": f.pos.x, "z": f.pos.z})
			_on_lava[id] = true
		else:
			_on_lava.erase(id)
