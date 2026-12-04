extends ArenaView
## Frozen Pond: a snowy platform with a glossy disc of pond ice in the middle,
## exactly Rules.ICE_RADIUS wide (the hazard's own region), a few cracks in the
## ice, a low snow bank around it and snow mounds and reeds at the rim.
##
## Patches of thin ice (darker, ringed in frost) crack with every blow the
## synced cracks count (FrozenHazard.cracks): a flash, a shiver, flying
## shards and a new web of cracks. The last one breaks it into a hole of black
## water with a jagged rim and bobbing floes; a fighter that walks in comes
## out in a big splash.
##
## A patch awakened by a dash (FrozenHazard.run_left) glows jade with its 冻 rune
## (AwakenMark) while its jade frost crack races across the ice after the
## synced tip; the fighter it catches is frozen in a block of ice that bursts.

const ICE_Y := 0.022            ## just above the platform top (0.015)
const SNOW := Color("eef3f8")
const SNOW_SHADE := Color("dde7f0")
const ICE := Color("bfe4f4")
const ICE_DEEP := Color("8fc6e2")
const CRACK := Color("f4fbff")
const REED := Color("8a7a52")
## The pond's ice, with depth: darker toward the middle, a layer of trapped
## bubbles and old cracks deep inside that shift against the surface as the
## camera looks (parallax), skate scratches on top and frost at its edge.
## World space, so the pattern holds still as sudden death shrinks the disc;
## the frost follows the disc's own edge.
const ICE_SHADER := """
shader_type spatial;
uniform vec4 ice : source_color;
uniform vec4 deep : source_color;
uniform float pond_radius = 4.5;
varying vec3 world_pos;
varying float local_r;
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1, 0)).x, f.x), mix(hash2(i + vec2(0, 1)).x, hash2(i + vec2(1, 1)).x, f.x), f.y);
}
// Distance to the nearest cell edge (old cracks) and to the nearest cell point (bubbles).
vec2 cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + hash2(i + o) - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return vec2(d2 - d1, d1);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_r = length(VERTEX.xz);
}
void fragment() {
	vec2 p = world_pos.xz;
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
	float r = length(p);
	// Deeper toward the middle, with slow cloudy drift.
	float depth = smoothstep(pond_radius * 0.95, pond_radius * 0.15, r);
	vec3 c = mix(ice.rgb, deep.rgb, depth * 0.85 + (noise(p * 0.8) - 0.5) * 0.25);
	// Deep layer, seen through the ice: offset by the view (parallax).
	vec2 q = p - v.xz / max(v.y, 0.2) * 0.22;
	vec2 cr = cells(q * 0.9);
	float old_crack = (1.0 - smoothstep(0.0, 0.035, cr.x)) * smoothstep(0.35, 0.7, noise(q * 1.3));
	c = mix(c, vec3(0.93, 0.98, 1.0), old_crack * 0.2);
	vec2 bq = p - v.xz / max(v.y, 0.2) * 0.1;
	vec2 b = cells(bq * 6.0);
	float bubbles = smoothstep(0.12, 0.07, b.y) * step(0.72, hash2(floor(bq * 6.0)).y);
	float bubble_rim = smoothstep(0.12, 0.09, b.y) - smoothstep(0.08, 0.05, b.y);
	c = mix(c, vec3(0.97, 1.0, 1.0), bubbles * (0.25 + bubble_rim * 0.6));
	// Skate scratches on the surface.
	float s1 = abs(sin(dot(p, vec2(0.8, 0.6)) * 3.0 + noise(p * 2.0) * 6.0));
	float scratch = (1.0 - smoothstep(0.0, 0.03, s1)) * smoothstep(0.55, 0.8, noise(p * 0.7 + 3.0));
	c = mix(c, vec3(0.95, 0.98, 1.0), scratch * 0.4);
	// Frost creeping in from the edge.
	float edge = smoothstep(pond_radius - 0.7, pond_radius, local_r + (noise(p * 4.0) - 0.5) * 0.5);
	c = mix(c, vec3(0.93, 0.96, 0.99), edge * 0.85);
	ALBEDO = c;
	ROUGHNESS = mix(0.05, 0.6, edge);
	SPECULAR = 0.9;
	CLEARCOAT = 1.0 - edge;
	CLEARCOAT_ROUGHNESS = 0.03;
}
"""
const REED_TIP := Color("5b4630")

