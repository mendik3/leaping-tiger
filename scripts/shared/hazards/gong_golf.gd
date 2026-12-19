class_name GongGolf
extends Hazard
## The Gongball pitch (glossary: Gongball): the ball, the two gongs, the
## score and the match clock. Walls behind the gongs stop fighters and the
## ball; the sideline rail turns only the ball back, so fighters knocked over
## it are rung out and return beside their own gong. A goal stops the clock:
## the gong rings (celebrate), then everyone is set back on their kickoff spots
## and held (kickoff) before play goes on. When the clock runs out the team
## ahead wins; level, the next goal wins (Golden gong, RoundSim.sudden_death).
## Team 0 (Red) defends the gong at -x, team 1 (Jade) the one at +x.

var ball := GongBall.new()
var score: Array = [0, 0]  ## goals by team
var match_clock: float = 0.0  ## seconds of play, stopped while the gong rings and at kickoff
var celebrate: float = 0.0  ## seconds left of the gong ringing after a goal
var kickoff: float = 0.0  ## seconds left that everyone is held on their kickoff spot
var kicker: int = Rules.NO_TEAM  ## the team kicking off (the one that conceded)
## Fighter id -> its kickoff spot, in spawn order (RoundSim.setup).
var kickoff_spots: Dictionary = {}
## The fighter carrying the ball (NOBODY: none) and how, in its Signature:
## "horn" (Rhino), "pouch" (Kangaroo), "feet" (Mouse), "umbrella" (Duck), or
## "dribble": anyone's held dribble, the dribble button held with a slow ball at its feet (_take_dribble).
var holder: int = NOBODY
var hold_kind: String = ""
var hold_time: float = 0.0  ## seconds the current carry has lasted
## The fighter whose carry just ran out (Rules.GONG_*_CARRY_TIME) and the
## seconds left before its Signature can pick the ball up again.
var dropped_by: int = NOBODY
var regrab: float = 0.0
## Seconds left that a held Parry cannot take the ball: it just came in fast
## and bounced off a fighter (Rules.GONG_DRIBBLE_HOLD_SETTLE). A real trap
## settles it at once.
var wild: float = 0.0

const NOBODY := GongBall.TARGET_ID  ## no fighter has this id


func _init() -> void:
	ball.lofts = true


## Remembers where each fighter started: its spot at every kickoff.
func begin(sim: RoundSim) -> void:
	for id: int in sim.fighters:
		kickoff_spots[id] = (sim.fighters[id] as Fighter).pos


## Whether play is held this tick: fighters stand on their kickoff spots.
func holds_play() -> bool:
	return kickoff > 0.0


## The ball while it is in play: not while the gong rings or at kickoff.
## attacker: the fighter about to strike; its own strikes pass a ball it
## carries (except at its feet, which it shoots off).
func live_ball(attacker: int = NOBODY) -> GongBall:
	if celebrate > 0.0 or kickoff > 0.0:
		return null
	if attacker != NOBODY and attacker == holder and hold_kind != "feet" and hold_kind != "dribble":
		return null
	return ball


## Movement hook: a fighter with the loose ball at its feet walks slower
## (Rules.GONG_DRIBBLE_MOVE_MULT). Not in Golf-Fu, whose balls are hit, not
## dribbled, nor for a Signature carrying the ball.
func move_mult(pos: Vector3) -> float:
	if self is GolfFu or holder != NOBODY or live_ball() == null:
		return 1.0
	if absf(ball.pos.y - pos.y) > Rules.PROP_CONTACT_HEIGHT:
		return 1.0
	var off := Vector2(ball.pos.x - pos.x, ball.pos.z - pos.z)
	return Rules.GONG_DRIBBLE_MOVE_MULT if off.length() < Rules.GONG_DRIBBLE_REACH else 1.0


## Movement hook: a fighter holding the dribble button walks at
## Rules.GONG_DRIBBLE_HOLD_MOVE_MULT of its speed, ball or not (Fighter then also
## skips its sprint and a Signature's speed boost), so keeping it down to wait
## for the ball costs pace. Not while the ball is dead, nor in Golf-Fu.
func hold_move_mult(_f: Fighter, dribble_held: bool) -> float:
	if self is GolfFu or not dribble_held or live_ball() == null:
		return 1.0
	return Rules.GONG_DRIBBLE_HOLD_MOVE_MULT


