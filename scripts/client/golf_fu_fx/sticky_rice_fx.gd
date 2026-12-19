class_name StickyRiceFx
extends GolfFuFx
## Sticky rice's squish (client only, look only): a ball sinking into the rice
## (or a fighter's foot in it) squishes it, a splat of white paste ring, rice
## grains flicked up, a short stretched string of paste after it, a soft
## shadowy dent that fills back in.
##
##   var fx := StickyRiceFx.new(); view.add_child(fx)
##   fx.setup(middle, 8.0)          # the patch's middle and half size (first)
##   fx.squish(at, power)           # one-shot at the floor under it; power 0..1
##                                  # (a ball entering fast 1, a footstep 0.3)
##
## Budget: a squish at most 14 bits, 2 rings, 1 floor glow.

const PASTE := Color("f6f2e6")
const GRAIN: Array[Color] = [Color("fffcf2"), Color("efe8d4"), Color("e4dcc4")]
const DENT := Color(0.45, 0.4, 0.32, 0.7)


func setup(middle: Vector3, size := 8.0) -> void:
	place(middle, size)


func squish(at: Vector3, power := 1.0) -> void:
	_need_place()
	var p := clampf(power, 0.2, 1.0)
	var foot := at + Vector3.UP * 0.03
	glow(foot, DENT, 0.8 + p * 0.6, 1.2 + p * 0.5, 0.7, false)
	ring(foot + Vector3.UP * 0.01, Color(0.55, 0.5, 0.4, 0.9), 0.3, 0.9 + p * 0.7, 0.35, 0.2)
	ring(foot + Vector3.UP * 0.02, Color(GRAIN[2], 0.85), 0.2, 0.6 + p * 0.5, 0.5, 0.5, Basis(), 0.05)
	var n := _count(int(9 * p) + 2)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		bit("dot", foot + out * 0.3, out * _rng.randf_range(1.0, 2.2) * p + Vector3.UP * _rng.randf_range(1.5, 3.0) * p,
			0.45, 0.12, GRAIN[i % 3], 9.0)
	# Paste dabs that stretch up and sag back.
	spray("puff", 3, foot + Vector3.UP * 0.1, Vector3.UP, 0.6, 0.5, 1.2 * p, 0.4, 0.35, [Color(PASTE, 0.9)], 4.0, 2.0,
		0.0, 0.6)
