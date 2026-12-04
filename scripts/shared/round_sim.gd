class_name RoundSim
extends RefCounted
## One round: countdown, fight, sudden death and the result. Runs only on the
## server; clients see it through snapshots.

enum Phase { COUNTDOWN, FIGHT, OVER }

const NO_WINNER := -1

var fighters: Dictionary = {}  ## int id -> Fighter, in spawn order
var phase: int = Phase.COUNTDOWN
var phase_time: float = 0.0
var fight_time: float = 0.0
var arena_radius: float = Rules.ARENA_RADIUS
var sudden_death: bool = false
var ringout_times: Dictionary = {}  ## int id -> fight_time of the ring-out
var hazard: Hazard = Hazard.new()  ## this round's arena hazard; hazard.arena_id names the arena
var twists: Twists = Twists.new()  ## random happenings; off unless the Room turns them on
var winner: int = NO_WINNER
var is_draw: bool = false
## What happened this tick, for client effects: {"t": "hit"|"swing"|"ringout"|...}
var events: Array = []

var _confirm_time: float = -1.0
var _dash_struck: Dictionary = {}  ## dashing fighter id -> {struck id: true}, this dash


## entries: [{"id": int, "animal": String}, ...]
func setup(entries: Array, arena_id: String = Rules.DEFAULT_ARENA) -> void:
	hazard = Hazard.make(arena_id)
	var n := entries.size()
	for i in n:
		var e: Dictionary = entries[i]
		var f := Fighter.new()
		f.id = int(e["id"])
		f.set_animal(String(e["animal"]))
		var ang := TAU * float(i) / float(n)
		f.pos = Vector3(cos(ang), 0.0, sin(ang)) * Rules.SPAWN_RADIUS
		f.facing = Vector2(-f.pos.x, -f.pos.z).normalized()
		fighters[f.id] = f


## inputs: int id -> InputFrame. A missing id stands still.
func step(inputs: Dictionary) -> void:
	events.clear()
	phase_time += Rules.DT
	if phase == Phase.COUNTDOWN:
		if phase_time >= Rules.COUNTDOWN:
			_set_phase(Phase.FIGHT)
			events.append({"t": "fight"})
		return
	if phase == Phase.FIGHT:
		fight_time += Rules.DT
		_update_arena()

	var idle := InputFrame.new()
	for id in fighters:
		var f: Fighter = fighters[id]
		var input: InputFrame = inputs.get(id, idle)
		f.step(input, Rules.DT, arena_radius, hazard)
	_shove_apart()
	for id in fighters:
		var f: Fighter = fighters[id]
		if f.is_in():
			f.pos = hazard.resolve_solid(f.pos, f.stat("radius"))
	for id in fighters:
		var f: Fighter = fighters[id]
		if f.released_swing >= 0.0:
			_swing(f)
	for id in fighters:
		_signature(fighters[id] as Fighter)

	if phase != Phase.FIGHT:
		return
	hazard.round_step(self)
	twists.round_step(self)
	_record_ringouts()
	_check_end()


## Removes a fighter from the round, e.g. when its player disconnects.
func eliminate(id: int) -> void:
	if not fighters.has(id):
		return
	var f: Fighter = fighters[id]
	f.eliminate()
	if phase == Phase.FIGHT:
		_record_ringouts()
		_check_end()


func _update_arena() -> void:
	if fight_time < Rules.SUDDEN_DEATH_AT:
		return
	if not sudden_death:
		sudden_death = true
		events.append({"t": "sudden_death"})
	var t := clampf((fight_time - Rules.SUDDEN_DEATH_AT) / Rules.SUDDEN_DEATH_DURATION, 0.0, 1.0)
	arena_radius = lerpf(Rules.ARENA_RADIUS, Rules.SUDDEN_DEATH_MIN_RADIUS, t)