var _ice: Node3D            ## ice disc, deep centre and cracks; shrinks with the arena
var _bank: MeshInstance3D   ## snow bank along the pond edge
var _rim: Array[Node3D] = []  ## decorations at the rim, hidden once the arena shrinks past them
var _rim_dist: Array[float] = []
## Per thin-ice patch: {"root", "ice", "webs": [Node3D per crack stage], "hole",
## "floes": [Node3D], "seen", "shake", "flash_mat"}.
var _patches: Array[Dictionary] = []
var _debris: ArenaDebris
var _shard_mat: StandardMaterial3D
var _splash_mat: StandardMaterial3D
var _primed := false
var _time := 0.0
var _marks: Array[AwakenMark] = []
var _tips: Array[Vector2] = []  ## where each frost crack's tip was drawn last
var _frost_mat: StandardMaterial3D
var _block_mat: StandardMaterial3D


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	top.albedo_color = SNOW
	top.roughness = 0.95
	edge.albedo_color = Color("9fb3c4")

	_ice = Node3D.new()
	add_child(_ice)
	var ice_mat := ShaderMaterial.new()
	var ice_shader := Shader.new()
	ice_shader.code = ICE_SHADER
	ice_mat.shader = ice_shader
	ice_mat.set_shader_parameter("ice", ICE)
	ice_mat.set_shader_parameter("deep", ICE_DEEP)
	ice_mat.set_shader_parameter("pond_radius", Rules.ICE_RADIUS)
	_ice.add_child(_disc(Rules.ICE_RADIUS, ICE_Y, ice_mat))
	_add_cracks()

	var bank_mesh := TorusMesh.new()
	bank_mesh.inner_radius = Rules.ICE_RADIUS - 0.02
	bank_mesh.outer_radius = Rules.ICE_RADIUS + 0.3
	bank_mesh.rings = 64
	bank_mesh.material = _snow_mat(SNOW)
	_bank = MeshInstance3D.new()
	_bank.mesh = bank_mesh
	_bank.scale = Vector3(1.0, 0.35, 1.0)
	add_child(_bank)

	# Snow mounds around the rim, clear of the spawn ring.
	for i in 7:
		var ang := TAU * (float(i) + 0.35) / 7.0
		var d := 7.2 + 0.25 * float(i % 3) / 2.0
		var size := 0.45 + 0.15 * float((i * 5) % 3)
		_add_mound(Vector3(cos(ang) * d, 0.0, sin(ang) * d), size)
	# Clumps of reeds where the ice meets the snow.
	for ang_deg: float in [35.0, 150.0, 250.0, 320.0]:
		var ang := deg_to_rad(ang_deg)
		_add_reeds(Vector3(cos(ang), 0.0, sin(ang)) * (Rules.ICE_RADIUS + 0.45))
	_debris = ArenaDebris.new()
	add_child(_debris)
	_shard_mat = _ice_mat(Color("e8f6ff"))
	_splash_mat = StandardMaterial3D.new()
	_splash_mat.albedo_color = Color("dff3ff")
	for i in Rules.ICE_THIN_SPOTS.size():
		_patches.append(_make_patch(i))
		var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
		var mark := AwakenMark.make("冻", Rules.ICE_THIN_RADIUS * 1.4)
		add_child(mark)
		mark.attach(_patches[i]["ice"] as Node3D, Vector3.UP)
		_marks.append(mark)
		_tips.append(c)
	_frost_mat = StandardMaterial3D.new()
	_frost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_frost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frost_mat.albedo_color = Color(AwakenMark.JADE.lightened(0.45), 1.0)
	_block_mat = StandardMaterial3D.new()
	_block_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_block_mat.albedo_color = Color(0.78, 0.92, 1.0, 0.55)
	_block_mat.roughness = 0.05
	_block_mat.metallic_specular = 1.0
	_block_mat.emission_enabled = true
	_block_mat.emission = Color(0.45, 0.7, 0.95)
	_block_mat.emission_energy_multiplier = 0.4
	_bake_floor(top)


