class_name KickerFx
extends GolfFuFx
## A Kicker's launch (client only, look only): as a ball leaves the lip fast
## enough, a puff of dust thrown off the lip, a ring standing across its way, a
## short speed trail after it; a ball too slow rolls back with a small scuff.
##
##   var fx := KickerFx.new(); view.add_child(fx)
##   fx.setup(lip)                    # the lip (GolfFuProps.kicker()'s "lip" marker), first
##   fx.launch(lip, dir, ball_node)   # one-shot at the lip, along dir (ball_node may be null)
##   fx.roll_back(lip)                # one-shot: too slow, it rolls back
##
## Budget: a launch 16 bits, 2 rings (standing across its way), 1 glow, plus a speed trail (1 draw and 10
## sparks a second for 0.5 s); a roll-back 5 bits.

const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")


func setup(lip: Vector3, size := 10.0) -> void:
	place(lip, size)


func launch(lip: Vector3, dir: Vector3, ball: Node3D = null) -> void:
	_need_place()
	var d := dir.normalized() if not dir.is_zero_approx() else Vector3.FORWARD
	var flat := Vector3(d.x, 0, d.z).normalized()
	ring(lip + d * 0.4, Color(CREAM, 0.95), 0.4, 1.5, 0.3, 0.35, facing(d))
	ring(lip + d * 0.9, Color(DUST, 0.8), 0.5, 2.0, 0.4, 0.55, facing(d), 0.04)
	glow(lip + Vector3.UP * 0.4, Color(GOLD, 0.6), 1.0, 2.2, 0.2)
	for i in _count(12):
		var side := flat.cross(Vector3.UP) * _rng.randf_range(-1.0, 1.0)
		bit("puff", lip + side * 0.5 + Vector3.UP * 0.15, (side * 1.8 - flat * _rng.randf_range(0.5, 1.5)
			+ Vector3.UP * _rng.randf_range(0.6, 1.4)), _rng.randf_range(0.5, 0.8), _rng.randf_range(0.45, 0.65),
			Color(DUST if i % 3 else DUST_DARK, 0.75), -0.4, 3.0, 0.0, 2.0)
	spray("dot", 4, lip + Vector3.UP * 0.3, d, 0.5, 4.0, 6.0, 0.35, 0.13, [CREAM, GOLD], 6.0, 1.0, 0.08)
	if ball != null:
		speed_trail(ball, 0.5, CREAM, 10.0, 0.45)


func roll_back(lip: Vector3) -> void:
	_need_place()
	spray("puff", 5, lip + Vector3.UP * 0.1, Vector3.UP, 1.2, 0.4, 1.0, 0.45, 0.35, [Color(DUST, 0.6)], -0.3, 3.0, 0.0, 1.6)
