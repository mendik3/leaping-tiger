extends RefCounted
## Frozen Pond: thin ice that cracks into holes that dunk fighters.

const ID := "frozen_pond"

var t: RuleTests


func _spot(i: int) -> Vector2:
	return Rules.ICE_THIN_SPOTS[i]


func _cracks(hz: Hazard, i: int) -> int:
	return (hz.get("cracks") as Array)[i]


func _watch(sim: RoundSim, n: int, kind: String, inputs := {}) -> Array:
	var seen: Array = []
	for k in n:
		sim.step(inputs)
		for ev: Dictionary in sim.events:
			if String(ev["t"]) == kind:
				seen.append(ev)
	return seen


## Fighter 1 swings at patch i from 1.3m on its centre side (aiming outward).
func _at_patch(i: int) -> RoundSim:
	var c := _spot(i)
	var from := c - c.normalized() * 1.3
	return t.fight_on(ID, Vector3(from.x, 0, from.y), Vector3(-c.x * 2.5, 0, -c.y * 2.5))


func _chop(sim: RoundSim, i: int) -> void:
	t.swing_at(sim, 6, _spot(i).normalized())
	t.run(sim, int(Rules.SWING_RECOVERY * Rules.TICK_RATE) + 2)


func test_thin_ice_lies_on_the_pond() -> void:
	print("frozen pond thin ice: patches on the pond, away from the spawns")
	var ok := true
	for i in Rules.ICE_THIN_SPOTS.size():
		var c := _spot(i)
		if c.length() + Rules.ICE_THIN_RADIUS > Rules.ICE_RADIUS:
			ok = false
		for players in [2, 3, 4]:
			for k in players:
				var ang := TAU * float(k) / float(players)
				if c.distance_to(Vector2(cos(ang), sin(ang)) * Rules.SPAWN_RADIUS) < Rules.ICE_THIN_RADIUS + 1.5:
					ok = false
	t.check(ok, "%d patches" % Rules.ICE_THIN_SPOTS.size())
	t.done()


func test_swings_crack_the_ice_into_a_hole() -> void:
	print("frozen pond thin ice: %d swings break a patch into a hole" % Rules.ICE_THIN_HITS)
	var sim := _at_patch(0)
	var hz := sim.hazard
	for k in Rules.ICE_THIN_HITS - 1:
		_chop(sim, 0)
		t.check(_cracks(hz, 0) == k + 1 and not hz.call("is_hole", 0), "swing %d: cracked, still ice" % (k + 1))
	var seen := []
	t.swing_at(sim, 6, _spot(0).normalized())
	for ev: Dictionary in sim.events:
		if String(ev["t"]) == "ice_crack":
			seen.append(ev)
	t.check(seen.size() == 1 and int(seen[0]["left"]) == 0, "the last crack is an event with none left")
	t.check(hz.call("is_hole", 0), "a hole now")
	for i in range(1, Rules.ICE_THIN_SPOTS.size()):
		if _cracks(hz, i) != 0:
			t.check(false, "patch %d was not touched" % i)
	t.done()


func test_spin_and_signature_crack_deeper() -> void:
	print("frozen pond thin ice: a spin cracks %d, a Bear's slam %d" % [Rules.ICE_CRACK_SPIN, Rules.ICE_CRACK_SIGNATURE])
	var sim := _at_patch(1)
	var full := int(ceilf((sim.fighters[1] as Fighter).stat("charge_time") * Rules.TICK_RATE)) + 2
	t.swing_at(sim, full, _spot(1).normalized())
	t.check(_cracks(sim.hazard, 1) == Rules.ICE_CRACK_SPIN, "spin: %d" % _cracks(sim.hazard, 1))
	var bear := RoundSim.new()
	bear.setup([{"id": 1, "animal": "bear"}, {"id": 2, "animal": "tiger"}], ID)
	(bear.fighters[1] as Fighter).pos = Vector3.ZERO
	(bear.fighters[2] as Fighter).pos = Vector3(0, 0, 7)
	bear.phase = RoundSim.Phase.FIGHT
	t.use_sig(bear)
	t.run(bear, int(float(Rules.signature("bear")["windup"]) * Rules.TICK_RATE) + 1)
	var all := true
	for i in Rules.ICE_THIN_SPOTS.size():
		if _cracks(bear.hazard, i) != Rules.ICE_CRACK_SIGNATURE:
			all = false
	t.check(all, "the slam from the middle cracks every patch by %d (not again by its aftershock)" % Rules.ICE_CRACK_SIGNATURE)
	t.done()


