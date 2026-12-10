class_name AiBoss
extends Boss
## LAO-9000, the Giant AI: Boss Rush's second Boss (Rules.AI_*), fought in the
## Jade Server Shrine (ADR 0014, its shots ADR 0015). A giant computer that
## stands at the back of its arena and never walks; it opens with a speech
## (intro_time: the countdown waits for it) and then fires Patterns of
## terminal glyphs and commands. Its loop:
##
## - IDLE: it rests a moment, then picks its next Pattern (its seeded RNG):
##   AI_PLAIN_PER_BIG plain ones, then a big one (its Lock-on first, then a
##   wall of output and the Lock-on in turn from phase 2).
## - TELEGRAPH: the Pattern is shown before anything is fired: the command on
##   its screen, the fan's or the volley's aim (following its target until
##   just before it fires), the lock rings, and every sweep's line, gap and
##   safe lanes (a sweep waits out its `warn` before it is live).
## - FIRE: shots leave its screen; sweeps roll across the arena. Shots and
##   sweeps knock fighters back a little and drain Balance; a Dodge (or
##   anything untouchable) passes through them; a Parry (or a Lotus Dance)
##   sends a shot back into the AI, which always hurts it.
## - After a big Pattern: OVERHEAT (its shots and sweeps vanish; strikes do
##   full damage), then REBOOT, then straight on to its next Telegraph.
##   Otherwise only Rules.AI_GUARD_MULT of a strike gets through.
## - The rests are short: a Pattern of shots ends as its last one leaves the
##   screen and one of sweeps once they are nearly across, so the next
##   Telegraph shows while the last Pattern is still flying.
## - Four phases as its health drops (Rules.AI_PHASE_AT), the last its Rage:
##   quicker shots, shorter Telegraphs, more of everything, a second scan
##   line, the loading bar, plain Patterns that bring a scan line along, and
##   its floor's rim deleted step by step (Rules.AI_FLOOR, Boss.shrink_floor).
##   Each new phase opens with an INTERLUDE: it types a Taunt while a light
##   sprinkle of glyphs keeps everyone moving. Rage opens with its Lock-on.
## - Its Lock-on fires on a beat: more shots at each fighter every phase
##   (Rules.AI_LOCK_SHOTS), each to be Parried.
## - Any of its hits on a fighter at zero Balance is a Smash (Boss.hit_fighter).
## - Taunts (Rules.AI_TAUNTS): at a phase, a Ring-out, the team's last Stock,
##   its Lock-on hitting or coming back, an Overheat, a Reboot, low health,
##   its defeat and the team's. Each is an "ai_taunt" event naming its line
##   (moment "m", line "n", fighter's animal "a"), picked by its own seeded
##   RNG so every peer shows the same; the client types it out.
## - DEFEATED once its health is gone.
##
## Determinism (ADR 0011): every choice comes from its own seeded RNG, it
## reads fighters only in RoundSim's order, and its shots live in a fixed pool
## of plain packed arrays (ADR 0015) that SimState saves with the rest.

enum Act { IDLE, TELEGRAPH, FIRE, OVERHEAT, REBOOT, DEFEATED, INTERLUDE }
enum Pattern { NONE, FAN, SPIRAL, VOLLEY, SCAN, WALL, LOAD, LOCK }
## A shot's kind in its pool slot (FREE: an empty slot).
enum Shot { FREE, GLYPH, COMMAND, LOCK }
## Added to a shot's kind once a Parry sends it back into the AI.
const RETURNING := 8
## A sweep's shape: a straight line rolling across the arena, or a beam
## turning round the AI.
enum Sweep { LINE, ARC }
## Mixed into the Match's seed for its Taunts' own RNG.
const TAUNT_SALT := 0x7a17

var act: int = Act.IDLE
var act_time: float = 0.0
var rest: float = Rules.AI_FIRST_REST
var phase: int = 1
var pattern: int = Pattern.NONE
var last_pattern: int = Pattern.NONE
## Patterns started so far; sweeps carry the number of the one they belong to.
var pattern_no: int = 0
var plain_since_big: int = 0
var bigs: int = 0
var telegraph: float = 0.0  ## this Pattern's Telegraph length
var fired: int = 0          ## waves, bursts or shots fired of this Pattern so far
var spin: float = 0.0       ## the spiral's starting angle
## Who this Pattern aims at (the fan's and volley's targets, the Lock-on's
## fighters), and the aim at each (unit vectors from its screen).
var targets: Array[int] = []
var aims: Array[Vector2] = []
var lock_sent: int = 0
var lock_back: int = 0
## This Lock-on's shots at each fighter, its beat, and what each sent back
## does to it: fixed when it starts, so a phase reached mid-Lock-on changes
## nothing until the next.
var lock_each: int = Rules.AI_LOCK_SHOTS[0]
var lock_beat: float = Rules.AI_LOCK_BEAT[0]
var lock_damage: float = Rules.AI_LOCK_RETURN_DAMAGE[0]
## Its next big Pattern is the Lock-on whatever the turn (Rage opens with it).
var lock_next: bool = false
var overheat: float = 0.0  ## this Overheat's length
## The phase whose INTERLUDE is still to come (0: none), shown as soon as the
## Pattern or Overheat under way is over.
var interlude_due: int = 0
var sprinkled: int = 0     ## the INTERLUDE's sprinkles fired so far
## Its latest Taunt: [moment, line, animal ("" for none), how many so far];
## the snapshot carries it so its INTERLUDE's line is typed on its screen.
var taunt: Array = ["", 0, "", 0]
var taunt_at: float = -99.0  ## RoundSim.fight_time of its latest Taunt
var low_said: bool = false   ## its low-health Taunt is said once
## The last line said of each moment, so a moment does not repeat itself.
var _said: Dictionary = {}
## Its Taunts' own RNG (seeded with the rest), so what it says never changes
## which Patterns it fires.
var _taunt_rng := RandomNumberGenerator.new()

