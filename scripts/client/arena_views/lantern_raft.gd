extends ArenaView
## Lantern Raft: a plank raft lit by paper lanterns, floating on dark water. The
## raft leans with the synced tilt (hazard.to_array() = [x, z], pointing at the
## low side) and its lanterns swing toward the low side.
##
## The client's platform disc is made invisible; this view draws its own deck
## and scales it to the arena radius every frame, so sudden death still shrinks
## what players see.
##
## Cargo crates ride on the deck (PropsView, from the synced LooseProps after
## the tilt in the hazard array): they skid as the deck tips, jump when
## struck and splash into the river when shoved overboard.

const PLANKS := 17
const LANTERNS := 8
const WATER_Y := -0.75
const WOOD := [Color("8a6239"), Color("7b5531"), Color("94693f")]
const LANTERN_COLOURS := [Color("ff5a3c"), Color("ffb347")]
## How strongly the painted lotus shows on the planks.
const DECK_ART_STRENGTH := 0.32
## The painted lotus, laid on the planks: art texture, faded, cut off at the
## deck's current edge and drawn before other see-through things (effects).
const DECK_ART_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic;
uniform float strength = 0.4;
uniform float clip_radius = 100.0;
uniform float span = 18.0;
varying vec2 local_xz;
void vertex() {
	local_xz = VERTEX.xz;
}
void fragment() {
	if (length(local_xz) > clip_radius) {
		discard;
	}
	vec4 c = texture(art, local_xz / span + 0.5);
	ALBEDO = c.rgb / max(c.a, 0.001);
	ALPHA = c.a * strength;
	ROUGHNESS = 0.9;
}
"""

var _deck: Node3D        ## leans with the tilt; origin = arena centre at deck level
var _scaled: Node3D      ## child of _deck, scaled to the arena radius
var _water: MeshInstance3D
var _ripples: Array[MeshInstance3D] = []
var _posts: Array[Node3D] = []
var _lamps: Array[Node3D] = []  ## swing pivots under each post's arm
var _shown := Vector2.ZERO      ## smoothed tilt, so 30 Hz snapshots look fluid
var _radius := Rules.ARENA_RADIUS  ## the arena radius last drawn
var _deck_art_mat: ShaderMaterial = null  ## the painted lotus, once baked
var _foam: MeshInstance3D
var _foam_mat: ShaderMaterial
var _crates: PropsView
var _debris: ArenaDebris
var _splash_mat: StandardMaterial3D
const CRATE_SIDE := 0.72
## Broken white foam lapping round the raft on the water, drifting.
const FOAM_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform float radius = 9.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
varying vec2 p;
void vertex() {
	p = VERTEX.xz;
}
void fragment() {
	float r = length(p);
	float a = atan(p.y, p.x);
	float band = smoothstep(radius - 0.3, radius + 0.05, r) * (1.0 - smoothstep(radius + 0.1, radius + 1.1, r));
	float n = noise(vec2(a * 18.0 + TIME * 0.3, r * 3.0 - TIME * 0.8));
	n = n * 0.7 + 0.3 * noise(vec2(a * 50.0 - TIME * 0.5, r * 8.0));
	float foam = smoothstep(0.45, 0.75, n) * band;
	ALBEDO = vec3(0.85, 0.92, 0.95);
	ALPHA = foam * 0.4;
}
"""


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	for m: StandardMaterial3D in [top, edge]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0, 0, 0, 0)

	_water = MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 45.0
	wm.bottom_radius = 45.0
	wm.height = 0.1
	wm.radial_segments = 48
	var water_mat := _mat(Color("17394c"), 0.85)  # glossy, so it mirrors the night sky
	water_mat.metallic = 0.25
	wm.material = water_mat
	_water.mesh = wm
	_water.position.y = WATER_Y
	add_child(_water)
	for i in 3:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.97
		tm.outer_radius = 1.0
		tm.rings = 48
		var rmat := _mat(Color(0.55, 0.75, 0.85, 0.35), 0.0)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.material = rmat
		ring.mesh = tm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_ripples.append(ring)

	_deck = Node3D.new()
	add_child(_deck)
	_scaled = Node3D.new()
	_deck.add_child(_scaled)

	# Hull: a dark tarred rim under the planks.
	var hull := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 1.0
	hm.bottom_radius = 0.93
	hm.height = 0.4
	hm.radial_segments = 64
	hm.material = _mat(Color("5a3d26"), 0.0)
	hull.mesh = hm
	hull.position.y = -0.24
	_scaled.add_child(hull)

	# Planks running front to back, cut to the circle (unit-radius space).
	var w := 2.0 / PLANKS
	for i in PLANKS:
		var x := -1.0 + w * (i + 0.5)
		var len := 2.0 * sqrt(maxf(0.0, 1.0 - x * x)) * 0.985
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 0.9, 0.08, len)
		bm.material = _mat(WOOD[i % WOOD.size()], 0.0)
		plank.mesh = bm
		plank.position = Vector3(x, -0.04, 0.0)
		_scaled.add_child(plank)
	# Lantern posts round the rim, placed each frame at the current radius.
	for i in LANTERNS:
		var post := Node3D.new()
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.05
		pm.bottom_radius = 0.07
		pm.height = 1.7
		pm.material = _mat(Color("2e1f14"), 0.0)
		pole.mesh = pm
		pole.position.y = 0.85
		post.add_child(pole)
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.05, 0.05, 0.45)
		am.material = pm.material
		arm.mesh = am
		arm.position = Vector3(0, 1.66, 0.2)
		post.add_child(arm)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 1.64, 0.4)
		post.add_child(pivot)
		var colour: Color = LANTERN_COLOURS[i % LANTERN_COLOURS.size()]
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.46
		var lm := _mat(colour, 0.0)
		lm.emission_enabled = true
		lm.emission = colour
		lm.emission_energy_multiplier = 2.2
		sm.material = lm
		lamp.mesh = sm
		lamp.position.y = -0.3
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(lamp)
		if i % 2 == 0:
			var light := OmniLight3D.new()
			light.light_color = colour
			light.light_energy = 1.2
			light.omni_range = 4.5
			light.position.y = -0.3
			pivot.add_child(light)
		_deck.add_child(post)
		_posts.append(post)
		_lamps.append(pivot)
	_make_crates()
	_bake_floor_art(Color(0, 0, 0, 0), _lay_deck_art)
	_bake_floor_art(Color(0, 0, 0, 0), _lay_plank_detail, _paint_planks)
	# Foam where the river laps round the raft.
	_foam = MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(26.0, 26.0)
	_foam_mat = ShaderMaterial.new()
	var fs := Shader.new()
	fs.code = FOAM_SHADER
	_foam_mat.shader = fs
	fm.material = _foam_mat
	_foam.mesh = fm
	_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_foam)


