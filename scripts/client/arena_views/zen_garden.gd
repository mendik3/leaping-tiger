extends ArenaView
## Zen Garden: a moss-green platform with pale raked-sand patches, drawn
## exactly where Rules.SAND_PATCH_* puts them, each with concentric rake lines
## and a low stone at its heart. Sand and lines are cut off at the arena edge,
## so they shrink with the platform in sudden death.
##
## The garden's big round stone (a sacred stone, roped with a shimenawa and
## paper streamers) is drawn from the synced LooseProps (PropsView): it rolls
## when struck, throwing up sand and grit, and tumbles off the edge.

const ZenHazard := preload("res://scripts/shared/hazards/zen_garden.gd")

const MOSS := Color("6f8f4e")
const STONE_EDGE := Color("8a8a80")
const SAND := Color("e8dfc8")
const RAKE := Color("c9bc9c")
const STONE := Color("6b6a66")
const STONE_DARK := Color("54534f")
## Gap between rake lines, in metres.
const RAKE_GAP := 0.3
## Top of the platform disc is at about y = 0.015.
const SAND_Y := 0.02
## The platform's top disc is drawn at this share of the arena radius.
const TOP_SHARE := 0.95

const CLIP_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color;
uniform float clip_radius = 100.0;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (length(world_pos.xz) > clip_radius) {
		discard;
	}
	ALBEDO = albedo.rgb;
	ROUGHNESS = 1.0;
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
	shader.code = CLIP_SHADER
	var sand_mat := _clip_mat(shader, SAND)
	var rake_mat := _clip_mat(shader, RAKE)
	for i in Rules.SAND_PATCH_CENTRES.size():
		var c: Vector2 = Rules.SAND_PATCH_CENTRES[i]
		var r: float = Rules.SAND_PATCH_RADII[i]
		_add_patch(Vector3(c.x, 0.0, c.y), r, sand_mat, rake_mat, i)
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
	_big.wake_glyph = "武"  # its seal when awakened (AwakenMark)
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
	var ink := art.ink(Color("2f4a22"), 0.42)
	art.enso(Vector2(0.0, 0.95), 2.0, 0.34, ink, -PI / 2.0 + 0.45, TAU - 0.8)
	art.glyph("静", Vector2(0.0, 1.0), 2.1, ink)
	art.worn(Color("56763a"), 0.25, 2.2, 21)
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


func _add_patch(centre: Vector3, radius: float, sand_mat: ShaderMaterial, rake_mat: ShaderMaterial, index: int) -> void:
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

	# Rake lines: concentric grooves around the stone, as in a karesansui.
	var ring_r := 0.45
	while ring_r < radius - 0.08:
		var line := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = ring_r - 0.025
		torus.outer_radius = ring_r + 0.025
		torus.rings = 64
		torus.ring_segments = 4
		torus.material = rake_mat
		line.mesh = torus
		line.position = centre + Vector3(0, SAND_Y + 0.005, 0)
		line.scale = Vector3(1.0, 0.25, 1.0)
		add_child(line)
		ring_r += RAKE_GAP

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
