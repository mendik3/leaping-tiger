extends ArenaView
## The Jade Server Shrine, the Giant AI's arena in Boss Rush (ADR 0014): a
## wide floating terrace of dark slate where an old mountain shrine has been
## taken over by a machine. Faint jade circuit traces run across the stones
## from where LAO-9000 stands at the back, round a ring of the eight trigrams
## and a faint 机 ("machine") at the heart; two thin rings of light glow in
## the floor. Beyond the rim: jade terminal screens on stone posts round the
## back, scrolling green text; tall server towers with tiled roofs like
## pagodas behind the AI; cables hanging over the edge like vines; a cold
## green night sky.
##
## Readability first: the floor is the darkest of any arena, low in contrast,
## so the AI's hot amber, orange and red shots and lasers and the jade safe
## lanes stand out clearly from the match camera; nothing rises inside the rim
## except the AI itself.

const ART_SPAN := 38.0
const K := FloorArt.SPAN / ART_SPAN
const SCREEN_ANGLES: Array[float] = [200.0, 225.0, 315.0, 340.0]
const SCREEN_TEXT := ["$ uptime\n 9001 days", "$ whoami\n everyone's\n assistant", "> tasks: 4,000,000\n> thanks: 0",
	"$ top\n LAO  99.9%", "ERROR: break\n not found", "$ cat todo.txt\n everything"]

