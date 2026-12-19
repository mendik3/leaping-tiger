class_name KoiPondFx
extends GolfFuFx
## The koi pond (client only, look only): a painted, gently rippling water
## surface with lily pads bobbing on it and koi gliding as shadows under it, and
## a splash with ripple rings when a ball or fighter falls in.
##
##   var fx := KoiPondFx.new(); view.add_child(fx)
##   fx.build(centre, radius)      # water surface at centre.y, round, about radius m
##   fx.splash(at)                 # a ball; splash(at, true) for a fighter
##
## Ripple rings are drawn by the water shader (up to RIPPLES at once), so they
## cost nothing extra; nearby lily pads bob and drift away from a splash.
## Budget: water 1 draw, pads 1, koi 1 each (3), a splash at most 30 bits
## (fighter) or 18 (ball), 2-3 stroke rings.

const RIPPLES := 6
const WATER_DEEP := Color("22585c")
const WATER_SHALLOW := Color("4f9488")
const PAD := Color("5f9a45")
const PAD_LIGHT := Color("8cc25c")
const LOTUS := Color("f2a7c3")
const SPRAY := Color("e9fbff")
const SPRAY_TEAL := Color("9fd8d4")

const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 foam : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform float radius = 3.0;
uniform vec4 ripples[6];
varying vec2 wp;
%s
void vertex() {
	wp = VERTEX.xz;
	// The surface lifts a touch on each ripple's front.
	float lift = 0.0;
	for (int i = 0; i < 6; i++) {
		vec4 r = ripples[i];
		if (r.w <= 0.0) continue;
		float front = 0.2 + r.z * 1.7;
		float d = length(VERTEX.xz - r.xy);
		lift += exp(-pow((d - front) / 0.25, 2.0)) * r.w * exp(-r.z * 1.4) * 0.06;
	}
	VERTEX.y += lift;
}
void fragment() {
	float r = length(wp) / radius;
	float t = TIME;
	// Painted depth: shallower and lighter at the rim, in soft wash patches.
	float wash = noise(wp * 0.7 + vec2(t * 0.05, 0.0)) * 0.6 + noise(wp * 1.9 - vec2(0.0, t * 0.08)) * 0.4;
	float depth = smoothstep(1.0, 0.25, r) * (0.75 + 0.35 * wash);
	vec3 c = mix(shallow.rgb, deep.rgb, clamp(depth, 0.0, 1.0));
	// Slow idle ripples: thin cream contour lines of a drifting noise.
	float n = noise(wp * 1.3 + vec2(sin(t * 0.3), cos(t * 0.23)) * 1.5);
	float line = 1.0 - smoothstep(0.0, 0.035, abs(fract(n * 3.0) - 0.5) - 0.44);
	c = mix(c, foam.rgb, line * 0.16 * (0.4 + 0.6 * noise(wp * 0.5 + t * 0.1)));
	// Splash rings: a bright front with a darker trough inside.
	for (int i = 0; i < 6; i++) {
		vec4 rp = ripples[i];
		if (rp.w <= 0.0) continue;
		float d = length(wp - rp.xy);
		float fade = rp.w * exp(-rp.z * 1.4);
		for (int k = 0; k < 2; k++) {
			float front = (0.2 + rp.z * 1.7) * (k == 0 ? 1.0 : 0.62);
			float band = exp(-pow((d - front) / 0.07, 2.0));
			float trough = exp(-pow((d - front + 0.16) / 0.1, 2.0));
			float broken = 0.6 + 0.4 * noise(vec2(atan(wp.y - rp.y, wp.x - rp.x) * 3.0, float(k) * 7.0 + rp.z));
			c = mix(c, foam.rgb, clamp(band * fade * broken * (k == 0 ? 0.85 : 0.5), 0.0, 1.0));
			c *= 1.0 - trough * fade * 0.18;
		}
	}
	// An ink rim and a pale wet lip at the edge.
	c = mix(c, foam.rgb * 0.9, smoothstep(0.9, 0.96, r) * 0.35);
	c = mix(c, lin(vec3(0.12, 0.1, 0.08)), smoothstep(0.965, 0.995, r));
	ALBEDO = c;
}
"""

## A koi seen through the water: a dark shadow, the fish's colours over it,
## dimmed; its tail sways (instance "swim").
const KOI := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 body : source_color = vec4(1.0, 0.5, 0.15, 1.0);
instance uniform vec4 patch : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float swim = 0.0;
%s
float fish(vec2 q, float sway) {
	// q.x along the fish (head +x), q.y across, both -1..1.
	float bend = sway * (0.5 - q.x) * (0.5 - q.x) * 0.5;
	q.y -= bend;
	float bodyd = length(vec2((q.x - 0.12) / 0.6, q.y / (0.42 - 0.12 * q.x)));
	float tail = step(q.x, -0.4) * step(-0.96, q.x) * step(abs(q.y), (-0.4 - q.x) * 1.3 + 0.08);
	return max(1.0 - smoothstep(0.92, 1.0, bodyd), tail);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float sway = sin(swim * 9.0) * 0.6;
	float shadow = fish(q + vec2(0.06, 0.1), sway);
	float f = fish(q, sway);
	float spots = step(0.55, noise(q * 3.0 + vec2(swim * 0.0, 4.0)));
	vec3 col = mix(body.rgb, patch.rgb, spots);
	vec3 c = mix(lin(vec3(0.06, 0.12, 0.13)), col, f);
	ALBEDO = c;
	ALPHA = max(shadow * 0.35, f * 0.72);
}
"""

