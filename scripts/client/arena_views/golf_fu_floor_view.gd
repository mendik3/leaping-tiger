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


## Every floor piece (spec "floors"): a timber deck from end to end at the
## ends' heights, handrails if it has rails, piers down into the ravine.
## water_y: how low the piers go.
static func build_pieces(view: Node3D, spec: Dictionary, trim: Material, water_y: float) -> void:
	var wood := ModelKit.mat(Color("8a5a35"))
	var wood_light := ModelKit.mat(Color("b07a4a"))
	var rope := ModelKit.mat(Color("d8c39a"))
	var pier := ModelKit.mat(Color("5d4a3c"))
	for piece: Dictionary in spec.get("floors", []):
		var a: Vector2 = piece["a"]
		var b: Vector2 = piece["b"]
		var d: Vector2 = piece["dir"]
		var length := float(piece["length"])
		var half := float(piece["half"])
		var h_a := float(piece["h_a"])
		var h_b := float(piece["h_b"])
		var yaw := atan2(-d.y, d.x)
		var pitch := atan2(h_b - h_a, length)
		var mid := a.lerp(b, 0.5)
		var y_mid := (h_a + h_b) * 0.5
		var across := Vector2(-d.y, d.x)
		# The deck: boards across it, a little apart, so it reads as timber.
		var boards := ceili(length / 0.55)
		for i in boards:
			var t := (i + 0.5) / boards
			var at := a.lerp(b, t)
			var y := lerpf(h_a, h_b, t) - DECK * 0.5
			ModelKit.part(view, ModelKit.box(Vector3(length / boards - 0.06, DECK, half * 2.0)), wood if i % 2 == 0 else wood_light,
				Vector3(at.x, y, at.y), Vector3(0, yaw, pitch))
		# Two beams under the boards, end to end.
		for side: float in [-1.0, 1.0]:
			var beam := mid + across * side * (half - 0.15)
			ModelKit.part(view, ModelKit.box(Vector3(length, 0.25, 0.22)), pier,
				Vector3(beam.x, y_mid - DECK - 0.12, beam.y), Vector3(0, yaw, pitch))
		if bool(piece["rails"]):
			for side: float in [-1.0, 1.0]:
				var rail := mid + across * side * (half + 0.05)
				ModelKit.part(view, ModelKit.box(Vector3(length, 0.08, 0.1)), trim,
					Vector3(rail.x, y_mid + BRIDGE_RAIL, rail.y), Vector3(0, yaw, pitch))
				var posts := ceili(length / 1.5)
				for i in posts + 1:
					var t := float(i) / posts
					var at := a.lerp(b, t) + across * side * (half + 0.05)
					ModelKit.part(view, ModelKit.box(Vector3(0.12, BRIDGE_RAIL, 0.12)), trim,
						Vector3(at.x, lerpf(h_a, h_b, t) + BRIDGE_RAIL * 0.5, at.y))
		else:
			# A Plank: rope lashings across it, no rail.
			var ties := ceili(length / 2.5)
			for i in range(1, ties):
				var at := a.lerp(b, float(i) / ties)
				ModelKit.part(view, ModelKit.box(Vector3(0.06, 0.04, half * 2.0 + 0.08)), rope,
					Vector3(at.x, lerpf(h_a, h_b, float(i) / ties) + 0.01, at.y), Vector3(0, yaw, 0))
		# Piers down into the ravine, where the deck is over the void.
		var s := PIER_STEP * 0.5
		while s < length:
			var at := a + d * s
			if GolfFuPath.edge_room(spec, at) < -1.0:
				var top := lerpf(h_a, h_b, s / length) - DECK - 0.2
				var column := ModelKit.cyl(0.32, 0.42, top - water_y)
				column.radial_segments = 8
				ModelKit.part(view, column, pier, Vector3(at.x, (top + water_y) * 0.5, at.y))
			s += PIER_STEP
