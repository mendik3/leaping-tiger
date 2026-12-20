class_name GolfFuCrumblingTiles
extends GolfFuGimmick
## The dragon's back (docs/golf-fu-course.md, Collapsing tiles): a railless
## bridge of basalt tiles. A tile touched by a fighter's or a ball's centre
## cracks; Rules.GOLF_FU_TILE_CRUMBLE s later it is gone (not floor:
## piece_open) for Rules.GOLF_FU_TILE_REGROW s, the last GOLF_FU_TILE_RISE s
## of that rising back as its Telegraph. A fighter on a gone tile falls (a
## Ring-out, back at the end it stepped on from: the piece has no footing),
## a ball over one is Dunked (void_edges).
## Hole data "crumbling_tiles": [[s from, s to, half-width, sway (optional)],
## ...], both ends on the centreline (GolfFuFloor.strip). The tiles cover the
## piece's middle line's void span, GOLF_FU_TILE_LENGTH m each (evened out).
## A sway (GolfFuSway, Vector4) rolls the back on the clock: the stone dragon
## breathes, pushing fighters on its void span across it.
## Its look: arena_views/golf_fu/crumbling_tiles.gd.

enum Phase { WHOLE, CRUMBLING, GONE, RISING }

## Per tile of every piece, in order (a piece's first is its "first"): the
## tick it was touched, or -1 while whole.
var touched: Array[int] = []


## test_crumbling_tiles: the U of proving_ground with one tiles across its gap.
static func test_holes() -> Dictionary:
	return {"test_crumbling_tiles": {"title": "Crumbling tiles (test)", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0, "heights": [0.0, 0.0, 1.0, 1.0],
		"crumbling_tiles": [[35.0, 84.133, 1.4]]}}


func resolve(spec: Dictionary) -> void:
	if not (spec.get("crumbling_tiles", []) as Array).is_empty():
		spec["void_edges"] = true  # tiles can go from under a ball: balls look for the void
	var first := 0
	var index := 0
	for entry: Array in spec.get("crumbling_tiles", []):
		var piece := GolfFuFloor.strip(spec, key, "tiles", float(entry[0]), float(entry[1]), float(entry[2]), false, false)
		var span_m := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"])
		var count := maxi(1, roundi(span_m / Rules.GOLF_FU_TILE_LENGTH))
		piece["index"] = index
		piece["tiles"] = count
		piece["first"] = first
		piece["sway"] = entry[3] as Vector4 if entry.size() > 3 else Vector4.ZERO
		first += count
		index += 1
		(spec["floors"] as Array).append(piece)


## How many tiles the hole's pieces have in all.
static func tile_count(spec: Dictionary) -> int:
	var n := 0
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["kind"]) == "tiles":
			n += int(piece["tiles"])
	return n


## The tile of a piece under this spot (its index in `touched`), or -1 (on
## the band at either end, or off the piece).
static func tile_at(piece: Dictionary, at: Vector2) -> int:
	if GolfFuFloor.room_on(piece, at) < 0.0:
		return -1
	var t0 := float(piece["t0"])
	var t1 := float(piece["t1"])
	var u := (GolfFuFloor.along(piece, at) - t0) / maxf(t1 - t0, 0.0001)
	if u < 0.0 or u >= 1.0:
		return -1
	return int(piece["first"]) + mini(int(u * int(piece["tiles"])), int(piece["tiles"]) - 1)


## The middle (x, z) of a piece's tile k (0 from its a end).
static func tile_centre(piece: Dictionary, k: int) -> Vector2:
	var t0 := float(piece["t0"])
	var t1 := float(piece["t1"])
	var u := lerpf(t0, t1, (float(k) + 0.5) / float(piece["tiles"]))
	return (piece["a"] as Vector2).lerp(piece["b"], u)


static func _now(t: float) -> int:
	return roundi(t * Rules.TICK_RATE)


## A tile's phase at time t, and how far through it (0..1).
func phase(i: int, t: float) -> Array:
	if i < 0 or i >= touched.size() or touched[i] < 0:
		return [Phase.WHOLE, 0.0]
	var d := _now(t) - touched[i]
	var crumble := _now(Rules.GOLF_FU_TILE_CRUMBLE)
	var regrow := _now(Rules.GOLF_FU_TILE_REGROW)
	var rise := _now(Rules.GOLF_FU_TILE_RISE)
	if d < 0:
		return [Phase.WHOLE, 0.0]
	if d < crumble:
		return [Phase.CRUMBLING, float(d) / crumble]
	if d < crumble + regrow - rise:
		return [Phase.GONE, float(d - crumble) / (regrow - rise)]
	if d < crumble + regrow:
		return [Phase.RISING, float(d - crumble - regrow + rise) / rise]
	return [Phase.WHOLE, 0.0]