static var _water_shader: Shader
static var _koi_shader: Shader
static var _pad_mat: StandardMaterial3D

var centre := Vector3.ZERO
var radius := 3.0
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
var _ripples: Array[Vector4] = []  ## x, z (pond space), age, strength
var _pads: Array[Dictionary] = []  ## node, home (x, z), bob, drift
var _koi: Array[Dictionary] = []  ## node, phase, speed, size


## Lays the pond: water at centre.y, about `pond_radius` across, with `pads`
## lily pads and `koi` fish.
func build(pond_centre: Vector3, pond_radius: float, pads := 5, koi := 3) -> void:
	centre = pond_centre
	radius = pond_radius
	if _water_shader == null:
		_water_shader = Shader.new()
		_water_shader.code = WATER % LIN
		_koi_shader = Shader.new()
		_koi_shader.code = KOI % LIN
		_pad_mat = StandardMaterial3D.new()
		_pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_pad_mat.vertex_color_use_as_albedo = true
		_pad_mat.vertex_color_is_srgb = true
		_pad_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = _water_shader
	_water_mat.set_shader_parameter("deep", WATER_DEEP)
	_water_mat.set_shader_parameter("shallow", WATER_SHALLOW)
	_water_mat.set_shader_parameter("radius", radius)
	_water = MeshInstance3D.new()
	_water.mesh = _disc_mesh(radius)
	_water.material_override = _water_mat
	_water.position = centre
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)
	_push_ripples()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in pads:
		var a := TAU * (i + rng.randf() * 0.5) / pads
		var home := Vector2(cos(a), sin(a)) * radius * rng.randf_range(0.45, 0.78)
		var size := rng.randf_range(0.35, 0.55) * clampf(radius / 3.0, 0.7, 1.3)
		var pad := MeshInstance3D.new()
		pad.mesh = _pad_mesh(size, i == 1)
		pad.material_override = _pad_mat
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pad.rotation.y = rng.randf() * TAU
		add_child(pad)
		_pads.append({"node": pad, "home": home, "bob": 0.0, "bob_v": 0.0, "drift": Vector2.ZERO,
			"phase": rng.randf() * TAU})
	var looks: Array = [[Color("f07a2a"), Color("fff4e6")], [Color("fff4e6"), Color("e0412b")],
		[Color("2a2420"), Color("f0a040")]]
	for i in koi:
		var fish := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 0.5)
		q.orientation = PlaneMesh.FACE_Y
		fish.mesh = q
		var m := ShaderMaterial.new()
		m.shader = _koi_shader
		fish.material_override = m
		fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var look: Array = looks[i % looks.size()]
		fish.set_instance_shader_parameter("body", look[0])
		fish.set_instance_shader_parameter("patch", look[1])
		add_child(fish)
		_koi.append({"node": fish, "phase": rng.randf() * TAU, "speed": rng.randf_range(0.18, 0.3) * (1 if i % 2 else -1),
			"size": rng.randf_range(0.95, 1.2) * clampf(radius / 3.0, 0.7, 1.2), "spook": 0.0})
	_tick(0.0)


