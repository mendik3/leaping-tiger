extends Hazard
## Hot Spring: steam vents. Each vent bursts on its own fixed schedule
## (Rules.VENT_PERIODS / VENT_OFFSETS), bubbling for VENT_WARN_TIME first. A
## fighter standing on a vent when it bursts is launched up with an outward
## push. Launching is server-only (round_step), so it reaches clients through
## snapshots like any knockback; the schedule below is a pure function of fight
## time, so the client draws the bubbling and steam from it without extra sync.
## No movement hooks: walking over a vent is plain ground.

## Small slack so a burst due at exactly a tick boundary is not missed by
## float drift in the summed fight time.
const _EPS := 0.0001

## Index of the last burst already fired, per vent (server state only).
var _fired: Array[int] = []


static func vent_count() -> int:
	return Rules.VENT_SPOTS.size()


## Vent centre on the ground.
static func vent_pos(i: int) -> Vector3:
	var p: Vector2 = Rules.VENT_SPOTS[i]
	return Vector3(p.x, 0.0, p.y)


## How many bursts vent i has had by this fight time (0 = none yet).
static func bursts_by(i: int, fight_time: float) -> int:
	var first := float(Rules.VENT_OFFSETS[i])
	if fight_time + _EPS < first:
		return 0
	return int(floor((fight_time - first + _EPS) / float(Rules.VENT_PERIODS[i]))) + 1


## Fight time of burst number n (counting from 1) of vent i.
static func burst_time(i: int, n: int) -> float:
	return float(Rules.VENT_OFFSETS[i]) + float(n - 1) * float(Rules.VENT_PERIODS[i])


## Fight time of vent i's next burst after this moment.
static func next_burst(i: int, fight_time: float) -> float:
	return burst_time(i, bursts_by(i, fight_time) + 1)


## Warning progress 0..1 during the bubbling before a burst, or -1.
static func warning(i: int, fight_time: float) -> float:
	var left := next_burst(i, fight_time) - fight_time
	if left > Rules.VENT_WARN_TIME:
		return -1.0
	return clampf(1.0 - left / Rules.VENT_WARN_TIME, 0.0, 1.0)


## Steam progress 0..1 just after a burst, or -1.
static func steam(i: int, fight_time: float) -> float:
	var n := bursts_by(i, fight_time)
	if n == 0:
		return -1.0
	var since := fight_time - burst_time(i, n)
	if since > Rules.VENT_STEAM_TIME:
		return -1.0
	return clampf(since / Rules.VENT_STEAM_TIME, 0.0, 1.0)


func round_step(sim: RoundSim) -> void:
	if _fired.size() != vent_count():
		_fired.resize(vent_count())
		for i in vent_count():
			_fired[i] = bursts_by(i, sim.fight_time - Rules.DT)
	for i in vent_count():
		var n := bursts_by(i, sim.fight_time)
		if n <= _fired[i]:
			continue
		_fired[i] = n
		var centre := vent_pos(i)
		if Vector2(centre.x, centre.z).length() > sim.arena_radius:
			continue  # crumbled away in sudden death
		sim.events.append({"t": "vent", "i": i})
		for id in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.state == Fighter.State.DODGE or f.pos.y > Rules.VENT_MAX_HEIGHT:
				continue
			var off := Vector2(f.pos.x - centre.x, f.pos.z - centre.z)
			if off.length() > Rules.VENT_RADIUS:
				continue
			f.launch(Vector3(0.0, Rules.VENT_LAUNCH_UP, 0.0) + _push_dir(f, off, centre) * Rules.VENT_PUSH)


## Away from the vent centre; dead centre falls back to away from the arena
## centre, then to behind the fighter, so the push is always deterministic.
func _push_dir(f: Fighter, off: Vector2, centre: Vector3) -> Vector3:
	var d := off
	if d.length() < 0.05:
		d = Vector2(centre.x, centre.z)
	if d.length() < 0.05:
		d = -f.facing
	d = d.normalized()
	return Vector3(d.x, 0.0, d.y)
