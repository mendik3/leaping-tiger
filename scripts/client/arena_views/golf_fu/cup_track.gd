extends GolfFuGimmickView
## The moving cup's look (GolfFuCupTrack): GolfFuProps.moving_cup on its
## groove across the path, the cup and its flag sliding where the simulation
## has it at the fight time, MovingCupFx's track glow, a tick at each end.
## The hole's own fixed cup and flag are hidden.

var _root: Node3D
var _cup: Node3D
var _fx: MovingCupFx
var _a := 0.0
var _b := 0.0
var _last_u := 0.5


func build() -> void:
	var track: Array = spec.get(key, [])
	if track.size() < 3:
		return
	_a = float(track[0])
	_b = float(track[1])
	var cup: Vector2 = spec["cup"]
	var d: Vector2 = GolfFuPath.path_at(spec, GolfFuPath.path_coords(spec, cup).x)[1]
	var right := Vector2(-d.y, d.x)
	var mid := cup + right * (_a + _b) * 0.5
	_root = GolfFuProps.moving_cup(absf(_b - _a) * 0.5)
	_root.position = Vector3(mid.x, height(mid), mid.y)
	_root.rotation.y = atan2(-right.y, right.x)  # its X across the path
	add_child(_root)
	_cup = _root.find_child("cup", true, false) as Node3D
	_fx = MovingCupFx.new()
	add_child(_fx)
	_fx.attach(_root, absf(_b - _a) * 0.5)


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	if _root == null:
		return
	for fixed: String in ["_flag", "_cup_mark"]:
		var node: Variant = hole_view.get(fixed)
		if node is Node3D:
			(node as Node3D).visible = false
	var across := GolfFuCupTrack.across_at(spec, fight_time)
	if _cup != null:
		_cup.position.x = across - (_a + _b) * 0.5
	var u := inverse_lerp(_a, _b, across) if not is_equal_approx(_a, _b) else 0.5
	_fx.cup(u)
	if (u > 0.98 and _last_u <= 0.98) or (u < 0.02 and _last_u >= 0.02):
		play_at([_root.transform * _cup.position if _cup != null else _root.position], "golf_fu_cup_track", -12.0, 1.0)
	_last_u = u
