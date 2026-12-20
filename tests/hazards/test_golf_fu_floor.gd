extends RefCounted
## Golf-Fu's core course engine (docs/golf-fu-engine.md): the modules and
## gimmick families, the floor interface with a Bridge and a Plank on the
## test hole "proving_ground", walls and Hedges, and the rebuilt Bamboo Bend
## (test hole "new_bamboo_bend", from tools/golf_fu_sketch.py).

var t: RuleTests

const HOLE := "proving_ground"
const BAMBOO := "new_bamboo_bend"


func _spec() -> Dictionary:
	return GolfFu.course(HOLE)


## The test hole's Bridge (railed) and Plank (railless), as floor pieces.
func _piece(kind: String) -> Dictionary:
	for piece: Dictionary in _spec()["floors"]:
		if String(piece["kind"]) == kind:
			return piece
	return {}


## A Round on hole `id` mid-fight: golfers ids 1.., balls at rest where begin
## put them.
func _round(id: String, animals: Array) -> RoundSim:
	var s := RoundSim.new()
	var entries: Array = []
	for k in animals.size():
		entries.append({"id": k + 1, "animal": animals[k]})
	s.setup(entries, id)
	s.phase = RoundSim.Phase.FIGHT
	return s


func _put(f: Fighter, at: Vector2) -> void:
	f.pos = Vector3(at.x, 0, at.y)
	f.vel = Vector3.ZERO


func _walk(dir: Vector2) -> InputFrame:
	var frame := InputFrame.new()
	frame.move = dir
	return frame


# --- Modules and gimmick families -------------------------------------------------

