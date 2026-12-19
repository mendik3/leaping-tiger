class_name CarryZoneFx
extends GolfFuFx
## The Carry zone (client only, look only). The prop
## (GolfFuProps.carry_zone()) paints the stair with pawprints and edge
## dashes; this adds the carried ball's soft gold glow and its drift of
## sparkles, and a small ring where a ball is set down or knocked loose.
##
##   var fx := CarryZoneFx.new(); view.add_child(fx)
##   fx.setup(middle, 14.0)               # the zone's middle and half size (culling box)
##   fx.carry(ball_id, at)                # every frame a ball is carried (its centre; ids
##                                        # 0 or more); not refreshed for 0.2 s, its glow goes
##   fx.set_down(at)                      # one-shot: set down or knocked loose (the floor)
##
## Budget: each carried ball 1 glow and 3 sparkles a second (4 at most); a
## set-down 1 ring, 3 bits.

const PAINT := Color("f4e6c0")
const CARRIES := 4
const TIMEOUT := 0.2


class Carry:
	var glow: MeshInstance3D
	var since := 0.0
	var owed := 0.0


var _carries: Dictionary = {}  ## ball id -> Carry


func setup(middle: Vector3, size := 14.0) -> void:
	place(middle, size)


func carry(ball_id: int, at: Vector3) -> void:
	if not _carries.has(ball_id):
		if _carries.size() >= CARRIES:
			return
		var c := Carry.new()
		c.glow = _soft(self, true, Color(GOLD, 0.0))
		c.glow.scale = Vector3.ONE * 2.4
		_carries[ball_id] = c
	var now: Carry = _carries[ball_id]
	now.since = 0.0
	now.glow.position = at


func set_down(at: Vector3) -> void:
	_need_place()
	ring(at + Vector3.UP * 0.04, Color(PAINT, 0.95), 0.3, 1.6, 0.35, 0.3)
	spray("dot", 3, at + Vector3.UP * 0.3, Vector3.UP, 0.9, 1.0, 2.0, 0.4, 0.12, [GOLD, CREAM], 5.0)


func _reset() -> void:
	for c: Carry in _carries.values():
		c.glow.queue_free()
	_carries.clear()


func _tick(delta: float) -> void:
	if _carries.is_empty():
		return
	var gone := -1
	for id: int in _carries:
		var c: Carry = _carries[id]
		c.since += delta
		if c.since > TIMEOUT:
			c.glow.queue_free()
			gone = id
			continue
		var pulse := 0.55 + 0.15 * sin(_clock * 5.0)
		c.glow.set_instance_shader_parameter("tint", Color(GOLD, pulse))
		c.owed += delta * 3.0 * GameSettings.particle_density()
		while c.owed >= 1.0:
			c.owed -= 1.0
			bit("dot", c.glow.position + _cone(Vector3.ZERO, PI) * 0.5, Vector3.UP * _rng.randf_range(0.6, 1.2), 0.6,
				0.12, GOLD, -0.5, 1.0)
	if gone >= 0:
		_carries.erase(gone)
