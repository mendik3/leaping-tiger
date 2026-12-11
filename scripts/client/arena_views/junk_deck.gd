extends ArenaView
## The Drifting Junk (junk_deck), Master Eight-Iron's arena.
##
## STUB, built on the boss-octopus branch so the fight can be seen before the
## arena-builder's real look (branch arena-junk_deck) replaces this file: the
## plain dojo floor tinted as planks, the mast and a furled sail in the middle,
## and the deck's tilt (JunkDeck.tilt) shown as a red wash on the low side
## and the mast leaning with it.

var _mast: Node3D
var _low: MeshInstance3D
var _low_mat: StandardMaterial3D
var _shown := Vector2.ZERO


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	super.build(top, edge)
	top.albedo_color = Color("9c7448")
	edge.albedo_color = Color("4a2c18")
	_mast = Node3D.new()
	add_child(_mast)
	var wood := ModelKit.mat(Color("6e4526"))
	ModelKit.part(_mast, ModelKit.cyl(0.35, Rules.JUNK_MAST_RADIUS * 0.6, 9.0), wood, Vector3(0, 4.5, 0))
	ModelKit.part(_mast, ModelKit.cyl(Rules.JUNK_MAST_RADIUS, Rules.JUNK_MAST_RADIUS, 0.4), wood, Vector3(0, 0.2, 0))
	ModelKit.part(_mast, ModelKit.box(Vector3(5.0, 0.6, 0.6)), ModelKit.mat(Color("b5523a")), Vector3(0, 6.5, 0))
	_low = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 48
	_low.mesh = disc
	_low_mat = StandardMaterial3D.new()
	_low_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_low_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_low_mat.albedo_color = Color(0.9, 0.15, 0.1, 0.0)
	_low.material_override = _low_mat
	_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_low)


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	super.update_view(hazard, fight_time, arena_radius, delta)
	var deck := hazard as JunkDeck
	var tilt := deck.tilt if deck != null else Vector2.ZERO
	_shown = _shown.lerp(tilt, 1.0 - exp(-8.0 * delta))
	var amount := _shown.length()
	var lean := deg_to_rad(Rules.JUNK_VIEW_TILT_DEG) * amount
	var dir := _shown.normalized() if amount > 0.001 else Vector2(0, 1)
	_mast.rotation = Vector3(dir.y * lean, 0, -dir.x * lean)
	# The low half of the deck washes red as it tips.
	var r := arena_radius * 0.5
	_low.scale = Vector3(r, 1.0, r)
	_low.position = Vector3(dir.x * r, 0.03, dir.y * r)
	_low_mat.albedo_color.a = clampf(amount, 0.0, 1.0) * 0.35
