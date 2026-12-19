class_name GolfFuProps
extends RefCounted
## Golf-Fu course furniture (client only, look only): models for the furniture
## in docs/golf-fu-course.md, built from ModelKit parts the way golf_fu.gd
## builds its bumpers, Risers and Sliders. Nothing here is wired into a course
## or the simulation.
##
## Every builder returns a fresh Node3D. Units are metres, Y is up, the origin is
## on the fairway (y = 0 is the fairway's top), and front is -Z. Gameplay sizes
## (sweep, gate, radius, width, length) are arguments: pass the layout's and
## the rules' values. Nothing needs a hole cut in the course mesh unless asked
## for (koi_pond(sunk), stream_channel(recessed)). A part that moves is its own
## named node, which the view turns or scales from its rest pose; a material the
## view should light is handed back as a meta on the root:
##   mook_jong(sweep)       "arms" turns about Y (rest: arm_0 along -Z). Each
##                          arm "arm_<k>" lifts by rotation.x (MOOK_ARM_UP is
##                          "arms up"). meta "glow_mat": the arms' red wraps.
##   water_wheel(gate, radius)  "wheel" turns about X at the axle; rest has
##                          paddle 0 straight down in the gate. Paddles: WHEEL_PADDLES.
##   taiko_drum(radius)     "skin": scale its Y to squash (origin on the rim
##                          plane). Throws toward -Z (gold chevrons). meta
##                          "crest_mat": the tomoe, to light on a BOOM.
##   dragon_head()          "jaw": the lower jaw, tipping about X at the back
##                          hinge: 0 open (flush), DRAGON_JAW_SHUT shut. "eye_l",
##                          "eye_r" glow (meta "eye_mats"). Markers "mouth", "throat".
##   dragon_tail()          "vent": a marker at the ball's centre in the vent,
##                          its -Z out; a red tongue on the ground shows the exit line.
##   plank(length)          one Plank, length along Z, centred, top at y = PLANK_LIFT
##   koi_pond(rx, rz)       water's edge at rx by rz (the Splash line), "water",
##                          "koi" (the shoal, to circle slowly)
##   stream_channel(path, width)  one swept mesh along a centre line: "water"
##                          (meta "water_mat": scroll its uv1_offset.y for flow),
##                          "bed", "lips".
## Call ModelKit.merge(root, key, height) on a finished prop to bake its still
## parts, with merge_key() as the key and the root's "height" meta.

const WOOD := Color("8b5a2b")
const WOOD_DARK := Color("5a3a22")
const WOOD_LIGHT := Color("b98b55")
const BAMBOO := Color("a9a85a")
const BAMBOO_NODE := Color("7f7d3c")
const LACQUER := Color("a8261e")
const LACQUER_DARK := Color("5e1416")
const GOLD := Color("e3ab3c")
const IRON := Color("3b3532")
const STONE := Color("9a948a")
const STONE_DARK := Color("6e6a62")
const STONE_LIGHT := Color("bdb6a6")
const MOSS := Color("6f8a4c")
const JADE := Color("4f9a7a")
const ROPE := Color("e2cf9c")
const CREAM := Color("efe2bf")
const WATER := Color(0.25, 0.55, 0.58, 0.5)
const WATER_DEEP := Color("1d3e48")
const THROAT := Color("1a0d0e")

## The wooden dummy's three arm heights, from just over the ground to knee
## height, so they bat a ball (0.65 m centre) and catch a fighter's legs, and
## how far an arm tips up (rad, rotation.x of arm_<k>) in "arms up".
const MOOK_ARM_Y: Array[float] = [0.32, 0.55, 0.78]
const MOOK_ARM_UP := 1.15
## The water wheel's paddles: few and big, so the gap between them is wider
## than a ball (a 4-paddle wheel turns once per 5.6 s at the 1.4 s beat).
const WHEEL_PADDLES := 4
const TAIKO_RADIUS := 1.2
const TAIKO_RAISE := 0.14
## The dragon head: the mouth's floor is this wide between the lower teeth, and
## the palate this high over it; the lower jaw's hinge, and the angle (rad) that shuts it.
const DRAGON_MOUTH_WIDTH := 1.8
const DRAGON_MOUTH_OPEN := 1.6
const DRAGON_HINGE := Vector3(0, 0.0, 0.5)
const DRAGON_JAW_SHUT := 0.52
const DRAGON_EYE_GLOW := 0.35
## The dragon statue's stone: weathered bronze-green, lit and shaded.
const DSTONE := Color("5d7568")
const DSTONE_LIGHT := Color("8ea595")
const DSTONE_DARK := Color("34463d")
## The dragon tail's vent: its inner radius (the ball is 0.65).
const VENT_RADIUS := 0.8
## The Plank: width, board thickness, spacing of its battens and lashings, and
## how far its top stands over the fairway (so its ends don't z-fight the landings).
const PLANK_WIDTH := 2.6
const PLANK_THICK := 0.14
const PLANK_LASH_STEP := 1.3
const PLANK_LIFT := 0.025
## The stream channel: each lip's width outside the water, and the heights of
## lip top, water and bed, flush (an overlay on the fairway, no cut) or
## recessed (the course mesh lowered by STREAM_CUT inside the lips).
const STREAM_LIP := 0.3
const STREAM_FLUSH := {"lip": 0.08, "water": 0.035, "bed": 0.012}
const STREAM_RECESSED := {"lip": 0.05, "water": -0.06, "bed": -0.14}
const STREAM_CUT := 0.16


## The merge key for a prop built with these arguments (merge caches baked
## meshes by key, so every argument that changes the shape must be in it).
static func merge_key(builder: String, args: Array = []) -> String:
	return "golf_props/%s/%s" % [builder, var_to_str(args).md5_text()]


# --- Shared bits ------------------------------------------------------------

## The materials one prop shares among its parts (merge groups by material).
static func _mats() -> Dictionary:
	var water := ModelKit.mat(WATER)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.15
	water.rim_enabled = false
	var inside := ModelKit.flat(THROAT)
	inside.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bank := ModelKit.mat(Color("4a3a2c"))
	bank.cull_mode = BaseMaterial3D.CULL_DISABLED
	var eye := ModelKit.mat(Color("ffcf4a"))
	eye.emission_enabled = true
	eye.emission = Color("ffb52e")
	eye.emission_energy_multiplier = 0.9
	return {
		"wood": ModelKit.mat(WOOD), "wood_dark": ModelKit.mat(WOOD_DARK), "wood_light": ModelKit.mat(WOOD_LIGHT),
		"bamboo": ModelKit.mat(BAMBOO), "bamboo_node": ModelKit.mat(BAMBOO_NODE),
		"lacquer": ModelKit.mat(LACQUER), "lacquer_dark": ModelKit.mat(LACQUER_DARK),
		"gold": ModelKit.metal(GOLD), "iron": ModelKit.metal(IRON), "stone": ModelKit.mat(STONE),
		"stone_dark": ModelKit.mat(STONE_DARK), "stone_light": ModelKit.mat(STONE_LIGHT), "moss": ModelKit.mat(MOSS),
		"jade": ModelKit.mat(JADE), "rope": ModelKit.mat(ROPE), "cream": ModelKit.mat(CREAM),
		"water": water, "deep": ModelKit.mat(WATER_DEEP), "throat": inside, "bank": bank, "eye": eye,
		"pupil": ModelKit.flat(Color("1b1210")), "skin": ModelKit.mat(CREAM),
		"crest": ModelKit.mat(Color("b8322a")), "ink": ModelKit.mat(Color("2a1c16")),
		"pad": ModelKit.mat(Color("5f9a4a")), "pad_dark": ModelKit.mat(Color("3f7536")),
		"lotus": ModelKit.mat(Color("eea7bb")), "koi_orange": ModelKit.mat(Color("ec7a2c")),
		"koi_white": ModelKit.mat(Color("f6f0e4")), "koi_gold": ModelKit.mat(Color("f0bd45")),
		"koi_black": ModelKit.mat(Color("26201e")), "grass": ModelKit.mat(Color("4f7d3c")),
	}