## Floor art: winter plum (梅), blossoming through the cold, painted on the
## snow round the pond: one spray front left with its red seal, a smaller
## one back right. Wind drifts streak the snow faint blue.
func paint_floor(art: FloorArt) -> void:
	art.rng.seed = 3301
	_plum(art, deg_to_rad(150.0), 7.6, -1.0, 1.35)
	_plum(art, deg_to_rad(-35.0), 7.4, 1.0, 1.0)
	var red := art.ink(Color("b8323a"), 0.55)
	var a := deg_to_rad(112.0)
	art.seal(Vector2(cos(a), sin(a)) * 7.7, 0.38, "梅", red, art.ink(Color.WHITE, 0.9), 0.1)
	art.worn(Color("c4d6e8"), 0.3, 1.8, 31, 3.0)
	# Drifts piled against the rim: soft crescents, lit on the windward side
	# and shaded blue behind, with wind ripples.
	art.rng.seed = 3307
	for i in 22:
		var da := art.rng.randf() * TAU
		var c := Vector2.from_angle(da) * art.rng.randf_range(7.4, 8.4)
		var len := art.rng.randf_range(0.7, 1.6)
		art.blob(c + Vector2.from_angle(da) * 0.06, len * 0.5, Color(Color("a9c0d8"), 0.22), 0.2, 0.35, da + PI / 2.0)
		art.blob(c, len * 0.48, Color(Color("ffffff"), 0.5), 0.2, 0.3, da + PI / 2.0)
	for i in 120:
		var wa := art.rng.randf() * TAU
		var c := Vector2.from_angle(wa) * art.rng.randf_range(Rules.ICE_RADIUS + 0.6, 8.5)
		var t := Vector2.from_angle(wa + PI / 2.0)
		art.wavy(c - t * 0.25, c + t * 0.25, 0.03, 1.0, 0.012, Color(Color("b3c8dc"), 0.35), art.rng.randf() * TAU, 10)
	# Frost feathers where the snow meets the ice.
	for i in 220:
		var fa := TAU * float(i) / 220.0 + art.rng.randf_range(-0.01, 0.01)
		var root := Vector2.from_angle(fa) * (Rules.ICE_RADIUS + 0.28)
		var tip := Vector2.from_angle(fa + art.rng.randf_range(-0.15, 0.15)) * (Rules.ICE_RADIUS + art.rng.randf_range(0.45, 0.9))
		art.draw_line(art.px(root), art.px(tip), Color(Color("d8e8f4"), 0.6), art.m(0.02), true)
	# Sparkle: tiny bright crystals and a few blue shadowed footprints.
	art.speckle(Vector2.ZERO, 8.6, 1600, 0.012, [Color(1, 1, 1, 0.9), Color(Color("cfe4f6"), 0.8)])
	for i in 18:
		var pa := art.rng.randf() * TAU
		var c := Vector2.from_angle(pa) * art.rng.randf_range(5.3, 7.0)
		var step := Vector2.from_angle(pa + PI / 2.0 + art.rng.randf_range(-0.4, 0.4))
		for k in 3:
			var at := c + step * 0.35 * float(k) + Vector2(-step.y, step.x) * (0.08 if k % 2 == 0 else -0.08)
			art.blob(at, 0.07, Color(Color("9fb6cf"), 0.3), 0.15, 1.6, step.angle() + PI / 2.0)
	art.worn(Color("ffffff"), 0.25, 0.8, 32)


