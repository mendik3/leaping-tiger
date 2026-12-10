class_name GroveShrine
extends Hazard
## Bamboo Grove shrine: the Giant Boar's arena in Boss Rush (ADR 0013), a big
## mossy clearing with solid cut-bamboo Stumps (Rules.STUMP_SPOTS) spread round
## its outer ring. Fighters cannot walk, dodge or fly through a stump, but it
## is low, so a Swing passes over it. The boar (BoarBoss) Crashes into a stump
## it charges at, and after Rules.STUMP_CRASHES crashes the stump splinters:
## gone for the rest of the Round, so the team has to move the fight round the
## arena. Fighters' strikes never break one.
##
## Like every hazard on every peer (ADR 0011): crashes are plain state here,
## saved with the rest of the simulation, and resolve_solid() is a pure
## function of it.

## Crashes each stump has taken this Round (Rules.STUMP_CRASHES = splintered).
var crashes: Array[int] = []


func _init() -> void:
	crashes.resize(stump_count())


func stump_count() -> int:
	return Rules.STUMP_SPOTS.size()


func is_standing(i: int) -> bool:
	return crashes[i] < Rules.STUMP_CRASHES


## Crashes stump i can still take (0 once it has splintered).
func crashes_left(i: int) -> int:
	return maxi(Rules.STUMP_CRASHES - crashes[i], 0)


func standing_count() -> int:
	var n := 0
	for i in stump_count():
		if is_standing(i):
			n += 1
	return n


## The boar rammed stump i: one crash more. Returns whether it splintered now.
func crash(sim: RoundSim, i: int, dir: Vector2) -> bool:
	if not is_standing(i):
		return false
	crashes[i] += 1
	var spot: Vector2 = Rules.STUMP_SPOTS[i]
	sim.events.append({"t": "stump_crash", "i": i, "left": crashes_left(i), "x": spot.x, "z": spot.y,
		"dx": dir.x, "dz": dir.y})
	return not is_standing(i)


## The first standing stump a disc of radius r meets moving from `from` along
## unit dir, within `limit` metres: [distance travelled, stump index], or
## [limit, -1] if none.
func first_stump_on(from: Vector2, dir: Vector2, r: float, limit: float) -> Array:
	var best := limit
	var hit := -1
	for i in stump_count():
		if not is_standing(i):
			continue
		var c: Vector2 = Rules.STUMP_SPOTS[i]
		var reach := Rules.STUMP_RADIUS + r
		var d := c - from
		var along := d.dot(dir)
		var side := absf(dir.cross(d))
		if along <= 0.0 or side >= reach:
			continue
		var t := maxf(0.0, along - sqrt(reach * reach - side * side))
		if t < best:
			best = t
			hit = i
	return [best, hit]


# --- Movement hook (shared, deterministic) --------------------------------

func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var out := pos
	if pos.y > Rules.STUMP_HEIGHT:
		return out  # flying over it
	for i in stump_count():
		if not is_standing(i):
			continue
		var c: Vector2 = Rules.STUMP_SPOTS[i]
		var min_dist := Rules.STUMP_RADIUS + radius
		var d := Vector2(out.x - c.x, out.z - c.y)
		var dist := d.length()
		if dist >= min_dist:
			continue
		var n := d / dist if dist > 0.0001 else Vector2(1, 0)
		out.x = c.x + n.x * min_dist
		out.z = c.y + n.y * min_dist
	return out


# --- Bots ---------------------------------------------------------------------

## The standing stumps' spots, for a bot looking for one to hide behind.
func stump_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in stump_count():
		if is_standing(i):
			out.append(Rules.STUMP_SPOTS[i])
	return out


# --- Sync -----------------------------------------------------------------

## [crashes of stump 0, crashes of stump 1, ...]
func to_array() -> Array:
	return crashes.duplicate()


func apply_array(a: Array) -> void:
	for i in stump_count():
		crashes[i] = int(a[i]) if a.size() > i else 0
