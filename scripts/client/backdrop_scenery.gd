class_name BackdropScenery
extends RefCounted
## The painted kung-fu-film side of each arena's backdrop (client only, look
## only): set pieces on crags below and behind the arena (temple halls with
## upswept eaves, crooked pines, paifang gates, strings of red paper lanterns
## swaying in the breeze), flowing water (waterfalls pouring off crags, a river
## winding across the lake), and slow ambient life (sky lanterns rising,
## petals or fireflies drifting, a flock of birds crossing now and then).
##
## Backdrop.apply() calls build() after the ArenaView's own build_backdrop(),
## so this adds to that view's props, placed clear of them, in the U of
## backdrop the steep arena camera sees round the far side of the platform.
## Readability first: everything is below the platform (y < 0) or far out,
## moves slowly, and glows softly at most; the fighters and the arena's edge
## keep the strongest contrast.

## Water pouring over a lip: streaks sliding down, soft at the sides, thinning
## into spray at the foot. UV y runs from the top (0) to the foot (1). speed 0
## freezes it (ice); energy over 1 makes it glow (lava).
const CASCADE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 water_col : source_color = vec4(0.6, 0.7, 0.7, 1.0);
uniform vec4 foam_col : source_color = vec4(1.0);
uniform float speed = 1.0;
uniform float energy = 1.0;
uniform float alpha_max = 0.85;
%s
void fragment() {
	float s = fbm(vec2(UV.x * 6.0, UV.y * 2.5 - TIME * speed));
	float fine = fbm(vec2(UV.x * 18.0, UV.y * 6.0 - TIME * speed * 1.6));
	float streak = smoothstep(0.4, 0.72, s * 0.7 + fine * 0.4);
	float sides = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float top = smoothstep(0.0, 0.03, UV.y);
	ALBEDO = mix(water_col.rgb, foam_col.rgb, streak) * energy;
	ALPHA = alpha_max * sides * top * (0.55 + 0.45 * streak) * mix(1.0, 0.35, UV.y);
}
""" % Backdrop.NOISE_LIB

## A river ribbon lying on the water: pale streaks flowing along it (UV y is
## metres along), soft banks, faded ends. It keeps its own light haze, as the
## lake does, so the height fog does not wash it out.
const RIVER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 water_col : source_color = vec4(0.5, 0.65, 0.6, 1.0);
uniform vec4 foam_col : source_color = vec4(1.0);
uniform vec4 haze_col : source_color = vec4(0.66, 0.58, 0.47, 1.0);
uniform float speed = 1.2;
uniform float length_m = 100.0;
uniform float alpha_max = 0.5;
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float bank = 1.0 - smoothstep(0.45, 1.0, across);
	float ends = smoothstep(0.0, 14.0, UV.y) * smoothstep(length_m, length_m - 14.0, UV.y);
	float body = fbm(vec2(UV.x * 2.0, UV.y * 0.04 - TIME * speed * 0.04));
	float streak = smoothstep(0.5, 0.8, fbm(vec2(UV.x * 5.0 + body, UV.y * 0.1 - TIME * speed * 0.1)));
	vec3 col = mix(water_col.rgb, foam_col.rgb, streak * 0.6 + body * 0.2);
	float far = smoothstep(50.0, 230.0, length(CAMERA_POSITION_WORLD - wpos));
	ALBEDO = mix(col, haze_col.rgb, far * 0.85);
	ALPHA = alpha_max * bank * ends * (0.6 + 0.4 * streak) * (1.0 - far);
}
""" % Backdrop.NOISE_LIB

const RED := Color("c8281a")
const PAPER_RED := Color("e8452a")
const PAPER_GOLD := Color("f2b544")
const PINE := Color("2c4a30")
const SNOW := Color("eef3f8")
const CREAM := Color("e6dcc4")

static var _cascade_shader: Shader
static var _river_shader: Shader


## Adds arena id's scenery to bd.layer.
static func build(bd: Backdrop, id: String) -> void:
	if Rules.is_golf_fu_hole(id):
		return  # a Golf-Fu hole's view builds its own (GolfFuScenery), along the whole hole
	match id:
		"zen_garden":
			_zen_garden(bd)
		"frozen_pond":
			_frozen_pond(bd)
		"bamboo_grove", "grove_shrine":
			_bamboo_grove(bd)
		"tea_house_roof":
			_tea_house_roof(bd)
		"hot_spring":
			_hot_spring(bd)
		"volcano_rim":
			_volcano_rim(bd)
		"lantern_raft":
			_lantern_raft(bd)
		"server_shrine", "junk_deck", "cloud_sea", "puppet_stage":
			pass  # a Boss's arena builds its own (its view's build_backdrop)
		_:
			_dojo(bd)