## Whether this fighter is dribbling the ball with the dribble button held.
func dribbling(id: int) -> bool:
	return holder == id and hold_kind == "dribble"


func time_left() -> float:
	return maxf(0.0, Rules.GONG_MATCH_TIME - match_clock)


## Where a rung-out fighter of this team comes back: in front of its own gong.
static func respawn_spot(team: int) -> Vector3:
	return Vector3((2 * team - 1) * (Rules.GONG_FIELD_HALF.x - Rules.GONG_RESPAWN_IN), 0.0, 0.0)


## The x of the gong this team defends.
static func own_gong_x(team: int) -> float:
	return (2 * team - 1) * Rules.GONG_FIELD_HALF.x


## The pitch is a rectangle; past a sideline there is no floor.
func floor_radius(direction: Vector2, arena_radius: float) -> float:
	if direction.is_zero_approx():
		return arena_radius
	var x := INF if is_zero_approx(direction.x) else Rules.GONG_FIELD_HALF.x / absf(direction.x)
	var z := INF if is_zero_approx(direction.y) else Rules.GONG_FIELD_HALF.y / absf(direction.y)
	return minf(x, z)


## Only the end walls are solid to fighters.
func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var half := Rules.GONG_FIELD_HALF.x - radius
	return Vector3(clampf(pos.x, -half, half), pos.y, pos.z)


func round_step(sim: RoundSim) -> void:
	if kickoff > 0.0:
		kickoff -= Rules.DT
		if kickoff <= 0.0:
			kickoff = 0.0
			sim.events.append({"t": "gong_kickoff"})
		return
	if celebrate > 0.0:
		celebrate -= Rules.DT
		if celebrate <= 0.0:
			celebrate = 0.0
			_set_kickoff(sim)
		return
	match_clock += Rules.DT
	ball.state_time += Rules.DT
	wild = maxf(0.0, wild - Rules.DT)
	_signature_ball(sim)
	if ball.pinned:
		ball.pos = _confined(ball.pos)
		if _carried_in(sim):
			return
	else:
		if not ball.hit_this_tick:
			_touches(sim)
		_roll(sim)
	ball.pinned = false
	ball.hit_this_tick = false
	if sim.phase != RoundSim.Phase.FIGHT or celebrate > 0.0:
		return
	if match_clock >= Rules.GONG_MATCH_TIME - 0.0001 and not sim.sudden_death:
		if int(score[0]) != int(score[1]):
			sim.win_gong(0 if int(score[0]) > int(score[1]) else 1)
		else:
			sim.sudden_death = true
			sim.events.append({"t": "sudden_death"})


