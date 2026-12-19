class_name WindDragonFx
extends GolfFuFx
## The Wind dragon's breath (client only, look only), over exactly the zone
## the wind acts on (the sim's s range and across range, given as its two
## edge lines). Inhaling (its Telegraph) the whole zone washes pale jade with
## streaks drifting back towards the dragon, and big leaves and petals are
## sucked out of it into the mouth; then the gust: streaks racing across the
## zone in the push direction with petals tumbling along, opening with a
## whoosh ring at the mouth. With the prop attached it also puffs the cheeks,
## opens the jaw and shows the prop's "inhale" and "breath" wisps.
##
##   var fx := WindDragonFx.new(); view.add_child(fx)
##   fx.setup(left, right, push, mouth)   # the zone's edge lines (as band(); for the
##                                        # Plank, along its 13 m span), the push
##                                        # direction, the dragon's mouth
##   fx.attach(dragon)                    # optional: GolfFuProps.wind_dragon()'s root, in
##                                        # the tree (also sets the mouth from it)
##   fx.breath(inhale, gust)              # every frame from the hole's clock: inhale
##                                        # 0..1 through the Telegraph, gust 0..1 while
##                                        # it blows (easing to 0 as it ends)
##
## The zone overlay is hidden while both are 0.
## Budget: the zone 1 draw, the mouth 1 glow; inhaling about 16 leaves a
## second; the gust about 30 streaks and 14 petals a second; the whoosh 1
## ring, 1 glow.

const JADE := Color("bfe8d4")
const LEAF: Array[Color] = [Color("7fb05a"), Color("a6c86a"), Color("5f8f48")]
const PETAL: Array[Color] = [Color("ffd0dc"), Color("ffb2c4"), Color("fff0f4")]
const STREAK := Color(0.96, 1.0, 0.98, 0.85)