## A cylinder of radius r and length len lying along dir, centred at pos.
static func _rod(parent: Node3D, m: Material, pos: Vector3, along: Vector3, r: float, length: float) -> MeshInstance3D:
	var mi := ModelKit.part(parent, ModelKit.cyl(r, r, length), m, pos)
	mi.basis = Basis(Quaternion(Vector3.UP, along.normalized()))
	return mi


## A flat disc sector (a fan) in the XZ plane facing up, from angle a0 to a1:
## lily pads with their notch, tail fins.
static func _fan(r: float, a0: float, a1: float, segs := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in segs:
		var u0 := lerpf(a0, a1, float(i) / segs)
		var u1 := lerpf(a0, a1, float(i + 1) / segs)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(u1), 0, sin(u1)) * r)
		st.add_vertex(Vector3(cos(u0), 0, sin(u0)) * r)
	st.index()
	return st.commit()


## A rounded lump size across (x, y, z) at pos: stones, koi, moss. A small
## sphere scaled, with few segments, so a pond's worth stays cheap.
static func _blob(parent: Node3D, m: Material, pos: Vector3, size: Vector3, segs := 12) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = segs
	s.rings = maxi(4, segs / 2)
	return ModelKit.part(parent, s, m, pos, Vector3.ZERO, size)


## A rope lashing: a flat band of rope round something, in the plane whose
## normal is axis.
static func _lash(parent: Node3D, m: Material, at: Vector3, axis: Vector3, r: float, wraps := 2) -> void:
	for k in wraps:
		var band := ModelKit.torus(r, r + 0.045)
		var off := axis.normalized() * (float(k) - (wraps - 1) * 0.5) * 0.06
		var mi := ModelKit.part(parent, band, m, at + off)
		mi.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))



# --- 1. Wooden dummy (mook jong) ---------------------------------------------------

## A wing chun dummy: a lacquer-capped post on a stone plinth (the 0.5 m
## Bumper), and three thick wooden arms on a sleeve that spins round it
## ("arms"), sweeping out to sweep m. Each arm ("arm_<k>") is its own hinge at
## the sleeve, so the view can tip it up for "arms up"; its red wrap and knob,
## what the match camera sees, use the glow material handed back as "glow_mat".
static func mook_jong(sweep := 2.4) -> Node3D:
	var root := Node3D.new()
	root.name = "MookJong"
	root.set_meta("height", 1.8)
	var m := _mats()
	var wrap := ModelKit.mat(LACQUER)
	wrap.emission_enabled = true
	wrap.emission = Color("ffbf4d")
	wrap.emission_energy_multiplier = 0.0
	root.set_meta("glow_mat", wrap)
	var plinth := ModelKit.cyl(0.5, 0.6, 0.18)
	plinth.radial_segments = 8
	ModelKit.part(root, plinth, m["stone"], Vector3.UP * 0.09)
	var top := 1.7
	ModelKit.part(root, ModelKit.cyl(0.2, 0.24, top - 0.18), m["wood"], Vector3.UP * (0.18 + (top - 0.18) * 0.5))
	ModelKit.part(root, ModelKit.torus(0.21, 0.27), m["iron"], Vector3.UP * 1.3)
	ModelKit.part(root, ModelKit.cyl(0.25, 0.28, 0.16), m["lacquer"], Vector3.UP * (top + 0.02))
	ModelKit.part(root, ModelKit.cyl(0.12, 0.2, 0.1), m["lacquer_dark"], Vector3.UP * (top + 0.15))
	ModelKit.part(root, ModelKit.sphere(0.11), m["gold"], Vector3.UP * (top + 0.26))
	var arms := ModelKit.pivot(root, Vector3.ZERO)
	arms.name = "arms"
	ModelKit.part(arms, ModelKit.cyl(0.3, 0.3, MOOK_ARM_Y[2] - MOOK_ARM_Y[0] + 0.36), m["wood_dark"],
		Vector3.UP * (MOOK_ARM_Y[0] + MOOK_ARM_Y[2]) * 0.5)
	for y: float in [MOOK_ARM_Y[0] - 0.18, MOOK_ARM_Y[2] + 0.18]:
		ModelKit.part(arms, ModelKit.torus(0.29, 0.35), m["gold"], Vector3.UP * y)
	var knob := sweep - 0.27
	for i in 3:
		var arm := ModelKit.pivot(arms, Vector3.UP * MOOK_ARM_Y[i], Vector3(0, TAU * i / 3.0, 0))
		arm.name = "arm_%d" % i
		var along: Array[Vector3] = [Vector3(0, 0, -0.25), Vector3(0, 0, -(knob - 0.15))]
		_strand(arm, m["wood_light"], along, 0.17, 0.15, 12)
		_blob(arm, wrap, Vector3(0, 0, -knob), Vector3.ONE * 0.54, 14)
		_rod(arm, wrap, Vector3(0, 0, -(knob - 0.5)), Vector3.FORWARD, 0.2, 0.42)
		_lash(arm, m["rope"], Vector3(0, 0, -0.5), Vector3.FORWARD, 0.17)
	return root


# --- 2. Bamboo water wheel -------------------------------------------------------------

