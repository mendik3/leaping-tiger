extends ArenaView
## Volcano Rim: a dark basalt disc high over a lava sea (see build_backdrop),
## with glowing lava cracks (Rules.VOLCANO_CRACKS) that flare when they drain
## harder. Crack pieces
## beyond the shrinking sudden-death edge are hidden.
##
## Basalt boulders stand where Rules.VOLCANO_ROCK_SPOTS makes them solid. Each
## crack the synced hazard counts splits one open with a glowing seam and a
## spray of grit; the last sets it glowing, shaking and spitting embers until
## it bursts in a ring of fire and flying rock, leaving a lava pool. A
## boulder the crumbling edge passes tips off the arena. A boulder awakened
## by a dash (VolcanoRim.roll_mask) breaks loose: it glows jade with its
## 爆 rune (AwakenMark), rolls where the synced rock_pos says, and bursts there.

const VolcanoRim := preload("res://scripts/shared/hazards/volcano_rim.gd")

## Visual tuning only (no rules): crack piece length and glow.
const PIECE_LEN := 0.35
const CRACK_Y := 0.025
const CORE_FRACTION := 0.3
const CORE_CALM := Color("ffb347")
const CORE_FLARE := Color("fff3b0")
const GLOW_CALM := 2.2
const GLOW_FLARE := 5.0

var _crack_mat := StandardMaterial3D.new()
var _core_mat := StandardMaterial3D.new()
var _rim_mat := StandardMaterial3D.new()
var _pieces: Array[MeshInstance3D] = []
var _piece_reach: Array[float] = []  ## farthest distance from centre of each piece
var _rim: MeshInstance3D
var _time := 0.0
var _glow := GLOW_CALM
## Per boulder: {"root", "rock", "seams": [Node3D per stage], "pool", "seen",
## "shake", "glow_mat", "gone", "drop"}.
var _boulders: Array[Dictionary] = []
var _debris: ArenaDebris
var _grit_mat: StandardMaterial3D
var _ember_mat: StandardMaterial3D
var _basalt_mat: StandardMaterial3D
var _ember_time := 0.0
var _primed := false


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = Color("2b2523")
	top.roughness = 0.95
	edge.albedo_color = Color("1a1513")

	_crack_mat.albedo_color = Color("ff7a1a")
	_crack_mat.emission_enabled = true
	_crack_mat.emission = Color("ff5a0a")
	_crack_mat.emission_energy_multiplier = GLOW_CALM
	_crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_core_mat.albedo_color = Color("ffd76a")
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var width := Rules.VOLCANO_CRACK_HALF_WIDTH * 2.0
	for crack: Array in Rules.VOLCANO_CRACKS:
		for i in crack.size() - 1:
			var a: Vector2 = crack[i]
			var b: Vector2 = crack[i + 1]
			var n := maxi(1, ceili(a.distance_to(b) / PIECE_LEN))
			for k in n:
				var p0 := a.lerp(b, float(k) / n)
				var p1 := a.lerp(b, float(k + 1) / n)
				_add_piece(p0, p1, width, _crack_mat, CRACK_Y)
				_add_piece(p0, p1, width * CORE_FRACTION, _core_mat, CRACK_Y + 0.005)
		# Round joints so the jagged line reads as one crack.
		for p: Vector2 in crack:
			_add_joint(p, width, _crack_mat, CRACK_Y)
			_add_joint(p, width * CORE_FRACTION, _core_mat, CRACK_Y + 0.005)

	# A glowing seam of magma under the rim, sized to the arena each frame.
	_rim_mat.albedo_color = Color("c2360c")
	_rim_mat.emission_enabled = true
	_rim_mat.emission = Color("ff3d00")
	_rim_mat.emission_energy_multiplier = 1.2
	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.03
	torus.rings = 64
	torus.material = _rim_mat
	_rim = MeshInstance3D.new()
	_rim.mesh = torus
	_rim.position.y = -0.15
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rim)
	_debris = ArenaDebris.new()
	add_child(_debris)
	_grit_mat = StandardMaterial3D.new()
	_grit_mat.albedo_color = Color("3a3230")
	_basalt_mat = StandardMaterial3D.new()
	_basalt_mat.albedo_color = Color("5e524c")
	_basalt_mat.roughness = 0.9
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.albedo_color = Color("ffb347")
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in Rules.VOLCANO_ROCK_SPOTS.size():
		_boulders.append(_make_boulder(i))
	_bake_floor(top)
	_bake_floor_art(Color.BLACK, func(tex: Texture2D) -> void:
		top.emission_enabled = true
		top.emission = Color.BLACK  # added to the map (EMISSION_OP_ADD): the map alone
		top.emission_texture = tex
		top.emission_energy_multiplier = 0.9, _paint_embers)


