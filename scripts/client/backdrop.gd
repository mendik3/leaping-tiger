class_name Backdrop
extends Node3D
## What the players see around and below the arena (client only, look only).
##
## Every arena floats above a misty bamboo valley at dawn. The fixed camera
## looks steeply down, so most of the backdrop is what lies below and behind
## the platform: tiers of bamboo forest stepping down into the valley, each
## deeper tier paler in the mist; slender limestone karst peaks further out,
## some crowned by a red-and-gold pagoda; bands of mist drifting between the
## tiers at their own speeds; and bamboo leaves tumbling down around the arena.
## A warm sky gradient and distance and height fog tie it together.
##
## Each ArenaView tints it with backdrop_palette() and adds its own themed
## props with build_backdrop(), using the helpers below (island(), karst(),
## pagoda(), bamboo(), part(), particles(), bob(), orbit()). Nothing may rise
## above the platform (y > 0) within CLEAR_RADIUS of the arena centre, so
## nothing hides the arena or a fighter from the camera.

## Look only (no rules): the clear zone above the arena, and layer depths.
const CLEAR_RADIUS := 14.0
const FLOOR_Y := -125.0
const LAYER_SIZE := 520.0
## The bamboo forest tiers: ground height, inner and outer radius, clumps.
const TIERS: Array[Vector4] = [Vector4(-36, 20, 62, 70), Vector4(-60, 42, 105, 110), Vector4(-88, 70, 175, 150)]
## Mist bands: height, alpha, drift speed.
const MIST_BANDS: Array[Vector3] = [Vector3(-24, 0.4, 1.2), Vector3(-48, 0.5, 0.8), Vector3(-74, 0.6, 0.5),
	Vector3(-102, 0.7, 0.3)]
const KARSTS := 14
const WISPS := 6
const LEAVES := 160
const SEED := 20261204

## Colours every arena starts from; an ArenaView overrides any of them.
## haze is the far distance and the fog; deep is straight down; mist and
## mist_shade colour the mist bands; canopy and bamboo the forest;
## floor the valley floor (floor_energy over 1 makes it glow); karst and
## karst_top the limestone peaks; rock and rock_top the islands and the
## platform's underside; lacquer, gold and tile the pagodas; leaf the falling
## leaves; glow underlights the mist (black for none). depths: false hides
## the valley (an arena that sits on its own water), keeping sky and leaves.
const DEFAULT_PALETTE := {
	"sky_top": Color("3f7f7a"),
	"sky_horizon": Color("f2c48a"),
	"haze": Color("a89377"),
	"deep": Color("2a3a2e"),
	"mist": Color("f1e4c8"),
	"mist_shade": Color("b4ab92"),
	"canopy": Color("4f8048"),
	"bamboo": Color("7ea052"),
	"floor": Color("3d5a3a"),
	"floor_shade": Color("22362a"),
	"floor_energy": 1.0,
	"karst": Color("8e8f82"),
	"karst_top": Color("4f7d45"),
	"rock": Color("4e463c"),
	"rock_top": Color("5d7a45"),
	"lacquer": Color("a8281c"),
	"gold": Color("d9a441"),
	"tile": Color("2f3b3a"),
	"leaf": Color("8fb85a"),
	"glow": Color(0, 0, 0),
	"depths": true,
}

