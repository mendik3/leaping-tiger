extends ArenaView
## The Drifting Junk, the Giant Octopus's arena in Boss Rush: the round deck of
## a Chinese fishing junk on a misty grey-green sea. Planks run bow (+z, toward
## the camera) to stern (-z, where the octopus clings); a tarred hull reaches
## past the round deck into a pointed bow and a raised stern below the rail,
## so it reads as a ship while the playable deck stays the sim's disc. A low
## rail runs round the rim (placed at the current radius every frame, so the
## Crumbling rim shows), and the mast stands in the middle with a battened
## red-ochre sail set fore and aft, edge-on to the camera so it hides as
## little as it can.
##
## The whole ship leans with the synced deck tilt (JunkDeck.tilt, pointing at
## the low side; Rules.JUNK_TILT_MAX_DEG at full), smoothed; the client draws
## fighters on the slope through Hazard.ground_height(), and the camera stays
## level. Sea water sloshes in white along the low rail while it leans.
##
## Modelled pieces load from assets/arenas/junk_deck/ when present (deck.glb:
## the deck, hull and rail, bow +Z, built at the full radius in metres, its rim
## two rings of sectors, rim_1_xx and rim_2_xx, that drop away as the Crumbling
## rim takes them; mast.glb: the mast and sail) and replace their primitive
## stand-ins; without them everything here is primitives.
##
## The cargo crates (JunkDeck.crate_pos, solid in the sim) stand on the deck,
## roped down until the octopus's back nine looses them, then slide with it.
##
## Ship life, all of it look only (never in the sim, never a target):
## - gulls circling over the deck that scatter at big hits (boss_hit,
##   octopus_clash, a sever, a Stun) and drift back;
## - waves rising over the low rail while the deck leans, crashing in spray;
## - lanterns on the rail posts and the mast swinging with the tilt;
## - SAILORS frightened sailors cowering behind the mast and the crates, who
##   run from a tentacle's practice swing (and a crate sliding at them) and
##   cheer while the octopus is Stunned or beaten.
## crate.glb, sailor.glb (clips Cower, Flee, Cheer), gull.glb (Fly, Scatter)
## and lantern.glb from assets/arenas/junk_deck/ replace their primitive
## stand-ins when present: built at game size in metres, origin at the foot
## (a lantern's at its hang point, where its `pivot` swings), front -Z (turned
## round here, the stand-ins facing +Z); a crate is drawn at the sim's size and
## its `lashing` hidden once loose. deck.glb's own two rail lanterns are left
## out for the swinging ones.

const PIECES := "res://assets/arenas/junk_deck/%s.glb"
const SEA_Y := -1.4
const RAIL_HEIGHT := 0.55
const RAIL_POSTS := 40
const PLANKS := 21
const WOOD := [Color("8b6a45"), Color("7e5f3d"), Color("96744c"), Color("86653f")]
const TAR := Color("2f2620")
const SAIL := Color("b4532f")
const SAIL_DARK := Color("7a3a24")
const BATTENS := 7

var _ship: Node3D        ## leans with the tilt; origin = arena centre at deck level
var _scaled: Node3D      ## child of _ship, scaled to the arena radius (deck, hull)
var _fallback: Node3D    ## child of _scaled: the primitive hull and planks, bow +z
## deck.glb's rim sectors and the radius each starts at (it shows while the
## deck reaches past it).
var _rim_sectors: Array[Node3D] = []
var _rim_inner := PackedFloat32Array()
var _rail: Node3D        ## child of _ship, posts placed at the current radius
var _posts: Array[Node3D] = []
var _rail_bars: Array[MeshInstance3D] = []
const FOAM := 9
## Half the arc of the low rail the foam washes over (radians).
const FOAM_ARC := 0.75
var _foam: Array[MeshInstance3D] = []
var _slosh_mat: StandardMaterial3D
var _sea: MeshInstance3D
var _shown := Vector2.ZERO
var _time := 0.0
var _radius := 15.0

# Cargo crates.
## Each crate's turn on the deck (radians), so they don't stand in a grid.
const CRATE_YAW: Array[float] = [0.25, -0.4, 0.6, -0.15, 0.95, 0.4, -0.7, 0.1]
const CRATE_SIDE := Rules.JUNK_CRATE_RADIUS * 2.0
const CRATE_TALL := Rules.JUNK_CRATE_HEIGHT
## crate.glb's box is CRATE_MODEL_SIDE m square (and 1.33 m high): drawn
## scaled to the sim's solid crate, CRATE_SIDE across (and so about
## JUNK_CRATE_HEIGHT high).
const CRATE_MODEL_SIDE := 1.6
const ROPE := Color("c9b07a")
var _crates: Array[Node3D] = []
var _lashings: Array[Node3D] = []
var _crate_shown: Array[Vector2] = []
var _crates_loose := false
## Rope ends flying off when the lashings come loose: [node, velocity, spin, life].
var _rope_bits: Array = []
var _slide_level := 0.0

# Gulls.
const GULLS := 5
const GULL_SCATTER_TIME := 3.5
## A boss_hit doing at least this much damage scatters them too.
const GULL_SCATTER_DMG := 20.0
var _gulls: Array[Node3D] = []
var _gull_wings: Array = []           ## per gull: [left pivot, right pivot], or [] for the .glb
var _gull_anims: Array = []           ## per gull: its AnimationPlayer (the .glb) or null
var _gull_ang := PackedFloat32Array()
var _gull_r := PackedFloat32Array()
var _gull_h := PackedFloat32Array()
var _gull_speed := PackedFloat32Array()
var _gull_off: Array[Vector3] = []
var _gull_vel: Array[Vector3] = []
var _scatter := 0.0
## Seconds until a circling gull calls (junk_gull, every GULL_CALL s at random).
const GULL_CALL := Vector2(6.0, 15.0)
var _gull_call := 4.0

# Waves over the low rail.
## The rolling wave: this many slices along the low rail, and its profile (from
## the sea up over the crest to the lip curling in over the rail) as
## [out past the rail (m), height (fraction of its height), foam (0..1)].
const WAVE_SLICES := 28
const WAVE_PROFILE: Array[Vector3] = [Vector3(2.6, -0.9, 0.0), Vector3(1.9, 0.0, 0.0), Vector3(1.35, 0.45, 0.05),
	Vector3(0.95, 0.8, 0.3), Vector3(0.6, 1.0, 0.75), Vector3(0.25, 1.02, 1.0), Vector3(-0.05, 0.85, 1.0),
	Vector3(-0.22, 0.6, 1.0)]
const WAVE_DEEP := Color(0.13, 0.42, 0.46)
const WAVE_FOAM := Color(0.95, 0.98, 1.0)
const WAVE_PERIOD := 2.2
## junk_wave_crash.wav is played from this far in (s), its crash 0.35 s in.
const WAVE_CRASH_FROM := 0.25
var _crest: MeshInstance3D       ## the rolling wave, rebuilt each frame it shows
var _crest_mesh: ImmediateMesh
var _crest_mat: StandardMaterial3D
var _spray: CPUParticles3D
var _wave_phase := 0.0

# Lanterns: [degrees round the rail] for those on rail posts; one more hangs on the mast.
const LANTERN_DEG: Array[float] = [35.0, 145.0, -40.0, -140.0]
const LANTERN_POLE := 2.3
const LANTERN_DROP := 0.5
## The swing: a spring back to hanging straight down, its damping, and how far
## (radians per radian a second) it trails the deck's leaning.
const LANTERN_K := 6.0
const LANTERN_DAMP := 0.8
const LANTERN_TRAIL := 3.0
var _lantern_poles: Array[Node3D] = []
var _lanterns: Array[Node3D] = []     ## the hooks, each holding a lantern
var _lantern_pivots: Array[Node3D] = []  ## what swings: lantern.glb's `pivot`, or the code lantern
var _lantern_ang: Array[Vector2] = []  ## world swing angle (the tilt's convention), radians
var _lantern_spin: Array[Vector2] = []
var _lantern_r := 0.0
var _lean_prev := Vector2.ZERO
var _lean_vel := Vector2.ZERO

# Sailors.
const SAILORS := 4
enum Mood { COWER, FLEE, CHEER }
const SAILOR_RUN := 4.5
const SAILOR_SCURRY := 1.8
## The primitive sailor is drawn this much bigger than life, so it reads from
## the match camera.
const SAILOR_SCALE := 1.3
var _sailors: Array[Node3D] = []
var _sailor_parts: Array[Dictionary] = []
var _s_pos: Array[Vector2] = []
var _s_spot := PackedInt32Array()
var _s_mood := PackedInt32Array()
var _s_face := PackedFloat32Array()
var _cheer_left := 0.0
var _spots: Array[Vector2] = []


func build(top: StandardMaterial3D, edge: StandardMaterial3D) -> void:
	_radius = float(Rules.boss_of_arena("junk_deck").get("radius", 15.0))
	# The client's platform disc is hidden: the ship is the floor.
	for m: StandardMaterial3D in [top, edge]:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.albedo_color = Color(0, 0, 0, 0)

	_build_sea()

	_ship = Node3D.new()
	add_child(_ship)
	_scaled = Node3D.new()
	_ship.add_child(_scaled)
	_rail = Node3D.new()
	_ship.add_child(_rail)

	var deck := _piece("deck")
	if deck != null:
		_ship.add_child(deck)  # modelled at the full radius, in metres
		_find_rim(deck)
		_dress_deck(deck)
	else:
		# The primitives are built bow +x; turned so the bow points +z.
		_fallback = Node3D.new()
		_fallback.rotation.y = -PI * 0.5
		_scaled.add_child(_fallback)
		_build_hull()
		_build_planks()
		_build_rail()
	var mast := _piece("mast")
	_ship.add_child(mast if mast != null else _build_mast())

	# White water washing in over the low rail while the deck leans: flat
	# foam blobs placed along the low side's arc every frame.
	_slosh_mat = _mat(Color(0.9, 0.96, 1.0, 0.0), 0.0)
	_slosh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slosh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 12
	blob.rings = 6
	blob.material = _slosh_mat
	for i in FOAM:
		var f := MeshInstance3D.new()
		f.mesh = blob
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ship.add_child(f)
		_foam.append(f)
	_build_crates()
	_build_waves()
	_build_lanterns()
	_build_gulls()
	_build_sailors()


