class_name MistReveal
extends Node3D
## The Round-start reveal (client only, look only): when a Round's countdown
## begins the whole Arena is shrouded in thick ink-wash mist that curls and
## breathes in, then a gust tears it away from the centre outward. Its shock
## ring and the mist piled up in front of it rush off the platform in long
## streaks, rising toward the camera, and wisps flung up off the floor trail
## behind. The camera pulls back as the mist breathes in, then punches in
## with the gust.
##
## Two parts, both anchored in the world so they move with the camera shake:
## - the veil, a screen-filling canvas shader that casts each pixel's ray onto
##   a sheet of mist over the Arena (its height rises after the gust), so the
##   torn hole is a true circle on the floor in perspective;
## - the puffs, billboarded mist clouds at fighter height (one MultiMesh),
##   flung outward and up as the edge passes them, for depth over the floor.
##
## It is over by LIFE, well inside Rules.COUNTDOWN, so it never hides a Fighter
## who can act. Call setup() once, then play() as a Round's countdown starts.

signal gust  ## the moment the mist is torn away (the client shakes and whooshes)

const LIFE := 1.75     ## seconds from the shroud to a clear Arena
const GUST_AT := 0.38  ## the shroud breathes in until the gust
const FADE_FROM := 1.2  ## the last of the veil fades out from here to LIFE
const REVEAL_TIME := 1.05  ## seconds for the torn edge to cross the screen
const REVEAL_MAX := 30.0   ## metres from the centre the torn edge reaches
const RING_TIME := 0.75  ## the shock ring fades over this long
const PUFFS := 64
const PUFF_LIFE := 0.5
const LAYER := 0  ## under the HUD's layer (1), over the 3D world

var _t: float = LIFE
var _frozen := false  ## seek(): hold a moment (the debug gallery)
var _gusted := true
var _camera: Camera3D = null
var _layer: CanvasLayer
var _veil: ColorRect
var _veil_mat: ShaderMaterial
var _puffs: MultiMeshInstance3D
var _puff_seed: Array[Vector4] = []  ## angle, radius, height, size


func setup(camera: Camera3D) -> void:
	_camera = camera
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	add_child(_layer)
	_veil = ColorRect.new()
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = VEIL_SHADER % NOISE
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = sh
	_veil.material = _veil_mat
	_layer.add_child(_veil)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for i in PUFFS:
		var r := sqrt(rng.randf()) * (Rules.ARENA_RADIUS + 3.0)
		_puff_seed.append(Vector4(rng.randf() * TAU, r, rng.randf_range(0.4, 2.4), rng.randf_range(2.2, 4.2)))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var psh := Shader.new()
	psh.code = PUFF_SHADER % NOISE
	var pmat := ShaderMaterial.new()
	pmat.shader = psh
	quad.material = pmat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = PUFFS
	_puffs = MultiMeshInstance3D.new()
	_puffs.multimesh = mm
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 30, 120))
	add_child(_puffs)
	_apply()


## Starts the reveal, already `at` seconds in (a snapshot can arrive late).
func play(at := 0.0) -> void:
	_frozen = false
	_t = maxf(at, 0.0)
	_gusted = _t >= GUST_AT + 0.2  # too late for the gust's punch: just finish quietly
	_apply()


## Holds the reveal at moment t (debug gallery).
func seek(t: float) -> void:
	_frozen = true
	_t = t
	_gusted = true
	_apply()


func stop() -> void:
	_frozen = false
	_t = LIFE
	_apply()


func active() -> bool:
	return _t < LIFE


## Degrees to add to the camera's field of view: wide as the mist breathes in,
## a punch in with the gust, settling back to nothing.
func fov_offset() -> float:
	if _t >= LIFE:
		return 0.0
	if _t < GUST_AT:
		return 3.5 * ease(_t / GUST_AT, 0.5)
	var g := _t - GUST_AT
	var snap := exp(-g * 22.0)
	return (3.5 * snap - 4.0 * (1.0 - snap) * exp(-g * 2.6)) * (1.0 - smoothstep(LIFE - GUST_AT - 0.35, LIFE - GUST_AT, g))


func _process(delta: float) -> void:
	if _t >= LIFE and not _veil.visible:
		return
	if not _frozen:
		_t += delta
	if not _gusted and _t >= GUST_AT:
		_gusted = true
		gust.emit()
	_apply()


## The torn edge's radius g seconds after the gust: a violent burst, slowing.
static func reveal_radius(g: float) -> float:
	var u := clampf(g / REVEAL_TIME, 0.0, 1.0)
	return REVEAL_MAX * (1.0 - pow(1.0 - u, 2.4))


## When (seconds after the gust) the torn edge reaches radius r.
static func reveal_reaches(r: float) -> float:
	var f := clampf(r / REVEAL_MAX, 0.0, 0.999)
	return REVEAL_TIME * (1.0 - pow(1.0 - f, 1.0 / 2.4))


