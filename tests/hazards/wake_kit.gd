extends RefCounted
## Helpers for the awakened-prop tests (test_*_awaken.gd). Not a suite: it
## has no test_* methods, so the runner only loads it.

var t: RuleTests


## A round in the FIGHT phase on arena `id`: fighter k + 1 at spots[k], of
## animals[k] (panda by default). teams: {id: team}, empty for free-for-all.
static func sim(id: String, spots: Array, animals: Array = [], teams: Dictionary = {}) -> RoundSim:
	var entries: Array = []
	for k in spots.size():
		var e := {"id": k + 1, "animal": animals[k] if k < animals.size() else "panda"}
		if teams.has(k + 1):
			e["team"] = teams[k + 1]
		entries.append(e)
	var s := RoundSim.new()
	s.setup(entries, id)
	for k in spots.size():
		var p: Vector3 = spots[k]
		(s.fighters[k + 1] as Fighter).pos = p
	s.phase = RoundSim.Phase.FIGHT
	return s


static func frame(move := Vector2.ZERO, aim := Vector2.ZERO, dodge := false, sig := false) -> InputFrame:
	var f := InputFrame.new()
	f.move = move
	f.aim = aim
	f.dodge = dodge
	f.signature = sig
	return f


static func parry() -> InputFrame:
	var f := InputFrame.new()
	f.parry = true
	return f


## Fighter `who` dodges along dir (one press), then everyone idles; n ticks in
## all. Returns every event of those ticks.
static func dodge(s: RoundSim, who: int, dir: Vector2, n: int) -> Array:
	return run(s, {who: frame(dir, dir, true)}, n)


## Fighter `who` faces dir and starts its Signature, then idles.
static func signature(s: RoundSim, who: int, dir: Vector2, n: int) -> Array:
	s.step({who: frame(Vector2.ZERO, dir)})
	return run(s, {who: frame(Vector2.ZERO, dir, false, true)}, n)


## Steps with `first` on the first tick and no input after; every event.
static func run(s: RoundSim, first: Dictionary, n: int) -> Array:
	var out: Array = []
	for k in n:
		s.step(first if k == 0 else {})
		out.append_array(s.events)
	return out


## Events of type `type` (and kind k, if given) in evs.
static func of(evs: Array, type: String, k := "") -> Array:
	return evs.filter(func(ev: Dictionary) -> bool:
		return String(ev["t"]) == type and (k == "" or String(ev.get("k", "")) == k))


static func flat(f: Fighter) -> Vector2:
	return Vector2(f.pos.x, f.pos.z)


## Fighter `who` charges a full Swing facing dir, then presses Dodge with the
## charge held: a Flash Cut. Charging runs first (its events are not
## returned); then n ticks from the cut.
static func flash_cut(s: RoundSim, who: int, dir: Vector2, n: int) -> Array:
	var f: Fighter = s.fighters[who]
	var hold := InputFrame.new()
	hold.aim = dir
	hold.swing = true
	for k in int(ceilf(f.stat("charge_time") * Rules.TICK_RATE)) + 2:
		s.step({who: hold})
	var cut := InputFrame.new()
	cut.aim = dir
	cut.move = dir
	cut.swing = true
	cut.dodge = true
	return run(s, {who: cut}, n)
