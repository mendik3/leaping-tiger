class_name GolfFuScenery
extends Node3D
## The scenery round a winding Golf-Fu hole (client only, look only; the
## simulation never knows about it). Each of the nine holes has its own mood
## (docs/golf-fu-course.md): its sky, haze and light (through the Backdrop's
## palette, see palette()), and here:
##
## - the surface far below the fairway, one painted plane kept under the
##   camera as it travels the hole and patterned in world space, so it never
##   ends and never slides: ink-wash water with ripples, lotus pads, lantern
##   glints and foam, or lava seams in basalt, a sunset sea of clouds, moonlit
##   ice. It fades into the haze with distance.
## - a sheet of mist drifting a little above it (it parallaxes against the
##   surface as the camera moves);
## - set pieces standing in it along the whole hole (rocks, cedars, basalt
##   spires, bamboo, dragon boats, cloud puffs), two MultiMeshes, kept low
##   near the course and taller only far from it, so none hides the fairway
##   from the steep course camera;
## - a ring of painted ridges and a sun or moon on the horizon, kept centred
##   on the camera (seen when the camera comes down for the winner).
##
## About six draw calls. The camera only ever looks one way (toward -z), so
## the planes sit centred a little ahead of it.

const SURFACE_SIZE := 1400.0
const MIST_RISE := 1.6  ## m the mist sheet floats above the surface
const RING_RADIUS := 460.0
const RING_HEIGHT := 150.0
const MARGIN := 70.0  ## m round the hole's outline that set pieces fill
const AHEAD := 40.0  ## m ahead of the camera (-z) the planes are centred

