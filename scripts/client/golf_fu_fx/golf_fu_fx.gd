class_name GolfFuFx
extends Node3D
## The shared kit under the Golf-Fu piece effects (client only, look only;
## every *Fx in scripts/client/golf_fu_fx/ extends it: the Wooden dummy, Water
## wheel, Stream channel, Koi pond, Taiko drum, Dragon mouth, Plank, Dunk,
## Rocket strip and the rest of the course's gimmicks). Nothing here
## reads or writes the simulation: a builder adds one effect node to the arena
## view (at the origin, unrotated: every position given to it is in its parent's
## space, already lifted to the course's height) and calls its functions.
##
## Kit pieces for the effects: ring(), glow(), bit() and spray() for moments;
## speed_trail() for a brush streak chasing a node; band() and disc() for a
## persistent overlay mesh drawn by one shader, animated by its uniforms
## (never rebuilt per frame).
##
## The look matches ChargeProjectileFx: dry-brush strokes (rings, smears,
## trails), soft glows, and chunky toon bits with an inked rim. Everything the
## bits need is in one MultiMesh per kind, so a whole effect is a few draw
## calls, and every effect has a hard cap on live bits (BITS_CAP, or less),
## its spawns scaled by the graphics preset's particle density.

## Hard cap on live bits per kind per effect node.
const BITS_CAP := 64
## The fixed light the toon bits and the stroke shading use.
const INK := Color(0.09, 0.06, 0.05)
const CREAM := Color("fff3d6")
const GOLD := Color("ffd24a")

static var _stroke_mat: ShaderMaterial
static var _glow_bill: ShaderMaterial
static var _glow_flat: ShaderMaterial
static var _bits_mat: ShaderMaterial
static var _puff_mat: ShaderMaterial
static var _ring_mesh: ArrayMesh
static var _quad: QuadMesh
static var _plane: PlaneMesh
static var _bit_meshes: Dictionary = {}  ## kind -> Mesh

var _live: Array[Dictionary] = []  ## timed pieces: node, kind, age, life, ...
var _pools: Dictionary = {}  ## bit kind -> Pool
var _pool_list: Array[Pool] = []  ## the same pools, walked every frame without allocating
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _later: Array[Array] = []  ## [seconds left, Callable]
var bits_cap := BITS_CAP
## The box the bits stay in (parent space), for culling: place() / place_box().
var _bounds := AABB(Vector3(-80, -20, -80), Vector3(160, 60, 160))
var _placed := false
var _warned := false
## The box round every point of the last band() (parent space), for place_box().
var band_box := AABB()
var _trails: Array[Trail] = []
var _trail_owed := 0.0

const TRAIL_TIME := 0.3  ## s of motion a speed trail spans
const TRAILS := 4  ## speed trails at once per effect node
const TRAIL_JUMP := 3.0  ## m in one frame that ends a trail (a ball put back)
const TRAIL_SPARK: Array[Color] = [Color("fff0b0"), Color("ffd24a"), Color("ff9a3a")]
static var _shaders: Dictionary = {}  ## shader code -> Shader, for band() and disc()


## A brush streak chasing a node (speed_trail()).
class Trail:
	var target: Node3D
	var node: MeshInstance3D
	var age := 0.0
	var life := 0.9
	var color := Color.WHITE
	var sparks := 12.0  ## a second
	var width := 0.6
	var points: Array[Vector4] = []  ## x, y, z, age


## Bits of one kind (one MultiMesh, one draw call).
class Pool:
	var mm: MultiMesh
	var node: MultiMeshInstance3D
	var bits: Array[Bit] = []
	var spare: Array[Bit] = []  ## spent bits, reused


class Bit:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var age := 0.0
	var life := 0.5
	var size := 0.1
	var grow := 1.0  ## size at the end of its life, as a multiple
	var color := Color.WHITE
	var gravity := 9.0
	var drag := 0.0
	var stretch := 0.0  ## drawn longer along its velocity, per m/s
	var axis := Vector3.UP
	var spin := 0.0
	var angle := 0.0


