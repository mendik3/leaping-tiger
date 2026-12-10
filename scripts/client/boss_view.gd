class_name BossView
extends Node3D
## Draws the two encounters from MatchSim snapshots. All hits are simulated.

const BOAR_MODEL := preload("res://assets/bosses/boar.glb")
const ENGINE_MODEL := preload("res://assets/bosses/engine.glb")
const PHASE := BossEncounter.Phase

var _stage: int
var _model: Node3D
var _anim: AnimationPlayer
var _path: MeshInstance3D
var _path_tip: MeshInstance3D
var _mark: MeshInstance3D
var _wake: MeshInstance3D
var _pulse: MeshInstance3D
var _terminal: Label3D
var _screen: StandardMaterial3D
var _crown: Node3D
var _coils: Array[Node3D] = []
var _beat_lamps: Array[MeshInstance3D] = []
var _screen_light: OmniLight3D
var _sparks: Dictionary = {}
var _live := _glow(Color("73f5cb"))
var _warning := _glow(Color("ffb55f"))
var _locked := _glow(Color("ff6953"))
var _dim := _glow(Color("e5c789"))
var _weak := _glow(Color("85ebc5"))
var _dark_bronze := ModelKit.metal(Color("485b57"))


func _init(stage: int) -> void:
	_stage = stage


func _ready() -> void:
	_model = Node3D.new()
	add_child(_model)
	if _stage == BossEncounter.BOAR:
		var actor := BOAR_MODEL.instantiate() as Node3D
		_model.add_child(actor)
		_anim = actor.find_children("*", "AnimationPlayer", true, false).front() as AnimationPlayer
		for i in BossEncounter.STUMPS.size():
			_build_stump(BossEncounter.STUMPS[i], i)
		_path = ModelKit.part(self, ModelKit.box(Vector3.ONE), _warning, Vector3.ZERO)
		_path_tip = ModelKit.part(self, ModelKit.cyl(0.0, 0.22, 0.24), _warning, Vector3.ZERO)
		_mark = _ring(0.65, 0.065, _warning)
	else:
		_build_computer()
		_pulse = _ring(1.0, 0.05, _locked)
		_mark = _ring(0.61, 0.075, _locked)
	_wake = _ring(1.0, 0.07, _weak)


func _build_stump(where: Vector2, variant: int) -> void:
	var core := Vector3(where.x, 0, where.y)
	var bark := ModelKit.mat(Color(String(["513d29", "4b352a", "615039"][variant])))
	var wood := ModelKit.mat(Color(String(["c6a371", "ad8958", "d2ae76"][variant])))
	var grain := ModelKit.mat(Color("825e3e"))
	var moss := ModelKit.mat(Color("435d32"))
	var height := float([0.47, 0.61, 0.53][variant])
	var stump := ModelKit.pivot(self, core, Vector3(0.06, where.angle() + 0.28 * variant, -0.04))
	ModelKit.part(stump, ModelKit.cyl(0.65, 0.78, height, 12), bark, Vector3.UP * height * 0.5)
	ModelKit.part(stump, ModelKit.cyl(0.62, 0.65, 0.044, 12), wood, Vector3.UP * (height + 0.01))
	for radius: float in [0.16, 0.29, 0.46]:
		var ring := _ring(radius, 0.013, grain)
		ring.reparent(stump, false)
		ring.position = Vector3(0.043, height + 0.033, -0.048)
		ring.scale.z = 0.85
	for i in 6:
		var angle := TAU * float(i) / 6.0 + 0.19 * cos(i * 2.6 + variant)
		var arm := 0.53 + 0.11 * sin(i * 1.9 + variant)
		var root := ModelKit.part(stump, ModelKit.sphere(1.0), bark,
			Vector3(sin(angle) * 0.65, 0.065, cos(angle) * 0.65))
		root.rotation.y = angle
		root.scale = Vector3(0.12 + 0.02 * (i % 3), 0.17, arm)
		if i % 2 == variant % 2:
			ModelKit.part(stump, ModelKit.sphere(1.0), moss,
				Vector3(sin(angle) * 0.58, 0.18 + (i % 3) * 0.035, cos(angle) * 0.58),
				Vector3(0, angle, 0), Vector3(0.095, 0.16, 0.27))
	# Leaf litter gathers behind exposed roots, away from the play lane.
	for i in 7:
		var angle := where.angle() + sin(i * 1.71 + variant) * 0.74
		var offset := Vector2.from_angle(angle) * (0.77 + 0.095 * i)
		var leaf := ModelKit.part(self, ModelKit.sphere(1.0), moss, core + _world(offset, 0.033))
		leaf.rotation.y = i * 1.83
		leaf.scale = Vector3(0.08, 0.023, 0.25)


