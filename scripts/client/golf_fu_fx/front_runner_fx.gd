class_name FrontRunnerFx
extends GolfFuFx
## The Front-runner's red lantern (client only, look only): over the
## Front-runner's head a warm red glow round its lantern, bobbing with it;
## turning on, the lantern pops up out of a burst of red paper and gold sparks
## with a ring; turning off, it is blown out in a puff of grey smoke and a few
## dying embers. The lantern itself is a prop: pass its node and the effect
## carries, bobs and hides it.
##
##   var fx := FrontRunnerFx.new(); view.add_child(fx)
##   fx.runner(fighter_node, lantern, 1.9)   # every frame from the sim: the Front-runner's
##                                           # node (its feet; null: nobody), its lantern
##                                           # (GolfFuProps.front_runner_lantern(), or null)
##                                           # and how tall the fighter is (its head top)
##
## The lantern's foot floats LIFT m over the head top, as the prop asks; the
## effect owns the lantern's position, scale, sway and visibility. Its bits'
## culling box follows the runner.
##
## A change of runner plays the off flourish over the old one and the on
## flourish over the new. A freed fighter node simply ends it.
## Budget: 1 glow; turning on 14 bits, 1 ring, 1 glow; off 10 bits.

const RED := Color("e0352a")
const WARM := Color("ff6a3a")
const PAPER: Array[Color] = [Color("d8281e"), Color("f2c94c"), Color("e8452e")]
const SMOKE: Array[Color] = [Color(0.6, 0.58, 0.6, 0.75), Color(0.78, 0.76, 0.78, 0.7)]
const LIFT := 0.35  ## m from the head top to the lantern's foot
const MIDDLE := 0.5  ## m from the lantern's foot to its middle (the prop at size 1.4)
const POP := 0.3  ## s the lantern takes to pop up

var _target: Node3D
var _lantern: Node3D
var _lantern_scale := Vector3.ONE
var _glow: MeshInstance3D
var _since := 0.0
var _last := Vector3.ZERO
var _height := 1.9
var _box_at := Vector3(1e6, 0, 0)


func _init() -> void:
	_glow = _soft(self, true, Color(WARM, 0.0))
	_glow.scale = Vector3.ONE * 3.0
	_glow.visible = false


func runner(target: Node3D, lantern: Node3D = null, head_top := 1.9) -> void:
	_height = head_top
	var t: Node3D = target if target != null and is_instance_valid(target) and target.is_inside_tree() else null
	if t == _target:
		return
	if _glow.visible:
		_off(_last)
	_hide_lantern()
	_target = t
	_lantern = lantern
	if _lantern != null and is_instance_valid(_lantern):
		_lantern_scale = _lantern.scale
	_glow.visible = false
	if _target != null:
		_since = 0.0
		_last = _head()
		_on(_last)
		_glow.visible = true


func _head() -> Vector3:
	var p := _target.global_position + Vector3.UP * (_height + LIFT)
	return global_transform.affine_inverse() * p if is_inside_tree() else p


func _hide_lantern() -> void:
	if _lantern != null and is_instance_valid(_lantern):
		_lantern.visible = false
		_lantern.scale = _lantern_scale
		_lantern.rotation.z = 0.0


func _on(at: Vector3) -> void:
	move_bounds(at, 8.0)
	at += Vector3.UP * MIDDLE
	ring(at, Color(GOLD, 0.95), 0.2, 1.6, 0.35, 0.3, facing(Vector3.BACK))
	glow(at, Color(CREAM, 0.9), 0.6, 2.4, 0.2)
	spray("chip", 8, at, Vector3.UP, 1.3, 2.0, 4.0, 0.9, 0.16, PAPER, 5.0, 2.5)
	spray("dot", 6, at, Vector3.UP, 1.2, 2.5, 4.5, 0.5, 0.13, [GOLD, CREAM], 4.0, 1.5)


func _off(at: Vector3) -> void:
	move_bounds(at, 8.0)
	at += Vector3.UP * MIDDLE
	spray("puff", 7, at, Vector3.UP, 0.8, 0.6, 1.4, 0.9, 0.5, SMOKE, -0.8, 2.0, 0.0, 2.0)
	spray("dot", 3, at, Vector3.UP, 1.4, 0.8, 1.6, 0.6, 0.12, [WARM, RED], 3.0, 1.0)


func _reset() -> void:
	_hide_lantern()
	_target = null
	_lantern = null
	if _glow != null:
		_glow.visible = false


func _tick(delta: float) -> void:
	if not _glow.visible and _target == null:
		return
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		_target = null
		_hide_lantern()
		_glow.visible = false
		_off(_last)
		return
	_since += delta
	var pop := clampf(_since / POP, 0.0, 1.0)
	var bob := sin(_clock * 3.2) * 0.12
	var at := _head() + Vector3.UP * (bob - (1.0 - pop) * (1.0 - pop) * 0.8)
	if at.distance_squared_to(_box_at) > 4.0:
		_box_at = at
		move_bounds(at, 8.0)  # every 2 m walked
	_last = at
	_glow.visible = true
	_glow.position = at + Vector3.UP * MIDDLE
	_glow.set_instance_shader_parameter("tint", Color(WARM, (0.6 + 0.1 * sin(_clock * 5.0)) * pop))
	if _lantern != null and is_instance_valid(_lantern):
		_lantern.visible = true
		_lantern.global_position = global_transform * at if is_inside_tree() else at
		_lantern.rotation.z = sin(_clock * 2.1) * 0.1
		var s := 1.0 + 0.25 * sin(pop * PI)  # overshoots as it pops up
		_lantern.scale = _lantern_scale * s * maxf(pop, 0.01)