## Fighters touching the ball: one in its trap window (a dribble press) or its
## Parry window heads a ball in the air along its aim or traps a lower one
## coming in at its feet; anyone else dribbles it on.
## A standing Hair Clone decoy is solid: the ball bounces off it.
func _touches(sim: RoundSim) -> void:
	for owner: int in sim.clones:
		var c: Dictionary = sim.clones[owner]
		if not bool(c["up"]) or not sim.fighters.has(owner) or ball.pos.y > Rules.PROP_CONTACT_HEIGHT:
			continue
		var at: Vector3 = c["pos"]
		var off := Vector2(ball.pos.x - at.x, ball.pos.z - at.z)
		var contact := Rules.GONG_BALL_RADIUS + (sim.fighters[owner] as Fighter).stat("radius")
		var flat := Vector2(ball.vel.x, ball.vel.z)
		if off.length() < contact and flat.dot(off) < 0.0:
			var n := off.normalized() if off.length() > 0.01 else -flat.normalized()
			flat = flat.bounce(n) * Rules.GONG_WALL_BOUNCE
			ball.vel = Vector3(flat.x, ball.vel.y, flat.y)
			sim.events.append({"t": "gong_ball_hit", "by": owner, "x": ball.pos.x, "z": ball.pos.z, "sig": "clone"})
	for f: Fighter in sim.fighters.values():
		if not f.is_in() or f.cutting or f.state == Fighter.State.FLASH_CUT_RECOVERY or f.is_hidden() or f.is_burrowed():
			continue
		var offset := Vector2(ball.pos.x - f.pos.x, ball.pos.z - f.pos.z)
		var contact := Rules.GONG_BALL_RADIUS + f.stat("radius")
		var above := ball.pos.y - f.pos.y
		var catching := f.is_trapping() or f.is_parrying()
		if catching and above >= Rules.GONG_HEADER_FROM and above <= Rules.GONG_HEADER_HEIGHT \
				and offset.length() < contact + Rules.GONG_TRAP_REACH:
			_header(sim, f)
			return
		# Only a ball coming in is trapped: a press on a ball already under
		# control neither moves it nor counts as a successful trap or Parry.
		var coming := -Vector2(ball.vel.x, ball.vel.z).dot(offset.normalized()) if offset.length() > 0.01 else 0.0
		if catching and above >= -Rules.SWING_MAX_HEIGHT_DIFF and above <= Rules.GONG_TRAP_HEIGHT \
				and offset.length() < contact + Rules.GONG_TRAP_REACH and coming >= Rules.GONG_TRAP_MIN_CLOSING:
			_trap(sim, f)
			return
		if above > Rules.PROP_CONTACT_HEIGHT and above < Rules.GONG_BODY_BLOCK_HEIGHT and offset.length() < contact:
			_body_block(sim, f, offset)
			continue
		if absf(f.pos.y - ball.pos.y) > Rules.PROP_CONTACT_HEIGHT or offset.length() >= contact:
			continue
		var dir := offset.normalized() if offset != Vector2.ZERO else f.facing
		var run := f.walk_vel
		var target := Rules.GONG_DRIBBLE_SPEED
		var carrying := run.dot(dir) > 0.0
		if carrying:
			# Running into it: carry it along the run, a longer touch when sprinting.
			# Measured against its own walking top speed this tick (slowed or not by
			# the dribble), so a full-speed walk never reads as a sprint.
			var sprinting := run.length() > f.walk_top * lerpf(1.0, Rules.SPRINT_MOVE_MULT, Rules.GONG_SPRINT_AT)
			# Along the run, drawn back toward the runner's line: close control.
			var ahead := run.normalized()
			var lateral := offset - ahead * offset.dot(ahead)
			dir = (ahead - lateral * Rules.GONG_DRIBBLE_CENTER).normalized()
			target = maxf(target, run.length() + (Rules.GONG_DRIBBLE_SPRINT_PUSH if sprinting else Rules.GONG_DRIBBLE_PUSH))
		var velocity := Vector2(ball.vel.x, ball.vel.z)
		var push := target - velocity.dot(dir)
		if push <= 0.0:
			continue
		if -velocity.dot(dir) > Rules.GONG_DRIBBLE_HOLD_CATCH:
			wild = Rules.GONG_DRIBBLE_HOLD_SETTLE  # a shot bouncing off a body is no gift to a held Parry
		if carrying:
			velocity = dir * target  # the touch sets its roll: no leftover sideways drift
		else:
			velocity = (velocity + dir * push).limit_length(Rules.PROP_SPEED_MAX)
		ball.vel.x = velocity.x
		ball.vel.z = velocity.y
		ball.curve_time = 0.0
		ball.state_time = 0.0  # a new touch (a frog's tongue lets go of it)


## A ball in the air flying into a fighter's body (below
## GONG_BODY_BLOCK_HEIGHT) bounces off it and drops: lobs can be stood in.
func _body_block(sim: RoundSim, f: Fighter, offset: Vector2) -> void:
	var flat := Vector2(ball.vel.x, ball.vel.z)
	if flat.dot(offset) >= 0.0:
		return  # already leaving the body
	var n := offset.normalized() if offset.length() > 0.01 else -flat.normalized()
	flat = flat.bounce(n) * Rules.GONG_BODY_BLOCK_KEEP
	ball.vel = Vector3(flat.x, minf(ball.vel.y, 0.0), flat.y)
	ball.curve_time = 0.0
	ball.state_time = 0.0  # a new touch (a frog's tongue lets go of it)
	wild = Rules.GONG_DRIBBLE_HOLD_SETTLE
	sim.events.append({"t": "gong_ball_hit", "by": f.id, "x": ball.pos.x, "z": ball.pos.z, "sig": "block"})


## A ball carried (held in place) into the mouth of a gong scores.
func _carried_in(sim: RoundSim) -> bool:
	var line := Rules.GONG_FIELD_HALF.x - Rules.GONG_BALL_RADIUS - 0.02
	if absf(ball.pos.x) < line or absf(ball.pos.z) > Rules.GONG_GOAL_HALF_WIDTH or ball.pos.y > Rules.GONG_GOAL_HEIGHT:
		return false
	_goal(sim, 1 if ball.pos.x < 0.0 else 0, Vector3(signf(ball.pos.x) * line, ball.pos.y, ball.pos.z))
	ball.pinned = false
	ball.hit_this_tick = false
	return true


