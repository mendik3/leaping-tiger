class_name LostBallFx
extends GolfFuFx
## A lost ball (client only, look only): where it is lost, a void "poof" (dark
## ink smoke sucked in to a point, an ink ring closing, a violet pop), and
## where it is put back, a pop-back sparkle (a gold ensō, a light, sparkles in
## the ball's colour).
##
##   var fx := LostBallFx.new(); view.add_child(fx)
##   fx.poof(at)                     # the ball vanishes (at: its centre)
##   fx.pop_back(at, ball_colour)    # it reappears (at: its centre)
##
## Budget: a poof at most 22 bits (14 in, 8 out), 3 rings, 2 glows; a pop-back
## at most 22 bits, 2 rings, 2 glows.

const VOID: Array[Color] = [Color(0.16, 0.12, 0.24, 0.9), Color(0.26, 0.18, 0.36, 0.85), Color(0.1, 0.08, 0.14, 0.9)]
const VIOLET: Array[Color] = [Color("b48cff"), Color("e3d2ff"), Color("8a6ad8")]
const IN_TIME := 0.24  ## s the smoke takes to suck in


## The ball is gone at `at`: dark smoke sucked into a point with an ink ring
## closing on it, then a little violet pop.
func poof(at: Vector3) -> void:
	for i in _count(14):
		var from := at + _cone(Vector3.UP, 1.5) * _rng.randf_range(1.1, 1.6)
		var life := IN_TIME * _rng.randf_range(0.85, 1.1)
		bit("puff", from, (at - from) / life, life, _rng.randf_range(0.9, 1.3), VOID[i % 3], 0.0, 0.0, 0.0, 0.2)
	var floor_at := at - Vector3.UP * (Rules.GONG_BALL_RADIUS - 0.05)
	ring(floor_at, Color(VOID[2], 0.95), 2.2, 0.08, IN_TIME, 0.2)
	ring(floor_at, Color(VIOLET[2], 0.8), 1.3, 0.05, IN_TIME * 0.9, 0.4, Basis(), 0.04)
	glow(floor_at - Vector3.UP * 0.02, Color(VOID[2], 0.85), 4.0, 0.6, IN_TIME + 0.15,
		false)
	later(IN_TIME, func() -> void:
		spray("dot", 8, at, Vector3.UP, 1.4, 3.0, 5.5, 0.5, 0.13, VIOLET, 2.0, 2.5)
		ring(floor_at, Color(VIOLET[0], 0.95), 0.1, 1.9, 0.36, 0.3)
		glow(at, Color(VIOLET[1], 0.9), 0.6, 2.4, 0.22))


## The ball is back at `at`: a gold ensō opens on the ground, a soft column of
## light, and sparkles in its colour float up and out.
func pop_back(at: Vector3, colour := Color("fff3d6")) -> void:
	var floor_at := at - Vector3.UP * (Rules.GONG_BALL_RADIUS - 0.04)
	ring(floor_at, Color(GOLD, 1.0), 0.2, 1.6, 0.5, 0.25)
	ring(floor_at, Color(CREAM, 0.85), 0.15, 1.0, 0.4, 0.45, Basis(), 0.08)
	glow(at, Color(CREAM, 0.85), 2.2, 0.6, 0.35)
	glow(at + Vector3.UP * 0.9, Color(GOLD, 0.45), 1.4, 0.4, 0.4)
	var bright := colour.lerp(Color.WHITE, 0.35)
	spray("dot", 14, at, Vector3.UP, 1.1, 1.8, 4.0, 0.8, 0.12, [GOLD, CREAM, bright], -1.0, 2.0)
	for i in _count(8):
		var a := TAU * i / 8.0
		bit("dot", floor_at + Vector3.UP * 0.1, Vector3(cos(a), 0.3, sin(a)) * 4.0, 0.45, 0.09, bright, 0.0, 3.0, 0.12)