## The shot pool (ADR 0015): slot i is free when shot_kind[i] == Shot.FREE.
var shot_kind := PackedInt32Array()
var shot_pos := PackedVector2Array()
var shot_vel := PackedVector2Array()
var shot_age := PackedFloat32Array()
## A Lock-on shot's fighter; a returning shot's sender (who Parried it).
var shot_who := PackedInt32Array()
## A number per shot fired, so the client can follow one between snapshots.
var shot_serial := PackedInt32Array()
var _serial: int = 0
## Live and warning sweeps: {"k": Sweep, "p": Pattern, "no": pattern_no,
## "warn": seconds until live, "half": half thickness, "gaps":
## PackedFloat32Array [centre, half width, ...] measured along the line (or
## from the AI for an ARC), "drain", "knock", "struck": {fighter id: true},
## and for a LINE "n" (its travel direction), "at" (offset along n) and
## "to" (where it ends); for an ARC "ang", "to" (angles) and "turn" (rad/s)}.
var sweeps: Array[Dictionary] = []


func begin(fighters: int) -> void:
	max_health = Rules.AI_HEALTH + Rules.AI_HEALTH_PER_FIGHTER * fighters
	health = max_health
	pos = Vector3(Rules.AI_START.x, 0.0, Rules.AI_START.y)
	facing = Vector2(-Rules.AI_START.x, -Rules.AI_START.y).normalized()
	shot_kind.resize(Rules.AI_SHOT_MAX)
	shot_pos.resize(Rules.AI_SHOT_MAX)
	shot_vel.resize(Rules.AI_SHOT_MAX)
	shot_age.resize(Rules.AI_SHOT_MAX)
	shot_who.resize(Rules.AI_SHOT_MAX)
	shot_serial.resize(Rules.AI_SHOT_MAX)


func seed_with(value: int) -> void:
	super.seed_with(value)
	_taunt_rng.seed = value ^ TAUNT_SALT


func intro_time() -> float:
	return Rules.ai_speech_time()


func hit_radius() -> float:
	return Rules.AI_HIT_RADIUS


func is_stunned() -> bool:
	return act == Act.OVERHEAT


func damage_mult() -> float:
	return Rules.AI_OVERHEAT_DAMAGE_MULT if is_stunned() else Rules.AI_GUARD_MULT


func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	var dealt := super.take_damage(sim, by, amount)
	if dealt > 0.0 and not is_defeated():
		_check_phase(sim)
	return dealt


## Whether a Pattern is a big one (an Overheat follows it).
static func is_big(p: int) -> bool:
	return p == Pattern.LOCK or p == Pattern.WALL


## Its floor's radius in this phase (the rim is deleted as it goes).
func floor_for_health() -> float:
	return Rules.AI_FLOOR[phase - 1]


## Whether it is in its Rage (its last phase).
func is_raging() -> bool:
	return phase >= Rules.AI_RAGE_PHASE


## The phase its health puts it in: 1 to Rules.AI_RAGE_PHASE.
func phase_for_health() -> int:
	var h := health / maxf(max_health, 0.001)
	var p := 1
	for at: float in Rules.AI_PHASE_AT:
		if h < at:
			p += 1
	return p


func _speed() -> float:
	return Rules.AI_PHASE_SPEED[phase - 1]


func muzzle() -> Vector2:
	return Vector2(pos.x, pos.z) + facing * Rules.AI_MUZZLE


func boss_step(sim: RoundSim) -> void:
	if is_defeated():
		return
	act_time += Rules.DT
	shrink_floor(sim)
	match act:
		Act.IDLE:
			if act_time >= rest - 0.0001:
				_next(sim)
		Act.INTERLUDE:
			_sprinkle(sim)
			if act_time >= Rules.AI_INTERLUDE_TIME - 0.0001:
				_start_pattern(sim)
				if act == Act.INTERLUDE:
					_set_act(Act.IDLE)  # nobody to shoot at: it waits
		Act.TELEGRAPH:
			_follow_targets(sim)
			if act_time >= telegraph - 0.0001:
				_set_act(Act.FIRE)
				fired = 0
				sim.events.append({"t": "ai_fire", "p": pattern, "x": pos.x, "z": pos.z})
				_fire(sim)
		Act.FIRE:
			_fire(sim)
		Act.OVERHEAT:
			if act_time >= overheat - 0.0001:
				_set_act(Act.REBOOT)
				sim.events.append({"t": "ai_reboot", "x": pos.x, "z": pos.z})
				say(sim, "reboot")
		Act.REBOOT:
			if act_time >= Rules.AI_REBOOT_TIME - 0.0001:
				rest = 0.0  # the Reboot was its rest
				_set_act(Act.IDLE)
				_next(sim)
	_step_shots(sim)
	_step_sweeps(sim)


func _set_act(a: int) -> void:
	act = a
	act_time = 0.0


