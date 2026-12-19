class_name DragonBoatFx
extends GolfFuFx
## A Dragon boat's wake (client only, look only): white water peeling off its
## bow to both sides in a V, foam churning behind its stern, spray off the bow
## and paddle splashes along its sides keeping time with its drummer.
##
##   var fx := DragonBoatFx.new(); view.add_child(fx)
##   fx.setup(river_middle, 40.0)          # the middle and half size of its run (first)
##   fx.wake(boat_id, bow, dir, speed)     # every frame a boat is on the water: its bow
##                                         # at the waterline, heading, speed (m/s); not
##                                         # refreshed for 0.2 s, its wake stops
##   fx.fell_in(at)                        # one-shot: something fell off it into the water
##
## Boats ride GolfFuProps.dragon_boat() (origin on the water, bow at -Z,
## LENGTH long). Boat ids are 0 or more.
## Budget: per boat about 18 foam dabs and 6 drops a second at 4 m/s (2 boats
## at most); something falling in 10 bits, 2 rings.

const FOAM := Color(0.95, 0.97, 0.95, 0.85)
const FOAM_DIM := Color(0.8, 0.88, 0.88, 0.7)
const DROP := Color("dff2f4")
const DROPS: Array[Color] = [DROP]
const LENGTH := 4.8  ## m, the deck
const WIDTH := 1.6
const BOATS := 2
const TIMEOUT := 0.2


class Boat:
	var bow := Vector3.ZERO
	var dir := Vector3.FORWARD
	var speed := 4.0
	var since := 0.0
	var owed := 0.0
	var stroke := 0.0


var _boats: Dictionary = {}  ## boat id -> Boat


func setup(middle: Vector3, size := 40.0) -> void:
	place(middle, size)


func wake(boat_id: int, bow: Vector3, dir: Vector3, speed := 4.0) -> void:
	if not _boats.has(boat_id):
		if _boats.size() >= BOATS:
			return
		_boats[boat_id] = Boat.new()
	var b: Boat = _boats[boat_id]
	var flat := Vector3(dir.x, 0, dir.z)
	b.dir = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	b.bow = bow
	b.speed = speed
	b.since = 0.0


func fell_in(at: Vector3) -> void:
	_need_place()
	ring(at, Color(FOAM, 0.9), 0.3, 1.6, 0.45, 0.35)
	ring(at, Color(FOAM_DIM, 0.7), 0.2, 2.2, 0.7, 0.5, Basis(), 0.12)
	spray("dot", 10, at + Vector3.UP * 0.1, Vector3.UP, 0.8, 2.0, 4.5, 0.6, 0.13, [DROP, FOAM], 9.0)


func _reset() -> void:
	_boats.clear()


func _tick(delta: float) -> void:
	if _boats.is_empty():
		return
	var gone := -1
	for id: int in _boats:
		var b: Boat = _boats[id]
		b.since += delta
		if b.since > TIMEOUT:
			gone = id
			continue
		var side := b.dir.cross(Vector3.UP)
		var k := clampf(b.speed / 4.0, 0.0, 1.5)
		b.owed += delta * 24.0 * k * GameSettings.particle_density()
		while b.owed >= 1.0:
			b.owed -= 1.0
			var roll := _rng.randf()
			var s := 1.0 if _rng.randf() < 0.5 else -1.0
			if roll < 0.5:
				# The bow wave: peels off out and back, a V.
				var at := b.bow - b.dir * _rng.randf_range(0.0, 1.0) + side * s * WIDTH * 0.45
				bit("puff", at + Vector3.UP * 0.05, side * s * _rng.randf_range(1.0, 1.8) - b.dir * 0.4 * b.speed * 0.25,
					_rng.randf_range(0.9, 1.3), _rng.randf_range(0.35, 0.5), FOAM, 0.0, 0.6, 0.0, 2.2)
			elif roll < 0.8:
				# The stern's churn.
				var at := b.bow - b.dir * LENGTH + side * _rng.randf_range(-0.6, 0.6)
				bit("puff", at + Vector3.UP * 0.05, -b.dir * _rng.randf_range(0.2, 0.6) + side * _rng.randf_range(-0.3, 0.3),
					_rng.randf_range(1.0, 1.5), _rng.randf_range(0.45, 0.6), FOAM_DIM, 0.0, 0.5, 0.0, 2.4)
			else:
				# Spray off the bow.
				bit("dot", b.bow + Vector3.UP * 0.2 + side * s * 0.4, b.dir * b.speed * 0.4 + side * s * 1.2
					+ Vector3.UP * _rng.randf_range(1.5, 2.5), 0.45, 0.12, DROP, 9.0)
		# Paddle strokes: a splash each side, twice a second.
		b.stroke += delta * 2.0
		if b.stroke >= 1.0:
			b.stroke -= 1.0
			for j in 2:
				var s := -1.0 if j == 0 else 1.0
				var at := b.bow - b.dir * LENGTH * 0.5 + side * s * (WIDTH * 0.5 + 0.35)
				spray("dot", 2, at + Vector3.UP * 0.1, Vector3.UP + side * s * 0.5, 0.6, 1.2, 2.2, 0.4, 0.12, DROPS, 9.0)
	if gone >= 0:
		_boats.erase(gone)
