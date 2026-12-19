class_name MookJongFx
extends GolfFuFx
## The spinning wooden training dummy (mook jong) (client only, look only):
## dry-brush motion smears behind its arms as they sweep, wood chips and sparks
## when an arm strikes a ball or a fighter, and a gold "reversal" flash with
## swirl arrows when a Parry turns its spin round.
##
##   var fx := MookJongFx.new(); view.add_child(fx)
##   fx.setup(post_foot, 1.5, [0.75, 1.05, 1.35])   # arm reach and heights (m)
##   fx.spin(angle, speed)       # every frame: the post's rotation.y and rad/s
##   fx.hit(at, dir)             # an arm strikes at `at`, knocking along dir
##   fx.reversal(at, new_sign)   # a Parry turned it: new spin sign +1 / -1
##
## Arm k points along +X turned by angle + k * TAU / arm count about +Y (as a
## node's rotation.y). The smears are one ImmediateMesh (one draw call).
## Budget: a hit at most 24 bits (chips 10, sparks 8, dust 6), 1 ring, 1 glow;
## a reversal at most 16 sparkles, 2 rings, 1 glow.

const SMEAR_SEGS := 12
const SMEAR_MAX := 1.5  ## rad of arc a smear trails at full speed
const SMEAR_PER_SPEED := 0.12  ## rad of trail per rad/s of spin
const WOOD: Array[Color] = [Color("8a5a32"), Color("b98a55"), Color("e2c48e")]
const SPARK: Array[Color] = [Color("fff3c4"), Color("ffd27a"), Color("ffffff")]
const SMEAR := Color("fff0d0")
const REVERSAL_TIME := 0.55

var centre := Vector3.ZERO
var reach := 1.5
var heights: Array[float] = [0.75, 1.05, 1.35]
var _angle := 0.0
var _speed := 0.0
var _smear: ImmediateMesh
var _rev_t := -1.0  ## s into a reversal, or -1
var _rev_sign := 1.0


func setup(post_foot: Vector3, arm_reach := 1.5, arm_heights: Array[float] = [0.75, 1.05, 1.35]) -> void:
	centre = post_foot
	reach = arm_reach
	heights = arm_heights
	_smear = ribbon(self, Color.WHITE, 0.85)


## The post's turn (rad, as rotation.y) and spin speed (rad/s, signed) now.
func spin(angle: float, speed: float) -> void:
	_angle = angle
	_speed = speed


