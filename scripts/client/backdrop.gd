class_name Backdrop
extends Node3D
## What the players see around and below the arena (client only, look only).
##
## The fixed camera looks steeply down, so most of the backdrop is what lies
## below and behind the floating platform: a sky gradient whose lower half
## shows between everything else, distance and height fog, a deep sea of
## clouds, a thinner cloud layer above it, rock spires and floating islands at
## several depths, and mist wisps drifting just under the platform. Every layer
## drifts at its own speed, so the depths read as depth.
##
## Each ArenaView tints it with backdrop_palette() and adds its own themed
## props with build_backdrop(), using the helpers below (island(), part(),
## particles(), bob(), orbit()). Nothing may rise above the platform (y > 0)
## within CLEAR_RADIUS of the arena centre, so nothing hides the arena or a
## fighter from the camera.

## Look only (no rules): the clear zone above the arena, and layer depths.
const CLEAR_RADIUS := 14.0
const SEA_Y := -55.0
const MID_CLOUD_Y := -26.0
const LAYER_SIZE := 420.0
const ISLANDS := 9
const SPIRES := 7
const WISPS := 7
const SEED := 20261204

## Colours every arena starts from; an ArenaView overrides any of them.
## haze is the far distance and the fog; deep is straight down; cloud and
## cloud_shade light the cloud layers; rock and rock_top the islands and the
## platform's underside; glow underlights cloud edges (black for none);
## cloud_cover (0 to 1) is how solid the deep cloud sea is.
## depths: false hides the clouds, islands and underside (an arena that sits
## on its own water or ground).
const DEFAULT_PALETTE := {
	"sky_top": Color("26344f"),
	"sky_horizon": Color("6d7fa0"),
	"haze": Color("5b7194"),
	"deep": Color("1a2234"),
	"cloud": Color("a9b9d3"),
	"cloud_shade": Color("4e5f80"),
	"mist": Color("c2cee2"),
	"rock": Color("57504a"),
	"rock_top": Color("6f8a4e"),
	"glow": Color(0, 0, 0),
	"cloud_cover": 0.8,
	"depths": true,
}

