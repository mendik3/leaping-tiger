class_name MookJongFx
extends GolfFuFx
## The Wooden dummy (mook jong) (client only, look only): its arms' red wraps
## glow orange while a gauntlet's arms come down (the warning) and flash on a
## strike, wood chips and sparks when an arm strikes a ball or a fighter, and
## a gold "reversal" flash with swirl arrows when a Parry turns its spin round.
##
##   var fx := MookJongFx.new(); view.add_child(fx)
##   fx.setup(prop.get_node("arms"), 2.4)   # GolfFuProps.mook_jong(sweep)'s "arms" and its sweep
##   fx.hit(at, dir)                         # an arm strikes at `at`, knocking along dir
##   fx.reversal(at, new_sign)               # a Parry turned it (+1 / -1, as rotation.y's sign)
##
## Nothing is called per frame: the effect reads each "arm_<k>"'s lift itself
## (set_lift(0..1) overrides it) and lights the prop's "glow_mat" wraps while
## the lift falls, fading over FLARE_TIME s after they are down.
## Budget: no draws of its own while the dummy just turns; a hit at most 18
## bits (chips 10, sparks 4, dust 4), 1 ring, 1 glow; a reversal at most 10
## sparkles, 2 rings, 1 glow, the arrows.

const FLARE_TIME := 0.8  ## s the wraps' warning glow takes to fade once the arms are down
const FLARE_GLOW := 1.9  ## the wraps' emission while the arms come down
const FLASH_GLOW := 2.5  ## the wraps' emission at a strike or reversal
const WOOD: Array[Color] = [Color("8a5a32"), Color("b98a55"), Color("e2c48e")]
const SPARK: Array[Color] = [Color("fff3c4"), Color("ffd27a"), Color("ffffff")]
const REVERSAL_TIME := 0.55
const WARN := Color("ff6a1a")  ## the wraps' warning orange
const FLASH := Color("ffbf4d")  ## their strike flash (GolfFuProps.mook_jong's own)

var arms: Node3D  ## the prop's spinning arms
var reach := 2.4
var _arm_nodes: Array[Node3D] = []
var _lift_override := -1.0
var _last_lift := 0.0
var _flare := 0.0
var _rev_t := -1.0  ## s into a reversal, or -1
var _rev_sign := 1.0
var _arrows: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _wrap_flash := 0.0


## arms_node: GolfFuProps.mook_jong()'s "arms" (its "arm_<k>" children are
## read for their heights and lift); sweep: the knob tips' reach (m).
func setup(arms_node: Node3D, sweep := 2.4) -> void:
	arms = arms_node
	reach = sweep
	_arm_nodes.clear()
	for child in arms.get_children():
		if child is Node3D and String(child.name).begins_with("arm_"):
			_arm_nodes.append(child as Node3D)
	_glow_mat = meta_mat(arms.get_parent(), "glow_mat")
	_last_lift = _lift()
	_arrows = ribbon(self, Color.WHITE, 0.3)
	if arms.is_inside_tree():
		place(arms.global_position, reach * 2.0)


## Forces how far the arms are up (0 down .. 1 up); -1 goes back to reading
## the arms' own hinges.
func set_lift(level: float) -> void:
	_lift_override = level


## How bright the wraps glow now (their emission energy).
func wrap_glow() -> float:
	return FLASH_GLOW * _wrap_flash if _flare <= 0.0 else maxf(FLASH_GLOW * _wrap_flash, FLARE_GLOW * _flare)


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
## sign, as rotation.y's).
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
	_flare = 0.0
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = 0.0


## How far the arms are up (0 down .. 1 up), their mean.
func _lift() -> float:
	if _lift_override >= 0.0:
		return _lift_override
	if _arm_nodes.is_empty():
		return 0.0
	var sum := 0.0
	for arm in _arm_nodes:
		sum += clampf(arm.rotation.x / GolfFuProps.MOOK_ARM_UP, 0.0, 1.0)
	return sum / _arm_nodes.size()


func _tick(delta: float) -> void:
	if _rev_t >= 0.0:
		_rev_t += delta
		if _rev_t > REVERSAL_TIME:
			_rev_t = -1.0
	_wrap_flash = maxf(0.0, _wrap_flash - delta * 4.0)
	if arms != null and is_instance_valid(arms):
		# The arms coming down is the warning: the wraps glow while they drop.
		var lift := _lift()
		if lift < _last_lift - 0.001:
			_flare = 1.0
		elif delta > 0.0:
			_flare = maxf(0.0, _flare - delta / FLARE_TIME)
		_last_lift = lift
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = wrap_glow()
		_glow_mat.emission = WARN if FLARE_GLOW * _flare > FLASH_GLOW * _wrap_flash else FLASH
	if arms != null and is_instance_valid(arms):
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
