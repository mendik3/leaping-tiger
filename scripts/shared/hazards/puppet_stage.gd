class_name PuppetStage
extends Hazard
## The Shadow Puppet Stage, the Marionette Nian's arena in Boss Rush
## (docs/boss-nian.md): a round wooden stage floating in the night sky, a huge
## back-lit paper screen along the back (look only: the Boss's shadow
## Telegraph is drawn on it), and the sky past the rim (a Ring-out).
##
## Its Hazard is the firecrackers:
## - bundles (Firecracker, a GongBall) appear on the boards at spots and times
##   the seeded RNG here picks (Rules.PUPPET_FC_*), more often while the Boss
##   is in its Rage (boss_raging, set by RoundSim every tick);
## - each is a strike target (strike_targets), so a Swing, projectile,
##   Signature strike or Shockwave golfs it like the Gong Golf ball and lights
##   it ("firecracker_hit", added by RoundSim);
## - a lit bundle flies, and bursts where it lands, on hitting the Boss, when
##   it slides to a stop or when its fuse runs out ("firecracker_burst");
## - a burst shoves every fighter near it straight out (a Shockwave, not a
##   strike) and goes in `bursts`, which RoundSim passes to the Boss
##   (Boss.notice_burst) to decide whether it flinches;
## - a bundle past the rim drops into the sky ("firecracker_fall").
## Sweeping curtains: now and then (rarely before the Boss's Rage, often in
## it) a red theatre curtain on an overhead rail sweeps across a lane of the
## stage: the lane is marked ("curtain_warn"), then the curtain crosses it
## toward the centre ("curtain_sweep") and shoves each grounded fighter it
## reaches once ("curtain_shove"; a Shockwave, not a strike). Its own seeded
## RNG (Rules.PUPPET_CURTAIN_*), so it never shifts the firecrackers.
## The Crumbling rim's radii are floor_for() (Rules.PUPPET_FLOOR), which the
## Boss's floor_for_health() returns.
##
## Like every hazard on every peer (ADR 0011): all of it is plain state here
## (the RNG is saved by seed and state), stepped in round_step() from the
## fighters in RoundSim order. It has no movement hooks: nothing here changes
## a fighter's own movement in Fighter.step() (ADR 0003).

## The bundles on the stage, lying or flying, oldest first: [Firecracker, ...]
## (untyped, as SimState saves objects in plain Arrays).
var bundles: Array = []
## Where bundles burst this tick (cleared at the start of each round_step).
var bursts: Array[Vector3] = []
## Whether the Boss is in its Rage: RoundSim sets it before round_step().
var boss_raging := false
## fight_time at the last round_step, and when the next bundle is due.
var clock := 0.0
var next_at := Rules.PUPPET_FC_FIRST
var _spawned := 0
var _rng := RandomNumberGenerator.new()
## The sweeping curtain: when the next lane is marked (fight_time), seconds of
## its mark left and of its sweep left (0: none), the lane's unit normal n,
## its line's offset along n from the centre, and which way along n it
## sweeps (+1 / -1). Fighters it has shoved this sweep, by id.
var curtain_at := Rules.PUPPET_CURTAIN_FIRST
var curtain_warn := 0.0
var curtain_sweep := 0.0
var curtain_n := Vector2(1, 0)
var curtain_o := 0.0
var curtain_dir := 1.0
var curtain_shoved: Array[int] = []
var _was_raging := false
var _curtain_rng := RandomNumberGenerator.new()


func _init() -> void:
	seed_with(Rules.PUPPET_FC_SEED)


## Seeds where and when bundles and curtains appear; MatchSim does it from the
## Match's seed.
func seed_with(value: int) -> void:
	_rng.seed = value
	_curtain_rng.seed = value ^ Rules.PUPPET_CURTAIN_SEED_MIX


## The stage's floor radius for a Boss with this share of its health left
## (1 full .. 0): Rules.PUPPET_FLOOR[0], then each step once below
## Rules.PUPPET_FLOOR_AT[k]. The Boss's floor_for_health() returns this.
static func floor_for(health_left: float) -> float:
	var k := 0
	for at: float in Rules.PUPPET_FLOOR_AT:
		if health_left < at:
			k += 1
	return Rules.PUPPET_FLOOR[k]


# --- Strike targets (RoundSim) ------------------------------------------------

func strike_targets() -> Array:
	return bundles