func _make_crates() -> void:
	var plank := _mat(Color("b07d4a"), 0.1)
	var frame := _mat(Color("6b4426"), 0.1)
	var rope := _mat(Color("d6c08a"), 0.0)
	var stamp := _mat(Color("c23a2a"), 0.2)
	_splash_mat = _mat(Color("cfe9f2"), 0.6)
	_debris = ArenaDebris.new()
	add_child(_debris)
	_crates = PropsView.new()
	_crates.motion = "slide"
	_crates.radius = Rules.RAFT_CRATE_RADIUS
	_crates.lift = CRATE_SIDE * 0.5
	_crates.kind = "crate"
	_crates.view = self
	_crates.debris = _debris
	_crates.chip_mat = plank
	_crates.chip_size = Vector3(0.05, 0.03, 0.18)
	_crates.kick_sound = ["hit_3", -2.0, 0.65]
	_crates.hit_sound = ["impact_thud", 0.0, 1.15]
	_crates.fall_sound = ["splash", -2.0, 0.9]
	_deck.add_child(_crates)
	_crates.wake_glyph = "力"  # its rune when awakened (AwakenMark)
	_crates.wake_axis = Vector3.UP
	_crates.setup(Rules.RAFT_CRATE_SPOTS.size(), Rules.RAFT_CRATE_SPOTS, func(i: int) -> Node3D:
		var c := Node3D.new()
		c.rotation.y = 0.4 + float(i) * 0.9
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * CRATE_SIDE * 0.96
		bm.material = plank
		box.mesh = bm
		c.add_child(box)
		# Dark frame along the twelve edges.
		var h := CRATE_SIDE * 0.5
		for axis in 3:
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var edge := MeshInstance3D.new()
					var em := BoxMesh.new()
					var size := Vector3.ONE * 0.08
					size[axis] = CRATE_SIDE
					em.size = size
					em.material = frame
					edge.mesh = em
					var p := Vector3(sx, sy, 0.0) * h
					if axis == 0:
						p = Vector3(0.0, sx * h, sy * h)
					elif axis == 1:
						p = Vector3(sx * h, 0.0, sy * h)
					edge.position = p
					c.add_child(edge)
		# A diagonal brace and a red shipper's stamp on two faces.
		for face in [Vector3(0, 0, 1), Vector3(1, 0, 0)]:
			var brace := MeshInstance3D.new()
			var br := BoxMesh.new()
			br.size = Vector3(CRATE_SIDE * 1.25, 0.07, 0.03)
			br.material = frame
			brace.mesh = br
			brace.position = face * (h + 0.01)
			brace.basis = Basis.looking_at(-face, Vector3.UP) * Basis(Vector3.BACK, PI / 4.0)
			c.add_child(brace)
			var st := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.2, 0.2, 0.01)
			sm.material = stamp
			st.mesh = sm
			st.position = face * (h + 0.025) + Vector3(0, 0.12, 0) + face.cross(Vector3.UP) * 0.12
			st.basis = Basis.looking_at(-face, Vector3.UP)
			c.add_child(st)
		# Rope round the middle.
		var band := MeshInstance3D.new()
		var bandm := BoxMesh.new()
		bandm.size = Vector3(CRATE_SIDE + 0.03, 0.05, CRATE_SIDE + 0.03)
		bandm.material = rope
		band.mesh = bandm
		c.add_child(band)
		return c)