## A big bamboo wheel over a stream lane, its axle across the fairway, turning
## about X ("wheel"). Its WHEEL_PADDLES broad paddles span the whole gate
## (gate m across X), cream-faced with a red lacquer tip so a paddle coming
## down reads from above; at rest paddle 0 hangs straight down, its tip
## skimming the fairway. Hub and rims ride radius m up, clear over balls and
## fighters. The A-frames stand outside the gate's ends.
static func water_wheel(gate := 3.8, radius := 2.7) -> Node3D:
	var root := Node3D.new()
	root.name = "WaterWheel"
	root.set_meta("height", radius * 2.0)
	var m := _mats()
	var axle_y := radius + 0.03
	var half := gate * 0.5
	var fx := half + 0.5
	for side: float in [-1.0, 1.0]:
		var x := side * fx
		var apex := Vector3(x, axle_y + 0.25, 0)
		for end: float in [-1.0, 1.0]:
			var foot := Vector3(x, 0.0, end * 1.6)
			ModelKit.part(root, ModelKit.box(Vector3(0.5, 0.24, 0.5)), m["stone"], foot + Vector3.UP * 0.12)
			_strand(root, m["bamboo"], [foot + Vector3.UP * 0.2, apex] as Array[Vector3], 0.13, 0.12, 10)
			for t: float in [0.35, 0.7]:
				_rod(root, m["bamboo_node"], (foot + Vector3.UP * 0.2).lerp(apex, t), apex - foot, 0.15, 0.06)
		_rod(root, m["bamboo"], Vector3(x, 1.0, 0), Vector3.BACK, 0.09, 2.2)
		ModelKit.part(root, ModelKit.box(Vector3(0.4, 0.4, 0.5)), m["wood_dark"], Vector3(x, axle_y, 0))
		_lash(root, m["rope"], Vector3(x, axle_y + 0.2, 0), Vector3.RIGHT, 0.24)
	var wheel := ModelKit.pivot(root, Vector3(0, axle_y, 0))
	wheel.name = "wheel"
	_rod(wheel, m["wood_dark"], Vector3.ZERO, Vector3.RIGHT, 0.13, fx * 2.0 + 0.5)
	_rod(wheel, m["wood"], Vector3.ZERO, Vector3.RIGHT, 0.4, gate * 0.5)
	for x: float in [-gate * 0.25, gate * 0.25]:
		_rod(wheel, m["lacquer"], Vector3(x, 0, 0), Vector3.RIGHT, 0.43, 0.14)
	var rim := radius - 0.8
	for side: float in [-1.0, 1.0]:
		var ring := ModelKit.part(wheel, ModelKit.torus(rim - 0.09, rim + 0.09), m["bamboo"], Vector3(side * (half + 0.1), 0, 0))
		ring.rotation = Vector3(0, 0, PI / 2.0)
	for k in WHEEL_PADDLES:
		var a := PI + TAU * k / WHEEL_PADDLES
		var d := Vector3(0, cos(a), sin(a))
		var blade := ModelKit.part(wheel, ModelKit.box(Vector3(gate - 0.1, 1.15, 0.12)), m["cream"], d * (radius - 0.7))
		blade.rotation = Vector3(a, 0, 0)
		var tip := ModelKit.part(wheel, ModelKit.box(Vector3(gate - 0.06, 0.24, 0.16)), m["lacquer"], d * (radius - 0.12))
		tip.rotation = Vector3(a, 0, 0)
		var batten := ModelKit.part(wheel, ModelKit.box(Vector3(gate, 0.1, 0.2)), m["wood_dark"], d * (radius - 1.2))
		batten.rotation = Vector3(a, 0, 0)
		for x: float in [-half + 0.12, 0.0, half - 0.12]:
			_strand(wheel, m["bamboo"], [Vector3(x, 0, 0) + d * 0.3, Vector3(x, 0, 0) + d * (radius - 0.2)] as Array[Vector3],
				0.08, 0.07, 8)
		for x: float in [-half + 0.12, half - 0.12]:
			_lash(wheel, m["rope"], Vector3(x, 0, 0) + d * rim, d, 0.09)
	return root


# --- 3. Taiko drum ------------------------------------------------------------------

## A big drum set into the fairway, its lacquered rim standing TAIKO_RAISE
## proud, studded with brass tacks and ringed with flagstones. Its skin is
## "skin": origin on the rim plane, so scaling its Y squashes it down into the
## drum. The skin is painted with a mitsudomoe (three red tomoe in a ring,
## lit through "crest_mat" on a BOOM) and two gold chevrons along its throw
## line, -Z. Everything shows above the fairway, so no hole is needed: a short
## skirt goes 0.35 m down for slopes, and the flagstones are thick downward.
static func taiko_drum(radius := TAIKO_RADIUS) -> Node3D:
	var root := Node3D.new()
	root.name = "TaikoDrum"
	root.set_meta("height", 0.5)
	var m := _mats()
	var crest := ModelKit.mat(Color("b8322a"))
	crest.emission_enabled = true
	crest.emission = Color("ff7a3a")
	crest.emission_energy_multiplier = 0.0
	root.set_meta("crest_mat", crest)
	var raise := TAIKO_RAISE
	ModelKit.part(root, ModelKit.cyl(radius + 0.04, radius + 0.02, 0.35), m["wood"], Vector3.UP * (raise - 0.1 - 0.175))
	ModelKit.part(root, ModelKit.cyl(radius + 0.06, radius + 0.06, 0.13), m["lacquer_dark"], Vector3.UP * (raise - 0.065))
	ModelKit.part(root, ModelKit.torus(radius + 0.03, radius + 0.1), m["lacquer"], Vector3.UP * (raise - 0.1))
	var tacks := int(radius * 22.0)
	for i in tacks:
		var a := TAU * i / tacks
		ModelKit.part(root, ModelKit.sphere(0.05), m["gold"], Vector3(cos(a) * (radius + 0.07), raise - 0.04, sin(a) * (radius + 0.07)))
	# Flagstones round it, flush with the fairway, so it reads as set in.
	var stones := int(radius * 11.0)
	for i in stones:
		var a := TAU * (i + 0.5) / stones
		var slab := ModelKit.box(Vector3(0.32, 0.12, (radius + 0.3) * TAU / stones - 0.06))
		var s := ModelKit.part(root, slab, m["stone_dark"] if i % 3 else m["stone"],
			Vector3(cos(a) * (radius + 0.28), -0.035, sin(a) * (radius + 0.28)))
		s.rotation = Vector3(0, -a, 0)
	var skin := ModelKit.pivot(root, Vector3.UP * raise)
	skin.name = "skin"
	var r := radius * 0.97
	var dome := 0.14
	ModelKit.part(skin, ModelKit.sphere(r), m["skin"], Vector3.ZERO, Vector3.ZERO, Vector3(1, dome / r, 1))
	var lift := func(d: float) -> float: return dome * sqrt(maxf(0.0, 1.0 - (d / r) * (d / r))) + 0.004
	# The crest: a thin ink ring, and the three tomoe in red.
	var ring := r * 0.84
	ModelKit.part(skin, ModelKit.torus(ring - 0.035, ring + 0.035), m["ink"], Vector3.UP * (lift.call(ring) as float - 0.01),
		Vector3.ZERO, Vector3(1, 0.4, 1))
	var head := r * 0.2
	for k in 3:
		var a0 := TAU * k / 3.0
		var steps := 14
		for j in steps + 1:
			var u := float(j) / steps
			var d := lerpf(r * 0.26, r * 0.62, u)
			var a := a0 + u * 2.5
			var rad := lerpf(head, 0.03, pow(u, 0.8))
			var disc := ModelKit.cyl(rad, rad, 0.02)
			ModelKit.part(skin, disc, crest, Vector3(cos(a) * d, lift.call(d) as float, sin(a) * d))
	# Throw-line chevrons toward -Z, between the tomoe and the rim.
	for at: float in [0.74, 0.9]:
		for side: float in [-1.0, 1.0]:
			var tip := Vector3(0, 0, -r * at)
			ModelKit.part(skin, ModelKit.box(Vector3(0.3, 0.02, 0.07)), m["gold"],
				tip + Vector3(side * 0.12, lift.call(r * at) as float + 0.004, 0.1), Vector3(0, -side * 0.675, 0))
	ModelKit.part(skin, ModelKit.cyl(0.07, 0.07, 0.02), m["ink"], Vector3.UP * (dome + 0.006))
	return root


# --- 4. Dragon mouth and tail -----------------------------------------------------

## The dragon statue's own materials: weathered bronze-green stone (darker and
## greyer than the jade wind-dragon), flame-red and gold lacquer, cream antlers,
## and the eyes and pearl, which glow. Each eye material is its own, so a view
## can raise its emission_energy_multiplier as a telegraph (DRAGON_EYE_GLOW is
## its resting glow).
static func _dragon_mats() -> Dictionary:
	var m := _mats()
	var eye := ModelKit.mat(Color("e9a83c"))
	eye.emission_enabled = true
	eye.emission = Color("ffae2a")
	eye.emission_energy_multiplier = DRAGON_EYE_GLOW
	var pearl := ModelKit.mat(Color("fff3d6"))
	pearl.emission_enabled = true
	pearl.emission = Color("ffe2a0")
	pearl.emission_energy_multiplier = 0.6
	m.merge({
		"d_stone": ModelKit.mat(DSTONE), "d_light": ModelKit.mat(DSTONE_LIGHT), "d_dark": ModelKit.mat(DSTONE_DARK),
		"flame": ModelKit.mat(Color("d9472b")), "flame_tip": ModelKit.mat(Color("f2a03a")),
		"antler": ModelKit.mat(Color("eedcae")), "d_eye": eye, "d_pearl": pearl,
		"socket": ModelKit.flat(Color("1c1414")), "glint": ModelKit.flat(Color("fffbea")),
	})
	return m


