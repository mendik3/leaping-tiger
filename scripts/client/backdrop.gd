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
## The valley is flooded: a still jade lake, its surface rippling and
## shimmering, mirrors the bamboo and peaks that stand in it, mist lies on the
## water and rises off it, and waterfalls pour off far karst cliffs. An arena
## whose palette turns the lake off (lake: false) sees the old misty depths and
## valley floor instead. A warm sky gradient and distance and height fog tie it
## together.
##
## It is painted rather than modelled: karsts are shaded like ink wash (dark
## crowns, brush streaks, darker outlines, feet fading into the mist), bamboo
## leaves are feathery sprays of blades, and a ring of ink-wash ridges, layer
## behind paler layer, closes the horizon (seen when the camera comes down for
## the winner). BackdropScenery adds each arena's set pieces, flowing water and
## ambient life (lanterns, birds, petals) on top of the ArenaView's own props.
##
## Each ArenaView tints it with backdrop_palette() and adds its own themed
## props with build_backdrop(), using the helpers below (crag(), karst(),
## pagoda(), bamboo(), part(), particles(), bob(), orbit()). Nothing may rise
## above the platform (y > 0) within CLEAR_RADIUS of the arena centre, so
## nothing hides the arena or a fighter from the camera.

## Look only (no rules): the clear zone above the arena, and layer depths.
const CLEAR_RADIUS := 14.0
const FLOOR_Y := -125.0
const LAYER_SIZE := 520.0
## The bamboo forest tiers: ground height, inner and outer radius, clumps.
## The lake's surface height, well below the platform.
const LAKE_Y := -44.0
## The ground is the lake's surface, so the stalks stand in the water and meet
## their reflections there. Open water is left round the arena.
const TIERS: Array[Vector4] = [Vector4(LAKE_Y, 34, 62, 26), Vector4(LAKE_Y, 52, 105, 70), Vector4(LAKE_Y, 80, 175, 120)]
## Mist bands: height, alpha, drift speed. Bands below LAKE_Y only show when
## the lake is off.
const MIST_BANDS: Array[Vector3] = [Vector3(-24, 0.4, 1.2), Vector3(-48, 0.5, 0.8), Vector3(-74, 0.6, 0.5),
	Vector3(-102, 0.7, 0.3)]
## Mist lying on the lake: height, alpha, drift speed.
const LAKE_MIST: Array[Vector3] = [Vector3(LAKE_Y + 1.0, 0.35, 0.5), Vector3(LAKE_Y + 5.5, 0.25, 0.9)]
## Puffs of mist rising slowly off the water around the arena.
const LAKE_PUFFS := 48
## Waterfalls off karst cliffs on the far side: x, cliff top y, z, cliff radius.
## Placed where the steep camera sees them, clear of every arena's own props.
const WATERFALLS: Array[Vector4] = [Vector4(15, -29, -66, 6.0), Vector4(-56, -28, -44, 6.5)]
const KARSTS := 14
const WISPS := 6
const LEAVES := 160
const SEED := 20261204