func strike_target(id: int) -> Fighter:
	for b: Firecracker in bundles:
		if b.id == id:
			return b
	return null


# --- Rules (every peer) -------------------------------------------------------

func round_step(sim: RoundSim) -> void:
	bursts.clear()
	clock = sim.fight_time
	for i in range(bundles.size() - 1, -1, -1):
		_step_bundle(sim, i)
	var over := sim.boss != null and sim.boss.is_defeated()  # its collapse and the green eye: the stage rests
	if over:
		curtain_warn = 0.0
		curtain_sweep = 0.0
	else:
		if clock >= next_at - 0.0001:
			_spawn(sim)
		_step_curtain(sim)
	for b: Firecracker in bundles:
		b.hit_this_tick = false
		b.pinned = false
		if b.lit:
			if b.land_in != 0.0 and b.vel.is_equal_approx(b.land_vel):
				b.land_in = b.land_in - Rules.DT if b.land_in > 0.0 else b.land_in  # flying as foreseen
				b.land_vel = _next_vel(b)
			else:
				predict(b, sim.arena_radius)  # just lit, struck again, or nudged


func _step_bundle(sim: RoundSim, i: int) -> void:
	var b: Firecracker = bundles[i]
	if not b.lit and (b.hit_this_tick or b.state == Fighter.State.KNOCKBACK):
		b.lit = true
		b.fuse = Rules.PUPPET_FC_FUSE
		b.flew = false
	if b.lit:
		b.fuse -= Rules.DT
		b.state_time += Rules.DT
		if not b.pinned:
			_fly(b)
	var flat := Vector2(b.pos.x, b.pos.z)
	if b.pos.y <= 0.0 and flat.length() > sim.arena_radius:
		bundles.remove_at(i)
		sim.events.append({"t": "firecracker_fall", "id": b.id, "x": b.pos.x, "z": b.pos.z})
		return
	if not b.lit:
		return
	var slow := Vector2(b.vel.x, b.vel.z).length() < Rules.PUPPET_FC_STOP_SPEED
	var landed := b.flew and b.pos.y <= 0.0
	var resting := not b.flew and b.pos.y <= 0.0 and slow and b.state_time > Rules.PUPPET_FC_REST_AFTER
	if _on_boss(sim, b) or landed or resting or b.fuse <= 0.0:
		bundles.remove_at(i)
		_burst(sim, b)


## One tick of a lit bundle's flight, as the Gong Golf ball's: gravity, the
## bend of a curving shot, and a slide on the boards once down.
func _fly(b: Firecracker) -> void:
	var velocity := Vector2(b.vel.x, b.vel.z)
	if b.curve_time > 0.0 and velocity.length_squared() > Rules.GONG_CURVE_MIN_SPEED_SQ:
		var across := velocity.normalized().orthogonal() * -1.0  # left of travel
		velocity += across * b.curve * (b.curve_time / Rules.GONG_CURVE_TIME) * Rules.DT
		b.curve_time = maxf(0.0, b.curve_time - Rules.DT)
	var at := Vector2(b.pos.x, b.pos.z) + velocity * Rules.DT
	var up := b.vel.y - Rules.GRAVITY * Rules.DT
	var y := b.pos.y + up * Rules.DT
	if y > 0.0:
		b.flew = true
	else:
		y = 0.0
		up = 0.0
		var wet := Rules.PUDDLE_FRICTION_MULT if slippery(b.pos) else 1.0  # Monsoon Trumpet's rain
		velocity = velocity.move_toward(Vector2.ZERO, Rules.PUPPET_FC_FRICTION * wet * Rules.DT)
	b.pos = Vector3(at.x, y, at.y)
	b.vel = Vector3(velocity.x, up, velocity.y)


## Whether a lit bundle reaches the Boss: measured as a strike is, from the
## Boss's spot nearest it (Boss.aim_from) plus its hit_radius().
func _on_boss(sim: RoundSim, b: Firecracker) -> bool:
	var boss := sim.boss
	if boss == null or not boss.is_in() or b.pos.y > Rules.PUPPET_FC_BOSS_HEIGHT:
		return false
	boss.aim_from(Vector2(b.pos.x, b.pos.z))  # a Boss bigger than a point: its nearest spot
	var d := Vector2(b.pos.x - boss.pos.x, b.pos.z - boss.pos.z)
	return d.length() <= boss.hit_radius() + Rules.PUPPET_FC_RADIUS


