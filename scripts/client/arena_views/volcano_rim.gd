extends ArenaView
## Volcano Rim: a dark basalt disc over a lava lake, with glowing lava cracks
## (Rules.VOLCANO_CRACKS) that flare when they drain harder. Crack pieces
## beyond the shrinking sudden-death edge are hidden.

const VolcanoRim := preload("res://scripts/shared/hazards/volcano_rim.gd")

## Visual tuning only (no rules): crack piece length, glow, lava lake depth.
const PIECE_LEN := 0.35
const CRACK_Y := 0.025
const CORE_FRACTION := 0.3
const CORE_CALM := Color("ffb347")
const CORE_FLARE := Color("fff3b0")
const GLOW_CALM := 2.2
const GLOW_FLARE := 5.0
const LAKE_Y := -9.0
const LAKE_RADIUS := 40.0

var _crack_mat := StandardMaterial3D.new()
var _core_mat := StandardMaterial3D.new()
var _rim_mat := StandardMaterial3D.new()
var _pieces: Array[MeshInstance3D] = []
var _piece_reach: Array[float] = []  ## farthest distance from centre of each piece
var _rim: MeshInstance3D
var _time := 0.0
var _glow := GLOW_CALM


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("2b2523")
	top.roughness = 0.95
	edge.albedo_color = Color("1a1513")

	_crack_mat.albedo_color = Color("ff7a1a")
	_crack_mat.emission_enabled = true
	_crack_mat.emission = Color("ff5a0a")
	_crack_mat.emission_energy_multiplier = GLOW_CALM
	_crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_core_mat.albedo_color = Color("ffd76a")
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var width := Rules.VOLCANO_CRACK_HALF_WIDTH * 2.0
	for crack: Array in Rules.VOLCANO_CRACKS:
		for i in crack.size() - 1:
			var a: Vector2 = crack[i]
			var b: Vector2 = crack[i + 1]
			var n := maxi(1, ceili(a.distance_to(b) / PIECE_LEN))
			for k in n:
				var p0 := a.lerp(b, float(k) / n)
				var p1 := a.lerp(b, float(k + 1) / n)
				_add_piece(p0, p1, width, _crack_mat, CRACK_Y)
				_add_piece(p0, p1, width * CORE_FRACTION, _core_mat, CRACK_Y + 0.005)
		# Round joints so the jagged line reads as one crack.
		for p: Vector2 in crack:
			_add_joint(p, width, _crack_mat, CRACK_Y)
			_add_joint(p, width * CORE_FRACTION, _core_mat, CRACK_Y + 0.005)

	# A glowing seam of magma under the rim, sized to the arena each frame.
	_rim_mat.albedo_color = Color("c2360c")
	_rim_mat.emission_enabled = true
	_rim_mat.emission = Color("ff3d00")
	_rim_mat.emission_energy_multiplier = 1.2
	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.03
	torus.rings = 64
	torus.material = _rim_mat
	_rim = MeshInstance3D.new()
	_rim.mesh = torus
	_rim.position.y = -0.15
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rim)

	# The lava lake far below the arena.
	var lake_mat := StandardMaterial3D.new()
	lake_mat.albedo_color = Color("2a0a04")
	lake_mat.emission_enabled = true
	lake_mat.emission = Color("6a1806")
	lake_mat.emission_energy_multiplier = 0.7
	var lake_mesh := PlaneMesh.new()
	lake_mesh.size = Vector2(LAKE_RADIUS, LAKE_RADIUS) * 2.0
	lake_mesh.material = lake_mat
	var lake := MeshInstance3D.new()
	lake.mesh = lake_mesh
	lake.position.y = LAKE_Y
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)


func update_view(_hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var flicker := 0.15 * sin(_time * 7.0) + 0.1 * sin(_time * 2.3)
	var glow := GLOW_FLARE if VolcanoRim.is_pulsing(fight_time) else GLOW_CALM
	_glow = lerpf(_glow, glow, minf(1.0, delta * 8.0))
	_crack_mat.emission_energy_multiplier = _glow + flicker
	_core_mat.albedo_color = CORE_CALM.lerp(CORE_FLARE, inverse_lerp(GLOW_CALM, GLOW_FLARE, _glow))
	# The top of the disc is 0.95 of the radius (see client.gd).
	var visible_r := arena_radius * 0.95
	for i in _pieces.size():
		_pieces[i].visible = _piece_reach[i] <= visible_r
	_rim.scale = Vector3(arena_radius, 1.0, arena_radius)


func on_event(ev: Dictionary) -> void:
	if ev.get("t", "") != "lava":
		return
	# A puff of smoke where a fighter stepped onto a crack.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.22, 0.2, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sphere := SphereMesh.new()
	sphere.radius = 0.3
	sphere.height = 0.6
	sphere.material = mat
	var puff := MeshInstance3D.new()
	puff.mesh = sphere
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.position = Vector3(float(ev.get("x", 0.0)), 0.3, float(ev.get("z", 0.0)))
	add_child(puff)
	var tw := puff.create_tween().set_parallel(true)
	tw.tween_property(puff, "position:y", 1.8, 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.2, 0.8)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	tw.chain().tween_callback(puff.queue_free)


func _add_piece(p0: Vector2, p1: Vector2, width: float, mat: StandardMaterial3D, y: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(p0.distance_to(p1) + 0.02, 0.01, width)
	box.material = mat
	var m := MeshInstance3D.new()
	m.mesh = box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (p0 + p1) * 0.5
	m.position = Vector3(mid.x, y, mid.y)
	var d := p1 - p0
	m.rotation.y = -atan2(d.y, d.x)
	add_child(m)
	_pieces.append(m)
	_piece_reach.append(maxf(p0.length(), p1.length()) + width * 0.5)


func _add_joint(p: Vector2, width: float, mat: StandardMaterial3D, y: float) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = width * 0.5
	cyl.bottom_radius = width * 0.5
	cyl.height = 0.01
	cyl.radial_segments = 16
	cyl.material = mat
	var m := MeshInstance3D.new()
	m.mesh = cyl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(p.x, y, p.y)
	add_child(m)
	_pieces.append(m)
	_piece_reach.append(p.length() + width * 0.5)
