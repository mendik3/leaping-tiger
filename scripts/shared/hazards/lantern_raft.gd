extends Hazard
## Lantern Raft: a rocking deck. The raft tips toward the side with more weight
## on it, and a tipped deck pushes every standing fighter downhill.
##
## The tilt is round-time state: round_step() (server only) eases it toward the
## fighters' weighted centre, and to_array() sends the exact floats to clients,
## whose own fighter then drifts with the same tilt during prediction. Because
## the tilt moves at a limited rate (RAFT_TILT_RATE), the client replaying a few
## ticks with the latest tilt is off by at most a few millimetres.

## Lean of the deck: points downhill (toward the heavy side), length 0 (level)
## to 1 (full tilt).
var tilt: Vector2 = Vector2.ZERO


func drift(_pos: Vector3) -> Vector2:
	return tilt * Rules.RAFT_DRIFT_MAX


func round_step(sim: RoundSim) -> void:
	tilt = tilt.move_toward(target_tilt(sim), Rules.RAFT_TILT_RATE * Rules.DT)


## Where the deck wants to lean with the fighters standing on it now: their
## weighted centre (the raft's own ballast sitting at the middle), scaled so an
## offset of RAFT_FULL_TILT_FRAC of the arena radius tips it fully.
func target_tilt(sim: RoundSim) -> Vector2:
	var moment := Vector2.ZERO
	var mass := Rules.RAFT_BALLAST
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > 0.0:
			continue
		var w := f.stat("weight")
		moment += Vector2(f.pos.x, f.pos.z) * w
		mass += w
	var centre := moment / mass
	var full := maxf(0.01, sim.arena_radius * Rules.RAFT_FULL_TILT_FRAC)
	return (centre / full).limit_length(1.0)


func to_array() -> Array:
	return [tilt.x, tilt.y]


func apply_array(a: Array) -> void:
	if a.size() >= 2:
		tilt = Vector2(float(a[0]), float(a[1]))
