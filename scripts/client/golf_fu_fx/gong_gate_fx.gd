class_name GongGateFx
extends GolfFuFx
## The Gong gate (client only, look only), on GolfFuProps.gong_gate() and
## gate_gong(): striking the gong bursts shimmer rings off its face and lights
## it; while the gate is open two brush clocks lying on the floor (one on the
## camera's side of the gate, one at the gong's foot, so the fixed match
## camera sees both whichever way the gong faces) run down clockwise from
## their far side showing the time left, gold turning red; the gate line
## glows gold; clocks and gate flash at 3, 2 and 1 s left. The fall is
## telegraphed: in its last WARN s the gate line pulses red, fast, the gate's
## trim flashes, the portcullis judders and dust pours off the gate's top; it
## lands in a slam of dust.
##
##   var fx := GongGateFx.new(); view.add_child(fx)
##   fx.attach(gate, gong, 2.6)       # gong_gate(width)'s and gate_gong()'s roots, in the tree
##   fx.strike()                      # one-shot: the gong struck
##   fx.open(time_left, 4.0)          # every frame from the sim: s left open (0 shut)
##                                    # of the full open time
##
## The view still lifts the portcullis (its position.y); the effect only
## judders its x in the last WARN s. Clocks and gate line are hidden while shut.
## Budget: 2 clocks and the gate line 1 draw each (hidden while shut); a
## strike 8 bits, 3 rings, 2 glows; a ding 2 rings, 1 glow; the warning about
## 30 dust a second; the slam 22 bits, 2 rings.

const RED := Color("e0482a")
const DUST := Color("d9c8a4")
const SHIMMER := Color("fff1c0")
const GONG_R := 0.85
const CLOCK_R := 1.3
const WARN := 0.6  ## s before the fall the warning starts

const CLOCK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 gold : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 red : source_color = vec4(0.88, 0.28, 0.16, 1.0);
uniform float fill = 0.0;
uniform float flash = 0.0;
uniform float seconds = 4.0;
%s
void fragment() {
	// UV.y runs towards +Z (the camera): the far side (-Z) is twelve o'clock,
	// and it runs clockwise seen from above.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	float ang = fract(atan(p.x, p.y) / 6.2831853 + 1.0);
	float rag = (noise(vec2(ang * 40.0, r * 8.0)) - 0.5) * 0.06;
	float ring = smoothstep(0.62, 0.68, r + rag) * (1.0 - smoothstep(0.9, 0.96, r + rag));
	float left = step(ang, fill);
	float ghost = ring * 0.22;
	float ticks = step(1.0 - 0.012 * seconds, fract(ang * seconds + 0.006 * seconds))
		* smoothstep(0.58, 0.62, r) * (1.0 - smoothstep(0.98, 1.0, r));
	float hub = 1.0 - smoothstep(0.12, 0.18, r);
	vec3 c = mix(red.rgb, gold.rgb, smoothstep(0.1, 0.4, fill));
	c = mix(c, vec3(1.0, 0.97, 0.85), flash);
	ALBEDO = lin(c);
	ALPHA = clamp(ring * left * 0.95 + ghost + ticks * 0.6 + hub * 0.7 + flash * ring * 0.3, 0.0, 1.0);
}
"""

const LINE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 gold : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 red : source_color = vec4(0.95, 0.25, 0.12, 1.0);
uniform float flash = 0.0;
uniform float warn = 0.0;
%s
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float rag = (noise(vec2(UV.x * 2.0, UV.y * 6.0)) - 0.5) * 0.3;
	float body = 1.0 - smoothstep(0.3, 1.0, x + rag);
	float run = 0.75 + 0.25 * sin(UV.x * 3.0 - TIME * 4.0);
	float beat = 0.5 + 0.5 * sin(TIME * 28.0);
	vec3 c = mix(gold.rgb, red.rgb, warn);
	ALBEDO = lin(mix(c, vec3(1.0), flash * 0.5));
	ALPHA = clamp(body * (0.5 * run * (1.0 - warn) + warn * (0.45 + 0.5 * beat) + flash * 0.4), 0.0, 1.0);
}
"""

