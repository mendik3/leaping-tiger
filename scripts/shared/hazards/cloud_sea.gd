class_name CloudSea
extends Hazard
## The Sea of Clouds (cloud_sea), Lady Lung the Pearl Dragon's arena in Boss
## Rush (docs/boss-pearl-dragon.md): a round main floor of packed cloud and a
## few drifting clouds, flat patches of cloud at floor height drifting on fixed paths
## round it. Off every cloud is the void (a Ring-out).
##
## STAND-IN on branch boss-dragon: the smallest arena the dragon needs, behind
## the "Boss <-> arena interface" the arena-builder builds for real on branch
## arena-cloud_sea, which replaces this file. What the dragon uses:
## cloud_under(), cloud_center(), cloud_radius(), drifting_cloud_count(),
## set_bridge() / clear_bridge(), puff_cloud(), and over_floor() (the sim's
## floor test, which also accepts the bridge). The Crumbling rim is
## RoundSim.arena_radius through floor_radius(), as on the other Boss arenas.
##
## Deterministic: a cloud's centre is a pure function of `time` (the fight's,
## copied in round_step) plus its puff offset; everything is plain state.

## The fight's time (s), as of the last round_step.
var time: float = 0.0
## The main floor's radius as of the last round_step (the Crumbling rim), for
## cloud_under().
var main_radius: float = 16.0
## Each drifting cloud's offset from its path after a Cloud puff, and how fast
## that offset changes (m/s).
var puff_off := PackedVector2Array()
var puff_vel := PackedVector2Array()
## The dragon's body lying across the void as floor: its points, tail to
## head, and its full width (0: no bridge).
var bridge := PackedVector2Array()
var bridge_width: float = 0.0


func _init() -> void:
	puff_off.resize(Rules.CLOUD_SEA_CLOUDS.size())
	puff_vel.resize(Rules.CLOUD_SEA_CLOUDS.size())


# --- The interface ---------------------------------------------------------------

func drifting_cloud_count() -> int:
	return Rules.CLOUD_SEA_CLOUDS.size()


## Cloud i's centre now (i >= 1: the drifting clouds; 0: the main floor's).
func cloud_center(i: int) -> Vector2:
	if i < 1 or i > drifting_cloud_count():
		return Vector2.ZERO
	return _path(i - 1, time) + puff_off[i - 1]


func cloud_radius(i: int) -> float:
	if i < 1 or i > drifting_cloud_count():
		return main_radius
	return Rules.CLOUD_SEA_CLOUDS[i - 1].x


## What is under this spot: -1 the void, 0 the main floor, 1..N a drifting
## cloud. (The bridge is not a cloud: over_floor() accepts it as well.)
func cloud_under(pos: Vector2) -> int:
	if pos.length() <= main_radius:
		return 0
	for i in range(1, drifting_cloud_count() + 1):
		if pos.distance_to(cloud_center(i)) <= cloud_radius(i):
			return i
	return -1


func set_bridge(points: Array[Vector2], width: float) -> void:
	bridge = PackedVector2Array(points)
	bridge_width = width


func clear_bridge() -> void:
	bridge = PackedVector2Array()
	bridge_width = 0.0


## The dragon's Cloud puff: cloud i speeds off along direction.
func puff_cloud(i: int, direction: Vector2) -> void:
	if i < 1 or i > drifting_cloud_count() or direction.is_zero_approx():
		return
	puff_vel[i - 1] = direction.normalized() * Rules.CLOUD_SEA_PUFF_SPEED


## Whether this spot is on the dragon's body lying as a bridge.
func on_bridge(at: Vector2) -> bool:
	if bridge.size() < 2 or bridge_width <= 0.0:
		return false
	for k in bridge.size() - 1:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, bridge[k], bridge[k + 1])) <= bridge_width * 0.5:
			return true
	return false


# --- Movement hooks ------------------------------------------------------------------

func over_floor(at: Vector2, arena_radius: float) -> bool:
	if at.length() <= arena_radius:
		return true
	if on_bridge(at):
		return true
	for i in range(1, drifting_cloud_count() + 1):
		if at.distance_to(cloud_center(i)) <= cloud_radius(i):
			return true
	return false


## A fighter standing on a drifting cloud rides it (not on the main floor or
## the bridge, which stand still).
func drift(pos: Vector3) -> Vector2:
	var at := Vector2(pos.x, pos.z)
	if at.length() <= main_radius or on_bridge(at):
		return Vector2.ZERO
	var i := cloud_under(at)
	if i < 1:
		return Vector2.ZERO
	return (_path(i - 1, time + Rules.DT) - _path(i - 1, time)) / Rules.DT + puff_vel[i - 1]


## Cloud k's centre on its path at time t (without a puff).
static func _path(k: int, t: float) -> Vector2:
	var c: Vector3 = Rules.CLOUD_SEA_CLOUDS[k]
	var r := Rules.CLOUD_SEA_MID + Rules.CLOUD_SEA_SWING * sin(Rules.CLOUD_SEA_SWAY * t + c.z)
	return Vector2.from_angle(c.y + Rules.CLOUD_SEA_ORBIT * t) * r


# --- Each tick ----------------------------------------------------------------

func round_step(sim: RoundSim) -> void:
	time = sim.fight_time
	main_radius = sim.arena_radius
	for k in puff_off.size():
		var off := puff_off[k]
		var v := puff_vel[k]
		var back := -off.normalized() * Rules.CLOUD_SEA_PUFF_RETURN if off.length() > 0.05 else Vector2.ZERO
		v = v.move_toward(back, Rules.CLOUD_SEA_PUFF_DECEL * Rules.DT)
		off += v * Rules.DT
		if off.length() <= 0.05 and v.length() <= Rules.CLOUD_SEA_PUFF_RETURN + 0.01 and v.dot(off) <= 0.0:
			off = Vector2.ZERO
			v = Vector2.ZERO
		puff_off[k] = off
		puff_vel[k] = v


# --- Sync ------------------------------------------------------------------------

## [time, main radius, puff offsets (flat x, z), puff speeds (flat), bridge
## (flat x, z, tail to head), bridge width].
func to_array() -> Array:
	var po := PackedFloat32Array()
	var pv := PackedFloat32Array()
	for k in puff_off.size():
		po.append_array(PackedFloat32Array([puff_off[k].x, puff_off[k].y]))
		pv.append_array(PackedFloat32Array([puff_vel[k].x, puff_vel[k].y]))
	var bf := PackedFloat32Array()
	for p in bridge:
		bf.append_array(PackedFloat32Array([p.x, p.y]))
	return [time, main_radius, po, pv, bf, bridge_width]


func apply_array(a: Array) -> void:
	if a.size() < 6:
		return
	time = float(a[0])
	main_radius = float(a[1])
	var po: PackedFloat32Array = a[2]
	var pv: PackedFloat32Array = a[3]
	for k in mini(puff_off.size(), po.size() / 2):
		puff_off[k] = Vector2(po[k * 2], po[k * 2 + 1])
		puff_vel[k] = Vector2(pv[k * 2], pv[k * 2 + 1])
	var bf: PackedFloat32Array = a[4]
	bridge = PackedVector2Array()
	for k in bf.size() / 2:
		bridge.append(Vector2(bf[k * 2], bf[k * 2 + 1]))
	bridge_width = float(a[5])
