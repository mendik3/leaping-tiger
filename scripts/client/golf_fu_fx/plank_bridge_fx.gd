class_name PlankBridgeFx
extends GolfFuFx
## The plank bridge (client only, look only): each footstep (or a ball rolling
## over) shakes dust motes up between the planks and grit down through them,
## and sets the bridge swaying and sagging under the weight, settling back.
##
##   var fx := PlankBridgeFx.new(); view.add_child(fx)
##   fx.setup(from, to, 1.6, bridge_deck)   # ends of the deck, width, the deck node to sway
##   fx.step(at, 1.0)                       # a footfall (weight 0..1; a ball ~0.4)
##
## If a deck node is given (it must share this node's parent space), setup()
## keeps its rest transform and every frame turns it about the bridge's line
## and lowers it; otherwise read sway_roll and sway_sag and move the model.
## Budget: a step at most 12 bits (motes 6, grit 4, dust puffs 2).

const DUST := Color("d8c39a")
const MOTE := Color("fff1c8")
const GRIT := Color("6e5236")
const ROLL_MAX := 0.07  ## rad the deck may lean
const SAG_MAX := 0.12  ## m the deck may sag

var from := Vector3.ZERO
var to := Vector3.FORWARD
var width := 1.6
var deck: Node3D
var sway_roll := 0.0  ## rad, about the bridge line, now
var sway_sag := 0.0  ## m the deck is raised now (negative while it sags)
var _rest := Transform3D()
var _roll_v := 0.0
var _sag_v := 0.0


func setup(end_a: Vector3, end_b: Vector3, deck_width := 1.6, deck_node: Node3D = null) -> void:
	from = end_a
	to = end_b
	width = deck_width
	deck = deck_node
	if deck != null:
		_rest = deck.transform


## A footfall at `at` (weight 1 a fighter landing, about 0.4 a ball): motes
## puff up between the planks, grit trickles through, the deck dips and sways
## towards the side it was stepped on.
func step(at: Vector3, weight := 1.0) -> void:
	var w := clampf(weight, 0.1, 1.5)
	var line := (to - from)
	var along := line.normalized() if line.length_squared() > 0.001 else Vector3.FORWARD
	var side := along.cross(Vector3.UP).normalized()
	var off := (at - from).dot(side)
	var mid := clampf((at - from).dot(along) / maxf(line.length(), 0.01), 0.0, 1.0)
	var middle := 1.0 - absf(mid - 0.5) * 2.0  # sags and sways most in the middle
	_roll_v += clampf(off / (width * 0.5), -1.0, 1.0) * 0.5 * w * (0.4 + 0.6 * middle)
	_sag_v -= 0.6 * w * (0.3 + 0.7 * middle)
	for i in _count(int(round(6 * w))):
		var p := at + Vector3(_rng.randf_range(-0.4, 0.4), 0.03, _rng.randf_range(-0.4, 0.4))
		bit("dot", p, Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.5, 1.3), _rng.randf_range(-0.4, 0.4)),
			_rng.randf_range(0.9, 1.4), _rng.randf_range(0.05, 0.08), MOTE, -0.2, 2.2)
	for i in _count(int(round(4 * w))):
		var p := at + Vector3(_rng.randf_range(-0.5, 0.5), -0.1, _rng.randf_range(-0.5, 0.5))
		bit("chip", p, Vector3(0, -_rng.randf_range(0.2, 0.8), 0), 0.8, 0.07, GRIT, 9.0, 0.5)
	for i in _count(int(round(2 * w))):
		bit("puff", at + Vector3(_rng.randf_range(-0.3, 0.3), 0.08, _rng.randf_range(-0.3, 0.3)),
			Vector3(_rng.randf_range(-0.6, 0.6), 0.35, _rng.randf_range(-0.6, 0.6)), 0.7, 0.42 * w, Color(DUST, 0.75),
			-0.2, 2.5, 0.0, 1.8)


func _reset() -> void:
	sway_roll = 0.0
	sway_sag = 0.0
	_roll_v = 0.0
	_sag_v = 0.0


func _tick(delta: float) -> void:
	# Two damped springs: the lean and the sag.
	_roll_v += (-sway_roll * 70.0) * delta
	_roll_v *= exp(-2.2 * delta)
	sway_roll = clampf(sway_roll + _roll_v * delta, -ROLL_MAX, ROLL_MAX)
	_sag_v += (-sway_sag * 110.0) * delta
	_sag_v *= exp(-4.0 * delta)
	sway_sag = clampf(sway_sag + _sag_v * delta, -SAG_MAX, SAG_MAX * 0.4)
	if deck != null and is_instance_valid(deck):
		var pivot := (from + to) * 0.5
		var along := (to - from).normalized() if (to - from).length_squared() > 0.001 else Vector3.FORWARD
		var turn := Transform3D(Basis(along, sway_roll), Vector3.ZERO)
		deck.transform = Transform3D(Basis(), pivot + Vector3.UP * sway_sag) * turn * \
			Transform3D(Basis(), -pivot) * _rest