## Floor art: a lotus (lian, purity rising from the water) painted in faded
## rose and gold on the planks, on its pad, in the middle of the raft.
func paint_floor(art: FloorArt) -> void:
	const S := 1.5  # the lotus's scale; its root sits just in front of the centre
	var root := Vector2(0.0, 1.6)
	var pad := PackedVector2Array()
	for i in 48:
		var a := TAU * float(i) / 48.0
		pad.append(art.px(root + Vector2(cos(a) * 2.5, 0.25 + sin(a) * 0.55) * S))
	art.draw_colored_polygon(pad, Color("7d9a46"))
	# Outer petals first, then the inner ones over them.
	for p: Array in [[78.0, 1.5, Color("e6a0a8")], [52.0, 2.1, Color("e6a0a8")], [26.0, 2.5, Color("d9707e")],
			[0.0, 2.7, Color("c8505f")]]:
		for side: float in ([0.0] if float(p[0]) == 0.0 else [-1.0, 1.0]):
			var a := deg_to_rad(float(p[0]) * side)
			var tip := root + Vector2(sin(a), -cos(a)) * float(p[1]) * S
			art.petal(root, tip, 0.95 * S, p[2])
	art.draw_circle(art.px(root + Vector2(0, -0.35 * S)), art.m(0.35 * S), Color("e0b04a"))


func _lay_deck_art(tex: Texture2D) -> void:
	_deck_art_mat = _lay_plane(tex, DECK_ART_STRENGTH, 0.004, Material.RENDER_PRIORITY_MIN + 1)


