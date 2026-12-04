extends ArenaView
## Hot Spring: warm stone, steaming pools, and vents that bubble, hiss and
## then blast a column of steam. Everything is driven by the same pure
## schedule the server uses (hazards/hot_spring.gd), from the fight_time each
## frame gets, so the vents need no hazard sync. The wooden buckets do: they
## are drawn from the synced LooseProps (PropsView), slopping water when
## struck and splashing down off the edge.

const HotSpring := preload("res://scripts/shared/hazards/hot_spring.gd")

const STONE := Color("b39a80")
const STONE_EDGE := Color("7d6857")
const RIM := Color("6b6058")
const WATER := Color("3fa9b5")
const WATER_HOT := Color("d9f2ee")
const GLOW := Color(1.0, 0.55, 0.2)
const STEAM_HEIGHT := 4.5
## How long steam takes to shoot up, and to fade after the eruption ends.
const STEAM_RISE := 0.15
const STEAM_FADE := 0.8
const BUBBLES := 7
const PUFFS := 8
const LAYERS := 3

var _vents: Array[Dictionary] = []  ## per vent: its nodes and materials
var _rocks: Array[Node3D] = []
var _time := 0.0
var _buckets: PropsView
var _debris: ArenaDebris
var _water_drop: StandardMaterial3D

const BUCKET_HEIGHT := 0.5


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = STONE
	edge.albedo_color = STONE_EDGE
	for i in Rules.HS_VENTS.size():
		_vents.append(_make_vent(i))
	_make_rocks()
	_make_buckets()
	_bake_floor(top)
	_bake_floor_art(Color(1, 1, 1, 1), func(tex: Texture2D) -> void:
		top.roughness = 1.0
		top.roughness_texture = tex
		top.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED, _paint_wet)


## Floor art: stone slabs laid in rings round the middle pool, and a border
## of carved cloud scrolls (xiangyun), the steam's own sign, near the rim.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 4401
	var joint := art.ink(Color("6b5848"), 0.32)
	var course := 1.2
	var r := Rules.HS_VENT_RADIUS * 1.1
	while r < FloorArt.SPAN * 0.5:
		var n := maxi(6, int(TAU * (r + course * 0.5) / 1.4))
		var off := art.rng.randf() * TAU
		for i in n:
			var a0 := off + TAU * float(i) / n
			var a1 := off + TAU * float(i + 1) / n
			var slab := PackedVector2Array()
			for k in 9:
				var a := lerpf(a0, a1, float(k) / 8.0)
				slab.append(art.px(Vector2(cos(a), sin(a)) * r))
			for k in 9:
				var a := lerpf(a1, a0, float(k) / 8.0)
				slab.append(art.px(Vector2(cos(a), sin(a)) * (r + course)))
			var tone := Color("cdb59a") if art.rng.randf() < 0.5 else Color("8f7a66")
			art.draw_colored_polygon(slab, art.ink(tone, art.rng.randf_range(0.1, 0.3)))
			var d := Vector2(cos(a0), sin(a0))
			art.draw_line(art.px(d * r), art.px(d * (r + course)), joint, art.m(0.035))
		art.ring(Vector2.ZERO, r, 0.035, joint)
		r += course
	# Each slab's own grain: speckle and a few hairline cracks.
	art.rng.seed = 4409
	art.speckle(Vector2.ZERO, 8.7, 5000, 0.012, [art.ink(Color("6f5c4c"), 0.35), art.ink(Color("e0cfb6"), 0.35)])
	for i in 40:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * art.rng.randf_range(1.5, 8.3)
		art.crack(p, art.rng.randf() * TAU, art.rng.randf_range(0.25, 0.6), 0.018, art.ink(Color("5e4c3e"), 0.4), 1)
	# Mineral bloom round every vent: pale rings of crust the steam leaves.
	for v: Vector2 in Rules.HS_VENTS:
		for k in 4:
			art.ring(v, Rules.HS_VENT_RADIUS + 0.15 + 0.22 * k + art.rng.randf_range(-0.04, 0.04), 0.06 - 0.01 * k,
				Color(Color("efe6d2"), 0.32 - 0.06 * k))
		art.soft_spot(v, Rules.HS_VENT_RADIUS + 1.1, Color(Color("e8dccb"), 0.22))
		# Green-teal algae where the warm water runs off.
		for k in 10:
			var a := art.rng.randf() * TAU
			art.blob(v + Vector2.from_angle(a) * (Rules.HS_VENT_RADIUS + art.rng.randf_range(0.1, 0.8)),
				art.rng.randf_range(0.08, 0.22), art.ink(Color("4f7f62"), art.rng.randf_range(0.25, 0.4)), 0.35)
	# Puddles in the hollows, each with the pale sky caught in it (and glossy:
	# see _paint_wet).
	for pd: Array in _puddles():
		var c: Vector2 = pd[0]
		var pr: float = pd[1]
		var turn: float = pd[2]
		art.rng.seed = int(pd[3])
		art.blob(c, pr * 1.12, art.ink(Color("5e4c40"), 0.45), 0.3, 0.6, turn)
		art.rng.seed = int(pd[3])
		art.blob(c, pr, art.ink(Color("6f8a90"), 0.6), 0.3, 0.6, turn)
		art.draw_line(art.px(c + Vector2(-pr * 0.5, -pr * 0.18)), art.px(c + Vector2(pr * 0.25, -pr * 0.3)),
			Color(Color("e6f2f2"), 0.45), art.m(0.04), true)
	var carve := art.ink(Color("6e5a49"), 0.42)
	for i in 8:
		var a := TAU * (float(i) + 0.5) / 8.0
		var c := Vector2(cos(a), sin(a)) * 7.55
		art.cloud(c, 1.1, 0.09, carve, a + PI / 2.0, i % 2 == 1)
	art.worn(Color("6f5c4c"), 0.18, 1.5, 71)
	art.worn(Color("4a3f36"), 0.16, 0.7, 73)  # damp, darker patches
	art.worn(Color("d8c6ae"), 0.14, 0.6, 72)