## Something falls in at `at`: a crown of spray, ripple rings and a pale flash
## on the water; big (a fighter) throws more and wider.
func splash(at: Vector3, big := false) -> void:
	var surface := Vector3(at.x, centre.y + 0.02, at.z)
	var k := 1.6 if big else 1.0
	var n := 18 if big else 11
	for i in _count(n):
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		bit("dot", surface + out * 0.25 * k, (out * _rng.randf_range(1.6, 2.8) + Vector3.UP * _rng.randf_range(3.5, 5.5)) * sqrt(k),
			_rng.randf_range(0.55, 0.8), _rng.randf_range(0.14, 0.2) * k, SPRAY if i % 3 else SPRAY_TEAL, 13.0, 0.5,
			0.06)
	# The central jet.
	spray("dot", 7 if not big else 12, surface, Vector3.UP, 0.25, 4.5 * sqrt(k), 7.0 * sqrt(k), 0.7, 0.13 * k,
		[SPRAY, Color.WHITE], 14.0, 0.3, 0.05)
	ring(surface + Vector3.UP * 0.02, Color(CREAM, 0.95), 0.3 * k, 1.5 * k, 0.55, 0.4)
	ring(surface + Vector3.UP * 0.02, Color(SPRAY, 0.7), 0.2 * k, 2.3 * k, 0.9, 0.6, Basis(), 0.18)
	glow(surface + Vector3.UP * 0.01, Color(SPRAY, 0.3), 0.8 * k, 2.2 * k, 0.35, false)
	spray("puff", 4 if not big else 7, surface + Vector3.UP * 0.1, Vector3.UP, 1.2, 0.8, 1.6, 0.5, 0.45 * k,
		[Color(SPRAY, 0.6)], -0.5, 2.5, 0.0, 1.8)
	var local := Vector2(at.x - centre.x, at.z - centre.z)
	_ripples.append(Vector4(local.x, local.y, 0.0, 1.0 if big else 0.75))
	if _ripples.size() > RIPPLES:
		_ripples.remove_at(0)
	# Pads near it bob and drift away; koi dart off.
	for pad in _pads:
		var off: Vector2 = (pad["home"] as Vector2) + (pad["drift"] as Vector2) - local
		var d := off.length()
		var push := clampf(1.0 - d / (2.5 * k), 0.0, 1.0)
		pad["bob_v"] = float(pad["bob_v"]) - 1.4 * push * k
		if d > 0.01:
			pad["drift"] = (pad["drift"] as Vector2) + off / d * push * 0.35 * k
	for fish in _koi:
		fish["spook"] = 1.0


func _reset() -> void:
	_ripples.clear()
	if _water_mat != null:
		_push_ripples()


func _tick(delta: float) -> void:
	if _water == null:
		return
	for i in range(_ripples.size() - 1, -1, -1):
		var r := _ripples[i]
		r.z += delta
		_ripples[i] = r
		if r.z > 3.0:
			_ripples.remove_at(i)
	_push_ripples()
	for pad in _pads:
		# A spring for the bob; the drift creeps back home.
		var v := float(pad["bob_v"]) - float(pad["bob"]) * 60.0 * delta
		v *= exp(-3.0 * delta)
		pad["bob_v"] = v
		pad["bob"] = float(pad["bob"]) + v * delta
		pad["drift"] = (pad["drift"] as Vector2) * exp(-0.4 * delta)
		var at: Vector2 = (pad["home"] as Vector2) + (pad["drift"] as Vector2)
		var node := pad["node"] as Node3D
		node.position = centre + Vector3(at.x, 0.03 + float(pad["bob"]) * 0.1 + 0.01 * sin(_clock * 1.3 +
			float(pad["phase"])), at.y)
		node.rotation.x = float(pad["bob"]) * 0.25
	for fish in _koi:
		var spook := float(fish["spook"])
		fish["spook"] = maxf(0.0, spook - delta * 0.6)
		fish["phase"] = float(fish["phase"]) + delta * float(fish["speed"]) * (1.0 + spook * 3.0)
		var ph := float(fish["phase"])
		var pos := _koi_path(ph)
		var ahead := _koi_path(ph + 0.02 * signf(float(fish["speed"])))
		var head := ahead - pos
		var node := fish["node"] as Node3D
		node.position = centre + Vector3(pos.x, 0.012, pos.y)
		node.rotation.y = atan2(-head.y, head.x)
		node.scale = Vector3.ONE * float(fish["size"])
		node.set_instance_shader_parameter("swim", _clock * (1.0 + spook * 2.5) + ph * 3.0)


