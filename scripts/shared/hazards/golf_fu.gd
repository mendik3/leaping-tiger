class_name GolfFu
extends GongGolf
## A race to the cup. Every fighter is active from kickoff and plays their own ball.
## The hole engine is split into modules in scripts/shared/hazards/golf_fu/
## (docs/golf-fu-engine.md): GolfFuPath (data and centreline), GolfFuFloor
## (the floor interface), GolfFuWalls, GolfFuSolids, GolfFuFurniture,
## GolfFuBall, GolfFuSight (bots) and the gimmick families (GolfFuGimmick).
## This file keeps the state, the Round, the fighters and the hooks.

var balls: Dictionary = {}  ## fighter id -> GongBall
var slots: Dictionary = {}
var strokes: Dictionary = {}
var _skipping_cup: Dictionary = {}
var holed := false
## fight_time at the last round_step: Risers and Sliders move on it, so the
## movement hooks stay pure functions of hazard state.
var clock := 0.0
## Dunk (Rules.GOLF_FU_DUNK_TIME): fighter id -> [fight_time its ball was
## lost, whether it sinks in a lost-ball zone (else it falls into the void)].
var lost: Dictionary = {}
## Fighter id -> the spot (x, z) its ball was last struck from on the floor
## (its tee spot before that): where a lost ball comes back.
var struck_from: Dictionary = {}
## Fighter id -> where it went off the floor: the last spot (x, z) over the
## floor it stood on, or flew over since it last stood: where it comes back
## after a Ring-out (return_spot).
var footing: Dictionary = {}
## Fighter ids that have left the floor (over the void, falling or hanging)
## since they last stood on it: flying on over another leg is not footing.
var _left_floor: Dictionary = {}
## Fighter id -> how long it has stood on its feet on the floor so far (s).
var _stood: Dictionary = {}
## Fighter id -> how far along the path its footing is (winding holes).
var _footing_s: Dictionary = {}
## This hole's gimmick families (GolfFuGimmick), one per data key it uses, in
## GolfFuGimmicks.families order: their state is the hole's.
var gimmicks: Array = []
## Fighter ids that struck their own ball since the last round_step (in
## order): their families' struck() hooks run then, before the balls roll.
var _struck: Array[int] = []
## Fighter id -> how many times its ball has been moved somewhere else (a
## Dunk, a trap lantern's throw-back, the dragon mouth, a boat drop): the
## client plays "your ball went HERE" once per rise (docs/golf-fu-course.md).
var relocations: Dictionary = {}


func layout() -> Dictionary:
	return course(arena_id)


func begin(sim: RoundSim) -> void:
	var spec := layout()
	var tee: Vector2 = spec["tee"]
	var cup: Vector2 = spec["cup"]
	var count := sim.fighters.size()
	# Balls side by side across the way the hole heads off the tee.
	var across := Vector2(0, 1)
	var ahead := tee.direction_to(cup) if not tee.is_equal_approx(cup) else Vector2.RIGHT
	var room := 2.0 * (Rules.GOLF_FU_HALF.y - Rules.GOLF_FU_TEE_RAIL)
	# Who stands where: the Round's tee order (the front row rotates each hole).
	var line: Array[Fighter] = []
	for id: int in sim.tee_line():
		line.append(sim.fighters[id])
	var row_gap := 0.0
	for f: Fighter in line:
		row_gap = maxf(row_gap, strike_reach(f) + f.stat("radius"))
	if winds(spec):
		ahead = heading_at(tee)
		across = Vector2(-ahead.y, ahead.x)
		# The narrowest the fairway gets from just behind the tee to past a
		# second row, so a tee on a taper still fits.
		var s_tee := float(path_nearest(spec, tee)[1])
		var narrowest := INF
		var s := s_tee - 2.5
		while s <= s_tee + 2.0 * (row_gap + Rules.GOLF_FU_TEE_MARGIN) + 2.5:
			narrowest = minf(narrowest, width_at(spec, s))
			s += 0.5
		room = 2.0 * (narrowest - Rules.GOLF_FU_TEE_RAIL)
	# One line if it fits; three or four golfers on a tee too narrow for them
	# stand in two rows instead (alternately; the second row a strike's reach
	# further on), each row spaced the same way.
	var rows := 1
	if count >= 3 and _row_offsets(line).back() > room:
		rows = 2
	var spots: Array[Vector2] = []  # per slot: (across, along)
	spots.resize(count)
	for row in rows:
		var members: Array[Fighter] = []
		var slots_in_row: Array[int] = []
		for i in count:
			if i % rows == row:
				members.append(line[i])
				slots_in_row.append(i)
		if members.is_empty():
			continue
		var offsets := _row_offsets(members)
		var span: float = offsets.back()
		var squeeze := minf(1.0, room / span) if span > 0.0 else 1.0  # closer, still side by side
		# The row's centre, kept GOLF_FU_TEE_RAIL inside the rails.
		var centre := 0.0
		if not winds(spec):
			var edge := Rules.GOLF_FU_HALF.y - Rules.GOLF_FU_TEE_RAIL - span * squeeze * 0.5
			centre = clampf(tee.y, -edge, edge) - tee.y
		for k in members.size():
			spots[slots_in_row[k]] = Vector2(centre + (offsets[k] - span * 0.5) * squeeze,
				row * (row_gap + Rules.GOLF_FU_TEE_MARGIN))
	for id: int in sim.fighters:
		var slot := balls.size()
		var shot := GongBall.new()
		shot.id = -2 - slot  # outside player IDs, bot IDs and the Gongball's ball's ID
		var place := line.find(sim.fighters[id])
		var at := tee + across * spots[place].x + ahead * spots[place].y
		shot.pos = Vector3(at.x, 0, at.y)
		balls[id] = shot
		slots[id] = slot
		strokes[id] = 0
		struck_from[id] = at
		var f: Fighter = sim.fighters[id]
		f.pos = spawn_near_ball(id, f.stat("radius"), ahead)
		_take_footing(spec, id, Vector2(f.pos.x, f.pos.z))
		f.facing = ahead if winds(spec) else Vector2(f.pos.x, f.pos.z).direction_to(cup)
	_start_gimmicks(sim)


