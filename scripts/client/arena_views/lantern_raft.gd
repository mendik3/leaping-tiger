extends ArenaView
## Lantern Raft: a round deck of planks on dark water, paper lanterns on posts
## around the rim. The deck leans by the synced tilt, smoothed, and only a
## little: in the rules fighters stand at y = 0, so a steep visual lean would
## sink or float their feet. The hanging lanterns swing much further, so the
## lean still reads at a glance.

const DECK_TILT_DEG := 0.35       ## visual lean of the deck at full tilt
const LANTERN_SWING_DEG := 16.0   ## how far the lanterns swing at full tilt
const SMOOTH := 4.0               ## 1/s, how fast the view follows the synced tilt
const PLANK_WIDTH := 0.85
const PLANK_GAP := 0.07
const PLANK_THICK := 0.3   ## deep, so a lowered side never shows a gap
## Plank tops sit a little above the client's disc (0.015), which is tinted as
## shallow water: the low side of a leaning deck dips under it and looks awash.
const DECK_TOP := 0.05
const LANTERNS := 6
const POST_HEIGHT := 1.5
const RIM_INSET := 0.2

var _tilt := Vector2.ZERO          ## smoothed tilt shown on screen
var _time := 0.0
var _deck: Node3D                  ## leans; holds the planks and the posts
var _planks: Node3D                ## scaled with the arena radius
var _posts: Array[Node3D] = []
var _lanterns: Array[Node3D] = []  ## pivots at each post's arm, swing freely
var _glows: Array[MeshInstance3D] = []
var _ripple: MeshInstance3D
var _ripple_mat: StandardMaterial3D
var _water: MeshInstance3D


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	# The client's flat top disc is the waterline the deck floats in; its edge
	# is the raft's wet underside.
	top.albedo_color = Color("2b5f80")
	edge.albedo_color = Color("1d3346")

	_water = MeshInstance3D.new()
	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = 40.0
	water_mesh.bottom_radius = 40.0
	water_mesh.height = 0.02
	water_mesh.radial_segments = 64
	water_mesh.material = _flat(Color("163d57"))
	_water.mesh = water_mesh
	_water.position.y = -0.35
	add_child(_water)

	_ripple = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.97
	ring.outer_radius = 1.0
	ring.rings = 64
	_ripple_mat = _flat(Color(0.6, 0.8, 0.95, 0.35))
	_ripple_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ripple_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material = _ripple_mat
	_ripple.mesh = ring
	_ripple.position.y = -0.32
	add_child(_ripple)

	_deck = Node3D.new()
	add_child(_deck)
	_planks = Node3D.new()
	_deck.add_child(_planks)
	_build_planks()

	var post_mat := _flat(Color("5a3b24"))
	var paper := _flat(Color("ff9a3c"))
	paper.emission_enabled = true
	paper.emission = Color("ff7a1a")
	paper.emission_energy_multiplier = 1.6
	var cap_mat := _flat(Color("3a2416"))
	for i in LANTERNS:
		var post := Node3D.new()
		_deck.add_child(post)
		_posts.append(post)
		var pole := _cylinder(0.06, POST_HEIGHT, post_mat)
		pole.position.y = POST_HEIGHT * 0.5
		post.add_child(pole)
		var arm := _box(Vector3(0.05, 0.05, 0.5), post_mat)
		arm.position = Vector3(0, POST_HEIGHT - 0.03, 0.22)
		post.add_child(arm)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, POST_HEIGHT - 0.05, 0.42)
		post.add_child(pivot)
		_lanterns.append(pivot)
		var cord := _cylinder(0.01, 0.18, cap_mat)
		cord.position.y = -0.09
		pivot.add_child(cord)
		var glow := MeshInstance3D.new()
		var body := SphereMesh.new()
		body.radius = 0.21
		body.height = 0.48
		body.material = paper.duplicate()
		glow.mesh = body
		glow.position.y = -0.42
		pivot.add_child(glow)
		_glows.append(glow)
		var cap := _cylinder(0.08, 0.04, cap_mat)
		cap.position.y = -0.18
		pivot.add_child(cap)
	_place_posts(Rules.ARENA_RADIUS)


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var synced := Vector2.ZERO
	var a := hazard.to_array()
	if a.size() >= 2:
		synced = Vector2(float(a[0]), float(a[1]))
	_tilt = _tilt.lerp(synced, 1.0 - exp(-SMOOTH * delta))

	# Downhill along +x lowers the +x side: a negative turn about z. Downhill
	# along +z lowers the +z side: a positive turn about x.
	var lean := deg_to_rad(DECK_TILT_DEG)
	_deck.rotation = Vector3(_tilt.y * lean, 0.0, -_tilt.x * lean)

	var s := arena_radius / Rules.ARENA_RADIUS
	_planks.scale = Vector3(s, 1.0, s)
	_place_posts(arena_radius)

	# Lanterns hang toward the low side (in the deck's frame, the pivot is
	# already turned by the deck's own lean) and bob a little on the swell.
	var swing := deg_to_rad(LANTERN_SWING_DEG)
	for i in _lanterns.size():
		var post := _posts[i]
		var bob := sin(_time * 1.7 + float(i) * 1.3) * 0.04
		# Rotate the tilt into the post's own frame (posts face outward).
		var local := _tilt.rotated(post.rotation.y)
		_lanterns[i].rotation = Vector3(-local.y * swing + bob, 0.0, local.x * swing + bob * 0.5)
		var flicker := 1.4 + 0.25 * sin(_time * 9.0 + float(i) * 2.1)
		((_glows[i].mesh as SphereMesh).material as StandardMaterial3D).emission_energy_multiplier = flicker

	var pulse := fmod(_time * 0.35, 1.0)
	var r := arena_radius + 0.3 + pulse * 2.5
	_ripple.scale = Vector3(r, 1.0, r)
	_ripple_mat.albedo_color.a = 0.35 * (1.0 - pulse) * (0.6 + 0.4 * minf(1.0, synced.length() * 2.0))


