class_name MookJongFx
extends GolfFuFx
## The Wooden dummy (mook jong) (client only, look only): a swept wind trail
## behind each arm's knob, wood chips and sparks when an arm strikes a ball or
## a fighter, and a gold "reversal" flash with swirl arrows when a Parry turns
## its spin round.
##
##   var fx := MookJongFx.new(); view.add_child(fx)
##   fx.setup(prop.get_node("arms"), 2.4)   # GolfFuProps.mook_jong(sweep)'s "arms" and its sweep
##   fx.hit(at, dir)                         # an arm strikes at `at`, knocking along dir
##   fx.reversal(at, new_sign)               # a Parry turned it (+1 / -1, as rotation.y's sign)
##
## Nothing is called per frame: the effect reads the arms node's turn and each
## "arm_<k>"'s lift itself (set_lift(0..1) overrides the lift). Each arm keeps
## a short history of its own frame (a sample every SWEEP_STEP m of knob
## travel, so frame rate changes neither length nor cost), and from it a
## tapered tube is built round the knob's path and a thin one round the
## middle of the arm: real volume, toon-shaded with an inked rim, curling out
## and up as it ages, breaking up like a dry brush at its tail. The trail is
## the danger: full while the arms are down and turning, gone while they are
## up, and it flares hot and long for FLARE_TIME s as they come down (a
## gauntlet's warning) or after a strike. The lowest arm kicks up dust wisps
## where it skims the ground.
## Budget: 1 trail draw (all three arms, fixed-size buffers, not rebuilt while
## faded out or off camera), wisps at most WISP_RATE a second; a hit at most
## 18 bits (chips 10, sparks 4, dust 4), 1 ring, 1 glow; a reversal at most 10
## sparkles, 2 rings, 1 glow.

const SWEEP_TIME := 0.7  ## s of motion a trail spans
const FLARE_TIME := 0.8  ## s a flare (arms coming down, a strike) takes to fade
const FLARE_LONGER := 0.55  ## a full flare stretches the trail by this share
const SWEEP_STEP := 0.24  ## m of knob travel between history samples
const SAMPLES := 15  ## history samples kept per arm (enough for a full flare)
const SWEEP_JUMP := 1.5  ## m of knob travel in one frame that ends a trail (a rollback snap)
const FULL_TIP_SPEED := 2.6  ## m/s of knob at which the trail is fully drawn
const KNOB_IN := 0.27  ## m from the sweep in to the knob's centre (GolfFuProps.mook_jong)
const BODY_SIDES := 6
const BODY_R := 0.25  ## m: the main tube's half-thickness at its head
const BODY_WIDE := 1.45  ## the main tube's lens is this much wider along the arm than tall
const INNER_SIDES := 3
const INNER_AT := 0.58  ## the thin tube's place along the arm, a share of the knob's reach
const INNER_R := 0.09
const CURL_OUT := 0.35  ## m an old sample drifts outward (air thrown off)
const CURL_UP := 0.22  ## m it rises
const WISP_RATE := 7.0  ## dust wisps a second off the lowest arm at full strength
const WOOD: Array[Color] = [Color("8a5a32"), Color("b98a55"), Color("e2c48e")]
const SPARK: Array[Color] = [Color("fff3c4"), Color("ffd27a"), Color("ffffff")]
const WIND := Color("fff4dc")
const HOT := Color("ff8a3d")
const DUST := Color("d9c7a0")
const REVERSAL_TIME := 0.55

