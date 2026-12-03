extends ArenaView
## Volcano Rim: dark basalt with glowing lava cracks, a few rocks near the rim,
## drifting embers and a lava glow far below. The cracks are drawn from the same
## Rules.LAVA_CRACKS and half width the server drains with, and pulse with the
## same fight_time cycle.

const Lava := preload("res://scripts/shared/hazards/volcano_rim.gd")

const BASALT := Color("2b2522")
const BASALT_EDGE := Color("3d2c26")
const LAVA_GLOW := Color("ff4a12")
const LAVA_CORE := Color("ffb347")
## Glow strength of the cracks at the pulse's low and peak.
const GLOW_LOW := 1.6
const GLOW_PEAK := 4.0
const LIGHT_LOW := 0.6
const LIGHT_PEAK := 1.8
## The platform's top disc is this fraction of the arena radius (client.gd).
const TOP_FRACTION := 0.95
## (angle in degrees, distance from centre, size) of each rock near the rim,
## between the spawn points and the cracks.
const ROCKS := [
	[20.0, 8.2, 0.45], [72.0, 8.4, 0.35], [104.0, 8.1, 0.55], [134.0, 8.3, 0.4],
	[196.0, 8.2, 0.5], [252.0, 8.4, 0.38], [292.0, 8.1, 0.5], [338.0, 8.3, 0.42],
]

var _glow_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
## One entry per straight crack piece: [a, b, glow box, core box].
var _pieces: Array = []
## Rounded ends and joints: [point, disc].
var _joints: Array = []
var _rocks: Array = []  ## [distance + size, node]
var _lights: Array[OmniLight3D] = []
var _embers: CPUParticles3D
var _ember_radius := -1.0


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = BASALT
	edge.albedo_color = BASALT_EDGE

	_glow_mat = _emissive(LAVA_GLOW, GLOW_LOW)
	_core_mat = _emissive(LAVA_CORE, GLOW_LOW * 1.5)
	var hw := Rules.LAVA_CRACK_HALF_WIDTH

	for seg: Array in Lava.segments():
		var glow := _box(Vector3(1.0, 0.012, hw * 2.0), _glow_mat)
		var core := _box(Vector3(1.0, 0.012, hw * 0.45), _core_mat)
		_pieces.append([seg[0], seg[1], glow, core])
	for crack: Array in Rules.LAVA_CRACKS:
		for p: Vector2 in crack:
			var disc := MeshInstance3D.new()
			var m := CylinderMesh.new()
			m.top_radius = hw
			m.bottom_radius = hw
			m.height = 0.012
			m.radial_segments = 16
			m.material = _glow_mat
			disc.mesh = m
			disc.position = Vector3(p.x, 0.021, p.y)
			add_child(disc)
			_joints.append([p, disc])
		# A warm light over the middle of each crack.
		var mid: Vector2 = crack[crack.size() / 2]
		var light := OmniLight3D.new()
		light.light_color = Color("ff6a2a")
		light.omni_range = 3.5
		light.light_energy = LIGHT_LOW
		light.position = Vector3(mid.x, 0.6, mid.y)
		add_child(light)
		_lights.append(light)

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color("1e1a18")
	rock_mat.roughness = 1.0
	for r: Array in ROCKS:
		var ang := deg_to_rad(float(r[0]))
		var dist := float(r[1])
		var size := float(r[2])
		var rock := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 1.3
		sm.radial_segments = 7
		sm.rings = 4
		sm.material = rock_mat
		rock.mesh = sm
		rock.position = Vector3(cos(ang) * dist, size * 0.25, sin(ang) * dist)
		rock.rotation = Vector3(0.3 * sin(ang * 3.0), ang * 2.0, 0.25 * cos(ang * 5.0))
		rock.scale = Vector3(1.0, 0.8, 0.75)
		add_child(rock)
		_rocks.append([dist + size * 0.6, rock])

	# The lava sea far below the platform.
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	var sea_mat := _emissive(Color("6a1404"), 0.35)
	sea_mat.albedo_color = Color("140504")
	pm.material = sea_mat
	sea.mesh = pm
	sea.position = Vector3(0, -16.0, 0)
	add_child(sea)

	_embers = CPUParticles3D.new()
	_embers.amount = 70
	_embers.lifetime = 2.6
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_embers.direction = Vector3(0, 1, 0)
	_embers.spread = 25.0
	_embers.gravity = Vector3(0, 0.6, 0)
	_embers.initial_velocity_min = 0.3
	_embers.initial_velocity_max = 0.9
	_embers.scale_amount_min = 0.5
	_embers.scale_amount_max = 1.2
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.035
	ember_mesh.height = 0.07
	ember_mesh.radial_segments = 4
	ember_mesh.rings = 2
	ember_mesh.material = _emissive(Color("ff8a30"), 3.0)
	_embers.mesh = ember_mesh
	add_child(_embers)
	_update_shape(Rules.ARENA_RADIUS)


