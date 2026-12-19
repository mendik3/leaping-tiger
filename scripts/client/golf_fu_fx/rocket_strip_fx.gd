class_name RocketStripFx
extends GolfFuFx
## The Rocket strip's effects (client only, look only). The strip itself, the
## rockets laid across a lane, is a prop; this adds only overlays: a warm glow
## along it and fuses fizzing while it is armed (a little relight flourish as
## it re-arms), and when it boosts a ball or shoves a fighter, a string of
## launch pops with sparks, paper bits and smoke, and a speed trail chasing
## whatever was boosted.
##
##   var fx := RocketStripFx.new(); view.add_child(fx)
##   fx.attach(strip, 1.8, 4.5)       # GolfFuProps.rocket_strip(width, length)'s root, in the
##                                    # tree: it boosts along its -Z; the effect then shows
##                                    # its "armed" or "spent" and its "flare" on a launch
##   fx.setup(from, to, 1.8)          # or without the prop: from -> to is the boost (the
##                                    # strip's length), width across the lane
##   fx.set_armed(level)              # every frame from the sim: 1 armed .. 0 spent
##   fx.launch(at, dir)               # one-shot: something boosted at `at` along dir
##   fx.speed_trail(ball_node, 0.6)   # a trail follows the node (GolfFuFx)
##
## Budget: armed 1 draw (the glow) and about 6 fuse sparks a second; a relight
## 8 sparks, 1 ring; a launch at most 38 bits (4 pops of 5 sparks and 3 paper
## bits, plus 6 smoke), 5 rings, 4 glows; each speed trail 1 draw plus 12
## sparks a second (4 trails at once).

const PAPER: Array[Color] = [Color("d8281e"), Color("f2c94c"), Color("e8452e")]
const SPARK: Array[Color] = [Color("fff0b0"), Color("ffd24a"), Color("ff9a3a")]
const SMOKE := Color(0.82, 0.78, 0.76, 0.7)
const ARMED_GLOW := Color("ffb040")