var gate: Node3D
var gong: Node3D
var _face := Vector3.ZERO
var _normal := Vector3.FORWARD
var _gate_a := Vector3.ZERO
var _gate_b := Vector3.RIGHT
var _top := 3.3
var _clock_mat: ShaderMaterial
var _line_mat: ShaderMaterial
var _clocks: Array[MeshInstance3D] = []
var _line: MeshInstance3D
var _trim: StandardMaterial3D
var _gong_mat: StandardMaterial3D
var _trim_rest := 0.0
var _gong_rest := 0.0
var _left := 0.0
var _flash := 0.0
var _struck := 0.0
var _dust_owed := 0.0


func attach(gate_root: Node3D, gong_root: Node3D, width := 2.6) -> void:
	gate = gate_root
	gong = gong_root
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var g := me * gate.global_transform
	var k := me * gong.global_transform
	# The gong's face: its disc hangs 1.25 m up, facing the root's -Z.
	_normal = (-k.basis.z).normalized()
	_face = k * Vector3(0, 1.25, -0.06)
	var across := g.basis.x.normalized() * width * 0.5
	_gate_a = g.origin - across
	_gate_b = g.origin + across
	_top = GolfFuProps.GATE_LIFT + 0.4
	_trim = gate.get_meta("glow_mat", null) as StandardMaterial3D
	_trim_rest = _trim.emission_energy_multiplier if _trim != null else 0.0
	_gong_mat = gong.get_meta("gong_mat", null) as StandardMaterial3D
	_gong_rest = _gong_mat.emission_energy_multiplier if _gong_mat != null else 0.0
	for c in _clocks:
		c.queue_free()
	_clocks.clear()
	if _line != null:
		_line.queue_free()
	_clock_mat = overlay_material(CLOCK)
	_clock_mat.render_priority = 1
	# One clock on the camera's (+Z) side of the gate, one at the gong's foot.
	var mid := (_gate_a + _gate_b) * 0.5
	_clocks.append(disc(Vector3(mid.x, mid.y + 0.05, mid.z + 1.9), CLOCK_R, _clock_mat))
	_clocks.append(disc(Vector3(k.origin.x, k.origin.y + 0.05, k.origin.z + 1.5), CLOCK_R * 0.85, _clock_mat))
	_line_mat = overlay_material(LINE)
	var edges := straight(_gate_a, _gate_b, 1.8, 4)
	_line = band(edges[0], edges[1], _line_mat, 0.05)
	var box := band_box.expand(_face).expand(_clocks[1].position).expand(_clocks[0].position)
	place_box(box, 5.0)
	_show(false)


func _show(on: bool) -> void:
	for c in _clocks:
		c.visible = on
	if _line != null:
		_line.visible = on


## The gong struck: shimmer rings off its face, a bright glow, the bronze lit.
func strike() -> void:
	if _clock_mat == null:
		_need_place()
		return
	var face := facing(_normal)
	ring(_face + _normal * 0.1, Color(SHIMMER, 0.95), 0.2, 1.6, 0.4, 0.25, face)
	ring(_face + _normal * 0.14, Color(GOLD, 0.9), 0.3, 2.4, 0.55, 0.4, face, 0.08)
	ring(_face + _normal * 0.18, Color(SHIMMER, 0.6), 0.4, 3.2, 0.7, 0.6, face, 0.16)
	glow(_face + _normal * 0.2, Color(GOLD, 0.85), 1.4, 3.0, 0.3)
	glow(_face + Vector3.UP * 1.0, Color(SHIMMER, 0.9), 1.0, 2.0, 0.16)
	spray("dot", 8, _face + _normal * 0.2, _normal + Vector3.UP * 0.6, 0.9, 2.5, 5.0, 0.5, 0.14, [GOLD, SHIMMER], 4.0, 1.5)
	_struck = 1.0


