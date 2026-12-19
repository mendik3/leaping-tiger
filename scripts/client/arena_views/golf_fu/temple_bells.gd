extends GolfFuGimmickView
## The temple bell's look (GolfFuTempleBells): GolfFuProps.temple_bell on each
## spot, its frame's beam along the path, and TempleBellFx: the swing, sound
## rings and the dust ring rolling out to GOLF_FU_BELL_RADIUS on a BOOM (with
## a medium screen shake), and a hop of dust under each ball it shakes loose.

var _bells: Array[Node3D] = []
var _fx: Array[TempleBellFx] = []
var _attached := false


func build() -> void:
	for b: Dictionary in GolfFuTempleBells.bells(spec):
		var at: Vector2 = b["at"]
		var along: Vector2 = b["along"]
		var bell := GolfFuProps.temple_bell()
		bell.position = Vector3(at.x, height(at), at.y)
		bell.rotation.y = atan2(-along.y, along.x)  # its frame's X along the path
		add_child(bell)
		_bells.append(bell)
		var fx := TempleBellFx.new()
		add_child(fx)
		_fx.append(fx)  # attached once in the tree (update)


## Bell i's root (tests check it stands where the simulation has it).
func bell(i: int) -> Node3D:
	return _bells[i]


func update(_family: GolfFuGimmick, _course: GolfFu, _fight_time: float, _delta: float) -> void:
	if not _attached and is_inside_tree():
		_attached = true
		for i in _fx.size():
			_fx[i].attach(_bells[i], Rules.GOLF_FU_BELL_RADIUS)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_temple_bells_") or not _attached:
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	match kind:
		"golf_fu_temple_bells_boom":
			_fx[i].boom()
			hole_view.call("_play", "golf_fu_bell_boom", 0.0, 1.0)
			hole_view.call("_shake_camera", 0.45)
		"golf_fu_temple_bells_jolt":
			var at := Vector2(float(ev["x"]), float(ev["z"]))
			_fx[i].jolt(Vector3(at.x, height(at) + Rules.GONG_BALL_RADIUS, at.y))
			hole_view.call("_play", "golf_fu_bell_rattle", -10.0, randf_range(0.95, 1.1))