## Floor art: 火 ("fire") scorched pale into the basalt round the crack
## mouths, over cracked basalt: the tops of hexagonal columns, cooled lava
## lying in ropy ripples, and drifts of pale ash. Kept grey, so the glowing
## cracks stay the brightest thing on the floor; only the column joints right
## beside them smoulder a dim red (_paint_embers, an emission map).
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 6101
	art.worn(Color("1a1412"), 0.35, 1.8, 61)
	var joint := art.ink(Color("120d0b"), 0.7)
	for hex: PackedVector2Array in _hexes():
		var pts := PackedVector2Array()
		for p in hex:
			pts.append(art.px(p))
		art.draw_colored_polygon(pts, art.ink(Color("3a322e") if art.rng.randf() < 0.5 else Color("221c1a"), art.rng.randf_range(0.1, 0.35)))
		pts.append(pts[0])
		art.draw_polyline(pts, joint, art.m(0.035), true)
	# Ropy cooled lava (pahoehoe): bands of bowed ripples in a few flows.
	for f in 7:
		var c := Vector2.from_angle(art.rng.randf() * TAU) * art.rng.randf_range(2.0, 7.5)
		var dir := art.rng.randf() * TAU
		var fwd := Vector2.from_angle(dir)
		var side := Vector2(-fwd.y, fwd.x)
		for k in 9:
			var mid := c + fwd * (float(k) * 0.14 - 0.6)
			var pts := PackedVector2Array()
			for j in 13:
				var t := float(j) / 12.0 * 2.0 - 1.0
				pts.append(art.px(mid + side * t * 0.9 + fwd * (0.25 * (1.0 - t * t)) + fwd * 0.03 * sin(t * 9.0 + k)))
			art.draw_polyline(pts, art.ink(Color("4a403b") if k % 2 == 0 else Color("161110"), 0.4), art.m(0.04), true)
	# Ash: pale drifts and grit.
	for i in 30:
		var c := Vector2.from_angle(art.rng.randf() * TAU) * 8.5 * sqrt(art.rng.randf())
		art.blob(c, art.rng.randf_range(0.3, 0.9), Color(Color("8a817b"), art.rng.randf_range(0.08, 0.16)), 0.4,
			art.rng.randf_range(0.4, 0.8), art.rng.randf() * TAU)
	art.speckle(Vector2.ZERO, 8.7, 2600, 0.014, [Color(Color("9a908a"), 0.5), Color(Color("0e0a09"), 0.6)])
	# Scorch round the crack mouths.
	for crack: Array in Rules.VOLCANO_CRACKS:
		for p: Vector2 in crack:
			art.soft_spot(p, 0.9, Color(Color("0c0807"), 0.35))
	art.glyph("火", Vector2(0.0, 0.2), 4.8, art.ink(Color("8a7a70"), 0.5))
	art.worn(Color("443935"), 0.25, 0.7, 62)


## The floor's glow (emission map): column joints beside the lava cracks
## smoulder, fading with distance from them; black elsewhere.
func _paint_embers(art: FloorArt) -> void:
	art.draw_rect(Rect2(0, 0, FloorArt.SIZE, FloorArt.SIZE), Color.BLACK)
	for hex: PackedVector2Array in _hexes():
		for i in hex.size():
			var a := hex[i]
			var b := hex[(i + 1) % hex.size()]
			var heat := 1.0 - smoothstep(0.2, 1.4, _crack_dist((a + b) * 0.5))
			if heat <= 0.0:
				continue
			art.draw_line(art.px(a), art.px(b), Color(0.9, 0.22, 0.04) * heat, art.m(0.03), true)


## How far p is from the nearest lava crack's line.
func _crack_dist(p: Vector2) -> float:
	var best := 1e9
	for crack: Array in Rules.VOLCANO_CRACKS:
		for i in crack.size() - 1:
			var a: Vector2 = crack[i]
			var b: Vector2 = crack[i + 1]
			var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
			best = minf(best, p.distance_to(a + (b - a) * t))
	return best