## A plum branch leaning along the snow band from the angle start (radians)
## at radius r, growing the way of turn (+1/-1), with twigs and blossoms.
func _plum(art: FloorArt, start: float, r: float, turn: float, size: float) -> void:
	var branch := art.ink(Color("3a2e2a"), 0.55)
	var petal := art.ink(Color("c23b48"), 0.55)
	var bud := art.ink(Color("c23b48"), 0.55)
	var heart := art.ink(Color("d9a441"), 0.5)
	var pts := PackedVector2Array()
	var span := 2.6 * size / r  # radians along the band
	for i in 9:
		var k := float(i) / 8.0
		var a := start + turn * span * k
		var rr := r - 0.5 * size * k + 0.18 * size * sin(k * 7.0)
		pts.append(Vector2(cos(a), sin(a)) * rr)
	art.stroke(pts, 0.2 * size, 0.05 * size, branch)
	for t: int in [3, 5, 7]:
		var from := pts[t]
		var out := from.normalized() * (-1.0 if t == 5 else 1.0)
		var along := (pts[t] - pts[t - 1]).normalized()
		var tip := from + (along + out * 0.9).normalized() * 0.8 * size
		art.stroke(PackedVector2Array([from, from.lerp(tip, 0.5) + out * 0.08, tip]), 0.08 * size, 0.03 * size, branch)
		art.blossom(tip, 0.26 * size, petal, heart, art.rng.randf() * TAU)
		art.blossom(from.lerp(tip, 0.45) - out * 0.15 * size, 0.2 * size, petal, heart, art.rng.randf() * TAU)
		art.draw_circle(art.px(from.lerp(tip, 0.75) + out * 0.15 * size), art.m(0.07 * size), bud)
	art.blossom(pts[8], 0.24 * size, petal, heart, 0.4)
	art.blossom(pts[2] + pts[2].normalized() * -0.25 * size, 0.22 * size, petal, heart, 1.1)


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	# The platform top is 0.95 of the arena radius; keep the ice on it.
	var top_r := arena_radius * 0.95
	var s := minf(1.0, top_r / Rules.ICE_RADIUS)
	_ice.scale = Vector3(s, 1.0, s)
	_bank.visible = Rules.ICE_RADIUS + 0.3 <= top_r
	for i in _rim.size():
		_rim[i].visible = _rim_dist[i] <= top_r
	_time += delta
	var cracks: Array = hazard.get("cracks") if hazard.get("cracks") != null else []
	for i in _patches.size():
		_update_patch(i, int(cracks[i]) if i < cracks.size() else 0, delta)
	var run_left: Array = hazard.get("run_left") if hazard.get("run_left") != null else []
	var run_pos: Array = hazard.get("run_pos") if hazard.get("run_pos") != null else []
	for i in _marks.size():
		var racing := i < run_left.size() and float(run_left[i]) > 0.0
		_marks[i].set_power(1.0 if racing else 0.0, delta)
		if racing:
			_frost_trail(i, run_pos[i])
		else:
			_tips[i] = Rules.ICE_THIN_SPOTS[i]
	_primed = true


## Draws the jade frost crack on from where its tip was to `to`: a bright
## jagged line pressed into the ice, fading away.
func _frost_trail(i: int, to: Vector2) -> void:
	var from := _tips[i]
	var d := from.distance_to(to)
	if d < 0.12:
		return
	_tips[i] = to
	if d > 3.0:
		return  # a jump (a late snapshot): start drawing from here
	var jag := Vector2(-(to - from).y, (to - from).x).normalized() * randf_range(-0.08, 0.08)
	var mid := (from + to) * 0.5 + jag
	for seg in [[from, mid], [mid, to]]:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(a.distance_to(b) + 0.04, 0.01, 0.07)
		var mat := _frost_mat.duplicate() as StandardMaterial3D
		box.material = mat
		m.mesh = box
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3((a.x + b.x) * 0.5, ICE_Y + 0.012, (a.y + b.y) * 0.5)
		m.rotation.y = -(b - a).angle()
		add_child(m)
		var tw := m.create_tween()
		tw.tween_property(mat, "albedo_color", Color(0.85, 0.95, 1.0, 0.0), 1.4).set_delay(0.3)
		tw.tween_callback(m.queue_free)
	_debris.burst(Vector3(to.x, 0.06, to.y), Vector2.ZERO, 2, _shard_mat, Vector3(0.05, 0.015, 0.04),
		Vector2(0.4, 1.4), Vector2(1.0, 2.5), Vector2(0.3, 0.6), "prism", 1.0)


## A fighter frozen where it stood: a block of ice that cracks and bursts as
## it is popped out.
func _freeze_block(at: Vector3) -> void:
	var block := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 1.5, 1.2)
	bm.material = _block_mat
	block.mesh = bm
	block.position = at + Vector3(0, 0.75, 0)
	block.rotation.y = randf() * TAU
	block.scale = Vector3(1.0, 0.05, 1.0)
	add_child(block)
	var tw := block.create_tween()
	tw.tween_property(block, "scale", Vector3.ONE, 0.08).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35)
	tw.tween_callback(func() -> void:
		_debris.burst(block.position, Vector2.ZERO, 26, _shard_mat, Vector3(0.12, 0.05, 0.1), Vector2(2.0, 5.0),
			Vector2(2.0, 6.0), Vector2(0.6, 1.1), "prism", 1.4)
		_play("ice_crack", -2.0, 0.75)
		block.queue_free())


