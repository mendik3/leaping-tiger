extends ArenaView
## The Drifting Junk, the Giant Octopus's arena in Boss Rush: the round deck of
## a Chinese fishing junk on a misty grey-green sea. Planks run bow (+z, toward
## the camera) to stern (-z, where the octopus clings); a tarred hull reaches
## past the round deck into a pointed bow and a raised stern below the rail,
## so it reads as a ship while the playable deck stays the sim's disc. A low
## rail runs round the rim (placed at the current radius every frame, so the
## Crumbling rim shows), and the mast stands in the middle with a battened
## red-ochre sail set fore and aft, edge-on to the camera so it hides as
## little as it can.
##
## The whole ship leans with the synced deck tilt (JunkDeck.tilt, pointing at
## the low side; Rules.JUNK_TILT_MAX_DEG at full), smoothed; the client draws
## fighters on the slope through Hazard.ground_height(), and the camera stays
## level. Sea water sloshes in white along the low rail while it leans.
##
## Modelled pieces load from assets/arenas/junk_deck/ when present (deck.glb:
## the deck, hull and rail, bow +Z, built at the full radius in metres, its rim
## two rings of sectors, rim_1_xx and rim_2_xx, that drop away as the Crumbling
## rim takes them; mast.glb: the mast and sail) and replace their primitive
## stand-ins; without them everything here is primitives.

const PIECES := "res://assets/arenas/junk_deck/%s.glb"
const SEA_Y := -1.4
const RAIL_HEIGHT := 0.55
const RAIL_POSTS := 40
const PLANKS := 21
const WOOD := [Color("8b6a45"), Color("7e5f3d"), Color("96744c"), Color("86653f")]
const TAR := Color("2f2620")
const SAIL := Color("b4532f")
const SAIL_DARK := Color("7a3a24")
const BATTENS := 7

var _ship: Node3D        ## leans with the tilt; origin = arena centre at deck level
var _scaled: Node3D      ## child of _ship, scaled to the arena radius (deck, hull)
var _fallback: Node3D    ## child of _scaled: the primitive hull and planks, bow +z
## deck.glb's rim sectors and the radius each starts at (it shows while the
## deck reaches past it).
var _rim_sectors: Array[Node3D] = []
var _rim_inner := PackedFloat32Array()
var _rail: Node3D        ## child of _ship, posts placed at the current radius
var _posts: Array[Node3D] = []
var _rail_bars: Array[MeshInstance3D] = []
const FOAM := 9
## Half the arc of the low rail the foam washes over (radians).
const FOAM_ARC := 0.75
var _foam: Array[MeshInstance3D] = []
var _slosh_mat: StandardMaterial3D
var _sea: MeshInstance3D
var _shown := Vector2.ZERO
var _time := 0.0
var _radius := 15.0


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_radius = float(Rules.boss_of_arena("junk_deck").get("radius", 15.0))
	# The client's platform disc is hidden: the ship is the floor.
	for m: StandardMaterial3D in [top, edge]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0, 0, 0, 0)

	_sea = MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 70.0
	sm.bottom_radius = 70.0
	sm.height = 0.1
	sm.radial_segments = 48
	var sea_mat := _mat(Color("2a4a48"), 0.8)
	sea_mat.metallic = 0.2
	sm.material = sea_mat
	_sea.mesh = sm
	_sea.position.y = SEA_Y
	add_child(_sea)

	_ship = Node3D.new()
	add_child(_ship)
	_scaled = Node3D.new()
	_ship.add_child(_scaled)
	_rail = Node3D.new()
	_ship.add_child(_rail)

	var deck := _piece("deck")
	if deck != null:
		_ship.add_child(deck)  # modelled at the full radius, in metres
		_find_rim(deck)
	else:
		# The primitives are built bow +x; turned so the bow points +z.
		_fallback = Node3D.new()
		_fallback.rotation.y = -PI * 0.5
		_scaled.add_child(_fallback)
		_build_hull()
		_build_planks()
		_build_rail()
	var mast := _piece("mast")
	_ship.add_child(mast if mast != null else _build_mast())

	# White water washing in over the low rail while the deck leans: flat
	# foam blobs placed along the low side's arc every frame.
	_slosh_mat = _mat(Color(0.9, 0.96, 1.0, 0.0), 0.0)
	_slosh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slosh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 12
	blob.rings = 6
	blob.material = _slosh_mat
	for i in FOAM:
		var f := MeshInstance3D.new()
		f.mesh = blob
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ship.add_child(f)
		_foam.append(f)


