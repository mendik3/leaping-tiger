class_name GolfFuBambooSpikes
extends GolfFuGimmick
## Bamboo spikes (docs/golf-fu-course.md, Bell Temple's carry stair): rows of
## sharpened bamboo set in the floor across the stair, each popping up on a
## fixed rhythm, a pure function of the clock (no randomness): down, then a
## tell (the tips peek out and rattle, GOLF_FU_SPIKE_TELL s), then up
## (GOLF_FU_SPIKE_UP s) once every GOLF_FU_SPIKE_CYCLE s. The rows are out of
## step, so a carrier who just walks up gets caught: it waits below each row
## for it to drop. Up, a row strikes every fighter on it on the floor (a
## Dodge's roll too: they come up out of the floor) once per rise, knocking
## it GOLF_FU_SPIKE_KNOCK m/s back down the stair and draining
## GOLF_FU_SPIKE_DRAIN Balance (at none, a Smash): a carried ball is knocked
## loose (GolfFuCarry). Balls pass over the rows. Runs in RoundSim.
## Hole data "bamboo_spikes": [[s, across from, across to, phase (0..1 of a
## cycle)], ...]. Resolved: spec["bamboo_spikes_at"], {mid, head (up the
## path), side (unit across), half (across), phase, s} each.
## State: the rise (cycle number) each fighter was last struck by, per row.
## Look: arena_views/golf_fu/bamboo_spikes.gd.

const DOWN := 0
const TELL := 1
const UP := 2

## Per row: fighter id -> the cycle it was last struck in.
var hit_in: Array = []
## Fighter id -> animal (GolfFuStrike.note_animals), for the bot hooks.
var animals: Dictionary = {}


## test_bamboo_spikes: a straight Leg in a carry zone with three rows.
static func test_holes() -> Dictionary:
	return {"test_bamboo_spikes": {"title": "Bamboo spikes (test)",
		"path": [Vector2(-40, 0), Vector2(40, 0)], "width": 4.5, "bend": 8.0, "heights": [0.0, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(74, 0)},
		"carry": [[20.0, 50.0, -4.5, 4.5]],
		"bamboo_spikes": [[30.0, -4.5, 4.5, 0.0], [35.0, -4.5, 4.5, 0.25], [40.0, -4.5, 4.5, 0.5]]}}


func resolve(spec: Dictionary) -> void:
	var out: Array = []
	for entry: Array in spec.get("bamboo_spikes", []):
		var s := float(entry[0])
		var a := float(entry[1])
		var b := float(entry[2])
		var side := GolfFuPath.path_point(spec, s, 1.0) - GolfFuPath.path_point(spec, s, 0.0)
		out.append({"mid": GolfFuPath.path_point(spec, s, (a + b) * 0.5), "head": GolfFuPath.path_at(spec, s)[1],
			"side": side.normalized(), "half": absf(b - a) * 0.5, "phase": float(entry[3]), "s": s})
	spec["bamboo_spikes_at"] = out


static func rows(spec: Dictionary) -> Array:
	return spec.get("bamboo_spikes_at", [])


func setup(_course: GolfFu, _sim: RoundSim) -> void:
	hit_in.clear()
	animals.clear()


## How far into its cycle row r is at time t (0..1).
static func cycle_at(r: Dictionary, t: float) -> float:
	return fposmod(t / Rules.GOLF_FU_SPIKE_CYCLE + float(r["phase"]), 1.0)


## Which rise (a whole number, counting cycles) row r is in at time t.
static func rise(r: Dictionary, t: float) -> int:
	return floori(t / Rules.GOLF_FU_SPIKE_CYCLE + float(r["phase"]))


## DOWN, TELL or UP at time t.
static func stage(r: Dictionary, t: float) -> int:
	var u := cycle_at(r, t) * Rules.GOLF_FU_SPIKE_CYCLE
	var up_from := Rules.GOLF_FU_SPIKE_CYCLE - Rules.GOLF_FU_SPIKE_UP
	if u >= up_from:
		return UP
	if u >= up_from - Rules.GOLF_FU_SPIKE_TELL:
		return TELL
	return DOWN