func _build_computer() -> void:
	var engine := ENGINE_MODEL.instantiate() as Node3D
	_model.add_child(engine)
	_crown = engine.find_child("Armillary", true, false) as Node3D
	for i in range(1, 4):
		_coils.append(engine.find_child("ArmillaryBand%d" % i, true, false) as Node3D)
	var screen_mount := engine.find_child("ScreenMount", true, false) as Node3D
	_screen = _glow(Color("194538"))
	var panel := QuadMesh.new()
	panel.size = Vector2(1.71, 0.58)
	ModelKit.part(screen_mount, panel, _screen, Vector3.BACK * 0.057)
	_terminal = Label3D.new()
	_terminal.position.z = 0.065
	_terminal.font_size = 82
	_terminal.pixel_size = 0.00265
	_terminal.outline_size = 0
	screen_mount.add_child(_terminal)
	for i in BossEncounter.VOLLEY_BEATS.size():
		var lamp := ModelKit.part(_model, ModelKit.sphere(0.095), _dark_bronze, Vector3((i - 1) * 0.30, 2.57, 0.72))
		_beat_lamps.append(lamp)
	_screen_light = OmniLight3D.new()
	_screen_light.position.z = 0.36
	_screen_light.omni_range = 3.3
	_screen_light.light_color = Color("7de6b0")
	_screen_light.light_energy = 0.36
	screen_mount.add_child(_screen_light)
	_build_engine_floor()


func _build_engine_floor() -> void:
	var stone := ModelKit.mat(Color("324843"))
	var worn_brass := ModelKit.mat(Color("886d4d"))
	var old_circuit := ModelKit.mat(Color("506f60"))
	ModelKit.part(self, ModelKit.cyl(8.48, 8.44, 0.039, 64), stone, Vector3.UP * 0.024)
	for radius: float in [2.07, 2.34, 7.72, 8.18]:
		var line := _ring(radius, 0.033, worn_brass)
		line.position.y = 0.051
	for i in 8:
		var angle := i * TAU / 8.0
		var trace := ModelKit.pivot(self, Vector3.ZERO, Vector3(0, angle, 0))
		ModelKit.part(trace, ModelKit.box(Vector3(0.038, 0.009, 5.32)), old_circuit, Vector3(0, 0.047, -4.98))
		for distance: float in [3.95, 6.42]:
			ModelKit.part(trace, ModelKit.box(Vector3(0.31, 0.013, 0.31)), worn_brass,
				Vector3(0, 0.052, -distance), Vector3(0, PI * 0.25, 0))


func present(a: Dictionary, b: Dictionary, t: float, latest: Dictionary, my_id: int) -> void:
	var before: Vector2 = a["at"]
	var after: Vector2 = b["at"]
	var at := before.lerp(after, t)
	var phase := int(a["phase"])
	var elapsed := float(a["elapsed"])
	if phase == int(b["phase"]):
		elapsed = lerpf(elapsed, float(b["elapsed"]), t)
	_model.position = _world(at, 0.0)
	_wake.position = _world(at, 0.06)
	_wake.visible = phase == PHASE.STUNNED
	var breath := (1.28 if _stage == BossEncounter.BOAR else 1.88) + 0.09 * sin(elapsed * 8.0)
	_wake.scale = Vector3(breath, 1.0, breath)
	if _stage == BossEncounter.BOAR:
		_present_boar(a, b, t, at, phase, elapsed, latest)
	else:
		_present_computer(a, b, t, phase, elapsed, my_id, latest)


