class_name WindDragonFx
extends GolfFuFx
## The Wind dragon's breath (client only, look only). Inhaling (its
## Telegraph), leaves and petals are sucked in from across its zone towards
## its mouth, which glows pale jade; then the gust: a cone of wind sweeping
## across the zone, painted streaks racing along it and petals tumbling with
## them, opening with a whoosh ring at the mouth.
##
##   var fx := WindDragonFx.new(); view.add_child(fx)
##   fx.setup(mouth, dir, 14.0, 8.0)   # the mouth (where the breath starts), the push
##                                     # direction, how far the gust reaches and how wide
##                                     # it is at its far end
##   fx.breath(inhale, gust)           # every frame from the hole's clock: inhale 0..1
##                                     # through the Telegraph, gust 0..1 while it blows
##                                     # (1 full, easing to 0 as it ends)
##
## Budget: the cone 1 draw, the mouth 1 glow; inhaling about 30 leaves a
## second; the gust about 28 streaks and 14 petals a second; the whoosh 1
## ring, 1 glow.

const JADE := Color("bfe8d4")
const LEAF: Array[Color] = [Color("7fb05a"), Color("a6c86a"), Color("5f8f48")]
const PETAL: Array[Color] = [Color("ffd0dc"), Color("ffb2c4"), Color("fff0f4")]
const STREAK := Color(0.96, 1.0, 0.98, 0.8)
const MOUTH_WIDTH := 2.0

const CONE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.85, 0.96, 0.92, 1.0);
uniform float gust = 0.0;
uniform float reach = 14.0;
%s
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float along = UV.x / reach;
	float rag = (noise(vec2(UV.x * 0.8, UV.y * 4.0)) - 0.5) * 0.3;
	float body = (1.0 - smoothstep(0.6, 1.0, x + rag)) * (1.0 - smoothstep(0.75, 1.0, along));
	float lines = smoothstep(0.55, 0.75, noise(vec2((UV.x - TIME * 16.0) * 0.25, UV.y * 18.0)));
	float swirl = smoothstep(0.5, 0.8, noise(vec2((UV.x - TIME * 9.0) * 0.5, UV.y * 6.0 + TIME)));
	ALBEDO = lin(tint.rgb);
	ALPHA = clamp(body * gust * (0.1 + lines * 0.45 + swirl * 0.2), 0.0, 1.0);
}
"""

var mouth := Vector3.ZERO
var dir := Vector3.RIGHT
var reach := 14.0
var width := 8.0
var _mat: ShaderMaterial
var _cone_node: MeshInstance3D
var _glow: MeshInstance3D
var _inhale := 0.0
var _gust := 0.0
var _leaf_owed := 0.0
var _streak_owed := 0.0
var _petal_owed := 0.0


func setup(mouth_at: Vector3, push: Vector3, gust_reach := 14.0, far_width := 8.0) -> void:
	mouth = mouth_at
	var flat := Vector3(push.x, 0, push.z)
	dir = flat.normalized() if flat.length_squared() > 0.001 else Vector3.RIGHT
	reach = gust_reach
	width = far_width
	if _cone_node != null:
		_cone_node.queue_free()
		_glow.queue_free()
	_mat = overlay_material(CONE)
	_mat.set_shader_parameter("reach", reach)
	var side := dir.cross(Vector3.UP)
	var l := PackedVector3Array()
	var r := PackedVector3Array()
	var floor_at := mouth
	for i in 9:
		var u := i / 8.0
		var w := lerpf(MOUTH_WIDTH, width, sqrt(u)) * 0.5
		var p := floor_at + dir * reach * u
		l.append(p - side * w)
		r.append(p + side * w)
	_cone_node = band(l, r, _mat, 0.6)
	_glow = _soft(self, true, Color(JADE, 0.0))
	_glow.position = mouth + Vector3.UP * 1.0
	_glow.scale = Vector3.ONE * 3.0
	place(mouth + dir * reach * 0.5, reach * 0.5 + width + 4.0)


func breath(inhale: float, gust: float) -> void:
	var g := clampf(gust, 0.0, 1.0)
	if g > 0.0 and _gust <= 0.0:
		_whoosh()
	_inhale = clampf(inhale, 0.0, 1.0)
	_gust = g
	_mat.set_shader_parameter("gust", _gust)
	_glow.set_instance_shader_parameter("tint", Color(JADE, 0.15 + 0.55 * _inhale * _inhale + 0.3 * _gust))


func _whoosh() -> void:
	ring(mouth + Vector3.UP * 1.0 + dir * 0.6, Color(JADE, 0.9), 0.4, 2.6, 0.35, 0.4, facing(dir))
	glow(mouth + Vector3.UP * 1.0 + dir, Color(CREAM, 0.7), 1.2, 3.0, 0.2)


## A random spot in the gust's zone (u along it, the floor), lifted `up` m.
func _in_zone(u: float, up: float) -> Vector3:
	var w := lerpf(MOUTH_WIDTH, width, sqrt(u)) * 0.5
	return mouth + dir * reach * u + dir.cross(Vector3.UP) * _rng.randf_range(-w, w) + Vector3.UP * up


func _reset() -> void:
	_inhale = 0.0
	_gust = 0.0
	if _mat != null:
		_mat.set_shader_parameter("gust", 0.0)


func _tick(delta: float) -> void:
	if _mat == null:
		return
	var density := GameSettings.particle_density()
	var target := mouth + Vector3.UP * 1.0
	_leaf_owed += delta * 30.0 * _inhale * density
	while _leaf_owed >= 1.0:
		_leaf_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.25, 0.9), _rng.randf_range(0.2, 1.6))
		var life := _rng.randf_range(0.6, 0.9)
		var to := target - from
		# Drawn in faster as they near: aimed a little short, pulled by drag-less flight.
		bit("chip", from, to / life, life, 0.2, LEAF[_rng.randi() % 3] if _rng.randf() < 0.7 else
			PETAL[_rng.randi() % 3], 0.0, 0.0, 0.0, 0.5)
	if _gust <= 0.0:
		return
	_streak_owed += delta * 28.0 * _gust * density
	while _streak_owed >= 1.0:
		_streak_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.0, 0.5), _rng.randf_range(0.3, 1.8))
		bit("dot", from, dir * _rng.randf_range(12.0, 18.0) + Vector3.UP * _rng.randf_range(-0.3, 0.3), 0.45, 0.12,
			STREAK, 0.0, 0.0, 0.35)
	_petal_owed += delta * 14.0 * _gust * density
	while _petal_owed >= 1.0:
		_petal_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.0, 0.4), _rng.randf_range(0.4, 2.0))
		bit("chip", from, dir * _rng.randf_range(6.0, 10.0) + Vector3.UP * _rng.randf_range(0.0, 1.5), 1.2, 0.16,
			PETAL[_rng.randi() % 3], 1.5, 0.6)
