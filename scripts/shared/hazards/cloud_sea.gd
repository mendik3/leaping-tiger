class_name CloudSea
extends Hazard
## The Sea of Clouds, the Pearl Dragon's arena in Boss Rush
## (docs/boss-pearl-dragon.md): a round main floor of packed cloud high over
## the void, and a few drifting clouds, separate flat islands at floor height
## that drift round it on fixed paths. Flat: the sim's floor stays y = 0.
##
## Its Hazard is the footing:
## - the drifting clouds (Rules.CLOUD_SEA_CLOUDS) circle the main floor while
##   swinging in and out, so now and then each touches the main floor and
##   fighters can step across. Their paths are pure functions of the fight
##   time; a Cloud puff (puff_cloud) adds an offset on top that springs back;
## - a fighter standing on a drifting cloud rides it (round_step carries it
##   by the cloud's motion that tick);
## - off every cloud is the void, a Ring-out. The floor test (on_floor) is
##   the main floor, every drifting cloud, and the dragon's body while it lies
##   across the void as a bridge (set_bridge, clear_bridge: the Boss's call);
## - the main floor's Crumbling rim is RoundSim.arena_radius, shrunk by the
##   Boss (Boss.shrink_floor to Rules.CLOUD_SEA_FLOOR) and read through
##   floor_radius() like any arena's; the drifting clouds stay.
##
## Pieces are numbered as cloud_under() names them: 0 the main floor, 1..N the
## drifting clouds (drifting_cloud_count() of them), -1 the void.
##
## Like every hazard on every peer (ADR 0011): all of it is plain state here,
## stepped in round_step() from the fighters in RoundSim order, saved with the
## simulation, and on_floor() / cloud_under() are pure functions of it.

## The fight time the drifting clouds are drawn at (RoundSim.fight_time as of
## the last round_step; 0 through the countdown).
var clock: float = 0.0
## The main floor's radius now (RoundSim.arena_radius as of the last
## round_step), for cloud_under(), which is not handed one.
var floor_r: float = 0.0
## Each drifting cloud's Cloud puff: how far it is blown off its path (m),
## and how fast that is changing (m/s). Index k is cloud k + 1.
var puff_off: Array[Vector2] = []
var puff_vel: Array[Vector2] = []
## How far each drifting cloud moved in the last round_step (m): what its
## riders were carried by. Index k is cloud k + 1.
var moved: Array[Vector2] = []
## The dragon's body lying as floor: a polyline (x, z) and its full width (m).
## No points, no bridge.
var bridge: Array[Vector2] = []
var bridge_width: float = 0.0


func _init() -> void:
	floor_r = float(Rules.boss_of_arena("cloud_sea").get("radius", Rules.CLOUD_SEA_FLOOR[0]))
	for k in Rules.CLOUD_SEA_CLOUDS.size():
		puff_off.append(Vector2.ZERO)
		puff_vel.append(Vector2.ZERO)
		moved.append(Vector2.ZERO)


# --- The Boss's API -----------------------------------------------------------

## How many drifting clouds there are (numbered 1..this).
static func drifting_cloud_count() -> int:
	return Rules.CLOUD_SEA_CLOUDS.size()


## Which floor is under this spot (x, z): 0 the main floor, 1..N a drifting
## cloud (the main floor first where they overlap, then the lowest number),
## -1 the void. The bridge is not a cloud: a spot only on the dragon's body is
## -1 here, though on_floor() counts it.
func cloud_under(pos: Vector2) -> int:
	return _under(pos, floor_r)


## The centre of piece i (x, z): 0 the main floor, 1..N a drifting cloud now
## (its path plus any Cloud puff). Vector2.ZERO for any other i.
func cloud_center(i: int) -> Vector2:
	if i < 1 or i > drifting_cloud_count():
		return Vector2.ZERO
	return path_center(i, clock) + puff_off[i - 1]


## The radius of piece i: 0 the main floor (its Crumbling rim now), 1..N a
## drifting cloud. 0.0 for any other i.
func cloud_radius(i: int) -> float:
	if i == 0:
		return floor_r
	if i < 1 or i > drifting_cloud_count():
		return 0.0
	return float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"])


## How far drifting cloud i moved in the last tick (x, z): what its riders
## were carried by (so a Boss can carry its own things lying on it the same).
func cloud_motion(i: int) -> Vector2:
	if i < 1 or i > drifting_cloud_count():
		return Vector2.ZERO
	return moved[i - 1]