func _hole(sim: RoundSim, i: int) -> void:
	var cracks: Array = sim.hazard.get("cracks")
	cracks[i] = Rules.ICE_THIN_HITS


func test_walking_into_a_hole_is_a_dunk() -> void:
	print("frozen pond thin ice: walking into a hole dunks the fighter, once")
	var c := _spot(2)
	var sim := t.fight_on(ID, Vector3(c.x + 2.0, 0, c.y), Vector3(6, 0, 6))
	_hole(sim, 2)
	var f1: Fighter = sim.fighters[1]
	var dunks := _watch(sim, 20, "dunk", {1: t.frame(Vector2(-1, 0))})
	t.check(dunks.size() == 1 and int(dunks[0]["id"]) == 1, "dunked")
	t.check(f1.balance <= Rules.BALANCE_MAX - Rules.ICE_DUNK_DRAIN + 0.01, "soaked: balance %.0f" % f1.balance)
	var more := _watch(sim, 40, "dunk")
	t.check(more.is_empty() and f1.is_in(), "thrown clear, it does not fall back in")
	t.check(Vector2(f1.pos.x, f1.pos.z).distance_to(c) > Rules.ICE_HOLE_RADIUS, "and lands out of the hole")
	t.done()


func test_dodge_skims_over_a_hole() -> void:
	print("frozen pond thin ice: a dodge skims over a hole")
	var c := _spot(2)
	var sim := t.fight_on(ID, Vector3(c.x + 1.6, 0, c.y), Vector3(6, 0, 6))
	_hole(sim, 2)
	sim.step({1: t.frame(Vector2(-1, 0), Vector2.ZERO, false, true)})
	var dunks := _watch(sim, 6, "dunk", {1: t.frame(Vector2(-1, 0), Vector2.ZERO, false, true)})
	t.check(dunks.is_empty(), "no dunk mid-dodge")
	t.done()


func test_knockback_slide_cracks_once() -> void:
	print("frozen pond thin ice: a fighter sliding across a patch cracks it, once")
	var c := _spot(3)
	var sim := t.fight_on(ID, Vector3(c.x - 2.0, 0, c.y), Vector3(-6, 0, 6))
	(sim.fighters[1] as Fighter).launch(Vector3(6.0, 0.0, 0.0))
	_watch(sim, 30, "ice_crack")
	t.check(_cracks(sim.hazard, 3) == Rules.ICE_CRACK_BODY, "one crack (%d)" % _cracks(sim.hazard, 3))
	t.done()


func test_holes_do_not_touch_prediction() -> void:
	print("frozen pond thin ice: holes are not a movement hook; replay is unchanged")
	var hz := Hazard.make(ID)
	var cracks: Array = hz.get("cracks")
	for i in cracks.size():
		cracks[i] = Rules.ICE_THIN_HITS
	var plain := Hazard.make(ID)
	var a := t.fighter("light", Vector3(_spot(0).x, 0, _spot(0).y))
	var b := t.fighter("light", Vector3(_spot(0).x, 0, _spot(0).y))
	var inputs := t.random_inputs(90, 31)
	for k in inputs.size():
		a.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, hz)
		b.step(inputs[k], Rules.DT, Rules.ARENA_RADIUS, plain)
	t.check(a.pos.is_equal_approx(b.pos), "stepping a fighter over holes equals stepping it over ice")
	t.done()


func test_holes_freeze_over_next_round() -> void:
	print("frozen pond thin ice: a new Round has whole ice again; the client follows")
	var sim := _at_patch(0)
	for k in Rules.ICE_THIN_HITS:
		_chop(sim, 0)
	var client := Hazard.make(ID)
	client.apply_array(sim.hazard.to_array())
	t.check(client.call("is_hole", 0), "the client sees the hole")
	t.check(client.bot_avoid(Vector3(_spot(0).x + 0.3, 0, _spot(0).y)).length() > 0.5, "and bots steer away from it")
	var next := _at_patch(0)
	client.apply_array(next.hazard.to_array())
	t.check(not next.hazard.call("is_hole", 0) and not client.call("is_hole", 0), "whole again next Round")
	t.done()