func on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"ice_crack":
			var i := int(ev["i"])
			if i < 0 or i >= _patches.size():
				return
			var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
			var dir := Vector2(float(ev["dx"]), float(ev["dz"]))
			var last := int(ev["left"]) == 0
			_debris.burst(Vector3(c.x, 0.08, c.y), dir, 22 if last else 10, _shard_mat, Vector3(0.09, 0.02, 0.06),
				Vector2(1.5, 4.0), Vector2(1.5, 4.0), Vector2(0.6, 1.0), "prism", 1.4)
			_play("ice_crack", -2.0 if last else -5.0, randf_range(0.9, 1.1) * (0.85 if last else 1.0))
			if last:
				_debris.burst(Vector3(c.x, 0.05, c.y), Vector2.ZERO, 16, _splash_mat, Vector3(0.06, 0.06, 0.06),
					Vector2(0.5, 2.0), Vector2(2.5, 5.0), Vector2(0.5, 0.9), "sphere")
				_play("splash", -6.0, 1.2)
				_shake_camera(0.12)
		"prop_wake":
			if String(ev.get("k", "")) == "ice":
				AwakenMark.ring(self, _debris, Vector3(float(ev["x"]), 0.0, float(ev["z"])), Rules.ICE_THIN_RADIUS * 1.4)
				_play("ice_crack", -6.0, 1.3)
		"ice_freeze":
			var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
			_freeze_block(at)
			_play("ice_crack", 0.0, 0.6)
			_debris.ring(at + Vector3(0, 0.05, 0), Color(0.85, 0.95, 1.0, 0.9), 0.4, 1.8, 0.5, true)
			_shake_camera(0.15)
		"dunk":
			var at := Vector3(float(ev["x"]), 0.05, float(ev["z"]))
			_debris.burst(at, Vector2.ZERO, 30, _splash_mat, Vector3(0.07, 0.07, 0.07), Vector2(0.5, 3.0),
				Vector2(4.0, 9.0), Vector2(0.7, 1.2), "sphere")
			_debris.ring(at, Color(0.9, 0.97, 1.0, 0.85), 0.5, 2.4, 0.8)
			_play("splash", 0.0, randf_range(0.95, 1.05))
			_shake_camera(0.18)


# --- thin ice ----------------------------------------------------------------