## Where each golfer in a row stands across it, the first at 0: every
## neighbour just out of the other's reach (GOLF_FU_TEE_MARGIN).
static func _row_offsets(members: Array[Fighter]) -> Array[float]:
	var offsets: Array[float] = []
	for i in members.size():
		var at := 0.0
		if i > 0:
			var a := members[i - 1]
			var b := members[i]
			at = offsets[-1] + maxf(strike_reach(a) + b.stat("radius"), strike_reach(b) + a.stat("radius")) + Rules.GOLF_FU_TEE_MARGIN
		offsets.append(at)
	return offsets


## How far from its centre this fighter's furthest strike lands on a rival's
## edge: a full-charge spun Swing or its longest-reaching Combo hit.
static func strike_reach(f: Fighter) -> float:
	var reach := f.stat("reach") * Rules.SPIN_REACH_MULT
	for n in range(1, Rules.combo_hits(f.animal) + 1):
		var hit := Rules.combo_hit(f.animal, n)
		reach = maxf(reach, float(hit["range"]) + float(hit.get("step", 0.0)))
	return reach


func ball_for(id: int) -> GongBall:
	return balls.get(id)


## The fighter whose ball this is (-1: none).
func owner_of(shot: GongBall) -> int:
	for id: int in balls:
		if balls[id] == shot:
			return id
	return -1


func ball_by_target(id: int) -> GongBall:
	for shot: GongBall in balls.values():
		if shot.id == id:
			return shot
	return null


## heading: the way to stand behind the ball along (zero: the hole's way on
## from the ball). The tee line passes one shared heading, so the line keeps
## its spacing.
func spawn_near_ball(id: int, radius: float, heading := Vector2.ZERO) -> Vector3:
	var shot := ball_for(id)
	var at := Vector2(shot.pos.x, shot.pos.z)
	var spec := layout()
	if winds(spec):
		# Behind the ball the way the path comes from, well inside the rails.
		var spot := at - (heading_at(at) if heading.is_zero_approx() else heading) * 2.0
		spot = _inset(spec, spot, radius + 0.75)
		return resolve_solid(Vector3(spot.x, 0, spot.y), radius)
	var cup: Vector2 = spec["cup"]
	var way := heading if not heading.is_zero_approx() else (at.direction_to(cup) if not at.is_equal_approx(cup) else Vector2.RIGHT)
	var behind := at - way * 2.0
	var half := Rules.GOLF_FU_HALF - Vector2.ONE * (radius + 0.75)
	behind = behind.clamp(-half, half)
	return resolve_solid(Vector3(behind.x, 0, behind.y), radius)


## A winding hole's spot moved in toward the centreline until it is `keep`
## m inside the edge (or onto the centreline, where the fairway is narrower).
static func _inset(spec: Dictionary, spot: Vector2, keep: float) -> Vector2:
	var near := path_nearest(spec, spot)
	var point: Vector2 = near[0]
	var limit := maxf(0.0, width_at(spec, float(near[1])) - keep)
	if spot.distance_to(point) > limit:
		spot = point + point.direction_to(spot) * limit
	return spot