# --- The arenas ---------------------------------------------------------------

## The training ground of a mountain temple: its two-storey hall with red
## lanterns at the eaves on a crag to the left, a paifang gate and a crooked
## pine to the right, a waterfall off a crag at the back feeding a river across
## the lake, sky lanterns rising, cranes.
static func _dojo(bd: Backdrop) -> void:
	var temple := bd.crag(Vector3(-38, -25, -36), 7.0)
	hall(bd, temple, Vector3(0.5, 0, -0.5), 7.5, 4.5, 2.4, 0.35, 2)
	pine(bd, temple, Vector3(-4.5, 0, 3.2), 6.3)
	var gate_crag := bd.crag(Vector3(34, -21, -32), 4.6)
	gate(bd, gate_crag, Vector3(0, 0, 0.5), 6.0, 4.2, -0.5)
	pine(bd, gate_crag, Vector3(2.8, 0, -2.0), 5.6)
	lantern_string(bd, bd.layer, Vector3(-31.5, -20.5, -39), Vector3(-13.5, -17.5, -40), 5, 2.2)
	var fall := bd.crag(Vector3(-10, -21, -44), 4.2)
	pine(bd, fall, Vector3(-1.5, 0, -1.0), 4.9)
	cascade(bd, Vector3(-10, -21.1, -39.6), Backdrop.LAKE_Y, 3.0, Vector3(0, 0, 1))
	river(bd, [Vector2(-10, -38), Vector2(-4, -52), Vector2(10, -60), Vector2(30, -62), Vector2(52, -54), Vector2(70, -58)], 7.0)
	sky_lanterns(bd, 9)
	birds(bd, "crane")


## Morning in a scholar's garden: crooked pines and a waterfall off a crag on
## the far left, a red moon-viewing pavilion on a small crag, plum petals
## drifting, a stream across the lake, cranes.
static func _zen_garden(bd: Backdrop) -> void:
	var pines := bd.crag(Vector3(-18, -21, -42), 4.5)
	pine(bd, pines, Vector3(-1.2, 0, 0.8), 6.4)
	pine(bd, pines, Vector3(2.0, 0, -1.2), 4.8)
	cascade(bd, Vector3(-18, -21.1, -37.6), Backdrop.LAKE_Y, 3.0, Vector3(0, 0, 1))
	var pav := bd.crag(Vector3(18, -26, -46), 3.6)
	pavilion(bd, pav, Vector3.ZERO, 2.6)
	river(bd, [Vector2(-18, -36), Vector2(-14, -50), Vector2(0, -58), Vector2(24, -60), Vector2(48, -70)], 6.0)
	petals(bd, Color("f4b8c4"), 70)
	birds(bd, "crane")


## A winter dawn: snow-laden pines on crags, a frozen waterfall hanging off a
## cliff, a pagoda whose warm lanterns are the only red in the cold, cranes.
static func _frozen_pond(bd: Backdrop) -> void:
	var left := bd.crag(Vector3(-28, -16, -30), 4.8)
	pine(bd, left, Vector3(-1.0, 0, 0.5), 6.7, true)
	pine(bd, left, Vector3(2.2, 0, -1.6), 4.5, true)
	var right := bd.crag(Vector3(32, -20, -30), 5.0)
	pagoda_lit(bd, right, Vector3(0, 0, 0), 4, 1.0)
	pine(bd, right, Vector3(3.2, 0, 2.2), 5.0, true)
	var ice := bd.crag(Vector3(-4, -22, -46), 4.0)
	pine(bd, ice, Vector3(1.0, 0, -1.0), 4.2, true)
	var frozen := cascade(bd, Vector3(-4, -22.1, -41.8), Backdrop.LAKE_Y, 2.8, Vector3(0, 0, 1),
		Color("b8d4e6"), Color("f4fbff"), 0.0, 1.0, false)
	frozen.set_shader_parameter("alpha_max", 1.0)
	birds(bd, "crane")


