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
##
## Cargo crates sit on the deck (LooseProps, Rules.RAFT_CRATE_*). They start
## balanced, count toward the tilt like light fighters, slide downhill once the
## deck tips, and a Swing can shove one overboard, leaving the deck heavier on
## the other side. They are moved by the server only and reach the client in
## the same snapshot array as the tilt. A fighter dashing through a crate
## awakens it (LooseProps "roll", Rules.RAFT_CRATE_WAKE_*): a jade-glowing battering
## ram that slides hard at the dasher's nearest opponent.

## Points at the deck's low side; length 0..1 (1 = fully tipped).
var tilt: Vector2 = Vector2.ZERO
var crates := LooseProps.new(Rules.RAFT_CRATE_SPOTS)


func _init() -> void:
	crates.kind = "crate"
	crates.radius = Rules.RAFT_CRATE_RADIUS
	crates.mass = Rules.RAFT_CRATE_MASS
	crates.friction = Rules.RAFT_CRATE_FRICTION
	crates.drift_mult = Rules.RAFT_CRATE_DRIFT
	# Awakened by a dash through it: a jade-glowing battering ram.
	crates.wake_mode = "roll"
	crates.wake_speed = Rules.RAFT_CRATE_WAKE_SPEED
	crates.wake_turn = Rules.RAFT_CRATE_WAKE_TURN
	crates.wake_time = Rules.RAFT_CRATE_WAKE_TIME
	crates.wake_knock = Rules.RAFT_CRATE_WAKE_KNOCK
	crates.wake_drain = Rules.RAFT_CRATE_WAKE_DRAIN


## Slide downhill, the same everywhere on the deck. Fighters keep their footing
## until the tilt passes RAFT_GRIP.
func drift(_pos: Vector3) -> Vector2:
	var amount := tilt.length()
	if amount <= Rules.RAFT_GRIP:
		return Vector2.ZERO
	var slide := (amount - Rules.RAFT_GRIP) / (1.0 - Rules.RAFT_GRIP) * Rules.RAFT_DRIFT_SPEED
	return tilt / amount * slide


func round_step(sim: RoundSim) -> void:
	crates.step(sim, self)
	tilt = tilt.move_toward(target_tilt(sim), Rules.RAFT_TILT_RATE * Rules.DT)


func wake_spots() -> Array[Vector2]:
	return crates.wake_spots()


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	return crates.kick(sim, by, reach, half_arc_deg, width, n, skip)


## Where the deck wants to lean now: toward the weight-weighted centre of the
## grounded fighters, plus the sway. The crates on the deck add their pull
## (weight times offset) without adding to the fighters' total, so the three
## of them, balanced, change nothing until one moves or goes overboard.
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
	for i in crates.count():
		if crates.is_on(i) and crates.height[i] <= Rules.RAFT_GROUNDED_Y:
			centre += crates.pos[i] * Rules.RAFT_CRATE_WEIGHT
	var target := sway(sim.fight_time)
	if centre.length_squared() > 0.0:
		target += centre / (total if total > 0.0 else 1.0) / maxf(sim.arena_radius, 0.001) * Rules.RAFT_TILT_GAIN
	return target.limit_length(1.0)


## The empty deck's gentle rocking on the water, from fight_time alone.
static func sway(fight_time: float) -> Vector2:
	var phase := TAU * fight_time / Rules.RAFT_SWAY_PERIOD
	return Vector2(sin(phase), sin(phase / Rules.RAFT_SWAY_Z_RATIO + Rules.RAFT_SWAY_Z_PHASE)) * Rules.RAFT_SWAY


## [tilt x, tilt z, then the crates (LooseProps.to_array)].
func to_array() -> Array:
	var a: Array = [tilt.x, tilt.y]
	a.append_array(crates.to_array())
	return a


func apply_array(a: Array) -> void:
	tilt = Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	crates.apply_array(a, 2)
