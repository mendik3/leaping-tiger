extends GolfFuGimmickView
## Stream channels' look (GolfFuStreams): a GolfFuProps.stream_channel along
## each stream's middle, its water flowing by StreamChannelFx, and the
## stream's babble while a ball rides it.

var _fx: Array[StreamChannelFx] = []
var _riding := 0.0


func build() -> void:
	var zones: Array = spec.get("stream_zones", [])
	var ways: Array = spec.get("stream_ways", [])
	for i in zones.size():
		var z: Vector4 = zones[i]
		var e := GolfFuZones.edges(spec, z, 1.0)
		var left: PackedVector2Array = e[0]
		var right: PackedVector2Array = e[1]
		var path: Array[Vector3] = []
		var width := 0.0
		for k in left.size():
			var c := (left[k] + right[k]) * 0.5
			path.append(Vector3(c.x, height(c), c.y))
			width = maxf(width, left[k].distance_to(right[k]))
		if float(ways[i]) < 0.0:
			path.reverse()
		var channel := GolfFuProps.stream_channel(path, width)
		add_child(channel)
		var fx := StreamChannelFx.new()
		add_child(fx)
		var speeds: Array = spec.get("stream_speeds", [])
		fx.attach(channel, path, width, float(speeds[i]) if i < speeds.size() else Rules.GOLF_FU_STREAMS_SPEED)
		_fx.append(fx)


func update(_family: GolfFuGimmick, course: GolfFu, _fight_time: float, delta: float) -> void:
	if course == null or _fx.is_empty():
		return
	_riding = maxf(0.0, _riding - delta)
	for id: int in course.balls:
		var shot := course.ball_for(id)
		if shot.pos.y < Rules.GOLF_FU_GROUNDED and GolfFuStreams.flow_at(spec, Vector2(shot.pos.x, shot.pos.z)) != Vector2.ZERO:
			if _riding <= 0.0:
				hole_view.call("_play", "golf_fu_stream", -12.0, 1.0)
				_riding = 1.5