func _present_boar(a: Dictionary, b: Dictionary, t: float, at: Vector2, phase: int, elapsed: float, latest: Dictionary) -> void:
	var direction: Vector2 = (a["direction"] as Vector2).slerp(b["direction"], t)
	_model.rotation.y = atan2(-direction.x, -direction.y)
	var clip := "Idle"
	var play_time := elapsed
	match phase:
		PHASE.WINDUP:
			clip = "Windup"
			play_time = elapsed / BossEncounter.BOAR_WINDUP
		PHASE.CHARGE:
			clip = "Charge"
		PHASE.CRASH:
			clip = "Crash"
		PHASE.STUNNED:
			clip = "Stunned"
		PHASE.RETURN:
			clip = "Charge"
			play_time *= 0.47
		PHASE.DEFEATED:
			clip = "Defeated"
	var length := _anim.get_animation(clip).length
	var loop := phase in [PHASE.IDLE, PHASE.CHARGE, PHASE.STUNNED, PHASE.RETURN]
	if _anim.assigned_animation != clip:
		_anim.play(clip, 0)
	_anim.seek(fposmod(play_time, length) if loop else minf(play_time, length), true)
	_anim.pause()
	var warning := phase == PHASE.WINDUP
	_path.visible = warning
	_path_tip.visible = warning
	_mark.visible = false
	if not warning:
		return
	var nose := at + direction * 1.55
	var limit := sqrt(maxf(0.0, Rules.ARENA_RADIUS ** 2 - at.cross(direction) ** 2)) - at.dot(direction) - 1.4
	for stump in BossEncounter.STUMPS:
		var offset := stump - nose
		var cross := absf(direction.cross(offset))
		var crash_width := BossEncounter.STUMP_RADIUS + 0.65
		if cross < crash_width and offset.dot(direction) > 0.0:
			var entrance := nose.distance_to(at) + offset.dot(direction) - sqrt(crash_width ** 2 - cross ** 2)
			limit = minf(limit, entrance + 0.35)
	var end := at + direction * maxf(1.6, limit)
	var run := nose.distance_to(end)
	var colour := _locked if elapsed >= BossEncounter.BOAR_WINDUP - 0.34 else _warning
	_path.material_override = colour
	_path_tip.material_override = colour
	_path.position = _world(nose.lerp(end, 0.5), 0.067)
	_path.rotation.y = _model.rotation.y
	_path.scale = Vector3(0.28, 0.025, maxf(0.1, run))
	_path_tip.position = _world(end, 0.12)
	_path_tip.rotation = Vector3(-PI * 0.5, _model.rotation.y, 0)
	for fighter: Array in latest["f"]:
		if int(fighter[0]) == int(a["target"]):
			_mark.position = Vector3(float(fighter[1]), 0.032, float(fighter[3]))
			_mark.visible = true
			break