func _trap(sim: RoundSim, f: Fighter) -> void:
	var at := Vector2(f.pos.x, f.pos.z) + f.facing * (f.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.GONG_CARRY_GAP)
	var kept := Vector2(ball.vel.x, ball.vel.z) * Rules.GONG_TRAP_KEEP
	ball.pos = _confined(Vector3(at.x, 0.0, at.y))
	ball.vel = Vector3(kept.x, 0.0, kept.y)
	ball.curve_time = 0.0
	ball.state_time = 0.0  # a new touch (a frog's tongue lets go of it)
	wild = 0.0  # trapped dead: holding on dribbles it away
	_caught(f)
	sim.events.append({"t": "gong_trap", "by": f.id, "x": ball.pos.x, "z": ball.pos.z})


## A trap (dribble press) or Parry that caught the ball: a Parry counts as a
## successful one; a trap window just closes, with no cooldown.
func _caught(f: Fighter) -> void:
	if f.is_parrying():
		f.parry_succeeded()
	else:
		f.trap_succeeded()


## A trap or Parry meeting a ball in the air heads it along the fighter's aim.
func _header(sim: RoundSim, f: Fighter) -> void:
	_let_go()
	var aim := f.facing.normalized() if not f.facing.is_zero_approx() else Vector2(-signf(f.pos.x), 0.0)
	ball.launch(Vector3(aim.x, 0.0, aim.y) * Rules.GONG_HEADER_SPEED + Vector3.UP * Rules.GONG_HEADER_LIFT)
	_caught(f)
	sim.events.append({"t": "gong_header", "by": f.id, "x": ball.pos.x, "z": ball.pos.z})


func _roll(sim: RoundSim) -> void:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	var at := Vector2(ball.pos.x, ball.pos.z)
	var velocity := ball.bent(Rules.DT)
	var next := at + velocity * Rules.DT
	if absf(next.x) >= half.x and absf(next.x) > absf(at.x) and not is_zero_approx(velocity.x):
		var end := signf(next.x) * half.x
		var at_line := at.lerp(next, (end - at.x) / (next.x - at.x))
		if absf(at_line.y) <= Rules.GONG_GOAL_HALF_WIDTH and ball.pos.y <= Rules.GONG_GOAL_HEIGHT:
			_goal(sim, 1 if end < 0.0 else 0, Vector3(end, ball.pos.y, at_line.y))
			return
		next.x = end
		velocity.x *= -Rules.GONG_WALL_BOUNCE
	if absf(next.y) > half.y:
		next.y = clampf(next.y, -half.y, half.y)
		if velocity.y * next.y > 0.0:
			velocity.y *= -Rules.GONG_WALL_BOUNCE
	var up := ball.vel.y - Rules.GRAVITY * Rules.DT
	var y := ball.pos.y + up * Rules.DT
	if y <= 0.0:
		y = 0.0
		if ball.pos.y > 0.0:  # landing: the harder the fall, the more pace it loses
			var hard := clampf(-up / Rules.GONG_LOB_LIFT, 0.0, 1.0)
			velocity *= lerpf(1.0, Rules.GONG_LAND_KEEP, hard * hard)  # small hops barely slow it
		up = -up * Rules.GONG_BALL_BOUNCE if up < -Rules.GONG_BALL_HOP_MIN / Rules.GONG_BALL_BOUNCE else 0.0
		if is_zero_approx(up):
			var wet := Rules.PUDDLE_FRICTION_MULT if slippery(ball.pos) else 1.0  # Monsoon Trumpet's rain
			velocity = velocity.move_toward(Vector2.ZERO, Rules.GONG_BALL_FRICTION * wet * Rules.DT)
	ball.pos = Vector3(next.x, y, next.y)
	ball.vel = Vector3(velocity.x, up, velocity.y)


func _goal(sim: RoundSim, team: int, at: Vector3) -> void:
	_let_go()
	ball.pos = at
	ball.vel = Vector3.ZERO
	ball.curve_time = 0.0
	score[team] = int(score[team]) + 1
	kicker = 1 - team
	sim.events.append({"t": "gong_goal", "team": team, "x": at.x, "z": at.z, "score": score.duplicate()})
	if sim.sudden_death:
		sim.win_gong(team)
	else:
		celebrate = Rules.GONG_CELEBRATE_TIME