## Seconds the gate stays open now (0: shut), of `total`.
func open(time_left: float, total := 4.0) -> void:
	if _clock_mat == null:
		_need_place()
		return
	var now := maxf(time_left, 0.0)
	if now < _left:
		# A whole second (3, 2 or 1 left) passed: a ding.
		if ceilf(now) < ceilf(_left) and ceilf(_left) <= total and now > 0.0:
			_ding()
		if now <= 0.0:
			_slam()
	if (now > 0.0) != (_left > 0.0):
		_show(now > 0.0)
	_left = now
	if now > 0.0:
		_clock_mat.set_shader_parameter("fill", clampf(now / maxf(total, 0.01), 0.0, 1.0))
		_clock_mat.set_shader_parameter("seconds", total)


func _ding() -> void:
	_flash = 1.0
	for c in _clocks:
		ring(c.position + Vector3.UP * 0.02, Color(SHIMMER, 0.9), CLOCK_R * 0.9, CLOCK_R * 1.6, 0.35, 0.35)
	glow(_face + _normal * 0.2, Color(GOLD, 0.55), 1.4, 2.2, 0.2)


func _slam() -> void:
	var mid := (_gate_a + _gate_b) * 0.5
	ring(mid + Vector3.UP * 0.05, Color(DUST, 0.9), 0.6, 3.4, 0.5, 0.5)
	ring(mid + Vector3.UP * 0.06, Color(CREAM, 0.7), 0.4, 2.2, 0.35, 0.4, Basis(), 0.04)
	var n := _count(20)
	var side := (_gate_b - _gate_a).normalized().cross(Vector3.UP)
	for i in n:
		var p := _gate_a.lerp(_gate_b, (i + 0.5) / n) + Vector3.UP * 0.15
		var out := side * (1.0 if i % 2 == 0 else -1.0)
		bit("puff", p, out * _rng.randf_range(2.0, 4.0) + Vector3.UP * _rng.randf_range(0.3, 1.0), 0.7,
			_rng.randf_range(0.6, 0.85), Color(DUST, 0.8), -0.4, 3.0, 0.0, 1.9)
	if _trim != null:
		_trim.emission_energy_multiplier = _trim_rest
	spray("chip", 2, mid + Vector3.UP * 0.3, Vector3.UP, 1.2, 2.0, 3.5, 0.6, 0.14, [Color("3b3532")], 9.0)
	if gate != null and is_instance_valid(gate):
		var port := gate.get_node_or_null("portcullis") as Node3D
		if port != null:
			port.position.x = 0.0


func _reset() -> void:
	_left = 0.0
	_flash = 0.0
	_struck = 0.0
	_show(false)
	if _trim != null:
		_trim.emission_energy_multiplier = _trim_rest
	if _gong_mat != null:
		_gong_mat.emission_energy_multiplier = _gong_rest


func _tick(delta: float) -> void:
	if _clock_mat == null:
		return
	if _struck > 0.0:
		_struck = maxf(0.0, _struck - delta * 1.5)
		if _gong_mat != null:
			_gong_mat.emission_energy_multiplier = _gong_rest + 3.0 * _struck
	if _left <= 0.0 and _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta * 4.0)
	_clock_mat.set_shader_parameter("flash", _flash)
	_line_mat.set_shader_parameter("flash", _flash)
	var warn := clampf(1.0 - _left / WARN, 0.0, 1.0) if _left > 0.0 else 0.0
	_line_mat.set_shader_parameter("warn", warn)
	if _trim != null:
		_trim.emission_energy_multiplier = _trim_rest + (1.5 if _left > 0.0 else 0.0) \
			+ warn * 4.0 * (0.5 + 0.5 * sin(_clock * 28.0))
	if warn <= 0.0:
		return
	# The fall is coming: the portcullis judders and dust pours off the gate's top.
	if gate != null and is_instance_valid(gate):
		var port := gate.get_node_or_null("portcullis") as Node3D
		if port != null:
			port.position.x = sin(_clock * 70.0) * 0.06 * warn
	_dust_owed += delta * 30.0 * GameSettings.particle_density()
	while _dust_owed >= 1.0:
		_dust_owed -= 1.0
		var p := _gate_a.lerp(_gate_b, _rng.randf()) + Vector3.UP * _top
		bit("puff", p, Vector3(_rng.randf_range(-0.3, 0.3), -1.5, _rng.randf_range(0.2, 0.6)), 0.8, 0.55,
			Color(DUST, 0.8), 4.0, 1.0, 0.0, 1.6)
