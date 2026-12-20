extends GolfFuGimmickView
## Koi ponds' look (GolfFuPonds): a GolfFuProps.koi_pond on each, its water
## painted and rippling by KoiPondFx; a splash as a ball is Dunked in one
## (golf_fu_dunk, not into the void) or a fighter falls in (golf_fu_ponds_fall).

var _fx: Array[KoiPondFx] = []
var _waters: Array = []


func build() -> void:
	_waters = spec.get("pond_waters", [])
	for i in _waters.size():
		var w: Vector3 = _waters[i]
		var at := Vector2(w.x, w.y)
		var pond := GolfFuProps.koi_pond(w.z, w.z, 7 + i)
		pond.position = Vector3(at.x, height(at), at.y)
		add_child(pond)
		var fx := KoiPondFx.new()
		add_child(fx)
		fx.attach(pond, w.z, w.z)
		_fx.append(fx)


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	var big := kind == "golf_fu_ponds_fall"
	if not big and not (kind == "golf_fu_dunk" and not bool(ev.get("void", false))):
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var k := GolfFuPonds.pond_at(spec, at)
	if k < 0:
		return
	_fx[k].splash(Vector3(at.x, height(at), at.y), big)
	if big:
		hole_view.call("_play", "golf_fu_pond_ringout", -3.0, 1.0)
