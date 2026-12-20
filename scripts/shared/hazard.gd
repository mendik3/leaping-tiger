class_name Hazard
extends RefCounted
## An arena's one hazard (glossary: Hazard). This base class is the plain arena:
## every hook does nothing. Each arena with a hazard has a subclass in
## scripts/shared/hazards/<arena id>.gd, picked up by Hazard.make().
##
## Two kinds of hook, because of client prediction (ADR 0003):
## - Movement hooks (move_mult, hold_move_mult, friction_mult, drift, resolve_solid and the
##   surface inputs standard_walk, walk_mult, sprint_ok, grip) run inside
##   Fighter.step(), on the server AND on the client replaying its own inputs.
##   They must be pure functions of their arguments and of the hazard's state.
##   Never read the clock, randomness or other fighters in them.
## - round_step() runs on the server only, once per tick after every fighter has
##   stepped. Launches, balance drain and anything that looks at several
##   fighters go there. Its effects reach clients through snapshots.
## State that movement hooks depend on and that changes during a round (a
## tilting deck, say) is sent to clients with to_array() / apply_array(), so
## the client predicts with the same values.

const DIR := "res://scripts/shared/hazards/%s.gd"

var arena_id: String = Rules.DEFAULT_ARENA
## Rain puddles left by Elephant's Monsoon Trumpet (Rules.PUDDLE_*), on any
## arena: [[x, z, radius, fight_time it dries up], ...]. RoundSim lays and dries
## them on the server; clients get them in the snapshot ("pd") so slippery()
## predicts the same as the server. Gone with the hazard at the end of a Round.
var puddles: Array = []


## The hazard for an arena id: its own subclass if there is one, else no hazard.
static func make(id: String) -> Hazard:
	var clean := Rules.clean_arena(id)
	var path := DIR % (Rules.MODE_GOLF_FU if Rules.is_golf_fu_hole(clean) else clean)
	var h: Hazard = null
	if ResourceLoader.exists(path):
		h = (load(path) as GDScript).new() as Hazard
	if h == null:
		h = Hazard.new()
	h.arena_id = clean
	return h


# --- Movement hooks (shared, deterministic) -------------------------------

## Multiplier on walking speed at this spot (sand < 1).
func move_mult(_pos: Vector3) -> float:
	return 1.0


## Multiplier on this fighter's own walking speed for what it is doing with
## the hazard (Gongball: the dribble button held). dribble_held: that button
## this tick. Below 1.0 the fighter also cannot sprint and a
## Signature's speed boost does not apply.
func hold_move_mult(_f: Fighter, _dribble_held: bool) -> float:
	return 1.0


## Multiplier on ground friction while sliding from knockback (ice < 1).
func friction_mult(_pos: Vector3) -> float:
	return 1.0


## Surface inputs (Golf-Fu's standard speed, and later its ice, rice, streams
## and carried balls): per fighter, so they take its id as well as its spot.
## The walking speed every fighter walks at here, whatever its archetype and
## trait (0: each its own). Its Signatures' timed walking boosts give nothing.
func standard_walk() -> float:
	return 0.0


## Extra multiplier on this fighter's walk here (wading, rice, a carried ball),
## on top of move_mult().
func walk_mult(_id: int, _pos: Vector3) -> float:
	return 1.0


## Whether this fighter may sprint here (not in rice, wading or carrying).
func sprint_ok(_id: int, _pos: Vector3) -> bool:
	return true


## How fast (m/s per second) a walking fighter's speed follows the stick here,
## sliding on as on ice; 0: sure-footed, it walks as the stick says. A rain
## puddle (slippery()) overrides it with Rules.PUDDLE_GRIP.
func grip(_id: int, _pos: Vector3) -> float:
	return 0.0


## How high the ground is drawn here (a Golf-Fu course's terrain). Only for
## the look and for the hazard's own props: fighters' floor is always y = 0.
func ground_height(_pos: Vector3) -> float:
	return 0.0


## Ground drift in m/s (x, z) added while standing or walking here (a slope).
func drift(_pos: Vector3) -> Vector2:
	return Vector2.ZERO


## The puddles for the snapshot ("pd"): flat [x, z, radius, dries, ...], 16
## bytes each.
func puddles_to_packed() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p: Array in puddles:
		out.append_array(PackedFloat32Array([float(p[0]), float(p[1]), float(p[2]), float(p[3])]))
	return out


## The snapshot's puddles ("pd", see puddles_to_packed), on a client.
func apply_puddles(packed: PackedFloat32Array) -> void:
	puddles.clear()
	for i in range(0, packed.size() - 3, 4):
		puddles.append([packed[i], packed[i + 1], packed[i + 2], packed[i + 3]])


## Whether this spot is in a rain puddle (see puddles): Fighter.step() makes a
## fighter there slide. A movement hook, but on the base class, so subclasses
## need not call it.
func slippery(pos: Vector3) -> bool:
	for p: Array in puddles:
		var dx := pos.x - float(p[0])
		var dz := pos.z - float(p[1])
		if dx * dx + dz * dz <= float(p[2]) * float(p[2]):
			return true
	return false


## Whether play is held this tick (Gongball's kickoff): fighters do not step,
## only round_step() runs.
func holds_play() -> bool:
	return false


## Pushes a fighter of this radius out of anything solid; returns the new spot.
func resolve_solid(pos: Vector3, _radius: float) -> Vector3:
	return pos


## Distance from the center to the playable rim along this unit direction.
func floor_radius(_direction: Vector2, arena_radius: float) -> float:
	return arena_radius


