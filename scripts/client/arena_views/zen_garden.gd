extends ArenaView
## Zen Garden: a moss-green platform with pale raked-sand patches, drawn
## exactly where Rules.SAND_PATCH_* puts them, raked in ripples round a low
## stone at each heart, straight across the middle and along the rim; moss in
## cushions, stepping stones and pebbles round them. Sand and lines are cut off at the arena edge,
## so they shrink with the platform in sudden death.
##
## The garden's big round stone (a sacred stone, roped with a shimenawa and
## paper streamers) is drawn from the synced LooseProps (PropsView): it rolls
## when struck, throwing up sand and grit, and tumbles off the edge.

const ZenHazard := preload("res://scripts/shared/hazards/zen_garden.gd")

const MOSS := Color("6f8f4e")
const STONE_EDGE := Color("8a8a80")
const SAND := Color("e8dfc8")
const RAKE := Color("b8aa86")
const STONE := Color("6b6a66")
const STONE_DARK := Color("54534f")
## Top of the platform disc is at about y = 0.015.
const SAND_Y := 0.02
## The platform's top disc is drawn at this share of the arena radius.
const TOP_SHARE := 0.95

## The sand: raked grooves drawn per pixel round the patch's stones (local
## space: the patch centre is the origin), cut off at the arena edge.
const SAND_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color;
uniform vec4 groove : source_color;
uniform float clip_radius = 100.0;
uniform float gap = 0.3;
instance uniform float patch_radius = 1.5;
instance uniform vec2 pebble = vec2(99.0);
instance uniform float turn = 0.0;
varying vec3 world_pos;
varying vec2 local;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX.xz;
}
void fragment() {
	if (length(world_pos.xz) > clip_radius) {
		discard;
	}
	float d = length(local);
	float dp = length(local - pebble);
	// Ripples round the stones, merging; straight rake lines elsewhere,
	// and a few lines that follow the rim.
	float ring_d = min(d - 0.38, dp - 0.2);
	vec2 dir = vec2(cos(turn), sin(turn));
	float straight = dot(local, dir);
	float around = step(0.9, ring_d + 0.38);
	float rim = step(patch_radius - 0.6, d);
	float coord = mix(ring_d, straight, around);
	coord = mix(coord, patch_radius - d, rim);
	float w = fract(coord / gap);
	float g = smoothstep(0.0, 0.25, w) * smoothstep(0.75, 0.5, w);  // ridge 1, groove 0
	float grit = hash(floor(world_pos.xz * 90.0)) * 0.08;
	vec3 c = mix(groove.rgb, albedo.rgb, 0.35 + 0.65 * g) * (0.96 + grit);
	// The lip where sand meets moss is a little darker.
	c *= mix(1.0, 0.9, smoothstep(patch_radius - 0.08, patch_radius, d));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	// Lit grooves: bump the normal by the ridge height (screen derivatives).
	float h = g * 0.02;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
}
"""

var _clip_mats: Array[ShaderMaterial] = []
## Stones and pebbles, hidden once the shrinking edge reaches them.
var _stones: Array[Node3D] = []
var _big: PropsView
var _debris: ArenaDebris
var _sand_puff: StandardMaterial3D
var _puff_time := 0.0


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = MOSS
	edge.albedo_color = STONE_EDGE
	var shader := Shader.new()
	shader.code = SAND_SHADER
	var sand_mat := _clip_mat(shader, SAND)
	sand_mat.set_shader_parameter("groove", RAKE)
	for i in Rules.SAND_PATCH_CENTRES.size():
		var c: Vector2 = Rules.SAND_PATCH_CENTRES[i]
		var r: float = Rules.SAND_PATCH_RADII[i]
		_add_patch(Vector3(c.x, 0.0, c.y), r, sand_mat, i)
	_make_big_stone()
	_bake_floor(top)


func _make_big_stone() -> void:
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color("7b7a74")
	rock.roughness = 0.95
	var moss := StandardMaterial3D.new()
	moss.albedo_color = Color("5e7f3c")
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color("cdb279")
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("f4f1e6")
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grit := StandardMaterial3D.new()
	grit.albedo_color = Color("8d8b84")
	_sand_puff = StandardMaterial3D.new()
	_sand_puff.albedo_color = SAND
	_debris = ArenaDebris.new()
	add_child(_debris)
	_big = PropsView.new()
	_big.motion = "roll"
	_big.radius = Rules.ZEN_STONE_RADIUS
	_big.lift = Rules.ZEN_STONE_RADIUS
	_big.kind = "stone"
	_big.view = self
	_big.debris = _debris
	_big.chip_mat = grit
	_big.chip_size = Vector3(0.06, 0.05, 0.06)
	_big.kick_sound = ["impact_thud", -1.0, 0.75]
	_big.hit_sound = ["hit_full", -2.0, 0.7]
	_big.land_sound = ["impact_thud", -4.0, 0.7]
	_big.fall_sound = ["edge_crumble", -4.0, 0.7]
	add_child(_big)
	_big.wake_glyph = "武"  # its rune when awakened (AwakenMark)
	_big.setup(Rules.ZEN_STONE_SPOTS.size(), Rules.ZEN_STONE_SPOTS, func(_i: int) -> Node3D:
		var n := Node3D.new()
		var r := Rules.ZEN_STONE_RADIUS
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 20
		sm.rings = 10
		sm.material = rock
		body.mesh = sm
		n.add_child(body)
		# A few lumps so it reads as stone, and rolling shows.
		for k in 4:
			var lump := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = r * 0.32
			lm.height = r * 0.5
			lm.material = rock
			lump.mesh = lm
			var a := TAU * float(k) / 4.0 + 0.4
			lump.position = Vector3(cos(a), (-0.45 if k % 2 == 0 else 0.35), sin(a)).normalized() * r * 0.82
			lump.basis = Basis.looking_at(lump.position.normalized(), Vector3.UP if absf(lump.position.normalized().y) < 0.9 else Vector3.RIGHT)
			n.add_child(lump)
		var cap := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = r * 0.62
		cm.height = r * 0.4
		cm.material = moss
		cap.mesh = cm
		cap.position.y = r * 0.84
		n.add_child(cap)
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r * 0.98
		tm.outer_radius = r * 1.1
		tm.rings = 28
		tm.ring_segments = 8
		tm.material = rope
		band.mesh = tm
		band.position.y = r * 0.15
		n.add_child(band)
		# Shide: zigzag paper streamers hanging from the rope.
		for k in 3:
			var a := TAU * float(k) / 3.0
			var out := Vector3(cos(a), 0.0, sin(a))
			for z in 3:
				var strip := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.11, 0.1, 0.01)
				pm.material = paper
				strip.mesh = pm
				strip.position = out * (r * 1.04 + 0.03 * float(z % 2)) + Vector3(0, r * 0.05 - 0.09 * float(z), 0)
				strip.basis = Basis.looking_at(out, Vector3.UP)
				n.add_child(strip)
		return n)


## Floor art: a brushed enso circle holding 静 ("stillness"), set in front
## of the middle sand patch, over moss that drifts from shade to sun.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 2101
	# Moss in cushions: many small clumps of slightly different greens, with
	# darker hollows between them.
	art.worn(Color("56763a"), 0.25, 2.2, 21)
	for i in 1400:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 8.6 * sqrt(art.rng.randf())
		var c: Color = [Color("5f8242"), Color("7d9c58"), Color("688a48"), Color("8aa862")][art.rng.randi() % 4]
		art.blob(p, art.rng.randf_range(0.08, 0.22), art.ink(c, art.rng.randf_range(0.25, 0.5)), 0.3)
	# Stepping stones winding from the front edge round the middle to the back.
	var path: Array[Vector2] = []
	for i in 15:
		var k := float(i) / 14.0
		var a := lerpf(PI * 0.62, PI * 1.62, k)
		path.append(Vector2.from_angle(a) * lerpf(7.6, 6.9, sin(k * PI)) + Vector2(0.0, 0.0))
	for i in path.size():
		art.stone(path[i], art.rng.randf_range(0.26, 0.34), art.ink(Color("9a988c"), 0.75), 0.75, art.rng.randf() * TAU)
	# Pebbles and a few fallen pine needles in the moss.
	for i in 90:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 8.4 * sqrt(art.rng.randf())
		art.stone(p, art.rng.randf_range(0.03, 0.07), art.ink(Color("a8a496"), 0.6), 0.8)
	for i in 60:
		var p := Vector2.from_angle(art.rng.randf() * TAU) * 8.4 * sqrt(art.rng.randf())
		var a := art.rng.randf() * TAU
		art.draw_line(art.px(p), art.px(p + Vector2.from_angle(a) * 0.12), art.ink(Color("8a6a3a"), 0.4), 1.2)
	var ink := art.ink(Color("2f4a22"), 0.42)
	art.enso(Vector2(0.0, 0.95), 2.0, 0.34, ink, -PI / 2.0 + 0.45, TAU - 0.8)
	art.glyph("静", Vector2(0.0, 1.0), 2.1, ink)
	# A lip of darker moss and grit round every sand patch.
	for i in Rules.SAND_PATCH_CENTRES.size():
		art.ring(Rules.SAND_PATCH_CENTRES[i], Rules.SAND_PATCH_RADII[i] + 0.06, 0.12, art.ink(Color("4a5e34"), 0.4))
	art.worn(Color("94ab62"), 0.18, 0.9, 22)


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	var clip := arena_radius * TOP_SHARE
	for m in _clip_mats:
		m.set_shader_parameter("clip_radius", clip)
	for s in _stones:
		s.visible = Vector2(s.position.x, s.position.z).length() < clip - 0.3
	var props := hazard.get("stones") as LooseProps
	_big.update(props, delta)
	# A rolling stone kicks up sand where it ploughs through a patch.
	_puff_time -= delta
	if props != null and _puff_time <= 0.0:
		_puff_time = 0.06
		for i in props.count():
			var at := _big.shown(i)
			if props.is_on(i) and props.speed(i) > 0.6 and ZenHazard.in_sand(Vector3(at.x, 0.0, at.z)):
				_debris.burst(Vector3(at.x, 0.05, at.z), -props.vel[i], 3, _sand_puff, Vector3(0.06, 0.06, 0.06),
					Vector2(0.3, 1.2), Vector2(0.8, 2.0), Vector2(0.4, 0.7), "sphere", 1.2)


func on_event(ev: Dictionary) -> void:
	_big.react(ev)


func _clip_mat(shader: Shader, color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo", color)
	_clip_mats.append(m)
	return m


func _add_patch(centre: Vector3, radius: float, sand_mat: ShaderMaterial, index: int) -> void:
	var sand := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.01
	disc.radial_segments = 48
	disc.material = sand_mat
	sand.mesh = disc
	sand.position = centre + Vector3(0, SAND_Y, 0)
	add_child(sand)

	# Rake lines (SAND_SHADER): ripples round the stones, straight lines
	# across the middle, and lines following the patch's rim.
	sand.set_instance_shader_parameter("patch_radius", radius)
	sand.set_instance_shader_parameter("pebble", Vector2(0.32, 0.18) if radius >= 1.5 else Vector2(99.0, 99.0))
	sand.set_instance_shader_parameter("turn", float(index) * 0.7)

	# A low, flat stone at the heart of every patch; bigger patches get a
	# companion pebble so they do not all look the same.
	var stone := MeshInstance3D.new()
	var rock := SphereMesh.new()
	rock.radius = 0.3
	rock.height = 0.6
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = STONE if index % 2 == 0 else STONE_DARK
	rock_mat.roughness = 0.9
	rock.material = rock_mat
	stone.mesh = rock
	stone.position = centre + Vector3(0, 0.04, 0)
	stone.scale = Vector3(1.0, 0.4, 0.8)
	stone.rotation.y = float(index) * 1.3
	add_child(stone)
	_stones.append(stone)
	if radius >= 1.5:
		var pebble := MeshInstance3D.new()
		var small := SphereMesh.new()
		small.radius = 0.14
		small.height = 0.28
		small.material = rock_mat
		pebble.mesh = small
		pebble.position = centre + Vector3(0.32, 0.03, 0.18)
		pebble.scale = Vector3(1.0, 0.5, 1.0)
		add_child(pebble)
		_stones.append(pebble)


## Backdrop: a still, pale-green morning in the valley.
func backdrop_palette() -> Dictionary:
	return {
		"haze": Color("9da58a"),
		"mist": Color("eef0e0"),
		"mist_shade": Color("a9b39a"),
		"rock_top": MOSS,
	}


## Backdrop props: a white garden wall with a round moon gate under a dark tile
## cap, and stone lanterns, on crags among the bamboo.
func build_backdrop(bd: Backdrop) -> void:
	var plaster := bd.mat(Color("ece6d6"))
	var tile := bd.mat(Color("2f3b3a"))
	var stone := bd.mat(STONE)
	var stone_dark := bd.mat(STONE_DARK)

	var garden := bd.crag(Vector3(30, -17, -28), 6.0)
	var wall := Node3D.new()
	wall.rotation.y = 0.5
	garden.add_child(wall)
	const R := 1.7  # the gate's opening
	const CY := 2.1
	for x: float in [-1.0, 1.0]:  # wall either side of the opening
		bd.part(wall, BoxMesh.new(), plaster, Vector3(x * (R + 1.4), 2.1, 0)).scale = Vector3(2.8, 4.2, 0.4)
	bd.part(wall, BoxMesh.new(), plaster, Vector3(0, CY + R + 0.25, 0)).scale = Vector3(R * 2.0 + 0.2, 0.5, 0.4)
	bd.part(wall, BoxMesh.new(), plaster, Vector3(0, 0.2, 0)).scale = Vector3(R * 2.0 + 0.2, 0.4, 0.4)
	var ring := TorusMesh.new()
	ring.inner_radius = R
	ring.outer_radius = R + 0.3
	bd.part(wall, ring, stone_dark, Vector3(0, CY, 0), Vector3(PI / 2, 0, 0)).scale = Vector3(1.0, 0.7, 1.0)
	bd.part(wall, BoxMesh.new(), tile, Vector3(0, 4.45, 0)).scale = Vector3(9.0, 0.3, 0.9)
	bd.bamboo(garden, Vector3(-3.5, 0, 2.5), 5, 6.0)
	bd.bamboo(garden, Vector3(3.8, 0, -2.5), 4, 5.0)

	var spots: Array[Vector3] = [Vector3(-34, -14, -24), Vector3(-48, -24, 8), Vector3(6, -24, -50)]
	for spot in spots:
		var top := bd.crag(spot, 2.6)
		bd.part(top, bd.cyl(0.6, 0.7, 0.3, 6), stone, Vector3(0, 0.15, 0))
		bd.part(top, bd.cyl(0.18, 0.22, 1.2, 6), stone, Vector3(0, 0.9, 0))
		bd.part(top, bd.cyl(0.4, 0.4, 0.55, 6), stone_dark, Vector3(0, 1.75, 0))
		bd.part(top, bd.cyl(0.08, 0.75, 0.45, 6), stone, Vector3(0, 2.25, 0))
		bd.bamboo(top, Vector3(1.4, 0, 0.6), 3, 4.0, 0.6)