## Per hole. sky: the Backdrop palette (sky_top, sky_horizon, haze, mist,
## ambient, sun...). surface: mode (0 water, 1 lava, 2 clouds, 3 ice) and its
## colours and amounts. low/tall: the set pieces' kind and colours. far/near:
## the horizon ridges; disc: the sun or moon (colour, angle from -z in
## degrees, height 0..1, size).
const LOOKS := {
	# Misty jade dawn in a bamboo grove: gold light, soft greens and creams.
	"bamboo_bend": {
		"sky": {"sky_top": Color("5f9e8c"), "sky_horizon": Color("f4d9a0"), "haze": Color("c4c49a"),
			"mist": Color("f2ead0"), "mist_shade": Color("b8b892"), "ambient": Color(0.72, 0.76, 0.7),
			"ambient_energy": 0.75, "sun": Color("fff0d0"), "sun_energy": 1.0},
		"mode": 0, "deep": Color("2f5f55"), "shallow": Color("4f8a74"), "sky_col": Color("d9d8b0"),
		"ink": Color("1f4038"), "glow": Color("ffe6a0"), "pad": Color("5a8a40"), "accent": Color("f0a8b8"),
		"pads": 0.4, "glows": 0.0, "foam": 0.0, "flow": Vector2(0.25, 0.05), "mist_alpha": 0.4,
		"low": "rock", "low_col": [Color("6f7a5a"), Color("5a7a48")], "tall": "stalk",
		"tall_col": [Color("7ea052"), Color("5f8a44")],
		"far": Color("a8bc9c"), "near": Color("557a62"), "disc": [Color("fff2c8"), 25.0, 0.22, 0.05]},
	# Warm lantern-lit evening in a palace garden: koi water, red lanterns.
	"lantern_banks": {
		"sky": {"sky_top": Color("2d3a66"), "sky_horizon": Color("e99a6a"), "haze": Color("5c5068"),
			"mist": Color("a493aa"), "mist_shade": Color("5a4e68"), "ambient": Color(0.66, 0.64, 0.82),
			"ambient_energy": 0.72, "sun": Color("ffc89a"), "sun_energy": 0.88},
		"mode": 0, "deep": Color("16283a"), "shallow": Color("2a4a5a"), "sky_col": Color("a87a78"),
		"ink": Color("0e1822"), "glow": Color("ff9a48"), "pad": Color("2f5a3a"), "accent": Color("f08a5a"),
		"pads": 0.3, "glows": 0.22, "foam": 0.0, "flow": Vector2(0.15, 0.0), "mist_alpha": 0.3,
		"low": "rock", "low_col": [Color("4a4a58"), Color("3a5048")], "tall": "willow",
		"tall_col": [Color("3f6a48"), Color("4f7a50")],
		"far": Color("6a5f80"), "near": Color("38364f"), "disc": [Color("ffb070"), -30.0, 0.05, 0.07]},
	# A moonlit winter palace: snow, ice, braziers.
	"jade_pavilion": {
		"sky": {"sky_top": Color("101a38"), "sky_horizon": Color("4a6390"), "haze": Color("3e4e6c"),
			"mist": Color("b4c2d8"), "mist_shade": Color("5a6a88"), "ambient": Color(0.62, 0.7, 0.92),
			"ambient_energy": 0.78, "sun": Color("dce6ff"), "sun_energy": 0.82},
		"mode": 3, "deep": Color("2a3c58"), "shallow": Color("566e8a"), "sky_col": Color("8aa0c4"),
		"ink": Color("9fb4d0"), "glow": Color("ffb85a"), "pad": Color("c4d0e2"), "accent": Color("ffffff"),
		"pads": 0.0, "glows": 0.05, "foam": 0.0, "flow": Vector2.ZERO, "mist_alpha": 0.25,
		"low": "rock", "low_col": [Color("c8d2e0"), Color("a8b6cc")], "tall": "pine",
		"tall_col": [Color("2c4a46"), Color("365650")],
		"far": Color("4c5d80"), "near": Color("26324e"), "disc": [Color("f4f2e6"), 20.0, 0.3, 0.07]},
	# Festival afternoon at a drum temple: an orange haze, streamers.
	"thunder_drums": {
		"sky": {"sky_top": Color("7c7a9a"), "sky_horizon": Color("ffb46a"), "haze": Color("d8946a"),
			"mist": Color("f6cfa0"), "mist_shade": Color("c08a6a"), "ambient": Color(0.82, 0.72, 0.62),
			"ambient_energy": 0.75, "sun": Color("ffd8a0"), "sun_energy": 1.05},
		"mode": 0, "deep": Color("6a4636"), "shallow": Color("a06a44"), "sky_col": Color("e8a870"),
		"ink": Color("3a2018"), "glow": Color("ffcf6a"), "pad": Color("c8402e"), "accent": Color("ffd24a"),
		"pads": 0.22, "glows": 0.0, "foam": 0.0, "flow": Vector2(0.3, 0.1), "mist_alpha": 0.35,
		"low": "rock", "low_col": [Color("8a6450"), Color("7a5a48")], "tall": "banner",
		"tall_col": [Color("b3352a"), Color("d8a040")],
		"far": Color("c08870"), "near": Color("8a5a4c"), "disc": [Color("fff0c0"), -20.0, 0.35, 0.05],
		"fireworks": 0.6},
	# A misty mountain monastery at dusk: cedar, incense, violet peaks.
	"bell_temple": {
		"sky": {"sky_top": Color("3a3466"), "sky_horizon": Color("e0a08a"), "haze": Color("7a6a8c"),
			"mist": Color("c8b8d0"), "mist_shade": Color("7a6a90"), "ambient": Color(0.72, 0.68, 0.86),
			"ambient_energy": 0.74, "sun": Color("ffc8a0"), "sun_energy": 0.92},
		"mode": 0, "deep": Color("2c2a48"), "shallow": Color("4a4868"), "sky_col": Color("a88ca8"),
		"ink": Color("1c1a30"), "glow": Color("ffc46a"), "pad": Color("3a4a40"), "accent": Color("e0c080"),
		"pads": 0.0, "glows": 0.07, "foam": 0.0, "flow": Vector2(0.1, 0.0), "mist_alpha": 0.5,
		"low": "rock", "low_col": [Color("5a5468"), Color("4a5050")], "tall": "cedar",
		"tall_col": [Color("2a3a38"), Color("34443e")],
		"far": Color("8a7aa8"), "near": Color("4a4270"), "disc": [Color("ffd0a8"), 35.0, 0.08, 0.06]},
	# Lantern-festival night on the river: dragon boats, floating lanterns.
	"river_festival": {
		"sky": {"sky_top": Color("0c1430"), "sky_horizon": Color("3e3a6a"), "haze": Color("26304c"),
			"mist": Color("6a7898"), "mist_shade": Color("2e3850"), "ambient": Color(0.6, 0.64, 0.88),
			"ambient_energy": 0.74, "sun": Color("ccd4ff"), "sun_energy": 0.82},
		"mode": 0, "deep": Color("0f2a38"), "shallow": Color("1f4c55"), "sky_col": Color("4a5a80"),
		"ink": Color("08141c"), "glow": Color("ffaa44"), "pad": Color("2a4a3a"), "accent": Color("ff6a4a"),
		"pads": 0.0, "glows": 0.4, "foam": 0.0, "flow": Vector2(0.6, 0.0), "mist_alpha": 0.2,
		"low": "rock", "low_col": [Color("2e3440"), Color("38404a")], "tall": "boat",
		"tall_col": [Color("a8302a"), Color("2f7a5a")],
		"far": Color("2e3a5c"), "near": Color("18203a"), "disc": [Color("f6f0dc"), -25.0, 0.32, 0.05],
		"fireworks": 1.0},
	# Ember twilight on volcanic heights: basalt, lava seams far below, ash.
	"dragon_spine": {
		"sky": {"sky_top": Color("2a1a34"), "sky_horizon": Color("c8603a"), "haze": Color("4a2e30"),
			"mist": Color("8a6a64"), "mist_shade": Color("4a3436"), "ambient": Color(0.78, 0.64, 0.64),
			"ambient_energy": 0.74, "sun": Color("ffb890"), "sun_energy": 0.92},
		"mode": 1, "deep": Color("16121a"), "shallow": Color("34282c"), "sky_col": Color("5a3a3a"),
		"ink": Color("0c0a0e"), "glow": Color("e2581c"), "pad": Color("3a2a2a"), "accent": Color("ffa040"),
		"pads": 0.0, "glows": 0.0, "foam": 0.0, "flow": Vector2(0.05, 0.0), "mist_alpha": 0.3,
		"low": "rock", "low_col": [Color("2a2428"), Color("3a3034")], "tall": "spire",
		"tall_col": [Color("221c22"), Color("2e262c")],
		"far": Color("5a3038"), "near": Color("2a161c"), "disc": [Color("ff9050"), 10.0, 0.04, 0.08]},
	# Bright mountain noon at a bamboo mill: white water, pines, spray.
	"waterfall_run": {
		"sky": {"sky_top": Color("4a92cc"), "sky_horizon": Color("d6ecf2"), "haze": Color("b4d0d4"),
			"mist": Color("f4fbff"), "mist_shade": Color("b0c8d0"), "ambient": Color(0.76, 0.8, 0.86),
			"ambient_energy": 0.8, "sun": Color("fffaf0"), "sun_energy": 1.08},
		"mode": 0, "deep": Color("2b6a74"), "shallow": Color("4a9a9c"), "sky_col": Color("c8eaee"),
		"ink": Color("1e5058"), "glow": Color("ffffff"), "pad": Color("e8f8fa"), "accent": Color("ffffff"),
		"pads": 0.0, "glows": 0.0, "foam": 0.55, "flow": Vector2(2.4, 0.3), "mist_alpha": 0.3,
		"low": "rock", "low_col": [Color("6a7a70"), Color("4f7a50")], "tall": "pine",
		"tall_col": [Color("2f5a46"), Color("3a6a4e")],
		"far": Color("9cbcc6"), "near": Color("4f7f6a"), "disc": [Color("fffbe8"), 15.0, 0.6, 0.04]},
	# Golden sunset above a sea of clouds: pink peaks far off.
	"cloud_stair": {
		"sky": {"sky_top": Color("4a5a9a"), "sky_horizon": Color("ffb878"), "haze": Color("e2aca0"),
			"mist": Color("fff0e4"), "mist_shade": Color("c8a0b0"), "ambient": Color(0.86, 0.76, 0.78),
			"ambient_energy": 0.8, "sun": Color("ffd0a0"), "sun_energy": 1.0},
		"mode": 2, "deep": Color("8a78a8"), "shallow": Color("f0d4d4"), "sky_col": Color("ffd8b0"),
		"ink": Color("5a4a7a"), "glow": Color("ffdc98"), "pad": Color("ffffff"), "accent": Color("ffffff"),
		"pads": 0.0, "glows": 0.0, "foam": 0.0, "flow": Vector2(0.5, 0.15), "mist_alpha": 0.35,
		"low": "puff", "low_col": [Color("f6e0e0"), Color("e8c8d4")], "tall": "none",  # the horizon ring carries its pink peaks
		
		"tall_col": [Color("c88aa0"), Color("b07a98")],
		"far": Color("e0a0b0"), "near": Color("a87090"), "disc": [Color("fff0c0"), -15.0, 0.1, 0.09]},
}

