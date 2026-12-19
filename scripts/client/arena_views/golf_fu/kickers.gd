extends GolfFuGimmickView
## Kickers' look (GolfFuKickers): a GolfFuProps.kicker ramp at each lip
## (style from its entry's sixth item: "ramp", "ski_jump" or "tongue"),
## KickerFx's launch puff and speed trail, or a scuff as a slow ball rolls back.

var _fx: Array[KickerFx] = []
var _lips: Array[Vector3] = []
var _dirs: Array[Vector3] = []
var _course: GolfFu


func build() -> void:
	var raw: Array = spec.get(key, [])
	var lips: Array = spec.get("kicker_lips", [])
	for k in lips.size():
		var lip: Array = lips[k]
		var at: Vector2 = lip[0]
		var d: Vector2 = lip[1]
		var entry: Array = raw[k]
		var style := String(entry[5]) if entry.size() > 5 else "ramp"
		var ramp := GolfFuProps.kicker(style, float(lip[2]), Rules.GOLF_FU_KICKER_LENGTH, Rules.GOLF_FU_KICKER_LIP)
		var back := at - d * Rules.GOLF_FU_KICKER_LENGTH * 0.5
		ramp.position = Vector3(at.x, height(back), at.y)
		ramp.rotation.y = atan2(-d.x, -d.y)
		add_child(ramp)
		var fx := KickerFx.new()
		add_child(fx)
		var top := ramp.position + Vector3.UP * Rules.GOLF_FU_KICKER_LIP
		fx.setup(top)
		_fx.append(fx)
		_lips.append(top)
		_dirs.append(Vector3(d.x, 0, d.y))


func update(_family: GolfFuGimmick, course: GolfFu, _fight_time: float, _delta: float) -> void:
	_course = course


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if kind != "golf_fu_kickers_launch" and kind != "golf_fu_kickers_back":
		return
	var k := int(ev["k"])
	if k < 0 or k >= _fx.size():
		return
	if kind == "golf_fu_kickers_back":
		_fx[k].roll_back(_lips[k])
		hole_view.call("_play", "golf_fu_kicker_rollback", -8.0, 1.0)
		return
	var ball: Node3D = null
	if _course != null and _course.ball_for(int(ev["id"])) != null:
		ball = (hole_view.get("ball_targets") as Dictionary).get(_course.ball_for(int(ev["id"])).id)
	_fx[k].launch(_lips[k], _dirs[k], ball)
	hole_view.call("_play", "golf_fu_kicker_clunk", -8.0, 1.0)
	hole_view.call("_play", "golf_fu_kicker_launch", -4.0, 1.0)
