class_name BambooRunIn
extends Node3D
## The bamboo forest the camera runs through at a Round's start (client only,
## look only; MistReveal builds one per Round start and frees it after).
##
## A corridor of tall stalks on the camera's side of the Arena (+z), rooted
## deep in the misty valley so no ground shows: a few stalks stand right on
## the camera's path and lean aside as it nears (the "gates"), and a curtain of
## them closes the forest's edge just short of the Arena (the "wall"), which
## splits apart outward with the gust. Leaf sprays crown every stalk and loose
## leaves flutter in the air. Four MultiMeshes (stalks, sprays, leaves and
## shafts of light), painted like ink wash but lit, so the forest has depth:
## each stalk is rounded by a light from the upper left behind the forest, with
## a bright rim where it is backlit, dappled sun and a dark brushed edge on its
## shadow side; leaves glow where the light comes through them; the nearest
## stalks are dark and strong and the forest pales into the palette's mist
## with distance and depth; and shafts of light slant down between the stalks
## in the world, so the camera runs through them. Tinted from the Backdrop's
## palette, so the forest is frosted on the Frozen Pond, charred and glowing
## from the lava below on the Volcano Rim, and standing in the river on the
## Lantern Raft (wet at the waterline, ripples spreading round each stalk).

const ROOT_Y := -26.0        ## stalks rise out of the mist from down here
const PATH_HALF := 1.1       ## the camera's lane is this wide each side (bar the gates)
const WALL_Z := Vector2(10.6, 14.4)  ## the curtain at the forest's edge
const WALL_HALF := 11.0
const SPLIT_TIME := 0.42     ## the wall swings apart over this long after the gust
const CLEARING_Z := 22.0     ## stalks nearer the Arena than this open out with the gust
const LEAVES := 150
const SHAFTS := 16
## The ripples and reflection round a stalk standing in water: how wide,
## how far behind the stalk the rings reach, and how far its reflection can.
const RIPPLE_WIDTH := 1.8
const RIPPLE_BACK := 0.9
const RIPPLE_REACH := 7.0
## Where the light comes from (towards it): high, from the left, beyond the
## forest, so the camera mostly sees the stalks' lit rims.
const LIGHT_DIR := Vector3(-0.72, 0.52, -0.34)

var _stalk_mm: MultiMesh
var _spray_mm: MultiMesh
var _leaf_mm: MultiMesh
var _shaft_mm: MultiMesh
var _ripple_mm: MultiMesh = null  ## rings on the water round each stalk (an arena on its own water only)
var _water_y := -1e9               ## that water's height (Backdrop palette water_y)
## Per stalk: where it is rooted, its lean and size, and how it moves.
var _base: PackedVector3Array = []   ## root position
var _lean: Array[Basis] = []
var _size: PackedVector2Array = []   ## radius, height
var _kind: PackedInt32Array = []     ## 0 forest, 1 gate, 2 wall
var _side: PackedFloat32Array = []   ## which way it leans aside: -1 or 1
var _sprays: Array[Transform3D] = [] ## per spray, local to its stalk (unscaled)
var _spray_of: PackedInt32Array = []
var _leaf_seed: Array[Vector4] = []  ## x, y, z, phase
var _bend: PackedFloat32Array = []   ## metres the top of each stalk arches aside
var _mats: Array[ShaderMaterial] = []