func _init() -> void:
	_rng.seed = 5309
	_ensure_shared()


func _process(delta: float) -> void:
	_clock += delta
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] = float(_later[i][0]) - delta
		if float(_later[i][0]) <= 0.0:
			var call: Callable = _later[i][1]
			_later.remove_at(i)
			call.call()
	_tick_live(delta)
	_tick_trails(delta)
	_tick_bits(delta)
	_tick(delta)


## Each effect's own per-frame work.
func _tick(_delta: float) -> void:
	pass


## The piece's place and size: seeds this effect's randomness from its
## position (so neighbouring pieces differ) and sets the bits' culling box to
## `size` m round it.
func place(at: Vector3, size := 12.0) -> void:
	_rng.seed = hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0)))
	move_bounds(at, size)


## The bits' culling box `box` (parent space) grown by `margin` m, the seed from
## its middle: for long or bent pieces (a band()'s band_box).
func place_box(box: AABB, margin := 6.0) -> void:
	var mid := box.get_center()
	_rng.seed = hash(Vector2i(roundi(mid.x * 10.0), roundi(mid.z * 10.0)))
	_set_bounds(box.grow(margin))


## Moves the culling box to `size` m round `at` without touching the seed
## (a piece that travels, like the Front-runner's lantern).
func move_bounds(at: Vector3, size := 12.0) -> void:
	_set_bounds(AABB(at - Vector3(size, size * 0.5, size), Vector3(size, size * 0.5, size) * 2.0))


func _set_bounds(box: AABB) -> void:
	_bounds = box
	_placed = true
	for pool in _pool_list:
		pool.node.custom_aabb = _bounds


## One-shots call this: an effect never set up (no place()) logs one error,
## since its bits would cull round the origin and its seed match its kind's.
func _need_place() -> void:
	if not _placed and not _warned:
		_warned = true
		push_error("%s: call setup() before its moments" % get_script().get_global_name())


## How many of n to spawn at the current graphics preset (at least one).
func _count(n: int) -> int:
	return maxi(1, int(round(n * GameSettings.particle_density())))


# --- Timed pieces --------------------------------------------------------------