## Everyone back on their kickoff spot, the ball on the centre spot, and the
## team that conceded with its front fighter up at the ball.
func _set_kickoff(sim: RoundSim) -> void:
	_let_go()
	sim.projectiles.clear()  # nothing thrown in the celebration flies on after the hold
	sim.music_notes.clear()
	ball.pos = Vector3.ZERO
	ball.vel = Vector3.ZERO
	ball.curve_time = 0.0
	ball.state = Fighter.State.NORMAL
	wild = 0.0
	var front_done := false
	for id: int in kickoff_spots:
		if sim.gone.has(id) or not sim.fighters.has(id):
			continue
		var team := int(sim.teams.get(id, 0))
		var spot: Vector3 = kickoff_spots[id]
		if team == kicker and not front_done:
			front_done = true
			spot = Vector3((2 * team - 1) * Rules.GONG_KICKOFF_GAP, 0.0, 0.0)
		var cooldown := (sim.fighters[id] as Fighter).sig_cooldown
		sim.respawn(id, spot, false)
		var f: Fighter = sim.fighters[id]
		f.sig_cooldown = cooldown
		f.respawn_protection = 0.0
		f.facing = Vector2(-signf(spot.x), 0.0) if not is_zero_approx(spot.x) else f.facing
	kickoff = Rules.GONG_KICKOFF_TIME
	sim.events.append({"t": "gong_set", "team": kicker})


# --- Each Signature's way with the ball ----------------------------------------

## Runs after every fighter's move this tick: a carried ball follows its
## carrier, and each Signature that touched the ball this tick does its thing
## (Rules.GONG_HORN_REACH and the rest). Strikes that already reached the ball
## this tick are overridden by the Signature's own shot.
func _signature_ball(sim: RoundSim) -> void:
	if holder != NOBODY:
		var h: Fighter = sim.fighters.get(holder)
		if h == null or not h.is_in() or h.state == Fighter.State.KNOCKBACK or (ball.hit_this_tick and not ball.pinned) \
				or not _still_carrying(h):
			if hold_kind == "dribble" and h != null and h.prev_dribble:
				# Lost, not let go (a strike, a hit, its own shot, a Dodge): no
				# taking it straight back while the button is still held.
				dropped_by = holder
				regrab = Rules.GONG_DRIBBLE_REGRAB_TIME
			_let_go()
		else:
			hold_time += Rules.DT
			if hold_time > _carry_limit() + 0.0001:
				dropped_by = holder
				regrab = Rules.GONG_REGRAB_TIME
				_let_go()  # it rolls or drops on with its carrier's motion
	regrab = maxf(0.0, regrab - Rules.DT)
	for f: Fighter in sim.fighters.values():
		if not f.is_in() or f.state == Fighter.State.KNOCKBACK:
			continue
		var s := f.signature()
		match f.sig_kind():
			"dash":
				if s.has("stomp_range"):
					_iron_wall(sim, f, s)
			"strike":
				if s.has("puddle_at") and f.sig_impact:
					_trumpet(sim, f, s)
			"bounce":
				if f.bounce_landed >= 0:
					_pounce(sim, f, s)
			"flurry":
				_pouch(sim, f, s)
			"dance":
				if f.is_dancing():
					_dance(sim, f)
			"burrow":
				if f.sig_impact and _near(f, float(s["range"])):
					_kick(sim, f, Vector3.UP * Rules.GONG_CHORD_POP.y + _ahead(f, Rules.GONG_CHORD_POP.x))
			"buff":
				if bool(s.get("cheese", false)):
					_scurry(f)
			"flap":
				if bool(s.get("glide", false)):
					_glide(sim, f)
	if holder == NOBODY and not ball.hit_this_tick and wild <= 0.0 and not (self is GolfFu):
		_take_dribble(sim)
	if holder != NOBODY:
		_carry(sim.fighters[holder] as Fighter)


## How long a carry of this kind may last; INF: as long as the move does.
func _carry_limit() -> float:
	match hold_kind:
		"feet":
			return Rules.GONG_FEET_CARRY_TIME
		"umbrella":
			return Rules.GONG_UMBRELLA_CARRY_TIME
	return INF