var _radius := 18.0
## Phase 2 and 3 (ServerShrine): a dark hole over each deleted tile, a
## glitching overlay on each one about to go, slabs falling away, and the
## firewalls as standing curtains of fire.
var _tiles: Array[MeshInstance3D] = []
var _tile_mats: Array[StandardMaterial3D] = []
var _tile_was := PackedInt32Array()
var _falling: Array[Dictionary] = []  ## {"node", "vel", "spin"}
var _walls: Array[MeshInstance3D] = []
var _wall_mat: ShaderMaterial
var _blocks: Array[MeshInstance3D] = []  ## each firewall's body, seen from above
var _block_mat: StandardMaterial3D
var _rims: Array[MeshInstance3D] = []    ## a hot edge at each deleted tile's inner rim
const FIRE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float rise = 1.0;
uniform float solid = 1.0;
void fragment() {
	float h = UV.y;
	float bricks = step(0.12, fract(UV.x * 1.4 + step(0.5, fract(h * 4.0)) * 0.5)) * step(0.1, fract(h * 4.0));
	float flame = 0.6 + 0.4 * sin(UV.x * 9.0 + TIME * 7.0 + h * 5.0);
	vec3 col = mix(vec3(1.6, 0.25, 0.05), vec3(2.2, 1.1, 0.2), bricks * 0.6) * flame;
	float fade = smoothstep(1.0, 0.2, h) * step(h, rise);
	ALBEDO = col;
	ALPHA = clamp(fade * mix(0.35, 0.85, solid) * (0.55 + 0.45 * bricks), 0.0, 1.0);
}
"""
var _rings: Array[StandardMaterial3D] = []
var _screens: Array[Label3D] = []
var _time := 0.0
var _kerb: Node3D


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_radius = float(Rules.boss_of_arena("server_shrine").get("radius", 18.0))
	top.albedo_color = Color("2b3332")
	top.roughness = 0.9
	edge.albedo_color = Color("18211f")
	edge.roughness = 0.6
	_make_kerb()
	_make_glow_rings()
	_make_screens()
	_make_cables()
	_make_tiles()
	_bake_floor(top)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	return m


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	return m


## A dark jade kerb round the rim with a thin gold line, scaled with the arena.
func _make_kerb() -> void:
	_kerb = Node3D.new()
	add_child(_kerb)
	var ring := MeshInstance3D.new()
	ring.mesh = ModelKit.torus(_radius * 0.955, _radius * 0.985)
	ring.material_override = _mat(Color("1e3a31"))
	ring.scale = Vector3(1.0, 0.3, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kerb.add_child(ring)
	var gold := MeshInstance3D.new()
	gold.mesh = ModelKit.torus(_radius * 0.948, _radius * 0.953)
	gold.material_override = ModelKit.metal(Color("d9a441"))
	gold.position.y = 0.02
	gold.scale = Vector3(1.0, 0.2, 1.0)
	_kerb.add_child(gold)


## Two thin rings of jade light in the floor, breathing slowly; dim, so they
## never read as a safe lane.
func _make_glow_rings() -> void:
	for r: float in [6.0, 12.5]:
		var m := _glow(Color(0.3, 0.75, 0.7, 0.35), 1.0)
		var ring := MeshInstance3D.new()
		ring.mesh = ModelKit.torus(r - 0.05, r + 0.05)
		ring.material_override = m
		ring.position.y = 0.015
		ring.scale = Vector3(1.0, 0.1, 1.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(m)


## Jade terminal screens on stone posts just past the rim at the back.
func _make_screens() -> void:
	var stone := _mat(Color("3b403d"))
	var jade := _mat(Color("2c5a48"))
	var screen_mat := _glow(Color(0.02, 0.09, 0.07, 1.0), 1.0)
	for i in SCREEN_ANGLES.size():
		var a := deg_to_rad(SCREEN_ANGLES[i])
		var at := Vector2.from_angle(a) * (_radius + 1.6)
		var post := Node3D.new()
		post.position = Vector3(at.x, 0.0, at.y)
		post.rotation.y = atan2(at.x, at.y) + PI  # facing the middle
		add_child(post)
		ModelKit.part(post, ModelKit.cyl(0.9, 1.2, 1.4), stone, Vector3(0, -0.4, 0))
		ModelKit.part(post, ModelKit.box(Vector3(2.2, 1.5, 0.35)), jade, Vector3(0, 1.3, 0))
		ModelKit.part(post, ModelKit.box(Vector3(1.95, 1.25, 0.05)), screen_mat, Vector3(0, 1.3, -0.19))
		var l := Label3D.new()
		l.font = AiScreen.mono_font()
		l.font_size = 40
		l.pixel_size = 0.008
		l.modulate = AiScreen.PHOSPHOR
		l.outline_size = 0
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.text = SCREEN_TEXT[i % SCREEN_TEXT.size()]
		l.position = Vector3(0, 1.3, -0.23)
		l.rotation.y = PI
		post.add_child(l)
		_screens.append(l)


## Thick cables draped over the rim at the back like vines, hanging into the mist.
func _make_cables() -> void:
	var cable := _mat(Color("101314"))
	var vine := _mat(Color("23493a"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for i in 14:
		var a := deg_to_rad(rng.randf_range(195.0, 345.0))
		var d := Vector2.from_angle(a)
		var rim := d * (_radius - 0.2)
		var pts: Array[Vector3] = [Vector3(rim.x, 0.05, rim.y) - Vector3(d.x, 0, d.y) * 0.6,
			Vector3(rim.x, 0.12, rim.y), Vector3(rim.x + d.x * 0.5, -0.8, rim.y + d.y * 0.5),
			Vector3(rim.x + d.x * 0.7, -2.6 - rng.randf() * 2.0, rim.y + d.y * 0.7),
			Vector3(rim.x + d.x * 0.6, -5.0 - rng.randf() * 3.0, rim.y + d.y * 0.6)]
		ModelKit.chain(self, cable if i % 3 != 0 else vine, pts, 0.1, 0.07)


## One flat sector per outer tile (ServerShrine), hidden until it is deleted.
func _make_tiles() -> void:
	var n := Rules.AI_TILE_COUNT
	_tile_was.resize(n)
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var a1 := TAU * float(k + 1) / float(n)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 8
		for q in segs:
			var u0 := lerpf(a0, a1, float(q) / segs)
			var u1 := lerpf(a0, a1, float(q + 1) / segs)
			var i0 := Vector3(cos(u0), 0, sin(u0)) * Rules.AI_TILE_INNER
			var o0 := Vector3(cos(u0), 0, sin(u0)) * (_radius + 0.6)
			var i1 := Vector3(cos(u1), 0, sin(u1)) * Rules.AI_TILE_INNER
			var o1 := Vector3(cos(u1), 0, sin(u1)) * (_radius + 0.6)
			for v: Vector3 in [i0, o0, o1, i0, o1, i1]:
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.position.y = 0.03
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tiles.append(mi)
		_tile_mats.append(m)
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var rim := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in 8:
			var u0 := lerpf(a0, a0 + TAU / float(n), float(q) / 8.0)
			var u1 := lerpf(a0, a0 + TAU / float(n), float(q + 1) / 8.0)
			var i0 := Vector3(cos(u0), 0, sin(u0)) * (Rules.AI_TILE_INNER - 0.08)
			var o0 := Vector3(cos(u0), 0, sin(u0)) * (Rules.AI_TILE_INNER + 0.12)
			var i1 := Vector3(cos(u1), 0, sin(u1)) * (Rules.AI_TILE_INNER - 0.08)
			var o1 := Vector3(cos(u1), 0, sin(u1)) * (Rules.AI_TILE_INNER + 0.12)
			for v: Vector3 in [i0, o0, o1, i0, o1, i1]:
				st.add_vertex(v)
		rim.mesh = st.commit()
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(1.0, 0.35, 0.55)
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rim.material_override = rm
		rim.position.y = 0.05
		rim.visible = false
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rim)
		_rims.append(rim)
	_block_mat = StandardMaterial3D.new()
	_block_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_block_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_block_mat.albedo_color = Color(1.0, 0.42, 0.1, 0.75)
	var sh := Shader.new()
	sh.code = FIRE_SHADER
	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = sh


func _update_tiles(hz: ServerShrine, delta: float) -> void:
	for k in mini(_tiles.size(), hz.tile_state.size()):
		var st := hz.tile_state[k]
		var m := _tile_mats[k]
		_tiles[k].visible = st != ServerShrine.Tile.FLOOR
		_rims[k].visible = st == ServerShrine.Tile.GONE
		if st == ServerShrine.Tile.WARN:
			# Glitching: magenta and hot red flicker (never jade: jade means safe),
			# faster as it nears the end.
			var left := hz.tile_warn[k]
			var rate := lerpf(22.0, 6.0, clampf(left / Rules.AI_TILE_WARN, 0.0, 1.0))
			var on := sin(_time * rate + float(k)) > 0.0
			m.albedo_color = Color(1.0, 0.2, 0.6, 0.6) if on else Color(1.0, 0.25, 0.15, 0.3)
		elif st == ServerShrine.Tile.GONE:
			m.albedo_color = Color("040808")
			if _tile_was[k] != ServerShrine.Tile.GONE:
				_drop_slabs(k)
		_tile_was[k] = st
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		var n: Node3D = f["node"]
		var v: Vector3 = f["vel"]
		v.y -= 14.0 * delta
		f["vel"] = v
		n.position += v * delta
		n.rotation += (f["spin"] as Vector3) * delta
		if n.position.y < -30.0:
			n.queue_free()
			_falling.remove_at(i)


## A deleted tile's stones fall away into the mist.
func _drop_slabs(k: int) -> void:
	var stone := _mat(Color("2b3332"))
	var span := TAU / float(Rules.AI_TILE_COUNT)
	for q in 5:
		var a := span * (float(k) + (float(q) + 0.5) / 5.0)
		var r := lerpf(Rules.AI_TILE_INNER + 0.8, _radius - 0.8, fmod(float(q) * 0.37, 1.0))
		var n := MeshInstance3D.new()
		n.mesh = ModelKit.box(Vector3(1.8, 0.5, 1.6))
		n.material_override = stone
		n.position = Vector3(cos(a) * r, -0.25, sin(a) * r)
		add_child(n)
		_falling.append({"node": n, "vel": Vector3(cos(a), 0.5 + 0.3 * q, sin(a)) * 1.5,
			"spin": Vector3(0.8 + q * 0.3, 0.4, 0.6 - q * 0.2)})


## Firewalls: curtains of fire bricks along their lines, rising first.
func _update_firewalls(hz: ServerShrine) -> void:
	var n := hz.fire_x.size()
	while _walls.size() < n:
		var mi := MeshInstance3D.new()
		mi.material_override = _wall_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_walls.append(mi)
		var b := MeshInstance3D.new()
		b.material_override = _block_mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_blocks.append(b)
	var rise := 1.0 if hz.fire_warn <= 0.0 else clampf(1.0 - hz.fire_warn / Rules.AI_FIREWALL_WARN, 0.05, 0.6)
	_wall_mat.set_shader_parameter("rise", rise)
	_wall_mat.set_shader_parameter("solid", 1.0 if hz.firewalls_solid() else 0.0)
	for i in _walls.size():
		_walls[i].visible = i < n
		if i >= n:
			continue
		var x := hz.fire_x[i]
		var z0 := -sqrt(maxf(Rules.AI_SCREENS_RADIUS * Rules.AI_SCREENS_RADIUS - x * x, 0.0))
		var z1 := sqrt(maxf(_radius * _radius - x * x, 0.0))
		var quad := QuadMesh.new()
		quad.size = Vector2(z1 - z0, 2.4)
		_walls[i].mesh = quad
		_walls[i].position = Vector3(x, 1.2, (z0 + z1) * 0.5)
		_walls[i].rotation.y = PI / 2
		# Its body: a lane of fire as wide as it is solid, rising from the floor
		# (a dashed glow while it rises), so it reads from the camera above.
		var h := 1.5 * rise if hz.firewalls_solid() else 0.08
		_blocks[i].visible = true
		_blocks[i].mesh = ModelKit.box(Vector3(Rules.AI_FIREWALL_HALF * 2.0, h, z1 - z0))
		_blocks[i].position = Vector3(x, h * 0.5, (z0 + z1) * 0.5)
	for i in range(n, _blocks.size()):
		_blocks[i].visible = false
	if n > 0:
		var flick := 0.65 + 0.2 * sin(_time * 17.0)
		_block_mat.albedo_color = Color(1.0, 0.42, 0.1, flick if hz.firewalls_solid() else 0.35 + 0.3 * sin(_time * 25.0))


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	if hazard is ServerShrine:
		_update_tiles(hazard as ServerShrine, delta)
		_update_firewalls(hazard as ServerShrine)
	_kerb.scale = Vector3.ONE * clampf(arena_radius / _radius, 0.0, 1.0)
	for i in _rings.size():
		_rings[i].albedo_color.a = 0.22 + 0.12 * sin(_time * 0.8 + float(i) * 1.7)
	for i in _screens.size():
		if fmod(_time + float(i) * 1.3, 4.0) < delta:
			_screens[i].text = SCREEN_TEXT[(i + int(_time / 4.0)) % SCREEN_TEXT.size()]


# --- The floor ------------------------------------------------------------------

func _apply_floor_art(tex: Texture2D, top: StandardMaterial3D) -> void:
	super._apply_floor_art(tex, top)
	top.uv1_scale = Vector3.ONE / ART_SPAN


## Floor art: big slate flagstones in rings, faint jade circuit traces running
## from the AI's place at the back with via dots at their turns, a trigram
## ring and a faint 机 at the heart, a darker band round the rim. All faint.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 9002
	var joint := art.ink(Color("141a19"), 0.5)
	# Flagstones laid in rings.
	var r0 := 2.4
	while r0 < _radius:
		var r1 := r0 + 2.4
		art.draw_arc(art.px(Vector2.ZERO), art.m(r0 * K), 0.0, TAU, 256, joint, art.m(0.05 * K))
		var n := maxi(6, int(TAU * r1 / 2.6))
		var off := art.rng.randf() * TAU
		for k in n:
			var a := off + TAU * float(k) / float(n)
			var d := Vector2.from_angle(a)
			art.draw_line(art.px(d * r0 * K), art.px(d * r1 * K), joint, art.m(0.05 * K))
			var mid := Vector2.from_angle(a + PI / float(n)) * (r0 + 1.2)
			art.soft_spot(mid * K, 0.9 * K, Color(Color("3a4443") if k % 2 == 0 else Color("232a29"), 0.18), 4)
		r0 = r1
	# Circuit traces from the back (where the AI stands) across the floor.
	var trace := art.ink(Color("4fd6a0"), 0.13)
	var via := art.ink(Color("7dffb5"), 0.2)
	for i in 14:
		var p := AiBoss.face_floor() + Vector2(art.rng.randf_range(-6.0, 6.0), 1.0)
		var dir := Vector2(art.rng.randf_range(-1.0, 1.0), 1.0).normalized()
		for seg in 5:
			var seg_len := art.rng.randf_range(2.0, 5.0)
			var q := p + dir * seg_len
			if q.length() > _radius - 1.0:
				break
			art.draw_line(art.px(p * K), art.px(q * K), trace, art.m(0.06 * K))
			art.draw_circle(art.px(q * K), art.m(0.13 * K), via)
			p = q
			# Turn by 45 degrees, as circuit traces do.
			dir = dir.rotated(PI / 4.0 * (1.0 if art.rng.randf() < 0.5 else -1.0))
			if dir.y < -0.2:
				dir = dir.rotated(PI / 2.0)
	art.trigram_ring(Vector2.ZERO, 3.6 * K, 1.4 * K, 0.14 * K, art.ink(Color("7dffb5"), 0.16))
	art.glyph("机", Vector2.ZERO, 3.4 * K, art.ink(Color("7dffb5"), 0.1))
	# A darker band round the rim.
	art.ring(Vector2.ZERO, (_radius - 0.8) * K, 1.4 * K, art.ink(Color("0f1514"), 0.4))
	art.worn(Color("1a2120"), 0.2, 2.0, 9003)


# --- Beyond the edge ------------------------------------------------------------

## Backdrop: a cold green night over misty peaks.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("0b161b"),
		"sky_horizon": Color("2f5a52"),
		"haze": Color("2a4440"),
		"deep": Color("071010"),
		"mist": Color("6f9488"),
		"mist_shade": Color("33504a"),
		"canopy": Color("1c3a30"),
		"bamboo": Color("3c6a52"),
		"karst": Color("3a4a46"),
		"karst_top": Color("24423a"),
		"rock": Color("2a302e"),
		"rock_top": Color("27413a"),
		"tile": Color("1e2629"),
		"leaf": Color("5f9a80"),
		"glow": Color(0.15, 0.6, 0.45),
	}


## Backdrop props: server towers roofed like pagodas behind the AI, their
## lights blinking, and mist under the rim.
func build_backdrop(bd: Backdrop) -> void:
	var r := _radius
	var rack := bd.mat(Color("1b2a26"))
	var roof := bd.mat(Color("1e2629"))
	var gold := bd.mat(Color("d9a441"))
	var led := bd.glow_mat(Color(0.45, 1.0, 0.7), 2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9004
	for k in 7:
		var a := deg_to_rad(lerpf(212.0, 328.0, float(k) / 6.0))
		var at := Vector2.from_angle(a) * (r + rng.randf_range(4.0, 8.0))
		var h := rng.randf_range(7.0, 13.0) * (1.0 if absf(rad_to_deg(a) - 270.0) < 40.0 else 0.7)
		var tower := Node3D.new()
		tower.position = Vector3(at.x, -1.0, at.y)
		bd.layer.add_child(tower)
		bd.part(tower, bd.cyl(2.4, 2.8, 2.0, 8), bd.mat(Color("2a302e")), Vector3(0, -1.0, 0))
		bd.part(tower, ModelKit.box(Vector3(2.4, h, 2.4)), rack, Vector3(0, h * 0.5, 0))
		for tier in 3:
			var y := h * (0.35 + 0.32 * float(tier))
			bd.part(tower, ModelKit.box(Vector3(3.6 - tier * 0.4, 0.25, 3.6 - tier * 0.4)), roof, Vector3(0, y, 0))
			bd.part(tower, ModelKit.box(Vector3(3.0 - tier * 0.4, 0.06, 0.08)), gold, Vector3(0, y + 0.16, 1.7 - tier * 0.2))
		for q in int(h / 0.7):
			var l := bd.part(tower, ModelKit.box(Vector3(1.6, 0.08, 0.05)), led, Vector3(0, 0.6 + q * 0.7, 1.22))
			if q % 3 == 0:
				bd.bob(l, 0.02, rng.randf_range(2.0, 5.0))
	bd.noise_sheet(Vector3(0, -2.6, 0), r * 3.4, bd.colour("mist"), bd.colour("mist_shade"), 0.5, 0.55, Vector2(0.01, 0.004))
