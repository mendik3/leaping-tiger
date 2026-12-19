class_name StreamGutterFx
extends GolfFuFx
## The stream gutter's water (client only, look only): a ribbon of painted water
## laid along the gutter's path, its streaks and flecks scrolling downstream,
## foaming white where it bends hard or drops, with foam dabs and spray
## churning at each drop. Bends and drops are found from the path itself.
##
##   var fx := StreamGutterFx.new(); view.add_child(fx)
##   fx.build(path, 1.0, 2.2)    # water surface points, width (m), flow (m/s)
##   fx.splash(at)               # a ball (or a fighter) drops in
##
## path: the water surface's centre line, upstream first, in the parent's space.
## Budget: water 1 draw call; foam at most 6 dabs and 4 drops a second per drop
## or hard bend (cap 64 live per kind); a splash 12 bits, 1 ring.

const STEP := 0.25  ## m between the ribbon's rows
const BEND_FOAM := 0.9  ## rad of turn per m that foams fully
const DROP_FOAM := 0.6  ## m of fall per m that foams fully
const FOAM_SPREAD := 1.0  ## m the foam spreads up and down stream of a spot
const DEEP := Color("1f5a63")
const SHALLOW := Color("4f9a94")
const FOAM := Color("f4fbf6")
const SPRAY: Array[Color] = [Color("e9fbff"), Color("aee3e6"), Color("ffffff")]

