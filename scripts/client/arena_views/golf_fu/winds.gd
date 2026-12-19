extends GolfFuGimmickView
## The Wind dragon's look (GolfFuWinds): GolfFuProps.wind_dragon() on its
## cloud beside the zone, breathing across it (-Z along the push), and
## WindDragonFx over exactly the zone the sim's wind acts on, driven from the
## clock: the inhale (its Telegraph) and the gust, with their sounds.

var _fx: Array[WindDragonFx] = []
var _was: Array[int] = []
## The props, until the effects are attached (they read global transforms:
## only once the view is in the tree).
var _dragons: Array[Node3D] = []  ## per wind: 0 calm, 1 inhaling, 2 gusting (last frame)


func build() -> void:
	for zone: Dictionary in spec.get("wind_zones", []):
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		var lift := 0.0
		if String(zone["kind"]) == "plank":
			var piece: Dictionary = zone["piece"]
			var across: Vector2 = -(piece["dir"] as Vector2).orthogonal()  # its right
			var half := float(piece["half"])
			for k in 9:
				var u := lerpf(float(piece["t0"]), float(piece["t1"]), k / 8.0)
				var mid := (piece["a"] as Vector2).lerp(piece["b"], u)
				var h := lerpf(float(piece["h0"]), float(piece["h1"]), k / 8.0)
				var l := mid - across * half
				var r := mid + across * half
				left.append(Vector3(l.x, h, l.y))
				right.append(Vector3(r.x, h, r.y))
			lift = (float(piece["h0"]) + float(piece["h1"])) * 0.5
		else:
			var s := float(zone["s0"])
			while s <= float(zone["s1"]) + 0.01:
				var l := GolfFuPath.path_point(spec, s, float(zone["c0"]))
				var r := GolfFuPath.path_point(spec, s, float(zone["c1"]))
				left.append(Vector3(l.x, height(l), l.y))
				right.append(Vector3(r.x, height(r), r.y))
				s += 2.0
			lift = height(zone["mouth"])
		var push: Vector2 = zone["push"]
		var mouth: Vector2 = zone["mouth"]
		var dragon := GolfFuProps.wind_dragon()
		dragon.position = Vector3(mouth.x, lift - 0.6, mouth.y)
		dragon.basis = Basis.looking_at(Vector3(push.x, 0, push.y), Vector3.UP)
		add_child(dragon)
		var fx := WindDragonFx.new()
		add_child(fx)
		fx.setup(left, right, Vector3(push.x, 0, push.y), dragon.position)
		_dragons.append(dragon)
		_fx.append(fx)
		_was.append(0)


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	var zones: Array = spec.get("wind_zones", [])
	if not _dragons.is_empty():
		if not is_inside_tree():
			return
		for i in _dragons.size():
			_fx[i].attach(_dragons[i])
		_dragons.clear()
	for i in _fx.size():
		var zone: Dictionary = zones[i]
		var c := GolfFuWinds.cycle_at(zone, fight_time)
		var inhale := GolfFuWinds.inhale(zone, fight_time)
		var gust := 0.0
		if GolfFuWinds.gusting(zone, fight_time):
			# Full at once, easing out over its last third.
			var into := (c - Rules.GOLF_FU_WIND_WARN) / Rules.GOLF_FU_WIND_GUST
			gust = clampf((1.0 - into) * 3.0, 0.0, 1.0)
		_fx[i].breath(inhale, gust)
		var now := 2 if gust > 0.0 else (1 if inhale > 0.0 else 0)
		if now != _was[i]:
			if now == 1:
				hole_view.call("_play", "golf_fu_wind_inhale", -8.0)
			elif now == 2:
				hole_view.call("_play", "golf_fu_wind_gust", -4.0)
			elif _was[i] == 2:
				hole_view.call("_play", "golf_fu_wind_breeze", -16.0)
		_was[i] = now