## The deck's planks (deck.glb's plank_a/_b/_c surfaces): warm lacquered wood,
## each tone kept from the model, with grain that sways round knots, a butt
## joint with two pegs here and there along every plank, a worn, paler path
## where feet go in the middle and darker, oilier boards toward the rail, and
## a band of black lacquer with a gold key-fret (回 motif) painted round the
## rim. In world metres (the ship only leans a few degrees), quiet enough
## that fighters, shadows and Telegraphs read first.
const PLANK_SHADER := """
shader_type spatial;
uniform vec4 base : source_color = vec4(0.55, 0.4, 0.27, 1.0);
uniform float plank_w = 1.0;
uniform float trim_in = 13.9;
uniform float trim_out = 14.8;
uniform vec4 lacquer : source_color = vec4(0.13, 0.07, 0.05, 1.0);
uniform vec4 gold : source_color = vec4(0.79, 0.62, 0.3, 1.0);
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float line(float d, float w) {
	float aa = fwidth(d) + 0.0001;
	return 1.0 - smoothstep(w - aa, w + aa, d);
}
void fragment() {
	vec2 p = wpos.xz;
	float r = length(p);
	float ix = floor(p.x / plank_w);
	float fx = p.x / plank_w - ix;
	// Grain along the plank, swaying, with a tone of its own per plank.
	float sway = fbm(vec2(ix * 3.1, p.y * 0.25)) * 1.6;
	float grain = sin((fx + sway) * 34.0 + fbm(vec2(fx * 4.0, p.y * 0.8) + ix) * 5.0);
	float fine = fbm(vec2(fx * 30.0, p.y * 0.6 + ix * 7.0));
	vec3 col = base.rgb * (0.9 + 0.12 * hash(vec2(ix, 3.0)));
	col *= 0.88 + 0.08 * grain + 0.14 * fine;
	// A knot now and then.
	vec2 kc = vec2((ix + 0.3 + 0.4 * hash(vec2(ix, 5.0))) * plank_w, floor(p.y / 4.0) * 4.0 + 4.0 * hash(vec2(ix, floor(p.y / 4.0))));
	float kd = length((p - kc) * vec2(1.0, 0.45));
	col *= 1.0 - 0.3 * line(kd, 0.12) * step(0.55, hash(kc));
	// Butt joints, staggered plank to plank, with two pegs beside each.
	float run = 3.4 + 1.2 * hash(vec2(ix, 9.0));
	float jz = (p.y + hash(vec2(ix, 2.0)) * run) / run;
	float jd = abs(fract(jz + 0.5) - 0.5) * run;
	col *= 1.0 - 0.45 * line(jd, 0.025);
	vec2 pq = vec2((fx - 0.5) * plank_w, jd - 0.12);
	float peg = line(length(vec2(abs(pq.x) - plank_w * 0.25, pq.y)), 0.045);
	col = mix(col, base.rgb * 0.45, peg * 0.8);
	// Worn pale where feet go, darker and oilier toward the rail.
	col *= mix(1.08, 0.84, smoothstep(3.0, 13.5, r)) * (0.97 + 0.06 * fbm(p * 0.4));
	float rough = 0.5 - 0.15 * smoothstep(5.0, 13.0, r) + 0.1 * fine;
	// The painted rim: black lacquer, gold borders and a running key-fret.
	float band = smoothstep(trim_in - 0.02, trim_in + 0.02, r) * (1.0 - smoothstep(trim_out - 0.02, trim_out + 0.02, r));
	if (band > 0.0) {
		float v = (r - trim_in) / (trim_out - trim_in);
		float u = atan(p.y, p.x) * r / (trim_out - trim_in);
		vec2 q = vec2(fract(u * 0.9), (v - 0.18) / 0.64);
		float dq = max(abs(q.x - 0.5), abs(q.y - 0.5));
		float fret = (line(abs(dq - 0.42), 0.05) + line(abs(dq - 0.2), 0.05)) * step(abs(q.y - 0.5), 0.5);
		fret = max(fret, line(abs(v - 0.08), 0.035) + line(abs(v - 0.92), 0.035));
		vec3 trim = mix(lacquer.rgb * (0.9 + 0.2 * fine), gold.rgb, clamp(fret, 0.0, 1.0) * 0.85);
		col = mix(col, trim, band * 0.9);
		rough = mix(rough, 0.3, band);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
}
""" % Backdrop.NOISE_LIB


func _dress_deck(deck: Node3D) -> void:
	var sh := Shader.new()
	sh.code = PLANK_SHADER
	var mats := {}
	for m: MeshInstance3D in deck.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not (m.name == "deck_core" or String(m.name).begins_with("rim_")):
			continue
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null or not src.resource_name.begins_with("plank_") or src.resource_name == "plank_edge":
				continue
			if not mats.has(src.resource_name):
				var mat := ShaderMaterial.new()
				mat.shader = sh
				mat.set_shader_parameter("base", src.albedo_color)
				mats[src.resource_name] = mat
			m.set_surface_override_material(i, mats[src.resource_name])


## deck.glb's rim sectors, rim_<ring>_<sector>: ring 1 from
## OCTOPUS_FLOOR's last step to the next, ring 2 from there to the rail.
func _find_rim(deck: Node3D) -> void:
	var floors := Rules.OCTOPUS_FLOOR
	for n: Node in deck.find_children("rim_*", "Node3D", true, false):
		var parts := String(n.name).split("_")
		if parts.size() < 3 or not parts[1].is_valid_int():
			continue
		var ring := int(parts[1])
		var from := floors.size() - ring  # ring 1 starts at the smallest floor
		if from < 0 or from >= floors.size():
			continue
		_rim_sectors.append(n as Node3D)
		_rim_inner.append(floors[from])
		_drop_baked_lanterns(n as MeshInstance3D)


## deck.glb bakes two rail lanterns into its rim (surfaces "lantern" and
## "lantern_gold" of rim_2_07 and rim_2_10); the swinging lanterns hang
## there instead, so those surfaces are left out of its mesh.
func _drop_baked_lanterns(m: MeshInstance3D) -> void:
	var mesh := m.mesh as ArrayMesh if m != null else null
	if mesh == null:
		return
	var drop: Array[int] = []
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		if mat != null and mat.resource_name.begins_with("lantern"):
			drop.append(i)
	if drop.is_empty():
		return
	var copy := mesh.duplicate() as ArrayMesh
	for k in range(drop.size() - 1, -1, -1):
		copy.surface_remove(drop[k])
	m.mesh = copy


## A modelled piece from assets/arenas/junk_deck/, or null.
func _piece(id: String) -> Node3D:
	var path := PIECES % id
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


## The tarred hull under the round deck (unit radius), reaching out past it
## into a pointed bow (+x) and a raised stern (-x), all below the rail.
func _build_hull() -> void:
	var tar := _mat(TAR, 0.1)
	var side := _mat(Color("5a3a26"), 0.0)
	var under := MeshInstance3D.new()
	var um := CylinderMesh.new()
	um.top_radius = 1.0
	um.bottom_radius = 0.82
	um.height = 0.5
	um.radial_segments = 64
	um.material = tar
	under.mesh = um
	under.position.y = -0.29
	_fallback.add_child(under)
	# The long hull: an ellipse 1.45 radii bow to stern, lower than the deck.
	var hull := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 1.0
	hm.bottom_radius = 0.7
	hm.height = 0.9
	hm.radial_segments = 64
	hm.material = side
	hull.mesh = hm
	hull.scale = Vector3(1.3, 1.0, 0.86)
	hull.position.y = -0.78
	_fallback.add_child(hull)
	# Bow: a wedge reaching forward, its stem post rising a little.
	var bow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.7, 0.45, 0.25)
	prism.material = tar
	bow.mesh = prism
	bow.rotation = Vector3(PI * 0.5, 0.0, -PI * 0.5)
	bow.position = Vector3(1.42, -0.45, 0.0)
	_fallback.add_child(bow)
	# Stern: the high transom of a junk, a broad dark block with a red band.
	var stern := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.55, 0.9)
	bm.material = side
	stern.mesh = bm
	stern.position = Vector3(-1.2, -0.38, 0.0)
	_fallback.add_child(stern)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.24, 0.07, 0.92)
	bb.material = _mat(Color("9c2f22"), 0.2)
	band.mesh = bb
	band.position = Vector3(-1.2, -0.2, 0.0)
	_fallback.add_child(band)
	# A painted eye on each side of the bow, as junks have.
	for z: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.05
		em.height = 0.1
		em.material = _mat(Color("f2e9d2"), 0.3)
		eye.mesh = em
		eye.scale = Vector3(1.0, 0.6, 0.15)
		eye.position = Vector3(1.12, -0.42, z * 0.44)
		_fallback.add_child(eye)


## Planks running bow to stern, cut to the circle (unit radius).
func _build_planks() -> void:
	var w := 2.0 / PLANKS
	for i in PLANKS:
		var z := -1.0 + w * (i + 0.5)
		var len := 2.0 * sqrt(maxf(0.0, 1.0 - z * z)) * 0.99
		var plank := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(len, 0.08, w * 0.92)
		bm.material = _mat(WOOD[i % WOOD.size()], 0.0)
		plank.mesh = bm
		plank.position = Vector3(0.0, -0.04, z)
		_fallback.add_child(plank)
	# Dark seams across the planks every so often (butt joints), and a hatch.
	var seam := _mat(Color("4a3523"), 0.0)
	for x: float in [-0.62, -0.2, 0.3, 0.7]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.012, 0.082, 2.0 * sqrt(maxf(0.0, 1.0 - x * x)) * 0.98)
		lm.material = seam
		line.mesh = lm
		line.position = Vector3(x, -0.04, 0.0)
		_fallback.add_child(line)
	var hatch := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.16, 0.085, 0.2)
	hm.material = _mat(Color("6a4c30"), 0.0)
	hatch.mesh = hm
	hatch.position = Vector3(0.45, -0.04, 0.0)
	_fallback.add_child(hatch)


