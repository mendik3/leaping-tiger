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


func _init() -> void:
	_rng.seed = Rules.PUPPET_FC_SEED


## Seeds where and when bundles appear; MatchSim does it from the Match's seed.
func seed_with(value: int) -> void:
	_rng.seed = value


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
	if clock >= next_at - 0.0001:
		_spawn(sim)
	for b: Firecracker in bundles:
		b.hit_this_tick = false
		b.pinned = false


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


## The lit bundles: [Firecracker, ...] (for bots and the Boss's bots).
func lit_bundles() -> Array[Firecracker]:
	var out: Array[Firecracker] = []
	for b: Firecracker in bundles:
		if b.lit:
			out.append(b)
	return out


# --- Bots ---------------------------------------------------------------------

## Step away from a lit bundle that would catch this spot in its burst.
func bot_avoid(pos: Vector3) -> Vector2:
	var away := Vector2.ZERO
	for b: Firecracker in bundles:
		if not b.lit:
			continue
		var d := Vector2(pos.x - b.pos.x, pos.z - b.pos.z)
		var dist := d.length()
		var reach := Rules.PUPPET_BURST_RADIUS + Rules.PUPPET_BOT_AVOID_MARGIN
		if dist < reach:
			var n := d / dist if dist > 0.01 else Vector2(0, 1)
			away += n * (1.0 - dist / reach) * Rules.PUPPET_BOT_AVOID
	return away


# --- Sync ---------------------------------------------------------------------

## [boss raging (0/1), then per bundle: id, x, y, z, lit (0/1), fuse left].
func to_array() -> Array:
	var out: Array = [1 if boss_raging else 0]
	for b: Firecracker in bundles:
		out.append_array([b.id, b.pos.x, b.pos.y, b.pos.z, 1 if b.lit else 0, b.fuse])
	return out


func apply_array(a: Array) -> void:
	boss_raging = a.size() > 0 and int(a[0]) != 0
	var keep: Dictionary = {}
	for b: Firecracker in bundles:
		keep[b.id] = b
	bundles.clear()
	for i in range(1, a.size() - 5, 6):
		var id := int(a[i])
		var b: Firecracker = keep.get(id, null)
		if b == null:
			b = Firecracker.new()
			b.id = id
		b.pos = Vector3(float(a[i + 1]), float(a[i + 2]), float(a[i + 3]))
		b.lit = int(a[i + 4]) != 0
		b.fuse = float(a[i + 5])
		bundles.append(b)