var _look: Dictionary = {}
var _surface: MeshInstance3D
var _mist: MeshInstance3D
var _ring: MeshInstance3D
var _water_y := 0.0


## The Backdrop palette for a hole (its sky, haze, fog and light).
static func palette(course: String) -> Dictionary:
	var look: Dictionary = LOOKS.get(course, LOOKS["bamboo_bend"])
	var p: Dictionary = (look["sky"] as Dictionary).duplicate()
	p.merge({"depths": false, "underside": false, "leaves": false, "ridges": false,
		# The fairway sits 34-60 m from the course camera: keep it out of the fog.
		"fog_begin": 70.0, "fog_end": 380.0, "fog_density": 0.85, "fog_height_density": 0.0,
		"deep": look["deep"]}, true)
	return p


## Builds it all for a hole whose surface lies at water_y.
func build(course: String, spec: Dictionary, outline: Array[Vector2], water_y: float) -> void:
	name = "GolfFuScenery"
	_look = LOOKS.get(course, LOOKS["bamboo_bend"])
	_water_y = water_y
	var sky: Dictionary = _look["sky"]
	_surface = _plane(SURFACE_SHADER, water_y, -10)
	var m := _surface.material_override as ShaderMaterial
	m.set_shader_parameter("mode", int(_look["mode"]))
	for k: String in ["deep", "shallow", "ink", "glow", "pad", "accent"]:
		m.set_shader_parameter(k + "_col", _look[k])
	m.set_shader_parameter("sky_col", _look["sky_col"])
	for k: String in ["pads", "glows", "foam"]:
		m.set_shader_parameter(k, float(_look[k]))
	m.set_shader_parameter("flow", _look["flow"])
	_mist = _plane(MIST_SHADER, water_y + MIST_RISE, -9)
	var mm := _mist.material_override as ShaderMaterial
	mm.set_shader_parameter("light_col", sky["mist"])
	mm.set_shader_parameter("shade_col", sky["mist_shade"])
	mm.set_shader_parameter("alpha_max", float(_look["mist_alpha"]))
	mm.set_shader_parameter("drift", (_look["flow"] as Vector2) * 0.5 + Vector2(0.4, 0.15))
	_build_ring(sky)
	_build_pieces(spec, outline)
	_follow()


