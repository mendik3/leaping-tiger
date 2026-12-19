class_name StreamChannelFx
extends GolfFuFx
## The Stream channel's water (client only, look only). The prop
## (GolfFuProps.stream_channel) owns the meshes; this puts a painted water
## shader on its "water" mesh: streaks, flecks and flow chevrons scrolling
## downstream, foaming white where the path bends hard or drops, with foam
## dabs and spray churning at those spots, and a splash when something drops in.
##
##   var fx := StreamChannelFx.new(); view.add_child(fx)
##   fx.attach(channel, path, 2.2, 4.5)   # the prop, the same path and width, flow m/s
##   fx.splash(at)                        # a ball drops in; splash(at, true) for a fighter
##
## path is the prop's own (its root's space). The water's UVs are the prop's:
## u across, v = metres along / width.
## Budget: 1 draw (the prop's water, re-shaded); foam at most FOAM_SPOTS spots,
## each 4 dabs and 2 drops a second; a splash 10-16 bits, 1 ring.

const BEND_FOAM := 0.7  ## rad of turn (within a couple of metres) that foams fully
const DROP_FOAM := 0.6  ## m of fall per m that foams fully
const FOAM_RADIUS := 1.6  ## m the foam spreads round a spot
const FOAM_SPOTS := 8
const DEEP := Color("1f5a63")
const SHALLOW := Color("4f9a94")
const FOAM := Color("f4fbf6")
const SPRAY: Array[Color] = [Color("e9fbff"), Color("aee3e6"), Color("ffffff")]

