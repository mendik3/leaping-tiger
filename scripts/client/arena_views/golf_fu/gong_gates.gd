extends GolfFuGimmickView
## The gong gate's look (GolfFuGongGates): the bridge's deck
## (GolfFuFloorView.build_deck), GolfFuProps.gong_gate standing across it where
## it leaves the band, its portcullis lifted while the simulation has it open
## (up quickly on the gong, down at once when it shuts), the gate_gong beside
## the path facing it, GongGateFx (shimmer on the gong, the clocks, dings, the
## shudder and the slam) and their sounds.

## Seconds the portcullis takes to rise.
const RISE_TIME := 0.35

var _gates: Array[Node3D] = []
var _gongs: Array[Node3D] = []
var _fx: Array[GongGateFx] = []
var _left: Array[float] = []
var _fresh := GolfFuGongGates.new()
var _attached := false


func build() -> void:
	for piece: Dictionary in spec.get("floors", []):
		if String(piece["family"]) == key:
			GolfFuFloorView.build_deck(self, spec, piece, trim, water_y)
	for g: Dictionary in GolfFuGongGates.gates(spec):
		var mid: Vector2 = g["mid"]
		var across: Vector2 = g["across"]
		var gate := GolfFuProps.gong_gate(float(g["half"]) * 2.0)
		gate.position = Vector3(mid.x, height(mid), mid.y)
		gate.rotation.y = atan2(-across.y, across.x)  # its X across the bridge
		add_child(gate)
		_gates.append(gate)
		var at: Vector2 = g["gong"]
		var normal: Vector2 = g["normal"]
		var gong := GolfFuProps.gate_gong()
		gong.position = Vector3(at.x, height(at), at.y)
		gong.rotation.y = atan2(-normal.x, -normal.y)  # its face (-Z) toward the path
		add_child(gong)
		_gongs.append(gong)
		var fx := GongGateFx.new()
		add_child(fx)
		_fx.append(fx)  # attached once in the tree (update)
		_left.append(0.0)


## Gate i's root (tests check it stands where the simulation has it).
func gate(i: int) -> Node3D:
	return _gates[i]


func update(family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	var own := family as GolfFuGongGates
	if own == null:
		own = _fresh
	if not _attached and is_inside_tree():
		_attached = true
		var list := GolfFuGongGates.gates(spec)
		for i in _fx.size():
			_fx[i].attach(_gates[i], _gongs[i], float((list[i] as Dictionary)["half"]) * 2.0)
	for i in _gates.size():
		var left := own.time_left(i, fight_time)
		var port := _gates[i].get_node("portcullis") as Node3D
		var up := clampf((Rules.GOLF_FU_GATE_OPEN - left) / RISE_TIME, 0.0, 1.0) if left > 0.0 else 0.0
		port.position.y = GolfFuProps.GATE_LIFT * smoothstep(0.0, 1.0, up)
		var was := _left[i]
		if left > 0.0 and was > 0.0 and ceilf(left) < ceilf(was) and ceilf(was) <= 3.0:
			hole_view.call("_play", "golf_fu_gate_ding", -6.0, 1.0)
		if left > 0.0 and was > GongGateFx.WARN and left <= GongGateFx.WARN:
			hole_view.call("_play", "golf_fu_gate_shudder", -5.0, 1.0)
		_left[i] = left
		if _attached:
			_fx[i].open(left, Rules.GOLF_FU_GATE_OPEN)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_gong_gates_"):
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	match kind:
		"golf_fu_gong_gates_gong":
			if _attached:
				_fx[i].strike()
			hole_view.call("_play", "golf_fu_gate_gong", -2.0, randf_range(0.97, 1.03))
			if bool(ev["opened"]):
				hole_view.call("_play", "golf_fu_gate_open", -4.0, 1.0)
		"golf_fu_gong_gates_slam":
			hole_view.call("_play", "golf_fu_gate_slam", -2.0, 1.0)
		"golf_fu_gong_gates_shove":
			hole_view.call("_play", "impact_thud", -6.0, 0.9)
