extends ArenaView
## Lantern Raft: a plank raft lit by paper lanterns, floating on dark water. The
## raft leans with the synced tilt (hazard.to_array() = [x, z], pointing at the
## low side) and its lanterns swing toward the low side.
##
## The client's platform disc is made invisible; this view draws its own deck
## and scales it to the arena radius every frame, so sudden death still shrinks
## what players see.

const PLANKS := 17
const LANTERNS := 8
const WATER_Y := -0.75
const WOOD := [Color("8a6239"), Color("7b5531"), Color("94693f")]
const LANTERN_COLOURS := [Color("ff5a3c"), Color("ffb347")]

var _deck: Node3D        ## leans with the tilt; origin = arena centre at deck level
var _scaled: Node3D      ## child of _deck, scaled to the arena radius
var _water: MeshInstance3D
var _ripples: Array[MeshInstance3D] = []
var _posts: Array[Node3D] = []
var _lamps: Array[Node3D] = []  ## swing pivots under each post's arm
var _shown := Vector2.ZERO      ## smoothed tilt, so 30 Hz snapshots look fluid


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	for m: StandardMaterial3D in [top, edge]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0, 0, 0, 0)

	_water = MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 45.0
	wm.bottom_radius = 45.0
	wm.height = 0.1
	wm.radial_segments = 48
	var water_mat := _mat(Color("17394c"), 0.85)  # glossy, so it mirrors the night sky
	water_mat.metallic = 0.25
	wm.material = water_mat
	_water.mesh = wm
	_water.position.y = WATER_Y
	add_child(_water)
	for i in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.97
		tm.outer_radius = 1.0
		tm.rings = 48
		var rmat := _mat(Color(0.55, 0.75, 0.85, 0.35), 0.0)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.material = rmat
		ring.mesh = tm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_ripples.append(ring)

	_deck = Node3D.new()
	add_child(_deck)
	_scaled = Node3D.new()
	_deck.add_child(_scaled)

	# Hull: a dark tarred rim under the planks.
	var hull := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 1.0
	hm.bottom_radius = 0.93
	hm.height = 0.4
	hm.radial_segments = 64
	hm.material = _mat(Color("5a3d26"), 0.0)
	hull.mesh = hm
	hull.position.y = -0.24
	_scaled.add_child(hull)

	# Planks running front to back, cut to the circle (unit-radius space).
	var w := 2.0 / PLANKS
	for i in PLANKS:
		var x := -1.0 + w * (i + 0.5)
		var len := 2.0 * sqrt(maxf(0.0, 1.0 - x * x)) * 0.985
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 0.9, 0.08, len)
		bm.material = _mat(WOOD[i % WOOD.size()], 0.0)
		plank.mesh = bm
		plank.position = Vector3(x, -0.04, 0.0)
		_scaled.add_child(plank)
	# Lantern posts round the rim, placed each frame at the current radius.
	for i in LANTERNS:
		var post := Node3D.new()
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.05
		pm.bottom_radius = 0.07
		pm.height = 1.7
		pm.material = _mat(Color("2e1f14"), 0.0)
		pole.mesh = pm
		pole.position.y = 0.85
		post.add_child(pole)
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.05, 0.05, 0.45)
		am.material = pm.material
		arm.mesh = am
		arm.position = Vector3(0, 1.66, 0.2)
		post.add_child(arm)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 1.64, 0.4)
		post.add_child(pivot)
		var colour: Color = LANTERN_COLOURS[i % LANTERN_COLOURS.size()]
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.46
		var lm := _mat(colour, 0.0)
		lm.emission_enabled = true
		lm.emission = colour
		lm.emission_energy_multiplier = 2.2
		sm.material = lm
		lamp.mesh = sm
		lamp.position.y = -0.3
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(lamp)
		if i % 2 == 0:
			var light := OmniLight3D.new()
			light.light_color = colour
			light.light_energy = 1.2
			light.omni_range = 4.5
			light.position.y = -0.3
			pivot.add_child(light)
		_deck.add_child(post)
		_posts.append(post)
		_lamps.append(pivot)


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	var a := hazard.to_array()
	var tilt := Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	_shown = _shown.lerp(tilt, 1.0 - exp(-8.0 * delta))
	var lean := deg_to_rad(Rules.RAFT_VIEW_TILT_DEG)
	# Low side toward +x: roll about z the negative way; toward +z: about x positively.
	_deck.rotation = Vector3(_shown.y * lean, 0.0, -_shown.x * lean)
	_scaled.scale = Vector3(arena_radius, 1.0, arena_radius)

	var t := fight_time
	_water.position.y = WATER_Y + sin(t * 1.3) * 0.04
	for i in _ripples.size():
		var k := fmod(t * 0.25 + float(i) / _ripples.size(), 1.0)
		var ring := _ripples[i]
		var r := arena_radius * (1.03 + k * 0.35)
		ring.scale = Vector3(r, 1.0, r)
		ring.position.y = _water.position.y + 0.06
		(((ring.mesh as TorusMesh).material) as StandardMaterial3D).albedo_color.a = 0.35 * (1.0 - k)

	for i in _posts.size():
		var ang := TAU * (float(i) + 0.5) / _posts.size()
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var post := _posts[i]
		post.position = dir * arena_radius * 0.97
		# Arm points inward over the deck edge.
		post.rotation.y = atan2(-dir.x, -dir.z)
		# Lanterns hang toward the low side, plus a little bob of their own.
		var swing := _shown * 0.5 + Vector2(sin(t * 2.1 + i), cos(t * 1.7 + i * 1.3)) * 0.04
		var pivot := _lamps[i]
		# Global, so the lantern hangs from the leaning deck. Outside the scene
		# tree (the view-build test) global transforms are unavailable.
		if pivot.is_inside_tree():
			pivot.global_rotation = Vector3(swing.y, 0.0, -swing.x)


