extends ArenaView
## Tea House Roof: dark grey-blue tiles laid in courses parallel to the ridge,
## rounded channel tiles running down each slope, a ridge cap along z = 0 with
## a finial at each end, and four upturned eave corners. The roof is drawn
## flat (the rules keep the ground at y = 0); the slope reads from the channel
## tiles, from courses that darken toward the eaves with a pale lip on their
## downhill edge, and from the far slope sitting in shade. Everything is laid out
## again whenever sudden death shrinks the arena, so no tile hangs in the air.

## Tiles stop this far inside the arena radius, where the platform top ends and
## the terracotta eave rim begins.
const TILE_EDGE := 0.94
const COURSE_DEPTH := 0.75   ## one course of tiles, measured down the slope
const COURSE_GAP := 0.07     ## dark grout line between courses
const LIP_DEPTH := 0.1       ## pale downhill edge of each course
const CHANNEL_SPACING := 0.85
const CHANNEL_RADIUS := 0.07
const MIN_PIECE := 0.25      ## shorter pieces at the rim are hidden

const GROUT := Color("1e2530")
const TILE_NEAR := Color("5a6780")
const TILE_EAVE := Color("2c3542")
const CHANNEL := Color("627089")
const FAR_SHADE := 0.28      ## how much darker the slope facing away is
const RIDGE := Color("7a8498")
const RIM := Color("9a4a2e")
const CHARCOAL := Color("23262b")
const GOLD := Color("c9a24a")

var _courses: Array[Dictionary] = []   ## {node, lip, z_in, z_out, side}
var _channels: Array[Dictionary] = []  ## {node, x, side}
var _ridge_cap: MeshInstance3D
var _ridge_roll: MeshInstance3D
var _finials: Array[Node3D] = []
var _eaves: Array[Node3D] = []
var _laid_radius := -1.0
var _mats := {}  ## Color -> StandardMaterial3D, shared between pieces


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = GROUT
	edge.albedo_color = RIM
	var ridge_half := Rules.ROOF_RIDGE_HALF_WIDTH
	var max_tiles := Rules.ARENA_RADIUS * TILE_EDGE

	# Courses: boxes along x, one per course of tiles on each slope.
	var count := ceili((max_tiles - ridge_half) / COURSE_DEPTH)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	for side: float in [1.0, -1.0]:
		for k in count:
			var shade := TILE_NEAR.lerp(TILE_EAVE, float(k) / maxf(1.0, count - 1.0))
			if side < 0.0:
				shade = shade.darkened(FAR_SHADE)
			var course := _mesh(box, shade)
			var lip := _mesh(box, shade.lightened(0.22))
			_courses.append({"node": course, "lip": lip, "side": side,
				"z_in": ridge_half + k * COURSE_DEPTH,
				"z_out": ridge_half + (k + 1) * COURSE_DEPTH - COURSE_GAP})

	# Channel tiles: half-buried rods running down the slope.
	var rod := CylinderMesh.new()
	rod.top_radius = CHANNEL_RADIUS
	rod.bottom_radius = CHANNEL_RADIUS
	rod.height = 1.0
	rod.radial_segments = 10
	rod.rings = 1
	var lanes := floori(max_tiles / CHANNEL_SPACING)
	for side: float in [1.0, -1.0]:
		for i in range(-lanes, lanes + 1):
			var ch := _mesh(rod, CHANNEL if side > 0.0 else CHANNEL.darkened(FAR_SHADE))
			ch.rotation_degrees.x = 90.0
			_channels.append({"node": ch, "x": i * CHANNEL_SPACING, "side": side})

	# Ridge cap: a flat band as wide as the flat strip, with a rounded roll on top.
	_ridge_cap = _mesh(box, RIDGE.darkened(0.15))
	var roll := CylinderMesh.new()
	roll.top_radius = 0.16
	roll.bottom_radius = 0.16
	roll.height = 1.0
	roll.radial_segments = 16
	_ridge_roll = _mesh(roll, RIDGE)
	_ridge_roll.rotation_degrees.z = 90.0

	for side: float in [1.0, -1.0]:
		_finials.append(_build_finial(side))
	for deg: float in [45.0, 135.0, 225.0, 315.0]:
		_eaves.append(_build_eave_corner(deg_to_rad(deg)))

	_lay_out(Rules.ARENA_RADIUS)


func update_view(_hazard: Hazard, _fight_time: float, arena_radius: float, _delta: float) -> void:
	if absf(arena_radius - _laid_radius) > 0.005:
		_lay_out(arena_radius)