## Puddles on the slabs: [centre, radius, turn, outline seed], clear of the vents.
func _puddles() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417
	var out: Array = []
	for i in 16:
		var c := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.6, 8.0)
		var r := rng.randf_range(0.25, 0.55)
		var turn := rng.randf() * TAU
		var seed_p := rng.randi()
		var clear := true
		for v: Vector2 in Rules.HS_VENTS:
			clear = clear and c.distance_to(v) > Rules.HS_VENT_RADIUS + 0.4
		if clear:
			out.append([c, r, turn, seed_p])
	return out


## The slabs' roughness: wet (glossy, dark) in the puddles and round the
## vents, damp in patches, dry elsewhere.
func _paint_wet(art: FloorArt) -> void:
	art.draw_rect(Rect2(0, 0, FloorArt.SIZE, FloorArt.SIZE), Color(0.85, 0.85, 0.85))
	art.worn(Color(0.45, 0.45, 0.45), 0.5, 0.9, 74)
	for v: Vector2 in Rules.HS_VENTS:
		art.soft_spot(v, Rules.HS_VENT_RADIUS + 1.0, Color(0.2, 0.2, 0.2, 0.7))
	for pd: Array in _puddles():
		art.rng.seed = int(pd[3])
		art.blob(pd[0], float(pd[1]), Color(0.06, 0.06, 0.06), 0.3, 0.6, float(pd[2]))


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	for i in _vents.size():
		_update_vent(i, fight_time, arena_radius, delta)
	for r in _rocks:
		r.visible = Vector2(r.position.x, r.position.z).length() < arena_radius
	_buckets.update(hazard.get("buckets") as LooseProps, delta)


func on_event(ev: Dictionary) -> void:
	_buckets.react(ev)
	if str(ev.get("k", "")) == "bucket":
		var i := int(ev["i"])
		var at := _buckets.shown(i)
		match String(ev["t"]):
			"prop_kick", "prop_hit", "prop_bump":
				# Water slops out of it.
				_debris.burst(at + Vector3(0, 0.3, 0), Vector2(float(ev.get("dx", 0.0)), float(ev.get("dz", 0.0))),
					10, _water_drop, Vector3(0.05, 0.05, 0.05), Vector2(1.0, 3.5), Vector2(2.0, 4.5), Vector2(0.5, 0.8), "sphere")
			"prop_pop":
				_debris.burst(at + Vector3(0, 0.2, 0), Vector2.ZERO, 16, _water_drop, Vector3(0.05, 0.05, 0.05),
					Vector2(0.5, 2.0), Vector2(4.0, 8.0), Vector2(0.6, 1.0), "sphere")
			"prop_fall":
				_debris.burst(at, Vector2(float(ev.get("vx", 0.0)), float(ev.get("vz", 0.0))), 8, _water_drop,
					Vector3(0.05, 0.05, 0.05), Vector2(1.0, 3.0), Vector2(1.0, 3.0), Vector2(0.5, 0.8), "sphere")
	if String(ev["t"]) == "steam_lift":
		var v := int(ev["v"])
		if v >= 0 and v < _vents.size():
			_vents[v]["flash"] = 1.0


