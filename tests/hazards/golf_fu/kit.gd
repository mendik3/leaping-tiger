class_name GolfFuTestKit
extends RefCounted
## Helpers for Golf-Fu gimmick tests (docs/golf-fu-engine.md). A family's
## tests live in tests/hazards/test_golf_fu_<key>.gd (found by folder, like
## every hazard suite) and use its own test holes; every family's test holes
## also get a rollback check (tests/net/test_rollback.gd) and a view build
## (tests/test_rules.gd) without anyone editing those files.

const GIMMICKS := "res://scripts/shared/hazards/golf_fu/gimmicks"
const Rollback := preload("res://tests/net/test_rollback.gd")


## Every gimmick family's test hole ids (from the family files: tests run
## from the source tree, where the folder can be listed), sorted.
static func family_test_holes() -> Array[String]:
	var out: Array[String] = []
	var files := Array(DirAccess.get_files_at(GIMMICKS))
	files.sort()
	for file: String in files:
		if not file.ends_with(".gd"):
			continue
		var script := load("%s/%s" % [GIMMICKS, file]) as GDScript
		for id: Variant in (script.call("test_holes") as Dictionary).keys():
			out.append(String(id))
	out.sort()
	return out


## A Round on hole `id` mid-fight: golfers ids 1.., balls where begin put them.
static func round_on(id: String, animals: Array) -> RoundSim:
	var s := RoundSim.new()
	var entries: Array = []
	for k in animals.size():
		entries.append({"id": k + 1, "animal": animals[k]})
	s.setup(entries, id)
	s.phase = RoundSim.Phase.FIGHT
	return s


static func put(f: Fighter, at: Vector2) -> void:
	f.pos = Vector3(at.x, 0, at.y)
	f.vel = Vector3.ZERO


## A real Swing on hole `hole`: a lone `animal` stands behind its ball, at
## rest on the ground at `at`, and holds Swing (packed InputFrames, aiming
## along `way`) for `charge` of its charge time. With `chase` it then sprints
## after the ball and Swings again (at `again`) whenever it rests within reach
## ahead (as a player trying to push it on). It presses Swing `wait` s into
## the fight (standing ready till then). Runs `secs` s more, or until the
## ball rests. Returns {"v0": launch speed, "top": furthest path s the ball
## reached, "end": (s, across) where it ended, "f_top": furthest path s the
## fighter reached, "swings": how many, "events": {type: count}}.
static func swing(hole: String, animal: String, at: Vector2, way: Vector2, charge: float, secs := 12.0,
		chase := false, again := 0.5, wait := 0.0) -> Dictionary:
	var s := round_on(hole, [animal])
	var course := s.hazard as GolfFu
	var spec := course.layout()
	var f: Fighter = s.fighters[1]
	var b := course.ball_for(1)
	way = way.normalized()
	b.pos = Vector3(at.x, 0.0, at.y)
	b.vel = Vector3.ZERO
	course.struck_from[1] = at
	put(f, at - way * (f.stat("radius") + Rules.GONG_BALL_RADIUS + 0.3))
	f.facing = way
	var stand := Vector2(f.pos.x, f.pos.z)
	while s.fight_time < wait - 0.001:
		var idle := InputFrame.new()
		idle.aim = way
		s.step({1: InputFrame.unpack(idle.pack())})
		b.pos = Vector3(at.x, 0.0, at.y)
		b.vel = Vector3.ZERO
		put(f, stand)
	var hold := ceili(charge * f.stat("charge_time") / Rules.DT) + (3 if charge > 0.999 else 1)
	var held := 0
	var charging := true
	var still := 0
	var out := {"v0": 0.0, "top": -INF, "f_top": -INF, "swings": 0, "events": {}}
	var events: Dictionary = out["events"]
	for i in ceili(secs / Rules.DT):
		var fr := InputFrame.new()
		fr.aim = way
		var bp := Vector2(b.pos.x, b.pos.z)
		var fp := Vector2(f.pos.x, f.pos.z)
		var v := Vector2(b.vel.x, b.vel.z)
		if charging:
			fr.swing = held < hold
			held += 1
			if held > hold + 2:
				charging = false
				out["swings"] = int(out["swings"]) + 1
				hold = ceili(again * f.stat("charge_time") / Rules.DT) + 1
		elif chase:
			var ahead := (bp - fp).dot(way)
			var side := absf((bp - fp).dot(way.orthogonal()))
			if ahead > 0.3 and ahead < f.stat("reach") * 0.8 and side < 0.6 and v.length() < 1.5:
				charging = true
				held = 0
			else:
				var to := bp - way * 1.3 - fp
				fr.move = to.normalized() if to.length() > 0.2 else Vector2.ZERO
				fr.sprint = true
		s.step({1: InputFrame.unpack(fr.pack())})
		for ev: Dictionary in s.events:
			events[String(ev["t"])] = int(events.get(String(ev["t"]), 0)) + 1
		if float(out["v0"]) == 0.0 and v.length() < 0.5 and b.vel.length() > 0.5:
			out["v0"] = Vector2(b.vel.x, b.vel.z).length()
		out["top"] = maxf(float(out["top"]), GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z)).x)
		out["f_top"] = maxf(float(out["f_top"]), GolfFuPath.path_coords(spec, Vector2(f.pos.x, f.pos.z)).x)
		if not chase and float(out["v0"]) > 0.0 and b.vel.length() < 0.02:
			still += 1
			if still > 45:
				break
		else:
			still = 0
	out["end"] = GolfFuPath.path_coords(spec, Vector2(b.pos.x, b.pos.z))
	return out