func _swing(f: Fighter) -> void:
	# A fully charged swing is a spin: all the way round, and further.
	var spin := f.released_swing >= Rules.FULL_CHARGE
	events.append({"t": "swing", "id": f.id, "c": f.released_swing, "spin": spin, "x": f.pos.x, "z": f.pos.z})
	var reach := f.stat("reach") * (Rules.SPIN_REACH_MULT if spin else 1.0)
	var half_arc := 180.0 if spin else Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
	var drain_mult := f.mod("full_charge_drain") if f.released_swing >= Rules.FULL_CHARGE else 1.0
	for id in fighters:
		var o: Fighter = fighters[id]
		if o == f or not o.is_in():
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if absf(o.pos.y - f.pos.y) > Rules.SWING_MAX_HEIGHT_DIFF:
			continue
		if dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > half_arc:
			continue
		if hazard.blocks_swing(f.pos, o.pos):
			continue
		var dir := d if dist > 0.01 else f.facing
		# A parried swing is turned back on the attacker and stops there.
		if _strike(f, o, dir, f.released_swing, f.stat("power"), drain_mult, f.mod("knockback_lift"), false) == PARRIED:
			return


const PARRIED := "parry"
const STRUCK := "hit"


## A swing or signature strike reaches o. A parry turns it back on f, away
## from o (back: that direction, if not simply -dir); else o takes the hit.
## Returns PARRIED, STRUCK or "" (o could not be hit).
func _strike(f: Fighter, o: Fighter, dir: Vector2, c: float, power: float, drain: float, lift: float, sig: bool,
		back := Vector2.ZERO) -> String:
	if o.is_parrying():
		var push := back if back.length_squared() > 0.0 else -dir
		f.apply_hit(push, maxf(c, Rules.PARRY_MIN_PUSH_CHARGE), Rules.PARRY_PUSH_POWER * twists.knock_mult())
		o.parry_succeeded()
		# A swinger already at zero balance is Smashed by their own swing turned back.
		events.append({"t": "parry", "by": o.id, "to": f.id, "x": o.pos.x, "z": o.pos.z, "smash": f.smashed})
		return PARRIED
	if o.apply_hit(dir, c, power * twists.knock_mult(), drain, lift):
		events.append({"t": "hit", "by": f.id, "to": o.id, "c": c, "sig": sig, "smash": o.smashed})
		return STRUCK
	return ""


## Whether o is a fair target for f's strike: in the round, touchable, at a
## similar height and not behind something solid.
func _can_reach(f: Fighter, o: Fighter) -> bool:
	return o != f and o.is_in() and not o.is_untouchable() \
		and absf(o.pos.y - f.pos.y) <= Rules.SWING_MAX_HEIGHT_DIFF \
		and not hazard.blocks_swing(f.pos, o.pos)


## What a fighter's signature does to the others this tick (glossary: Signature).
func _signature(f: Fighter) -> void:
	if f.sig_started:
		_dash_struck[f.id] = {}
		events.append({"t": "sig", "id": f.id, "k": f.sig_kind()})
	if f.state == Fighter.State.SIGNATURE and f.sig_kind() == "dash":
		_dash_contacts(f)
	# A fighter that left the arena or was struck this very tick strikes nobody.
	if not f.sig_impact or not f.is_in() or f.state == Fighter.State.KNOCKBACK:
		return
	var s := f.signature()
	var c := float(s.get("charge", 0.0))
	var drain := float(s.get("drain", 1.0))
	var lift := float(s.get("lift", 1.0))
	match f.sig_kind():
		"strike":
			_sig_fx(f, "pull" if bool(s.get("pull", false)) else "strike")
			if bool(s.get("pull", false)):
				_pull(f, s, c, drain, lift)
			else:
				_area(f, float(s["range"]), float(s["arc"]), c, drain, lift)
		"leap":
			if s.has("land_arc"):
				_sig_fx(f, "land")
				_area(f, float(s["land_range"]), float(s["land_arc"]), c, drain, lift)
		"burrow":
			_sig_fx(f, "pop")
			_area(f, float(s["range"]), 360.0, c, drain, lift)


## A client effect event for a signature's impact, where and which way.
func _sig_fx(f: Fighter, kind: String) -> void:
	events.append({"t": "sig_fx", "id": f.id, "k": kind, "x": f.pos.x, "z": f.pos.z,
		"fx": f.facing.x, "fz": f.facing.y})


## Strikes every fighter within reach and arc of f's facing, pushing them away.
func _area(f: Fighter, reach: float, arc: float, c: float, drain: float, lift: float) -> void:
	for id in fighters:
		var o: Fighter = fighters[id]
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var dist := d.length()
		if dist > reach + o.stat("radius"):
			continue
		if arc < 360.0 and dist > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > arc * 0.5:
			continue
		var dir := d if dist > 0.01 else f.facing
		if _strike(f, o, dir, c, f.stat("power"), drain, lift, true) == PARRIED:
			return


