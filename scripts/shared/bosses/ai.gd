class_name AiBoss
extends Boss
## LAO-9000, the Giant AI: Boss Rush's second Boss (Rules.AI_*), fought in the
## Jade Server Shrine (ADR 0014, its shots ADR 0015, its wall, Parts, plugs and
## arena ADR 0016). A towering curved wall of monitors across the back of its
## arena (its screen wall: Rules.AI_SCREENS_*), its face spread across the
## middle screens; it never walks. It opens with a speech (intro_time: the
## countdown waits for it) and then fires Patterns of terminal glyphs and
## commands from its screens. Its loop:
##
## - IDLE: it rests a moment, then picks its next Pattern (its seeded RNG):
##   AI_PLAIN_PER_BIG plain ones, then a big one (its Lock-on first, then a
##   wall of output and the Lock-on in turn from phase 2).
## - TELEGRAPH: the Pattern is shown before anything is fired: the command on
##   its screens, the fan's or the volley's aim (following its target until
##   just before it fires), the lock rings, every sweep's line, gap and safe
##   lanes (a sweep waits out its `warn` before it is live), where its ads will
##   pop up, each fighter's Ctrl+Z ghost.
## - FIRE: shots leave its screens (each Pattern from its own: the mouth, the
##   eyes or a side screen); sweeps roll across the arena. Shots and sweeps
##   knock fighters back a little and drain Balance; a Dodge (or anything
##   untouchable) passes through them; a Parry (or a Lotus Dance) sends a shot
##   back into its face, which always hurts it, and a charged Swing or a
##   projectile bats a plain glyph back for less.
## - After a big Pattern: OVERHEAT (its shots and sweeps vanish; strikes do
##   full damage), then REBOOT, then straight on to its next Telegraph.
##   Otherwise only Rules.AI_GUARD_MULT of a strike gets through.
## - POWER_OUT: enough of its plugs pulled at once cut its power, like an
##   Overheat but separate from it; then it Reboots.
## - Its Parts (side screens, cooling fans, antenna) take strikes in full and
##   break, each changing how it fights.
## - The rests are short: a Pattern of shots ends as its last one leaves the
##   screen and one of sweeps once they are nearly across, so the next
##   Telegraph shows while the last Pattern is still flying.
## - Four phases as its health drops (Rules.AI_PHASE_AT), the last its Rage:
##   quicker shots, shorter Telegraphs, more of everything, a second scan
##   line, its pop-up ads (phase 2), the loading bar and Ctrl+Z (phase 3 on),
##   plain Patterns that bring a scan line along, and its floor's rim deleted
##   step by step (Rules.AI_FLOOR, Boss.shrink_floor). Each new phase opens
##   with an INTERLUDE: it types a Taunt while a light sprinkle of glyphs keeps
##   everyone moving, and its arena changes (ServerShrine: tiles deleted,
##   firewalls). Rage opens with its Lock-on.
## - Its Lock-on fires on a beat: more shots at each fighter every phase
##   (Rules.AI_LOCK_SHOTS), each to be Parried.
## - Any of its hits on a fighter at zero Balance is a Smash (Boss.hit_fighter).
## - Desperation below Rules.AI_DESPERATION_AT, after its Rage: a countdown of Patterns two at
##   a time; it restores from backup if the team does not finish it in time.
## - Taunts (Rules.AI_TAUNTS): each is an "ai_taunt" event naming its line
##   (moment "m", line "n", fighter's animal "a"), picked by its own seeded
##   RNG so every peer shows the same; the client types it out.
## - DEFEATED once its health is gone: its shutdown plays out
##   (Rules.AI_SHUTDOWN_TIME) before the Round is won (is_finished).
##
## Determinism (ADR 0011): every choice comes from its own seeded RNG, it
## reads fighters only in RoundSim's order, and its shots, ads, plugs, Parts
## and the fighters' recent spots live in plain packed arrays (ADR 0015) that
## SimState saves with the rest.

enum Act { IDLE, TELEGRAPH, FIRE, OVERHEAT, REBOOT, DEFEATED, INTERLUDE, POWER_OUT }
enum Pattern { NONE, FAN, SPIRAL, VOLLEY, SCAN, WALL, LOAD, LOCK, ADS, UNDO }
## A shot's kind in its pool slot (FREE: an empty slot). BATTED is only ever
## flying back (a glyph a Swing or projectile knocked back).
enum Shot { FREE, GLYPH, COMMAND, LOCK, BATTED }
## Added to a shot's kind once a Parry (or a bat) sends it back into the AI.
const RETURNING := 8
## A sweep's shape: a straight line rolling across the arena, or a beam
## turning round the AI.
enum Sweep { LINE, ARC }
## Mixed into the Match's seed for its Taunts' own RNG.
const TAUNT_SALT := 0x7a17
## Its screen wall reaches this far past its face, behind it: past the rim.
const WALL_DEPTH := 12.0
## A shot is only freed for running into its wall once it is this old (s), so
## a shot leaving a screen at the curve's end is not lost at once.
const WALL_GRACE := 0.2
## An ad's [X] must be at least this far (m) clear of its wall, to be struck.
const AD_X_CLEAR := 1.0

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
## fighters), the aim at each (unit vectors from its muzzle) and the screen
## column each is fired from.
var targets: Array[int] = []
var aims: Array[Vector2] = []
var muzzles := PackedInt32Array()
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

## Where on it the strike under way lands (aim_from): the Part there
## (an index of Rules.AI_PARTS), or -1 for none.
var aimed_part: int = -1
## Each Part's health and full health, in Rules.AI_PARTS order.
var part_health := PackedFloat32Array()
var part_max := PackedFloat32Array()
## Its plugs (Rules.AI_PLUGS): seconds until each pulled one goes back in (0:
## plugged in), how far along a pull is (seconds of channelling), and who is
## pulling it (NO_TARGET: nobody).
var plug_out := PackedFloat32Array()
var plug_pull := PackedFloat32Array()
var plug_by := PackedInt32Array()
## RoundSim.fight_time of each plug pulled lately (within AI_UNPLUG_WINDOW).
var pulls := PackedFloat32Array()
var power_outs: int = 0
var plugs_locked: float = 0.0  ## seconds until its plugs can be pulled again, after a power out
## Its pop-up ads, a fixed pool of Rules.AI_AD_MAX slots: seconds left (0:
## free), where each floats (its middle), a number per ad and its picture.
var ad_left := PackedFloat32Array()
var ad_pos := PackedVector2Array()
var ad_serial := PackedInt32Array()
var ad_art := PackedInt32Array()
var _ad_serials: int = 0
## Where the ads of the Pattern under way will pop up (its Telegraph).
var ad_plan := PackedVector2Array()
## Ctrl+Z: every fighter's spot over the last Rules.AI_UNDO_BACK, a tick
## each: hist_ids[f]'s spots are hist_pos[f * span .. f * span + span - 1],
## a ring written at hist_at.
var hist_ids := PackedInt32Array()
var hist_pos := PackedVector3Array()
var hist_at: int = 0
var hist_count: int = 0
## Desperation: seconds of its countdown left (0: not panicking), how many
## times it has panicked and restored from backup.
var desperate_left: float = 0.0
var panics: int = 0
var restores: int = 0