func _defeat(sim: RoundSim, by: Fighter) -> void:
	_clear_shots(true)
	sweeps.clear()
	_set_act(Act.DEFEATED)
	super._defeat(sim, by)
	say(sim, "defeat", "", true)


func _check_phase(sim: RoundSim) -> void:
	var p := phase_for_health()
	if p > phase:
		phase = p
		interlude_due = phase
		if is_raging():
			lock_next = true  # Rage opens with the Lock-on, as soon as it can
			plain_since_big = Rules.AI_PLAIN_PER_BIG[phase - 1]
		sim.events.append({"t": "ai_phase", "phase": phase, "x": pos.x, "z": pos.z})
	if not low_said and health < max_health * Rules.AI_LOW_HEALTH:
		low_said = true
		say(sim, "low", "", true)


## What happened this tick that it has something to say about: Ring-outs
## (the team's last Stock among them) and the team's defeat.
func after_step(sim: RoundSim) -> void:
	if is_defeated():
		return
	for ev: Dictionary in sim.events:
		match String(ev["t"]):
			"ringout":
				var f: Fighter = sim.fighters.get(int(ev["id"]))
				var animal := f.animal if f != null else ""
				if int(ev.get("pool", -1)) == 0 and int(sim.stocks.get(int(ev["id"]), 0)) > 0:
					say(sim, "pool_out", animal, true)  # it just spent the last one
				elif ev.has("pool") and int(ev["pool"]) > 0 and _taunt_rng.randf() < Rules.AI_TAUNT_STOCK:
					say(sim, "stock", animal)
				else:
					say(sim, "ringout", animal)
			"boss_win":
				say(sim, "wiped", "", true)


# --- Taunts ---------------------------------------------------------------------

## Says a Taunt for `moment` (a key of Rules.AI_TAUNTS), about a fighter of
## `animal` if any (now and then that fighter's own line instead). Unless
## `force`, it keeps quiet within Rules.AI_TAUNT_GAP of its last one.
func say(sim: RoundSim, moment: String, animal := "", force := false) -> void:
	if not force and sim.fight_time - taunt_at < Rules.AI_TAUNT_GAP:
		return
	var m := moment
	if animal != "" and Rules.AI_TAUNTS_ANIMAL.has(animal) and moment in Rules.AI_TAUNT_PERSONAL \
			and _taunt_rng.randf() < Rules.AI_TAUNT_PERSONAL_CHANCE:
		m = animal
	var lines: Array = Rules.AI_TAUNTS.get(m, Rules.AI_TAUNTS_ANIMAL.get(m, []))
	if lines.is_empty():
		return
	var n := _taunt_rng.randi_range(0, lines.size() - 1)
	var last := int(_said.get(m, -1))
	if n == last and lines.size() > 1:
		n = (n + 1 + _taunt_rng.randi_range(0, lines.size() - 2)) % lines.size()
	_said[m] = n
	taunt = [m, n, animal, int(taunt[3]) + 1]
	taunt_at = sim.fight_time
	sim.events.append({"t": "ai_taunt", "m": m, "n": n, "a": animal, "pool": maxi(sim.team_stocks, 0),
		"x": pos.x, "z": pos.z})


## Its next move once it has rested: a phase's INTERLUDE if one is due, else
## its next Pattern.
func _next(sim: RoundSim) -> void:
	if interlude_due > 0:
		_set_act(Act.INTERLUDE)
		sprinkled = 0
		spin = _rng.randf() * TAU
		say(sim, "phase%d" % interlude_due, "", true)
		sim.events.append({"t": "ai_interlude", "phase": interlude_due, "w": Rules.AI_INTERLUDE_TIME,
			"x": pos.x, "z": pos.z})
		interlude_due = 0
		return
	_start_pattern(sim)


## During an INTERLUDE, after its own short Telegraph (AI_INTERLUDE_WARN): a
## light sprinkle of glyphs every AI_INTERLUDE_EVERY, turning as it goes.
func _sprinkle(_sim: RoundSim) -> void:
	var t := act_time + 0.0001 - Rules.AI_INTERLUDE_WARN
	var arc := deg_to_rad(Rules.AI_SPIRAL_ARC_DEG) * 0.5
	while t >= float(sprinkled) * Rules.AI_INTERLUDE_EVERY:
		var turn := spin + deg_to_rad(Rules.AI_INTERLUDE_TURN_DEG) * float(sprinkled)
		for k in Rules.AI_INTERLUDE_SHOTS:
			var a := wrapf(turn + TAU * float(k) / float(Rules.AI_INTERLUDE_SHOTS), -PI, PI)
			var dir := facing.rotated(a * arc / PI)
			_spawn(Shot.GLYPH, muzzle(), dir * Rules.AI_GLYPH_SPEED * Rules.AI_INTERLUDE_SPEED, NO_TARGET)
		sprinkled += 1


# --- Patterns -------------------------------------------------------------------

## The fighters it can aim at, in RoundSim's order.
func _in_play(sim: RoundSim) -> Array[int]:
	var ids: Array[int] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and not f.is_hidden():
			ids.append(id)
	return ids


