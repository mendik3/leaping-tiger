extends Hazard
## Bamboo Grove: clusters of solid bamboo stalks (Rules.STALK_SPOTS). Fighters
## cannot walk, dodge or fly through them, and a swing cannot pass one. They
## are cover to hide behind and walls to get pinned against.
##
## When sudden death crumbles the edge past a cluster's centre, that cluster
## falls away with the edge and stops being solid. Which clusters still stand
## is round state, sent to clients in snapshots so prediction agrees.
##
## Clusters can also be chopped down: a Swing (parried or not), an area
## Signature strike, or a ring, cone or lane Shockwave that sweeps over one
## cuts it (Rules.STALK_CUT_*); pulls, dashes and brush-past Shockwaves don't, and after
## Rules.STALK_HITS cuts it is down for the rest of the Round. Cuts are server
## state too, so they ride in the same snapshot array. A new Round makes a new
## hazard, so every cluster stands again.
##
## Awakened (PropAwakening, Rules.STALK_WAKE_*): a fighter dashing into a
## standing cluster stops against it, as always, and fells it at once,
## toppling toward the dasher's nearest opponent. The cluster stops being solid
## that tick (it is chopped, synced like any chop); a moment later the stalks
## land along a lane and whack the dasher's opponents there flat. Server only.

## Bit i set = cluster i has fallen with the crumbling edge.
var fallen_mask: int = 0
## Cuts each cluster has taken this Round (Rules.STALK_HITS = chopped down).
var cuts: Array[int] = []
## Server only, per cluster felled by a dash: fight_time its stalks land
## (-1: none falling), which way, and who last sent it.
var fall_at: Array[float] = []
var fall_dir: Array[Vector2] = []
var fall_by: Array[int] = []
var _wake := PropAwakening.new()


func _init() -> void:
	cuts.resize(stalk_count())
	fall_at.resize(stalk_count())
	fall_at.fill(-1.0)
	fall_dir.resize(stalk_count())
	fall_by.resize(stalk_count())


func stalk_count() -> int:
	return Rules.STALK_SPOTS.size()


func is_standing(i: int) -> bool:
	return fallen_mask & (1 << i) == 0 and not is_chopped(i)


func is_chopped(i: int) -> bool:
	return cuts[i] >= Rules.STALK_HITS


## Cuts cluster i can still take before it comes down (0 once it is down).
func hits_left(i: int) -> int:
	return maxi(Rules.STALK_HITS - cuts[i], 0)


# --- Movement hook (shared, deterministic) --------------------------------

func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var out := pos
	# Clusters never overlap, but a second pass keeps a fighter squeezed
	# between two of them out of both.
	for _pass in 2:
		for i in stalk_count():
			if not is_standing(i):
				continue
			var c: Vector2 = Rules.STALK_SPOTS[i]
			var min_dist: float = Rules.STALK_RADII[i] + radius
			var d := Vector2(out.x - c.x, out.z - c.y)
			var dist := d.length()
			if dist >= min_dist:
				continue
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			out.x = c.x + n.x * min_dist
			out.z = c.y + n.y * min_dist
	return out


# --- Server only ----------------------------------------------------------

func blocks_swing(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for i in stalk_count():
		if not is_standing(i):
			continue
		var c: Vector2 = Rules.STALK_SPOTS[i]
		var closest := Geometry2D.get_closest_point_to_segment(c, a, b)
		if closest.distance_to(c) < Rules.STALK_RADII[i]:
			return true
	return false


func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		n: int, skip: Dictionary = {}) -> Dictionary:
	var done := {}
	var at := Vector2(by.pos.x, by.pos.z)
	for i in stalk_count():
		if not is_standing(i) or skip.has(i):
			continue
		var c: Vector2 = Rules.STALK_SPOTS[i]
		if not _in_sweep(at, by.facing, c, Rules.STALK_RADII[i], reach, half_arc_deg, width):
			continue
		done[i] = true
		cuts[i] = mini(cuts[i] + n, Rules.STALK_HITS)
		# Which way the blow went, so the client splinters and topples it that way.
		var d := c - at
		var dir := d.normalized() if d.length() > 0.01 else by.facing
		sim.events.append({"t": "stalk_hit", "i": i, "by": by.id, "left": hits_left(i),
			"dx": dir.x, "dz": dir.y})
	return done


## Whether a cluster of radius r at c overlaps the sweep from `at`.
static func _in_sweep(at: Vector2, facing: Vector2, c: Vector2, r: float, reach: float,
		half_arc_deg: float, width: float) -> bool:
	var d := c - at
	if width > 0.0:
		var along := d.dot(facing)
		return along > -r and along < reach + r and absf(facing.cross(d)) < width + r
	var dist := d.length()
	if dist >= reach + r:
		return false
	if dist <= r or half_arc_deg >= 180.0:
		return true
	# The cluster is a disc: it counts once any part of it is inside the arc.
	var slack := rad_to_deg(asin(r / dist))
	return absf(rad_to_deg(facing.angle_to(d))) <= half_arc_deg + slack


