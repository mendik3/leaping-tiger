extends GolfFuGimmickView
## Carry zones' look (GolfFuCarry): GolfFuProps.carry_zone()'s paw prints and
## edge dashes over each zone (flat here: the hole's own stair, if any, is the
## floor's), the carried ball's glow by CarryZoneFx, and the pick-up and
## set-down sounds.

var _fx: CarryZoneFx


func build() -> void:
	var middle_all := Vector3.ZERO
	var size := 0.0
	for zone: Array in spec.get("carry", []):
		var s0 := float(zone[0])
		var s1 := float(zone[1])
		var c0 := minf(float(zone[2]), float(zone[3]))
		var c1 := maxf(float(zone[2]), float(zone[3]))
		var mid := GolfFuPath.path_point(spec, (s0 + s1) * 0.5, (c0 + c1) * 0.5)
		var top := GolfFuPath.path_point(spec, s1, (c0 + c1) * 0.5)
		var marks := GolfFuProps.carry_zone(s1 - s0, c1 - c0, 0.0, maxi(1, roundi((s1 - s0) / 1.5)))
		var at := Vector3(mid.x, height(mid) + 0.02, mid.y)
		marks.position = at
		marks.basis = Basis.looking_at(Vector3(top.x, at.y, top.y) - at, Vector3.UP)
		add_child(marks)
		middle_all = at
		size = maxf(size, (s1 - s0) * 0.5 + 4.0)
	_fx = CarryZoneFx.new()
	add_child(_fx)
	_fx.setup(middle_all, size)


func update(family: GolfFuGimmick, course: GolfFu, _fight_time: float, _delta: float) -> void:
	var carry := family as GolfFuCarry
	if carry == null or course == null:
		return
	for id: int in carry.carriers:
		var shot := course.ball_for(id)
		if shot != null:
			var at := Vector2(shot.pos.x, shot.pos.z)
			_fx.carry(int(course.slots.get(id, 0)), Vector3(at.x, height(at) + shot.pos.y + Rules.GONG_BALL_RADIUS, at.y))


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"golf_fu_carry_pickup":
			hole_view.call("_play", "golf_fu_carry_pickup", -6.0)
		"golf_fu_carry_drop":
			var at := Vector2(float(ev["x"]), float(ev["z"]))
			_fx.set_down(Vector3(at.x, height(at), at.y))
			hole_view.call("_play", "golf_fu_carry_drop", -6.0, 1.15 if bool(ev.get("knocked", false)) else 1.0)