func _choose() -> int:
	if lock_next:
		return Pattern.LOCK  # its Rage opens with it
	if last_pattern == Pattern.NONE:
		return Pattern.FAN  # a gentle first one
	if plain_since_big >= Rules.AI_PLAIN_PER_BIG[phase - 1]:
		return Pattern.WALL if phase >= 2 and bigs % 2 == 1 else Pattern.LOCK
	var pool: Array[int] = [Pattern.FAN, Pattern.SPIRAL, Pattern.VOLLEY, Pattern.SCAN]
	if phase >= 3:
		pool.append(Pattern.LOAD)
	pool.erase(last_pattern)
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _start_pattern(sim: RoundSim) -> void:
	if not _in_play(sim).is_empty():
		begin_pattern(sim, _choose())  # else nobody to shoot at: it waits


## Starts Pattern p's Telegraph (the loop picks p; tests may too).
func begin_pattern(sim: RoundSim, p: int) -> void:
	var ids := _in_play(sim)
	if ids.is_empty():
		return
	pattern = p
	pattern_no += 1
	telegraph = _telegraph_base(pattern) * Rules.AI_PHASE_TELEGRAPH[phase - 1]
	fired = 0
	targets.clear()
	aims.clear()
	match pattern:
		Pattern.FAN:
			_aim_at([ids[_rng.randi_range(0, ids.size() - 1)]], sim)
		Pattern.SPIRAL:
			spin = _rng.randf() * TAU
		Pattern.VOLLEY:
			var pick := ids.duplicate()
			var chosen: Array[int] = []
			for k in mini(Rules.AI_VOLLEY_TARGETS[phase - 1], pick.size()):
				chosen.append(pick.pop_at(_rng.randi_range(0, pick.size() - 1)))
			_aim_at(chosen, sim)
		Pattern.SCAN:
			_add_scan(sim, telegraph)
			if phase >= 2:
				_add_side_scan(sim, telegraph + Rules.AI_SCAN_SECOND_DELAY)
		Pattern.WALL:
			_add_wall(sim, telegraph)
		Pattern.LOAD:
			_add_load(sim, telegraph)
		Pattern.LOCK:
			_aim_at(ids, sim)
			lock_sent = 0
			lock_back = 0
			lock_each = Rules.AI_LOCK_SHOTS[phase - 1]
			lock_beat = Rules.AI_LOCK_BEAT[phase - 1]
			lock_damage = Rules.AI_LOCK_RETURN_DAMAGE[phase - 1]
			lock_next = false
	# Later phases: a fan or spiral brings a scan line along, now and then.
	if (pattern == Pattern.FAN or pattern == Pattern.SPIRAL) and _rng.randf() < Rules.AI_PHASE_COMBO[phase - 1]:
		_add_scan(sim, telegraph)
	_set_act(Act.TELEGRAPH)
	sim.events.append({"t": "ai_telegraph", "p": pattern, "w": telegraph, "to": targets.duplicate(),
		"n": lock_each if pattern == Pattern.LOCK else 0, "x": pos.x, "z": pos.z})


func _telegraph_base(p: int) -> float:
	match p:
		Pattern.FAN:
			return Rules.AI_FAN_TELEGRAPH
		Pattern.SPIRAL:
			return Rules.AI_SPIRAL_TELEGRAPH
		Pattern.VOLLEY:
			return Rules.AI_VOLLEY_TELEGRAPH
		Pattern.SCAN:
			return Rules.AI_SCAN_TELEGRAPH
		Pattern.WALL:
			return Rules.AI_WALL_TELEGRAPH
		Pattern.LOAD:
			return Rules.AI_LOAD_TELEGRAPH
		Pattern.LOCK:
			return Rules.AI_LOCK_TELEGRAPH
	return 1.0


func _aim_at(ids: Array[int], sim: RoundSim) -> void:
	for id: int in ids:
		targets.append(id)
		aims.append(_dir_to(sim.fighters[id] as Fighter))


func _dir_to(f: Fighter) -> Vector2:
	var d := Vector2(f.pos.x, f.pos.z) - muzzle()
	return d.normalized() if d.length() > 0.05 else facing


## While it winds up, the fan's and the volley's aims follow their fighters,
## until the last AI_VOLLEY_LOCK seconds.
func _follow_targets(sim: RoundSim) -> void:
	if pattern != Pattern.FAN and pattern != Pattern.VOLLEY:
		return
	if act_time >= telegraph - Rules.AI_VOLLEY_LOCK:
		return
	for i in targets.size():
		var f: Fighter = sim.fighters.get(targets[i])
		if f != null and f.is_in() and not f.is_hidden():
			aims[i] = _dir_to(f)


