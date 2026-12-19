class_name CarryZoneFx
extends GolfFuFx
## The Carry zone's marker (client only, look only): its floor painted with
## pawprint pairs walking up it and a dashed brush border, gently breathing so
## it reads at a glance; a carried ball wears a soft gold glow and drops a few
## sparkles; a ball set down or knocked loose gets a small ring.
##
##   var fx := CarryZoneFx.new(); view.add_child(fx)
##   fx.build(left, right)                # the zone's two edge lines (as band()), once
##   fx.carry(ball_id, at)                # every frame a ball is carried (its centre);
##                                        # not refreshed for 0.2 s, its glow goes
##   fx.set_down(at)                      # one-shot: set down or knocked loose (the floor)
##
## Budget: the marker 1 draw; each carried ball 1 glow and 3 sparkles a second
## (4 at most); a set-down 1 ring, 3 bits.

const PAINT := Color("f4e6c0")
const CARRIES := 4
const TIMEOUT := 0.2

const MARK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.96, 0.9, 0.75, 1.0);
%s
float pad(vec2 p, vec2 c, float r) { return 1.0 - smoothstep(r * 0.8, r, length(p - c)); }
float paw(vec2 p) {
	float a = pad(p, vec2(0.0, -0.06), 0.13);
	a = max(a, pad(p, vec2(-0.13, 0.1), 0.05));
	a = max(a, pad(p, vec2(-0.045, 0.16), 0.05));
	a = max(a, pad(p, vec2(0.045, 0.16), 0.05));
	a = max(a, pad(p, vec2(0.13, 0.1), 0.05));
	return a;
}
void fragment() {
	float w = UV2.x;
	vec2 p = vec2(UV.x, (UV.y - 0.5) * w);
	// Pawprints walking up the middle, left and right in turn.
	float step_len = 1.4;
	float k = floor(p.x / step_len);
	float side = mod(k, 2.0) * 2.0 - 1.0;
	vec2 q = vec2(fract(p.x / step_len) * step_len - 0.55, p.y - side * 0.4);
	float prints = paw(vec2(q.y, q.x) * 0.85);
	// Dashed border just inside the edges.
	float e = min(UV.y, 1.0 - UV.y) * w;
	float dash = step(0.45, fract(p.x * 0.6));
	float rag = noise(vec2(p.x * 4.0, UV.y * 30.0)) * 0.05;
	float border = smoothstep(0.08, 0.12, e + rag) * (1.0 - smoothstep(0.24, 0.28, e + rag)) * dash;
	float breathe = 0.75 + 0.25 * sin(TIME * 2.2 - p.x * 0.4);
	ALBEDO = lin(tint.rgb);
	ALPHA = clamp(max(prints * 0.8, border * 0.8) * breathe, 0.0, 1.0);
}
"""


class Carry:
	var glow: MeshInstance3D
	var since := 0.0
	var owed := 0.0


var _mark: MeshInstance3D
var _carries: Dictionary = {}  ## ball id -> Carry


func build(left: PackedVector3Array, right: PackedVector3Array) -> void:
	if _mark != null:
		_mark.queue_free()
	_mark = band(left, right, overlay_material(MARK), 0.03)
	place((left[0] + right[right.size() - 1]) * 0.5, left[0].distance_to(left[left.size() - 1]) * 0.5 + 6.0)


func carry(ball_id: int, at: Vector3) -> void:
	if not _carries.has(ball_id):
		if _carries.size() >= CARRIES:
			return
		var c := Carry.new()
		c.glow = _soft(self, true, Color(GOLD, 0.0))
		c.glow.scale = Vector3.ONE * 1.8
		_carries[ball_id] = c
	var now: Carry = _carries[ball_id]
	now.since = 0.0
	now.glow.position = at


func set_down(at: Vector3) -> void:
	ring(at + Vector3.UP * 0.04, Color(PAINT, 0.9), 0.3, 1.3, 0.3, 0.35)
	spray("dot", 3, at + Vector3.UP * 0.3, Vector3.UP, 0.9, 1.0, 2.0, 0.4, 0.12, [GOLD, CREAM], 5.0)


func _reset() -> void:
	for c: Carry in _carries.values():
		c.glow.queue_free()
	_carries.clear()


func _tick(delta: float) -> void:
	if _carries.is_empty():
		return
	var gone := -1
	for id: int in _carries:
		var c: Carry = _carries[id]
		c.since += delta
		if c.since > TIMEOUT:
			c.glow.queue_free()
			gone = id
			continue
		var pulse := 0.4 + 0.12 * sin(_clock * 5.0)
		c.glow.set_instance_shader_parameter("tint", Color(GOLD, pulse))
		c.owed += delta * 3.0 * GameSettings.particle_density()
		while c.owed >= 1.0:
			c.owed -= 1.0
			bit("dot", c.glow.position + _cone(Vector3.ZERO, PI) * 0.5, Vector3.UP * _rng.randf_range(0.6, 1.2), 0.6,
				0.12, GOLD, -0.5, 1.0)
	if gone >= 0:
		_carries.erase(gone)
