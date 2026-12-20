extends GolfFuGimmickView
## The dragon mouth's look (GolfFuMouths): GolfFuProps.dragon_head with its
## mouth where the simulation's is, the jaw shutting on the clock,
## GolfFuProps.dragon_tail at the exit, and DragonMouthFx's telegraph, ride
## glow, vent smoke and spit, with the mouth's sounds.

const WARN := 0.6  ## s of telegraph before the jaws shut (client only)

var _heads: Array[Node3D] = []
var _jaws: Array[Node3D] = []
var _fx: Array[DragonMouthFx] = []
var _was_open: Array[bool] = []
var _hid: Dictionary = {}


func build() -> void:
	for h: Array in spec.get("mouth_heads", []):
		var mouth: Vector2 = h[0]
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


func update(family: GolfFuGimmick, course: GolfFu, fight_time: float, _delta: float) -> void:
	var u := fposmod(fight_time, Rules.GOLF_FU_MOUTH_CYCLE)
	var open := GolfFuMouths.open(fight_time)
	var warn := 1.0 if not open else clampf((u - (Rules.GOLF_FU_MOUTH_OPEN - WARN)) / WARN, 0.0, 1.0)
	var shut := 0.0 if open else clampf((u - Rules.GOLF_FU_MOUTH_OPEN) / 0.15, 0.0, 1.0) \
		* clampf((Rules.GOLF_FU_MOUTH_CYCLE - u) / 0.15, 0.0, 1.0)
	for k in _heads.size():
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
