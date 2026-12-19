extends GolfFuGimmickView
## Gong walls' look (GolfFuGongWalls): GolfFuProps.gong_wall along each
## stretch's outer edge, its gongs where the simulation's are, and
## GongWallFx's shimmer, glow and shiver with a gong of its own pitch on a
## hit (golf_fu_gong_walls_ring).

var _fx: GongWallFx
## Per gong (the simulation's order): its prop node "gong_<i>" and pitch.
var _gongs: Array[Node3D] = []


func build() -> void:
	_fx = GongWallFx.new()
	add_child(_fx)
	var spots: Array = spec.get("gong_spots", [])
	var first := true
	for entry: Array in spec.get(key, []):
		var s0 := float(entry[0])
		var s1 := float(entry[1])
		var side := float(entry[2]) if entry.size() > 2 else GolfFuGongWalls.outer_side(spec, s0, s1)
		var n := maxi(1, int(floor((s1 - s0) / Rules.GOLF_FU_GONG_WALLS_SPACING)))
		var path: Array[Vector3] = []
		var steps := maxi(2, ceili((s1 - s0) / 0.5))
		for k in steps + 1:
			var s := lerpf(s0, s1, float(k) / steps)
			var at := GolfFuPath.path_point(spec, s, side * GolfFuPath.width_at(spec, s))
			path.append(Vector3(at.x, height(at), at.y))
		# Each gong's distance along the edge, where the simulation put it.
		var dist: Array[float] = [0.0]
		for k in range(1, path.size()):
			dist.append(dist[-1] + path[k].distance_to(path[k - 1]))
		var marks: Array[float] = []
		for k in n:
			# The simulation spaces gongs evenly in s; the edge samples are too.
			var f := (k + 0.5) / n * steps
			var i := mini(int(f), steps - 1)
			marks.append(lerpf(dist[i], dist[i + 1], f - i))
		var wall := GolfFuProps.gong_wall(path, marks, -side)
		add_child(wall)
		for k in n:
			_gongs.append(wall.find_child("gong_%d" % k, true, false) as Node3D)
		if first:
			_fx.setup(path[path.size() / 2], dist[-1])
			first = false
	while _gongs.size() < spots.size():
		_gongs.append(null)


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) != "golf_fu_gong_walls_ring":
		return
	var k := int(ev["k"])
	var spots: Array = spec.get("gong_spots", [])
	if k < 0 or k >= spots.size():
		return
	var g: Array = spots[k]
	var at: Vector2 = g[0]
	var face: Vector2 = g[1]
	var pitch := float(k % 5) / 4.0
	_fx.hit(Vector3(at.x, height(at) + 0.9, at.y), Vector3(face.x, 0, face.y), _gongs[k], pitch)
	var loud := clampf(float(ev.get("speed", 6.0)) / 12.0, 0.3, 1.0)
	hole_view.call("_play", "golf_fu_gong_wall_%d" % (1 + k % 5), lerpf(-12.0, -3.0, loud), 1.0)