## A bundle goes off at its spot: every grounded fighter within
## Rules.PUPPET_BURST_RADIUS is shoved straight out, and the spot is kept in
## `bursts` for the Boss.
func _burst(sim: RoundSim, b: Firecracker) -> void:
	var at := Vector3(b.pos.x, maxf(b.pos.y, 0.0), b.pos.z)
	bursts.append(at)
	sim.events.append({"t": "firecracker_burst", "id": b.id, "x": at.x, "y": at.y, "z": at.z,
		"r": Rules.PUPPET_BURST_RADIUS})
	var c := Vector2(at.x, at.z)
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if not f.is_in() or f.is_untouchable() or f.is_parrying() or f.state == Fighter.State.DODGE \
				or f.pos.y > Rules.SHOCK_MAX_HEIGHT:
			continue
		var d := Vector2(f.pos.x, f.pos.z) - c
		var reach := Rules.PUPPET_BURST_RADIUS + f.stat("radius")
		var dist := d.length()
		if dist > reach:
			continue
		var k := lerpf(1.0, Rules.PUPPET_BURST_FALLOFF, clampf(dist / reach, 0.0, 1.0))
		var speed := Rules.PUPPET_BURST_SPEED * k * f.wobble(Rules.SHOCK_LOW_BALANCE_BONUS) \
			* sim.twists.knock_mult() / f.stat("weight")
		speed = minf(speed, Rules.KNOCKBACK_SPEED_MAX)
		var n := d / dist if dist > 0.01 else f.facing
		f.drain_balance(Rules.PUPPET_BURST_DRAIN * k * (Rules.SIG_ARMOR_DRAIN_MULT if f.is_armored() else 1.0))
		f.launch(Vector3(n.x * speed, speed * Rules.PUPPET_BURST_LIFT, n.y * speed))


## A new bundle on a clear spot, if there is room for one, then the next due.
func _spawn(sim: RoundSim) -> void:
	var every := Rules.PUPPET_FC_RAGE_EVERY if boss_raging else Rules.PUPPET_FC_EVERY
	if bundles.size() >= Rules.PUPPET_FC_MAX:
		next_at = clock + _rng.randf_range(every.x, every.y)
		return
	var spot := _clear_spot(sim)
	if spot == Vector2.INF:
		next_at = clock + Rules.PUPPET_FC_RETRY
		return
	var b := Firecracker.new()
	b.id = Rules.PUPPET_FC_ID_BASE - _spawned % Rules.PUPPET_FC_ID_SPAN
	b.pos = Vector3(spot.x, 0.0, spot.y)
	_spawned += 1
	bundles.append(b)
	sim.events.append({"t": "firecracker_spawn", "id": b.id, "x": spot.x, "z": spot.y})
	next_at = clock + _rng.randf_range(every.x, every.y)


## A spot on the boards clear of fighters, the Boss and other bundles
## (Rules.PUPPET_FC_*), or Vector2.INF if none of the tries is.
func _clear_spot(sim: RoundSim) -> Vector2:
	var outer := sim.arena_radius - Rules.PUPPET_FC_RIM_INSET
	if outer <= Rules.PUPPET_FC_SPAWN_MIN:
		return Vector2.INF
	for k in Rules.PUPPET_FC_TRIES:
		var ang := _rng.randf() * TAU
		var r := lerpf(Rules.PUPPET_FC_SPAWN_MIN, outer, sqrt(_rng.randf()))
		var p := Vector2.from_angle(ang) * r
		if _is_clear(sim, p):
			return p
	return Vector2.INF


func _is_clear(sim: RoundSim, p: Vector2) -> bool:
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and Vector2(f.pos.x, f.pos.z).distance_to(p) < Rules.PUPPET_FC_CLEAR + f.stat("radius"):
			return false
	if sim.boss != null and sim.boss.is_in():
		sim.boss.aim_from(p)  # a Boss bigger than a point: its spot nearest p, as for a strike
		if Vector2(sim.boss.pos.x, sim.boss.pos.z).distance_to(p) < Rules.PUPPET_FC_CLEAR + sim.boss.hit_radius():
			return false
	for b: Firecracker in bundles:
		if Vector2(b.pos.x, b.pos.z).distance_to(p) < Rules.PUPPET_FC_CLEAR:
			return false
	return true