func test_gimmick_families_are_found_by_their_data_key() -> void:
	var families := GolfFuGimmicks.families(Rules.golf_fu_hole(HOLE))
	var keys: Array = []
	for g: GolfFuGimmick in families:
		keys.append(g.key)
	t.check(keys == ["bridges"] and families[0] is GolfFuBridges,
		"the test hole's \"bridges\" data brings in its family, gimmicks/bridges.gd (%s)" % [keys])
	t.check(GolfFuGimmicks.families(Rules.golf_fu_hole("serpent_switchback")).is_empty(),
		"a hole with no gimmick data has no families")
	var s := _round(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	t.check(course.gimmicks.size() == 1 and course.family("bridges") != null and course.family("nope") == null,
		"the Round's hole keeps one instance per family")
	# Its view state rides the snapshot after the balls, and the client's
	# hazard (Hazard.make, never begun) builds its families from it.
	var view := course.to_array()
	var client := Hazard.make(HOLE) as GolfFu
	client.apply_array(view)
	t.check(client.gimmicks.size() == 1 and client.balls.size() == 1 and String((view.back() as Array)[0]) == "g",
		"the snapshot carries the families' state last; a client builds them from it")
	t.done()


## Every number a hole's solids are made of comes back through one registry.
func test_solids_registry_has_discs_and_segments() -> void:
	var wall := GolfFuSolids.segment(Vector2(0, 0), Vector2(4, 0), 0.3, INF)
	var out := GolfFuSolids.push_out([wall], Vector2(2, 0.4), 0.0, 0.5, 0.3)
	t.check(is_equal_approx(out.y, 0.8) and is_equal_approx(out.x, 2.0), "a fighter is pushed straight off a wall segment (%s)" % out)
	t.check(GolfFuSolids.blocks_line([wall], Vector2(2, -3), Vector2(2, 3), 0.9)
		and not GolfFuSolids.blocks_line([wall], Vector2(6, -3), Vector2(6, 3), 0.9), "a wall segment blocks a Swing across it, not beside it")
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	t.check(course.solids(0.0).size() == (spec["bumpers"] as Array).size() + (spec["risers"] as Array).size()
		+ (spec["sliders"] as Array).size() + (spec["segments"] as Array).size(), "the hole's solids are its furniture and wall segments")
	t.done()


# --- The floor interface: Bridges --------------------------------------------------

func test_a_bridge_is_floor_with_its_own_height_and_progress() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	for kind: String in ["bridge", "plank"]:
		var piece := _piece(kind)
		var a: Vector2 = piece["a"]
		var b: Vector2 = piece["b"]
		var mid := a.lerp(b, 0.5)
		var across: Vector2 = (piece["dir"] as Vector2).orthogonal()
		var half := float(piece["half"])
		t.check(GolfFu.edge_room(spec, mid) < 0.0 or GolfFuPath.edge_room(spec, mid) < 0.0,
			"%s: its middle is over the void between the Legs" % kind)
		t.check(course.on_floor(mid, 0.0) and course.on_floor(mid + across * (half - 0.05), 0.0)
			and not course.on_floor(mid + across * (half + 0.05), 0.0), "%s: floor %.1f m either side of its line, no more" % [kind, half])
		var h_mid := course.floor_height(mid)
		var u := GolfFuFloor.span(piece, mid)
		t.check(is_equal_approx(h_mid, lerpf(float(piece["h0"]), float(piece["h1"]), u)),
			"%s: its height runs straight across the void, between the band's either side (%.2f)" % [kind, h_mid])
		var p_mid := course.progress_at(mid)
		var p_quarter := course.progress_at(a.lerp(b, 0.25))
		t.check(is_equal_approx(p_mid, lerpf(float(piece["s0"]), float(piece["s1"]), u)) and p_quarter < p_mid,
			"%s: progress runs evenly across the void from %.0f to %.0f m (%.1f at its middle)" % [kind, piece["s0"], piece["s1"], p_mid])
		# Where it overlaps the band, the band wins: its progress and height.
		var root := a + (piece["dir"] as Vector2) * 1.0
		t.check(absf(course.progress_at(root) - float(GolfFu.path_nearest(spec, root)[1])) < 0.001,
			"%s: on the band at its end, the band's progress" % kind)
		# The rim and the ledge round it, for Recovery and ledge grabs.
		var outside := mid + across * (half + 0.6)
		t.check(course.rim_outward(outside, 0.0).is_equal_approx(across)
			and course.ledge_spot(outside, 0.0, 0.1).distance_to(mid + across * (half + 0.1)) < 0.01
			and course.floor_inward(outside, 0.0).is_equal_approx(-across) and course.under_floor(mid, 0.0),
			"%s: its rim is its own edge, and back is toward its line" % kind)
	t.check(bool(_piece("bridge")["rails"]) and not bool(_piece("plank")["rails"]) and bool(spec["void_edges"]),
		"the Bridge has rails, the Plank none")
	t.done()


## Walking a Bridge end to end, or along the Leg across its mouth, the
## floor's progress and height never step (the band wins where they overlap).
func test_progress_and_height_never_step_at_a_bridge_mouth() -> void:
	# The flat test hole, and test_bridges (GolfFuBridges): sloping Legs and a
	# Plank leaving at a slant.
	for hole: String in [HOLE, "test_bridges"]:
		var spec := GolfFu.course(hole)
		var course := Hazard.make(hole) as GolfFu
		for piece: Dictionary in spec["floors"]:
			var a: Vector2 = piece["a"]
			var b: Vector2 = piece["b"]
			var lines: Array = []
			# Along it, on lines across its whole width.
			var across_dir := (piece["dir"] as Vector2).orthogonal()
			for k: float in [0.0, -0.5, 0.5, -0.9, 0.9, -0.99, 0.99]:
				var off := across_dir * k * float(piece["half"])
				lines.append([a + off, b + off])
			# Along the Leg past each mouth, just inside its edge and mid-way.
			for end: String in ["s_a", "s_b"]:
				var s0 := float(piece[end])
				for across: float in [0.0, -0.9, 0.9]:
					var w0 := GolfFu.width_at(spec, s0) - 0.3
					lines.append([GolfFu.path_point(spec, s0 - 4.0, across * w0), GolfFu.path_point(spec, s0 + 4.0, across * w0)])
			var worst_p := 0.0
			var worst_h := 0.0
			for line: Array in lines:
				var from: Vector2 = line[0]
				var to: Vector2 = line[1]
				var steps := ceili(from.distance_to(to) / 0.1)
				var last_p := course.progress_at(from)
				var last_h := course.floor_height(from)
				var last_dh := INF
				for i in range(1, steps + 1):
					var p := from.lerp(to, float(i) / steps)
					if not course.on_floor(p, 0.0):
						last_dh = INF
						continue
					var pr := course.progress_at(p)
					var h := course.floor_height(p)
					worst_p = maxf(worst_p, absf(pr - last_p))
					# A step, not a slope: the rise per step changing suddenly.
					if last_dh != INF:
						worst_h = maxf(worst_h, absf((h - last_h) - last_dh))
					last_dh = h - last_h
					last_p = pr
					last_h = h
			# (A kink where a steeper Bridge leaves a gentler Leg changes the rise
			# by up to 0.03 m a step; the steps this guards against were 0.2 m.)
			t.check(worst_p < 1.0 and worst_h < 0.05,
				"%s %s: 0.1 m steps over it, across its width, and past its mouths never jump (progress %.2f m, rise changing %.3f m at most)" % [
					hole, piece["kind"], worst_p, worst_h])
	t.done()


## A ball struck across the Bridge rolls over and onto the far Leg; one
## rolled at its rail is kept on.
func test_a_ball_crosses_the_bridge_and_its_rails_keep_it_on() -> void:
	var spec := _spec()
	var piece := _piece("bridge")
	var dir: Vector2 = piece["dir"]
	for aim: float in [0.0, 0.12]:
		var s := _round(HOLE, ["tiger"])
		var course := s.hazard as GolfFu
		course.stroke(1)
		var ball := course.ball_for(1)
		var start: Vector2 = piece["a"]
		ball.pos = Vector3(start.x, 0, start.y)
		var v := dir.rotated(aim) * 13.0
		ball.vel = Vector3(v.x, 0, v.y)
		var furthest := 0.0
		for i in ceili(4.0 / Rules.DT):
			s.step({})
			furthest = maxf(furthest, course.progress_at(Vector2(ball.pos.x, ball.pos.z)))
		var at := Vector2(ball.pos.x, ball.pos.z)
		t.check(not course.is_lost(1) and GolfFuPath.edge_room(spec, at) >= 0.0 and furthest > float(piece["s_b"]) - 1.0,
			"aimed %.2f rad off its line: over the Bridge onto the far Leg (progress %.0f), never lost" % [aim, furthest])
	t.done()


## A ball rolled off the Plank's side falls into the void, Dunked, and comes
## back to the end its stroke started from.
func test_a_ball_off_the_plank_dunks_back_to_its_end() -> void:
	var piece := _piece("plank")
	var s := _round(HOLE, ["tiger"])
	var course := s.hazard as GolfFu
	var ball := course.ball_for(1)
	var spot := (piece["a"] as Vector2).lerp(piece["b"], 0.3)
	ball.pos = Vector3(spot.x, 0, spot.y)
	course.stroke(1)
	t.check((course.struck_from[1] as Vector2).is_equal_approx(piece["a"]), "struck from on the Plank: its near end is the return spot")
	var side: Vector2 = (piece["dir"] as Vector2).orthogonal() * 5.0
	ball.vel = Vector3(side.x, 0, side.y)
	var dunked := false
	for i in ceili(2.0 / Rules.DT):
		s.events.clear()
		s.step({})
		for ev: Dictionary in s.events:
			dunked = dunked or (ev["t"] == "golf_fu_dunk" and bool(ev["void"]))
	var at := Vector2(ball.pos.x, ball.pos.z)
	t.check(dunked and not course.is_lost(1) and at.distance_to(piece["a"]) < 1.0,
		"it falls off the side, is Dunked and comes back at the Plank's end (%s)" % at)
	t.done()


## A golfer walks over the Bridge: its footing stays at the end it stepped
## on from while on it, and is taken again on the far Leg.
func test_a_fighter_crosses_the_bridge_and_stands_on_the_far_leg() -> void:
	var spec := _spec()
	var piece := _piece("bridge")
	var s := _round(HOLE, ["tiger", "panda"])
	var course := s.hazard as GolfFu
	var f: Fighter = s.fighters[2]
	var a: Vector2 = piece["a"]
	_put(f, a - (piece["dir"] as Vector2) * 1.0)
	var walked_on := false
	var footing_on_bridge := true
	for i in ceili(8.0 / Rules.DT):
		s.step({2: _walk(piece["dir"])})
		var at := Vector2(f.pos.x, f.pos.z)
		if GolfFuFloor.piece_under(course, spec, at) >= 0:
			walked_on = true
			footing_on_bridge = footing_on_bridge and GolfFuFloor.piece_under(course, spec, course.footing[2]) < 0 \
				and absf(course.progress_at(course.footing[2]) - float(piece["s_a"])) < 1.0
		if GolfFuPath.edge_room(spec, at) > 1.0 and course.progress_at(at) > float(piece["s_b"]) - 1.0 and GolfFuPath.edge_room(spec, at) > 2.0:
			break
	for i in ceili(0.6 / Rules.DT):
		s.step({})
	var p_footing := course.progress_at(course.footing[2])
	t.check(walked_on and footing_on_bridge and f.is_in(), "it walks over; on the Bridge its footing stays at the near end")
	t.check(absf(p_footing - float(piece["s_b"])) < 4.0, "standing on the far Leg, that is its footing (%.1f m along)" % p_footing)
	t.done()


## Knocked off the Bridge's side mid-way, a golfer comes back at the end it
## stepped on from, not on the far Leg nor mid-air.
func test_knocked_off_the_bridge_it_comes_back_at_its_entry_end() -> void:
	var spec := _spec()
	var piece := _piece("bridge")
	for from_b: bool in [false, true]:
		var s := _round(HOLE, ["tiger", "panda"])
		var course := s.hazard as GolfFu
		var f: Fighter = s.fighters[2]
		var dir: Vector2 = piece["dir"] * (-1.0 if from_b else 1.0)
		var entry: Vector2 = piece["b"] if from_b else piece["a"]
		_put(f, entry - dir * 1.0)
		for i in ceili(0.5 / Rules.DT):
			s.step({})  # stands on the Leg: its footing
		var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
		var i_on := 0
		while Vector2(f.pos.x, f.pos.z).distance_to(mid) > 0.6 and i_on < 200:
			s.step({2: _walk(dir)})
			i_on += 1
		# Knocked off, not Smashed, and not so far it lands on the Leg beyond.
		f.apply_hit(dir.orthogonal(), 1.0, 1.0)
		var fell := false
		for i in ceili(8.0 / Rules.DT):
			s.step({})
			fell = fell or s.ringout_times.has(2)
			if fell and not s.ringout_times.has(2):
				break
		var back: Fighter = s.fighters[2]
		var at := Vector2(back.pos.x, back.pos.z)
		var expect := float(piece["s_b"] if from_b else piece["s_a"])
		t.check(fell and back.is_in() and GolfFuPath.edge_room(spec, at) >= 0.0 and absf(course.progress_at(at) - expect) < 4.0,
			"stepped on from the %s end: back on that Leg by it (%.1f m along, the end is at %.1f)" % [
				"far" if from_b else "near", course.progress_at(at), expect])
	t.done()


# --- Walls and Hedges ----------------------------------------------------------------

## The test hole's Hedge (its middle Leg's outer edge, Rules "walls").
func _hedge() -> Array:
	return (_spec()["walls"] as Array)[0]


func _hedge_spot(across_from_edge: float) -> Array:
	var spec := _spec()
	var wall := _hedge()
	var s_mid := (float(wall[0]) + float(wall[1])) * 0.5
	var side := float(wall[2])
	var w := GolfFu.width_at(spec, s_mid)
	var d: Vector2 = GolfFu.path_at(spec, s_mid)[1]
	var out := Vector2(-d.y, d.x) * side
	return [GolfFu.path_point(spec, s_mid, side * (w + across_from_edge)), out, s_mid]


## Knocked as hard as a Golf-Fu strike goes, with lift or without: a Hedge
## holds the fighter.
func test_a_hedge_holds_a_fighter_however_hard_it_is_knocked() -> void:
	var spec := _spec()
	var ok := true
	var worst := ""
	var cases := 0
	for victim: String in ["mouse", "tiger", "elephant"]:
		for charge: float in [0.5, 1.0]:
			for lift: float in [1.0, 3.0]:
				var s := _round(HOLE, ["elephant", victim])
				var f: Fighter = s.fighters[2]
				var spot: Array = _hedge_spot(-1.5)
				_put(f, spot[0])
				for i in 10:
					s.step({})
				f.apply_hit(spot[1], charge, 3.0 * Rules.GOLF_FU_KNOCK_MULT, 1.0, lift)
				cases += 1
				for i in ceili(3.0 / Rules.DT):
					s.step({})
					var room := GolfFuPath.edge_room(spec, Vector2(f.pos.x, f.pos.z))
					if room < f.stat("radius") - 0.01 or s.ringout_times.has(2):
						ok = false
						worst = "%s charge %.1f lift %.0f: %.2f m inside the edge" % [victim, charge, lift, room]
	t.check(ok and cases >= 12, "knocked straight at it, with lift, it never goes over (%d knocks; %s)" % [cases, worst])
	t.done()


## A Smash always rings out, walls or not: Smashed straight at the Hedge or
## slanting along it, however weakly, the fighter flies over it and is rung
## out within a couple of seconds, then comes back where it was Smashed from,
## never further along, wherever it came down (Hazard.smash_flies_through).
func test_a_smash_into_a_hedge_always_rings_out() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	var ok := true
	var worst := ""
	var cases := 0
	var on_later := 0
	for victim: String in ["mouse", "tiger", "elephant"]:
		for charge: float in [0.0, 1.0]:
			for turn: float in [0.0, 0.6, -0.6]:
				var s := _round(HOLE, ["elephant", victim])
				var f: Fighter = s.fighters[2]
				var spot: Array = _hedge_spot(-1.5)
				_put(f, spot[0])
				for i in 10:
					s.step({})
				f.balance = 0.0
				f.apply_hit((spot[1] as Vector2).rotated(turn), charge, Rules.GOLF_FU_KNOCK_MULT)
				cases += 1
				if not f.smash_out:
					ok = false
					worst = "%s: no Smash at zero Balance" % victim
				var got := _smash_and_back(s, 2)
				var out_at := float(got[0])
				var back: Vector2 = got[1]
				var landed: Vector2 = got[2]
				if course.progress_at(landed) > float(spot[2]) + 5.0:
					on_later += 1
				var far := back.distance_to(spot[0] as Vector2) if back != Vector2.INF else INF
				var ahead := course.progress_at(back) - float(spot[2]) if back != Vector2.INF else INF
				if out_at < 0.0 or out_at > 2.0 or far > SMASH_BACK_NEAR or ahead > 1.0:
					ok = false
					worst = "%s charge %.1f turn %.1f: rung out at %.2f s, back %.1f m from the Smash, %.1f m further along" % [
						victim, charge, turn, out_at, far, ahead]
	t.check(ok and cases >= 18, "Smashed into a Hedge, it always rings out and comes back where it was Smashed (%d Smashes; %s)" % [cases, worst])
	print("    (%d of them came down on a later stretch)" % on_later)
	t.done()


## How far (m) from the spot it was Smashed from a fighter may come back
## (moved in off the edge and clear of solids, Rules.GOLF_FU_RESPAWN_EDGE).
const SMASH_BACK_NEAR := 3.5


## Steps until fighter id is rung out and back: [s to the Ring-out (-1:
## none), where it came back (INF: not yet), where it was when rung out].
func _smash_and_back(s: RoundSim, id: int) -> Array:
	var out_at := -1.0
	var back := Vector2.INF
	var landed := Vector2.INF
	for i in ceili(8.0 / Rules.DT):
		var before: Fighter = s.fighters[id]
		var was := Vector2(before.pos.x, before.pos.z)
		s.step({})
		var g: Fighter = s.fighters[id]
		if out_at < 0.0 and s.ringout_times.has(id):
			out_at = i * Rules.DT
			landed = was
		if out_at >= 0.0 and back == Vector2.INF and g.is_in():
			back = Vector2(g.pos.x, g.pos.z)
	return [out_at, back, landed]


## Smashed down the fairway or across the bends, from anywhere along a
## winding hole, a fighter comes back where it was Smashed, never further
## along the course than that, however far on it came down: a Smash is never
## a shortcut.
func test_a_smash_never_moves_anyone_on() -> void:
	var ok := true
	var worst := ""
	var cases := 0
	var on_later := 0
	for hole: String in [HOLE, BAMBOO]:
		var spec := GolfFu.course(hole)
		var course := Hazard.make(hole) as GolfFu
		var length := GolfFu.path_length(spec)
		for k in 5:
			var s_at := length * (0.15 + 0.17 * k)
			var at: Vector2 = GolfFu.path_point(spec, s_at, 0.0)
			var ahead: Vector2 = GolfFu.path_at(spec, s_at)[1]
			for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
				var s := _round(hole, ["elephant", "tiger"])
				var f: Fighter = s.fighters[2]
				_put(f, at)
				for i in 10:
					s.step({})
				var from := progress_of(s, f)
				f.balance = 0.0
				f.apply_hit(ahead.rotated(turn), 1.0, Rules.GOLF_FU_KNOCK_MULT)
				if not f.smash_out:
					continue
				cases += 1
				var got := _smash_and_back(s, 2)
				var back: Vector2 = got[1]
				var landed: Vector2 = got[2]
				var hz := s.hazard as GolfFu
				if landed != Vector2.INF and hz.progress_at(landed) > from + 5.0:
					on_later += 1
				var far := back.distance_to(at) if back != Vector2.INF else INF
				var on := hz.progress_at(back) - from if back != Vector2.INF else INF
				if float(got[0]) < 0.0 or far > SMASH_BACK_NEAR or on > 1.0:
					ok = false
					worst = "%s at %.0f m, turn %.1f: back %.1f m from the Smash, %.1f m further along" % [hole, s_at, turn, far, on]
	t.check(ok and cases >= 40, "Smashed anywhere, a fighter comes back where it was Smashed, never further along (%d Smashes; %s)" % [cases, worst])
	t.check(on_later >= 5, "and some of those Smashes came down on a later stretch (%d)" % on_later)
	t.done()


func progress_of(s: RoundSim, f: Fighter) -> float:
	return (s.hazard as GolfFu).progress_at(Vector2(f.pos.x, f.pos.z))


## Away from any wall a Smash on Golf-Fu still flings the fighter off.
func test_a_smash_away_from_walls_still_rings_out() -> void:
	var spec := _spec()
	var s := _round(HOLE, ["elephant", "tiger"])
	var f: Fighter = s.fighters[2]
	# The far side of the Leg from the Hedge, knocked toward the Hedge's Leg middle.
	var spot: Array = _hedge_spot(0.0)
	var s_mid := float(spot[2])
	var other := GolfFu.path_point(spec, s_mid, -float(_hedge()[2]) * (GolfFu.width_at(spec, s_mid) - 1.0))
	_put(f, other)
	for i in 10:
		s.step({})
	f.balance = 0.0
	f.apply_hit(-(spot[1] as Vector2), 1.0, 3.0 * Rules.GOLF_FU_KNOCK_MULT)
	var gone := false
	for i in ceili(6.0 / Rules.DT):
		s.step({})
		gone = gone or s.ringout_times.has(2)
	t.check(f.smash_out or gone, "Smashed out over the open side: rung out (%s)" % ("rung out" if gone else "still in"))
	t.done()


## Dodging, a Flash Cut and Auntie Yaya's glide into the Hedge: held too.
func test_a_hedge_holds_dodges_dashes_and_glides() -> void:
	var spec := _spec()
	for animal: String in ["tiger", "duck", "monkey"]:
		var s := _round(HOLE, [animal])
		var f: Fighter = s.fighters[1]
		var spot: Array = _hedge_spot(-2.0)
		_put(f, spot[0])
		for i in 5:
			s.step({})
		var held := true
		for move: String in ["dodge", "signature", "high"]:
			_put(f, spot[0])
			f._enter(Fighter.State.NORMAL)
			f.sig_cooldown = 0.0
			for i in ceili(2.5 / Rules.DT):
				var frame := _walk(spot[1])
				frame.aim = spot[1]
				frame.dodge = move == "dodge" and i % 8 == 0
				frame.signature = move == "signature" and i == 0
				if move == "high" and i == 0:
					# Flying high over it, fast: as tall as anything gets.
					f._enter(Fighter.State.KNOCKBACK)
					var v: Vector2 = (spot[1] as Vector2) * Rules.KNOCKBACK_SPEED_MAX
					f.vel = Vector3(v.x, 12.0, v.y)
				s.step({1: frame})
				if GolfFuPath.edge_room(spec, Vector2(f.pos.x, f.pos.z)) < f.stat("radius") - 0.01 or s.ringout_times.has(1):
					held = false
		t.check(held, "%s: dodging, its Signature and a fast high knock into the Hedge never cross it" % animal)
	t.done()


## A golfer out over the void is kept out by a Hedge (no skipping onto the Leg
## behind it), and a ball is kept in like a rail.
func test_a_hedge_keeps_the_void_out_and_balls_in() -> void:
	var spec := _spec()
	var course := Hazard.make(HOLE) as GolfFu
	var radius := 0.55
	var ok := true
	for start: float in [-radius - 0.01, 0.2]:
		# From just inside, then from out in the wall's far half: moved one
		# tick of the fastest knock outward, or inward.
		var spot: Array = _hedge_spot(start)
		var at: Vector2 = spot[0]
		var way: Vector2 = spot[1] if start < 0.0 else -(spot[1] as Vector2)
		if start > 0.0:
			at = _hedge_spot(Rules.GOLF_FU_WALL_DEPTH + radius)[0]
		var moved := at + way * Rules.KNOCKBACK_SPEED_MAX * Rules.DT
		var held := course.resolve_solid(Vector3(moved.x, 2.0, moved.y), radius)
		var room := GolfFuPath.edge_room(spec, Vector2(held.x, held.z))
		ok = ok and (room >= radius - 0.001 if start < 0.0 else room <= -Rules.GOLF_FU_WALL_DEPTH - radius + 0.001)
	t.check(ok, "a fighter is held on its own side, even moving 0.93 m in a tick, at any height")
	var s := _round(HOLE, ["tiger"])
	var c := s.hazard as GolfFu
	c.stroke(1)
	var ball := c.ball_for(1)
	var spot: Array = _hedge_spot(-1.5)
	ball.pos = Vector3((spot[0] as Vector2).x, 0, (spot[0] as Vector2).y)
	var v: Vector2 = (spot[1] as Vector2) * 15.0
	ball.vel = Vector3(v.x, 0, v.y)
	var furthest := INF
	for i in ceili(1.0 / Rules.DT):
		s.step({})
		furthest = minf(furthest, GolfFuPath.edge_room(spec, Vector2(ball.pos.x, ball.pos.z)))
	t.check(not c.is_lost(1) and furthest >= Rules.GONG_BALL_RADIUS - 0.001, "a ball bounces off it like a rail")
	t.done()


## hedges_needed finds edges near a far Leg (Rules.GOLF_FU_HEDGE_GAP), and
## none where Legs are well apart.
func test_hedges_go_where_a_far_leg_is_close() -> void:
	t.check(GolfFuWalls.hedges_needed(_spec()).is_empty(), "the test hole's Legs are far enough apart for none")
	# A tight hairpin: two Legs 7 m apart edge to edge.
	var raw := {"title": "Hairpin", "tee": Vector2(-20, 0), "cup": Vector2(-20, 13),
		"path": [Vector2(-25, 0), Vector2(20, 0), Vector2(20, 13), Vector2(-25, 13)],
		"width": 3.0, "bend": 6.0, "heights": [0.0, 0.0, 0.0, 0.0]}
	var spec := GolfFuPath._resolve(raw, "test_hairpin")
	var need := GolfFuWalls.hedges_needed(spec)
	var sides := {}
	for h: Array in need:
		sides[float(h[0])] = true
	t.check(not need.is_empty() and sides.has(1.0) and not sides.has(-1.0),
		"a hairpin's two Legs 7 m apart need Hedges on their inner edges (%s)" % [need])
	t.done()


# --- The rebuilt Bamboo Bend --------------------------------------------------------

func test_new_bamboo_bend_has_the_sketch_shape() -> void:
	var spec := GolfFu.course(BAMBOO)
	var raw := Rules.golf_fu_hole(BAMBOO)
	var length := GolfFu.path_length(spec)
	t.check(not Rules.GOLF_FU_COURSES.has(BAMBOO) and absf(length - 150.68) < 0.05,
		"a test hole, 151 m long as the sketch (%.2f)" % length)
	t.check(absf(float(GolfFu.path_nearest(spec, spec["tee"])[1]) - 4.0) < 0.01
		and absf(float(GolfFu.path_nearest(spec, spec["cup"])[1]) - 146.0) < 0.01, "its tee is 4 m along, its cup 146 m")
	var ok := true
	for station: Vector2 in raw["stations"]:
		ok = ok and is_equal_approx(GolfFu.width_at(spec, station.x), station.y)
	t.check(ok and is_equal_approx(GolfFu.width_at(spec, 95.0), 3.0), "its widths are the sketch's stations (3 m half-width in the gauntlet)")
	var steepest := 0.0
	var s := 0.0
	while s < length:
		steepest = maxf(steepest, absf(GolfFu.width_at(spec, s + 0.1) - GolfFu.width_at(spec, s)) / 0.1)
		s += 0.1
	# The sketch keeps each taper to 0.2 m per m on average; eased in and out,
	# it is steepest at 1.5 times that, in its middle.
	t.check(steepest <= 0.3 + 0.005, "tapers gently (at most %.2f m per m)" % steepest)
	# Bends wider than the fairway, Legs apart, no Hedge needed.
	var arcs_ok := true
	for piece: Array in GolfFu._shape(spec)["pieces"]:
		if int(piece[0]) == 1:
			arcs_ok = arcs_ok and float(piece[2]) > GolfFu.width_at(spec, float(piece[5]) + float(piece[6]) * 0.5) + 0.5
	t.check(arcs_ok and GolfFuWalls.hedges_needed(spec).is_empty(), "every bend is wider than its half-width, and no Hedge is needed")
	var gauntlet: Array = (spec["walls"] as Array)[0]
	t.check(is_equal_approx(float(gauntlet[0]), 88.5) and is_equal_approx(float(gauntlet[1]), 101.5) and is_zero_approx(float(gauntlet[2])),
		"the gauntlet's bamboo walls line both sides from 88.5 to 101.5 m")
	# Every piece of furniture on the floor.
	var course := Hazard.make(BAMBOO) as GolfFu
	var room := Rules.GONG_BALL_RADIUS
	var on := true
	for o: Vector3 in spec["bumpers"]:
		on = on and course.on_floor(Vector2(o.x, o.y), 0.0, o.z + room)
	for r: Vector4 in spec["risers"]:
		on = on and course.on_floor(Vector2(r.x, r.y), 0.0, r.z + room)
	for slider: Array in spec["sliders"]:
		for end: Vector2 in [slider[0], slider[1]]:
			on = on and course.on_floor(end, 0.0, float(slider[2]))
	t.check(on, "its bumpers, Riser and Sliders stand on the fairway")
	t.done()


## A lone bot of each size holes out, through the walled gauntlet, never
## going off inside it.
func test_a_bot_holes_out_on_new_bamboo_bend() -> void:
	for animal: String in ["mouse", "tiger", "elephant"]:
		var s := _round(BAMBOO, [animal])
		var course := s.hazard as GolfFu
		var brain := BotBrain.new(1)
		var fell := false
		var ticks := 0
		var through := false
		for i in ceili(180.0 / Rules.DT):
			var f: Fighter = s.fighters[1]
			var was := course.progress_at(Vector2(f.pos.x, f.pos.z))
			s.step({1: brain.think_in_sim(s, 1)})
			# Off in the walled lane is the floor's fault; off by the cup's dummy
			# is bot play (bots are a crash check, not the yardstick).
			fell = fell or (s.ringout_times.has(1) and was > 88.0 and was < 102.0)
			through = through or course.progress_at(Vector2(f.pos.x, f.pos.z)) > 102.0
			ticks = i
			if s.phase != RoundSim.Phase.FIGHT:
				break
		t.check(course.holed and through and not fell,
			"%s bot: through the gauntlet and holed out in %.0f s, never off in its walled lane" % [animal, ticks * Rules.DT])
	t.done()


## Client prediction (ADR 0003) on the new Bamboo Bend: by the bamboo row,
## in the walled gauntlet, and on the test hole's Bridge and by its Hedge.
func test_prediction_replay_on_new_bamboo_bend_and_the_bridge() -> void:
	var inputs := t.random_inputs(150, 43)
	for case: Array in [[BAMBOO, 15.0, 0.0], [BAMBOO, 95.0, 1.0], [HOLE, -1.0, 0.0], [HOLE, -2.0, 0.0]]:
		var hole := String(case[0])
		var spec := GolfFu.course(hole)
		var at := GolfFu.path_point(spec, float(case[1]), float(case[2])) if float(case[1]) >= 0.0 else Vector2.ZERO
		var push := Vector2.RIGHT
		if float(case[1]) == -1.0:
			var piece := _piece("bridge")
			at = (piece["a"] as Vector2).lerp(piece["b"], 0.4)
			push = (piece["dir"] as Vector2).orthogonal()
		elif float(case[1]) == -2.0:
			var spot: Array = _hedge_spot(-1.0)
			at = spot[0]
			push = spot[1]
		else:
			push = -((GolfFu.path_at(spec, float(case[1]))[1] as Vector2).orthogonal())
		var server := t.fighter("light", Vector3(at.x, 0, at.y))
		var hz := Hazard.make(hole)
		var snapshot: Array = []
		for i in inputs.size():
			if i == 70:
				server.apply_hit(push, 1.0, 1.0)
			server.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, hz)
			if i == 59:
				snapshot = server.to_array()
		var client := Fighter.new()
		client.archetype = "light"
		client.apply_array(snapshot)
		var client_hz := Hazard.make(hole)
		client_hz.apply_array(hz.to_array())
		for i in range(60, inputs.size()):
			if i == 70:
				client.apply_hit(push, 1.0, 1.0)
			client.step(inputs[i], Rules.DT, Rules.GONG_ARENA_RADIUS, client_hz)
		t.check(client.pos.is_equal_approx(server.pos) and client.state == server.state,
			"%s %s: replayed state equals the server's" % [hole, case])
	t.done()


## A lone bot whose ball rests in the middle of the Bridge or the Plank
## walks onto it, plays along it and holes out (it used to stand at the
## Leg's edge beside it for good).
func test_a_bot_plays_a_ball_resting_on_a_bridge() -> void:
	for kind: String in ["bridge", "plank"]:
		for animal: String in ["tiger", "monkey", "frog", "elephant"]:
			var s := _round(HOLE, [animal])
			var course := s.hazard as GolfFu
			course.stroke(1)
			var piece := _piece(kind)
			var mid := (piece["a"] as Vector2).lerp(piece["b"], 0.5)
			course.ball_for(1).pos = Vector3(mid.x, 0, mid.y)
			var near: Vector2 = piece["a"]
			_put(s.fighters[1], near + Vector2(0, 0.5))
			var brain := BotBrain.new(1)
			var took := 0.0
			for i in ceili(60.0 / Rules.DT):
				s.step({1: brain.think_in_sim(s, 1)})
				took = i * Rules.DT
				if course.holed:
					break
			t.check(course.holed, "%s, ball mid-%s: holed out in %.0f s (%d strokes)" % [animal, kind, took, course.strokes[1]])
	t.done()