func update_view(_hazard: Hazard, fight_time: float, arena_radius: float, _delta: float) -> void:
	var p := Lava.pulse(fight_time)
	_glow_mat.emission_energy_multiplier = lerpf(GLOW_LOW, GLOW_PEAK, p)
	_core_mat.emission_energy_multiplier = lerpf(GLOW_LOW, GLOW_PEAK, p) * 1.5
	for light in _lights:
		light.light_energy = lerpf(LIGHT_LOW, LIGHT_PEAK, p)
	if absf(arena_radius - _ember_radius) > 0.05:
		_update_shape(arena_radius)


## A fighter stepped onto a crack: a puff of sparks there.
func on_event(ev: Dictionary) -> void:
	if ev.get("t") != "lava" or not is_inside_tree():
		return
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.amount = 18
	burst.lifetime = 0.7
	burst.direction = Vector3(0, 1, 0)
	burst.spread = 50.0
	burst.gravity = Vector3(0, -4.0, 0)
	burst.initial_velocity_min = 1.5
	burst.initial_velocity_max = 3.0
	burst.mesh = _embers.mesh
	burst.position = Vector3(float(ev.get("x", 0.0)), 0.1, float(ev.get("z", 0.0)))
	add_child(burst)
	burst.emitting = true
	get_tree().create_timer(1.5).timeout.connect(burst.queue_free)


## Clips the cracks, rocks and embers to the platform as sudden death shrinks it.
func _update_shape(arena_radius: float) -> void:
	_ember_radius = arena_radius
	var edge := arena_radius * TOP_FRACTION
	var hw := Rules.LAVA_CRACK_HALF_WIDTH
	for piece: Array in _pieces:
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var glow: MeshInstance3D = piece[2]
		var core: MeshInstance3D = piece[3]
		var span := _clip(a, b, edge - hw)
		glow.visible = not span.is_empty()
		core.visible = glow.visible
		if span.is_empty():
			continue
		var pa := a.lerp(b, span[0])
		var pb := a.lerp(b, span[1])
		_place(glow, pa, pb, 0.021)
		_place(core, pa, pb, 0.028)
	for j: Array in _joints:
		(j[1] as Node3D).visible = (j[0] as Vector2).length() + hw <= edge
	for r: Array in _rocks:
		(r[1] as Node3D).visible = float(r[0]) <= edge
	var points := PackedVector3Array()
	for piece: Array in _pieces:
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		for i in 6:
			var q := a.lerp(b, (float(i) + 0.5) / 6.0)
			if q.length() + hw <= edge:
				points.append(Vector3(q.x, 0.05, q.y))
	if points.is_empty():
		points.append(Vector3(0, -50, 0))  # nothing left to glow: embers out of sight
	_embers.emission_points = points


## The part of segment a-b inside a circle of this radius, as [t0, t1], or [].
func _clip(a: Vector2, b: Vector2, radius: float) -> Array:
	if radius <= 0.0:
		return []
	var d := b - a
	var qa := d.length_squared()
	var qb := 2.0 * a.dot(d)
	var qc := a.length_squared() - radius * radius
	var disc := qb * qb - 4.0 * qa * qc
	if disc < 0.0:
		return []
	var s := sqrt(disc)
	var t0 := maxf(0.0, (-qb - s) / (2.0 * qa))
	var t1 := minf(1.0, (-qb + s) / (2.0 * qa))
	if t1 - t0 < 0.001:
		return []
	return [t0, t1]


## Stretches a unit-long box along the ground from a to b.
func _place(box: MeshInstance3D, a: Vector2, b: Vector2, y: float) -> void:
	var d := b - a
	var mid := (a + b) * 0.5
	box.position = Vector3(mid.x, y, mid.y)
	box.rotation = Vector3(0, atan2(-d.y, d.x), 0)
	box.scale = Vector3(d.length(), 1.0, 1.0)


func _box(size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	add_child(mi)
	return mi


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.3)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
