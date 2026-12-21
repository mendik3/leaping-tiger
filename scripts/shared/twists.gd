class_name Twists
extends RefCounted
## Twists (glossary: Twist): random happenings during a Round, such as a storm
## of coconuts or a little Nian dragging a firecracker string across the arena.
## Part of the deterministic Match simulation on every peer (ADR 0005, ADR
## 0011), run once per tick after the hazard: state only in these script
## variables, randomness only from the seeded _rng. Clients draw the running
## twist from to_array() and its events.
##
## Off unless the Room turns it on (Room.twists), so a plain RoundSim (tests)
## has none. Seeded from the Match so a round can be replayed.

var enabled: bool = false
var kind: String = ""        ## the running twist (a Rules.TWISTS key), "" = none
var time_left: float = 0.0   ## seconds until the running twist ends
var next_at: float = Rules.TWIST_FIRST  ## fight_time the next twist starts at
var drops: Array = []        ## coconuts: [x, z, seconds until it lands], one per coconut
var peach: Vector2 = Vector2.ZERO  ## where the golden peach sits
var history: Array[String] = []    ## every twist this round, in order (playtest log)
var seed_value: int = 0            ## replays this round's twists (playtest log)
var only: String = ""              ## --twist: every twist is this one; "all" (Mayhem mode too): each in turn
var began_at: float = 0.0          ## fight_time the running twist started at
## Firecracker String: the Nian's lane, a chord from lane_from (where it
## appears) to lane_to (where it runs off), seconds since the twist began, and
## how many crackers have popped so far (they pop in order from the entry end).
var lane_from: Vector2 = Vector2.ZERO
var lane_to: Vector2 = Vector2.ZERO
var fc_time: float = 0.0
var popped: int = 0
var bumped: Array[int] = []        ## fighters the Nian has already bumped (this run)
var runs_left: int = 0             ## Firecracker String: runs still to come after this one
## Earthquake: the running jolt's heading (rad), the seeded offset of how its
## direction varies across the Arena, and seconds into the twist.
var quake_dir: float = 0.0
var quake_wave: float = 0.0
var quake_time: float = 0.0
## Hot Bao (docs/twist-hot-bao.md): who holds the bun (a fighter id, -1 none),
## who last passed it (or was blasted, for the aftermath; -1 none), which part
## of the run it is in (BaoPhase), seconds of fuse left (never reset by a
## pass), seconds of pass lock left, seconds left of the warning or the
## aftermath, and where the holder stood at the end of the last tick (bots).
enum BaoPhase { WARN, FUSE, AFTER }
var bao_holder: int = -1
var bao_from: int = -1
var bao_phase: int = BaoPhase.WARN
var bao_fuse: float = 0.0
var bao_lock: float = 0.0
var bao_wait: float = 0.0
var bao_at: Vector2 = Vector2.ZERO

var _rng := RandomNumberGenerator.new()
var _last: String = ""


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
		"firecrackers":
			_firecrackers(sim)
		"quake":
			_quake(sim)
		"peach":
			_peach(sim)
		"bao":
			_bao(sim)
	# Sudden death ends a twist early: the round's finale belongs to the arena.
	if time_left <= 0.0 or sim.sudden_death:
		_end(sim)


func _start(sim: RoundSim) -> void:
	var pool: Array = Rules.TWISTS.keys() if only == "" or only == "all" else [only]
	if sim.hazard is GongGolf or sim.hazard is GolfFu:
		for k: String in Rules.TWISTS_NOT_IN_BALL_GAMES:
			pool.erase(k)
	if pool.is_empty():
		next_at = sim.fight_time + Rules.TWIST_GAP_MAX  # nothing that fits this mode
		return
	if only == "all":  # debug (--twist all): every Twist in turn
		pool = [pool[(pool.find(_last) + 1) % pool.size()]]
	if pool.size() > 1:
		pool.erase(_last)
	began_at = sim.fight_time
	begin(sim, String(pool[_rng.randi_range(0, pool.size() - 1)]))


