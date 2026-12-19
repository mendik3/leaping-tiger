class_name GongGateFx
extends GolfFuFx
## The Gong gate (client only, look only): striking its gong bursts shimmer
## rings off it; while the gate is open a brush ring round the gong runs down
## like a clock showing the time left (gold, turning red near the end), the
## gate line glows gold on the floor, the ring and gate flash at 3, 2 and 1 s
## left, dust shivers off the portcullis in its last 0.5 s and it lands in a
## slam of dust.
##
##   var fx := GongGateFx.new(); view.add_child(fx)
##   fx.setup(gong, normal, gate_a, gate_b, 3.0)   # gong face centre and its normal (towards
##                                                 # the strikers), the gate line's ends on the
##                                                 # floor, the portcullis's height
##   fx.strike(at)                                 # one-shot: the gong struck at `at`
##   fx.open(time_left, 4.0)                       # every frame from the sim: s left open
##                                                 # (0 shut) of the full open time
##
## Budget: the clock ring and the gate glow 1 draw each; a strike 8 bits, 3
## rings, 2 glows; a ding 1 ring, 1 glow; the shudder 8 dust a second; the
## slam 14 bits, 1 ring.

const RED := Color("e0482a")
const DUST := Color("d9c8a4")
const SHIMMER := Color("fff1c0")
const GONG_R := 0.9  ## m: the clock ring's radius round the gong
const SHUDDER := 0.5

const CLOCK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 gold : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 red : source_color = vec4(0.88, 0.28, 0.16, 1.0);
uniform float fill = 0.0;
uniform float flash = 0.0;
%s
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Clockwise from the top, the part still to run.
	float ang = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);
	float rag = (noise(vec2(ang * 40.0, r * 8.0)) - 0.5) * 0.06;
	float ring = smoothstep(0.74, 0.8, r + rag) * (1.0 - smoothstep(0.92, 0.98, r + rag));
	float left = step(ang, fill) * step(0.0005, fill);
	float ghost = ring * 0.18 * step(0.0005, fill);
	// Tick marks at the whole seconds.
	float ticks = step(0.985, fract(ang * 4.0 + 0.0075)) * smoothstep(0.7, 0.74, r) * (1.0 - smoothstep(0.98, 1.0, r));
	vec3 c = mix(red.rgb, gold.rgb, smoothstep(0.1, 0.4, fill));
	c = mix(c, vec3(1.0, 0.97, 0.85), flash);
	ALBEDO = lin(c);
	ALPHA = clamp(ring * left * (0.85 + flash * 0.15) + ghost + ticks * 0.5 * step(0.0005, fill), 0.0, 1.0);
}
"""

const LINE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 gold : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform float open = 0.0;
uniform float flash = 0.0;
%s
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float rag = (noise(vec2(UV.x * 2.0, UV.y * 6.0)) - 0.5) * 0.3;
	float body = 1.0 - smoothstep(0.3, 1.0, x + rag);
	float run = 0.75 + 0.25 * sin(UV.x * 3.0 - TIME * 4.0);
	ALBEDO = lin(mix(gold.rgb, vec3(1.0), flash * 0.5));
	ALPHA = clamp(body * open * (0.45 * run + flash * 0.4), 0.0, 1.0);
}
"""

var gong := Vector3.ZERO
var normal := Vector3.BACK
var gate_a := Vector3.ZERO
var gate_b := Vector3.RIGHT
var height := 3.0
var _clock_mat: ShaderMaterial
var _line_mat: ShaderMaterial
var _clock_ring: MeshInstance3D
var _line: MeshInstance3D
var _left := 0.0
var _flash := 0.0
var _dust_owed := 0.0


func setup(gong_at: Vector3, gong_normal: Vector3, a: Vector3, b: Vector3, gate_height := 3.0) -> void:
	gong = gong_at
	normal = gong_normal.normalized()
	gate_a = a
	gate_b = b
	height = gate_height
	if _clock_ring != null:
		_clock_ring.queue_free()
		_line.queue_free()
	_clock_mat = overlay_material(CLOCK)
	_clock_ring = disc(gong + normal * 0.08, GONG_R * 1.25, _clock_mat, facing(normal))
	_line_mat = overlay_material(LINE)
	var edges := straight(a, b, 1.6, 4)
	_line = band(edges[0], edges[1], _line_mat, 0.04)
	place((gong + (a + b) * 0.5) * 0.5, gong.distance_to((a + b) * 0.5) * 0.5 + a.distance_to(b) * 0.5 + 5.0)