## A smooth curve through pts (Catmull-Rom), with steps points between each pair:
## whiskers, mane locks and brows flow instead of kinking.
static func _smooth(pts: Array[Vector3], steps := 3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in pts.size() - 1:
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, pts.size() - 1)]
		for k in steps:
			var t := float(k) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(pts[-1])
	return out


## The same curve on both sides: pts are given for the right (+X); each side
## gets its mirror.
static func _pair(parent: Node3D, m: Material, pts: Array[Vector3], r0: float, r1: float, steps := 2) -> void:
	for side: float in [-1.0, 1.0]:
		var mirrored: Array[Vector3] = []
		for p in pts:
			mirrored.append(Vector3(p.x * side, p.y, p.z))
		_strand(parent, m, _smooth(mirrored, steps), r0, r1)


## A cheap tapering strand of low-segment capsules through pts (ModelKit.chain
## sizes segments for fighters, which is too dense for long flowing locks).
static func _strand(parent: Node3D, m: Material, pts: Array[Vector3], r0: float, r1: float, segs := 8) -> void:
	for i in pts.size() - 1:
		var rad := lerpf(r0, r1, float(i) / maxf(1.0, pts.size() - 2.0))
		var d := pts[i + 1] - pts[i]
		var cap := CapsuleMesh.new()
		cap.radius = rad
		cap.height = d.length() + rad * 2.0
		cap.radial_segments = segs
		cap.rings = 2
		var mi := ModelKit.part(parent, cap, m, (pts[i] + pts[i + 1]) * 0.5)
		if d.length_squared() > 0.000001:
			mi.basis = Basis(Quaternion(Vector3.UP, d.normalized()))