func _apply() -> void:
	var on := _t < LIFE and _camera != null
	_veil.visible = on
	_puffs.visible = on
	if not on:
		return
	var g := _t - GUST_AT
	var cam := _camera.global_transform
	var vp := _veil.get_viewport_rect().size
	_veil_mat.set_shader_parameter("cam_pos", cam.origin)
	_veil_mat.set_shader_parameter("cam_x", cam.basis.x)
	_veil_mat.set_shader_parameter("cam_y", cam.basis.y)
	_veil_mat.set_shader_parameter("cam_z", cam.basis.z)
	_veil_mat.set_shader_parameter("tan_half_fov", tan(deg_to_rad(_camera.fov) * 0.5))
	_veil_mat.set_shader_parameter("aspect", vp.x / maxf(vp.y, 1.0))
	_veil_mat.set_shader_parameter("t", _t)
	_veil_mat.set_shader_parameter("since_gust", g)
	_veil_mat.set_shader_parameter("reveal", reveal_radius(g - 0.03) if g > 0.03 else -1.0)
	# The shock ring races just ahead of the torn edge.
	var ru := clampf(g / RING_TIME, 0.0, 1.0)
	_veil_mat.set_shader_parameter("ring", reveal_radius(g) * 1.15 + 1.2 if g > 0.0 else -10.0)
	_veil_mat.set_shader_parameter("ring_fade", (1.0 - ru) * smoothstep(0.0, 0.04, g))
	_veil_mat.set_shader_parameter("lift", 0.6 + 7.0 * smoothstep(0.0, 1.1, g))
	# Slow curl while it breathes in, a hard twist from the gust.
	var swirl := 0.35 * _t + (1.1 * (1.0 - exp(-maxf(g, 0.0) * 3.5)) if g > 0.0 else 0.0)
	_veil_mat.set_shader_parameter("swirl", swirl)
	_veil_mat.set_shader_parameter("veil", 1.0 - smoothstep(FADE_FROM, LIFE, _t))
	_veil_mat.set_shader_parameter("flash", exp(-g * 9.0) if g > 0.0 else 0.0)
	_place_puffs(g, swirl)


## The puffs sit swirling slowly over the floor until the torn edge reaches
## them, then fly outward and up, swelling and thinning.
func _place_puffs(g: float, swirl: float) -> void:
	var mm := _puffs.multimesh
	for i in PUFFS:
		var s := _puff_seed[i]
		var ang := s.x + swirl / (1.0 + s.y * 0.12)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var pos := dir * s.y + Vector3.UP * s.z
		var size := s.w
		var alpha := 0.0
		var leave := reveal_reaches(s.y) + 0.02
		var since := g - leave
		if since > 0.0:
			var k := since / PUFF_LIFE
			if k < 1.0:
				# Flung: fast at first, the drag of the air slowing it.
				pos += dir * (14.0 * (1.0 - exp(-since * 3.0)) / 3.0) + Vector3.UP * (5.0 * since)
				size *= 1.0 + 1.6 * k
				alpha = 0.75 * (1.0 - k) * (1.0 - k)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * 1.5, size, size)), pos))
		mm.set_instance_custom_data(i, Color(alpha, float(i) * 0.137, ang, 0.0))


## Value noise and fBm shared by both shaders.
const NOISE := """
float mh(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float mn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(mh(i), mh(i + vec3(1, 0, 0)), f.x), mix(mh(i + vec3(0, 1, 0)), mh(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(mh(i + vec3(0, 0, 1)), mh(i + vec3(1, 0, 1)), f.x), mix(mh(i + vec3(0, 1, 1)), mh(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int k = 0; k < 5; k++) {
		s += a * mn(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s / 0.97;
}
"""