## Colours every arena starts from; an ArenaView overrides any of them.
## haze is the far distance and the fog; deep is straight down; mist and
## mist_shade colour the mist bands; canopy and bamboo the forest;
## floor the valley floor (floor_energy over 1 makes it glow); karst and
## karst_top the limestone peaks; rock and rock_top the crags and the
## platform's underside; lacquer, gold and tile the pagodas; leaf the falling
## leaves; glow underlights the mist (black for none). depths: false hides
## the valley (an arena that sits on its own water), keeping sky and leaves;
## water_y (optional) is where the Round-start run-in's stalks seem to stand
## in that water (the top of any mist lying on it). underside: false hides
## the round platform's rocky underside (an arena whose floor is not round
## and leaves gaps to see down through, a winding Golf-Fu hole).
## fog_begin, fog_end and fog_density (optional) change the distance fog for
## an arena that draws its own haze; fog_height_density (optional) the
## height fog in the valley. leaves: false stops the falling leaves and
## ridges: false hides the horizon ring (both stand round the arena centre,
## so a long Golf-Fu hole, which draws its own, turns them off). ambient and ambient_energy (optional) set
## the world's ambient light, sun and sun_energy (optional) the sun's (the
## client reads those two after apply()), for an arena at night.
const DEFAULT_PALETTE := {
	"sky_top": Color("3f7f7a"),
	"sky_horizon": Color("f2c48a"),
	"haze": Color("b59570"),
	"deep": Color("2a3a2e"),
	"mist": Color("f6e2bc"),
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

## The distance fog every arena starts from (palette fog_begin, fog_end, fog_density).
const FOG_BEGIN := 32.0
const FOG_END := 210.0
const FOG_DENSITY := 0.85
## The ambient light and sun every arena starts from (palette ambient,
## ambient_energy, sun, sun_energy): a soft, warm dawn.
const AMBIENT := Color(0.65, 0.7, 0.8)
const AMBIENT_ENERGY := 0.7
const SUN := Color("fff0d8")
const SUN_ENERGY := 1.0

## Value noise and fbm shared by the shaders below.
## The horizon ring of painted ridges: radius and height range.
const RIDGE_RADIUS := 230.0
const RIDGE_TOP := -0.5
const NOISE_LIB := """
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
"""

## The lake: deep water seen straight down, the sky's glow where it is seen
## at a low angle, slow crossing ripples, short glinting ripple dashes, and
## translucent enough that the mirrored valley below shows as a reflection.
const LAKE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 deep_col : source_color = vec4(0.15, 0.25, 0.22, 1.0);
uniform vec4 sky_col : source_color = vec4(0.85, 0.8, 0.7, 1.0);
uniform vec4 glint_col : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float energy = 1.0;
uniform float clarity = 0.5;
uniform vec4 haze_col : source_color = vec4(0.66, 0.58, 0.47, 1.0);
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float rip = fbm(p * 0.07 + vec2(t * 0.04, t * 0.015)) - fbm(p * 0.13 + vec2(-t * 0.025, t * 0.05));
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = pow(1.0 - clamp(view.y + rip * 0.25, 0.0, 1.0), 2.5);
	float sheen = clamp(fres + 0.12 + rip * 0.35, 0.0, 1.0);
	vec3 col = mix(deep_col.rgb, sky_col.rgb, sheen);
	// Short glinting ripple dashes drifting across the water, in patches
	// that come and go.
	vec2 q = vec2(p.x * 0.7, p.y * 2.2) + vec2(t * 0.2, t * 0.6) + rip * 4.0;
	float dash = noise(q) * noise(q * 0.5 + vec2(5.2, 1.3));
	float patch = smoothstep(0.42, 0.62, fbm(p * 0.02 + vec2(t * 0.012, 3.0)));
	float glint = smoothstep(0.48, 0.64, dash) * patch;
	col += glint_col.rgb * glint * 0.55;
	// Its own, lighter fog: the scene's height fog would wash the water out.
	float far = smoothstep(50.0, 230.0, length(CAMERA_POSITION_WORLD - wpos));
	col = mix(col, haze_col.rgb, far * 0.85);
	ALBEDO = col * energy;
	// Far off the reflections fade into the water and the haze.
	ALPHA = clamp(mix(1.0 - clarity, 1.0, sheen) + glint * 0.3 + far, 0.0, 1.0);
}
""" % NOISE_LIB

## A waterfall: pale streaks pouring down, soft at the sides and thinning into
## spray at the foot. UV y runs from the top (0) to the foot (1).
const FALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 water_col : source_color = vec4(0.6, 0.7, 0.7, 1.0);
uniform vec4 foam_col : source_color = vec4(1.0);
%s
void fragment() {
	float s = fbm(vec2(UV.x * 7.0, UV.y * 2.0 - TIME * 1.4));
	float streak = smoothstep(0.38, 0.7, s);
	float sides = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	float top = smoothstep(0.0, 0.04, UV.y);
	ALBEDO = mix(water_col.rgb, foam_col.rgb, streak);
	ALPHA = sides * top * (0.5 + 0.45 * streak) * mix(1.0, 0.45, UV.y);
}
""" % NOISE_LIB