## A low rail: posts round the rim and a bar between each pair, placed every
## frame at the current radius.
func _build_rail() -> void:
	var wood := _mat(Color("5b3b23"), 0.15)
	var red := _mat(Color("9c2f22"), 0.2)
	for i in RAIL_POSTS:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.12, RAIL_HEIGHT, 0.12)
		pm.material = red if i % 5 == 0 else wood
		post.mesh = pm
		_rail.add_child(post)
		_posts.append(post)
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.07, 0.1)
		bm.material = wood
		bar.mesh = bm
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rail.add_child(bar)
		_rail_bars.append(bar)
	_place_rail(_radius)


func _place_rail(r: float) -> void:
	var n := _posts.size()
	for i in n:
		var a := TAU * float(i) / float(n)
		var b := TAU * float(i + 1) / float(n)
		var p := Vector3(cos(a), 0.0, sin(a)) * (r - 0.06)
		var q := Vector3(cos(b), 0.0, sin(b)) * (r - 0.06)
		_posts[i].position = p + Vector3.UP * RAIL_HEIGHT * 0.5
		var bar := _rail_bars[i]
		var mid := (p + q) * 0.5
		bar.position = mid + Vector3.UP * (RAIL_HEIGHT - 0.04)
		bar.scale = Vector3(p.distance_to(q), 1.0, 1.0)
		bar.rotation.y = -atan2(q.z - p.z, q.x - p.x)


## The mast (its solid footprint is Rules.JUNK_MAST_RADIUS) with a coil of rope
## round its foot, and a battened junk sail set fore and aft (in the y-z
## plane), high up, edge-on to the camera.
func _build_mast() -> Node3D:
	var root := Node3D.new()
	var wood := _mat(Color("6b4a2c"), 0.1)
	var step := MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = Rules.JUNK_MAST_RADIUS * 0.9
	stm.bottom_radius = Rules.JUNK_MAST_RADIUS
	stm.height = 0.35
	stm.radial_segments = 20
	stm.material = _mat(Color("a8915f"), 0.0)  # coiled rope
	step.mesh = stm
	step.position.y = 0.17
	root.add_child(step)
	var coil := MeshInstance3D.new()
	var cm := TorusMesh.new()
	cm.inner_radius = Rules.JUNK_MAST_RADIUS * 0.75
	cm.outer_radius = Rules.JUNK_MAST_RADIUS
	cm.material = _mat(Color("8c7448"), 0.0)
	coil.mesh = cm
	coil.position.y = 0.36
	root.add_child(coil)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.16
	pm.bottom_radius = 0.3
	pm.height = Rules.JUNK_MAST_HEIGHT
	pm.radial_segments = 14
	pm.material = wood
	pole.mesh = pm
	pole.position.y = Rules.JUNK_MAST_HEIGHT * 0.5
	root.add_child(pole)
	# The sail: panels between battens, wider toward the foot, in the y-z plane.
	var sail_mat := _mat(SAIL, 0.0)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := _mat(SAIL_DARK, 0.0)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var batten_mat := _mat(Color("3a2a1c"), 0.1)
	var foot := 3.6
	var head := Rules.JUNK_MAST_HEIGHT - 0.6
	var panel_h := (head - foot) / float(BATTENS)
	for k in BATTENS:
		var y := foot + panel_h * (float(k) + 0.5)
		var width := lerpf(4.6, 2.6, float(k) / float(BATTENS - 1))
		var panel := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width, panel_h * 0.96)
		qm.material = sail_mat if k % 2 == 0 else dark
		panel.mesh = qm
		panel.rotation.y = PI * 0.5  # in the y-z plane
		panel.position = Vector3(0.0, y, -0.35)  # set just aft of the mast
		root.add_child(panel)
		var batten := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.05
		bm.bottom_radius = 0.05
		bm.height = width + 0.3
		bm.radial_segments = 6
		bm.material = batten_mat
		batten.mesh = bm
		batten.rotation.x = PI * 0.5
		batten.position = Vector3(0.0, y - panel_h * 0.5, -0.35)
		root.add_child(batten)
	# A pennant at the masthead.
	var flag := MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(1.2, 0.35)
	var fmat := _mat(Color("e0b13a"), 0.0)
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.material = fmat
	flag.mesh = fm
	flag.rotation.y = PI * 0.5
	flag.position = Vector3(0.0, Rules.JUNK_MAST_HEIGHT - 0.2, 0.6)
	flag.name = "Pennant"
	root.add_child(flag)
	return root


func update_view(hazard: Hazard, _fight_time: float, arena_radius: float, delta: float) -> void:
	_time += delta
	var a := hazard.to_array()
	var tilt := Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO
	_shown = _shown.lerp(tilt, 1.0 - exp(-10.0 * delta))
	var amount := _shown.length()
	# A gentle roll on the swell, only drawn, on top of the sim's tilt.
	var swell := Vector2(sin(_time * 0.7), sin(_time * 0.45 + 1.0)) * 0.012
	var lean := _shown + swell
	var lean_amount := lean.length()
	if lean_amount > 0.0001:
		var low := lean / lean_amount
		# Turning about (low.y, 0, -low.x) lowers the rail toward low; the
		# same slope as JunkDeck.ground_height(), so fighters stand on it.
		_ship.basis = Basis(Vector3(low.y, 0.0, -low.x), deg_to_rad(lean_amount * Rules.JUNK_TILT_MAX_DEG))
	else:
		_ship.basis = Basis.IDENTITY
	_scaled.scale = Vector3(arena_radius, 1.0, arena_radius)
	if not _posts.is_empty() and absf(arena_radius - _radius) > 0.001:
		_place_rail(arena_radius)
	for i in _rim_sectors.size():
		_rim_sectors[i].visible = arena_radius > _rim_inner[i] + 0.01
	_radius = arena_radius
	# Slosh: foam washing in over the low rail, more and further the steeper.
	var wash := clampf((amount - Rules.JUNK_GRIP) / (1.0 - Rules.JUNK_GRIP), 0.0, 1.0)
	_slosh_mat.albedo_color.a = 0.6 * wash
	var centre := _shown.angle() if amount > 0.0001 else 0.0
	for i in _foam.size():
		var f := _foam[i]
		f.visible = wash > 0.0
		if not f.visible:
			continue
		var k := float(i) / float(_foam.size() - 1) * 2.0 - 1.0  # -1..1 along the arc
		var ang := centre + k * FOAM_ARC
		var reach := (0.6 + 0.9 * wash) * (1.0 - absf(k) * 0.6) * (0.85 + 0.15 * sin(_time * 3.0 + i * 1.7))
		var d := Vector3(cos(ang), 0.0, sin(ang))
		f.position = d * (arena_radius - reach * 0.6) + Vector3.UP * 0.02
		f.basis = Basis(Vector3.UP, -ang) * Basis.from_scale(Vector3(reach, 0.04, 1.1))
	var dt := maxf(delta, 0.0)
	_update_hull_spray(dt)
	if dt > 0.0:
		_lean_vel = _lean_vel.lerp((lean - _lean_prev) / dt, 1.0 - exp(-8.0 * dt))
	_lean_prev = lean
	var deck := hazard as JunkDeck
	if deck != null:
		_update_crates(deck, dt)
	_update_waves(wash, centre, arena_radius, dt)
	_update_lanterns(lean, arena_radius, dt)
	_update_gulls(dt)
	_update_sailors(deck, arena_radius, dt)


func on_event(ev: Dictionary) -> void:
	match String(ev.get("t", "")):
		"junk_crates_loose":
			_snap_lashings()
		"junk_crate_thud":
			var s := float(ev.get("s", 2.0))
			_play("junk_crate_thud", lerpf(-15.0, -3.0, clampf(s / Rules.JUNK_CRATE_MAX_SPEED, 0.0, 1.0)),
				randf_range(0.94, 1.06))
			_shake_camera(clampf(s / Rules.JUNK_CRATE_MAX_SPEED, 0.0, 1.0) * 0.15)
		"junk_crate_shove":
			_play("junk_crate_thud", -3.0, 0.85)
			_shake_camera(0.2)
		"boss_hit":
			if float(ev.get("dmg", 0.0)) >= GULL_SCATTER_DMG or bool(ev.get("stun", false)):
				_scatter_gulls()
		"octopus_clash", "octopus_sever", "octopus_heave", "octopus_back_nine":
			_scatter_gulls()
			if String(ev["t"]) == "octopus_clash":
				_cheer(1.4)
		"octopus_practice", "octopus_swing":
			_flee_from(Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0))), Rules.OCTOPUS_SWING_REACH + 1.5)
		"octopus_stunned":
			_scatter_gulls()
			_cheer(maxf(float(ev.get("w", 2.0)), 2.0))
		"octopus_defeated", "boss_defeated":
			_scatter_gulls()
			_cheer(60.0)


# --- Cargo crates ---------------------------------------------------------------

func _build_crates() -> void:
	var n := Rules.JUNK_CRATE_SPOTS.size()
	for i in n:
		var root := Node3D.new()
		root.name = "Crate%d" % i
		var model := _piece("crate")
		if model != null:
			model.scale = Vector3.ONE * (CRATE_SIDE / CRATE_MODEL_SIDE)
		root.add_child(model if model != null else _crate_box(i))
		var lash := model.find_child("*ashing*", true, false) as Node3D if model != null else null
		if lash == null:
			lash = _crate_lashing()
			root.add_child(lash)
		_ship.add_child(root)
		_crates.append(root)
		_lashings.append(lash)
		var p: Vector2 = Rules.JUNK_CRATE_SPOTS[i]
		_crate_shown.append(p)
		root.position = Vector3(p.x, 0.0, p.y)
		root.rotation.y = CRATE_YAW[i % CRATE_YAW.size()]