## The floor test, where Ring-outs are decided: whether a disc of `margin`
## round this spot (x, z) lies on the floor (0: the spot itself). This one is
## the round arena whose rim is floor_radius() in every direction; an arena of
## any other shape (separate floating floors, a bridge across the void)
## overrides it, and then also floor_inward(). Fighter.step() asks it, so it is
## a movement hook: a pure function of its arguments and the hazard's state.
func on_floor(pos: Vector2, arena_radius: float, margin := 0.0) -> bool:
	return pos.length() + margin <= floor_radius(pos.normalized(), arena_radius)


## Which way is back onto the floor from near its edge at this spot (unit; or
## zero right in the middle), for a roll that bounces off the edge.
func floor_inward(pos: Vector2, _arena_radius: float) -> Vector2:
	return -pos.normalized() if pos.length() > 0.01 else Vector2.ZERO


## The floor's rim seen from below, for a fighter knocked off: catching the
## ledge, being kept outside the floor while under its level, a Recovery's
## heading and climbing up from the ledge. These three are the round arena's
## rim along the line out from the centre (floor_radius()); a floor of
## another shape whose way back is not toward the centre (a winding Golf-Fu
## hole) overrides all three. Movement hooks, like on_floor().
## Whether this spot (x, z) is inside the rim, under the floor.
func under_floor(pos: Vector2, arena_radius: float) -> bool:
	return pos.length() <= floor_radius(pos.normalized(), arena_radius)


## The unit direction out through the rim at this spot (zero at the centre):
## its opposite is the way back onto the floor.
func rim_outward(pos: Vector2, _arena_radius: float) -> Vector2:
	return pos.normalized()


## Which way (unit) a Recovery starting at this spot (x, z) flies back onto
## the floor: back in from the rim (-rim_outward). A floor of several Legs
## (Golf-Fu) sends fighter id back to the Leg it left from.
func recovery_heading(_id: int, pos: Vector2, arena_radius: float) -> Vector2:
	return -rim_outward(pos, arena_radius) if pos.length_squared() > 0.0001 else Vector2.ZERO


## Where a fighter catching the ledge near this spot hangs: `gap` m out past
## the rim, along rim_outward().
func ledge_spot(pos: Vector2, arena_radius: float, gap: float) -> Vector2:
	var outward := pos.normalized()
	var out := floor_radius(outward, arena_radius) + gap
	return Vector2(outward.x * out, outward.y * out)


## Whether a Smashed fighter (smash_out) flies through this Arena's solids
## (resolve_solid) and, coming back down on the floor, is rung out where it
## lands (Fighter.skip_out) instead of being flung on: Golf-Fu, whose walls
## hold a fighter at any height and whose winding floor has no "outward" to
## fling it. Either way a Smash always ends in a Ring-out. False elsewhere.
func smash_flies_through() -> bool:
	return false


# --- Server only ----------------------------------------------------------

## Strike targets of this arena's own (the Puppet Stage's firecrackers): RoundSim
## lists them with the fighters, so Swings, projectiles, Signatures and
## Shockwaves reach them through the same code. Each is a GongBall with an id
## no fighter has.
func strike_targets() -> Array:
	return []


## The strike target of strike_targets() with this id, or null.
func strike_target(_id: int) -> Fighter:
	return null


## Whether something solid stands between two fighters, stopping a swing.
func blocks_swing(_from: Vector3, _to: Vector3) -> bool:
	return false


## by's Swing, Signature strike or Shockwave swept the ground within reach of
## it and half_arc_deg either side of its facing (or, with width > 0, a lane
## that wide either side, reach long). Anything breakable there takes cuts
## (Bamboo Grove's stalks, Frozen Pond's thin ice, Volcano Rim's boulders) and
## loose props are knocked away (LooseProps). During a Swing by.released_swing
## is its charge; otherwise cuts >= 2 is a Signature strike, 1 a Shockwave.
## Indices in skip were already cut by the same move. Returns the indices it
## cut ({i: true}).
func swept(_sim: RoundSim, _by: Fighter, _reach: float, _half_arc_deg: float, _width: float,
		_cuts: int, _skip: Dictionary = {}) -> Dictionary:
	return {}


## Whether a disc overlaps a sweep, expressed as an arc or a straight lane.
static func in_sweep(at: Vector2, facing: Vector2, c: Vector2, r: float, reach: float,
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
	var slack := rad_to_deg(asin(r / dist))
	return absf(rad_to_deg(facing.angle_to(d))) <= half_arc_deg + slack


## Which way (and how urgently: the length) a Bot standing here should step
## to keep clear of something nasty, such as an open hole in the ice. Only
## steers bots (BotBrain); never part of the rules.
func bot_avoid(_pos: Vector3) -> Vector2:
	return Vector2.ZERO


## Spots a Bot could dash through now to awaken a prop (PropAwakening): only
## props that would wake. Only steers bots (BotBrain); never part of the rules.
func wake_spots() -> Array[Vector2]:
	return []


## Once per tick during the fight, after fighters step and shove. May launch
## fighters (Fighter.launch), drain balance (Fighter.drain_balance) and add
## client effect events to sim.events.
## A fighter dashing through in a Flash Cut is in sim.flash_cuts (its path this
## tick); sim.flash_cut_through(at, radius) lists who passed within radius of a
## spot, and Fighter.is_flash_cutting() / f.vel tell the dash itself.
func round_step(_sim: RoundSim) -> void:
	pass


# --- Sync -----------------------------------------------------------------

## Round-time state the client needs to predict or draw. Small: it goes in
## every snapshot.
func to_array() -> Array:
	return []


func apply_array(_a: Array) -> void:
	pass