## Starts twist k now (tests call this to force one).
func begin(sim: RoundSim, k: String) -> void:
	kind = k
	_last = kind
	history.append(kind)
	time_left = float(Rules.TWISTS[kind]["time"])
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
		"quake":
			quake_time = 0.0
			quake_dir = _rng.randf() * TAU
			quake_wave = _rng.randf() * TAU
		"firecrackers":
			runs_left = Rules.FC_RUNS - 1
			_random_lane(sim, false)
	sim.events.append({"t": "twist", "k": kind})
	if kind == "bao":
		_bao_begin(sim)


## Firecracker String: a random chord across the arena. With come_back, it
## starts from the end nearer where the last run left, so the Nian turns round.
func _random_lane(sim: RoundSim, come_back: bool) -> void:
	var dir := Vector2.from_angle(_rng.randf() * TAU)
	var off := _rng.randf_range(-Rules.FC_LANE_OFFSET, Rules.FC_LANE_OFFSET) * sim.arena_radius
	var mid := Vector2(-dir.y, dir.x) * off
	# Coming back, the chord passes on the side the last run left by, so the end
	# it starts from (the nearer one) is on that side too, never across the arena.
	if come_back and mid.dot(lane_to) < 0.0:
		mid = -mid
	var half := sqrt(maxf(0.0, sim.arena_radius * sim.arena_radius - off * off))
	var a := mid - dir * half
	var b := mid + dir * half
	if come_back and b.distance_to(lane_to) < a.distance_to(lane_to):
		set_lane(b, a)
	else:
		set_lane(a, b)


## Firecracker String: lays the lane from a to b and restarts the run on it.
func set_lane(a: Vector2, b: Vector2) -> void:
	lane_from = a
	lane_to = b
	fc_time = 0.0
	popped = 0
	bumped.clear()
	# Runs until the spark reaches the last cracker (Rules.TWISTS' time is a cap).
	time_left = minf(float(Rules.TWISTS["firecrackers"]["time"]),
		Rules.FC_TELEGRAPH + Rules.FC_FUSE_DELAY + cracker_s(cracker_count() - 1) / Rules.FC_FUSE_SPEED + 2.0 * Rules.DT)


func _end(sim: RoundSim) -> void:
	kind = ""
	drops.clear()
	_bao_clear()
	next_at = sim.fight_time + _rng.randf_range(Rules.TWIST_GAP_MIN, Rules.TWIST_GAP_MAX)
	if only != "":  # Mayhem mode or --twist: one every MAYHEM_EVERY / DEMO_TWIST_EVERY seconds
		next_at = maxf(sim.fight_time, began_at + (Rules.MAYHEM_EVERY if only == "all" else Rules.DEMO_TWIST_EVERY))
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


# --- Earthquake -------------------------------------------------------------

## Whether the ground is jolting yet (the rumble before it is only a warning).
func quake_shaking() -> bool:
	return kind == "quake" and quake_time >= Rules.QUAKE_WARN


## How far (0..1) the running jolt is through its back-and-forth swing: 0 at
## its start and end, 1 at its peak.
func quake_strength() -> float:
	if not quake_shaking():
		return 0.0
	var into := fmod(quake_time - Rules.QUAKE_WARN, Rules.QUAKE_JOLT_EVERY) / Rules.QUAKE_JOLT_EVERY
	return sin(PI * into)


## The shove (m/s, x and z) the jolting ground gives a Fighter standing at p.
func quake_push(p: Vector2) -> Vector2:
	var k := quake_strength()
	if k <= 0.0:
		return Vector2.ZERO
	var w := Rules.QUAKE_WAVE
	var turn := Rules.QUAKE_SPREAD * sin(p.x * w + quake_wave) * cos(p.y * w - quake_wave)
	return Vector2.from_angle(quake_dir + turn) * Rules.QUAKE_SPEED * k