func begin(fighters: int) -> void:
	max_health = Rules.AI_HEALTH + Rules.AI_HEALTH_PER_FIGHTER * fighters
	health = max_health
	var c := face_floor()
	pos = Vector3(c.x, 0.0, c.y)
	facing = Vector2(0.0, 1.0)
	shot_kind.resize(Rules.AI_SHOT_MAX)
	shot_pos.resize(Rules.AI_SHOT_MAX)
	shot_vel.resize(Rules.AI_SHOT_MAX)
	shot_age.resize(Rules.AI_SHOT_MAX)
	shot_who.resize(Rules.AI_SHOT_MAX)
	shot_serial.resize(Rules.AI_SHOT_MAX)
	for part: String in Rules.AI_PARTS:
		var h := float(Rules.AI_PART_HEALTH[part]) * (1.0 + Rules.AI_PART_HEALTH_PER_FIGHTER * float(maxi(fighters - 1, 0)))
		part_health.append(h)
		part_max.append(h)
	plug_out.resize(Rules.AI_PLUGS.size())
	plug_pull.resize(Rules.AI_PLUGS.size())
	plug_by.resize(Rules.AI_PLUGS.size())
	plug_by.fill(NO_TARGET)
	ad_left.resize(Rules.AI_AD_MAX)
	ad_pos.resize(Rules.AI_AD_MAX)
	ad_serial.resize(Rules.AI_AD_MAX)
	ad_art.resize(Rules.AI_AD_MAX)


func seed_with(value: int) -> void:
	super.seed_with(value)
	_taunt_rng.seed = value ^ TAUNT_SALT


func intro_time() -> float:
	return Rules.ai_speech_time()


func hit_radius() -> float:
	return Rules.AI_STRIKE_RADIUS


## Its guard is down: Overheated or its power out.
func is_stunned() -> bool:
	return act == Act.OVERHEAT or act == Act.POWER_OUT


func damage_mult() -> float:
	if is_stunned():
		return Rules.AI_OVERHEAT_DAMAGE_MULT
	return Rules.AI_DESPERATION_GUARD if is_desperate() else Rules.AI_GUARD_MULT


func is_desperate() -> bool:
	return desperate_left > 0.0


## Defeated and its shutdown played out: the Round may end.
func is_finished() -> bool:
	return is_defeated() and act_time >= Rules.AI_SHUTDOWN_TIME - 0.0001


func take_damage(sim: RoundSim, by: Fighter, amount: float) -> float:
	if is_defeated():
		return -1.0
	if aimed_part >= 0 and part_health[aimed_part] > 0.0 and amount > 0.0:
		_hurt_part(sim, aimed_part, amount, by)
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
	return Rules.AI_PHASE_SPEED[phase - 1] * (Rules.AI_DESPERATION_SPEED if is_desperate() else 1.0)


# --- Its screen wall ---------------------------------------------------------------

## The point of its wall at angle u (radians from straight back, + toward +x)
## and distance r from the arena's centre.
static func wall_point(u: float, r: float) -> Vector2:
	return Vector2(sin(u), -cos(u)) * r


## The angle u of a spot, as wall_point() measures it.
static func wall_angle(p: Vector2) -> float:
	return atan2(p.x, -p.y)


static func half_arc() -> float:
	return deg_to_rad(Rules.AI_SCREENS_HALF_ARC_DEG)


## The angle of screen column c's middle.
static func col_angle(c: int) -> float:
	return -half_arc() + (float(c) + 0.5) * 2.0 * half_arc() / float(Rules.AI_SCREEN_COLS)


## The screen column at angle u.
static func col_at(u: float) -> int:
	return clampi(int(floorf((u + half_arc()) / (2.0 * half_arc()) * float(Rules.AI_SCREEN_COLS))), 0,
		Rules.AI_SCREEN_COLS - 1)


## Where shots leave screen column c.
static func muzzle_at(c: int) -> Vector2:
	return wall_point(col_angle(c), Rules.AI_SCREENS_RADIUS - Rules.AI_MUZZLE_OUT)


## Its mouth's muzzle (the middle column): the fan, the spiral, the sprinkle.
func muzzle() -> Vector2:
	return muzzle_at(Rules.AI_SCREEN_COLS / 2)


## The middle of its face, where shots sent back fly to.
static func face() -> Vector2:
	return wall_point(0.0, Rules.AI_SCREENS_RADIUS - Rules.AI_MUZZLE_OUT)


## The foot of its face's middle: where the loading bar turns round.
static func face_floor() -> Vector2:
	return wall_point(0.0, Rules.AI_SCREENS_RADIUS)


## Where its antenna stands: on the floor past the wall's right end.
static func antenna_point() -> Vector2:
	return wall_point(deg_to_rad(Rules.AI_ANTENNA_ANGLE_DEG), Rules.AI_SCREENS_RADIUS + Rules.AI_ANTENNA_RADIUS)


## The Part index of a name in Rules.AI_PARTS.
static func part_index(part: String) -> int:
	return Rules.AI_PARTS.find(part)


## Whether a Part still stands.
func part_ok(part: String) -> bool:
	var i := part_index(part)
	return i < 0 or part_health[i] > 0.0


## The Part on screen column c (-1: none).
static func part_of_col(c: int) -> int:
	for part: String in Rules.AI_PARTS:
		if int(Rules.AI_PART_COL.get(part, -1)) == c:
			return part_index(part)
	return -1