## Whether f's carry ran out a moment ago, so it cannot scoop the ball up again yet.
func _regrab_blocked(f: Fighter) -> bool:
	return f.id == dropped_by and regrab > 0.0


## The held dribble's take: of the fighters that may take the loose ball
## (_may_dribble), the nearest to it does (the first in spawn order on a tie),
## unless an opponent of it on its feet is nearer: a ball at an opponent's feet
## is won by a strike, not by holding a button.
func _take_dribble(sim: RoundSim) -> void:
	var best: Fighter = null
	var best_d := INF
	for f: Fighter in sim.fighters.values():
		var d := _flat_to_ball(f).length()
		if d < best_d and _may_dribble(f):
			best = f
			best_d = d
	if best == null:
		return
	for o: Fighter in sim.fighters.values():
		if o != best and o.is_in() and o.state != Fighter.State.KNOCKBACK and not o.is_hidden() and not o.is_burrowed() \
				and not sim.is_ally(best, o) and _flat_to_ball(o).length() < best_d:
			return
	_hold(best, "dribble")
	sim.events.append({"t": "gong_dribble", "by": best.id, "x": ball.pos.x, "z": ball.pos.z})


## Whether f, holding the dribble button, may take the loose ball: on its feet,
## not just robbed of it (GONG_DRIBBLE_REGRAB_TIME), with the ball on the ground
## right at its feet (within Rules.GONG_DRIBBLE_HOLD_REACH of its edge) and
## moving no faster than GONG_DRIBBLE_HOLD_CATCH against it. Any other ball needs
## a timed press. A hold begun while it could not act takes once it can.
func _may_dribble(f: Fighter) -> bool:
	if not f.prev_dribble or f.state != Fighter.State.NORMAL or f.is_hidden() or f.is_burrowed() \
			or f.pos.y > Rules.PROP_CONTACT_HEIGHT or _regrab_blocked(f):
		return false
	if ball.pos.y > Rules.PROP_CONTACT_HEIGHT or not _near(f, f.stat("radius") + Rules.GONG_DRIBBLE_HOLD_REACH):
		return false
	return (Vector2(ball.vel.x, ball.vel.z) - f.walk_vel).length() <= Rules.GONG_DRIBBLE_HOLD_CATCH


func _still_carrying(f: Fighter) -> bool:
	match hold_kind:
		"dribble":
			return f.prev_dribble and (f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING)
		"feet":
			return f.sig_buff > 0.0 and (f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING)
	return f.state == Fighter.State.SIGNATURE


func _iron_wall(sim: RoundSim, f: Fighter, s: Dictionary) -> void:
	if f.state != Fighter.State.SIGNATURE:
		return
	if f.is_stomping():
		if f.sig_impact and (holder == f.id or _near(f, float(s["stomp_range"]))):
			_kick(sim, f, _ahead(f, Rules.GONG_STOMP_LOB.x) + Vector3.UP * Rules.GONG_STOMP_LOB.y)
	elif holder == NOBODY and not ball.hit_this_tick and _in_front(f, Rules.GONG_HORN_REACH):
		_hold(f, "horn")


func _trumpet(sim: RoundSim, f: Fighter, s: Dictionary) -> void:
	var d := _flat_to_ball(f)
	if d.length() > Rules.GONG_TRUMPET_RANGE + Rules.GONG_BALL_RADIUS or ball.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
		return
	if d.length() > 0.01 and absf(rad_to_deg(f.facing.angle_to(d))) > float(s["arc"]) * 0.5:
		return
	_kick(sim, f, _ahead(f, Rules.GONG_TRUMPET_SPEED))


func _pounce(sim: RoundSim, f: Fighter, s: Dictionary) -> void:
	var hops: Array = s["hops"]
	var i := f.bounce_landed
	if not _near(f, float((hops[i] as Dictionary)["range"])):
		return
	var v := Rules.GONG_POUNCE_VOLLEY if i == hops.size() - 1 else Rules.GONG_POUNCE_POP
	_kick(sim, f, _ahead(f, v.x) + Vector3.UP * v.y)