## Its velocity after one more tick of flight, untouched (Firecracker.land_vel).
func _next_vel(b: Firecracker) -> Vector3:
	var c := Firecracker.new()
	c.pos = b.pos
	c.vel = b.vel
	c.curve = b.curve
	c.curve_time = b.curve_time
	_fly(c)
	return c.vel


## Where a lit bundle will burst and when, if nothing strikes it again and it
## misses the Boss: its flight run on, tick by tick, on a scratch copy, by the
## very rules of _step_bundle (_fly, the fuse, landing, resting, the rim).
## Sets b.land and b.land_in (< 0: it drops past the rim unburst).
func predict(b: Firecracker, arena_radius: float) -> void:
	var c := Firecracker.new()
	c.pos = b.pos
	c.vel = b.vel
	c.curve = b.curve
	c.curve_time = b.curve_time
	c.flew = b.flew
	c.fuse = b.fuse
	c.state_time = b.state_time
	var t := 0.0
	for k in int(ceil(Rules.PUPPET_FC_FUSE / Rules.DT)) + 2:
		c.fuse -= Rules.DT
		c.state_time += Rules.DT
		t += Rules.DT
		_fly(c)
		if k == 0:
			b.land_vel = c.vel  # what its velocity will be next tick if nothing touches it
		if c.pos.y <= 0.0 and Vector2(c.pos.x, c.pos.z).length() > arena_radius:
			b.land = c.pos
			b.land_in = -1.0
			return
		var slow := Vector2(c.vel.x, c.vel.z).length() < Rules.PUPPET_FC_STOP_SPEED
		var landed := c.flew and c.pos.y <= 0.0
		var resting := not c.flew and c.pos.y <= 0.0 and slow and c.state_time > Rules.PUPPET_FC_REST_AFTER
		if landed or resting or c.fuse <= 0.0:
			break
	b.land = Vector3(c.pos.x, maxf(c.pos.y, 0.0), c.pos.z)
	b.land_in = t


## The lit bundles: [Firecracker, ...] (for bots and the Boss's bots).
func lit_bundles() -> Array[Firecracker]:
	var out: Array[Firecracker] = []
	for b: Firecracker in bundles:
		if b.lit:
			out.append(b)
	return out


# --- Sweeping curtains --------------------------------------------------------

func _step_curtain(sim: RoundSim) -> void:
	if boss_raging and not _was_raging:
		curtain_at = minf(curtain_at, clock + Rules.PUPPET_CURTAIN_RAGE_FIRST)  # the Rage: one soon
	_was_raging = boss_raging
	if curtain_sweep > 0.0:
		_sweep_curtain(sim)
		return
	if curtain_warn > 0.0:
		curtain_warn = maxf(0.0, curtain_warn - Rules.DT)
		if curtain_warn <= 0.0:
			curtain_sweep = Rules.PUPPET_CURTAIN_SWEEP
			curtain_shoved.clear()
			sim.events.append(_curtain_event("curtain_sweep", Rules.PUPPET_CURTAIN_SWEEP))
		return
	if clock >= curtain_at - 0.0001:
		_mark_curtain(sim)


## Marks the next lane: through a fighter the curtains' RNG picks, at an
## angle it picks; the curtain will sweep toward the centre.
func _mark_curtain(sim: RoundSim) -> void:
	var standing: Array[Fighter] = []
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in():
			standing.append(f)
	var pick := _curtain_rng.randf()
	var ang := _curtain_rng.randf() * TAU
	var side := 1.0 if _curtain_rng.randf() < 0.5 else -1.0
	curtain_n = Vector2.from_angle(ang)
	var omax := maxf(0.0, minf(Rules.PUPPET_CURTAIN_OFFSET_MAX,
		sim.arena_radius - Rules.PUPPET_CURTAIN_HALF_WIDTH - Rules.PUPPET_CURTAIN_RIM_INSET))
	curtain_o = 0.0
	if not standing.is_empty():
		var f := standing[mini(int(pick * standing.size()), standing.size() - 1)]
		curtain_o = clampf(Vector2(f.pos.x, f.pos.z).dot(curtain_n), -omax, omax)
	curtain_dir = -signf(curtain_o) if absf(curtain_o) > Rules.PUPPET_CURTAIN_MID else side
	curtain_warn = Rules.PUPPET_CURTAIN_WARN
	var every := Rules.PUPPET_CURTAIN_RAGE_EVERY if boss_raging else Rules.PUPPET_CURTAIN_EVERY
	curtain_at = clock + Rules.PUPPET_CURTAIN_WARN + Rules.PUPPET_CURTAIN_SWEEP \
		+ _curtain_rng.randf_range(every.x, every.y)
	sim.events.append(_curtain_event("curtain_warn", Rules.PUPPET_CURTAIN_WARN))


