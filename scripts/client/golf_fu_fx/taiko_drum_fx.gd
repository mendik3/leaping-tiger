class_name TaikoDrumFx
extends GolfFuFx
## The Taiko drum's BOOM (client only, look only). The prop
## (GolfFuProps.taiko_drum) owns the drum and its domed "skin"; on a bounce
## this squashes the skin (Y only, and dips it), lights the crest through the
## prop's "crest_mat", flashes a halo, rolls a shockwave ring off the rim and
## kicks dust up round its foot, and motes jump off where it was struck.
##
##   var fx := TaikoDrumFx.new(); view.add_child(fx)
##   fx.attach(drum, 1.2)        # GolfFuProps.taiko_drum(radius)'s root and radius
##   fx.bounce(at, 1.0)          # something hit the skin at `at` (power 0.3..1.5)
##
## The rings and dust follow the drum root's tilt (its up axis). bounce() also
## works without attach(), on its own, at `at`.
## Budget: a bounce at most 22 bits (dust 14, motes 8), 2 rings, 1 glow, plus
## the halo.

const DIP := 0.06  ## m the skin dips at a full bounce
const SQUASH := 0.55  ## how much of its dome's height the skin loses at a full bounce
const WOBBLE := 0.55  ## s the skin keeps wobbling
const DUST := Color("e6d3ad")
const DUST_DARK := Color("c9b086")

var drum: Node3D
var radius := 1.2
var _skin: Node3D
var _skin_rest_scale := Vector3.ONE
var _skin_rest_y := 0.0
var _crest: StandardMaterial3D
var _halo: MeshInstance3D
var _since := 10.0
var _power := 1.0


## drum_root: GolfFuProps.taiko_drum(radius)'s root; drum_radius: the same.
func attach(drum_root: Node3D, drum_radius := GolfFuProps.TAIKO_RADIUS) -> void:
	drum = drum_root
	radius = drum_radius
	_skin = drum.get_node_or_null("skin") as Node3D
	if _skin != null:
		_skin_rest_scale = _skin.scale
		_skin_rest_y = _skin.position.y
	if drum.has_meta("crest_mat"):
		_crest = drum.get_meta("crest_mat") as StandardMaterial3D
	_halo = _soft(self, true, Color(GOLD, 0.0))
	_halo.scale = Vector3.ONE * radius * 2.2
	if drum.is_inside_tree():
		place(drum.global_position, radius * 5.0)


## Something hit the skin at `at`, the drum throws it: the skin squashes and
## wobbles, the crest blazes, a shockwave ring rolls off the rim, dust kicks
## up round its foot, motes jump off the skin.
func bounce(at: Vector3, power := 1.0) -> void:
	_power = clampf(power, 0.3, 1.5)
	_since = 0.0
	var attached := drum != null and is_instance_valid(drum) and drum.is_inside_tree() and is_inside_tree()
	var up := Vector3.UP
	var top := at
	var foot := at
	var r := 0.9
	if attached:
		var to_me := global_transform.affine_inverse() * drum.global_transform
		up = (to_me.basis.y).normalized()
		top = to_me * Vector3(0, GolfFuProps.TAIKO_RAISE, 0)
		foot = to_me.origin
		r = radius
		_halo.position = top + up * 0.3
	var level := facing(up)
	ring(top + up * 0.06, Color(CREAM, 0.95), r * 0.9, r * (2.6 + _power), 0.42, 0.35, level)
	ring(foot + up * 0.05, Color(DUST, 0.75), r * 1.05, r * (3.4 + _power), 0.6, 0.55, level)
	glow(top + up * 0.3, Color(GOLD, 0.7), r * 1.6, r * 3.2, 0.22)
	var n := _count(int(14 * _power))
	for i in n:
		var a := TAU * (float(i) + _rng.randf() * 0.6) / n
		var out := level * Vector3(cos(a), 0, sin(a))
		bit("puff", foot + up * 0.12 + out * r * 1.15, out * _rng.randf_range(2.2, 3.6) + up * _rng.randf_range(0.4, 1.2),
			_rng.randf_range(0.6, 0.9), _rng.randf_range(0.5, 0.7), Color(DUST if i % 3 else DUST_DARK, 0.7), -0.4,
			3.2, 0.0, 2.0)
	spray("dot", 8, at + up * 0.05, up, 0.7, 2.5, 5.0, 0.45, 0.13, [CREAM, GOLD], 9.0, 1.0, 0.08)


func _reset() -> void:
	_since = 10.0
	_apply(0.0, 0.0)


func _tick(delta: float) -> void:
	if _since > WOBBLE + 0.3:
		return
	_since += delta
	var dent := 0.0
	if _since < WOBBLE:
		dent = _power * cos(_since * 26.0) * pow(1.0 - _since / WOBBLE, 2.2)
	var flash := clampf(1.0 - _since / 0.35, 0.0, 1.0)
	_apply(dent, flash)


func _apply(dent: float, flash: float) -> void:
	if _skin != null and is_instance_valid(_skin):
		_skin.scale = Vector3(_skin_rest_scale.x, _skin_rest_scale.y * (1.0 - clampf(dent, -0.4, 1.0) * SQUASH),
			_skin_rest_scale.z)
		_skin.position.y = _skin_rest_y - maxf(dent, 0.0) * DIP
	if _crest != null:
		_crest.emission_energy_multiplier = 4.0 * flash
	if _halo != null:
		_halo.set_instance_shader_parameter("tint", Color(GOLD, 0.35 * flash))
