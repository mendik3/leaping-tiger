extends GolfFuGimmickView
## The magnet jade's look (GolfFuMagnets): GolfFuProps.magnet_jade at each
## charm, MagnetJadeFx's inward rings, jade motes on a pulled ball and its
## hum, a flash and a snap as a ball strikes the charm.

var _fx: Array[MagnetJadeFx] = []
var _charms: Array = []
var _hum := 0.0


func build() -> void:
	_charms = spec.get("magnet_charms", [])
	for m: Vector3 in _charms:
		var at := Vector2(m.x, m.y)
		var jade := GolfFuProps.magnet_jade(m.z)
		jade.position = Vector3(at.x, height(at), at.y)
		add_child(jade)
		var fx := MagnetJadeFx.new()
		add_child(fx)
		fx.attach(jade, m.z)
		_fx.append(fx)


func update(_family: GolfFuGimmick, course: GolfFu, _fight_time: float, delta: float) -> void:
	if course == null:
		return
	_hum = maxf(0.0, _hum - delta)
	for id: int in course.balls:
		var shot := course.ball_for(id)
		var at := Vector2(shot.pos.x, shot.pos.z)
		for k in _charms.size():
			var m: Vector3 = _charms[k]
			if at.distance_to(Vector2(m.x, m.y)) < m.z and shot.pos.y < Rules.GOLF_FU_GROUNDED:
				_fx[k].pull(shot.id, Vector3(at.x, height(at) + Rules.GONG_BALL_RADIUS, at.y))
				if _hum <= 0.0 and Vector2(shot.vel.x, shot.vel.z).length() > 0.5:
					hole_view.call("_play", "golf_fu_magnet_jade_hum", -14.0, 1.0)
					_hum = 2.0


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) != "golf_fu_magnets_snap":
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	for k in _charms.size():
		var m: Vector3 = _charms[k]
		if at.distance_to(Vector2(m.x, m.y)) < m.z:
			_fx[k].bump(Vector3(at.x, height(at) + Rules.GONG_BALL_RADIUS, at.y))
	hole_view.call("_play", "golf_fu_magnet_jade_snap", -6.0, 1.0)
