extends GolfFuGimmickView
## The bamboo water wheels' look (GolfFuWaterWheels): GolfFuProps.water_wheel
## over each gate, facing the way it bats (its -Z), turned so a paddle hangs
## straight down in the middle of each down window (GolfFuWaterWheels.turn),
## WaterWheelFx's sheets, dips and slaps, and the wheels' sounds (each from
## its wheel, only while it is on screen: GolfFuGimmickView.play_at).

var _props: Array[Node3D] = []
var _fx: Array[WaterWheelFx] = []
var _window: Array[int] = []


func build() -> void:
	for w: Dictionary in GolfFuWaterWheels.wheels(spec):
		var mid: Vector2 = w["mid"]
		var head: Vector2 = w["head"]
		var prop := GolfFuProps.water_wheel(float(w["gate"]), Rules.GOLF_FU_WHEEL_RADIUS)
		add_child(prop)
		prop.position = Vector3(mid.x, height(mid), mid.y)
		prop.basis = Basis.looking_at(Vector3(head.x, 0.0, head.y), Vector3.UP)
		_props.append(prop)
		var fx := WaterWheelFx.new()
		add_child(fx)
		fx.setup(prop.get_node("wheel") as Node3D, float(w["gate"]), Rules.GOLF_FU_WHEEL_RADIUS)
		_fx.append(fx)
		_window.append(-999)


## The prop of wheel i (tests check its paddles against the simulation).
func prop(i: int) -> Node3D:
	return _props[i]


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	var list := GolfFuWaterWheels.wheels(spec)
	for i in mini(list.size(), _props.size()):
		var w: Dictionary = list[i]
		(_props[i].get_node("wheel") as Node3D).rotation.x = GolfFuWaterWheels.turn(w, fight_time)
		var n := GolfFuWaterWheels.window(w, fight_time)
		if GolfFuWaterWheels.is_down(w, fight_time) and n != _window[i]:
			if _window[i] != -999:
				play_at([_props[i].position + Vector3.UP * Rules.GOLF_FU_WHEEL_RADIUS], "golf_fu_wheel_turn", -12.0,
					randf_range(0.95, 1.05))
			_window[i] = n


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_water_wheels_"):
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var spot := Vector3(at.x, height(at) + 0.5, at.y)
	_fx[i].slap(spot, Vector3(float(ev["dx"]), 0.0, float(ev["dz"])))
	if kind == "golf_fu_water_wheels_strike":
		play_at([spot], "golf_fu_wheel_strike", -2.0, randf_range(0.95, 1.05), false)
	else:
		play_at([spot], "golf_fu_wheel_slap", -4.0, randf_range(0.95, 1.1), false)
