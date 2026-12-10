class_name ServerShrine
extends Hazard
## The Jade Server Shrine, LAO-9000's arena in Boss Rush (ADR 0014, ADR 0016).
## Its Hazard is the arena itself changing as the Giant AI's phases go by,
## driven by the AI (AiBoss) and kept here so that the movement hooks see it:
##
## - Deleted tiles (phase 2 on): the outer ring, from Rules.AI_TILE_INNER to
##   the rim, is Rules.AI_TILE_COUNT tiles round the centre. A tile the AI
##   deletes flickers for Rules.AI_TILE_WARN, then is gone: floor_radius()
##   ends the arena at AI_TILE_INNER in its direction, so stepping or being
##   knocked into the hole is a Ring-out like the edge (and the ledge to grab
##   is its inner rim).
## - Firewalls (phase 3): solid lanes along x = each of fire_x, from the AI's
##   screen wall to the rim. Rising (fire_warn > 0) they are only shown;
##   standing (fire_left > 0) resolve_solid() keeps fighters out of them and
##   blocks_swing() stops strikes across them.
##
## Everything here is plain state stepped in round_step() (ADR 0011), the same
## on every peer, and in the snapshot (to_array) for the client's view.

enum Tile { FLOOR, WARN, GONE }

var tile_state := PackedInt32Array()
var tile_warn := PackedFloat32Array()  ## seconds left of a deleting tile's flicker
var fire_x := PackedFloat32Array()     ## the firewalls' lines (x), empty when none
var fire_warn: float = 0.0             ## seconds until they stand
var fire_left: float = 0.0             ## seconds they still stand


func _init() -> void:
	tile_state.resize(Rules.AI_TILE_COUNT)
	tile_warn.resize(Rules.AI_TILE_COUNT)


## The tile in direction `dir` from the centre.
static func tile_of(dir: Vector2) -> int:
	var k := int(floorf(fposmod(dir.angle(), TAU) / TAU * float(Rules.AI_TILE_COUNT)))
	return clampi(k, 0, Rules.AI_TILE_COUNT - 1)


## Tile k's middle direction.
static func tile_dir(k: int) -> Vector2:
	return Vector2.from_angle((float(k) + 0.5) * TAU / float(Rules.AI_TILE_COUNT))


## Whether tile k can be deleted: no part of it lies under the screen wall.
static func deletable(k: int) -> bool:
	var span := TAU / float(Rules.AI_TILE_COUNT)
	var back := -PI * 0.5  # straight back, where the screen wall stands
	var half := deg_to_rad(Rules.AI_SCREENS_HALF_ARC_DEG)
	for e: float in [0.0, 0.5, 1.0]:
		var a := (float(k) + e) * span
		if absf(angle_difference(back, a)) <= half + 0.01:
			return false
	return true


## The tiles that can still be deleted, in order.
func floor_tiles() -> Array[int]:
	var out: Array[int] = []
	for k in Rules.AI_TILE_COUNT:
		if tile_state[k] == Tile.FLOOR and deletable(k):
			out.append(k)
	return out


## Starts deleting these tiles (each flickers first).
func delete_tiles(ks: Array[int]) -> void:
	for k: int in ks:
		if tile_state[k] == Tile.FLOOR:
			tile_state[k] = Tile.WARN
			tile_warn[k] = Rules.AI_TILE_WARN


func tiles_gone() -> int:
	return tile_state.count(Tile.GONE)


## Raises firewalls along these lines, standing after `warn` seconds.
func raise_firewalls(xs: Array, warn: float) -> void:
	fire_x = PackedFloat32Array(xs)
	fire_warn = warn
	fire_left = Rules.AI_FIREWALL_TIME


## Drops every firewall at once (the AI's power went out, or it is Defeated).
func drop_firewalls() -> void:
	fire_x = PackedFloat32Array()
	fire_warn = 0.0
	fire_left = 0.0


## Rising or standing.
func firewalls_up() -> bool:
	return not fire_x.is_empty()


## Standing: solid.
func firewalls_solid() -> bool:
	return not fire_x.is_empty() and fire_warn <= 0.0


# --- Movement hooks (deterministic) -------------------------------------------

func floor_radius(direction: Vector2, arena_radius: float) -> float:
	if tile_state[tile_of(direction)] == Tile.GONE:
		return minf(Rules.AI_TILE_INNER, arena_radius)
	return arena_radius


func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	if not firewalls_solid():
		return pos
	for x: float in fire_x:
		var d := pos.x - x
		var keep := Rules.AI_FIREWALL_HALF + radius
		if absf(d) < keep:
			pos.x = x + (keep if d >= 0.0 else -keep)
	return pos


# --- Server-side rules --------------------------------------------------------

func blocks_swing(from: Vector3, to: Vector3) -> bool:
	if not firewalls_solid():
		return false
	for x: float in fire_x:
		if (from.x - x) * (to.x - x) < 0.0:
			return true
	return false


## The Giant AI's own business (its Parts, batted glyphs, the [X] of its ads)
## is struck through here, as an arena's props are.
func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		cuts: int, _skip: Dictionary = {}) -> Dictionary:
	if sim.boss is AiBoss:
		(sim.boss as AiBoss).swept(sim, by, reach, half_arc_deg, width, cuts)
	return {}


func bot_avoid(pos: Vector3) -> Vector2:
	var p := Vector2(pos.x, pos.z)
	var out := Vector2.ZERO
	var d := p.length()
	if d > Rules.AI_TILE_INNER - 2.5 and d > 0.01 and tile_state[tile_of(p / d)] != Tile.FLOOR:
		out -= p / d * (d - Rules.AI_TILE_INNER + 2.5)
	for x: float in fire_x:
		var dx := pos.x - x
		if absf(dx) < 1.5:
			out.x += (1.0 if dx >= 0.0 else -1.0) * (1.5 - absf(dx))
	return out


func round_step(sim: RoundSim) -> void:
	for k in Rules.AI_TILE_COUNT:
		if tile_state[k] != Tile.WARN:
			continue
		tile_warn[k] = tile_warn[k] - Rules.DT
		if tile_warn[k] <= 0.0001:
			tile_warn[k] = 0.0
			tile_state[k] = Tile.GONE
			var d := tile_dir(k) * (Rules.AI_TILE_INNER + sim.arena_radius) * 0.5
			sim.events.append({"t": "ai_tile_gone", "k": k, "x": d.x, "z": d.y})
	if fire_x.is_empty():
		return
	if fire_warn > 0.0:
		fire_warn -= Rules.DT
		if fire_warn <= 0.0001:
			fire_warn = 0.0
			sim.events.append({"t": "ai_firewall", "n": fire_x.size()})
		return
	fire_left -= Rules.DT
	if fire_left <= 0.0001:
		drop_firewalls()
		sim.events.append({"t": "ai_firewall_down"})


# --- Sync ---------------------------------------------------------------------

func to_array() -> Array:
	return [tile_state.duplicate(), tile_warn.duplicate(), fire_x.duplicate(), fire_warn, fire_left]


func apply_array(a: Array) -> void:
	if a.size() < 5:
		return
	var ts: PackedInt32Array = a[0]
	var tw: PackedFloat32Array = a[1]
	if ts.size() == Rules.AI_TILE_COUNT and tw.size() == Rules.AI_TILE_COUNT:
		tile_state = ts.duplicate()
		tile_warn = tw.duplicate()
	fire_x = (a[2] as PackedFloat32Array).duplicate()
	fire_warn = float(a[3])
	fire_left = float(a[4])