## Where a strike from `from` reaches it: the nearest point of its face (or
## of an end of the wall, or of its antenna), and the Part there (-1: none).
func strike_point(from: Vector2) -> Array:
	var u := wall_angle(from)
	var half := half_arc()
	var best := wall_point(clampf(u, -half, half), Rules.AI_SCREENS_RADIUS)
	var part := part_of_col(col_at(clampf(u, -half, half)))
	if absf(u) > half:
		var e := signf(u) * half
		var q := Geometry2D.get_closest_point_to_segment(from, wall_point(e, Rules.AI_SCREENS_RADIUS),
			wall_point(e, Rules.AI_SCREENS_RADIUS + WALL_DEPTH))
		if q.distance_to(from) < best.distance_to(from):
			best = q
	var a := antenna_point()
	var d := from - a
	var on := a + (d.normalized() if d.length() > 0.01 else Vector2(0, 1)) * Rules.AI_ANTENNA_RADIUS
	if from.distance_to(on) < from.distance_to(best):
		best = on
		part = part_index("antenna")
	return [best, part]


## Before a strike by a fighter at `from` is looked for (RoundSim): it is
## struck where its wall is nearest that fighter.
func aim_from(from: Vector2) -> void:
	var sp := strike_point(from)
	var at: Vector2 = sp[0]
	pos = Vector3(at.x, 0.0, at.y)
	aimed_part = int(sp[1])


## Whether a circle of radius r at p overlaps its wall.
static func in_wall(p: Vector2, r: float) -> bool:
	return push_from_wall(p, r) != p


## p moved out of its wall (and its antenna's foot) for a circle of radius r.
static func push_from_wall(p: Vector2, r: float) -> Vector2:
	var half := half_arc()
	var big := Rules.AI_SCREENS_RADIUS
	var d := p.length()
	var u := wall_angle(p)
	var out := p
	if absf(u) <= half:
		if d > big - r:
			var radial := d - (big - r)
			var side := d * sin(half - absf(u)) + r
			if radial <= side:
				out = wall_point(u, big - r)
			else:
				out = wall_point(signf(u) * (half + asin(clampf(r / maxf(d, 0.01), 0.0, 1.0))), d)
	else:
		var e := signf(u) * half
		var q := Geometry2D.get_closest_point_to_segment(p, wall_point(e, big), wall_point(e, big + WALL_DEPTH))
		var gap := p.distance_to(q)
		if gap < r:
			var n := (p - q) / gap if gap > 0.0001 else Vector2(cos(e), sin(e)) * signf(u)
			out = q + n * r
	var a := antenna_point()
	var ad := out - a
	var keep := Rules.AI_ANTENNA_RADIUS + r
	if ad.length() < keep:
		out = a + (ad.normalized() if ad.length() > 0.0001 else Vector2(1, 0)) * keep
	return out


func boss_step(sim: RoundSim) -> void:
	if is_defeated():
		act_time += Rules.DT  # its shutdown plays out (is_finished)
		return
	act_time += Rules.DT
	_record_spots(sim)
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
				_reboot(sim)
		Act.POWER_OUT:
			if act_time >= Rules.AI_POWER_OUT_TIME - 0.0001:
				for k in plug_out.size():
					if plug_out[k] > 0.0:
						plug_out[k] = 0.0
						sim.events.append({"t": "ai_replug", "k": k})
				plugs_locked = Rules.AI_PLUG_LOCK
				sim.events.append({"t": "ai_power_on"})
				_reboot(sim)
		Act.REBOOT:
			if act_time >= Rules.AI_REBOOT_TIME - 0.0001:
				rest = 0.0  # the Reboot was its rest
				_set_act(Act.IDLE)
				_next(sim)
	_step_plugs(sim)
	_step_desperation(sim)
	_step_ads(sim)
	_projectile_bats(sim)
	_step_shots(sim)
	_step_sweeps(sim)


func _set_act(a: int) -> void:
	act = a
	act_time = 0.0


func _reboot(sim: RoundSim) -> void:
	_set_act(Act.REBOOT)
	sim.events.append({"t": "ai_reboot", "x": pos.x, "z": pos.z})
	say(sim, "reboot")
	var shrine := sim.hazard as ServerShrine
	if phase >= 3 and shrine != null and not shrine.firewalls_up() and not is_desperate():
		_raise_firewalls(sim, Rules.AI_FIREWALL_WARN)


func _defeat(sim: RoundSim, by: Fighter) -> void:
	_clear_shots(true)
	sweeps.clear()
	ad_left.fill(0.0)
	var shrine := sim.hazard as ServerShrine
	if shrine != null:
		shrine.drop_firewalls()
	var was_desperate := desperate_left > 0.0
	desperate_left = 0.0
	_set_act(Act.DEFEATED)
	super._defeat(sim, by)
	if was_desperate:
		sim.events.append({"t": "ai_desperation_end", "why": "defeated"})
	sim.events.append({"t": "ai_shutdown", "w": Rules.AI_SHUTDOWN_TIME})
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
	if not is_desperate() and panics <= restores and health < max_health * Rules.AI_DESPERATION_AT:
		_panic(sim)


## What happened this tick that it has something to say about: Ring-outs
## (the team's last Stock among them), its arena changing, the team's defeat.
func after_step(sim: RoundSim) -> void:
	if is_defeated():
		return
	var tiles_said := false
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
			"ai_tile_gone":
				if not tiles_said:
					tiles_said = true
					say(sim, "tiles", "", true)
			"ai_firewall":
				say(sim, "firewall", "", true)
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
	if interlude_due > 0 and not is_desperate():
		_set_act(Act.INTERLUDE)
		sprinkled = 0
		spin = _rng.randf() * TAU
		say(sim, "phase%d" % interlude_due, "", true)
		sim.events.append({"t": "ai_interlude", "phase": interlude_due, "w": Rules.AI_INTERLUDE_TIME,
			"x": pos.x, "z": pos.z})
		_change_arena(sim, interlude_due)
		interlude_due = 0
		return
	_start_pattern(sim)


## A new phase's arena (ServerShrine): tiles start deleting as its Interlude
## begins (they fall as it ends) and, in phase 3, firewalls rise as it ends.
func _change_arena(sim: RoundSim, for_phase: int) -> void:
	var shrine := sim.hazard as ServerShrine
	if shrine == null:
		return
	var n: int = Rules.AI_TILE_WAVES[clampi(for_phase - 1, 0, Rules.AI_TILE_WAVES.size() - 1)]
	var free := shrine.floor_tiles()
	var chosen: Array[int] = []
	for k in mini(n, free.size()):
		chosen.append(free.pop_at(_rng.randi_range(0, free.size() - 1)))
	if not chosen.is_empty():
		shrine.delete_tiles(chosen)
		sim.events.append({"t": "ai_tiles", "tiles": chosen.duplicate(), "w": Rules.AI_TILE_WARN})
	if for_phase >= 3:
		_raise_firewalls(sim, Rules.AI_INTERLUDE_TIME)


