class_name MovingCupFx
extends GolfFuFx
## The Moving cup's track glow (client only, look only): its groove glows a
## soft gold along its whole track, brightest round where the cup is now with
## a lit patch riding under it, and a faint shimmer running towards where it is
## heading; the turn-arounds at each end flare as the cup reaches them.
##
##   var fx := MovingCupFx.new(); view.add_child(fx)
##   fx.attach(cup, 3.0)          # GolfFuProps.moving_cup(track)'s root, in the tree: the
##                                # groove runs along its X, and cup() slides its "cup"
##   fx.setup(a, b, 0.9)          # or: the track's two ends (floor height) and groove width
##   fx.cup(u)                    # every frame from the hole's clock: 0 at a .. 1 at b
##
## Budget: the groove 1 draw, the patch 1 glow; a turn-around 1 ring, 4 bits.

const GROOVE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform float cup = 0.0;  // m along
uniform float heading = 1.0;
%s
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float rag = (noise(vec2(UV.x * 3.0, UV.y * 9.0)) - 0.5) * 0.25;
	float body = 1.0 - smoothstep(0.55, 0.95, x + rag);
	float d = UV.x - cup;
	float near = exp(-d * d * 0.35);
	float run = pow(0.5 + 0.5 * sin(UV.x * 2.5 - heading * TIME * 4.0), 6.0) * step(0.0, d * heading);
	float a = body * (0.22 + 0.6 * near + 0.25 * run * (1.0 - near));
	ALBEDO = lin(mix(tint.rgb, vec3(1.0, 0.96, 0.82), near * 0.5));
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

var a := Vector3.ZERO
var b := Vector3.RIGHT
var _mat: ShaderMaterial
var _groove: MeshInstance3D
var _patch: MeshInstance3D
var _u := -1.0
var _heading := 0.0
var _cup_node: Node3D
var _track := 3.0


func setup(end_a: Vector3, end_b: Vector3, width := 0.9) -> void:
	a = end_a
	b = end_b
	if _groove != null:
		_groove.queue_free()
		_patch.queue_free()
	_mat = overlay_material(GROOVE)
	# A little past each end, so the turn-arounds glow too.
	var d := (b - a).normalized() * 0.6
	var edges := straight(a - d, b + d, width, 8)
	_groove = band(edges[0], edges[1], _mat, 0.03)
	_patch = _soft(self, false, Color(GOLD, 0.45))
	_patch.scale = Vector3.ONE * 2.6
	place((a + b) * 0.5, a.distance_to(b) * 0.5 + 5.0)


func attach(cup_root: Node3D, track := 3.0) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * cup_root.global_transform
	_track = track
	setup(t * Vector3(-track, 0, 0), t * Vector3(track, 0, 0), 1.0)
	_cup_node = cup_root.get_node_or_null("cup") as Node3D


func cup(u: float) -> void:
	if _mat == null:
		_need_place()
		return
	var now := clampf(u, 0.0, 1.0)
	if _cup_node != null and is_instance_valid(_cup_node):
		_cup_node.position.x = lerpf(-_track, _track, now)
	if _u >= 0.0:
		var h := signf(now - _u)
		if h != 0.0:
			if _heading != 0.0 and h != _heading:
				_turn(a.lerp(b, _u))
			_heading = h
	_u = now
	var at := a.lerp(b, now)
	_mat.set_shader_parameter("cup", 0.6 + a.distance_to(b) * now)
	_mat.set_shader_parameter("heading", _heading if _heading != 0.0 else 1.0)
	_patch.position = at + Vector3.UP * 0.04


func _turn(at: Vector3) -> void:
	ring(at + Vector3.UP * 0.05, Color(GOLD, 0.85), 0.4, 1.6, 0.4, 0.4)
	spray("dot", 4, at + Vector3.UP * 0.2, Vector3.UP, 1.0, 1.2, 2.4, 0.5, 0.12, [GOLD, CREAM], 5.0)


func _reset() -> void:
	_u = -1.0
	_heading = 0.0