## An arm strikes something at `at`, knocking it along dir: splinters and wood
## chips fly, sparks streak, a small burst ring stands across the blow.
func hit(at: Vector3, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized() if Vector3(dir.x, 0.0, dir.z).length_squared() > 0.001 \
		else Vector3.FORWARD
	var fling := (d + Vector3.UP * 0.6).normalized()
	spray("chip", 10, at, fling, 1.1, 3.0, 6.5, 0.7, 0.16, WOOD, 13.0, 0.8)
	spray("dot", 8, at, d, 1.3, 6.0, 10.0, 0.22, 0.07, SPARK, 6.0, 2.0, 0.09)
	spray("puff", 6, at, -d + Vector3.UP * 0.3, 1.4, 0.6, 1.8, 0.45, 0.35, [Color(WOOD[2], 0.7)], -0.6, 3.0, 0.0, 1.8)
	ring(at, Color(CREAM, 0.95), 0.2, 0.95, 0.24, 0.3, facing(d))
	glow(at, Color(SPARK[1], 0.85), 0.4, 1.4, 0.16)


## A Parry turned the dummy round: a gold flash and ensō round the post, gold
## sparkles, and two swirl arrows sweeping the new way (new_sign +1 or -1, as
## the spin's sign); the smears flash gold for a moment.
func reversal(at: Vector3, new_sign := 1.0) -> void:
	_rev_t = 0.0
	_rev_sign = signf(new_sign) if new_sign != 0.0 else 1.0
	var mid := Vector3(centre.x, at.y, centre.z) if _smear != null else at
	ring(mid, Color(GOLD, 1.0), 0.5, reach * 1.9, 0.5, 0.25)
	ring(mid + Vector3.UP * 0.25, Color(CREAM, 0.9), 0.3, reach * 1.3, 0.38, 0.45, Basis(), 0.06)
	glow(at, Color(GOLD, 0.9), 0.8, 3.0, 0.3)
	spray("dot", 16, at, Vector3.UP, 1.6, 2.0, 5.0, 0.6, 0.08, [GOLD, CREAM, Color.WHITE], 4.0, 1.6)


func _reset() -> void:
	_rev_t = -1.0


func _tick(delta: float) -> void:
	if _rev_t >= 0.0:
		_rev_t += delta
		if _rev_t > REVERSAL_TIME:
			_rev_t = -1.0
	if _smear == null:
		return
	_smear.clear_surfaces()
	var sweep := clampf(absf(_speed) * SMEAR_PER_SPEED, 0.0, SMEAR_MAX)
	var strength := clampf((absf(_speed) - 1.0) / 7.0, 0.0, 1.0)
	var gold := 0.0 if _rev_t < 0.0 else 1.0 - _rev_t / REVERSAL_TIME
	var drew := false
	if strength > 0.01 and sweep > 0.05:
		var col := SMEAR.lerp(GOLD, gold)
		var back := -signf(_speed)
		var n := heights.size()
		_smear.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		drew = true
		for k in n:
			var a0 := _angle + TAU * k / n
			# A broad soft sweep, and a sharper ink line at the arm's tip.
			_arc(a0, back * sweep, heights[k], reach * 0.35, reach * 1.04, Color(col, 0.55 * strength))
			_arc(a0, back * sweep * 0.8, heights[k] + 0.01, reach * 0.9, reach * 1.08,
				Color(INK, 0.45 * strength).lerp(Color(GOLD, 0.9), gold))
	if _rev_t >= 0.0:
		# Two gold swirl arrows round the post, sweeping the new way.
		if not drew:
			_smear.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			drew = true
		var u := _rev_t / REVERSAL_TIME
		var y := heights[heights.size() / 2] + 0.1
		for k in 2:
			var head := _angle + PI * k + _rev_sign * (0.5 + u * 2.6)
			var span := -_rev_sign * 1.6 * (1.0 - u * 0.3)
			var r0 := reach * 1.15
			_arc(head, span, y, r0, r0 + 0.22, Color(GOLD, 1.0 - u * u))
			_arrow_head(head, y, r0 + 0.11, Color(GOLD, 1.0 - u * u))
	if drew:
		_smear.surface_end()


## One smear band: from angle a (UV.x 0, at the arm) round by `span` rad (UV.x
## 1, the dry tail), between radii r0 and r1 at height y.
func _arc(a: float, span: float, y: float, r0: float, r1: float, col: Color) -> void:
	for i in SMEAR_SEGS:
		var u0 := float(i) / SMEAR_SEGS
		var u1 := float(i + 1) / SMEAR_SEGS
		var d0 := Vector3.RIGHT.rotated(Vector3.UP, a + span * u0)
		var d1 := Vector3.RIGHT.rotated(Vector3.UP, a + span * u1)
		var c0 := Color(col, col.a * (1.0 - u0 * 0.7))
		var c1 := Color(col, col.a * (1.0 - u1 * 0.7))
		var base := centre + Vector3.UP * y
		var quad := [[base + d0 * r0, Vector2(u0, 0), c0], [base + d0 * r1, Vector2(u0, 1), c0],
			[base + d1 * r1, Vector2(u1, 1), c1], [base + d1 * r0, Vector2(u1, 0), c1]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var v: Array = quad[k]
			_smear.surface_set_color(v[2])
			_smear.surface_set_uv(v[1])
			_smear.surface_add_vertex(v[0])


func _arrow_head(a: float, y: float, r: float, col: Color) -> void:
	var d := Vector3.RIGHT.rotated(Vector3.UP, a)
	var t := Vector3.UP.cross(d) * _rev_sign  # along the sweep
	var base := centre + Vector3.UP * y + d * r
	for v: Vector3 in [base + d * 0.3, base - d * 0.3, base + t * 0.42]:
		_smear.surface_set_color(col)
		_smear.surface_set_uv(Vector2(0.1, 0.5))
		_smear.surface_add_vertex(v)
