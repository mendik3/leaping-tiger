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