## A carved stone dragon's head on the fairway, its mouth to -Z, made as a
## tunnel mouth: the head, brows, eyes, antlers, whiskers and flame mane stay
## still, and the lower jaw ("jaw") lies flush with the fairway when open, a
## low wide lip a ball rolls straight over into the dark throat. The jaw
## hinges at the back of the mouth (DRAGON_HINGE). Turning its rotation.x
## up to DRAGON_JAW_SHUT lifts the lip to the upper teeth and shuts the mouth.
## The eyes ("eye_l", "eye_r") glow, each with its own material, for a
## telegraph. Markers "mouth" and "throat" sit at the ball's centre height.
static func dragon_head() -> Node3D:
	var root := Node3D.new()
	root.name = "DragonHead"
	var m := _dragon_mats()
	root.set_meta("height", 3.6)
	var w := DRAGON_MOUTH_WIDTH * 0.5
	var roof := DRAGON_MOUTH_OPEN + 0.02  # the palate's underside
	var eye_mats: Array[Material] = []
	root.set_meta("eye_mats", eye_mats)
	# --- The throat: a rounded tunnel into the dark, its mouth lined in deep red.
	var mid := 0.62
	var arch := Vector3(w + 0.22, 1.0, roof - mid)
	var tube := ModelKit.cyl(1.0, 1.0, 2.5)
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 24
	ModelKit.part(root, tube, m["throat"], Vector3(0, mid, -0.55), Vector3(PI / 2.0, 0, 0), arch)
	ModelKit.part(root, ModelKit.cyl(1.0, 1.0, 0.02), m["throat"], Vector3(0, mid, 0.6), Vector3(PI / 2.0, 0, 0), arch)
	var gum := ModelKit.torus(0.96, 1.16)
	gum.rings = 32
	ModelKit.part(root, gum, m["lacquer_dark"], Vector3(0, mid, -1.78), Vector3(PI / 2.0, 0, 0), arch)
	# Jowls closing the gap between the cheeks and the skull.
	for side: float in [-1.0, 1.0]:
		_blob(root, m["d_stone"], Vector3(side * (w + 0.55), 1.45, 0.3), Vector3(1.1, 1.5, 1.7), 16)
	# --- Cheeks framing the mouth, down to the fairway, with flame beards.
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(side * (w + 0.75), 0.95, -0.55), Vector3.ZERO,
			Vector3(0.5, 1.05, 1.35))
		ModelKit.part(root, ModelKit.sphere(1.0), m["d_dark"], Vector3(side * (w + 0.82), 0.25, -0.5), Vector3.ZERO,
			Vector3(0.55, 0.35, 1.45))
		for k in 2:
			var z := -1.3 + k * 0.6
			var lock: Array[Vector3] = [Vector3(w + 1.15, 1.05 - k * 0.15, z), Vector3(w + 1.55, 0.75 - k * 0.1, z - 0.1),
				Vector3(w + 1.75, 0.35, z + 0.05), Vector3(w + 1.6, 0.08, z + 0.3)]
			_pair(root, m["flame"] if k != 1 else m["flame_tip"], lock, 0.16, 0.05)
	# --- The long snout over the mouth, its upper lip curling up at the front.
	_blob(root, m["d_stone"], Vector3(0, roof + 0.42, -1.25), Vector3(1.3, 0.48, 1.55) * 2.0, 20)
	_blob(root, m["d_light"], Vector3(0, roof + 0.75, -1.45), Vector3(0.75, 0.25, 1.15) * 2.0, 20)
	var lip: Array[Vector3] = [Vector3(w + 0.35, roof + 0.05, 0.1), Vector3(w + 0.38, roof + 0.02, -1.3),
		Vector3(w + 0.1, roof + 0.08, -2.45), Vector3(0.55, roof + 0.3, -2.85), Vector3(0.0, roof + 0.38, -2.92)]
	_pair(root, m["lacquer"], lip, 0.17, 0.15, 4)
	# Upper teeth: fangs at the corners, a short row across the front.
	for k in 6:
		var x := lerpf(-w + 0.15, w - 0.15, k / 5.0)
		var fang := k == 0 or k == 5
		var tall := 0.48 if fang else 0.12
		var z := -2.55 + absf(x) * 0.25
		ModelKit.part(root, ModelKit.cyl(0.11 if fang else 0.08, 0.0, tall), m["cream"], Vector3(x, roof - tall * 0.5, z))
	# The nose: a big bulb on the snout's tip with curled, gold-rimmed nostrils.
	_blob(root, m["d_stone"], Vector3(0, roof + 0.62, -2.55), Vector3(0.85, 0.42, 0.5) * 2.0, 20)
	for side: float in [-1.0, 1.0]:
		var nose := Vector3(side * 0.38, roof + 0.78, -2.78)
		ModelKit.part(root, ModelKit.sphere(0.22), m["d_light"], nose)
		ModelKit.facing(root, ModelKit.sphere(0.1), m["socket"], nose + Vector3(side * 0.04, 0.02, -0.17),
			Vector3(side * 0.3, 0.4, -0.85), Vector3(1.4, 0.55, 0.5), side * 0.5)
	var curl: Array[Vector3] = [Vector3(0.45, roof + 0.95, -2.7), Vector3(0.62, roof + 1.15, -2.45), Vector3(0.5, roof + 1.22, -2.2),
		Vector3(0.36, roof + 1.1, -2.15)]
	_pair(root, m["flame_tip"], curl, 0.08, 0.05)
	# --- The skull, a heavy brow ridge, and the eyes under it.
	_blob(root, m["d_stone"], Vector3(0, 2.45, 0.2), Vector3(1.5, 0.85, 1.3) * 2.0, 20)
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(side * 0.82, 2.5, -0.78)
		ModelKit.part(root, ModelKit.sphere(0.36), m["d_dark"], eye + Vector3(side * 0.02, 0.0, 0.1), Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
		var ball := ModelKit.part(root, ModelKit.sphere(0.3), m["d_eye"].duplicate() as Material, eye + Vector3(side * 0.05, 0, -0.08))
		ball.name = "eye_r" if side > 0.0 else "eye_l"
		eye_mats.append(ball.material_override)
		ball.set_meta("keep", true)
		var look := Vector3(side * 0.45, 0.1, -1.0).normalized()
		ModelKit.facing(root, ModelKit.sphere(0.13), m["socket"], eye + Vector3(side * 0.05, 0, -0.08) + look * 0.27, look,
			Vector3(1.0, 1.0, 0.4))
		ModelKit.part(root, ModelKit.sphere(0.045), m["glint"], eye + Vector3(side * 0.05, 0.08, -0.08) + look * 0.31 + Vector3(-side * 0.05, 0, 0))
		# The brow: a stone ridge, its flame-red crest sweeping up and back.
		ModelKit.limb(root, m["d_light"], Vector3(side * 0.25, 2.95, -1.05), Vector3(side * 1.2, 2.88, -0.55), 0.2)
		var crest: Array[Vector3] = [Vector3(0.3, 3.1, -1.05), Vector3(0.85, 3.2, -0.85), Vector3(1.3, 3.4, -0.35),
			Vector3(1.45, 3.75, 0.2)]
		_pair(root, m["flame"], crest, 0.13, 0.04)
	ModelKit.limb(root, m["d_light"], Vector3(-0.3, 3.0, -1.1), Vector3(0.3, 3.0, -1.1), 0.18)
	# The pearl in the forehead, set in gold.
	ModelKit.part(root, ModelKit.sphere(0.2), m["d_pearl"], Vector3(0, 3.15, -0.82))
	ModelKit.facing(root, ModelKit.torus(0.17, 0.25), m["gold"], Vector3(0, 3.12, -0.8), Vector3(0, 0.5, -1.0), Vector3.ONE, 0.0, true)
	# --- Antlers: a main beam sweeping back with two tines.
	var beam: Array[Vector3] = [Vector3(0.5, 3.05, 0.0), Vector3(0.72, 3.55, 0.45), Vector3(0.95, 3.85, 1.15), Vector3(1.3, 3.85, 1.8)]
	_pair(root, m["antler"], beam, 0.16, 0.07)
	_pair(root, m["antler"], [Vector3(0.74, 3.6, 0.5), Vector3(0.95, 4.05, 0.35), Vector3(1.05, 4.3, 0.55)] as Array[Vector3], 0.09, 0.05)
	_pair(root, m["antler"], [Vector3(0.98, 3.88, 1.2), Vector3(1.15, 4.25, 1.15), Vector3(1.2, 4.45, 1.4)] as Array[Vector3], 0.08, 0.04)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.torus(0.13, 0.22), m["gold"], Vector3(side * 0.5, 3.12, 0.0))
	# --- Whiskers: long gold strands flowing from the lip back along the cheeks.
	var whisker: Array[Vector3] = [Vector3(0.7, roof + 0.45, -2.7), Vector3(1.35, roof + 0.6, -2.85), Vector3(2.0, roof + 0.35, -2.4),
		Vector3(2.15, roof - 0.2, -1.6), Vector3(2.05, roof - 0.55, -0.8), Vector3(1.85, roof - 0.45, -0.2)]
	_pair(root, m["gold"], whisker, 0.08, 0.035, 3)
	# --- The flame mane, flowing back from behind the jaw and over the neck.
	_blob(root, m["d_stone"], Vector3(0, 1.55, 1.55), Vector3(1.4, 1.45, 1.1) * 2.0, 20)
	for k in 4:
		var s := float(k) * 1.3
		var mane: Array[Vector3] = [Vector3(0.55 + s * 0.22, 3.0 - s * 0.32, 0.6 + s * 0.05),
			Vector3(1.0 + s * 0.24, 3.15 - s * 0.38, 1.35 + s * 0.05), Vector3(1.35 + s * 0.22, 2.75 - s * 0.42, 2.05),
			Vector3(1.4 + s * 0.15, 2.3 - s * 0.45, 2.55)]
		_pair(root, m["flame"] if k % 2 == 0 else m["flame_tip"], mane, 0.26 - s * 0.02, 0.04, 2)
	for k in 4:
		var z := 0.6 + k * 0.45
		var y := 3.2 - k * 0.32
		var fin := ModelKit.part(root, ModelKit.cyl(0.0, 0.2, 0.55), m["flame"], Vector3(0, y, z))
		fin.rotation = Vector3(0.7, 0, 0)
	ModelKit.part(root, ModelKit.sphere(0.5), m["moss"], Vector3(-0.45, 3.0, 0.55), Vector3.ZERO, Vector3(1.0, 0.22, 0.8))
	var mouth := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS + 0.06, -1.9))
	mouth.name = "mouth"
	var throat := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS + 0.06, 0.4))
	throat.name = "throat"
	# --- The lower jaw: flush with the fairway, hinged at the back.
	var jaw := ModelKit.pivot(root, DRAGON_HINGE)
	jaw.name = "jaw"
	var h := DRAGON_HINGE
	var at := func(p: Vector3) -> Vector3: return p - h
	ModelKit.part(jaw, ModelKit.box(Vector3(w * 2.0 + 0.5, 0.3, 2.65)), m["d_stone"], at.call(Vector3(0, -0.09, -0.85)))
	ModelKit.part(jaw, ModelKit.cyl(0.2, 0.2, w * 2.0 + 0.5), m["d_light"], at.call(Vector3(0, -0.14, -2.18)), Vector3(0, 0, PI / 2.0))
	ModelKit.part(jaw, ModelKit.box(Vector3(w * 2.0 + 0.3, 0.012, 0.12)), m["lacquer"], at.call(Vector3(0, 0.064, -2.12)))
	ModelKit.part(jaw, ModelKit.sphere(1.0), m["lacquer_dark"], at.call(Vector3(0, 0.06, -1.0)), Vector3.ZERO, Vector3(0.62, 0.012, 1.15))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(jaw, ModelKit.sphere(1.0), m["lacquer_dark"], at.call(Vector3(side * 0.14, 0.061, -2.0)),
			Vector3(0, side * 0.5, 0), Vector3(0.12, 0.012, 0.3))
		ModelKit.part(jaw, ModelKit.box(Vector3(0.12, 0.012, 2.4)), m["lacquer"], at.call(Vector3(side * (w + 0.08), 0.064, -0.95)))
		for k in 4:
			var z := -1.95 + k * 0.55
			var tall := 0.4 if k == 0 else 0.2
			ModelKit.part(jaw, ModelKit.cyl(0.0, 0.1, tall), m["cream"], at.call(Vector3(side * (w + 0.1), 0.06 + tall * 0.5, z)))
	return root


