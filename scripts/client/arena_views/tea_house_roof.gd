extends ArenaView
## Tea House Roof: dark clay tiles on a gable roof. A lacquered ridge beam runs
## front to back through the centre; rows of tile ribs run down each half to
## its low edge, with pale chevrons pointing downhill. Every piece is re-fitted
## to the current arena radius each frame, so sudden death crumbles the roof
## from its edge without stretching the ridge.

const TILE := Color("3d4656")
const RIB := Color("5d6b80")
const RIDGE := Color("7a2a22")
const RIDGE_CAP := Color("d9a441")
const EAVE := Color("8e3b2a")
const CHEVRON := Color(0.95, 0.88, 0.7, 0.55)
## Look only: chevron spots on each half (distance from the ridge) and rows.
const CHEVRON_X: Array[float] = [2.6, 5.6]
const CHEVRON_Z: Array[float] = [-4.5, 0.0, 4.5]
const EDGE_MARGIN := 0.35

var _ribs: Array[MeshInstance3D] = []
var _rib_z: Array[float] = []
var _rib_side: Array[float] = []
var _chevrons: Array[Node3D] = []
var _ridge: MeshInstance3D
var _caps: Array[Node3D] = []
var _radius := -1.0


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = TILE
	edge.albedo_color = EAVE

	var rib_mat := _mat(RIB)
	var rib_mesh := CylinderMesh.new()
	rib_mesh.top_radius = Rules.ROOF_TILE_RIB_RADIUS
	rib_mesh.bottom_radius = Rules.ROOF_TILE_RIB_RADIUS
	rib_mesh.height = 1.0
	rib_mesh.radial_segments = 8
	rib_mesh.rings = 1
	rib_mesh.material = rib_mat
	var rows := int(floor(Rules.ARENA_RADIUS / Rules.ROOF_TILE_ROW_SPACING))
	for i in range(-rows, rows + 1):
		var z := float(i) * Rules.ROOF_TILE_ROW_SPACING
		for side: float in [-1.0, 1.0]:
			var rib := MeshInstance3D.new()
			rib.mesh = rib_mesh
			rib.rotation_degrees = Vector3(0, 0, 90)  # cylinder axis along x
			rib.position = Vector3(0, 0.02, z)
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(rib)
			_ribs.append(rib)
			_rib_z.append(z)
			_rib_side.append(side)

	var ridge_mesh := BoxMesh.new()
	ridge_mesh.size = Vector3(Rules.ROOF_RIDGE_HALF_WIDTH * 2.0, 0.22, 1.0)
	ridge_mesh.material = _mat(RIDGE)
	_ridge = MeshInstance3D.new()
	_ridge.mesh = ridge_mesh
	_ridge.position.y = 0.11
	add_child(_ridge)

	# Gilded upturned caps at both ends of the ridge.
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(0.8, 0.5, 0.35)
	cap_mesh.material = _mat(RIDGE_CAP)
	for end: float in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		cap.mesh = cap_mesh
		cap.rotation_degrees.x = 25.0 * end
		add_child(cap)
		_caps.append(cap)

	var chev_mat := _mat(CHEVRON)
	chev_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.9, 0.02, 0.14)
	arm_mesh.material = chev_mat
	for side: float in [-1.0, 1.0]:
		for x: float in CHEVRON_X:
			for z: float in CHEVRON_Z:
				var chev := Node3D.new()
				chev.position = Vector3(side * x, 0.06, z)
				chev.rotation_degrees.y = 0.0 if side > 0.0 else 180.0
				for arm: float in [-1.0, 1.0]:
					var a := MeshInstance3D.new()
					a.mesh = arm_mesh
					a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					# Two arms meeting at a point on +x: an arrowhead pointing downhill.
					a.rotation_degrees.y = 35.0 * arm
					a.position = Vector3(-0.35, 0, 0.26 * arm)
					chev.add_child(a)
				add_child(chev)
				_chevrons.append(chev)
	_fit(Rules.ARENA_RADIUS)


