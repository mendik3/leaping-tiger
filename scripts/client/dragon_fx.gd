extends Node3D
## Lady Lung's effects (client only, look only, never in the sim): fixed
## pools drawn in a handful of draw calls, nothing made or freed per hit.
## - cloud puffs: a MultiMesh of soft lit spheres that drift, swell and fade
##   (round robin, the oldest overwritten);
## - billows: an opaque MultiMesh of lit cloud spheres placed fresh every
##   frame (the Cloud wave's storm wall);
## - glows: a MultiMesh of camera-facing glow dots, the first GLOWS of them
##   sparks that fly, fall and fade, the rest halos placed fresh every frame
##   (round the Pearl, her bolts, the imps' orbs);
## - shock rings: flat rings growing out over the floor and fading;
## - strokes: camera-facing ribbons (trails) and jagged lightning arcs, built
##   fresh every frame in one ImmediateMesh.
## The owner calls begin_frame(), adds this frame's billows, halos, ribbons
## and arcs, then end_frame(delta); bursts may be fired any time between.

const PUFFS := 260
const BILLOWS := 1200  ## DRAGON_WAVE_MAX waves of up to ~75 billows a row, 4 rows, across the whole floor
const GLOWS := 320
const HALOS := 64
const SHOCKS := 20
const SPARK_SCALE := 1.8   ## sparks drawn this much bigger than asked (they read small from the high camera)
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float core = smoothstep(0.3, 0.05, d);
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 1.5);
	ALBEDO = mix(COLOR.rgb, vec3(1.0, 0.99, 0.95), core * 0.45);
	ALPHA = clamp((halo * 1.1 + core) * COLOR.a, 0.0, 1.0);
}
"""

var _cloud_mm: MultiMesh
var _billow_mm: MultiMesh
var _glow_mm: MultiMesh
var _pp_pos := PackedVector3Array()
var _pp_vel := PackedVector3Array()
var _pp_data := PackedFloat32Array()   ## per puff: age, life, size, drag
var _pp_col := PackedColorArray()
var _pp_next := 0
var _sp_pos := PackedVector3Array()
var _sp_vel := PackedVector3Array()
var _sp_data := PackedFloat32Array()   ## per spark: age, life, size, gravity
var _sp_col := PackedColorArray()
var _sp_next := 0
var _sh_data := PackedFloat32Array()   ## per shock: x, y, z, age, life, r0, r1, half
var _sh_col := PackedColorArray()
var _sh_next := 0
var _billows_used := 0
var _halos_used := 0
var _strokes: ArrayMesh
var _sv := PackedVector3Array()        ## this frame's stroke triangles
var _sc := PackedColorArray()
var _rings: ArrayMesh
var _rv := PackedVector3Array()        ## this frame's shock ring triangles
var _rc := PackedColorArray()
var _arrays: Array = []
var _bill_buf := PackedFloat32Array()  ## the billows' MultiMesh buffer: 12 transform + 4 colour floats each
var _arc_rng := RandomNumberGenerator.new()
var _cam := Vector3(0, 30, 30)
var _time := 0.0
var rng := RandomNumberGenerator.new()  ## the view's own: effects are drawn only


func _ready() -> void:
	rng.seed = 2024
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 7
	var soft := StandardMaterial3D.new()
	soft.vertex_color_use_as_albedo = true
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft.roughness = 1.0
	soft.emission_enabled = true
	soft.emission = Color(0.16, 0.16, 0.2)
	_cloud_mm = _pool(sphere, soft, PUFFS)
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.roughness = 1.0
	solid.emission_enabled = true
	solid.emission = Color(0.04, 0.04, 0.08)
	_billow_mm = _pool(sphere, solid, BILLOWS)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var glow := ShaderMaterial.new()
	glow.shader = Shader.new()
	glow.shader.code = GLOW_SHADER
	_glow_mm = _pool(quad, glow, GLOWS + HALOS)
	_pp_pos.resize(PUFFS)
	_pp_vel.resize(PUFFS)
	_pp_data.resize(PUFFS * 4)
	_pp_col.resize(PUFFS)
	for i in PUFFS:
		_pp_data[i * 4 + 1] = -1.0  # free
	_sp_pos.resize(GLOWS)
	_sp_vel.resize(GLOWS)
	_sp_data.resize(GLOWS * 4)
	_sp_col.resize(GLOWS)
	for i in GLOWS:
		_sp_data[i * 4 + 1] = -1.0
	_sh_data.resize(SHOCKS * 8)
	_sh_col.resize(SHOCKS)
	for i in SHOCKS:
		_sh_data[i * 8 + 4] = -1.0
	_strokes = ArrayMesh.new()
	_rings = ArrayMesh.new()
	_arrays.resize(Mesh.ARRAY_MAX)
	_bill_buf.resize(BILLOWS * 16)
	for m: ArrayMesh in [_strokes, _rings]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		add_child(mi)


func _pool(mesh: Mesh, mat: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-200, -60, -200), Vector3(400, 160, 400))
	add_child(mi)
	return mm


# --- Bursts (any time) --------------------------------------------------------------

## One cloud puff: it swells to `size`, drifts at `vel` (slowing by `drag`) and fades over `life` s.
func puff(at: Vector3, vel: Vector3, size: float, life: float, col: Color, drag := 3.0) -> void:
	var i := _pp_next
	_pp_next = (_pp_next + 1) % PUFFS
	_pp_pos[i] = at
	_pp_vel[i] = vel
	_pp_data[i * 4] = 0.0
	_pp_data[i * 4 + 1] = life
	_pp_data[i * 4 + 2] = size
	_pp_data[i * 4 + 3] = drag
	_pp_col[i] = col


## A ring of puffs thrown out from `at` along the floor.
func puff_burst(at: Vector3, count: int, speed: float, col: Color, size := 0.6, life := 0.8) -> void:
	for k in count:
		var d := Vector2.from_angle(TAU * (float(k) + rng.randf()) / float(count)) * speed * rng.randf_range(0.5, 1.0)
		puff(at, Vector3(d.x, rng.randf_range(0.6, 2.0), d.y), size * rng.randf_range(0.7, 1.3), life * rng.randf_range(0.8, 1.2), col)


## One spark: a glowing dot flying at `vel`, falling by `grav`, shrinking and fading.
func spark(at: Vector3, vel: Vector3, size: float, life: float, col: Color, grav := 9.0) -> void:
	var i := _sp_next
	_sp_next = (_sp_next + 1) % GLOWS
	_sp_pos[i] = at
	_sp_vel[i] = vel
	_sp_data[i * 4] = 0.0
	_sp_data[i * 4 + 1] = life
	_sp_data[i * 4 + 2] = size * SPARK_SCALE
	_sp_data[i * 4 + 3] = grav
	_sp_col[i] = col


## A flash: a big glow that pops and fades where it is, over `life` s.
func flash(at: Vector3, size: float, col: Color, life := 0.18) -> void:
	spark(at, Vector3.ZERO, size, life, col, 0.0)


## A burst of sparks every way from `at`, mostly outward and up.
func spark_burst(at: Vector3, count: int, speed: float, col: Color, size := 0.35, life := 0.5, up := 0.6) -> void:
	for _k in count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1.0) + up, rng.randf_range(-1, 1)).normalized()
		spark(at, dir * speed * rng.randf_range(0.45, 1.0), size * rng.randf_range(0.6, 1.2), life * rng.randf_range(0.6, 1.2), col)


## A flat ring growing from r0 to r1 m round `at` over `life` s, thinning and fading.
func shock(at: Vector3, r0: float, r1: float, life: float, half: float, col: Color) -> void:
	var i := _sh_next
	_sh_next = (_sh_next + 1) % SHOCKS
	var o := i * 8
	_sh_data[o] = at.x
	_sh_data[o + 1] = at.y
	_sh_data[o + 2] = at.z
	_sh_data[o + 3] = 0.0
	_sh_data[o + 4] = life
	_sh_data[o + 5] = r0
	_sh_data[o + 6] = r1
	_sh_data[o + 7] = half
	_sh_col[i] = col


# --- This frame's shapes -------------------------------------------------------------

func begin_frame(cam: Vector3, time: float) -> void:
	_cam = cam
	_time = time
	_billows_used = 0
	_halos_used = 0
	_sv.clear()
	_sc.clear()


## A lit cloud sphere of `scale` (radii) at `at`, this frame only.
func billow(at: Vector3, scale: Vector3, col: Color) -> void:
	if _billows_used >= BILLOWS:
		return
	var o := _billows_used * 16
	var b := _bill_buf
	b[o] = scale.x
	b[o + 1] = 0.0
	b[o + 2] = 0.0
	b[o + 3] = at.x
	b[o + 4] = 0.0
	b[o + 5] = scale.y
	b[o + 6] = 0.0
	b[o + 7] = at.y
	b[o + 8] = 0.0
	b[o + 9] = 0.0
	b[o + 10] = scale.z
	b[o + 11] = at.z
	b[o + 12] = col.r
	b[o + 13] = col.g
	b[o + 14] = col.b
	b[o + 15] = col.a
	_billows_used += 1


## A glow `size` m across at `at`, this frame only.
func halo(at: Vector3, size: float, col: Color) -> void:
	if _halos_used >= HALOS:
		return
	var i := GLOWS + _halos_used
	_glow_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	_glow_mm.set_instance_color(i, col)
	_halos_used += 1


## A camera-facing ribbon through `pts` (newest first), `width` m at the head
## tapering to nothing, `col` fading to clear down its length.
func ribbon(pts: PackedVector3Array, width: float, col: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	for k in n - 1:
		var u0 := float(k) / float(n - 1)
		var u1 := float(k + 1) / float(n - 1)
		_band(pts[k], pts[k + 1], width * (1.0 - u0), width * (1.0 - u1), Color(col, col.a * (1.0 - u0)), Color(col, col.a * (1.0 - u1)))


## A jagged lightning arc from a to b: `segs` kinks, each off the line by up
## to `jag` m, re-struck about 18 times a second (seed k keeps arcs apart).
func arc(a: Vector3, b: Vector3, col: Color, width: float, segs: int, jag: float, k: int) -> void:
	var r := _arc_rng
	r.seed = hash(Vector2i(k, int(_time * 18.0)))
	var prev := a
	var along := b - a
	var side := along.cross(_cam - a).normalized()
	var up := along.cross(side).normalized()
	for s in range(1, segs + 1):
		var p := a.lerp(b, float(s) / float(segs))
		if s < segs:
			p += side * r.randf_range(-jag, jag) + up * r.randf_range(-jag, jag) * 0.5
		_band(prev, p, width, width, col, col)
		_band(prev, p, width * 0.4, width * 0.4, Color(1, 1, 1, col.a), Color(1, 1, 1, col.a))
		prev = p


func _band(p0: Vector3, p1: Vector3, w0: float, w1: float, c0: Color, c1: Color) -> void:
	var d := p1 - p0
	if d.length_squared() < 0.000001:
		return
	var side := d.cross(_cam - p0).normalized()
	var a0 := p0 + side * w0 * 0.5
	var b0 := p0 - side * w0 * 0.5
	var a1 := p1 + side * w1 * 0.5
	var b1 := p1 - side * w1 * 0.5
	_sv.append(a0)
	_sv.append(b0)
	_sv.append(b1)
	_sv.append(a0)
	_sv.append(b1)
	_sv.append(a1)
	_sc.append(c0)
	_sc.append(c0)
	_sc.append(c1)
	_sc.append(c0)
	_sc.append(c1)
	_sc.append(c1)


func end_frame(delta: float) -> void:
	if _billows_used > 0:
		_billow_mm.buffer = _bill_buf
	_billow_mm.visible_instance_count = _billows_used
	# Puffs: drift, slow, swell, fade.
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -100, 0))
	for i in PUFFS:
		var o := i * 4
		var life := _pp_data[o + 1]
		if life <= 0.0:
			_cloud_mm.set_instance_transform(i, hidden)
			continue
		_pp_data[o] += delta
		var k := _pp_data[o] / life
		if k >= 1.0:
			_pp_data[o + 1] = -1.0
			_cloud_mm.set_instance_transform(i, hidden)
			continue
		_pp_vel[i] *= exp(-_pp_data[o + 3] * delta)
		_pp_pos[i] += _pp_vel[i] * delta
		_pp_pos[i].y = maxf(_pp_pos[i].y, 0.1)
		var s := _pp_data[o + 2] * (0.35 + 0.9 * sqrt(k))
		_cloud_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.2, 0.85, 1.2) * s), _pp_pos[i]))
		var c := _pp_col[i]
		_cloud_mm.set_instance_color(i, Color(c, c.a * pow(1.0 - k, 1.5)))
	_cloud_mm.visible_instance_count = PUFFS
	# Sparks: fly, fall, shrink, fade.
	for i in GLOWS:
		var o := i * 4
		var life := _sp_data[o + 1]
		if life <= 0.0:
			_glow_mm.set_instance_transform(i, hidden)
			continue
		_sp_data[o] += delta
		var k := _sp_data[o] / life
		if k >= 1.0:
			_sp_data[o + 1] = -1.0
			_glow_mm.set_instance_transform(i, hidden)
			continue
		_sp_vel[i].y -= _sp_data[o + 3] * delta
		_sp_vel[i] *= exp(-1.5 * delta)
		_sp_pos[i] += _sp_vel[i] * delta
		if _sp_pos[i].y < 0.08:
			_sp_pos[i].y = 0.08
			_sp_vel[i] = Vector3(_sp_vel[i].x * 0.6, absf(_sp_vel[i].y) * 0.35, _sp_vel[i].z * 0.6)
		_glow_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * _sp_data[o + 2] * (1.0 - 0.6 * k)), _sp_pos[i]))
		var c := _sp_col[i]
		_glow_mm.set_instance_color(i, Color(c, c.a * (1.0 - k * k)))
	_glow_mm.visible_instance_count = GLOWS + _halos_used
	# Shock rings, flat, easing out.
	var rv := _rv
	var rc := _rc
	rv.clear()
	rc.clear()
	for i in SHOCKS:
		var o := i * 8
		var life := _sh_data[o + 4]
		if life <= 0.0:
			continue
		_sh_data[o + 3] += delta
		var k := _sh_data[o + 3] / life
		if k >= 1.0:
			_sh_data[o + 4] = -1.0
			continue
		var e := 1.0 - pow(1.0 - k, 3.0)
		var r := lerpf(_sh_data[o + 5], _sh_data[o + 6], e)
		var half := _sh_data[o + 7] * (1.0 - 0.7 * k)
		var col := Color(_sh_col[i], _sh_col[i].a * (1.0 - k))
		var soft := Color(col, 0.0)
		var c := Vector3(_sh_data[o], _sh_data[o + 1], _sh_data[o + 2])
		var steps := 40
		for q in steps:
			var d0 := Vector3(cos(TAU * q / steps), 0, sin(TAU * q / steps))
			var d1 := Vector3(cos(TAU * (q + 1) / steps), 0, sin(TAU * (q + 1) / steps))
			# A crisp outer edge fading softly inward.
			var i0 := c + d0 * maxf(0.0, r - half * 2.5)
			var i1 := c + d1 * maxf(0.0, r - half * 2.5)
			var m0 := c + d0 * r
			var m1 := c + d1 * r
			var o0 := c + d0 * (r + half)
			var o1 := c + d1 * (r + half)
			rv.append_array(PackedVector3Array([i0, i1, m1, i0, m1, m0, m0, m1, o1, m0, o1, o0]))
			rc.append_array(PackedColorArray([soft, soft, col, soft, col, col, col, col, col, col, col, col]))
	_flush(_rings, rv, rc)
	_flush(_strokes, _sv, _sc)


func _flush(m: ArrayMesh, v: PackedVector3Array, c: PackedColorArray) -> void:
	m.clear_surfaces()
	if v.is_empty():
		return
	_arrays[Mesh.ARRAY_VERTEX] = v
	_arrays[Mesh.ARRAY_COLOR] = c
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