## deck.glb's rim sectors, rim_<ring>_<sector>: ring 1 from
## OCTOPUS_FLOOR's last step to the next, ring 2 from there to the rail.
func _find_rim(deck: Node3D) -> void:
	var floors := Rules.OCTOPUS_FLOOR
	for n: Node in deck.find_children("rim_*", "Node3D", true, false):
		var parts := String(n.name).split("_")
		if parts.size() < 3 or not parts[1].is_valid_int():
			continue
		var ring := int(parts[1])
		var from := floors.size() - ring  # ring 1 starts at the smallest floor
		if from < 0 or from >= floors.size():
			continue
		_rim_sectors.append(n as Node3D)
		_rim_inner.append(floors[from])


## A modelled piece from assets/arenas/junk_deck/, or null.
func _piece(id: String) -> Node3D:
	var path := PIECES % id
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


## The tarred hull under the round deck (unit radius), reaching out past it
## into a pointed bow (+x) and a raised stern (-x), all below the rail.
func _build_hull() -> void:
	var tar := _mat(TAR, 0.1)
	var side := _mat(Color("5a3a26"), 0.0)
	var under := MeshInstance3D.new()
	var um := CylinderMesh.new()
	um.top_radius = 1.0
	um.bottom_radius = 0.82
	um.height = 0.5
	um.radial_segments = 64
	um.material = tar
	under.mesh = um
	under.position.y = -0.29
	_fallback.add_child(under)
	# The long hull: an ellipse 1.45 radii bow to stern, lower than the deck.
	var hull := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 1.0
	hm.bottom_radius = 0.7
	hm.height = 0.9
	hm.radial_segments = 64
	hm.material = side
	hull.mesh = hm
	hull.scale = Vector3(1.3, 1.0, 0.86)
	hull.position.y = -0.78
	_fallback.add_child(hull)
	# Bow: a wedge reaching forward, its stem post rising a little.
	var bow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.7, 0.45, 0.25)
	prism.material = tar
	bow.mesh = prism
	bow.rotation = Vector3(PI * 0.5, 0.0, -PI * 0.5)
	bow.position = Vector3(1.42, -0.45, 0.0)
	_fallback.add_child(bow)
	# Stern: the high transom of a junk, a broad dark block with a red band.
	var stern := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.55, 0.9)
	bm.material = side
	stern.mesh = bm
	stern.position = Vector3(-1.2, -0.38, 0.0)
	_fallback.add_child(stern)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.24, 0.07, 0.92)
	bb.material = _mat(Color("9c2f22"), 0.2)
	band.mesh = bb
	band.position = Vector3(-1.2, -0.2, 0.0)
	_fallback.add_child(band)
	# A painted eye on each side of the bow, as junks have.
	for z: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.05
		em.height = 0.1
		em.material = _mat(Color("f2e9d2"), 0.3)
		eye.mesh = em
		eye.scale = Vector3(1.0, 0.6, 0.15)
		eye.position = Vector3(1.12, -0.42, z * 0.44)
		_fallback.add_child(eye)


## Planks running bow to stern, cut to the circle (unit radius).
func _build_planks() -> void:
	var w := 2.0 / PLANKS
	for i in PLANKS:
		var z := -1.0 + w * (i + 0.5)
		var len := 2.0 * sqrt(maxf(0.0, 1.0 - z * z)) * 0.99
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(len, 0.08, w * 0.92)
		bm.material = _mat(WOOD[i % WOOD.size()], 0.0)
		plank.mesh = bm
		plank.position = Vector3(0.0, -0.04, z)
		_fallback.add_child(plank)
	# Dark seams across the planks every so often (butt joints), and a hatch.
	var seam := _mat(Color("4a3523"), 0.0)
	for x: float in [-0.62, -0.2, 0.3, 0.7]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.012, 0.082, 2.0 * sqrt(maxf(0.0, 1.0 - x * x)) * 0.98)
		lm.material = seam
		line.mesh = lm
		line.position = Vector3(x, -0.04, 0.0)
		_fallback.add_child(line)
	var hatch := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.16, 0.085, 0.2)
	hm.material = _mat(Color("6a4c30"), 0.0)
	hatch.mesh = hm
	hatch.position = Vector3(0.45, -0.04, 0.0)
	_fallback.add_child(hatch)