## A flat dry-brush ensō at `at`, growing from r0 to r1 (m) and fading over life
## (s). orient turns it (its Y is the ring's axis; default lying flat), and the
## brush's gap is turned at random about that axis; dry is how broken it is.
func ring(at: Vector3, color: Color, r0: float, r1: float, life: float, dry := 0.4,
		orient := Basis(), delay := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _ring_mesh
	node.material_override = _stroke_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("tint", color)
	node.set_instance_shader_parameter("dry", dry)
	add_child(node)
	node.transform = Transform3D(orient * Basis(Vector3.UP, _rng.randf() * TAU), at)
	node.scale = Vector3.ONE * r0
	node.visible = delay <= 0.0
	_live.append({"node": node, "kind": "ring", "age": -delay, "life": life, "from": r0, "to": r1, "dry": dry,
		"basis": node.basis.orthonormalized()})
	return node


## A soft round glow: billboarded at `at`, or lying flat on the ground (a blot or
## a lit patch). Grows from s0 to s1 (m across) and fades out over life.
func glow(at: Vector3, color: Color, s0: float, s1: float, life: float, billboard := true) -> MeshInstance3D:
	var node := _soft(self, billboard, color)
	node.position = at
	node.scale = Vector3.ONE * s0
	_live.append({"node": node, "kind": "glow", "age": 0.0, "life": life, "from": s0, "to": s1,
		"alpha": color.a})
	return node


## Calls fn after `delay` seconds (part of a moment that runs in beats).
func later(delay: float, fn: Callable) -> void:
	_later.append([delay, fn])


## Frees node after life seconds.
func expire(node: Node3D, life: float) -> void:
	_live.append({"node": node, "kind": "free", "age": 0.0, "life": life})


func _tick_live(delta: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var e := _live[i]
		e["age"] = float(e["age"]) + delta
		if float(e["age"]) < 0.0:
			continue  # not started yet
		var u := clampf(float(e["age"]) / float(e["life"]), 0.0, 1.0)
		var node := e["node"] as GeometryInstance3D
		match String(e["kind"]):
			"ring":
				node.visible = true
				var r := lerpf(float(e["from"]), float(e["to"]), 1.0 - pow(1.0 - u, 3.0))
				node.basis = (e["basis"] as Basis).scaled_local(Vector3.ONE * maxf(r, 0.01))
				node.set_instance_shader_parameter("fade", pow(1.0 - u, 1.3))
				node.set_instance_shader_parameter("dry", lerpf(float(e["dry"]), 1.0, u))
			"glow":
				node.scale = Vector3.ONE * maxf(0.01, lerpf(float(e["from"]), float(e["to"]), 1.0 - pow(1.0 - u, 2.0)))
				var c: Color = (node.get_instance_shader_parameter("tint") as Color)
				c.a = float(e["alpha"]) * (1.0 - u * u)
				node.set_instance_shader_parameter("tint", c)
		if u >= 1.0:
			if is_instance_valid(e["node"]):
				(e["node"] as Node).queue_free()
			_live.remove_at(i)


# --- Speed trails --------------------------------------------------------------

## A speed trail chases `target` (any Node3D, read at its global position) for
## `life` s: a fading brush streak behind it shedding `sparks` a second. It ends
## early when the node is freed, leaves the tree or jumps more than TRAIL_JUMP
## m in a frame (put back somewhere else), with no streak across.
func speed_trail(target: Node3D, life := 0.9, color := GOLD, sparks := 12.0, width := 0.6) -> void:
	if _trails.size() >= TRAILS:
		var old: Trail = _trails.pop_front()
		old.node.queue_free()
	var tr := Trail.new()
	tr.target = target
	tr.life = life
	tr.color = color
	tr.sparks = sparks
	tr.width = width
	tr.node = ribbon(self, Color.WHITE, 0.8)
	_trails.append(tr)


func _tick_trails(delta: float) -> void:
	for i in range(_trails.size() - 1, -1, -1):
		var tr := _trails[i]
		tr.age += delta
		var pts := tr.points
		var live := tr.age < tr.life and is_instance_valid(tr.target)
		if live and not tr.target.is_inside_tree():
			live = false
		for j in pts.size():
			var q := pts[j]
			q.w += delta
			pts[j] = q
		var p := Vector3.ZERO
		if live:
			p = tr.target.global_position
			if is_inside_tree():
				p = global_transform.affine_inverse() * p
			if not pts.is_empty():
				var last := pts[pts.size() - 1]
				if Vector3(last.x, last.y, last.z).distance_to(p) > TRAIL_JUMP:
					live = false
		if not live:
			tr.life = 0.0
			tr.target = null
		else:
			pts.append(Vector4(p.x, p.y, p.z, 0.0))
			_trail_owed += delta * tr.sparks * GameSettings.particle_density()
			while _trail_owed >= 1.0:
				_trail_owed -= 1.0
				bit("dot", p + _cone(Vector3.ZERO, PI) * 0.2, _cone(Vector3.UP, 1.2) * 1.2, 0.35, 0.12,
					tr.color.lerp(TRAIL_SPARK[_rng.randi() % 3], 0.5), 3.0, 2.0)
		while not pts.is_empty() and pts[0].w > TRAIL_TIME:
			pts.remove_at(0)
		_draw_trail(tr)
		if not live and pts.is_empty():
			tr.node.queue_free()
			_trails.remove_at(i)


func _draw_trail(tr: Trail) -> void:
	var im := tr.node.mesh as ImmediateMesh
	im.clear_surfaces()
	var pts := tr.points
	if pts.size() < 2:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	var drew := false
	for j in pts.size() - 1:
		var a := Vector3(pts[j].x, pts[j].y, pts[j].z)
		var b := Vector3(pts[j + 1].x, pts[j + 1].y, pts[j + 1].z)
		if a.distance_squared_to(b) < 1e-6:
			continue
		if not drew:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			drew = true
		var view := (cam.global_position - b).normalized() if cam != null else Vector3.UP
		var side := (b - a).cross(view).normalized() * tr.width
		var ua := pts[j].w / TRAIL_TIME
		var ub := pts[j + 1].w / TRAIL_TIME
		var sa := side * (1.0 - ua * 0.7)
		var sb := side * (1.0 - ub * 0.7)
		quad(im, a - sa, a + sa, b - sb, b + sb, ua, ub,
			Color(tr.color.lerp(Color.WHITE, 0.4 * (1.0 - ua)), 1.0 - ua * ua),
			Color(tr.color.lerp(Color.WHITE, 0.4 * (1.0 - ub)), 1.0 - ub * ub))
	if drew:
		im.surface_end()


# --- Overlays ------------------------------------------------------------------

## A shader material from `code` (its `%s` takes the shared helpers: lin(),
## hash(), noise()); one Shader per code, shared by every effect.
static func overlay_material(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code % LIN
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	return m


## A flat strip between two edge lines (the same number of points, at least
## two each), lifted `lift` m, drawn with `mat`: UV.x is metres along its middle,
## UV.y 0 on the left edge .. 1 on the right; UV2.x is the strip's width there
## in m (vertex colours are clamped to 0..1, so not COLOR). Built once; animate it through the material's uniforms.
func band(left: PackedVector3Array, right: PackedVector3Array, mat: Material, lift := 0.03) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := mini(left.size(), right.size())
	var s := 0.0
	var mids: Array[float] = []
	for i in n:
		if i > 0:
			s += ((left[i] + right[i]) * 0.5).distance_to((left[i - 1] + right[i - 1]) * 0.5)
		mids.append(s)
	var up := Vector3.UP * lift
	band_box = AABB(left[0], Vector3.ZERO)
	for i in n:
		band_box = band_box.expand(left[i]).expand(right[i])
	for i in n - 1:
		var wa := left[i].distance_to(right[i])
		var wb := left[i + 1].distance_to(right[i + 1])
		for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1),
				Vector2i(1, 0)]:
			var k := i + c.x
			st.set_color(Color.WHITE)
			st.set_uv2(Vector2(wa if c.x == 0 else wb, 0))
			st.set_uv(Vector2(mids[k], c.y))
			st.set_normal(Vector3.UP)
			st.add_vertex((right[k] if c.y == 1 else left[k]) + up)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## A flat square 2r across at `at` (its UV 0..1, the middle at 0.5), drawn with
## `mat`, `orient` turning it (its Y the square's normal).
func disc(at: Vector3, r: float, mat: Material, orient := Basis()) -> MeshInstance3D:
	_ensure_shared()
	var node := MeshInstance3D.new()
	node.mesh = _plane
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.transform = Transform3D(orient.scaled_local(Vector3(r * 2.0, 1.0, r * 2.0)), at)
	return node


## Edge lines for band(): a straight strip from `a` to `b`, `width` m across.
static func straight(a: Vector3, b: Vector3, width: float, steps := 1) -> Array[PackedVector3Array]:
	var side := (b - a).cross(Vector3.UP).normalized() * width * 0.5
	var l := PackedVector3Array()
	var r := PackedVector3Array()
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		l.append(p - side)
		r.append(p + side)
	return [l, r]


# --- Bits ------------------------------------------------------------------------

## One bit: kind "dot" (a round toon blob: drops, sparks, sparkles, embers),
## "puff" (a soft, ragged painted dab facing the camera: dust, smoke, foam,
## mist) or "chip" (a flat splinter: wood chips, paper). Returns null at the cap.
func bit(kind: String, at: Vector3, vel: Vector3, life: float, size: float, color: Color, gravity := 9.0,
		drag := 0.0, stretch := 0.0, grow := 1.0) -> Bit:
	var pool := _pool(kind)
	if pool.bits.size() >= bits_cap:
		return null
	var b: Bit = pool.spare.pop_back() if not pool.spare.is_empty() else Bit.new()
	b.age = 0.0
	b.pos = at
	b.vel = vel
	b.life = life
	b.size = size
	b.color = color
	b.gravity = gravity
	b.drag = drag
	b.stretch = stretch
	b.grow = grow
	b.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
	if b.axis.is_zero_approx():
		b.axis = Vector3.UP
	b.spin = _rng.randf_range(-14.0, 14.0)
	b.angle = _rng.randf() * TAU
	pool.bits.append(b)
	return b


## n bits flung out from `at` round dir (a cone of `spread` radians; dir zero:
## every way), at speeds v0..v1.
func spray(kind: String, n: int, at: Vector3, dir: Vector3, spread: float, v0: float, v1: float, life: float,
		size: float, colors: Array[Color], gravity := 9.0, drag := 0.0, stretch := 0.0, grow := 1.0) -> void:
	for i in _count(n):
		var d := _cone(dir, spread)
		var c: Color = colors[i % colors.size()]
		bit(kind, at, d * _rng.randf_range(v0, v1), life * _rng.randf_range(0.75, 1.2),
			size * _rng.randf_range(0.7, 1.25), c, gravity, drag, stretch, grow)


## A random direction within `spread` radians of dir (dir zero: any).
func _cone(dir: Vector3, spread: float) -> Vector3:
	var any := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	while any.length_squared() > 1.0 or any.length_squared() < 0.01:
		any = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	any = any.normalized()
	if dir.is_zero_approx():
		return any
	var d := dir.normalized()
	return d.slerp(any, clampf(spread / PI, 0.0, 1.0) * _rng.randf()).normalized()


func _pool(kind: String) -> Pool:
	if _pools.has(kind):
		return _pools[kind]
	var pool := Pool.new()
	pool.mm = MultiMesh.new()
	pool.mm.transform_format = MultiMesh.TRANSFORM_3D
	pool.mm.use_colors = true
	pool.mm.mesh = _bit_meshes[kind]
	pool.mm.instance_count = bits_cap
	pool.mm.visible_instance_count = 0
	pool.node = MultiMeshInstance3D.new()
	pool.node.multimesh = pool.mm
	pool.node.material_override = _puff_mat if kind == "puff" else _bits_mat
	pool.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.node.custom_aabb = _bounds
	add_child(pool.node)
	_pools[kind] = pool
	_pool_list.append(pool)
	return pool


func _tick_bits(delta: float) -> void:
	for pool in _pool_list:
		var n := 0
		for i in range(pool.bits.size() - 1, -1, -1):
			var b := pool.bits[i]
			b.age += delta
			if b.age >= b.life:
				pool.spare.append(pool.bits[i])
				pool.bits.remove_at(i)
				continue
			b.vel.y -= b.gravity * delta
			if b.drag > 0.0:
				b.vel *= exp(-b.drag * delta)
			b.pos += b.vel * delta
			b.angle += b.spin * delta
		for b in pool.bits:
			var u := b.age / b.life
			var pop := minf(1.0, b.age / 0.06)
			var s := b.size * lerpf(1.0, b.grow, u) * pop
			var turn: Basis
			var speed := b.vel.length()
			if b.stretch > 0.0 and speed > 0.05:
				var y := b.vel / speed
				var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
				turn = Basis(x * s, y * s * (1.0 + b.stretch * speed), x.cross(y) * s)
			else:
				turn = Basis(b.axis, b.angle).scaled(Vector3.ONE * s)
			pool.mm.set_instance_transform(n, Transform3D(turn, b.pos))
			var c := b.color
			c.a *= 1.0 - u * u
			pool.mm.set_instance_color(n, c)
			n += 1
		pool.mm.visible_instance_count = n


## Live bits of every kind, for budgets and tests.
func live_bits() -> int:
	var n := 0
	for pool in _pool_list:
		n += pool.bits.size()
	return n


## Everything timed ends now (a Round reset).
func clear() -> void:
	for e in _live:
		if is_instance_valid(e["node"]):
			(e["node"] as Node).queue_free()
	_live.clear()
	_later.clear()
	for pool in _pool_list:
		pool.spare.append_array(pool.bits)
		pool.bits.clear()
		pool.mm.visible_instance_count = 0
	for tr in _trails:
		tr.node.queue_free()
	_trails.clear()
	_reset()


## Each effect stops its own running moments (telegraphs, trails, ripples).
func _reset() -> void:
	pass


# --- Shared materials and meshes -------------------------------------------------

const LIN := """
vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
"""

## A dry brush stroke (as ChargeProjectileFx's): UV.x along it, the bristles
## breaking up towards 1 by `dry`, UV.y across it.
const STROKE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float fade = 1.0;
instance uniform float dry = 0.4;
%s
void fragment() {
	float bristle = noise(vec2(UV.y * 24.0, UV.x * 3.0)) * 0.65 + noise(vec2(UV.y * 57.0, UV.x * 8.0)) * 0.35;
	float edge = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	float t = UV.x * dry;
	float keep = smoothstep(t - 0.1, t + 0.06, bristle * 0.9 + 0.12);
	vec4 c = COLOR;
	ALBEDO = lin(c.rgb) * tint.rgb * (0.86 + 0.24 * bristle);
	ALPHA = clamp(c.a * tint.a * fade * edge * keep, 0.0, 1.0);
}
"""

## A soft round glow, billboarded and nudged towards the camera, or lying flat.
const GLOW := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
uniform bool billboard = true;
%s
void vertex() {
	if (billboard) {
		vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float s = length(MODEL_MATRIX[0].xyz);
		vec3 v = c + vec3(VERTEX.xy * s, 0.0) - normalize(c) * 0.4;
		POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	}
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ragged = noise(vec2(atan(p.y, p.x) * 2.5, 3.0)) * 0.22;
	float d = length(p) + (billboard ? 0.0 : ragged);
	float a = 1.0 - smoothstep(billboard ? 0.1 : 0.35, 1.0, d);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * a * (billboard ? a : 1.0);
}
"""

## Toon bits: two flat tones from a fixed light and an inked rim; COLOR is the
## instance colour (sRGB), its alpha the fade.
const BITS := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back, fog_disabled;
%s
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(n, normalize(vec3(-0.3, 1.0, 0.45)));
	float tone = mix(0.7, 1.0, smoothstep(-0.15, 0.05, l)) + 0.1 * smoothstep(0.7, 0.85, l);
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	tone *= 1.0 - 0.35 * smoothstep(0.6, 0.95, rim);
	ALBEDO = lin(COLOR.rgb) * tone;
	ALPHA = COLOR.a;
}
"""

## A painted dab of dust or smoke: a camera-facing disc with a ragged edge, lit
## from the top left, a darker rim; COLOR its colour and fade.
const PUFF := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
varying float seed;
%s
void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	seed = float(INSTANCE_ID) * 0.618;
	float a = seed * 6.2831853;
	vec2 v = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	POSITION = PROJECTION_MATRIX * vec4(c + vec3(v * s, 0.0), 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ang = atan(p.y, p.x);
	float ragged = (noise(vec2(ang * 1.6 + seed * 13.0, seed * 7.0)) - 0.5) * 0.36;
	float d = length(p) + ragged;
	float body = 1.0 - smoothstep(0.62, 0.8, d);
	float shade = mix(0.84, 1.06, smoothstep(-0.7, 0.7, p.x * -0.4 + p.y * -0.8));
	float rim = smoothstep(0.45, 0.78, d) * 0.22;
	float grain = noise(p * 5.0 + seed * 3.0) * 0.12;
	ALBEDO = lin(COLOR.rgb) * (shade - rim + grain - 0.06);
	ALPHA = COLOR.a * body;
}
"""


