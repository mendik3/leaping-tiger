extends ArenaView
## Frozen Pond: a snowy platform with a glossy disc of pond ice in the middle,
## exactly Rules.ICE_RADIUS wide (the hazard's own region), a few cracks in the
## ice, a low snow bank around it and snow mounds and reeds at the rim.

const ICE_Y := 0.022            ## just above the platform top (0.015)
const SNOW := Color("eef3f8")
const SNOW_SHADE := Color("dde7f0")
const ICE := Color("bfe4f4")
const ICE_DEEP := Color("8fc6e2")
const CRACK := Color("f4fbff")
const REED := Color("8a7a52")
const REED_TIP := Color("5b4630")

var _ice: Node3D            ## ice disc, deep centre and cracks; shrinks with the arena
var _bank: MeshInstance3D   ## snow bank along the pond edge
var _rim: Array[Node3D] = []  ## decorations at the rim, hidden once the arena shrinks past them
var _rim_dist: Array[float] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = SNOW
	top.roughness = 0.95
	edge.albedo_color = Color("9fb3c4")

	_ice = Node3D.new()
	add_child(_ice)
	_ice.add_child(_disc(Rules.ICE_RADIUS, ICE_Y, _ice_mat(ICE)))
	_ice.add_child(_disc(Rules.ICE_RADIUS * 0.62, ICE_Y + 0.003, _ice_mat(ICE_DEEP)))
	_add_cracks()

	var bank_mesh := TorusMesh.new()
	bank_mesh.inner_radius = Rules.ICE_RADIUS - 0.02
	bank_mesh.outer_radius = Rules.ICE_RADIUS + 0.3
	bank_mesh.rings = 64
	bank_mesh.material = _snow_mat(SNOW)
	_bank = MeshInstance3D.new()
	_bank.mesh = bank_mesh
	_bank.scale = Vector3(1.0, 0.35, 1.0)
	add_child(_bank)

	# Snow mounds around the rim, clear of the spawn ring.
	for i in 7:
		var ang := TAU * (float(i) + 0.35) / 7.0
		var d := 7.2 + 0.25 * float(i % 3) / 2.0
		var size := 0.45 + 0.15 * float((i * 5) % 3)
		_add_mound(Vector3(cos(ang) * d, 0.0, sin(ang) * d), size)
	# Clumps of reeds where the ice meets the snow.
	for ang_deg: float in [35.0, 150.0, 250.0, 320.0]:
		var ang := deg_to_rad(ang_deg)
		_add_reeds(Vector3(cos(ang), 0.0, sin(ang)) * (Rules.ICE_RADIUS + 0.45))
	_bake_floor(top)


## Floor art: winter plum (梅), blossoming through the cold, painted on the
## snow round the pond: one spray front left with its red seal, a smaller
## one back right. Wind drifts streak the snow faint blue.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 3301
	_plum(art, deg_to_rad(150.0), 7.6, -1.0, 1.35)
	_plum(art, deg_to_rad(-35.0), 7.4, 1.0, 1.0)
	var red := art.ink(Color("b8323a"), 0.55)
	var a := deg_to_rad(112.0)
	art.seal(Vector2(cos(a), sin(a)) * 7.7, 0.38, "梅", red, art.ink(Color.WHITE, 0.9), 0.1)
	art.worn(Color("c4d6e8"), 0.3, 1.8, 31, 3.0)
	art.worn(Color("ffffff"), 0.25, 0.8, 32)


## A plum branch leaning along the snow band from the angle start (radians)
## at radius r, growing the way of turn (+1/-1), with twigs and blossoms.
func _plum(art: FloorArt, start: float, r: float, turn: float, size: float) -> void:
	var branch := art.ink(Color("3a2e2a"), 0.55)
	var petal := art.ink(Color("c23b48"), 0.55)
	var bud := art.ink(Color("c23b48"), 0.55)
	var heart := art.ink(Color("d9a441"), 0.5)
	var pts := PackedVector2Array()
	var span := 2.6 * size / r  # radians along the band
	for i in 9:
		var k := float(i) / 8.0
		var a := start + turn * span * k
		var rr := r - 0.5 * size * k + 0.18 * size * sin(k * 7.0)
		pts.append(Vector2(cos(a), sin(a)) * rr)
	art.stroke(pts, 0.2 * size, 0.05 * size, branch)
	for t: int in [3, 5, 7]:
		var from := pts[t]
		var out := from.normalized() * (-1.0 if t == 5 else 1.0)
		var along := (pts[t] - pts[t - 1]).normalized()
		var tip := from + (along + out * 0.9).normalized() * 0.8 * size
		art.stroke(PackedVector2Array([from, from.lerp(tip, 0.5) + out * 0.08, tip]), 0.08 * size, 0.03 * size, branch)
		art.blossom(tip, 0.26 * size, petal, heart, art.rng.randf() * TAU)
		art.blossom(from.lerp(tip, 0.45) - out * 0.15 * size, 0.2 * size, petal, heart, art.rng.randf() * TAU)
		art.draw_circle(art.px(from.lerp(tip, 0.75) + out * 0.15 * size), art.m(0.07 * size), bud)
	art.blossom(pts[8], 0.24 * size, petal, heart, 0.4)
	art.blossom(pts[2] + pts[2].normalized() * -0.25 * size, 0.22 * size, petal, heart, 1.1)


