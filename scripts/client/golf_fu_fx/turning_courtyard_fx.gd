class_name TurningCourtyardFx
extends GolfFuFx
## The Turning courtyard (client only, look only): each door in the turning
## ring wears a glow on its frame (gold for the gold door, cream for the
## plain), brightening as it nears a gate; while a door lines up with a gate a
## lit path glows across the gate's floor in the door's colour, opening with a
## ring and sparkles the moment it lines up and fading as it turns past.
##
##   var fx := TurningCourtyardFx.new(); view.add_child(fx)
##   fx.setup(centre, 8.0, [PI, 0.0], [0.0, PI + 0.9], [true, false])
##       # centre (the floor), ring radius, the gates' angles (fixed), each door's
##       # angle on the ring at turn 0, which doors are gold; door width DOOR m
##   fx.attach(court, 11.0, -90.0, 66.0, 210.0, 3.0)   # or: GolfFuProps.turning_courtyard()'s
##       # root (in the tree) and the same arguments; turn() then also turns its "ring"
##   fx.turn(angle)          # every frame from the hole's clock: the ring's angle now
##
## A gate counts as open while a door's opening covers a ball (BALL m) inside
## the gate's width (the sim's rule: a ball passes only through a lined-up
## door). The first turn() after setup or a reset shows the state quietly.
##
## Angles are about +Y, 0 along +X, PI/2 along -Z (atan2(-z, x)), the ring's
## own Y rotation.
## Budget: 1 glow per door, 2 per gate (gate glows hidden while no door is near); a lining up 1 ring, 6 bits.

const DOOR := 3.0
const BALL := 1.3  ## m: a ball's width
const DOOR_GOLD := Color("ffc94a")
const DOOR_PLAIN := Color("fff1d0")
const NEAR := 0.9  ## rad before lining up that a door's glow starts to rise

var centre := Vector3.ZERO
var radius := 8.0
var gates: Array[float] = []
var doors: Array[float] = []
var gold: Array[bool] = []
var _door_glow: Array[MeshInstance3D] = []
var _gate_glow: Array[MeshInstance3D] = []  ## two per gate: the doorway patch, a patch inside
var door_width := DOOR
var gate_width := DOOR
var _ring: Node3D
var _quiet := true
var _lined: Array[int] = []  ## per gate: the door lined up with it, or -1


func setup(court_centre: Vector3, ring_radius: float, gate_angles: Array[float], door_angles: Array[float],
		door_gold: Array[bool]) -> void:
	centre = court_centre
	radius = ring_radius
	gates = gate_angles.duplicate()
	doors = door_angles.duplicate()
	gold = door_gold.duplicate()
	for g in _door_glow + _gate_glow:
		g.queue_free()
	_door_glow.clear()
	_gate_glow.clear()
	_lined.clear()
	for k in doors.size():
		var g := _soft(self, true, Color(_colour(k), 0.0))
		g.scale = Vector3.ONE * 3.6
		_door_glow.append(g)
	for k in gates.size():
		for j in 2:
			var g := _soft(self, false, Color(DOOR_GOLD, 0.0))
			var out := _dir(gates[k])
			g.position = centre + Vector3.UP * 0.04 + out * radius * (1.0 if j == 0 else 0.72)
			g.scale = Vector3.ONE * (door_width * 1.3 if j == 0 else door_width * 1.0)
			_gate_glow.append(g)
		_lined.append(-1)
	place(centre, radius + 5.0)
	_quiet = true
	turn(0.0)


func attach(court: Node3D, ring_radius := 11.0, entry_deg := -90.0, exit_deg := 66.0, door_apart := 210.0,
		door := 3.0) -> void:
	var me := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var t := me * court.global_transform
	var yaw := t.basis.get_euler().y
	door_width = door
	gate_width = door
	_ring = court.get_node_or_null("ring") as Node3D
	var entry := deg_to_rad(entry_deg) + yaw
	setup(t.origin, ring_radius, [entry, deg_to_rad(exit_deg) + yaw] as Array[float],
		[entry, entry + deg_to_rad(door_apart)] as Array[float], [true, false] as Array[bool])


func _dir(a: float) -> Vector3:
	return Vector3(cos(a), 0, -sin(a))


func _colour(k: int) -> Color:
	return DOOR_GOLD if k < gold.size() and gold[k] else DOOR_PLAIN


## The ring's angle now (rad, its Y rotation).
func turn(angle: float) -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.rotation.y = angle
	var half := door_width * 0.5 / radius  # rad either side of a door's middle
	# Open while the door's opening and the gate's overlap by a ball's width.
	var slack := maxf(0.05, (minf(door_width, gate_width) - BALL) * 0.5 / radius)
	for k in doors.size():
		var a := doors[k] + angle
		var best := PI
		for g in gates:
			best = minf(best, absf(angle_difference(a, g)))
		var near := clampf(1.0 - (best - half) / NEAR, 0.0, 1.0)
		var d := _door_glow[k]
		d.position = centre + _dir(a) * radius + Vector3.UP * 1.6
		d.set_instance_shader_parameter("tint", Color(_colour(k), 0.25 + 0.65 * near * near))
	for gi in gates.size():
		var lined := -1
		var line := 0.0
		for k in doors.size():
			var off := absf(angle_difference(doors[k] + angle, gates[gi]))
			var l := clampf(1.0 - (off - slack) / half, 0.0, 1.0) if off > slack else 1.0
			if l > line:
				line = l
				lined = k
		var open := line >= 1.0
		if open and _lined[gi] != lined and not _quiet:
			_open(gi, lined)
		_lined[gi] = lined if open else -1
		var a := 0.85 * smoothstep(0.0, 1.0, line)
		for j in 2:
			var g := _gate_glow[gi * 2 + j]
			g.visible = a > 0.01
			if g.visible:
				var c := _colour(lined) if lined >= 0 else DOOR_PLAIN
				g.set_instance_shader_parameter("tint", Color(c, a * (1.0 if j == 0 else 0.6)))
	_quiet = false


func _open(gi: int, door: int) -> void:
	var at := centre + _dir(gates[gi]) * radius + Vector3.UP * 0.06
	var c := _colour(door)
	ring(at, Color(c, 0.9), 0.5, door_width * 0.8, 0.45, 0.35)
	spray("dot", 6, at + Vector3.UP * 1.2, Vector3.UP, 1.4, 1.0, 2.5, 0.6, 0.13, [c, CREAM], 2.0, 1.0)


func _reset() -> void:
	_quiet = true
	for gi in _lined.size():
		_lined[gi] = -1
