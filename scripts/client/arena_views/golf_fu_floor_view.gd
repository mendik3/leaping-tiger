class_name GolfFuFloorView
extends RefCounted
## The look of a winding Golf-Fu hole's walls and floor pieces
## (docs/golf-fu-engine.md), drawn from the hole's resolved data as the
## simulation has them (GolfFuWalls, GolfFuFloor): edge walls by kind
## (Hedges, bamboo walls, balustrades), free-standing wall segments, and
## Bridges and Planks across the void. Built once with the hole's view.

const WALL_HEIGHTS := {"hedge": 1.7, "bamboo": 2.1, "balustrade": 1.1}
const WALL_THICK := 0.45  ## m, drawn from the fairway's edge outward
const WALL_STEP := 0.5  ## m along the path per drawn piece of edge wall
const DECK := 0.3  ## m thick, a bridge's deck
const BRIDGE_RAIL := 0.55  ## m high, a railed bridge's handrail
const PIER_STEP := 6.0  ## m between the piers under a bridge
const DECK_LIP := 0.4  ## m a deck runs on over the band past where it leaves it
const DECK_RAISE := 0.03  ## m a deck's top stands over the floor (no z-fighting)


## Every edge wall and wall segment on the hole. h: the ground height at a
## spot (x, z) (the view's _h).
static func build_walls(view: Node3D, spec: Dictionary, h: Callable) -> void:
	var leaves := ModelKit.mat(Color("2f5a2e"))
	var leaves_lit := ModelKit.mat(Color("4d7d3c"))
	var cane := ModelKit.mat(Color("9fb45a"))
	var node := ModelKit.mat(Color("6d7f35"))
	var stone := ModelKit.mat(Color("cfc6ad"))
	var stone_dark := ModelKit.mat(Color("9c927a"))
	for wall: Array in spec.get("walls", []):
		var kind := String(wall[3]) if wall.size() > 3 else "hedge"
		var height := float(WALL_HEIGHTS.get(kind, 1.5))
		var z := float(wall[2])
		for side: float in ([-1.0, 1.0] if is_zero_approx(z) else [signf(z)]):
			var s := float(wall[0])
			var k := 0
			while s < float(wall[1]) - 0.001:
				var s1 := minf(s + WALL_STEP, float(wall[1]))
				var mid := (s + s1) * 0.5
				var d: Vector2 = GolfFu.path_at(spec, mid)[1]
				var out := Vector2(-d.y, d.x) * side
				var at := GolfFu.path_point(spec, mid, side * (GolfFu.width_at(spec, mid) + WALL_THICK * 0.5))
				var ground := float(h.call(at))
				var yaw := atan2(-d.y, d.x)
				match kind:
					"bamboo":
						# A row of canes, a little uneven, with a cross tie.
						for j in 2:
							var cane_at := at + d * ((j - 0.5) * WALL_STEP * 0.5) + out * (0.08 * ((k + j) % 3 - 1))
							var tall := height * (0.92 + 0.08 * float((k * 7 + j * 3) % 5) / 4.0)
							ModelKit.part(view, ModelKit.cyl(0.09, 0.1, tall), cane, Vector3(cane_at.x, ground + tall * 0.5, cane_at.y))
							ModelKit.part(view, ModelKit.cyl(0.105, 0.105, 0.05), node, Vector3(cane_at.x, ground + tall * 0.55, cane_at.y))
						ModelKit.part(view, ModelKit.box(Vector3(s1 - s + 0.02, 0.07, 0.07)), node,
							Vector3(at.x, ground + height * 0.7, at.y), Vector3(0, yaw, 0))
					"balustrade":
						ModelKit.part(view, ModelKit.box(Vector3(s1 - s + 0.02, 0.18, WALL_THICK)), stone,
							Vector3(at.x, ground + height - 0.09, at.y), Vector3(0, yaw, 0))
						ModelKit.part(view, ModelKit.box(Vector3(0.16, height - 0.18, 0.16)), stone_dark,
							Vector3(at.x, ground + (height - 0.18) * 0.5, at.y), Vector3(0, yaw, 0))
					_:
						# A clipped hedge, lumpy on top.
						ModelKit.part(view, ModelKit.box(Vector3(s1 - s + 0.06, height, WALL_THICK)), leaves,
							Vector3(at.x, ground + height * 0.5, at.y), Vector3(0, yaw, 0))
						ModelKit.part(view, ModelKit.sphere(WALL_THICK * 0.62), leaves_lit,
							Vector3(at.x, ground + height - 0.05, at.y), Vector3.ZERO, Vector3(1.2, 0.7, 1.2))
				s = s1
				k += 1
	for segment: Array in spec.get("segments", []):
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var half := float(segment[2])
		var mid := a.lerp(b, 0.5)
		var d := a.direction_to(b)
		var ground := float(h.call(mid))
		var height := float(WALL_HEIGHTS.get(String(segment[3]), 1.1))
		ModelKit.part(view, ModelKit.box(Vector3(a.distance_to(b) + half * 2.0, height, half * 2.0)), stone,
			Vector3(mid.x, ground + height * 0.5, mid.y), Vector3(0, atan2(-d.y, d.x), 0))