## The curtain's line now, as an offset along curtain_n: from the lane's
## start edge (0 swept) to its far edge (all swept).
func curtain_line() -> float:
	var done := 1.0 - curtain_sweep / Rules.PUPPET_CURTAIN_SWEEP if curtain_sweep > 0.0 else 0.0
	return curtain_o + curtain_dir * Rules.PUPPET_CURTAIN_HALF_WIDTH * (2.0 * done - 1.0)


## Whether this spot (x, z) is in the curtain's lane (plus margin either side).
func in_curtain_lane(p: Vector2, margin := 0.0) -> bool:
	return absf(p.dot(curtain_n) - curtain_o) <= Rules.PUPPET_CURTAIN_HALF_WIDTH + margin


func _sweep_curtain(sim: RoundSim) -> void:
	var was := curtain_line()
	curtain_sweep = maxf(0.0, curtain_sweep - Rules.DT)
	var now := curtain_o + curtain_dir * Rules.PUPPET_CURTAIN_HALF_WIDTH if curtain_sweep <= 0.0 else curtain_line()
	var lo := minf(was, now)
	var hi := maxf(was, now)
	var push := curtain_n * curtain_dir
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if curtain_shoved.has(id) or not f.is_in() or f.is_untouchable() or f.is_parrying() \
				or f.state == Fighter.State.DODGE or f.pos.y > Rules.SHOCK_MAX_HEIGHT:
			continue
		var p := Vector2(f.pos.x, f.pos.z)
		var r := f.stat("radius")
		var off := p.dot(curtain_n)
		if off < lo - r or off > hi + r or not in_curtain_lane(p, r):
			continue
		curtain_shoved.append(id)
		var way := push
		var radial := p.normalized() if p.length() > 0.01 else Vector2.ZERO
		if way.dot(radial) > 0.0:
			way -= radial * way.dot(radial)  # never outward: only along the rim
		var speed := Rules.PUPPET_CURTAIN_SPEED * f.wobble(Rules.SHOCK_LOW_BALANCE_BONUS) \
			* sim.twists.knock_mult() / f.stat("weight")
		speed = minf(speed, Rules.KNOCKBACK_SPEED_MAX) * way.length()
		way = way.normalized() if way.length() > 0.001 else Vector2.ZERO
		speed = minf(speed, _safe_speed(sim, f, p, way))
		f.drain_balance(Rules.PUPPET_CURTAIN_DRAIN * (Rules.SIG_ARMOR_DRAIN_MULT if f.is_armored() else 1.0))
		if speed >= Rules.KNOCKBACK_END_SPEED \
				and f.launch(Vector3(way.x * speed, speed * Rules.PUPPET_CURTAIN_LIFT, way.y * speed)):
			sim.events.append({"t": "curtain_shove", "id": id, "x": f.pos.x, "z": f.pos.z})


## The fastest shove along `way` from p after which fighter f still comes to a
## stop on the boards, PUPPET_CURTAIN_RIM_KEEP m plus its radius inside the
## rim (the rim it is crumbling to, if it is): the ground ahead along `way`
## (to that inner circle) must hold its hop (lifted PUPPET_CURTAIN_LIFT of the
## speed) and its slide (its own knockback friction, a puddle's while there is
## any rain puddle on the stage), with a tick of slack for each.
func _safe_speed(sim: RoundSim, f: Fighter, p: Vector2, way: Vector2) -> float:
	if way == Vector2.ZERO:
		return 0.0
	var rim := sim.arena_radius
	if sim.boss != null and sim.boss.floor_to > 0.0:
		rim = minf(rim, sim.boss.floor_to)  # the rim crumbling in: where it is going
	var keep := rim - Rules.PUPPET_CURTAIN_RIM_KEEP - f.stat("radius")
	var along := p.dot(way)
	var under := along * along - (p.length_squared() - keep * keep)
	if under <= 0.0:
		return 0.0
	var room := -along + sqrt(under)
	if room <= 0.0:
		return 0.0
	var friction := Rules.GROUND_FRICTION * f.mod("knockback_friction") * friction_mult(f.pos)
	if not puddles.is_empty():
		friction *= Rules.PUDDLE_FRICTION_MULT  # a rain puddle anywhere might lie on its way
	friction = maxf(friction, 0.01)
	# room = a v^2 + b v: the hop (2 lift v / g) and the slide (v^2 / 2 friction).
	var a := 2.0 * Rules.PUPPET_CURTAIN_LIFT / Rules.GRAVITY + 0.5 / friction
	var b := 2.0 * Rules.DT
	return (-b + sqrt(b * b + 4.0 * a * room)) / (2.0 * a)