## Where drifting cloud i (1..N) would be at fight time t on its path alone,
## with no Cloud puff: a pure function of t.
static func path_center(i: int, t: float) -> Vector2:
	var c: Dictionary = Rules.CLOUD_SEA_CLOUDS[i - 1]
	var near := float(c["near"])
	var far := float(c["far"])
	var swing := deg_to_rad(float(c["phase"])) + TAU * t / float(c["period"])
	var dist := (near + far) * 0.5 + (far - near) * 0.5 * sin(swing)
	return Vector2.from_angle(deg_to_rad(float(c["deg"]) + float(c["spin"]) * t)) * dist


## The dragon's body lies across the void as floor: a strip `width` wide
## along the polyline through `points` (x, z), until clear_bridge() or the
## next set_bridge(). The points are copied.
func set_bridge(points: Array[Vector2], width: float) -> void:
	bridge = points.duplicate()
	bridge_width = maxf(0.0, width)


## The body is gone: whoever is standing only on it falls.
func clear_bridge() -> void:
	bridge.clear()
	bridge_width = 0.0


## Whether the dragon's body lies as floor now.
func has_bridge() -> bool:
	return not bridge.is_empty() and bridge_width > 0.0


## A Cloud puff: drifting cloud i (1..N) speeds off along `direction` at
## Rules.CLOUD_SEA_PUFF_SPEED, then drifts back onto its path over the next
## seconds (Rules.CLOUD_SEA_PUFF_RETURN). Its riders go with it.
func puff_cloud(i: int, direction: Vector2) -> void:
	if i < 1 or i > drifting_cloud_count() or direction.length_squared() < 0.000001:
		return
	puff_vel[i - 1] = direction.normalized() * Rules.CLOUD_SEA_PUFF_SPEED


# --- The floor test (shared, deterministic) -------------------------------------

## Floor is the main floor (its rim at floor_radius(), the Crumbling rim), every
## drifting cloud and the dragon's body while it lies as a bridge (with
## Rules.DRAGON_BRIDGE_GRIP past its sides, where DragonBoss.push_out holds a
## fighter back onto it: no one falls off her). A disc of `margin` must fit
## inside one of them.
func on_floor(pos: Vector2, arena_radius: float, margin := 0.0) -> bool:
	if pos.length() + margin <= floor_radius(pos.normalized(), arena_radius):
		return true
	for i in range(1, drifting_cloud_count() + 1):
		if pos.distance_to(cloud_center(i)) + margin <= cloud_radius(i):
			return true
	return has_bridge() and _bridge_distance(pos) + margin <= bridge_width * 0.5 + Rules.DRAGON_BRIDGE_GRIP


## Back toward the middle of whichever piece this spot is deepest in.
func floor_inward(pos: Vector2, arena_radius: float) -> Vector2:
	var best := floor_radius(pos.normalized(), arena_radius) - pos.length()
	var toward := -pos
	for i in range(1, drifting_cloud_count() + 1):
		var c := cloud_center(i)
		var depth := cloud_radius(i) - pos.distance_to(c)
		if depth > best:
			best = depth
			toward = c - pos
	if has_bridge():
		var near := bridge_nearest(pos)
		if bridge_width * 0.5 - pos.distance_to(near) > best:
			toward = near - pos
	return toward.normalized() if toward.length() > 0.01 else Vector2.ZERO


func _under(pos: Vector2, main_radius: float) -> int:
	if pos.length() <= floor_radius(pos.normalized(), main_radius):
		return 0
	for i in range(1, drifting_cloud_count() + 1):
		if pos.distance_to(cloud_center(i)) <= cloud_radius(i):
			return i
	return -1