## Outlines of the basalt column tops: a hexagon grid whose corners are
## jittered (the same for every hexagon sharing one), over the whole floor.
func _hexes() -> Array[PackedVector2Array]:
	const SIZE := 0.55
	var out: Array[PackedVector2Array] = []
	var w := sqrt(3.0) * SIZE
	var n := int(FloorArt.SPAN * 0.5 / w) + 2
	for row in range(-n * 2, n * 2):
		for col in range(-n, n + 1):
			var c := Vector2(float(col) * w + (w * 0.5 if row % 2 != 0 else 0.0), float(row) * SIZE * 1.5)
			if c.length() > FloorArt.SPAN * 0.5 + 0.6:
				continue
			var hex := PackedVector2Array()
			for k in 6:
				var v := c + Vector2.from_angle(PI / 6.0 + TAU * float(k) / 6.0) * SIZE
				var key := Vector2i(roundi(v.x * 100.0), roundi(v.y * 100.0))
				var h := absi(hash(key))
				hex.append(v + Vector2(float(h % 1000) / 1000.0 - 0.5, float((h / 1000) % 1000) / 1000.0 - 0.5) * SIZE * 0.35)
			out.append(hex)
	return out


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	_update_boulders(hazard, fight_time, arena_radius, delta)
	var flicker := 0.15 * sin(_time * 7.0) + 0.1 * sin(_time * 2.3)
	var glow := GLOW_FLARE if VolcanoRim.is_pulsing(fight_time) else GLOW_CALM
	_glow = lerpf(_glow, glow, minf(1.0, delta * 8.0))
	_crack_mat.emission_energy_multiplier = _glow + flicker
	_core_mat.albedo_color = CORE_CALM.lerp(CORE_FLARE, inverse_lerp(GLOW_CALM, GLOW_FLARE, _glow))
	# The top of the disc is 0.95 of the radius (see client.gd).
	var visible_r := arena_radius * 0.95
	for i in _pieces.size():
		_pieces[i].visible = _piece_reach[i] <= visible_r
	_rim.scale = Vector3(arena_radius, 1.0, arena_radius)


func on_event(ev: Dictionary) -> void:
	match String(ev.get("t", "")):
		"rock_crack":
			var i := int(ev["i"])
			var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
			var dir := Vector2(float(ev["dx"]), float(ev["dz"]))
			_debris.burst(Vector3(c.x, 0.6, c.y) - Vector3(dir.x, 0, dir.y) * 0.5, -dir, 12, _grit_mat,
				Vector3(0.08, 0.07, 0.08), Vector2(1.5, 4.0), Vector2(1.5, 4.0), Vector2(0.6, 1.0), "box", 1.2)
			_debris.burst(Vector3(c.x, 0.6, c.y), -dir, 6, _ember_mat, Vector3(0.04, 0.04, 0.04),
				Vector2(1.0, 3.0), Vector2(2.0, 4.0), Vector2(0.4, 0.8), "sphere")
			_play("hit_3", -3.0, 0.6)
			if int(ev["left"]) == 0:
				_play("edge_crumble", -2.0, 0.6)
				_shake_camera(0.1)
			return
		"prop_wake":
			if String(ev.get("k", "")) == "rock":
				AwakenMark.ring(self, _debris, Vector3(float(ev["x"]), 0.0, float(ev["z"])), Rules.VOLCANO_ROCK_RADIUS * 2.0)
				_play("edge_crumble", -4.0, 0.8)
			return
		"rock_burst":
			var c := Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0)))
			if not ev.has("x"):
				c = Rules.VOLCANO_ROCK_SPOTS[int(ev["i"])]
			var at := Vector3(c.x, 0.4, c.y)
			_debris.burst(at, Vector2.ZERO, 26, _basalt_mat, Vector3(0.22, 0.18, 0.2), Vector2(3.0, 8.0),
				Vector2(3.0, 8.0), Vector2(0.9, 1.4), "box")
			_debris.burst(at, Vector2.ZERO, 30, _ember_mat, Vector3(0.06, 0.06, 0.06), Vector2(2.0, 7.0),
				Vector2(4.0, 10.0), Vector2(0.6, 1.2), "sphere")
			_debris.ring(Vector3(c.x, 0.08, c.y), Color(1.0, 0.55, 0.15, 0.95), 0.6, Rules.VOLCANO_BURST_RADIUS, 0.45, true)
			_debris.ring(Vector3(c.x, 0.06, c.y), Color(0.15, 0.1, 0.08, 0.7), 0.4, Rules.VOLCANO_BURST_RADIUS * 1.2, 0.8)
			_play("lava_burst", 0.0, randf_range(0.95, 1.05))
			_shake_camera(0.4)
			return
		"lava":
			pass
		_:
			return
	# A puff of smoke where a fighter stepped onto a crack.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.22, 0.2, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sphere := SphereMesh.new()
	sphere.radius = 0.3
	sphere.height = 0.6
	sphere.material = mat
	var puff := MeshInstance3D.new()
	puff.mesh = sphere
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.position = Vector3(float(ev.get("x", 0.0)), 0.3, float(ev.get("z", 0.0)))
	add_child(puff)
	var tw := puff.create_tween().set_parallel(true)
	tw.tween_property(puff, "position:y", 1.8, 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.2, 0.8)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	tw.chain().tween_callback(puff.queue_free)


