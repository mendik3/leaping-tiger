class_name LacquerFx
extends GolfFuFx
## Lacquer's shine (client only, look only): over the glossy red floor the
## view draws, soft highlights slide across in broad diagonal sheens with
## crisp glints along them, so it reads as slick from the match camera; a
## ball or fighter skidding on it leaves a brief white streak and a glint.
##
##   var fx := LacquerFx.new(); view.add_child(fx)
##   fx.build(left, right)           # the zone's two edge lines (as band()), once
##   fx.skid(at, vel)                # one-shot: a skid at `at` (the floor), moving at vel
##
## Budget: the shine 1 draw (all in its shader); a skid 4 bits, 1 glow.

const SHINE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.95, 0.9, 1.0);
%s
void fragment() {
	float w = UV2.x;
	vec2 p = vec2(UV.x, UV.y * w);
	float edge = smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.92, UV.y);
	// Broad sheens sliding along on the diagonal.
	float d = p.x * 0.7 + p.y * 0.7;
	float sheen = pow(0.5 + 0.5 * sin(d * 0.55 - TIME * 1.4), 10.0);
	float sheen2 = pow(0.5 + 0.5 * sin(d * 1.3 + 1.7 - TIME * 0.9), 16.0) * 0.6;
	// Thin crisp glints riding the sheen.
	float g = noise(vec2(d * 3.0, (p.y - p.x) * 0.6) + vec2(-TIME * 0.4, 0.0));
	float glint = smoothstep(0.78, 0.86, g) * (sheen + sheen2);
	float brush = 0.8 + 0.2 * noise(vec2(p.x * 0.8, p.y * 7.0));
	ALBEDO = lin(tint.rgb);
	ALPHA = clamp(((sheen + sheen2) * 0.32 * brush + glint * 0.6) * edge, 0.0, 1.0);
}
"""

var _shine: MeshInstance3D


func build(left: PackedVector3Array, right: PackedVector3Array) -> void:
	if _shine != null:
		_shine.queue_free()
	_shine = band(left, right, overlay_material(SHINE), 0.035)
	var mid := (left[0] + right[right.size() - 1]) * 0.5
	place(mid, left[0].distance_to(left[left.size() - 1]) * 0.5 + 6.0)


func skid(at: Vector3, vel: Vector3) -> void:
	var d := Vector3(vel.x, 0, vel.z)
	var dn := d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	glow(at + Vector3.UP * 0.15, Color(CREAM, 0.85), 0.6, 1.2, 0.18)
	for i in _count(4):
		bit("dot", at + Vector3.UP * 0.08 + dn.cross(Vector3.UP) * _rng.randf_range(-0.3, 0.3),
			dn * _rng.randf_range(2.0, 4.0) + Vector3.UP * 0.3, 0.3, 0.12, Color.WHITE, 2.0, 3.0, 0.15)