## Builds the forest from its edge by the Arena (the wall) back to z_to,
## behind where the camera starts.
func build(bd: Backdrop, z_to: float, spray_mesh: Mesh, shaders: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7041
	# The wall: a curtain across the lane, a little ragged.
	var x := -WALL_HALF
	while x < WALL_HALF:
		_add(rng, Vector3(x, ROOT_Y, rng.randf_range(WALL_Z.x, WALL_Z.y)), 2, rng.randf_range(0.17, 0.26))
		x += rng.randf_range(0.7, 1.3)
	# The gates: lone stalks on the camera's path, leaning aside as it nears.
	var z := WALL_Z.y + 4.0
	while z < z_to - 4.0:
		_add(rng, Vector3(rng.randf_range(-0.8, 0.8), ROOT_Y, z), 1, rng.randf_range(0.14, 0.22))
		z += rng.randf_range(4.5, 7.5)
	# Close stalks lining the lane, whipping past.
	z = WALL_Z.y + 1.0
	while z < z_to:
		for s in [-1.0, 1.0]:
			if rng.randf() < 0.8:
				_add(rng, Vector3(s * rng.randf_range(PATH_HALF, 3.2), ROOT_Y, z + rng.randf_range(-0.8, 0.8)), 0,
					rng.randf_range(0.12, 0.2))
		z += rng.randf_range(1.4, 2.6)
	# Clumps further out, filling the forest to its misty depths.
	var area := (z_to - WALL_Z.y) * 36.0
	for c in int(area * 0.03):
		var centre := Vector3(rng.randf_range(-20.0, 20.0), ROOT_Y, rng.randf_range(WALL_Z.y, z_to))
		if absf(centre.x) < 3.5:
			centre.x = signf(centre.x + 0.01) * rng.randf_range(3.5, 6.0)
		for s in rng.randi_range(3, 6):
			var at := centre + Vector3(rng.randf_range(-1.4, 1.4), 0.0, rng.randf_range(-1.4, 1.4))
			if absf(at.x) > PATH_HALF + 0.6:
				_add(rng, at, 0, rng.randf_range(0.11, 0.19))
	for i in LEAVES:
		_leaf_seed.append(Vector4(rng.randf_range(-7.0, 7.0), rng.randf_range(-3.0, 9.0),
			rng.randf_range(WALL_Z.x - 2.0, z_to), rng.randf() * TAU))
	# Shafts of light falling between the stalks, along the run.
	var shafts: Array[Transform3D] = []
	var shaft_cd: Array[Color] = []
	var axis := LIGHT_DIR.normalized()
	for i in SHAFTS:
		var at := Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(-1.0, 3.0), rng.randf_range(WALL_Z.x, z_to))
		if i % 3 == 0:  # some right over the lane, so the camera runs through them
			at.x = rng.randf_range(-2.0, 2.0)
		var length := rng.randf_range(26.0, 38.0)
		shafts.append(Transform3D(Basis(Vector3.RIGHT, axis * length, Vector3.BACK), at))
		shaft_cd.append(Color(1.0, rng.randf(), rng.randf_range(0.8, 2.4), rng.randf_range(0.5, 1.0)))

	var stalk := CylinderMesh.new()
	stalk.top_radius = 1.0
	stalk.bottom_radius = 1.0
	stalk.height = 1.0
	stalk.radial_segments = 12
	stalk.rings = 8  # so the top can arch
	stalk.cap_top = false
	stalk.cap_bottom = false
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.11, 0.42)
	_stalk_mm = _multi(stalk, _base.size(), shaders["stalk"], bd)
	_spray_mm = _multi(spray_mesh, _sprays.size(), shaders["leaf"], bd)
	_leaf_mm = _multi(leaf, LEAVES, shaders["leaf"], bd)
	# The loose leaves are a touch lighter than the sprays, catching the light.
	(_mats[2] as ShaderMaterial).set_shader_parameter("tint", bd.colour("leaf").lerp(bd.colour("canopy"), 0.4))
	(_mats[2] as ShaderMaterial).set_shader_parameter("leaf_shape", 1.0)
	var beam := QuadMesh.new()
	beam.size = Vector2.ONE
	beam.center_offset = Vector3(0.0, 0.5, 0.0)  # from its foot up towards the light
	_shaft_mm = _multi(beam, SHAFTS, shaders["shaft"], bd)
	for i in SHAFTS:
		_shaft_mm.set_instance_transform(i, shafts[i])
		_shaft_mm.set_instance_custom_data(i, shaft_cd[i])
	if bd.palette.has("water_y"):
		_water_y = float(bd.palette["water_y"])
		var ring := QuadMesh.new()
		ring.size = Vector2.ONE
		ring.orientation = PlaneMesh.FACE_Y
		_ripple_mm = _multi(ring, _base.size(), shaders["ripple"], bd)
		var rm := _mats[4] as ShaderMaterial
		rm.set_shader_parameter("tint", bd.colour("bamboo"))
		rm.render_priority = 1  # over the mist lying on the water
	for m in _mats:
		m.set_shader_parameter("water_y", _water_y)
		m.set_shader_parameter("water_col", bd.colour("deep").lerp(bd.colour("haze"), 0.35))