func _raise_firewalls(sim: RoundSim, warn: float) -> void:
	var shrine := sim.hazard as ServerShrine
	if shrine == null:
		return
	var layouts := Rules.AI_FIREWALL_LAYOUTS
	shrine.raise_firewalls(layouts[_rng.randi_range(0, layouts.size() - 1)] as Array, warn)
	sim.events.append({"t": "ai_firewall_rise", "xs": shrine.fire_x.duplicate(), "w": warn})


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


## Its side screens still standing: 0 (left), 1 (right).
func _sides() -> Array[int]:
	var out: Array[int] = []
	if part_ok("screen_l"):
		out.append(0)
	if part_ok("screen_r"):
		out.append(1)
	return out


## Plain Patterns before a big one (fewer with its left fan broken).
func plain_per_big() -> int:
	return maxi(1, Rules.AI_PLAIN_PER_BIG[phase - 1] - (0 if part_ok("fan_l") else Rules.AI_FAN_L_PLAIN))


func _ads_up() -> int:
	var n := 0
	for k in Rules.AI_AD_MAX:
		if ad_left[k] > 0.0:
			n += 1
	return n


func _choose(sim: RoundSim) -> int:
	if lock_next:
		return Pattern.LOCK  # its Rage opens with it
	if last_pattern == Pattern.NONE:
		return Pattern.FAN  # a gentle first one
	var shrine := sim.hazard as ServerShrine
	var walled := shrine != null and shrine.firewalls_up()
	if plain_since_big >= plain_per_big() and not is_desperate():
		return Pattern.WALL if phase >= 2 and bigs % 2 == 1 and not walled else Pattern.LOCK
	var pool: Array[int] = [Pattern.FAN, Pattern.SPIRAL, Pattern.SCAN]
	if not _sides().is_empty():
		pool.append(Pattern.VOLLEY)
	if phase >= 2 and _ads_up() < Rules.AI_AD_MAX:
		pool.append(Pattern.ADS)
	if phase >= 3:
		pool.append(Pattern.LOAD)
		pool.append(Pattern.UNDO)
	pool.erase(last_pattern)
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _start_pattern(sim: RoundSim) -> void:
	if not _in_play(sim).is_empty():
		begin_pattern(sim, _choose(sim))  # else nobody to shoot at: it waits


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
	muzzles.clear()
	ad_plan.clear()
	match pattern:
		Pattern.FAN:
			_aim_at([ids[_rng.randi_range(0, ids.size() - 1)]], sim, [Rules.AI_SCREEN_COLS / 2])
		Pattern.SPIRAL:
			spin = _rng.randf() * TAU
		Pattern.VOLLEY:
			var pick := ids.duplicate()
			var chosen: Array[int] = []
			for k in mini(Rules.AI_VOLLEY_TARGETS[phase - 1], pick.size()):
				chosen.append(pick.pop_at(_rng.randi_range(0, pick.size() - 1)))
			# Each streak from a side screen still standing: one target from
			# the screen on its side, two from one screen each.
			var sides := _sides()
			var cols: Array[int] = []
			var at: Array[int] = []
			if sides.is_empty():
				cols.append(Rules.AI_SCREEN_COLS / 2)  # both side screens broken (a test asked): its mouth
				at.append(chosen[0])
			elif chosen.size() == 1 or sides.size() == 1:
				var side := sides[0]
				if sides.size() > 1 and (sim.fighters[chosen[0]] as Fighter).pos.x > 0.0:
					side = 1
				cols.append(Rules.AI_SIDE_COLS[side])
				at.append(chosen[0])
			else:
				for k in 2:
					cols.append(Rules.AI_SIDE_COLS[sides[k]])
					at.append(chosen[k])
			_aim_at(at, sim, cols)
		Pattern.SCAN:
			_add_scan(sim, telegraph)
			if phase >= 2:
				_add_side_scan(sim, telegraph + Rules.AI_SCAN_SECOND_DELAY)
		Pattern.WALL:
			_add_wall(sim, telegraph)
		Pattern.LOAD:
			_add_load(sim, telegraph)
		Pattern.LOCK:
			var cols: Array[int] = []
			for k in ids.size():
				cols.append(Rules.AI_EYE_COLS[k % Rules.AI_EYE_COLS.size()])
			_aim_at(ids, sim, cols)
			lock_sent = 0
			lock_back = 0
			lock_each = Rules.AI_LOCK_SHOTS[phase - 1]
			lock_beat = Rules.AI_LOCK_BEAT[phase - 1]
			lock_damage = Rules.AI_LOCK_RETURN_DAMAGE[phase - 1]
			lock_next = false
		Pattern.ADS:
			_plan_ads(sim, ids)
		Pattern.UNDO:
			targets.append_array(ids)
	# Later phases: a fan or spiral brings a scan line along, now and then; in
	# its Desperation every plain Pattern does.
	if is_desperate() and pattern != Pattern.SCAN and pattern != Pattern.LOAD:
		_add_scan(sim, telegraph)
	elif (pattern == Pattern.FAN or pattern == Pattern.SPIRAL) and _rng.randf() < Rules.AI_PHASE_COMBO[phase - 1]:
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
		Pattern.ADS:
			return Rules.AI_AD_TELEGRAPH
		Pattern.UNDO:
			return Rules.AI_UNDO_TELEGRAPH
	return 1.0


func _aim_at(ids: Array[int], sim: RoundSim, cols: Array[int]) -> void:
	for i in ids.size():
		targets.append(ids[i])
		muzzles.append(cols[i % cols.size()])
		aims.append(_dir_to(sim.fighters[ids[i]] as Fighter, muzzle_at(muzzles[i])))