## Where a rung-out fighter comes back: on the last floor it stood on (not
## where its fall ended: a fighter knocked across the void past another leg
## comes back on the leg it went off), moved in Rules.GOLF_FU_RESPAWN_EDGE m
## past its radius from the edge, back along the path out of any lost-ball
## zone, and clear of anything solid.
func return_spot(id: int, radius: float) -> Vector3:
	var spec := layout()
	var keep := radius + Rules.GOLF_FU_RESPAWN_EDGE
	var shot := ball_for(id)
	var spot: Vector2 = footing.get(id, Vector2(shot.pos.x, shot.pos.z) if shot != null else spec["tee"])
	if winds(spec):
		spot = _inset(spec, spot, keep)
		var pc := path_coords(spec, spot)
		var tries := 0
		while in_lost(spec, spot) and tries < Rules.GOLF_FU_RESPAWN_TRIES:
			pc.x -= Rules.GOLF_FU_RESPAWN_STEP_BACK
			spot = _inset(spec, path_point(spec, pc.x, pc.y), keep)
			tries += 1
	else:
		var half := Rules.GOLF_FU_HALF - Vector2.ONE * keep
		spot = spot.clamp(-half, half)
	var pos := resolve_solid(Vector3(spot.x, 0, spot.y), radius)
	if not on_floor(Vector2(pos.x, pos.z), Rules.GOLF_FU_HALF.y, radius):
		var back := Vector2(pos.x, pos.z)
		if winds(spec):
			back = path_nearest(spec, back)[0]
		else:
			back = back.clamp(-Rules.GOLF_FU_HALF + Vector2.ONE * keep, Rules.GOLF_FU_HALF - Vector2.ONE * keep)
		pos = resolve_solid(resolve_solid(Vector3(back.x, 0, back.y), radius), radius)
	# Back on its feet here: the flight that rang it out is over, and the
	# Leg-skip guard measures from here (on a Bridge its progress had gone on
	# with it past the entry end it comes back at: no second Ring-out).
	var at := Vector2(pos.x, pos.z)
	footing[id] = at
	_footing_s[id] = progress_at(at)
	_left_floor.erase(id)
	_sanctioned.erase(id)
	return pos


func leave(id: int) -> void:
	balls.erase(id)
	_skipping_cup.erase(id)
	lost.erase(id)
	struck_from.erase(id)
	footing.erase(id)
	_left_floor.erase(id)
	_stood.erase(id)
	_footing_s.erase(id)
	_sanctioned.erase(id)
	_struck.erase(id)
	relocations.erase(id)
	for g: GolfFuGimmick in gimmicks:
		g.leave(id)


## A fighter struck its own ball (RoundSim): one more stroke, and the spot it
## was struck from, if on the floor, is where it comes back after a Dunk.
func stroke(id: int) -> void:
	var shot := ball_for(id)
	if shot != null:
		strokes[id] = int(strokes[id]) + 1
		var at := Vector2(shot.pos.x, shot.pos.z)
		if not lost.has(id) and on_floor(at, Rules.GOLF_FU_HALF.y) and not in_lost(layout(), at):
			struck_from[id] = GolfFuFloor.footing_spot(self, layout(), at) if winds(layout()) else at
		if not gimmicks.is_empty():
			_struck.append(id)  # the families hear of it before the ball rolls (round_step)


## Whether this fighter's ball is lost (a Dunk) and waiting to come back: it
## cannot be struck meanwhile.
func is_lost(id: int) -> bool:
	if lost.has(id):
		return true
	for g: GolfFuGimmick in gimmicks:
		if g.ball_hidden(self, id):
			return true  # riding inside a trap lantern or the dragon
	return false


# --- The floor (GolfFuFloor) --------------------------------------------------

## The straight strip's rim (a winding hole overrides every floor test below).
func floor_radius(direction: Vector2, arena_radius: float) -> float:
	if direction.is_zero_approx():
		return arena_radius
	var x := INF if is_zero_approx(direction.x) else Rules.GOLF_FU_HALF.x / absf(direction.x)
	var z := INF if is_zero_approx(direction.y) else Rules.GOLF_FU_HALF.y / absf(direction.y)
	return minf(x, z)


## A winding hole's floor (GolfFuFloor): the band within its half-width of
## the centreline, or any floor piece (a Bridge).
func on_floor(pos: Vector2, arena_radius: float, margin := 0.0) -> bool:
	var spec := layout()
	if not winds(spec):
		return super.on_floor(pos, arena_radius, margin)
	return GolfFuFloor.room(self, spec, pos) >= margin


