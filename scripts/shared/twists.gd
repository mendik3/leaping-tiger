class_name Twists
extends RefCounted
## Twists (glossary: Twist): random happenings during a Round, such as a storm
## of coconuts or an earthquake. Runs on the server only, once per tick after
## the hazard. A twist acts only through hits, launches and balance, never
## through movement hooks, so client prediction (ADR 0003) is untouched.
## Clients draw the running twist from to_array() and its events.
##
## Off unless the Room turns it on (Room.twists), so a plain RoundSim (tests)
## has none. Seeded by the Room so a round can be replayed.

var enabled: bool = false
var kind: String = ""        ## the running twist (a Rules.TWISTS key), "" = none
var time_left: float = 0.0   ## seconds until the running twist ends
var next_at: float = Rules.TWIST_FIRST  ## fight_time the next twist starts at
var drops: Array = []        ## coconuts: [x, z, seconds until it lands], one per coconut
var peach: Vector2 = Vector2.ZERO  ## where the golden peach sits
var history: Array[String] = []    ## every twist this round, in order (playtest log)
var seed_value: int = 0            ## replays this round's twists (playtest log)

var _rng := RandomNumberGenerator.new()
var _last: String = ""
var _quaked: bool = false


func seed_with(value: int) -> void:
	seed_value = value
	_rng.seed = value


## Multiplier on all knockback from strikes right now (Gong of Fury).
func knock_mult() -> float:
	return Rules.GONG_KNOCK_MULT if kind == "gong" else 1.0


func round_step(sim: RoundSim) -> void:
	if not enabled:
		return
	if kind == "":
		if not sim.sudden_death and sim.fight_time >= next_at:
			_start(sim)
		return
	time_left -= Rules.DT
	match kind:
		"coconuts":
			_coconuts(sim)
		"quake":
			if not _quaked and time_left <= float(Rules.TWISTS["quake"]["time"]) - Rules.QUAKE_WARN:
				_quake(sim)
		"peach":
			_peach(sim)
	# Sudden death ends a twist early: the round's finale belongs to the arena.
	if time_left <= 0.0 or sim.sudden_death:
		_end(sim)


func _start(sim: RoundSim) -> void:
	var pool: Array = Rules.TWISTS.keys()
	if pool.size() > 1:
		pool.erase(_last)
	kind = String(pool[_rng.randi_range(0, pool.size() - 1)])
	_last = kind
	history.append(kind)
	time_left = float(Rules.TWISTS[kind]["time"])
	_quaked = false
	drops.clear()
	match kind:
		"coconuts":
			var alive := _alive(sim)
			for i in Rules.COCONUT_COUNT:
				var spot := _random_spot(sim.arena_radius - Rules.COCONUT_EDGE_MARGIN)
				# Some coconuts fall where a fighter stands, so nobody can ignore the storm.
				if not alive.is_empty() and _rng.randf() < Rules.COCONUT_AIMED:
					var f: Fighter = alive[_rng.randi_range(0, alive.size() - 1)]
					# A vanished Monkey is aimed at where its decoy stands, not given away.
					var at := f.vanish_at if f.is_hidden() else f.pos
					spot = Vector2(at.x, at.z)
				drops.append([spot.x, spot.y, Rules.COCONUT_WARN + i * Rules.COCONUT_SPACING])
		"peach":
			peach = _random_spot(sim.arena_radius * Rules.PEACH_SPAWN_FRAC)
	sim.events.append({"t": "twist", "k": kind})


func _end(sim: RoundSim) -> void:
	kind = ""
	drops.clear()
	next_at = sim.fight_time + _rng.randf_range(Rules.TWIST_GAP_MIN, Rules.TWIST_GAP_MAX)
	sim.events.append({"t": "twist_end"})


func _coconuts(sim: RoundSim) -> void:
	for d: Array in drops:
		var before := float(d[2])
		d[2] = before - Rules.DT
		if before <= 0.0 or float(d[2]) > 0.0:
			continue
		var at := Vector2(float(d[0]), float(d[1]))
		sim.events.append({"t": "twist_fx", "k": "coconut", "x": at.x, "z": at.y})
		for f: Fighter in _alive(sim):
			var away := Vector2(f.pos.x, f.pos.z) - at
			if away.length() > Rules.COCONUT_RADIUS + f.stat("radius") or f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
				continue
			# Dead centre: knocked off any which way.
			var dir := away if not away.is_zero_approx() else Vector2.from_angle(_rng.randf() * TAU)
			if f.apply_hit(dir, Rules.COCONUT_CHARGE, 1.0, 1.0, 1.0, false, sim.arena_radius):
				sim.events.append({"t": "hit", "by": 0, "to": f.id, "c": Rules.COCONUT_CHARGE, "twist": true})


func _quake(sim: RoundSim) -> void:
	_quaked = true
	sim.events.append({"t": "twist_fx", "k": "quake"})
	for f: Fighter in _alive(sim):
		if f.pos.y <= Rules.TWIST_GROUND_Y and not f.is_untouchable():
			f.drain_balance(Rules.QUAKE_DRAIN)


func _peach(sim: RoundSim) -> void:
	for f: Fighter in _alive(sim):
		if f.pos.y > Rules.PEACH_MAX_Y or f.is_untouchable():
			continue
		if Vector2(f.pos.x, f.pos.z).distance_to(peach) <= f.stat("radius") + Rules.PEACH_REACH:
			f.balance = Rules.BALANCE_MAX
			f.sig_cooldown = 0.0
			sim.events.append({"t": "twist_fx", "k": "peach", "id": f.id, "x": peach.x, "z": peach.y})
			time_left = 0.0
			return


func _alive(sim: RoundSim) -> Array:
	var out: Array = []
	for id in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in():
			out.append(f)
	return out


func _random_spot(max_r: float) -> Vector2:
	var ang := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * maxf(0.0, max_r)
	return Vector2(cos(ang), sin(ang)) * r


# --- Sync -----------------------------------------------------------------

## [kind, time_left, peach x, peach z, then x, z, t for each coconut].
func to_array() -> Array:
	var a: Array = [kind, time_left, peach.x, peach.y]
	for d: Array in drops:
		a.append_array(d)
	return a


func apply_array(a: Array) -> void:
	if a.size() < 4:
		kind = ""
		drops.clear()
		return
	kind = String(a[0])
	time_left = float(a[1])
	peach = Vector2(float(a[2]), float(a[3]))
	drops.clear()
	var i := 4
	while i + 2 < a.size():
		drops.append([float(a[i]), float(a[i + 1]), float(a[i + 2])])
		i += 3