func _curtain_event(kind: String, secs: float) -> Dictionary:
	return {"t": kind, "nx": curtain_n.x, "nz": curtain_n.y, "o": curtain_o, "d": curtain_dir,
		"w": Rules.PUPPET_CURTAIN_HALF_WIDTH, "s": secs}


# --- Bots ---------------------------------------------------------------------

## Step away from a lit bundle that would catch this spot in its burst, and
## out of a marked or sweeping curtain's lane (to its nearer side).
func bot_avoid(pos: Vector3) -> Vector2:
	var away := Vector2.ZERO
	var p := Vector2(pos.x, pos.z)
	if (curtain_warn > 0.0 or curtain_sweep > 0.0) \
			and in_curtain_lane(p, Rules.PUPPET_BOT_CURTAIN_MARGIN):
		var off := p.dot(curtain_n) - curtain_o
		var out := signf(off) if not is_zero_approx(off) else -curtain_dir
		var reach := Rules.PUPPET_CURTAIN_HALF_WIDTH + Rules.PUPPET_BOT_CURTAIN_MARGIN
		away += curtain_n * out * maxf(1.0 - absf(off) / reach, Rules.PUPPET_BOT_CURTAIN_MIN) * Rules.PUPPET_BOT_CURTAIN_AVOID
	for b: Firecracker in bundles:
		if not b.lit:
			continue
		var at := b.pos  # (b.land would be smarter, but the Nian's bot balance is tuned to this)
		var d := Vector2(pos.x - at.x, pos.z - at.z)
		var dist := d.length()
		var reach := Rules.PUPPET_BURST_RADIUS + Rules.PUPPET_BOT_AVOID_MARGIN
		if dist < reach:
			var n := d / dist if dist > 0.01 else Vector2(0, 1)
			away += n * (1.0 - dist / reach) * Rules.PUPPET_BOT_AVOID
	return away


# --- Sync ---------------------------------------------------------------------

const SYNC_HEAD := 7
const SYNC_BUNDLE := 10

## [boss raging (0/1), curtain mark left, sweep left, lane normal x, z, its
## offset, sweep way (+1/-1), then per bundle: id, x, y, z, lit (0/1), fuse
## left, where it will burst x, y, z, and in how many seconds (< 0: it falls)].
func to_array() -> Array:
	var out: Array = [1 if boss_raging else 0, curtain_warn, curtain_sweep, curtain_n.x, curtain_n.y,
		curtain_o, curtain_dir]
	for b: Firecracker in bundles:
		out.append_array([b.id, b.pos.x, b.pos.y, b.pos.z, 1 if b.lit else 0, b.fuse,
			b.land.x, b.land.y, b.land.z, b.land_in])
	return out


func apply_array(a: Array) -> void:
	boss_raging = a.size() > 0 and int(a[0]) != 0
	if a.size() >= SYNC_HEAD:
		curtain_warn = float(a[1])
		curtain_sweep = float(a[2])
		curtain_n = Vector2(float(a[3]), float(a[4]))
		curtain_o = float(a[5])
		curtain_dir = float(a[6])
	var keep: Dictionary = {}
	for b: Firecracker in bundles:
		keep[b.id] = b
	bundles.clear()
	for i in range(SYNC_HEAD, a.size() - SYNC_BUNDLE + 1, SYNC_BUNDLE):
		var id := int(a[i])
		var b: Firecracker = keep.get(id, null)
		if b == null:
			b = Firecracker.new()
			b.id = id
		b.pos = Vector3(float(a[i + 1]), float(a[i + 2]), float(a[i + 3]))
		b.lit = int(a[i + 4]) != 0
		b.fuse = float(a[i + 5])
		b.land = Vector3(float(a[i + 6]), float(a[i + 7]), float(a[i + 8]))
		b.land_in = float(a[i + 9])
		bundles.append(b)