## The nearest point of the bridge's polyline to pos (pos itself if there is
## no bridge): where a fighter or the Pearl would step back onto the body.
func bridge_nearest(pos: Vector2) -> Vector2:
	if bridge.is_empty():
		return pos
	var best := bridge[0]
	var best_d := pos.distance_squared_to(best)
	for k in range(1, bridge.size()):
		var a := bridge[k - 1]
		var ab := bridge[k] - a
		var len2 := ab.length_squared()
		var t := clampf((pos - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.000001 else 0.0
		var p := a + ab * t
		var d := pos.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = p
	return best


func _bridge_distance(pos: Vector2) -> float:
	return pos.distance_to(bridge_nearest(pos))


## Whether this spot (x, z) is on the dragon's body lying as a bridge: one
## standing there rides the bridge, never a drifting cloud beneath it.
func on_bridge(pos: Vector2) -> bool:
	return has_bridge() and _bridge_distance(pos) <= bridge_width * 0.5


# --- Rules (every peer) -------------------------------------------------------

## Moves the drifting clouds to the fight time now and carries their riders:
## every fighter on its feet (or sliding) on a drifting cloud, not on the main
## floor nor on the dragon's body lying across it (DragonBoss carries those),
## moves with it, and so does whatever the Boss has lying there
## (Boss.riders(): its Pearl, a ball, unless something holds it). Riding is
## done here, not through drift(), so it carries a fighter in every state
## (mid-Swing, Dodge or slide too) and never twice.
func round_step(sim: RoundSim) -> void:
	floor_r = sim.arena_radius
	var on: Array[Fighter] = []
	for id: int in sim.fighters:
		on.append(sim.fighters[id] as Fighter)
	if sim.boss != null:
		on.append_array(sim.boss.riders())
	var riders: Array[Fighter] = []
	var rides: Array[int] = []
	for f: Fighter in on:
		if not f.is_in() or f.state == Fighter.State.LEDGE or absf(f.pos.y) > Rules.CLOUD_SEA_RIDE_Y \
				or (f is GongBall and (f as GongBall).pinned):
			continue
		var at := Vector2(f.pos.x, f.pos.z)
		var k := _under(at, floor_r)
		if k >= 1 and not on_bridge(at):  # on her body it rides the bridge alone
			riders.append(f)
			rides.append(k)
	var before: Array[Vector2] = []
	for i in range(1, drifting_cloud_count() + 1):
		before.append(cloud_center(i))
	_step_puffs(Rules.DT)
	clock = sim.fight_time
	for i in range(1, drifting_cloud_count() + 1):
		moved[i - 1] = cloud_center(i) - before[i - 1]
	for n in riders.size():
		var m := moved[rides[n] - 1]
		riders[n].pos.x += m.x
		riders[n].pos.z += m.y


## The Cloud puffs: each offset is pulled back onto its path by a critically
## damped spring, never further out than Rules.CLOUD_SEA_PUFF_MAX.
func _step_puffs(dt: float) -> void:
	var w := Rules.CLOUD_SEA_PUFF_RETURN
	for k in puff_off.size():
		var off := puff_off[k]
		var vel := puff_vel[k]
		if off == Vector2.ZERO and vel == Vector2.ZERO:
			continue
		vel += (-off * w * w - vel * 2.0 * w) * dt
		off += vel * dt
		if off.length() > Rules.CLOUD_SEA_PUFF_MAX:
			var out := off.normalized()
			off = out * Rules.CLOUD_SEA_PUFF_MAX
			vel -= out * maxf(0.0, vel.dot(out))
		if off.length_squared() < 0.000001 and vel.length_squared() < 0.000001:
			off = Vector2.ZERO
			vel = Vector2.ZERO
		puff_off[k] = off
		puff_vel[k] = vel


# --- Bots ---------------------------------------------------------------------

## On a drifting cloud: while it touches the main floor, head back across;
## while it is out in the void, keep to its middle.
func bot_avoid(pos: Vector3) -> Vector2:
	var p := Vector2(pos.x, pos.z)
	var k := cloud_under(p)
	if k < 1:
		return Vector2.ZERO
	var c := cloud_center(k)
	if c.length() - cloud_radius(k) < floor_r - 1.0:
		return -c.normalized() * Rules.CLOUD_SEA_BOT_STAY
	return (c - p) / cloud_radius(k) * Rules.CLOUD_SEA_BOT_STAY


# --- Sync ---------------------------------------------------------------------

## [clock, floor radius, bridge width, N, then each cloud's puff offset x, z
## and velocity x, z, then the bridge's points x, z ...]
func to_array() -> Array:
	var a: Array = [clock, floor_r, bridge_width, puff_off.size()]
	for k in puff_off.size():
		a.append_array([puff_off[k].x, puff_off[k].y, puff_vel[k].x, puff_vel[k].y])
	for p in bridge:
		a.append_array([p.x, p.y])
	return a


func apply_array(a: Array) -> void:
	if a.size() < 4:
		return
	clock = float(a[0])
	floor_r = float(a[1])
	bridge_width = float(a[2])
	var n := mini(int(a[3]), puff_off.size())
	var at := 4
	for k in n:
		if at + 3 >= a.size():
			break
		puff_off[k] = Vector2(float(a[at]), float(a[at + 1]))
		puff_vel[k] = Vector2(float(a[at + 2]), float(a[at + 3]))
		at += 4
	at = 4 + int(a[3]) * 4
	bridge.clear()
	while at + 1 < a.size():
		bridge.append(Vector2(float(a[at]), float(a[at + 1])))
		at += 2
