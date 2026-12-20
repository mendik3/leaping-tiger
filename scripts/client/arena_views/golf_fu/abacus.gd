extends GolfFuGimmickView
## The giant abacus's look (GolfFuAbacus): GolfFuProps.giant_abacus on each
## rod (its X along the rod, + to the path's right), every bead where the
## simulation has it, its paper lanterns lit while a ball fits through the
## rod (GolfFuProps.abacus_light_gaps), AbacusFx's shoves and clacks, and the
## wooden clack sounds.

var _props: Array[Node3D] = []
var _fx: AbacusFx
## Before the first snapshot: the beads where the data puts them.
var _fresh := GolfFuAbacus.new()


func build() -> void:
	var list := GolfFuAbacus.rods(spec)
	var middle := Vector3.ZERO
	for rod: Dictionary in list:
		var c: Vector2 = rod["centre"]
		var axis: Vector2 = rod["axis"]
		var xs: Array[float] = []
		for k in int(rod["count"]):
			xs.append(float((GolfFuAbacus.beads(spec)[int(rod["first"]) + k] as Dictionary)["x0"]))
		var prop := GolfFuProps.giant_abacus(float(rod["half"]), xs, float(rod["r"]))
		add_child(prop)
		var x := Vector3(axis.x, 0.0, axis.y)
		prop.basis = Basis(x, Vector3.UP, x.cross(Vector3.UP))
		prop.position = Vector3(c.x, height(c), c.y)
		_props.append(prop)
		middle += prop.position / float(list.size())
	if not list.is_empty():
		_fx = AbacusFx.new()
		add_child(_fx)
		_fx.setup(middle, 24.0)


## The prop of rod i (tests check its beads against the simulation).
func prop(i: int) -> Node3D:
	return _props[i]


func update(family: GolfFuGimmick, _course: GolfFu, _fight_time: float, _delta: float) -> void:
	var own := family as GolfFuAbacus
	if own == null:
		own = _fresh
	var list := GolfFuAbacus.rods(spec)
	for i in mini(list.size(), _props.size()):
		var rod: Dictionary = list[i]
		for k in int(rod["count"]):
			(_props[i].get_node("bead_%d" % k) as Node3D).position.x = own.x_of(spec, int(rod["first"]) + k)
		GolfFuProps.abacus_light_gaps(_props[i])


func on_event(ev: Dictionary) -> void:
	var kind := String(ev["t"])
	if _fx == null or not kind.begins_with("golf_fu_abacus_"):
		return
	var at := Vector2(float(ev["x"]), float(ev["z"]))
	var spot := Vector3(at.x, height(at) + 0.7, at.y)
	var along := Vector3(float(ev["ax"]), 0.0, float(ev["az"]))
	if kind == "golf_fu_abacus_shove":
		_fx.shove(spot, along, float(ev["power"]))
		hole_view.call("_play", "golf_fu_abacus_clack_%d" % (randi() % 3 + 1), -2.0, randf_range(0.85, 0.95))
	elif kind == "golf_fu_abacus_clack":
		_fx.clack(spot, along)
		hole_view.call("_play", "golf_fu_abacus_clack_%d" % (randi() % 3 + 1), -6.0, randf_range(1.0, 1.15))
