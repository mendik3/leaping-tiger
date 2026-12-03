extends Hazard
## Volcano Rim: glowing lava cracks at fixed spots (Rules.LAVA_CRACKS). A
## fighter standing on a crack loses Balance steadily, faster while the cracks
## pulse bright, so the next hit launches them further. Being knocked across a
## crack costs only a tick or two, and a fighter in the air is safe.
##
## Balance is decided by the server (ADR 0003), so this is all round_step();
## the movement hooks stay the plain ones. The drain depends only on positions
## and fight_time, never on randomness.

## Fighter id -> whether it stood on a crack last tick (for the "lava" event).
var _on_crack: Dictionary = {}


## Every crack as straight pieces: [[a: Vector2, b: Vector2], ...] in (x, z).
static func segments() -> Array:
	var out: Array = []
	for crack: Array in Rules.LAVA_CRACKS:
		for i in crack.size() - 1:
			out.append([crack[i] as Vector2, crack[i + 1] as Vector2])
	return out


## Distance (m) from a point on the ground (x, z) to the nearest crack line.
static func distance_to_crack(p: Vector2) -> float:
	var best := INF
	for seg: Array in segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * u))
	return best


static func is_on_crack(pos: Vector3) -> bool:
	return distance_to_crack(Vector2(pos.x, pos.z)) <= Rules.LAVA_CRACK_HALF_WIDTH


## The cracks' glow cycle: 0 at the dim low, 1 at the bright peak.
static func pulse(fight_time: float) -> float:
	var s := 0.5 - 0.5 * cos(TAU * fight_time / Rules.LAVA_PULSE_PERIOD)
	return s * s


## Balance lost per second standing on a crack at this moment of the fight.
static func drain_rate(fight_time: float) -> float:
	return lerpf(Rules.LAVA_DRAIN, Rules.LAVA_PEAK_DRAIN, pulse(fight_time))


## Standing on a crack: still in the round and on the ground, not flying up.
static func burns(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.LAVA_GROUND_HEIGHT and f.vel.y <= 0.0 \
		and is_on_crack(f.pos)


func round_step(sim: RoundSim) -> void:
	var amount := drain_rate(sim.fight_time) * Rules.DT
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var on := burns(f)
		if on:
			f.drain_balance(amount)
			if not bool(_on_crack.get(id, false)):
				sim.events.append({"t": "lava", "id": id, "x": f.pos.x, "z": f.pos.z})
		_on_crack[id] = on