## Rock painted in ink wash: lit only by a fixed painterly light, streaked
## with vertical brush marks, darker where it turns away (an ink outline) and
## fading into the mist toward its foot.
const INK_ROCK_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec4 ink : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 wash : source_color = vec4(0.85, 0.8, 0.7, 1.0);
uniform float foot_y = -44.0;
uniform float fade_h = 26.0;
uniform float wash_max = 0.8;
varying vec3 wpos;
varying vec3 wnorm;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wnorm);
	float lit = clamp(dot(n, normalize(vec3(-0.4, 0.8, 0.45))), 0.0, 1.0);
	float streak = fbm(vec2((wpos.x - wpos.z) * 0.35, wpos.y * 0.05));
	vec3 col = ink.rgb * (0.6 + 0.55 * lit) * (0.8 + 0.35 * streak);
	float rim = 1.0 - abs(dot(normalize(CAMERA_POSITION_WORLD - wpos), n));
	col *= 1.0 - 0.45 * smoothstep(0.6, 0.97, rim);
	float foot = 1.0 - smoothstep(foot_y, foot_y + fade_h, wpos.y);
	ALBEDO = mix(col, wash.rgb, foot * wash_max);
}
""" % NOISE_LIB

## The horizon: four layers of karst ridges round the whole valley, far ones
## pale and high, near ones darker and lower, each darkest along its ridgeline
## and paling into mist below it, as in a hanging-scroll landscape.
const RIDGE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 far_col : source_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform vec4 near_col : source_color = vec4(0.3, 0.35, 0.3, 1.0);
uniform vec4 haze_col : source_color = vec4(0.8, 0.75, 0.65, 1.0);
uniform float y0 = -44.0;
uniform float y1 = -0.5;
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float a = atan(wpos.z, wpos.x);
	float h = (wpos.y - y0) / (y1 - y0);
	vec3 col = vec3(0.0);
	float hit = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = float(i) / 3.0;
		vec2 q = vec2(cos(a), sin(a)) * mix(2.2, 4.5, k) + vec2(float(i) * 3.7, float(i) * 1.3);
		float top = mix(0.5, 0.1, k) + pow(fbm(q), 2.4) * mix(1.3, 0.9, k);
		if (h < top) {
			vec3 c = mix(far_col.rgb, near_col.rgb, k);
			c = mix(c, haze_col.rgb, smoothstep(0.0, mix(0.3, 0.22, k), top - h) * 0.7);
			col = c;
			hit = 1.0;
		}
	}
	if (hit < 0.5) {
		discard;
	}
	ALBEDO = mix(haze_col.rgb, col, smoothstep(0.0, 0.12, h));
}
""" % NOISE_LIB

## A painted frame over the whole view, drawn last: the corners darken a
## little into warm ink, and a band of haze hangs across the top of the screen
## (the far distance), so the eye settles on the arena in the middle. The
## middle of the screen is left untouched.
const VEIL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 edge_col : source_color = vec4(0.2, 0.12, 0.08, 1.0);
uniform vec4 top_col : source_color = vec4(0.9, 0.85, 0.75, 1.0);
uniform float edge_strength = 0.35;
uniform float top_strength = 0.3;
void vertex() {
	POSITION = vec4(VERTEX.x * 2.0, VERTEX.y * 2.0, 0.5, 1.0);
}
void fragment() {
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float edge = smoothstep(0.85, 1.6, length(p * vec2(0.85, 1.0))) * edge_strength;
	float top = smoothstep(0.55, 1.0, -p.y) * top_strength;
	ALBEDO = mix(edge_col.rgb, top_col.rgb, top / max(top + edge, 0.001));
	ALPHA = clamp(top + edge, 0.0, 1.0);
}
"""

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
%s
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
""" % NOISE_LIB

var palette: Dictionary = DEFAULT_PALETTE.duplicate()
## Themed props of the current arena; freed and rebuilt by apply().
var layer: Node3D