func _quake(sim: RoundSim) -> void:
	var before := quake_time
	quake_time += Rules.DT
	if quake_time < Rules.QUAKE_WARN:
		return
	# A new jolt: the ground heads back the other way, turned at random.
	var jolt := floori((quake_time - Rules.QUAKE_WARN) / Rules.QUAKE_JOLT_EVERY)
	if before < Rules.QUAKE_WARN or jolt != floori((before - Rules.QUAKE_WARN) / Rules.QUAKE_JOLT_EVERY):
		if before >= Rules.QUAKE_WARN:
			quake_dir = wrapf(quake_dir + PI + _rng.randf_range(-Rules.QUAKE_TURN, Rules.QUAKE_TURN), 0.0, TAU)
		sim.events.append({"t": "twist_fx", "k": "jolt", "a": quake_dir})
	for f: Fighter in _alive(sim):
		if f.pos.y > Rules.TWIST_GROUND_Y or f.is_untouchable() or f.is_rooted() or f.state == Fighter.State.LEDGE:
			continue
		var push := quake_push(Vector2(f.pos.x, f.pos.z)) * Rules.DT
		f.pos = sim.hazard.resolve_solid(f.pos + Vector3(push.x, 0.0, push.y), f.stat("radius"))


# --- Firecracker String ---------------------------------------------------

func lane_dir() -> Vector2:
	return (lane_to - lane_from).normalized()


func lane_length() -> float:
	return lane_from.distance_to(lane_to)


## How many crackers the string has: one every FC_SPACING along the lane.
func cracker_count() -> int:
	return maxi(1, int(lane_length() / Rules.FC_SPACING))


## How far along the lane cracker i lies (the first nearest the entry end).
func cracker_s(i: int) -> float:
	return Rules.FC_SPACING * (float(i) + 0.5)


func cracker_at(i: int) -> Vector2:
	return lane_from + lane_dir() * cracker_s(i)


## Whether the Nian has set off (the Telegraph is over).
func nian_running() -> bool:
	return fc_time >= Rules.FC_TELEGRAPH


## How far along the lane the Nian is (0 at the entry edge, past
## lane_length() once it has run off).
func nian_s() -> float:
	return nian_s_at(fc_time)


## How far along the lane the fuse spark is (negative before it is lit).
func fuse_s() -> float:
	return fuse_s_at(fc_time)


## nian_s() and fuse_s() at a given time into the twist (the client draws
## between ticks with these).
static func nian_s_at(time: float) -> float:
	return Rules.FC_RUN_SPEED * maxf(0.0, time - Rules.FC_TELEGRAPH)


static func fuse_s_at(time: float) -> float:
	return Rules.FC_FUSE_SPEED * (time - Rules.FC_TELEGRAPH - Rules.FC_FUSE_DELAY)


func _firecrackers(sim: RoundSim) -> void:
	fc_time += Rules.DT
	var dir := lane_dir()
	var side := Vector2(-dir.y, dir.x)
	if nian_running() and nian_s() <= lane_length():
		var at := lane_from + dir * nian_s()
		for f: Fighter in _alive(sim):
			if bumped.has(f.id) or f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF or f.is_untouchable():
				continue
			var fp := Vector2(f.pos.x, f.pos.z)
			if fp.distance_to(at) > Rules.FC_BUMP_RADIUS + f.stat("radius"):
				continue
			# Knocked aside out of the lane (to whichever side it stands on) and along the run.
			var out := side if side.dot(fp - at) >= 0.0 else -side
			if f.apply_hit(out + dir * Rules.FC_BUMP_ALONG, Rules.FC_BUMP_CHARGE, 1.0, 1.0, 1.0, false, sim.arena_radius):
				bumped.append(f.id)
				sim.events.append({"t": "twist_fx", "k": "nian_bump", "x": at.x, "z": at.y, "id": f.id})
				sim.events.append({"t": "hit", "by": 0, "to": f.id, "c": Rules.FC_BUMP_CHARGE, "twist": true})
	var count := cracker_count()
	while popped < count and fuse_s() >= cracker_s(popped):
		_pop(sim, popped, side)
		popped += 1
	if popped >= count:
		if runs_left > 0:
			runs_left -= 1
			_random_lane(sim, true)
		else:
			time_left = 0.0


