extends GolfFuGimmickView
## The pachinko board's look (GolfFuPegs): GolfFuProps.pachinko_board with
## the simulation's own peg lattice and slot dividers, and PachinkoFx's chime
## flash with a peg chime (golf_fu_pegs_ping).

var _fx: PachinkoFx


func build() -> void:
	for entry: Array in spec.get(key, []):
		var s0 := float(entry[0])
		var s1 := float(entry[1])
		var length := s1 - s0
		var half := GolfFuPath.width_at(spec, s0)
		var slots: Array[float] = []
		for x: Variant in (entry[3] if entry.size() > 3 else []):
			slots.append(float(x))
		var top := GolfFuPath.path_point(spec, s0, 0.0)
		var foot := GolfFuPath.path_point(spec, s1, 0.0)
		var drop := height(top) - height(foot)
		var signs: Array[String] = ["fish", "sand", "firework", "wave"]
		if entry.size() > 5:
			signs.clear()
			for k: Variant in entry[5]:
				signs.append(String(k))
		var board := GolfFuProps.pachinko_board(GolfFuPegs.lattice(length, half, float(entry[2])), length, half, drop,
			Rules.GOLF_FU_PEGS_RADIUS, slots, float(entry[4]) if entry.size() > 4 else 5.0, signs)
		board.position = Vector3(top.x, height(top), top.y)
		var d := top.direction_to(foot)
		board.rotation.y = atan2(-d.x, -d.y)  # down the board along its -Z
		add_child(board)
		if _fx == null:
			_fx = PachinkoFx.new()
			add_child(_fx)
			_fx.attach(board, length, drop)


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) != "golf_fu_pegs_ping" or _fx == null:
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var power := clampf(float(ev.get("speed", 4.0)) / 10.0, 0.2, 1.0)
	_fx.peg(Vector3(at.x, height(at) + 0.6, at.y), power)
	hole_view.call("_play", "golf_fu_pachinko_peg_%d" % (1 + posmod(int(ev.get("k", 0)), 7)), lerpf(-14.0, -6.0, power), 1.0)
