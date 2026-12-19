extends GolfFuGimmickView
## Rocket strips' look (GolfFuRocketStrips): a GolfFuProps.rocket_strip on
## each, RocketStripFx's fuses while armed (from the snapshot's re-arm times),
## and its launch pops, boost sound and a speed trail on the boosted ball.

var _fx: Array[RocketStripFx] = []
var _course: GolfFu


func build() -> void:
	var zones: Array = spec.get("rocket_zones", [])
	var ways: Array = spec.get("rocket_ways", [])
	for k in zones.size():
		var z: Vector4 = zones[k]
		var s := (z.x + z.y) * 0.5
		var w := GolfFuPath.width_at(spec, s)
		var at := GolfFuZones.middle(spec, z)
		var d: Vector2 = (GolfFuPath.path_at(spec, s)[1] as Vector2) * float(ways[k])
		var strip := GolfFuProps.rocket_strip(minf(z.w, w) - maxf(z.z, -w), z.y - z.x)
		strip.position = Vector3(at.x, height(at), at.y)
		strip.rotation.y = atan2(-d.x, -d.y)  # boosts along its -Z
		add_child(strip)
		var fx := RocketStripFx.new()
		add_child(fx)
		fx.attach(strip, minf(z.w, w) - maxf(z.z, -w), z.y - z.x)
		_fx.append(fx)


func update(family: GolfFuGimmick, course: GolfFu, fight_time: float, _delta: float) -> void:
	_course = course
	var strips := family as GolfFuRocketStrips
	for k in _fx.size():
		var level := 1.0
		if strips != null and k < strips.armed_at.size():
			level = 1.0 if fight_time >= strips.armed_at[k] else \
				clampf(1.0 - (strips.armed_at[k] - fight_time) / Rules.GOLF_FU_ROCKET_REARM, 0.0, 1.0) * 0.5
		_fx[k].set_armed(level)


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) != "golf_fu_rocket_strips_fire":
		return
	var k := int(ev["k"])
	if k < 0 or k >= _fx.size():
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	_fx[k].launch(Vector3(at.x, height(at), at.y), Vector3(float(ev["dx"]), 0, float(ev["dz"])))
	hole_view.call("_play", "golf_fu_rocket_boost", -4.0, 1.0)
	var id := int(ev.get("ball", -1))
	if id >= 0 and _course != null and _course.ball_for(id) != null:
		var ball: Node3D = (hole_view.get("ball_targets") as Dictionary).get(_course.ball_for(id).id)
		if ball != null:
			_fx[k].speed_trail(ball, 0.6)
