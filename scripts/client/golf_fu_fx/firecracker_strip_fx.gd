class_name FirecrackerStripFx
extends GolfFuFx
## The firecracker boost strip (client only, look only): a red paper strip whose
## gold chevrons run along it with a fizz of sparks over them, and when a ball
## or fighter is boosted, a string of pops along the strip with sparks, red
## paper bits and smoke, and a speed trail chasing whatever was boosted.
##
##   var fx := FirecrackerStripFx.new(); view.add_child(fx)
##   fx.build(from, to, 1.2)              # the strip, boosting from -> to, width
##   fx.boost(at, dir)                    # something boosted at `at` along dir
##   fx.speed_trail(ball_node, 0.9)       # a trail follows the node for 0.9 s
##   fx.set_armed(level)                  # every frame from the hole's clock: 1 armed, 0 spent
##
## While spent the chevrons dim and stop running and the fizz stops; they
## light again as the level comes back to 1. A trail ends when its node is
## freed or jumps more than TRAIL_JUMP m in a frame (a ball put back).
## Budget: the strip 1 draw call and up to 6 idle sparks a second; a boost at
## most 38 bits (4 pops of 5 sparks and 3 paper bits, plus 6 smoke), 5 rings,
## 4 glows; each speed trail 1 draw call plus 20 sparks a second (4 trails at once).

const RED := Color("c8281e")
const RED_DARK := Color("8e1712")
const PAPER: Array[Color] = [Color("d8281e"), Color("f2c94c"), Color("e8452e")]
const SPARK: Array[Color] = [Color("fff0b0"), Color("ffd24a"), Color("ff9a3a")]
const SMOKE := Color(0.82, 0.78, 0.76, 0.7)
const TRAIL_TIME := 0.3  ## s of motion the trail spans
const TRAILS := 4
const TRAIL_JUMP := 3.0