## A primitive cargo crate: slatted planks in a dark frame, a red stencilled
## mark on two sides.
func _crate_box(i: int) -> Node3D:
	var box := Node3D.new()
	var wood := _mat([Color("a07a4a"), Color("94703f"), Color("ab8550")][i % 3], 0.0)
	var frame := _mat(Color("5a3d24"), 0.05)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(CRATE_SIDE, CRATE_TALL, CRATE_SIDE)
	bm.material = wood
	body.mesh = bm
	body.position.y = CRATE_TALL * 0.5
	box.add_child(body)
	# Corner posts and top and bottom rims.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_part(box, Vector3(0.12, CRATE_TALL + 0.02, 0.12), frame,
				Vector3(sx * (CRATE_SIDE * 0.5 - 0.05), CRATE_TALL * 0.5, sz * (CRATE_SIDE * 0.5 - 0.05)))
	for y: float in [0.06, CRATE_TALL - 0.04]:
		for a in 2:
			var size := Vector3(CRATE_SIDE + 0.03, 0.1, 0.1) if a == 0 else Vector3(0.1, 0.1, CRATE_SIDE + 0.03)
			for s: float in [-1.0, 1.0]:
				var at := Vector3(0, y, s * (CRATE_SIDE * 0.5)) if a == 0 else Vector3(s * (CRATE_SIDE * 0.5), y, 0)
				_part(box, size, frame, at)
	# Slat seams on the top, and a diagonal brace and a stencil on two sides.
	for k in 3:
		_part(box, Vector3(CRATE_SIDE * 0.96, 0.012, 0.025), frame,
			Vector3(0, CRATE_TALL + 0.006, (float(k) - 1.0) * CRATE_SIDE * 0.25))
	var stencil := _mat(Color("9c2f22"), 0.0)
	for s: float in [-1.0, 1.0]:
		var brace := _part(box, Vector3(0.09, CRATE_TALL * 1.25, 0.03), frame, Vector3(0, CRATE_TALL * 0.5, s * (CRATE_SIDE * 0.5 + 0.01)))
		brace.rotation.z = 0.72
		_part(box, Vector3(0.32, 0.32, 0.02), stencil, Vector3(s * 0.28, CRATE_TALL * 0.62, s * (CRATE_SIDE * 0.5 + 0.025))) \
			.rotation.z = PI * 0.25
	return box


## The lashing: two ropes over the crate and down to iron rings on the deck.
func _crate_lashing() -> Node3D:
	var lash := Node3D.new()
	lash.name = "Lashing"
	var rope := _mat(ROPE, 0.0)
	var iron := _mat(Color("2e2a28"), 0.3)
	var h := CRATE_TALL + 0.03
	var half := CRATE_SIDE * 0.5 + 0.03
	for a in 2:
		var over := Vector3(CRATE_SIDE + 0.08, 0.04, 0.06) if a == 0 else Vector3(0.06, 0.04, CRATE_SIDE + 0.08)
		_part(lash, over, rope, Vector3(0, h, 0))
		for s: float in [-1.0, 1.0]:
			var side := Vector3(s * half, h * 0.5, 0) if a == 0 else Vector3(0, h * 0.5, s * half)
			_part(lash, Vector3(0.06, h, 0.06), rope, side)
			# Out to a ring on the deck.
			var out := Vector3(s * (half + 0.35), 0.03, 0) if a == 0 else Vector3(0, 0.03, s * (half + 0.35))
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.06
			tm.outer_radius = 0.1
			tm.material = iron
			ring.mesh = tm
			ring.position = out
			lash.add_child(ring)
			var from := side + Vector3(0, -h * 0.35, 0)
			var tie := _part(lash, Vector3(0.05, 0.05, from.distance_to(out)), rope, (from + out) * 0.5)
			tie.look_at_from_position(tie.position, out, Vector3.UP if absf((out - from).normalized().y) < 0.95 else Vector3.RIGHT)
	return lash


## The back nine: the ropes snap and fly off.
func _snap_lashings() -> void:
	if _crates_loose:
		return
	_crates_loose = true  # no sound of its own: the back nine's stinger plays now
	_shake_camera(0.25)
	var rope := _mat(ROPE, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in _crates.size():
		_lashings[i].visible = false
		for k in 4:
			var bit := _part(self, Vector3(0.05, 0.05, rng.randf_range(0.3, 0.6)), rope, Vector3.ZERO)
			bit.global_position = _crates[i].global_position + Vector3(0, CRATE_TALL, 0)
			var dir := Vector2.from_angle(rng.randf() * TAU)
			_rope_bits.append([bit, Vector3(dir.x * rng.randf_range(2.0, 4.0), rng.randf_range(3.0, 6.0), dir.y * rng.randf_range(2.0, 4.0)),
				Vector3(rng.randf_range(-8, 8), rng.randf_range(-8, 8), 0.0), 1.2])


func _update_crates(deck: JunkDeck, dt: float) -> void:
	if deck.crates_loose() and not _crates_loose:
		_snap_lashings()  # joined (or rolled back) past the moment: no event seen
	elif not deck.crates_loose() and _crates_loose:
		_crates_loose = false  # a new Round
		for lash in _lashings:
			lash.visible = true
	var fastest := 0.0
	for i in mini(_crates.size(), deck.crate_count()):
		var want := deck.crate_pos[i]
		var shown := _crate_shown[i]
		shown = want if shown.distance_to(want) > 3.0 or dt <= 0.0 else shown.lerp(want, 1.0 - exp(-25.0 * dt))
		_crate_shown[i] = shown
		var speed := deck.crate_vel[i].length()
		fastest = maxf(fastest, speed)
		var c := _crates[i]
		c.position = Vector3(shown.x, 0.0, shown.y)
		# Rocking on its corners while it slides.
		var rock := clampf(speed / 3.0, 0.0, 1.0)
		c.rotation.x = sin(_time * 13.0 + float(i) * 1.3) * 0.035 * rock
		c.rotation.z = sin(_time * 11.0 + float(i) * 2.1) * 0.035 * rock
	_slide_level = lerpf(_slide_level, clampf(fastest / Rules.JUNK_CRATE_MAX_SPEED, 0.0, 1.0), 1.0 - exp(-6.0 * dt))
	if _slide_level > 0.08 and sfx != null:
		sfx.play_loop("junk_crate_slide", 0.1, lerpf(-18.0, -6.0, _slide_level), lerpf(0.8, 1.2, _slide_level))
	for k in range(_rope_bits.size() - 1, -1, -1):
		var b: Array = _rope_bits[k]
		var node := b[0] as Node3D
		var v := b[1] as Vector3
		v.y -= 14.0 * dt
		node.position += v * dt
		node.rotation += (b[2] as Vector3) * dt
		b[1] = v
		b[3] = float(b[3]) - dt
		if float(b[3]) <= 0.0:
			node.queue_free()
			_rope_bits.remove_at(k)


# --- Waves over the low rail ------------------------------------------------------

func _build_waves() -> void:
	_crest_mat = StandardMaterial3D.new()
	_crest_mat.vertex_color_use_as_albedo = true
	_crest_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crest_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_crest_mat.roughness = 0.35
	_crest_mat.rim_enabled = true
	_crest_mat.rim = 0.6
	_crest_mesh = ImmediateMesh.new()
	_crest = MeshInstance3D.new()
	_crest.mesh = _crest_mesh
	_crest.material_override = _crest_mat
	_crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crest.visible = false
	_ship.add_child(_crest)
	_spray = CPUParticles3D.new()
	_spray.name = "Spray"
	_spray.emitting = false
	_spray.one_shot = true
	_spray.amount = 90
	_spray.lifetime = 1.1
	_spray.explosiveness = 0.85
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.4, 0.2, 3.0)
	_spray.direction = Vector3(-1.0, 1.1, 0.0)  # inward (-x in its own frame) and up
	_spray.spread = 28.0
	_spray.initial_velocity_min = 3.5
	_spray.initial_velocity_max = 7.5
	_spray.gravity = Vector3(0, -13.0, 0)
	_spray.scale_amount_min = 0.5
	_spray.scale_amount_max = 1.4
	var drop := SphereMesh.new()
	drop.radius = 0.2
	drop.height = 0.4
	drop.radial_segments = 6
	drop.rings = 3
	var dm := _mat(Color(0.92, 0.97, 1.0, 0.75), 0.4)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dm
	_spray.mesh = drop
	_ship.add_child(_spray)


## While the deck leans, a wave builds outside the low rail, rises over it and
## crashes onto the deck in spray, again and again, faster the steeper.
func _update_waves(wash: float, centre: float, r: float, dt: float) -> void:
	if wash <= 0.0:
		_wave_phase = 0.0
		_crest.visible = false
		return
	var before := fmod(_wave_phase, 1.0)
	_wave_phase += dt / WAVE_PERIOD * (0.7 + 0.6 * wash)
	var frac := fmod(_wave_phase, 1.0)
	if before < 0.55 and frac >= 0.55:
		_crash(wash, centre, r)
	# A wave rolling in: it swells beyond the rail, rises over it, its foaming
	# lip curling in over the low rail, and collapses.
	var rise := sin(clampf(frac / 0.75, 0.0, 1.0) * PI)
	_crest.visible = frac < 0.75
	if _crest.visible:
		_roll_wave(rise, frac, wash, centre, r)


## The wave's mesh this frame: WAVE_PROFILE swept along the low rail's arc,
## tapering to nothing at its ends, deep jade below and white foam on its lip.
func _roll_wave(rise: float, frac: float, wash: float, centre: float, r: float) -> void:
	var alpha := 0.92 * clampf(rise * 2.5, 0.0, 1.0) * clampf(wash * 2.0, 0.0, 1.0)
	var height := rise * (0.9 + 1.5 * wash)
	var curl := 0.4 + 0.6 * rise  # the lip curls further in as it rises
	_crest_mesh.clear_surfaces()
	_crest_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in WAVE_SLICES + 1:
		var k := float(i) / float(WAVE_SLICES) * 2.0 - 1.0
		var ang := centre + k * FOAM_ARC
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var taper := 1.0 - k * k
		var h := height * taper * (1.0 + 0.12 * sin(_time * 2.3 + k * 5.0))
		var row: Array = []
		for q: Vector3 in WAVE_PROFILE:
			var out := r + 1.0 - frac * 1.2 + (q.x * curl if q.x < 0.0 else q.x)
			var col := WAVE_DEEP.lerp(WAVE_FOAM, q.z)
			col.a = alpha * (0.75 + 0.25 * q.z) * clampf(taper * 3.0, 0.0, 1.0)
			row.append([d * out + Vector3.UP * (-0.6 + q.y * h), col])
		rows.append(row)
	for i in WAVE_SLICES:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for n in WAVE_PROFILE.size() - 1:
			var e1: Vector3 = b[n][0] - a[n][0]
			var e2: Vector3 = a[n + 1][0] - a[n][0]
			var nrm := e1.cross(e2).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			for v: Array in [a[n], b[n], b[n + 1], a[n], b[n + 1], a[n + 1]]:
				_crest_mesh.surface_set_normal(nrm)
				_crest_mesh.surface_set_color(v[1])
				_crest_mesh.surface_add_vertex(v[0])
	_crest_mesh.surface_end()