## A floor piece (one of spec "floors") as a timber deck across the void
## (and a short lip onto the band at each mouth) at the floor's height, handrails if it has rails, rope lashings if not, piers
## down into the ravine (water_y: how low they go). For the Bridges' look
## (arena_views/golf_fu/bridges.gd), and any family whose pieces are decks.
static func build_deck(view: Node3D, spec: Dictionary, piece: Dictionary, trim: Material, water_y: float) -> void:
	var wood := ModelKit.mat(Color("8a5a35"))
	var wood_light := ModelKit.mat(Color("b07a4a"))
	var rope := ModelKit.mat(Color("d8c39a"))
	var pier := ModelKit.mat(Color("5d4a3c"))
	var a: Vector2 = piece["a"]
	var b: Vector2 = piece["b"]
	var d: Vector2 = piece["dir"]
	var length := float(piece["length"])
	var half := float(piece["half"])
	var yaw := atan2(-d.y, d.x)
	var across := Vector2(-d.y, d.x)
	# Board by board over the void, each at the floor's height there (straight
	# across the void), with the beams under them and, if it has rails, the
	# handrails over them. Over the band the fairway is the floor: the deck
	# stops DECK_LIP m onto it (from wherever its slanted mouth leaves the
	# band), its top DECK_RAISE m over the ground so the two never fight,
	# and its rails stop where they reach the band's edge.
	var t_lo := 1.0
	var t_hi := 0.0
	for line: Array in piece["lines"]:
		t_lo = minf(t_lo, float(line[1]))
		t_hi = maxf(t_hi, float(line[2]))
	var t_start := maxf(0.0, t_lo - DECK_LIP / length)
	var t_end := minf(1.0, t_hi + DECK_LIP / length)
	var span := (t_end - t_start) * length
	var boards := ceili(span / 0.55)
	var step := span / boards
	for i in boards:
		var t0 := lerpf(t_start, t_end, float(i) / boards)
		var t1 := lerpf(t_start, t_end, float(i + 1) / boards)
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		var y0 := GolfFuFloor.piece_height(null, piece, p0) + DECK_RAISE
		var y1 := GolfFuFloor.piece_height(null, piece, p1) + DECK_RAISE
		var at := p0.lerp(p1, 0.5)
		var y := (y0 + y1) * 0.5
		var pitch := atan2(y1 - y0, step)
		ModelKit.part(view, ModelKit.box(Vector3(step - 0.06, DECK, half * 2.0)), wood if i % 2 == 0 else wood_light,
			Vector3(at.x, y - DECK * 0.5, at.y), Vector3(0, yaw, pitch))
		for side: float in [-1.0, 1.0]:
			var beam := at + across * side * (half - 0.15)
			ModelKit.part(view, ModelKit.box(Vector3(step + 0.02, 0.25, 0.22)), pier,
				Vector3(beam.x, y - DECK - 0.12, beam.y), Vector3(0, yaw, pitch))
			var rail := at + across * side * (half + 0.05)
			if bool(piece["rails"]) and GolfFuPath.edge_room(spec, rail) < 0.1:
				ModelKit.part(view, ModelKit.box(Vector3(step + 0.02, 0.08, 0.1)), trim,
					Vector3(rail.x, y + BRIDGE_RAIL, rail.y), Vector3(0, yaw, pitch))
				var post := p0 + across * side * (half + 0.05)
				if i % 3 == 0 and GolfFuPath.edge_room(spec, post) < 0.1:
					ModelKit.part(view, ModelKit.box(Vector3(0.12, BRIDGE_RAIL, 0.12)), trim,
						Vector3(post.x, y0 + BRIDGE_RAIL * 0.5, post.y))
		if not bool(piece["rails"]) and i % 5 == 2:
			# A Plank: rope lashings across it, no rail.
			ModelKit.part(view, ModelKit.box(Vector3(0.06, 0.04, half * 2.0 + 0.08)), rope,
				Vector3(at.x, y + 0.01, at.y), Vector3(0, yaw, pitch))
	# Piers down into the ravine, where the deck is over the void.
	var s := PIER_STEP * 0.5
	while s < length:
		var at := a + d * s
		if GolfFuPath.edge_room(spec, at) < -1.0:
			var top := GolfFuFloor.piece_height(null, piece, at) - DECK - 0.2
			var column := ModelKit.cyl(0.32, 0.42, top - water_y)
			column.radial_segments = 8
			ModelKit.part(view, column, pier, Vector3(at.x, (top + water_y) * 0.5, at.y))
		s += PIER_STEP