func _pouch(sim: RoundSim, f: Fighter, s: Dictionary) -> void:
	if f.state != Fighter.State.SIGNATURE:
		return
	var blows: Array = s["blows"]
	if f.flurry_blow == blows.size() - 1:
		var kick: Dictionary = blows[f.flurry_blow]
		if holder == f.id or _near(f, float(kick["range"])):
			_kick(sim, f, _ahead(f, Rules.GONG_POUCH_KICK.x) + Vector3.UP * Rules.GONG_POUCH_KICK.y)
	elif holder == NOBODY and not ball.hit_this_tick and f.state_time < float((blows.back() as Dictionary)["at"]) \
			and f.pos.y < Rules.GONG_POUCH_HEIGHT and _in_front(f, Rules.GONG_POUCH_REACH):
		# Pocketed on the ground: in the crouch, or as the bound lands on it.
		_hold(f, "pouch")


func _dance(sim: RoundSim, f: Fighter) -> void:
	var d := _flat_to_ball(f)
	if d.length() > f.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.GONG_DANCE_PAD or ball.pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
		return
	var out := d.normalized() if d.length() > 0.01 else f.facing
	if Vector2(ball.vel.x, ball.vel.z).dot(out) > Rules.GONG_DANCE_SPEED * Rules.GONG_DANCE_LEAVING:
		return  # already spun off
	var dir := (out + f.facing).normalized() if (out + f.facing).length() > 0.1 else out
	_kick(sim, f, Vector3(dir.x, 0.0, dir.y) * Rules.GONG_DANCE_SPEED)
	ball.curve = Rules.GONG_CURVE * Rules.GONG_DANCE_CURVE
	ball.curve_time = Rules.GONG_CURVE_TIME


## Not with the dribble button held: then the held dribble has the ball, at its own slower
## walk, so the two never stack.
func _scurry(f: Fighter) -> void:
	if holder == NOBODY and f.sig_buff > 0.0 and not ball.hit_this_tick and not _regrab_blocked(f) and not f.prev_dribble \
			and (f.state == Fighter.State.NORMAL or f.state == Fighter.State.CHARGING) \
			and _near(f, f.stat("radius") + Rules.GONG_GLUE_REACH) and ball.pos.y < Rules.PROP_CONTACT_HEIGHT:
		_hold(f, "feet")


func _glide(sim: RoundSim, f: Fighter) -> void:
	if f.sig_impact:
		if holder == f.id or _near(f, Rules.UMBRELLA_WHACK_RANGE):
			_kick(sim, f, _ahead(f, Rules.GONG_UMBRELLA_DROP.x) + Vector3.UP * Rules.GONG_UMBRELLA_DROP.y)
	elif holder == NOBODY and not ball.hit_this_tick and not _regrab_blocked(f) and f.state == Fighter.State.SIGNATURE and f.is_gliding() \
			and _flat_to_ball(f).length() < Rules.GONG_UMBRELLA_REACH \
			and ball.pos.y <= f.pos.y + Rules.GONG_UMBRELLA_HANG.x:
		_hold(f, "umbrella")


## Puts a carried ball where its carrier holds it, moving with it.
func _carry(f: Fighter) -> void:
	var r := f.stat("radius") + Rules.GONG_BALL_RADIUS
	var dir := f.facing
	var y := 0.0
	var moving := Vector2(f.vel.x, f.vel.z)
	match hold_kind:
		"horn":
			y = Rules.GONG_HORN_HEIGHT
		"pouch":
			r = f.stat("radius") + Rules.GONG_BALL_RADIUS * 0.5
			y = f.pos.y + Rules.GONG_POUCH_HEIGHT  # rides the bound in the pouch
		"feet":
			moving = f.walk_vel
			if moving.length_squared() > 0.01:
				dir = moving.normalized()
		"umbrella":
			r = Rules.GONG_UMBRELLA_HANG.x
			y = maxf(0.0, f.pos.y - Rules.GONG_UMBRELLA_HANG.y)
		"dribble":
			_dribble(f)
			return
	var at := Vector2(f.pos.x, f.pos.z) + dir * (r + Rules.GONG_CARRY_GAP)
	ball.pos = Vector3(at.x, y, at.y)
	ball.vel = Vector3(moving.x, 0.0, moving.y)
	ball.curve_time = 0.0
	ball.pinned = true