func _dir_to(f: Fighter, from: Vector2) -> Vector2:
	var d := Vector2(f.pos.x, f.pos.z) - from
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
			aims[i] = _dir_to(f, muzzle_at(muzzles[i]))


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
					if part_ok(_side_part(muzzles[i])):
						_spawn(Shot.COMMAND, muzzle_at(muzzles[i]), aims[i] * Rules.AI_COMMAND_SPEED * _speed(), targets[i])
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
					var from := muzzle_at(muzzles[fired % n])
					_spawn(Shot.LOCK, from, _dir_to(f, from) * Rules.AI_LOCK_SPEED * _speed(), f.id)
					lock_sent += 1
				fired += 1
			done = fired >= total and not _has_shot(Shot.LOCK)
		Pattern.WALL:
			done = not _has_sweep(pattern_no)
		Pattern.SCAN, Pattern.LOAD:
			# Nearly across: the next Telegraph may start while it finishes.
			done = _sweep_left(pattern_no) <= Rules.AI_SWEEP_OVERLAP
		Pattern.ADS:
			_pop_ads(sim)
			done = true
		Pattern.UNDO:
			_undo(sim)
			done = true
		_:
			done = true
	if done:
		_end_pattern(sim)


## The Part a side screen column is ("" for another column).
static func _side_part(c: int) -> String:
	if c == Rules.AI_SIDE_COLS[0]:
		return "screen_l"
	if c == Rules.AI_SIDE_COLS[1]:
		return "screen_r"
	return ""


func _end_pattern(sim: RoundSim) -> void:
	last_pattern = pattern
	if is_big(pattern):
		bigs += 1
		plain_since_big = 0
		_overheat(sim)
		return
	plain_since_big += 1
	rest = Rules.AI_DESPERATION_REST if is_desperate() else Rules.AI_PHASE_REST[phase - 1]
	_set_act(Act.IDLE)


func _overheat(sim: RoundSim) -> void:
	var perfect := pattern == Pattern.LOCK and lock_sent > 0 and lock_back >= lock_sent
	overheat = Rules.AI_OVERHEAT_TIME + (Rules.AI_OVERHEAT_BONUS if perfect else 0.0) \
		+ (0.0 if part_ok("fan_r") else Rules.AI_FAN_R_OVERHEAT)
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
	var half := deg_to_rad(Rules.AI_SPIRAL_ARC_DEG) * 0.5
	for k in arms:
		var dir := Vector2.from_angle(turn + TAU * float(k) / float(arms))
		if absf(facing.angle_to(dir)) > half:
			continue  # that arm points into its own wall
		_spawn(Shot.GLYPH, muzzle(), dir * Rules.AI_GLYPH_SPEED * _speed(), NO_TARGET)


# --- Pop-up ads and Ctrl+Z ------------------------------------------------------

## Where an ad floating at c has its [X] (its far right corner, inset).
static func ad_x(c: Vector2) -> Vector2:
	return c + Vector2(Rules.AI_AD_SIZE.x * 0.5 - Rules.AI_AD_X_INSET, -Rules.AI_AD_SIZE.y * 0.5 + Rules.AI_AD_X_INSET)


## Whether an ad at c may float there: its [X] reachable on the floor, clear
## of its wall and of the ads already up or planned.
func _ad_fits(c: Vector2) -> bool:
	var x := ad_x(c)
	if x.length() > Rules.AI_TILE_INNER - AD_X_CLEAR or in_wall(x, AD_X_CLEAR):
		return false
	for k in Rules.AI_AD_MAX:
		if ad_left[k] > 0.0 and absf(ad_pos[k].x - c.x) < Rules.AI_AD_SIZE.x and absf(ad_pos[k].y - c.y) < Rules.AI_AD_SIZE.y:
			return false
	for o: Vector2 in ad_plan:
		if absf(o.x - c.x) < Rules.AI_AD_SIZE.x and absf(o.y - c.y) < Rules.AI_AD_SIZE.y:
			return false
	return true


## Picks where the ads of this Pattern pop up: the first over a fighter,
## the rest over other parts of the arena.
func _plan_ads(sim: RoundSim, ids: Array[int]) -> void:
	var n := mini(Rules.AI_AD_COUNT[phase - 1], Rules.AI_AD_MAX - _ads_up())
	for k in n:
		for tries in 10:
			var area := Rules.AI_AD_AREA
			var c := Vector2(_rng.randf_range(area.position.x, area.end.x), _rng.randf_range(area.position.y, area.end.y))
			if k == 0 and tries < 5:
				var f: Fighter = sim.fighters[ids[_rng.randi_range(0, ids.size() - 1)]]
				c = Vector2(f.pos.x, f.pos.z) + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * Rules.AI_AD_NEAR
			if _ad_fits(c):
				ad_plan.append(c)
				break


func _pop_ads(sim: RoundSim) -> void:
	var popped := 0
	for c: Vector2 in ad_plan:
		for k in Rules.AI_AD_MAX:
			if ad_left[k] > 0.0:
				continue
			ad_left[k] = Rules.AI_AD_LIFE
			ad_pos[k] = c
			ad_serial[k] = _ad_serials
			ad_art[k] = _rng.randi_range(0, Rules.AI_AD_PICTURES - 1)
			_ad_serials += 1
			popped += 1
			break
	ad_plan.clear()
	if popped > 0:
		sim.events.append({"t": "ai_ads", "n": popped})
		say(sim, "ads")


func _step_ads(sim: RoundSim) -> void:
	for k in Rules.AI_AD_MAX:
		if ad_left[k] <= 0.0:
			continue
		ad_left[k] = maxf(0.0, ad_left[k] - Rules.DT)
		if ad_left[k] <= 0.0:
			sim.events.append({"t": "ai_ad_gone", "k": k})


func _close_ad(sim: RoundSim, k: int, by: int) -> void:
	ad_left[k] = 0.0
	var x := ad_x(ad_pos[k])
	sim.events.append({"t": "ai_ad_close", "k": k, "by": by, "x": x.x, "z": x.y})


## How many ads are up.
func ads_up() -> int:
	return _ads_up()


## Ticks of spots it keeps per fighter.
static func hist_span() -> int:
	return int(roundf(Rules.AI_UNDO_BACK / Rules.DT)) + 1


## Keeps each fighter's spot this tick (the ring of the last AI_UNDO_BACK).
func _record_spots(sim: RoundSim) -> void:
	var span := hist_span()
	if hist_ids.size() != sim.fighters.size():
		hist_ids.clear()
		for id: int in sim.fighters:
			hist_ids.append(id)
		hist_pos.resize(hist_ids.size() * span)
		hist_at = 0
		hist_count = 0
	for i in hist_ids.size():
		var f: Fighter = sim.fighters.get(hist_ids[i])
		if f != null:
			hist_pos[i * span + hist_at] = f.pos
	hist_at = (hist_at + 1) % span
	hist_count = mini(hist_count + 1, span)