func _make_patch(i: int) -> Dictionary:
	var c: Vector2 = Rules.ICE_THIN_SPOTS[i]
	var r := Rules.ICE_THIN_RADIUS
	var root := Node3D.new()
	root.position = Vector3(c.x, 0.0, c.y)
	add_child(root)
	# Thin ice: darker (the water shows through), ringed in white frost.
	var ice := Node3D.new()
	root.add_child(ice)
	var thin := _ice_mat(Color("7fb4d6"))
	var flash := StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.albedo_color = Color(1, 1, 1, 0)
	var disc := _disc(r, ICE_Y + 0.006, thin)
	disc.material_overlay = flash
	ice.add_child(disc)
	var frost := TorusMesh.new()
	frost.inner_radius = r - 0.06
	frost.outer_radius = r + 0.02
	frost.rings = 40
	frost.ring_segments = 4
	frost.material = _snow_mat(Color("f2f8fc"))
	var fm := MeshInstance3D.new()
	fm.mesh = frost
	fm.scale = Vector3(1.0, 0.12, 1.0)
	fm.position.y = ICE_Y + 0.008
	ice.add_child(fm)
	# A web of cracks per stage, wider and denser each time.
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color("f8fdff")
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + i
	var webs: Array[Node3D] = []
	for stage in Rules.ICE_THIN_HITS - 1:
		var web := Node3D.new()
		web.visible = false
		ice.add_child(web)
		webs.append(web)
		var arms := 4 + stage * 3
		for k in arms:
			var ang := TAU * float(k) / float(arms) + rng.randf_range(-0.3, 0.3) + stage * 0.4
			var p := Vector2.ZERO
			var reach := r * (0.55 + 0.4 * stage) * rng.randf_range(0.8, 1.0)
			while p.length() < reach:
				var step := Vector2.from_angle(ang + rng.randf_range(-0.5, 0.5)) * rng.randf_range(0.15, 0.3)
				var q := p + step
				var seg := BoxMesh.new()
				seg.size = Vector3(step.length(), 0.004, 0.03 + 0.015 * stage)
				seg.material = crack_mat
				var mi := MeshInstance3D.new()
				mi.mesh = seg
				var mid := (p + q) * 0.5
				mi.position = Vector3(mid.x, ICE_Y + 0.012, mid.y)
				mi.rotation.y = -atan2(step.y, step.x)
				web.add_child(mi)
				p = q
	# The hole: black water, a jagged white rim and a few floes.
	var hole := Node3D.new()
	hole.visible = false
	root.add_child(hole)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("0e2a3d")
	water.roughness = 0.05
	water.metallic_specular = 1.0
	hole.add_child(_disc(Rules.ICE_HOLE_RADIUS + 0.1, ICE_Y + 0.007, water))
	var rim_mat := _ice_mat(Color("f0f9ff"))
	for k in 14:
		var ang := TAU * float(k) / 14.0 + rng.randf_range(-0.1, 0.1)
		var shard := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(rng.randf_range(0.2, 0.34), rng.randf_range(0.08, 0.16), 0.08)
		pm.material = rim_mat
		shard.mesh = pm
		var out := Vector3(cos(ang), 0.0, sin(ang))
		shard.position = out * (Rules.ICE_HOLE_RADIUS + 0.1) + Vector3(0, 0.03, 0)
		shard.basis = Basis.looking_at(out, Vector3.UP) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, -0.2))
		hole.add_child(shard)
	var floes: Array[Node3D] = []
	for k in 3:
		var floe := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(0.2, 0.32), 0.05, rng.randf_range(0.16, 0.26))
		bm.material = rim_mat
		floe.mesh = bm
		var ang := TAU * float(k) / 3.0 + 0.5
		floe.position = Vector3(cos(ang), 0.0, sin(ang)) * Rules.ICE_HOLE_RADIUS * 0.45 + Vector3(0, ICE_Y + 0.02, 0)
		floe.rotation.y = rng.randf() * TAU
		hole.add_child(floe)
		floes.append(floe)
	return {"root": root, "ice": ice, "webs": webs, "hole": hole, "floes": floes, "seen": 0, "shake": 0.0,
		"flash": flash}


## Brings patch i's look in line with its synced cracks: a new crack shivers
## and flashes it, the last opens the hole, a new Round (0) heals it.
func _update_patch(i: int, cracks: int, delta: float) -> void:
	var p: Dictionary = _patches[i]
	var seen := int(p["seen"])
	if cracks != seen:
		p["seen"] = cracks
		if cracks > seen and _primed:
			p["shake"] = 1.0
	var hole := cracks >= Rules.ICE_THIN_HITS
	var webs: Array = p["webs"]
	for k in webs.size():
		(webs[k] as Node3D).visible = cracks > k
	(p["ice"] as Node3D).visible = not hole
	(p["hole"] as Node3D).visible = hole
	var shake := maxf(float(p["shake"]) - delta / 0.45, 0.0)
	p["shake"] = shake
	var wob := sin(shake * 40.0) * 0.06 * shake
	(p["ice"] as Node3D).scale = Vector3(1.0 + wob, 1.0, 1.0 - wob)
	(p["flash"] as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.7 * shake * shake)
	if hole:
		var floes: Array = p["floes"]
		for k in floes.size():
			var f := floes[k] as Node3D
			f.position.y = ICE_Y + 0.02 + sin(_time * 2.2 + k * 2.0) * 0.015
			f.rotation.y += delta * 0.25 * (1.0 if k % 2 == 0 else -1.0)


# --- pieces ----------------------------------------------------------------

