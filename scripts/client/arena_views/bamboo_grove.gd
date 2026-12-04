extends ArenaView
## Bamboo Grove look: dark green moss platform with fallen leaves, and clumps
## of tall segmented bamboo exactly where Rules.STALK_SPOTS makes them solid.
## A clump the crumbling edge has passed topples off the arena.

const BambooHazard := preload("res://scripts/shared/hazards/bamboo_grove.gd")

const STALKS_PER_CLUMP := 4
const STALK_THICKNESS := 0.12  ## radius of one stalk
const SEGMENT_LENGTH := 0.5
const LEAF_COUNT := 70
const TOPPLE_TIME := 1.0

var _clumps: Array[Node3D] = []
var _topple: Array[float] = []
var _leaves: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()

var _stalk_mats: Array[StandardMaterial3D] = []
var _node_mat: StandardMaterial3D
var _leaf_mat: StandardMaterial3D
var _moss_mat: StandardMaterial3D
var _ground_leaf_mats: Array[StandardMaterial3D] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("2f5527")
	edge.albedo_color = Color("3b3a24")
	_rng.seed = 7041
	_stalk_mats = [_mat(Color("6f9a3a")), _mat(Color("5f8a30")), _mat(Color("7fa845"))]
	_node_mat = _mat(Color("3f5f1f"))
	_leaf_mat = _mat(Color("4f9a35"))
	_leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moss_mat = _mat(Color("22401c"))
	_ground_leaf_mats = [_mat(Color("b5a446")), _mat(Color("8a8a3a")), _mat(Color("6f8f34")), _mat(Color("a07a38"))]
	for m in _ground_leaf_mats:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in Rules.STALK_SPOTS.size():
		var clump := _make_clump(Rules.STALK_RADII[i])
		var c: Vector2 = Rules.STALK_SPOTS[i]
		clump.position = Vector3(c.x, 0.0, c.y)
		add_child(clump)
		_clumps.append(clump)
		_topple.append(0.0)
	_scatter_leaves()


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	var bamboo := hazard as BambooHazard
	for i in _clumps.size():
		var clump := _clumps[i]
		var c: Vector2 = Rules.STALK_SPOTS[i]
		var standing := bamboo == null or bamboo.is_standing(i)
		if standing:
			_topple[i] = 0.0
			clump.visible = true
			clump.basis = Basis.IDENTITY
			clump.position = Vector3(c.x, 0.0, c.y)
			continue
		_topple[i] += delta
		var k := clampf(_topple[i] / TOPPLE_TIME, 0.0, 1.0)
		var out := c.normalized() if c.length() > 0.01 else Vector2(1, 0)
		# Tip outward, off the edge, and drop.
		var axis := Vector3(-out.y, 0.0, out.x).normalized()
		clump.basis = Basis(axis, -k * k * PI * 0.45)
		clump.position = Vector3(c.x, -6.0 * k * k, c.y)
		clump.visible = k < 1.0
	for leaf in _leaves:
		leaf.visible = Vector2(leaf.position.x, leaf.position.z).length() < arena_radius - 0.1


func _make_clump(solid_radius: float) -> Node3D:
	var clump := Node3D.new()
	# A dark moss footprint showing exactly how far the clump is solid.
	var moss := MeshInstance3D.new()
	var moss_mesh := CylinderMesh.new()
	moss_mesh.top_radius = solid_radius
	moss_mesh.bottom_radius = solid_radius
	moss_mesh.height = 0.06
	moss_mesh.radial_segments = 24
	moss_mesh.material = _moss_mat
	moss.mesh = moss_mesh
	moss.position.y = 0.03
	clump.add_child(moss)
	var count := STALKS_PER_CLUMP if solid_radius >= 0.7 else STALKS_PER_CLUMP - 1
	var spread := solid_radius - STALK_THICKNESS - 0.05
	for s in count:
		var ang := TAU * float(s) / float(count) + _rng.randf_range(-0.4, 0.4)
		var r := spread * _rng.randf_range(0.45, 1.0)
		var base := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		var height := Rules.STALK_HEIGHT * _rng.randf_range(0.75, 1.1)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(0.02, 0.08)
		clump.add_child(_make_stalk(base, height, lean))
	return clump