func _crash(wash: float, centre: float, r: float) -> void:
	var d := Vector3(cos(centre), 0.0, sin(centre))
	_spray.position = d * (r + 0.2) + Vector3.UP * 0.6
	# Its own +x points out to sea (so -x, its spray, inward), its z along the rail.
	_spray.basis = Basis(Vector3.UP, -centre)
	_spray.amount = int(lerpf(40.0, 90.0, wash))
	_spray.restart()
	_spray.emitting = true
	# From just before its crash (0.35 s in), so the crash lands with the spray.
	if sfx != null:
		sfx.play("junk_wave_crash", lerpf(-13.0, -3.0, wash), randf_range(0.94, 1.06), WAVE_CRASH_FROM)


# --- Lanterns ------------------------------------------------------------------------

func _build_lanterns() -> void:
	var wood := _mat(Color("5b3b23"), 0.15)
	for deg: float in LANTERN_DEG:
		var pole := Node3D.new()
		_part(pole, Vector3(0.1, LANTERN_POLE, 0.1), wood, Vector3(0, LANTERN_POLE * 0.5, 0))
		_part(pole, Vector3(0.7, 0.07, 0.07), wood, Vector3(-0.3, LANTERN_POLE - 0.05, 0))  # the arm, inward (-x)
		_ship.add_child(pole)
		_lantern_poles.append(pole)
		var hook := Node3D.new()
		hook.position = Vector3(-0.58, LANTERN_POLE - 0.08, 0)
		pole.add_child(hook)
		hook.add_child(_lantern_body())
		_lanterns.append(hook)
		pole.set_meta("deg", deg)
	# One on the mast, on the bow side under the sail.
	var mast_hook := Node3D.new()
	mast_hook.position = Vector3(0, 3.1, 0.42)
	_ship.add_child(mast_hook)
	_part(_ship, Vector3(0.05, 0.05, 0.3), wood, Vector3(0, 3.12, 0.3))
	mast_hook.add_child(_lantern_body())
	_lanterns.append(mast_hook)
	for i in _lanterns.size():
		_lantern_ang.append(Vector2.ZERO)
		_lantern_spin.append(Vector2.ZERO)
		var body := _lanterns[i].get_child(0) as Node3D
		var pivot := body.find_child("pivot", true, false) as Node3D
		_lantern_pivots.append(pivot if pivot != null else body)
	_place_lanterns(_radius)


## A red paper lantern hanging from its hook (the origin), glowing warm.
func _lantern_body() -> Node3D:
	var model := _piece("lantern")
	if model != null:
		return model
	var body := Node3D.new()
	var cord := _mat(Color("2a1d14"), 0.0)
	_part(body, Vector3(0.02, LANTERN_DROP * 0.5, 0.02), cord, Vector3(0, -LANTERN_DROP * 0.25, 0))
	var paper := _mat(Color("d8402a"), 0.0)
	paper.emission_enabled = true
	paper.emission = Color("ff8a3a")
	paper.emission_energy_multiplier = 1.4
	var globe := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.22
	gm.height = 0.5
	gm.material = paper
	globe.mesh = gm
	globe.position.y = -LANTERN_DROP - 0.2
	body.add_child(globe)
	var gold := _mat(Color("d9a441"), 0.5)
	gold.metallic = 0.6
	for y: float in [-LANTERN_DROP + 0.04, -LANTERN_DROP - 0.44]:
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.11
		cm.bottom_radius = 0.11
		cm.height = 0.06
		cm.material = gold
		cap.mesh = cm
		cap.position.y = y
		body.add_child(cap)
	_part(body, Vector3(0.03, 0.22, 0.03), _mat(Color("e0b13a"), 0.0), Vector3(0, -LANTERN_DROP - 0.58, 0))  # tassel
	return body


func _place_lanterns(r: float) -> void:
	_lantern_r = r
	for pole in _lantern_poles:
		var a := deg_to_rad(float(pole.get_meta("deg")))
		var d := Vector3(cos(a), 0.0, sin(a))
		pole.position = d * (r - 0.12)
		pole.rotation.y = -a  # its -x arm points inward


## Each lantern swings like a pendulum: it trails the deck's leaning (in world
## space) and springs back to hanging straight down; drawn in the ship's frame.
func _update_lanterns(lean: Vector2, r: float, dt: float) -> void:
	if absf(r - _lantern_r) > 0.001:
		_place_lanterns(r)
	var lean_rad := lean * deg_to_rad(Rules.JUNK_TILT_MAX_DEG)
	var trail := -_lean_vel * deg_to_rad(Rules.JUNK_TILT_MAX_DEG) * LANTERN_TRAIL
	for i in _lanterns.size():
		var phi := _lantern_ang[i]
		var w := _lantern_spin[i]
		if dt > 0.0:
			# A gentle sway of its own on the swell, different for each.
			var breeze := Vector2(sin(_time * 1.3 + i * 2.0), cos(_time * 0.9 + i)) * 0.03
			w += (-LANTERN_K * (phi - trail - breeze) - LANTERN_DAMP * w) * dt
			phi += w * dt
			_lantern_ang[i] = phi
			_lantern_spin[i] = w
		# In the ship's frame, which already leans by lean_rad.
		var rel := phi - lean_rad
		var hook := _lanterns[i]
		var body := _lantern_pivots[i]
		var pole := hook.get_parent() as Node3D
		var yaw := pole.rotation.y if pole != _ship else 0.0
		# The pole turns the hook; undo its turn so rel is in ship axes.
		var local := rel.rotated(yaw)
		body.basis = Basis(Vector3(local.y, 0.0, -local.x).normalized(), local.length()) if local.length() > 0.00001 \
			else Basis.IDENTITY


# --- Gulls ---------------------------------------------------------------------------

func _build_gulls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var white := _mat(Color("f2f0ea"), 0.0)
	var grey := _mat(Color("9aa3a8"), 0.0)
	var dark := _mat(Color("2a2c30"), 0.0)
	var beak := _mat(Color("e8b030"), 0.0)
	for i in GULLS:
		var g := Node3D.new()
		var model := _piece("gull")
		var wings: Array = []
		var anim: AnimationPlayer = null
		if model != null:
			model.rotation.y = PI  # its front is -Z; the gull's root flies +Z
			g.add_child(model)
			anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			_play_clip(anim, "Fly")
		else:
			var body := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.5
			bm.height = 1.0
			bm.material = white
			body.mesh = bm
			body.scale = Vector3(0.34, 0.3, 0.9)
			g.add_child(body)
			var head := MeshInstance3D.new()
			var hm := SphereMesh.new()
			hm.radius = 0.12
			hm.height = 0.24
			hm.material = white
			head.mesh = hm
			head.position = Vector3(0, 0.08, 0.42)
			g.add_child(head)
			_part(g, Vector3(0.05, 0.05, 0.14), beak, Vector3(0, 0.06, 0.58))
			_part(g, Vector3(0.22, 0.03, 0.2), grey, Vector3(0, 0.02, -0.5))  # tail
			for s: float in [-1.0, 1.0]:
				var pivot := Node3D.new()
				pivot.position = Vector3(s * 0.12, 0.06, 0.02)
				g.add_child(pivot)
				_part(pivot, Vector3(0.55, 0.03, 0.3), grey, Vector3(s * 0.3, 0, 0))
				_part(pivot, Vector3(0.25, 0.025, 0.2), dark, Vector3(s * 0.68, 0, -0.03))  # black wingtips
				wings.append(pivot)
		add_child(g)
		_gulls.append(g)
		_gull_wings.append(wings)
		_gull_anims.append(anim)
		_gull_ang.append(rng.randf() * TAU)
		_gull_r.append(rng.randf_range(9.0, 15.0))
		_gull_h.append(rng.randf_range(6.5, 9.5))
		_gull_speed.append(rng.randf_range(0.22, 0.38) * (1.0 if i % 2 == 0 else -1.0))
		_gull_off.append(Vector3.ZERO)
		_gull_vel.append(Vector3.ZERO)


func _scatter_gulls() -> void:
	if _scatter > GULL_SCATTER_TIME - 1.5:
		return  # still scattering from the last one
	_scatter = GULL_SCATTER_TIME
	_play("junk_gull_scatter", -6.0, randf_range(0.95, 1.05))
	for i in _gulls.size():
		var p := _gulls[i].position
		var out := Vector3(p.x, 0.0, p.z).normalized()
		if out == Vector3.ZERO:
			out = Vector3.RIGHT
		_gull_vel[i] = out * randf_range(9.0, 13.0) + Vector3.UP * randf_range(5.0, 8.0) \
			+ Vector3(-out.z, 0, out.x) * randf_range(-3.0, 3.0)
		_play_clip(_gull_anims[i] as AnimationPlayer, "Scatter")


func _update_gulls(dt: float) -> void:
	if dt <= 0.0:
		return
	var was := _scatter
	_scatter = maxf(0.0, _scatter - dt)
	_gull_call -= dt
	if _gull_call <= 0.0:
		_gull_call = randf_range(GULL_CALL.x, GULL_CALL.y)
		if _scatter <= 0.0:
			_play("junk_gull", -10.0, randf_range(0.9, 1.1))
	for i in _gulls.size():
		_gull_ang[i] += _gull_speed[i] * dt
		var a := _gull_ang[i]
		var r := _gull_r[i] + sin(_time * 0.3 + i) * 1.5
		var circle := Vector3(cos(a) * r, _gull_h[i] + sin(_time * 0.5 + i * 1.7) * 0.6, sin(a) * r - 1.0)
		if _scatter > 0.0:
			_gull_off[i] += _gull_vel[i] * dt
			_gull_vel[i] *= exp(-0.9 * dt)
		else:
			_gull_off[i] = _gull_off[i].lerp(Vector3.ZERO, 1.0 - exp(-0.7 * dt))
			if was > 0.0:
				_play_clip(_gull_anims[i] as AnimationPlayer, "Fly")
		var g := _gulls[i]
		var at := circle + _gull_off[i]
		var heading := at - g.position
		g.position = at
		if heading.length_squared() > 0.000001:
			var flat := Vector2(heading.x, heading.z)
			g.rotation.y = atan2(flat.x, flat.y)
			g.rotation.z = clampf(-_gull_speed[i] * 1.2, -0.4, 0.4)  # banking into the circle
		var wings: Array = _gull_wings[i]
		if wings.is_empty():
			continue
		# Glide with the odd lazy flap; frantic while scattering.
		var flap := sin(_time * 16.0 + i) * 0.7 if _scatter > 0.0 \
			else (sin(_time * 7.0 + i) * 0.45 if sin(_time * 0.8 + i * 2.3) > 0.3 else 0.12)
		(wings[0] as Node3D).rotation.z = flap
		(wings[1] as Node3D).rotation.z = -flap


