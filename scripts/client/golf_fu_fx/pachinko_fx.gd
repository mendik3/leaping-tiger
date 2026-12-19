class_name PachinkoFx
extends GolfFuFx
## The Pachinko board's pegs (client only, look only): a peg a ball hits
## flashes, a bright glow and a chime ring round it and a few sparkles off it,
## its colour turning round the festival colours peg by peg so a ball's way
## down the board reads as a run of lights.
##
##   var fx := PachinkoFx.new(); view.add_child(fx)
##   fx.setup(board_middle, 14.0)      # optional: culling box round the board
##   fx.peg(at, power)                 # one-shot: a peg (its top centre) hit, power 0..1
##
## Budget: a flash 5 bits, 1 ring, 2 glows (a ball rattling down hits about 3
## pegs a second).

const LIGHTS: Array[Color] = [Color("ffd24a"), Color("ff7a5a"), Color("7ad8c8"), Color("f2f0ff")]

var _next := 0


func setup(middle: Vector3, size := 14.0) -> void:
	place(middle, size)


func peg(at: Vector3, power := 1.0) -> void:
	var p := clampf(power, 0.3, 1.0)
	var c: Color = LIGHTS[_next % LIGHTS.size()]
	_next += 1
	glow(at + Vector3.UP * 0.2, Color(c, 0.95), 0.9 * p + 0.3, 1.6 * p + 0.4, 0.28)
	glow(at + Vector3.UP * 0.2, Color(CREAM, 0.9), 0.5, 0.7, 0.1)
	ring(at + Vector3.UP * 0.05, Color(c, 0.9), 0.3, 0.9 + p * 0.6, 0.35, 0.4)
	spray("dot", int(5 * p) + 1, at + Vector3.UP * 0.25, Vector3.UP, 1.2, 1.5, 3.0, 0.4, 0.13, [c, CREAM], 5.0, 1.0)