## One stalk: kind 0 forest, 1 gate, 2 wall. Its leaf sprays near the top.
func _add(rng: RandomNumberGenerator, root: Vector3, kind: int, r: float) -> void:
	var h := rng.randf_range(32.0, 43.0)
	_base.append(root)
	_lean.append(Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))))
	_size.append(Vector2(r, h))
	_kind.append(kind)
	_side.append(1.0 if root.x > 0.0 or (root.x == 0.0 and rng.randf() < 0.5) else -1.0)
	_bend.append(rng.randf_range(-1.0, 1.0) * rng.randf_range(0.8, 2.6))
	var i := _base.size() - 1
	for f in 3:
		var c := rng.randf_range(1.3, 2.1) * (1.0 - 0.18 * f)
		var at := Vector3(rng.randf_range(-0.3, 0.3), h * (1.0 - 0.09 * f) - rng.randf_range(0.0, 1.5), rng.randf_range(-0.3, 0.3))
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, TAU), rng.randf_range(-0.5, 0.5)))
		_sprays.append(Transform3D(b * Basis.from_scale(Vector3(c * 1.5, c * 1.2, c * 1.5)), at))
		_spray_of.append(i)


func _multi(mesh: Mesh, n: int, shader: Shader, bd: Backdrop) -> MultiMesh:
	var m := ShaderMaterial.new()
	m.shader = shader
	var mist := bd.colour("mist").lerp(bd.colour("haze"), 0.25)
	m.set_shader_parameter("mist_col", mist)
	m.set_shader_parameter("tint", bd.colour("bamboo") if _mats.is_empty() else bd.colour("canopy"))
	m.set_shader_parameter("ink", bd.colour("deep").lerp(Color("101410"), 0.6))
	# Frost on the Frozen Pond, char and embers on the Volcano Rim.
	m.set_shader_parameter("frost", 1.0 if bd.arena_id == "frozen_pond" else 0.0)
	m.set_shader_parameter("char", 1.0 if bd.arena_id == "volcano_rim" else 0.0)
	m.set_shader_parameter("ember", bd.colour("lacquer").lerp(Color("ff7a2a"), 0.6))
	m.set_shader_parameter("light_col", bd.colour("sky_horizon").lerp(Color.WHITE, 0.5))
	m.set_shader_parameter("light_dir", LIGHT_DIR.normalized())
	_mats.append(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-80, -40, -20), Vector3(160, 90, 120))
	add_child(mi)
	return mm