const CLOUD_SHADER := """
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
var _cloud_shader := Shader.new()
var _sea_mat: ShaderMaterial
var _mid_mat: ShaderMaterial
var _mist_mat: ShaderMaterial
var _rock_mat := StandardMaterial3D.new()
var _top_mat := StandardMaterial3D.new()
var _depths: Node3D       ## generic clouds, spires, islands, mist
var _underside: Node3D     ## the platform's rocky underside
var _platform: Node3D     ## the client's platform disc; its scale is the arena radius
var _island_top := CylinderMesh.new()
var _island_rock := CylinderMesh.new()
var _island_knob := CylinderMesh.new()
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _puff: GradientTexture2D  ## a soft round dot, so particles are not squares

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
	_cloud_shader.code = CLOUD_SHADER

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_sky_mat.ground_curve = 0.9
	_sky_mat.sky_curve = 0.2
	_sky_mat.sun_angle_max = 1.0
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Depth fog starts past the far edge of the arena, so the arena and the
	# fighters stay crisp; height fog thickens everything below the platform.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 32.0
	env.fog_depth_end = 160.0
	env.fog_depth_curve = 1.0
	env.fog_density = 0.85
	env.fog_sky_affect = 0.35
	env.fog_height = -3.0
	env.fog_height_density = 0.035
	env.fog_sun_scatter = 0.0
	# A soft glow, only on emissive things far brighter than any lit surface.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3

	_build_meshes()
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
	_depths = Node3D.new()
	_depths.name = "Depths"
	add_child(_depths)
	_build_depths()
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


## A floating island of radius r whose flat top is centred on pos; returns the
## top's node so props can stand on it. It bobs gently.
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


## A flat cloud-noise sheet (the same look as the cloud layers), size metres
## across, facing up. light and shade colour it; alpha_max under 1 lets the
## depths show through.
func noise_sheet(pos: Vector3, size: float, light: Color, shade: Color, coverage: float,
		alpha_max: float, drift: Vector2, energy := 1.0, parent: Node3D = null) -> MeshInstance3D:
	var m := _cloud_mat(light, shade, coverage, 0.22, alpha_max, 0.035, drift)
	m.set_shader_parameter("energy", energy)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	return part(parent if parent != null else layer, plane, m, pos)


## Billboard particles: amount quads of size metres, tinted by the process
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


## A soft round puff texture's worth of fade: a colour ramp from clear to c and
## back, for particle process materials.
func fade_ramp(c: Color, peak := 0.25) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, peak, 1.0])
	g.colors = PackedColorArray([Color(c, 0.0), c, Color(c, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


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


# --- Shared layers ---------------------------------------------------------

func _build_meshes() -> void:
	_island_top = cyl(1.0, 0.96, 0.24, 9)
	_island_rock = cyl(0.97, 0.06, 1.6, 7)
	_island_knob = cyl(0.45, 0.0, 0.9, 6)
	for m: StandardMaterial3D in [_rock_mat, _top_mat]:
		m.roughness = 1.0


func _build_depths() -> void:
	# The deep sea of clouds, mostly solid, and a thin faster layer above it.
	_sea_mat = _cloud_mat(Color.WHITE, Color.GRAY, 0.36, 0.2, 1.0, 0.018, Vector2(0.5, 0.2))
	_mid_mat = _cloud_mat(Color.WHITE, Color.GRAY, 0.56, 0.12, 0.75, 0.03, Vector2(1.4, 0.5))
	var plane := PlaneMesh.new()
	plane.size = Vector2(LAYER_SIZE, LAYER_SIZE)
	part(_depths, plane, _sea_mat, Vector3(0, SEA_Y, 0))
	var mid := PlaneMesh.new()
	mid.size = Vector2(LAYER_SIZE * 0.6, LAYER_SIZE * 0.6)
	part(_depths, mid, _mid_mat, Vector3(0, MID_CLOUD_Y, 0))

	# Rock spires rising out of the cloud sea, far off.
	for i in SPIRES:
		var a := TAU * (float(i) + rand(0.1, 0.9)) / SPIRES
		var d := rand(60.0, 110.0)
		var h := rand(20.0, 32.0)
		var r := rand(4.0, 8.0)
		var spire := Node3D.new()
		spire.position = Vector3(cos(a) * d, SEA_Y + h * 0.5 - 6.0, sin(a) * d)
		spire.rotation.y = rand(0.0, TAU)
		_depths.add_child(spire)
		part(spire, cyl(r * 0.45, r, h, 7), _rock_mat, Vector3.ZERO)
		part(spire, cyl(r * 0.5, r * 0.45, 0.6, 7), _top_mat, Vector3(0, h * 0.5 + 0.3, 0))

	# Floating islands on a slowly turning ring, at several depths.
	var ring := Node3D.new()
	_depths.add_child(ring)
	orbit(ring, 0.004)
	for i in ISLANDS:
		var a := TAU * (float(i) + rand(0.0, 0.8)) / ISLANDS
		var d := rand(24.0, 64.0)
		var y := -10.0 - d * rand(0.2, 0.5)
		island(Vector3(cos(a) * d, y, sin(a) * d), rand(1.4, 3.6), ring)

	# Mist wisps drifting just below the platform, in the band the camera sees.
	var wisps := Node3D.new()
	_depths.add_child(wisps)
	orbit(wisps, -0.012)
	_mist_mat = _cloud_mat(Color.WHITE, Color.GRAY, 0.45, 0.3, 0.55, 0.06, Vector2(1.0, 0.0))
	_mist_mat.set_shader_parameter("edge_fade", 0.9)
	for i in WISPS:
		var a := TAU * (float(i) + rand(0.0, 0.7)) / WISPS
		var d := rand(11.0, 24.0)
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(rand(18.0, 30.0), rand(9.0, 14.0))
		var w := part(wisps, sheet, _mist_mat, Vector3(cos(a) * d, rand(-9.0, -2.5), sin(a) * d),
			Vector3(0, -a + PI * 0.5, 0))
		bob(w, rand(0.3, 0.8), rand(0.15, 0.3))

	# The rocky underside of the platform, scaled with it as the edge crumbles.
	# Its origin is at the bottom of the platform's edge (y = -1), so scaling
	# it with the radius keeps it attached.
	_underside = Node3D.new()
	_underside.position.y = -1.0
	_underside.scale = Vector3.ONE * Rules.ARENA_RADIUS
	add_child(_underside)
	part(_underside, cyl(0.8, 0.04, 0.75, 11), _rock_mat, Vector3(0, -0.375, 0))


func _cloud_mat(light: Color, shade: Color, coverage: float, softness: float, alpha_max: float,
		noise_scale: float, drift: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _cloud_shader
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
	_sky_mat.sky_top_color = colour("sky_top")
	_sky_mat.sky_horizon_color = colour("sky_horizon")
	_sky_mat.ground_horizon_color = haze
	_sky_mat.ground_bottom_color = colour("deep")
	_env.fog_light_color = haze
	var cloud := colour("cloud")
	var shade := colour("cloud_shade")
	var glow := colour("glow")
	for m: ShaderMaterial in [_sea_mat, _mid_mat]:
		m.set_shader_parameter("light_col", cloud)
		m.set_shader_parameter("shade_col", shade)
		m.set_shader_parameter("glow_col", glow)
	# The shader's coverage is a noise threshold: lower means more cloud.
	_sea_mat.set_shader_parameter("coverage", lerpf(0.62, 0.3, float(palette.get("cloud_cover", 0.8))))
	_mist_mat.set_shader_parameter("light_col", colour("mist"))
	_mist_mat.set_shader_parameter("shade_col", colour("mist").lerp(shade, 0.35))
	_rock_mat.albedo_color = colour("rock")
	_top_mat.albedo_color = colour("rock_top")
	var depths := bool(palette.get("depths", true))
	_depths.visible = depths
	_underside.visible = depths
