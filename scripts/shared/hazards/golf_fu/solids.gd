class_name GolfFuSolids
extends RefCounted
## The solids registry (docs/golf-fu-engine.md): everything solid on a hole
## at one moment, in one list that fighters (resolve_solid), Swings
## (blocks_swing) and balls (GolfFuBall) all collide with. GolfFu.solids(t)
## gathers it from the furniture, the wall segments and every gimmick family.
##
## A solid is [a, radius, top, velocity, b, owner, tag, bounce]: a capsule
## round the segment a-b (a disc where b == a), `radius` m thick, standing
## `top` m above the ground (INF: as tall as anything gets; 0: sunk flush),
## moving at `velocity` (x, z m/s, for bounces). `owner` is the gimmick
## family's key that added it ("" for the engine's own), `tag` whatever that
## family wants to know which of its solids it is (an index), and `bounce`
## how much of a ball's speed into it comes back (below 0: the usual
## Rules.GONG_WALL_BOUNCE). A ball bouncing off a family's solid calls that
## family's ball_bumped(). Build them with disc() and segment().

const A := 0
const RADIUS := 1
const TOP := 2
const VELOCITY := 3
const B := 4
const OWNER := 5
const TAG := 6
const BOUNCE := 7


static func disc(at: Vector2, radius: float, top: float, velocity := Vector2.ZERO, owner := "", tag := -1,
		bounce := -1.0) -> Array:
	return [at, radius, top, velocity, at, owner, tag, bounce]


static func segment(a: Vector2, b: Vector2, radius: float, top: float, velocity := Vector2.ZERO, owner := "",
		tag := -1, bounce := -1.0) -> Array:
	return [a, radius, top, velocity, b, owner, tag, bounce]


## How much of a ball's speed into this solid comes back.
static func bounce_of(solid: Array) -> float:
	var b := float(solid[BOUNCE])
	return b if b >= 0.0 else Rules.GONG_WALL_BOUNCE


## The point on a solid's core (its segment, or its centre) nearest this spot.
static func core_point(solid: Array, at: Vector2) -> Vector2:
	var a: Vector2 = solid[A]
	var b: Vector2 = solid[B]
	if a.is_equal_approx(b):
		return a
	return Geometry2D.get_closest_point_to_segment(at, a, b)


## A fighter of this radius, feet at height y, pushed out of every solid
## taller than `step` above its feet.
static func push_out(solids: Array, flat: Vector2, y: float, radius: float, step: float) -> Vector2:
	for solid: Array in solids:
		if float(solid[TOP]) <= y + step:
			continue
		var at := core_point(solid, flat)
		var d := flat - at
		var limit := float(solid[RADIUS]) + radius
		if d.length_squared() < limit * limit:
			var out := d.normalized() if not d.is_zero_approx() else _side_of(solid)
			flat = at + out * limit
	return flat


## Which way out of a solid when a spot is right on its core: across a
## segment, or +x for a disc.
static func _side_of(solid: Array) -> Vector2:
	var ab: Vector2 = (solid[B] as Vector2) - (solid[A] as Vector2)
	return Vector2(-ab.y, ab.x).normalized() if not ab.is_zero_approx() else Vector2.RIGHT


## Whether a solid at least `height` tall stands across the line from a to b.
static func blocks_line(solids: Array, a: Vector2, b: Vector2, height: float) -> bool:
	for solid: Array in solids:
		if float(solid[TOP]) < height:
			continue
		var r := float(solid[RADIUS])
		var p: Vector2 = solid[A]
		var q: Vector2 = solid[B]
		var gap := 0.0
		if p.is_equal_approx(q):
			gap = Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
		else:
			var pts := Geometry2D.get_closest_points_between_segments(a, b, p, q)
			gap = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
		if gap < r:
			return true
	return false
