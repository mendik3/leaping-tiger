class_name CloudRunIn
extends Node3D
## The banks of cloud the camera dives through at a Round's start on the Sea
## of Clouds (client only, look only; MistReveal builds one in place of the
## bamboo forest there, and frees it after).
##
## A canyon of heaped cumulus along the camera's run on its side of the Arena
## (+z): banks to each side, a floor of cloud below and puffs overhead with
## gaps of sky between, a few lone puffs right on the camera's path that it
## bursts through, and a thick bank across its path just short of the Arena
## (the "wall") that parts with the gust, billows rolling aside and swelling as
## they thin, while shafts of the low sun fall through the gap. Painted like
## the arena's own clouds: warm white tops lit gold from the low sun ahead and
## to the left, lilac in shade, gold linings where the sun is behind them, and
## paler with distance. Every colour comes from the Backdrop palette.
##
## Three MultiMeshes (the wall's billows, the canyon's, sun shafts). The billows' transforms are set once
## in build(), sorted far to near so their soft edges blend right; drifting and
## parting happen in the vertex shader from a few uniforms, so update() only
## sets those (no per-frame work per billow, nothing allocated). Low quality:
## fewer, cheaper billows and no shafts.

const WALL_Z := Vector2(8.5, 15.0)   ## the bank across the path, short of the Arena
const WALL_HALF := 15.0
const PATH_HALF := 1.6               ## the camera's lane is clear this wide each side (bar the gates)
const SPLIT_TIME := 0.6              ## the wall rolls apart over this long after the gust
const CLEARING_Z := 24.0             ## billows nearer the Arena than this roll aside too
const SHAFTS := 12
## Where the sun is (towards it): low, ahead and to the left, as the arena's
## sea of cloud is lit.
const LIGHT_DIR := Vector3(-0.6, 0.6, -0.5)

var _billow_mats: Array[ShaderMaterial] = []  ## the wall's, then the canyon's
var _shaft_mm: MultiMesh = null
var _shaft_mat: ShaderMaterial = null


