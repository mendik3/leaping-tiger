extends ArenaView
## Tea House Roof: dark glazed clay tiles, painted one by one, on a gable
## roof, with lichen and moss toward the eaves and gilt studs along the ridge. A lacquered ridge beam runs
## front to back through the centre; rows of tile ribs run down each half to
## its low edge, with pale chevrons pointing downhill. Every piece is re-fitted
## to the current arena radius each frame, so sudden death crumbles the roof
## from its edge without stretching the ridge.
##
## A few loose terracotta tiles (PropsView, from the synced LooseProps) sit
## among the dark ones, rattling now and then. Knocked loose, one skids down
## the slope spinning, and shatters on a fighter or sails off the eave.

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
var _studs: Array[MeshInstance3D] = []
var _radius := -1.0
var _tiles: PropsView
var _debris: ArenaDebris
var _shard_mat: StandardMaterial3D
var _time := 0.0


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
	_make_tiles()

	# Gilt studs along the ridge beam (ornaments), fitted to it in _fit().
	var stud_mesh := CylinderMesh.new()
	stud_mesh.top_radius = 0.07
	stud_mesh.bottom_radius = 0.1
	stud_mesh.height = 0.08
	stud_mesh.radial_segments = 10
	stud_mesh.rings = 1
	stud_mesh.material = _mat(RIDGE_CAP)
	var studs := int(floor(Rules.ARENA_RADIUS / 0.9))
	for i in range(-studs, studs + 1):
		var stud := MeshInstance3D.new()
		stud.mesh = stud_mesh
		stud.position = Vector3(0, 0.25, float(i) * 0.9)
		stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stud)
		_studs.append(stud)
		# A pair of tiny glazed beasts (dun shou) every few studs.
		if i % 3 == 0 and i != 0:
			var beast := MeshInstance3D.new()
			beast.mesh = ModelKit.sphere(0.09)
			beast.material_override = _mat(Color("2f6b5a"))
			beast.position = Vector3(0, 0.08, 0.0)
			beast.scale = Vector3(0.8, 1.3, 1.2)
			stud.add_child(beast)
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
	_bake_floor(top)


## Floor art: every pan tile drawn one by one in the channels between the
## ribs, overlapping downhill with a curved, shadowed lip; glaze worn through to
## the clay at a few chipped lips; lichen and moss gathering toward the eaves.
## Two gilt eave-tile roundels, 福 ("fortune") on the left half and 壽 ("long
## life") on the right, set between the chevrons. The loose (terracotta) tiles
## stay the only warm ones, so they still stand out.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 5101
	var tile_len := 0.42
	var rows := int(floor(FloorArt.SPAN * 0.5 / Rules.ROOF_TILE_ROW_SPACING)) + 1
	for row in range(-rows, rows):
		var z0 := float(row) * Rules.ROOF_TILE_ROW_SPACING
		var z1 := z0 + Rules.ROOF_TILE_ROW_SPACING
		for side: float in [-1.0, 1.0]:
			var x := Rules.ROOF_RIDGE_HALF_WIDTH + art.rng.randf_range(0.0, 0.15)
			while x < FloorArt.SPAN * 0.5:
				var tone := art.ink(TILE.lerp(Color("56627a") if art.rng.randf() < 0.5 else Color("2a313d"),
					art.rng.randf_range(0.0, 0.7)), 1.0)
				_pan_tile(art, side, x, x + tile_len, z0, z1, tone)
				x += tile_len
	# Lichen (pale rosettes) and moss (dark cushions), thicker toward the eaves.
	for i in 900:
		var p := Vector2(art.rng.randf_range(-8.8, 8.8), art.rng.randf_range(-8.8, 8.8))
		var eave := smoothstep(1.0, 8.0, absf(p.x))
		if art.rng.randf() > eave * 0.9 + 0.1 or p.length() > 8.8:
			continue
		if art.rng.randf() < 0.55:
			art.blob(p, art.rng.randf_range(0.03, 0.09), art.ink(Color("a8ad7a"), art.rng.randf_range(0.3, 0.55)), 0.3)
			art.draw_circle(art.px(p), art.m(0.015), art.ink(Color("cfcf98"), 0.5))
		else:
			art.blob(p, art.rng.randf_range(0.04, 0.12), art.ink(Color("3f5a32"), art.rng.randf_range(0.35, 0.6)), 0.35)
	var gold := art.ink(Color("d9a441"), 0.42)
	for spot: Array in [[Vector2(-4.1, 2.25), "福"], [Vector2(4.1, -2.25), "壽"]]:
		var c: Vector2 = spot[0]
		art.draw_circle(art.px(c), art.m(1.15), art.ink(Color("2a313d"), 0.6))
		art.ring(c, 1.15, 0.09, gold)
		art.ring(c, 0.98, 0.03, gold)
		art.glyph(String(spot[1]), c, 1.35, gold)
	art.worn(Color("556b5a"), 0.2, 1.3, 51, 2.0)
	art.worn(Color("262c36"), 0.2, 2.2, 52)


