extends GolfFuGimmickView
## The stairs' look (GolfFuStairs): on a "steps" zone, stone step nosings
## across it every STEP_RISE m of climb (dark risers, pale treads' edges) so
## it reads as a stair; on a "chute" zone a smooth pale stone ramp with a
## worn groove down its middle. A ball stopped at a step edge clacks.

const STEP_RISE := 0.22  ## m of height between drawn steps
const NOSE := Vector3(0.0, 0.09, 0.28)  ## a nosing's height and depth (its length is the zone's width)

var _clack := 0.0


func build() -> void:
	var riser := ModelKit.mat(Color("5d544c"))
	var nose := ModelKit.mat(Color("c9bfae"))
	var chute := ModelKit.mat(Color("d8d0c0"))
	var groove := ModelKit.mat(Color("b7ab96"))
	for z: Array in spec.get("stair_zones", []):
		var zone: Vector4 = z[0]
		var a0 := maxf(zone.z, -GolfFuPath.width_at(spec, zone.x))
		var a1 := minf(zone.w, GolfFuPath.width_at(spec, zone.x))
		if String(z[1]) == "chute":
			_chute(zone, a0, a1, chute, groove)
			continue
		var s := zone.x
		var last := GolfFuPath.path_height(spec, s).x
		while s <= zone.y:
			var h := GolfFuPath.path_height(spec, s).x
			if absf(h - last) >= STEP_RISE:
				last = h
				_nosing(s, a0, a1, riser, nose)
			s += 0.1


## One step edge across the stair at path distance s, from across a0 to a1.
func _nosing(s: float, a0: float, a1: float, riser: Material, nose: Material) -> void:
	var c := GolfFuPath.path_point(spec, s, (a0 + a1) * 0.5)
	var way: Vector2 = GolfFuPath.path_at(spec, s)[1]
	var turn := Vector3(0, -way.angle() + PI * 0.5, 0)  # the box's z along the path
	var at := Vector3(c.x, height(c), c.y)
	var length := a1 - a0
	ModelKit.part(self, ModelKit.box(Vector3(length, NOSE.y, NOSE.z)), nose, at + Vector3.UP * NOSE.y * 0.5, turn)
	ModelKit.part(self, ModelKit.box(Vector3(length, 0.02, NOSE.z * 0.6)), riser,
		at + Vector3.UP * 0.005 - Vector3(way.x, 0, way.y) * NOSE.z * 0.6, turn)


## The chute: thin stone slabs following the floor, a groove down the middle.
func _chute(zone: Vector4, a0: float, a1: float, stone: Material, groove: Material) -> void:
	var s := zone.x
	while s < zone.y:
		var mid := minf(s + 0.5, zone.y)
		var c := GolfFuPath.path_point(spec, (s + mid) * 0.5, (a0 + a1) * 0.5)
		var way: Vector2 = GolfFuPath.path_at(spec, (s + mid) * 0.5)[1]
		var rise := GolfFuPath.path_height(spec, mid).x - GolfFuPath.path_height(spec, s).x
		var tilt := atan2(rise, mid - s)
		var p := ModelKit.pivot(self, Vector3(c.x, height(c) + 0.03, c.y), Vector3(0, -way.angle() + PI * 0.5, 0))
		ModelKit.part(p, ModelKit.box(Vector3(a1 - a0, 0.04, mid - s + 0.02)), stone, Vector3.ZERO, Vector3(-tilt, 0, 0))
		ModelKit.part(p, ModelKit.box(Vector3(0.35, 0.05, mid - s + 0.02)), groove, Vector3.UP * 0.005, Vector3(-tilt, 0, 0))
		s = mid


func update(_family: GolfFuGimmick, _course: GolfFu, _fight_time: float, delta: float) -> void:
	_clack = maxf(0.0, _clack - delta)


func on_event(ev: Dictionary) -> void:
	if String(ev.get("t", "")) == "golf_fu_stairs_stop" and _clack <= 0.0:
		hole_view.call("_play", "impact_thud", -8.0, 1.2)
		_clack = 0.25
