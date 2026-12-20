extends GolfFuGimmickView
## Trap lanterns' look (GolfFuTraps): each lantern (GolfFuProps.trap_lantern)
## rides a GolfFuProps.lantern_rail across its wire where the simulation has
## it at the fight time, with a lead light on the floor GOLF_FU_TRAP_LEAD s
## ahead and its catch circle; its exit (GolfFuProps.lantern_exit) stands
## back up the hole. A caught ball vanishes in a paper swirl and pops out at
## the exit (TeleportLanternFx, the teleport sounds and a falling whistle);
## a wind-chime ting as a lantern turns at a wire end.

const LEAD := 1.0  ## s ahead the lead light shows the lantern (client only)

var _wires: Array = []
var _carriages: Array[Node3D] = []
var _spans: Array[float] = []
var _leads: Array[MeshInstance3D] = []
var _fx: Array[TeleportLanternFx] = []
var _exits: Array[Node3D] = []
var _last_k: Array[float] = []
var _hid: Dictionary = {}


func build() -> void:
	_wires = spec.get("trap_wires", [])
	for k in _wires.size():
		var wire: Array = _wires[k]
		var a: Vector2 = wire[0]
		var b: Vector2 = wire[1]
		var colour := String(wire[6])
		var name_ok := colour if GolfFuProps.LANTERN_COLOURS.has(colour) else "blue"
		var span := maxf(a.distance_to(b), 0.5)
		var mid := (a + b) * 0.5
		var rail := GolfFuProps.lantern_rail(span, GolfFuProps.trap_lantern(name_ok, "moon" if k % 2 == 1 else "sun"))
		rail.position = Vector3(mid.x, height(mid), mid.y)
		var x := a.direction_to(b) if span > 0.5 else Vector2.RIGHT
		rail.rotation.y = atan2(-x.y, x.x)  # its X along the wire
		add_child(rail)
		_carriages.append(rail.find_child("carriage", true, false) as Node3D)
		_spans.append(span)
		var lead := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = Rules.GOLF_FU_TRAP_RADIUS
		disc.bottom_radius = Rules.GOLF_FU_TRAP_RADIUS
		disc.height = 0.02
		lead.mesh = disc
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_color = Color(GolfFuProps.LANTERN_COLOURS[name_ok], 0.35)
		lead.material_override = glow
		add_child(lead)
		_leads.append(lead)
		var exit: Vector2 = wire[4]
		var post := GolfFuProps.lantern_exit(name_ok, "moon" if k % 2 == 1 else "sun")
		post.position = Vector3(exit.x, height(exit), exit.y)
		var inward: Vector2 = wire[5]
		post.rotation.y = atan2(-inward.x, -inward.y)
		add_child(post)
		_exits.append(post)
		var fx := TeleportLanternFx.new()
		add_child(fx)
		_fx.append(fx)
		_last_k.append(-1.0)


func _floor(at: Vector2, up := 0.0) -> Vector3:
	return Vector3(at.x, height(at) + up, at.y)


func update(family: GolfFuGimmick, course: GolfFu, fight_time: float, _delta: float) -> void:
	for k in _wires.size():
		var wire: Array = _wires[k]
		var u := GolfFuTraps.along(wire, fight_time)
		if _carriages[k] != null:
			_carriages[k].position.x = lerpf(-_spans[k] * 0.5, _spans[k] * 0.5, u)
		var lead := GolfFuTraps.point(wire, fight_time + LEAD)
		_leads[k].position = _floor(lead, 0.02)
		# A ting as it turns at either end of its wire.
		var turning := (u > 0.995 and _last_k[k] <= 0.995) or (u < 0.005 and _last_k[k] >= 0.005)
		if turning and fight_time > 0.1:
			play_at([_floor(GolfFuTraps.point(wire, fight_time), 2.0)], "golf_fu_gate_ding", -16.0, 1.8)
		_last_k[k] = u
	if course == null:
		return
	var traps := family as GolfFuTraps
	for id: int in course.balls:
		var hidden := traps != null and traps.riding.has(id)
		GolfFuHiddenBalls.set_hidden(hole_view, _hid, course.ball_for(id).id, hidden)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if kind != "golf_fu_traps_catch" and kind != "golf_fu_traps_drop":
		return
	var k := int(ev["k"])
	if k < 0 or k >= _fx.size():
		return
	var wire: Array = _wires[k]
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var exit: Vector2 = wire[4]
	var inward: Vector2 = wire[5]
	var colour: Color = GolfFuProps.LANTERN_COLOURS.get(String(wire[6]), Color("3f8fd2"))
	var b := (wire[1] as Vector2) - (wire[0] as Vector2)
	var facing := b.orthogonal().normalized() if b.length() > 0.1 else Vector2.RIGHT
	_fx[k].setup(_floor(at, Rules.GONG_BALL_RADIUS), Vector3(facing.x, 0, facing.y), _floor(exit, Rules.GONG_BALL_RADIUS),
		Vector3(inward.x, 0, inward.y), colour)
	if kind == "golf_fu_traps_catch":
		_fx[k].swirl_in(0)
		hole_view.call("_play", "golf_fu_teleport_in", -4.0, 1.0)
		hole_view.call("_play", "golf_fu_kicker_rollback", -10.0, 0.7)  # a falling slide
	else:
		_fx[k].swirl_out(1)
		hole_view.call("_play", "golf_fu_teleport_out", -4.0, 1.0)