func _present_computer(a: Dictionary, b: Dictionary, t: float, phase: int, elapsed: float, my_id: int, latest: Dictionary) -> void:
	_pulse.visible = phase == PHASE.PULSE
	if _pulse.visible:
		var radius := maxf(0.08, lerpf(float(a["pulse"]), float(b["pulse"]), t))
		_pulse.scale = Vector3(radius, 1.0, radius)
		_pulse.position.y = 0.059
	var text := "READY"
	var colour := Color("a2f9ce")
	var plate := Color("194538")
	var beat := int(a["beat"])
	var tell := phase == PHASE.VOLLEY and bool(a["tell"])
	match phase:
		PHASE.WINDUP:
			text = "LOCK ON" if int(a["cycle"]) % 2 == 1 else "SWEEP"
			colour = Color("ffd2a0")
		PHASE.VOLLEY:
			text = "BEAT %d" % (beat + 1) if tell else ("PARRY" if not (a["shots"] as Dictionary).is_empty() else "COUNT IN")
			colour = Color("fff3d4")
			plate = Color("b4572b") if tell else Color("273f39")
		PHASE.PULSE:
			text = "EVADE!"
			colour = Color("ffc477")
		PHASE.STUNNED:
			text = "EXPOSED"
		PHASE.DEFEATED:
			text = "OFFLINE"
			colour = Color("aaa29b")
	_terminal.text = text
	_terminal.modulate = colour
	var reduce_flashing := GameSettings.current().flash_scale() < 0.5
	_screen.albedo_color = plate if not reduce_flashing or not tell else Color("624027")
	_screen_light.light_color = Color("ffac60") if tell else Color("7de6b0")
	_screen_light.light_energy = 1.2 if tell and not reduce_flashing else 0.36
	for i in _beat_lamps.size():
		var material := _dark_bronze
		if phase == PHASE.VOLLEY and i < beat:
			material = _live
		elif tell and i == beat:
			material = _warning
		_beat_lamps[i].material_override = material
	var spin := float(latest["ft"])
	for i in _coils.size():
		_coils[i].rotation = Vector3(0.42 + i * 0.54, spin * (0.41 + i * 0.15) + i * 1.17,
			spin * (0.26 - i * 0.21))
	_crown.position.y = 3.50 + sin(spin * 2.2) * 0.06
	_crown.visible = phase != PHASE.DEFEATED
	var old_shots: Dictionary = a["shots"]
	var next_shots: Dictionary = b["shots"]
	_mark.visible = false
	var targets := {}
	for fighter: Array in latest["f"]:
		targets[int(fighter[0])] = Vector2(float(fighter[1]), float(fighter[3]))
	for id: int in _sparks.keys():
		if not old_shots.has(id):
			(_sparks[id] as Node3D).queue_free()
			_sparks.erase(id)
	for id: int in old_shots:
		var data: Dictionary = old_shots[id]
		var target := int(data["target"])
		var own := target == my_id
		if not _sparks.has(id):
			_sparks[id] = _make_shot(own)
		var prev: Vector2 = data["pos"]
		var next: Dictionary = next_shots.get(id, data)
		var pos := prev.lerp(next["pos"], t)
		var goal: Vector2 = targets.get(target, pos)
		var origin: Vector2 = a["at"]
		var distance := maxf(0.5, goal.distance_to(origin) - 0.75)
		var travelled := clampf(pos.distance_to(origin) / distance, 0.0, 1.0)
		var shot: Node3D = _sparks[id]
		# Visible departure from above the cabinet; the strike still resolves
		# against the same ground position used by the simulation.
		shot.position = _world(pos, lerpf(3.47, 0.88, travelled))
		shot.rotation.y = elapsed * 8.0
		if own:
			_mark.position = _world(goal, 0.059)
			_mark.visible = true


func _make_shot(own: bool) -> Node3D:
	var spark := Node3D.new()
	add_child(spark)
	var colour := _locked if own else _warning
	ModelKit.part(spark, ModelKit.sphere(0.21), colour, Vector3.ZERO)
	var band := _ring(0.31, 0.055, colour)
	band.reparent(spark, false)
	band.rotation.z = PI * 0.3
	ModelKit.part(spark, ModelKit.sphere(0.08), _dim, Vector3(0.07, 0.13, 0.07))
	return spark


func _ring(radius: float, width: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - width
	mesh.outer_radius = radius
	mesh.rings = 64
	mesh.ring_segments = 8
	return ModelKit.part(self, mesh, material, Vector3.ZERO)


static func _world(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _glow(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	return material