## Cracker i pops: a small strike pushing out from it.
func _pop(sim: RoundSim, i: int, side: Vector2) -> void:
	var at := cracker_at(i)
	sim.events.append({"t": "twist_fx", "k": "pop", "x": at.x, "z": at.y, "i": i})
	for f: Fighter in _alive(sim):
		if f.pos.y > Rules.SWING_MAX_HEIGHT_DIFF or f.is_untouchable():
			continue
		var away := Vector2(f.pos.x, f.pos.z) - at
		if away.length() > Rules.FC_POP_RADIUS + f.stat("radius"):
			continue
		# Right on top of it: blown out of the lane, to the lane's left.
		var dir := away if not away.is_zero_approx() else side
		if f.apply_hit(dir, Rules.FC_POP_CHARGE, 1.0, 1.0, 1.0, false, sim.arena_radius):
			sim.events.append({"t": "hit", "by": 0, "to": f.id, "c": Rules.FC_POP_CHARGE, "twist": true})


## Bots: which way to step to keep out of the running twist's way at p (ZERO
## if it is nowhere near): the Nian's lane ahead of it, and the unpopped
## string behind it. In an Earthquake: inward, from the outer part of the
## Arena (arena_radius), harder the nearer the edge.
func bot_avoid(p: Vector2, arena_radius := 0.0) -> Vector2:
	if kind == "bao":
		return _bao_avoid(p, arena_radius)
	if kind == "quake":
		var out := p.length() / maxf(arena_radius, 0.001) - Rules.QUAKE_BOT_KEEP_IN
		if arena_radius <= 0.0 or out <= 0.0:
			return Vector2.ZERO
		return -p.normalized() * minf(1.0, out / (1.0 - Rules.QUAKE_BOT_KEEP_IN))
	if kind != "firecrackers":
		return Vector2.ZERO
	var dir := lane_dir()
	var along := (p - lane_from).dot(dir)
	var side := Vector2(-dir.y, dir.x)
	var off := side.dot(p - lane_from)
	var width := 0.0
	if along >= nian_s() - Rules.FC_BOT_BEHIND and along <= lane_length():
		width = Rules.FC_BUMP_RADIUS + Rules.FC_BOT_MARGIN  # the Nian is still to come here
	elif along >= maxf(0.0, fuse_s()) - Rules.FC_BOT_BEHIND and along < nian_s() and popped < cracker_count():
		width = Rules.FC_POP_RADIUS + Rules.FC_BOT_MARGIN  # a cracker here has yet to pop
	if width <= 0.0 or absf(off) >= width:
		return Vector2.ZERO
	return (side if off >= 0.0 else -side) * (width - absf(off)) / width


## Hot Bao: away from the bun's holder within BAO_BOT_FLEE_RADIUS, harder in
## the panic; never outward once past BAO_BOT_FLEE_KEEP_IN of the radius, so
## keeping in from the edge wins. The holder itself and its teammates are left
## out by the bot (BotBrain), as Twists does not know who asks.
func _bao_avoid(p: Vector2, arena_radius: float) -> Vector2:
	if bao_holder == -1 or bao_phase == BaoPhase.AFTER:
		return Vector2.ZERO
	var away := p - bao_at
	var d := away.length()
	if d >= Rules.BAO_BOT_FLEE_RADIUS or d < 0.001:
		return Vector2.ZERO
	var push := away / d * (1.0 - d / Rules.BAO_BOT_FLEE_RADIUS) * Rules.BAO_BOT_FLEE_WEIGHT \
		* (Rules.BAO_BOT_FLEE_PANIC if bao_panic() else 1.0)
	if arena_radius > 0.0 and p.length() > arena_radius * Rules.BAO_BOT_FLEE_KEEP_IN:
		var out := p.normalized()
		var o := push.dot(out)
		if o > 0.0:
			push -= out * o
	return push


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