func _process(_delta: float) -> void:
	_follow()


## Keeps the planes and the ring under and round the camera.
func _follow() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or _surface == null:
		return
	var at := cam.global_position
	_surface.global_position = Vector3(at.x, _water_y, at.z - AHEAD)
	_mist.global_position = Vector3(at.x, _water_y + MIST_RISE, at.z - AHEAD)
	_ring.global_position = Vector3(at.x, _water_y + RING_HEIGHT * 0.5 - 6.0, at.z)


## One compiled Shader per shader text, shared by every hole (they differ
## only in their material's parameters), so moving to the next hole on the
## full course doesn't compile them again.
static var _shaders: Dictionary = {}


static func _shader(code: String) -> Shader:
	var sh: Shader = _shaders.get(code)
	if sh == null:
		sh = Shader.new()
		sh.code = code
		_shaders[code] = sh
	return sh


func _plane(code: String, y: float, priority: int) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(SURFACE_SIZE, SURFACE_SIZE)
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	m.render_priority = priority
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position.y = y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 64.0
	add_child(mi)
	return mi


func _build_ring(sky: Dictionary) -> void:
	var ring := CylinderMesh.new()
	ring.top_radius = RING_RADIUS
	ring.bottom_radius = RING_RADIUS
	ring.height = RING_HEIGHT
	ring.cap_top = false
	ring.cap_bottom = false
	ring.radial_segments = 64
	ring.rings = 1
	var m := ShaderMaterial.new()
	m.shader = _shader(RING_SHADER)
	m.render_priority = -20
	var haze: Color = sky["haze"]
	var horizon: Color = sky["sky_horizon"]
	m.set_shader_parameter("far_col", (_look["far"] as Color).lerp(haze, 0.2))
	m.set_shader_parameter("near_col", _look["near"])
	m.set_shader_parameter("haze_col", haze.lerp(horizon, 0.3))
	var disc: Array = _look["disc"]
	m.set_shader_parameter("disc_col", disc[0])
	m.set_shader_parameter("disc_angle", deg_to_rad(float(disc[1])))
	m.set_shader_parameter("disc_h", float(disc[2]))
	m.set_shader_parameter("disc_r", float(disc[3]))
	m.set_shader_parameter("fireworks", float(_look.get("fireworks", 0.0)))
	_ring = MeshInstance3D.new()
	_ring.mesh = ring
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_ring.extra_cull_margin = 1024.0
	add_child(_ring)