# --- Sailors -------------------------------------------------------------------------

func _build_sailors() -> void:
	var tunics := [Color("3c5a8a"), Color("4f6f4a"), Color("7a4a3a"), Color("5a5a6e")]
	for i in SAILORS:
		var root := Node3D.new()
		root.name = "Sailor%d" % i
		var parts := {}
		var model := _piece("sailor")
		if model != null:
			model.rotation.y = PI  # its front is -Z; the sailor's root faces +Z
			root.add_child(model)
			parts["anim"] = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		else:
			parts = _sailor_body(tunics[i % tunics.size()])
			root.add_child(parts["body"] as Node3D)
			root.scale = Vector3.ONE * SAILOR_SCALE
		_ship.add_child(root)
		_sailors.append(root)
		_sailor_parts.append(parts)
		_s_pos.append(Vector2.ZERO)
		_s_spot.append(-1)
		_s_mood.append(Mood.COWER)
		_s_face.append(0.0)
	var first: Array[int] = [0, 3, 4, 1]  # behind the mast, two crates, beside the mast
	_spots = _hide_spots(null, _radius)
	for i in SAILORS:
		_s_spot[i] = first[i % first.size()] % _spots.size()
		_s_pos[i] = _spots[_s_spot[i]] + _spot_offset(i)
		_sailors[i].position = Vector3(_s_pos[i].x, 0, _s_pos[i].y)


## A primitive sailor (about 1.15 m): straw hat, tunic, arms and legs on
## pivots the moods pose by hand.
func _sailor_body(tunic: Color) -> Dictionary:
	var skin := _mat(Color("e0b48a"), 0.0)
	var cloth := _mat(tunic, 0.0)
	var trousers := _mat(Color("2e2b28"), 0.0)
	var straw := _mat(Color("d8c27a"), 0.0)
	var body := Node3D.new()
	var torso := Node3D.new()  # pivots at the hips
	torso.position.y = 0.5
	body.add_child(torso)
	var chest := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.17
	cm.height = 0.52
	cm.material = cloth
	chest.mesh = cm
	chest.position.y = 0.24
	torso.add_child(chest)
	_part(torso, Vector3(0.36, 0.06, 0.3), _mat(Color("8a2a22"), 0.0), Vector3(0, 0.06, 0))  # sash
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.13
	hm.height = 0.26
	hm.material = skin
	head.mesh = hm
	head.position.y = 0.6
	torso.add_child(head)
	var hat := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.01
	tm.bottom_radius = 0.3
	tm.height = 0.15
	tm.material = straw
	hat.mesh = tm
	hat.position.y = 0.74
	torso.add_child(hat)
	var arms: Array[Node3D] = []
	for s: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(s * 0.21, 0.42, 0)
		torso.add_child(shoulder)
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.05
		am.height = 0.42
		am.material = cloth
		arm.mesh = am
		arm.position.y = -0.18
		shoulder.add_child(arm)
		var hand := MeshInstance3D.new()
		var hsm := SphereMesh.new()
		hsm.radius = 0.055
		hsm.height = 0.11
		hsm.material = skin
		hand.mesh = hsm
		hand.position.y = -0.4
		shoulder.add_child(hand)
		arms.append(shoulder)
	var legs: Array[Node3D] = []
	for s: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.09, 0.5, 0)
		body.add_child(hip)
		var leg := MeshInstance3D.new()
		var lm := CapsuleMesh.new()
		lm.radius = 0.065
		lm.height = 0.5
		lm.material = trousers
		leg.mesh = lm
		leg.position.y = -0.25
		hip.add_child(leg)
		legs.append(hip)
	return {"body": body, "torso": torso, "arms": arms, "legs": legs, "hat": hat}


## Where a sailor can hide from the octopus (over the stern rail, -z): the far
## side of the mast, and of each crate.
func _hide_spots(deck: JunkDeck, r: float) -> Array[Vector2]:
	var head := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG)) * (r + Rules.OCTOPUS_HEAD_OUT)
	var out: Array[Vector2] = []
	var behind := (-head).normalized()
	for deg: float in [0.0, 40.0, -40.0]:
		out.append(behind.rotated(deg_to_rad(deg)) * (Rules.JUNK_MAST_RADIUS + 0.4))
	var crates: Array[Vector2] = []
	if deck != null:
		crates = deck.crate_pos
	else:
		crates.assign(Rules.JUNK_CRATE_SPOTS)
	for i in crates.size():
		var c := _crate_shown[i] if i < _crate_shown.size() else crates[i]
		out.append(c + (c - head).normalized() * (Rules.JUNK_CRATE_RADIUS + 0.4))
	return out


## Sailors sharing a hiding place huddle side by side.
func _spot_offset(i: int) -> Vector2:
	return Vector2((float(i % 2) - 0.5) * 0.35, 0.0)


## A tentacle swings from `from`: every sailor within `reach` of it runs to the
## hiding place furthest from it that nobody else has taken.
func _flee_from(from: Vector2, reach: float) -> void:
	if _spots.is_empty():
		return
	for i in _sailors.size():
		if _s_pos[i].distance_to(from) > reach or _s_mood[i] == Mood.CHEER:
			continue
		_s_spot[i] = _best_spot(i, from)


func _best_spot(i: int, threat: Vector2) -> int:
	var best := _s_spot[i]
	var score := -INF
	for k in _spots.size():
		var taken := false
		for j in _sailors.size():
			taken = taken or (j != i and _s_spot[j] == k)
		if taken:
			continue
		var s := _spots[k].distance_to(threat) - 0.3 * _spots[k].distance_to(_s_pos[i])
		if s > score:
			score = s
			best = k
	return best


func _cheer(seconds: float) -> void:
	if _cheer_left <= 0.0:
		_play("junk_sailor_cheer", -6.0)
	_cheer_left = maxf(_cheer_left, seconds)


func _update_sailors(deck: JunkDeck, r: float, dt: float) -> void:
	if dt <= 0.0:
		return
	_spots = _hide_spots(deck, r)
	_cheer_left = maxf(0.0, _cheer_left - dt)
	var head := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG)) * (r + Rules.OCTOPUS_HEAD_OUT)
	for i in _sailors.size():
		var p := _s_pos[i]
		# A loose crate sliding at a sailor sends it running too.
		if deck != null:
			for c in deck.crate_count():
				var v := deck.crate_vel[c]
				var off := p - deck.crate_pos[c]
				if v.length() > 1.0 and off.length() < 3.5 and off.dot(v) > 0.0 \
						and absf(v.normalized().cross(off)) < Rules.JUNK_CRATE_RADIUS + 0.6:
					_s_spot[i] = _best_spot(i, deck.crate_pos[c])
		var want := _spots[clampi(_s_spot[i], 0, _spots.size() - 1)] + _spot_offset(i)
		var to := want - p
		var moving := to.length() > 0.3 and _cheer_left <= 0.0
		var face := _s_face[i]
		if moving:
			var speed := SAILOR_RUN if to.length() > 1.5 else SAILOR_SCURRY
			p += to.normalized() * minf(to.length(), speed * dt)
			face = atan2(to.x, to.y)
		else:
			var look := head - p if _cheer_left <= 0.0 else -p  # peeking at it, or cheering to the deck
			face = lerp_angle(face, atan2(look.x, look.y), 1.0 - exp(-6.0 * dt))
		# Round the mast and the crates, and aboard.
		var mast_clear := Rules.JUNK_MAST_RADIUS + 0.3
		if p.length() < mast_clear:
			p = p.normalized() * mast_clear if p.length() > 0.001 else Vector2(0, mast_clear)
		for c: Vector2 in _crate_shown:
			var off := p - c
			if off.length() < Rules.JUNK_CRATE_RADIUS + 0.3:
				p = c + off.normalized() * (Rules.JUNK_CRATE_RADIUS + 0.3)
		p = p.limit_length(r - 0.6)
		_s_pos[i] = p
		_s_face[i] = face
		var mood := Mood.CHEER if _cheer_left > 0.0 else (Mood.FLEE if moving else Mood.COWER)
		if mood != _s_mood[i]:
			_s_mood[i] = mood
			_play_clip(_sailor_parts[i].get("anim") as AnimationPlayer, ["Cower", "Flee", "Cheer"][mood])
		var root := _sailors[i]
		root.position = Vector3(p.x, 0.0, p.y)
		root.rotation.y = face
		_pose_sailor(i, mood)


## The primitive sailor's poses: cowering (crouched, arms over its head,
## trembling), fleeing (running, arms flailing) and cheering (hopping, arms up).
func _pose_sailor(i: int, mood: int) -> void:
	var parts := _sailor_parts[i]
	if not parts.has("torso"):
		return
	var t := _time + float(i) * 0.37
	var torso := parts["torso"] as Node3D
	var body := parts["body"] as Node3D
	var arms: Array[Node3D] = parts["arms"]
	var legs: Array[Node3D] = parts["legs"]
	match mood:
		Mood.COWER:
			body.position = Vector3(sin(t * 45.0) * 0.012, -0.2, 0.0)
			torso.rotation.x = 0.55
			for k in 2:
				arms[k].rotation = Vector3(-2.5, 0.0, (k * 2 - 1) * -0.5)
				legs[k].rotation = Vector3(-1.1, 0.0, 0.0)
		Mood.FLEE:
			var stride := sin(t * 16.0)
			body.position = Vector3(0.0, absf(stride) * 0.07, 0.0)
			torso.rotation.x = 0.3
			for k in 2:
				var s := stride * (1.0 if k == 0 else -1.0)
				legs[k].rotation = Vector3(s * 0.8, 0.0, 0.0)
				arms[k].rotation = Vector3(-2.2 + sin(t * 20.0 + k * 2.0) * 0.5, 0.0, (k * 2 - 1) * 0.4)
		Mood.CHEER:
			body.position = Vector3(0.0, absf(sin(t * 7.0)) * 0.28, 0.0)
			torso.rotation.x = -0.1
			for k in 2:
				legs[k].rotation = Vector3(0.0, 0.0, 0.0)
				arms[k].rotation = Vector3(0.0, 0.0, (k * 2 - 1) * (2.6 + sin(t * 12.0 + k) * 0.25))