const ZONE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.82, 0.95, 0.9, 1.0);
uniform float inhale = 0.0;
uniform float gust = 0.0;
uniform float downwind = 1.0;  // 1: the push runs from the left edge to the right
%s
void fragment() {
	float w = UV2.x;
	float y = (downwind > 0.0 ? UV.y : 1.0 - UV.y) * w;  // m downwind of the upwind edge
	float x = UV.x;
	float e = min(UV.y, 1.0 - UV.y) * w;
	float rag = (noise(vec2(x * 0.7, UV.y * 5.0)) - 0.5) * 0.6;
	float body = smoothstep(0.0, 0.9, e + rag);
	// Inhale: soft streaks drifting back upwind, towards the dragon.
	float back = smoothstep(0.5, 0.78, noise(vec2(x * 0.5, (y + TIME * 5.0) * 0.4)));
	// Gust: thin fast streaks racing downwind, and broad swirls.
	float lines = smoothstep(0.55, 0.75, noise(vec2(x * 2.2, (y - TIME * 16.0) * 0.22)));
	float swirl = smoothstep(0.5, 0.8, noise(vec2(x * 0.5 + TIME, (y - TIME * 9.0) * 0.5)));
	float a = inhale * (0.16 + 0.3 * back) + gust * (0.1 + 0.5 * lines + 0.2 * swirl);
	ALBEDO = lin(tint.rgb);
	ALPHA = clamp(body * a, 0.0, 1.0);
}
"""

var mouth := Vector3.ZERO
var dir := Vector3.RIGHT
var _left := PackedVector3Array()
var _right := PackedVector3Array()
var _mat: ShaderMaterial
var _zone: MeshInstance3D
var _glow: MeshInstance3D
var _dragon: Node3D
var _inhale := 0.0
var _gust := 0.0
var _leaf_owed := 0.0
var _streak_owed := 0.0
var _petal_owed := 0.0


func setup(left: PackedVector3Array, right: PackedVector3Array, push: Vector3, mouth_at: Vector3) -> void:
	_left = left
	_right = right
	mouth = mouth_at
	var flat := Vector3(push.x, 0, push.z)
	dir = flat.normalized() if flat.length_squared() > 0.001 else Vector3.RIGHT
	if _zone != null:
		_zone.queue_free()
		_glow.queue_free()
	_mat = overlay_material(ZONE)
	_mat.set_shader_parameter("downwind", 1.0 if (right[0] - left[0]).dot(dir) >= 0.0 else -1.0)
	_zone = band(left, right, _mat, 0.08)
	_zone.visible = false
	_glow = _soft(self, true, Color(JADE, 0.0))
	_glow.position = mouth
	_glow.scale = Vector3.ONE * 3.2
	place_box(band_box.expand(mouth), 6.0)


## The prop: its "breath" marker becomes the mouth; breath() drives its
## cheeks, jaw and wisps.
func attach(dragon: Node3D) -> void:
	_dragon = dragon
	var b := dragon.get_node_or_null("head/breath") as Node3D
	if b != null and b.is_inside_tree() and is_inside_tree():
		mouth = global_transform.affine_inverse() * b.global_position
		if _glow != null:
			_glow.position = mouth


func breath(inhale: float, gust: float) -> void:
	if _mat == null:
		_need_setup()
		return
	var g := clampf(gust, 0.0, 1.0)
	if g > 0.0 and _gust <= 0.0:
		_whoosh()
	_inhale = clampf(inhale, 0.0, 1.0)
	_gust = g
	_zone.visible = _inhale > 0.0 or _gust > 0.0
	_mat.set_shader_parameter("inhale", _inhale)
	_mat.set_shader_parameter("gust", _gust)
	_glow.set_instance_shader_parameter("tint", Color(JADE, 0.15 + 0.6 * _inhale * _inhale + 0.3 * _gust))
	if _dragon != null and is_instance_valid(_dragon):
		var cheeks := _dragon.get_node_or_null("head/cheeks") as Node3D
		if cheeks != null:
			cheeks.scale = Vector3.ONE * lerpf(1.0, GolfFuProps.WIND_PUFF, _inhale)
		var jaw := _dragon.get_node_or_null("head/jaw") as Node3D
		if jaw != null:
			jaw.rotation.x = GolfFuProps.WIND_JAW_OPEN * _gust
		var wisps := _dragon.get_node_or_null("head/inhale") as Node3D
		if wisps != null:
			wisps.visible = _inhale > 0.0
		var out := _dragon.get_node_or_null("head/breath") as Node3D
		if out != null:
			out.visible = _gust > 0.0


func _need_setup() -> void:
	if not _warned:
		_warned = true
		push_error("WindDragonFx: call setup() before breath()")


func _whoosh() -> void:
	ring(mouth + dir * 0.6, Color(JADE, 0.9), 0.4, 2.8, 0.35, 0.4, facing(dir))
	glow(mouth + dir, Color(CREAM, 0.75), 1.4, 3.4, 0.2)


## A random spot in the zone, `up` m over it; u across it (0 upwind .. 1 downwind).
func _in_zone(u: float, up: float) -> Vector3:
	var n := mini(_left.size(), _right.size())
	var k := _rng.randf() * (n - 1)
	var i := mini(int(k), n - 2)
	var f := k - i
	var l := _left[i].lerp(_left[i + 1], f)
	var r := _right[i].lerp(_right[i + 1], f)
	var upwind := l if (r - l).dot(dir) >= 0.0 else r
	var downwind := r if upwind == l else l
	return upwind.lerp(downwind, u) + Vector3.UP * up


func _reset() -> void:
	_inhale = 0.0
	_gust = 0.0
	if _zone != null:
		_zone.visible = false


func _tick(delta: float) -> void:
	if _mat == null or (_inhale <= 0.0 and _gust <= 0.0):
		return
	var density := GameSettings.particle_density()
	_leaf_owed += delta * 16.0 * _inhale * density
	while _leaf_owed >= 1.0:
		_leaf_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.1, 1.0), _rng.randf_range(0.3, 1.8))
		var life := _rng.randf_range(0.6, 0.9)
		bit("chip", from, (mouth - from) / life, life, 0.3, LEAF[_rng.randi() % 3] if _rng.randf() < 0.7 else
			PETAL[_rng.randi() % 3], 0.0, 0.0, 0.0, 0.4)
	if _gust <= 0.0:
		return
	_streak_owed += delta * 30.0 * _gust * density
	while _streak_owed >= 1.0:
		_streak_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.0, 0.4), _rng.randf_range(0.3, 1.8))
		bit("dot", from, dir * _rng.randf_range(12.0, 18.0) + Vector3.UP * _rng.randf_range(-0.3, 0.3), 0.5, 0.14,
			STREAK, 0.0, 0.0, 0.35)
	_petal_owed += delta * 14.0 * _gust * density
	while _petal_owed >= 1.0:
		_petal_owed -= 1.0
		var from := _in_zone(_rng.randf_range(0.0, 0.3), _rng.randf_range(0.4, 2.0))
		bit("chip", from, dir * _rng.randf_range(6.0, 10.0) + Vector3.UP * _rng.randf_range(0.0, 1.5), 1.2, 0.2,
			PETAL[_rng.randi() % 3], 1.5, 0.6)
