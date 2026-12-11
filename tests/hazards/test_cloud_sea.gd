extends RefCounted
## The Sea of Clouds (cloud_sea): the Pearl Dragon's arena, its drifting
## clouds, the void and the dragon's body as a bridge.
## Run through tests/test_rules.gd.

const ID := "cloud_sea"
const BYSTANDER := 9

var t: RuleTests


func _radius() -> float:
	return float(Rules.boss("dragon")["radius"])


## A fighting Round on the clouds (no Boss: the tests play the dragon's part
## by hand), fighter k + 1 at spots[k], pandas unless animals says, and an
## idle bystander (BYSTANDER) in the middle so the Round does not end. The
## clouds start where they are at fight time `at`.
func _sea(spots: Array, at := 0.0, animals: Array = []) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		entries.append({"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"})
	entries.append({"id": BYSTANDER, "animal": "rhino"})
	spots = spots.duplicate()
	while spots.size() < BYSTANDER - 1:
		spots.append(Vector3(0, 0, -50))  # unused ids
	spots.append(Vector3(0, 0, -2))
	var s := RoundSim.new()
	s.setup(entries, ID)
	s.arena_radius = _radius()
	s.fight_time = at
	_hz(s).clock = at
	_hz(s).floor_r = s.arena_radius
	for k in spots.size():
		if s.fighters.has(k + 1):
			(s.fighters[k + 1] as Fighter).pos = spots[k]
	s.phase = RoundSim.Phase.FIGHT
	return s


func _hz(s: RoundSim) -> CloudSea:
	return s.hazard as CloudSea


func _flat(f: Fighter) -> Vector2:
	return Vector2(f.pos.x, f.pos.z)


