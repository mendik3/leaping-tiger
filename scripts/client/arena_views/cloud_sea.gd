extends ArenaView
## The Sea of Clouds, the Pearl Dragon's arena in Boss Rush: a round floor of
## packed cloud high in a bright sky, with a few drifting clouds (flat islands
## at floor height) circling it on their paths, and a sea of cloud far below.
##
## The main floor is the client's platform disc, tinted cloud-white and
## scaled to the radius every frame, so the Crumbling rim (and Sudden death's
## shrink, were there one) shows with no extra state; soft billows ring its
## rim at the current radius. Each drifting cloud is drawn where the sim has it
## (CloudSea.path_center at the interpolated fight time plus its synced Cloud
## puff), its flat top at y = 0 so fighters stand on it, billows round its
## edge and beneath. While the dragon's body lies as a bridge, a faint gold
## strip marks the walkable footprint under it (the body itself is the Boss's
## view).
##
## Modelled pieces load from assets/arenas/cloud_sea/ when present and
## replace their primitive stand-ins: floor.glb, the main floor in metres, top
## at y = 0, cut into `core` and two rings of sectors, rim_1_xx and rim_2_xx,
## that drop away as the Crumbling rim passes them (Rules.CLOUD_SEA_FLOOR);
## drift_<k>.glb, drifting cloud k + 1 in metres, its origin at the centre of
## its top. Without them everything here is primitives.

const PIECES := "res://assets/arenas/cloud_sea/%s.glb"
const CLOUD_WHITE := Color("f4f1ea")
const CLOUD_SHADE := Color("c9d3e0")
const CLOUD_WARM := Color("f8e6cc")
const GOLD := Color("e9c46a")
## Billows round a rim: how many per metre of rim, and their size (m).
const BILLOWS_PER_M := 0.55
const BILLOW_R := 0.95
## The sea of cloud far below: its sunlit tops, the gold on slopes facing the
## low sun, lilac shadows, and the deep blue seen through its gaps.
const SEA_TOP := Color("ded4d8")
const SEA_LIT := Color("f4c48c")
const SEA_SHADE := Color("9896c4")
const SEA_DEEP := Color("55639f")
## The sea in the floor's shade, right under and round the arena.
const SEA_UNDER := Color("8a86b4")
## Heights of the deep, the sea and its nearer layer (m).
const SEA_DEEP_Y := -110.0
const SEA_Y := -44.0
const SEA_UPPER_Y := -26.0
## Cloud heaps rising out of the sea round the arena: x, top height, z,
## width (m). Their feet are in the sea; all well clear of the play area, and
## their tops far below the floor.
const TOWERS: Array[Vector4] = [Vector4(-62, -17, -58, 13), Vector4(30, -21, -78, 15),
	Vector4(78, -24, -30, 12), Vector4(-84, -22, 8, 12), Vector4(74, -27, 40, 11),
	Vector4(-46, -26, 62, 11), Vector4(-10, -14, -104, 19)]