# --- Hot Bao ----------------------------------------------------------------

func _bao_clear() -> void:
	bao_holder = -1
	bao_from = -1
	bao_phase = BaoPhase.WARN
	bao_fuse = 0.0
	bao_lock = 0.0
	bao_wait = 0.0


## The bun picks its first holder and starts to fall (BAO_WARN). With nobody
## in play, the Twist ends quietly.
func _bao_begin(sim: RoundSim) -> void:
	_bao_clear()
	bao_wait = Rules.BAO_WARN
	bao_fuse = Rules.BAO_FUSE
	bao_holder = _most_balance(sim)
	if bao_holder == -1:
		time_left = 0.0
		return
	_bao_mark(sim)
	sim.events.append({"t": "twist_fx", "k": "bao_drop", "id": bao_holder})


func _bao(sim: RoundSim) -> void:
	bao_lock = maxf(0.0, bao_lock - Rules.DT)
	if bao_phase != BaoPhase.AFTER:
		var h: Fighter = sim.fighters.get(bao_holder)
		if h == null or not h.is_in():
			_bao_hop(sim)
			if bao_holder == -1:
				return  # nobody left to take it: the Twist ends, no blast
		_bao_mark(sim)
	match bao_phase:
		BaoPhase.WARN:
			bao_wait -= Rules.DT
			if bao_wait <= 0.0001:
				bao_phase = BaoPhase.FUSE
				bao_wait = 0.0
				sim.events.append({"t": "twist_fx", "k": "bao_land", "id": bao_holder})
		BaoPhase.FUSE:
			bao_fuse -= Rules.DT
			if bao_fuse <= 0.0001:
				_bao_blast(sim)
		BaoPhase.AFTER:
			bao_wait -= Rules.DT
			if bao_wait <= 0.0001:
				time_left = 0.0


func _bao_mark(sim: RoundSim) -> void:
	var h: Fighter = sim.fighters.get(bao_holder)
	if h != null:
		bao_at = Vector2(h.pos.x, h.pos.z)


## The holder was rung out (or left): the bun hops to the Fighter in play with
## the most Balance, under the pass lock; the fuse runs on. Nobody in play:
## the Twist ends quietly.
func _bao_hop(sim: RoundSim) -> void:
	var old := bao_holder
	bao_holder = _most_balance(sim)
	if bao_holder == -1:
		bao_from = old
		time_left = 0.0
		return
	bao_from = old
	bao_lock = Rules.BAO_PASS_LOCK
	sim.events.append({"t": "twist_fx", "k": "bao_hop", "from": old, "id": bao_holder})


## The fuse ran out: the holder is Stunned. Nobody else is touched, and the
## blast itself neither knocks back nor drains Balance.
func _bao_blast(sim: RoundSim) -> void:
	var h: Fighter = sim.fighters[bao_holder]
	h.stun(Rules.BAO_STUN)
	sim.events.append({"t": "twist_fx", "k": "bao_blast", "id": h.id, "x": h.pos.x, "z": h.pos.z})
	bao_from = bao_holder
	bao_holder = -1
	bao_fuse = 0.0
	bao_phase = BaoPhase.AFTER
	bao_wait = Rules.BAO_AFTER