## Where fighter `id` stood AI_UNDO_BACK ago (or as long ago as it kept), and
## whether it knows.
func spot_back(id: int) -> Array:
	var i := hist_ids.find(id)
	if i < 0 or hist_count <= 0:
		return [Vector3.ZERO, false]
	var span := hist_span()
	var back := mini(hist_count, span) - 1
	var slot := (hist_at - 1 - back + span * 2) % span
	return [hist_pos[i * span + slot], true]


## Ctrl+Z: every fighter standing in play snaps back to where it stood
## AI_UNDO_BACK ago, if that spot is on the floor.
func _undo(sim: RoundSim) -> void:
	var moved: Array = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.state == Fighter.State.LEDGE or f.respawn_protection > 0.0:
			continue
		var back := spot_back(id)
		if not bool(back[1]):
			continue
		var to: Vector3 = back[0]
		var flat := Vector2(to.x, to.z)
		if flat.length() > sim.hazard.floor_radius(flat.normalized() if flat.length() > 0.01 else Vector2.RIGHT,
				sim.arena_radius) - f.stat("radius") * 0.5:
			continue
		moved.append([id, f.pos.x, f.pos.z, to.x, to.z])
		f.pos.x = to.x
		f.pos.z = to.z
	sim.events.append({"t": "ai_ctrl_z", "moved": moved})
	say(sim, "ctrl_z")


# --- Plugs, Parts and Desperation ------------------------------------------------

## Whether fighter f is pulling a plug at p: on it, on the ground, still,
## holding Parry.
static func channelling(f: Fighter, p: Vector2) -> bool:
	if not f.is_in() or f.pos.y > 0.05 or not f.prev_parry:
		return false
	if f.state != Fighter.State.NORMAL and f.state != Fighter.State.PARRY:
		return false
	if f.walk_vel.length() > Rules.AI_UNPLUG_STILL:
		return false
	return Vector2(f.pos.x, f.pos.z).distance_to(p) <= Rules.AI_PLUG_RADIUS


func _step_plugs(sim: RoundSim) -> void:
	plugs_locked = maxf(0.0, plugs_locked - Rules.DT)
	for k in Rules.AI_PLUGS.size():
		if plug_out[k] > 0.0:
			if act != Act.POWER_OUT:
				plug_out[k] = maxf(0.0, plug_out[k] - Rules.DT)
				if plug_out[k] <= 0.0:
					sim.events.append({"t": "ai_replug", "k": k})
			continue
		var by := NO_TARGET
		if act != Act.POWER_OUT and plugs_locked <= 0.0:
			for id: int in sim.fighters:
				if channelling(sim.fighters[id] as Fighter, Rules.AI_PLUGS[k]):
					by = id
					break
		if by == NO_TARGET:
			plug_pull[k] = maxf(0.0, plug_pull[k] - Rules.DT * Rules.AI_UNPLUG_DECAY)
			plug_by[k] = NO_TARGET
			continue
		if plug_pull[k] <= 0.0:
			sim.events.append({"t": "ai_channel", "k": k, "by": by})
		plug_by[k] = by
		plug_pull[k] += Rules.DT
		if plug_pull[k] >= Rules.AI_UNPLUG_TIME - 0.0001:
			_unplug(sim, k, by)
	var keep := PackedFloat32Array()
	for at: float in pulls:
		if sim.fight_time - at <= Rules.AI_UNPLUG_WINDOW:
			keep.append(at)
	pulls = keep
	if pulls.size() >= Rules.AI_UNPLUG_NEEDED and act != Act.POWER_OUT:
		_power_out(sim)


func _unplug(sim: RoundSim, k: int, by: int) -> void:
	plug_out[k] = Rules.AI_REPLUG_TIME
	plug_pull[k] = 0.0
	plug_by[k] = NO_TARGET
	pulls.append(sim.fight_time)
	var p: Vector2 = Rules.AI_PLUGS[k]
	sim.events.append({"t": "ai_unplug", "k": k, "by": by, "n": pulls.size(), "x": p.x, "z": p.y})
	var f: Fighter = sim.fighters.get(by)
	say(sim, "unplug", f.animal if f != null else "")


## Enough plugs pulled: its power goes out (shots, sweeps, ads and firewalls
## gone; strikes in full) for AI_POWER_OUT_TIME, then it Reboots.
func _power_out(sim: RoundSim) -> void:
	pulls.clear()
	power_outs += 1
	_clear_shots(false)
	sweeps.clear()
	ad_left.fill(0.0)
	ad_plan.clear()
	var shrine := sim.hazard as ServerShrine
	if shrine != null:
		shrine.drop_firewalls()
	_set_act(Act.POWER_OUT)
	sim.events.append({"t": "ai_power_out", "w": Rules.AI_POWER_OUT_TIME, "x": pos.x, "z": pos.z})
	say(sim, "power_out", "", true)


## A strike landed on Part i (aim_from): it takes the strike in full.
func _hurt_part(sim: RoundSim, i: int, amount: float, by: Fighter) -> void:
	part_health[i] = maxf(0.0, part_health[i] - amount)
	var at := pos
	sim.events.append({"t": "ai_part_hit", "part": Rules.AI_PARTS[i], "hp": part_health[i] / maxf(part_max[i], 0.001),
		"by": by.id if by != null else NO_TARGET, "x": at.x, "z": at.z})
	if part_health[i] > 0.0:
		return
	sim.events.append({"t": "ai_part_break", "part": Rules.AI_PARTS[i], "by": by.id if by != null else NO_TARGET,
		"x": at.x, "z": at.z})
	say(sim, "part_break", "", true)


## Below AI_DESPERATION_AT: it panics, a countdown of Patterns two at a time.
func _panic(sim: RoundSim) -> void:
	panics += 1
	desperate_left = Rules.AI_DESPERATION_TIME
	if interlude_due > 0:
		_change_arena(sim, interlude_due)  # no Interlude in a panic, but its arena still changes
		interlude_due = 0
	sim.events.append({"t": "ai_desperation", "w": Rules.AI_DESPERATION_TIME, "x": pos.x, "z": pos.z})
	say(sim, "desperation", "", true)


