extends GolfFuGimmickView
## The dragon mouth's look (GolfFuMouths): GolfFuProps.dragon_head with its
## mouth where the simulation's is, the jaw shutting on the clock,
## GolfFuProps.dragon_tail at the exit, DragonMouthFx's telegraph, ride
## glow, vent smoke and spit, with the mouth's sounds, and the aim lane: a
## glowing strip on the floor in front of the lip along the mouth's axis, as
## wide as the real catch (2 x GOLF_FU_MOUTH_LIP), bright while the jaws are
## open, fading with the telegraph and dim while shut.

const WARN := 0.6  ## s of telegraph before the jaws shut (client only)
const LANE_LEN := 7.0  ## m the aim lane runs out from the lip toward the tee
const LANE_FROM := 0.35  ## m in front of the mouth point it starts (the jaw's tip)
const LANE_STEP := 0.5  ## m per slice, each at the floor's height
const LANE_COLOUR := Color("ffc861")
const LANE_OPEN := 0.55  ## the lane's brightness while open (it breathes a little)
const LANE_SHUT := 0.12  ## and while shut

var _heads: Array[Node3D] = []
var _jaws: Array[Node3D] = []
var _fx: Array[DragonMouthFx] = []
var _was_open: Array[bool] = []
var _hid: Dictionary = {}
var _lanes: Array[StandardMaterial3D] = []


func build() -> void:
	for h: Array in spec.get("mouth_heads", []):
		var mouth: Vector2 = h[4]  # the jaw's lip (h[0] is the Bumper disc's centre)
		var d := mouth.direction_to(h[1] as Vector2)
		var head := GolfFuProps.dragon_head()
		var at := mouth + d * 1.9
		head.position = Vector3(at.x, height(mouth), at.y)
		head.rotation.y = atan2(d.x, d.y)  # its mouth (-Z) toward the tee
		add_child(head)
		_heads.append(head)
		_jaws.append(head.find_child("jaw", true, false) as Node3D)
		var tail_at: Vector2 = h[2]
		var way: Vector2 = h[3]
		var tail := GolfFuProps.dragon_tail()
		var t_at := tail_at - way * 0.3
		tail.position = Vector3(t_at.x, height(tail_at), t_at.y)
		tail.rotation.y = atan2(-way.x, -way.y)  # out along its -Z
		add_child(tail)
		var fx := DragonMouthFx.new()
		add_child(fx)
		fx.setup(head, tail)
		_fx.append(fx)
		_was_open.append(true)
		_lanes.append(_lane(mouth, d))


## The aim lane in front of the mouth at `mouth`, the throat along `d`: a
## soft fill fading toward the tee, bright edges at the catch's width and
## chevrons pointing in, each slice laid on the floor. Returns its material.
func _lane(mouth: Vector2, d: Vector2) -> StandardMaterial3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := d.orthogonal()
	var half := Rules.GOLF_FU_MOUTH_LIP
	var quad := func(a: Vector2, b: Vector2, c: Vector2, e: Vector2, alpha_ab: float, alpha_ce: float) -> void:
		var pts: Array[Vector2] = [a, b, c, e]
		var al: Array[float] = [alpha_ab, alpha_ab, alpha_ce, alpha_ce]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, al[i]))
			st.add_vertex(Vector3(pts[i].x, height(pts[i]) + 0.035, pts[i].y))
	var n := ceili(LANE_LEN / LANE_STEP)
	for k in n:
		var u0 := float(k) / n
		var u1 := float(k + 1) / n
		var p0 := mouth - d * (LANE_FROM + LANE_LEN * u0)
		var p1 := mouth - d * (LANE_FROM + LANE_LEN * u1)
		var a0 := 1.0 - u0
		var a1 := 1.0 - u1
		quad.call(p0 - side * half, p0 + side * half, p1 + side * half, p1 - side * half, 0.35 * a0, 0.35 * a1)
		for sgn: float in [-1.0, 1.0]:
			var o := side * sgn * half
			var i := side * sgn * (half - 0.09)
			quad.call(p0 + i, p0 + o, p1 + o, p1 + i, a0, a1)
	# Chevrons pointing into the mouth.
	for k in 4:
		var at := mouth - d * (LANE_FROM + 0.9 + 1.5 * k)
		var fade := 1.0 - (0.9 + 1.5 * k) / LANE_LEN
		var tip := at + d * 0.45
		for sgn: float in [-1.0, 1.0]:
			var back := at + side * sgn * half * 0.6
			quad.call(back, back + d * 0.16, tip + d * 0.16, tip, 0.9 * fade, 0.9 * fade)
	var lane := MeshInstance3D.new()
	lane.name = "AimLane"
	lane.mesh = st.commit()
	lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.vertex_color_use_as_albedo = true
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color(LANE_COLOUR, LANE_OPEN)
	lane.material_override = glow
	add_child(lane)
	return glow


func update(family: GolfFuGimmick, course: GolfFu, fight_time: float, _delta: float) -> void:
	var u := fposmod(fight_time, Rules.GOLF_FU_MOUTH_CYCLE)
	var open := GolfFuMouths.open(fight_time)
	var warn := 1.0 if not open else clampf((u - (Rules.GOLF_FU_MOUTH_OPEN - WARN)) / WARN, 0.0, 1.0)
	var shut := 0.0 if open else clampf((u - Rules.GOLF_FU_MOUTH_OPEN) / 0.15, 0.0, 1.0) \
		* clampf((Rules.GOLF_FU_MOUTH_CYCLE - u) / 0.15, 0.0, 1.0)
	var glow := LANE_SHUT
	if open:
		glow = lerpf(LANE_OPEN * (0.85 + 0.15 * sin(fight_time * TAU * 1.2)), LANE_SHUT, warn)
	for k in _heads.size():
		_lanes[k].albedo_color = Color(LANE_COLOUR, glow)
		_fx[k].jaws(warn)
		if _jaws[k] != null:
			_jaws[k].rotation.x = GolfFuProps.DRAGON_JAW_SHUT * shut
		if open != _was_open[k] and fight_time > 0.1:
			play_at([_heads[k].position], "golf_fu_mouth_open" if open else "golf_fu_mouth_close", -10.0, 1.0)
		_was_open[k] = open
	if course == null:
		return
	var mouths := family as GolfFuMouths
	for id: int in course.balls:
		var shot := course.ball_for(id)
		var inside := mouths != null and mouths.riding.has(id)
		GolfFuHiddenBalls.set_hidden(hole_view, _hid, shot.id, inside)
		if inside:
			var ride: Array = mouths.riding[id]
			var k := int(ride[0])
			var left := float(ride[1]) - fight_time
			_fx[k].ride(shot.id, clampf(1.0 - left / Rules.GOLF_FU_MOUTH_RIDE, 0.0, 1.0))
			_fx[k].vent(shot.id, clampf(1.0 - left / 0.8, 0.0, 1.0))


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if kind == "golf_fu_mouths_swallow":
		hole_view.call("_play", "golf_fu_mouth_swallow", -4.0, 1.0)
	elif kind == "golf_fu_mouths_spit":
		var k := int(ev["k"])
		var at := Vector2(float(ev["x"]), float(ev["z"]))
		if k >= 0 and k < _fx.size():
			_fx[k].spit(Vector3(at.x, height(at) + Rules.GONG_BALL_RADIUS, at.y), Vector3(float(ev["dx"]), 0, float(ev["dz"])))
		hole_view.call("_play", "golf_fu_mouth_spit", -4.0, 1.0)
