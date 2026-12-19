class_name TempleBellFx
extends GolfFuFx
## The Temple bell's boom (client only, look only), on GolfFuProps.temple_bell():
## when the bell rings it swings, sound rings burst off it, its bronze flashes,
## and the prop's dust ring rolls out along the floor at a steady speed to the
## radius the boom reaches (so everyone sees who is in it), with dust kicked
## up at its foot as it goes and a gold mark at its edge; each loose ball the
## boom shakes jolts at once with a hop of dust.
##
##   var fx := TempleBellFx.new(); view.add_child(fx)
##   fx.attach(bell, 10.0)        # temple_bell()'s root, in the tree (first); the boom radius
##   fx.boom()                    # one-shot: the bell rings
##   fx.jolt(ball_at)             # one-shot per shaken ball (its centre), at the boom
##
## The effect owns the prop's "bell" swing, "boom_ring" and "bell_mat" flash.
## Budget: a boom 3 rings standing, 1 on the floor, 2 glows, 24 dust puffs
## round the ring's foot; a jolt 6 bits, 1 ring.

const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")
const BRONZE := Color("d89a3a")
const SPEED := 22.0  ## m/s the floor ring rolls out at
const SWING := 0.12  ## rad the bell swings at first
const SWING_TIME := 2.0

var root: Node3D
var radius := 10.0
var _bell := Vector3.ZERO  ## the mouth's middle
var _floor := Vector3.ZERO
var _since := 100.0
var _bell_mat: StandardMaterial3D
var _bell_rest := 0.0


func attach(bell_root: Node3D, boom_radius := GolfFuProps.BELL_RADIUS) -> void:
	root = bell_root
	radius = boom_radius
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	_floor = me * root.global_position
	_bell = _floor + Vector3.UP * 1.2
	_bell_mat = root.get_meta("bell_mat", null) as StandardMaterial3D
	_bell_rest = _bell_mat.emission_energy_multiplier if _bell_mat != null else 0.0
	place(_floor, radius + 4.0)


func boom() -> void:
	if root == null:
		_need_place()
		return
	_since = 0.0
	for i in 3:
		ring(_bell + Vector3.UP * (0.6 + i * 0.5), Color(CREAM if i % 2 == 0 else BRONZE, 0.85), 0.8, 3.2 + i, 0.6,
			0.35, Basis(), i * 0.1)
	glow(_bell, Color(BRONZE, 0.8), 2.0, 4.5, 0.35)
	glow(_bell + Vector3.UP * 0.6, Color(CREAM, 0.9), 1.2, 2.6, 0.16)
	var foot := _floor + Vector3.UP * 0.05
	ring(foot + Vector3.UP * 0.01, Color(GOLD, 0.7), radius * 0.97, radius * 1.02, 0.8, 0.4, Basis(), radius / SPEED)
	var n := _count(24)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var out := Vector3(cos(a), 0, sin(a))
		var r := _rng.randf_range(0.25, 0.95) * radius
		var p := foot + out * r
		later(r / SPEED, func() -> void:
			bit("puff", p, out * _rng.randf_range(1.5, 3.0) + Vector3.UP * _rng.randf_range(0.5, 1.2),
				_rng.randf_range(0.5, 0.8), _rng.randf_range(0.5, 0.75), Color(DUST if i % 3 else DUST_DARK, 0.7),
				-0.4, 3.0, 0.0, 1.8))


func jolt(ball: Vector3) -> void:
	_need_place()
	var foot := Vector3(ball.x, _floor.y + 0.04, ball.z)
	ring(foot, Color(CREAM, 0.9), 0.4, 1.4, 0.3, 0.4)
	spray("puff", 4, foot + Vector3.UP * 0.1, Vector3.UP, 1.3, 0.8, 1.8, 0.5, 0.4, [Color(DUST, 0.75)], -0.3, 3.0, 0.0, 1.8)
	spray("dot", 2, foot + Vector3.UP * 0.2, Vector3.UP, 0.8, 2.0, 3.0, 0.4, 0.12, [CREAM], 8.0)


func _reset() -> void:
	_since = 100.0
	_apply()


func _tick(delta: float) -> void:
	if _since > SWING_TIME + 0.1:
		return
	_since += delta
	_apply()


func _apply() -> void:
	if root == null or not is_instance_valid(root):
		return
	var u := clampf(_since / SWING_TIME, 0.0, 1.0)
	var bell := root.get_node_or_null("bell") as Node3D
	if bell != null:
		bell.rotation.x = SWING * sin(_since * 5.0) * (1.0 - u) * (1.0 - u)
	var ring_node := root.get_node_or_null("boom_ring") as Node3D
	if ring_node != null:
		var r := _since * SPEED
		ring_node.visible = r < radius * 1.05
		ring_node.scale = Vector3(maxf(1.0, r), 1.0, maxf(1.0, r))
	if _bell_mat != null:
		_bell_mat.emission_energy_multiplier = _bell_rest + 3.0 * clampf(1.0 - _since / 0.4, 0.0, 1.0)
