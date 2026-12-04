class_name BirdFlock
extends MultiMeshInstance3D
## Now and then a small flock crosses the valley below and behind the arena, in
## a loose V: cranes on slow wingbeats with long glides, darting swallows, or
## crows over the volcano. One flock at a time, a quiet gap between flocks,
## never over the arena (client only, look only).
##
## The birds are one MultiMesh (one draw call); a vertex shader flaps the
## wings, and the scene's fog fades distant birds into the haze, so they stay
## low-contrast next to the fighters.

## count: birds in a flock; span: wingspan in metres; speed in m/s; flap:
## wingbeats (radians/s); amp: how far the wings swing; glide: share of time
## spent gliding; body and tip colours; gap: seconds between flocks (min, max).
const KINDS := {
	"crane": {"count": 5, "span": 2.4, "speed": 4.5, "flap": 2.2, "amp": 0.5, "glide": 0.6,
		"body": Color("eee8da"), "tip": Color("23211f"), "gap": Vector2(14.0, 26.0)},
	"swallow": {"count": 9, "span": 0.8, "speed": 8.0, "flap": 11.0, "amp": 0.55, "glide": 0.35,
		"body": Color("2b3440"), "tip": Color("1c222a"), "gap": Vector2(10.0, 20.0)},
	"crow": {"count": 4, "span": 1.3, "speed": 5.5, "flap": 4.5, "amp": 0.5, "glide": 0.3,
		"body": Color("1e1816"), "tip": Color("120e0d"), "gap": Vector2(16.0, 30.0)},
}
## Half the length of a crossing, in metres.
const PATH_HALF := 85.0
## Where birds wait between flocks: far below everything.
const PARKED := Vector3(0, -500, 0)

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 body_col : source_color = vec4(1.0);
uniform vec4 tip_col : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform float flap = 3.0;
uniform float amp = 0.5;
uniform float glide = 0.5;
varying float wing;
void vertex() {
	wing = COLOR.r;
	float ph = INSTANCE_CUSTOM.x * 6.2832;
	// Glides: now and then the wings hold still, slightly raised.
	float beat = smoothstep(glide - 0.25, glide + 0.25, 0.5 + 0.5 * sin(TIME * 0.45 + ph * 3.0));
	float f = mix(0.25, sin(TIME * flap + ph), beat);
	VERTEX.y += f * amp * abs(VERTEX.x) * 1.6;
}
void fragment() {
	ALBEDO = mix(body_col.rgb, tip_col.rgb, smoothstep(0.55, 0.85, wing));
}
"""

var _cfg: Dictionary
var _height := Vector2(-16.0, -7.0)  ## the flight height range
var _near := 20.0                    ## closest a path passes to the arena centre
var _rng := RandomNumberGenerator.new()
var _wait := 0.0
var _s := 0.0          ## distance along the current crossing; > PATH_HALF when none
var _centre := Vector3.ZERO  ## the path's closest point to the arena
var _dir := Vector3.RIGHT
var _offsets: Array[Vector3] = []
var _phase := PackedFloat32Array()


## kind: a KINDS key. height: the y range flocks fly at; near: how close to
## the arena centre a path may pass.
func setup(kind: String, height: Vector2, near: float, seed_value: int) -> void:
	_cfg = KINDS[kind]
	_height = height
	_near = near
	_rng.seed = seed_value
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _bird_mesh()
	var n := int(_cfg["count"])
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis(), PARKED))
		var ph := _rng.randf()
		_phase.append(ph * TAU)
		mm.set_instance_custom_data(i, Color(ph, 0, 0, 0))
	multimesh = mm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	m.shader = sh
	m.set_shader_parameter("body_col", _cfg["body"])
	m.set_shader_parameter("tip_col", _cfg["tip"])
	m.set_shader_parameter("flap", _cfg["flap"])
	m.set_shader_parameter("amp", _cfg["amp"])
	m.set_shader_parameter("glide", _cfg["glide"])
	material_override = m
	# Culling must not drop birds that fly far from where they were built.
	custom_aabb = AABB(Vector3(-200, -520, -200), Vector3(400, 519, 400))
	# The first flock is already on its way, so a match opens with one in view.
	_start()
	_s = -PATH_HALF * 0.35


func _process(delta: float) -> void:
	if not is_visible_in_tree() or multimesh == null:
		return
	if _s > PATH_HALF:
		_wait -= delta
		if _wait <= 0.0:
			_start()
		return
	_s += float(_cfg["speed"]) * delta
	var span := float(_cfg["span"])
	var t := Time.get_ticks_msec() / 1000.0
	# The path bows gently and rises and falls a little along its length.
	var u := _s / PATH_HALF
	var side := _dir.cross(Vector3.UP)
	var at := _centre + _dir * _s + side * (1.0 - u * u) * 6.0 + Vector3(0, sin(u * PI) * 1.5, 0)
	var basis := Basis.looking_at(_dir - side * u * 0.12, Vector3.UP)
	var done := _s > PATH_HALF
	for i in _offsets.size():
		var xf := Transform3D(Basis(), PARKED)
		if not done:
			var o := _offsets[i]
			var bob := Vector3(0, sin(t * 0.9 + _phase[i]) * span * 0.25, 0)
			var roll := Basis(Vector3.BACK, sin(t * 0.6 + _phase[i]) * 0.12)
			xf = Transform3D((basis * roll).scaled_local(Vector3.ONE * span), at + basis * o + bob)
		multimesh.set_instance_transform(i, xf)
	if done:
		_wait = _rng.randf_range(_cfg["gap"].x, _cfg["gap"].y)


## A new crossing: a straight line past the far side of the arena, in a loose V.
func _start() -> void:
	var phi := _rng.randf_range(PI * 1.1, PI * 1.9)  # the closest point lies behind the arena (z < 0)
	var d := _rng.randf_range(_near, _near + 22.0)
	_centre = Vector3(cos(phi) * d, _rng.randf_range(_height.x, _height.y), sin(phi) * d)
	_dir = Vector3(-sin(phi), 0, cos(phi)) * (1.0 if _rng.randf() < 0.5 else -1.0)
	_s = -PATH_HALF
	var span := float(_cfg["span"])
	_offsets.clear()
	for i in int(_cfg["count"]):
		var k := floorf((i + 1) / 2.0)
		var lr := 1.0 if i % 2 == 1 else -1.0
		_offsets.append(Vector3(lr * k * span * 1.3 + _rng.randf_range(-0.3, 0.3) * span,
			_rng.randf_range(-0.4, 0.4) * span, k * span * 1.1 + _rng.randf_range(-0.3, 0.3) * span))


## One bird, wingspan 1, nose toward -z: a slim body with a long neck and
## trailing legs, and two swept wings. Vertex colour r is how far out along
## the wing a vertex is (0 body, 1 tip), for the flap and the dark tips.
func _bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		for p: Vector3 in [a, b, c]:
			st.set_color(Color(clampf(absf(p.x) / 0.5, 0.0, 1.0), 0, 0))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	# Body: neck and head forward, a tail behind.
	tri.call(Vector3(0, 0, -0.42), Vector3(-0.045, 0, -0.02), Vector3(0.045, 0, -0.02))
	tri.call(Vector3(-0.045, 0, -0.02), Vector3(0, 0, 0.36), Vector3(0.045, 0, -0.02))
	for lr: float in [-1.0, 1.0]:
		var root_f := Vector3(lr * 0.04, 0, -0.1)
		var root_b := Vector3(lr * 0.04, 0, 0.1)
		var elbow := Vector3(lr * 0.24, 0, -0.08)
		var tip := Vector3(lr * 0.5, 0, 0.06)
		var trail := Vector3(lr * 0.26, 0, 0.12)
		tri.call(root_f, elbow, root_b)
		tri.call(elbow, trail, root_b)
		tri.call(elbow, tip, trail)
	return st.commit()