var _env: Environment
var _sky_mat := ProceduralSkyMaterial.new()
var _mist_shader := Shader.new()
var _lake_shader := Shader.new()
var _fall_shader := Shader.new()
var _lake_mat := ShaderMaterial.new()
var _fall_mat := ShaderMaterial.new()
var _lake_mist_mats: Array[ShaderMaterial] = []
var _puff_mat: StandardMaterial3D  ## the mist rising off the lake
## The reflections are soft dark silhouettes, as in an ink painting: unlit and
## unfogged, so the scene's fog does not wash them out under the water.
var _mirror_leaf_mat := StandardMaterial3D.new()
var _mirror_stalk_mat := StandardMaterial3D.new()
var _mirror_karst_mat := StandardMaterial3D.new()
var _floor_mat: ShaderMaterial
var _band_mats: Array[ShaderMaterial] = []
var _wisp_mat: ShaderMaterial
var _tier_mats: Array[StandardMaterial3D] = []  ## per tier: canopy, bamboo
var _rock_mat := StandardMaterial3D.new()
var _top_mat := StandardMaterial3D.new()
var _ink_shader := Shader.new()
var _karst_mat := ShaderMaterial.new()
var _karst_top_mat := ShaderMaterial.new()
var _ridge_mat := ShaderMaterial.new()
var _veil_mat := ShaderMaterial.new()
var _lacquer_mat := StandardMaterial3D.new()
var _gold_mat := StandardMaterial3D.new()
var _tile_mat := StandardMaterial3D.new()
var _stalk_mat := StandardMaterial3D.new()
var _canopy_mat := StandardMaterial3D.new()
var _depths: Node3D       ## the shared valley
var _lake: Node3D         ## the lake, its mist and waterfalls
var _mirror: Node3D       ## the valley upside down under the lake: its reflection
var _abyss: Node3D        ## the deep mist bands and valley floor, for arenas without the lake
var _underside: Node3D    ## the platform's rocky underside
var _platform: Node3D     ## the client's platform disc; its scale is the arena radius
var _leaves: CPUParticles3D
var _ridges: MeshInstance3D  ## the horizon ring, centred on the arena
var _leaf_mat := StandardMaterial3D.new()
var _crag_top: CylinderMesh
var _crag_rock: CylinderMesh
var _crag_knob: CylinderMesh
var _stalk_mesh: CylinderMesh
var _canopy_mesh := SphereMesh.new()
var _spray_mesh: ArrayMesh  ## a feathery spray of bamboo leaves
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
# Swaying nodes (hanging lanterns) and glowing materials that breathe softly.
var _sway_nodes: Array[Node3D] = []
var _sway_amp: PackedFloat32Array = []
var _sway_speed: PackedFloat32Array = []
var _sway_phase: PackedFloat32Array = []
var _glow_mats: Array[StandardMaterial3D] = []
var _glow_base: PackedFloat32Array = []
## The current arena's id (from its ArenaView's script), for BackdropScenery.
var arena_id := Rules.DEFAULT_ARENA


## Builds the shared layers and takes over env's background and fog. platform,
## if given, is the node scaled to the arena radius; the underside follows it.
func setup(env: Environment, platform: Node3D = null) -> void:
	_env = env
	_platform = platform
	_rng.seed = SEED
	_mist_shader.code = MIST_SHADER
	_lake_shader.code = LAKE_SHADER
	_fall_shader.code = FALL_SHADER
	_ink_shader.code = INK_ROCK_SHADER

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
	env.fog_depth_begin = FOG_BEGIN
	env.fog_depth_end = FOG_END
	env.fog_depth_curve = 1.0
	env.fog_density = FOG_DENSITY
	env.fog_sky_affect = 0.35
	env.fog_height = -6.0
	env.fog_height_density = 0.013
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
	_build_ridges()
	_build_veil()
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
	_sway_nodes.clear()
	_sway_amp.clear()
	_sway_speed.clear()
	_sway_phase.clear()
	_glow_mats.clear()
	_glow_base.clear()
	remove_child(layer)
	layer.free()
	layer = Node3D.new()
	layer.name = "Themed"
	add_child(layer)
	_rng.seed = SEED + 1
	arena_id = _arena_id(view)
	if view != null:
		view.build_backdrop(self)
	BackdropScenery.build(self, arena_id)


