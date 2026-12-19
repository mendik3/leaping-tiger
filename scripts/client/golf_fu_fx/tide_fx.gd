class_name TideFx
extends GolfFuFx
## The tide in the Tide shallows (client only, look only): the water's level
## (visual only: the sim switches the zone's surface), creeping in from the
## banks with a foam line at its edge as the flood comes and rising to cover
## the zone, flowing downstream in streaks; floating lanterns glowing on it
## with their reflections and rings of ripples round them.
##
##   var fx := TideFx.new(); view.add_child(fx)
##   fx.build(left, right, 0.35)     # the zone's edge lines on the floor (as band(); along them
##                                   # is downstream), and how deep the full flood stands
##   fx.tide(level)                  # every frame from the hole's clock: 0 drained .. 1 flooded;
##                                   # 0..1 the water creeps in from the banks and rises
##   fx.lantern(i, at)               # every frame per floating lantern (the sim's soft
##                                   # Bumpers, i from 0, at most LANTERNS): its centre;
##                                   # a lantern not refreshed for 0.2 s is dropped
##   fx.bump(at)                     # one-shot: a ball knocked a lantern
##
## Budget: the water 1 draw (ripples, foam and lantern reflections in its
## shader); each lantern 1 glow; a bump 4 bits, 1 ring.

const LANTERNS := 5
const TIMEOUT := 0.2
const LANTERN := Color("ffb44d")
const FOAM := Color("f4f8f2")

const WATER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 deep : source_color = vec4(0.18, 0.42, 0.48, 1.0);
uniform vec4 shallow : source_color = vec4(0.42, 0.68, 0.66, 1.0);
uniform vec4 foam : source_color = vec4(0.96, 0.97, 0.95, 1.0);
uniform vec4 lamp : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float level = 1.0;
uniform float flow = 2.0;
uniform vec3 lanterns[5];
uniform int lantern_count = 0;
varying vec3 world;
%s
void vertex() {
	world = VERTEX;  // the band's own space: the parent's, as the lantern points are
}
void fragment() {
	float w = UV2.x;
	float e = min(UV.y, 1.0 - UV.y) * w;  // m from the nearer bank
	float rag = (noise(vec2(UV.x * 1.5 - TIME * 0.3, UV.y * 5.0)) - 0.5) * 0.6;
	// The water reaches this far in from each bank.
	float reach = level * (w * 0.5 + 1.5);
	float cover = 1.0 - smoothstep(reach - 0.15, reach + 0.05, e + rag);
	float edge = smoothstep(reach - 0.6, reach - 0.15, e + rag) * cover;
	float bank = 1.0 - smoothstep(0.0, 0.45, e + rag * 0.5);
	float streak = smoothstep(0.62, 0.8, noise(vec2((UV.x - TIME * flow) * 0.6, UV.y * w * 2.2)));
	vec3 c = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 2.5, e) * level);
	c = mix(c, foam.rgb, streak * 0.25);
	float lit = 0.0;
	float rip = 0.0;
	for (int i = 0; i < lantern_count; i++) {
		vec2 d = world.xz - lanterns[i].xz;
		float r = length(d);
		lit += exp(-r * r * 1.6) * 0.9 + exp(-d.x * d.x * 4.0 - (d.y - 0.9) * (d.y - 0.9) * 0.9) * 0.35;
		rip += smoothstep(0.1, 0.0, abs(fract(r * 0.9 - TIME * 0.6) - 0.5) - 0.42) * exp(-r * 0.9) * step(0.5, r);
	}
	c = mix(c, lamp.rgb, clamp(lit, 0.0, 0.85));
	c = mix(c, foam.rgb, clamp(max(edge, bank) * 0.85 + rip * 0.4, 0.0, 1.0));
	ALBEDO = lin(c);
	ALPHA = clamp(cover * (0.72 + 0.2 * max(edge, bank)), 0.0, 1.0);
}
"""

var depth := 0.35
var _mat: ShaderMaterial
var _water: MeshInstance3D
var _glows: Array[MeshInstance3D] = []
var _points := PackedVector3Array()
var _since := PackedFloat32Array()
var _count_live := 0
var _level := 0.0


func build(left: PackedVector3Array, right: PackedVector3Array, flood_depth := 0.35) -> void:
	depth = flood_depth
	if _water != null:
		_water.queue_free()
	_mat = overlay_material(WATER)
	_water = band(left, right, _mat, 0.0)
	_points.resize(LANTERNS)
	_since.resize(LANTERNS)
	_since.fill(10.0)
	for g in _glows:
		g.queue_free()
	_glows.clear()
	for i in LANTERNS:
		var g := _soft(self, true, Color(LANTERN, 0.5))
		g.scale = Vector3.ONE * 1.6
		g.visible = false
		_glows.append(g)
	place_box(band_box)
	tide(0.0)


func tide(level: float) -> void:
	if _mat == null:
		_need_place()
		return
	_level = clampf(level, 0.0, 1.0)
	_mat.set_shader_parameter("level", _level)
	# Rises from just under the floor to its full depth as it covers.
	_water.position.y = lerpf(-0.04, depth, smoothstep(0.0, 1.0, _level)) + 0.02
	_water.visible = _level > 0.0


func lantern(i: int, at: Vector3) -> void:
	if i < 0 or i >= _since.size():
		return
	_points[i] = at
	_since[i] = 0.0
	_glows[i].position = at + Vector3.UP * 0.5


func bump(at: Vector3) -> void:
	ring(at, Color(FOAM, 0.85), 0.4, 1.4, 0.4, 0.4)
	spray("dot", 4, at + Vector3.UP * 0.2, Vector3.UP, 1.0, 1.5, 3.0, 0.5, 0.12, [FOAM, LANTERN], 7.0)


func _tick(delta: float) -> void:
	if _mat == null:
		return
	# Lanterns refreshed lately, packed at the front for the shader (the order
	# changes only when one drops out).
	var n := 0
	for i in LANTERNS:
		_since[i] += delta
		var on := _since[i] <= TIMEOUT and _level > 0.0
		_glows[i].visible = on
		if on:
			_glows[i].set_instance_shader_parameter("tint", Color(LANTERN, 0.45 + 0.1 * sin(_clock * 3.0 + i)))
			if n != i:
				_points[n] = _points[i]
			n += 1
	if _level > 0.0:
		_mat.set_shader_parameter("lanterns", _points)
	if n != _count_live:
		_count_live = n
		_mat.set_shader_parameter("lantern_count", n)
