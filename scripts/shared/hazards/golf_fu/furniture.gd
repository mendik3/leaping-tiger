class_name GolfFuFurniture
extends RefCounted
## The furniture every Golf-Fu hole may have (docs/golf-fu-engine.md):
## Bumpers, Risers, Sliders, bunkers (sand), mounds and lost-ball zones. All
## pure functions of the hole's data and the clock: none of it has state.


## Turns a winding hole's "along" furniture (s, across) into (x, z) and adds
## it to the plain lists (Rules: the optional keys of a winding hole).
static func resolve(spec: Dictionary, along: Dictionary) -> void:
	for b: Vector3 in along.get("bumpers", []):
		var at := GolfFuPath.path_point(spec, b.x, b.y)
		(spec["bumpers"] as Array).append(Vector3(at.x, at.y, b.z))
	for r: Vector4 in along.get("risers", []):
		var at := GolfFuPath.path_point(spec, r.x, r.y)
		(spec["risers"] as Array).append(Vector4(at.x, at.y, r.z, r.w))
	if along.has("mounds") and not spec.has("mounds"):
		spec["mounds"] = []
	for m: Vector4 in along.get("mounds", []):
		var at := GolfFuPath.path_point(spec, m.x, m.y)
		(spec["mounds"] as Array).append(Vector4(at.x, at.y, m.z, m.w))
	for slider: Array in along.get("sliders", []):
		var a: Vector2 = slider[0]
		var b: Vector2 = slider[1]
		(spec["sliders"] as Array).append([GolfFuPath.path_point(spec, a.x, a.y), GolfFuPath.path_point(spec, b.x, b.y),
			slider[2], slider[3], slider[4]])
	if along.has("sand"):
		var path_sand: Array = []
		for patch: Rect2 in along.get("sand", []):
			path_sand.append(patch)
		spec["path_sand"] = path_sand
	if along.has("lost"):
		var path_lost: Array = []
		for zone: Variant in along.get("lost", []):
			if zone is Rect2:
				path_lost.append(zone)
			else:
				var z: Vector3 = zone
				var at := GolfFuPath.path_point(spec, z.x, z.y)
				(spec["lost"] as Array).append(Vector3(at.x, at.y, z.z))
		spec["path_lost"] = path_lost


## Whether this spot is in a bunker (plain Rect2 "sand", or "along" patches).
static func in_sand(spec: Dictionary, at: Vector2) -> bool:
	for sand: Rect2 in spec["sand"]:
		if sand.has_point(at):
			return true
	var patches: Array = spec.get("path_sand", [])
	if not patches.is_empty():
		var pc := GolfFuPath.path_coords(spec, at)
		for patch: Rect2 in patches:
			if patch.has_point(pc):
				return true
	return false


## Whether this spot is in a lost-ball zone (or within `margin` m of one).
static func in_lost(spec: Dictionary, at: Vector2, margin := 0.0) -> bool:
	for zone: Variant in spec["lost"]:
		if zone is Rect2:
			if (zone as Rect2).grow(margin).has_point(at):
				return true
		else:
			var z: Vector3 = zone
			if at.distance_squared_to(Vector2(z.x, z.y)) < (z.z + margin) * (z.z + margin):
				return true
	var patches: Array = spec.get("path_lost", [])
	if not patches.is_empty():
		var pc := GolfFuPath.path_coords(spec, at)
		for patch: Rect2 in patches:
			if patch.grow(margin).has_point(pc):
				return true
	return false


static func has_lost_zones(spec: Dictionary) -> bool:
	return not (spec["lost"] as Array).is_empty() or not (spec.get("path_lost", []) as Array).is_empty()


# --- Moving obstacles ---------------------------------------------------------

## How high this Riser stands at time t: 0 is sunk flush with the fairway. It
## comes up speeding (so a ball on top flies), stands, eases down and waits.
static func riser_height(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var stand := Rules.GOLF_FU_RISER_RISE + Rules.GOLF_FU_RISER_STAND
	if u < Rules.GOLF_FU_RISER_RISE:
		var k := u / Rules.GOLF_FU_RISER_RISE
		return Rules.GOLF_FU_RISER_HEIGHT * k * k
	if u < stand:
		return Rules.GOLF_FU_RISER_HEIGHT
	if u < stand + Rules.GOLF_FU_RISER_SINK:
		return Rules.GOLF_FU_RISER_HEIGHT * (1.0 - smoothstep(0.0, 1.0, (u - stand) / Rules.GOLF_FU_RISER_SINK))
	return 0.0


## 0 to 1 over the GOLF_FU_RISER_WARN seconds before a Riser comes up, else 0.
## Only for the client's warning glow.
static func riser_warning(riser: Vector4, t: float) -> float:
	var u := fposmod(t + riser.w, Rules.GOLF_FU_RISER_PERIOD)
	var start := Rules.GOLF_FU_RISER_PERIOD - Rules.GOLF_FU_RISER_WARN
	return clampf((u - start) / Rules.GOLF_FU_RISER_WARN, 0.0, 1.0)


## Where a Slider ([from, to, radius, period, phase]) is at time t.
static func slider_at(slider: Array, t: float) -> Vector2:
	var k := 0.5 - 0.5 * cos(TAU * (t + float(slider[4])) / float(slider[3]))
	return (slider[0] as Vector2).lerp(slider[1] as Vector2, k)


static func slider_velocity(slider: Array, t: float) -> Vector2:
	var period := float(slider[3])
	var speed := 0.5 * sin(TAU * (t + float(slider[4])) / period) * TAU / period
	return ((slider[1] as Vector2) - (slider[0] as Vector2)) * speed


## Adds the furniture's solids at time t to `out` (see GolfFuSolids): the
## fixed Bumpers (as tall as anything gets), the Sliders and the Risers at
## their current height (a sunk one has top 0).
static func solids(spec: Dictionary, t: float, out: Array) -> void:
	for obstacle: Vector3 in spec["bumpers"]:
		out.append(GolfFuSolids.disc(Vector2(obstacle.x, obstacle.y), obstacle.z, INF))
	for slider: Array in spec["sliders"]:
		out.append(GolfFuSolids.disc(slider_at(slider, t), float(slider[2]), Rules.GOLF_FU_SLIDER_HEIGHT,
			slider_velocity(slider, t)))
	for riser: Vector4 in spec["risers"]:
		out.append(GolfFuSolids.disc(Vector2(riser.x, riser.y), riser.z, riser_height(riser, t)))


## The index of the highest Riser whose top covers this spot at time t, or -1.
static func riser_under(spec: Dictionary, at: Vector2, t: float) -> int:
	var best := -1
	var best_height := 0.0
	var risers: Array = spec["risers"]
	for i in risers.size():
		var riser: Vector4 = risers[i]
		var height := riser_height(riser, t)
		if height > best_height and at.distance_squared_to(Vector2(riser.x, riser.y)) < riser.z * riser.z:
			best = i
			best_height = height
	return best