## Seconds until row r next rises (0 while it is up).
static func to_rise(r: Dictionary, t: float) -> float:
	var u := cycle_at(r, t) * Rules.GOLF_FU_SPIKE_CYCLE
	var up_from := Rules.GOLF_FU_SPIKE_CYCLE - Rules.GOLF_FU_SPIKE_UP
	return 0.0 if u >= up_from else up_from - u


## How far the spikes stand out of the floor at time t (0..1): a peek in
## the tell, all the way up, then down again (the view draws this).
static func lift(r: Dictionary, t: float) -> float:
	match stage(r, t):
		UP:
			return 1.0
		TELL:
			return Rules.GOLF_FU_SPIKE_PEEK
	return 0.0


## Whether the spot (with this radius) is over row r's strip.
static func over(r: Dictionary, at: Vector2, radius: float) -> bool:
	var off := at - (r["mid"] as Vector2)
	return absf(off.dot(r["head"] as Vector2)) <= Rules.GOLF_FU_SPIKE_DEPTH * 0.5 + radius \
		and absf(off.dot(r["side"] as Vector2)) <= float(r["half"]) + radius


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var list := rows(course.layout())
	if list.is_empty():
		return
	GolfFuStrike.note_animals(sim, animals)
	while hit_in.size() < list.size():
		hit_in.append({})
	var t := sim.fight_time
	for i in list.size():
		var r: Dictionary = list[i]
		var n := rise(r, t)
		var st := stage(r, t)
		var was := stage(r, t - Rules.DT)
		if st == TELL and was == DOWN:
			sim.events.append({"t": "golf_fu_bamboo_spikes_tell", "i": i})
		elif st == UP and was != UP:
			sim.events.append({"t": "golf_fu_bamboo_spikes_up", "i": i})
		if st != UP:
			continue
		var head: Vector2 = r["head"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not f.is_in() or f.pos.y > Rules.GOLF_FU_SPIKE_TOP or int((hit_in[i] as Dictionary).get(id, -999999)) == n:
				continue
			var at := Vector2(f.pos.x, f.pos.z)
			if not over(r, at, f.stat("radius")) or not GolfFuStrike.can_strike(f, true):
				continue
			(hit_in[i] as Dictionary)[id] = n  # one strike a rise, landed or not
			if GolfFuStrike.hit(sim, f, -head, Rules.GOLF_FU_SPIKE_KNOCK, Rules.GOLF_FU_SPIKE_DRAIN, true):
				sim.events.append({"t": "golf_fu_bamboo_spikes_strike", "i": i, "id": id, "x": at.x, "z": at.y})


## Walking (bot `id` at `at` going to `to`): stop short of a row it would
## not get over before it rises; stand where it is (so it is not taken for
## stuck) until the row drops, then go.
func bot_goal(course: GolfFu, id: int, at: Vector2, to: Vector2) -> Vector2:
	var spec := course.layout()
	var list := rows(spec)
	if list.is_empty() or not animals.has(id):
		return to
	var radius := GolfFuStrike.stat(animals[id], "radius")
	# Where it is really going: the later families' say (a carrier's goal is
	# the top of its carry zone, not the ball in its arms).
	var want := to
	for g: GolfFuGimmick in course.gimmicks:
		if g != self:
			var w := g.bot_goal(course, id, at, to)
			if w != to:
				want = w
				break
	var here := course.progress_at(at)
	var there := course.progress_at(want)
	var t := course.clock
	for r: Dictionary in list:
		var s := float(r["s"])
		if over(r, at, radius):
			return to  # on it: get off, never stop there
		var gap := absf(s - here) - Rules.GOLF_FU_SPIKE_DEPTH * 0.5 - radius
		if gap > Rules.GOLF_FU_SPIKE_BOT_NEAR or (s - here) * (there - here) <= 0.0:
			continue
		var side_off := absf((at - (r["mid"] as Vector2)).dot(r["side"] as Vector2))
		if side_off > float(r["half"]) + radius:
			continue
		var cross := (gap + Rules.GOLF_FU_SPIKE_DEPTH + 2.0 * radius + Rules.GOLF_FU_SPIKE_BOT_MARGIN) / Rules.GOLF_FU_SPIKE_BOT_PACE
		if stage(r, t) == UP or to_rise(r, t) < cross:
			return at
	return to


func leave(id: int) -> void:
	for d: Dictionary in hit_in:
		d.erase(id)
	animals.erase(id)