const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 light_col : source_color = vec4(1.0);
uniform vec4 shade_col : source_color = vec4(0.5, 0.5, 0.6, 1.0);
uniform vec4 glow_col : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float energy = 1.0;
uniform float coverage = 0.45;
uniform float softness = 0.2;
uniform float alpha_max = 1.0;
uniform float noise_scale = 0.03;
uniform vec2 drift = vec2(0.6, 0.25);
uniform float edge_fade = 0.35;
varying vec3 wpos;
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = (wpos.xz + drift * TIME) * noise_scale;
	float n = fbm(p);
	float body = smoothstep(coverage - softness, coverage + softness, n);
	float lit = smoothstep(coverage, coverage + 0.35, fbm(p * 1.3 + vec2(0.35, 0.2)));
	vec3 col = mix(shade_col.rgb, light_col.rgb, lit);
	col = mix(col, glow_col.rgb, (1.0 - smoothstep(coverage, coverage + 0.3, n)) * 0.85);
	ALBEDO = col * energy;
	float r = length(UV - vec2(0.5)) * 2.0;
	ALPHA = body * alpha_max * (1.0 - smoothstep(1.0 - edge_fade, 1.0, r));
}
"""

var palette: Dictionary = DEFAULT_PALETTE.duplicate()
## Themed props of the current arena; freed and rebuilt by apply().
var layer: Node3D

var _env: Environment
var _sky_mat := ProceduralSkyMaterial.new()
var _mist_shader := Shader.new()
var _floor_mat: ShaderMaterial
var _band_mats: Array[ShaderMaterial] = []
var _wisp_mat: ShaderMaterial
var _tier_mats: Array[StandardMaterial3D] = []  ## per tier: canopy, bamboo
var _rock_mat := StandardMaterial3D.new()
var _top_mat := StandardMaterial3D.new()
var _karst_mat := StandardMaterial3D.new()
var _karst_top_mat := StandardMaterial3D.new()
var _lacquer_mat := StandardMaterial3D.new()
var _gold_mat := StandardMaterial3D.new()
var _tile_mat := StandardMaterial3D.new()
var _stalk_mat := StandardMaterial3D.new()
var _canopy_mat := StandardMaterial3D.new()
var _depths: Node3D       ## the shared valley
var _underside: Node3D    ## the platform's rocky underside
var _platform: Node3D     ## the client's platform disc; its scale is the arena radius
var _leaves: CPUParticles3D
var _leaf_mat := StandardMaterial3D.new()
var _island_top: CylinderMesh
var _island_rock: CylinderMesh
var _island_knob: CylinderMesh
var _stalk_mesh: CylinderMesh
var _canopy_mesh := SphereMesh.new()
var _puff: GradientTexture2D  ## a soft round dot, so particles are not squares
var _rng := RandomNumberGenerator.new()
var _time := 0.0

# Slow motion: bobbing nodes and nodes turning about their own y axis.
var _bob_nodes: Array[Node3D] = []
var _bob_base: PackedFloat32Array = []
var _bob_amp: PackedFloat32Array = []
var _bob_speed: PackedFloat32Array = []
var _bob_phase: PackedFloat32Array = []
var _orbit_nodes: Array[Node3D] = []
var _orbit_speed: PackedFloat32Array = []
var _generic_bobs := 0
var _generic_orbits := 0


## Builds the shared layers and takes over env's background and fog. platform,
## if given, is the node scaled to the arena radius; the underside follows it.
func setup(env: Environment, platform: Node3D = null) -> void:
	_env = env
	_platform = platform
	_rng.seed = SEED
	_mist_shader.code = MIST_SHADER

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_sky_mat.ground_curve = 0.9
	_sky_mat.sky_curve = 0.25
	_sky_mat.sun_angle_max = 1.0  # no big sun disk in the reflections
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Depth fog starts past the far edge of the arena, so the arena and the
	# fighters stay crisp; height fog fills the valley below the platform.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 32.0
	env.fog_depth_end = 210.0
	env.fog_depth_curve = 1.0
	env.fog_density = 0.85
	env.fog_sky_affect = 0.35
	env.fog_height = -6.0
	env.fog_height_density = 0.022
	env.fog_sun_scatter = 0.0
	# A soft glow, only on emissive things far brighter than any lit surface.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3

	_build_resources()
	_depths = Node3D.new()
	_depths.name = "Valley"
	add_child(_depths)
	_build_valley()
	_build_leaves()
	_generic_bobs = _bob_nodes.size()
	_generic_orbits = _orbit_nodes.size()
	layer = Node3D.new()
	layer.name = "Themed"
	add_child(layer)
	_apply_palette()


## Retints the backdrop for this arena and rebuilds its themed props.
func apply(view: ArenaView) -> void:
	palette = DEFAULT_PALETTE.duplicate()
	if view != null:
		palette.merge(view.backdrop_palette(), true)
	_apply_palette()
	_bob_nodes.resize(_generic_bobs)
	_bob_base.resize(_generic_bobs)
	_bob_amp.resize(_generic_bobs)
	_bob_speed.resize(_generic_bobs)
	_bob_phase.resize(_generic_bobs)
	_orbit_nodes.resize(_generic_orbits)
	_orbit_speed.resize(_generic_orbits)
	remove_child(layer)
	layer.free()
	layer = Node3D.new()
	layer.name = "Themed"
	add_child(layer)
	_rng.seed = SEED + 1
	if view != null:
		view.build_backdrop(self)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for i in _bob_nodes.size():
		_bob_nodes[i].position.y = _bob_base[i] + _bob_amp[i] * sin(_time * _bob_speed[i] + _bob_phase[i])
	for i in _orbit_nodes.size():
		_orbit_nodes[i].rotation.y += _orbit_speed[i] * delta
	if _platform != null and _underside.visible:
		var s := _platform.scale.x
		_underside.scale = Vector3(s, s, s)


# --- Helpers for ArenaView.build_backdrop() ----------------------------------

## A palette colour.
func colour(key: String) -> Color:
	return palette.get(key, DEFAULT_PALETTE.get(key, Color.MAGENTA)) as Color


## A random number from the backdrop's own seeded generator, so props sit in the
## same place every time.
func rand(lo: float, hi: float) -> float:
	return _rng.randf_range(lo, hi)


## A floating rock island of radius r whose flat top is centred on pos;
## returns the top's node so props can stand on it. It bobs gently.
func island(pos: Vector3, r: float, parent: Node3D = null) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	(parent if parent != null else layer).add_child(root)
	var body := Node3D.new()
	body.scale = Vector3.ONE * r
	body.rotation.y = rand(0.0, TAU)
	root.add_child(body)
	part(body, _island_top, _top_mat, Vector3(0, -0.12, 0))
	part(body, _island_rock, _rock_mat, Vector3(0, -0.24 - 0.8, 0))
	part(body, _island_knob, _rock_mat, Vector3(0.35, -0.5 - 0.45, 0.2))
	bob(root, rand(0.2, 0.5), rand(0.25, 0.5))
	return root


## A slender limestone karst peak rising from base_y to the top at top, r
## metres across at its foot, with a green tuft on its rounded crown. Returns
## a node on the crown for props.
func karst(top: Vector3, base_y: float, r: float, parent: Node3D = null) -> Node3D:
	var root := Node3D.new()
	root.position = top
	root.rotation.y = rand(0.0, TAU)
	(parent if parent != null else layer).add_child(root)
	var h := top.y - base_y
	part(root, cyl(r * 0.62, r, h, 9), _karst_mat, Vector3(0, -h * 0.5 - r * 0.3, 0))
	part(root, _canopy_mesh, _karst_mat, Vector3(0, -r * 0.3, 0)).scale = Vector3(r * 0.62, r * 0.45, r * 0.62)
	part(root, _canopy_mesh, _karst_top_mat, Vector3(r * 0.1, 0.0, 0)).scale = Vector3(r * 0.55, r * 0.28, r * 0.5)
	# A bulge partway down breaks up the outline.
	var y := -h * rand(0.25, 0.45)
	part(root, _canopy_mesh, _karst_mat, Vector3(r * 0.35, y, 0)).scale = Vector3(r * 0.6, r * 1.4, r * 0.6)
	part(root, _canopy_mesh, _karst_top_mat, Vector3(r * 0.5, y + r * 1.1, 0)).scale = Vector3(r * 0.4, r * 0.2, r * 0.4)
	var crown := Node3D.new()
	crown.position.y = r * 0.15
	root.add_child(crown)
	return crown


## A pagoda of tiers storeys, s metres to a unit: red lacquer posts, dark tile
## roofs with gold trim on their eaves, and a gold finial. Base at pos.
func pagoda(parent: Node3D, pos: Vector3, tiers: int, s: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rand(0.0, TAU)
	parent.add_child(root)
	var y := 0.0
	for t in tiers:
		var w := (2.0 - 0.28 * t) * s
		part(root, cyl(w * 0.45, w * 0.45, 1.0 * s, 8), _lacquer_mat, Vector3(0, y + 0.5 * s, 0))
		part(root, cyl(w * 0.35, w * 1.3, 0.45 * s, 8), _tile_mat, Vector3(0, y + 1.2 * s, 0))
		part(root, cyl(w * 1.33, w * 1.33, 0.07 * s, 8), _gold_mat, Vector3(0, y + 0.99 * s, 0))
		y += 1.4 * s
	part(root, cyl(0.03 * s, 0.13 * s, 1.6 * s, 6), _gold_mat, Vector3(0, y + 0.6 * s, 0))
	return root


## A clump of n bamboo stalks about h metres tall around pos, with leafy tops,
## in the palette's bamboo and canopy colours.
func bamboo(parent: Node3D, pos: Vector3, n: int, h: float, spread := 1.2) -> void:
	for i in n:
		var a := rand(0.0, TAU)
		var d := rand(0.0, spread)
		var hh := h * rand(0.7, 1.15)
		var stalk := Node3D.new()
		stalk.position = pos + Vector3(cos(a) * d, 0, sin(a) * d)
		stalk.rotation = Vector3(rand(-0.12, 0.12), 0, rand(-0.12, 0.12))
		parent.add_child(stalk)
		part(stalk, _stalk_mesh, _stalk_mat, Vector3(0, hh * 0.5, 0)).scale = Vector3(h * 0.016, hh, h * 0.016)
		# Feathery sprays of leaves near the top, each leaning off the stalk.
		for f in 3:
			var c := h * 0.09 * (1.0 - 0.2 * f)
			var spray := part(stalk, _canopy_mesh, _canopy_mat, Vector3(rand(-0.5, 0.5) * c, hh * (1.0 - 0.13 * f), rand(-0.5, 0.5) * c),
				Vector3(rand(-0.4, 0.4), rand(0.0, TAU), rand(-0.4, 0.4)))
			spray.scale = Vector3(c * 1.6, c * 0.35, c * 0.7)


## A plain material; energy > 0 makes it glow in emission.
func mat(c: Color, emission := Color.BLACK, energy := 0.0, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## A mesh in parent that casts no shadow.
func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A cylinder or cone mesh.
func cyl(top_r: float, bottom_r: float, height: float, sides := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bottom_r
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return c


## A flat noise sheet (the mist bands' look), size metres across, facing up.
## light and shade colour it; alpha_max under 1 lets what is below show.
func noise_sheet(pos: Vector3, size: float, light: Color, shade: Color, coverage: float,
		alpha_max: float, drift: Vector2, energy := 1.0, parent: Node3D = null) -> MeshInstance3D:
	var m := _sheet_mat(light, shade, coverage, 0.22, alpha_max, 0.035, drift)
	m.set_shader_parameter("energy", energy)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	return part(parent if parent != null else layer, plane, m, pos)


## Billboard particles: amount soft dots of size metres, tinted by the process
## material's colour (ramp). emissive ones glow and ignore lighting and fog.
func particles(pos: Vector3, amount: int, lifetime: float, process: ParticleProcessMaterial,
		size: float, c: Color, emissive := false, parent: Node3D = null) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.process_material = process
	p.position = pos
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-80, -90, -80), Vector3(160, 140, 160))
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff
	m.albedo_color = c
	m.disable_receive_shadows = true
	if emissive:
		m.albedo_color = Color(c.r * 2.0, c.g * 2.0, c.b * 2.0, c.a)
		m.disable_fog = true
	quad.material = m
	p.draw_pass_1 = quad
	(parent if parent != null else layer).add_child(p)
	return p


## A colour ramp from clear to c and back, for particle process materials.
func fade_ramp(c: Color, peak := 0.25) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, peak, 1.0])
	g.colors = PackedColorArray([Color(c, 0.0), c, Color(c, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## A rising, widening plume (steam or ash) for particles().
func plume(c: Color, speed: float, grow_to := 1.0) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.8
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = speed * 0.7
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.15, 0.05, 0.05)
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35 * grow_to))
	grow.add_point(Vector2(1.0, grow_to))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	pm.color_ramp = fade_ramp(c, 0.2)
	return pm


## Makes node bob up and down by amp metres.
func bob(node: Node3D, amp: float, speed: float) -> void:
	_bob_nodes.append(node)
	_bob_base.append(node.position.y)
	_bob_amp.append(amp)
	_bob_speed.append(speed)
	_bob_phase.append(rand(0.0, TAU))


## Turns node about its own y axis at speed radians per second; children
## placed off its origin circle the arena.
func orbit(node: Node3D, speed: float) -> void:
	_orbit_nodes.append(node)
	_orbit_speed.append(speed)


# --- The shared valley -----------------------------------------------------

func _build_resources() -> void:
	_island_top = cyl(1.0, 0.96, 0.24, 9)
	_island_rock = cyl(0.97, 0.06, 1.6, 7)
	_island_knob = cyl(0.45, 0.0, 0.9, 6)
	_stalk_mesh = cyl(1.0, 1.0, 1.0, 5)
	_canopy_mesh.radius = 1.0
	_canopy_mesh.height = 2.0
	_canopy_mesh.radial_segments = 8
	_canopy_mesh.rings = 4
	for m: StandardMaterial3D in [_rock_mat, _top_mat, _karst_mat, _karst_top_mat, _tile_mat, _stalk_mat, _canopy_mat]:
		m.roughness = 1.0
	_lacquer_mat.roughness = 0.45
	_gold_mat.metallic = 0.7
	_gold_mat.roughness = 0.35
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	_puff = GradientTexture2D.new()
	_puff.gradient = g
	_puff.fill = GradientTexture2D.FILL_RADIAL
	_puff.fill_from = Vector2(0.5, 0.5)
	_puff.fill_to = Vector2(0.5, 0.0)
	_puff.width = 64
	_puff.height = 64


func _build_valley() -> void:
	# The valley floor, then mist bands at several depths, each drifting at its
	# own speed so the layers slide past each other.
	_floor_mat = _sheet_mat(Color.WHITE, Color.GRAY, 0.0, 0.2, 1.0, 0.02, Vector2(0.1, 0.05))
	var plane := PlaneMesh.new()
	plane.size = Vector2(LAYER_SIZE, LAYER_SIZE)
	part(_depths, plane, _floor_mat, Vector3(0, FLOOR_Y, 0))
	for b in MIST_BANDS:
		var m := _sheet_mat(Color.WHITE, Color.GRAY, 0.5, 0.22, b.y, 0.028, Vector2(b.z, b.z * 0.35))
		_band_mats.append(m)
		var sheet := PlaneMesh.new()
		var size := LAYER_SIZE * clampf(-b.x / 70.0, 0.35, 1.0)
		sheet.size = Vector2(size, size)
		part(_depths, sheet, m, Vector3(0, b.x, 0))

	# Bamboo forest tiers stepping down into the valley.
	for k in TIERS.size():
		_build_tier(k)

	# Karst peaks: a far ring, crowns below the top of the camera's view.
	var karsts := Node3D.new()
	_depths.add_child(karsts)
	for i in KARSTS:
		var a := TAU * (float(i) + rand(0.1, 0.9)) / KARSTS
		var d := rand(70.0, 160.0)
		var at := Vector3(cos(a) * d, 0, sin(a) * d)
		# How high the crown may be and still show: the top screen edge looks
		# about 29 degrees down from the camera at (0, 17, 13).
		var dist := Vector2(at.x, at.z - 13.0).length()
		at.y = 17.0 - dist * 0.55 - rand(6.0, 22.0)
		var crown := karst(at, FLOOR_Y - 5.0, rand(4.0, 9.0) * (0.6 + d / 150.0), karsts)
		if i % 5 == 1:
			pagoda(crown, Vector3.ZERO, 3 + i % 2, 0.9 + d / 100.0)

	# Mist wisps drifting just below the platform, in the band the camera sees.
	var wisps := Node3D.new()
	_depths.add_child(wisps)
	orbit(wisps, -0.012)
	_wisp_mat = _sheet_mat(Color.WHITE, Color.GRAY, 0.45, 0.3, 0.5, 0.06, Vector2(1.0, 0.0))
	_wisp_mat.set_shader_parameter("edge_fade", 0.9)
	for i in WISPS:
		var a := TAU * (float(i) + rand(0.0, 0.7)) / WISPS
		var d := rand(11.0, 24.0)
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(rand(18.0, 30.0), rand(9.0, 14.0))
		var w := part(wisps, sheet, _wisp_mat, Vector3(cos(a) * d, rand(-9.0, -3.0), sin(a) * d),
			Vector3(0, -a + PI * 0.5, 0))
		bob(w, rand(0.3, 0.8), rand(0.15, 0.3))

	# The rocky underside of the platform, scaled with it as the edge crumbles.
	# Its origin is at the bottom of the platform's edge (y = -1).
	_underside = Node3D.new()
	_underside.position.y = -1.0
	_underside.scale = Vector3.ONE * Rules.ARENA_RADIUS
	add_child(_underside)
	part(_underside, cyl(0.8, 0.04, 0.75, 11), _rock_mat, Vector3(0, -0.375, 0))


## One tier of bamboo forest: clumps of slender stalks rising out of the mist,
## each with feathery layers of leaves, as two MultiMeshes (leaves, stalks), so
## a tier is two draw calls.
func _build_tier(k: int) -> void:
	var t := TIERS[k]
	var grow := 1.0 + 0.45 * k  # deeper tiers are seen from further away
	var stalks: Array[Transform3D] = []
	var tops: Array[Transform3D] = []
	for i in int(t.w):
		var a := rand(0.0, TAU)
		var d := sqrt(lerpf(t.y * t.y, t.z * t.z, rand(0.0, 1.0)))
		var centre := Vector3(cos(a) * d, t.x, sin(a) * d)
		var spread := rand(2.0, 4.0) * grow
		for s in _rng.randi_range(4, 7):
			var h := rand(9.0, 15.0) * grow
			var r := rand(0.1, 0.16) * grow
			var off := Vector3(rand(-1.0, 1.0), 0, rand(-1.0, 1.0)) * spread
			var lean := Basis.from_euler(Vector3(rand(-0.2, 0.2), 0, rand(-0.2, 0.2)))
			var base := centre + off
			var up := lean * Vector3.UP
			stalks.append(Transform3D(lean * Basis.from_scale(Vector3(r, h, r)), base + up * h * 0.5))
			# Feathery sprays of leaves near the top, each leaning off the stalk.
			for f in 3:
				var c := rand(0.7, 1.2) * grow * (1.0 - 0.2 * f)
				var at := base + up * h * (1.0 - 0.13 * f)
				var side := Vector3(rand(-1.0, 1.0), 0, rand(-1.0, 1.0)) * c * 0.6
				var b := Basis.from_euler(Vector3(rand(-0.4, 0.4), rand(0.0, TAU), rand(-0.4, 0.4)))
				tops.append(Transform3D(b * Basis.from_scale(Vector3(c * 1.6, c * 0.35, c * 0.7)), at + side))
	for j in 2:
		var m := StandardMaterial3D.new()
		m.roughness = 1.0
		m.vertex_color_use_as_albedo = true
		_tier_mats.append(m)
	_multi(_canopy_mesh, _tier_mats[k * 2], tops)
	_multi(_stalk_mesh, _tier_mats[k * 2 + 1], stalks)


func _multi(mesh: Mesh, m: Material, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		var v := rand(0.78, 1.08)
		mm.set_instance_color(i, Color(v, v, v))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_depths.add_child(mi)


## Bamboo leaves tumbling down all round the arena, never over it.
func _build_leaves() -> void:
	_leaves = CPUParticles3D.new()
	_leaves.name = "Leaves"
	_leaves.amount = LEAVES
	_leaves.lifetime = 18.0
	_leaves.preprocess = 18.0
	_leaves.position.y = -8.0
	_leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_leaves.emission_ring_axis = Vector3.UP
	_leaves.emission_ring_radius = 46.0
	_leaves.emission_ring_inner_radius = CLEAR_RADIUS + 4.0
	_leaves.emission_ring_height = 30.0
	_leaves.direction = Vector3(0.3, -1.0, 0.1)
	_leaves.spread = 25.0
	_leaves.initial_velocity_min = 0.6
	_leaves.initial_velocity_max = 1.1
	_leaves.gravity = Vector3(0.08, -0.1, 0.03)
	_leaves.angle_min = 0.0
	_leaves.angle_max = 360.0
	_leaves.angular_velocity_min = -80.0
	_leaves.angular_velocity_max = 80.0
	_leaves.scale_amount_min = 0.8
	_leaves.scale_amount_max = 1.4
	# Flipping: the leaf's width pulses as if it turns over while it falls.
	_leaves.split_scale = true
	var flip := Curve.new()
	for i in 9:
		flip.add_point(Vector2(i / 8.0, 1.0 if i % 2 == 0 else 0.25))
	_leaves.scale_curve_x = flip
	var flat := Curve.new()
	flat.add_point(Vector2(0, 1))
	flat.add_point(Vector2(1, 1))
	_leaves.scale_curve_y = flat
	_leaves.scale_curve_z = flat
	var quad := QuadMesh.new()
	quad.size = Vector2(0.2, 0.6)
	_leaf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_leaf_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_leaf_mat.vertex_color_use_as_albedo = true
	_leaf_mat.albedo_texture = _puff
	quad.material = _leaf_mat
	_leaves.mesh = quad
	add_child(_leaves)


func _sheet_mat(light: Color, shade: Color, coverage: float, softness: float, alpha_max: float,
		noise_scale: float, drift: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _mist_shader
	m.set_shader_parameter("light_col", light)
	m.set_shader_parameter("shade_col", shade)
	m.set_shader_parameter("coverage", coverage)
	m.set_shader_parameter("softness", softness)
	m.set_shader_parameter("alpha_max", alpha_max)
	m.set_shader_parameter("noise_scale", noise_scale)
	m.set_shader_parameter("drift", drift)
	return m


func _apply_palette() -> void:
	var haze := colour("haze")
	var mist := colour("mist")
	_sky_mat.sky_top_color = colour("sky_top")
	_sky_mat.sky_horizon_color = colour("sky_horizon")
	_sky_mat.ground_horizon_color = haze
	_sky_mat.ground_bottom_color = colour("deep")
	_env.fog_light_color = haze
	_floor_mat.set_shader_parameter("light_col", colour("floor"))
	_floor_mat.set_shader_parameter("shade_col", colour("floor_shade"))
	_floor_mat.set_shader_parameter("energy", float(palette.get("floor_energy", 1.0)))
	for m: ShaderMaterial in _band_mats + [_wisp_mat]:
		m.set_shader_parameter("light_col", mist)
		m.set_shader_parameter("shade_col", colour("mist_shade"))
		m.set_shader_parameter("glow_col", colour("glow"))
	# Each deeper tier of forest is paler, as if seen through more mist.
	var keys: Array[String] = ["canopy", "bamboo"]
	for k in TIERS.size():
		for j in 2:
			_tier_mats[k * 2 + j].albedo_color = colour(keys[j]).lerp(haze, 0.2 * k)
	_rock_mat.albedo_color = colour("rock")
	_top_mat.albedo_color = colour("rock_top")
	_karst_mat.albedo_color = colour("karst")
	_karst_top_mat.albedo_color = colour("karst_top")
	_lacquer_mat.albedo_color = colour("lacquer")
	_gold_mat.albedo_color = colour("gold")
	_tile_mat.albedo_color = colour("tile")
	_stalk_mat.albedo_color = colour("bamboo")
	_canopy_mat.albedo_color = colour("canopy")
	_leaves.color = colour("leaf")
	var depths := bool(palette.get("depths", true))
	_depths.visible = depths
	_underside.visible = depths