## The arena an ArenaView shows: its script's file name, or the dojo for the
## plain base class.
static func _arena_id(view: ArenaView) -> String:
	if view != null and view.has_meta("arena_id"):
		return String(view.get_meta("arena_id"))  # ArenaView.make's id: a Golf-Fu hole's own, not "golf_fu"
	if view == null or view.get_script() == null:
		return Rules.DEFAULT_ARENA
	return Rules.clean_arena((view.get_script() as Script).resource_path.get_file().get_basename())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for i in _bob_nodes.size():
		_bob_nodes[i].position.y = _bob_base[i] + _bob_amp[i] * sin(_time * _bob_speed[i] + _bob_phase[i])
	for i in _orbit_nodes.size():
		_orbit_nodes[i].rotation.y += _orbit_speed[i] * delta
	for i in _sway_nodes.size():
		var w := _time * _sway_speed[i] + _sway_phase[i]
		_sway_nodes[i].rotation.x = _sway_amp[i] * sin(w)
		_sway_nodes[i].rotation.z = _sway_amp[i] * 0.6 * sin(w * 0.73 + 1.3)
	for i in _glow_mats.size():
		_glow_mats[i].emission_energy_multiplier = _glow_base[i] * (0.92 + 0.08 * sin(_time * 0.6 + i * 1.7))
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


## A floating rock crag of radius r whose flat top is centred on pos;
## returns the top's node so props can stand on it. It bobs gently.
func crag(pos: Vector3, r: float, parent: Node3D = null) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	(parent if parent != null else layer).add_child(root)
	var body := Node3D.new()
	body.scale = Vector3.ONE * r
	body.rotation.y = rand(0.0, TAU)
	root.add_child(body)
	part(body, _crag_top, _top_mat, Vector3(0, -0.12, 0))
	part(body, _crag_rock, _rock_mat, Vector3(0, -0.24 - 0.8, 0))
	part(body, _crag_knob, _rock_mat, Vector3(0.35, -0.5 - 0.45, 0.2))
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
			var spray := part(stalk, _spray_mesh, _canopy_mat, Vector3(rand(-0.5, 0.5) * c, hh * (1.0 - 0.13 * f), rand(-0.5, 0.5) * c),
				Vector3(rand(-0.3, 0.3), rand(0.0, TAU), rand(-0.3, 0.3)))
			spray.scale = Vector3(c * 1.5, c * 1.3, c * 1.5)


## The feathery spray of bamboo leaves bamboo() crowns its stalks with (a
## metre across, blades drooping), for other bamboo drawn in the same style.
func leaf_spray_mesh() -> ArrayMesh:
	return _spray_mesh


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
	p.amount = maxi(1, int(amount * GameSettings.particle_density()))  # the graphics quality preset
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


## Swings node gently about its own origin (a hanging lantern from its hook),
## up to amp radians.
func sway(node: Node3D, amp: float, speed: float) -> void:
	_sway_nodes.append(node)
	_sway_amp.append(amp)
	_sway_speed.append(speed)
	_sway_phase.append(rand(0.0, TAU))


## A glowing paper material (lanterns) of colour c whose glow breathes very
## slowly around energy, never flashing.
func glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := mat(c, c, energy)
	_glow_mats.append(m)
	_glow_base.append(energy)
	return m


## A soft round dot texture, for billboards.
func soft_dot() -> Texture2D:
	return _puff


# --- The shared valley -----------------------------------------------------