## The dragon's tail end, the same carved stone: a coil of body rising out of
## the fairway with a round vent at its front (-Z), ringed in red lacquer and
## gold, where balls are spat out, banded in gold with a flame crest, and the
## tail's tip curling up behind with a flame tuft. The vent's floor is the
## fairway, so a ball rolls out. "vent" marks the ball's centre in it.
static func dragon_tail() -> Node3D:
	var root := Node3D.new()
	root.name = "DragonTail"
	var m := _dragon_mats()
	root.set_meta("height", 3.6)
	var r := VENT_RADIUS
	var cy := r - 0.02
	var front := -0.3
	var back := 0.55
	var tube := ModelKit.cyl(r + 0.4, r + 0.48, back - front)
	tube.cap_top = false
	tube.cap_bottom = false
	ModelKit.part(root, tube, m["d_stone"], Vector3(0, cy, (front + back) * 0.5), Vector3(PI / 2.0, 0, 0))
	var inner := ModelKit.cyl(r, r, back - front)
	inner.cap_top = false
	inner.cap_bottom = false
	ModelKit.part(root, inner, m["throat"], Vector3(0, cy, (front + back) * 0.5), Vector3(PI / 2.0, 0, 0))
	ModelKit.part(root, ModelKit.cyl(r, r, 0.02), m["throat"], Vector3(0, cy, back - 0.05), Vector3(PI / 2.0, 0, 0))
	ModelKit.part(root, ModelKit.box(Vector3(r * 1.6, 0.01, back - front)), m["throat"], Vector3(0, 0.006, (front + back) * 0.5))
	# The rim: stone, red lacquer and gold, with scales flaring round it.
	ModelKit.part(root, ModelKit.torus(r + 0.1, r + 0.46), m["d_light"], Vector3(0, cy, front + 0.02), Vector3(PI / 2.0, 0, 0),
		Vector3(1, 0.5, 1))
	ModelKit.part(root, ModelKit.torus(r, r + 0.22), m["lacquer"], Vector3(0, cy, front - 0.04), Vector3(PI / 2.0, 0, 0))
	ModelKit.part(root, ModelKit.torus(r + 0.2, r + 0.3), m["gold"], Vector3(0, cy, front - 0.06), Vector3(PI / 2.0, 0, 0))
	for k in 9:
		var a := lerpf(-1.9, 1.9, k / 8.0)
		var d := Vector3(sin(a), cos(a), 0)
		var flare := ModelKit.part(root, ModelKit.sphere(0.3), m["d_dark"], Vector3(0, cy, front + 0.15) + d * (r + 0.46))
		flare.basis = Basis(Quaternion(Vector3.UP, d)) * Basis.from_scale(Vector3(0.9, 0.55, 0.9))
	# The body coiling up and back, banded in gold, cream belly plates inside
	# the curl and a flame crest along its back, to the tail's flame tuft.
	_blob(root, m["d_stone"], Vector3(0, 0.8, 1.45), Vector3(1.2, 1.0, 0.95) * 2.0, 20)
	var body: Array[Vector3] = [Vector3(0, 1.3, 1.6), Vector3(0.2, 1.95, 2.2), Vector3(0.35, 2.65, 2.4), Vector3(0.3, 3.2, 2.0),
		Vector3(0.1, 3.4, 1.5)]
	ModelKit.chain(root, m["d_stone"], body, 0.6, 0.24)
	for i in range(1, body.size() - 1):
		var along := (body[i + 1] - body[i - 1]).normalized()
		var rad := lerpf(0.6, 0.24, float(i - 1) / (body.size() - 2))
		ModelKit.facing(root, ModelKit.torus(rad - 0.02, rad + 0.1), m["gold"], body[i], along, Vector3.ONE, 0.0, true)
		var belly := (Vector3(0.2, 2.4, 1.6) - body[i]).normalized()
		ModelKit.facing(root, ModelKit.sphere(rad * 0.7), m["cream"], body[i] + belly * rad * 0.8, belly, Vector3(1.0, 0.8, 0.35))
		var out := (body[i] - Vector3(0.2, 2.4, 1.6)).normalized()
		var spike := ModelKit.part(root, ModelKit.cyl(0.0, 0.17, 0.55), m["flame"], body[i] + out * (rad + 0.12))
		spike.basis = Basis(Quaternion(Vector3.UP, out))
	for k in 5:
		var p := Vector3(0, 0.8, 1.45) + Vector3(0, 1.0, -0.5).rotated(Vector3.RIGHT, lerpf(-0.2, 1.4, k / 4.0))
		var spike := ModelKit.part(root, ModelKit.cyl(0.0, 0.18, 0.5), m["flame"] if k % 2 else m["flame_tip"], p)
		spike.basis = Basis(Quaternion(Vector3.UP, (p - Vector3(0, 0.6, 1.5)).normalized()))
	var tip := body[4]
	for k in 5:
		var a := lerpf(-1.0, 1.0, k / 4.0)
		var lock: Array[Vector3] = [tip, tip + Vector3(sin(a) * 0.45, 0.35, -0.3), tip + Vector3(sin(a) * 0.8, 0.4 - absf(a) * 0.2, -0.75),
			tip + Vector3(sin(a) * 0.95, 0.15 - absf(a) * 0.2, -1.0)]
		_strand(root, m["flame"] if k % 2 == 0 else m["flame_tip"], _smooth(lock, 2), 0.17, 0.04)
	ModelKit.part(root, ModelKit.sphere(0.5), m["moss"], Vector3(-0.55, 1.6, 1.15), Vector3.ZERO, Vector3(1.0, 0.25, 0.9))
	# A forked red tongue on the ground in front, along the exit line.
	_blob(root, m["lacquer"], Vector3(0, 0.0, front - 0.9), Vector3(1.2, 0.07, 2.0), 16)
	for side: float in [-1.0, 1.0]:
		var fork := _blob(root, m["lacquer"], Vector3(side * 0.22, 0.0, front - 2.0), Vector3.ONE, 10)
		fork.basis = Basis(Vector3.UP, side * 0.45) * Basis.from_scale(Vector3(0.3, 0.07, 0.75))
	var vent := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS, front))
	vent.name = "vent"
	return root


# --- 5. Plank ------------------------------------------------------------------