## RoundSim._strike: by's strike landed on to (to was hit: not Parried,
## Dodged, untouchable or a teammate). If by holds the bun, the fuse is
## running and the pass lock is over, the bun passes to to. Several landed
## strikes in one tick go in RoundSim's fixed strike order, and the pass lock
## stops it coming straight back.
func strike_landed(sim: RoundSim, by: Fighter, to: Fighter) -> void:
	if kind != "bao" or bao_phase != BaoPhase.FUSE or by.id != bao_holder or bao_lock > 0.0 or to == by:
		return
	if sim.fighters.get(to.id) != to or sim.is_ally(by, to):
		return  # a ball, a prop or a decoy, not a Fighter
	bao_from = by.id
	bao_holder = to.id
	bao_lock = Rules.BAO_PASS_LOCK
	bao_at = Vector2(to.pos.x, to.pos.z)
	sim.events.append({"t": "twist_fx", "k": "bao_pass", "from": by.id, "id": to.id})


## Whether fighter id holds the bun now (the warning included).
## The Twist that ran last (Mayhem mode carries its turns over from the round before).
func set_last(id: String) -> void:
	_last = id


func bao_holding(id: int) -> bool:
	return kind == "bao" and bao_phase != BaoPhase.AFTER and bao_holder == id and id != -1


## How far the fuse has burnt, 0 (lit, or still falling) to 1 (the blast).
func bao_progress() -> float:
	if kind != "bao":
		return 0.0
	if bao_phase == BaoPhase.WARN:
		return 0.0
	if bao_phase == BaoPhase.AFTER:
		return 1.0
	return clampf(1.0 - bao_fuse / Rules.BAO_FUSE, 0.0, 1.0)


## In the last BAO_PANIC s of the fuse: the bun's warning turns frantic.
func bao_panic() -> bool:
	return kind == "bao" and bao_phase == BaoPhase.FUSE and bao_fuse <= Rules.BAO_PANIC


## The Fighter in play with the most Balance (fighters in spawn order; a tie
## goes to the seeded RNG), or -1 if nobody is in play.
func _most_balance(sim: RoundSim) -> int:
	var best: Array[int] = []
	var top := -INF
	for f: Fighter in _alive(sim):
		if f.balance > top:
			top = f.balance
			best = [f.id]
		elif f.balance == top:
			best.append(f.id)
	if best.is_empty():
		return -1
	if best.size() == 1:
		return best[0]
	return best[_rng.randi_range(0, best.size() - 1)]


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

## How many entries of to_array() come before the coconuts.
const SYNC_FIXED := 19


## [kind, time_left, peach x, peach z, lane from x, z, lane to x, z,
## firecracker time, crackers popped, quake heading, wave and time, the Hot
## Bao's holder, from, phase, fuse, lock and wait, then x, z, t for each
## coconut].
func to_array() -> Array:
	var a: Array = [kind, time_left, peach.x, peach.y, lane_from.x, lane_from.y, lane_to.x, lane_to.y, fc_time, popped,
		quake_dir, quake_wave, quake_time, bao_holder, bao_from, bao_phase, bao_fuse, bao_lock, bao_wait]
	for d: Array in drops:
		a.append_array(d)
	return a


func apply_array(a: Array) -> void:
	if a.size() < SYNC_FIXED:
		kind = ""
		drops.clear()
		_bao_clear()
		return
	kind = String(a[0])
	time_left = float(a[1])
	peach = Vector2(float(a[2]), float(a[3]))
	lane_from = Vector2(float(a[4]), float(a[5]))
	lane_to = Vector2(float(a[6]), float(a[7]))
	fc_time = float(a[8])
	popped = int(a[9])
	quake_dir = float(a[10])
	quake_wave = float(a[11])
	quake_time = float(a[12])
	bao_holder = int(a[13])
	bao_from = int(a[14])
	bao_phase = int(a[15])
	bao_fuse = float(a[16])
	bao_lock = float(a[17])
	bao_wait = float(a[18])
	drops.clear()
	var i := SYNC_FIXED
	while i + 2 < a.size():
		drops.append([float(a[i]), float(a[i + 1]), float(a[i + 2])])
		i += 3