## The sea of cloud (look only). Each layer is a sheet of heaped cumulus,
## shaded as a height field lit by a low golden sun, with its own aerial haze;
## billow 0 makes it the deep below the sea instead. Kept cheap: the height is
## worked out once per pixel, its slope coming from the domes themselves,
## with short 3-octave noise; cheap (Low quality) also drops the finer domes and
## the warp. Under the arena the sea lies in the floor's shade (darker, cooler),
## so the floor's edge and Telegraphs running off it stand out.
const SEA_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 top_col : source_color = vec4(1.0);
uniform vec4 lit_col : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform vec4 shade_col : source_color = vec4(0.6, 0.6, 0.8, 1.0);
uniform vec4 deep_col : source_color = vec4(0.3, 0.35, 0.6, 1.0);
uniform vec4 haze_col : source_color = vec4(0.9, 0.8, 0.7, 1.0);
uniform vec4 under_col : source_color = vec4(0.55, 0.55, 0.75, 1.0);
uniform float coverage = 0.45;
uniform float alpha_max = 1.0;
uniform float noise_scale = 0.02;
uniform vec2 drift = vec2(0.3, 0.1);
uniform float billow = 1.0;
uniform bool cheap = false;
uniform float under_r = 60.0;
uniform float under_strength = 0.5;
varying vec3 wpos;
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm3(vec2 p) {
	return noise(p) * 0.57 + noise(p * 2.03 + vec2(1.7, 9.2)) * 0.29 + noise(p * 4.1 + vec2(5.2, 1.3)) * 0.14;
}
// A dome in every cell of a jittered grid, blended by a smooth maximum so
// the seams between billows stay soft. Returns the height and its slope
// (worked out from the domes themselves, so there is one pass and no seams).
vec3 domes(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float wsum = 0.0;
	float hsum = 0.0;
	vec2 gsum = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			float k = hash(c);
			vec2 o = vec2(k, fract(k * 7.31 + 0.13));
			float r = 0.6 + 0.4 * fract(k * 13.7 + 0.41);
			float s = 0.55 + 0.45 * fract(k * 29.3 + 0.77);
			vec2 d = (vec2(float(x), float(y)) + o - f) / r;
			float t = 1.0 - dot(d, d);
			float h = 0.0;
			vec2 g = vec2(0.0);
			if (t > 0.0) {
				float st = sqrt(t);
				h = st * s;
				g = s * d / (r * max(st, 0.2));
			}
			float w = exp(10.0 * h);
			wsum += w;
			hsum += w * h;
			gsum += w * g;
		}
	}
	return vec3(hsum, gsum) / wsum;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = (wpos.xz + drift * TIME) * noise_scale;
	float far = smoothstep(50.0, 300.0, length(CAMERA_POSITION_WORLD - wpos));
	float r = length(UV - vec2(0.5)) * 2.0;
	float rim = 1.0 - smoothstep(0.7, 1.0, r);
	float under = (1.0 - smoothstep(under_r * 0.4, under_r, length(wpos.xz))) * under_strength;
	vec3 col;
	float a;
	if (billow > 0.5) {
		if (!cheap) {
			p += (vec2(noise(p * 0.5 + vec2(4.1, 1.3)), noise(p * 0.5 + vec2(8.7, 3.9))) - 0.5) * 0.8;
		}
		vec3 dh = domes(p) * (cheap ? 0.85 : 0.75);
		if (!cheap) {
			dh += domes(p * 2.4 + vec2(3.1, 7.7)) * vec3(0.12, 0.29, 0.29);
		}
		float h = dh.x + fbm3(p * 3.0) * 0.2;
		// Its slope in metres: the height field is 0.5 / noise_scale m tall.
		vec3 n = normalize(vec3(-dh.y * 0.5, 1.0, -dh.z * 0.5));
		float lit = clamp(dot(n, normalize(vec3(-0.6, 0.6, -0.5))) * 0.8 + 0.2, 0.0, 1.0);
		float body = smoothstep(coverage - 0.04, coverage + 0.1, h);
		float thick = smoothstep(coverage, coverage + 0.3, h);
		col = mix(shade_col.rgb, top_col.rgb, smoothstep(0.1, 0.85, lit));
		col = mix(col, lit_col.rgb, smoothstep(0.75, 1.0, lit) * 0.4 * (1.0 - under));
		// Thin edges let the low sun through: a warm glow; the hollows go lilac.
		col = mix(col, lit_col.rgb, (1.0 - thick) * 0.2 * (1.0 - under));
		col = mix(col, shade_col.rgb, (1.0 - smoothstep(coverage, coverage + 0.45, h)) * 0.2);
		a = body;
	} else {
		col = mix(deep_col.rgb, mix(deep_col.rgb, shade_col.rgb, 0.5), smoothstep(0.3, 0.8, noise(p * 2.0)));
		a = 1.0;
	}
	col = mix(col, under_col.rgb * mix(vec3(1.0), col, 0.35), under);
	ALBEDO = mix(col, haze_col.rgb, far * 0.8);
	ALPHA = a * alpha_max * rim;
}
"""

## The far cloud towers' puffs: lit gold on the sun's side, lilac in shade,
## lumpy with noise, melting into the sea at their feet and into the haze.
const TOWER_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 top_col : source_color = vec4(1.0);
uniform vec4 lit_col : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform vec4 shade_col : source_color = vec4(0.6, 0.6, 0.8, 1.0);
uniform vec4 haze_col : source_color = vec4(0.9, 0.8, 0.7, 1.0);
varying vec3 wpos;
varying vec3 wnorm;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wnorm);
	float lump = fbm(wpos.xz * 0.12 + wpos.y * 0.09);
	float lit = clamp(dot(n, normalize(vec3(-0.65, 0.5, -0.55))) * 0.5 + 0.5 + (lump - 0.5) * 0.35, 0.0, 1.0);
	vec3 col = mix(shade_col.rgb, top_col.rgb, smoothstep(0.25, 0.85, lit));
	col = mix(col, lit_col.rgb, smoothstep(0.7, 1.0, lit) * 0.6);
	// Their feet melt into the sea, and distance pales them into the haze.
	col = mix(col, mix(shade_col.rgb, haze_col.rgb, 0.5), 1.0 - smoothstep(-44.0, -30.0, wpos.y));
	float far = smoothstep(60.0, 320.0, length(CAMERA_POSITION_WORLD - wpos));
	ALBEDO = mix(col, haze_col.rgb, 0.1 + far * 0.55);
	// Soft, ragged silhouettes: each puff thins out toward its outline.
	float facing = abs(dot(n, normalize(CAMERA_POSITION_WORLD - wpos)));
	ALPHA = smoothstep(0.05, 0.55, facing + (lump - 0.5) * 0.4);
}
""" % Backdrop.NOISE_LIB