const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 foam : source_color;
uniform float flow = 2.0;
uniform float width = 1.0;
%s
void fragment() {
	float s = UV.x;
	float x = (UV.y - 0.5) * width;
	float t = TIME;
	float edge = abs(UV.y - 0.5) * 2.0;
	// Darker in the middle of the channel, lighter at its sides.
	vec3 c = mix(deep.rgb, shallow.rgb, smoothstep(0.2, 1.0, edge));
	// Streaks: noise stretched along the flow, scrolling downstream.
	vec2 q = vec2((s - t * flow) * 0.55, x * 3.2);
	float n = noise(q) * 0.6 + noise(q * vec2(2.3, 2.1) + 5.0) * 0.4;
	float streak = smoothstep(0.62, 0.7, n) * (1.0 - smoothstep(0.78, 0.9, n));
	c = mix(c, foam.rgb, streak * 0.4);
	float dark = smoothstep(0.32, 0.25, n);
	c *= 1.0 - dark * 0.12;
	// Foam where it bends or drops (COLOR.r), churning faster than the flow.
	float f = COLOR.r;
	vec2 fq = vec2((s - t * flow * 1.3) * 2.2, x * 5.0);
	float fn = noise(fq) * 0.55 + noise(fq * 2.7 + 3.0) * 0.45;
	float froth = smoothstep(0.8 - f * 0.32, 0.86 - f * 0.32, fn) * smoothstep(0.05, 0.3, f);
	// A pale lip of foam along each bank.
	float lip = smoothstep(0.82, 0.97, edge) * (0.45 + 0.4 * noise(vec2((s - t * flow) * 3.0, UV.y * 9.0)));
	c = mix(c, foam.rgb, clamp(max(froth, lip * 0.7), 0.0, 1.0));
	// An ink line at the very edge.
	c = mix(c, lin(vec3(0.1, 0.12, 0.12)), smoothstep(0.96, 1.0, edge) * 0.7);
	ALBEDO = c;
}
"""

static var _shader: Shader

var path := PackedVector3Array()
var width := 1.0
var flow := 2.2
var _mat: ShaderMaterial
var _spots: Array[Dictionary] = []  ## foam spots: at, dir, drop (bool), owed


## Lays the water along `water_path` (upstream first), `gutter_width` m across,
## flowing at `flow_speed` m/s.
func build(water_path: PackedVector3Array, gutter_width := 1.0, flow_speed := 2.2) -> void:
	path = water_path
	width = gutter_width
	flow = flow_speed
	if _shader == null:
		_shader = Shader.new()
		_shader.code = WATER % LIN
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("deep", DEEP)
	_mat.set_shader_parameter("shallow", SHALLOW)
	_mat.set_shader_parameter("foam", FOAM)
	_mat.set_shader_parameter("flow", flow)
	_mat.set_shader_parameter("width", width)
	var node := MeshInstance3D.new()
	node.mesh = _ribbon()
	node.material_override = _mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Something drops into the gutter at `at`: a small splash and a ring.
func splash(at: Vector3, big := false) -> void:
	var k := 1.5 if big else 1.0
	spray("dot", 10 if not big else 16, at, Vector3.UP, 0.8, 2.5 * k, 4.5 * k, 0.55, 0.13 * k, SPRAY, 13.0, 0.4, 0.06)
	spray("puff", 2 if not big else 4, at + Vector3.UP * 0.1, Vector3.UP, 1.0, 0.6, 1.2, 0.45, 0.45 * k,
		[Color(FOAM, 0.7)], -0.3, 2.0, 0.0, 1.7)
	ring(at + Vector3.UP * 0.02, Color(CREAM, 0.9), 0.25 * k, minf(width * 0.9, 1.2) * k, 0.45, 0.45)


## Resamples the path, finds bends and drops, and builds the ribbon mesh:
## UV.x metres along, UV.y across (0 left bank, 1 right), COLOR.r foam.
func _ribbon() -> ArrayMesh:
	var pts: Array[Vector3] = []
	var dist: Array[float] = []
	var total := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var seg := a.distance_to(b)
		var n := maxi(1, ceili(seg / STEP))
		for j in n:
			pts.append(a.lerp(b, float(j) / n))
			dist.append(total + seg * float(j) / n)
		total += seg
	pts.append(path[path.size() - 1])
	dist.append(total)
	var count := pts.size()
	var tangents: Array[Vector3] = []
	for i in count:
		var t := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		tangents.append(Vector3(t.x, 0, t.z).normalized())
	# How hard it turns and falls round each row (per m), then foam spread round
	# the worst spots.
	var raw: Array[float] = []
	for i in count:
		var lo := maxi(i - 2, 0)
		var hi := mini(i + 2, count - 1)
		var span := maxf(dist[hi] - dist[lo], 0.01)
		var turn := absf(tangents[lo].signed_angle_to(tangents[hi], Vector3.UP)) / span
		var fall := maxf(0.0, pts[lo].y - pts[hi].y) / span
		raw.append(maxf(turn / BEND_FOAM, fall / DROP_FOAM))
	var foam: Array[float] = []
	for i in count:
		var best := 0.0
		for j in count:
			var d := absf(dist[j] - dist[i])
			if d < FOAM_SPREAD:
				best = maxf(best, minf(raw[j], 1.0) * (1.0 - d / FOAM_SPREAD))
		foam.append(best)
	# Foam spots for the dabs: the local peaks above half.
	_spots.clear()
	var last := -INF
	for i in count:
		var peak := raw[i] >= 0.5 and raw[i] >= raw[maxi(i - 1, 0)] and raw[i] >= raw[mini(i + 1, count - 1)]
		if peak and dist[i] - last > 1.5:
			last = dist[i]
			var fall := pts[maxi(i - 2, 0)].y - pts[mini(i + 2, count - 1)].y > 0.1
			_spots.append({"at": pts[mini(i + 1, count - 1)], "dir": tangents[i], "drop": fall, "owed": 0.0})
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count - 1:
		var rows: Array = []
		for r in [i, i + 1]:
			var side := tangents[r].cross(Vector3.UP).normalized()
			rows.append([pts[r] - side * width * 0.5, pts[r] + side * width * 0.5, dist[r], foam[r]])
		var r0: Array = rows[0]
		var r1: Array = rows[1]
		var quad := [[r0[0], Vector2(r0[2], 0), r0[3]], [r0[1], Vector2(r0[2], 1), r0[3]],
			[r1[1], Vector2(r1[2], 1), r1[3]], [r1[0], Vector2(r1[2], 0), r1[3]]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var v: Array = quad[k]
			st.set_color(Color(float(v[2]), 0, 0))
			st.set_uv(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	return st.commit()


func _tick(delta: float) -> void:
	for spot in _spots:
		spot["owed"] = float(spot["owed"]) + delta * 6.0 * GameSettings.particle_density()
		var at: Vector3 = spot["at"]
		var dir: Vector3 = spot["dir"]
		while float(spot["owed"]) >= 1.0:
			spot["owed"] = float(spot["owed"]) - 1.0
			var side := dir.cross(Vector3.UP) * _rng.randf_range(-0.4, 0.4) * width
			bit("puff", at + side + Vector3.UP * 0.05, dir * flow * _rng.randf_range(0.5, 0.9) + Vector3.UP * 0.25,
				_rng.randf_range(0.5, 0.8), _rng.randf_range(0.22, 0.34) * width, Color(FOAM, 0.85), 0.0, 1.0, 0.0,
				1.5)
			if bool(spot["drop"]) and _rng.randf() < 0.7:
				bit("dot", at + side, dir * flow * 0.6 + Vector3.UP * _rng.randf_range(1.2, 2.4), 0.45,
					_rng.randf_range(0.06, 0.1), SPRAY[_rng.randi() % SPRAY.size()], 10.0, 0.2, 0.06)