## Rocks and puffs near the course (low enough not to hide it), and the
## tall pieces only well away from it, scattered over the hole's whole extent.
func _build_pieces(spec: Dictionary, outline: Array[Vector2]) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p: Vector2 in outline:
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2(MARGIN, MARGIN)
	hi += Vector2(MARGIN, MARGIN * 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(spec.get("title", "")) + 31
	var density := clampf(GameSettings.particle_density(), 0.35, 1.0)
	var area := (hi.x - lo.x) * (hi.y - lo.y)
	var low_n := int(area / 120.0 * density)
	var tall_n := int(area / 260.0 * density)
	var low_kind := String(_look["low"])
	var tall_kind := String(_look["tall"])
	var low: Array[Transform3D] = []
	var low_c: Array[Color] = []
	var tall: Array[Transform3D] = []
	var tall_c: Array[Color] = []
	var lc: Array = _look["low_col"]
	var tc: Array = _look["tall_col"]
	for i in low_n * 3:
		if low.size() >= low_n:
			break
		var at := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		var room := -GolfFu.edge_room(spec, at)
		var s := rng.randf_range(0.6, 1.0) * (1.0 + clampf(room / 20.0, 0.0, 2.0))
		var height := (1.1 if low_kind == "rock" else 0.8) * s
		if room < 2.5 + height:
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(1.0, 2.2), height, s * rng.randf_range(0.9, 1.6)))
		low.append(Transform3D(b, Vector3(at.x, _water_y + (-0.2 if low_kind == "rock" else 0.3), at.y)))
		low_c.append((lc[0] as Color).lerp(lc[1], rng.randf()))
	for i in tall_n * 4:
		if tall.size() >= tall_n:
			break
		var at := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		var room := -GolfFu.edge_room(spec, at)
		var t := _tall_shape(tall_kind, rng, room)
		if t.is_empty():
			continue
		var height := float(t[0])
		# Taller than the course only where the steep camera sees past it.
		if room < 4.0 + maxf(0.0, height - 2.5) * 1.4:
			continue
		# Boats lie along the river's flow (x); everything else turns freely.
		var yaw := rng.randf_range(-0.25, 0.25) if tall_kind == "boat" else rng.randf() * TAU
		var b := Basis(Vector3.UP, yaw) * Basis.from_scale(t[1] as Vector3)
		tall.append(Transform3D(b, Vector3(at.x, _water_y + float(t[2]), at.y)))
		tall_c.append((tc[0] as Color).lerp(tc[1], rng.randf()))
	_multi(_low_mesh(low_kind), low, low_c, low_kind == "puff")
	_multi(_tall_mesh(tall_kind), tall, tall_c, false)


## A tall piece's [height, scale, y offset], or [] to skip it here.
func _tall_shape(kind: String, rng: RandomNumberGenerator, room: float) -> Array:
	var grow := 1.0 + clampf(room / 30.0, 0.0, 1.5)
	match kind:
		"none":
			return []
		"boat":
			return [0.8, Vector3(1.0, 1.0, 1.0) * rng.randf_range(0.9, 1.3), 0.1]
		"banner":
			var h := rng.randf_range(4.0, 7.0)
			return [h, Vector3(1.0, h, 1.0), h * 0.5]
		"peak":
			if room < 30.0:
				return []  # peaks stand only well out in the cloud sea
			var h := rng.randf_range(6.0, 14.0) * grow
			return [h, Vector3(h * 0.4, h, h * 0.4), h * 0.5 - 2.0]
		"spire":
			var h := rng.randf_range(5.0, 14.0) * grow
			return [h, Vector3(h * 0.16, h, h * 0.16), h * 0.5 - 1.0]
		"stalk":
			var h := rng.randf_range(7.0, 11.0) * grow
			return [h, Vector3(1.0, h, 1.0), h * 0.5]
		_:  # cedar, pine, willow: a cone of foliage
			var h := rng.randf_range(5.0, 9.0) * grow
			var w := 0.55 if kind == "willow" else (0.28 if kind == "cedar" else 0.36)
			return [h, Vector3(h * w, h, h * w), h * 0.5]