var _full_radius := 16.0
var _radius := 16.0
var _time := 0.0
var _floor_piece: Node3D
## floor.glb's rim sectors and the radius each starts at (it shows while the
## floor reaches past it).
var _rim_sectors: Array[Node3D] = []
var _rim_inner := PackedFloat32Array()
var _rim: Node3D           ## billows round the main floor, placed at the current radius
var _rim_billows: Array[MeshInstance3D] = []
var _rim_spin := PackedFloat32Array()
var _rim_at: Array[Vector3] = []  ## each rim billow: angle, how far out past the rim, height
var _clouds: Array[Node3D] = []
var _bridge_mesh: MeshInstance3D
var _bridge_shape: Array = []
var _billow_mesh: SphereMesh
var _billow_mat: StandardMaterial3D
var _top_mat: StandardMaterial3D
var _sea_mats: Array[ShaderMaterial] = []
var _upper_sea: MeshInstance3D


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_full_radius = float(Rules.boss_of_arena("cloud_sea").get("radius", Rules.CLOUD_SEA_FLOOR[0]))
	_radius = _full_radius
	_billow_mat = _cloud_mat(CLOUD_WHITE, 0.08)
	_billow_mesh = SphereMesh.new()
	_billow_mesh.radius = 1.0
	_billow_mesh.height = 2.0
	_billow_mesh.radial_segments = 14
	_billow_mesh.rings = 7
	_billow_mesh.material = _billow_mat

	var floor_piece := _piece("floor")
	if floor_piece != null:
		_floor_piece = floor_piece
		add_child(floor_piece)
		_find_rim(floor_piece)
		# The modelled floor replaces the client's platform disc.
		for m: StandardMaterial3D in [top, edge]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.albedo_color = Color(0, 0, 0, 0)
	else:
		top.albedo_color = CLOUD_WHITE
		top.roughness = 1.0
		top.emission_enabled = true
		top.emission = CLOUD_WARM
		top.emission_energy_multiplier = 0.12
		edge.albedo_color = CLOUD_SHADE
		edge.roughness = 1.0
		_bake_floor(top)
		_build_rim()

	_top_mat = _cloud_mat(CLOUD_WHITE, 0.12)
	for i in range(1, CloudSea.drifting_cloud_count() + 1):
		var c := _build_cloud(i)
		add_child(c)
		_clouds.append(c)

	_bridge_mesh = MeshInstance3D.new()
	_bridge_mesh.mesh = ImmediateMesh.new()
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(GOLD, 0.45)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bridge_mesh.material_override = gm
	_bridge_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bridge_mesh)


## floor.glb's rim sectors, rim_<ring>_<sector>: ring 1 from
## CLOUD_SEA_FLOOR's last step to the next, ring 2 from there to the edge.
func _find_rim(floor_piece: Node3D) -> void:
	var floors := Rules.CLOUD_SEA_FLOOR
	for n: Node in floor_piece.find_children("rim_*", "Node3D", true, false):
		var parts := String(n.name).split("_")
		if parts.size() < 3 or not parts[1].is_valid_int():
			continue
		var from := floors.size() - int(parts[1])  # ring 1 starts at the smallest floor
		if from < 0 or from >= floors.size():
			continue
		_rim_sectors.append(n as Node3D)
		_rim_inner.append(floors[from])