# --- boulders ----------------------------------------------------------------

func _make_boulder(i: int) -> Dictionary:
	var c: Vector2 = Rules.VOLCANO_ROCK_SPOTS[i]
	var r := Rules.VOLCANO_ROCK_RADIUS
	var rng := RandomNumberGenerator.new()
	rng.seed = 6100 + i
	var root := Node3D.new()
	root.position = Vector3(c.x, 0.0, c.y)
	add_child(root)
	var rock := Node3D.new()
	root.add_child(rock)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(1.0, 0.45, 0.1, 0.0)
	# A heap of two or three lumps, the main one as wide as the solid part.
	var lumps: Array[Vector4] = [Vector4(0.0, r * 0.75, 0.0, r), Vector4(r * 0.45, r * 1.35, -r * 0.1, r * 0.55),
		Vector4(-r * 0.35, r * 0.45, r * 0.4, r * 0.5)]
	for l in lumps:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = l.w
		sm.height = l.w * 1.9
		sm.radial_segments = 9
		sm.rings = 5
		sm.material = _basalt_mat
		m.mesh = sm
		m.position = Vector3(l.x, l.y, l.z)
		m.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		m.material_overlay = glow
		rock.add_child(m)
	# Glowing seams, one set per crack: hidden until that crack lands.
	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color("ffb347")
	seam_mat.emission_enabled = true
	seam_mat.emission = Color("ff6a10")
	seam_mat.emission_energy_multiplier = 3.0
	seam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var seams: Array[Node3D] = []
	for stage in Rules.VOLCANO_ROCK_HITS:
		var group := Node3D.new()
		group.visible = false
		rock.add_child(group)
		seams.append(group)
		for k in 3 + stage:
			var ang := rng.randf() * TAU
			var up := rng.randf_range(0.2, 0.9)
			var n := Vector3(cos(ang) * (1.0 - up * 0.5), up, sin(ang) * (1.0 - up * 0.5)).normalized()
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.05 + 0.02 * stage, rng.randf_range(0.25, 0.45), 0.02)
			bm.material = seam_mat
			seg.mesh = bm
			seg.position = Vector3(0, r * 0.75, 0) + n * r * 0.98
			seg.basis = Basis.looking_at(-n, Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT) \
				* Basis(Vector3.BACK, rng.randf_range(-0.8, 0.8))
			group.add_child(seg)
	# The lava pool it leaves: a bright disc with a dark crust ring.
	var pool := Node3D.new()
	pool.visible = false
	root.add_child(pool)
	var lava := StandardMaterial3D.new()
	lava.albedo_color = Color("ff7a1a")
	lava.emission_enabled = true
	lava.emission = Color("ff4a00")
	lava.emission_energy_multiplier = 2.5
	lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var disc := CylinderMesh.new()
	disc.top_radius = Rules.VOLCANO_POOL_RADIUS
	disc.bottom_radius = Rules.VOLCANO_POOL_RADIUS
	disc.height = 0.02
	disc.radial_segments = 32
	disc.material = lava
	var dm := MeshInstance3D.new()
	dm.mesh = disc
	dm.position.y = CRACK_Y
	pool.add_child(dm)
	var core := CylinderMesh.new()
	core.top_radius = Rules.VOLCANO_POOL_RADIUS * 0.55
	core.bottom_radius = core.top_radius
	core.height = 0.02
	core.radial_segments = 24
	core.material = _core_mat
	var cm := MeshInstance3D.new()
	cm.mesh = core
	cm.position.y = CRACK_Y + 0.006
	pool.add_child(cm)
	var crust := TorusMesh.new()
	crust.inner_radius = Rules.VOLCANO_POOL_RADIUS - 0.05
	crust.outer_radius = Rules.VOLCANO_POOL_RADIUS + 0.12
	crust.rings = 32
	crust.ring_segments = 6
	crust.material = _basalt_mat
	var crm := MeshInstance3D.new()
	crm.mesh = crust
	crm.scale = Vector3(1, 0.4, 1)
	crm.position.y = 0.02
	pool.add_child(crm)
	var mark := AwakenMark.make("爆", r * 2.0)
	root.add_child(mark)
	mark.attach(rock, AwakenMark.TOWARD_CAMERA, Vector3(0, r * 0.75, 0))
	return {"root": root, "rock": rock, "seams": seams, "pool": pool, "seen": 0, "shake": 0.0,
		"glow": glow, "lava": lava, "drop": -1.0, "mark": mark, "spin": Basis.IDENTITY,
		"at": Vector3(c.x, 0.0, c.y)}