## Builds the canyon from the wall by the Arena back to z_to, behind where the
## camera starts. cheap: Low quality.
func build(bd: Backdrop, z_to: float, shaders: Dictionary, cheap: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5113
	var thin := 0.45 if cheap else 0.0  # a share of the lesser billows Low quality leaves out
	var wall: Array[Array] = []  # [position, size, custom]
	var items: Array[Array] = []
	# The wall: two rows of big billows across the path, heaped higher in the middle.
	for row in 2:
		var x := -WALL_HALF
		while x < WALL_HALF:
			var z := rng.randf_range(WALL_Z.x, WALL_Z.y) + row * 2.0
			var y := rng.randf_range(-3.0, 3.5) + 2.0 * (1.0 - absf(x) / WALL_HALF)
			var s := rng.randf_range(4.0, 6.5)
			wall.append([Vector3(x, y, z), Vector2(s * 1.3, s), Color(rng.randf(), _side(x, rng), 1.0, 0.95)])
			x += rng.randf_range(1.8, 2.8) * (1.4 if cheap else 1.0)
	# The canyon, following the dive down: banks each side, a floor below and
	# puffs above, gaps of sky between.
	var z := WALL_Z.y + 2.5
	while z < z_to:
		var py := _path_y(z, z_to - 6.0)
		for side: float in [-1.0, 1.0]:
			# A bank: a few billows heaped together, flat underneath.
			var bx := side * rng.randf_range(PATH_HALF + 1.2, 5.5)
			var by := py + rng.randf_range(-3.0, 1.0)
			for k in rng.randi_range(2, 4):
				if k > 0 and rng.randf() < thin:
					continue
				var s := rng.randf_range(1.8, 3.4) * (1.0 - 0.15 * k)
				var at := Vector3(bx + side * rng.randf_range(0.0, 2.5), by + k * 1.1 + rng.randf_range(-0.3, 0.6),
					z + rng.randf_range(-1.0, 1.0))
				items.append([at, Vector2(s * 1.35, s), Color(rng.randf(), side, 0.0, 0.9)])
			# Further out, bigger and paler.
			if rng.randf() > thin:
				var s := rng.randf_range(4.0, 7.0)
				items.append([Vector3(side * rng.randf_range(9.0, 18.0), py + rng.randf_range(-4.0, 3.0), z + rng.randf_range(-1.5, 1.5)),
					Vector2(s * 1.4, s), Color(rng.randf(), side, 0.0, 0.85)])
		# The cloud floor the camera skims over, and puffs overhead.
		if rng.randf() > thin * 0.5:
			var s := rng.randf_range(3.0, 5.0)
			items.append([Vector3(rng.randf_range(-6.0, 6.0), py - rng.randf_range(3.5, 6.0), z), Vector2(s * 1.6, s),
				Color(rng.randf(), _side(rng.randf_range(-1.0, 1.0), rng), 0.0, 0.9)])
		if rng.randf() < 0.55 and rng.randf() > thin:
			var s := rng.randf_range(2.5, 4.5)
			items.append([Vector3(rng.randf_range(-6.0, 6.0), py + rng.randf_range(4.5, 8.0), z), Vector2(s * 1.5, s),
				Color(rng.randf(), _side(rng.randf_range(-1.0, 1.0), rng), 0.0, 0.8)])
		z += rng.randf_range(2.2, 3.4)
	# The gates: lone puffs on the camera's path, which it bursts through.
	z = WALL_Z.y + 6.0
	while z < z_to - 6.0:
		var s := rng.randf_range(1.6, 2.6)
		items.append([Vector3(rng.randf_range(-1.0, 1.0), _path_y(z, z_to - 6.0) + rng.randf_range(-0.8, 0.8), z), Vector2(s * 1.3, s),
			Color(rng.randf(), _side(rng.randf_range(-1.0, 1.0), rng), 2.0, 0.8)])
		z += rng.randf_range(6.0, 9.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	# The wall stands over the floor's edge, which would cut its billows flat,
	# so it is drawn with no depth test; it is further off than the canyon, so
	# it goes first. The canyon is all outside the floor and keeps the depth
	# test, so the arena's drifting clouds hide what is behind them.
	_billows(wall, quad, shaders["billow_wall"], bd, cheap, 1)
	_billows(items, quad, shaders["billow"], bd, cheap, 2)

	if cheap:
		return
	# Shafts of the low sun slanting down through the gaps, along the run and
	# over the wall, so the parting lets them through.
	var beam := QuadMesh.new()
	beam.size = Vector2.ONE
	beam.center_offset = Vector3(0.0, 0.5, 0.0)  # from its foot up towards the sun
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = shaders["shaft"]
	_shaft_mat.render_priority = 3
	_shaft_mat.set_shader_parameter("light_col", bd.colour("sky_horizon").lerp(Color.WHITE, 0.35))
	_shaft_mm = _multi(beam, SHAFTS, _shaft_mat)
	var axis := LIGHT_DIR.normalized()
	for i in SHAFTS:
		var at := Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-4.0, 0.0), rng.randf_range(WALL_Z.x - 4.0, z_to))
		if i % 3 == 0:  # some over the gap the wall leaves
			at.z = rng.randf_range(WALL_Z.x - 6.0, WALL_Z.y)
		var length := rng.randf_range(26.0, 40.0)
		_shaft_mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, axis * length, Vector3.BACK), at))
		_shaft_mm.set_instance_custom_data(i, Color(1.0, rng.randf(), rng.randf_range(1.0, 2.8), rng.randf_range(0.5, 1.0)))


## One MultiMesh of billows, sorted far to near (the camera looks down -z all
## the run), so their soft edges blend right.
func _billows(items: Array[Array], quad: QuadMesh, shader: Shader, bd: Backdrop, cheap: bool, priority: int) -> void:
	items.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).z < (b[0] as Vector3).z)
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority  # over the arena's sea of cloud and MistReveal's puffs
	m.set_shader_parameter("top_col", bd.colour("mist"))
	m.set_shader_parameter("shade_col", bd.colour("mist_shade"))
	m.set_shader_parameter("gold_col", bd.colour("sky_horizon"))
	m.set_shader_parameter("haze_col", bd.colour("haze").lerp(bd.colour("mist"), 0.4))
	m.set_shader_parameter("light_dir", LIGHT_DIR.normalized())
	m.set_shader_parameter("wall_z", WALL_Z.y + 2.0)
	m.set_shader_parameter("clearing_z", CLEARING_Z)
	m.set_shader_parameter("cheap", cheap)
	_billow_mats.append(m)
	var mm := _multi(quad, items.size(), m)
	for i in items.size():
		var it: Array = items[i]
		var size := it[1] as Vector2
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), it[0] as Vector3))
		mm.set_instance_custom_data(i, it[2] as Color)