func _disc(radius: float, y: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.01
	mesh.radial_segments = 64
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = y
	return mi


func _ice_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.06
	m.metallic_specular = 1.0
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.02
	return m


func _snow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


## A couple of jagged cracks: polylines of thin flat boxes on the ice.
func _add_cracks() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CRACK
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cracks: Array = [
		[Vector2(-3.6, -1.2), Vector2(-2.4, -0.7), Vector2(-1.7, -1.3), Vector2(-0.6, -0.9), Vector2(0.4, -1.6)],
		[Vector2(-1.7, -1.3), Vector2(-1.4, -2.3), Vector2(-0.8, -3.1)],
		[Vector2(1.0, 0.6), Vector2(1.9, 1.4), Vector2(2.4, 1.1), Vector2(3.3, 2.0), Vector2(3.6, 2.4)],
		[Vector2(1.9, 1.4), Vector2(1.6, 2.5)],
	]
	for line: Array in cracks:
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var mesh := BoxMesh.new()
			mesh.size = Vector3(a.distance_to(b), 0.004, 0.045)
			mesh.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			var mid := (a + b) * 0.5
			mi.position = Vector3(mid.x, ICE_Y + 0.009, mid.y)
			mi.rotation.y = -atan2(b.y - a.y, b.x - a.x)
			_ice.add_child(mi)


func _add_mound(at: Vector3, size: float) -> void:
	var mound := Node3D.new()
	mound.position = at
	var big := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.material = _snow_mat(SNOW)
	big.mesh = mesh
	big.scale = Vector3(1.3, 0.45, 1.0)
	mound.add_child(big)
	var small := MeshInstance3D.new()
	var mesh2 := SphereMesh.new()
	mesh2.radius = size * 0.55
	mesh2.height = size * 1.1
	mesh2.material = _snow_mat(SNOW_SHADE)
	small.mesh = mesh2
	small.position = Vector3(size * 0.7, 0.0, size * 0.3)
	small.scale = Vector3(1.0, 0.5, 1.0)
	mound.add_child(small)
	add_child(mound)
	_rim.append(mound)
	_rim_dist.append(Vector2(at.x, at.z).length() + size * 0.8)


func _add_reeds(at: Vector3) -> void:
	var clump := Node3D.new()
	clump.position = at
	var stalk_mat := _snow_mat(REED)
	var tip_mat := _snow_mat(REED_TIP)
	var offsets := [Vector3(0, 0, 0), Vector3(0.18, 0, 0.1), Vector3(-0.12, 0, 0.16), Vector3(0.05, 0, -0.17), Vector3(-0.2, 0, -0.06)]
	for i in offsets.size():
		var h := 0.9 + 0.15 * float(i % 3)
		var stalk := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.015
		mesh.bottom_radius = 0.025
		mesh.height = h
		mesh.radial_segments = 6
		mesh.material = stalk_mat
		stalk.mesh = mesh
		stalk.position = offsets[i] + Vector3(0, h * 0.5, 0)
		stalk.rotation = Vector3(0.12 * float(i % 2 * 2 - 1), 0.0, 0.1 * float(i % 3 - 1))
		clump.add_child(stalk)
		var tip := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.05
		cap.height = 0.24
		cap.material = tip_mat
		tip.mesh = cap
		tip.position = Vector3(0, h * 0.5 - 0.05, 0)
		stalk.add_child(tip)
	add_child(clump)
	_rim.append(clump)
	_rim_dist.append(Vector2(at.x, at.z).length() + 0.25)


## Backdrop: a cold dawn; snow lies on the bamboo and on the karst crowns.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("4f8fa8"),
		"sky_horizon": Color("f4d2b0"),
		"haze": Color("98a8b8"),
		"deep": Color("26323e"),
		"mist": Color("f2f6fb"),
		"mist_shade": Color("a3b3c6"),
		"canopy": Color("dfe8ef"),
		"bamboo": Color("8fa79a"),
		"floor": Color("cfd9e3"),
		"floor_shade": Color("8b9aac"),
		"karst": Color("8a929c"),
		"karst_top": SNOW,
		"rock": Color("4a5566"),
		"rock_top": SNOW,
		"leaf": Color("f4f8fc"),
	}


## Backdrop props: snow falling all around (never over the arena).
func build_backdrop(bd: Backdrop) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 48.0
	pm.emission_ring_inner_radius = Backdrop.CLEAR_RADIUS + 2.0
	pm.emission_ring_height = 30.0
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, -0.2, 0)
	pm.color_ramp = bd.fade_ramp(Color(1, 1, 1, 0.9), 0.1)
	bd.particles(Vector3(0, -8, 0), 360, 14.0, pm, 0.16, Color.WHITE)
