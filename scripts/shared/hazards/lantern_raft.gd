extends Hazard
## Lantern Raft: a rocking deck that tips toward the side with more weight.
##
## The server works out the tilt in round_step() from where every grounded
## fighter stands (it looks at all fighters, so it is server only) and sends it
## in every snapshot. The movement hook drift() reads only that synced tilt, so
## the client predicts its own slide with the same value (ADR 0003). The tilt
## changes by at most RAFT_TILT_RATE per second, which keeps the difference
## between the tilt the client replays with and the one the server will use
## small enough not to notice.

## Points at the deck's low side; length 0..1 (1 = fully tipped).
var tilt: Vector2 = Vector2.ZERO


## Slide downhill, the same everywhere on the deck. Fighters keep their footing
## until the tilt passes RAFT_GRIP.
func drift(_pos: Vector3) -> Vector2:
	var amount := tilt.length()
	if amount <= Rules.RAFT_GRIP:
		return Vector2.ZERO
	var slide := (amount - Rules.RAFT_GRIP) / (1.0 - Rules.RAFT_GRIP) * Rules.RAFT_DRIFT_SPEED
	return tilt / amount * slide


func round_step(sim: RoundSim) -> void:
	tilt = tilt.move_toward(target_tilt(sim), Rules.RAFT_TILT_RATE * Rules.DT)


## Where the deck wants to lean now: toward the weight-weighted centre of the
## grounded fighters, plus the sway.
func target_tilt(sim: RoundSim) -> Vector2:
	var centre := Vector2.ZERO
	var total := 0.0
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.RAFT_GROUNDED_Y:
			continue
		var w := f.stat("weight")
		centre += Vector2(f.pos.x, f.pos.z) * w
		total += w
	var target := sway(sim.fight_time)
	if total > 0.0:
		target += centre / total / maxf(sim.arena_radius, 0.001) * Rules.RAFT_TILT_GAIN
	return target.limit_length(1.0)


## The empty deck's gentle rocking on the water, from fight_time alone.
static func sway(fight_time: float) -> Vector2:
	var phase := TAU * fight_time / Rules.RAFT_SWAY_PERIOD
	return Vector2(sin(phase), sin(phase / Rules.RAFT_SWAY_Z_RATIO + Rules.RAFT_SWAY_Z_PHASE)) * Rules.RAFT_SWAY


func to_array() -> Array:
	return [tilt.x, tilt.y]


func apply_array(a: Array) -> void:
	tilt = Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
