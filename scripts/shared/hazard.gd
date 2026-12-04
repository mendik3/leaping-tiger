class_name Hazard
extends RefCounted
## An arena's one hazard (glossary: Hazard). This base class is the plain arena:
## every hook does nothing. Each arena with a hazard has a subclass in
## scripts/shared/hazards/<arena id>.gd, picked up by Hazard.make().
##
## Two kinds of hook, because of client prediction (ADR 0003):
## - Movement hooks (move_mult, friction_mult, drift, resolve_solid) run inside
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


## The hazard for an arena id: its own subclass if there is one, else no hazard.
static func make(id: String) -> Hazard:
	var clean := Rules.clean_arena(id)
	var path := DIR % clean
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


## Multiplier on ground friction while sliding from knockback (ice < 1).
func friction_mult(_pos: Vector3) -> float:
	return 1.0


## Ground drift in m/s (x, z) added while standing or walking here (a slope).
func drift(_pos: Vector3) -> Vector2:
	return Vector2.ZERO


## Pushes a fighter of this radius out of anything solid; returns the new spot.
func resolve_solid(pos: Vector3, _radius: float) -> Vector3:
	return pos


# --- Server only ----------------------------------------------------------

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