## One Plank, PLANK_WIDTH across (X) and length long (Z),
## centred, its top PLANK_LIFT over the fairway: four long boards with staggered joints, on
## battens underneath, with rope lashings every PLANK_LASH_STEP. Nothing is
## scaled: boards are cut and lashings spaced at fixed steps, so any length
## looks the same. No rails.
static func plank(length: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Plank"
	root.set_meta("height", 0.4)
	var m := _mats()
	var boards := 4
	var gap := 0.04
	var bw := (PLANK_WIDTH - gap * (boards - 1)) / boards
	var tones: Array[Material] = [m["wood"], m["wood_light"], m["wood"], m["wood_light"]]
	var max_board := 2.6
	for b in boards:
		var x := -PLANK_WIDTH * 0.5 + bw * 0.5 + b * (bw + gap)
		# Joints staggered per board, every max_board along.
		var z := -length * 0.5
		var first := max_board * (0.35 + 0.3 * (b % 2)) if length > max_board else length
		var cut := first
		var n := 0
		while z < length * 0.5 - 0.001:
			var piece := minf(cut, length * 0.5 - z)
			var tone := tones[(b + n) % tones.size()]
			ModelKit.part(root, ModelKit.box(Vector3(bw, PLANK_THICK, piece - 0.02)), tone,
				Vector3(x, -PLANK_THICK * 0.5, z + piece * 0.5))
			z += piece
			cut = max_board
			n += 1
	# Battens under, lashings round the outer boards over each.
	var count := maxi(2, int(round(length / PLANK_LASH_STEP)) + 1)
	for i in count:
		var z := lerpf(-length * 0.5 + 0.25, length * 0.5 - 0.25, float(i) / (count - 1))
		ModelKit.part(root, ModelKit.box(Vector3(PLANK_WIDTH - 0.1, 0.1, 0.2)), m["wood_dark"], Vector3(0, -PLANK_THICK - 0.05, z))
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var band := ModelKit.box(Vector3(0.05, PLANK_THICK + 0.14, 0.05))
				ModelKit.part(root, band, m["rope"], Vector3(side * (PLANK_WIDTH * 0.5 - 0.02), -PLANK_THICK * 0.5 - 0.05,
					z - 0.05 + k * 0.1))
				ModelKit.part(root, ModelKit.box(Vector3(0.36, 0.035, 0.05)), m["rope"],
					Vector3(side * (PLANK_WIDTH * 0.5 - 0.17), 0.012, z - 0.05 + k * 0.1))
			ModelKit.part(root, ModelKit.sphere(0.06), m["rope"], Vector3(side * (PLANK_WIDTH * 0.5 - 0.34), 0.03, z))
	for c in root.get_children():
		(c as Node3D).position.y += PLANK_LIFT
	return root


# --- 6. Koi pond -----------------------------------------------------------------------

## An oval koi pond whose water's edge is rx by rz (the Splash line), ringed
## by low flat rim stones just outside it. By default it needs no hole: an
## opaque bed and the koi lie just over the fairway under a see-through water
## sheet ("water") 0.06 m up, the rim stones hiding the step. sunk builds it
## 0.6 m down instead, for a course that lowers its mesh inside the edge.
## Lily pads (some with a lotus) are still parts; the koi swim together under
## "koi" (turn it slowly about Y). Their number scales with the pond's area.
## pond_seed varies stones, pads and fish.
static func koi_pond(rx := 3.0, rz := 3.0, pond_seed := 7, sunk := false) -> Node3D:
	var root := Node3D.new()
	root.name = "KoiPond"
	root.set_meta("height", 0.5)
	var m := _mats()
	var rng := RandomNumberGenerator.new()
	rng.seed = pond_seed
	var area := PI * rx * rz
	var water_y := -0.14 if sunk else 0.06
	var bed_y := -0.58 if sunk else 0.012
	var disc := ModelKit.cyl(1.0, 1.0, 0.02)
	disc.radial_segments = 40
	if sunk:
		var wall := ModelKit.cyl(1.0, 1.0, 0.6)
		wall.cap_top = false
		wall.cap_bottom = false
		wall.radial_segments = 40
		ModelKit.part(root, wall, m["bank"], Vector3.UP * -0.3, Vector3.ZERO, Vector3(rx, 1, rz))
	ModelKit.part(root, disc, m["deep"], Vector3.UP * (bed_y - 0.01), Vector3.ZERO, Vector3(rx + 0.05, 1, rz + 0.05))
	var shallow := ModelKit.mat(Color("2f6466"))
	ModelKit.part(root, disc, shallow, Vector3.UP * (bed_y - 0.004), Vector3.ZERO, Vector3(rx * 0.62, 1, rz * 0.62))
	var water := ModelKit.part(root, disc, m["water"], Vector3.UP * (water_y - 0.01), Vector3.ZERO, Vector3(rx + 0.05, 1, rz + 0.05))
	water.name = "water"
	water.set_meta("keep", true)
	# Low rim stones by arc length round an ellipse just outside the water's edge.
	var ring := Vector2(rx + 0.22, rz + 0.22)
	var pts: Array[Vector2] = []
	var lens: Array[float] = [0.0]
	var fine := 256
	for i in fine + 1:
		var a := TAU * i / fine
		pts.append(Vector2(cos(a) * ring.x, sin(a) * ring.y))
		if i > 0:
			lens.append(lens[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := lens[fine]
	var count := maxi(8, int(round(total / 0.6)))
	var j := 0
	for i in count:
		var s := total * i / count
		while j < fine - 1 and lens[j + 1] < s:
			j += 1
		var t := (s - lens[j]) / maxf(0.0001, lens[j + 1] - lens[j])
		var p := pts[j].lerp(pts[j + 1], t)
		var tangent := (pts[j + 1] - pts[j]).normalized()
		var big := i % 5 == 2
		var long := (total / count) * (1.25 if big else 1.12) * rng.randf_range(0.95, 1.1)
		var tall := rng.randf_range(0.14, 0.2) * (1.3 if big else 1.0)
		var deep := rng.randf_range(0.48, 0.58) * (1.2 if big else 1.0)
		var tone: Material = m["stone"] if i % 3 != 1 else (m["stone_light"] if i % 2 else m["stone_dark"])
		var stone := _blob(root, tone, Vector3(p.x, 0.0, p.y), Vector3.ONE, 8)
		stone.basis = Basis(Vector3.UP, -tangent.angle()) * Basis.from_scale(Vector3(long, tall, deep))
		if i % 4 == 0:
			_blob(root, m["moss"], Vector3(p.x, tall * 0.4, p.y), Vector3(0.3, 0.06, 0.26), 6)
	# Lily pads on the water, a lotus on some: still parts.
	var pads := clampi(int(area / 4.5), 2, 9)
	for i in pads:
		var a := TAU * (i + rng.randf_range(0.1, 0.6)) / pads
		var d := rng.randf_range(0.45, 0.8)
		var at := Vector3(cos(a) * rx * d, water_y + 0.006, sin(a) * rz * d)
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.42, 0.62)
		ModelKit.part(root, _fan(size, 0.35, TAU - 0.1), m["pad"], at, Vector3(0, turn, 0))
		ModelKit.part(root, _fan(size * 0.55, 0.35, TAU - 0.1, 10), m["pad_dark"], at + Vector3.UP * 0.005, Vector3(0, turn, 0))
		if i % 3 == 0:
			for k in 6:
				var pa := TAU * k / 6.0
				var petal := _blob(root, m["lotus"], at + Vector3(cos(pa) * 0.09, 0.08, sin(pa) * 0.09), Vector3.ONE, 6)
				petal.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(pa), 1.6, sin(pa)).normalized())) * Basis.from_scale(Vector3(0.12, 0.26, 0.07))
			_blob(root, m["koi_gold"], at + Vector3.UP * 0.08, Vector3.ONE * 0.12, 6)
	# The shoal under the water, one node.
	var shoal := ModelKit.pivot(root, Vector3.ZERO)
	shoal.name = "koi"
	var koi := clampi(int(area / 7.0), 1, 6)
	var size_k := clampf(minf(rx, rz) / 3.0, 0.6, 1.0)
	var coats: Array[PackedStringArray] = [PackedStringArray(["koi_orange", "koi_white"]), PackedStringArray(["koi_white", "koi_orange"]),
		PackedStringArray(["koi_gold", "koi_white"]), PackedStringArray(["koi_white", "koi_black"])]
	for i in koi:
		var a := TAU * (i + 0.3) / koi + rng.randf_range(-0.3, 0.3)
		var d := rng.randf_range(0.3, 0.6)
		var fish := ModelKit.pivot(shoal, Vector3(cos(a) * rx * d, (water_y - 0.035) if not sunk else -0.24, sin(a) * rz * d),
			Vector3(0, a + PI * 0.5 + rng.randf_range(-0.5, 0.5), 0))
		fish.scale = Vector3.ONE * size_k
		var coat := coats[i % coats.size()]
		var body: Material = m[coat[0]]
		var spot: Material = m[coat[1]]
		_blob(fish, body, Vector3.ZERO, Vector3(0.34, 0.06 if not sunk else 0.16, 0.84))
		_blob(fish, spot, Vector3(0.0, 0.02, -0.12), Vector3(0.24, 0.05, 0.28), 8)
		_blob(fish, spot, Vector3(0.04, 0.02, 0.14), Vector3(0.18, 0.05, 0.2), 8)
		ModelKit.part(fish, _fan(0.26, PI * 0.5 - 0.6, PI * 0.5 + 0.6, 6), body, Vector3(0, 0.0, 0.36))
		for side: float in [-1.0, 1.0]:
			ModelKit.part(fish, _fan(0.12, -0.6, 0.6, 4), body, Vector3(side * 0.12, -0.005, -0.12), Vector3(0, 0.0 if side > 0 else PI, 0))
	return root