const STRIP := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec4 red : source_color;
uniform vec4 dark : source_color;
uniform vec4 gold : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform float strip_len = 6.0;
uniform float pulse = 0.0;
uniform float armed = 1.0;
%s
void fragment() {
	float s = UV.x;
	float x = UV.y - 0.5;
	// Paper fibres, a darker gold-trimmed border.
	float fibre = noise(vec2(s * 3.0, UV.y * 40.0)) * 0.1;
	vec3 c = red.rgb * (0.92 + fibre);
	float edge = abs(x) * 2.0;
	c = mix(c, dark.rgb, smoothstep(0.78, 0.84, edge));
	c = mix(c, gold.rgb, smoothstep(0.88, 0.92, edge) * (1.0 - smoothstep(0.97, 1.0, edge)));
	// Chevrons running along it, faster with a pulse.
	float rag = (noise(vec2(s * 6.0, x * 14.0)) - 0.5) * 0.12;
	float run = s * 1.4 + abs(x) * 1.1 - TIME * (1.2 + pulse * 4.0) * armed + rag;
	float chev = smoothstep(0.42, 0.47, fract(run)) * (1.0 - smoothstep(0.64, 0.7, fract(run)));
	chev *= 1.0 - smoothstep(0.68, 0.76, edge + rag);
	vec3 g = mix(dark.rgb * 1.4, gold.rgb * (1.0 + pulse * 0.8), armed);
	c = mix(c, g, chev * (0.8 + 0.2 * noise(vec2(s * 9.0, x * 9.0))));
	c *= mix(0.78, 1.0, armed);
	c += gold.rgb * pulse * 0.25;
	ALBEDO = c;
}
"""

static var _shader: Shader

var from := Vector3.ZERO
var to := Vector3.FORWARD
var width := 1.2
var _mat: ShaderMaterial
var _pulse := 0.0
var _armed := 1.0
var _idle_owed := 0.0
var _trails: Array[Dictionary] = []  ## target, age, life, mesh, points (Vector4: x, y, z, age), owed, color


func build(start: Vector3, end: Vector3, strip_width := 1.2) -> void:
	from = start
	to = end
	width = strip_width
	place((start + end) * 0.5, start.distance_to(end) * 0.5 + 8.0)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = STRIP % LIN
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("red", RED)
	_mat.set_shader_parameter("dark", RED_DARK)
	var span := from.distance_to(to)
	_mat.set_shader_parameter("strip_len", span)
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP).normalized() * width * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := Vector3.UP * 0.02
	var quad := [[from - side, Vector2(0, 0)], [from + side, Vector2(0, 1)], [to + side, Vector2(span, 1)],
		[to - side, Vector2(span, 0)]]
	for k: int in [0, 1, 2, 0, 2, 3]:
		var v: Array = quad[k]
		st.set_uv(v[1])
		st.set_normal(Vector3.UP)
		st.add_vertex((v[0] as Vector3) + lift)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## How armed the strip is now: 1 armed (it boosts), 0 spent (re-arming).
func set_armed(level: float) -> void:
	_armed = clampf(level, 0.0, 1.0)


## Something is boosted at `at` along dir: a string of pops running ahead along
## it, sparks, red paper bits and smoke, and the strip's chevrons flare.
func boost(at: Vector3, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length_squared() > 0.001 \
		else Vector3.FORWARD
	_pulse = 1.0
	ring(at + Vector3.UP * 0.05, Color(SPARK[1], 0.95), 0.3, 1.6, 0.35, 0.35)
	spray("puff", 6, at + Vector3.UP * 0.2, -d + Vector3.UP * 0.5, 1.0, 0.8, 2.0, 0.8, 0.5, [SMOKE], -0.6, 2.5, 0.0, 2.2)
	for i in 4:
		var p := at + d * (0.5 + i * 0.7) + Vector3.UP * 0.25
		later(i * 0.06, func() -> void:
			glow(p, Color(SPARK[0], 1.0), 0.8, 2.0, 0.22)
			ring(p + Vector3.DOWN * 0.2, Color(SPARK[1], 0.9), 0.15, 0.8, 0.22, 0.3)
			spray("dot", 5, p, Vector3.UP, 1.5, 4.0, 8.0, 0.35, 0.09, SPARK, 6.0, 2.0, 0.1)
			spray("chip", 3, p, Vector3.UP, 1.2, 2.0, 4.0, 1.0, 0.14, PAPER, 4.0, 3.0))


## A speed trail chases `target` (any Node3D, read at its global position) for
## `life` s: a fading brush streak behind it shedding sparks.
func speed_trail(target: Node3D, life := 0.9, color := Color("ffd24a")) -> void:
	if _trails.size() >= TRAILS:
		var old: Dictionary = _trails.pop_front()
		(old["node"] as Node).queue_free()
	var node := ribbon(self, Color.WHITE, 0.8)
	_trails.append({"target": target, "age": 0.0, "life": life, "mesh": node.mesh, "node": node,
		"points": [] as Array[Vector4], "owed": 0.0, "color": color})


func _reset() -> void:
	_pulse = 0.0
	for tr in _trails:
		(tr["node"] as Node).queue_free()
	_trails.clear()


func _tick(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta * 2.0)
	if _mat != null:
		_mat.set_shader_parameter("pulse", _pulse)
		_mat.set_shader_parameter("armed", _armed)
		# Idle fizz over the chevrons while armed.
		_idle_owed += delta * 4.0 * GameSettings.particle_density() * (1.0 if _armed >= 1.0 else 0.0)
		while _idle_owed >= 1.0:
			_idle_owed -= 1.0
			var u := _rng.randf()
			var side := (to - from).normalized().cross(Vector3.UP) * _rng.randf_range(-0.3, 0.3) * width
			bit("dot", from.lerp(to, u) + side + Vector3.UP * 0.05, _cone(Vector3.UP, 0.8) * _rng.randf_range(1.0, 2.2),
				0.3, 0.12, SPARK[_rng.randi() % 3], 6.0, 1.0, 0.06)
	for i in range(_trails.size() - 1, -1, -1):
		var tr := _trails[i]
		tr["age"] = float(tr["age"]) + delta
		var pts: Array[Vector4] = tr["points"]
		var live := float(tr["age"]) < float(tr["life"]) and is_instance_valid(tr["target"])
		var target: Node3D = tr["target"] as Node3D if live else null
		if live and not target.is_inside_tree():
			live = false
		for j in pts.size():
			var q := pts[j]
			q.w += delta
			pts[j] = q
		var p := Vector3.ZERO
		if live:
			p = target.global_position
			if is_inside_tree():
				p = global_transform.affine_inverse() * p
			if not pts.is_empty():
				var last := Vector3(pts[pts.size() - 1].x, pts[pts.size() - 1].y, pts[pts.size() - 1].z)
				if last.distance_to(p) > TRAIL_JUMP:
					live = false  # put back somewhere else: end here, no streak across
		if not live:
			tr["life"] = 0.0
		if live:
			pts.append(Vector4(p.x, p.y, p.z, 0.0))
			tr["owed"] = float(tr["owed"]) + delta * 12.0 * GameSettings.particle_density()
			while float(tr["owed"]) >= 1.0:
				tr["owed"] = float(tr["owed"]) - 1.0
				bit("dot", p + _cone(Vector3.ZERO, PI) * 0.2, _cone(Vector3.UP, 1.2) * 1.2, 0.35, 0.12,
					SPARK[_rng.randi() % 3], 3.0, 2.0)
		while not pts.is_empty() and pts[0].w > TRAIL_TIME:
			pts.remove_at(0)
		_draw_trail(tr["mesh"] as ImmediateMesh, pts, tr["color"] as Color)
		if not live and pts.is_empty():
			(tr["node"] as Node).queue_free()
			_trails.remove_at(i)


func _draw_trail(im: ImmediateMesh, pts: Array[Vector4], color: Color) -> void:
	im.clear_surfaces()
	if pts.size() < 2:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	var drew := false
	for j in pts.size() - 1:
		var a := Vector3(pts[j].x, pts[j].y, pts[j].z)
		var b := Vector3(pts[j + 1].x, pts[j + 1].y, pts[j + 1].z)
		if a.distance_squared_to(b) < 1e-6:
			continue
		if not drew:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			drew = true
		var view := (cam.global_position - b).normalized() if cam != null else Vector3.UP
		var along := (b - a).normalized()
		var ua := pts[j].w / TRAIL_TIME
		var ub := pts[j + 1].w / TRAIL_TIME
		var sa := along.cross(view).normalized() * 0.6 * (1.0 - ua * 0.7)
		var sb := along.cross(view).normalized() * 0.6 * (1.0 - ub * 0.7)
		quad(im, a - sa, a + sa, b - sb, b + sb, ua, ub,
			Color(color.lerp(Color.WHITE, 0.4 * (1.0 - ua)), 1.0 - ua * ua),
			Color(color.lerp(Color.WHITE, 0.4 * (1.0 - ub)), 1.0 - ub * ub))
	if drew:
		im.surface_end()
