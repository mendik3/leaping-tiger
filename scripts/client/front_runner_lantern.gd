class_name FrontRunnerLantern
extends Node3D
## Golf-Fu's Front-runner cue (glossary: Front-runner): a red paper lantern
## that pops up and bobs over the fighter's head, above its name tag, while it
## is the Front-runner, and blows out in a puff of smoke when it stops. Built
## from primitives; client only, look only. The sounds are placeholders until
## the sound-effects pass (see client.gd's "front_runner" event).
##
## Like the name tag it floats free of the fighter's turns and lean
## (top_level, placed each frame over the fighter's root).

const LIFT := 2.35  ## above the head's top: clear over the name tag and its title
const POP_TIME := 0.25  ## seconds to pop up
const OUT_TIME := 0.45  ## seconds the puff of smoke lasts
const BOB := 0.08  ## metres up and down
const BOB_RATE := 2.6  ## bobs a second (radians x 1/TAU)
const SWAY_DEG := 7.0
const SIZE := 0.75  ## the paper body's radius (readable across the screen from the match camera)

var _height: float = 2.0
var _lit: bool = false
var _time: float = 0.0  ## since it lit (or went out)
var _body: Node3D
var _smoke: Array[MeshInstance3D] = []
var _smoke_mat: StandardMaterial3D


## head_top: the model's head height.
func setup(head_top: float) -> void:
	name = "FrontRunnerLantern"
	top_level = true
	_height = head_top + LIFT
	_body = Node3D.new()
	add_child(_body)
	var paper := _mat(Color(0.85, 0.04, 0.03), Color(1.0, 0.08, 0.04), 1.1)
	var gold := _mat(Color(0.95, 0.72, 0.25), Color(0.4, 0.25, 0.05), 0.4)
	var black := _mat(Color(0.08, 0.06, 0.05), Color.BLACK, 0.0)
	# The paper body: a squashed glowing sphere with dark ribs.
	# Taller than wide, like a paper lantern, not a ball.
	var ball := SphereMesh.new()
	ball.radius = SIZE * 0.8
	ball.height = SIZE * 2.3
	_part(ball, paper, Vector3.ZERO)
	for k in 3:
		var rib := TorusMesh.new()
		rib.inner_radius = SIZE * (0.78 if k == 1 else 0.66)
		rib.outer_radius = rib.inner_radius + 0.05
		_part(rib, black, Vector3(0, (k - 1) * SIZE * 0.55, 0))
	# Gold caps top and bottom, a hanging loop and a tassel.
	for y: float in [SIZE * 1.1, -SIZE * 1.1]:
		var cap := CylinderMesh.new()
		cap.top_radius = SIZE * 0.45
		cap.bottom_radius = SIZE * 0.45
		cap.height = 0.12
		_part(cap, gold, Vector3(0, y, 0))
	var loop := TorusMesh.new()
	loop.inner_radius = 0.07
	loop.outer_radius = 0.1
	var hook := _part(loop, black, Vector3(0, SIZE * 1.25, 0))
	hook.rotation_degrees = Vector3(90, 0, 0)
	var tassel := CylinderMesh.new()
	tassel.top_radius = 0.02
	tassel.bottom_radius = 0.07
	tassel.height = 0.32
	_part(tassel, gold, Vector3(0, -SIZE * 1.1 - 0.2, 0))
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.12, 0.08)
	glow.light_energy = 1.6
	glow.omni_range = 2.5
	_body.add_child(glow)
	# The puff it blows out in.
	_smoke_mat = _mat(Color(0.82, 0.8, 0.78, 0.8), Color.BLACK, 0.0)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 5:
		var puff := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.18
		s.height = 0.36
		puff.mesh = s
		puff.material_override = _smoke_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		add_child(puff)
		_smoke.append(puff)
	_body.visible = false
	visible = false


## Whether it is lit now; the change pops it up or blows it out.
func set_lit(on: bool) -> void:
	if on == _lit:
		return
	_lit = on
	_time = 0.0


## Each frame, over the fighter's root at `at`.
func update(at: Vector3, delta: float, hidden := false) -> void:
	_time += delta
	global_position = at + Vector3.UP * _height
	var out := not _lit and _time < OUT_TIME
	visible = not hidden and (_lit or out)
	if not visible:
		return
	_body.visible = _lit
	if _lit:
		var pop := minf(1.0, _time / POP_TIME)
		# Overshoots a little as it pops up.
		var grow := pop * (1.0 + 0.25 * sin(pop * PI))
		_body.scale = Vector3.ONE * maxf(0.01, grow)
		_body.position = Vector3(0, (1.0 - pop) * -0.5 + sin(_time * BOB_RATE * TAU * 0.5) * BOB, 0)
		_body.rotation_degrees = Vector3(0, 0, sin(_time * BOB_RATE * 1.3) * SWAY_DEG)
	var k := clampf(_time / OUT_TIME, 0.0, 1.0)
	_smoke_mat.albedo_color.a = 0.8 * (1.0 - k)
	for i in _smoke.size():
		var puff := _smoke[i]
		puff.visible = out
		if out:
			var ang := TAU * float(i) / float(_smoke.size())
			puff.position = Vector3(cos(ang) * 0.5 * k, 0.6 * k + 0.1 * i * k, sin(ang) * 0.5 * k)
			puff.scale = Vector3.ONE * (0.6 + 1.4 * k)


func _mat(colour: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.8
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
	return m


func _part(mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)
	return mi