func _step_desperation(sim: RoundSim) -> void:
	if desperate_left <= 0.0:
		return
	desperate_left = maxf(0.0, desperate_left - Rules.DT)
	if desperate_left > 0.0:
		return
	sim.events.append({"t": "ai_desperation_end", "why": "timeout"})
	if restores < Rules.AI_RESTORES:
		restores += 1
		health = maxf(health, max_health * Rules.AI_RESTORE_TO)
		low_said = false
		phase = maxi(phase, phase_for_health())
		sim.events.append({"t": "ai_restore", "hp": health, "x": pos.x, "z": pos.z})
		say(sim, "restore", "", true)
	else:
		if act != Act.POWER_OUT:
			pattern = Pattern.NONE
			_overheat(sim)  # nothing left to restore from: it collapses


## The ground a fighter's strike swept (through ServerShrine.swept): a Swing
## of AI_BAT_CHARGE or more bats back the glyphs it meets, and any strike
## reaching an ad's [X] closes it.
func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float, cuts: int) -> void:
	if is_defeated() or sim.phase != RoundSim.Phase.FIGHT:
		return
	var at := Vector2(by.pos.x, by.pos.z)
	if by.released_swing >= 0.0 or cuts >= Rules.STALK_CUT_SIGNATURE:
		for k in Rules.AI_AD_MAX:
			if ad_left[k] > 0.0 and Hazard.in_sweep(at, by.facing, ad_x(ad_pos[k]), Rules.AI_AD_X_RADIUS, reach,
					half_arc_deg, width):
				_close_ad(sim, k, by.id)
	if by.released_swing < Rules.AI_BAT_CHARGE or by.combo_strike > 0:
		return
	for i in Rules.AI_SHOT_MAX:
		if shot_kind[i] == Shot.GLYPH and Hazard.in_sweep(at, by.facing, shot_pos[i], Rules.AI_GLYPH_RADIUS, reach,
				half_arc_deg, width):
			_bat(sim, i, by)


## Fighters' projectiles meeting a glyph bat it back (and are spent), and
## reaching an ad's [X] close it.
func _projectile_bats(sim: RoundSim) -> void:
	for shot: Dictionary in sim.projectiles:
		if float(shot["left"]) <= 0.0:
			continue
		var owner: Fighter = sim.fighters.get(int(shot["owner"]))
		if owner == null:
			continue
		var p: Vector2 = shot["pos"]
		var back := p - (shot["dir"] as Vector2) * Rules.PROJECTILE_SPEED * Rules.DT
		for k in Rules.AI_AD_MAX:
			if ad_left[k] > 0.0 and ad_x(ad_pos[k]).distance_to(Geometry2D.get_closest_point_to_segment(ad_x(ad_pos[k]),
					back, p)) <= Rules.AI_AD_X_RADIUS + Rules.PROJECTILE_RADIUS:
				_close_ad(sim, k, owner.id)
		for i in Rules.AI_SHOT_MAX:
			if shot_kind[i] != Shot.GLYPH:
				continue
			var q := shot_pos[i]
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, back, p)) \
					<= Rules.AI_GLYPH_RADIUS + Rules.PROJECTILE_RADIUS:
				_bat(sim, i, owner)
				shot["left"] = 0.0  # spent on it
				break


func _bat(sim: RoundSim, i: int, by: Fighter) -> void:
	shot_kind[i] = Shot.BATTED + RETURNING
	shot_who[i] = by.id
	shot_vel[i] = (face() - shot_pos[i]).normalized() * Rules.AI_RETURN_SPEED
	sim.events.append({"t": "ai_bat", "by": by.id, "x": shot_pos[i].x, "z": shot_pos[i].y})


# --- Sweeps ---------------------------------------------------------------------

## The gaps of a scan line from its screen: one, or with firewalls up one in
## every section between them (each AI_SCAN_GAP wide), measured along the line
## (-x for a line rolling toward +z).
func _scan_gaps(sim: RoundSim) -> PackedFloat32Array:
	var reach := sim.arena_radius - Rules.AI_GAP_INSET
	var shrine := sim.hazard as ServerShrine
	if shrine == null or not shrine.firewalls_up():
		return PackedFloat32Array([_rng.randf_range(-reach, reach), Rules.AI_SCAN_GAP * 0.5])
	var cuts: Array[float] = [-reach]
	var xs := Array(shrine.fire_x)
	xs.sort()
	for x: float in xs:
		cuts.append(clampf(x, -reach, reach))
	cuts.append(reach)
	var gaps := PackedFloat32Array()
	var inset := Rules.AI_SCAN_GAP * 0.5 + Rules.AI_FIREWALL_HALF + 0.3
	for k in cuts.size() - 1:
		var lo := cuts[k] + inset
		var hi := cuts[k + 1] - inset
		var x := (lo + hi) * 0.5 if hi <= lo else _rng.randf_range(lo, hi)
		gaps.append_array(PackedFloat32Array([-x, Rules.AI_SCAN_GAP * 0.5]))
	return gaps


## A scan line rolling from its screens to the far edge, with its gap(s).
func _add_scan(sim: RoundSim, warn: float) -> void:
	var n := facing
	_add_line(n, n.dot(face_floor()), sim.arena_radius + 1.0, Rules.AI_SCAN_SPEED,
		Rules.AI_SCAN_HALF, _scan_gaps(sim), warn, Rules.AI_SCAN_DRAIN, Rules.AI_SCAN_KNOCK, Pattern.SCAN)