## Fits every piece inside the current radius.
func _lay_out(radius: float) -> void:
	_laid_radius = radius
	var tiles := radius * TILE_EDGE
	var ridge_half := Rules.ROOF_RIDGE_HALF_WIDTH

	for c in _courses:
		var node: MeshInstance3D = c["node"]
		var z_in: float = c["z_in"]
		var z_out := minf(float(c["z_out"]), tiles)
		var half := _chord(tiles, z_out)
		if z_out - z_in < 0.1 or half < MIN_PIECE:
			# The outermost sliver: use its middle so it still meets the rim.
			half = _chord(tiles, (z_in + z_out) * 0.5) * 0.92
		var side: float = c["side"]
		node.visible = z_out - z_in >= 0.1 and half >= MIN_PIECE
		node.scale = Vector3(half * 2.0, 0.014, z_out - z_in)
		node.position = Vector3(0, 0.022, side * (z_in + z_out) * 0.5)
		var lip: MeshInstance3D = c["lip"]
		lip.visible = node.visible
		lip.scale = Vector3(half * 2.0, 0.02, LIP_DEPTH)
		lip.position = Vector3(0, 0.025, side * (z_out - LIP_DEPTH * 0.5))

	for c in _channels:
		var node: MeshInstance3D = c["node"]
		var x: float = c["x"]
		var z_out := _chord(tiles, x)
		var length := z_out - ridge_half
		node.visible = absf(x) < tiles and length >= MIN_PIECE
		# Rotated 90 degrees about x: local y runs along z, local z is height.
		node.scale = Vector3(1.0, maxf(length, 0.01), 0.55)
		node.position = Vector3(x, 0.018, float(c["side"]) * (ridge_half + z_out) * 0.5)

	_ridge_cap.scale = Vector3(tiles * 2.0, 0.05, ridge_half * 2.0)
	_ridge_cap.position = Vector3(0, 0.025, 0)
	# Rotated 90 degrees about z: local y runs along x, local x is height.
	_ridge_roll.scale = Vector3(0.45, tiles * 2.0 - 0.6, 1.0)
	_ridge_roll.position = Vector3(0, 0.03, 0)

	for i in _finials.size():
		var side := 1.0 if i == 0 else -1.0
		_finials[i].position = Vector3(side * (tiles - 0.15), 0, 0)

	for i in _eaves.size():
		var ang := deg_to_rad(45.0 + 90.0 * i)
		_eaves[i].position = Vector3(cos(ang), 0, sin(ang)) * (radius - 0.05)


## Half-length of the chord at distance d from the centre of a disc.
func _chord(radius: float, d: float) -> float:
	return sqrt(maxf(0.0, radius * radius - d * d))


## Onigawara: a charcoal block at the end of the ridge, with a rolled crest.
func _build_finial(side: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var block := BoxMesh.new()
	block.size = Vector3(0.28, 0.5, 0.9)
	var b := _mesh(block, CHARCOAL, root)
	b.position.y = 0.25
	var crest := CylinderMesh.new()
	crest.top_radius = 0.22
	crest.bottom_radius = 0.22
	crest.height = 0.3
	var c := _mesh(crest, CHARCOAL, root)
	c.rotation_degrees.z = 90.0
	c.position.y = 0.55
	var disc := CylinderMesh.new()
	disc.top_radius = 0.13
	disc.bottom_radius = 0.13
	disc.height = 0.04
	var d := _mesh(disc, GOLD, root)
	d.rotation_degrees.z = 90.0
	d.position = Vector3(side * 0.17, 0.55, 0)
	# Little horns at the top corners, curling outward.
	var horn := CylinderMesh.new()
	horn.top_radius = 0.015
	horn.bottom_radius = 0.07
	horn.height = 0.4
	for z: float in [0.38, -0.38]:
		var h := _mesh(horn, CHARCOAL, root)
		h.position = Vector3(0, 0.62, z)
		h.rotation = Vector3(signf(z) * deg_to_rad(35.0), 0, 0)
	return root


## An upturned eave corner: a tapering horn that sweeps out over the rim and
## curls up, with a small gold wind bell hanging under it.
func _build_eave_corner(ang: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	# Local +x points outward from the centre.
	root.rotation.y = -ang
	var base := BoxMesh.new()
	base.size = Vector3(0.8, 0.14, 0.4)
	var b := _mesh(base, CHARCOAL, root)
	b.position = Vector3(0.0, 0.04, 0)
	# Segments: (tilt from vertical in degrees, length, base radius, tip radius).
	var segments := [[78.0, 0.55, 0.2, 0.15], [58.0, 0.4, 0.15, 0.1], [28.0, 0.35, 0.1, 0.035]]
	var at := Vector3(0.3, 0.06, 0)
	var bell_at := Vector3.ZERO
	for seg: Array in segments:
		var tilt := deg_to_rad(float(seg[0]))
		var length := float(seg[1])
		var axis := Vector3(sin(tilt), cos(tilt), 0)
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = float(seg[2])
		cyl.top_radius = float(seg[3])
		cyl.height = length
		var piece := _mesh(cyl, CHARCOAL, root)
		piece.rotation.z = -tilt
		piece.position = at + axis * length * 0.5
		at += axis * length
		if bell_at == Vector3.ZERO:
			bell_at = at
		var joint := SphereMesh.new()
		joint.radius = float(seg[3])
		joint.height = float(seg[3]) * 2.0
		_mesh(joint, CHARCOAL, root).position = at
	var cord := CylinderMesh.new()
	cord.top_radius = 0.012
	cord.bottom_radius = 0.012
	cord.height = 0.22
	_mesh(cord, CHARCOAL, root).position = bell_at + Vector3(0, -0.11, 0)
	var bell := SphereMesh.new()
	bell.radius = 0.09
	bell.height = 0.15
	_mesh(bell, GOLD, root).position = bell_at + Vector3(0, -0.27, 0)
	return root


func _mesh(mesh: Mesh, color: Color, parent: Node3D = self) -> MeshInstance3D:
	if not _mats.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.75
		_mats[color] = mat
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mats[color]
	parent.add_child(m)
	return m
