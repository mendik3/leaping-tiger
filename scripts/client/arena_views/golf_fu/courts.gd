extends GolfFuGimmickView
## The Turning courtyard's look (GolfFuCourts): GolfFuProps.turning_courtyard()
## at each court, its ring turned from the clock (the sim's angle; the view's
## rotation.y is minus it) by TurningCourtyardFx, which also lights a door
## lined up with a gate. A ratchet clicks faster as a door nears a gate, and
## a door lining up thunks.

const RATCHET_NEAR := 0.6  ## rad before a door lines up that the ratchet starts

var _fx: Array[TurningCourtyardFx] = []
var _lined: Array = []  ## per court: [the door at each gate last frame]
var _tick := 0.0
## Per court: [its prop, radius, entry, exit, door apart] until its effect is
## attached (it reads global transforms: only once the view is in the tree).
var _pending: Array = []


func build() -> void:
	for ring: Dictionary in spec.get("court_rings", []):
		var centre: Vector2 = ring["centre"]
		var gates: Array = ring["gates"]
		var doors: Array = ring["doors"]
		var entry := -rad_to_deg(float(gates[0]))
		var exit := -rad_to_deg(float(gates[1]))
		var apart := fposmod(-rad_to_deg(float(doors[1]) - float(doors[0])), 360.0)
		var r := float(ring["radius"])
		var court := GolfFuProps.turning_courtyard(r, Rules.GOLF_FU_COURT_DOOR, entry, exit, apart, 1.3, float(ring["turn"]))
		court.position = Vector3(centre.x, height(centre), centre.y)
		add_child(court)
		var fx := TurningCourtyardFx.new()
		add_child(fx)
		_pending.append([court, r, entry, exit, apart])
		_fx.append(fx)
		_lined.append([-1, -1])


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, delta: float) -> void:
	var rings: Array = spec.get("court_rings", [])
	if not _pending.is_empty():
		if not is_inside_tree():
			return
		for i in _pending.size():
			var p: Array = _pending[i]
			_fx[i].attach(p[0], float(p[1]), float(p[2]), float(p[3]), float(p[4]), Rules.GOLF_FU_COURT_DOOR)
		_pending.clear()
	_tick -= delta
	for i in _fx.size():
		var ring: Dictionary = rings[i]
		var c: Vector2 = ring["centre"]
		var heard: Array = [Vector3(c.x, height(c), c.y)]
		_fx[i].turn(-GolfFuCourts.ring_angle(ring, fight_time))
		var nearest := INF
		for g in 2:
			var door := GolfFuCourts.door_at_gate(ring, g, fight_time)
			if door >= 0 and int(_lined[i][g]) < 0:
				play_at(heard, "golf_fu_court_door", -7.0, 1.0 if door == 0 else 0.85)
			_lined[i][g] = door
			for k in 2:
				var off := absf(angle_difference(GolfFuCourts.door_angle(ring, k, fight_time), float(ring["gates"][g])))
				nearest = minf(nearest, off)
		if nearest < RATCHET_NEAR and nearest > float(ring["door_half"]) and _tick <= 0.0:
			play_at(heard, "golf_fu_court_ratchet", -16.0, 1.0 + (1.0 - nearest / RATCHET_NEAR) * 0.3)
			_tick = lerpf(0.12, 0.5, nearest / RATCHET_NEAR)
