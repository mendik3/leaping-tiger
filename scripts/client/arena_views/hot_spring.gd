extends ArenaView
## Hot Spring look: warm stone platform, steam vents as rocky rings that bubble
## before a burst and throw up a white steam column, plus a small steaming pool
## and stone lanterns beyond the back rim. Vent timing comes from the same
## schedule the server uses (HotSpring.warning / steam), so it needs no sync.

const HotSpring := preload("res://scripts/shared/hazards/hot_spring.gd")

const ROCK_COUNT := 9
const BUBBLE_COUNT := 5
const COLUMN_HEIGHT := 5.0
const PUFF_TIME := 0.5

var _vents: Array[Node3D] = []
var _water: Array[MeshInstance3D] = []
var _water_mats: Array[StandardMaterial3D] = []
var _bubbles: Array = []  ## per vent: Array of MeshInstance3D
var _columns: Array[MeshInstance3D] = []
var _column_mats: Array[StandardMaterial3D] = []
var _puffs: Array[MeshInstance3D] = []
var _puff_mats: Array[StandardMaterial3D] = []
var _puff_age: Array[float] = []
var _wisps: Array[MeshInstance3D] = []
var _time := 0.0

var _water_cold := Color("2f6f78")
var _water_hot := Color("bfeff0")


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("b59a7e")
	edge.albedo_color = Color("6d5d50")
	var rock := _mat(Color("5a4f48"))
	var rock_light := _mat(Color("7a6c60"))
	for i in HotSpring.vent_count():
		_build_vent(i, rock, rock_light)
	_build_pool(Vector3(-3.0, 0.0, -11.0), rock, rock_light)
	_build_lantern(Vector3(4.2, 0.0, -9.9))
	_build_lantern(Vector3(-7.6, 0.0, -7.4))