## Whether every tile of a piece is whole at time t.
func whole(piece: Dictionary, t: float) -> bool:
	for k in int(piece["tiles"]):
		if int(phase(int(piece["first"]) + k, t)[0]) != Phase.WHOLE:
			return false
	return true


func setup(course: GolfFu, _sim: RoundSim) -> void:
	touched.clear()
	for k in tile_count(course.layout()):
		touched.append(-1)


func round_step(course: GolfFu, sim: RoundSim) -> void:
	var spec := course.layout()
	if touched.size() != tile_count(spec):
		setup(course, sim)
	var t := sim.fight_time
	var now := _now(t)
	# Gone and back: the moments (its look also follows the state itself).
	for i in touched.size():
		if touched[i] < 0:
			continue
		var d := now - touched[i]
		if d == _now(Rules.GOLF_FU_TILE_CRUMBLE):
			sim.events.append({"t": "golf_fu_crumbling_tiles_gone", "i": i})
		elif d >= _now(Rules.GOLF_FU_TILE_CRUMBLE) + _now(Rules.GOLF_FU_TILE_REGROW):
			touched[i] = -1
			sim.events.append({"t": "golf_fu_crumbling_tiles_regrow", "i": i})
	# Touches: a fighter's centre on its feet, a ball's on the ground.
	for id: int in sim.fighters:
		var f: Fighter = sim.fighters[id]
		if f.is_in() and f.state != Fighter.State.LEDGE and f.pos.y < 0.05:
			_touch(spec, sim, Vector2(f.pos.x, f.pos.z), now)
	for id: int in course.balls:
		var shot: GongBall = course.balls[id]
		if not course.is_lost(id) and shot.pos.y < 0.05:
			_touch(spec, sim, Vector2(shot.pos.x, shot.pos.z), now)


func _touch(spec: Dictionary, sim: RoundSim, at: Vector2, now: int) -> void:
	if GolfFuPath.edge_room(spec, at) >= 0.0:
		return  # on the band: the band wins
	for piece: Dictionary in spec["floors"]:
		if String(piece["family"]) != key:
			continue
		var i := tile_at(piece, at)
		if i >= 0 and touched[i] < 0:
			touched[i] = now
			sim.events.append({"t": "golf_fu_crumbling_tiles_crack", "i": i, "x": at.x, "z": at.y})


func piece_open(course: GolfFu, piece: Dictionary, at: Vector2) -> bool:
	var i := tile_at(piece, at)
	if i < 0:
		return true
	var p := int(phase(i, course.clock)[0])
	return p != Phase.GONE and p != Phase.RISING


## On a swaying back's void span, the sway's push across it.
func fighter_drift(course: GolfFu, pos: Vector3) -> Vector2:
	if pos.y > Rules.SWING_MAX_HEIGHT_DIFF:
		return Vector2.ZERO
	var spec := course.layout()
	var at := Vector2(pos.x, pos.z)
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) != key or (piece["sway"] as Vector4).x <= 0.0:
			continue
		if GolfFuFloor.room_on(piece, at) >= 0.0 and GolfFuPath.edge_room(spec, at) < 0.0:
			return GolfFuSway.right_of(piece["dir"]) * GolfFuSway.push(piece["sway"], course.clock)
	return Vector2.ZERO


## Bots cross only with every tile whole, no rival within
## GOLF_FU_TILE_BOT_CLEAR m of the tiles and, on a swaying back, calm enough
## left to walk its void span (GOLF_FU_SWAY_BOT_SLACK to spare); once on,
## they keep going.
func bot_keep_off(course: GolfFu, _id: int, at: Vector2, rivals: Array) -> Array:
	var out := []
	var pieces: Array = course.layout()["floors"]
	for k in pieces.size():
		var piece: Dictionary = pieces[k]
		if String(piece["family"]) != key or GolfFuFloor.room_on(piece, at) >= 0.0:
			continue
		var keep := not whole(piece, course.clock) or not _calm_enough(piece, course.clock)
		for spot: Vector2 in rivals:
			if GolfFuFloor.room_on(piece, spot) > -Rules.GOLF_FU_TILE_BOT_CLEAR:
				keep = true
		if keep:
			out.append(k)
	return out


## Whether the calm left covers a walk over the piece's void span.
static func _calm_enough(piece: Dictionary, t: float) -> bool:
	var sway: Vector4 = piece["sway"]
	if sway.x <= 0.0:
		return true
	var span := (float(piece["t1"]) - float(piece["t0"])) * float(piece["length"])
	return GolfFuSway.calm_left(sway, t) >= span / Rules.GOLF_FU_WALK + Rules.GOLF_FU_SWAY_BOT_SLACK


func to_array() -> Array:
	return [touched.duplicate()]


func apply_array(view: Array) -> void:
	touched.clear()
	if not view.is_empty():
		for v: Variant in view[0]:
			touched.append(int(v))