## The forest at this moment. cam: the camera's position; since_gust: seconds
## after the gust (negative before it); fade: 1 solid, 0 dissolved; t: seconds
## in; shafts: how strongly the light falls through it.
func update(cam: Vector3, since_gust: float, fade: float, t: float, shafts := 1.0) -> void:
	var split := 0.0
	if since_gust > 0.0:
		split = 1.0 - pow(1.0 - clampf(since_gust / SPLIT_TIME, 0.0, 1.0), 2.6)
	var xforms: Array[Transform3D] = []
	xforms.resize(_base.size())
	for i in _base.size():
		var root := _base[i]
		var size := _size[i]
		var side := _side[i]
		var ang := 0.0
		var pivot_y := ROOT_Y
		match _kind[i]:
			1:  # a gate leans aside as the camera comes at it
				ang = 0.6 * smoothstep(15.0, 3.5, cam.z - root.z)
				pivot_y = -8.0
			2:  # the wall swings apart outward with the gust, the middle first
				ang = 1.15 * split * (1.0 - 0.25 * absf(root.x) / WALL_HALF)
				pivot_y = -14.0
		if _kind[i] != 2 and root.z < CLEARING_Z:
			ang = maxf(ang, 0.5 * split * smoothstep(CLEARING_Z, WALL_Z.y, root.z))
			pivot_y = -14.0
		# A shiver as the camera rushes past.
		var near := exp(-absf(cam.z - root.z) * 0.35) * exp(-absf(root.x) * 0.3)
		ang += 0.03 * near * sin(t * 23.0 + root.z)
		var lean := Basis(Vector3.BACK, -side * ang) * _lean[i]
		var pivot := Vector3(root.x, pivot_y, root.z)
		var foot := pivot + Basis(Vector3.BACK, -side * ang) * (root - pivot)
		var s := Transform3D(lean, foot)
		xforms[i] = s
		_stalk_mm.set_instance_transform(i, s * Transform3D(Basis.from_scale(Vector3(size.x, size.y, size.x)),
			Vector3(0, size.y * 0.5, 0)))
		_stalk_mm.set_instance_custom_data(i, Color(fade, float(i) * 0.618, size.x, _bend[i]))
		if _ripple_mm != null:
			# Where the stalk's axis meets the water; its reflection reaches
			# back toward the camera across the water.
			var up := s.basis.y
			var along := (_water_y - s.origin.y) / maxf(up.y, 0.1)
			var h := along / size.y
			var at := s.origin + up * along + s.basis.x * (_bend[i] * h * h * h)  # the arch, as STALK_SHADER bends it
			var r := size.x * (1.0 - 0.3 * h)  # tapered as STALK_SHADER tapers it
			var flat := Vector3(cam.x - at.x, 0.0, cam.z - at.z)
			var dist := flat.length()
			var toward := flat / maxf(dist, 0.01)
			var reach := clampf(dist * 0.7, 1.0, RIPPLE_REACH)
			var span := reach + RIPPLE_BACK
			var across := Vector3(toward.z, 0.0, -toward.x)
			_ripple_mm.set_instance_transform(i, Transform3D(Basis(across * RIPPLE_WIDTH, Vector3.UP, toward * span),
				Vector3(at.x, _water_y + 0.01, at.z) + toward * (span * 0.5 - RIPPLE_BACK)))
			_ripple_mm.set_instance_custom_data(i, Color(fade, float(i) * 0.618, reach, r))
	for j in _sprays.size():
		_spray_mm.set_instance_transform(j, xforms[_spray_of[j]] * _sprays[j])
		_spray_mm.set_instance_custom_data(j, Color(fade, float(j) * 0.371, 0.0, 0.0))
	# Loose leaves: drifting down, fluttering, flung outward by the gust.
	var burst_at := Vector3(0.0, 1.7, WALL_Z.y + 1.0)
	for k in LEAVES:
		var s := _leaf_seed[k]
		var ph := s.w
		var pos := Vector3(s.x + 0.6 * sin(t * 1.3 + ph), s.y - 0.7 * t + 0.25 * sin(t * 2.7 + ph * 2.0),
			s.z + 0.4 * cos(t * 1.1 + ph))
		if since_gust > 0.0:
			var away := pos - burst_at
			pos += away.normalized() * 9.0 * (1.0 - exp(-since_gust * 3.0)) * exp(-away.length() * 0.08)
		var b := Basis.from_euler(Vector3(t * 3.1 + ph, t * 1.7 + ph * 3.0, sin(t * 5.0 + ph) * 1.2))
		_leaf_mm.set_instance_transform(k, Transform3D(b, pos))
		_leaf_mm.set_instance_custom_data(k, Color(fade, float(k) * 0.53, 0.0, 0.0))
	(_mats[3] as ShaderMaterial).set_shader_parameter("strength", shafts * fade)


## The ink-wash stalk, lit: rounded by a wrapped light from the upper left
## beyond the forest, with a bright rim where it is backlit, dappled sun on its
## lit side, a dark brushed edge on its shadow side, pale nodes with a dark
## ring under each; the nearest stalks deep and strong, paling into the mist
## with distance and with depth below the Arena. The top arches a little.
## INSTANCE_CUSTOM: fade, seed, radius, how far the top arches (metres).
const STALK_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.5, 0.63, 0.32, 1.0);
uniform vec4 ink : source_color = vec4(0.07, 0.09, 0.07, 1.0);
uniform vec4 mist_col : source_color = vec4(0.94, 0.9, 0.8, 1.0);
uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform vec4 ember : source_color = vec4(1.0, 0.45, 0.15, 1.0);
uniform vec3 light_dir = vec3(-0.55, 0.62, -0.56);
uniform float frost = 0.0;
uniform float char = 0.0;
uniform float water_y = -1e9;

varying vec4 cd;
varying vec3 wpos;
varying vec3 opos;

%s