## Frog's Tongue Lash: the nearest fighter in a straight lane is pulled in.
func _pull(f: Fighter, s: Dictionary, c: float, drain: float, lift: float) -> void:
	var best: Fighter = null
	var best_along := INF
	for id in fighters:
		var o: Fighter = fighters[id]
		if not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		var along := d.dot(f.facing)
		var side := absf(f.facing.cross(d))
		if along <= 0.0 or along > float(s["range"]) + o.stat("radius"):
			continue
		if side > float(s["width"]) + o.stat("radius"):
			continue
		if along < best_along:
			best_along = along
			best = o
	if best != null:
		# Pulled in; a parry throws the frog back the way it faces from.
		_strike(f, best, -f.facing, c, float(s["power"]), drain, lift, true, -f.facing)


## A dashing fighter strikes each fighter it runs into once per dash.
func _dash_contacts(f: Fighter) -> void:
	var s := f.signature()
	var struck: Dictionary = _dash_struck.get(f.id, {})
	_dash_struck[f.id] = struck
	for id in fighters:
		var o: Fighter = fighters[id]
		if struck.has(o.id) or not _can_reach(f, o):
			continue
		var d := Vector2(o.pos.x - f.pos.x, o.pos.z - f.pos.z)
		if d.length() > f.stat("radius") + o.stat("radius") + Rules.SIGNATURE_STRIKE_PAD:
			continue
		var dir := f.facing
		if bool(s.get("side", false)):
			# Bowled aside: off to whichever side of the path they stood on.
			var across := Vector2(-f.facing.y, f.facing.x)
			if across.dot(d) < 0.0:
				across = -across
			dir = across + f.facing * float(s["side_forward"])
		var res := _strike(f, o, dir, float(s["charge"]), f.stat("power"), float(s["drain"]), float(s["lift"]), true)
		if res != "":
			struck[o.id] = true  # a dodged contact can still be struck later in the dash
		if res == PARRIED:
			return
		if res == STRUCK and bool(s.get("stop", false)):
			f.end_signature()
			return


## Sumo shoving: overlapping fighters push each other apart, the heavier one
## moving less.
func _shove_apart() -> void:
	var ids: Array = fighters.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Fighter = fighters[ids[i]]
			var b: Fighter = fighters[ids[j]]
			if not a.is_in() or not b.is_in() or a.pos.y > 0.5 or b.pos.y > 0.5:
				continue
			if a.is_ghost() or b.is_ghost() or a.is_untouchable() or b.is_untouchable():
				continue
			var d := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z)
			var min_dist := a.stat("radius") + b.stat("radius")
			var dist := d.length()
			if dist >= min_dist:
				continue
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			var overlap := min_dist - dist
			var wa := a.shove_weight()
			var wb := b.shove_weight()
			var push_a := overlap * wb / (wa + wb)
			var push_b := overlap * wa / (wa + wb)
			# A rooted Crane does not budge: the other fighter takes the whole push.
			if a.is_rooted() != b.is_rooted():
				push_a = 0.0 if a.is_rooted() else overlap
				push_b = 0.0 if b.is_rooted() else overlap
			a.pos.x -= n.x * push_a
			a.pos.z -= n.y * push_a
			b.pos.x += n.x * push_b
			b.pos.z += n.y * push_b


func _record_ringouts() -> void:
	for id in fighters:
		var f: Fighter = fighters[id]
		if f.just_fell and not ringout_times.has(id):
			ringout_times[id] = fight_time
			events.append({"t": "ringout", "id": id})


## The last fighter standing wins, but only once DRAW_WINDOW has passed: if they
## also ring out inside that window the round is a draw.
func _check_end() -> void:
	var alive: Array = []
	for id in fighters:
		if (fighters[id] as Fighter).is_in():
			alive.append(id)
	if alive.is_empty():
		is_draw = true
		_set_phase(Phase.OVER)
		events.append({"t": "draw"})
	elif alive.size() == 1:
		_confirm_time = 0.0 if _confirm_time < 0.0 else _confirm_time + Rules.DT
		if _confirm_time >= Rules.DRAW_WINDOW - 0.0001:
			winner = int(alive[0])
			_set_phase(Phase.OVER)
			events.append({"t": "win", "id": winner})


func _set_phase(p: int) -> void:
	phase = p
	phase_time = 0.0