func _mat(c: Color, rough_less: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0 - rough_less
	return m


## Backdrop: a deep blue night. The raft has its own water, so the cloud
## depths are hidden.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("0b1230"),
		"sky_horizon": Color("3b4a7a"),
		"haze": Color("1f2d4a"),
		"deep": Color("0a1020"),
		"cloud": Color("3a4670"),
		"cloud_shade": Color("1a2240"),
		"mist": Color("56658f"),
		"rock": Color("1d2330"),
		"rock_top": Color("2a3a35"),
		"depths": false,
	}


## Backdrop props: paper lanterns drifting on the water round the raft, each
## with its glow reflected below it; sky lanterns rising far off; dark rocks
## standing out of the water; and low mist on the water.
func build_backdrop(bd: Backdrop) -> void:
	var drift := Node3D.new()
	bd.layer.add_child(drift)
	bd.orbit(drift, 0.025)
	var floor_y := WATER_Y + 0.05
	for i in 18:
		var a := TAU * (float(i) + bd.rand(0.0, 0.7)) / 18.0
		var d := bd.rand(Backdrop.CLEAR_RADIUS + 1.0, 36.0)
		var colour: Color = LANTERN_COLOURS[i % LANTERN_COLOURS.size()]
		var lantern := Node3D.new()
		lantern.position = Vector3(cos(a) * d, floor_y, sin(a) * d)
		drift.add_child(lantern)
		bd.bob(lantern, 0.05, bd.rand(0.8, 1.4))
		bd.part(lantern, bd.cyl(0.32, 0.32, 0.06, 8), bd.mat(Color("3a2a1e")), Vector3(0, 0.03, 0))
		bd.part(lantern, bd.cyl(0.18, 0.22, 0.42, 8), bd.mat(colour, colour, 2.4), Vector3(0, 0.27, 0))
		# Its glow on the water: a soft additive pool.
		var pool := bd.mat(colour * 0.3, Color.BLACK, 0.0, true)
		pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pool.disable_fog = true
		bd.part(lantern, SphereMesh.new(), pool, Vector3.ZERO).scale = Vector3(1.4, 0.02, 1.4)

	var rock := bd.mat(Color("2b3346"))
	for i in 7:
		var a := TAU * (float(i) + bd.rand(0.0, 0.6)) / 7.0
		var d := bd.rand(18.0, 34.0)
		var h := bd.rand(1.0, 2.5)
		bd.part(bd.layer, bd.cyl(bd.rand(0.3, 0.8), bd.rand(1.5, 3.0), h, 7), rock,
			Vector3(cos(a) * d, WATER_Y + h * 0.5 - 0.3, sin(a) * d))

	var rise := ParticleProcessMaterial.new()
	rise.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	rise.emission_ring_axis = Vector3.UP
	rise.emission_ring_radius = 50.0
	rise.emission_ring_inner_radius = 22.0
	rise.emission_ring_height = 1.0
	rise.direction = Vector3.UP
	rise.spread = 6.0
	rise.initial_velocity_min = 0.5
	rise.initial_velocity_max = 0.8
	rise.gravity = Vector3.ZERO
	rise.color_ramp = bd.fade_ramp(Color(1.0, 0.6, 0.3, 1.0), 0.1)
	bd.particles(Vector3(0, WATER_Y, 0), 24, 18.0, rise, 0.45, Color.WHITE, true)

	bd.noise_sheet(Vector3(0, WATER_Y + 0.35, 0), 90.0, Color("8a9cc8"), bd.colour("mist"),
		0.3, 0.3, Vector2(0.8, 0.2))