void vertex() {
	cd = INSTANCE_CUSTOM;
	float h = VERTEX.y + 0.5;  // 0 root, 1 top
	VERTEX.xz *= 1.0 - 0.3 * h;  // tapering
	opos = VERTEX;
	// The top arches aside (the offset is in metres; the mesh is scaled by the radius).
	VERTEX.x += cd.w * h * h * h / max(cd.z, 0.01);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float seed = cd.y;
	if (cd.x < 0.999 && mh(vec3(FRAGCOORD.xy, seed * 13.0)) > cd.x) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 l = normalize(light_dir);
	float facing = abs(dot(NORMAL, VIEW));
	// Brush texture running along the stalk.
	float around = atan(opos.z, opos.x);
	float brush = fbm(vec3(around * 1.6, wpos.y * 0.25, seed * 7.0));
	// Rounded by the light, wrapped so the shadow side stays soft.
	float d = clamp((dot(wn, l) + 0.4) / 1.4, 0.0, 1.0);
	vec3 lit = tint.rgb * vec3(1.12, 1.22, 0.92) + light_col.rgb * 0.08;
	vec3 shade = mix(tint.rgb * vec3(0.4, 0.5, 0.5), ink.rgb, 0.2);
	vec3 col = mix(shade, lit, smoothstep(0.05, 0.8, d)) * (0.86 + 0.28 * brush);
	// Dappled sun through the canopy on the lit side.
	float dap = smoothstep(0.56, 0.7, fbm(vec3(wpos.x * 0.5 + seed, wpos.y * 0.18, wpos.z * 0.5)));
	col = mix(col, tint.rgb * 0.7 + light_col.rgb * 0.55, dap * smoothstep(0.45, 0.9, d) * 0.7);
	// Nodes: a pale swelling with a dark ink ring under it, every 1.5-2 m.
	float seg = 1.6 + fract(seed) * 0.5;
	float k = fract(wpos.y / seg + seed);
	float ring = smoothstep(0.035, 0.0, abs(k - 0.02));
	float pale = smoothstep(0.1, 0.0, abs(k - 0.08));
	col = mix(col, tint.rgb * 1.45 + 0.08, pale * 0.3 * (0.4 + 0.6 * d));
	// Frost: snow caught on the nodes and the windward side.
	float snow = frost * max(smoothstep(0.12, 0.03, abs(k - 0.06)), smoothstep(0.55, 0.8, brush) * 0.7);
	col = mix(col, vec3(0.95, 0.97, 1.0) * (0.75 + 0.25 * d), snow);
	// Char: blackened (ALBEDO is linear, so it must be very dark to read as
	// black), dry-brushed with grey ash, embers glowing in the cracks and the
	// lava's glow from below on the side facing down the valley.
	vec3 burnt = mix(vec3(0.022, 0.018, 0.016), vec3(0.12, 0.11, 0.1), smoothstep(0.58, 0.74, brush) * 0.6);
	col = mix(col, burnt * (0.7 + 0.6 * d), char * smoothstep(0.3, 0.55, brush + 0.25));
	col = mix(col, ink.rgb, ring * 0.8);
	float crack = smoothstep(0.76, 0.84, brush) * (0.6 + 0.4 * sin(TIME * 6.0 + seed * 20.0));
	col += ember.rgb * char * (crack * 1.6 + 0.35 * smoothstep(1.0, -8.0, wpos.y));
	// The rim: backlit edges catch the light, the shadow side gets a brushed ink edge.
	float edge = 1.0 - facing;
	float back = clamp(dot(-wv, l) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(edge, 2.2) * smoothstep(0.3, 0.7, d) * (0.6 + 0.9 * back);
	col = mix(col, mix(light_col.rgb * 1.08, ember.rgb, char * 0.6), clamp(rim * 1.2 * (1.0 - 0.4 * char), 0.0, 0.9));
	float inked = smoothstep(0.5 + 0.15 * brush, 0.12, facing) * (1.0 - smoothstep(0.3, 0.7, d));
	col = mix(col, ink.rgb, inked * 0.85);
	// Into the mist: strong and dark close by, paling with distance, pooled
	// thick below the Arena's height and thinning up into the canopy.
	float depth = -VERTEX.z;
	col *= mix(0.78, 1.0, smoothstep(1.5, 9.0, depth));
	float m = 0.93 * pow(smoothstep(3.0, 40.0, depth), 0.62);
	m = max(m, smoothstep(-1.5, -16.0, wpos.y) * 0.95);
	m = max(m, smoothstep(13.0, 24.0, wpos.y) * 0.5);
	// Standing in water: wet and dark just above it, a pale glint at the
	// line, and gone below it (the waterline's ripples cover the cut).
	float above = wpos.y - water_y;
	if (above < 0.0) {
		discard;
	}
	col = mix(col, col * 0.45, smoothstep(0.6, 0.0, above));
	col = mix(col, light_col.rgb, smoothstep(0.05, 0.0, abs(above - 0.03)) * 0.5);
	ALBEDO = mix(col, mist_col.rgb, clamp(m, 0.0, 0.97));
}
"""

## Leaf sprays (the Backdrop's mesh) and loose leaves (quads cut to a leaf),
## lit like the stalks from both sides: deep green in shade, warm where the
## sun falls on them and glowing yellow-green where it shines through them
## towards the camera; darker close by, fading into the mist with distance.
## Sprays right at the lens fade out softly rather than filling the screen.
const LEAF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_always;

uniform vec4 tint : source_color = vec4(0.25, 0.48, 0.23, 1.0);
uniform vec4 ink : source_color = vec4(0.07, 0.09, 0.07, 1.0);
uniform vec4 mist_col : source_color = vec4(0.94, 0.9, 0.8, 1.0);
uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform vec4 ember : source_color = vec4(1.0, 0.45, 0.15, 1.0);
uniform vec3 light_dir = vec3(-0.55, 0.62, -0.56);
uniform float frost = 0.0;
uniform float char = 0.0;
uniform float leaf_shape = 0.0;

varying vec4 cd;
varying vec3 wpos;

%s

void vertex() {
	cd = INSTANCE_CUSTOM;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float midrib = 0.0;
	if (leaf_shape > 0.5) {
		// A slim leaf: pointed at both ends, a pale midrib down it.
		float w = sin(UV.y * 3.14159) * 0.5 * (1.0 - 0.3 * UV.y);
		if (abs(UV.x - 0.5) > w) {
			discard;
		}
		midrib = smoothstep(0.06, 0.0, abs(UV.x - 0.5));
	}
	if (cd.x < 0.999 && mh(vec3(FRAGCOORD.xy, cd.y * 13.0)) > cd.x) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 l = normalize(light_dir);
	float n = fbm(vec3(wpos * 0.9 + cd.y * 5.0));
	float d = clamp(dot(wn, l) * 0.6 + 0.4, 0.0, 1.0);
	// Per-spray variety, some darker, some yellower.
	float v = fract(cd.y * 7.31);
	vec3 base = tint.rgb * mix(0.8, 1.15, v);
	vec3 col = mix(mix(base * 0.38, ink.rgb, 0.3), base * 1.05 + light_col.rgb * 0.1, d) * (0.82 + 0.3 * n);
	// Light shining through the leaf towards the camera.
	float through = pow(clamp(dot(-wv, l), 0.0, 1.0), 2.0) * (1.0 - d * 0.5);
	col += (base * vec3(1.15, 1.3, 0.55) + light_col.rgb * 0.15) * through * 0.75;
	col = mix(col, base * 1.4 + 0.1, midrib * 0.35);
	col = mix(col, ink.rgb, smoothstep(0.66, 0.82, n) * 0.4);
	col = mix(col, vec3(0.95, 0.97, 1.0) * (0.75 + 0.25 * d), frost * smoothstep(0.4, 0.6, n));
	col = mix(col, vec3(0.03, 0.022, 0.018) * (0.6 + 0.8 * d), char * 0.85);
	col += ember.rgb * char * smoothstep(0.78, 0.9, n) * 1.2;
	float depth = -VERTEX.z;
	col *= mix(0.62, 1.0, smoothstep(1.0, 7.0, depth));
	float m = 0.93 * pow(smoothstep(3.0, 40.0, depth), 0.62);
	m = max(m, smoothstep(-1.5, -16.0, wpos.y) * 0.95);
	ALBEDO = mix(col, mist_col.rgb, clamp(m, 0.0, 0.97));
	if (leaf_shape < 0.5) {
		ALPHA = smoothstep(1.2, 3.2, depth);
		if (ALPHA < 0.05) {
			discard;  // gone: it must not hide the shafts and puffs behind it
		}
	}
}
"""

## A shaft of light slanting down between the stalks: a long quad turned about
## its own axis to face the camera, brightest up in the canopy, soft at its
## sides and streaked, gone close to the lens and far into the mist. Drawn
## additively. The instance's Y axis is the shaft (foot to top).
## INSTANCE_CUSTOM: unused, seed, width, brightness.
const SHAFT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform float strength = 1.0;

varying vec4 cd;
varying float depth;

%s

void vertex() {
	cd = INSTANCE_CUSTOM;
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(cross(axis, to_cam)) * cd.z;
	vec3 w = foot + side * VERTEX.x + axis * VERTEX.y;
	vec4 vp = VIEW_MATRIX * vec4(w, 1.0);
	depth = -vp.z;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	float across = sin(UV.x * 3.14159);
	float along = 1.0 - UV.y;  // 0 foot, 1 top
	float streak = 0.55 + 0.45 * fbm(vec3(UV.x * 4.0, along * 1.5, cd.y * 9.0 + TIME * 0.15));
	float a = across * across * streak * smoothstep(0.0, 0.45, along) * (0.45 + 0.55 * along);
	a *= smoothstep(1.5, 6.0, depth) * (1.0 - smoothstep(22.0, 45.0, depth));
	ALBEDO = light_col.rgb;
	ALPHA = clamp(a * cd.w * strength * 0.85, 0.0, 1.0);
}
"""

## The waterline round a stalk standing in water (an arena on its own water):
## a dark wet ring hugging it, two pale rings spreading out and fading (out of
## step from stalk to stalk), and the stalk's reflection reaching back across
## the water toward the camera, wobbling and fading. Drawn over the mist lying
## on the water. The quad lies flat, its Z axis pointing at the camera, and is
## RIPPLE_WIDTH wide and RIPPLE_BACK + reach long.
## INSTANCE_CUSTOM: fade, seed, reach (metres), the stalk's radius there.
const RIPPLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.4, 0.55, 0.3, 1.0);
uniform vec4 water_col : source_color = vec4(0.05, 0.1, 0.12, 1.0);
uniform vec4 mist_col : source_color = vec4(0.94, 0.9, 0.8, 1.0);
uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform float width = %.2f;
uniform float back = %.2f;

varying vec4 cd;
varying vec2 lp;

%%s

void vertex() {
	cd = INSTANCE_CUSTOM;
	lp = VERTEX.xz;
}

void fragment() {
	float reach = cd.z;
	float sr = cd.w;
	float x = lp.x * width;
	float z = (lp.y + 0.5) * (reach + back) - back;  // 0 at the stalk, + toward the camera
	float r = length(vec2(x, z));
	// The reflection: a dark, wobbling band toward the camera.
	float wob = sin(z * 7.0 - TIME * 3.0 + cd.y * 11.0) * 0.035 * clamp(z, 0.0, 1.5);
	float refl = smoothstep(sr * 1.1, sr * 0.7, abs(x + wob)) * smoothstep(0.0, 0.08, z) * (1.0 - smoothstep(0.0, reach, z));
	refl *= 0.75 + 0.25 * sin(z * 23.0 + TIME * 2.0);  // broken by the ripples
	// The wet ring and the rings spreading out.
	float wet = smoothstep(sr + 0.14, sr + 0.03, r);
	float rings = 0.0;
	for (int k = 0; k < 2; k++) {
		float ph = fract(TIME * 0.4 + cd.y * 3.7 + float(k) * 0.5);
		float at = sr + 0.05 + ph * 0.75;
		rings += smoothstep(0.035, 0.0, abs(r - at)) * (1.0 - ph);
	}
	float edge = smoothstep(width * 0.5, width * 0.5 - 0.2, abs(x));
	vec3 dark = mix(water_col.rgb, tint.rgb * 0.35, 0.6);
	vec3 col = dark;
	float a = max(refl * 0.7, wet * 0.85);
	col = mix(col, mix(mist_col.rgb, light_col.rgb, 0.5), rings * 0.8 / max(a + rings * 0.8, 0.001));
	a = max(a, rings * 0.6 * edge);
	float depth = -VERTEX.z;
	a *= 1.0 - smoothstep(14.0, 34.0, depth);
	ALBEDO = mix(col, mist_col.rgb, 0.35 * smoothstep(4.0, 30.0, depth));
	ALPHA = clamp(a * cd.x, 0.0, 1.0);
}
""" % [RIPPLE_WIDTH, RIPPLE_BACK]
