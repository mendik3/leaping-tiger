class_name GolfFuSeeSaws
extends GolfFuGimmick
## The see-saw bridge (docs/golf-fu-course.md, Cloud Stair): a railless
## bridge on a central pivot that tips toward the weight on it. The simplest
## version from the spec: one stored tilt per see-saw (-1..1; + sinks its b
## end) added to the piece's straight height (piece_lift), so balls roll on
## its slope. Each tick the tilt eases (Rules.GOLF_FU_SEESAW_RATE a second)
## toward the sum of weight x signed metres from the pivot over the fighters
## (their archetype weight) and balls (GOLF_FU_SEESAW_BALL_WEIGHT) on it,
## over GOLF_FU_SEESAW_STIFF. Fighters stand on the flat sim floor: the tilt
## only drifts them downhill at GOLF_FU_SEESAW_DRIFT x tilt m/s (in place of
## the slope's own drift).
## A sway (GolfFuSway) rocks it side to side on the clock (the bell hung under
## its pivot), pushing fighters on its void span across it.
## Hole data "see_saws": [[s from, s to, half-width, sway (optional)], ...],
## both ends on the centreline (GolfFuFloor.strip). Its look:
## arena_views/golf_fu/see_saws.gd.

## Per see-saw, in data order: its tilt.
var tilts: Array[float] = []


## test_see_saws: the U of proving_ground with one see_saw across its gap.
static func test_holes() -> Dictionary:
	return {"test_see_saws": {"title": "See-saw (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"see_saws": [[35.0, 84.133, 1.4]]}}


func resolve(spec: Dictionary) -> void:
	var index := 0
	for entry: Array in spec.get("see_saws", []):
		var piece := GolfFuFloor.strip(spec, key, "see_saw", float(entry[0]), float(entry[1]), float(entry[2]), false, false)
		piece["index"] = index
		piece["sway"] = entry[3] as Vector4 if entry.size() > 3 else Vector4.ZERO
		index += 1
		(spec["floors"] as Array).append(piece)


## The hole's see-saw pieces, in data order.
static func pieces_of(spec: Dictionary) -> Array:
	var out := []
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["kind"]) == "see_saw":
			out.append(piece)
	return out


## Signed metres from a see-saw's pivot (the middle of its void span) along
## it toward b.
static func from_pivot(piece: Dictionary, at: Vector2) -> float:
	var mid := (float(piece["t0"]) + float(piece["t1"])) * 0.5
	return (GolfFuFloor.along(piece, at) - mid) * float(piece["length"])


## Whether a spot is on a see-saw's deck (over its void span, not the band).
static func on_deck(spec: Dictionary, piece: Dictionary, at: Vector2) -> bool:
	return GolfFuFloor.room_on(piece, at) >= 0.0 and GolfFuPath.edge_room(spec, at) < 0.0


func tilt_of(i: int) -> float:
	return tilts[i] if i >= 0 and i < tilts.size() else 0.0


func setup(course: GolfFu, _sim: RoundSim) -> void:
	tilts.clear()
	for piece: Dictionary in pieces_of(course.layout()):
		tilts.append(0.0)


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	var pieces := pieces_of(spec)
	if tilts.size() != pieces.size():
		setup(course, sim)
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var moment := 0.0
		for id: int in sim.fighters:
			var f: Fighter = sim.fighters[id]
			var at := Vector2(f.pos.x, f.pos.z)
			if f.is_in() and f.pos.y < 0.5 and on_deck(spec, piece, at):
				moment += f.stat("weight") * from_pivot(piece, at)
		for id: int in course.balls:
			var shot: GongBall = course.balls[id]
			var at := Vector2(shot.pos.x, shot.pos.z)
			if not course.is_lost(id) and on_deck(spec, piece, at):
				moment += Rules.GOLF_FU_SEESAW_BALL_WEIGHT * from_pivot(piece, at)
		var target := clampf(moment / Rules.GOLF_FU_SEESAW_STIFF, -1.0, 1.0)
		var before := tilts[i]
		tilts[i] = move_toward(before, target, Rules.GOLF_FU_SEESAW_RATE * Rules.DT)
		if absf(tilts[i]) >= Rules.GOLF_FU_SEESAW_TOUCH and absf(before) < Rules.GOLF_FU_SEESAW_TOUCH:
			sim.events.append({"t": "golf_fu_see_saws_thump", "i": i, "end": signf(tilts[i])})


## Straight across its void span, the ends +-GOLF_FU_SEESAW_LIFT: + tilt
## lifts the a end and sinks the b end.
func piece_lift(_course: GolfFu, piece: Dictionary, t: float) -> float:
	return -tilt_of(int(piece.get("index", 0))) * Rules.GOLF_FU_SEESAW_LIFT * (2.0 * t - 1.0)


## Downhill at GOLF_FU_SEESAW_DRIFT x tilt, less the slope drift GolfFu.drift
## already gives for the deck's slope (so the two together make the spec's).
func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	var at := Vector2(pos.x, pos.z)
	var spec := course.layout()
	for piece: Dictionary in pieces_of(spec):
		if on_deck(spec, piece, at):
			var tilt := tilt_of(int(piece["index"]))
			var want := (piece["dir"] as Vector2) * Rules.GOLF_FU_SEESAW_DRIFT * tilt
			var grad := course.floor_slope(at)
			var steep := grad.length()
			var slope_drift := Vector2.ZERO
			if steep > Rules.GOLF_FU_SLOPE_GRIP:
				slope_drift = -grad / steep * (steep - Rules.GOLF_FU_SLOPE_GRIP) * Rules.GOLF_FU_SLOPE_DRIFT
			var rock := Vector2.ZERO
			if pos.y < Rules.SWING_MAX_HEIGHT_DIFF + Rules.GOLF_FU_SEESAW_LIFT:
				rock = GolfFuSway.right_of(piece["dir"]) * GolfFuSway.push(piece["sway"], course.clock)
			return want - slope_drift + rock
	return Vector2.ZERO


## Bots cross only when nobody else is on it and, if it rocks, with calm
## enough left to walk its void span (GOLF_FU_SWAY_BOT_SLACK to spare, the
## climb at GOLF_FU_SEESAW_DRIFT against them); once on, they keep going.
func bot_keep_off(course: GolfFu, _id: int, at: Vector2, rivals: Array) -> Array:
	var out := []
	var spec := course.layout()
	var floors: Array = spec["floors"]
	for k in floors.size():
		var piece: Dictionary = floors[k]
		if String(piece["family"]) != key or GolfFuFloor.room_on(piece, at) >= 0.0:
			continue
		var sway: Vector4 = piece["sway"]
		if sway.x > 0.0:
			var span := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"])
			var cross := span / (Rules.GOLF_FU_WALK - Rules.GOLF_FU_SEESAW_DRIFT * 0.5) + Rules.GOLF_FU_SWAY_BOT_SLACK
			if GolfFuSway.calm_left(sway, course.clock) < cross:
				out.append(k)
				continue
		for spot: Vector2 in rivals:
			if on_deck(spec, piece, spot):
				out.append(k)
				break
	return out


func to_array() -> Array:
	return [tilts.duplicate()]


func apply_array(view: Array) -> void:
	tilts.clear()
	if not view.is_empty():
		for v: Variant in view[0]:
			tilts.append(float(v))