## Deep in the bamboo forest: a small red shrine with lanterns on a crag at
## the back, a string of lanterns hung between the bamboo crags, a stream
## winding through, fireflies, swallows darting.
static func _bamboo_grove(bd: Backdrop) -> void:
	var shrine := bd.crag(Vector3(2, -24, -46), 4.2)
	hall(bd, shrine, Vector3.ZERO, 4.0, 3.0, 1.8, 0.1, 1)
	bd.bamboo(shrine, Vector3(3.2, 0, 1.8), 4, 5.0, 0.6)
	lantern_string(bd, bd.layer, Vector3(-27, -10.5, -34), Vector3(-1.5, -20.5, -45), 6, 2.5)
	lantern_string(bd, bd.layer, Vector3(31, -12.5, -32), Vector3(5.5, -20.5, -45), 6, 2.5)
	river(bd, [Vector2(-60, -20), Vector2(-40, -44), Vector2(-14, -56), Vector2(12, -54), Vector2(36, -64), Vector2(60, -58)], 6.0)
	fireflies(bd, Color(0.85, 1.0, 0.55), 46)
	birds(bd, "swallow")


## The Valley of Peace at sunset: neighbouring tea-house roofs below on both
## sides with strings of lanterns between them, a great many sky lanterns
## rising, swallows.
static func _tea_house_roof(bd: Backdrop) -> void:
	var left := bd.crag(Vector3(-30, -24, -10), 4.4)
	hall(bd, left, Vector3(0, 0, 0), 5.5, 3.6, 2.0, 0.25, 2)
	var left_back := bd.crag(Vector3(-22, -17, -26), 3.4)
	hall(bd, left_back, Vector3(0, 0, 0), 4.0, 3.0, 1.6, -0.2, 1)
	var right := bd.crag(Vector3(30, -24, -12), 4.2)
	hall(bd, right, Vector3(0, 0, 0), 5.0, 3.4, 2.0, -0.3, 1)
	lantern_string(bd, bd.layer, Vector3(-22, -14.0, -23.5), Vector3(-29, -19.5, -12.5), 4, 1.4)
	lantern_string(bd, bd.layer, Vector3(-19.5, -14.5, -25.5), Vector3(-6, -24.5, -45.5), 7, 2.5)
	lantern_string(bd, bd.layer, Vector3(28, -19.5, -14.5), Vector3(28.5, -12.5, -26), 4, 1.6)
	sky_lanterns(bd, 22)
	birds(bd, "swallow")


## A mountain bath-house: a waterfall pouring off a crag into the steam, a
## bath hall with lanterns on the left, pines, maple leaves drifting, cranes.
static func _hot_spring(bd: Backdrop) -> void:
	var bath := bd.crag(Vector3(-31, -25, -15), 4.2)
	hall(bd, bath, Vector3.ZERO, 5.0, 3.2, 1.8, 0.4, 1)
	var falls := bd.crag(Vector3(-6, -20, -42), 4.6)
	pine(bd, falls, Vector3(-1.4, 0, -0.6), 5.6)
	pine(bd, falls, Vector3(2.0, 0, 1.0), 4.2)
	cascade(bd, Vector3(-6, -20.1, -37.4), Backdrop.LAKE_Y, 3.2, Vector3(0, 0, 1))
	var right := bd.crag(Vector3(24, -12, -30), 3.2)
	pine(bd, right, Vector3(0.0, 0, 0.0), 5.9)
	lantern_post(bd, right, Vector3(2.0, 0, 1.4))
	river(bd, [Vector2(-6, -36), Vector2(4, -50), Vector2(24, -56), Vector2(50, -52), Vector2(70, -62)], 6.5)
	petals(bd, Color("e8743a"), 50)
	birds(bd, "crane")


## Over the lava sea: lava pouring off two dark crags into the glow below, a
## black pagoda with ember lanterns, crows.
static func _volcano_rim(bd: Backdrop) -> void:
	bd.crag(Vector3(-22, -22, -44), 4.4)
	var right := bd.crag(Vector3(30, -26, -42), 4.6)
	for c: Vector4 in [Vector4(-22, -22.1, -39.8, 2.6), Vector4(30, -26.1, -37.6, 2.8)]:
		cascade(bd, Vector3(c.x, c.y, c.z), -90.0, c.w, Vector3(0, 0, 1),
			Color("a8280a"), Color("f59a3a"), 0.4, 1.25, false)
	pagoda_lit(bd, right, Vector3(0, 0, -1.0), 3, 0.9, Color("ff7a2a"))
	var spire := bd.crag(Vector3(-2, -26, -50), 3.0)
	bd.pagoda(spire, Vector3.ZERO, 2, 0.9)
	birds(bd, "crow")