## The held dribble: the ball rolls at the fighter's feet, ahead along its walk
## (standing, along its aim). It swings round to a new heading at
## GONG_DRIBBLE_HOLD_TURN rad/s and settles to the feet at GONG_DRIBBLE_HOLD_PULL
## m/s, so taking it and turning with it never jump. Its velocity is the
## walk's, so let go it rolls on with the fighter (the look spins it by how it
## moved).
func _dribble(f: Fighter) -> void:
	var r := f.stat("radius") + Rules.GONG_BALL_RADIUS + Rules.GONG_CARRY_GAP
	var want := f.walk_vel.normalized() if f.walk_vel.length_squared() > 0.01 else f.facing
	var rel := _flat_to_ball(f)
	var dir := rel.normalized() if rel.length() > 0.01 else want
	var turn := dir.angle_to(want)
	dir = dir.rotated(clampf(turn, -Rules.GONG_DRIBBLE_HOLD_TURN * Rules.DT, Rules.GONG_DRIBBLE_HOLD_TURN * Rules.DT))
	var dist := move_toward(rel.length(), r, Rules.GONG_DRIBBLE_HOLD_PULL * Rules.DT)
	var at := Vector2(f.pos.x, f.pos.z) + dir * dist
	ball.pos = _confined(Vector3(at.x, 0.0, at.y))
	ball.vel = Vector3(f.walk_vel.x, 0.0, f.walk_vel.y)
	ball.curve_time = 0.0
	ball.pinned = true


func _hold(f: Fighter, kind: String) -> void:
	holder = f.id
	hold_kind = kind
	hold_time = 0.0
	ball.state = Fighter.State.NORMAL


func _let_go() -> void:
	holder = NOBODY
	hold_kind = ""


## The Signature's own shot: the ball leaves at exactly this velocity.
func _kick(sim: RoundSim, f: Fighter, velocity: Vector3) -> void:
	_let_go()  # whoever carried it, the shot takes it
	ball.vel = velocity
	var flat := Vector2(ball.vel.x, ball.vel.z).limit_length(Rules.GONG_SIG_SHOT_MAX)
	ball.vel.x = flat.x
	ball.vel.z = flat.y
	ball.state = Fighter.State.KNOCKBACK
	ball.state_time = 0.0
	ball.pinned = false
	ball.hit_this_tick = true
	ball.curve = 0.0
	ball.curve_time = 0.0
	sim.events.append({"t": "gong_ball_hit", "by": f.id, "x": ball.pos.x, "z": ball.pos.z, "sig": f.sig_kind()})


func _flat_to_ball(f: Fighter) -> Vector2:
	return Vector2(ball.pos.x - f.pos.x, ball.pos.z - f.pos.z)


func _ahead(f: Fighter, speed: float) -> Vector3:
	return Vector3(f.facing.x, 0.0, f.facing.y) * speed


## Whether the ball is within reach (m, from the fighter's middle, to the
## ball's edge) and at about its height.
func _near(f: Fighter, reach: float) -> bool:
	return _flat_to_ball(f).length() <= reach + Rules.GONG_BALL_RADIUS \
		and absf(ball.pos.y - f.pos.y) <= Rules.SWING_MAX_HEIGHT_DIFF


## Whether the ball is in front of the fighter, within reach of its edge, low.
func _in_front(f: Fighter, reach: float) -> bool:
	var d := _flat_to_ball(f)
	return d.length() <= f.stat("radius") + Rules.GONG_BALL_RADIUS + reach and d.dot(f.facing) > 0.0 \
		and ball.pos.y < Rules.GONG_PICKUP_HEIGHT


## Keeps the ball inside the rails and end walls.
func _confined(pos: Vector3) -> Vector3:
	var half := Rules.GONG_FIELD_HALF - Vector2.ONE * Rules.GONG_BALL_RADIUS
	return Vector3(clampf(pos.x, -half.x, half.x), pos.y, clampf(pos.z, -half.y, half.y))


## The client's view: the ball, then the score and the match_clock.
func to_array() -> Array:
	return [ball.pos.x, ball.pos.z, ball.vel.x, ball.vel.z, ball.pos.y,
		int(score[0]), int(score[1]), match_clock, celebrate, kickoff, kicker, holder, hold_kind]


func apply_array(a: Array) -> void:
	if a.size() < 4:
		return
	ball.pos = Vector3(a[0], float(a[4]) if a.size() > 4 else 0.0, a[1])
	ball.vel = Vector3(a[2], 0.0, a[3])
	if a.size() > 10:
		score = [int(a[5]), int(a[6])]
		match_clock = float(a[7])
		celebrate = float(a[8])
		kickoff = float(a[9])
		kicker = int(a[10])
	if a.size() > 12:
		holder = int(a[11])
		hold_kind = String(a[12])