func _fire(sim: RoundSim) -> void:
	var t := act_time + 0.0001
	var done := false
	match pattern:
		Pattern.FAN:
			var waves: int = Rules.AI_FAN_WAVES[phase - 1]
			while fired < waves and t >= float(fired) * Rules.AI_FAN_EVERY:
				_fan_wave(fired)
				fired += 1
			done = fired >= waves
		Pattern.SPIRAL:
			var bursts := int(ceilf(Rules.AI_SPIRAL_TIME / Rules.AI_SPIRAL_EVERY - 0.001))
			while fired < bursts and t >= float(fired) * Rules.AI_SPIRAL_EVERY:
				_spiral_burst(fired)
				fired += 1
			done = fired >= bursts
		Pattern.VOLLEY:
			while fired < Rules.AI_VOLLEY_SHOTS and t >= float(fired) * Rules.AI_VOLLEY_EVERY:
				for i in aims.size():
					_spawn(Shot.COMMAND, muzzle(), aims[i] * Rules.AI_COMMAND_SPEED * _speed(), targets[i])
				fired += 1
			done = fired >= Rules.AI_VOLLEY_SHOTS
		Pattern.LOCK:
			# On a beat: each fighter in turn, one shot each every lock_beat.
			var n := targets.size()
			var total := n * lock_each
			var gap := lock_beat / float(maxi(n, 1))
			while fired < total and t >= float(fired) * gap:
				var f: Fighter = sim.fighters.get(targets[fired % n])
				if f != null and f.is_in():
					_spawn(Shot.LOCK, muzzle(), _dir_to(f) * Rules.AI_LOCK_SPEED * _speed(), f.id)
					lock_sent += 1
				fired += 1
			done = fired >= total and not _has_shot(Shot.LOCK)
		Pattern.WALL:
			done = not _has_sweep(pattern_no)
		Pattern.SCAN, Pattern.LOAD:
			# Nearly across: the next Telegraph may start while it finishes.
			done = _sweep_left(pattern_no) <= Rules.AI_SWEEP_OVERLAP
		_:
			done = true
	if done:
		_end_pattern(sim)


func _end_pattern(sim: RoundSim) -> void:
	last_pattern = pattern
	if is_big(pattern):
		bigs += 1
		plain_since_big = 0
		_overheat(sim)
		return
	plain_since_big += 1
	rest = Rules.AI_PHASE_REST[phase - 1]
	_set_act(Act.IDLE)


func _overheat(sim: RoundSim) -> void:
	var perfect := pattern == Pattern.LOCK and lock_sent > 0 and lock_back >= lock_sent
	overheat = Rules.AI_OVERHEAT_TIME + (Rules.AI_OVERHEAT_BONUS if perfect else 0.0)
	_clear_shots(false)
	sweeps.clear()
	_set_act(Act.OVERHEAT)
	sim.events.append({"t": "ai_overheat", "perfect": perfect, "w": overheat, "x": pos.x, "z": pos.z})
	say(sim, "overheat", "", true)


## A fan wave: AI_FAN_SHOTS glyphs across AI_FAN_SPREAD_DEG round its aim,
## every other wave shifted by half a gap.
func _fan_wave(wave: int) -> void:
	var aim := aims[0] if not aims.is_empty() else facing
	var n := Rules.AI_FAN_SHOTS
	var step := deg_to_rad(Rules.AI_FAN_SPREAD_DEG) / float(n - 1)
	var shift := step * 0.5 if wave % 2 == 1 else 0.0
	for k in n:
		var a := -deg_to_rad(Rules.AI_FAN_SPREAD_DEG) * 0.5 + step * float(k) + shift
		if wave % 2 == 1 and k == n - 1:
			break  # the shifted wave has one shot fewer, so it stays as wide
		_spawn(Shot.GLYPH, muzzle(), aim.rotated(a) * Rules.AI_GLYPH_SPEED * _speed(), NO_TARGET)


func _spiral_burst(burst: int) -> void:
	var arms: int = Rules.AI_SPIRAL_ARMS[phase - 1]
	var turn := spin + deg_to_rad(Rules.AI_SPIRAL_TURN_DEG) * Rules.AI_SPIRAL_EVERY * float(burst)
	var half_arc := deg_to_rad(Rules.AI_SPIRAL_ARC_DEG) * 0.5
	for k in arms:
		var dir := Vector2.from_angle(turn + TAU * float(k) / float(arms))
		if absf(facing.angle_to(dir)) > half_arc:
			continue  # that arm points out of the arena, behind it
		_spawn(Shot.GLYPH, muzzle(), dir * Rules.AI_GLYPH_SPEED * _speed(), NO_TARGET)


# --- Sweeps ---------------------------------------------------------------------

## A scan line rolling from its screen to the far edge, with one gap.
func _add_scan(sim: RoundSim, warn: float) -> void:
	var n := facing
	var reach := sim.arena_radius - Rules.AI_GAP_INSET
	var gaps := PackedFloat32Array([_rng.randf_range(-reach, reach), Rules.AI_SCAN_GAP * 0.5])
	_add_line(n, n.dot(Vector2(pos.x, pos.z)) + Rules.AI_BODY_RADIUS, sim.arena_radius + 1.0, Rules.AI_SCAN_SPEED,
		Rules.AI_SCAN_HALF, gaps, warn, Rules.AI_SCAN_DRAIN, Rules.AI_SCAN_KNOCK, Pattern.SCAN)


