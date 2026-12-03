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
var winner: int = NO_WINNER
var is_draw: bool = false
## What happened this tick, for client effects: {"t": "hit"|"swing"|"ringout"|...}
var events: Array = []

var _confirm_time: float = -1.0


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

	if phase != Phase.FIGHT:
		return
	hazard.round_step(self)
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
	events.append({"t": "swing", "id": f.id, "c": f.released_swing})
	var reach := f.stat("reach")
	var half_arc := Rules.SWING_ARC_DEG * f.mod("swing_arc") * 0.5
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
		if o.is_parrying():
			# Parried: the swing is turned back on the attacker and stops there.
			f.apply_hit(-dir, maxf(f.released_swing, Rules.PARRY_MIN_PUSH_CHARGE), Rules.PARRY_PUSH_POWER)
			o.parry_succeeded()
			events.append({"t": "parry", "by": o.id, "to": f.id})
			return
		if o.apply_hit(dir, f.released_swing, f.stat("power"), drain_mult, f.mod("knockback_lift")):
			events.append({"t": "hit", "by": f.id, "to": o.id, "c": f.released_swing})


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
