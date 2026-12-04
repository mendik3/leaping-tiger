class_name ArenaDebris
extends Node3D
## Short-lived bits an arena view throws about (client only, look only):
## splinters, droplets, shards, sparks and flat rings that spread and fade.
## Add one as a child of a view and call burst() / ring(); it animates itself.

## Live bits: {"node", "vel", "spin", "age", "life", "g", "float"}.
var _bits: Array[Dictionary] = []
## Live rings: {"node", "mat", "age", "life", "from", "to", "color"}.
var _rings: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 5150


## count bits of mat thrown from `at`: mostly along dir (flat, may be zero for
## all round), speed and up are (min, max) ranges in m/s, life in seconds.
## shape: "box", "prism" or "sphere". floaty bits drift down like leaves or
## steam; the rest arc and land.
func burst(at: Vector3, dir: Vector2, count: int, mat: Material, size: Vector3, speed: Vector2,
		up: Vector2, life: Vector2, shape := "box", spread := 1.0, gravity := 14.0, floaty := false) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.ZERO
	for k in count:
		var m := MeshInstance3D.new()
		var s := size * rng.randf_range(0.7, 1.3)
		match shape:
			"sphere":
				var sm := SphereMesh.new()
				sm.radius = s.x
				sm.height = s.x * 2.0
				sm.radial_segments = 6
				sm.rings = 3
				sm.material = mat
				m.mesh = sm
			"prism":
				var pm := PrismMesh.new()
				pm.size = s
				pm.material = mat
				m.mesh = pm
			_:
				var bm := BoxMesh.new()
				bm.size = s
				bm.material = mat
				m.mesh = bm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = at
		m.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		add_child(m)
		var flat: Vector2
		if d == Vector2.ZERO:
			flat = Vector2.from_angle(rng.randf() * TAU)
		else:
			flat = (d + Vector2(-d.y, d.x) * rng.randf_range(-spread, spread)).normalized()
		var v := Vector3(flat.x, 0.0, flat.y) * rng.randf_range(speed.x, speed.y)
		v.y = rng.randf_range(up.x, up.y)
		var spin := Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9))
		_bits.append({"node": m, "vel": v, "spin": spin * (0.3 if floaty else 1.0), "age": 0.0,
			"life": rng.randf_range(life.x, life.y), "g": gravity, "float": floaty})


## A flat ring on the ground at `at` that grows from `from` to `to` metres and
## fades over life seconds.
func ring(at: Vector3, color: Color, from: float, to: float, life: float, glow := false) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		mat.emission_enabled = true
		mat.emission = Color(color, 1.0)
		mat.emission_energy_multiplier = 3.0
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	torus.material = mat
	var m := MeshInstance3D.new()
	m.mesh = torus
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	m.scale = Vector3(from, 0.15, from)
	add_child(m)
	_rings.append({"node": m, "mat": mat, "age": 0.0, "life": life, "from": from, "to": to, "color": color})


func _process(delta: float) -> void:
	for k in range(_bits.size() - 1, -1, -1):
		var e: Dictionary = _bits[k]
		var m: MeshInstance3D = e["node"]
		e["age"] = float(e["age"]) + delta
		var age := float(e["age"])
		var life := float(e["life"])
		if age >= life:
			m.queue_free()
			_bits.remove_at(k)
			continue
		var v: Vector3 = e["vel"]
		if bool(e["float"]):
			v.y = maxf(v.y - float(e["g"]) * delta, -0.9)
			v.x = lerpf(v.x, 0.0, delta * 1.5)
			v.z = lerpf(v.z, 0.0, delta * 1.5)
		else:
			v.y -= float(e["g"]) * delta
		var p := m.position + v * delta
		if p.y < 0.02 and not bool(e["float"]):
			p.y = 0.02
			v = Vector3(v.x * 0.3, -v.y * 0.25 if -v.y > 2.0 else 0.0, v.z * 0.3)
			e["spin"] = (e["spin"] as Vector3) * 0.3
		e["vel"] = v
		m.position = p
		m.rotation += (e["spin"] as Vector3) * delta
		var fade := clampf((age - life * 0.65) / (life * 0.35), 0.0, 1.0)
		m.scale = Vector3.ONE * maxf(1.0 - fade, 0.001)
	for k in range(_rings.size() - 1, -1, -1):
		var r: Dictionary = _rings[k]
		var m: MeshInstance3D = r["node"]
		r["age"] = float(r["age"]) + delta
		var u := float(r["age"]) / float(r["life"])
		if u >= 1.0:
			m.queue_free()
			_rings.remove_at(k)
			continue
		var size := lerpf(float(r["from"]), float(r["to"]), 1.0 - pow(1.0 - u, 3.0))
		m.scale = Vector3(size, 0.15, size)
		var c: Color = r["color"]
		(r["mat"] as StandardMaterial3D).albedo_color = Color(c, c.a * (1.0 - u))