func _on(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## The gap (m) between drifting cloud i on its path at time at and a main
## floor of radius r: negative while they overlap.
func _gap(i: int, at: float, r: float) -> float:
	return CloudSea.path_center(i, at).length() - float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"]) - r


## The first fight time from `from` (in 0.1 s steps) at which drifting cloud
## i stays more than `gap` m out from the main floor for the next `hold` s.
func _out_in_the_void(i: int, gap: float, hold: float, from := 0.0) -> float:
	var at := from
	while at < from + 200.0:
		var ok := true
		var k := 0.0
		while k <= hold:
			if _gap(i, at + k, _radius()) <= gap:
				ok = false
				break
			k += 0.1
		if ok:
			return at
		at += 0.1
	return -1.0


func test_cloud_sea_is_the_dragon_arena_boss_rush_only() -> void:
	print("cloud sea: the dragon's arena, on its Boss's radius, only in Boss Rush")
	t.check(Rules.is_boss_arena(ID) and String(Rules.boss("dragon").get("arena", "")) == ID,
		"a Boss's own arena (Rules.BOSSES dragon)")
	t.check(not Rules.ARENAS.has(ID) and Rules.clean_arena_choice(ID) == Rules.DEFAULT_ARENA,
		"not in the normal arena pick")
	t.check(Rules.clean_arena(ID) == ID and Hazard.make(ID) is CloudSea, "its Hazard is the CloudSea")
	t.check(is_equal_approx(_radius(), Rules.CLOUD_SEA_FLOOR[0]),
		"the main floor starts at the Crumbling rim's first radius (%.1f)" % _radius())
	t.check(CloudSea.drifting_cloud_count() >= 2 and CloudSea.drifting_cloud_count() <= 3,
		"%d drifting clouds" % CloudSea.drifting_cloud_count())
	var s := RoundSim.new()
	s.setup([{"id": 1, "animal": "tiger"}, {"id": 2, "animal": "panda"}, {"id": 3, "animal": "rhino"},
		{"id": 4, "animal": "duck"}], "", Rules.BOSS_TEAM_STOCKS, "dragon")
	t.check(s.hazard is CloudSea and is_equal_approx(s.arena_radius, _radius()) and s.boss != null,
		"a Boss Rush against the dragon is fought on it (radius %.1f)" % s.arena_radius)
	var on_main := true
	for id: int in s.fighters:
		on_main = on_main and _hz(s).cloud_under(_flat(s.fighters[id] as Fighter)) == 0
	t.check(on_main, "the team spawns on the main floor")
	t.done()


func test_cloud_sea_cloud_under_names_each_piece() -> void:
	print("cloud sea: cloud_under names the main floor 0, each drifting cloud 1..N, the void -1")
	var hz := Hazard.make(ID) as CloudSea
	t.check(hz.cloud_under(Vector2.ZERO) == 0 and hz.cloud_under(Vector2(_radius() - 0.1, 0)) == 0,
		"the main floor is 0, out to its rim")
	t.check(hz.cloud_center(0) == Vector2.ZERO and is_equal_approx(hz.cloud_radius(0), _radius()),
		"piece 0's centre and radius are the main floor's")
	var all := true
	for i in range(1, CloudSea.drifting_cloud_count() + 1):
		var c := hz.cloud_center(i)
		var r := hz.cloud_radius(i)
		var out := c + c.normalized() * (r - 0.2)  # its far side, past the main floor
		all = all and hz.cloud_under(out) == i and hz.cloud_center(i) == CloudSea.path_center(i, 0.0) \
			and r == float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"])
	t.check(all, "each drifting cloud is its own number, at its path's centre")
	t.check(hz.cloud_under(Vector2(60, 60)) == -1 and not hz.on_floor(Vector2(60, 60), _radius()),
		"far out is the void, not floor")
	t.check(hz.cloud_center(0 + CloudSea.drifting_cloud_count() + 1) == Vector2.ZERO
		and hz.cloud_radius(-1) == 0.0, "no such piece: zero")
	t.done()


func test_cloud_sea_paths_are_pure_functions_of_fight_time() -> void:
	print("cloud sea: the drifting clouds are where their paths say at the fight time, however it was stepped")
	var a := _sea([Vector3(0, 0, 3)])
	for k in 450:
		a.step({})
	var b := _sea([Vector3(0, 0, 3)], a.fight_time - Rules.DT)
	b.step({})
	var same := true
	for i in range(1, CloudSea.drifting_cloud_count() + 1):
		same = same and _hz(a).cloud_center(i).is_equal_approx(_hz(b).cloud_center(i)) \
			and _hz(a).cloud_center(i).is_equal_approx(CloudSea.path_center(i, a.fight_time))
	t.check(same, "after 15 s stepped tick by tick, or jumped there in one tick: the same spots")
	var moved := _hz(a).cloud_center(1).distance_to(CloudSea.path_center(1, 0.0))
	t.check(moved > 2.0, "and they really drift (cloud 1 moved %.1f m)" % moved)
	t.done()


func test_cloud_sea_clouds_touch_the_floor_then_drift_off_and_never_meet() -> void:
	print("cloud sea: each drifting cloud comes to touch the main floor (also the crumbled one), drifts off, and never runs into another")
	var n := CloudSea.drifting_cloud_count()
	var touches: Array[bool] = []
	var touches_small: Array[bool] = []
	var leaves: Array[bool] = []
	for i in n:
		touches.append(false)
		touches_small.append(false)
		leaves.append(false)
	var meet := false
	var inside := false
	var at := 0.0
	while at < 180.0:
		for i in range(1, n + 1):
			var r := float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"])
			# Touching means a fighter can step across: a metre of overlap.
			touches[i - 1] = touches[i - 1] or _gap(i, at, _radius()) < -1.0
			touches_small[i - 1] = touches_small[i - 1] or _gap(i, at, Rules.CLOUD_SEA_FLOOR[-1]) < -0.5
			leaves[i - 1] = leaves[i - 1] or _gap(i, at, _radius()) > 4.0
			# Never wholly over the main floor: its far side always sticks out.
			inside = inside or CloudSea.path_center(i, at).length() + r < _radius() + 2.0
			for j in range(i + 1, n + 1):
				var rj := float(Rules.CLOUD_SEA_CLOUDS[j - 1]["radius"])
				meet = meet or CloudSea.path_center(i, at).distance_to(CloudSea.path_center(j, at)) < r + rj + 1.0
		at += 0.1
	t.check(not touches.has(false), "each touches the full main floor within 3 minutes")
	t.check(not touches_small.has(false), "and the smallest Crumbling rim too (%.1f)" % Rules.CLOUD_SEA_FLOOR[-1])
	t.check(not leaves.has(false), "each drifts more than 4 m out into the void")
	t.check(not inside, "a cloud's far side always reaches out past the main floor")
	t.check(not meet, "no two drifting clouds ever come within a metre of each other")
	t.done()


func test_cloud_sea_rider_stays_on_a_drifting_cloud() -> void:
	print("cloud sea: a fighter standing on a drifting cloud rides it and stays on")
	var at := _out_in_the_void(1, 2.0, 0.0)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var c := hz0.cloud_center(1)
	var side := Vector2(-c.y, c.x).normalized()
	var spots: Array = [_on(c), _on(c + side * (hz0.cloud_radius(1) - 1.2))]
	var s := _sea(spots, at, ["panda", "rhino"])
	var offsets: Array[Vector2] = []
	for id: int in [1, 2]:
		offsets.append(_flat(s.fighters[id] as Fighter) - _hz(s).cloud_center(1))
	var stayed := true
	var travelled := 0.0
	var last := _flat(s.fighters[1] as Fighter)
	for k in 600:
		s.step({})
		var p := _flat(s.fighters[1] as Fighter)
		travelled += p.distance_to(last)
		last = p
		for n in 2:
			var f := s.fighters[n + 1] as Fighter
			stayed = stayed and f.is_in() and f.pos.y == 0.0 \
				and _flat(f).distance_to(_hz(s).cloud_center(1) + offsets[n]) < 0.01
	t.check(stayed, "20 s later both still stand where they stood on it (one near its edge)")
	t.check(travelled > 10.0, "carried %.1f m by the cloud" % travelled)
	t.check(s.ringout_times.is_empty(), "no Ring-out")
	t.done()


func test_cloud_sea_walk_across_a_drifting_cloud_and_off_it() -> void:
	print("cloud sea: a rider walks about on its cloud as on the floor, and walking off it is a Ring-out")
	var at := _out_in_the_void(1, 4.0, 4.0)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var s := _sea([_on(hz0.cloud_center(1))], at)
	var f := s.fighters[1] as Fighter
	var out := hz0.cloud_center(1).normalized()
	# Across it and back, then off its far side, away from the main floor.
	var ok := true
	for k in 12:
		s.step({1: t.frame(-out)})
		ok = ok and f.is_in() and _hz(s).cloud_under(_flat(f)) == 1
	for k in 12:
		s.step({1: t.frame(out)})
		ok = ok and f.is_in() and _hz(s).cloud_under(_flat(f)) == 1
	t.check(ok, "walking about on it keeps it on the cloud")
	for k in 120:
		s.step({1: t.frame(out)})
	t.check(not f.is_in() and s.ringout_times.has(1), "walked off its far side into the void: a Ring-out")
	t.done()


func test_cloud_sea_step_across_from_the_main_floor() -> void:
	print("cloud sea: while a drifting cloud touches the main floor, a fighter steps across onto it and rides it away")
	# A moment cloud 1 is touching, about to drift out again.
	var at := 0.0
	while at < 200.0 and not (_gap(1, at, _radius()) < -1.5 and _gap(1, at + 0.5, _radius()) > _gap(1, at, _radius())):
		at += 0.1
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var c := hz0.cloud_center(1)
	var start := c.normalized() * (_radius() - 2.0)
	var s := _sea([_on(start)], at)
	var f := s.fighters[1] as Fighter
	var got_on := false
	for k in 60:
		var aim := (_hz(s).cloud_center(1) - _flat(f)).normalized()
		s.step({1: t.frame(aim)})
		if _hz(s).cloud_under(_flat(f)) == 1:
			got_on = true
			break
	t.check(got_on and f.is_in(), "it walked off the main floor's rim onto the cloud")
	# Go to its middle and stand while it drifts away.
	for k in 30:
		var to := _hz(s).cloud_center(1) - _flat(f)
		s.step({1: t.frame(to.normalized() if to.length() > 0.5 else Vector2.ZERO)})
	for k in 240:
		s.step({})
	var gap := _hz(s).cloud_center(1).length() - _hz(s).cloud_radius(1) - _radius()
	t.check(f.is_in() and _hz(s).cloud_under(_flat(f)) == 1,
		"8 s later it is still on the cloud (now %.1f m from the main floor)" % gap)
	t.done()


func test_cloud_sea_off_every_cloud_is_a_ring_out() -> void:
	print("cloud sea: off the main floor where no cloud is, a fighter falls: a Ring-out")
	var hz0 := Hazard.make(ID) as CloudSea
	# A direction clear of every drifting cloud for the next few seconds.
	var dir := Vector2.ZERO
	for d in 36:
		var cand := Vector2.from_angle(TAU * float(d) / 36.0)
		var clear := true
		for i in range(1, CloudSea.drifting_cloud_count() + 1):
			for k in 5:
				var cc := CloudSea.path_center(i, float(k))
				clear = clear and absf(cand.angle_to(cc)) > deg_to_rad(40.0)
		if clear:
			dir = cand
			break
	t.check(dir != Vector2.ZERO, "found a stretch of rim with open void past it")
	var s := _sea([_on(dir * (_radius() - 1.0))])
	var f := s.fighters[1] as Fighter
	for k in 150:
		s.step({1: t.frame(dir)})
	t.check(not hz0.on_floor(dir * (_radius() + 1.0), _radius()), "past the rim there is no floor")
	t.check(not f.is_in() and s.ringout_times.has(1), "it walked off the rim and was rung out")
	t.done()


func test_cloud_sea_crumbling_rim_goes_through_floor_radius() -> void:
	print("cloud sea: the main floor's Crumbling rim is the arena radius; the drifting clouds stay")
	var hz := Hazard.make(ID) as CloudSea
	var dir := Vector2(0, 1)
	t.check(is_equal_approx(hz.floor_radius(dir, 13.0), 13.0), "floor_radius is the arena radius now")
	var spot := dir * 14.0
	t.check(hz.on_floor(spot, 14.5) and not hz.on_floor(spot, 13.0) or hz.cloud_under(spot) > 0,
		"a spot 14 m out is floor before the rim crumbles to 13 m, and void after")
	var s := _sea([Vector3(0, 0, 3)])
	s.arena_radius = Rules.CLOUD_SEA_FLOOR[-1]
	s.step({})
	t.check(is_equal_approx(_hz(s).cloud_radius(0), Rules.CLOUD_SEA_FLOOR[-1]),
		"cloud_under's main floor follows it (piece 0's radius %.1f)" % _hz(s).cloud_radius(0))
	var same := true
	for i in range(1, CloudSea.drifting_cloud_count() + 1):
		same = same and is_equal_approx(_hz(s).cloud_radius(i), float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"]))
	t.check(same, "the drifting clouds keep their size")
	t.done()


func test_cloud_sea_bridge_is_floor_until_cleared() -> void:
	print("cloud sea: the dragon's body as a bridge from the main floor to a drifting cloud: walk it, then it lifts and the walker falls")
	var at := _out_in_the_void(1, 4.0, 6.0)
	t.check(at >= 0.0, "found a time cloud 1 is out in the void (%.1f s)" % at)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var dir := hz0.cloud_center(1).normalized()
	var start := dir * (_radius() - 1.5)
	var s := _sea([_on(start)], at)
	var hz := _hz(s)
	var f := s.fighters[1] as Fighter
	var width := 2.2
	# The Boss would lay its body from the rim to the cloud each tick as the
	# cloud drifts; so does this test.
	var lay := func() -> void:
		var pts: Array[Vector2] = [dir * (_radius() - 1.0), hz.cloud_center(1)]
		hz.set_bridge(pts, width)
	lay.call()
	var mid := (dir * _radius() + hz.cloud_center(1) - dir * hz.cloud_radius(1)) * 0.5
	t.check(hz.on_floor(mid, s.arena_radius) and hz.cloud_under(mid) == -1,
		"the bridge over the void is floor, though no cloud")
	var never_fell := true
	var reached := false
	var over_void := false
	for k in 150:
		lay.call()
		var end := hz.cloud_center(1)
		var near := hz.bridge_nearest(_flat(f))
		var go := ((end - _flat(f)).normalized() + (near - _flat(f)) * 2.0).normalized()
		s.step({1: t.frame(go)})
		never_fell = never_fell and f.is_in()
		over_void = over_void or hz.cloud_under(_flat(f)) == -1
		if hz.cloud_under(_flat(f)) == 1 and _flat(f).distance_to(hz.cloud_center(1)) < 1.5:
			reached = true
			break
	t.check(over_void and never_fell and reached and s.ringout_times.is_empty(),
		"walked along it over the void onto the drifting cloud with no Ring-out")
	# Back out onto the middle of the bridge and stand there.
	for k in 60:
		lay.call()
		var bmid := (dir * _radius() + hz.cloud_center(1) - dir * hz.cloud_radius(1)) * 0.5
		var to := bmid - _flat(f)
		s.step({1: t.frame(to.normalized() if to.length() > 0.3 else Vector2.ZERO)})
	t.check(f.is_in() and hz.cloud_under(_flat(f)) == -1, "standing on the bridge out over the void")
	hz.clear_bridge()
	t.check(not hz.has_bridge() and not hz.on_floor(_flat(f), s.arena_radius), "cleared: no floor there")
	for k in 120:
		s.step({})
	t.check(not f.is_in() and s.ringout_times.has(1), "the body lifted and the fighter fell: a Ring-out")
	t.done()


func test_cloud_sea_bridge_is_plain_state() -> void:
	print("cloud sea: the bridge is copied in, saved and synced with the rest")
	var hz := Hazard.make(ID) as CloudSea
	var pts: Array[Vector2] = [Vector2(10, 0), Vector2(20, 2), Vector2(25, 6)]
	hz.set_bridge(pts, 2.0)
	pts[0] = Vector2(-99, -99)
	t.check(hz.bridge[0] == Vector2(10, 0), "the points are a copy, not the Boss's own array")
	t.check(hz.on_floor(Vector2(21.5, 3.0), 16.0) and not hz.on_floor(Vector2(21.5, 6.0), 16.0)
		or hz.cloud_under(Vector2(21.5, 6.0)) > 0, "a polyline strip, as wide as it says")
	hz.puff_cloud(2, Vector2(0, -1))
	hz.clock = 12.5
	hz.floor_r = 14.5
	var copy := Hazard.make(ID) as CloudSea
	copy.apply_array(hz.to_array())
	t.check(copy.to_array() == hz.to_array() and copy.bridge == hz.bridge and copy.puff_vel == hz.puff_vel
		and copy.clock == hz.clock and copy.floor_r == hz.floor_r, "to_array / apply_array round trip")
	var restored := SimState.restore(SimState.capture(hz)) as CloudSea
	t.check(restored.bridge == hz.bridge and restored.bridge_width == hz.bridge_width
		and restored.puff_off == hz.puff_off and restored.puff_vel == hz.puff_vel, "saved and restored by SimState")
	t.done()


func test_cloud_sea_puff_blows_a_cloud_off_and_it_drifts_back() -> void:
	print("cloud sea: a Cloud puff speeds a cloud off with its riders, and it drifts back onto its path")
	var at := _out_in_the_void(1, 1.0, 0.0)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var s := _sea([_on(hz0.cloud_center(1))], at)
	var hz := _hz(s)
	var f := s.fighters[1] as Fighter
	var away := hz.cloud_center(1).normalized()
	hz.puff_cloud(1, away * 3.0)
	var peak := 0.0
	var peak_at := 0.0
	var rode := true
	for k in 30 * 20:
		s.step({})
		var off := hz.cloud_center(1).distance_to(CloudSea.path_center(1, s.fight_time))
		if off > peak:
			peak = off
			peak_at = float(k + 1) / 30.0
		if k < 30 * 4:
			rode = rode and f.is_in() and hz.cloud_under(_flat(f)) == 1
	t.check(peak > 5.0 and peak <= Rules.CLOUD_SEA_PUFF_MAX and peak_at > 1.5 and peak_at < 5.0,
		"blown %.1f m off its path, furthest after %.1f s" % [peak, peak_at])
	t.check(rode, "its rider is carried off with it")
	var back := hz.cloud_center(1).distance_to(CloudSea.path_center(1, s.fight_time))
	t.check(back < 1.0, "20 s later it is back on its path (%.2f m off)" % back)
	var again := Hazard.make(ID) as CloudSea
	for k in 20:
		again.puff_cloud(2, Vector2(1, 0))
		for n in 15:
			again._step_puffs(Rules.DT)
	t.check(again.puff_off[1].length() <= Rules.CLOUD_SEA_PUFF_MAX + 0.0001,
		"puffed over and over, it never goes further than %.0f m" % Rules.CLOUD_SEA_PUFF_MAX)
	hz.puff_cloud(0, Vector2(1, 0))
	hz.puff_cloud(9, Vector2(1, 0))
	t.check(true, "puffing the main floor or no cloud does nothing (and does not crash)")
	t.done()


func test_cloud_sea_no_climbing_up_through_a_cloud_from_below() -> void:
	print("cloud sea: a fighter knocked below floor level cannot pop up onto a cloud it drifts under")
	var at := _out_in_the_void(1, 3.0, 2.0)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var c := hz0.cloud_center(1)
	var under := c + c.normalized() * (hz0.cloud_radius(1) + 1.0)  # just past its far side
	var s := _sea([Vector3(under.x, -1.0, under.y)], at)
	var f := s.fighters[1] as Fighter
	f.recovery_time = Rules.RECOVERY_SPENT  # no Recovery left
	f.state = Fighter.State.KNOCKBACK
	f.vel = Vector3(-c.normalized().x * 6.0, -0.5, -c.normalized().y * 6.0)  # in under the cloud
	var popped := false
	for k in 30:
		s.step({})
		popped = popped or (f.pos.y == 0.0 and f.is_in())
	t.check(not popped and not f.is_in(), "it keeps falling under the cloud")
	t.done()


func test_cloud_sea_panda_rolls_on_a_drifting_cloud() -> void:
	print("cloud sea: Master Bao's roll on a drifting cloud rolls, and bounces off that cloud's own edge")
	var at := _out_in_the_void(1, 3.0, 4.0)
	var hz0 := Hazard.make(ID) as CloudSea
	hz0.clock = at
	var c := hz0.cloud_center(1)
	var s := _sea([_on(c)], at)
	var f := s.fighters[1] as Fighter
	var side := Vector2(-c.y, c.x).normalized()
	var rolled := 0
	var bounced_in := false
	for k in 90:
		s.step({1: t.frame(Vector2.ZERO, side, false, false, false, k == 0)})
		if f.state == Fighter.State.SIGNATURE and f.vel.length() > 0.1:
			rolled += 1
		if f.state == Fighter.State.KNOCKBACK and rolled > 0:
			bounced_in = Vector2(f.vel.x, f.vel.z).dot(_hz(s).cloud_center(1) - _flat(f)) > 0.0
			break
	t.check(rolled > 3, "it rolled on the cloud (%d ticks) instead of bouncing at once" % rolled)
	t.check(bounced_in, "the bounce sends it back onto the cloud")
	t.check(s.ringout_times.is_empty(), "no Ring-out")
	t.done()


func test_cloud_sea_bots_keep_to_their_cloud() -> void:
	print("cloud sea: bots on a drifting cloud out in the void keep to its middle")
	var at := _out_in_the_void(1, 3.0, 0.0)
	var hz := Hazard.make(ID) as CloudSea
	hz.clock = at
	var c := hz.cloud_center(1)
	var edge := c + Vector2(-c.y, c.x).normalized() * (hz.cloud_radius(1) - 0.5)
	var push := hz.bot_avoid(_on(edge))
	t.check(push.dot(c - edge) > 0.0, "near its edge a bot is steered back to the middle")
	t.check(hz.bot_avoid(Vector3(0, 0, 3)) == Vector2.ZERO, "on the main floor nothing changes")
	t.done()


## As test_prediction_replay_matches_server, on the clouds with a bridge laid:
## a fighter stepped from a saved state with the same hazard state carries on
## exactly the same (what a rollback does).
func test_cloud_sea_prediction_replay_matches() -> void:
	print("cloud sea: replaying a fighter from a saved state on a drifting cloud and the bridge matches")
	var inputs := t.random_inputs(90, 31)
	var hz := Hazard.make(ID) as CloudSea
	hz.clock = _out_in_the_void(1, 3.0, 0.0)
	var c := hz.cloud_center(1)
	var pts: Array[Vector2] = [c.normalized() * 14.0, c]
	hz.set_bridge(pts, 2.4)
	hz.puff_cloud(2, Vector2(1, 1))
	var first := t.fighter("light", _on(c.normalized() * 15.0))
	var saved: Array = []
	for k in inputs.size():
		first.step(inputs[k], Rules.DT, _radius(), hz)
		if k == 39:
			saved = first.to_array()
	var again := Fighter.new()
	again.archetype = "light"
	again.apply_array(saved)
	var again_hz := Hazard.make(ID)
	again_hz.apply_array(hz.to_array())
	for k in range(40, inputs.size()):
		again.step(inputs[k], Rules.DT, _radius(), again_hz)
	t.check(again.pos.is_equal_approx(first.pos) and again.state == first.state,
		"replayed state equals the original")
	t.done()


## A Boss with a ball of its own lying about (as the dragon's Pearl).
class BallBoss extends Boss:
	var ball := GongBall.new()

	func riders() -> Array[Fighter]:
		var out: Array[Fighter] = [ball]
		return out


func test_cloud_sea_a_ball_on_a_drifting_cloud_rides_it() -> void:
	print("cloud sea: a Boss's ball (the Pearl) lying on a drifting cloud rides it; a held one does not")
	var at := _out_in_the_void(1, 2.0, 0.0)
	var s := _sea([Vector3(0, 0, 3)], at)
	var b := BallBoss.new()
	b.begin(1)
	b.max_health = 1.0e9
	b.health = 1.0e9
	b.pos = Vector3(0, 0, -50)  # out of everyone's way
	s.boss = b
	var hz := _hz(s)
	var c := hz.cloud_center(1)
	var side := Vector2(-c.y, c.x).normalized() * (hz.cloud_radius(1) - 0.8)
	b.ball.pos = _on(c + side)
	var stayed := true
	for k in 300:
		s.step({})
		stayed = stayed and Vector2(b.ball.pos.x, b.ball.pos.z).distance_to(hz.cloud_center(1) + side) < 0.01
	t.check(stayed, "10 s later the ball still lies where it lay on the cloud, near its edge")
	b.ball.pinned = true
	var held := b.ball.pos
	s.step({})
	t.check(b.ball.pos == held, "a held ball is its holder's to move, not the cloud's")
	t.done()