func _build_resources() -> void:
	_crag_top = cyl(1.0, 0.96, 0.24, 9)
	_crag_rock = cyl(0.97, 0.06, 1.6, 7)
	_crag_knob = cyl(0.45, 0.0, 0.9, 6)
	_stalk_mesh = cyl(1.0, 1.0, 1.0, 5)
	_canopy_mesh.radius = 1.0
	_canopy_mesh.height = 2.0
	_canopy_mesh.radial_segments = 8
	_canopy_mesh.rings = 4
	_spray_mesh = _leaf_spray()
	for m: StandardMaterial3D in [_rock_mat, _top_mat, _tile_mat, _stalk_mat, _canopy_mat]:
		m.roughness = 1.0
	_canopy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_karst_mat.shader = _ink_shader
	_karst_top_mat.shader = _ink_shader
	_karst_top_mat.set_shader_parameter("wash_max", 0.6)
	_lacquer_mat.roughness = 0.45
	_gold_mat.metallic = 0.7
	_gold_mat.roughness = 0.35
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	for m: StandardMaterial3D in [_mirror_leaf_mat, _mirror_stalk_mat, _mirror_karst_mat]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mirror_leaf_mat.vertex_color_use_as_albedo = true
	_mirror_stalk_mat.vertex_color_use_as_albedo = true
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
	_abyss = Node3D.new()
	_depths.add_child(_abyss)
	_lake = Node3D.new()
	_depths.add_child(_lake)
	# Mirrors y about the lake's surface; Godot flips the winding for a
	# negative-determinant transform, so the copies under it render correctly.
	_mirror = Node3D.new()
	_mirror.transform = Transform3D(Basis.from_scale(Vector3(1, -1, 1)), Vector3(0, 2.0 * LAKE_Y, 0))
	_depths.add_child(_mirror)
	_floor_mat = _sheet_mat(Color.WHITE, Color.GRAY, 0.0, 0.2, 1.0, 0.02, Vector2(0.1, 0.05))
	var plane := PlaneMesh.new()
	plane.size = Vector2(LAYER_SIZE, LAYER_SIZE)
	part(_abyss, plane, _floor_mat, Vector3(0, FLOOR_Y, 0))
	for b in MIST_BANDS:
		var m := _sheet_mat(Color.WHITE, Color.GRAY, 0.5, 0.22, b.y, 0.028, Vector2(b.z, b.z * 0.35))
		_band_mats.append(m)
		var sheet := PlaneMesh.new()
		var size := LAYER_SIZE * clampf(-b.x / 70.0, 0.35, 1.0)
		sheet.size = Vector2(size, size)
		part(_depths if b.x > LAKE_Y else _abyss, sheet, m, Vector3(0, b.x, 0))
	_build_lake()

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
		var kr := rand(4.0, 9.0) * (0.6 + d / 150.0)
		var crown := karst(at, _karst_foot(kr), kr, karsts)
		if i % 5 == 1:
			pagoda(crown, Vector3.ZERO, 3 + i % 2, 0.9 + d / 100.0)
	_build_waterfalls(karsts)
	# Their reflections: the same meshes, shared, under the mirror.
	var mirrored := karsts.duplicate()
	_mirror.add_child(mirrored)
	for mi in mirrored.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _mirror_karst_mat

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
				tops.append(Transform3D(b * Basis.from_scale(Vector3(c * 1.5, c * 1.3, c * 1.5)), at + side))
	for j in 2:
		var m := StandardMaterial3D.new()
		m.roughness = 1.0
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_tier_mats.append(m)
	_multi(_spray_mesh, _tier_mats[k * 2], tops, _mirror_leaf_mat)
	_multi(_stalk_mesh, _tier_mats[k * 2 + 1], stalks, _mirror_stalk_mat)


## Draws mesh at every transform in one call, and its reflection with mirror_m.
func _multi(mesh: Mesh, m: Material, xforms: Array[Transform3D], mirror_m: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		var v := rand(0.78, 1.08)
		mm.set_instance_color(i, Color(v, v, v))
	for k in 2:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m if k == 0 else mirror_m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_depths if k == 0 else _mirror).add_child(mi)


## The base_y for a karst of radius r whose foot is at the lake's surface, so
## its reflection does not poke up through the water.
func _karst_foot(r: float) -> float:
	return LAKE_Y + r * 0.3