func _lay_plank_detail(tex: Texture2D) -> void:
	_lay_plane(tex, 1.0, 0.003, Material.RENDER_PRIORITY_MIN)


## A painted layer laid over the planks, in the deck's unit-radius space so it
## leans and shrinks with them (sudden death), cut off at the deck's edge.
func _lay_plane(tex: Texture2D, strength: float, y: float, priority: int) -> ShaderMaterial:
	var span := FloorArt.SPAN / Rules.ARENA_RADIUS
	var plane := PlaneMesh.new()
	plane.size = Vector2(span, span)
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = DECK_ART_SHADER
	mat.shader = shader
	mat.render_priority = priority
	mat.set_shader_parameter("art", tex)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("span", span)
	mat.set_shader_parameter("clip_radius", 0.95)
	plane.material = mat
	var art := MeshInstance3D.new()
	art.mesh = plane
	art.position.y = y  # the planks' tops are at y = 0
	art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scaled.add_child(art)
	return mat


## The planks' own detail, painted over nothing (FloorArt, transparent): grain
## and knots along every plank, nail heads over the battens beneath, rope
## lashings across the seams near the rim, and the wet, darker wood where the
## river splashes up.
func _paint_planks(art: FloorArt) -> void:
	art.rng.seed = 8101
	var w := 2.0 / PLANKS * Rules.ARENA_RADIUS
	var half := w * 0.45
	var grain := Color(Color("3a2414"), 0.28)
	var grain_lite := Color(Color("c89a64"), 0.18)
	for i in PLANKS:
		var x := (-1.0 + 2.0 / PLANKS * (i + 0.5)) * Rules.ARENA_RADIUS
		var reach := sqrt(maxf(0.0, Rules.ARENA_RADIUS * Rules.ARENA_RADIUS - x * x))
		for g in 8:
			var gx := x - half + 0.06 + (half * 2.0 - 0.12) * (float(g) + art.rng.randf_range(0.0, 0.7)) / 8.0
			art.wavy(Vector2(gx, -reach), Vector2(gx, reach), art.rng.randf_range(0.01, 0.03), art.rng.randf_range(1.5, 5.0),
				0.014, grain if g % 2 == 0 else grain_lite, art.rng.randf() * TAU, 80)
		for k in art.rng.randi_range(1, 3):
			art.knot(Vector2(x + art.rng.randf_range(-half * 0.6, half * 0.6), art.rng.randf_range(-reach * 0.8, reach * 0.8)),
				0.06, 0.13, 0.014, Color(Color("2e1a0e"), 0.45))
		# Nails over the battens underneath, with a rust stain each.
		for bz: float in [-6.0, -2.5, 2.5, 6.0]:
			if absf(bz) > reach - 0.4:
				continue
			for nx: float in [-half * 0.55, half * 0.55]:
				var at := Vector2(x + nx, bz + art.rng.randf_range(-0.03, 0.03))
				art.soft_spot(at + Vector2(0, 0.05), 0.07, Color(Color("6a3a1a"), 0.35), 4)
				art.draw_circle(art.px(at), art.m(0.03), Color(Color("2a2420"), 0.9))
				art.draw_circle(art.px(at - Vector2(0.008, 0.008)), art.m(0.012), Color(Color("8a8a84"), 0.8))
	# Rope lashings tying neighbouring planks together near the rim.
	for i in PLANKS - 1:
		var x := (-1.0 + 2.0 / PLANKS * (i + 1)) * Rules.ARENA_RADIUS
		var reach := sqrt(maxf(0.0, Rules.ARENA_RADIUS * Rules.ARENA_RADIUS - x * x)) - 0.7
		if reach < 0.5:
			continue
		for end: float in [-1.0, 1.0]:
			var z := end * reach
			for t in 5:
				var zz := z - end * 0.07 * float(t)
				art.draw_line(art.px(Vector2(x - 0.16, zz - 0.03)), art.px(Vector2(x + 0.16, zz + 0.03)),
					Color(Color("c9a96a"), 0.95), art.m(0.045), true)
				art.draw_line(art.px(Vector2(x - 0.16, zz - 0.03)), art.px(Vector2(x + 0.16, zz + 0.03)),
					Color(Color("7a6238"), 0.5), art.m(0.012), true)
	# Wet wood round the rim: dark soaked patches and drips.
	for i in 60:
		var a := art.rng.randf() * TAU
		var r := art.rng.randf_range(6.8, 8.6)
		art.blob(Vector2.from_angle(a) * r, art.rng.randf_range(0.2, 0.6), Color(Color("1a0f08"), art.rng.randf_range(0.12, 0.22)),
			0.35, art.rng.randf_range(0.5, 1.0), art.rng.randf() * TAU)
	art.speckle(Vector2.ZERO, 8.6, 500, 0.02, [Color(Color("1a0f08"), 0.2)])


