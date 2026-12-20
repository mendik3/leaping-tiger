extends GolfFuGimmickView
## The taiko drums' look (GolfFuTaikoDrums): GolfFuProps.taiko_drum set in the
## fairway, its gold chevrons (-Z) turned along the throw line, TaikoDrumFx on
## every pop, bounce and BOOM. A beat drum has a drummer's sticks on a post
## beside it that rise over the last GOLF_FU_DRUM_TELEGRAPH s before each BOOM
## (the clock alone says when) and come down on it.

var _props: Array[Node3D] = []
var _fx: Array[TaikoDrumFx] = []
## Beat drums' sticks (index by drum; null for a plain drum).
var _sticks: Array[Node3D] = []


func build() -> void:
	for d: Dictionary in GolfFuTaikoDrums.drums(spec):
		var at: Vector2 = d["at"]
		var r := float(d["radius"])
		var prop := GolfFuProps.taiko_drum(r)
		prop.position = Vector3(at.x, height(at), at.y)
		var line: Vector2 = d["line"]
		prop.rotation.y = atan2(-line.x, -line.y)  # -Z along the throw line
		add_child(prop)
		_props.append(prop)
		var fx := TaikoDrumFx.new()
		add_child(fx)
		fx.attach(prop, r)
		_fx.append(fx)
		_sticks.append(_drummer(prop, r) if bool(d["beat"]) or float(d.get("taut", 0.0)) > 0.0 else null)


## A drummer's post beside the drum (on its +X side), with two sticks on a
## hinge over the skin: rotation.x 0 is down on the skin, raised to lift.
func _drummer(prop: Node3D, r: float) -> Node3D:
	var wood := ModelKit.mat(GolfFuProps.WOOD_DARK)
	var red := ModelKit.mat(GolfFuProps.LACQUER)
	ModelKit.part(prop, ModelKit.cyl(0.14, 0.16, 2.0), red, Vector3(r + 0.5, 1.0, 0))
	ModelKit.part(prop, ModelKit.box(Vector3(0.5, 0.1, 0.5)), wood, Vector3(r + 0.5, 2.0, 0))
	var hinge := ModelKit.pivot(prop, Vector3(r + 0.5, 1.6, 0))
	hinge.name = "sticks"
	for z: float in [-0.25, 0.25]:
		ModelKit.limb(hinge, wood, Vector3(0, 0, z), Vector3(-r - 0.3, -1.3, z), 0.05)
		ModelKit.part(hinge, ModelKit.sphere(0.12), red, Vector3(-r - 0.3, -1.3, z))
	return hinge


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, _delta: float) -> void:
	for i in _sticks.size():
		var sticks := _sticks[i]
		if sticks == null:
			continue
		var left := GolfFuTaikoDrums.to_beat(fight_time)
		var up := 0.0
		if left <= Rules.GOLF_FU_DRUM_TELEGRAPH:
			up = smoothstep(Rules.GOLF_FU_DRUM_TELEGRAPH, Rules.GOLF_FU_DRUM_TELEGRAPH * 0.3, left)
		sticks.rotation.z = -1.1 * up  # raised away over the post


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if not kind.begins_with("golf_fu_taiko_drums_"):
		return
	var i := int(ev["i"])
	if i < 0 or i >= _fx.size():
		return
	var top := _props[i].position + Vector3.UP * GolfFuProps.TAIKO_RAISE
	var spot := top
	if ev.has("x"):
		var at := Vector2(float(ev["x"]), float(ev["z"]))
		spot = Vector3(at.x, top.y, at.y)
	match kind:
		"golf_fu_taiko_drums_pop":
			_fx[i].bounce(spot, clampf(float(ev["speed"]) / 12.0, 0.4, 1.3))
			hole_view.call("_play", "golf_fu_taiko_%d" % (randi() % 3 + 1), -3.0, randf_range(1.05, 1.15))
		"golf_fu_taiko_drums_bounce":
			_fx[i].bounce(spot, 0.6)
			hole_view.call("_play", "golf_fu_taiko_%d" % (randi() % 3 + 1), -6.0, 1.2)
		"golf_fu_taiko_drums_boom":
			_fx[i].bounce(top, 1.3)
			hole_view.call("_play", "golf_fu_taiko_1", 0.0, 0.85)
		"golf_fu_taiko_drums_throw":
			_fx[i].bounce(spot, 1.0)
