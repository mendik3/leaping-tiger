extends GolfFuGimmickView
## The See-saw bridge's look (GolfFuSeeSaws): GolfFuProps.seesaw_bridge() over
## each see-saw's void span, its deck turned by SeeSawFx to the sim's tilt
## (a is its -Z end), with the creak while it moves and a thump as an end
## touches down. A rocking see-saw (GolfFuSway) rolls its deck up to
## SWAY_LOOK_DEG toward the side it pushes.

const SWAY_LOOK_DEG := 7.0

var _fx: Array[SeeSawFx] = []
## Per see-saw: [its prop, its length] until its effect is attached (the
## effect reads global transforms: only once the view is in the tree).
var _pending: Array = []
var _last: Array[float] = []
## Per see-saw: [its prop, its sway].
var _rock: Array = []
var _creak_cool := 0.0
var _creak_next := 1


func build() -> void:
	for piece: Dictionary in GolfFuSeeSaws.pieces_of(spec):
		var t0 := float(piece["t0"])
		var t1 := float(piece["t1"])
		var a2 := (piece["a"] as Vector2).lerp(piece["b"], t0)
		var b2 := (piece["a"] as Vector2).lerp(piece["b"], t1)
		var a3 := Vector3(a2.x, float(piece["h0"]), a2.y)
		var b3 := Vector3(b2.x, float(piece["h1"]), b2.y)
		var length := a3.distance_to(b3)
		var deck := GolfFuProps.seesaw_bridge(length, float(piece["half"]) * 2.0, Rules.GOLF_FU_SEESAW_LIFT)
		var pivot := (a3 + b3) * 0.5
		deck.position = pivot
		deck.basis = Basis.looking_at(a3 - pivot, Vector3.UP)
		add_child(deck)
		var fx := SeeSawFx.new()
		add_child(fx)
		_pending.append([deck, length])
		_rock.append([deck, piece.get("sway", Vector4.ZERO)])
		_fx.append(fx)
		_last.append(0.0)


func update(family: GolfFuGimmick, _course: GolfFu, fight_time: float, delta: float) -> void:
	var saws := family as GolfFuSeeSaws
	if not _pending.is_empty():
		if not is_inside_tree():
			return
		for i in _pending.size():
			_fx[i].attach(_pending[i][0], float(_pending[i][1]), Rules.GOLF_FU_SEESAW_LIFT)
		_pending.clear()
	_creak_cool -= delta
	for i in _fx.size():
		var tilt := saws.tilt_of(i) if saws != null else 0.0
		_fx[i].tilt(tilt)
		if absf(tilt - _last[i]) > 0.25 * delta and _creak_cool <= 0.0:
			hole_view.call("_play", "golf_fu_seesaw_creak_%d" % _creak_next, -14.0, randf_range(0.9, 1.1))
			_creak_next = 3 - _creak_next
			_creak_cool = 0.7
		_last[i] = tilt
		var sway: Vector4 = _rock[i][1]
		var deck := (_rock[i][0] as Node3D).get_node_or_null("deck") as Node3D
		if sway.x > 0.0 and deck != null:
			# (The prop looks back toward a: its +X is the deck's left.)
			deck.rotation.z = GolfFuSway.lean(sway, fight_time) * deg_to_rad(SWAY_LOOK_DEG)


func on_event(ev: Dictionary) -> void:
	if String(ev["t"]) == "golf_fu_see_saws_thump":
		hole_view.call("_play", "golf_fu_seesaw_thump", -6.0)
