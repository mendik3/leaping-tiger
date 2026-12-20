extends GolfFuGimmickView
## Sticky rice's look (GolfFuRice): a GolfFuProps.rice_patch on each zone,
## laid along the path, and StickyRiceFx's squish with a squelch as a ball
## sinks in (golf_fu_rice_squelch).

var _fx: StickyRiceFx


func build() -> void:
	_fx = StickyRiceFx.new()
	add_child(_fx)
	var zones: Array = spec.get("rice_zones", [])
	for i in zones.size():
		var z: Vector4 = zones[i]
		var s := (z.x + z.y) * 0.5
		var w := GolfFuPath.width_at(spec, s)
		var across := minf(z.w, w) - maxf(z.z, -w)
		var at := GolfFuZones.middle(spec, z)
		var d: Vector2 = GolfFuPath.path_at(spec, s)[1]
		var patch := GolfFuProps.rice_patch(Vector2(across, z.y - z.x), 4 + i, across > 2.5)
		patch.position = Vector3(at.x, height(at), at.y)
		patch.rotation.y = atan2(d.x, d.y)
		add_child(patch)
	if not zones.is_empty():
		var first := GolfFuZones.middle(spec, zones[0])
		_fx.setup(Vector3(first.x, height(first), first.y), 200.0)


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) != "golf_fu_rice_squelch":
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var power := clampf(float(ev.get("speed", 6.0)) / 10.0, 0.2, 1.0)
	_fx.squish(Vector3(at.x, height(at), at.y), power)
	hole_view.call("_play", "golf_fu_rice_squelch", lerpf(-12.0, -4.0, power), 1.0)