func _make_stalk(base: Vector3, height: float, lean: Vector3) -> Node3D:
	var stalk := Node3D.new()
	stalk.position = base
	var up := (Vector3.UP + lean).normalized()
	stalk.basis = Basis(Vector3.UP.cross(up).normalized(), Vector3.UP.angle_to(up)) if lean.length() > 0.001 else Basis.IDENTITY
	var mat: StandardMaterial3D = _stalk_mats[_rng.randi_range(0, _stalk_mats.size() - 1)]
	var segments := maxi(2, roundi(height / SEGMENT_LENGTH))
	var seg_len := height / float(segments)
	for k in segments:
		var thick := STALK_THICKNESS * lerpf(1.0, 0.75, float(k) / float(segments))
		var seg := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = thick * 0.95
		mesh.bottom_radius = thick
		mesh.height = seg_len * 0.94
		mesh.radial_segments = 10
		mesh.rings = 1
		mesh.material = mat
		seg.mesh = mesh
		seg.position.y = seg_len * (float(k) + 0.5)
		stalk.add_child(seg)
		# The ring where two segments join.
		var node := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = thick * 1.15
		ring.bottom_radius = thick * 1.15
		ring.height = 0.05
		ring.radial_segments = 10
		ring.rings = 1
		ring.material = _node_mat
		node.mesh = ring
		node.position.y = seg_len * float(k + 1)
		stalk.add_child(node)
		# Leaf sprigs on the upper joints.
		if k >= segments - 3 and k < segments:
			for l in 2:
				stalk.add_child(_make_leaf(seg_len * float(k + 1), _rng.randf() * TAU))
	return stalk


func _make_leaf(y: float, yaw: float) -> MeshInstance3D:
	var leaf := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.14, 0.62, 0.01)
	mesh.material = _leaf_mat
	leaf.mesh = mesh
	# Hang the long thin blade outward and slightly down from the joint.
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(_rng.randf_range(100.0, 130.0)))
	leaf.basis = b
	leaf.position = Vector3(0.0, y, 0.0) + b * Vector3(0.0, 0.31, 0.0)
	return leaf


func _scatter_leaves() -> void:
	var placed := 0
	var tries := 0
	while placed < LEAF_COUNT and tries < LEAF_COUNT * 10:
		tries += 1
		var r := sqrt(_rng.randf()) * (Rules.ARENA_RADIUS - 0.4)
		var ang := _rng.randf() * TAU
		var p := Vector2(cos(ang), sin(ang)) * r
		var on_moss := false
		for i in Rules.STALK_SPOTS.size():
			if p.distance_to(Rules.STALK_SPOTS[i]) < Rules.STALK_RADII[i]:
				on_moss = true
		if on_moss:
			continue
		var leaf := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(_rng.randf_range(0.12, 0.2), 0.01, _rng.randf_range(0.35, 0.55))
		mesh.material = _ground_leaf_mats[_rng.randi_range(0, _ground_leaf_mats.size() - 1)]
		leaf.mesh = mesh
		leaf.position = Vector3(p.x, 0.02, p.y)
		leaf.rotation.y = _rng.randf() * TAU
		add_child(leaf)
		_leaves.append(leaf)
		placed += 1


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


## Backdrop: a damp green dusk.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("3f5e4a"),
		"sky_horizon": Color("b7cbb0"),
		"haze": Color("5f7c5c"),
		"deep": Color("142219"),
		"cloud": Color("cbdac1"),
		"cloud_shade": Color("62795b"),
		"mist": Color("dbe7d3"),
		"rock": Color("4d4a3c"),
		"rock_top": Color("3f6a33"),
	}


## Backdrop props: islands crowded with tall bamboo, turning very slowly.
func build_backdrop(bd: Backdrop) -> void:
	var greens: Array[StandardMaterial3D] = [bd.mat(Color("6f9a3e")), bd.mat(Color("587f33")), bd.mat(Color("80a84a"))]
	var node_mat := bd.mat(Color("3f5f26"))
	var leaf := bd.mat(Color("4d7a2e"))
	var spots: Array[Vector4] = [Vector4(-30, -22, -36, 3.6), Vector4(34, -24, -34, 4.0),
		Vector4(-52, -28, 2, 3.2), Vector4(50, -27, -4, 3.0)]
	for spot in spots:
		var top := bd.island(Vector3(spot.x, spot.y, spot.z), spot.w)
		var grove := Node3D.new()
		top.add_child(grove)
		bd.orbit(grove, bd.rand(-0.02, 0.02))
		for i in 11:
			var a := bd.rand(0.0, TAU)
			var d := bd.rand(0.2, spot.w * 0.8)
			var h := bd.rand(4.5, 8.0)
			var r := bd.rand(0.1, 0.16)
			var stalk := Node3D.new()
			stalk.position = Vector3(cos(a) * d, 0, sin(a) * d)
			stalk.rotation = Vector3(bd.rand(-0.08, 0.08), 0, bd.rand(-0.08, 0.08))
			grove.add_child(stalk)
			bd.part(stalk, bd.cyl(r * 0.8, r, h, 6), greens[i % greens.size()], Vector3(0, h * 0.5, 0))
			for k in 3:
				bd.part(stalk, bd.cyl(r * 1.2, r * 1.2, 0.12, 6), node_mat, Vector3(0, h * (0.3 + 0.25 * k), 0))
			bd.part(stalk, SphereMesh.new(), leaf, Vector3(0, h, 0)).scale = Vector3(0.9, 0.5, 0.9)