## The billow shader's code for the wall: the same, with no depth test.
static func wall_shader_code() -> String:
	return BILLOW_SHADER.replace("depth_draw_never,", "depth_draw_never, depth_test_disabled,")


## Roughly the camera's height as it dives past z (MistReveal.camera_at's dive,
## from z0 down to the run's end near the Arena), so the banks line its way down.
static func _path_y(z: float, z0: float) -> float:
	var u := clampf((z0 - z) / maxf(z0 - 18.0, 1.0), 0.0, 1.0)
	var f := pow(u, 1.0 / 1.35)
	return MistReveal.RUN_HEIGHT + MistReveal.DIVE_HEIGHT * (1.0 - f) * (1.0 - f)


## Which way a billow rolls aside when the clouds part.
static func _side(x: float, rng: RandomNumberGenerator) -> float:
	if absf(x) < 0.01:
		return 1.0 if rng.randf() < 0.5 else -1.0
	return signf(x)


func _multi(mesh: Mesh, n: int, mat: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-80, -40, -20), Vector3(160, 90, 120))
	add_child(mi)
	return mm


## The clouds at this moment (a pure function of its arguments, so seeking
## works). since_gust: seconds after the gust (negative before it); fade: 1
## solid, 0 gone; t: seconds in; shafts: how strongly the sun falls through.
func update(since_gust: float, fade: float, t: float, shafts := 1.0) -> void:
	var split := 0.0
	if since_gust > 0.0:
		split = 1.0 - pow(1.0 - clampf(since_gust / SPLIT_TIME, 0.0, 1.0), 2.4)
	for m in _billow_mats:
		m.set_shader_parameter("split", split)
		m.set_shader_parameter("fade", fade)
		m.set_shader_parameter("t", t)
	if _shaft_mat != null:
		# A glimpse of the sun: faint along the run, bright as the clouds part.
		var burst := smoothstep(-0.1, 0.25, since_gust) * (1.0 - 0.5 * smoothstep(0.4, 1.0, since_gust))
		_shaft_mat.set_shader_parameter("strength", (0.35 * shafts + 0.9 * burst) * fade)


## A billow: a camera-facing quad painted as a heaped cumulus puff, rounded by
## the low sun (gold on its lit side, lilac in shade, darker underneath, flat
## below), with a bright gold lining at its ragged edge where the sun is behind
## it, paling into the haze with distance and gone right at the lens (the
## camera bursts through it). Its centre drifts, and with the gust it rolls
## aside, rising or sinking, swelling and thinning.
## The wall's billows use it with no depth test (wall_shader_code()).
## INSTANCE_CUSTOM: seed, side (-1 or 1), kind (0 canyon, 1 wall, 2 gate), opacity.
const BILLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 top_col : source_color = vec4(1.0, 0.95, 0.89, 1.0);
uniform vec4 shade_col : source_color = vec4(0.72, 0.71, 0.85, 1.0);
uniform vec4 gold_col : source_color = vec4(1.0, 0.81, 0.58, 1.0);
uniform vec4 haze_col : source_color = vec4(0.95, 0.85, 0.77, 1.0);
uniform vec3 light_dir = vec3(-0.6, 0.6, -0.5);
uniform float wall_z = 17.0;
uniform float clearing_z = 24.0;
uniform float split = 0.0;
uniform float fade = 1.0;
uniform float t = 0.0;
uniform bool cheap = false;

varying vec4 cd;
varying float depth;
varying float part;

%s

float fbm3(vec3 p) {
	return (0.5 * mn(p) + 0.25 * mn(p * 2.03 + vec3(1.7, 9.2, 3.1)) + 0.125 * mn(p * 4.1 + vec3(5.3, 2.8, 7.4))) / 0.875;
}