static func _ensure_shared() -> void:
	if _stroke_mat != null:
		return
	var stroke := Shader.new()
	stroke.code = STROKE % LIN
	_stroke_mat = ShaderMaterial.new()
	_stroke_mat.shader = stroke
	var glow_shader := Shader.new()
	glow_shader.code = GLOW % LIN
	_glow_bill = ShaderMaterial.new()
	_glow_bill.shader = glow_shader
	_glow_bill.set_shader_parameter("billboard", true)
	_glow_bill.render_priority = 1
	_glow_flat = ShaderMaterial.new()
	_glow_flat.shader = glow_shader
	_glow_flat.set_shader_parameter("billboard", false)
	_glow_flat.render_priority = -1
	var bits := Shader.new()
	bits.code = BITS % LIN
	_bits_mat = ShaderMaterial.new()
	_bits_mat.shader = bits
	var puff := Shader.new()
	puff.code = PUFF % LIN
	_puff_mat = ShaderMaterial.new()
	_puff_mat.shader = puff
	_quad = QuadMesh.new()
	_bit_meshes["puff"] = _quad
	_plane = PlaneMesh.new()
	_plane.size = Vector2.ONE
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 8
	dot.rings = 4
	_bit_meshes["dot"] = dot
	var chip := BoxMesh.new()
	chip.size = Vector3(1.0, 0.28, 0.55)
	_bit_meshes["chip"] = chip
	# The ensō: UV.x round it, UV.y from its inside to its outside.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	for i in segs:
		for c: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i, 1), Vector2(i + 1, 0), Vector2(i + 1, 1),
				Vector2(i, 1)]:
			var a := TAU * c.x / segs
			var r := 0.86 + 0.14 * c.y
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(c.x / segs, c.y))
			st.add_vertex(Vector3(sin(a) * r, 0, cos(a) * r))
	_ring_mesh = st.commit()