## Two peers play hole `id` with bots for `ticks` ticks from the same inputs
## (poke(m: MatchSim, tick) may stir things up on both, the same way): their
## checksums must never differ, and a state saved at tick 700 and restored
## must carry on exactly. Returns {"strokes", "dunks", "ringouts", "events":
## {type: count}} for more checks.
static func rollback(t: RuleTests, id: String, ticks := 1500, poke := Callable()) -> Dictionary:
	var kit := Rollback.new()
	var entries: Array = []
	var picks := ["elephant", "duck", "monkey", "frog"]
	for i in picks.size():
		entries.append({"id": i + 1, "animal": picks[i]})
	var a := MatchSim.new()
	a.setup(entries, "dojo", false, false, 23, false, 1, false, true, "", 0, id)
	var b := MatchSim.new()
	b.setup(entries, "dojo", false, false, 23, false, 1, false, true, "", 0, id)
	var brains := kit.brains_for(a, 5)
	var differ := 0
	var saved: Array = []
	var replay: Array[Dictionary] = []
	var after: Array[int] = []
	var strokes := 0
	var counts := {}
	var save_at := mini(700, ticks / 2)
	for i in ticks:
		if poke.is_valid() and a.sim.phase == RoundSim.Phase.FIGHT:
			poke.call(a, i)
			poke.call(b, i)
		if i == save_at:
			saved = SimState.from_bytes(SimState.to_bytes(SimState.capture(a)))
		var inp := kit.bot_inputs(a, brains)
		a.step(kit.frames_of(inp))
		b.step(kit.frames_of(inp))
		for ev: Dictionary in a.events:
			counts[String(ev["t"])] = int(counts.get(String(ev["t"]), 0)) + 1
		if kit.sum_of(a) != kit.sum_of(b):
			differ += 1
		if i >= save_at and i < save_at + 200:
			replay.append(inp)
			after.append(kit.sum_of(a))
		var course := a.sim.hazard as GolfFu
		if course != null:
			var now := 0
			for fid: int in course.strokes:
				now += int(course.strokes[fid])
			strokes = maxi(strokes, now)
	var c := SimState.restore(saved) as MatchSim
	var same := true
	for i in replay.size():
		c.step(kit.frames_of(replay[i]))
		same = same and kit.sum_of(c) == after[i]
	t.check(a.golf_fu and differ == 0, "%s: %d ticks, checksums never differ (%d did; %d strokes)" % [id, ticks, differ, strokes])
	t.check(same, "%s: a restored state carries on exactly like the original" % id)
	return {"strokes": strokes, "dunks": int(counts.get("golf_fu_dunk", 0)), "ringouts": int(counts.get("ringout", 0)),
		"events": counts}