func _low_mesh(kind: String) -> Mesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0 if kind == "puff" else 1.6
	m.radial_segments = 10
	m.rings = 5
	return m


func _tall_mesh(kind: String) -> Mesh:
	match kind:
		"boat":  # a long low hull: a capsule laid along x and flattened
			var c := CapsuleMesh.new()
			c.radius = 0.6
			c.height = 5.5
			c.radial_segments = 10
			c.rings = 2
			var st := SurfaceTool.new()
			st.create_from(c, 0)
			var arr := st.commit_to_arrays()
			var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var norms := arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
			for i in verts.size():
				verts[i] = Vector3(verts[i].y, minf(verts[i].x * 0.5, 0.12), -verts[i].z)
				norms[i] = Vector3(norms[i].y, norms[i].x, -norms[i].z).normalized()
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_TANGENT] = null
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			return mesh
		"banner":
			var b := BoxMesh.new()
			b.size = Vector3(0.7, 1.0, 0.06)
			return b
		"stalk":
			var c := CylinderMesh.new()
			c.top_radius = 0.13
			c.bottom_radius = 0.17
			c.height = 1.0
			c.radial_segments = 6
			c.rings = 1
			return c
		"spire":
			var c := CylinderMesh.new()
			c.top_radius = 0.55
			c.bottom_radius = 1.0
			c.height = 1.0
			c.radial_segments = 6
			c.rings = 1
			return c
		_:
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 1.0
			c.height = 1.0
			c.radial_segments = 8
			c.rings = 1
			return c


func _multi(mesh: Mesh, xf: Array[Transform3D], cols: Array[Color], soft: bool) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true  # the instance colours are written as sRGB
	mat.roughness = 0.95
	if soft:  # cloud puffs: lit softly, no hard terminator
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)