const VEIL_SHADER := """
shader_type canvas_item;
render_mode unshaded;

uniform vec3 cam_pos;
uniform vec3 cam_x;
uniform vec3 cam_y;
uniform vec3 cam_z;
uniform float tan_half_fov = 0.466;
uniform float aspect = 1.777;
uniform float t = 0.0;
uniform float since_gust = -1.0;
uniform float reveal = -1.0;
uniform float ring = -10.0;
uniform float ring_fade = 0.0;
uniform float lift = 0.6;
uniform float swirl = 0.0;
uniform float veil = 1.0;
uniform float flash = 0.0;

%s

void fragment() {
	vec2 ndc = vec2(SCREEN_UV.x * 2.0 - 1.0, 1.0 - SCREEN_UV.y * 2.0);
	vec3 dir = normalize(cam_x * ndc.x * tan_half_fov * aspect + cam_y * ndc.y * tan_half_fov - cam_z);
	vec2 p = (cam_pos + dir * ((lift - cam_pos.y) / min(dir.y, -0.03))).xz;
	float d = length(p);
	vec2 rd = p / max(d, 0.001);
	float g = max(since_gust, 0.0);

	// A vortex: the middle turns faster than the rim, so the banks curl.
	float a = swirl / (1.0 + d * 0.12);
	vec2 ps = vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
	// Breathing in before the gust, then pouring outward ever faster.
	float pre = clamp(t / 0.38, 0.0, 1.0);
	ps += rd * 1.6 * pre * pre * step(since_gust, 0.0);
	ps -= rd * (7.0 * g + 16.0 * g * g);

	// Billowing banks: domain-warped fBm.
	vec3 q = vec3(ps * 0.07, t * 0.2);
	vec2 w = vec2(fbm(q), fbm(q + vec3(5.2, 1.3, 2.8)));
	float bank = fbm(vec3(ps * 0.11 + w * 1.8, t * 0.3));
	// Streaks: around the circle fine, along the radius long.
	float st = fbm(vec3(rd * 5.5, d * 0.05 - g * 2.2));
	float streaky = smoothstep(0.0, 0.2, g);
	float dens = mix(bank, st, streaky * 0.55);

	// The torn hole, ragged, its edge softer as it grows.
	float rv = max(reveal, 0.0);
	float edge_n = fbm(vec3(rd * 2.6, t * 0.9));
	float rr = reveal + (edge_n - 0.5) * (1.5 + rv * 0.7) + (st - 0.5) * rv * 0.9;
	float soft = 0.5 + rv * 0.08;
	float outside = reveal < 0.0 ? 1.0 : smoothstep(rr - soft, rr + soft, d);
	// Wisps streaming out behind the edge.
	float behind = max(rr - d, 0.0);
	float trail = exp(-behind / (1.2 + rv * 0.12)) * (1.0 - outside);
	float wisp = smoothstep(0.5, 0.78, st) * trail * smoothstep(0.0, 0.12, g);
	// Mist piled up in front of the edge.
	float bow = reveal < 0.0 ? 0.0 : exp(-pow((d - rr - soft) / (0.8 + rv * 0.1), 2.0));
	// The shock ring: a broken ink-brush circle racing ahead.
	float rn = fbm(vec3(rd * 3.2, t * 1.5));
	float rw = 0.6 + 0.8 * fbm(vec3(rd * 2.0 + 4.0, 0.5));
	float ring_b = ring < 0.0 ? 0.0 : exp(-pow((d - ring) / ((0.35 + ring * 0.05) * rw), 2.0)) * smoothstep(0.25, 0.55, rn) * ring_fade;

	vec3 paper = vec3(0.95, 0.94, 0.91);
	vec3 wash = vec3(0.64, 0.67, 0.70);
	vec3 ink = vec3(0.10, 0.11, 0.13);
	float shade = smoothstep(0.32, 0.78, dens);
	vec3 col = mix(paper, wash, shade * mix(0.6, 0.85, streaky));
	// Light catching the tops of the banks.
	col = mix(col, vec3(1.0), smoothstep(0.35, 0.15, dens) * 0.35);
	// Ink tendrils: thin curling contours of the warped banks.
	float tend = 1.0 - smoothstep(0.0, 0.045, abs(bank - 0.58));
	float ink_amt = 0.16 + 0.3 * streaky;
	col = mix(col, wash * 0.55, tend * ink_amt);
	// Streak edges darker, like dry brush.
	col = mix(col, wash * 0.6, smoothstep(0.62, 0.8, st) * streaky * 0.6);
	col = mix(col, wash * 0.5, bow * 0.55);
	float alpha = outside * mix(0.985, 1.0, shade) + bow * 0.25 * outside;
	vec3 wcol = mix(paper, wash, 0.35);
	col = mix(wcol, col, clamp(alpha / max(alpha + wisp * 0.6, 0.001), 0.0, 1.0));
	alpha = max(alpha, wisp * 0.6);
	col = mix(col, ink, ring_b * 0.8);
	alpha = max(alpha, ring_b * 0.85);
	col = mix(col, vec3(1.0), flash * 0.6);
	COLOR = vec4(col, clamp(alpha * veil, 0.0, 1.0));
}
"""

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

varying vec4 cd;

%s

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	cd = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 c = UV - 0.5;
	float n = fbm(vec3(UV * 3.0, cd.y * 7.0));
	float blob = smoothstep(0.5, 0.15, length(c) + (n - 0.5) * 0.45);
	float shade = smoothstep(0.3, 0.8, n);
	ALBEDO = mix(vec3(0.95, 0.94, 0.91), vec3(0.62, 0.65, 0.69), shade * 0.7 + c.y * 0.3);
	ALPHA = clamp(cd.x * blob * (0.6 + 0.4 * n), 0.0, 1.0);
}
"""
