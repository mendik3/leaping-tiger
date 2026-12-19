class_name SplashFx
extends GolfFuFx
## A Splash, a lost ball (client only, look only): where it is lost, a void
## "poof" (dark ink smoke sucked in to a point with a pale rim, a violet pop),
## and where it is put back, a pop-back sparkle (a gold ensō, a light,
## sparkles in the ball's colour).
##
##   var fx := SplashFx.new(); view.add_child(fx)
##   fx.poof(at)                     # gone (at: the ball's centre) over water or the void
##   fx.poof(at, true)               # gone on solid ground: adds the ring and blot on the floor
##   fx.pop_back(at, ball_colour)    # back (at: its centre, on the floor)
##
## Budget: a poof at most 22 bits (14 in, 8 out), up to 3 rings, 3 glows; a
## pop-back at most 22 bits, 2 rings, 2 glows.

const VOID: Array[Color] = [Color(0.16, 0.12, 0.24, 0.9), Color(0.26, 0.18, 0.36, 0.85), Color(0.1, 0.08, 0.14, 0.9)]
const VIOLET: Array[Color] = [Color("b48cff"), Color("e3d2ff"), Color("8a6ad8")]
const RIM := Color("efe6ff")
const IN_TIME := 0.24  ## s the smoke takes to suck in


## The ball is gone at `at`: dark smoke sucked into a point inside a pale
## closing rim, then a violet pop. on_floor adds a ring and a dark blot on the
## ground under it.
func poof(at: Vector3, on_floor := false) -> void:
	for i in _count(14):
		var from := at + _cone(Vector3.UP, 1.5) * _rng.randf_range(1.1, 1.6)
		var life := IN_TIME * _rng.randf_range(0.85, 1.1)
		bit("puff", from, (at - from) / life, life, _rng.randf_range(0.9, 1.3), VOID[i % 3], 0.0, 0.0, 0.0, 0.2)
	glow(at, Color(RIM, 0.55), 3.2, 0.4, IN_TIME, true)
	glow(at, Color(VOID[2], 0.8), 2.4, 0.3, IN_TIME, true)
	if on_floor:
		var floor_at := at - Vector3.UP * (Rules.GONG_BALL_RADIUS - 0.05)
		ring(floor_at, Color(VOID[2], 0.95), 2.2, 0.08, IN_TIME, 0.2)
		glow(floor_at - Vector3.UP * 0.02, Color(VOID[2], 0.85), 4.0, 0.6, IN_TIME + 0.15, false)
	later(IN_TIME, func() -> void:
		spray("dot", 8, at, Vector3.UP, 1.4, 3.0, 5.5, 0.5, 0.15, VIOLET, 2.0, 2.5)
		ring(at, Color(VIOLET[0], 0.95), 0.1, 1.9, 0.36, 0.3, facing(Vector3.UP))
		glow(at, Color(VIOLET[1], 0.9), 0.6, 2.4, 0.22))


## The ball is back at `at` (its centre, resting on the floor): a gold ensō
## opens on the ground, a soft column of light, sparkles in its colour.
func pop_back(at: Vector3, colour := Color("fff3d6")) -> void:
	var floor_at := at - Vector3.UP * (Rules.GONG_BALL_RADIUS - 0.04)
	ring(floor_at, Color(GOLD, 1.0), 0.2, 1.6, 0.5, 0.25)
	ring(floor_at, Color(CREAM, 0.85), 0.15, 1.0, 0.4, 0.45, Basis(), 0.08)
	glow(at, Color(CREAM, 0.85), 2.2, 0.6, 0.35)
	glow(at + Vector3.UP * 0.9, Color(GOLD, 0.45), 1.4, 0.4, 0.4)
	var bright := colour.lerp(Color.WHITE, 0.35)
	spray("dot", 14, at, Vector3.UP, 1.1, 1.8, 4.0, 0.8, 0.15, [GOLD, CREAM, bright], -1.0, 2.0)
	var n := _count(8)
	for i in n:
		var a := TAU * i / n
		bit("dot", floor_at + Vector3.UP * 0.1, Vector3(cos(a), 0.3, sin(a)) * 4.0, 0.45, 0.13, bright, 0.0, 3.0, 0.1)