## The surface below the hole, painted in world space (see the class notes).
const SURFACE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform int mode = 0;
uniform vec4 deep_col : source_color;
uniform vec4 shallow_col : source_color;
uniform vec4 sky_col : source_color;
uniform vec4 ink_col : source_color;
uniform vec4 glow_col : source_color;
uniform vec4 pad_col : source_color;
uniform vec4 accent_col : source_color;
uniform float pads = 0.0;
uniform float glows = 0.0;
uniform float foam = 0.0;
uniform vec2 flow = vec2(0.2, 0.0);
varying vec3 wpos;
%s
vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}
// Distance to the nearest cell edge of a Voronoi pattern (cell size 1).
float cell_edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = g + hash2(i + g) - f;
			float d = dot(o, o);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return sqrt(d2) - sqrt(d1);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wpos);
	float grazing = pow(1.0 - clamp(to_cam.y, 0.0, 1.0), 3.0);
	vec3 col;
	if (mode == 1) {
		// Basalt far below with lava glowing in its seams.
		float n = fbm(p * 0.04);
		col = mix(deep_col.rgb, shallow_col.rgb, smoothstep(0.3, 0.75, n));
		// Warped, so the seams wander like cracks rather than tiles.
		vec2 w = p + (vec2(fbm(p * 0.05), fbm(p * 0.05 + 7.0)) - 0.5) * 14.0;
		float e = cell_edge(w * 0.11 + vec2(3.1, 7.7));
		float e2 = cell_edge(w * 0.31 + vec2(1.3, 2.9));
		float pulse = 0.8 + 0.2 * sin(t * 0.9 + n * 9.0);
		// Only some seams run hot; the rest are cold cracks.
		float hot = smoothstep(0.36, 0.56, fbm(p * 0.015 + 2.0));
		float seam = smoothstep(0.035, 0.0, e) * pulse;
		float fine = smoothstep(0.03, 0.0, e2) * 0.25 * hot;
		col = mix(col, ink_col.rgb, smoothstep(0.06, 0.0, e) * 0.5);
		col = mix(col, glow_col.rgb * 0.45, smoothstep(0.22, 0.0, e) * 0.3 * pulse * hot);
		col = mix(col, mix(glow_col.rgb, accent_col.rgb, seam * 0.4), clamp(seam * mix(0.06, 0.85, hot) + fine, 0.0, 1.0));
		col = mix(col, sky_col.rgb, grazing * 0.6);
	} else if (mode == 2) {
		// A sea of clouds lit by a low sun: gold tops, lavender hollows.
		vec2 q = p + flow * t;
		float n = fbm(q * 0.045) * 0.65 + fbm(q * 0.14 + 4.0) * 0.35;
		vec2 ql = q + vec2(-2.5, -1.5);
		float lit = fbm(ql * 0.045) * 0.65 + fbm(ql * 0.14 + 4.0) * 0.35;
		col = mix(deep_col.rgb, shallow_col.rgb, smoothstep(0.38, 0.56, n));
		col = mix(col, glow_col.rgb, clamp((n - lit) * 9.0, 0.0, 1.0) * smoothstep(0.45, 0.6, n) * 0.8);
		col = mix(col, ink_col.rgb, clamp((lit - n) * 8.0, 0.0, 1.0) * smoothstep(0.4, 0.55, n) * 0.4);
		col = mix(col, sky_col.rgb, grazing * 0.7);
	} else if (mode == 3) {
		// Moonlit ice: dark clear patches, cracks, drifts of snow.
		float n = fbm(p * 0.035);
		col = mix(deep_col.rgb, shallow_col.rgb, smoothstep(0.35, 0.7, n));
		vec2 w = p + (vec2(fbm(p * 0.06), fbm(p * 0.06 + 3.0)) - 0.5) * 10.0;
		float e = cell_edge(w * 0.07 + vec2(2.0, 5.0));
		float e2 = cell_edge(w * 0.23 + vec2(7.0, 1.0));
		float crazed = smoothstep(0.4, 0.65, fbm(p * 0.02 + 1.0));
		col = mix(col, ink_col.rgb, smoothstep(0.03, 0.0, e) * 0.22 + smoothstep(0.025, 0.0, e2) * 0.15 * crazed);
		float drift = fbm(vec2(p.x * 0.05, p.y * 0.12) + 9.0);
		col = mix(col, pad_col.rgb, smoothstep(0.55, 0.7, drift) * 0.45);
		col = mix(col, sky_col.rgb, grazing * 0.6);
	} else {
		// Ink-wash water: broad tones, ripple strokes across, foam along the flow.
		vec2 q = p + flow * t;
		float n = fbm(q * 0.03);
		col = mix(deep_col.rgb, shallow_col.rgb, smoothstep(0.3, 0.75, n));
		float r = noise(q * vec2(0.08, 0.5) + vec2(0.0, t * 0.12));
		float stroke = smoothstep(0.04, 0.0, abs(r - 0.6)) * smoothstep(0.35, 0.7, noise(q * 0.045 + 3.1));
		col = mix(col, ink_col.rgb, stroke * 0.4);
		float r2 = noise(q * vec2(0.07, 0.45) + vec2(5.0, -t * 0.1));
		float glint = smoothstep(0.025, 0.0, abs(r2 - 0.55)) * smoothstep(0.5, 0.8, noise(q * 0.05 + 8.0));
		col = mix(col, sky_col.rgb, glint * 0.35);
		if (foam > 0.0) {
			vec2 fq = p + flow * t * 1.3;
			float f = fbm(vec2(fq.x * 0.06, fq.y * 0.45));
			float f2 = fbm(fq * 0.03 + 2.0);
			col = mix(col, pad_col.rgb, smoothstep(0.55, 0.72, f) * smoothstep(0.35, 0.6, f2) * foam);
		}
		if (pads > 0.0) {
			// Lotus pads (or petals and streamers) resting on the water.
			vec2 c = floor(p / 7.0);
			vec2 h = hash2(c);
			if (hash2(c + 17.0).x < pads) {
				vec2 centre = (c + 0.25 + 0.5 * h) * 7.0;
				vec2 d = p - centre;
				float rad = mix(0.7, 1.6, hash2(c + 3.0).y);
				float ang = atan(d.y, d.x) + h.x * 6.28;
				float notch = step(0.25, abs(mod(ang, 6.2832) - 3.1416));
				float pad = smoothstep(rad, rad - 0.08, length(d)) * notch;
				vec3 pc = mix(pad_col.rgb, pad_col.rgb * 0.7, smoothstep(rad * 0.5, rad, length(d)));
				col = mix(col, pc, pad * 0.9);
				if (h.y > 0.6) {
					col = mix(col, accent_col.rgb, smoothstep(0.38, 0.28, length(d - vec2(0.2, -0.1))) * 0.9);
				}
			}
		}
		col = mix(col, sky_col.rgb, grazing * 0.75);
		if (glows > 0.0) {
			// Lanterns drifting on the water: a warm dot and its long reflection.
			vec2 c = floor(q / 9.0);
			vec2 h = hash2(c + 5.0);
			if (hash2(c + 41.0).y < glows) {
				vec2 d = q - (c + 0.2 + 0.6 * h) * 9.0;
				float flick = 0.85 + 0.15 * sin(t * 3.0 + h.x * 20.0);
				float dot_ = exp(-dot(d, d) * 3.0);
				float streak = exp(-(d.x * d.x * 4.0 + d.y * d.y * 0.08)) * step(0.0, d.y);
				col += glow_col.rgb * (dot_ * 0.8 + streak * 0.25) * flick;
			}
		}
	}
	ALBEDO = col;
}
""" % Backdrop.NOISE_LIB

## Mist lying over the surface, drifting in soft patches.
const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 light_col : source_color = vec4(1.0);
uniform vec4 shade_col : source_color = vec4(0.6, 0.6, 0.7, 1.0);
uniform float alpha_max = 0.4;
uniform vec2 drift = vec2(0.5, 0.2);
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 q = wpos.xz + drift * TIME;
	float n = fbm(vec2(q.x * 0.012, q.y * 0.03));
	float m = smoothstep(0.42, 0.75, n);
	ALBEDO = mix(shade_col.rgb, light_col.rgb, smoothstep(0.5, 0.8, n));
	ALPHA = m * alpha_max;
}
""" % Backdrop.NOISE_LIB