## The trail tubes: COLOR its sRGB tint and alpha, UV.x 0 at the head .. 1 at
## the tail, UV.y round the tube, UV2.x how much inked rim it gets. Two flat
## tones from the fixed light the toon bits use, an inked rim where it turns
## away, and dry-brush gaps growing towards the tail.
const TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;
%s
void fragment() {
	float bristle = noise(vec2(UV.y * 9.0, UV.x * 5.0)) * 0.65 + noise(vec2(UV.y * 21.0, UV.x * 13.0)) * 0.35;
	float keep = smoothstep(UV.x * 0.95 - 0.14, UV.x * 0.95 + 0.04, bristle * 0.9 + 0.12);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(n, normalize(vec3(-0.3, 1.0, 0.45)));
	float tone = mix(0.74, 1.0, smoothstep(-0.2, 0.05, l)) + 0.08 * smoothstep(0.7, 0.85, l);
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float ink = smoothstep(0.55, 0.9, rim) * UV2.x * (1.0 - UV.x * 0.6);
	vec3 c = lin(COLOR.rgb) * tone * (0.9 + 0.18 * bristle);
	ALBEDO = mix(c, vec3(0.035, 0.025, 0.02), ink);
	ALPHA = clamp(COLOR.a * keep * mix(0.82, 1.0, ink), 0.0, 1.0);
}
"""

static var _trail_mat: ShaderMaterial
static var _rings: Array[Vector2] = []  ## a unit lens round the tube (x along the arm, y up), BODY_SIDES + 1
static var _rings_inner: Array[Vector2] = []

## One arm's trail history, newest last: each sample the arm's frame (fx
## space), its age (s) and how dangerous it was then (0..1).
class ArmTrail:
	var frames: Array[Transform3D] = []
	var ages: PackedFloat32Array = PackedFloat32Array()
	var danger: PackedFloat32Array = PackedFloat32Array()
	var head := Transform3D()
	var head_danger := 0.0
	var lift := 0.0


var arms: Node3D  ## the prop's spinning arms
var reach := 2.4
var _knob := 2.13
var _arm_nodes: Array[Node3D] = []
var _arm_trails: Array[ArmTrail] = []
var _trail_node: MeshInstance3D
var _mesh: ArrayMesh
var _pos := PackedVector3Array()
var _nrm := PackedVector3Array()
var _col := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _idx := PackedInt32Array()
var _last_turn := 0.0
var _speed := 0.0  ## rad/s, smoothed
var _spin_sign := 0.0
var _backwards := 0  ## frames running the arms turned against _spin_sign
var _lift_override := -1.0
var _last_lift := 0.0
var _flare := 0.0
var _wisp_owed := 0.0
var _drawn := false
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
	_knob = sweep - KNOB_IN
	_last_turn = arms.rotation.y
	_arm_nodes.clear()
	_arm_trails.clear()
	for child in arms.get_children():
		if child is Node3D and String(child.name).begins_with("arm_"):
			_arm_nodes.append(child as Node3D)
			_arm_trails.append(ArmTrail.new())
	var root := arms.get_parent()
	if root != null and root.has_meta("glow_mat"):
		_glow_mat = root.get_meta("glow_mat") as StandardMaterial3D
	if _trail_mat == null:
		_trail_mat = overlay_material(TRAIL_SHADER)
		for i in BODY_SIDES + 1:
			var a := TAU * i / BODY_SIDES
			_rings.append(Vector2(cos(a), sin(a)))
		for i in INNER_SIDES + 1:
			var a := TAU * i / INNER_SIDES + PI / 6.0
			_rings_inner.append(Vector2(cos(a), sin(a)))
	_build_buffers()
	_mesh = ArrayMesh.new()
	_trail_node = MeshInstance3D.new()
	_trail_node.mesh = _mesh
	_trail_node.material_override = _trail_mat
	_trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail_node)
	_arrows = ribbon(self, Color.WHITE, 0.3)
	if arms.is_inside_tree():
		place(arms.global_position, reach * 2.0)


## The fixed index buffer: per arm SAMPLES + 1 rings of the body tube, then
## of the thin one, each ring (sides + 1) vertices joined to the next.
func _build_buffers() -> void:
	var rings := SAMPLES + 1
	var per_arm := rings * (BODY_SIDES + 1) + rings * (INNER_SIDES + 1)
	var n := per_arm * _arm_nodes.size()
	_pos.resize(n)
	_nrm.resize(n)
	_col.resize(n)
	_uv.resize(n)
	_uv2.resize(n)
	_idx.clear()
	for k in _arm_nodes.size():
		var base := k * per_arm
		for tube in 2:
			var sides := BODY_SIDES if tube == 0 else INNER_SIDES
			var start := base + (0 if tube == 0 else rings * (BODY_SIDES + 1))
			for r in rings - 1:
				for s in sides:
					var a := start + r * (sides + 1) + s
					var b := a + sides + 1
					_idx.append_array([a, b, a + 1, a + 1, b, b + 1])


## Forces how far the arms are up (0 down .. 1 up); -1 goes back to reading
## the arms' own hinges.
func set_lift(level: float) -> void:
	_lift_override = level


## How strong arm k's trail is drawn at its head now (0..1): the arm's speed
## with its lift taken off.
func head_strength(k: int) -> float:
	return _arm_trails[k].head_danger if k >= 0 and k < _arm_trails.size() else 0.0


## An arm strikes something at `at`, knocking it along dir: wood chips fly,
## sparks streak, a small burst ring stands across the blow, the wraps flash
## and the trails flare.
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
	_flare = maxf(_flare, 0.7)


## A Parry turned the dummy round: a gold flash and ensō round the post, gold
## sparkles, two swirl arrows sweeping the new way (new_sign: the new spin's
## sign, as rotation.y's); the trails start afresh, gold for a moment.
func reversal(at: Vector3, new_sign := 1.0) -> void:
	_rev_t = 0.0
	_rev_sign = signf(new_sign) if new_sign != 0.0 else 1.0
	var mid := Vector3(arms.global_position.x, at.y, arms.global_position.z) if arms != null else at
	ring(mid, Color(GOLD, 1.0), 0.5, reach * 1.15, 0.5, 0.25)
	ring(mid + Vector3.UP * 0.2, Color(CREAM, 0.9), 0.3, reach * 0.8, 0.38, 0.45, Basis(), 0.06)
	glow(at, Color(GOLD, 0.9), 0.8, 2.6, 0.3)
	spray("dot", 10, at, Vector3.UP, 1.6, 2.0, 5.0, 0.6, 0.14, [GOLD, CREAM, Color.WHITE], 4.0, 1.6)
	_wrap_flash = 1.0
	for tr in _arm_trails:
		_forget(tr)


func _reset() -> void:
	_rev_t = -1.0
	_wrap_flash = 0.0
	_flare = 0.0
	for tr in _arm_trails:
		_forget(tr)
	if _drawn:
		_mesh.clear_surfaces()
		_drawn = false


static func _forget(tr: ArmTrail) -> void:
	tr.frames.clear()
	tr.ages.clear()
	tr.danger.clear()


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
	var step := angle_difference(_last_turn, turn)
	_last_turn = turn
	_speed = lerpf(_speed, step / delta, 1.0 - exp(-12.0 * delta))
	# A turn the other way for two frames running is a reversal (one frame
	# back is a small rollback correction): the old trail would lie ahead.
	var way := signf(step)
	_backwards = _backwards + 1 if way != 0.0 and _spin_sign != 0.0 and way != _spin_sign else 0
	var turned := _backwards >= 2 or (_spin_sign == 0.0 and way != 0.0)
	if turned:
		_spin_sign = way
		_backwards = 0
	var speedy := clampf(absf(_speed) * _knob / FULL_TIP_SPEED, 0.0, 1.0)
	var to_local := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var arms_xf := to_local * arms.global_transform
	var life := SWEEP_TIME * (1.0 + FLARE_LONGER * _flare)
	var lift_sum := 0.0
	for k in _arm_nodes.size():
		var arm := _arm_nodes[k]
		var tr := _arm_trails[k]
		tr.lift = _lift_override if _lift_override >= 0.0 else clampf(arm.rotation.x / GolfFuProps.MOOK_ARM_UP, 0.0, 1.0)
		lift_sum += tr.lift
		tr.head = arms_xf * arm.transform
		tr.head_danger = speedy * (1.0 - tr.lift)
		if turned:
			_forget(tr)
		for j in tr.ages.size():
			tr.ages[j] += delta
		while not tr.ages.is_empty() and tr.ages[0] > life:
			tr.frames.pop_front()
			tr.ages.remove_at(0)
			tr.danger.remove_at(0)
		var knob := tr.head * Vector3(0, 0, -_knob)
		var moved := SWEEP_STEP
		if not tr.frames.is_empty():
			moved = (tr.frames[tr.frames.size() - 1] * Vector3(0, 0, -_knob)).distance_to(knob)
			if moved > SWEEP_JUMP:
				_forget(tr)
				moved = SWEEP_STEP
		if moved >= SWEEP_STEP:
			if tr.frames.size() >= SAMPLES:
				tr.frames.pop_front()
				tr.ages.remove_at(0)
				tr.danger.remove_at(0)
			tr.frames.append(tr.head)
			tr.ages.append(0.0)
			tr.danger.append(tr.head_danger)
	# The arms coming down is the warning: the trails flare while they drop.
	var lift := lift_sum / maxf(1.0, _arm_nodes.size())
	if lift < _last_lift - 0.001:
		_flare = 1.0
	_last_lift = lift
	_flare = maxf(0.0, _flare - delta / FLARE_TIME)
	_wisps(delta, arms_xf.origin.y)
	_draw_trails(life)
	_draw_arrows()


## Dust wisps where the lowest arm skims the ground, flung along its sweep.
func _wisps(delta: float, ground: float) -> void:
	if _arm_trails.is_empty():
		return
	var tr := _arm_trails[0]
	for t in _arm_trails:
		if t.head.origin.y < tr.head.origin.y:
			tr = t
	_wisp_owed = minf(2.0, _wisp_owed + delta * WISP_RATE * tr.head_danger * (1.0 + _flare)
		* GameSettings.particle_density())
	while _wisp_owed >= 1.0:
		_wisp_owed -= 1.0
		var p := tr.head * Vector3(0, 0, -_knob * _rng.randf_range(0.7, 1.05))
		p.y = ground + 0.08
		var along := -tr.head.basis.x.normalized() * _spin_sign
		var out := -tr.head.basis.z.normalized()
		var vel := along * _rng.randf_range(0.8, 1.8) + out * 0.5 + Vector3.UP * _rng.randf_range(0.2, 0.6)
		bit("puff", p, vel, _rng.randf_range(0.45, 0.7), _rng.randf_range(0.13, 0.2), Color(DUST, 0.45), -0.4,
			2.5, 0.0, 2.4)


## Fills the trail buffers from the arms' histories and rebuilds the one
## mesh; skipped while every trail is faded out or the dummy is off camera.
func _draw_trails(life: float) -> void:
	var any := false
	for tr in _arm_trails:
		if tr.head_danger > 0.01:
			any = true
		for d in tr.danger:
			any = any or d > 0.01
	if any and is_inside_tree() and get_viewport() != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var centre := arms.global_position + Vector3.UP * 0.6
			for plane: Plane in cam.get_frustum():
				if plane.distance_to(centre) > reach + 1.0:
					any = false
					break
	if not any:
		if _drawn:
			_mesh.clear_surfaces()
			_drawn = false
		return
	var gold := 0.0 if _rev_t < 0.0 else 1.0 - _rev_t / REVERSAL_TIME
	var heat := _flare * _flare
	var rings := SAMPLES + 1
	var at := 0
	var box := AABB(_arm_trails[0].head.origin, Vector3.ZERO)
	for tr in _arm_trails:
		for tube in 2:
			var body := tube == 0
			var lens := _rings if body else _rings_inner
			var r_along := _knob if body else _knob * INNER_AT
			var thick := (BODY_R if body else INNER_R) * (1.0 + 0.35 * _flare)
			var wide := BODY_WIDE if body else 1.0
			var curl := 1.0 if body else 0.5
			var ink := 1.0 if body else 0.35
			var n := tr.frames.size()
			for r in rings:
				# Ring 0 is the arm now; ring r the r-th newest sample; past the
				# oldest, rings fold onto it, unseen.
				var src := mini(r, n)
				var f := tr.head if src == 0 else tr.frames[n - src]
				var u := 0.0 if src == 0 else clampf(tr.ages[n - src] / life, 0.0, 1.0)
				var danger := tr.head_danger if src == 0 else tr.danger[n - src]
				var fold := r > n
				# Thin and clear at the knob, so the knob keeps its colour.
				var grow := smoothstep(0.0, 0.12, u)
				var taper := 0.0 if fold else pow(1.0 - u, 0.7) * lerpf(0.3, 1.0, grow)
				var out := -f.basis.z.normalized()
				var up := f.basis.y.normalized()
				var centre := f * Vector3(0, 0, -r_along) + Vector3(out.x, 0.0, out.z) * CURL_OUT * curl * u \
					+ Vector3.UP * CURL_UP * curl * u * u
				var tint := WIND.lerp(HOT, heat * 0.8 * (1.0 - u * 0.5)).lerp(GOLD, gold)
				tint.a = 0.0 if fold else danger * (1.0 if src == 0 else 1.0 - tr.lift) * grow * pow(1.0 - u, 1.3) * (0.92 if body else 0.6)
				for s in lens.size():
					var c := lens[s]
					var y := c.y * (-1.0 if _spin_sign < 0.0 else 1.0)
					_pos[at] = centre + out * (c.x * thick * wide * taper) + up * (y * thick * taper)
					_nrm[at] = (out * c.x / wide + up * y).normalized()
					_col[at] = tint
					_uv[at] = Vector2(u, float(s) / (lens.size() - 1))
					_uv2[at] = Vector2(ink, 0.0)
					box = box.expand(_pos[at])
					at += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = _nrm
	arrays[Mesh.ARRAY_COLOR] = _col
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _idx
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_trail_node.custom_aabb = box.grow(0.3)
	_drawn = true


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