# --- 7. Stream channel ---------------------------------------------------------------

## One stream channel along a centre line (path: points on the fairway, in
## flow order, with their ground height), width m of water between two lips,
## as three swept meshes whatever its length: "water" (its UVs run along the
## stream, v = metres / width, so the view scrolls the water material's
## uv1_offset.y, handed back as "water_mat", for the painted flow arrows),
## "bed" and "lips". style "stone": carved stone lips in blocks; "bamboo": two
## long bamboo poles a side with dark node bands. Flush (the default) it is an
## overlay on the fairway, needing no cut. recessed sinks water and bed
## below the fairway: the course mesh must then be lowered STREAM_CUT inside
## width (the lips, STREAM_LIP wide, hide the cut's edge).
static func stream_channel(path: Array[Vector3], width := 2.2, style := "stone", recessed := false) -> Node3D:
	var root := Node3D.new()
	root.name = "StreamChannel"
	root.set_meta("height", 0.5)
	var lv: Dictionary = STREAM_RECESSED if recessed else STREAM_FLUSH
	var lip_y := float(lv["lip"])
	var water_y := float(lv["water"])
	var bed_y := float(lv["bed"])
	var half := width * 0.5
	# Frames along the path: position, right (across) and distance.
	var rights: Array[Vector3] = []
	var dist: Array[float] = []
	for i in path.size():
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		ahead.y = 0.0
		rights.append(ahead.normalized().cross(Vector3.UP))
		dist.append(0.0 if i == 0 else dist[i - 1] + path[i].distance_to(path[i - 1]))
	var water_mat := _flow_material()
	root.set_meta("water_mat", water_mat)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sweep(water, path, rights, dist, [Vector2(-half, water_y), Vector2(half, water_y)], width, true)
	_add_mesh(root, "water", water, water_mat)
	var bed := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bed_profile: Array[Vector2] = [Vector2(-half, lip_y), Vector2(-half, bed_y), Vector2(half, bed_y), Vector2(half, lip_y)]
	_sweep(bed, path, rights, dist, bed_profile, width, false)
	_add_mesh(root, "bed", bed, ModelKit.mat(WATER_DEEP))
	var lips := SurfaceTool.new()
	lips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lip_mat: StandardMaterial3D
	if style == "bamboo":
		lip_mat = ModelKit.mat(BAMBOO)
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var x := side * (half + 0.09 + k * 0.17)
				_tube(lips, path, rights, dist, x, lip_y - 0.1 + k * 0.0, 0.1 - k * 0.01)
	else:
		lip_mat = ModelKit.mat(STONE_LIGHT)
		for side: float in [-1.0, 1.0]:
			var a := half * side
			var b := (half + STREAM_LIP) * side
			var c := (half + STREAM_LIP + 0.07) * side
			var face: Array[Vector2] = [Vector2(a, bed_y), Vector2(a, lip_y), Vector2(b, lip_y), Vector2(c, -0.02)]
			if side < 0.0:
				face.reverse()
			_sweep(lips, path, rights, dist, face, 1.0, false, 1.1)
	lip_mat.vertex_color_use_as_albedo = true
	_add_mesh(root, "lips", lips, lip_mat)
	return root


## Sweeps a 2D profile (across, up) along the path as quads with flat normals
## per profile edge, in the given SurfaceTool. uv: u across the profile's
## first to last point, v = distance / v_scale. block > 0 shades every block
## m of length alternately (stone blocks, bamboo nodes) through vertex colours.
static func _sweep(st: SurfaceTool, path: Array[Vector3], rights: Array[Vector3], dist: Array[float], profile: Array[Vector2],
		v_scale: float, uv: bool, block := 0.0) -> void:
	for i in path.size() - 1:
		var shade := 1.0
		if block > 0.0:
			shade = 1.0 if int(floor((dist[i] + dist[i + 1]) * 0.5 / block)) % 2 == 0 else 0.86
		for e in profile.size() - 1:
			var p := profile[e]
			var q := profile[e + 1]
			var a0 := path[i] + rights[i] * p.x + Vector3.UP * p.y
			var b0 := path[i] + rights[i] * q.x + Vector3.UP * q.y
			var a1 := path[i + 1] + rights[i + 1] * p.x + Vector3.UP * p.y
			var b1 := path[i + 1] + rights[i + 1] * q.x + Vector3.UP * q.y
			var n := (b0 - a0).cross(a1 - a0).normalized()
			var u0 := float(e) / (profile.size() - 1)
			var u1 := float(e + 1) / (profile.size() - 1)
			var quad: Array = [[a0, Vector2(u0, dist[i] / v_scale)], [b0, Vector2(u1, dist[i] / v_scale)],
				[b1, Vector2(u1, dist[i + 1] / v_scale)], [a1, Vector2(u0, dist[i + 1] / v_scale)]]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(n)
				st.set_color(Color(shade, shade, shade))
				if uv:
					st.set_uv(quad[idx][1])
				st.add_vertex(quad[idx][0])


## A round pole of radius r swept along the path, x across and y up, with a
## dark node band every 0.8 m (vertex colours).
static func _tube(st: SurfaceTool, path: Array[Vector3], rights: Array[Vector3], dist: Array[float], x: float, y: float, r: float) -> void:
	var segs := 8
	for i in path.size() - 1:
		var band := fmod(dist[i], 0.8) < 0.07
		var shade := 0.62 if band else 1.0
		for k in segs:
			var t0 := TAU * k / segs
			var t1 := TAU * (k + 1) / segs
			var pts: Array[Vector3] = []
			var nrm: Array[Vector3] = []
			for corner: Array in [[i, t0], [i, t1], [i + 1, t1], [i + 1, t0]]:
				var c: int = corner[0]
				var t: float = corner[1]
				var off := rights[c] * cos(t) + Vector3.UP * sin(t)
				pts.append(path[c] + rights[c] * x + Vector3.UP * y + off * r)
				nrm.append(off)
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(nrm[idx])
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(pts[idx])


static func _add_mesh(parent: Node3D, name: String, st: SurfaceTool, m: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = m
	mi.set_meta("keep", true)
	parent.add_child(mi)


## The stream's water: see-through, with cream flow chevrons and foam
## flecks painted on a small repeating texture.
static func _flow_material() -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.62, 0.66, 0.72))
	for y in 64:
		for x in 64:
			var u := absf(x - 31.5) / 32.0
			# A chevron pointing downstream (increasing v), 6 px thick.
			var cy := 40.0 - u * 18.0
			if u < 0.55 and absf(y - cy) < 3.2:
				img.set_pixel(x, y, Color(0.96, 0.93, 0.82, 0.9))
			elif (x * 7 + y * 13) % 97 == 0:
				img.set_pixel(x, y, Color(0.9, 0.97, 1.0, 0.8))
	var m := ModelKit.mat(Color.WHITE)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	m.rim_enabled = false
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m