## The horizon: layers of painted ridges round the camera, a sun or moon
## behind them, and (on a festival night) fireworks blooming far off.
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform vec4 far_col : source_color;
uniform vec4 near_col : source_color;
uniform vec4 haze_col : source_color;
uniform vec4 disc_col : source_color;
uniform float disc_angle = 0.0;
uniform float disc_h = 0.2;
uniform float disc_r = 0.05;
uniform float fireworks = 0.0;
varying vec3 lpos;
%s
void vertex() {
	lpos = VERTEX;
}
void fragment() {
	float a = atan(lpos.x, -lpos.z);
	float h = lpos.y / %f + 0.5;
	vec3 col = vec3(0.0);
	float hit = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i) / 2.0;
		vec2 q = vec2(cos(a), sin(a)) * mix(2.4, 4.6, k) + vec2(float(i) * 3.7, float(i) * 1.3);
		float top = mix(0.22, 0.08, k) + pow(fbm(q), 2.2) * mix(0.75, 0.45, k);
		if (h < top) {
			vec3 c = mix(far_col.rgb, near_col.rgb, k);
			c = mix(c, haze_col.rgb, smoothstep(0.0, mix(0.25, 0.18, k), top - h) * 0.65);
			col = c;
			hit = 1.0;
		}
	}
	float alpha = hit;
	if (hit < 0.5) {
		// The sun or moon, with a soft halo.
		vec2 d = vec2(a - disc_angle, (h - disc_h) * 1.6);
		float r = length(d);
		float disc = smoothstep(disc_r, disc_r * 0.92, r);
		float halo = exp(-r * r / (disc_r * disc_r * 18.0)) * 0.45;
		col = disc_col.rgb * 1.15;
		alpha = clamp(disc + halo, 0.0, 1.0);
		if (fireworks > 0.0) {
			for (int j = 0; j < 3; j++) {
				float life = fract(TIME * 0.23 + float(j) * 0.37);
				float slot = floor(TIME * 0.23 + float(j) * 0.37) + float(j) * 7.0;
				vec2 c = vec2(fract(sin(slot * 12.9) * 437.5) * 6.28 - 3.14, 0.3 + 0.25 * fract(sin(slot * 78.2) * 917.3));
				vec2 fd = vec2(a - c.x, (h - c.y) * 1.6);
				float ring = smoothstep(0.012, 0.0, abs(length(fd) - life * 0.09));
				float sparks = step(0.5, fract(atan(fd.y, fd.x) * 2.5));
				vec3 fc = mix(vec3(1.0, 0.75, 0.35), vec3(1.0, 0.4, 0.4), step(0.5, fract(slot * 0.31)));
				float f = ring * sparks * (1.0 - life) * fireworks;
				col = mix(col, fc * 1.3, f / max(alpha + f, 0.001));
				alpha = clamp(alpha + f, 0.0, 1.0);
			}
		}
		if (alpha < 0.01) {
			discard;
		}
	}
	ALBEDO = col;
	ALPHA = alpha;
}
""" % [Backdrop.NOISE_LIB, RING_HEIGHT]
