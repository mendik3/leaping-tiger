class_name TeleportLanternFx
extends GolfFuFx
## A pair of Teleport lanterns (client only, look only), all in the pair's
## colour: each mouth breathes a soft glow; a ball going in is swallowed by a
## swirl of coloured paper spiralling into the mouth and a closing ring; it
## comes out of the twin in a burst of paper, an opening ring and a flash
## along its way out.
##
##   var fx := TeleportLanternFx.new(); view.add_child(fx)
##   fx.attach(lantern_a, lantern_b, "gold")   # two GolfFuProps.teleport_lantern() roots, in
##                                         # the tree: their "mouth" markers, out along -Z,
##                                         # the pair's LANTERN_COLOURS colour; swirls flash
##                                         # their "glow_mat" and spin their "swirl"
##   fx.setup(mouth_a, out_a, mouth_b, out_b, Color("ffc23a"))  # or: each mouth (the ball's
##                                         # centre there) and the way out of it; the colour
##   fx.swirl_in(0)                        # one-shot: a ball went into lantern 0 (or 1)
##   fx.swirl_out(1)                       # one-shot: it comes out of lantern 1
##
## Budget: idle 2 glows; a swirl in 18 bits, 2 rings, 1 glow; a swirl out 18
## bits, 2 rings, 2 glows.

const GOLD_PAIR := Color("ffc23a")
const BLUE_PAIR := Color("4aa8ff")
const IN_TIME := 0.3

var mouths: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var outs: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
var colour := GOLD_PAIR
var _idle: Array[MeshInstance3D] = []
var _paper: Array[Color] = []
var _props: Array[Node3D] = []
var _mats: Array[StandardMaterial3D] = []
var _rests: Array[float] = []
var _flash: Array[float] = [0.0, 0.0]


func attach(lantern_a: Node3D, lantern_b: Node3D, colour_name := "gold") -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var m: Array[Vector3] = []
	var o: Array[Vector3] = []
	for l: Node3D in [lantern_a, lantern_b]:
		var mouth := l.get_node_or_null("mouth") as Node3D
		m.append(me * (mouth.global_position if mouth != null else l.global_position))
		o.append(me.basis * -l.global_transform.basis.z)
	setup(m[0], o[0], m[1], o[1], GolfFuProps.LANTERN_COLOURS.get(colour_name, GOLD_PAIR))
	_props = [lantern_a, lantern_b]
	_mats.clear()
	_rests.clear()
	for l in _props:
		var gm := l.get_meta("glow_mat", null) as StandardMaterial3D
		_mats.append(gm)
		_rests.append(gm.emission_energy_multiplier if gm != null else 0.0)


func setup(mouth_a: Vector3, out_a: Vector3, mouth_b: Vector3, out_b: Vector3, pair_colour := GOLD_PAIR) -> void:
	mouths = [mouth_a, mouth_b]
	outs = [_flat(out_a), _flat(out_b)]
	colour = pair_colour
	_paper = [colour, colour.lightened(0.45), colour.darkened(0.25), CREAM]
	for g in _idle:
		g.queue_free()
	_idle.clear()
	for k in 2:
		var g := _soft(self, true, Color(colour, 0.0))
		g.position = mouths[k] + outs[k] * 0.4
		g.scale = Vector3.ONE * 1.8
		_idle.append(g)
	place((mouth_a + mouth_b) * 0.5, mouth_a.distance_to(mouth_b) * 0.5 + 6.0)


func _flat(d: Vector3) -> Vector3:
	var f := Vector3(d.x, 0, d.z)
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD


## A ball went into lantern k: paper spirals in, a ring closes on the mouth.
func swirl_in(k: int) -> void:
	_need_place()
	_flash[k] = 1.0
	var at := mouths[k]
	var face := facing(outs[k])
	var x := face.x
	var n := _count(18)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var r := _rng.randf_range(1.0, 1.6)
		var from := at + outs[k] * _rng.randf_range(0.4, 1.4) + (x * cos(a) + Vector3.UP * sin(a)) * r
		var life := IN_TIME * _rng.randf_range(0.85, 1.1)
		bit("chip", from, (at - from) / life, life, 0.16, _paper[i % _paper.size()], 0.0, 0.0, 0.0, 0.3)
	ring(at + outs[k] * 0.3, Color(colour, 0.95), 1.6, 0.15, IN_TIME, 0.3, face)
	glow(at, Color(colour.lightened(0.4), 0.9), 0.6, 2.2, IN_TIME + 0.1)


## The ball comes out of lantern k: paper bursts out, a ring opens, a flash.
func swirl_out(k: int) -> void:
	_need_place()
	_flash[k] = 1.0
	var at := mouths[k] + outs[k] * 0.3
	var face := facing(outs[k])
	ring(at, Color(colour, 0.95), 0.2, 1.8, 0.4, 0.3, face)
	ring(at + outs[k] * 0.4, Color(CREAM, 0.8), 0.2, 1.2, 0.35, 0.45, face, 0.06)
	glow(at, Color(colour.lightened(0.4), 0.95), 2.0, 0.6, 0.3)
	glow(at + outs[k] * 1.0, Color(colour, 0.6), 1.0, 2.0, 0.25)
	var n := _count(18)
	for i in n:
		var a := TAU * (i + _rng.randf() * 0.5) / n
		var side := face.x * cos(a) + Vector3.UP * sin(a)
		bit("chip", at, outs[k] * _rng.randf_range(2.5, 5.0) + side * _rng.randf_range(1.5, 3.0), 0.9, 0.16,
			_paper[i % _paper.size()], 4.0, 3.0)


func _tick(delta: float) -> void:
	for k in _idle.size():
		var breathe := 0.22 + 0.1 * sin(_clock * 2.4 + k * 1.7)
		_idle[k].set_instance_shader_parameter("tint", Color(colour, breathe + 0.4 * _flash[k]))
	for k in _props.size():
		if _flash[k] <= 0.0 or not is_instance_valid(_props[k]):
			continue
		_flash[k] = maxf(0.0, _flash[k] - delta * 2.0)
		if _mats[k] != null:
			_mats[k].emission_energy_multiplier = _rests[k] + 3.0 * _flash[k]
		var swirl := _props[k].get_node_or_null("swirl") as Node3D
		if swirl != null:
			swirl.rotation.y += delta * 14.0 * _flash[k]