func floor_inward(pos: Vector2, arena_radius: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.floor_inward(pos, arena_radius)
	var toward := (GolfFuFloor.region(self, spec, pos)[2] as Vector2) - pos
	return toward.normalized() if toward.length() > 0.01 else Vector2.ZERO


func under_floor(pos: Vector2, arena_radius: float) -> bool:
	var spec := layout()
	if not winds(spec):
		return super.under_floor(pos, arena_radius)
	return GolfFuFloor.room(self, spec, pos) >= 0.0


## Out from the nearest axis point (the centreline, or a piece's middle
## line): back toward it is back onto the floor.
func rim_outward(pos: Vector2, arena_radius: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.rim_outward(pos, arena_radius)
	return (pos - (GolfFuFloor.region(self, spec, pos)[2] as Vector2)).normalized()


func ledge_spot(pos: Vector2, arena_radius: float, gap: float) -> Vector2:
	var spec := layout()
	if not winds(spec):
		return super.ledge_spot(pos, arena_radius, gap)
	var which := GolfFuFloor.region(self, spec, pos)
	var point: Vector2 = which[2]
	return point + (pos - point).normalized() * (float(which[3]) + gap)


## How high the floor is drawn here, and the ground balls roll on.
func ground_height(pos: Vector3) -> float:
	return floor_height(Vector2(pos.x, pos.z))


func floor_height(at: Vector2) -> float:
	return GolfFuFloor.height(self, layout(), at)


func floor_slope(at: Vector2) -> Vector2:
	return GolfFuFloor.slope(self, layout(), at)


## How far along the hole this spot is (m): its path progress
## (GolfFuFloor.progress), or on the straight strip how far toward the cup.
func progress_at(at: Vector2) -> float:
	var spec := layout()
	if winds(spec):
		return GolfFuFloor.progress(self, spec, at)
	var tee: Vector2 = spec["tee"]
	var cup: Vector2 = spec["cup"]
	return (at - tee).dot(tee.direction_to(cup))


# --- Fighters' movement hooks -------------------------------------------------

## Pushes a fighter out of every solid (GolfFuSolids) near its feet's height,
## then holds it on its side of any wall (GolfFuWalls), at any height.
func resolve_solid(pos: Vector3, radius: float) -> Vector3:
	var flat := Vector2(pos.x, pos.z)
	if absf(pos.y) <= Rules.SWING_MAX_HEIGHT_DIFF:
		flat = GolfFuSolids.push_out(solids(clock), flat, pos.y, radius, Rules.GOLF_FU_RISER_STEP)
	var spec := layout()
	if winds(spec):
		flat = GolfFuWalls.hold(spec, flat, radius)
	for g: GolfFuGimmick in gimmicks:
		flat = g.hold(self, flat, pos.y, radius)
	return Vector3(flat.x, pos.y, flat.y)


## A Smash flies over the walls, and one that comes back down on the floor
## is rung out where it lands (Hazard.smash_flies_through): a Smash always
## rings out, and its fighter comes back at the footing it was Smashed from
## (round_step keeps it through the flight), never further along.
func smash_flies_through() -> bool:
	return true


func blocks_swing(from: Vector3, to: Vector3) -> bool:
	return GolfFuSolids.blocks_line(solids(clock), Vector2(from.x, from.z), Vector2(to.x, to.z), Rules.GOLF_FU_BLOCK_HEIGHT)


## A slope drifts fighters downhill (Hazard.drift), past a little grip; and
## every gimmick family may add its own drift.
func drift(pos: Vector3) -> Vector2:
	var out := Vector2.ZERO
	var grad := floor_slope(Vector2(pos.x, pos.z))
	var steep := grad.length()
	if steep > Rules.GOLF_FU_SLOPE_GRIP:
		out = -grad / steep * (steep - Rules.GOLF_FU_SLOPE_GRIP) * Rules.GOLF_FU_SLOPE_DRIFT
	for g: GolfFuGimmick in gimmicks:
		out += g.fighter_drift(self, pos)
	return out


func move_mult(pos: Vector3) -> float:
	var m := 1.0
	for g: GolfFuGimmick in gimmicks:
		m *= g.move_mult(self, pos)
	return m


func friction_mult(pos: Vector3) -> float:
	var m := 1.0
	for g: GolfFuGimmick in gimmicks:
		m *= g.friction_mult(self, pos)
	return m


## The surface inputs, per fighter, from the gimmick families.
func walk_mult(id: int, pos: Vector3) -> float:
	var m := 1.0
	for g: GolfFuGimmick in gimmicks:
		m *= g.walk_mult(self, id, pos)
	return m


func sprint_ok(id: int, pos: Vector3) -> bool:
	for g: GolfFuGimmick in gimmicks:
		if not g.sprint_ok(self, id, pos):
			return false
	return true


func grip(id: int, pos: Vector3) -> float:
	var out := 0.0
	for g: GolfFuGimmick in gimmicks:
		var k := g.grip(self, id, pos)
		if k > 0.0:
			out = k if out <= 0.0 else minf(out, k)
	return out


# --- Bots (BotBrain asks; GolfFuGimmick's bot hooks) ---------------------------

## Floor pieces bot `id` should keep off now (every family's say).
func bot_keep_off(id: int, at: Vector2, rivals: Array) -> Array:
	var out := []
	for g: GolfFuGimmick in gimmicks:
		out.append_array(g.bot_keep_off(self, id, at, rivals))
	return out


## Where bot `id` walks instead of `to` (the first family with a say).
func bot_goal(id: int, at: Vector2, to: Vector2) -> Vector2:
	for g: GolfFuGimmick in gimmicks:
		var there := g.bot_goal(self, id, at, to)
		if there != to:
			return there
	return to


## The families' say on bot `id`'s shot (GolfFuGimmick.bot_shot): {"wait":
## true} (with its "still", if it asks the bot to stand still) if any holds
## it, else the first "aim", "charge" and "speed" given, unless a later
## family's say is "paced" (a striker's pace or moment through its arms):
## that one's aim and charge win. "timed" if any timed it
## (Rules.golf_fu_bot_lead). Each family is asked about the shot as it
## stands so far (a floor's softened charge), so a striker times the shot
## really played.
func bot_shot(id: int, ball: Vector2, aim: Vector2, charge: float) -> Dictionary:
	var out := {}
	for g: GolfFuGimmick in gimmicks:
		var say := g.bot_shot(self, id, ball, out.get("aim", aim), out.get("charge", charge))
		if bool(say.get("wait", false)):
			return {"wait": true, "still": bool(say.get("still", false))}
		var paced := bool(say.get("paced", false))
		for k: String in ["aim", "charge", "speed"]:
			if say.has(k) and (paced or not out.has(k)):
				out[k] = say[k]
		if paced and say.has("charge"):
			out.erase("speed")  # (the striker's charge is the shot played)
		if bool(say.get("timed", false)):
			out["timed"] = true
	return out


## Where bot plays its ball at `ball` to instead of `goal` (every family in turn).
func bot_target(ball: Vector2, goal: Vector2) -> Vector2:
	for g: GolfFuGimmick in gimmicks:
		goal = g.bot_target(self, ball, goal)
	return goal


## A Swing bot `id` at `at` should make now at something not its ball ({}: none).
func bot_swing(id: int, at: Vector2) -> Dictionary:
	for g: GolfFuGimmick in gimmicks:
		var say := g.bot_swing(self, id, at)
		if not say.is_empty():
			return say
	return {}


# --- Solids and gimmick families ------------------------------------------------

## Everything solid on the course at time t (GolfFuSolids): the furniture,
## the wall segments and every gimmick family's.
func solids(t: float) -> Array:
	var out := []
	var spec := layout()
	GolfFuFurniture.solids(spec, t, out)
	GolfFuWalls.solids(spec, out)
	for g: GolfFuGimmick in gimmicks:
		g.solids(self, t, out)
	return out


## Where the cup is now: the hole's, unless a gimmick family moves it
## (GolfFuGimmick.cup_at).
func cup() -> Vector2:
	var at: Vector2 = layout()["cup"]
	for g: GolfFuGimmick in gimmicks:
		at = g.cup_at(self, at)
	return at


## A ball bounced off a solid (GolfFuBall.roll): its owner family hears.
func bumped(sim: RoundSim, id: int, shot: GongBall, solid: Array, speed: float) -> void:
	var owner := String(solid[GolfFuSolids.OWNER])
	if owner != "":
		var g := family(owner)
		if g != null:
			g.ball_bumped(self, sim, id, shot, solid, speed)


## Whether a rail turns this ball back (GolfFuBall.confine): unless a family
## lets it over.
func rail_holds(sim: RoundSim, id: int, shot: GongBall, out: Vector2) -> bool:
	for g: GolfFuGimmick in gimmicks:
		if not g.rail_hit(self, sim, id, shot, out):
			return false
	return true


## by's move swept the ground (Hazard.swept): every family hears. Each
## family's parts struck come back keyed "<family key>:<its index>", so
## they never mix.
func swept(sim: RoundSim, by: Fighter, reach: float, half_arc_deg: float, width: float,
		cuts: int, skip: Dictionary = {}) -> Dictionary:
	var out := {}
	for g: GolfFuGimmick in gimmicks:
		var prefix := g.key + ":"
		var own := {}
		for k: Variant in skip:
			if k is String and String(k).begins_with(prefix):
				own[String(k).trim_prefix(prefix).to_int()] = true
		var hit := g.swept(self, sim, by, reach, half_arc_deg, width, cuts, own)
		for k: Variant in hit:
			out[prefix + str(k)] = true
	return out


## This hole's gimmick family for a data key, or null.
func family(key: String) -> GolfFuGimmick:
	for g: GolfFuGimmick in gimmicks:
		if g.key == key:
			return g
	return null


## The gimmick families' multiplier on the felt's rolling drag here.
func ball_drag_mult(at: Vector2) -> float:
	var m := 1.0
	for g: GolfFuGimmick in gimmicks:
		m *= g.ball_drag_mult(self, at)
	return m


## Extra rolling drag on a ball here from the gimmick families.
func ball_drag(at: Vector2) -> float:
	var drag := 0.0
	for g: GolfFuGimmick in gimmicks:
		drag += g.ball_drag(self, at)
	return drag


func _start_gimmicks(sim: RoundSim) -> void:
	gimmicks = GolfFuGimmicks.families(Rules.golf_fu_hole(arena_id))
	for g: GolfFuGimmick in gimmicks:
		g.setup(self, sim)


## The index of the highest Riser whose top covers this spot at time t, or -1.
func riser_under(at: Vector2, t: float) -> int:
	return GolfFuFurniture.riser_under(layout(), at, t)


# --- The Round -----------------------------------------------------------------

func round_step(sim: RoundSim) -> void:
	var winner := RoundSim.NO_WINNER
	var first := INF
	clock = sim.fight_time
	var spec := layout()
	for id in _struck:
		var hit := ball_for(id)
		if hit != null:
			for g: GolfFuGimmick in gimmicks:
				g.struck(self, sim, id, hit)
	_struck.clear()
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		var at := Vector2(f.pos.x, f.pos.z)
		if not (f.is_in() and f.state != Fighter.State.LEDGE and f.pos.y > -0.001 and on_floor(at, Rules.GOLF_FU_HALF.y)):
			_left_floor[id] = true  # over the void, falling or hanging off the edge
			_stood.erase(id)
			if not f.is_in():
				_sanctioned.erase(id)  # a sanctioned flight that ended in a Ring-out is over
			continue
		if f.pos.y < 0.001 and _left_floor.has(id) and _skipped(sim, f, spec, at):
			continue  # came down on another Leg: a Ring-out
		if f.pos.y < 0.001 and f.state != Fighter.State.KNOCKBACK:
			# On its feet: once it has stood a moment, this is its footing.
			_stood[id] = float(_stood.get(id, 0.0)) + Rules.DT
			if float(_stood[id]) >= Rules.GOLF_FU_FOOTING_STAND - 0.0001 and _take_footing(spec, id, at):
				_left_floor.erase(id)
		else:
			# Knocked along or through the air: still over the floor it went
			# off from only until it first leaves it. A Smashed fighter keeps
			# the footing it was Smashed from, however far along it flies (a
			# Smash never moves anyone on).
			_stood.erase(id)
			if f.smash_out:
				# Its first tick in the air: the spot it was Smashed from (back
				# along its flight) is its footing, however briefly it stood there.
				if f.state_time <= Rules.DT + 0.0001:
					var from := at - Vector2(f.vel.x, f.vel.z) * f.state_time
					if on_floor(from, Rules.GOLF_FU_HALF.y):
						_take_footing(spec, id, from)
			elif not _left_floor.has(id):
				_take_footing(spec, id, at)
	for g: GolfFuGimmick in gimmicks:
		g.round_step(self, sim)
	var hole := cup()
	var now := solids(clock)
	for id: int in balls:
		var shot: GongBall = balls[id]
		shot.state_time += Rules.DT
		if lost.has(id):
			GolfFuBall.while_lost(self, sim, id, shot)
		elif shot.pinned:
			shot.pos = resolve_solid(shot.pos, Rules.GONG_BALL_RADIUS)
			GolfFuBall.confine(self, shot, true, sim, id)
		elif not _ball_step(sim, id, shot):
			var entry := GolfFuBall.roll(self, sim, id, shot, hole, now)
			if entry < first:
				first = entry
				winner = id
			elif entry == INF:
				for g: GolfFuGimmick in gimmicks:
					if not lost.has(id):
						g.after_roll(self, sim, id, shot)
				var at := Vector2(shot.pos.x, shot.pos.z)
				if lost.has(id):
					pass
				elif bool(spec["void_edges"]) and shot.pos.y < 0.0 and not on_floor(at, Rules.GOLF_FU_HALF.y):
					dunk(sim, id, shot, false)  # down into the void
				elif shot.pos.y <= 0.001 and in_lost(spec, at):
					dunk(sim, id, shot, true)  # into a lost-ball zone
		shot.pinned = false
		shot.hit_this_tick = false
	if winner != RoundSim.NO_WINNER:
		var shot := ball_for(winner)
		shot.pos = Vector3(hole.x, 0.0, hole.y)
		shot.vel = Vector3.ZERO
		holed = true
		sim.events.append({"t": "golf_fu_cup", "id": winner, "strokes": strokes[winner], "holed": true})
		sim.finish_hole(winner)



## Whether a gimmick family moved this ball itself this tick (GolfFuGimmick.ball_step).
func _ball_step(sim: RoundSim, id: int, shot: GongBall) -> bool:
	for g: GolfFuGimmick in gimmicks:
		if g.ball_step(self, sim, id, shot):
			return true
	return false


## Takes this spot as fighter id's footing (GolfFuFloor: not on a Bridge),
## unless it is further along the
## path than it could have walked from the last one (another leg, reached
## across the void): Rules.GOLF_FU_FOOTING_STRETCH and _SLACK.
func _take_footing(spec: Dictionary, id: int, at: Vector2) -> bool:
	if winds(spec):
		var s := progress_at(at)
		var k := GolfFuFloor.piece_under(self, spec, at)
		if k >= 0 and not bool((spec["floors"][k] as Dictionary)["footing"]):
			# On a Bridge: its footing stays at the end it stepped on from,
			# its progress goes on with it.
			_footing_s[id] = s
			return true
		if footing.has(id) and _footing_s.has(id):
			var walked := at.distance_to(footing[id] as Vector2)
			if absf(s - float(_footing_s[id])) > walked * Rules.GOLF_FU_FOOTING_STRETCH + Rules.GOLF_FU_FOOTING_SLACK:
				return false
		_footing_s[id] = s
	footing[id] = at
	return true


## Fighter id's ball is being moved somewhere else (a Dunk, a throw-back, a
## ride): one more relocation (relocations).
func relocated(id: int) -> void:
	relocations[id] = int(relocations.get(id, 0)) + 1


## A ball is lost (a Dunk, GolfFuBall.dunk): sinking in a lost-ball zone, or
## falling into the void.
func dunk(sim: RoundSim, id: int, shot: GongBall, sinking: bool) -> void:
	GolfFuBall.dunk(self, sim, id, shot, sinking)


func _dunk(sim: RoundSim, id: int, shot: GongBall, sinking: bool) -> void:
	dunk(sim, id, shot, sinking)


func to_array() -> Array:
	var view := []
	for id: int in balls:
		var shot := ball_for(id)
		view.append([id, slots[id], shot.pos.x, shot.pos.y, shot.pos.z, int(relocations.get(id, 0))])
	if not gimmicks.is_empty():
		# The gimmick families' own view state, last, in their order.
		var families: Array = ["g"]
		for g: GolfFuGimmick in gimmicks:
			families.append(g.to_array())
		view.append(families)
	return view


func apply_array(view: Array) -> void:
	var seen := {}
	for entry: Array in view:
		if entry.size() > 0 and entry[0] is String:
			if gimmicks.is_empty():
				gimmicks = GolfFuGimmicks.families(Rules.golf_fu_hole(arena_id))
			for k in mini(gimmicks.size(), entry.size() - 1):
				(gimmicks[k] as GolfFuGimmick).apply_array(entry[k + 1])
			continue
		var id := int(entry[0])
		seen[id] = true
		if not balls.has(id):
			balls[id] = GongBall.new()
		slots[id] = int(entry[1])
		var shot := ball_for(id)
		shot.id = -2 - int(slots[id])
		shot.pos = Vector3(entry[2], entry[3], entry[4])
		if entry.size() > 5:
			relocations[id] = int(entry[5])
	for id: int in balls.keys():
		if not seen.has(id):
			balls.erase(id)


# --- The hole's data and path (GolfFuPath and the other modules) -------------
# Forwarders, so callers keep using GolfFu.<name>: new code may call the
# modules directly.

const LINE_STEP := GolfFuSight.LINE_STEP
const SIGHT_STEP := GolfFuSight.SIGHT_STEP


static func winds(spec: Dictionary) -> bool:
	return GolfFuPath.winds(spec)


static func course(id: String) -> Dictionary:
	return GolfFuPath.course(id)


static func width_at(spec: Dictionary, s: float) -> float:
	return GolfFuPath.width_at(spec, s)


static func widest(spec: Dictionary) -> float:
	return GolfFuPath.widest(spec)


## How far inside the floor's edge this spot is (the fixed floor: the band
## and any floor pieces; m, below 0: off it).
static func edge_room(spec: Dictionary, at: Vector2) -> float:
	return GolfFuFloor.room(null, spec, at)


static func path_point(spec: Dictionary, s: float, across: float) -> Vector2:
	return GolfFuPath.path_point(spec, s, across)


static func path_coords(spec: Dictionary, at: Vector2) -> Vector2:
	return GolfFuPath.path_coords(spec, at)


static func railed(spec: Dictionary, s: float, side: float) -> bool:
	return GolfFuPath.railed(spec, s, side)


static func in_sand(spec: Dictionary, at: Vector2) -> bool:
	return GolfFuFurniture.in_sand(spec, at)


static func in_lost(spec: Dictionary, at: Vector2, margin := 0.0) -> bool:
	return GolfFuFurniture.in_lost(spec, at, margin)


static func has_lost_zones(spec: Dictionary) -> bool:
	return GolfFuFurniture.has_lost_zones(spec)


static func near_open_edge(spec: Dictionary, at: Vector2, room: float) -> bool:
	return GolfFuSight.near_open_edge(spec, at, room)


static func _shape(spec: Dictionary) -> Dictionary:
	return GolfFuPath._shape(spec)


static func path_nearest(spec: Dictionary, at: Vector2) -> Array:
	return GolfFuPath.path_nearest(spec, at)


static func path_distance(spec: Dictionary, at: Vector2) -> float:
	return GolfFuPath.path_distance(spec, at)


static func path_at(spec: Dictionary, s: float) -> Array:
	return GolfFuPath.path_at(spec, s)


static func path_length(spec: Dictionary) -> float:
	return GolfFuPath.path_length(spec)


static func path_height(spec: Dictionary, s: float) -> Vector2:
	return GolfFuPath.path_height(spec, s)


## The fixed floor's height here (GolfFuFloor.height with no state).
static func terrain_at(spec: Dictionary, at: Vector2) -> float:
	return GolfFuFloor.height(null, spec, at)


static func terrain_slope(spec: Dictionary, at: Vector2) -> Vector2:
	return GolfFuFloor.slope(null, spec, at)


static func riser_height(riser: Vector4, t: float) -> float:
	return GolfFuFurniture.riser_height(riser, t)


static func riser_warning(riser: Vector4, t: float) -> float:
	return GolfFuFurniture.riser_warning(riser, t)


static func slider_at(slider: Array, t: float) -> Vector2:
	return GolfFuFurniture.slider_at(slider, t)


static func slider_velocity(slider: Array, t: float) -> Vector2:
	return GolfFuFurniture.slider_velocity(slider, t)


# --- Bots' sight (GolfFuSight) ---------------------------------------------------

## Which way along the path a winding hole heads at this spot (unit).
func heading_at(at: Vector2) -> Vector2:
	var spec := layout()
	return path_at(spec, float(path_nearest(spec, at)[1]))[1]


## How far a ball here still has to go to the cup: along the path on a
## winding hole, straight on the strip.
func to_cup(at: Vector2) -> float:
	var spec := layout()
	var hole := cup()
	if not winds(spec):
		return at.distance_to(hole)
	return absf(progress_at(hole) - progress_at(at))


func clear_line(from: Vector2, to: Vector2, room: float) -> bool:
	return GolfFuSight.clear_line(layout(), from, to, room)


func risky_line(from: Vector2, to: Vector2, margin: float) -> bool:
	return GolfFuSight.risky_line(layout(), from, to, margin)


func risky_run(from: Vector2, way: float, length: float, margin: float) -> bool:
	return GolfFuSight.risky_run(layout(), from, way, length, margin)


func sight_ahead(from: Vector2, room: float, ahead: float) -> Vector2:
	var hole := cup()
	var spec := layout()
	var k := GolfFuFloor.piece_under(self, spec, from)
	if k >= 0:
		# On a floor piece: along it, out at the end on the cup's side.
		var piece: Dictionary = spec["floors"][k]
		var to_b := float(piece["s_b"]) >= float(piece["s_a"])
		return piece["b"] if to_b == (progress_at(hole) >= progress_at(from)) else piece["a"]
	return GolfFuSight.sight_ahead(spec, from, room, ahead, hole, progress_at(from), progress_at(hole))


# --- Fighter rules (standard speed, Front-runner) -----------------------------

## Golf-Fu's standard speed: every archetype walks the same (Rules.GOLF_FU_WALK).
func standard_walk() -> float:
	return Rules.GOLF_FU_WALK


## How far along the hole fighter id is (m), for the Front-runner: the path
## progress of its footing (its last stood-on spot; in the air, the spot it
## left from; after a Ring-out, where it comes back). On the straight strip,
## how far it is along the line from tee to cup.
func progress(id: int) -> float:
	var spec := layout()
	if winds(spec) and _footing_s.has(id):
		return float(_footing_s[id])
	var tee: Vector2 = spec["tee"]
	var cup: Vector2 = spec["cup"]
	var at: Vector2 = footing.get(id, tee)
	if winds(spec):
		return float(path_nearest(spec, at)[1])
	return (at - tee).dot(tee.direction_to(cup)) if not tee.is_equal_approx(cup) else 0.0


# --- Landing on another Leg (Rules.GOLF_FU_SKIP_GUARD) --------------------------

## Fighter ids flying a sanctioned route (a bridge, drum B's throw, a boat):
## where they come down is their new footing, however far along the path.
var _sanctioned: Dictionary = {}


## A sanctioned route carries fighter id off the floor (bridges, drum B's
## throw and boats call this as they launch it): it may come down any
## distance along the path without being rung out.
func sanction_flight(id: int) -> void:
	_sanctioned[id] = true


## Ends fighter id's sanctioned flight early (struck in the air: it is on its own).
func unsanction_flight(id: int) -> void:
	_sanctioned.erase(id)


## Fighter f, having left the floor, has come down on it at `at`: on a winding
## hole, more than Rules.GOLF_FU_SKIP_GUARD m of path progress from where it
## left, and more than Rules.GOLF_FU_SKIP_STRETCH times the straight distance
## it flew (another Leg, forward or back, not a corner cut), it is rung out
## (Fighter.skip_out), to come back where it left from. Any other landing
## closes the flight. Returns whether it was rung out.
func _skipped(sim: RoundSim, f: Fighter, spec: Dictionary, at: Vector2) -> bool:
	if not winds(spec) or not _footing_s.has(f.id):
		return false
	var s := progress_at(at)
	var gained := absf(s - float(_footing_s[f.id]))
	var flown := at.distance_to(footing.get(f.id, at) as Vector2)
	if _sanctioned.has(f.id) or gained <= Rules.GOLF_FU_SKIP_GUARD or gained <= flown * Rules.GOLF_FU_SKIP_STRETCH:
		# A legal landing (or a sanctioned route's end) closes the flight: the
		# next knock is measured from here.
		_sanctioned.erase(f.id)
		footing[f.id] = at
		_footing_s[f.id] = s
		_left_floor.erase(f.id)
		return false
	f.skip_out()
	_stood.erase(f.id)
	sim.events.append({"t": "golf_fu_skip", "id": f.id, "x": at.x, "z": at.y,
		"y": terrain_at(spec, at)})
	return true


## A Recovery heads back to the Leg fighter id left from (its footing), never
## simply the nearest Leg: toward the nearest centreline point within
## Rules.GOLF_FU_RECOVERY_REACH m of path progress of its footing (well inside
## the skip guard, so a Recovery never lands at its edge).
func recovery_heading(id: int, pos: Vector2, arena_radius: float) -> Vector2:
	var spec := layout()
	if not winds(spec) or not _footing_s.has(id):
		return super.recovery_heading(id, pos, arena_radius)
	var left := float(_footing_s[id])
	var best := Vector2.ZERO
	var best_d := INF
	var s := maxf(0.0, left - Rules.GOLF_FU_RECOVERY_REACH)
	var last := minf(path_length(spec), left + Rules.GOLF_FU_RECOVERY_REACH)
	while s <= last + 0.0001:
		var point: Vector2 = path_at(spec, s)[0]
		var d := pos.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = point
		s += Rules.GOLF_FU_RECOVERY_STEP
	var toward := best - pos
	return toward.normalized() if toward.length_squared() > 0.0001 else Vector2.ZERO
