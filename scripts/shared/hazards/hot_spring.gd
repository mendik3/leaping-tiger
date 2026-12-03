extends Hazard
## Hot Spring: steam vents that erupt on a timer and lift fighters.
##
## Lifting a fighter puts it in knockback, which only the server decides
## (ADR 0003), so it all happens in round_step(); the lifted fighter's
## knockback reaches clients through snapshots. The vents do not change how
## anyone walks, so there are no movement hooks and nothing to sync.
##
## The eruption schedule is a pure function of fight_time (the static helpers
## below), so the client view draws the same bubbling and steam from the
## fight_time it already gets in every snapshot.

## fighter id -> Vector2i(vent, eruption number) of its last lift, so each
## eruption lifts a fighter at most once. Server only.
var _lifted: Dictionary = {}
## vent -> eruption number of its last "steam" event.
var _announced: Dictionary = {}


# --- Schedule (pure, shared with the client view) -------------------------

## fight_time of a vent's first eruption.
static func first_eruption(vent: int) -> float:
	return Rules.HS_FIRST + vent * Rules.HS_STAGGER


## Which eruption of this vent is current or last (0 = the first), or -1 if
## it has not erupted yet.
static func eruption_number(vent: int, fight_time: float) -> int:
	var since := fight_time - first_eruption(vent)
	if since < 0.0:
		return -1
	return floori(since / Rules.HS_PERIOD)


## Seconds since this vent's latest eruption began, or a negative number
## before its first one.
## Derived from eruption_number() so the two always agree on the same tick.
static func since_eruption(vent: int, fight_time: float) -> float:
	var since := fight_time - first_eruption(vent)
	if since < 0.0:
		return since
	return maxf(0.0, since - eruption_number(vent, fight_time) * Rules.HS_PERIOD)


static func is_erupting(vent: int, fight_time: float) -> bool:
	var s := since_eruption(vent, fight_time)
	return s >= 0.0 and s < Rules.HS_ERUPT


## Progress 0..1 through the warning before this vent's next eruption, or -1
## when it is not warning.
static func warning(vent: int, fight_time: float) -> float:
	var s := since_eruption(vent, fight_time)
	var until := -s if s < 0.0 else Rules.HS_PERIOD - s
	if until <= 0.0 or until > Rules.HS_WARN:
		return -1.0
	return 1.0 - until / Rules.HS_WARN


## Whether a vent is still on an arena of this radius (sudden death crumbles
## the outer vents away; the middle one stays to the end).
static func vent_active(vent: int, arena_radius: float) -> bool:
	return Rules.HS_VENTS[vent].length() < arena_radius


# --- Server ---------------------------------------------------------------

func round_step(sim: RoundSim) -> void:
	for vent in Rules.HS_VENTS.size():
		if not is_erupting(vent, sim.fight_time) or not vent_active(vent, sim.arena_radius):
			continue
		var n := eruption_number(vent, sim.fight_time)
		if int(_announced.get(vent, -1)) != n:
			_announced[vent] = n
			sim.events.append({"t": "steam", "v": vent})
		var key := Vector2i(vent, n)
		var centre: Vector2 = Rules.HS_VENTS[vent]
		for id in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if not _can_lift(f) or _lifted.get(id, Vector2i(-1, -1)) == key:
				continue
			if Vector2(f.pos.x, f.pos.z).distance_to(centre) > Rules.HS_VENT_RADIUS:
				continue
			if f.launch(_lift_velocity(f, sim.arena_radius)):
				_lifted[id] = key
				sim.events.append({"t": "steam_lift", "v": vent, "id": f.id})


## Dodging fighters roll through the steam (as they roll through a swing), and
## fighters already flying pass over it.
func _can_lift(f: Fighter) -> bool:
	return f.is_in() and f.state != Fighter.State.DODGE and f.pos.y <= Rules.HS_MAX_HEIGHT


## Straight up, plus a small push away from the arena centre that heavier
## fighters feel less and that shrinks with the arena in sudden death. A
## fighter already sliding keeps its slide. A braced fighter holds on as it
## does against a swing: no lift, and only a short slide.
func _lift_velocity(f: Fighter, arena_radius: float) -> Vector3:
	var flat := Vector2(f.pos.x, f.pos.z)
	var out := flat.normalized() if flat.length() > 0.01 else Vector2.ZERO
	var push := out * Rules.HS_PUSH / f.stat("weight") * (arena_radius / Rules.ARENA_RADIUS)
	var slide := Vector2(f.vel.x, f.vel.z) if f.state == Fighter.State.KNOCKBACK else Vector2.ZERO
	if f.state == Fighter.State.BRACE:
		var held := push * Rules.BRACE_KNOCKBACK * f.mod("brace_knockback")
		return Vector3(held.x, 0.0, held.y)
	return Vector3(slide.x + push.x, Rules.HS_LIFT, slide.y + push.y)