func round_step(sim: RoundSim) -> void:
	for i in stalk_count():
		if is_standing(i) and (Rules.STALK_SPOTS[i] as Vector2).length() > sim.arena_radius:
			fallen_mask |= 1 << i
			sim.events.append({"t": "stalk_fall", "i": i})
	_wake_stalks(sim)
	_land_stalks(sim)
	_wake.remember(sim)


## Fells each standing cluster a fighter dashes into this tick, toward that
## fighter's nearest opponent (or the way it was dashing, with none).
func _wake_stalks(sim: RoundSim) -> void:
	for i in stalk_count():
		if not is_standing(i):
			continue
		var c: Vector2 = Rules.STALK_SPOTS[i]
		var by := _wake.dasher_through(sim, c, Rules.STALK_RADII[i], 0.0, true, true)
		if by == null:
			continue
		var to := PropAwakening.nearest_opponent(sim, by, c)
		var dir := by.facing.normalized()
		if to != null and Vector2(to.pos.x, to.pos.z).distance_to(c) > 0.01:
			dir = (Vector2(to.pos.x, to.pos.z) - c).normalized()
		cuts[i] = Rules.STALK_HITS
		fall_at[i] = sim.fight_time + Rules.STALK_WAKE_DELAY
		fall_dir[i] = dir
		fall_by[i] = by.id
		sim.events.append({"t": "prop_wake", "k": "stalk", "i": i, "by": by.id, "to": to.id if to != null else 0,
			"x": c.x, "z": c.y})
		# The view fells a chopped cluster away from the blow: toward the target.
		sim.events.append({"t": "stalk_hit", "i": i, "by": by.id, "left": 0, "dx": dir.x, "dz": dir.y, "wake": true})


## Felled stalks hit the ground: the dasher's opponents along the lane are
## whacked flat.
func _land_stalks(sim: RoundSim) -> void:
	for i in stalk_count():
		if fall_at[i] < 0.0 or sim.fight_time < fall_at[i] - 0.0001:
			continue
		fall_at[i] = -1.0
		var by: Fighter = sim.fighters.get(fall_by[i])
		var c: Vector2 = Rules.STALK_SPOTS[i]
		var dir := fall_dir[i]
		var victims: Array[Fighter] = []
		for id in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not PropAwakening.is_opponent(sim, by, f) or f.state == Fighter.State.DODGE:
				continue
			if f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			var d := Vector2(f.pos.x, f.pos.z) - c
			var r := f.stat("radius")
			var along := d.dot(dir)
			if along <= 0.0 or along > Rules.STALK_WAKE_REACH + r or absf(dir.cross(d)) > Rules.STALK_WAKE_WIDTH + r:
				continue
			if f.is_parrying():
				var target := PropAwakening.parry(sim, f, by, Vector2(f.pos.x, f.pos.z), "stalk", i)
				fall_by[i] = f.id
				fall_dir[i] = PropAwakening.return_direction(c, target, -dir)
				fall_at[i] = sim.fight_time + Rules.STALK_WAKE_DELAY
				sim.events.append({"t": "stalk_hit", "i": i, "by": f.id, "left": 0,
					"dx": fall_dir[i].x, "dz": fall_dir[i].y, "wake": true, "returned": true})
				break
			victims.append(f)
		if fall_at[i] >= 0.0:
			continue
		sim.events.append({"t": "stalk_land", "i": i, "x": c.x, "z": c.y, "dx": dir.x, "dz": dir.y})
		for f in victims:
			var s := minf(Rules.STALK_WAKE_KNOCK * sim.twists.knock_mult() / f.stat("weight"), Rules.KNOCKBACK_SPEED_MAX)
			f.drain_balance(Rules.STALK_WAKE_DRAIN)
			f.launch(Vector3(dir.x * s, s * 0.4, dir.y * s))
			sim.events.append({"t": "stalk_whack", "i": i, "id": f.id, "by": by.id, "x": f.pos.x, "z": f.pos.z})


func wake_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in stalk_count():
		if is_standing(i):
			out.append(Rules.STALK_SPOTS[i])
	return out


# --- Sync -----------------------------------------------------------------

## [fallen_mask, cuts of cluster 0, cuts of cluster 1, ...]
func to_array() -> Array:
	var a: Array = [fallen_mask]
	a.append_array(cuts)
	return a


func apply_array(a: Array) -> void:
	fallen_mask = int(a[0]) if a.size() > 0 else 0
	for i in stalk_count():
		cuts[i] = int(a[i + 1]) if a.size() > i + 1 else 0