func _update_boulders(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	var cracks: Array = hazard.get("cracks") if hazard.get("cracks") != null else []
	var fuse: Array = hazard.get("fuse_at") if hazard.get("fuse_at") != null else []
	var mask := int(hazard.get("burst_mask")) if hazard.get("burst_mask") != null else 0
	var rolling := int(hazard.get("roll_mask")) if hazard.get("roll_mask") != null else 0
	var spots: Array = hazard.get("rock_pos") if hazard.get("rock_pos") != null else []
	_ember_time -= delta
	var embers := _ember_time <= 0.0
	if embers:
		_ember_time = 0.08
	for i in _boulders.size():
		var b: Dictionary = _boulders[i]
		var c: Vector2 = spots[i] if i < spots.size() else Rules.VOLCANO_ROCK_SPOTS[i]
		var root := b["root"] as Node3D
		var awake := rolling & (1 << i) != 0 and mask & (1 << i) == 0
		(b["mark"] as AwakenMark).set_power(1.0 if awake else 0.0, delta)
		# Rolling (awakened): follow the synced spot and turn as it rolls.
		var to := Vector3(c.x, 0.0, c.y)
		var was: Vector3 = b["at"]
		var at := to if was.distance_to(to) > 2.5 or not _primed else was.lerp(to, 1.0 - exp(-22.0 * delta))
		var moved := at - was
		b["at"] = at
		root.position = at
		if moved.length() > 0.0005:
			var axis := Vector3.UP.cross(moved.normalized()).normalized()
			b["spin"] = (Basis(axis, moved.length() / Rules.VOLCANO_ROCK_RADIUS) * (b["spin"] as Basis)).orthonormalized()
		elif not awake and mask & (1 << i) == 0:
			b["spin"] = Basis.IDENTITY
		var n := int(cracks[i]) if i < cracks.size() else 0
		var seen := int(b["seen"])
		if n != seen:
			b["seen"] = n
			if n > seen and _primed:
				b["shake"] = 1.0
		var seams: Array = b["seams"]
		for k in seams.size():
			(seams[k] as Node3D).visible = n > k
		var burst := mask & (1 << i) != 0
		var off_edge := c.length() > arena_radius - 0.2
		var rock := b["rock"] as Node3D
		var pool := b["pool"] as Node3D
		pool.visible = burst and not off_edge
		(b["lava"] as StandardMaterial3D).emission_energy_multiplier = 2.2 + 0.5 * sin(_time * 3.0 + i)
		if burst and off_edge and _primed:
			# Over the edge with the crumbling rim: tip and drop.
			b["drop"] = float(b["drop"]) + delta if float(b["drop"]) >= 0.0 else 0.0
			var k := clampf(float(b["drop"]) / 1.0, 0.0, 1.0)
			var out := c.normalized()
			rock.basis = Basis(Vector3(-out.y, 0.0, out.x), -k * k * 1.2)
			rock.position = Vector3(out.x, -6.0 * k * k, out.y) * Vector3(k, 1.0, k)
			rock.visible = k < 1.0
			continue
		b["drop"] = -1.0
		rock.visible = not burst
		rock.basis = Basis.IDENTITY
		rock.position = Vector3.ZERO
		if burst:
			continue
		var shake := maxf(float(b["shake"]) - delta / 0.4, 0.0)
		b["shake"] = shake
		var heat := 0.0
		var f := float(fuse[i]) if i < fuse.size() else -1.0
		if f >= 0.0:
			# Fusing: glows hotter, rumbles harder and spits embers.
			var fuse_len := Rules.VOLCANO_ROCK_WAKE_FUSE if awake else Rules.VOLCANO_ROCK_FUSE
			heat = clampf((fight_time - f) / fuse_len, 0.0, 1.0)
			shake = maxf(shake, 0.3 + 0.7 * heat)
			if embers:
				_debris.burst(Vector3(c.x, 1.0, c.y), Vector2.ZERO, 2, _ember_mat, Vector3(0.04, 0.04, 0.04),
					Vector2(0.2, 1.0), Vector2(1.5, 3.5), Vector2(0.5, 0.9), "sphere", 1.0, 2.0, true)
		var pulse := 0.5 + 0.5 * sin(_time * (10.0 + 20.0 * heat))
		(b["glow"] as StandardMaterial3D).albedo_color = Color(1.0, 0.45 + 0.3 * heat, 0.1, heat * (0.35 + 0.4 * pulse))
		var j := sin(_time * 47.0 + i) * 0.05 * shake
		var centre := Vector3(0, Rules.VOLCANO_ROCK_RADIUS * 0.75, 0)
		var spin: Basis = (b["spin"] as Basis).scaled(Vector3.ONE * (1.0 + 0.06 * heat * pulse))
		rock.transform = Transform3D(spin, centre - spin * centre + Vector3(j, 0.0, sin(_time * 39.0 + i * 2.0) * 0.05 * shake))
	_primed = true


func _add_piece(p0: Vector2, p1: Vector2, width: float, mat: StandardMaterial3D, y: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(p0.distance_to(p1) + 0.02, 0.01, width)
	box.material = mat
	var m := MeshInstance3D.new()
	m.mesh = box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (p0 + p1) * 0.5
	m.position = Vector3(mid.x, y, mid.y)
	var d := p1 - p0
	m.rotation.y = -atan2(d.y, d.x)
	add_child(m)
	_pieces.append(m)
	_piece_reach.append(maxf(p0.length(), p1.length()) + width * 0.5)


func _add_joint(p: Vector2, width: float, mat: StandardMaterial3D, y: float) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = width * 0.5
	cyl.bottom_radius = width * 0.5
	cyl.height = 0.01
	cyl.radial_segments = 16
	cyl.material = mat
	var m := MeshInstance3D.new()
	m.mesh = cyl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = Vector3(p.x, y, p.y)
	add_child(m)
	_pieces.append(m)
	_piece_reach.append(p.length() + width * 0.5)


## Backdrop: the same valley, but smoky red, with lava glowing far below and
## lighting the mist from underneath.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("3a2a26"),
		"sky_horizon": Color("c2602e"),
		"haze": Color("5a2c20"),
		"deep": Color("1a0805"),
		"mist": Color("8a6a5c"),
		"mist_shade": Color("3a2824"),
		"canopy": Color("3d4a2a"),
		"bamboo": Color("5a5a34"),
		"floor": Color("ffb347"),
		"floor_shade": Color("b3250a"),
		"floor_energy": 1.3,
		"karst": Color("4a3a34"),
		"karst_top": Color("3a3a26"),
		"rock": Color("2a2220"),
		"rock_top": Color("3a2a24"),
		"leaf": Color("7a6a40"),
		"glow": Color("ff6a1a"),
		"lake": false,  # the valley glows with lava, not water
	}


## Backdrop props: ash plumes rising out of the valley, and embers drifting up
## (never over the arena).
func build_backdrop(bd: Backdrop) -> void:
	var ash := bd.plume(Color(0.2, 0.16, 0.15, 0.8), 3.0, 1.4)
	for at: Vector3 in [Vector3(-62, -60, -56), Vector3(64, -64, -44), Vector3(-6, -70, -100), Vector3(40, -55, -90)]:
		bd.particles(at, 34, 12.0, ash, 8.0, Color.WHITE)

	var embers := ParticleProcessMaterial.new()
	embers.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	embers.emission_ring_axis = Vector3.UP
	embers.emission_ring_radius = 45.0
	embers.emission_ring_inner_radius = Backdrop.CLEAR_RADIUS + 2.0
	embers.emission_ring_height = 20.0
	embers.direction = Vector3.UP
	embers.spread = 20.0
	embers.initial_velocity_min = 1.0
	embers.initial_velocity_max = 2.2
	embers.gravity = Vector3.ZERO
	embers.color_ramp = bd.fade_ramp(Color(1.0, 0.55, 0.15, 1.0), 0.3)
	bd.particles(Vector3(0, -22, 0), 90, 9.0, embers, 0.14, Color.WHITE, true)
