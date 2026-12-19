class_name TempleBellFx
extends GolfFuFx
## The Temple bell's boom (client only, look only): when the bell rings, sound
## rings burst off it, its mouth flashes, and a dust ring rolls out along the
## floor to the radius the boom reaches (so everyone sees who is in it), ending
## in a faint gold mark at its edge; each loose ball the boom shakes jolts with
## a hop of dust as the ring passes under it.
##
##   var fx := TempleBellFx.new(); view.add_child(fx)
##   fx.setup(bell_mouth, floor_y, 10.0)   # bell (its mouth's centre), floor height, boom radius
##   fx.boom()                             # one-shot: the bell rings
##   fx.jolt(ball_at)                      # one-shot per shaken ball (its centre); the dust
##                                         # waits for the ring to reach it
##
## Budget: a boom 3 rings standing, 2 on the floor, 3 glows, 24 dust puffs
## round the ring's foot; a jolt 6 bits, 1 ring.

const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")
const BRONZE := Color("d89a3a")
const SPEED := 22.0  ## m/s the floor ring rolls out at

var bell := Vector3.ZERO
var floor_y := 0.0
var radius := 10.0


func setup(mouth: Vector3, ground_y: float, boom_radius := 10.0) -> void:
	bell = mouth
	floor_y = ground_y
	radius = boom_radius
	place(mouth, boom_radius + 4.0)


func boom() -> void:
	var life := radius / SPEED
	var foot := Vector3(bell.x, floor_y + 0.05, bell.z)
	for i in 3:
		ring(bell + Vector3.UP * (0.6 + i * 0.5), Color(CREAM if i % 2 == 0 else BRONZE, 0.85), 0.8, 3.2 + i, 0.6,
			0.35, Basis(), i * 0.1)
	glow(bell, Color(BRONZE, 0.8), 2.0, 4.5, 0.35)
	glow(bell + Vector3.UP * 0.6, Color(CREAM, 0.9), 1.2, 2.6, 0.16)
	ring(foot, Color(DUST, 0.95), 1.0, radius, life * 1.15, 0.55)
	ring(foot + Vector3.UP * 0.01, Color(GOLD, 0.6), radius * 0.97, radius * 1.02, 0.7, 0.4, Basis(), life)
	glow(foot, Color(DUST_DARK, 0.6), 2.0, 6.0, 0.5, false)
	# Dust kicked up round the ring's foot as it rolls.
	var n := _count(24)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		var r := _rng.randf_range(0.25, 0.95) * radius
		var p := foot + out * r
		later(r / SPEED, func() -> void:
			bit("puff", p, out * _rng.randf_range(1.5, 3.0) + Vector3.UP * _rng.randf_range(0.5, 1.2),
				_rng.randf_range(0.5, 0.8), _rng.randf_range(0.5, 0.75), Color(DUST if i % 3 else DUST_DARK, 0.7),
				-0.4, 3.0, 0.0, 1.8))


func jolt(ball: Vector3) -> void:
	var foot := Vector3(ball.x, floor_y + 0.04, ball.z)
	var d := Vector2(ball.x - bell.x, ball.z - bell.z).length()
	later(d / SPEED, func() -> void:
		ring(foot, Color(CREAM, 0.9), 0.4, 1.4, 0.3, 0.4)
		spray("puff", 4, foot + Vector3.UP * 0.1, Vector3.UP, 1.3, 0.8, 1.8, 0.5, 0.4, [Color(DUST, 0.75)], -0.3, 3.0,
			0.0, 1.8)
		spray("dot", 2, foot + Vector3.UP * 0.2, Vector3.UP, 0.8, 2.0, 3.0, 0.4, 0.12, [CREAM], 8.0))