const WATER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, fog_disabled;
uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 foam : source_color;
uniform float flow = 4.5;
uniform float width = 2.2;
uniform vec4 spots[8];
varying vec2 wp;
%s
void vertex() {
	wp = VERTEX.xz;
}
void fragment() {
	float s = UV.y * width;
	float x = (UV.x - 0.5) * width;
	float t = TIME;
	float edge = abs(UV.x - 0.5) * 2.0;
	vec3 c = mix(deep.rgb, shallow.rgb, smoothstep(0.2, 1.0, edge));
	// Streaks: noise stretched along the flow, scrolling downstream.
	vec2 q = vec2((s - t * flow) * 0.45, x * 2.2);
	float n = noise(q) * 0.6 + noise(q * vec2(2.3, 2.1) + 5.0) * 0.4;
	float streak = smoothstep(0.62, 0.7, n) * (1.0 - smoothstep(0.78, 0.9, n));
	c = mix(c, foam.rgb, streak * 0.4);
	c *= 1.0 - smoothstep(0.32, 0.25, n) * 0.12;
	// Painted chevrons pointing downstream, a brush's width, slightly ragged.
	float run = (s - t * flow * 0.6) / 2.4 + abs(x) / width * 0.9;  // edges trail the tip: it points downstream
	float chev = smoothstep(0.44, 0.48, fract(run)) * (1.0 - smoothstep(0.56, 0.6, fract(run)));
	chev *= (1.0 - smoothstep(0.5, 0.62, edge)) * (0.6 + 0.4 * noise(vec2(s * 4.0, x * 6.0)));
	c = mix(c, foam.rgb, chev * 0.45);
	// Foam round the bends and drops.
	float f = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 sp = spots[i];
		if (sp.w <= 0.0) continue;
		f = max(f, sp.w * (1.0 - smoothstep(0.0, sp.z, length(wp - sp.xy))));
	}
	vec2 fq = vec2((s - t * flow * 1.3) * 1.6, x * 3.5);
	float fn = noise(fq) * 0.55 + noise(fq * 2.7 + 3.0) * 0.45;
	float froth = smoothstep(0.8 - f * 0.32, 0.86 - f * 0.32, fn) * smoothstep(0.05, 0.3, f);
	float lip = smoothstep(0.84, 0.98, edge) * (0.45 + 0.4 * noise(vec2((s - t * flow) * 2.0, UV.x * 9.0)));
	c = mix(c, foam.rgb, clamp(max(froth, lip * 0.6), 0.0, 1.0));
	ALBEDO = c;
	ALPHA = 0.9;
}
"""

static var _shader: Shader

var width := 2.2
var flow := 4.5
var _channel: Node3D
var _spots: Array[Vector4] = []  ## x, z (channel space), radius, strength
var _spot_dirs: Array[Vector3] = []
var _spot_drop: Array[bool] = []
var _spot_y: Array[float] = []
var _owed := 0.0


## channel: GolfFuProps.stream_channel(path, width)'s root; path, width: the
## same as given to it; flow_speed: m/s downstream.
func attach(channel: Node3D, path: Array[Vector3], channel_width := 2.2, flow_speed := 4.5) -> void:
	_channel = channel
	width = channel_width
	flow = flow_speed
	if _shader == null:
		_shader = Shader.new()
		_shader.code = WATER % LIN
	_find_spots(path)
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("deep", DEEP)
	mat.set_shader_parameter("shallow", SHALLOW)
	mat.set_shader_parameter("foam", FOAM)
	mat.set_shader_parameter("flow", flow)
	mat.set_shader_parameter("width", width)
	var arr := PackedVector4Array()
	for i in FOAM_SPOTS:
		arr.append(_spots[i] if i < _spots.size() else Vector4.ZERO)
	mat.set_shader_parameter("spots", arr)
	var water := channel.get_node_or_null("water") as GeometryInstance3D
	if water != null:
		water.material_override = mat
	if channel.is_inside_tree() and not path.is_empty():
		var lo := path[0]
		var hi := path[0]
		for p in path:
			lo = lo.min(p)
			hi = hi.max(p)
		var mid := channel.global_transform * ((lo + hi) * 0.5)
		place(mid, maxf((hi - lo).length() * 0.5 + 3.0, 6.0))


## Something drops into the channel at `at`: a small splash and a ring.
func splash(at: Vector3, big := false) -> void:
	var k := 1.5 if big else 1.0
	spray("dot", 10 if not big else 16, at, Vector3.UP, 0.8, 2.5 * k, 4.5 * k, 0.55, 0.15 * k, SPRAY, 13.0, 0.4, 0.06)
	spray("puff", 2 if not big else 4, at + Vector3.UP * 0.1, Vector3.UP, 1.0, 0.6, 1.2, 0.45, 0.5 * k,
		[Color(FOAM, 0.7)], -0.3, 2.0, 0.0, 1.7)
	ring(at + Vector3.UP * 0.02, Color(CREAM, 0.9), 0.3 * k, minf(width * 0.5, 1.3) * k, 0.45, 0.45)


## Finds the bends and drops along the path (worst first, at most FOAM_SPOTS,
## at least 3 m apart). Only rows within a few metres are compared, so long
## streams stay cheap.
func _find_spots(path: Array[Vector3]) -> void:
	_spots.clear()
	_spot_dirs.clear()
	_spot_drop.clear()
	_spot_y.clear()
	var dist: Array[float] = [0.0]
	for i in range(1, path.size()):
		dist.append(dist[i - 1] + path[i].distance_to(path[i - 1]))
	var found: Array[Array] = []  ## [score, index]
	for i in path.size():
		var lo := i
		var hi := i
		while lo > 0 and dist[i] - dist[lo] < 1.0:
			lo -= 1
		while hi < path.size() - 1 and dist[hi] - dist[i] < 1.0:
			hi += 1
		if hi == lo:
			continue
		var span := maxf(dist[hi] - dist[lo], 0.01)
		var t0 := Vector3(path[mini(lo + 1, hi)] - path[lo])
		var t1 := Vector3(path[hi] - path[maxi(hi - 1, lo)])
		t0.y = 0.0
		t1.y = 0.0
		if t0.length_squared() < 1e-6 or t1.length_squared() < 1e-6:
			continue
		var turn := absf(t0.signed_angle_to(t1, Vector3.UP))
		var fall := maxf(0.0, path[lo].y - path[hi].y) / span
		var score := maxf(turn / BEND_FOAM, fall / DROP_FOAM)
		if score >= 0.4:
			found.append([score, i, fall / DROP_FOAM > turn / BEND_FOAM])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for f: Array in found:
		var i := int(f[1])
		var p := path[i]
		var near := false
		for sp in _spots:
			if Vector2(sp.x, sp.y).distance_to(Vector2(p.x, p.z)) < 3.0:
				near = true
		if near:
			continue
		_spots.append(Vector4(p.x, p.z, FOAM_RADIUS, minf(float(f[0]), 1.0)))
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		ahead.y = 0.0
		_spot_dirs.append(ahead.normalized())
		_spot_drop.append(bool(f[2]))
		_spot_y.append(p.y)
		if _spots.size() >= FOAM_SPOTS:
			break


func _tick(delta: float) -> void:
	if _spots.is_empty() or _channel == null or not is_instance_valid(_channel):
		return
	_owed += delta * 4.0 * _spots.size() * GameSettings.particle_density()
	var to_me := (global_transform.affine_inverse() * _channel.global_transform) if is_inside_tree() else Transform3D()
	var water_y := 0.06
	while _owed >= 1.0:
		_owed -= 1.0
		var k := _rng.randi() % _spots.size()
		var sp := _spots[k]
		var dir := to_me.basis * _spot_dirs[k]
		var side := dir.cross(Vector3.UP) * _rng.randf_range(-0.35, 0.35) * width
		var at := to_me * Vector3(sp.x, _spot_y[k] + water_y, sp.y) + side
		bit("puff", at, dir * flow * _rng.randf_range(0.4, 0.7) + Vector3.UP * 0.3, _rng.randf_range(0.5, 0.8),
			_rng.randf_range(0.3, 0.45), Color(FOAM, 0.85), 0.0, 1.0, 0.0, 1.5)
		if _spot_drop[k] or _rng.randf() < 0.5:
			bit("dot", at, dir * flow * 0.5 + Vector3.UP * _rng.randf_range(1.5, 2.6), 0.45,
				_rng.randf_range(0.12, 0.16), SPRAY[_rng.randi() % SPRAY.size()], 10.0, 0.2, 0.05)
