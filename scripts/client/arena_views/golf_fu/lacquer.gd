extends GolfFuGimmickView
## Lacquer's look (GolfFuLacquer): GolfFuProps.lacquer_floor along each zone,
## LacquerFx's sliding sheen over it, a skid streak and a glide as a ball
## runs onto it fast.

var _fx: LacquerFx
## Ball target id -> whether it was on the lacquer last frame.
var _on: Dictionary = {}


func build() -> void:
	_fx = LacquerFx.new()
	add_child(_fx)
	for z: Vector4 in spec.get("lacquer_zones", []):
		var e := GolfFuZones.edges(spec, z, 1.0)
		var left: PackedVector2Array = e[0]
		var right: PackedVector2Array = e[1]
		var mid: Array[Vector3] = []
		var l3 := PackedVector3Array()
		var r3 := PackedVector3Array()
		var width := 0.0
		for k in left.size():
			var c := (left[k] + right[k]) * 0.5
			mid.append(Vector3(c.x, height(c) + 0.01, c.y))
			width = maxf(width, left[k].distance_to(right[k]))
			l3.append(Vector3(left[k].x, height(left[k]), left[k].y))
			r3.append(Vector3(right[k].x, height(right[k]), right[k].y))
		add_child(GolfFuProps.lacquer_floor(mid, width))
		_fx.build(l3, r3)


func update(_family: GolfFuGimmick, course: GolfFu, _fight_time: float, _delta: float) -> void:
	if course == null:
		return
	for id: int in course.balls:
		var shot := course.ball_for(id)
		var at := Vector2(shot.pos.x, shot.pos.z)
		var on := GolfFuLacquer.on(course, at)
		if on and not bool(_on.get(shot.id, false)):
			_fx.skid(Vector3(at.x, height(at), at.y), shot.vel)
			hole_view.call("_play", "golf_fu_lacquer_glide", -10.0, 1.0)
		_on[shot.id] = on