# --- Helpers -------------------------------------------------------------------------

func _play_clip(anim: AnimationPlayer, clip: String) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	anim.play(clip, 0.2)


func _part(parent: Node3D, size: Vector3, m: StandardMaterial3D, at: Vector3) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	p.mesh = bm
	p.position = at
	parent.add_child(p)
	return p


func _mat(c: Color, rough_less: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0 - rough_less
	return m


# --- The sea and the painted backdrop ------------------------------------------

## The sea: rolling swells (moved in the vertex shader), deep jade water that
## mirrors the painted sky (sky.webp), and the old Chinese wave pattern drawn
## on it: a brushed foam line along every swell's crest with fainter lines
## echoing it, curling spiral crests riding the swells, gold glints, foam and
## rings round the hull, and its own warm haze far off.
const SEA_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D sky_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_sky = false;
uniform vec4 deep_col : source_color = vec4(0.08, 0.25, 0.28, 1.0);
uniform vec4 jade_col : source_color = vec4(0.18, 0.45, 0.44, 1.0);
uniform vec4 foam_col : source_color = vec4(0.97, 0.92, 0.80, 1.0);
uniform vec4 glint_col : source_color = vec4(1.0, 0.82, 0.5, 1.0);
uniform vec4 haze_col : source_color = vec4(0.85, 0.7, 0.6, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.5, 0.65, 0.68, 1.0);
uniform vec2 hull_centre = vec2(0.0, 1.2);
uniform vec2 hull_axes = vec2(15.0, 16.4);
uniform float sky_mix = 0.35;
uniform float foam_alpha = 0.55;
varying vec3 wpos;
%s
const vec2 D1 = vec2(0.8, 0.6);
const vec2 D2 = vec2(-0.5, 0.866);
const vec2 D3 = vec2(0.95, -0.31);
const vec3 K = vec3(0.30, 0.48, 0.9);
const vec3 A = vec3(0.42, 0.22, 0.09);
const vec3 W = vec3(0.85, 1.1, 1.6);

float hull_dist(vec2 p) {
	vec2 q = (p - hull_centre) / hull_axes;
	return (length(q) - 1.0) * min(hull_axes.x, hull_axes.y);
}

float swell_amp(vec2 p) {
	return mix(0.3, 1.0, smoothstep(0.0, 12.0, hull_dist(p))) * (1.0 - smoothstep(110.0, 160.0, length(p)));
}

// The swells' height at p, and its slope (x, z).
vec3 swells(vec2 p, float t, float k) {
	vec3 ph = vec3(dot(D1, p), dot(D2, p), dot(D3, p)) * K - t * W;
	vec3 a = A * vec3(1.0, 1.0, k);
	vec3 c = a * K * cos(ph);
	return vec3(dot(a, sin(ph)), D1 * c.x + D2 * c.y + D3 * c.z);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The short third swell is only shaded, not moved: the mesh is too coarse for it.
	float h = swell_amp(w.xz) * swells(w.xz, TIME, 0.0).x;
	VERTEX.y += h;
	wpos = w + vec3(0.0, h, 0.0);
}

float stroke(float d, float w) {
	float aa = fwidth(d) * 1.2 + 0.0001;
	return 1.0 - smoothstep(w - aa, w + aa, d);
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	float hd = hull_dist(p);
	// Fine chop on top of the swells, for the reflection.
	vec2 chop = vec2(fbm(p * 0.3 + vec2(t * 0.25, 0.0)), fbm(p * 0.3 + vec2(3.1, -t * 0.2))) - 0.5;
	float am = swell_amp(p);
	vec3 sw = swells(p, t, 1.0) * am;
	float swell = sw.x / (am * (A.x + A.y + A.z) + 0.0001);
	vec3 n = normalize(vec3(-sw.y, 1.0, -sw.z) + vec3(chop.x, 0.0, chop.y) * 0.5);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 col = mix(deep_col.rgb, jade_col.rgb, smoothstep(-0.6, 0.9, swell));
	// The painted sky, mirrored and broken up by the waves.
	vec3 r = reflect(-v, n);
	float el = asin(clamp(r.y, 0.0, 1.0));
	vec2 suv = vec2(fract(atan(r.x, -r.z) / 3.14159 + 0.5), 1.0 - clamp(el / 1.3, 0.0, 1.0));
	vec3 sky = has_sky ? textureLod(sky_tex, suv, 4.5).rgb * sky_tint.rgb * 1.5 : sky_tint.rgb;
	float fres = 0.35 + 0.65 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	col = mix(col, sky, clamp(fres * sky_mix, 0.0, 1.0));

	// The wave pattern, in the main swell's frame: a along its travel, b across.
	vec2 perp = vec2(-D1.y, D1.x);
	float warp = (fbm(p * 0.035 + vec2(0.0, t * 0.015)) - 0.5) * 16.0;
	float a = dot(D1, p) + warp;
	float b = dot(perp, p);
	float wl = 6.28318 / K.x;
	float ph = (a * K.x - t * W.x) / 6.28318 - 0.25;  // whole numbers on a crest
	float crest_i = floor(ph + 0.5);
	float f = ph - crest_i;                             // -0.5..0.5, 0 on the crest, < 0 ahead of it
	float brk = smoothstep(0.3, 0.6, noise(vec2(b * 0.09, crest_i * 7.31)));
	float brk2 = smoothstep(0.35, 0.65, noise(vec2(b * 0.13 + 4.0, crest_i * 3.7)));
	float lines = stroke(abs(f), 0.012 + 0.012 * brk) * mix(0.25, 1.0, brk);
	lines = max(lines, stroke(abs(f - 0.06), 0.006) * 0.55 * brk2);
	lines = max(lines, stroke(abs(f - 0.11), 0.004) * 0.3 * brk);
	// Curling crests: a spiral riding just behind the crest, here and there.
	float cell = 11.0;
	float m = floor(b / cell);
	float hs = hash(vec2(crest_i, m) * 0.37 + 0.11);
	float life = 0.5 + 0.5 * sin(t * 0.35 + hs * 40.0);
	float curl = 0.0;
	if (hs < 0.45 && life > 0.15) {
		float rc = 1.5 + 1.0 * hash(vec2(m, crest_i) + 3.3);
		vec2 q = vec2(f * wl - rc * 0.55, b - (m + 0.3 + 0.4 * hash(vec2(crest_i, m) + 9.1)) * cell);
		float rr = length(q);
		float ang = atan(q.y, q.x) / 6.28318;
		float s = rr / rc * 2.2 + ang;
		float arm = abs(fract(s) - 0.5) * 2.0;     // 1 on the arm, 0 between
		curl = stroke(1.0 - arm, 0.18) * (1.0 - smoothstep(rc * 0.8, rc, rr)) * smoothstep(0.15, 0.6, life);
	}
	lines = max(lines, curl);
	// Fainter cross-swell lines, and gold glints where the sun catches.
	float f2 = fract((dot(D2, p) + warp * 0.6) * K.y / 6.28318 - t * W.y / 6.28318);
	lines = max(lines, stroke(abs(f2 - 0.5), 0.01) * 0.22 * brk2);
	float far_fade = 1.0 - smoothstep(55.0, 120.0, dist);
	col = mix(col, foam_col.rgb, clamp(lines * foam_alpha * far_fade, 0.0, 1.0));
	vec2 gq = vec2(p.x * 3.0, p.y * 7.0) + vec2(t * 0.5, t * 1.4) + chop * 5.0;
	float glint = smoothstep(0.88, 0.97, noise(gq) * noise(gq * 0.47 + 5.2) * 1.8) * smoothstep(0.55, 0.8, fbm(p * 0.02 + 7.0));
	col += glint_col.rgb * glint * 0.35 * far_fade;

	// Foam where the hull meets the water, and rings spreading from it.
	float edge = (1.0 - smoothstep(-0.3, 0.3 + 0.7 * noise(p * 0.5 + vec2(t * 0.6, 0.0)), hd)) * 0.6;
	float ring_f = fract(hd * 0.42 - t * 0.32);
	float rings = stroke(abs(ring_f - 0.5), 0.05) * (1.0 - smoothstep(1.0, 9.0, hd)) * brk2;
	col = mix(col, foam_col.rgb, clamp(edge + rings * 0.4, 0.0, 1.0));

	// Its own warm haze, far off.
	float far = smoothstep(45.0, 240.0, dist);
	col = mix(col, haze_col.rgb, far * 0.9);
	ALBEDO = col;
}
""" % Backdrop.NOISE_LIB

## A painted backdrop card cut from a panorama (rect: u0, v0, u1, v1), turned
## to face the camera with its foot at the node's origin, so it stands up in
## the frame like a flat in a paper theatre; hazed toward the distance, its
## foot dissolving into the mist. Where it is opaque it hides the mist behind it.
const CARD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_prepass_alpha;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 haze_col : source_color = vec4(0.85, 0.75, 0.65, 1.0);
uniform float haze = 0.0;
uniform vec4 mist_col : source_color = vec4(0.95, 0.88, 0.78, 1.0);
uniform float foot = 0.22;
uniform float opacity = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec4 c = texture(tex, mix(rect.xy, rect.zw, UV));
	float f = smoothstep(1.0 - foot, 1.0, UV.y);
	vec3 col = mix(c.rgb, haze_col.rgb, haze);
	col = mix(col, mist_col.rgb, f * 0.7);
	float side = smoothstep(0.0, 0.04, UV.x) * smoothstep(1.0, 0.96, UV.x) * smoothstep(0.0, 0.03, UV.y);
	ALBEDO = col;
	ALPHA = c.a * opacity * (1.0 - f * f) * side;
}
"""

## Mist lying in long wavy ribbons on the water, as in an ink painting,
## drifting slowly; it thins out round the junk so the deck stays clear.
const MIST_RIBBON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 light_col : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform vec4 shade_col : source_color = vec4(0.7, 0.6, 0.65, 1.0);
uniform float alpha_max = 0.5;
uniform float speed = 1.0;
uniform float clear_r = 20.0;
uniform float seed = 0.0;
uniform float scale = 1.0;
varying vec3 wpos;
%s
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz * scale;
	float t = TIME * speed;
	float y = p.y + sin(p.x * 0.045 + t * 0.12 + seed) * 5.0 + sin(p.x * 0.11 - t * 0.07 + seed * 2.0) * 1.6;
	float n = fbm(vec2(p.x * 0.016 - t * 0.04 + seed, y * 0.085));
	float band = smoothstep(0.45, 0.7, n);
	float streak = 0.7 + 0.3 * noise(vec2(p.x * 0.05 - t * 0.15, y * 0.7));
	float lit = smoothstep(0.4, 0.75, fbm(vec2(p.x * 0.03 - t * 0.05, y * 0.12) + 3.1));
	float d = length(wpos.xz - vec2(0.0, 1.2));
	ALBEDO = mix(shade_col.rgb, light_col.rgb, lit);
	ALPHA = band * streak * alpha_max * smoothstep(clear_r, clear_r + 9.0, d) * (1.0 - smoothstep(130.0, 230.0, d));
}
""" % Backdrop.NOISE_LIB

const BACKDROPS := "res://assets/art/backdrops/junk_deck/%s.webp"
const SEA_SIZE := 500.0
const SEA_CELLS := 220
## The hull at the waterline as an ellipse: centre (x, z) and half-widths.
const HULL_CENTRE := Vector2(0.0, 1.14)
const HULL_AXES := Vector2(14.1, 15.25)
## The painted cards: [layer, rect (u0, v0, u1, v1), foot on the sea (x, z),
## height in metres, haze]. Sea stacks (stacks.webp) round the sides and the
## far corners, two junks sailing between them, and paler karst ranges
## (peaks.webp) behind, all where the match camera sees the sea, clear of the
## deck and of the octopus at the stern.
const CARDS := [
	["peaks", Rect2(0.02, 0.38, 0.46, 0.55), Vector2(-32.0, -19.0), 11.0, 0.5],
	["peaks", Rect2(0.52, 0.38, 0.46, 0.55), Vector2(33.0, -18.0), 11.0, 0.5],
	["stacks", Rect2(0.243, 0.49, 0.05, 0.13), Vector2(-20.0, -22.0), 4.5, 0.3],
	["stacks", Rect2(0.797, 0.49, 0.043, 0.13), Vector2(21.0, -23.0), 4.2, 0.3],
	["stacks", Rect2(0.29, 0.25, 0.255, 0.68), Vector2(-24.0, -8.0), 14.0, 0.2],
	["stacks", Rect2(0.555, 0.28, 0.235, 0.65), Vector2(24.0, -7.0), 13.0, 0.2],
	["stacks", Rect2(0.0, 0.22, 0.235, 0.71), Vector2(-20.0, 8.0), 12.0, 0.15],
	["stacks", Rect2(0.85, 0.24, 0.15, 0.69), Vector2(20.0, 9.0), 12.0, 0.15],
]
## Spray thrown up where a swell slaps the hull, every so often (seconds).
const HULL_SPRAY_EVERY := Vector2(0.9, 2.4)
var _sea_mat: ShaderMaterial
var _hull_spray: CPUParticles3D
var _hull_spray_in := 1.0


func _build_sea() -> void:
	_sea_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SEA_SHADER
	_sea_mat.shader = sh
	var sky := _backdrop_tex("sky")
	_sea_mat.set_shader_parameter("has_sky", sky != null)
	_sea_mat.set_shader_parameter("sky_tex", sky)
	_sea_mat.set_shader_parameter("hull_centre", HULL_CENTRE)
	_sea_mat.set_shader_parameter("hull_axes", HULL_AXES)
	_sea_mat.set_shader_parameter("deep_col", Color("123c47"))
	_sea_mat.set_shader_parameter("jade_col", Color("2b6e6c"))
	_sea_mat.set_shader_parameter("foam_col", Color("f6ead0"))
	_sea_mat.set_shader_parameter("glint_col", Color("ffcf7a"))
	_sea_mat.set_shader_parameter("haze_col", Color("d9b496"))
	_sea_mat.set_shader_parameter("sky_tint", Color("a9c4c2"))
	var plane := PlaneMesh.new()
	plane.size = Vector2(SEA_SIZE, SEA_SIZE)
	plane.subdivide_width = SEA_CELLS
	plane.subdivide_depth = SEA_CELLS
	plane.material = _sea_mat
	_sea = MeshInstance3D.new()
	_sea.name = "Sea"
	_sea.mesh = plane
	_sea.position.y = SEA_Y
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.extra_cull_margin = 2.0
	add_child(_sea)
	# Spray where a swell slaps the hull.
	_hull_spray = CPUParticles3D.new()
	_hull_spray.name = "HullSpray"
	_hull_spray.emitting = false
	_hull_spray.one_shot = true
	_hull_spray.amount = 36
	_hull_spray.lifetime = 1.0
	_hull_spray.explosiveness = 0.8
	_hull_spray.local_coords = false
	_hull_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_hull_spray.emission_box_extents = Vector3(0.3, 0.1, 1.6)
	_hull_spray.direction = Vector3(1.0, 1.6, 0.0)  # out from the hull (+x in its frame) and up
	_hull_spray.spread = 25.0
	_hull_spray.initial_velocity_min = 2.5
	_hull_spray.initial_velocity_max = 5.0
	_hull_spray.gravity = Vector3(0, -11.0, 0)
	_hull_spray.scale_amount_min = 0.4
	_hull_spray.scale_amount_max = 1.1
	var drop := SphereMesh.new()
	drop.radius = 0.18
	drop.height = 0.36
	drop.radial_segments = 6
	drop.rings = 3
	var dm := _mat(Color(0.97, 0.95, 0.88, 0.8), 0.0)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dm
	_hull_spray.mesh = drop
	add_child(_hull_spray)


## Every so often a swell slaps the hull somewhere along its sides and throws
## up a little spray.
func _update_hull_spray(dt: float) -> void:
	_hull_spray_in -= dt
	if _hull_spray_in > 0.0:
		return
	_hull_spray_in = randf_range(HULL_SPRAY_EVERY.x, HULL_SPRAY_EVERY.y)
	# Along the sides and the bow, where the camera sees the waterline.
	var ang := randf_range(-0.35, 0.35) + (0.0 if randf() < 0.5 else PI) if randf() < 0.75 \
		else PI * 0.5 + randf_range(-0.3, 0.3)
	var d := Vector2(cos(ang), sin(ang))
	var at := HULL_CENTRE + Vector2(d.x * HULL_AXES.x, d.y * HULL_AXES.y)
	_hull_spray.position = Vector3(at.x, SEA_Y + 0.2, at.y)
	_hull_spray.basis = Basis(Vector3.UP, -ang)
	_hull_spray.restart()
	_hull_spray.emitting = true


func _backdrop_tex(id: String) -> Texture2D:
	var path := BACKDROPS % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Backdrop: golden hour over a jade sea among karst sea stacks; the junk has
## its own water, so the valley below is hidden. The haze is warm and light,
## the sea drawing its own.
func backdrop_palette() -> Dictionary:
	return {
		"sky_top": Color("3d7c86"),
		"sky_horizon": Color("f3c08e"),
		"haze": Color("cfae96"),
		"deep": Color("123c47"),
		"mist": Color("f6e3c6"),
		"mist_shade": Color("d0a99a"),
		"karst": Color("4d6a66"),
		"karst_top": Color("3d5a44"),
		"leaf": Color("e9b25a"),
		"depths": false,
		"fog_begin": 55.0,
		"fog_end": 260.0,
		"fog_density": 0.35,
	}


## Backdrop: the painted sea stacks, junks and far karst peaks
## (assets/art/backdrops/junk_deck/, made by tools/art/make_images.py and
## compose_backdrops.gd) as cards round the arena, and two layers of mist
## ribbons drifting over the water at their own speeds.
func build_backdrop(bd: Backdrop) -> void:
	var shader := Shader.new()
	shader.code = CARD_SHADER
	var haze := bd.colour("haze")
	for c: Array in CARDS:
		var tex := _backdrop_tex(String(c[0]))
		if tex == null:
			continue
		var r := c[1] as Rect2
		var h := float(c[3])
		var px := Vector2(r.size.x * tex.get_width(), r.size.y * tex.get_height())
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("rect", Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
		m.set_shader_parameter("haze_col", haze)
		m.set_shader_parameter("haze", float(c[4]))
		m.set_shader_parameter("mist_col", bd.colour("mist"))
		var quad := QuadMesh.new()
		quad.size = Vector2(h * px.x / px.y, h)
		quad.center_offset = Vector3(0.0, h * 0.5, 0.0)
		quad.material = m
		var card := MeshInstance3D.new()
		card.mesh = quad
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.extra_cull_margin = h
		var foot := c[2] as Vector2
		card.position = Vector3(foot.x, SEA_Y - 0.4, foot.y)
		bd.layer.add_child(card)
		if h < 5.0:
			bd.bob(card, 0.15, bd.rand(0.6, 0.9))  # the junks ride the swell
	var ribbons := Shader.new()
	ribbons.code = MIST_RIBBON_SHADER
	# [height over the sea, alpha, drift speed, clear radius, seed, scale]
	for l: Array in [[0.7, 0.38, 1.0, 19.0, 0.0, 1.0], [2.4, 0.24, 1.7, 23.0, 5.3, 0.7]]:
		var m := ShaderMaterial.new()
		m.shader = ribbons
		m.set_shader_parameter("light_col", bd.colour("mist"))
		m.set_shader_parameter("shade_col", bd.colour("mist_shade"))
		m.set_shader_parameter("alpha_max", float(l[1]))
		m.set_shader_parameter("speed", float(l[2]))
		m.set_shader_parameter("clear_r", float(l[3]))
		m.set_shader_parameter("seed", float(l[4]))
		m.set_shader_parameter("scale", float(l[5]))
		var plane := PlaneMesh.new()
		plane.size = Vector2(460.0, 460.0)
		bd.part(bd.layer, plane, m, Vector3(0.0, SEA_Y + float(l[0]), 0.0)).cast_shadow = \
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