## A low rail: posts round the rim and a bar between each pair, placed every
## frame at the current radius.
func _build_rail() -> void:
	var wood := _mat(Color("5b3b23"), 0.15)
	var red := _mat(Color("9c2f22"), 0.2)
	for i in RAIL_POSTS:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.12, RAIL_HEIGHT, 0.12)
		pm.material = red if i % 5 == 0 else wood
		post.mesh = pm
		_rail.add_child(post)
		_posts.append(post)
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.07, 0.1)
		bm.material = wood
		bar.mesh = bm
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rail.add_child(bar)
		_rail_bars.append(bar)
	_place_rail(_radius)


func _place_rail(r: float) -> void:
	var n := _posts.size()
	for i in n:
		var a := TAU * float(i) / float(n)
		var b := TAU * float(i + 1) / float(n)
		var p := Vector3(cos(a), 0.0, sin(a)) * (r - 0.06)
		var q := Vector3(cos(b), 0.0, sin(b)) * (r - 0.06)
		_posts[i].position = p + Vector3.UP * RAIL_HEIGHT * 0.5
		var bar := _rail_bars[i]
		var mid := (p + q) * 0.5
		bar.position = mid + Vector3.UP * (RAIL_HEIGHT - 0.04)
		bar.scale = Vector3(p.distance_to(q), 1.0, 1.0)
		bar.rotation.y = -atan2(q.z - p.z, q.x - p.x)


## The mast (its solid footprint is Rules.JUNK_MAST_RADIUS) with a coil of rope
## round its foot, and a battened junk sail set fore and aft (in the y-z
## plane), high up, edge-on to the camera.
func _build_mast() -> Node3D:
	var root := Node3D.new()
	var wood := _mat(Color("6b4a2c"), 0.1)
	var step := MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = Rules.JUNK_MAST_RADIUS * 0.9
	stm.bottom_radius = Rules.JUNK_MAST_RADIUS
	stm.height = 0.35
	stm.radial_segments = 20
	stm.material = _mat(Color("a8915f"), 0.0)  # coiled rope
	step.mesh = stm
	step.position.y = 0.17
	root.add_child(step)
	var coil := MeshInstance3D.new()
	var cm := TorusMesh.new()
	cm.inner_radius = Rules.JUNK_MAST_RADIUS * 0.75
	cm.outer_radius = Rules.JUNK_MAST_RADIUS
	cm.material = _mat(Color("8c7448"), 0.0)
	coil.mesh = cm
	coil.position.y = 0.36
	root.add_child(coil)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.16
	pm.bottom_radius = 0.3
	pm.height = Rules.JUNK_MAST_HEIGHT
	pm.radial_segments = 14
	pm.material = wood
	pole.mesh = pm
	pole.position.y = Rules.JUNK_MAST_HEIGHT * 0.5
	root.add_child(pole)
	# The sail: panels between battens, wider toward the foot, in the y-z plane.
	var sail_mat := _mat(SAIL, 0.0)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := _mat(SAIL_DARK, 0.0)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var batten_mat := _mat(Color("3a2a1c"), 0.1)
	var foot := 3.6
	var head := Rules.JUNK_MAST_HEIGHT - 0.6
	var panel_h := (head - foot) / float(BATTENS)
	for k in BATTENS:
		var y := foot + panel_h * (float(k) + 0.5)
		var width := lerpf(4.6, 2.6, float(k) / float(BATTENS - 1))
		var panel := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width, panel_h * 0.96)
		qm.material = sail_mat if k % 2 == 0 else dark
		panel.mesh = qm
		panel.rotation.y = PI * 0.5  # in the y-z plane
		panel.position = Vector3(0.0, y, -0.35)  # set just aft of the mast
		root.add_child(panel)
		var batten := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.05
		bm.bottom_radius = 0.05
		bm.height = width + 0.3
		bm.radial_segments = 6
		bm.material = batten_mat
		batten.mesh = bm
		batten.rotation.x = PI * 0.5
		batten.position = Vector3(0.0, y - panel_h * 0.5, -0.35)
		root.add_child(batten)
	# A pennant at the masthead.
	var flag := MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(1.2, 0.35)
	var fmat := _mat(Color("e0b13a"), 0.0)
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.material = fmat
	flag.mesh = fm
	flag.rotation.y = PI * 0.5
	flag.position = Vector3(0.0, Rules.JUNK_MAST_HEIGHT - 0.2, 0.6)
	flag.name = "Pennant"
	root.add_child(flag)
	return root


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var a := hazard.to_array()
	var tilt := Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	_shown = _shown.lerp(tilt, 1.0 - exp(-10.0 * delta))
	var amount := _shown.length()
	# A gentle roll on the swell, only drawn, on top of the sim's tilt.
	var swell := Vector2(sin(_time * 0.7), sin(_time * 0.45 + 1.0)) * 0.012
	var lean := _shown + swell
	var lean_amount := lean.length()
	if lean_amount > 0.0001:
		var low := lean / lean_amount
		# Turning about (low.y, 0, -low.x) lowers the rail toward low; the
		# same slope as JunkDeck.ground_height(), so fighters stand on it.
		_ship.basis = Basis(Vector3(low.y, 0.0, -low.x), deg_to_rad(lean_amount * Rules.JUNK_TILT_MAX_DEG))
	else:
		_ship.basis = Basis.IDENTITY
	_scaled.scale = Vector3(arena_radius, 1.0, arena_radius)
	if not _posts.is_empty() and absf(arena_radius - _radius) > 0.001:
		_place_rail(arena_radius)
	for i in _rim_sectors.size():
		_rim_sectors[i].visible = arena_radius > _rim_inner[i] + 0.01
	_radius = arena_radius
	# Slosh: foam washing in over the low rail, more and further the steeper.
	var wash := clampf((amount - Rules.JUNK_GRIP) / (1.0 - Rules.JUNK_GRIP), 0.0, 1.0)
	_slosh_mat.albedo_color.a = 0.6 * wash
	var centre := _shown.angle() if amount > 0.0001 else 0.0
	for i in _foam.size():
		var f := _foam[i]
		f.visible = wash > 0.0
		if not f.visible:
			continue
		var k := float(i) / float(_foam.size() - 1) * 2.0 - 1.0  # -1..1 along the arc
		var ang := centre + k * FOAM_ARC
		var reach := (0.6 + 0.9 * wash) * (1.0 - absf(k) * 0.6) * (0.85 + 0.15 * sin(_time * 3.0 + i * 1.7))
		var d := Vector3(cos(ang), 0.0, sin(ang))
		f.position = d * (arena_radius - reach * 0.6) + Vector3.UP * 0.02
		f.basis = Basis(Vector3.UP, -ang) * Basis.from_scale(Vector3(reach, 0.04, 1.1))
	_sea.position.y = SEA_Y + sin(fight_time * 0.9) * 0.06