# --- building -------------------------------------------------------------

func _mat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _mesh(mesh: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _make_buckets() -> void:
	var wood := _mat(Color("a8743f"))
	var wood_dark := _mat(Color("7a5130"))
	var band := _mat(Color("3a3a3e"))
	band.metallic = 0.6
	band.roughness = 0.4
	var water := _mat(WATER.lightened(0.15))
	_water_drop = _mat(Color(WATER_HOT, 0.9))
	_debris = ArenaDebris.new()
	add_child(_debris)
	_buckets = PropsView.new()
	_buckets.motion = "tumble"
	_buckets.radius = Rules.HS_BUCKET_RADIUS
	_buckets.lift = BUCKET_HEIGHT * 0.5
	_buckets.kind = "bucket"
	_buckets.view = self
	_buckets.debris = _debris
	_buckets.chip_mat = wood
	_buckets.chip_size = Vector3(0.03, 0.12, 0.03)
	_buckets.kick_sound = ["hit_2", -3.0, 0.75]
	_buckets.hit_sound = ["impact_thud", -1.0, 1.6]
	_buckets.fall_sound = ["edge_crumble", -10.0, 1.8]
	add_child(_buckets)
	_buckets.wake_glyph = "福"  # its rune when awakened (AwakenMark)
	_buckets.setup(Rules.HS_BUCKET_SPOTS.size(), Rules.HS_BUCKET_SPOTS, func(i: int) -> Node3D:
		var b := Node3D.new()
		b.rotation.y = float(i) * 1.7
		var r := Rules.HS_BUCKET_RADIUS
		var body := CylinderMesh.new()
		body.top_radius = r
		body.bottom_radius = r * 0.82
		body.height = BUCKET_HEIGHT
		body.radial_segments = 14
		body.rings = 1
		var shell := _mesh(body, wood, b)
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Staves: darker vertical strips round the outside.
		for k in 7:
			var a := TAU * float(k) / 7.0
			var stave := BoxMesh.new()
			stave.size = Vector3(0.035, BUCKET_HEIGHT * 0.96, 0.02)
			var sm := _mesh(stave, wood_dark, b, Vector3(cos(a), 0.0, sin(a)) * r * 0.92)
			sm.rotation.y = -a + PI / 2.0
			sm.rotation.z = 0.08
		for y in [-0.14, 0.14]:
			var hoop := CylinderMesh.new()
			hoop.top_radius = r * (0.95 if y > 0.0 else 0.88) + 0.015
			hoop.bottom_radius = hoop.top_radius
			hoop.height = 0.05
			hoop.radial_segments = 14
			hoop.rings = 1
			_mesh(hoop, band, b, Vector3(0, y, 0))
		var surface := CylinderMesh.new()
		surface.top_radius = r * 0.9
		surface.bottom_radius = r * 0.9
		surface.height = 0.02
		surface.radial_segments = 14
		_mesh(surface, water, b, Vector3(0, BUCKET_HEIGHT * 0.5 - 0.06, 0))
		# A rope handle arching over the top.
		var handle := TorusMesh.new()
		handle.inner_radius = r * 0.85
		handle.outer_radius = r * 0.85 + 0.03
		handle.rings = 16
		var hm := _mesh(handle, band, b, Vector3(0, BUCKET_HEIGHT * 0.5, 0))
		hm.rotation.x = PI / 2.0
		hm.scale = Vector3(1.0, 1.0, 0.6)
		return b)


func _make_vent(i: int) -> Dictionary:
	var c: Vector2 = Rules.HS_VENTS[i]
	var r := Rules.HS_VENT_RADIUS
	var root := Node3D.new()
	root.position = Vector3(c.x, 0.0, c.y)
	add_child(root)

	var pool := CylinderMesh.new()
	pool.top_radius = r * 0.92
	pool.bottom_radius = r * 0.92
	pool.height = 0.03
	pool.radial_segments = 32
	var water := _mat(WATER)
	water.emission_enabled = true
	water.emission = WATER * 0.3
	water.roughness = 0.1
	_mesh(pool, water, root, Vector3(0, 0.02, 0))

	var ring := TorusMesh.new()
	ring.inner_radius = r * 0.88
	ring.outer_radius = r * 1.08
	ring.rings = 32
	var rim := _mat(RIM)
	rim.emission_enabled = true
	rim.emission = Color.BLACK
	var rim_node := _mesh(ring, rim, root, Vector3(0, 0.04, 0))
	rim_node.scale = Vector3(1.0, 0.6, 1.0)

	var vent_hole := CylinderMesh.new()
	vent_hole.top_radius = r * 0.25
	vent_hole.bottom_radius = r * 0.25
	vent_hole.height = 0.035
	_mesh(vent_hole, _mat(Color("2b2622")), root, Vector3(0, 0.025, 0))

	var bubble_mat := _mat(Color(0.95, 1.0, 1.0, 0.85))
	var bubbles: Array[MeshInstance3D] = []
	for k in BUBBLES:
		var s := SphereMesh.new()
		s.radius = 0.07 + 0.03 * float(k % 3)
		s.height = s.radius * 2.0
		var ang := TAU * float(k) / BUBBLES + 0.7 * i
		var d := r * (0.25 + 0.55 * fmod(0.37 * float(k * 7 + i), 1.0))
		bubbles.append(_mesh(s, bubble_mat, root, Vector3(cos(ang) * d, 0.04, sin(ang) * d)))

	var steam_mat := _mat(Color(1, 1, 1, 0.0), true)
	steam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var layers: Array[MeshInstance3D] = []
	for k in LAYERS:
		var col := CylinderMesh.new()
		col.top_radius = r * (0.95 + 0.25 * k)
		col.bottom_radius = r * (0.45 + 0.15 * k)
		col.height = 1.0
		col.radial_segments = 20
		col.cap_top = false
		col.cap_bottom = false
		var layer := _mesh(col, steam_mat, root)
		layer.visible = false
		layers.append(layer)

	var puff_mat := _mat(Color(1, 1, 1, 0.0), true)
	var puffs: Array[MeshInstance3D] = []
	for k in PUFFS:
		var s := SphereMesh.new()
		s.radius = 0.35 + 0.1 * float(k % 3)
		s.height = s.radius * 2.0
		var p := _mesh(s, puff_mat, root)
		p.visible = false
		puffs.append(p)

	return {"root": root, "water": water, "rim": rim, "bubbles": bubbles,
		"steam": steam_mat, "layers": layers, "puff": puff_mat, "puffs": puffs, "flash": 0.0}


## Loose stones on the rim band (not on the fighting floor, since they are not
## solid), hidden as sudden death crumbles the edge away.
func _make_rocks() -> void:
	var mat := _mat(RIM)
	for k in 9:
		var ang := TAU * float(k) / 9.0 + 0.3
		var d := Rules.ARENA_RADIUS * 0.97
		var s := SphereMesh.new()
		s.radius = 0.2 + 0.08 * float(k % 3)
		s.height = s.radius * 1.2
		var rock := _mesh(s, mat, self, Vector3(cos(ang) * d, 0.05, sin(ang) * d))
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_rocks.append(rock)


# --- per frame ------------------------------------------------------------

func _update_vent(i: int, fight_time: float, arena_radius: float, delta: float) -> void:
	var v: Dictionary = _vents[i]
	var root: Node3D = v["root"]
	root.visible = HotSpring.vent_active(i, arena_radius)
	if not root.visible:
		return
	var warn := HotSpring.warning(i, fight_time)
	var since := HotSpring.since_eruption(i, fight_time)
	var flash := maxf(0.0, float(v["flash"]) - delta * 3.0)
	v["flash"] = flash

	# Warning: the pool whitens, the rim glows, bubbles boil harder and harder.
	var heat := maxf(warn, 0.0)
	var erupting := since >= 0.0 and since < Rules.HS_ERUPT
	if erupting:
		heat = 1.0
	var water: StandardMaterial3D = v["water"]
	water.albedo_color = WATER.lerp(WATER_HOT, heat * 0.8)
	var rim: StandardMaterial3D = v["rim"]
	var pulse := 0.5 + 0.5 * sin(_time * (10.0 + 20.0 * heat))
	rim.emission = GLOW * (heat * (0.6 + 0.8 * pulse) + flash * 2.0)

	var bubbles: Array[MeshInstance3D] = v["bubbles"]
	for k in bubbles.size():
		var b := bubbles[k]
		var boil := heat if warn >= 0.0 or erupting else 0.12  # a lazy simmer otherwise
		var ph := fmod(_time * (1.2 + 4.0 * boil) + float(k) * 0.37, 1.0)
		b.visible = boil > 0.0
		b.position.y = 0.04 + ph * (0.08 + 0.35 * boil)
		b.scale = Vector3.ONE * (0.4 + 0.9 * boil) * (1.0 - ph * 0.6)

	# Eruption: the column shoots up, holds, then thins out and fades.
	var alpha := 0.0
	var height := 0.0
	var after := since - Rules.HS_ERUPT
	if since >= 0.0 and after < STEAM_FADE:
		height = STEAM_HEIGHT * clampf(since / STEAM_RISE, 0.0, 1.0)
		alpha = 0.55 if after < 0.0 else 0.55 * (1.0 - after / STEAM_FADE)
		if after > 0.0:
			height += after * 2.0
	var steam: StandardMaterial3D = v["steam"]
	steam.albedo_color.a = alpha
	var layers: Array[MeshInstance3D] = v["layers"]
	for k in layers.size():
		var layer := layers[k]
		layer.visible = alpha > 0.01
		var h := height * (1.0 - 0.18 * k)
		var wob := 1.0 + 0.08 * sin(_time * 14.0 + k * 2.0)
		layer.scale = Vector3(wob, maxf(h, 0.01), wob)
		layer.position.y = h * 0.5

	var puff: StandardMaterial3D = v["puff"]
	puff.albedo_color.a = alpha * 0.8
	var puffs: Array[MeshInstance3D] = v["puffs"]
	for k in puffs.size():
		var p := puffs[k]
		p.visible = alpha > 0.01
		if not p.visible:
			continue
		var ph := fmod(maxf(since, 0.0) * 1.6 + float(k) / PUFFS, 1.0)
		var ang := float(k) * 2.4 + _time * 0.8
		var spread := Rules.HS_VENT_RADIUS * (0.3 + 0.7 * ph)
		p.position = Vector3(cos(ang) * spread, 0.3 + ph * height, sin(ang) * spread)
		p.scale = Vector3.ONE * (0.6 + 1.2 * ph)


## Backdrop: a hazy rose dawn, thick with warm vapour.
func backdrop_palette() -> Dictionary:
	return {
		"sky_horizon": Color("f2bfa8"),
		"haze": Color("a68f8c"),
		"mist": Color("f6ecee"),
		"mist_shade": Color("b5a2a8"),
	}


## Backdrop props: hot pools on crags among the bamboo, each sending up a
## slow column of steam, and more steam rising out of the forest below.
func build_backdrop(bd: Backdrop) -> void:
	var water := bd.mat(WATER)
	var rim := bd.mat(RIM)
	var steam := bd.plume(Color(1, 1, 1, 0.75), 1.6)
	var spots: Array[Vector3] = [Vector3(-32, -16, -28), Vector3(40, -20, -18), Vector3(-48, -25, 10), Vector3(18, -26, -46)]
	for spot in spots:
		var top := bd.crag(spot, 3.6)
		bd.part(top, bd.cyl(1.9, 1.9, 0.1, 16), rim, Vector3(0, 0.05, 0))
		bd.part(top, bd.cyl(1.6, 1.6, 0.1, 16), water, Vector3(0, 0.1, 0))
		bd.bamboo(top, Vector3(-2.4, 0, 1.6), 4, 5.0, 0.6)
		bd.bamboo(top, Vector3(2.2, 0, -1.8), 3, 4.0, 0.5)
		bd.particles(Vector3(0, 0.4, 0), 30, 9.0, steam, 4.5, Color(0.96, 0.94, 0.97), false, top)
	var deep_steam := bd.plume(Color(1, 1, 1, 0.6), 2.5, 1.6)
	for at: Vector3 in [Vector3(-60, -40, -40), Vector3(58, -44, -52), Vector3(0, -45, -80)]:
		bd.particles(at, 26, 10.0, deep_steam, 9.0, Color(0.96, 0.94, 0.97))