func floor_node() -> Node3D:
	return _deck


func update_view(hazard: Hazard, fight_time: float, arena_radius: float, delta: float) -> void:
	var a := hazard.to_array()
	var tilt := Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	_shown = _shown.lerp(tilt, 1.0 - exp(-8.0 * delta))
	var lean := deg_to_rad(Rules.RAFT_VIEW_TILT_DEG)
	# Low side toward +x: roll about z the negative way; toward +z: about x positively.
	_deck.rotation = Vector3(_shown.y * lean, 0.0, -_shown.x * lean)
	_scaled.scale = Vector3(arena_radius, 1.0, arena_radius)
	_radius = arena_radius
	_crates.update(hazard.get("crates") as LooseProps, delta)
	if _foam != null:
		_foam.position.y = WATER_Y + 0.06 + sin(fight_time * 1.3) * 0.04
		_foam_mat.set_shader_parameter("radius", arena_radius * 0.97)

	var t := fight_time
	_water.position.y = WATER_Y + sin(t * 1.3) * 0.04
	for i in _ripples.size():
		var k := fmod(t * 0.25 + float(i) / _ripples.size(), 1.0)
		var ring := _ripples[i]
		var r := arena_radius * (1.03 + k * 0.35)
		ring.scale = Vector3(r, 1.0, r)
		ring.position.y = _water.position.y + 0.06
		(((ring.mesh as TorusMesh).material) as StandardMaterial3D).albedo_color.a = 0.35 * (1.0 - k)

	for i in _posts.size():
		var ang := TAU * (float(i) + 0.5) / _posts.size()
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var post := _posts[i]
		post.position = dir * arena_radius * 0.97
		# Arm points inward over the deck edge.
		post.rotation.y = atan2(-dir.x, -dir.z)
		# Lanterns hang toward the low side, plus a little bob of their own.
		var swing := _shown * 0.5 + Vector2(sin(t * 2.1 + i), cos(t * 1.7 + i * 1.3)) * 0.04
		var pivot := _lamps[i]
		# Global, so the lantern hangs from the leaning deck. Outside the scene
		# tree (the view-build test) global transforms are unavailable.
		if pivot.is_inside_tree():
			pivot.global_rotation = Vector3(swing.y, 0.0, -swing.x)


func on_event(ev: Dictionary) -> void:
	_crates.react(ev)
	if str(ev.get("k", "")) == "crate" and String(ev["t"]) == "prop_fall":
		# Overboard: a splash where it meets the river, a beat later.
		var at := _crates.shown(int(ev["i"]))
		var out := Vector2(at.x, at.z).normalized() * 0.8
		var water := Vector3(at.x + out.x, WATER_Y + 0.1, at.z + out.y)
		get_tree().create_timer(0.35).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			_debris.burst(water, Vector2.ZERO, 22, _splash_mat, Vector3(0.07, 0.07, 0.07), Vector2(0.5, 2.5),
				Vector2(3.0, 6.0), Vector2(0.6, 1.0), "sphere")
			_debris.ring(water, Color(0.85, 0.95, 1.0, 0.8), 0.4, 2.2, 0.9)
			_shake_camera(0.1))