## Dusk on the river: a current flowing round the raft, strings of lanterns
## hung between the karsts standing in the water, sky lanterns rising off the
## water, fireflies, swallows skimming the river.
static func _lantern_raft(bd: Backdrop) -> void:
	var y := -0.7
	var ring: Array[Vector2] = []
	for i in 25:
		var a := PI * 0.9 + PI * 1.2 * i / 24.0
		ring.append(Vector2(cos(a), sin(a)) * (21.0 + 3.0 * sin(i * 0.9)))
	# Above the raft's own water, which bobs a little, so the two never fight.
	river(bd, ring, 5.0, y + 0.2, 0.35)
	lantern_string(bd, bd.layer, Vector3(-16.4, 1.0, -9.6), Vector3(-7.4, 0.8, -18.4), 5, 0.9)
	lantern_string(bd, bd.layer, Vector3(17.4, 1.2, -5.2), Vector3(9, 0.3, -18.5), 5, 1.0)
	var lift := ParticleProcessMaterial.new()
	_ring(lift, 60.0, 24.0, 2.0)
	lift.direction = Vector3(0.1, 1, 0)
	lift.spread = 8.0
	lift.initial_velocity_min = 0.35
	lift.initial_velocity_max = 0.6
	lift.gravity = Vector3.ZERO
	lift.color_ramp = bd.fade_ramp(Color(1.0, 0.62, 0.3), 0.2)
	bd.particles(Vector3(0, y, 0), 18, 24.0, lift, 0.9, Color.WHITE, true)
	fireflies(bd, Color(1.0, 0.85, 0.45), 40, 1.5)
	birds(bd, "swallow", Vector2(1.5, 4.0), 24.0)


# --- Set pieces -----------------------------------------------------------------

## A temple hall w by d metres and h tall to the eaves, on a stone plinth: red
## pillars along the front, cream walls, a dark tile roof sweeping up at the
## corners with a gold ridge, and red lanterns hanging from the front eaves.
## storeys 2 adds a smaller upper floor with its own roof.
static func hall(bd: Backdrop, parent: Node3D, pos: Vector3, w: float, d: float, h: float, rot_y: float,
		storeys := 1) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var stone := bd.mat(Color("8c8478"))
	var wall := bd.mat(CREAM)
	var red := bd.mat(RED)
	var tile := bd.mat(bd.colour("tile"))
	tile.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gold := bd.mat(bd.colour("gold"))
	bd.part(root, BoxMesh.new(), stone, Vector3(0, 0.15, 0)).scale = Vector3(w + 1.2, 0.3, d + 1.2)
	var y := 0.3
	var sw := w
	var sd := d
	var sh := h
	var paper := bd.glow_mat(PAPER_RED, 1.3)
	for s in storeys:
		bd.part(root, BoxMesh.new(), wall, Vector3(0, y + sh * 0.5, 0)).scale = Vector3(sw, sh, sd)
		var cols := maxi(2, int(sw / 1.3))
		for c in cols + 1:
			var x := lerpf(-sw * 0.5, sw * 0.5, float(c) / cols)
			for z: float in [sd * 0.5 + 0.25, -sd * 0.5 - 0.25]:
				bd.part(root, bd.cyl(0.13, 0.13, sh, 6), red, Vector3(x, y + sh * 0.5, z))
		# A red lintel band under the eaves.
		bd.part(root, BoxMesh.new(), red, Vector3(0, y + sh - 0.15, 0)).scale = Vector3(sw + 0.6, 0.3, sd + 0.6)
		var rh := sh * 0.75
		var roof := MeshInstance3D.new()
		roof.mesh = roof_mesh(sw * 0.5 + 1.0, sd * 0.5 + 1.0, sw * 0.28, rh, rh * 0.35)
		roof.material_override = tile
		roof.position = Vector3(0, y + sh, 0)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(roof)
		bd.part(root, BoxMesh.new(), gold, Vector3(0, y + sh + rh + 0.08, 0)).scale = Vector3(sw * 0.56 + 0.3, 0.16, 0.2)
		for lr: float in [-1.0, 1.0]:
			bd.part(root, bd.cyl(0.02, 0.14, 0.5, 6), gold, Vector3(lr * (sw * 0.28 + 0.15), y + sh + rh + 0.3, 0))
		# Lanterns hanging from the front eaves.
		for lr: float in [-1.0, 1.0]:
			lantern(bd, root, Vector3(lr * sw * 0.3, y + sh - 0.2, sd * 0.5 + 0.9), 0.55, paper)
		y += sh + rh * 0.45
		sw *= 0.62
		sd *= 0.7
		sh *= 0.7
	return root


