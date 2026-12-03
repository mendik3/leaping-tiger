class_name Fx
extends Node3D
## Short-lived effects in the arena (client only, look only): shockwave rings,
## spark bursts, Frog's tongue, and the running Twist's coconuts and peach.
## Positions are world units, ground at y = 0.

const COCONUT_DROP_HEIGHT := 9.0

## Each running effect: {"node": Node3D, "age": float, "life": float, "kind": String, ...}
var _live: Array[Dictionary] = []
var _shadows: Array[MeshInstance3D] = []
var _coconuts: Array[MeshInstance3D] = []
var _peach: MeshInstance3D
var _clock: float = 0.0


func _ready() -> void:
	for i in Rules.COCONUT_COUNT:
		var shadow := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = Rules.COCONUT_RADIUS
		disc.bottom_radius = Rules.COCONUT_RADIUS
		disc.height = 0.01
		shadow.mesh = disc
		shadow.material_override = _unshaded(Color(0.05, 0.03, 0.02, 0.45))
		shadow.visible = false
		add_child(shadow)
		_shadows.append(shadow)
		var nut := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.35
		ball.height = 0.62
		nut.mesh = ball
		var husk := StandardMaterial3D.new()
		husk.albedo_color = Color("6b4423")
		husk.roughness = 0.9
		nut.material_override = husk
		nut.visible = false
		add_child(nut)
		_coconuts.append(nut)
	_peach = MeshInstance3D.new()
	var peach_mesh := SphereMesh.new()
	peach_mesh.radius = 0.32
	peach_mesh.height = 0.6
	_peach.mesh = peach_mesh
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffb347")
	gold.emission_enabled = true
	gold.emission = Color("ffcf6b")
	gold.emission_energy_multiplier = 1.6
	_peach.material_override = gold
	_peach.visible = false
	add_child(_peach)


## An expanding ring on the ground that fades out.
func ring(at: Vector3, color: Color, radius: float, life := 0.35, thickness := 0.12) -> void:
	var node := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.0 - thickness
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	node.mesh = torus
	var mat := _unshaded(color)
	node.material_override = mat
	node.position = at + Vector3(0, 0.12, 0)
	node.scale = Vector3.ONE * 0.1
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": life, "kind": "ring", "radius": radius, "mat": mat,
		"alpha": color.a})


## A burst of glowing sparks.
func sparks(at: Vector3, color: Color, count := 40, speed := 9.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = 0.45
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var dot := SphereMesh.new()
	dot.radius = 0.06
	dot.height = 0.12
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = _unshaded(color, true)
	p.mesh = dot
	p.position = at
	add_child(p)
	p.emitting = true
	_live.append({"node": p, "age": 0.0, "life": 1.0, "kind": "sparks"})


## Frog's tongue: a pink lash shooting out along dir, then snapping back.
func tongue(from: Vector3, dir: Vector2, length: float) -> void:
	var node := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.08
	rod.bottom_radius = 0.12
	rod.height = 1.0
	node.mesh = rod
	node.material_override = _unshaded(Color("ff6f91"))
	var d := Vector3(dir.x, 0, dir.y).normalized()
	node.position = from + Vector3(0, 0.7, 0)
	node.basis = Basis(Quaternion(Vector3.UP, d))
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": 0.3, "kind": "tongue", "length": length,
		"from": node.position, "dir": d})


## Draws the running twist from the synced state.
func update_twist(tw: Twists) -> void:
	for i in _shadows.size():
		var show := tw.kind == "coconuts" and i < tw.drops.size()
		var t := float(tw.drops[i][2]) if show else -1.0
		show = show and t > 0.0
		_shadows[i].visible = show and t <= Rules.COCONUT_WARN
		_coconuts[i].visible = show and t <= 0.5
		if not show:
			continue
		var at := Vector3(float(tw.drops[i][0]), 0.02, float(tw.drops[i][1]))
		# The shadow darkens and tightens as the coconut comes down.
		var near := 1.0 - clampf(t / Rules.COCONUT_WARN, 0.0, 1.0)
		_shadows[i].position = at
		_shadows[i].scale = Vector3.ONE * lerpf(0.5, 1.0, near)
		(_shadows[i].material_override as StandardMaterial3D).albedo_color.a = lerpf(0.15, 0.6, near)
		_coconuts[i].position = at + Vector3(0, 0.35 + COCONUT_DROP_HEIGHT * (t / 0.5) * (t / 0.5), 0)
		_coconuts[i].rotation.x = t * 12.0
	_peach.visible = tw.kind == "peach"
	if _peach.visible:
		_peach.position = Vector3(tw.peach.x, 0.6 + 0.15 * sin(_clock * 4.0), tw.peach.y)
		_peach.rotation.y = _clock * 2.0


func _process(delta: float) -> void:
	_clock += delta
	var i := _live.size() - 1
	while i >= 0:
		var e: Dictionary = _live[i]
		e["age"] = float(e["age"]) + delta
		var p := clampf(float(e["age"]) / float(e["life"]), 0.0, 1.0)
		var node: Node3D = e["node"]
		match String(e["kind"]):
			"ring":
				node.scale = Vector3.ONE * maxf(0.05, float(e["radius"]) * ease(p, 0.35))
				(e["mat"] as StandardMaterial3D).albedo_color.a = float(e["alpha"]) * (1.0 - p)
			"tongue":
				var reach := float(e["length"]) * (1.0 - absf(1.0 - 2.0 * p))
				var d: Vector3 = e["dir"]
				node.scale = Vector3(1, maxf(0.01, reach), 1)
				node.position = (e["from"] as Vector3) + d * reach * 0.5
		if p >= 1.0:
			node.queue_free()
			_live.remove_at(i)
		i -= 1


func _unshaded(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
	return m
