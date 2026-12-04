class_name PuddleFx
extends Node3D
## The rain puddles of Elephant's Monsoon Trumpet (client only, look only),
## drawn from the snapshot's "pd" list (Hazard.puddles): a pool of rain water
## on the floor with rings rippling out from raindrops, a shower falling into
## it as it lands, and a shine that shrinks away as it dries up.

const FLOOR_Y := 0.05
const WATER := Color(0.42, 0.68, 0.92, 0.55)
const SHINE := Color(0.85, 0.95, 1.0, 0.7)
const RIPPLES := 5
const SHOWER := 0.9  ## seconds of rain falling into a new puddle

## key (from its spot and drying time) -> {"node", "pool", "rings", "rain", "r", "age", "ends"}
var _pools: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


## Every frame: the puddles of the latest snapshot, at fight time `now`.
func update(pd: Array, now: float, delta: float) -> void:
	var listed := {}
	for p: Array in pd:
		var key := "%.2f,%.2f,%.2f" % [float(p[0]), float(p[1]), float(p[3])]
		listed[key] = true
		if not _pools.has(key):
			_pools[key] = _make(Vector3(float(p[0]), FLOOR_Y, float(p[1])), float(p[2]), float(p[3]))
	for key: String in _pools.keys():
		var e: Dictionary = _pools[key]
		if not listed.has(key):
			(e["node"] as Node3D).queue_free()
			_pools.erase(key)
			continue
		_animate(e, now, delta)


func clear() -> void:
	for key: String in _pools:
		(_pools[key] as Dictionary)["node"].queue_free()
	_pools.clear()


func _make(at: Vector3, r: float, ends: float) -> Dictionary:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	var pool := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 40
	pool.mesh = disc
	pool.material_override = _mat(WATER)
	node.add_child(pool)
	var shine := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 40
	shine.mesh = torus
	shine.material_override = _mat(SHINE)
	shine.scale = Vector3(1, 0.02, 1)
	node.add_child(shine)
	var rings: Array[Dictionary] = []
	for i in RIPPLES:
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.9
		t.outer_radius = 1.0
		t.rings = 24
		ring.mesh = t
		ring.material_override = _mat(SHINE)
		node.add_child(ring)
		rings.append({"node": ring, "at": Vector2.ZERO, "age": -float(i) * 0.25})
	var rain := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var drop := BoxMesh.new()
	drop.size = Vector3(0.03, 0.4, 0.03)
	mm.mesh = drop
	mm.instance_count = 40
	rain.multimesh = mm
	rain.material_override = _mat(Color(SHINE, 0.8))
	node.add_child(rain)
	var seeds := PackedVector3Array()
	for i in mm.instance_count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r
		seeds.append(Vector3(cos(a) * d, _rng.randf(), sin(a) * d))
	return {"node": node, "pool": pool, "shine": shine, "rings": rings, "rain": rain, "seeds": seeds,
		"r": r, "age": 0.0, "ends": ends}


func _animate(e: Dictionary, now: float, delta: float) -> void:
	e["age"] = float(e["age"]) + delta
	var age := float(e["age"])
	var r := float(e["r"])
	var left := float(e["ends"]) - now
	# Spreads out as it lands, shrinks a little and fades in its last second.
	var dry := clampf(left, 0.0, 1.0)
	var size := r * ease(clampf(age / 0.35, 0.0, 1.0), 0.4) * lerpf(0.7, 1.0, dry)
	var pool := e["pool"] as MeshInstance3D
	pool.scale = Vector3(size, 1.0, size)
	(pool.material_override as StandardMaterial3D).albedo_color.a = WATER.a * dry
	var shine := e["shine"] as MeshInstance3D
	shine.scale = Vector3(size, 0.02, size)
	(shine.material_override as StandardMaterial3D).albedo_color.a = SHINE.a * dry * (0.6 + 0.4 * sin(age * 3.0))
	# Raindrop rings: each grows from a random spot in the pool, then starts again.
	for ring: Dictionary in e["rings"]:
		var node := ring["node"] as MeshInstance3D
		ring["age"] = float(ring["age"]) + delta
		var t := float(ring["age"])
		if t < 0.0:
			node.visible = false
			continue
		if t > 0.8:
			var a := _rng.randf() * TAU
			ring["at"] = Vector2(cos(a), sin(a)) * sqrt(_rng.randf()) * size * 0.8
			ring["age"] = 0.0
			t = 0.0
		node.visible = true
		var u := t / 0.8
		var rr := lerpf(0.05, 0.55, ease(u, 0.5))
		var at: Vector2 = ring["at"]
		node.position = Vector3(at.x, 0.01, at.y)
		node.scale = Vector3(rr, 0.02, rr)
		(node.material_override as StandardMaterial3D).albedo_color.a = SHINE.a * (1.0 - u) * dry
	# The shower that brought it, falling in for its first moments.
	var rain := e["rain"] as MultiMeshInstance3D
	rain.visible = age < SHOWER
	if rain.visible:
		var mm := rain.multimesh
		var seeds: PackedVector3Array = e["seeds"]
		for i in seeds.size():
			var sd := seeds[i]
			var y := fposmod(sd.y * 3.0 - age * 9.0, 3.0)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(sd.x, y, sd.z)))
		(rain.material_override as StandardMaterial3D).albedo_color.a = 0.8 * (1.0 - smoothstep(0.6, 1.0, age / SHOWER))


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