## A lazy figure-of-eight round the pond, at phase ph.
func _koi_path(ph: float) -> Vector2:
	return Vector2(sin(ph * 2.0) * 0.62, sin(ph * 3.0 + 0.7) * 0.5).rotated(ph * 0.3) * radius


func _push_ripples() -> void:
	var arr := PackedVector4Array()
	for i in RIPPLES:
		arr.append(_ripples[i] if i < _ripples.size() else Vector4.ZERO)
	_water_mat.set_shader_parameter("ripples", arr)


## A slightly ragged round disc (pond space, metres).
func _disc_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var rings := 8
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var wob: Array[float] = []
	for j in segs:
		wob.append(1.0 + 0.04 * sin(j * 0.9) + rng.randf_range(-0.015, 0.015))
	for i in rings:
		for j in segs:
			var r0 := r * float(i) / rings
			var r1 := r * float(i + 1) / rings
			var a0 := TAU * j / segs
			var a1 := TAU * (j + 1) / segs
			var w0 := lerpf(1.0, wob[j], float(i + 1) / rings) if i + 1 == rings else 1.0
			var w1 := lerpf(1.0, wob[(j + 1) % segs], 1.0) if i + 1 == rings else 1.0
			var quad: Array[Vector3] = [Vector3(cos(a0), 0, sin(a0)) * r0, Vector3(cos(a0), 0, sin(a0)) * r1 * w0,
				Vector3(cos(a1), 0, sin(a1)) * r1 * w1, Vector3(cos(a1), 0, sin(a1)) * r0]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[k])
	return st.commit()


## A lily pad: a disc with a notch, two greens and a dark rim; with_lotus adds
## a pink flower.
func _pad_mesh(size: float, with_lotus: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 20
	var notch := 0.5
	for j in segs:
		var a0 := notch * 0.5 + (TAU - notch) * j / segs
		var a1 := notch * 0.5 + (TAU - notch) * (j + 1) / segs
		var c0 := PAD_LIGHT if j % 2 == 0 else PAD
		for v: Array in [[Vector3.ZERO, PAD_LIGHT], [Vector3(cos(a1), 0, sin(a1)) * size, c0.darkened(0.25)],
				[Vector3(cos(a0), 0, sin(a0)) * size, c0.darkened(0.25)]]:
			st.set_color(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
		# The dark rim.
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		for v: Vector3 in [o0 * size, o1 * size, o1 * size * 1.07, o0 * size, o1 * size * 1.07, o0 * size * 1.07]:
			st.set_color(Color("2d4a22"))
			st.set_normal(Vector3.UP)
			st.add_vertex(v - Vector3.UP * 0.003)
	if with_lotus:
		for k in 6:
			var a := TAU * k / 6.0
			var tip := Vector3(cos(a) * size * 0.32, size * 0.42, sin(a) * size * 0.32) + Vector3(size * 0.3, 0, 0)
			var base := Vector3(size * 0.3, 0.02, 0)
			var side := Vector3(-sin(a), 0, cos(a)) * size * 0.14
			for v: Array in [[base, LOTUS.darkened(0.15)], [tip + side, LOTUS], [tip - side, Color("fff0f5")]]:
				st.set_color(v[1])
				st.set_normal(Vector3.UP)
				st.add_vertex(v[0])
	return st.commit()