void vertex() {
	cd = INSTANCE_CUSTOM;
	float seed = cd.x;
	vec3 c = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	// A slow drift and churn.
	c.x += 0.35 * sin(t * 0.5 + seed * 6.283);
	c.y += 0.2 * sin(t * 0.37 + seed * 11.0);
	// The parting: the wall first and furthest, the canyon by the Arena after it.
	float k = cd.z > 0.5 && cd.z < 1.5 ? 1.0 : smoothstep(clearing_z, wall_z, c.z);
	part = split * k;
	float centre = 1.0 - smoothstep(0.0, 15.0, abs(c.x));
	c.x += cd.y * part * (9.0 + 7.0 * fract(seed * 3.17) + 6.0 * centre);
	c.y += part * (fract(seed * 5.71) - 0.35) * 7.0;
	c.z -= part * 2.0 * fract(seed * 2.3);
	size *= 1.0 + 0.7 * part;
	// Facing the camera.
	vec3 w = c + INV_VIEW_MATRIX[0].xyz * VERTEX.x * size.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y * size.y;
	vec4 vp = VIEW_MATRIX * vec4(w, 1.0);
	depth = -vp.z;
	POSITION = PROJECTION_MATRIX * vp;
	if (fade <= 0.001 || part >= 0.999 || depth < 0.6) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);  // gone: no pixels to shade
	}
}

void fragment() {
	float seed = cd.x;
	vec2 c = UV - 0.5;
	c.y = -c.y;  // up is +
	vec3 q = vec3(UV * vec2(2.2, 1.8) + seed * 9.0, seed * 7.0 + t * 0.06);
	// The puff: heaped in round lobes on top (a cauliflower outline from noise
	// round its rim), flat underneath. The outline first, so the pixels outside
	// it cost little.
	vec2 e = c * vec2(1.0, c.y < 0.0 ? 1.6 : 1.0);
	float ang = atan(c.y, c.x);
	float lobes = mn(vec3(cos(ang) * 2.2 + seed * 13.0, sin(ang) * 2.2, seed * 3.0));
	float lobes2 = mn(vec3(cos(ang) * 5.0, sin(ang) * 5.0 + seed * 7.0, seed * 5.0 + 2.0));
	float rim_r = 0.86 + (lobes - 0.5) * 0.42 + (lobes2 - 0.5) * 0.16;
	float n = mn(q * 1.6);
	float r = length(e) * 2.0 + (n - 0.5) * 0.18;
	float blob = smoothstep(rim_r, rim_r - 0.07, r);
	blob *= smoothstep(0.5, 0.45, max(abs(c.x), abs(c.y)));  // never cut by the quad's edge
	if (blob < 0.01) {
		discard;
	}
	float n2 = cheap ? mn(q * 3.7 + 4.0) : fbm3(q * 2.3 + 4.0);
	// Rounded by the low sun, as if a ball, its inner lumps catching it with
	// soft creases between them.
	vec3 nrm = normalize(vec3(c.x * 2.0, c.y * 2.0, sqrt(max(1.0 - dot(c, c) * 4.0, 0.0)) + 0.2));
	vec3 l = normalize((VIEW_MATRIX * vec4(light_dir, 0.0)).xyz);
	float lit = clamp(dot(nrm, l) * 0.6 + 0.42 + (n2 - 0.5) * 0.85, 0.0, 1.0);
	vec3 col = mix(shade_col.rgb * 0.94, top_col.rgb, smoothstep(0.22, 0.78, lit));
	col = mix(col, gold_col.rgb * 1.05, smoothstep(0.7, 1.0, lit) * 0.55);
	col = mix(col, shade_col.rgb * 0.82, smoothstep(-0.05, -0.4, c.y) * 0.6);  // the shaded underside
	// The lining: where the sun is behind it, its rim glows gold.
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float behind = clamp(dot(-wv, normalize(light_dir)) * 0.6 + 0.4, 0.0, 1.0);
	float edge = smoothstep(rim_r - 0.22, rim_r - 0.03, r) * step(-0.1, c.y);
	col = mix(col, mix(gold_col.rgb, vec3(1.0), 0.3), edge * behind * 0.75);
	// Paler with distance; a touch darker and stronger close by.
	col *= mix(0.92, 1.0, smoothstep(2.0, 10.0, depth));
	col = mix(col, haze_col.rgb, 0.6 * smoothstep(10.0, 70.0, depth));
	ALBEDO = col;
	float a = blob * cd.w * (0.88 + 0.12 * n);
	a *= smoothstep(0.6, 3.5, depth);  // the camera bursts through
	a *= 1.0 - smoothstep(0.35, 1.0, part);  // thinning as it rolls aside
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
"""