## One curved pan tile in the channel z0..z1 of the roof half `side`, from x0
## (uphill, tucked under the tile above) to x1 (downhill, its curved lip).
func _pan_tile(art: FloorArt, side: float, x0: float, x1: float, z0: float, z1: float, tone: Color) -> void:
	var pts := PackedVector2Array()
	var lip := 0.07
	for i in 9:
		var k := float(i) / 8.0
		pts.append(art.px(Vector2(side * x0, lerpf(z0, z1, k))))
	for i in 9:
		var k := 1.0 - float(i) / 8.0
		# The lip bows downhill in the middle of the channel.
		pts.append(art.px(Vector2(side * (x1 + lip * sin(k * PI)), lerpf(z0, z1, k))))
	art.draw_colored_polygon(pts, tone)
	# Curved: lighter down its middle, darker toward the ribs.
	var mid := (z0 + z1) * 0.5
	var hw := (z1 - z0) * 0.5
	art.draw_line(art.px(Vector2(side * (x0 + 0.04), mid)), art.px(Vector2(side * (x1 - 0.02), mid)),
		Color(Color("8796ad"), 0.16), art.m(hw * 0.7))
	for e: float in [-1.0, 1.0]:
		art.draw_line(art.px(Vector2(side * x0, mid + e * hw * 0.85)), art.px(Vector2(side * x1, mid + e * hw * 0.85)),
			Color(0, 0, 0, 0.18), art.m(hw * 0.3))
	# The shadow the lip throws on the tile below, and its rim catching light.
	var shadow := PackedVector2Array()
	var rim := PackedVector2Array()
	for i in 9:
		var k := float(i) / 8.0
		var x := x1 + lip * sin(k * PI)
		shadow.append(art.px(Vector2(side * (x + 0.035), lerpf(z0, z1, k))))
		rim.append(art.px(Vector2(side * (x - 0.012), lerpf(z0, z1, k))))
	art.draw_polyline(shadow, Color(0, 0, 0, 0.32), art.m(0.05), true)
	art.draw_polyline(rim, Color(Color("9aa8bd"), 0.35), art.m(0.018), true)
	if art.rng.randf() < 0.06:
		# A chipped lip: the clay shows through the glaze.
		var at := Vector2(side * (x1 + lip * 0.6), lerpf(z0, z1, art.rng.randf_range(0.3, 0.7)))
		art.blob(at, 0.035, art.ink(Color("8e5a3e"), 0.55), 0.3)


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	if not is_equal_approx(arena_radius, _radius):
		_fit(arena_radius)
	var props := hazard.get("tiles") as LooseProps
	_tiles.update(props, delta)
	# A loose tile rattles in its row now and then, so players spot it.
	_time += delta
	if props != null:
		for i in props.count():
			var body := _tiles.body(i).get_child(0) as Node3D
			var beat := fmod(_time + float(i) * 0.83, 3.2)
			var rattle := sin(beat * 40.0) * 0.06 * maxf(0.0, 1.0 - beat * 3.0) if props.state[i] == LooseProps.REST else 0.0
			body.rotation = Vector3(rattle, body.rotation.y, rattle * 0.5)


func on_event(ev: Dictionary) -> void:
	_tiles.react(ev)
	if str(ev.get("k", "")) != "tile":
		return
	var i := int(ev["i"])
	var at := _tiles.shown(i)
	match String(ev["t"]):
		"prop_hit":
			_debris.burst(at + Vector3(0, 0.2, 0), Vector2.ZERO, 16, _shard_mat, Vector3(0.14, 0.03, 0.1),
				Vector2(1.5, 4.5), Vector2(2.0, 5.0), Vector2(0.7, 1.1), "prism")
			_play("tile_smash", -1.0, randf_range(0.95, 1.08))
		"prop_fall":
			get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if is_inside_tree():
					_play("tile_smash", -9.0, randf_range(0.85, 0.95)))