func update_view(_hazard: Hazard, _fight_time: float, arena_radius: float, _delta: float) -> void:
	# The platform top is 0.95 of the arena radius; keep the ice on it.
	var top_r := arena_radius * 0.95
	var s := minf(1.0, top_r / Rules.ICE_RADIUS)
	_ice.scale = Vector3(s, 1.0, s)
	_bank.visible = Rules.ICE_RADIUS + 0.3 <= top_r
	for i in _rim.size():
		_rim[i].visible = _rim_dist[i] <= top_r


# --- pieces ----------------------------------------------------------------

func _disc(radius: float, y: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.01
	mesh.radial_segments = 64
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = y
	return mi


func _ice_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.06
	m.metallic_specular = 1.0
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.02
	return m


func _snow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


## A couple of jagged cracks: polylines of thin flat boxes on the ice.
func _add_cracks() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CRACK
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cracks: Array = [
		[Vector2(-3.6, -1.2), Vector2(-2.4, -0.7), Vector2(-1.7, -1.3), Vector2(-0.6, -0.9), Vector2(0.4, -1.6)],
		[Vector2(-1.7, -1.3), Vector2(-1.4, -2.3), Vector2(-0.8, -3.1)],
		[Vector2(1.0, 0.6), Vector2(1.9, 1.4), Vector2(2.4, 1.1), Vector2(3.3, 2.0), Vector2(3.6, 2.4)],
		[Vector2(1.9, 1.4), Vector2(1.6, 2.5)],
	]
	for line: Array in cracks:
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var mesh := BoxMesh.new()
			mesh.size = Vector3(a.distance_to(b), 0.004, 0.045)
			mesh.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			var mid := (a + b) * 0.5
			mi.position = Vector3(mid.x, ICE_Y + 0.009, mid.y)
			mi.rotation.y = -atan2(b.y - a.y, b.x - a.x)
			_ice.add_child(mi)


func _add_mound(at: Vector3, size: float) -> void:
	var mound := Node3D.new()
	mound.position = at
	var big := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.material = _snow_mat(SNOW)
	big.mesh = mesh
	big.scale = Vector3(1.3, 0.45, 1.0)
	mound.add_child(big)
	var small := MeshInstance3D.new()
	var mesh2 := SphereMesh.new()
	mesh2.radius = size * 0.55
	mesh2.height = size * 1.1
	mesh2.material = _snow_mat(SNOW_SHADE)
	small.mesh = mesh2
	small.position = Vector3(size * 0.7, 0.0, size * 0.3)
	small.scale = Vector3(1.0, 0.5, 1.0)
	mound.add_child(small)
	add_child(mound)
	_rim.append(mound)
	_rim_dist.append(Vector2(at.x, at.z).length() + size * 0.8)


func _add_reeds(at: Vector3) -> void:
	var clump := Node3D.new()
	clump.position = at
	var stalk_mat := _snow_mat(REED)
	var tip_mat := _snow_mat(REED_TIP)
	var offsets := [Vector3(0, 0, 0), Vector3(0.18, 0, 0.1), Vector3(-0.12, 0, 0.16), Vector3(0.05, 0, -0.17), Vector3(-0.2, 0, -0.06)]
	for i in offsets.size():
		var h := 0.9 + 0.15 * float(i % 3)
		var stalk := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.015
		mesh.bottom_radius = 0.025
		mesh.height = h
		mesh.radial_segments = 6
		mesh.material = stalk_mat
		stalk.mesh = mesh
		stalk.position = offsets[i] + Vector3(0, h * 0.5, 0)
		stalk.rotation = Vector3(0.12 * float(i % 2 * 2 - 1), 0.0, 0.1 * float(i % 3 - 1))
		clump.add_child(stalk)
		var tip := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.05
		cap.height = 0.24
		cap.material = tip_mat
		tip.mesh = cap
		tip.position = Vector3(0, h * 0.5 - 0.05, 0)
		stalk.add_child(tip)
	add_child(clump)
	_rim.append(clump)
	_rim_dist.append(Vector2(at.x, at.z).length() + 0.25)


## Backdrop: a cold dawn; snow lies on the bamboo and on the karst crowns.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("4f8fa8"),
		"sky_horizon": Color("f4d2b0"),
		"haze": Color("98a8b8"),
		"deep": Color("26323e"),
		"mist": Color("f2f6fb"),
		"mist_shade": Color("a3b3c6"),
		"canopy": Color("dfe8ef"),
		"bamboo": Color("8fa79a"),
		"floor": Color("cfd9e3"),
		"floor_shade": Color("8b9aac"),
		"karst": Color("8a929c"),
		"karst_top": SNOW,
		"rock": Color("4a5566"),
		"rock_top": SNOW,
		"leaf": Color("f4f8fc"),
	}


## Backdrop props: snow falling all around (never over the arena).
func build_backdrop(bd: Backdrop) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 48.0
	pm.emission_ring_inner_radius = Backdrop.CLEAR_RADIUS + 2.0
	pm.emission_ring_height = 30.0
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, -0.2, 0)
	pm.color_ramp = bd.fade_ramp(Color(1, 1, 1, 0.9), 0.1)
	bd.particles(Vector3(0, -8, 0), 360, 14.0, pm, 0.16, Color.WHITE)
