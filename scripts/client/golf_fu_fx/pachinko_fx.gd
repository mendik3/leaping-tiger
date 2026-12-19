class_name PachinkoFx
extends GolfFuFx
## The Pachinko board's pegs (client only, look only): a peg a ball hits
## flashes, a bright glow and a chime ring round it and a few sparkles off it,
## its colour turning round the festival colours peg by peg so a ball's way
## down the board reads as a run of lights.
##
##   var fx := PachinkoFx.new(); view.add_child(fx)
##   fx.attach(board, 15.0, 2.6)       # GolfFuProps.pachinko_board(length, .., drop)'s
##                                     # root, in the tree (first): its slope tilts the rings
##   fx.peg(at, power)                 # one-shot: a peg (its top centre) hit, power 0..1
##
## Budget: a flash 5 bits, 1 ring, 2 glows (a ball rattling down hits about 3
## pegs a second).

const LIGHTS: Array[Color] = [Color("ffd24a"), Color("ff7a5a"), Color("7ad8c8"), Color("f2f0ff")]

var _next := 0
var _up := Vector3.UP  ## the board's normal


func attach(board: Node3D, length := 15.0, drop := 2.6) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * board.global_transform
	_up = (t.basis * Vector3(0, length, -drop)).normalized()
	place(t * Vector3(0, -drop * 0.5, -length * 0.5), length * 0.5 + 5.0)


func peg(at: Vector3, power := 1.0) -> void:
	_need_place()
	var p := clampf(power, 0.3, 1.0)
	var c: Color = LIGHTS[_next % LIGHTS.size()]
	_next += 1
	glow(at + _up * 0.2, Color(c, 0.95), 0.6 * p + 0.3, 1.1 * p + 0.3, 0.28)
	glow(at + _up * 0.2, Color(CREAM, 0.9), 0.4, 0.6, 0.1)
	ring(at + _up * 0.05, Color(c, 0.9), 0.25, 0.6 + p * 0.4, 0.35, 0.4, facing(_up))
	spray("dot", int(5 * p) + 1, at + _up * 0.25, _up, 1.2, 1.5, 3.0, 0.4, 0.13, [c, CREAM], 5.0, 1.0)