func _mat(c: Color, rough_less: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0 - rough_less
	return m


## Backdrop: a misty grey-green sea at morning; the junk has its own water, so
## the valley below is hidden.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("4d6b72"),
		"sky_horizon": Color("c9d2c4"),
		"haze": Color("8a9a94"),
		"deep": Color("1c2c2c"),
		"mist": Color("c4cfc8"),
		"mist_shade": Color("6f807c"),
		"karst": Color("55605c"),
		"karst_top": Color("3d4f44"),
		"depths": false,
	}


## Backdrop props: sea stacks in the mist, a couple of far-off junks with
## their sails, and low mist rolling on the water.
func build_backdrop(bd: Backdrop) -> void:
	var stacks: Array[Vector3] = [Vector3(-22, 4.0, -14), Vector3(24, 5.0, -9), Vector3(-26, 3.0, 8),
		Vector3(21, 3.5, 13), Vector3(-6, 4.0, -26)]
	for p in stacks:
		bd.karst(Vector3(p.x, SEA_Y + p.y, p.z), SEA_Y - 1.0, bd.rand(2.4, 3.6))
	var drift := Node3D.new()
	bd.layer.add_child(drift)
	bd.orbit(drift, 0.01)
	var hull := bd.mat(Color("3a2c22"))
	var sail := bd.mat(Color("9a5a3a"))
	for spot: Vector3 in [Vector3(-30, 0, -6), Vector3(14, 0, -30)]:
		var junk := Node3D.new()
		junk.position = Vector3(spot.x, SEA_Y, spot.z)
		drift.add_child(junk)
		bd.bob(junk, 0.1, bd.rand(0.5, 0.8))
		bd.part(junk, BoxMesh.new(), hull, Vector3(0, 0.3, 0)).scale = Vector3(4.0, 0.8, 1.4)
		bd.part(junk, bd.cyl(0.08, 0.1, 4.0, 6), hull, Vector3(0, 2.2, 0))
		bd.part(junk, BoxMesh.new(), sail, Vector3(0, 2.6, 0)).scale = Vector3(2.2, 2.6, 0.05)
	bd.noise_sheet(Vector3(0, SEA_Y + 0.4, 0), 120.0, Color("dfe6e0"), bd.colour("mist"),
		0.35, 0.35, Vector2(0.5, 0.15))