## A hip roof whose slopes sag and whose eaves sweep up at the four corners.
## ex, ez: half the eave's extent; ridge: half the ridge's length; rh: height
## of the ridge above the eaves; up: how far the corners turn up. Base at y = 0.
static func roof_mesh(ex: float, ez: float, ridge: float, rh: float, up: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 10
	var nv := 6
	for side in 4:
		var pts: Array[Vector3] = []
		for j in nv + 1:
			var v := float(j) / nv
			for i in nu + 1:
				var u := lerpf(-1.0, 1.0, float(i) / nu)
				var yy := rh * (1.0 - v) - rh * 0.2 * sin(PI * v) + up * v * v * pow(absf(u), 3.0)
				var p: Vector3
				if side < 2:
					var sg := 1.0 if side == 0 else -1.0
					p = Vector3(u * lerpf(ridge, ex, v), yy, sg * lerpf(0.0, ez, v))
				else:
					var sg := 1.0 if side == 2 else -1.0
					p = Vector3(sg * lerpf(ridge, ex, v), yy, u * lerpf(0.0, ez, v))
				pts.append(p)
		for j in nv:
			for i in nu:
				var a := pts[j * (nu + 1) + i]
				var b := pts[j * (nu + 1) + i + 1]
				var c := pts[(j + 1) * (nu + 1) + i]
				var e := pts[(j + 1) * (nu + 1) + i + 1]
				for p: Vector3 in [a, c, b, b, c, e]:
					st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## A crooked mountain pine about h metres tall: a leaning, kinked trunk with
## a branch or two, each ending in a flat, layered pad of needles, as pines
## are painted. snowy lays snow on every pad.
static func pine(bd: Backdrop, parent: Node3D, pos: Vector3, h: float, snowy := false) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = bd.rand(0.0, TAU)
	parent.add_child(root)
	var bark := bd.mat(Color("4a3a2e"))
	var needles := bd.mat(PINE.lerp(bd.colour("canopy"), 0.2))
	var snow := bd.mat(SNOW)
	var pad := SphereMesh.new()
	pad.radial_segments = 10
	pad.rings = 4
	var at := Node3D.new()
	root.add_child(at)
	var seg := h / 3.0
	for k in 3:
		at.rotation.z = bd.rand(-0.35, 0.35) + (0.25 if k == 1 else 0.0)
		at.rotation.x = bd.rand(-0.2, 0.2)
		var r := h * 0.055 * (1.0 - 0.25 * k)
		bd.part(at, bd.cyl(r * 0.8, r, seg, 6), bark, Vector3(0, seg * 0.5, 0))
		if k >= 1:
			# A branch reaching out sideways, ending in a pad.
			var br := Node3D.new()
			br.position.y = seg * 0.7
			br.rotation = Vector3(0, bd.rand(0.0, TAU), PI * 0.5 - bd.rand(0.1, 0.4))
			at.add_child(br)
			var bl := h * bd.rand(0.25, 0.4)
			bd.part(br, bd.cyl(r * 0.3, r * 0.6, bl, 5), bark, Vector3(0, bl * 0.5, 0))
			_pine_pad(bd, br, Vector3(0, bl, 0), h * bd.rand(0.32, 0.42), needles, snow, snowy, Vector3(0, 0, -br.rotation.z))
		var next := Node3D.new()
		next.position.y = seg
		at.add_child(next)
		at = next
	_pine_pad(bd, at, Vector3.ZERO, h * 0.45, needles, snow, snowy, Vector3.ZERO)
	return root


static func _pine_pad(bd: Backdrop, parent: Node3D, pos: Vector3, r: float, needles: Material, snow: Material,
		snowy: bool, rot: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation = rot
	parent.add_child(holder)
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 4
	bd.part(holder, mesh, needles, Vector3.ZERO).scale = Vector3(r, r * 0.26, r * 0.8)
	bd.part(holder, mesh, needles, Vector3(r * 0.35, r * 0.18, 0)).scale = Vector3(r * 0.6, r * 0.2, r * 0.5)
	if snowy:
		bd.part(holder, mesh, snow, Vector3(0, r * 0.12, 0)).scale = Vector3(r * 0.85, r * 0.16, r * 0.65)


## A red paifang gate w wide and h tall, three bays: four posts (the outer
## two shorter), beams with a gold plaque over the middle bay, and a little
## upswept tile roof over each bay, the middle one highest; a lantern hangs
## in the middle bay.
static func gate(bd: Backdrop, parent: Node3D, pos: Vector3, w: float, h: float, rot_y: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var red := bd.mat(RED)
	var tile := bd.mat(bd.colour("tile"))
	tile.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gold := bd.mat(bd.colour("gold"))
	var stone := bd.mat(Color("6a645a"))
	var bays: Array[Vector3] = [Vector3(-w * 0.36, w * 0.12, h * 0.72), Vector3(0, w * 0.24, h), Vector3(w * 0.36, w * 0.12, h * 0.72)]
	for x: float in [-w * 0.5, -w * 0.24, w * 0.24, w * 0.5]:
		var ph := h * (0.72 if absf(x) > w * 0.3 else 1.0)
		bd.part(root, bd.cyl(0.14, 0.16, ph, 8), red, Vector3(x, ph * 0.5, 0))
		bd.part(root, BoxMesh.new(), stone, Vector3(x, 0.22, 0)).scale = Vector3(0.5, 0.45, 0.8)
	for b in bays:
		# Beam, then roof over this bay.
		bd.part(root, BoxMesh.new(), red, Vector3(b.x, b.z - 0.3, 0)).scale = Vector3(b.y * 2.0 + 0.3, 0.28, 0.28)
		var roof := MeshInstance3D.new()
		roof.mesh = roof_mesh(b.y + 0.45, 0.55, b.y * 0.7, 0.45, 0.3)
		roof.material_override = tile
		roof.position = Vector3(b.x, b.z - 0.12, 0)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(roof)
	bd.part(root, BoxMesh.new(), red, Vector3(0, h * 0.62, 0)).scale = Vector3(w * 0.5, 0.24, 0.26)
	bd.part(root, BoxMesh.new(), gold, Vector3(0, h * 0.8, 0.05)).scale = Vector3(w * 0.22, h * 0.2, 0.3)
	lantern(bd, root, Vector3(0, h * 0.62 - 0.1, 0.0), 0.7, bd.glow_mat(PAPER_RED, 1.3))
	return root


## A round red pavilion with a pointed roof, s metres to a unit.
static func pavilion(bd: Backdrop, parent: Node3D, pos: Vector3, s: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var red := bd.mat(RED)
	var tile := bd.mat(bd.colour("tile"))
	var gold := bd.mat(bd.colour("gold"))
	bd.part(root, bd.cyl(s * 0.95, s, 0.25, 12), bd.mat(Color("8c8478")), Vector3(0, 0.12, 0))
	for k in 6:
		var a := TAU * k / 6.0
		bd.part(root, bd.cyl(0.08 * s, 0.08 * s, s, 6), red, Vector3(cos(a) * s * 0.75, s * 0.5 + 0.25, sin(a) * s * 0.75))
	bd.part(root, bd.cyl(0.05, s * 1.25, s * 0.75, 6), tile, Vector3(0, s * 1.6, 0))
	bd.part(root, bd.cyl(0.02, 0.09 * s, 0.5 * s, 6), gold, Vector3(0, s * 2.1, 0))
	lantern(bd, root, Vector3(0, s * 1.2, 0), 0.4 * s, bd.glow_mat(PAPER_RED, 1.3))
	return root


## A pagoda with a warm lantern hanging at every storey's eaves.
static func pagoda_lit(bd: Backdrop, parent: Node3D, pos: Vector3, tiers: int, s: float, glow := PAPER_RED) -> Node3D:
	var root := bd.pagoda(parent, pos, tiers, s)
	var paper := bd.glow_mat(glow, 1.4)
	for t in tiers:
		var w := (2.0 - 0.28 * t) * s
		for k in 2:
			var a := PI * k + 0.6
			lantern(bd, root, Vector3(cos(a) * w * 1.15, t * 1.4 * s + 1.0 * s, sin(a) * w * 1.15), 0.35 * s, paper)
	return root


## A stone post with a lantern hanging off its arm.
static func lantern_post(bd: Backdrop, parent: Node3D, pos: Vector3) -> void:
	var wood := bd.mat(Color("3a2a1e"))
	bd.part(parent, bd.cyl(0.08, 0.1, 2.4, 6), wood, pos + Vector3(0, 1.2, 0))
	bd.part(parent, BoxMesh.new(), wood, pos + Vector3(0.35, 2.3, 0)).scale = Vector3(0.8, 0.08, 0.08)
	lantern(bd, parent, pos + Vector3(0.65, 2.25, 0), 0.5, bd.glow_mat(PAPER_RED, 1.3))


## A round paper lantern hanging from a hook at pos, size metres tall: a
## glowing paper body between gold caps, with a tassel, swaying gently.
static func lantern(bd: Backdrop, parent: Node3D, pos: Vector3, size: float, paper: Material) -> Node3D:
	var hook := Node3D.new()
	hook.position = pos
	parent.add_child(hook)
	var gold := bd.mat(bd.colour("gold"))
	var cord := bd.mat(Color("2a1a12"))
	var drop := size * 0.35
	bd.part(hook, bd.cyl(0.015, 0.015, drop, 4), cord, Vector3(0, -drop * 0.5, 0))
	var body := SphereMesh.new()
	body.radial_segments = 10
	body.rings = 6
	var mid := -drop - size * 0.5
	bd.part(hook, body, paper, Vector3(0, mid, 0)).scale = Vector3(size * 0.85, size * 0.9, size * 0.85)
	bd.part(hook, bd.cyl(size * 0.17, size * 0.17, size * 0.1, 8), gold, Vector3(0, mid + size * 0.45, 0))
	bd.part(hook, bd.cyl(size * 0.17, size * 0.17, size * 0.1, 8), gold, Vector3(0, mid - size * 0.45, 0))
	bd.part(hook, bd.cyl(0.01, size * 0.05, size * 0.35, 4), bd.mat(RED), Vector3(0, mid - size * 0.7, 0))
	bd.sway(hook, 0.07, bd.rand(0.5, 0.9))
	return hook


## A cord sagging between a and b with n lanterns hanging from it, red and
## gold in turn.
static func lantern_string(bd: Backdrop, parent: Node3D, a: Vector3, b: Vector3, n: int, sag: float) -> void:
	var cord := bd.mat(Color("2a1a12"))
	var segs := 12
	var prev := a
	var red := bd.glow_mat(PAPER_RED, 1.3)
	var gold := bd.glow_mat(PAPER_GOLD, 1.1)
	for i in range(1, segs + 1):
		var t := float(i) / segs
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var mid := (prev + p) * 0.5
		var seg := bd.part(parent, bd.cyl(0.025, 0.025, prev.distance_to(p), 4), cord, mid)
		seg.basis = Basis(_perp(p - prev), (p - prev).normalized(), _perp(p - prev).cross((p - prev).normalized()))
		prev = p
	for k in n:
		var t := (float(k) + 0.5) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		lantern(bd, parent, p, bd.rand(0.9, 1.1), red if k % 2 == 0 else gold)


static func _perp(v: Vector3) -> Vector3:
	var d := v.normalized()
	var p := d.cross(Vector3.UP)
	if p.length() < 0.01:
		p = d.cross(Vector3.RIGHT)
	return p.normalized()


## A waterfall pouring off a lip at top (its centre), facing out along
## facing, down to bottom_y, width metres wide, with spray at its foot when
## spray is on. Returns its material.
static func cascade(bd: Backdrop, top: Vector3, bottom_y: float, width: float, facing: Vector3,
		water := Color(-1, 0, 0), foam := Color(-1, 0, 0), speed := 1.0, energy := 1.0, spray := true) -> ShaderMaterial:
	if _cascade_shader == null:
		_cascade_shader = Shader.new()
		_cascade_shader.code = CASCADE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _cascade_shader
	var mist := bd.colour("mist")
	m.set_shader_parameter("water_col", water if water.r >= 0.0 else bd.colour("deep").lerp(mist, 0.55))
	m.set_shader_parameter("foam_col", foam if foam.r >= 0.0 else mist.lerp(Color.WHITE, 0.6))
	m.set_shader_parameter("speed", speed)
	m.set_shader_parameter("energy", energy)
	var h := top.y - bottom_y
	var quad := QuadMesh.new()
	quad.size = Vector2(width, h)
	var fall := bd.part(bd.layer, quad, m, Vector3(top.x, top.y - h * 0.5, top.z))
	fall.rotation.y = atan2(facing.x, facing.z)
	if energy > 1.0:
		m.render_priority = 1
	if spray:
		var plume := bd.plume(Color(1, 1, 1, 0.4), 1.0, 1.6)
		bd.particles(Vector3(top.x, bottom_y + 0.5, top.z) + facing * 0.5, 16, 7.0, plume, 5.0, Color.WHITE)
	return m


## A river ribbon width metres wide following path (x, z points) on the water
## at y, flowing from the first point to the last.
static func river(bd: Backdrop, path: Array, width: float, y := Backdrop.LAKE_Y + 0.08, alpha := 0.6) -> void:
	if _river_shader == null:
		_river_shader = Shader.new()
		_river_shader.code = RIVER_SHADER
	# Smooth the path (Catmull-Rom) into short steps.
	var pts: Array[Vector2] = []
	for i in path.size() - 1:
		var p0: Vector2 = path[maxi(i - 1, 0)]
		var p1: Vector2 = path[i]
		var p2: Vector2 = path[i + 1]
		var p3: Vector2 = path[mini(i + 2, path.size() - 1)]
		for k in 8:
			var t := k / 8.0
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	pts.append(path[path.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var along := 0.0
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var n := Vector2(-dir.y, dir.x) * width * 0.5
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		for s: float in [0.0, 1.0]:
			var p := pts[i] + n * (s * 2.0 - 1.0)
			st.set_uv(Vector2(s, along))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, y, p.y))
	var m := ShaderMaterial.new()
	m.shader = _river_shader
	var mist := bd.colour("mist")
	m.set_shader_parameter("water_col", bd.colour("deep").lerp(bd.colour("canopy"), 0.3).lerp(mist, 0.35))
	m.set_shader_parameter("foam_col", mist.lerp(Color.WHITE, 0.5))
	m.set_shader_parameter("haze_col", bd.colour("haze"))
	m.set_shader_parameter("length_m", along)
	m.set_shader_parameter("alpha_max", alpha)
	bd.part(bd.layer, st.commit(), m, Vector3.ZERO)


## Paper sky lanterns, glowing softly, rising slowly from the water far out
## round the arena; they fade out long before they reach its height.
static func sky_lanterns(bd: Backdrop, count: int) -> void:
	var pm := ParticleProcessMaterial.new()
	_ring(pm, 75.0, 24.0, 6.0)
	pm.direction = Vector3(0.1, 1, 0.05)
	pm.spread = 6.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0.03, 0, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	pm.color_ramp = bd.fade_ramp(Color(1.0, 0.66, 0.32), 0.25)
	bd.particles(Vector3(0, Backdrop.LAKE_Y + 2.0, 0), count, 34.0, pm, 1.3, Color.WHITE, true)


## Petals or leaves of colour c fluttering down round the arena, never over it.
static func petals(bd: Backdrop, c: Color, count: int) -> void:
	var pm := ParticleProcessMaterial.new()
	_ring(pm, 44.0, Backdrop.CLEAR_RADIUS + 3.0, 24.0)
	pm.direction = Vector3(0.4, -1, 0.15)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0.1, -0.12, 0.04)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -60.0
	pm.angular_velocity_max = 60.0
	pm.color_ramp = bd.fade_ramp(Color(c, 0.9), 0.1)
	var p := bd.particles(Vector3(0, -10, 0), count, 20.0, pm, 0.32, Color.WHITE)
	(p.draw_pass_1 as QuadMesh).size = Vector2(0.3, 0.2)


## Fireflies: tiny warm sparks wandering slowly low over the water.
static func fireflies(bd: Backdrop, c: Color, count: int, y := Backdrop.LAKE_Y + 3.0) -> void:
	var pm := ParticleProcessMaterial.new()
	_ring(pm, 40.0, Backdrop.CLEAR_RADIUS + 6.0, 5.0)
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_speed_random = 0.3
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.12
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.35, 0.5, 0.65, 0.8, 1.0])
	g.colors = PackedColorArray([Color(c, 0), c, Color(c, 0.3), c, Color(c, 0.4), c, Color(c, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	pm.color_ramp = ramp
	bd.particles(Vector3(0, y, 0), count, 10.0, pm, 0.28, Color.WHITE, true)


## A flock of birds of kind (BirdFlock.KINDS) crossing now and then.
static func birds(bd: Backdrop, kind: String, height := Vector2(-16.0, -6.0), near := 20.0) -> void:
	var flock := BirdFlock.new()
	flock.name = "Birds"
	bd.layer.add_child(flock)
	flock.setup(kind, height, near, Backdrop.SEED + kind.length())


## A ring emitter on pm: outer and inner radius, height.
static func _ring(pm: ParticleProcessMaterial, outer: float, inner: float, height: float) -> void:
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = outer
	pm.emission_ring_inner_radius = inner
	pm.emission_ring_height = height