## The lake surface, mist lying on it and puffs of mist rising off it.
func _build_lake() -> void:
	_lake_mat.shader = _lake_shader
	var water := PlaneMesh.new()
	water.size = Vector2(LAYER_SIZE, LAYER_SIZE)
	part(_lake, water, _lake_mat, Vector3(0, LAKE_Y, 0))
	for b in LAKE_MIST:
		var m := _sheet_mat(Color.WHITE, Color.GRAY, 0.6, 0.25, b.y, 0.04, Vector2(b.z, b.z * 0.3))
		m.set_shader_parameter("edge_fade", 0.6)
		_lake_mist_mats.append(m)
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(LAYER_SIZE * 0.6, LAYER_SIZE * 0.6)
		part(_lake, sheet, m, Vector3(0, b.x, 0))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 70.0
	pm.emission_ring_inner_radius = CLEAR_RADIUS + 4.0
	pm.emission_ring_height = 1.0
	pm.direction = Vector3(0.3, 1.0, 0.1)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(0.05, 0.02, 0.0)
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.2))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	pm.color_ramp = fade_ramp(Color(1, 1, 1, 0.3), 0.4)
	var puffs := particles(Vector3(0, LAKE_Y + 0.5, 0), LAKE_PUFFS, 16.0, pm, 12.0, Color.WHITE, false, _lake)
	_puff_mat = (puffs.draw_pass_1 as QuadMesh).material as StandardMaterial3D


## Waterfalls pouring off karst cliffs into the lake, with spray at the foot.
func _build_waterfalls(karsts: Node3D) -> void:
	_fall_mat.shader = _fall_shader
	var spray := plume(Color(1, 1, 1, 0.45), 1.2, 1.5)
	for f in WATERFALLS:
		karst(Vector3(f.x, f.y, f.z), _karst_foot(f.w), f.w, karsts)
		var h := f.y - LAKE_Y
		var quad := QuadMesh.new()
		quad.size = Vector2(f.w * 0.45, h)
		# On the cliff's face toward the arena, facing it.
		var toward := Vector3(-f.x, 0, -f.z).normalized()
		var at := Vector3(f.x, f.y - h * 0.5 - f.w * 0.2, f.z) + toward * f.w * 0.85
		var fall := part(_lake, quad, _fall_mat, at)
		fall.rotation.y = atan2(toward.x, toward.z)
		particles(Vector3(at.x, LAKE_Y + 0.5, at.z) + toward * 0.5, 22, 7.0, spray, 5.0, Color.WHITE, false, _lake)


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


## A spray of bamboo leaves about a metre across: seven slim blades fanning
## out from the twig and drooping at their tips, like brush strokes.
func _leaf_spray() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := 7
	for k in blades:
		var a := TAU * (float(k) + rand(-0.25, 0.25)) / blades
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var length := rand(0.75, 1.05)
		var w := 0.09
		var root := Vector3(0, 0.05, 0)
		var mid := d * length * 0.45 + Vector3(0, 0.02, 0)
		var tip := d * length + Vector3(0, -0.35 * length, 0)
		for p: Vector3 in [root, mid - side * w, mid + side * w, mid - side * w, tip, mid + side * w]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	return st.commit()


## The horizon ring of painted ridges, beyond the lake and the valley.
func _build_ridges() -> void:
	var sh := Shader.new()
	sh.code = RIDGE_SHADER
	_ridge_mat.shader = sh
	var ring := CylinderMesh.new()
	ring.top_radius = RIDGE_RADIUS
	ring.bottom_radius = RIDGE_RADIUS
	ring.height = RIDGE_TOP - LAKE_Y
	ring.cap_top = false
	ring.cap_bottom = false
	ring.radial_segments = 96
	ring.rings = 1
	_ridge_mat.set_shader_parameter("y0", LAKE_Y)
	_ridge_mat.set_shader_parameter("y1", RIDGE_TOP)
	_ridges = part(self, ring, _ridge_mat, Vector3(0, (RIDGE_TOP + LAKE_Y) * 0.5, 0))
	_ridges.name = "Ridges"