func update_view(_hazard: Hazard, _fight_time: float, arena_radius: float, _delta: float) -> void:
	if not is_equal_approx(arena_radius, _radius):
		_fit(arena_radius)


## Fits every piece inside the platform's tile disc at this arena radius.
func _fit(arena_radius: float) -> void:
	_radius = arena_radius
	# The client's tile disc is 0.95 of the radius; stay inside it.
	var r := arena_radius * 0.95
	for i in _ribs.size():
		var z := _rib_z[i]
		var reach := sqrt(maxf(0.0, r * r - z * z)) - EDGE_MARGIN
		var length := reach - Rules.ROOF_RIDGE_HALF_WIDTH
		var rib := _ribs[i]
		rib.visible = length > 0.2
		if rib.visible:
			rib.scale = Vector3(1, length, 1)
			rib.position.x = _rib_side[i] * (Rules.ROOF_RIDGE_HALF_WIDTH + length * 0.5)
	var ridge_len := maxf(0.1, 2.0 * (r - EDGE_MARGIN))
	_ridge.scale = Vector3(1, 1, ridge_len)
	for j in _caps.size():
		var end := -1.0 if j == 0 else 1.0
		_caps[j].position = Vector3(0, 0.3, end * ridge_len * 0.5)
	for chev in _chevrons:
		chev.visible = Vector2(absf(chev.position.x) + 0.2, absf(chev.position.z) + 0.5).length() < r - EDGE_MARGIN


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


## Backdrop: a warm sunset over rose clouds.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("4b3c6b"),
		"sky_horizon": Color("f0b27a"),
		"haze": Color("b98266"),
		"deep": Color("2c1b26"),
		"cloud": Color("f6cfa6"),
		"cloud_shade": Color("a86f7c"),
		"mist": Color("f8dcc0"),
		"rock": Color("5e4a44"),
		"rock_top": Color("7d8f52"),
	}


## Backdrop props: pagodas on distant islands, tier on tier of tiled roofs,
## and a lone gable roof drifting on the clouds.
func build_backdrop(bd: Backdrop) -> void:
	var tile := bd.mat(TILE)
	var wall := bd.mat(Color("e9ddc3"))
	var post := bd.mat(EAVE)
	var gold := bd.mat(RIDGE_CAP)
	var spots: Array[Vector4] = [Vector4(30, -16, -28, 5), Vector4(-40, -22, -26, 4), Vector4(-54, -28, 10, 3)]
	for spot in spots:
		var top := bd.island(Vector3(spot.x, spot.y, spot.z), 3.8)
		var y := 0.0
		for tier in int(spot.w):
			var w := 2.2 - 0.3 * tier
			bd.part(top, BoxMesh.new(), wall if tier == 0 else post, Vector3(0, y + 0.6, 0)).scale = Vector3(w, 1.2, w)
			bd.part(top, bd.cyl(w * 0.3, w * 1.35, 0.5, 4), tile, Vector3(0, y + 1.45, 0), Vector3(0, PI / 4, 0))
			y += 1.6
		bd.part(top, bd.cyl(0.04, 0.12, 2.0, 6), gold, Vector3(0, y + 0.9, 0))

	var gable := Node3D.new()
	gable.position = Vector3(-6, -28, -46)
	bd.layer.add_child(gable)
	bd.bob(gable, 0.8, 0.2)
	for side: float in [-1.0, 1.0]:
		bd.part(gable, BoxMesh.new(), tile, Vector3(side * 2.0, 0, 0), Vector3(0, 0, side * -0.5)).scale = Vector3(4.6, 0.3, 7.0)
	bd.part(gable, BoxMesh.new(), bd.mat(RIDGE), Vector3(0, 1.05, 0)).scale = Vector3(0.5, 0.4, 7.4)