## A scan line rolling across from one side to the other.
func _add_side_scan(sim: RoundSim, warn: float) -> void:
	var n := Vector2(facing.y, -facing.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var reach := sim.arena_radius - Rules.AI_GAP_INSET
	var gaps := PackedFloat32Array([_rng.randf_range(-reach, reach), Rules.AI_SCAN_GAP * 0.5])
	_add_line(n, -sim.arena_radius - 1.0, sim.arena_radius + 1.0, Rules.AI_SCAN_SPEED, Rules.AI_SCAN_HALF, gaps, warn,
		Rules.AI_SCAN_DRAIN, Rules.AI_SCAN_KNOCK, Pattern.SCAN)


## The wall of output: a thick band with AI_WALL_LANES safe lanes.
func _add_wall(sim: RoundSim, warn: float) -> void:
	var n := facing
	var reach := sim.arena_radius - Rules.AI_GAP_INSET - Rules.AI_WALL_LANE * 0.5
	var centres: Array[float] = []
	for k in Rules.AI_WALL_LANES:
		var c := _rng.randf_range(-reach, reach)
		for tries in 8:
			var clear := true
			for o: float in centres:
				if absf(o - c) < Rules.AI_WALL_LANE_APART:
					clear = false
			if clear:
				break
			c = _rng.randf_range(-reach, reach)
		centres.append(c)
	var gaps := PackedFloat32Array()
	for c: float in centres:
		gaps.append_array(PackedFloat32Array([c, Rules.AI_WALL_LANE * 0.5]))
	_add_line(n, n.dot(Vector2(pos.x, pos.z)) + Rules.AI_BODY_RADIUS - Rules.AI_WALL_HALF, sim.arena_radius + 1.0,
		Rules.AI_WALL_SPEED, Rules.AI_WALL_HALF, gaps, warn, Rules.AI_WALL_DRAIN, Rules.AI_WALL_KNOCK, Pattern.WALL)


func _add_line(n: Vector2, from: float, to: float, speed: float, half: float, gaps: PackedFloat32Array, warn: float,
		drain: float, knock: float, p: int) -> void:
	if not _room_for_sweep(p):
		return
	sweeps.append({"k": Sweep.LINE, "p": p, "no": pattern_no, "warn": warn, "half": half, "gaps": gaps,
		"drain": drain, "knock": knock, "struck": {}, "n": n, "at": from, "to": to, "speed": speed * _speed()})


## The loading bar: a beam from the AI turning through AI_LOAD_ARC_DEG in
## front of it, with a safe band at some distance from it.
func _add_load(sim: RoundSim, warn: float) -> void:
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	if not _room_for_sweep(Pattern.LOAD):
		return
	var half_arc := deg_to_rad(Rules.AI_LOAD_ARC_DEG) * 0.5
	var start := facing.angle() - half_arc * side
	# The band stays on the (shrinking) floor all along the beam's turn: at
	# its ends the beam points sideways, where the floor is nearest the AI.
	var beside := sqrt(maxf(0.0, sim.arena_radius * sim.arena_radius - Vector2(pos.x, pos.z).length_squared()))
	var far := clampf(beside - Rules.AI_LOAD_GAP * 0.5, Rules.AI_LOAD_GAP_MIN, Rules.AI_LOAD_GAP_FAR)
	var near := minf(Rules.AI_LOAD_GAP_NEAR, far)
	var gaps := PackedFloat32Array([_rng.randf_range(near, far), Rules.AI_LOAD_GAP * 0.5])
	sweeps.append({"k": Sweep.ARC, "p": Pattern.LOAD, "no": pattern_no, "warn": warn, "half": Rules.AI_LOAD_HALF,
		"gaps": gaps, "drain": Rules.AI_LOAD_DRAIN, "knock": Rules.AI_LOAD_KNOCK, "struck": {},
		"ang": start, "to": start + half_arc * 2.0 * side, "turn": deg_to_rad(Rules.AI_LOAD_TURN_DEG) * side * _speed()})


## Whether another sweep may go out (at most Rules.AI_SWEEP_MAX): for a big
## Pattern there always is, the oldest (nearly across) making way.
func _room_for_sweep(p: int) -> bool:
	if sweeps.size() < Rules.AI_SWEEP_MAX:
		return true
	if not is_big(p):
		return false
	sweeps.remove_at(0)
	return true


## Seconds until every sweep of Pattern number `no` is gone (its warning
## too); 0 if none is left.
func _sweep_left(no: int) -> float:
	var most := 0.0
	for s: Dictionary in sweeps:
		if int(s["no"]) != no:
			continue
		var left := 0.0
		if int(s["k"]) == Sweep.LINE:
			left = (float(s["to"]) - float(s["at"])) / maxf(float(s["speed"]), 0.01)
		else:
			left = absf(float(s["to"]) - float(s["ang"])) / maxf(absf(float(s["turn"])), 0.01)
		most = maxf(most, float(s["warn"]) + left)
	return most


func _has_sweep(no: int) -> bool:
	for s: Dictionary in sweeps:
		if int(s["no"]) == no:
			return true
	return false


func _step_sweeps(sim: RoundSim) -> void:
	for i in range(sweeps.size() - 1, -1, -1):
		var s: Dictionary = sweeps[i]
		if float(s["warn"]) > 0.0:
			s["warn"] = float(s["warn"]) - Rules.DT
			if float(s["warn"]) <= 0.0001:
				s["warn"] = 0.0
				sim.events.append({"t": "ai_sweep", "p": int(s["p"]), "x": pos.x, "z": pos.z})
			continue
		var prev := 0.0
		if int(s["k"]) == Sweep.LINE:
			s["at"] = float(s["at"]) + float(s["speed"]) * Rules.DT
			if float(s["at"]) > float(s["to"]):
				sweeps.remove_at(i)
				continue
		else:
			prev = float(s["ang"])
			s["ang"] = prev + float(s["turn"]) * Rules.DT
			if (float(s["ang"]) - float(s["to"])) * signf(float(s["turn"])) > 0.0:
				sweeps.remove_at(i)
				continue
		var struck: Dictionary = s["struck"]
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if struck.has(id) or not _touchable(f):
				continue
			var push := _sweep_touch(s, f, prev)
			if push == Vector2.ZERO:
				continue
			struck[id] = true
			var moved := hit_fighter(sim, f, push, float(s["knock"]), float(s["drain"]), Rules.AI_SWEEP_LIFT)
			sim.events.append({"t": "ai_sweep_hit", "id": id, "p": int(s["p"]), "x": f.pos.x, "z": f.pos.z,
				"moved": moved, "smash": f.smashed})


## Whether sweep s touches fighter f now: the way it pushes f (a unit vector),
## or ZERO if it does not (clear of it, or in a gap). prev: an ARC's angle
## last tick, so a quick beam cannot skip over anyone.
func _sweep_touch(s: Dictionary, f: Fighter, prev: float) -> Vector2:
	var p := Vector2(f.pos.x, f.pos.z)
	var r := f.stat("radius")
	var half := float(s["half"])
	var along := 0.0
	var push := Vector2.ZERO
	if int(s["k"]) == Sweep.LINE:
		var n: Vector2 = s["n"]
		if absf(p.dot(n) - float(s["at"])) > half + r:
			return Vector2.ZERO
		along = p.dot(Vector2(-n.y, n.x))
		push = n
	else:
		var v := p - Vector2(pos.x, pos.z)
		along = v.length()
		if along < 0.01:
			return Vector2.ZERO
		var ang := float(s["ang"])
		var beam := Vector2.from_angle(ang)
		var crossed := _between(v.angle(), prev, ang)
		if beam.dot(v) <= 0.0 or (absf(beam.cross(v)) > half + r and not crossed):
			return Vector2.ZERO
		push = Vector2(-beam.y, beam.x) * signf(float(s["turn"]))
	var gaps: PackedFloat32Array = s["gaps"]
	for g in range(0, gaps.size() - 1, 2):
		if absf(along - gaps[g]) <= gaps[g + 1] - r * 0.25:
			return Vector2.ZERO  # in the gap: it passes by
	return push


## Whether angle a lies between angles from and to (either way round, the
## short way).
static func _between(a: float, from: float, to: float) -> bool:
	var span := angle_difference(from, to)
	var into := angle_difference(from, a)
	return signf(into) == signf(span) and absf(into) <= absf(span)


# --- Shots ----------------------------------------------------------------------

## Puts a shot in the first free slot (none free: it is not fired).
func _spawn(kind: int, at: Vector2, vel: Vector2, who: int) -> void:
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] != Shot.FREE:
			continue
		shot_kind[i] = kind
		shot_pos[i] = at
		shot_vel[i] = vel
		shot_age[i] = 0.0
		shot_who[i] = who
		shot_serial[i] = _serial
		_serial += 1
		return