## A scan line rolling across from one side to the other, from a side screen
## still standing (none if both are broken).
func _add_side_scan(sim: RoundSim, warn: float) -> void:
	var sides := _sides()
	if sides.is_empty():
		return
	var side := sides[_rng.randi_range(0, sides.size() - 1)]
	var n := Vector2(1.0 if side == 0 else -1.0, 0.0)  # the left screen rolls it toward +x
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
	_add_line(n, n.dot(face_floor()) - Rules.AI_WALL_HALF, sim.arena_radius + 1.0,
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
		var v := p - face_floor()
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
	for i in Rules.AI_SHOT_MAX:
		var kind := shot_kind[i]
		if kind == Shot.FREE:
			continue
		shot_age[i] += Rules.DT
		var at := shot_pos[i]
		if kind >= RETURNING:
			_step_return(sim, i)
			continue
		if kind == Shot.LOCK:
			_home(sim, i)
		var to := at + shot_vel[i] * Rules.DT
		shot_pos[i] = to
		if to.length() > sim.arena_radius + Rules.AI_SHOT_MARGIN or shot_age[i] > Rules.AI_SHOT_LIFE \
				or (shot_age[i] > WALL_GRACE and in_wall(to, 0.0)):
			shot_kind[i] = Shot.FREE  # gone off the arena, or into its own wall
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


## A Lock-on shot steers at its fighter until it is close (slower with its
## antenna broken).
func _home(sim: RoundSim, i: int) -> void:
	var f: Fighter = sim.fighters.get(shot_who[i])
	if f == null or not f.is_in() or f.is_hidden():
		return
	var d := Vector2(f.pos.x, f.pos.z) - shot_pos[i]
	if d.length() < Rules.AI_LOCK_COMMIT:
		return
	var v := shot_vel[i]
	var rate := Rules.AI_LOCK_TURN * (1.0 if part_ok("antenna") else Rules.AI_ANTENNA_LOCK_TURN)
	var turn := clampf(v.angle_to(d), -rate * Rules.DT, rate * Rules.DT)
	shot_vel[i] = v.rotated(turn)


func _send_back(sim: RoundSim, i: int, f: Fighter) -> void:
	if f.is_parrying():
		f.parry_succeeded()
	var lock := shot_kind[i] == Shot.LOCK
	if lock:
		lock_back += 1
	shot_kind[i] = shot_kind[i] + RETURNING
	shot_who[i] = f.id
	shot_vel[i] = (face() - shot_pos[i]).normalized() * Rules.AI_RETURN_SPEED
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


## A shot sent back flies straight into its face and always hurts it: a
## Parried one fully, a batted glyph for AI_BAT_DAMAGE.
func _step_return(sim: RoundSim, i: int) -> void:
	var at := shot_pos[i]
	var d := face() - at
	var travel := Rules.AI_RETURN_SPEED * Rules.DT
	if d.length() <= Rules.AI_FACE_HIT_RADIUS + travel:
		var kind := shot_kind[i] - RETURNING
		var by := shot_who[i]
		shot_kind[i] = Shot.FREE
		var amount := Rules.AI_RETURN_DAMAGE
		if kind == Shot.LOCK:
			amount = lock_damage
		elif kind == Shot.BATTED:
			amount = Rules.AI_BAT_DAMAGE
		_hurt(sim, by, amount, kind == Shot.LOCK, kind == Shot.BATTED)
		return
	shot_vel[i] = d.normalized() * Rules.AI_RETURN_SPEED
	shot_pos[i] = at + shot_vel[i] * Rules.DT


## Damage from its own shot coming back: in full, whatever its guard.
func _hurt(sim: RoundSim, by: int, amount: float, lock: bool, bat := false) -> void:
	if is_defeated():
		return
	health = maxf(0.0, health - amount)
	var f := face()
	sim.events.append({"t": "boss_hit", "by": by, "dmg": amount, "stun": is_stunned(), "sig": false, "shock": false,
		"back": true, "lock": lock, "bat": bat, "x": f.x, "z": f.y, "hp": health})
	if health <= 0.0:
		_defeat(sim, sim.fighters.get(by) as Fighter)
	else:
		_check_phase(sim)


# --- Its body -------------------------------------------------------------------

## Fighters are kept out of its screen wall and its antenna's foot (all the
## time, Defeated too), unless they fly over its top.
func push_out(sim: RoundSim) -> void:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.pos.y > Rules.AI_SCREENS_HEIGHT or f.state == Fighter.State.LEDGE:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var to := push_from_wall(p, f.stat("radius"))
		if to != p:
			f.pos.x = to.x
			f.pos.z = to.y


# --- Snapshot ---------------------------------------------------------------

## Boss.to_snapshot() plus [9 pattern, 10 phase, 11 telegraph length,
## 12 targets, 13 aims (flat x, z, ...), 14 shots (flat serial, kind, x, z,
## vx, vz, who, ... for each in flight), 15 sweeps (each a Dictionary as in
## `sweeps`, without "struck"), 16 Overheat length, 17 Lock-on shots sent,
## 18 sent back, 19 its latest Taunt (`taunt`), 20 its Parts' health (0..1,
## in Rules.AI_PARTS order), 21 its plugs (flat seconds until back in, pull
## so far, puller, ...), 22 its ads (flat serial, x, z, seconds left,
## picture, ...), 23 where its next ads pop up (flat x, z, ...), 24 the
## Ctrl+Z ghosts while it is telegraphed (flat id, x, z, ...), 25 seconds
## of Desperation left, 26 restores from backup so far, 27 the aims' screen
## columns, 28 power outs so far, 29 seconds its plugs stay locked, 30 this Lock-on's shots at each fighter
## (`lock_each`), 31 shots fired of this Pattern (`fired`)]. Its position (1, 2) is the foot of its face.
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
	var parts := PackedFloat32Array()
	for i in part_health.size():
		parts.append(part_health[i] / maxf(part_max[i], 0.001))
	var plugs := PackedFloat32Array()
	for k in plug_out.size():
		plugs.append_array(PackedFloat32Array([plug_out[k], plug_pull[k], plug_by[k]]))
	var ads := PackedFloat32Array()
	for k in Rules.AI_AD_MAX:
		if ad_left[k] > 0.0:
			ads.append_array(PackedFloat32Array([ad_serial[k], ad_pos[k].x, ad_pos[k].y, ad_left[k], ad_art[k]]))
	var plan := PackedFloat32Array()
	for c: Vector2 in ad_plan:
		plan.append_array(PackedFloat32Array([c.x, c.y]))
	var ghosts := PackedFloat32Array()
	if pattern == Pattern.UNDO and act == Act.TELEGRAPH:
		for id: int in hist_ids:
			var back := spot_back(id)
			if bool(back[1]):
				var g: Vector3 = back[0]
				ghosts.append_array(PackedFloat32Array([id, g.x, g.z]))
	var c0 := face_floor()
	return [kind, c0.x, c0.y, facing.x, facing.y, act, act_time, health, max_health,
		pattern, phase, telegraph, targets.duplicate(), aim_flat, shots, sw, overheat, lock_sent, lock_back,
		taunt.duplicate(), parts, plugs, ads, plan, ghosts, desperate_left, restores, muzzles.duplicate(), power_outs, plugs_locked,
		lock_each, fired]


## The Part the last strike was aimed at (possibly one already broken), -1 for its body.
func struck_part() -> int:
	return aimed_part
