extends GolfFuGimmickView
## Carry zones' look (GolfFuCarry): paw prints up the middle, dashes along
## both edges, end bands with the carry glyph and banner posts at the foot,
## laid along the path itself (so they follow its bends and steps, as the
## sim's zone does: path coordinates s from..to, across from..to) and lifted
## onto the water wherever the river (GolfFuTide) runs over the zone; the
## carried ball's glow by CarryZoneFx, and the pick-up and set-down sounds.

const TideView := preload("res://scripts/client/arena_views/golf_fu/tide.gd")
const PAINT := Color("f2e2b8")
const AMBER := Color("e0892c")
const LIFT := 0.012  ## m over the floor (or the water)
const PAW_GAP := 1.1  ## m between paw prints along the path
const DASH_GAP := 1.5  ## m between edge dashes

var _fx: CarryZoneFx
var _paint: Material
var _amber: Material


func build() -> void:
	_paint = ModelKit.mat(PAINT)
	_amber = ModelKit.mat(AMBER)
	var middle_all := Vector3.ZERO
	var size := 0.0
	for zone: Array in spec.get("carry", []):
		var s0 := float(zone[0])
		var s1 := float(zone[1])
		var c0 := minf(float(zone[2]), float(zone[3]))
		var c1 := maxf(float(zone[2]), float(zone[3]))
		var marks := Node3D.new()
		marks.name = "CarryZone"
		add_child(marks)
		_lay(marks, s0, s1, c0, c1)
		var mid := GolfFuPath.path_point(spec, (s0 + s1) * 0.5, (c0 + c1) * 0.5)
		middle_all = Vector3(mid.x, height(mid), mid.y)
		size = maxf(size, (s1 - s0) * 0.5 + 4.0)
	_fx = CarryZoneFx.new()
	add_child(_fx)
	_fx.setup(middle_all, size)


## The zone's markings on the path from s0 to s1, across c0..c1.
func _lay(root: Node3D, s0: float, s1: float, c0: float, c1: float) -> void:
	var cm := (c0 + c1) * 0.5
	# Paw prints, left and right in turn, up the middle.
	var s := s0 + 0.9
	var k := 0
	while s < s1 - 0.6:
		GolfFuProps._paw(_mark(root, s, cm + (0.42 if k % 2 == 0 else -0.42)), _paint, Vector3.ZERO)
		s += PAW_GAP
		k += 1
	# Dashes along both edges.
	var n := maxi(1, int((s1 - s0) / DASH_GAP))
	var step := (s1 - s0) / n
	for i in n:
		for c: float in [c0 + 0.15, c1 - 0.15]:
			ModelKit.part(_mark(root, s0 + (i + 0.5) * step, c), ModelKit.box(Vector3(0.18, 0.02, step * 0.6)), _amber,
				Vector3.ZERO)
	# End bands with the glyph (pointing up the zone).
	for end: Array in [[s0 + 0.15, s0 + 0.55], [s1 - 0.15, s1 - 0.55]]:
		ModelKit.part(_mark(root, float(end[0]), cm), ModelKit.box(Vector3(c1 - c0 - 0.2, 0.02, 0.16)), _amber,
			Vector3.ZERO)
		GolfFuProps._carry_glyph(_mark(root, float(end[1]), cm), _paint, _amber, Vector3.UP * 0.004, 0.55)
	# Banner posts at the foot, just outside each edge.
	for c: float in [c0 - 0.45, c1 + 0.45]:
		var post := _mark(root, s0 + 0.3, c, false)
		var side := signf(c - cm)
		ModelKit.part(post, ModelKit.box(Vector3(0.4, 0.2, 0.4)), _amber, Vector3.UP * 0.1)
		ModelKit.part(post, ModelKit.cyl(0.06, 0.07, 2.4), trim, Vector3.UP * 1.2)
		ModelKit.part(post, ModelKit.cyl(0.04, 0.04, 0.9), trim, Vector3(-side * 0.4, 2.3, 0), Vector3(0, 0, PI / 2.0))
		ModelKit.part(post, ModelKit.box(Vector3(0.72, 1.15, 0.03)), _amber, Vector3(-side * 0.42, 1.7, 0))
		GolfFuProps._carry_glyph(post, _paint, trim, Vector3(-side * 0.42, 1.75, 0.025), 0.26, Vector3.BACK)


## A holder for one mark at path coordinates (s, c): on the floor, or on the
## water where the river runs (on_water), facing up the path (-Z toward a
## larger s).
func _mark(root: Node3D, s: float, c: float, on_water := true) -> Node3D:
	var at := GolfFuPath.path_point(spec, s, c)
	var ahead := GolfFuPath.path_point(spec, s + 0.5, c) - GolfFuPath.path_point(spec, s - 0.5, c)
	var y := height(at) + LIFT
	if on_water and GolfFuTide.in_zone(spec, at):
		y += TideView.DEPTH + 0.02  # TideFx's surface, always full
	var holder := Node3D.new()
	holder.position = Vector3(at.x, y, at.y)
	if ahead.length() > 0.001:
		holder.basis = Basis.looking_at(Vector3(ahead.x, 0.0, ahead.y), Vector3.UP)
	root.add_child(holder)
	return holder


func update(family: GolfFuGimmick, course: GolfFu, _fight_time: float, _delta: float) -> void:
	var carry := family as GolfFuCarry
	if carry == null or course == null:
		return
	for id: int in carry.carriers:
		var shot := course.ball_for(id)
		if shot != null:
			var at := Vector2(shot.pos.x, shot.pos.z)
			_fx.carry(int(course.slots.get(id, 0)), Vector3(at.x, height(at) + shot.pos.y + Rules.GONG_BALL_RADIUS, at.y))


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"golf_fu_carry_pickup":
			hole_view.call("_play", "golf_fu_carry_pickup", -6.0)
		"golf_fu_carry_drop":
			var at := Vector2(float(ev["x"]), float(ev["z"]))
			_fx.set_down(Vector3(at.x, height(at), at.y))
			hole_view.call("_play", "golf_fu_carry_drop", -6.0, 1.15 if bool(ev.get("knocked", false)) else 1.0)