func update_view(_hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	for i in _vents.size():
		var v := _vents[i]
		var flat := Vector2(v.position.x, v.position.z).length()
		v.visible = flat + Rules.VENT_RADIUS * 0.5 <= arena_radius
		if not v.visible:
			continue
		var warn := HotSpring.warning(i, fight_time)
		var steam := HotSpring.steam(i, fight_time)
		# Bubbling: the water heats up and pulses faster as the burst nears.
		var heat := 0.0
		var pulse := 1.0
		if warn >= 0.0:
			heat = 0.4 + 0.6 * warn
			pulse = 1.0 + 0.12 * sin(_time * (14.0 + 16.0 * warn)) * (0.5 + warn)
		elif steam >= 0.0:
			heat = 1.0 - steam
		var wm := _water_mats[i]
		wm.albedo_color = _water_cold.lerp(_water_hot, heat)
		wm.emission = Color("fff1d8") * heat
		_water[i].scale = Vector3(pulse, 1.0, pulse)
		var bubbles: Array = _bubbles[i]
		for b in bubbles.size():
			var m: MeshInstance3D = bubbles[b]
			m.visible = warn >= 0.0
			if m.visible:
				var ph := fposmod(_time * (2.0 + 2.5 * warn) + float(b) * 0.37, 1.0)
				var ang := TAU * float(b) / float(bubbles.size()) + float(i)
				var r := Rules.VENT_RADIUS * 0.45 * (0.3 + 0.7 * fposmod(float(b) * 0.61, 1.0))
				m.position = Vector3(cos(ang) * r, 0.05 + ph * 0.35 * (0.5 + warn), sin(ang) * r)
				var s := 0.6 + 0.8 * sin(ph * PI)
				m.scale = Vector3.ONE * s * (0.7 + warn)
		# Burst: a white column that shoots up and thins out.
		var col := _columns[i]
		col.visible = steam >= 0.0
		if col.visible:
			var rise := minf(1.0, steam * 4.0)
			col.scale = Vector3(1.0 + 0.4 * steam, COLUMN_HEIGHT * rise, 1.0 + 0.4 * steam)
			col.position.y = COLUMN_HEIGHT * rise * 0.5
			_column_mats[i].albedo_color.a = 0.85 * (1.0 - steam * steam)
		# Ground puff ring from the server's burst event.
		if _puff_age[i] >= 0.0:
			_puff_age[i] += delta
			var k := _puff_age[i] / PUFF_TIME
			if k >= 1.0:
				_puff_age[i] = -1.0
				_puffs[i].visible = false
			else:
				_puffs[i].visible = true
				var pr := 1.0 + 1.2 * k
				_puffs[i].scale = Vector3(pr, 1.0, pr)
				_puff_mats[i].albedo_color.a = 0.7 * (1.0 - k)
	# The decorative pool steams gently all the time.
	for w in _wisps.size():
		var ph := fposmod(_time * 0.35 + float(w) / float(_wisps.size()), 1.0)
		var m := _wisps[w]
		var base: Vector3 = m.get_meta("base")
		m.position = base + Vector3(sin(_time + w) * 0.15, ph * 2.2, 0.0)
		m.scale = Vector3.ONE * (0.4 + ph * 0.9)
		(m.material_override as StandardMaterial3D).albedo_color.a = 0.45 * sin(ph * PI)


func on_event(ev: Dictionary) -> void:
	if ev.get("t") != "vent":
		return
	var i := int(ev.get("i", -1))
	if i >= 0 and i < _puff_age.size():
		_puff_age[i] = 0.0


func _build_vent(i: int, rock: StandardMaterial3D, rock_light: StandardMaterial3D) -> void:
	var v := Node3D.new()
	v.position = HotSpring.vent_pos(i)
	add_child(v)
	_vents.append(v)
	# Rocky ring right on the vent's edge: what you see is what launches you.
	for k in ROCK_COUNT:
		var ang := TAU * float(k) / ROCK_COUNT + float(i) * 0.4
		var jitter := fposmod(float(k * 7 + i * 3) * 0.318, 1.0)
		var s := SphereMesh.new()
		s.radius = 0.22 + 0.08 * jitter
		s.height = s.radius * 1.3
		s.radial_segments = 8
		s.rings = 4
		_add(v, s, rock if k % 2 == 0 else rock_light,
			Vector3(cos(ang) * Rules.VENT_RADIUS, 0.1, sin(ang) * Rules.VENT_RADIUS),
			Vector3(1.0 + jitter * 0.4, 1.0, 1.0))
	# Dark mouth and hot water inside the ring.
	var mouth := CylinderMesh.new()
	mouth.top_radius = Rules.VENT_RADIUS * 0.95
	mouth.bottom_radius = Rules.VENT_RADIUS * 0.95
	mouth.height = 0.03
	mouth.radial_segments = 24
	_add(v, mouth, _mat(Color("3b332e")), Vector3(0, 0.025, 0))
	var water := CylinderMesh.new()
	water.top_radius = Rules.VENT_RADIUS * 0.7
	water.bottom_radius = Rules.VENT_RADIUS * 0.7
	water.height = 0.03
	water.radial_segments = 24
	var wm := _mat(_water_cold)
	wm.emission_enabled = true
	wm.emission = Color.BLACK
	_water_mats.append(wm)
	_water.append(_add(v, water, wm, Vector3(0, 0.04, 0)))
	var bubble_mat := _mat(Color("e6fbff"))
	bubble_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bubbles: Array = []
	for b in BUBBLE_COUNT:
		var bs := SphereMesh.new()
		bs.radius = 0.09
		bs.height = 0.18
		bs.radial_segments = 8
		bs.rings = 4
		var m := _add(v, bs, bubble_mat, Vector3.ZERO)
		m.visible = false
		bubbles.append(m)
	_bubbles.append(bubbles)
	# Steam column: a unit-height tapered cylinder, scaled up on a burst.
	var col := CylinderMesh.new()
	col.top_radius = Rules.VENT_RADIUS * 0.95
	col.bottom_radius = Rules.VENT_RADIUS * 0.55
	col.height = 1.0
	col.radial_segments = 16
	var cm := _fade_mat(Color(1, 1, 1, 0.85))
	_column_mats.append(cm)
	var cmi := _add(v, col, cm, Vector3.ZERO)
	cmi.visible = false
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_columns.append(cmi)
	var puff := TorusMesh.new()
	puff.inner_radius = Rules.VENT_RADIUS * 0.8
	puff.outer_radius = Rules.VENT_RADIUS * 1.1
	var pm := _fade_mat(Color(1, 1, 1, 0.7))
	_puff_mats.append(pm)
	var pmi := _add(v, puff, pm, Vector3(0, 0.15, 0))
	pmi.visible = false
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.append(pmi)
	_puff_age.append(-1.0)


## A little hot pool on a rock ledge past the back rim, steaming lazily.
func _build_pool(at: Vector3, rock: StandardMaterial3D, rock_light: StandardMaterial3D) -> void:
	var ledge := CylinderMesh.new()
	ledge.top_radius = 2.0
	ledge.bottom_radius = 1.4
	ledge.height = 0.9
	ledge.radial_segments = 14
	_add(self, ledge, rock, at + Vector3(0, -0.5, 0))
	var pool := CylinderMesh.new()
	pool.top_radius = 1.45
	pool.bottom_radius = 1.45
	pool.height = 0.04
	pool.radial_segments = 24
	var water := _mat(Color("6fc3c4"))
	water.emission_enabled = true
	water.emission = Color("1d4a4c")
	_add(self, pool, water, at + Vector3(0, -0.03, 0))
	for k in 7:
		var ang := TAU * float(k) / 7.0
		var s := SphereMesh.new()
		s.radius = 0.32
		s.height = 0.4
		s.radial_segments = 8
		s.rings = 4
		_add(self, s, rock_light if k % 2 == 0 else rock, at + Vector3(cos(ang) * 1.65, 0.02, sin(ang) * 1.65))
	for w in 4:
		var ws := SphereMesh.new()
		ws.radius = 0.35
		ws.height = 0.7
		ws.radial_segments = 8
		ws.rings = 4
		var m := _add(self, ws, _fade_mat(Color(1, 1, 1, 0.4)), at)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.set_meta("base", at + Vector3(-0.6 + 0.4 * w, 0.1, 0.3 * sin(w * 2.0)))
		_wisps.append(m)


## A stone lantern (toro) with a warm glowing light box.
func _build_lantern(at: Vector3) -> void:
	var stone := _mat(Color("8d8178"))
	var base := CylinderMesh.new()
	base.top_radius = 0.6
	base.bottom_radius = 0.4
	base.height = 0.6
	base.radial_segments = 10
	_add(self, base, _mat(Color("5a4f48")), at + Vector3(0, -0.3, 0))
	var post := CylinderMesh.new()
	post.top_radius = 0.12
	post.bottom_radius = 0.16
	post.height = 0.9
	_add(self, post, stone, at + Vector3(0, 0.45, 0))
	var light := BoxMesh.new()
	light.size = Vector3(0.45, 0.4, 0.45)
	var glow := _mat(Color("ffcf7a"))
	glow.emission_enabled = true
	glow.emission = Color("ffb347")
	glow.emission_energy_multiplier = 1.6
	_add(self, light, glow, at + Vector3(0, 1.1, 0))
	var roof := CylinderMesh.new()
	roof.top_radius = 0.05
	roof.bottom_radius = 0.5
	roof.height = 0.3
	roof.radial_segments = 6
	_add(self, roof, stone, at + Vector3(0, 1.45, 0))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffb347")
	lamp.light_energy = 1.2
	lamp.omni_range = 3.5
	lamp.position = at + Vector3(0, 1.1, 0)
	add_child(lamp)


func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = scl
	parent.add_child(m)
	return m


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _fade_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