func _has_shot(kind: int) -> bool:
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] == kind:
			return true
	return false


## How many shots are in flight (returning ones too).
func shot_count() -> int:
	var n := 0
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] != Shot.FREE:
			n += 1
	return n


## Frees every shot (with returning: those flying back too).
func _clear_shots(returning: bool) -> void:
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] != Shot.FREE and (returning or shot_kind[i] < RETURNING):
			shot_kind[i] = Shot.FREE


static func shot_radius(kind: int) -> float:
	match kind & 7:
		Shot.COMMAND:
			return Rules.AI_COMMAND_RADIUS
		Shot.LOCK:
			return Rules.AI_LOCK_RADIUS
	return Rules.AI_GLYPH_RADIUS


## Whether fighter f can be touched by a shot or sweep now.
static func _touchable(f: Fighter) -> bool:
	return f.is_in() and f.pos.y <= Rules.AI_SHOT_HEIGHT and f.state != Fighter.State.LEDGE \
		and f.state != Fighter.State.DODGE and not f.is_untouchable()


func _step_shots(sim: RoundSim) -> void:
	var centre := Vector2(pos.x, pos.z)
	for i in Rules.AI_SHOT_MAX:
		var kind := shot_kind[i]
		if kind == Shot.FREE:
			continue
		shot_age[i] += Rules.DT
		var at := shot_pos[i]
		if kind >= RETURNING:
			_step_return(sim, i, centre)
			continue
		if kind == Shot.LOCK:
			_home(sim, i)
		var to := at + shot_vel[i] * Rules.DT
		shot_pos[i] = to
		if to.length() > sim.arena_radius + Rules.AI_SHOT_MARGIN or shot_age[i] > Rules.AI_SHOT_LIFE:
			shot_kind[i] = Shot.FREE
			continue
		var r := shot_radius(kind)
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			if kind == Shot.LOCK and (id != shot_who[i] or f.state == Fighter.State.KNOCKBACK):
				continue  # for its own fighter only, and it passes one still flying from a hit
			if not _touchable(f):
				continue
			var p := Vector2(f.pos.x, f.pos.z)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, at, to)) > r + f.stat("radius"):
				continue
			if f.is_parrying() or f.is_dancing():
				_send_back(sim, i, f)
			else:
				_shot_hit(sim, i, f)
			break


## A Lock-on shot steers at its fighter until it is close.
func _home(sim: RoundSim, i: int) -> void:
	var f: Fighter = sim.fighters.get(shot_who[i])
	if f == null or not f.is_in() or f.is_hidden():
		return
	var d := Vector2(f.pos.x, f.pos.z) - shot_pos[i]
	if d.length() < Rules.AI_LOCK_COMMIT:
		return
	var v := shot_vel[i]
	var turn := clampf(v.angle_to(d), -Rules.AI_LOCK_TURN * Rules.DT, Rules.AI_LOCK_TURN * Rules.DT)
	shot_vel[i] = v.rotated(turn)


