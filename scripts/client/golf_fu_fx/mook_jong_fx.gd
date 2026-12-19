class_name MookJongFx
extends GolfFuFx
## The Wooden dummy (mook jong) (client only, look only): dry-brush motion
## smears behind its arms as they sweep, wood chips and sparks when an arm
## strikes a ball or a fighter, and a gold "reversal" flash with swirl arrows
## when a Parry turns its spin round.
##
##   var fx := MookJongFx.new(); view.add_child(fx)
##   fx.setup(prop.get_node("arms"), 2.4)   # GolfFuProps.mook_jong(sweep)'s "arms" and its sweep
##   fx.hit(at, dir)                         # an arm strikes at `at`, knocking along dir
##   fx.reversal(at, new_sign)               # a Parry turned it (+1 / -1, as rotation.y's sign)
##
## Nothing is called per frame: the effect reads the arms node's turn and each
## "arm_<k>"'s lift itself, so the smears follow the arms, grow with the tip
## speed and fade out while the arms are up (or set_lift(0..1) overrides). A
## grouped dummy that never reverses only calls hit(). Each arm's smear is a
## mesh built once in setup(); its sweep, strength and gold are instance
## shader parameters, so a spinning dummy allocates nothing per frame.
## Budget: 3 smear draws; a hit at most 18 bits (chips 10, sparks 4, dust 4),
## 1 ring, 1 glow; a reversal at most 10 sparkles, 2 rings, 1 glow.

const SMEAR_SEGS := 14
const SMEAR_MAX := 1.4  ## rad of arc a smear can trail
const SMEAR_TIME := 0.38  ## s of motion a smear spans
const FULL_TIP_SPEED := 3.5  ## m/s of arm tip at which the smear is fully drawn
const WOOD: Array[Color] = [Color("8a5a32"), Color("b98a55"), Color("e2c48e")]
const SPARK: Array[Color] = [Color("fff3c4"), Color("ffd27a"), Color("ffffff")]
const SMEAR := Color("fff0d0")
const REVERSAL_TIME := 0.55

