extends GolfFuGimmickView
## The River Festival's river look (GolfFuTide): TideFx's water, always full,
## GolfFuProps.dragon_boat()s docking, gliding and tipping where the sim says
## with DragonBoatFx's wakes, floating lanterns drifting back, a gauge post
## and markers along the banks. Each boat flies a pennant on a pole: it
## hangs still while the boat waits, and flashes red in the last
## GOLF_FU_BOAT_HORN s before it leaves, with "ALL ABOARD!" over it and the
## departure horn sounding from the boats (on screen only); paddles and landing sounds.

const DEPTH := 0.35  ## m the full flood stands (look only)

var _water: TideFx
var _wakes: DragonBoatFx
var _boats: Array[Node3D] = []
var _lanterns: Array[Node3D] = []
var _paddle := 0.0
var _pennants: Array[MeshInstance3D] = []
var _calls: Array[Label3D] = []
var _pennant_mat: StandardMaterial3D


func build() -> void:
	var tide: Dictionary = spec.get("tide", {})
	if tide.is_empty():
		return
	var across: Array = tide["across"]
	var c0 := minf(float(across[0]), float(across[1]))
	var c1 := maxf(float(across[0]), float(across[1]))
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var bank: Array[Vector3] = []
	var s := float(tide["from"])
	while s <= float(tide["to"]) + 0.01:
		var l := GolfFuPath.path_point(spec, s, c0)
		var r := GolfFuPath.path_point(spec, s, c1)
		left.append(Vector3(l.x, height(l), l.y))
		right.append(Vector3(r.x, height(r), r.y))
		bank.append(Vector3(l.x, height(l), l.y))
		s += 2.0
	_water = TideFx.new()
	add_child(_water)
	_water.build(left, right, DEPTH)
	add_child(GolfFuProps.shallows_markers(bank))
	var post_at := GolfFuPath.path_point(spec, float(tide["from"]) + 2.0, c1 - 0.5)
	var post := GolfFuProps.tide_post()
	post.position = Vector3(post_at.x, height(post_at), post_at.y)
	add_child(post)
	var mid := GolfFuPath.path_point(spec, (float(tide["from"]) + float(tide["to"])) * 0.5, 0.0)
	_wakes = DragonBoatFx.new()
	add_child(_wakes)
	_wakes.setup(Vector3(mid.x, height(mid), mid.y), (float(tide["to"]) - float(tide["from"])) * 0.5 + 6.0)
	_pennant_mat = StandardMaterial3D.new()
	_pennant_mat.albedo_color = Color(0.95, 0.75, 0.2)
	_pennant_mat.emission_enabled = true
	_pennant_mat.emission = Color(1.0, 0.2, 0.1)
	_pennant_mat.emission_energy_multiplier = 0.0
	_pennant_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in GolfFuTide.boat_count(spec):
		var boat := GolfFuProps.dragon_boat(Rules.GOLF_FU_BOAT_LENGTH, Rules.GOLF_FU_BOAT_BEAM)
		boat.visible = false
		add_child(boat)
		_boats.append(boat)
		var pole := MeshInstance3D.new()
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.04
		pole_mesh.bottom_radius = 0.05
		pole_mesh.height = 2.4
		pole.mesh = pole_mesh
		pole.position = Vector3(0, 1.2, Rules.GOLF_FU_BOAT_LENGTH * 0.35)
		boat.add_child(pole)
		var pennant := MeshInstance3D.new()
		var flag := PrismMesh.new()
		flag.size = Vector3(0.9, 0.5, 0.04)
		pennant.mesh = flag
		pennant.material_override = _pennant_mat
		pennant.position = Vector3(0.45, 2.1, Rules.GOLF_FU_BOAT_LENGTH * 0.35)
		pennant.rotation_degrees = Vector3(0, 0, -90)
		boat.add_child(pennant)
		_pennants.append(pennant)
		var call := Label3D.new()
		call.text = "ALL ABOARD!"
		call.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		call.font_size = 64
		call.outline_size = 12
		call.modulate = Color(1.0, 0.85, 0.3)
		call.position = Vector3(0, 3.0, 0)
		call.visible = false
		boat.add_child(call)
		_calls.append(call)
	for j in GolfFuTide.lantern_count(spec):
		var lantern := GolfFuProps.floating_lantern(Rules.GOLF_FU_LANTERN_RADIUS)
		lantern.visible = false
		add_child(lantern)
		_lanterns.append(lantern)


func update(_family: GolfFuGimmick, _course: GolfFu, fight_time: float, delta: float) -> void:
	if _water == null:
		return
	_water.tide(1.0)
	var water := DEPTH
	var warn := false
	_paddle -= delta
	for k in _boats.size():
		var b := GolfFuTide.boat(spec, k, fight_time)
		var on := bool(b[0])
		var left := GolfFuTide.to_leave(spec, k, fight_time)
		var docked := int(b[5]) == GolfFuTide.DOCKED
		var calling := docked and left <= Rules.GOLF_FU_BOAT_HORN
		warn = warn or calling
		_calls[k].visible = calling and k == 0
		_pennants[k].rotation_degrees.x = sin(fight_time * (14.0 if calling else 3.0)) * (18.0 if calling else 6.0)
		_boats[k].visible = on
		if not on:
			continue
		var at: Vector2 = b[1]
		var way: Vector2 = b[2]
		var pos := Vector3(at.x, height(at) + water, at.y)
		if docked:
			pos.y += sin(fight_time * 2.0 + k) * 0.04  # bobbing at the bank
		_boats[k].position = pos
		_boats[k].basis = Basis.looking_at(Vector3(way.x, 0, way.y), Vector3.UP)
		var bow := pos + Vector3(way.x, 0, way.y) * Rules.GOLF_FU_BOAT_LENGTH * 0.5
		if int(b[5]) != GolfFuTide.SAILING:
			continue
		_wakes.wake(k, bow, Vector3(way.x, 0, way.y), Rules.GOLF_FU_BOAT_SPEED)
		if _paddle <= 0.0:
			if play_at([pos], "golf_fu_boat_paddle", -18.0, randf_range(0.95, 1.05)):
				_paddle = 1.2
	_pennant_mat.emission_energy_multiplier = (2.0 + 2.0 * sin(fight_time * 18.0)) if warn else 0.0
	for j in _lanterns.size():
		var l := GolfFuTide.lantern(spec, j, fight_time)
		_lanterns[j].visible = true
		var p := Vector3(l.x, height(l) + water, l.y)
		_lanterns[j].position = p
		_water.lantern(j, p)


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"golf_fu_tide_horn":
			if int(ev["boat"]) == 0:  # the pair leaves together: one call, from the nearer boat on screen
				var spots: Array = []
				for boat in _boats:
					if boat.visible:
						spots.append(boat.position)
				play_at(spots, "golf_fu_boat_horn", -2.0, 1.0, false)
		"golf_fu_tide_depart":
			if int(ev["boat"]) == 0:
				hole_view.call("_play", "golf_fu_gate_gong", -4.0, 0.6)
		"golf_fu_tide_ashore":
			hole_view.call("_play", "golf_fu_boat_land", -6.0)
		"golf_fu_tide_board":
			hole_view.call("_play", "golf_fu_plank_roll", -10.0)
		"golf_fu_tide_lantern":
			var at := Vector2(float(ev["x"]), float(ev["z"]))
			if _water != null:
				_water.bump(Vector3(at.x, height(at) + DEPTH, at.y))