## A warm glow along the strip that breathes and runs towards its end, under
## the prop: `armed` 0..1 and `pulse` (a launch) light it.
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.69, 0.25, 1.0);
uniform float armed = 1.0;
uniform float pulse = 0.0;
uniform float span = 6.0;
%s
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float body = 1.0 - smoothstep(0.55, 1.0, x + (noise(vec2(UV.x * 2.0, UV.y * 6.0)) - 0.5) * 0.25);
	float run = 0.5 + 0.5 * sin(UV.x * 2.2 - TIME * 5.0);
	float breathe = 0.75 + 0.25 * sin(TIME * 3.0);
	float a = armed * (0.22 + 0.18 * run) * breathe + pulse * 0.7;
	ALBEDO = lin(mix(tint.rgb, vec3(1.0, 0.95, 0.75), pulse * 0.6 + run * 0.2));
	ALPHA = clamp(body * a, 0.0, 1.0);
}
"""

var from := Vector3.ZERO
var to := Vector3.FORWARD
var width := 1.3
var _mat: ShaderMaterial
var _glow: MeshInstance3D
var _pulse := 0.0
var _armed := 1.0
var _fizz_owed := 0.0
var _prop: Node3D
var _flare := 0.0
var _arrow: StandardMaterial3D
var _arrow_rest := 1.0


func attach(strip: Node3D, strip_width := 1.8, length := 4.5) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * strip.global_transform
	setup(t * Vector3(0, 0, length * 0.5), t * Vector3(0, 0, -length * 0.5), strip_width)
	_prop = strip
	_arrow = strip.get_meta("arrow_mat", null) as StandardMaterial3D
	_arrow_rest = _arrow.emission_energy_multiplier if _arrow != null else 1.0
	_show_prop()


func _show_prop() -> void:
	if _prop == null or not is_instance_valid(_prop):
		return
	var armed := _prop.get_node_or_null("armed") as Node3D
	var spent := _prop.get_node_or_null("spent") as Node3D
	var flare := _prop.get_node_or_null("flare") as Node3D
	if armed != null:
		armed.visible = _armed >= 1.0
	if spent != null:
		spent.visible = _armed < 1.0
	if flare != null:
		flare.visible = _flare > 0.0
	if _arrow != null:
		_arrow.emission_energy_multiplier = _arrow_rest * (1.0 if _armed >= 1.0 else 0.15)


## The strip's ends (it boosts from -> to) and width, in this node's parent space.
func setup(start: Vector3, end: Vector3, strip_width := 1.3) -> void:
	from = start
	to = end
	width = strip_width
	place((start + end) * 0.5, start.distance_to(end) * 0.5 + 8.0)
	if _glow != null:
		_glow.queue_free()
	_mat = overlay_material(GLOW_SHADER)
	_mat.set_shader_parameter("tint", ARMED_GLOW)
	# The glow lies under the whole strip and spills a little past it.
	var edges := straight(from, to, width * 1.5)
	_glow = band(edges[0], edges[1], _mat, 0.04)


## How armed the strip is now, from the sim: 1 armed (it boosts), 0 spent.
## Coming back to 1 relights the fuses with a flourish.
func set_armed(level: float) -> void:
	var l := clampf(level, 0.0, 1.0)
	var was := _armed
	if l >= 1.0 and _armed < 1.0:
		_relight()
	_armed = l
	if (was >= 1.0) != (l >= 1.0):
		_show_prop()


## Something is boosted at `at` along dir: launch pops running ahead along it,
## sparks, red paper bits and smoke, and the glow flares.
func launch(at: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0, dir.z)
	var d := flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	_pulse = 1.0
	_flare = 0.25
	_show_prop()
	ring(at + Vector3.UP * 0.05, Color(SPARK[1], 0.95), 0.3, 1.6, 0.35, 0.35)
	spray("puff", 6, at + Vector3.UP * 0.2, -d + Vector3.UP * 0.5, 1.0, 0.8, 2.0, 0.8, 0.5, [SMOKE], -0.6, 2.5, 0.0, 2.2)
	for i in 4:
		var p := at + d * (0.5 + i * 0.7) + Vector3.UP * 0.25
		later(i * 0.06, func() -> void:
			glow(p, Color(SPARK[0], 1.0), 0.8, 2.0, 0.22)
			ring(p + Vector3.DOWN * 0.2, Color(SPARK[1], 0.9), 0.15, 0.8, 0.22, 0.3)
			spray("dot", 5, p, Vector3.UP, 1.5, 4.0, 8.0, 0.35, 0.12, SPARK, 6.0, 2.0, 0.1)
			spray("chip", 3, p, Vector3.UP, 1.2, 2.0, 4.0, 1.0, 0.14, PAPER, 4.0, 3.0))


func _relight() -> void:
	var mid := (from + to) * 0.5 + Vector3.UP * 0.15
	ring(mid, Color(SPARK[1], 0.8), 0.4, from.distance_to(to) * 0.6, 0.3, 0.5)
	var n := _count(8)
	for i in n:
		var p := from.lerp(to, (i + 0.5) / n) + Vector3.UP * 0.2
		bit("dot", p, _cone(Vector3.UP, 0.6) * _rng.randf_range(2.0, 3.5), 0.35, 0.13, SPARK[i % 3], 6.0, 1.0, 0.06)


func _reset() -> void:
	_pulse = 0.0
	_flare = 0.0
	_show_prop()


func _tick(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta * 2.0)
	if _flare > 0.0:
		_flare -= delta
		if _flare <= 0.0:
			_show_prop()
	if _mat == null:
		return
	_mat.set_shader_parameter("pulse", _pulse)
	_mat.set_shader_parameter("armed", _armed)
	_glow.visible = _armed > 0.0 or _pulse > 0.0
	# Fuses fizz along the strip while armed.
	_fizz_owed += delta * 6.0 * GameSettings.particle_density() * (1.0 if _armed >= 1.0 else 0.0)
	while _fizz_owed >= 1.0:
		_fizz_owed -= 1.0
		var side := (to - from).normalized().cross(Vector3.UP) * _rng.randf_range(-0.45, 0.45) * width
		bit("dot", from.lerp(to, _rng.randf()) + side + Vector3.UP * 0.25,
			_cone(Vector3.UP, 0.8) * _rng.randf_range(1.0, 2.2), 0.3, 0.12, SPARK[_rng.randi() % 3], 6.0, 1.0, 0.06)