func _make_tiles() -> void:
	var clay := _mat(Color("b4583a"))
	var clay_light := _mat(Color("d27b55"))
	var crack := _mat(Color("2a1a14"))
	_shard_mat = clay
	_debris = ArenaDebris.new()
	add_child(_debris)
	_tiles = PropsView.new()
	_tiles.motion = "slide"
	_tiles.radius = Rules.ROOF_TILE_RADIUS
	_tiles.lift = 0.06
	_tiles.kind = "tile"
	_tiles.view = self
	_tiles.debris = _debris
	_tiles.chip_mat = clay_light
	_tiles.chip_size = Vector3(0.06, 0.03, 0.06)
	_tiles.kick_sound = ["hit_1", -3.0, 1.35]
	_tiles.hit_sound = ["impact_thud", -3.0, 1.5]
	add_child(_tiles)
	_tiles.wake_glyph = "飞"  # its rune when awakened (AwakenMark)
	_tiles.wake_axis = Vector3.UP
	_tiles.setup(Rules.ROOF_TILE_SPOTS.size(), Rules.ROOF_TILE_SPOTS, func(i: int) -> Node3D:
		var holder := Node3D.new()
		var t := Node3D.new()
		t.rotation.y = 0.15 * float(i % 3 - 1)
		holder.add_child(t)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.74, 0.08, 0.58)
		bm.material = clay
		body.mesh = bm
		t.add_child(body)
		# The rounded rib down its middle, like the roof's own.
		var rib := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.09
		rm.bottom_radius = 0.09
		rm.height = 0.74
		rm.radial_segments = 8
		rm.rings = 1
		rm.material = clay_light
		rib.mesh = rm
		rib.rotation_degrees = Vector3(0, 0, 90)
		rib.position.y = 0.05
		t.add_child(rib)
		# A dark crack across it: it is already loose.
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.025, 0.08, 0.32)
		cm.material = crack
		c.mesh = cm
		c.position = Vector3(0.12, 0.012, 0.06)
		c.rotation.y = 0.5
		t.add_child(c)
		return holder)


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
	for stud in _studs:
		stud.visible = absf(stud.position.z) < ridge_len * 0.5 - 0.35
	for chev in _chevrons:
		chev.visible = Vector2(absf(chev.position.x) + 0.2, absf(chev.position.z) + 0.5).length() < r - EDGE_MARGIN


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


## Backdrop: a golden sunset over the valley.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("4b6f78"),
		"sky_horizon": Color("f5b36e"),
		"haze": Color("b58a68"),
		"deep": Color("2c2420"),
		"mist": Color("f8dcb8"),
		"mist_shade": Color("b98d78"),
		"tile": TILE,
	}


## Backdrop props: more pagodas, on crags and karst crowns all round, and a
## long temple hall on its own crag.
func build_backdrop(bd: Backdrop) -> void:
	var spots: Array[Vector4] = [Vector4(30, -16, -28, 5), Vector4(-40, -22, -26, 4), Vector4(-54, -28, 10, 3),
		Vector4(52, -30, 6, 3)]
	for spot in spots:
		var top := bd.crag(Vector3(spot.x, spot.y, spot.z), 3.8)
		bd.pagoda(top, Vector3.ZERO, int(spot.w), 1.0)
		bd.bamboo(top, Vector3(2.6, 0, 1.0), 3, 4.0, 0.5)
	for k: Vector4 in [Vector4(-20, -38, -56, 6), Vector4(66, -40, -40, 7)]:
		var crown := bd.karst(Vector3(k.x, k.y, k.z), Backdrop.FLOOR_Y, k.w)
		bd.pagoda(crown, Vector3.ZERO, 3, 1.3)

	var hall := bd.crag(Vector3(-6, -30, -48), 5.0)
	bd.part(hall, BoxMesh.new(), bd.mat(Color("a8281c")), Vector3(0, 0.9, 0)).scale = Vector3(6.0, 1.8, 3.4)
	bd.part(hall, bd.cyl(0.5, 4.6, 1.6, 4), bd.mat(TILE), Vector3(0, 2.5, 0), Vector3(0, PI / 4, 0)).scale = Vector3(1.4, 1.0, 0.8)
	bd.part(hall, BoxMesh.new(), bd.mat(RIDGE_CAP), Vector3(0, 3.35, 0)).scale = Vector3(3.2, 0.15, 0.15)