## Strips of plank across the disc, each as long as the disc is wide there.
func _build_planks() -> void:
	var R := Rules.ARENA_RADIUS * 0.97
	var mats: Array[StandardMaterial3D] = [_flat(Color("a8794a")), _flat(Color("9b6d40")), _flat(Color("b5875a"))]
	var n := int(ceil(2.0 * R / PLANK_WIDTH))
	for i in n:
		var x := -R + PLANK_WIDTH * (float(i) + 0.5)
		var edge_x := absf(x) + PLANK_WIDTH * 0.5 - PLANK_GAP
		var half := sqrt(maxf(0.0, R * R - minf(edge_x, R) * minf(edge_x, R)))
		if half < 0.3:
			continue
		var plank := _box(Vector3(PLANK_WIDTH - PLANK_GAP, PLANK_THICK, half * 2.0), mats[i % mats.size()])
		plank.position = Vector3(x, DECK_TOP - PLANK_THICK * 0.5, 0.0)
		_planks.add_child(plank)
	# Two cross battens hint at the raft's lashings.
	for z: float in [-R * 0.45, R * 0.45]:
		var half := sqrt(R * R - z * z)
		var batten := _box(Vector3(half * 2.0, 0.012, 0.18), _flat(Color("6e4a2c")))
		batten.position = Vector3(0, DECK_TOP - 0.004, z)
		_planks.add_child(batten)


## Posts stand just inside the rim, so sudden death pulls them in with it.
func _place_posts(arena_radius: float) -> void:
	var r := maxf(0.5, arena_radius - RIM_INSET)
	for i in _posts.size():
		var ang := TAU * (float(i) + 0.5) / float(_posts.size())
		var post := _posts[i]
		post.position = Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		# The arm points outward, over the water.
		post.rotation.y = atan2(cos(ang), sin(ang))


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _box(size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	return mi


func _cylinder(radius: float, height: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.material = mat
	mi.mesh = cm
	return mi