func _mat(c: Color, rough_less: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0 - rough_less
	return m


## Backdrop: dusk on a river in the valley. The raft has its own water, so
## the valley below is hidden; karst peaks and bamboo rise from the water.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("1f4250"),
		"sky_horizon": Color("e8a27a"),
		"haze": Color("3e4e58"),
		"deep": Color("0e1a20"),
		"mist": Color("8a9cb0"),
		"mist_shade": Color("3e4e60"),
		"karst": Color("4a5452"),
		"karst_top": Color("2f4a34"),
		"canopy": Color("2f5a34"),
		"bamboo": Color("4a6a3a"),
		"leaf": Color("6f9a4a"),
		"depths": false,
		# Where the run-in's stalks meet the water: the top of the mist lying
		# on it (build_backdrop's noise sheet), which would otherwise wash
		# their feet pale.
		"water_y": WATER_Y + 0.4,
	}


## Backdrop props: red paper lanterns drifting on the water round the raft,
## each with its glow on the water; karst peaks and bamboo standing in the
## river; and low mist on the water.
func build_backdrop(bd: Backdrop) -> void:
	var drift := Node3D.new()
	bd.layer.add_child(drift)
	bd.orbit(drift, 0.025)
	var floor_y := WATER_Y + 0.05
	var red := Color("e8402a")
	var paper := bd.mat(red, red, 2.4)
	var base := bd.mat(Color("3a2a1e"))
	var gold := bd.mat(Color("d9a441"))
	var pool := bd.mat(red * 0.3, Color.BLACK, 0.0, true)
	pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool.disable_fog = true
	for i in 18:
		var a := TAU * (float(i) + bd.rand(0.0, 0.7)) / 18.0
		var d := bd.rand(Backdrop.CLEAR_RADIUS + 1.0, 34.0)
		var lantern := Node3D.new()
		lantern.position = Vector3(cos(a) * d, floor_y, sin(a) * d)
		drift.add_child(lantern)
		bd.bob(lantern, 0.05, bd.rand(0.8, 1.4))
		bd.part(lantern, bd.cyl(0.32, 0.32, 0.06, 8), base, Vector3(0, 0.03, 0))
		bd.part(lantern, SphereMesh.new(), paper, Vector3(0, 0.3, 0)).scale = Vector3(0.42, 0.5, 0.42)
		bd.part(lantern, bd.cyl(0.12, 0.12, 0.06, 8), gold, Vector3(0, 0.56, 0))
		# Its glow on the water: a soft additive pool.
		bd.part(lantern, SphereMesh.new(), pool, Vector3.ZERO).scale = Vector3(1.4, 0.02, 1.4)

	# Placed where the camera sees them: to the sides and the far corners.
	var peaks: Array[Vector3] = [Vector3(-17, 3.5, -10), Vector3(18, 4.0, -5), Vector3(-18.5, 2.5, 7),
		Vector3(17, 3.0, 10), Vector3(-7, 3.0, -19)]
	for p in peaks:
		bd.karst(Vector3(p.x, WATER_Y + p.y, p.z), WATER_Y - 1.0, bd.rand(2.2, 3.2))
	var groves: Array[Vector3] = [Vector3(-18, 0, -2), Vector3(16, 0, -14), Vector3(19, 0, 3), Vector3(8, 0, -19)]
	for g in groves:
		bd.bamboo(bd.layer, g + Vector3(0, WATER_Y, 0), 6, 5.0, 1.5)

	bd.noise_sheet(Vector3(0, WATER_Y + 0.35, 0), 90.0, Color("8a9cc8"), bd.colour("mist"),
		0.3, 0.3, Vector2(0.8, 0.2))