## The smear: a band along UV.x (0 at the arm, 1 SMEAR_MAX behind it), cut off
## past `sweep` and fading towards it; COLOR.a is the band's own weight (soft
## sweep or the inked tip line), COLOR.rgb 1 for cream, 0 for ink.
const SMEAR_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform float sweep = 0.0;
instance uniform float strength = 0.0;
instance uniform float gold = 0.0;
%s
void fragment() {
	float t = UV.x / max(sweep, 0.001);
	if (t > 1.0) discard;
	float bristle = noise(vec2(UV.y * 24.0, UV.x * 9.0)) * 0.65 + noise(vec2(UV.y * 57.0, UV.x * 20.0)) * 0.35;
	float edge = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	float keep = smoothstep(t * 0.85 - 0.1, t * 0.85 + 0.06, bristle * 0.9 + 0.12);
	vec3 cream = mix(vec3(1.0, 0.87, 0.65), vec3(1.0, 0.68, 0.12), gold);
	vec3 ink = mix(vec3(0.03, 0.02, 0.02), vec3(1.0, 0.6, 0.08), gold);
	ALBEDO = mix(ink, cream, COLOR.r) * (0.86 + 0.24 * bristle);
	ALPHA = clamp(COLOR.a * strength * edge * keep * (1.0 - t * 0.6), 0.0, 1.0);
}
"""

static var _smear_shader: Shader

var arms: Node3D  ## the prop's spinning arms
var reach := 2.4
var _arm_nodes: Array[Node3D] = []
var _smears: Array[MeshInstance3D] = []
var _last_turn := 0.0
var _speed := 0.0  ## rad/s, smoothed
var _lift_override := -1.0
var _rev_t := -1.0  ## s into a reversal, or -1
var _rev_sign := 1.0
var _arrows: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _wrap_flash := 0.0


## arms_node: GolfFuProps.mook_jong()'s "arms" (its "arm_<k>" children are
## read for their heights, turns and lift); sweep: the knob tips' reach (m).
func setup(arms_node: Node3D, sweep := 2.4) -> void:
	arms = arms_node
	reach = sweep
	_last_turn = arms.rotation.y
	_arm_nodes.clear()
	for child in arms.get_children():
		if child is Node3D and String(child.name).begins_with("arm_"):
			_arm_nodes.append(child as Node3D)
	var root := arms.get_parent()
	if root != null and root.has_meta("glow_mat"):
		_glow_mat = root.get_meta("glow_mat") as StandardMaterial3D
	if _smear_shader == null:
		_smear_shader = Shader.new()
		_smear_shader.code = SMEAR_SHADER % LIN
	var mat := ShaderMaterial.new()
	mat.shader = _smear_shader
	var mesh := _smear_mesh()
	for i in _arm_nodes.size():
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_smears.append(node)
	_arrows = ribbon(self, Color.WHITE, 0.3)
	if arms.is_inside_tree():
		place(arms.global_position, reach * 2.0)


## Forces how far the arms are up (0 down .. 1 up); -1 goes back to reading
## the arms' own hinges.
func set_lift(level: float) -> void:
	_lift_override = level


## An arm strikes something at `at`, knocking it along dir: wood chips fly,
## sparks streak, a small burst ring stands across the blow, the wraps flash.
func hit(at: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	var d := flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	var fling := (d + Vector3.UP * 0.6).normalized()
	spray("chip", 10, at, fling, 1.1, 3.0, 6.5, 0.7, 0.2, WOOD, 13.0, 0.8)
	spray("dot", 4, at, d, 1.3, 6.0, 10.0, 0.25, 0.13, SPARK, 6.0, 2.0, 0.08)
	spray("puff", 4, at, -d + Vector3.UP * 0.3, 1.4, 0.6, 1.8, 0.45, 0.45, [Color(WOOD[2], 0.7)], -0.6, 3.0, 0.0, 1.8)
	ring(at, Color(CREAM, 0.95), 0.25, 1.1, 0.26, 0.3, facing(d))
	glow(at, Color(SPARK[1], 0.85), 0.5, 1.6, 0.16)
	_wrap_flash = 1.0


## A Parry turned the dummy round: a gold flash and ensō round the post, gold
## sparkles, two swirl arrows sweeping the new way (new_sign: the new spin's
## sign, as rotation.y's); the smears flash gold for a moment.
func reversal(at: Vector3, new_sign := 1.0) -> void:
	_rev_t = 0.0
	_rev_sign = signf(new_sign) if new_sign != 0.0 else 1.0
	var mid := Vector3(arms.global_position.x, at.y, arms.global_position.z) if arms != null else at
	ring(mid, Color(GOLD, 1.0), 0.5, reach * 1.15, 0.5, 0.25)
	ring(mid + Vector3.UP * 0.2, Color(CREAM, 0.9), 0.3, reach * 0.8, 0.38, 0.45, Basis(), 0.06)
	glow(at, Color(GOLD, 0.9), 0.8, 2.6, 0.3)
	spray("dot", 10, at, Vector3.UP, 1.6, 2.0, 5.0, 0.6, 0.14, [GOLD, CREAM, Color.WHITE], 4.0, 1.6)
	_wrap_flash = 1.0


func _reset() -> void:
	_rev_t = -1.0
	_wrap_flash = 0.0


## One arc band reused by every arm: in the arm's frame (arm along -Z, up +Y),
## from the arm (UV.x 0) back round SMEAR_MAX (UV.x 1), a broad soft sweep
## from 0.3 of the reach out, and a narrow inked line at the tip.
func _smear_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band: Array in [[0.3, 1.02, Color(1, 1, 1, 0.6), 0.0], [0.86, 1.06, Color(0, 0, 0, 0.5), 0.01]]:
		var r0 := reach * float(band[0])
		var r1 := reach * float(band[1])
		var col: Color = band[2]
		var y := float(band[3])
		for i in SMEAR_SEGS:
			var u0 := float(i) / SMEAR_SEGS
			var u1 := float(i + 1) / SMEAR_SEGS
			var d0 := Vector3.FORWARD.rotated(Vector3.UP, -u0 * SMEAR_MAX)
			var d1 := Vector3.FORWARD.rotated(Vector3.UP, -u1 * SMEAR_MAX)
			var v: Array[Vector3] = [d0 * r0, d0 * r1, d1 * r1, d1 * r0]
			var uv: Array[Vector2] = [Vector2(u0, 0), Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.set_uv(uv[k])
				st.add_vertex(v[k] + Vector3.UP * y)
	return st.commit()


func _tick(delta: float) -> void:
	if _rev_t >= 0.0:
		_rev_t += delta
		if _rev_t > REVERSAL_TIME:
			_rev_t = -1.0
	_wrap_flash = maxf(0.0, _wrap_flash - delta * 4.0)
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = 2.5 * _wrap_flash
	if arms == null or not is_instance_valid(arms) or delta <= 0.0:
		return
	var turn := arms.rotation.y
	var raw := angle_difference(_last_turn, turn) / delta
	_last_turn = turn
	_speed = lerpf(_speed, raw, 1.0 - exp(-12.0 * delta))
	var tip := absf(_speed) * reach
	var strength := clampf(tip / FULL_TIP_SPEED, 0.0, 1.0)
	var sweep := clampf(absf(_speed) * SMEAR_TIME / SMEAR_MAX, 0.0, 1.0)
	var gold := 0.0 if _rev_t < 0.0 else 1.0 - _rev_t / REVERSAL_TIME
	var to_parent := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var mirror := Basis.from_scale(Vector3(-1, 1, 1)) if _speed < 0.0 else Basis()
	for i in _arm_nodes.size():
		var arm := _arm_nodes[i]
		var lift := _lift_override
		if lift < 0.0:
			lift = clampf(arm.rotation.x / GolfFuProps.MOOK_ARM_UP, 0.0, 1.0)
		var frame := arms.global_transform * Transform3D(Basis(Vector3.UP, arm.rotation.y), arm.position)
		_smears[i].transform = to_parent * Transform3D(frame.basis * mirror, frame.origin)
		_smears[i].set_instance_shader_parameter("sweep", sweep)
		_smears[i].set_instance_shader_parameter("strength", strength * (1.0 - lift))
		_smears[i].set_instance_shader_parameter("gold", gold)
	_draw_arrows()


## While a reversal plays: two gold swirl arrows round the post, sweeping the
## new way.
func _draw_arrows() -> void:
	var im := _arrows.mesh as ImmediateMesh
	im.clear_surfaces()
	if _rev_t < 0.0:
		return
	var u := _rev_t / REVERSAL_TIME
	var centre := to_local(arms.global_position) if is_inside_tree() else arms.position
	var y := centre.y + (_arm_nodes[_arm_nodes.size() / 2].position.y if not _arm_nodes.is_empty() else 0.6) + 0.15
	var r0 := reach * 1.02
	var r1 := r0 + 0.26
	var col := Color(GOLD, 1.0 - u * u)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var head := arms.rotation.y + PI * k + _rev_sign * (0.5 + u * 2.6)
		var span := -_rev_sign * 1.5
		for i in 10:
			var a0 := head + span * i / 10.0
			var a1 := head + span * (i + 1) / 10.0
			var d0 := Vector3.FORWARD.rotated(Vector3.UP, a0)
			var d1 := Vector3.FORWARD.rotated(Vector3.UP, a1)
			var base := Vector3(centre.x, y, centre.z)
			quad(im, base + d0 * r0, base + d0 * r1, base + d1 * r0, base + d1 * r1, i / 10.0, (i + 1) / 10.0,
				Color(col, col.a * (1.0 - i * 0.07)), Color(col, col.a * (1.0 - (i + 1) * 0.07)))
		# The arrow head, pointing along the new spin.
		var d := Vector3.FORWARD.rotated(Vector3.UP, head)
		var along := Vector3.UP.cross(d) * _rev_sign
		var tip := Vector3(centre.x, y, centre.z) + d * (r0 + r1) * 0.5
		for v: Vector3 in [tip + d * 0.34, tip - d * 0.34, tip + along * 0.5]:
			im.surface_set_color(col)
			im.surface_set_uv(Vector2(0.1, 0.5))
			im.surface_add_vertex(v)
	im.surface_end()
