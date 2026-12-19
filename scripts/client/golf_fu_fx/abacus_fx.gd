class_name AbacusFx
extends GolfFuFx
## The Giant abacus (client only, look only): a strike shoving a bead throws a
## burst of wood chips and dust off its face with an ensō standing across the
## rod; beads knocking together clack with a smaller burst between them; a
## bead stopping hard at a rod's end thumps.
##
##   var fx := AbacusFx.new(); view.add_child(fx)
##   fx.setup(middle, 12.0)               # optional: culling box round the rods
##   fx.shove(at, along, power)           # one-shot: a bead struck at `at` (its surface),
##                                        # sent along the rod `along`, power 0..1 (speed / 8 m/s)
##   fx.clack(at, along)                  # one-shot: two beads meet at `at`
##
## Budget: a shove at most 20 bits, 2 rings, 1 glow; a clack 6 bits, 1 ring.

const WOOD: Array[Color] = [Color("b98b55"), Color("8b5a2b"), Color("e2cf9c")]
const DUST := Color(0.9, 0.84, 0.7, 0.7)


func setup(middle: Vector3, size := 12.0) -> void:
	place(middle, size)


func shove(at: Vector3, along: Vector3, power := 1.0) -> void:
	var p := clampf(power, 0.2, 1.0)
	var d := along.normalized() if not along.is_zero_approx() else Vector3.RIGHT
	ring(at, Color(CREAM, 0.95), 0.3, 1.2 + p, 0.32, 0.35, facing(d))
	ring(at - d * 0.1, Color(GOLD, 0.8), 0.2, 0.9 + p * 0.8, 0.26, 0.45, facing(d), 0.05)
	glow(at, Color(CREAM, 0.7), 0.8, 1.8, 0.16)
	spray("chip", int(10 * p) + 2, at, -d + Vector3.UP * 0.6, 1.0, 2.5, 5.5 * p + 1.5, 0.7, 0.16, WOOD, 9.0, 1.0)
	spray("puff", int(6 * p) + 2, at, -d * 0.5 + Vector3.UP * 0.3, 1.3, 0.6, 1.6, 0.6, 0.45, [DUST], -0.3, 3.0, 0.0, 1.8)
	# Streaks along the rod the way it goes.
	spray("dot", 4, at + d * 0.3, d, 0.25, 6.0, 9.0, 0.22, 0.12, [CREAM], 0.0, 4.0, 0.12)


func clack(at: Vector3, along: Vector3) -> void:
	var d := along.normalized() if not along.is_zero_approx() else Vector3.RIGHT
	ring(at, Color(CREAM, 0.85), 0.2, 0.9, 0.22, 0.4, facing(d))
	spray("chip", 3, at, Vector3.UP, 1.2, 1.5, 3.0, 0.5, 0.13, WOOD, 9.0, 1.0)
	spray("puff", 3, at, Vector3.UP, 1.2, 0.4, 1.0, 0.5, 0.35, [DUST], -0.3, 3.0, 0.0, 1.6)