static func stroke_material() -> ShaderMaterial:
	_ensure_shared()
	return _stroke_mat


## A soft glow node under parent (see glow()); its colour is the "tint" instance
## parameter.
static func _soft(parent: Node3D, billboard: bool, color: Color) -> MeshInstance3D:
	_ensure_shared()
	var node := MeshInstance3D.new()
	node.mesh = _quad if billboard else _plane
	node.material_override = _glow_bill if billboard else _glow_flat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("tint", color)
	parent.add_child(node)
	return node


## node's material meta `key`, or null when the prop has none (get_meta with
## a null default still logs an error).
static func meta_mat(node: Node, key: String) -> StandardMaterial3D:
	return node.get_meta(key) as StandardMaterial3D if node != null and node.has_meta(key) else null


## A basis whose Y is n (for rings standing up across a direction).
static func facing(n: Vector3) -> Basis:
	var y := n.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))


## A stroke ribbon under parent drawn into an ImmediateMesh each frame (trails,
## light bands); returns its node (the mesh is node.mesh).
static func ribbon(parent: Node3D, color: Color, dry := 0.5) -> MeshInstance3D:
	_ensure_shared()
	var im := ImmediateMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = im
	node.material_override = _stroke_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("tint", color)
	node.set_instance_shader_parameter("dry", dry)
	parent.add_child(node)
	return node


## Adds one quad (a, b along one edge, c, d along the next) to an open
## ImmediateMesh surface: UV.x u0 / u1 along, UV.y 0 / 1 across, alphas ca / cb.
static func quad(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float,
		ca: Color, cb: Color) -> void:
	im.surface_set_color(ca)
	im.surface_set_uv(Vector2(u0, 0))
	im.surface_add_vertex(a)
	im.surface_set_uv(Vector2(u0, 1))
	im.surface_add_vertex(b)
	im.surface_set_color(cb)
	im.surface_set_uv(Vector2(u1, 1))
	im.surface_add_vertex(d)
	im.surface_set_color(ca)
	im.surface_set_uv(Vector2(u0, 0))
	im.surface_add_vertex(a)
	im.surface_set_color(cb)
	im.surface_set_uv(Vector2(u1, 1))
	im.surface_add_vertex(d)
	im.surface_set_uv(Vector2(u1, 0))
	im.surface_add_vertex(c)
