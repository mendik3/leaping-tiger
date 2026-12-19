class_name PlankFx
extends GolfFuFx
## The Plank (client only, look only): a landing or a ball thudding onto it
## shakes dust up between the boards and grit down through them. The Plank is
## floor in the simulation, so nothing here moves it.
##
##   var fx := PlankFx.new(); view.add_child(fx)
##   fx.step(at, 1.0)     # a fighter lands at `at` on the Plank (weight 0..1.5; a ball ~0.5)
##
## Budget: a step at most 11 bits (dust 4, motes 4, grit 3).

const DUST := Color("d8c39a")
const MOTE := Color("fff1c8")
const GRIT := Color("6e5236")


## A landing at `at` (on the boards): dust dabs puff up, a few bright motes
## float, grit drops through the gaps.
func step(at: Vector3, weight := 1.0) -> void:
	var w := clampf(weight, 0.1, 1.5)
	for i in _count(int(round(4 * w))):
		bit("puff", at + Vector3(_rng.randf_range(-0.4, 0.4), 0.08, _rng.randf_range(-0.4, 0.4)),
			Vector3(_rng.randf_range(-0.8, 0.8), 0.4, _rng.randf_range(-0.8, 0.8)), 0.75, 0.55 * w, Color(DUST, 0.75),
			-0.2, 2.5, 0.0, 1.8)
	for i in _count(int(round(4 * w))):
		bit("dot", at + Vector3(_rng.randf_range(-0.5, 0.5), 0.05, _rng.randf_range(-0.5, 0.5)),
			Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.6, 1.4), _rng.randf_range(-0.4, 0.4)),
			_rng.randf_range(0.9, 1.3), 0.12, MOTE, -0.2, 2.2)
	for i in _count(int(round(3 * w))):
		bit("chip", at + Vector3(_rng.randf_range(-0.6, 0.6), -0.15, _rng.randf_range(-0.6, 0.6)),
			Vector3(0, -_rng.randf_range(0.2, 0.8), 0), 0.8, 0.14, GRIT, 9.0, 0.5)