## The painted frame (VEIL_SHADER): a quad its shader stretches over the
## whole screen, kept far below the arena so it never counts as in the way.
func _build_veil() -> void:
	var sh := Shader.new()
	sh.code = VEIL_SHADER
	_veil_mat.shader = sh
	_veil_mat.render_priority = Material.RENDER_PRIORITY_MAX
	var quad := QuadMesh.new()
	var mi := part(self, quad, _veil_mat, Vector3(0, FLOOR_Y, 0))
	mi.name = "Veil"
	mi.extra_cull_margin = 16384.0
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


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
	_env.fog_depth_begin = float(palette.get("fog_begin", FOG_BEGIN))
	_env.fog_depth_end = float(palette.get("fog_end", FOG_END))
	_env.fog_density = float(palette.get("fog_density", FOG_DENSITY))
	_env.fog_height_density = float(palette.get("fog_height_density", 0.013))
	_env.ambient_light_color = palette.get("ambient", AMBIENT) as Color
	_env.ambient_light_energy = float(palette.get("ambient_energy", AMBIENT_ENERGY))
	_floor_mat.set_shader_parameter("light_col", colour("floor"))
	_floor_mat.set_shader_parameter("shade_col", colour("floor_shade"))
	_floor_mat.set_shader_parameter("energy", float(palette.get("floor_energy", 1.0)))
	for m: ShaderMaterial in _band_mats + _lake_mist_mats + [_wisp_mat]:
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
	var wash := mist.lerp(haze, 0.55)
	_karst_mat.set_shader_parameter("ink", colour("karst").darkened(0.12))
	_karst_top_mat.set_shader_parameter("ink", colour("karst_top"))
	for m: ShaderMaterial in [_karst_mat, _karst_top_mat]:
		m.set_shader_parameter("wash", wash)
		m.set_shader_parameter("foot_y", LAKE_Y if bool(palette.get("lake", true)) else LAKE_Y - 20.0)
	_veil_mat.set_shader_parameter("edge_col", colour("deep").lerp(Color("2a160c"), 0.5))
	_veil_mat.set_shader_parameter("top_col", haze.lerp(colour("sky_horizon"), 0.45))
	_ridge_mat.set_shader_parameter("haze_col", haze.lerp(colour("sky_horizon"), 0.35))
	_ridge_mat.set_shader_parameter("far_col", haze.lerp(colour("karst"), 0.35).lerp(colour("sky_horizon"), 0.15))
	_ridge_mat.set_shader_parameter("near_col", colour("karst").lerp(colour("karst_top"), 0.35).darkened(0.35).lerp(haze, 0.15))
	_lacquer_mat.albedo_color = colour("lacquer")
	_gold_mat.albedo_color = colour("gold")
	_tile_mat.albedo_color = colour("tile")
	_stalk_mat.albedo_color = colour("bamboo")
	_canopy_mat.albedo_color = colour("canopy")
	_leaves.color = colour("leaf")
	_leaves.visible = bool(palette.get("leaves", true))
	_leaves.emitting = _leaves.visible
	_ridges.visible = bool(palette.get("ridges", true))
	var depths := bool(palette.get("depths", true))
	_depths.visible = depths
	_underside.visible = depths and bool(palette.get("underside", true))
	# The lake takes its colours from the palette unless an arena sets them:
	# water is its deep body, water_sky what it mirrors at a low angle.
	var lake := bool(palette.get("lake", true))
	_lake.visible = lake
	_mirror.visible = lake
	_abyss.visible = not lake
	var water: Color = palette.get("water", colour("deep").lerp(colour("canopy"), 0.3).lerp(haze, 0.3))
	var water_sky: Color = palette.get("water_sky", mist.lerp(colour("sky_horizon"), 0.35).lerp(haze, 0.2))
	_lake_mat.set_shader_parameter("deep_col", water)
	_lake_mat.set_shader_parameter("sky_col", water_sky)
	_lake_mat.set_shader_parameter("haze_col", haze)
	_lake_mat.set_shader_parameter("glint_col", colour("sky_horizon").lerp(Color.WHITE, 0.5))
	_fall_mat.set_shader_parameter("water_col", water.lerp(mist, 0.5))
	_fall_mat.set_shader_parameter("foam_col", mist.lerp(Color.WHITE, 0.5))
	_puff_mat.albedo_color = mist
	_mirror_leaf_mat.albedo_color = colour("canopy").lerp(water, 0.35).darkened(0.25)
	_mirror_stalk_mat.albedo_color = colour("bamboo").lerp(water, 0.35).darkened(0.25)
	_mirror_karst_mat.albedo_color = colour("karst").lerp(water, 0.45).darkened(0.2)