## The gong struck at `at`: shimmer rings off its face, a bright glow.
func strike(at: Vector3) -> void:
	var face := facing(normal)
	ring(at + normal * 0.1, Color(SHIMMER, 0.95), 0.2, 1.6, 0.4, 0.25, face)
	ring(at + normal * 0.14, Color(GOLD, 0.9), 0.3, 2.4, 0.55, 0.4, face, 0.08)
	ring(at + normal * 0.18, Color(SHIMMER, 0.6), 0.4, 3.2, 0.7, 0.6, face, 0.16)
	glow(at + normal * 0.2, Color(GOLD, 0.85), 1.4, 3.0, 0.3)
	glow(at + normal * 0.25, Color(SHIMMER, 0.95), 0.8, 1.6, 0.12)
	spray("dot", 8, at + normal * 0.2, normal + Vector3.UP * 0.3, 0.9, 2.5, 5.0, 0.5, 0.13, [GOLD, SHIMMER], 4.0, 1.5)


## Seconds the gate stays open now (0: shut), of `total`.
func open(time_left: float, total := 4.0) -> void:
	var now := maxf(time_left, 0.0)
	if now < _left:
		# A whole second passed: a ding.
		# A whole second (3, 2 or 1 left) passed: a ding.
		if ceilf(now) < ceilf(_left) and ceilf(_left) <= 4.0 and now > 0.0:
			_ding()
		if now <= 0.0:
			_slam()
	_left = now
	_clock_mat.set_shader_parameter("fill", clampf(now / maxf(total, 0.01), 0.0, 1.0))
	_line_mat.set_shader_parameter("open", 1.0 if now > 0.0 else 0.0)


func _ding() -> void:
	_flash = 1.0
	ring(gong + normal * 0.12, Color(SHIMMER, 0.9), GONG_R * 1.0, GONG_R * 1.9, 0.35, 0.35, facing(normal))
	glow(gong + normal * 0.2, Color(GOLD, 0.55), 1.4, 2.2, 0.2)


func _slam() -> void:
	var mid := (gate_a + gate_b) * 0.5
	ring(mid + Vector3.UP * 0.05, Color(DUST, 0.85), 0.6, gate_a.distance_to(gate_b) * 0.7, 0.45, 0.55)
	var n := _count(14)
	var side := (gate_b - gate_a).normalized().cross(Vector3.UP)
	for i in n:
		var p := gate_a.lerp(gate_b, (i + 0.5) / n) + Vector3.UP * 0.15
		var out := side * (1.0 if i % 2 == 0 else -1.0)
		bit("puff", p, out * _rng.randf_range(1.5, 3.0) + Vector3.UP * _rng.randf_range(0.3, 0.9), 0.6,
			_rng.randf_range(0.45, 0.65), Color(DUST, 0.75), -0.4, 3.0, 0.0, 1.8)


func _reset() -> void:
	_left = 0.0
	_flash = 0.0
	if _clock_mat != null:
		_clock_mat.set_shader_parameter("fill", 0.0)
		_line_mat.set_shader_parameter("open", 0.0)


func _tick(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 4.0)
	if _clock_mat == null:
		return
	_clock_mat.set_shader_parameter("flash", _flash)
	_line_mat.set_shader_parameter("flash", _flash)
	# The portcullis shudders: dust shaken off its top.
	if _left > 0.0 and _left < SHUDDER:
		_dust_owed += delta * 8.0 * GameSettings.particle_density()
		while _dust_owed >= 1.0:
			_dust_owed -= 1.0
			var p := gate_a.lerp(gate_b, _rng.randf()) + Vector3.UP * height
			bit("puff", p, Vector3(0, -0.5, 0), 0.6, 0.35, Color(DUST, 0.65), 3.0, 1.0, 0.0, 1.5)