func _cloud_mat(c: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.emission_enabled = true
	m.emission = CLOUD_WARM
	m.emission_energy_multiplier = glow
	return m


## A modelled piece from assets/arenas/cloud_sea/, or null.
func _piece(id: String) -> Node3D:
	var path := PIECES % id
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


func _billow(parent: Node3D, at: Vector3, size: Vector3) -> MeshInstance3D:
	var b := MeshInstance3D.new()
	b.mesh = _billow_mesh
	b.position = at
	b.scale = size
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(b)
	return b


## Billows round the main floor's rim, low enough that they never hide a
## fighter's feet (their tops stay under the floor's surface plus a little).
func _build_rim() -> void:
	_rim = Node3D.new()
	add_child(_rim)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3307  # the look only: the same billows every time
	var n := int(TAU * _full_radius * BILLOWS_PER_M)
	for i in n:
		# An inner row hugging the rim and an outer, lower row of bigger and
		# smaller puffs, each nudged off the even spacing so it reads as cloud.
		var outer := i % 2 == 1
		var s := BILLOW_R * rng.randf_range(0.6, 1.25) * (1.25 if outer else 0.85)
		var b := _billow(_rim, Vector3.ZERO, Vector3(s * rng.randf_range(1.1, 1.6), s * 0.5, s))
		_rim_billows.append(b)
		_rim_spin.append(rng.randf() * TAU)
		_rim_at.append(Vector3((float(i) + rng.randf_range(-0.4, 0.4)) / float(n) * TAU,
			rng.randf_range(0.3, 0.9) if outer else rng.randf_range(-0.35, 0.05),
			rng.randf_range(-0.75, -0.55) if outer else rng.randf_range(-0.45, -0.35)))
	_place_rim(_radius)


func _place_rim(r: float) -> void:
	for i in _rim_billows.size():
		var at := _rim_at[i]  # angle, out past the rim, height
		var b := _rim_billows[i]
		b.position = Vector3(cos(at.x), 0.0, sin(at.x)) * (r + at.y) + Vector3.UP * at.z
		b.rotation.y = -at.x


## Drifting cloud i: its flat top (radius 1, scaled to the cloud's) with
## billows round its edge and a heap of them below, so it reads as a cloud
## floating apart from the main floor.
func _build_cloud(i: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Cloud%d" % i
	var r := float(Rules.CLOUD_SEA_CLOUDS[i - 1]["radius"])
	var piece := _piece("drift_%d" % (i - 1))
	if piece != null:
		root.add_child(piece)  # modelled at its own radius, in metres
		return root
	var top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = r * 0.97
	tm.bottom_radius = r * 0.85
	tm.height = 0.5
	tm.radial_segments = 40
	tm.material = _top_mat
	top.mesh = tm
	top.position.y = -0.25
	root.add_child(top)
	var n := maxi(8, int(TAU * r * BILLOWS_PER_M))
	for k in n:
		var a := TAU * float(k) / float(n)
		var s := BILLOW_R * (0.75 + 0.35 * absf(sin(float(k) * 1.9 + float(i))))
		_billow(root, Vector3(cos(a), 0.0, sin(a)) * (r - 0.1) + Vector3.UP * -0.38,
			Vector3(s * 1.2, s * 0.5, s))
	# Underneath: a rounded heap of billows, darker toward the bottom.
	var under := _cloud_mat(CLOUD_SHADE, 0.03)
	for k in 7:
		var a := TAU * float(k) / 7.0 + float(i)
		var d := r * (0.25 + 0.35 * float(k % 2))
		var b := _billow(root, Vector3(cos(a) * d, -0.75 - r * 0.18 - 0.3 * float(k % 3), sin(a) * d),
			Vector3(r * 0.45, r * 0.16, r * 0.45))  # its top stays under the cloud's
		b.material_override = under
	return root


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var sea := hazard as CloudSea
	for i in _rim_sectors.size():
		_rim_sectors[i].visible = arena_radius > _rim_inner[i] + 0.01
	if _rim != null and absf(arena_radius - _radius) > 0.001:
		_place_rim(arena_radius)
	_radius = arena_radius
	if _rim != null:
		# A slow breathing of the billows, only drawn.
		for i in _rim_billows.size():
			_rim_billows[i].position.y = _rim_at[i].z + 0.06 * sin(_time * 0.8 + _rim_spin[i])
	for n in _clouds.size():
		var i := n + 1
		var at := CloudSea.path_center(i, fight_time)
		if sea != null and n < sea.puff_off.size():
			at += sea.puff_off[n]
		_clouds[n].position = Vector3(at.x, 0.0, at.y)
		_clouds[n].rotation.y = -fight_time * 0.05 * float(1 + n % 2)
	_draw_bridge(sea)


## The walkable footprint of the dragon's body, as a faint gold strip.
func _draw_bridge(sea: CloudSea) -> void:
	var shape: Array = []
	if sea != null and sea.has_bridge():
		shape = [sea.bridge_width, sea.bridge.duplicate()]
	if shape == _bridge_shape:
		return
	_bridge_shape = shape
	var im := _bridge_mesh.mesh as ImmediateMesh
	im.clear_surfaces()
	if shape.is_empty():
		return
	var pts: Array = shape[1]
	var half := float(shape[0]) * 0.5
	if pts.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(1, pts.size()):
		var a: Vector2 = pts[k - 1]
		var b: Vector2 = pts[k]
		var side := (b - a).orthogonal().normalized() * half
		var q := [a + side, a - side, b - side, b + side]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var p: Vector2 = q[idx]
			im.surface_add_vertex(Vector3(p.x, 0.03, p.y))
	im.surface_end()


## The floor art: pale cloud with faint auspicious-cloud scrolls (xiangyun)
## and soft shadows, quiet enough that fighters and the dragon's lanes read.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 3301
	art.worn(Color("b9c6d6"), 0.18, 3.0, 31)
	art.worn(Color("fff6e4"), 0.22, 1.4, 32)
	var scroll := art.ink(Color("d9b56a"), 0.22)
	for k in 9:
		var at := Vector2(art.rng.randf_range(-8.0, 8.0), art.rng.randf_range(-8.0, 8.0))
		art.cloud(at, art.rng.randf_range(1.6, 2.6), 0.07, scroll, art.rng.randf() * TAU, art.rng.randf() < 0.5)
	for k in 6:
		var at := Vector2(art.rng.randf_range(-8.0, 8.0), art.rng.randf_range(-8.0, 8.0))
		art.soft_spot(at, art.rng.randf_range(1.5, 3.0), Color(Color("aebdd0"), 0.12))


## Backdrop: high above a sea of cloud at golden hour. The fight camera never
## sees the sky, so the light is painted into what lies below: warm gold on
## the cloud tops, cool lilac in their shadows, deep blue in the gaps. karst
## tints the horizon's ridge ring (seen only from the low cameras) a far,
## pale blue-violet, like peaks standing out of the clouds.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("3f78c8"),
		"sky_horizon": Color("ffcf94"),
		"haze": Color("e9cfb8"),
		"deep": Color("4b5aa0"),
		"mist": Color("fff3e2"),
		"mist_shade": Color("b7b4d8"),
		"karst": Color("9a9cc8"),
		"karst_top": Color("8d93c2"),
		"rock": CLOUD_SHADE,
		"rock_top": CLOUD_WHITE,
		"leaf": Color(1.0, 0.9, 0.7, 0.45),
		"glow": Color(0.3, 0.2, 0.1),
		"depths": false,
		"lake": false,
		"fog_begin": 70.0,
		"fog_end": 320.0,
		"fog_density": 0.3,
	}


## Backdrop: the sea of cloud far below in layers drifting at their own
## speeds (deep blue gaps, a sea of heaped cumulus lit gold from the low sun,
## a sparser nearer layer, a thin veil of mist just under the floor), and
## soft cloud heaps rising out of it well clear of the play area. The sea
## layers and heaps are unshaded and paint their own aerial haze, so the
## scene's fog never greys them; they stay lower in contrast than the floor.
## BackdropScenery adds nothing here (no dojo hall). Low quality takes the
## sea's cheap path and drops the nearer layer.
func build_backdrop(bd: Backdrop) -> void:
	_sea_mats.clear()
	var sea := Shader.new()
	sea.code = SEA_SHADER
	# The deep: blue-violet far below, seen through the gaps.
	_sea_layer(bd, sea, SEA_DEEP_Y, 900.0, 0.0, 1.0, 0.012, Vector2(0.15, 0.05), 0.0, -3)
	# The sea itself, and (above Low quality) a sparser, nearer layer drifting
	# faster over it.
	_sea_layer(bd, sea, SEA_Y, 700.0, 0.3, 1.0, 0.035, Vector2(0.35, 0.12), 1.0, -2)
	_upper_sea = _sea_layer(bd, sea, SEA_UPPER_Y, 420.0, 0.62, 0.8, 0.05, Vector2(0.8, 0.25), 1.0, -1)
	_build_towers(bd)
	# A thin veil of mist just under the floor, so the floor floats; faint, so
	# it doesn't pale the shade the floor's edge stands out against.
	var veil := bd.noise_sheet(Vector3(0, -10.0, 0), 160.0, Color("f4ecee"), Color("c9c3e0"), 0.66, 0.18,
		Vector2(0.6, 0.15))
	var vm := veil.material_override as ShaderMaterial
	vm.set_shader_parameter("edge_fade", 0.7)
	vm.render_priority = -1
	var settings := GameSettings.current()
	if not settings.changed.is_connected(_on_setting_changed):
		settings.changed.connect(_on_setting_changed)
	_apply_quality()


## Low quality: the cheap sea path and no nearer layer. Follows a change made
## mid-Match.
func _apply_quality() -> void:
	var low := int(GameSettings.current().get_value("video/quality")) == 0
	for m in _sea_mats:
		m.set_shader_parameter("cheap", low)
	if is_instance_valid(_upper_sea):
		_upper_sea.visible = not low


func _on_setting_changed(key: String) -> void:
	if key == "video/quality":
		_apply_quality()


func _sea_layer(bd: Backdrop, sh: Shader, y: float, size: float, coverage: float, alpha: float,
		noise_scale: float, drift: Vector2, billow: float, priority: int) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = priority  # drawn before every other see-through thing
	m.set_shader_parameter("coverage", coverage)
	m.set_shader_parameter("alpha_max", alpha)
	m.set_shader_parameter("noise_scale", noise_scale)
	m.set_shader_parameter("drift", drift)
	m.set_shader_parameter("billow", billow)
	m.set_shader_parameter("top_col", SEA_TOP)
	m.set_shader_parameter("lit_col", SEA_LIT)
	m.set_shader_parameter("shade_col", SEA_SHADE)
	m.set_shader_parameter("deep_col", SEA_DEEP)
	m.set_shader_parameter("under_col", SEA_UNDER)
	m.set_shader_parameter("haze_col", bd.colour("haze"))
	# The floor's shade reaches further on the far sea than on the near layer.
	m.set_shader_parameter("under_r", 2.2 * _full_radius * (-y / -SEA_Y) + 20.0)
	_sea_mats.append(m)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	return bd.part(bd.layer, plane, m, Vector3(0, y, 0))


## Towering cumulus far off round the arena, rising out of the sea: clusters
## of puffs in one MultiMesh (one draw call), lit gold from the low sun.
func _build_towers(bd: Backdrop) -> void:
	var sh := Shader.new()
	sh.code = TOWER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("top_col", SEA_TOP)
	m.set_shader_parameter("lit_col", SEA_LIT)
	m.set_shader_parameter("shade_col", SEA_SHADE)
	m.set_shader_parameter("haze_col", bd.colour("haze"))
	m.render_priority = -1
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 16
	puff.rings = 8
	var xforms: Array[Transform3D] = []
	for t in TOWERS:
		var base := Vector3(t.x, SEA_Y, t.z)
		var h := t.y - SEA_Y
		var w := t.w
		var n := 22
		for k in n:
			var f := float(k) / float(n - 1)
			var up := pow(f, 0.8) * h
			var r := w * (0.75 - 0.4 * f) * bd.rand(0.6, 1.0)
			var off := Vector3(bd.rand(-1.0, 1.0), 0, bd.rand(-1.0, 1.0)) * w * (0.8 - 0.4 * f)
			xforms.append(Transform3D(Basis.from_scale(Vector3(r, r * 0.8, r)), base + off + Vector3.UP * up))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = puff
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var drift := Node3D.new()
	bd.layer.add_child(drift)
	bd.orbit(drift, 0.004)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.add_child(mi)