func _send_back(sim: RoundSim, i: int, f: Fighter) -> void:
	if f.is_parrying():
		f.parry_succeeded()
	var lock := shot_kind[i] == Shot.LOCK
	if lock:
		lock_back += 1
	shot_kind[i] = shot_kind[i] + RETURNING
	shot_who[i] = f.id
	shot_vel[i] = (Vector2(pos.x, pos.z) - shot_pos[i]).normalized() * Rules.AI_RETURN_SPEED
	sim.events.append({"t": "ai_parry", "by": f.id, "lock": lock, "x": shot_pos[i].x, "z": shot_pos[i].y})
	if lock:
		say(sim, "parry_lock", f.animal)


func _shot_hit(sim: RoundSim, i: int, f: Fighter) -> void:
	var kind := shot_kind[i]
	var dir := shot_vel[i].normalized()
	var knock := Rules.AI_GLYPH_KNOCK
	var drain := Rules.AI_GLYPH_DRAIN
	var lift := Rules.AI_GLYPH_LIFT
	if kind == Shot.COMMAND:
		knock = Rules.AI_COMMAND_KNOCK
		drain = Rules.AI_COMMAND_DRAIN
		lift = Rules.AI_COMMAND_LIFT
	elif kind == Shot.LOCK:
		knock = Rules.AI_LOCK_KNOCK
		drain = Rules.AI_LOCK_DRAIN
		lift = Rules.AI_LOCK_LIFT
	var moved := hit_fighter(sim, f, dir, knock, drain, lift)
	shot_kind[i] = Shot.FREE
	sim.events.append({"t": "ai_shot_hit", "id": f.id, "k": kind, "x": f.pos.x, "z": f.pos.z, "dx": dir.x,
		"dz": dir.y, "moved": moved, "smash": f.smashed})
	if kind == Shot.LOCK:
		say(sim, "lock_hit", f.animal)


## A shot sent back flies straight into the AI and always hurts it.
func _step_return(sim: RoundSim, i: int, centre: Vector2) -> void:
	var at := shot_pos[i]
	var d := centre - at
	var travel := Rules.AI_RETURN_SPEED * Rules.DT
	if d.length() <= Rules.AI_HIT_RADIUS + travel:
		var lock := shot_kind[i] - RETURNING == Shot.LOCK
		var by := shot_who[i]
		shot_kind[i] = Shot.FREE
		_hurt(sim, by, lock_damage if lock else Rules.AI_RETURN_DAMAGE, lock)
		return
	shot_vel[i] = d.normalized() * Rules.AI_RETURN_SPEED
	shot_pos[i] = at + shot_vel[i] * Rules.DT


## Damage from its own shot coming back: in full, whatever its guard.
func _hurt(sim: RoundSim, by: int, amount: float, lock: bool) -> void:
	if is_defeated():
		return
	health = maxf(0.0, health - amount)
	sim.events.append({"t": "boss_hit", "by": by, "dmg": amount, "stun": is_stunned(), "sig": false, "shock": false,
		"back": true, "lock": lock, "x": pos.x, "z": pos.z, "hp": health})
	if health <= 0.0:
		_defeat(sim, sim.fighters.get(by) as Fighter)
	else:
		_check_phase(sim)


# --- Its body -------------------------------------------------------------------

## Fighters walking into it are pushed out round its body.
func push_out(sim: RoundSim) -> void:
	if is_defeated():
		return
	var c := Vector2(pos.x, pos.z)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.AI_SHOT_HEIGHT or f.state == Fighter.State.LEDGE:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var d := p - c
		var min_dist := Rules.AI_BODY_RADIUS + f.stat("radius")
		var dist := d.length()
		if dist >= min_dist:
			continue
		var n := d / dist if dist > 0.0001 else facing
		var to := c + n * min_dist
		f.pos.x = to.x
		f.pos.z = to.y


# --- Snapshot ---------------------------------------------------------------

## Boss.to_snapshot() plus [9 pattern, 10 phase, 11 telegraph length,
## 12 targets, 13 aims (flat x, z, ...), 14 shots (flat serial, kind, x, z,
## vx, vz, who, ... for each in flight), 15 sweeps (each a Dictionary as in
## `sweeps`, without "struck"), 16 Overheat length, 17 Lock-on shots sent,
## 18 sent back, 19 its latest Taunt (`taunt`), 20 this Lock-on's shots at
## each fighter (`lock_each`), 21 shots fired of this Pattern (`fired`)].
func to_snapshot() -> Array:
	var aim_flat := PackedFloat32Array()
	for a: Vector2 in aims:
		aim_flat.append_array(PackedFloat32Array([a.x, a.y]))
	var shots := PackedFloat32Array()
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] == Shot.FREE:
			continue
		shots.append_array(PackedFloat32Array([shot_serial[i], shot_kind[i], shot_pos[i].x, shot_pos[i].y,
			shot_vel[i].x, shot_vel[i].y, shot_who[i]]))
	var sw: Array = []
	for s: Dictionary in sweeps:
		var c := s.duplicate()
		c.erase("struck")
		sw.append(c)
	return [kind, pos.x, pos.z, facing.x, facing.y, act, act_time, health, max_health,
		pattern, phase, telegraph, targets.duplicate(), aim_flat, shots, sw, overheat, lock_sent, lock_back,
		taunt.duplicate(), lock_each, fired]
