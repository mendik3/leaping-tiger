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
##   plank(length, width)   one Plank, length along Z, centred, top at y = PLANK_LIFT
##   koi_pond(rx, rz)       water's edge at rx by rz (the Splash line), "water",
##                          "koi" (the shoal, to circle slowly)
##   stream_channel(path, width)  one swept mesh along a centre line: "water"
##                          (meta "water_mat": scroll its uv1_offset.y for flow),
##                          "bed", "lips".
## Call ModelKit.merge(root, key, height) on a finished prop to bake its still
## parts, with merge_key() as the key and the root's "height" meta.

## The Frozen Pond arena's view: its ice shader and colours dress slick floors.
const FrozenPondView := preload("res://scripts/client/arena_views/frozen_pond.gd")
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

## One Plank, width (default PLANK_WIDTH) across (X) and length long (Z),
## centred, its top PLANK_LIFT over the fairway: four long boards with staggered joints, on
## battens underneath, with rope lashings every PLANK_LASH_STEP. Nothing is
## scaled: boards are cut and lashings spaced at fixed steps, so any length
## looks the same. No rails.
static func plank(length: float, width := PLANK_WIDTH) -> Node3D:
	var root := Node3D.new()
	root.name = "Plank"
	root.set_meta("height", 0.4)
	var m := _mats()
	var boards := 4
	var gap := 0.04
	var bw := (width - gap * (boards - 1)) / boards
	var tones: Array[Material] = [m["wood"], m["wood_light"], m["wood"], m["wood_light"]]
	var max_board := 2.6
	for b in boards:
		var x := -width * 0.5 + bw * 0.5 + b * (bw + gap)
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
		ModelKit.part(root, ModelKit.box(Vector3(width - 0.1, 0.1, 0.2)), m["wood_dark"], Vector3(0, -PLANK_THICK - 0.05, z))
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var band := ModelKit.box(Vector3(0.05, PLANK_THICK + 0.14, 0.05))
				ModelKit.part(root, band, m["rope"], Vector3(side * (width * 0.5 - 0.02), -PLANK_THICK * 0.5 - 0.05,
					z - 0.05 + k * 0.1))
				ModelKit.part(root, ModelKit.box(Vector3(0.36, 0.035, 0.05)), m["rope"],
					Vector3(side * (width * 0.5 - 0.17), 0.012, z - 0.05 + k * 0.1))
			_blob(root, m["rope"], Vector3(side * (width * 0.5 - 0.34), 0.03, z), Vector3.ONE * 0.12, 6)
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


# === Round 4: the rest of the course furniture ======================================
#
# Same rules as above: metres, y 0 the fairway's top, front -Z, every gameplay
# size an argument (defaults from docs/golf-fu-course.md and its sketch data),
# nothing needs a cut in the course mesh. States the view switches are named
# nodes (show/hide, move, turn or scale them) and lit materials are root metas.
#   rocket_strip(width, length)   "armed" / "spent" (show one), "flare" (shown
#                          for the firing moment); meta "fuse_mat", "arrow_mat".
#   gong_wall(path, spots, side)  a balustrade along path with gongs "gong_<i>" at spots (gong_spots())
#                          (pivot at the hang point; shiver about its rail
#                          axis, local X); meta "gong_mats" (one each).
#   balustrade(path) / hedge(path)  plain walls along path (look only; the sim
#                          wall is full height).
#   gong_gate(width)       "portcullis": position.y 0 shut, GATE_LIFT open;
#                          meta "glow_mat" (gold trim, lit while open).
#   gate_gong()            the gate's gong on a stand: "gong" swings about X; meta "gong_mat".
#   trap_lantern(colour, glyph) / lantern_rail(span, lantern) / lantern_exit(colour, glyph)
#                          the one-way backward trap: "carriage" slides along X
#                          (+-meta "travel") carrying the trap; the exit spot's "out".
#   teleport_lantern(colour, glyph)  "swirl" turns about Y inside the mouth;
#                          markers "mouth" (ball centre, entry/exit, -Z out),
#                          "streamer" (where the paper streamer ties); meta "glow_mat".
#   lacquer_floor(path, width)  a still ice floor (the sheen is the effect's).
#   rice_patch(size, seed, bowl)  a paste patch size.x by size.y, centred.
#   magnet_jade(radius)    "pearl" (bob/spin); a static reach ring and chevrons
#                          (the flowing rings are the effect's); meta "pearl_mat".
#   moving_cup(track)      "cup" slides along X (-track..track), the flag on it.
#   giant_abacus(half, beads, bead_r)  "bead_<i>" slide along X; "lamp_0/1" lanterns,
#                          lit by abacus_light_gaps(rod) while a ball fits.
#   temple_bell()          "bell" swings about X/Z at its hang point, "striker"
#                          swings about X; "boom_ring" (hidden: show and scale
#                          from 1 to BELL_RADIUS); meta "bell_mat".
const GATE_LIFT := 3.3
const GATE_CLEAR := 3.3
const LANTERN_MOUTH := 1.4
const LANTERN_COLOURS := {"gold": Color("e8b23a"), "blue": Color("3f8fd2"), "red": Color("d8452f"), "jade": Color("3fae86")}
const BELL_RADIUS := 10.0


## Frames along a path (as stream_channel uses them): [rights, distances].
static func _frames(path: Array[Vector3]) -> Array:
	var rights: Array[Vector3] = []
	var dist: Array[float] = []
	for i in path.size():
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		ahead.y = 0.0
		rights.append(ahead.normalized().cross(Vector3.UP))
		dist.append(0.0 if i == 0 else dist[i - 1] + path[i].distance_to(path[i - 1]))
	return [rights, dist]


## A point along a path at distance d (and its right), for placing posts and gongs.
static func _along(path: Array[Vector3], rights: Array[Vector3], dist: Array[float], d: float) -> Array:
	for i in path.size() - 1:
		if d <= dist[i + 1] or i == path.size() - 2:
			var t := clampf((d - dist[i]) / maxf(0.0001, dist[i + 1] - dist[i]), 0.0, 1.0)
			return [path[i].lerp(path[i + 1], t), rights[i].lerp(rights[i + 1], t).normalized()]
	return [path[0], rights[0]]


## A surface of revolution about Y: profile points (radius, height), from
## angle a0 to a1 (rad, measured from +X toward -Z, like rotation.y), segs
## steps round. shades: an optional vertex shade per profile edge (rib bands).
static func _lathe(st: SurfaceTool, profile: Array[Vector2], a0: float, a1: float, segs: int, shades: Array[float] = [],
		at := Vector3.ZERO) -> void:
	for k in segs:
		var u0 := lerpf(a0, a1, float(k) / segs)
		var u1 := lerpf(a0, a1, float(k + 1) / segs)
		var d0 := Vector3(cos(u0), 0, -sin(u0))
		var d1 := Vector3(cos(u1), 0, -sin(u1))
		for e in profile.size() - 1:
			var p := profile[e]
			var q := profile[e + 1]
			var slope := Vector2(q.y - p.y, -(q.x - p.x)).normalized()  # outward (r) and up (y) of the edge's normal
			var n0 := (d0 * slope.x + Vector3.UP * slope.y).normalized()
			var n1 := (d1 * slope.x + Vector3.UP * slope.y).normalized()
			var shade := shades[e] if e < shades.size() else 1.0
			var quad: Array = [[at + d0 * p.x + Vector3.UP * p.y, n0], [at + d1 * p.x + Vector3.UP * p.y, n1],
				[at + d1 * q.x + Vector3.UP * q.y, n1], [at + d0 * q.x + Vector3.UP * q.y, n0]]
			for idx: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(quad[idx][1])
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(quad[idx][0])


## A new SurfaceTool begun for triangles.
static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## A flat polygon (x, z) at height y facing up, fanned from its first point
## (convex outlines) or from a centre (star-shaped ones).
static func _flat_poly(st: SurfaceTool, pts: Array[Vector2], y: float, centre := Vector2.INF) -> void:
	var c := centre if centre != Vector2.INF else pts[0]
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.add_vertex(Vector3(c.x, y, c.y))
		st.add_vertex(Vector3(b.x, y, b.y))
		st.add_vertex(Vector3(a.x, y, a.y))


## A material that glows: base colour, glow colour, resting glow.
static func _glow(base: Color, glow: Color, energy := 0.0) -> StandardMaterial3D:
	var m := ModelKit.mat(base)
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = energy
	return m


## A see-through material (paper, breath, dust), unshaded by the bake.
static func _clear(c: Color, glow := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var m := ModelKit.mat(c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.rim_enabled = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
	return m


## A flat chevron (an arrow head) on the floor at y, pointing along -Z, w across.
static func _chevron(parent: Node3D, m: Material, at: Vector3, w: float, thick := 0.14, turn := 0.0) -> void:
	var holder := ModelKit.pivot(parent, at, Vector3(0, turn, 0))
	for side: float in [-1.0, 1.0]:
		var arm := ModelKit.part(holder, ModelKit.box(Vector3(w * 0.62, 0.02, thick)), m, Vector3(side * w * 0.25, 0, 0))
		arm.rotation.y = -side * 0.62


## A bronze gong: a disc of radius r facing -Z with a raised boss and rim, at
## the parent's origin (so the parent is its pivot).
static func _gong_disc(parent: Node3D, r: float, bronze: Material, dark: Material, centre: Vector3) -> void:
	var face := Vector3(PI / 2.0, 0, 0)
	ModelKit.part(parent, ModelKit.cyl(r, r, 0.08), bronze, centre, face)
	var rim := ModelKit.torus(r - 0.06, r + 0.02)
	ModelKit.part(parent, rim, bronze, centre, face)
	ModelKit.part(parent, ModelKit.torus(r * 0.42, r * 0.5), dark, centre + Vector3(0, 0, -0.045), face, Vector3(1, 0.4, 1))
	ModelKit.part(parent, ModelKit.sphere(r * 0.26), bronze, centre + Vector3(0, 0, -0.03), Vector3.ZERO, Vector3(1, 1, 0.45))


# --- 8. Rocket strip -----------------------------------------------------------------

## A rocket strip set into the fairway: a low lacquered tray width m across
## and length m long (boost toward -Z), laid with rows of red paper rockets in
## bamboo cradles, their gold noses to -Z, and gold chevrons painted between.
## "armed": the rockets, fuses lit through "fuse_mat". "spent": charred open
## tubes, scorch and paper curls (hidden; show it instead of "armed" while the
## strip re-arms). "flare": flame and sparks out of the tails (hidden; show it
## for the firing moment). "arrow_mat": the chevrons, to dim while spent.
static func rocket_strip(width := 1.8, length := 4.5) -> Node3D:
	var root := Node3D.new()
	root.name = "RocketStrip"
	root.set_meta("height", 0.4)
	var m := _mats()
	var fuse := _glow(Color("ffcf6a"), Color("ff9a2a"), 2.2)
	var arrow := _glow(GOLD, Color("ffc04a"), 0.6)
	root.set_meta("fuse_mat", fuse)
	root.set_meta("arrow_mat", arrow)
	var hw := width * 0.5
	var hl := length * 0.5
	# The tray: a dark floor and lacquered curbs, flush.
	ModelKit.part(root, ModelKit.box(Vector3(width, 0.04, length)), m["lacquer_dark"], Vector3(0, 0.02, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.14, 0.1, length + 0.14)), m["lacquer"], Vector3(side * (hw + 0.07), 0.05, 0))
		ModelKit.part(root, ModelKit.box(Vector3(width + 0.28, 0.1, 0.14)), m["lacquer"], Vector3(0, 0.05, side * (hl + 0.07)))
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			_blob(root, m["gold"], Vector3(cx * (hw + 0.07), 0.1, cz * (hl + 0.07)), Vector3.ONE * 0.14, 6)
	var across := maxi(2, int(width / 0.55))
	var rows := maxi(2, int(length / 1.5))
	var step_x := width / across
	var step_z := length / rows
	var armed := ModelKit.pivot(root, Vector3.ZERO)
	armed.name = "armed"
	var spent := ModelKit.pivot(root, Vector3.ZERO)
	spent.name = "spent"
	spent.visible = false
	var flare := ModelKit.pivot(root, Vector3.ZERO)
	flare.name = "flare"
	flare.visible = false
	var char_mat := ModelKit.mat(Color("2b2220"))
	var scorch := ModelKit.mat(Color("3a2a22"))
	var flame := _glow(Color("ffb347"), Color("ff7a1f"), 3.0)
	var spark := _glow(Color("fff1b0"), Color("ffd060"), 4.0)
	var tube_len := minf(1.05, step_z - 0.35)
	for r in rows:
		var z := -hl + step_z * (r + 0.5)
		# A chevron ahead of each row, on the tray floor.
		_chevron(root, arrow, Vector3(0, 0.045, z - step_z * 0.5 + 0.05), minf(width - 0.3, 1.2), 0.1)
		for c in across:
			var x := -hw + step_x * (c + 0.5)
			var at := Vector3(x, 0.2, z + 0.1)
			# Bamboo cradle: two little crossed sticks under each rocket.
			for e: float in [-0.3, 0.3]:
				ModelKit.part(root, ModelKit.box(Vector3(0.34, 0.12, 0.05)), m["bamboo"], Vector3(x, 0.09, at.z + e * tube_len))
			# Armed: a red tube banded in gold, a gold cone nose, fins, a lit fuse.
			_rod(armed, m["lacquer"], at, Vector3.FORWARD, 0.15, tube_len)
			for b: float in [-0.32, 0.0, 0.32]:
				(_rod(armed, m["gold"], at + Vector3(0, 0, b * tube_len), Vector3.FORWARD, 0.158, 0.05).mesh as CylinderMesh).radial_segments = 10
			var nose := ModelKit.part(armed, ModelKit.cyl(0.0, 0.15, 0.3), m["gold"], at + Vector3(0, 0, -tube_len * 0.5 - 0.15))
			nose.rotation.x = -PI / 2.0
			for f in 3:
				var a := TAU * f / 3.0 + PI / 2.0
				var fin := ModelKit.part(armed, ModelKit.box(Vector3(0.03, 0.12, 0.2)), m["lacquer_dark"],
					at + Vector3(cos(a) * 0.19, sin(a) * 0.19, tube_len * 0.5 - 0.08))
				fin.rotation.z = a - PI / 2.0
			_strand(armed, m["ink"], [at + Vector3(0, 0, tube_len * 0.5), at + Vector3(0.05, 0.08, tube_len * 0.5 + 0.16)] as Array[Vector3], 0.025, 0.02, 4)
			_blob(armed, fuse, at + Vector3(0.05, 0.1, tube_len * 0.5 + 0.18), Vector3.ONE * 0.11, 6)
			# Spent: a charred open tube, burst at the nose, scorch on the tray.
			_rod(spent, char_mat, at + Vector3(0, -0.02, 0.1), Vector3.FORWARD, 0.15, tube_len * 0.75)
			var burst := ModelKit.torus(0.09, 0.16)
			burst.rings = 10
			burst.ring_segments = 4
			ModelKit.facing(spent, burst, m["lacquer_dark"], at + Vector3(0, -0.02, -tube_len * 0.28), Vector3.FORWARD,
				Vector3.ONE, 0.0, true)
			_blob(spent, scorch, Vector3(x, 0.045, at.z - tube_len * 0.5 - 0.15), Vector3(0.36, 0.01, 0.64), 8)
			for k in 2:
				var curl := _blob(spent, m["lacquer"], at + Vector3((k - 0.5) * 0.3, -0.12, -tube_len * 0.5 - 0.2 + k * 0.25),
					Vector3(0.14, 0.04, 0.1), 6)
				curl.rotation.y = k * 1.3
			# Flare: flame cones out of the tails and a fan of sparks.
			var jet := ModelKit.part(flare, ModelKit.cyl(0.17, 0.0, 0.9), flame, at + Vector3(0, 0, tube_len * 0.5 + 0.45))
			jet.rotation.x = PI / 2.0
			for k in 3:
				var a := (k - 1) * 0.5
				_blob(flare, spark, at + Vector3(sin(a) * 0.5, 0.15 + k * 0.05, tube_len * 0.5 + 0.9), Vector3.ONE * 0.12, 6)
	return root


# --- 9. Walls along a path: balustrade, gong wall, hedge -------------------------------

## A stone balustrade along path (points on the fairway, in order), height m
## tall: square posts with lotus caps every post_step, a top rail and a base
## rail swept along the curve, and vase balusters between. Look only: the sim
## wall is full height. frost lays a white rime on the rail.
static func balustrade(path: Array[Vector3], height := 0.85, post_step := 2.0, frost := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Balustrade"
	root.set_meta("height", height)
	_balustrade_into(root, path, height, post_step, frost, [])
	return root


static func _balustrade_into(root: Node3D, path: Array[Vector3], height: float, post_step: float, frost: bool, skip: Array[float]) -> void:
	var m := _mats()
	var fr := _frames(path)
	var rights: Array[Vector3] = fr[0]
	var dist: Array[float] = fr[1]
	var total := dist[-1]
	var rail := _st()
	# The rails run in pieces, broken where a gong (skip) stands in the wall.
	var cuts: Array[float] = [0.0]
	for s in skip:
		cuts.append_array([s - 0.95, s + 0.95])
	cuts.append(total)
	for k in range(0, cuts.size(), 2):
		var piece: Array[Vector3] = []
		var steps := maxi(1, int((cuts[k + 1] - cuts[k]) / 0.4))
		for j in steps + 1:
			piece.append(_along(path, rights, dist, lerpf(cuts[k], cuts[k + 1], float(j) / steps))[0])
		var pf := _frames(piece)
		_sweep(rail, piece, pf[0], pf[1], [Vector2(-0.13, height - 0.12), Vector2(-0.13, height), Vector2(0.13, height),
			Vector2(0.13, height - 0.12)] as Array[Vector2], 1.0, false, 1.6)
		_sweep(rail, piece, pf[0], pf[1], [Vector2(-0.16, 0.0), Vector2(-0.16, 0.16), Vector2(0.16, 0.16), Vector2(0.16, 0.0)] as Array[Vector2],
			1.0, false, 1.6)
	var rail_mat := ModelKit.mat(STONE_LIGHT)
	rail_mat.vertex_color_use_as_albedo = true
	_add_mesh(root, "rails", rail, rail_mat)
	if frost:
		var rime := _st()
		_sweep(rime, path, rights, dist, [Vector2(-0.14, height + 0.005), Vector2(0.14, height + 0.005)] as Array[Vector2], 1.0, false)
		_add_mesh(root, "frost", rime, ModelKit.mat(Color("f4f8fb")))
	var posts := maxi(2, int(round(total / post_step)) + 1)
	for i in posts:
		var d := total * i / (posts - 1)
		var near := false
		for s in skip:
			near = near or absf(d - s) < 0.9
		if near:
			continue
		var at: Array = _along(path, rights, dist, d)
		var p: Vector3 = at[0]
		var r: Vector3 = at[1]
		var turn := atan2(-r.z, r.x)
		ModelKit.part(root, ModelKit.box(Vector3(0.3, height + 0.08, 0.3)), m["stone"], p + Vector3.UP * (height + 0.08) * 0.5, Vector3(0, turn, 0))
		var cap := ModelKit.cyl(0.08, 0.17, 0.16)
		cap.radial_segments = 8
		ModelKit.part(root, cap, m["stone_light"], p + Vector3.UP * (height + 0.16))
		ModelKit.part(root, ModelKit.sphere(0.09), m["stone_light"], p + Vector3.UP * (height + 0.27))
		if i < posts - 1:
			# Two vase balusters in each bay.
			for k: float in [0.33, 0.67]:
				var bd := total * (i + k) / (posts - 1)
				var gap := false
				for s in skip:
					gap = gap or absf(bd - s) < 0.95
				if gap:
					continue
				var b: Array = _along(path, rights, dist, bd)
				var vase := ModelKit.cyl(0.05, 0.09, height - 0.28)
				vase.radial_segments = 6
				ModelKit.part(root, vase, m["stone"], (b[0] as Vector3) + Vector3.UP * (0.16 + (height - 0.28) * 0.5))


## Where a gong wall's gongs go: spacing m apart, centred along path, as
## distances from its start. Pass them to gong_wall (and the simulation's
## gong Bumpers, so a bounce is where the gong is drawn).
static func gong_spots(path: Array[Vector3], spacing := 5.0) -> Array[float]:
	var dist: Array[float] = _frames(path)[1]
	var total := dist[-1]
	var count := maxi(1, int(floor(total / spacing)))
	var spots: Array[float] = []
	for i in count:
		spots.append(total * (i + 0.5) / count)
	return spots


## A gong wall: a balustrade along path with a bronze gong at each of spots
## (distances along path; gong_spots() gives an even spread), each hung in a
## red-lacquer frame set into the wall and facing the fairway
## (side: +1 the path's right, -1 its left). "gong_<i>" is each gong's pivot,
## at its hang point; turn rotation.x (about the wall) to shiver it; each has
## its own material in meta "gong_mats" so it can glow after a hit.
static func gong_wall(path: Array[Vector3], spots: Array[float], side := -1.0, height := 0.85) -> Node3D:
	var root := Node3D.new()
	root.name = "GongWall"
	root.set_meta("height", 2.2)
	var m := _mats()
	var fr := _frames(path)
	var rights: Array[Vector3] = fr[0]
	var dist: Array[float] = fr[1]
	_balustrade_into(root, path, height, 2.0, false, spots)
	var mats: Array[Material] = []
	root.set_meta("gong_mats", mats)
	var r := 0.72
	for i in spots.size():
		var at: Array = _along(path, rights, dist, spots[i])
		var p: Vector3 = at[0]
		var right: Vector3 = at[1]
		var into := right * side  # toward the fairway
		var frame := ModelKit.pivot(root, p, Vector3(0, atan2(into.x, into.z) + PI, 0))
		# Frame local: X along the wall, -Z out to the fairway.
		for sx: float in [-1.0, 1.0]:
			ModelKit.part(frame, ModelKit.box(Vector3(0.22, 2.0, 0.26)), m["lacquer"], Vector3(sx * (r + 0.2), 1.0, 0))
			ModelKit.part(frame, ModelKit.box(Vector3(0.32, 0.12, 0.34)), m["gold"], Vector3(sx * (r + 0.2), 2.03, 0))
		ModelKit.part(frame, ModelKit.box(Vector3(r * 2.0 + 0.9, 0.18, 0.3)), m["lacquer_dark"], Vector3(0, 2.0, 0))
		for sx: float in [-1.0, 1.0]:
			var tip := ModelKit.part(frame, ModelKit.cyl(0.0, 0.1, 0.3), m["lacquer_dark"], Vector3(sx * (r + 0.6), 2.12, 0))
			tip.rotation.z = -sx * 0.9
		var bronze := ModelKit.metal(Color("c08a3a"))
		bronze.emission_enabled = true
		bronze.emission = Color("ffbf55")
		bronze.emission_energy_multiplier = 0.0
		mats.append(bronze)
		var gong := ModelKit.pivot(frame, Vector3(0, 1.88, 0))
		gong.name = "gong_%d" % i
		for sx: float in [-1.0, 1.0]:
			ModelKit.limb(gong, m["rope"], Vector3(sx * 0.3, 0, 0), Vector3(sx * 0.32, -0.32, 0), 0.025)
		_gong_disc(gong, r, bronze, m["iron"], Vector3(0, -1.88 + 0.06 + r + 0.08, -0.02))
	return root


## A clipped hedge along path, height m tall and width m thick: a swept box of
## dark leaves with cloud-shaped puffs along its top and a few red camellias.
## Look only: the sim wall is full height. Keep it low so balls behind it show.
static func hedge(path: Array[Vector3], height := 1.0, width := 0.9, hedge_seed := 3) -> Node3D:
	var root := Node3D.new()
	root.name = "Hedge"
	root.set_meta("height", height)
	var rng := RandomNumberGenerator.new()
	rng.seed = hedge_seed
	var fr := _frames(path)
	var rights: Array[Vector3] = fr[0]
	var dist: Array[float] = fr[1]
	var hw := width * 0.5
	var body := _st()
	_sweep(body, path, rights, dist, [Vector2(-hw - 0.05, 0.0), Vector2(-hw, height * 0.8), Vector2(hw, height * 0.8),
		Vector2(hw + 0.05, 0.0)] as Array[Vector2], 1.0, false, 0.9)
	var leaf := ModelKit.mat(Color("3d6a34"))
	leaf.vertex_color_use_as_albedo = true
	_add_mesh(root, "body", body, leaf)
	var light := ModelKit.mat(Color("5a8a43"))
	var dark := ModelKit.mat(Color("345c2d"))
	var flower := ModelKit.mat(Color("d8443a"))
	var d := 0.0
	var n := 0
	while d < dist[-1]:
		var at: Array = _along(path, rights, dist, d)
		var p: Vector3 = at[0]
		var right: Vector3 = at[1]
		var s := rng.randf_range(0.85, 1.15)
		_blob(root, light if n % 2 == 0 else dark, p + Vector3.UP * height * 0.8 + right * rng.randf_range(-0.1, 0.1),
			Vector3(width * 1.15, height * 0.45, 1.1) * s, 10)
		if n % 3 == 1:
			_blob(root, flower, p + Vector3.UP * (height * 0.95) + right * (hw * 0.7 * (1 if n % 2 else -1)), Vector3.ONE * 0.16, 6)
		d += 0.8
		n += 1
	return root


# --- 10. Gong gate and its gong -------------------------------------------------------

## The gong gate at a gate bridge's start, width m between its pillars: two
## red-lacquer pillars on stone feet under a beam with upturned ends and a
## gold plaque (no roof, so the camera sees the gate), and the portcullis ("portcullis"), a lacquered grid with iron
## spikes along its foot. position.y 0 is shut (spikes on the deck),
## GATE_LIFT is open (tucked up to the beam, GATE_CLEAR clear under it, over
## the tallest fighter). "glow_mat": the gold trim, to light while open and
## pulse in the last seconds.
static func gong_gate(width := 2.6) -> Node3D:
	var root := Node3D.new()
	root.name = "GongGate"
	root.set_meta("height", 6.0)
	var m := _mats()
	var trim := _glow(GOLD, Color("ffcf5a"), 0.0)
	root.set_meta("glow_mat", trim)
	var hw := width * 0.5
	var px := hw + 0.3
	var tall := 1.7  # the portcullis
	var top := GATE_LIFT + tall + 0.1  # under the beam, open
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.75, 0.35, 0.75)), m["stone"], Vector3(side * px, 0.175, 0))
		ModelKit.part(root, ModelKit.cyl(0.22, 0.24, top + 0.3), m["lacquer"], Vector3(side * px, (top + 0.3) * 0.5, 0))
		for y: float in [0.5, top - 0.3]:
			ModelKit.part(root, ModelKit.torus(0.22, 0.29), trim, Vector3(side * px, y, 0))
		# The groove the portcullis runs in.
		ModelKit.part(root, ModelKit.box(Vector3(0.1, top, 0.18)), m["lacquer_dark"], Vector3(side * (hw + 0.06), top * 0.5, 0))
		ModelKit.part(root, ModelKit.sphere(0.16), trim, Vector3(side * px, top + 0.95, 0))
	# The beam: two lacquered beams with upturned gold-tipped ends and a gold plaque.
	ModelKit.part(root, ModelKit.box(Vector3(width + 1.0, 0.26, 0.4)), m["lacquer"], Vector3(0, top + 0.1, 0))
	ModelKit.part(root, ModelKit.box(Vector3(width + 2.0, 0.24, 0.5)), m["lacquer_dark"], Vector3(0, top + 0.72, 0))
	for side: float in [-1.0, 1.0]:
		var eave := ModelKit.part(root, ModelKit.cyl(0.0, 0.13, 0.5), trim, Vector3(side * (width * 0.5 + 1.05), top + 0.85, 0))
		eave.rotation.z = -side * 0.9
	ModelKit.part(root, ModelKit.box(Vector3(0.9, 0.5, 0.1)), trim, Vector3(0, top + 0.42, -0.02))
	ModelKit.part(root, ModelKit.box(Vector3(0.7, 0.34, 0.12)), m["lacquer_dark"], Vector3(0, top + 0.42, -0.03))
	# The portcullis: a lacquered grid, spikes down, a gold band across.
	var gate := ModelKit.pivot(root, Vector3.ZERO)
	gate.name = "portcullis"
	var bars := maxi(4, int(width / 0.4))
	for i in bars + 1:
		var x := lerpf(-hw + 0.02, hw - 0.02, float(i) / bars)
		ModelKit.part(gate, ModelKit.box(Vector3(0.09, tall - 0.2, 0.1)), m["wood_dark"], Vector3(x, 0.2 + (tall - 0.2) * 0.5, 0))
		var spike := ModelKit.part(gate, ModelKit.cyl(0.05, 0.0, 0.22), m["iron"], Vector3(x, 0.11, 0))
		spike.rotation.x = PI
	for y: float in [0.55, 1.1, tall - 0.08]:
		ModelKit.part(gate, ModelKit.box(Vector3(width - 0.02, 0.1, 0.14)), m["lacquer"], Vector3(0, y, 0))
	ModelKit.part(gate, ModelKit.box(Vector3(width - 0.1, 0.06, 0.16)), trim, Vector3(0, 1.1, 0))
	return root


## The gate's gong beside the path, facing -Z (struck from the front): a
## bronze gong 0.85 m across the radius on a red-lacquer stand, its face low
## enough for a rolling ball, and a padded mallet hung on the post. "gong":
## its pivot at the hang point, swing it about X. "gong_mat" glows when struck.
static func gate_gong() -> Node3D:
	var root := Node3D.new()
	root.name = "GateGong"
	root.set_meta("height", 2.8)
	var m := _mats()
	var bronze := ModelKit.metal(Color("c9923e"))
	bronze.emission_enabled = true
	bronze.emission = Color("ffc65a")
	bronze.emission_energy_multiplier = 0.0
	root.set_meta("gong_mat", bronze)
	var r := 0.85
	var hang := 2.3
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.6, 0.25, 0.7)), m["stone"], Vector3(side * (r + 0.3), 0.125, 0))
		ModelKit.part(root, ModelKit.cyl(0.12, 0.14, hang + 0.3), m["lacquer"], Vector3(side * (r + 0.3), (hang + 0.3) * 0.5, 0))
		var foot := ModelKit.part(root, ModelKit.cyl(0.07, 0.09, 0.9), m["lacquer_dark"], Vector3(side * (r + 0.3), 0.35, 0.3))
		foot.rotation.x = 0.8
	ModelKit.part(root, ModelKit.cyl(0.11, 0.11, r * 2.0 + 1.1), m["lacquer_dark"], Vector3(0, hang + 0.25, 0), Vector3(0, 0, PI / 2.0))
	for side: float in [-1.0, 1.0]:
		var curl := ModelKit.part(root, ModelKit.torus(0.08, 0.17), m["gold"], Vector3(side * (r + 0.85), hang + 0.3, 0))
		curl.rotation.x = PI / 2.0
	var gong := ModelKit.pivot(root, Vector3(0, hang + 0.2, 0))
	gong.name = "gong"
	for side: float in [-1.0, 1.0]:
		ModelKit.limb(gong, m["rope"], Vector3(side * 0.35, 0, 0), Vector3(side * 0.4, -0.38, 0), 0.03)
	_gong_disc(gong, r, bronze, m["iron"], Vector3(0, -0.4 - r, 0))
	# The mallet on the right post.
	var mallet := ModelKit.pivot(root, Vector3(r + 0.3, 1.5, -0.2))
	ModelKit.limb(mallet, m["wood"], Vector3.ZERO, Vector3(0, -0.75, 0), 0.04)
	_blob(mallet, m["cream"], Vector3(0, -0.85, 0), Vector3(0.24, 0.24, 0.24), 8)
	ModelKit.part(mallet, ModelKit.torus(0.1, 0.14), m["lacquer"], Vector3(0, -0.85, 0))
	return root


# --- 11. Teleport lantern ---------------------------------------------------------------

## The paper lantern's radius at height y (a round-bellied festival lantern).
static func _lantern_r(y: float) -> float:
	var t := clampf((y - 0.12) / 2.5, 0.0, 1.0)
	return lerpf(1.02, 0.72, t) + sin(t * PI) * 0.34


## One teleport lantern (a pair share a colour and a glyph): a big round paper
## lantern standing on the fairway with a doorway LANTERN_MOUTH m wide cut in
## its front (-Z) down to the floor, where a ball rolls in (or out, on its
## twin). The paper glows in its colour ("glow_mat"); the glyph ("sun" or
## "wave") is painted large on its back (+Z, toward the camera) and on its
## top cap. Inside, "swirl" is a coloured whirl on the floor to turn about Y.
## Markers: "mouth" at the ball's centre in the doorway (-Z out), and
## "streamer" on the finial, where the paper streamer to the twin ties.
static func teleport_lantern(colour := "gold", glyph := "sun") -> Node3D:
	var root := Node3D.new()
	root.name = "TeleportLantern"
	root.set_meta("height", 3.4)
	var m := _mats()
	var col: Color = LANTERN_COLOURS.get(colour, LANTERN_COLOURS["gold"])
	var paper := ModelKit.mat(col.lightened(0.12))
	paper.emission_enabled = true
	paper.emission = col
	paper.emission_energy_multiplier = 0.45
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.vertex_color_use_as_albedo = true
	root.set_meta("glow_mat", paper)
	var door_top := 1.62
	var top := 2.62
	# The doorway's half-angle: wide enough for LANTERN_MOUTH at its narrowest (the foot).
	var gap := asin(clampf((LANTERN_MOUTH * 0.5 + 0.08) / _lantern_r(0.12), 0.0, 1.0))
	var front := PI / 2.0  # -Z
	var lower: Array[Vector2] = []
	var upper: Array[Vector2] = []
	var lower_shade: Array[float] = []
	var upper_shade: Array[float] = []
	var y := 0.12
	while y < top - 0.001:
		var y2 := minf(y + 0.16, top)
		var pts := lower if y < door_top - 0.001 else upper
		var sh := lower_shade if y < door_top - 0.001 else upper_shade
		if pts.is_empty():
			pts.append(Vector2(_lantern_r(y), y))
		pts.append(Vector2(_lantern_r(y2), y2))
		# A dark rib band at every other step.
		sh.append(0.55 if int(round(y / 0.16)) % 3 == 0 else 1.0)
		y = y2
	var body := _st()
	_lathe(body, lower, front + gap, front - gap + TAU, 26, lower_shade)
	_lathe(body, upper, 0.0, TAU, 30, upper_shade)
	_add_mesh(root, "paper", body, paper)
	# Lacquer rims: the foot ring (cut for the door), the top cap and a finial.
	var rims := _st()
	var foot: Array[Vector2] = [Vector2(_lantern_r(0.12) + 0.07, 0.0), Vector2(_lantern_r(0.12) + 0.07, 0.16),
		Vector2(_lantern_r(0.12) - 0.05, 0.16)]
	_lathe(rims, foot, front + gap, front - gap + TAU, 26)
	_add_mesh(root, "rims", rims, ModelKit.mat(LACQUER_DARK))
	ModelKit.part(root, ModelKit.cyl(0.62, 0.8, 0.24), m["lacquer_dark"], Vector3.UP * (top + 0.1))
	ModelKit.part(root, ModelKit.torus(0.74, 0.84), m["gold"], Vector3.UP * (top + 0.02))
	ModelKit.part(root, ModelKit.cyl(0.12, 0.2, 0.3), m["lacquer_dark"], Vector3.UP * (top + 0.36))
	ModelKit.part(root, ModelKit.sphere(0.13), m["gold"], Vector3.UP * (top + 0.6))
	var streamer := ModelKit.pivot(root, Vector3.UP * (top + 0.72))
	streamer.name = "streamer"
	# The doorway's frame: lacquer posts up the cut edges, an arched lintel over.
	var arch: Array[Vector3] = []
	for k in 9:
		var a := front - gap + 2.0 * gap * k / 8.0
		var rr := _lantern_r(door_top)
		arch.append(Vector3(cos(a) * rr, door_top + sin(k / 8.0 * PI) * 0.12, -sin(a) * rr))
	_strand(root, m["lacquer"], arch, 0.09, 0.09, 8)
	for side: float in [-1.0, 1.0]:
		var a := front + side * gap
		var post: Array[Vector3] = []
		var yy := 0.12
		while yy <= door_top + 0.01:
			post.append(Vector3(cos(a) * _lantern_r(yy), yy, -sin(a) * _lantern_r(yy)))
			yy += 0.3
		_strand(root, m["lacquer"], post, 0.09, 0.09, 8)
		# A tassel hanging off each side.
		var at := Vector3(side * (_lantern_r(1.3) + 0.08), 1.9, 0.0)
		ModelKit.part(root, ModelKit.sphere(0.08), m["gold"], at)
		ModelKit.part(root, ModelKit.cyl(0.02, 0.09, 0.45), m["lacquer"], at + Vector3.DOWN * 0.3)
	# The inside: a dark floor with the whirl, and a glow up from it.
	var inner := ModelKit.flat(col.darkened(0.75))
	ModelKit.part(root, ModelKit.cyl(_lantern_r(0.12) - 0.04, _lantern_r(0.12) - 0.04, 0.02), inner, Vector3.UP * 0.01)
	var swirl := ModelKit.pivot(root, Vector3.UP * 0.03)
	swirl.name = "swirl"
	var whirl := _glow(col.lightened(0.3), col, 1.6)
	for k in 3:
		var pts: Array[Vector3] = []
		for j in 7:
			var u := j / 6.0
			var a := TAU * k / 3.0 + u * 2.6
			pts.append(Vector3(cos(a), 0.0, sin(a)) * lerpf(0.12, 0.8, u))
		_strand(swirl, whirl, pts, 0.03, 0.09, 6)
	# The glyph, on the back (+Z) and on the top cap.
	_lantern_glyph(root, glyph, Vector3(0, 1.3, _lantern_r(1.3) + 0.03), Vector3.BACK, 0.62, m)
	_lantern_glyph(root, glyph, Vector3(0, top + 0.225, 0), Vector3.UP, 0.42, m)
	var mouth := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS, -_lantern_r(0.65) + 0.1))
	mouth.name = "mouth"
	return root


## A one-way backward trap lantern: the teleport lantern (same colour and
## glyph per pair, doorway to -Z) turned menacing: cream fangs hang from the
## door's arch, slanted ink brows over two glowing slit eyes on the paper
## above it, and a ragged ink jaw line under the eyes. A ball rolling into the
## doorway is sent back down the hole to its exit spot (lantern_exit). Same
## nodes and markers as teleport_lantern ("swirl", "mouth", "streamer",
## "glow_mat"), plus "eye_mat" (the eyes, to flare as it swallows a ball).
static func trap_lantern(colour := "gold", glyph := "sun") -> Node3D:
	var root := teleport_lantern(colour, glyph)
	root.name = "TrapLantern"
	var m := _mats()
	var eye := _glow(Color("fff2c0"), Color("ffcf40"), 1.2)
	root.set_meta("eye_mat", eye)
	var ink := m["ink"] as Material
	var front := PI / 2.0
	var door_top := 1.62
	var gap := asin(clampf((LANTERN_MOUTH * 0.5 + 0.08) / _lantern_r(0.12), 0.0, 1.0))
	# Fangs under the arch, the two outer ones long.
	for k in 6:
		var a := front - gap * 0.85 + 2.0 * gap * 0.85 * k / 5.0
		var rr := _lantern_r(door_top) - 0.02
		var long := k == 0 or k == 5
		var tall := 0.42 if long else 0.24
		var at := Vector3(cos(a) * rr, door_top - tall * 0.5 + sin(float(k) / 5.0 * PI) * 0.1, -sin(a) * rr)
		var fang := ModelKit.part(root, ModelKit.cyl(0.0, 0.1 if long else 0.07, tall), m["cream"], at, Vector3(PI, 0, 0))
		fang.mesh.set("radial_segments", 6)
	# Eyes and brows on the paper above the door.
	for side: float in [-1.0, 1.0]:
		var a := front + side * 0.36
		var y := 2.12
		var rr := _lantern_r(y)
		var n := Vector3(cos(a), 0.15, -sin(a)).normalized()
		var at := Vector3(cos(a) * rr, y, -sin(a) * rr)
		ModelKit.facing(root, ModelKit.sphere(0.2), ink, at, n, Vector3(1.5, 0.75, 0.25))
		ModelKit.facing(root, ModelKit.sphere(0.13), eye, at + n * 0.04, n, Vector3(1.5, 0.45, 0.3))
		var inner := Vector3(cos(front + side * 0.1) * _lantern_r(y + 0.2), y + 0.2, -sin(front + side * 0.1) * _lantern_r(y + 0.2))
		var outer := Vector3(cos(front + side * 0.62) * _lantern_r(y + 0.36), y + 0.36, -sin(front + side * 0.62) * _lantern_r(y + 0.36))
		ModelKit.limb(root, ink, inner + n * 0.03, outer + n * 0.03, 0.06)
	return root


## The rail a trap lantern rides across the fairway: a flush groove along X
## from -span/2 to +span/2 (brass edges, so balls roll over it), two red
## lacquer poles past its ends and a taut wire between their tops, with
## "carriage" (a little wooden trolley on the wire) to slide along X within
## +-span/2 (meta "travel"). A lantern under the carriage rides with it: pass
## one (trap_lantern) as lantern, or add your own child to "carriage". By
## default the lantern's doorway faces +Z, down the hole toward the camera,
## where the balls come from.
static func lantern_rail(span := 8.0, lantern: Node3D = null, door_toward := Vector3.BACK) -> Node3D:
	var root := Node3D.new()
	root.name = "LanternRail"
	root.set_meta("height", 4.2)
	root.set_meta("travel", span * 0.5)
	var m := _mats()
	var wire_y := 3.78
	var pole_x := span * 0.5 + 1.6
	# The groove, flush with the fairway.
	ModelKit.part(root, ModelKit.box(Vector3(span + 2.4, 0.02, 0.6)), m["stone_dark"], Vector3(0, 0.01, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(span + 2.4, 0.025, 0.07)), m["gold"], Vector3(0, 0.012, side * 0.33))
	for k in int(span) + 1:
		ModelKit.part(root, ModelKit.box(Vector3(0.05, 0.03, 0.4)), m["cream"], Vector3(-span * 0.5 + k * span / int(span), 0.015, 0))
	# The poles and the wire.
	for side: float in [-1.0, 1.0]:
		var x := side * pole_x
		ModelKit.part(root, ModelKit.box(Vector3(0.7, 0.3, 0.7)), m["stone"], Vector3(x, 0.15, 0))
		var pole := ModelKit.cyl(0.13, 0.16, wire_y + 0.3)
		pole.radial_segments = 8
		ModelKit.part(root, pole, m["lacquer"], Vector3(x, (wire_y + 0.3) * 0.5, 0))
		ModelKit.part(root, ModelKit.box(Vector3(0.5, 0.14, 0.5)), m["gold"], Vector3(x, wire_y + 0.36, 0))
		ModelKit.part(root, ModelKit.sphere(0.14), m["gold"], Vector3(x, wire_y + 0.55, 0))
		# A stop on the wire at the end of the travel, and a guy rope.
		ModelKit.part(root, ModelKit.cyl(0.1, 0.1, 0.18), m["lacquer_dark"], Vector3(side * (span * 0.5 + 0.55), wire_y, 0),
			Vector3(0, 0, PI / 2.0))
		ModelKit.limb(root, m["rope"], Vector3(x, wire_y, 0), Vector3(x + side * 1.1, 0.05, 0), 0.025)
	_rod(root, m["iron"], Vector3(0, wire_y, 0), Vector3.RIGHT, 0.035, pole_x * 2.0)
	# The carriage: a trolley on two wheels, hangers down to the lantern's finial.
	var carriage := ModelKit.pivot(root, Vector3.ZERO)
	carriage.name = "carriage"
	ModelKit.part(carriage, ModelKit.box(Vector3(0.9, 0.22, 0.26)), m["wood_dark"], Vector3(0, wire_y - 0.2, 0))
	for side: float in [-1.0, 1.0]:
		var wheel := ModelKit.cyl(0.11, 0.11, 0.08)
		wheel.radial_segments = 10
		ModelKit.part(carriage, wheel, m["gold"], Vector3(side * 0.3, wire_y + 0.05, 0), Vector3(PI / 2.0, 0, 0))
		ModelKit.limb(carriage, m["rope"], Vector3(side * 0.3, wire_y - 0.3, 0), Vector3(0, 3.42, 0), 0.025)
	if lantern != null:
		lantern.rotation.y = atan2(-door_toward.x, -door_toward.z)
		carriage.add_child(lantern)
	return root


## The exit spot of a one-way lantern pair, further back up the hole: calm
## where the trap is menacing. A low round stone pad on the fairway inlaid
## with a ring in the pair's colour and its glyph, and a small hanging
## lantern on a short crook post beside it. "out": the ball's centre where it
## comes out (heading -Z of this node; turn the node to aim it). "glow_mat":
## the ring and small lantern, to flash as a ball pops out.
static func lantern_exit(colour := "gold", glyph := "sun") -> Node3D:
	var root := Node3D.new()
	root.name = "LanternExit"
	root.set_meta("height", 2.3)
	var m := _mats()
	var col: Color = LANTERN_COLOURS.get(colour, LANTERN_COLOURS["gold"])
	var glow := _glow(col.lightened(0.15), col, 0.5)
	root.set_meta("glow_mat", glow)
	var pad := ModelKit.cyl(1.25, 1.35, 0.06)
	pad.radial_segments = 24
	ModelKit.part(root, pad, m["stone_light"], Vector3.UP * 0.03)
	var ring := ModelKit.torus(1.0, 1.18)
	ring.rings = 32
	ring.ring_segments = 4
	ModelKit.part(root, ring, glow, Vector3.UP * 0.065, Vector3.ZERO, Vector3(1, 0.1, 1))
	_lantern_glyph(root, glyph, Vector3.UP * 0.075, Vector3.UP, 0.55, m)
	# An arrow of three short dashes showing the way out (-Z).
	for k in 3:
		ModelKit.part(root, ModelKit.box(Vector3(0.12, 0.02, 0.22)), glow, Vector3(0, 0.07, -1.45 - k * 0.38))
	# The crook post with a small paper lantern.
	var px := 1.6
	ModelKit.part(root, ModelKit.box(Vector3(0.36, 0.2, 0.36)), m["stone"], Vector3(px, 0.1, 0.2))
	ModelKit.part(root, ModelKit.box(Vector3(0.12, 2.1, 0.12)), m["wood_dark"], Vector3(px, 1.15, 0.2))
	ModelKit.part(root, ModelKit.box(Vector3(0.6, 0.1, 0.1)), m["wood_dark"], Vector3(px - 0.25, 2.15, 0.2))
	ModelKit.limb(root, m["rope"], Vector3(px - 0.5, 2.12, 0.2), Vector3(px - 0.5, 1.85, 0.2), 0.02)
	_blob(root, glow, Vector3(px - 0.5, 1.58, 0.2), Vector3(0.48, 0.56, 0.48), 10)
	for e: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.cyl(0.13, 0.13, 0.06), m["lacquer_dark"], Vector3(px - 0.5, 1.58 + e * 0.29, 0.2))
	var out := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS, 0))
	out.name = "out"
	return root


## A lantern's glyph facing n at at, size r: "sun" (a disc with rays) or
## "wave" (three crests).
static func _lantern_glyph(root: Node3D, glyph: String, at: Vector3, n: Vector3, r: float, m: Dictionary) -> void:
	var holder := ModelKit.pivot(root, at)
	holder.basis = ModelKit.facing_basis(n)
	# Local: -Z is out of the face, X across, Y up the face.
	var ink := ModelKit.mat(Color("2a1c16"))
	if glyph == "wave":
		# Seigaiha: rows of overlapping wave scallops, ink on white.
		var white := ModelKit.mat(Color("f6f1e4"))
		ModelKit.part(holder, ModelKit.cyl(r * 0.95, r * 0.95, 0.03), white, Vector3(0, 0, 0.01), Vector3(PI / 2.0, 0, 0))
		var rows: Array = [[-r * 0.45, [-r * 0.52, 0.0, r * 0.52]], [r * 0.05, [-r * 0.26, r * 0.26]], [r * 0.5, [0.0]]]
		for row: Array in rows:
			for cx: float in row[1]:
				for ring: float in [0.3, 0.17]:
					var pts: Array[Vector3] = []
					for j in 6:
						var a := PI * j / 5.0
						pts.append(Vector3(cx + cos(a) * r * ring, float(row[0]) + sin(a) * r * ring, -0.01))
					_strand(holder, ink, pts, r * 0.045, r * 0.045, 4)
	else:
		ModelKit.part(holder, ModelKit.cyl(r * 0.45, r * 0.45, 0.04), m["lacquer"], Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		ModelKit.part(holder, ModelKit.torus(r * 0.5, r * 0.58), ink, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
		for k in 8:
			var a := TAU * k / 8.0
			var ray := ModelKit.part(holder, ModelKit.box(Vector3(r * 0.1, r * 0.3, 0.04)), ink, Vector3(cos(a), sin(a), 0) * r * 0.82)
			ray.rotation.z = a - PI / 2.0


# --- 12. Lacquer floor and sticky rice ---------------------------------------------------

## A slick floor (the lacquer gimmick: balls run far, fighters skid) along
## path, width m across, just over the fairway: drawn as the Frozen Pond's
## ice (its shader, with depth, trapped bubbles, old cracks and skate
## scratches) so it reads at once as slippery, edged in a white frost border
## with a pale blue line in from it. A still floor: the moving sheen belongs
## to the effect (LacquerFx).
static func lacquer_floor(path: Array[Vector3], width := 6.0) -> Node3D:
	var root := Node3D.new()
	root.name = "IceFloor"
	root.set_meta("height", 0.1)
	var fr := _frames(path)
	var rights: Array[Vector3] = fr[0]
	var dist: Array[float] = fr[1]
	var hw := width * 0.5
	var ice := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = FrozenPondView.ICE_SHADER
	ice.shader = shader
	ice.set_shader_parameter("ice", FrozenPondView.ICE)
	ice.set_shader_parameter("deep", FrozenPondView.ICE.lerp(FrozenPondView.ICE_DEEP, 0.55))
	# The pond's depth and edge frost are measured from its centre; a strip
	# has none, so this keeps the whole strip one even depth, no frost.
	ice.set_shader_parameter("pond_radius", 100000.0)
	var top := _st()
	_sweep(top, path, rights, dist, [Vector2(-hw + 0.25, 0.012), Vector2(hw - 0.25, 0.012)] as Array[Vector2], width * 2.2, true)
	_add_mesh(root, "ice", top, ice)
	var border := _st()
	for side: float in [-1.0, 1.0]:
		var edge: Array[Vector2] = [Vector2(side * (hw - 0.25), 0.012), Vector2(side * hw, 0.012)]
		if side < 0.0:
			edge.reverse()
		_sweep(border, path, rights, dist, edge, 1.0, false)
	_add_mesh(root, "border", border, ModelKit.mat(Color("eef6fb")))
	var inlay := _st()
	for side: float in [-1.0, 1.0]:
		var line: Array[Vector2] = [Vector2(side * (hw - 0.17), 0.016), Vector2(side * (hw - 0.11), 0.016)]
		if side < 0.0:
			line.reverse()
		_sweep(inlay, path, rights, dist, line, 1.0, false)
	_add_mesh(root, "inlay", inlay, ModelKit.mat(Color("9fd0ea")))
	return root


## A sticky rice patch size.x across by size.y along, centred: a lumpy white
## paste outline lying just over the fairway, glossy lumps and loose grains,
## and (bowl) a tipped-over porcelain bowl with chopsticks on its edge.
static func rice_patch(size := Vector2(3.4, 6.0), patch_seed := 4, bowl := true) -> Node3D:
	var root := Node3D.new()
	root.name = "RicePatch"
	root.set_meta("height", 0.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = patch_seed
	var m := _mats()
	var paste := ModelKit.mat(Color("f3eee0"))
	paste.roughness = 0.4
	paste.cull_mode = BaseMaterial3D.CULL_DISABLED
	var n := 36
	var rim: Array[Vector2] = []
	var mid: Array[Vector2] = []
	for i in n:
		var a := TAU * i / n
		var c := cos(a)
		var s := sin(a)
		# A rounded rectangle (superellipse) with a wobbly edge.
		var k := pow(pow(absf(c), 4.0) + pow(absf(s), 4.0), -0.25)
		var wob := 1.0 + rng.randf_range(-0.06, 0.06) + 0.05 * sin(a * 5.0 + patch_seed)
		var p := Vector2(c * size.x * 0.5, s * size.y * 0.5) * k * wob
		rim.append(p)
		mid.append(p * 0.82)
	var st := _st()
	# The edge: a soft bevel from the rim (on the fairway) up to the plateau.
	for i in n:
		var a := rim[i]
		var b := rim[(i + 1) % n]
		var c := mid[(i + 1) % n]
		var d := mid[i]
		var nrm := Vector3(a.x + b.x, 0.6, a.y + b.y).normalized()
		for v: Vector3 in [Vector3(a.x, 0.01, a.y), Vector3(c.x, 0.06, c.y), Vector3(b.x, 0.01, b.y),
				Vector3(a.x, 0.01, a.y), Vector3(d.x, 0.06, d.y), Vector3(c.x, 0.06, c.y)]:
			st.set_normal(nrm)
			st.set_color(Color.WHITE)
			st.add_vertex(v)
	_flat_poly(st, mid, 0.06, Vector2.ZERO)
	_add_mesh(root, "paste", st, paste)
	var grain := ModelKit.mat(Color("fffdf6"))
	var lumps := maxi(3, int(size.x * size.y / 4.0))
	for i in lumps:
		var p := Vector2(rng.randf_range(-0.35, 0.35) * size.x, rng.randf_range(-0.35, 0.35) * size.y)
		_blob(root, paste, Vector3(p.x, 0.06, p.y), Vector3(rng.randf_range(0.5, 0.9), 0.16, rng.randf_range(0.5, 0.9)), 10)
	var grains := int(size.x * size.y * 2.0)
	for i in grains:
		var p := Vector2(rng.randf_range(-0.5, 0.5) * size.x * 1.05, rng.randf_range(-0.5, 0.5) * size.y * 1.05)
		var g := _blob(root, grain, Vector3(p.x, 0.07, p.y), Vector3(0.05, 0.035, 0.1), 5)
		g.rotation.y = rng.randf() * TAU
	if bowl:
		var corner := Vector3(size.x * 0.32, 0.0, -size.y * 0.34)
		var porcelain := ModelKit.mat(Color("f4f3ee"))
		var blue := ModelKit.mat(Color("2f5aa0"))
		var cup := SphereMesh.new()
		cup.radius = 0.42
		cup.height = 0.42
		cup.is_hemisphere = true
		cup.radial_segments = 16
		cup.rings = 5
		var tipped := ModelKit.pivot(root, corner + Vector3(0, 0.3, 0), Vector3(0, 0.6, -1.35))
		porcelain.cull_mode = BaseMaterial3D.CULL_DISABLED
		ModelKit.part(tipped, cup, porcelain, Vector3.ZERO, Vector3(PI, 0, 0))
		ModelKit.part(tipped, ModelKit.torus(0.39, 0.44), blue, Vector3.ZERO)
		ModelKit.part(tipped, ModelKit.torus(0.2, 0.25), blue, Vector3(0, -0.33, 0))
		for k in 2:
			var a := 0.4 + k * 0.25
			_rod(root, m["wood_dark"], corner + Vector3(-0.55 + k * 0.1, 0.1, 0.5 + k * 0.08), Vector3(cos(a), 0.0, sin(a)), 0.025, 1.1)
	return root


# --- 13. Magnet jade -------------------------------------------------------------------

## The magnet jade: a jade bi disc standing on a carved stone drum (the
## radius 0.7 m Bumper), tipped back so the camera sees its face, a glowing
## pearl in its hole ("pearl") and a red cord knot. On the floor, static
## paint: a jade ring at radius m (the pull's reach) with inward chevrons.
## The flowing rings belong to the effect. "pearl_mat" glows (raise it while
## a ball is caught).
static func magnet_jade(radius := 4.5) -> Node3D:
	var root := Node3D.new()
	root.name = "MagnetJade"
	root.set_meta("height", 2.4)
	var m := _mats()
	var jade := ModelKit.mat(Color("5fb592"))
	jade.roughness = 0.25
	var jade_dark := ModelKit.mat(Color("2f7a5e"))
	var pearl_mat := _glow(Color("d9f5e6"), Color("7ff0c0"), 1.4)
	root.set_meta("pearl_mat", pearl_mat)
	var paint := ModelKit.mat(Color("7fc9a8"))
	var drum := ModelKit.cyl(0.62, 0.7, 0.42)
	drum.radial_segments = 8
	ModelKit.part(root, drum, m["stone"], Vector3.UP * 0.21)
	ModelKit.part(root, ModelKit.torus(0.6, 0.7), m["lacquer"], Vector3.UP * 0.42)
	var lotus := ModelKit.cyl(0.5, 0.35, 0.16)
	lotus.radial_segments = 8
	ModelKit.part(root, lotus, m["stone_light"], Vector3.UP * 0.5)
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		var petal := _blob(root, m["stone_light"], Vector3(cos(a) * 0.48, 0.52, sin(a) * 0.48), Vector3(0.3, 0.1, 0.18), 6)
		petal.rotation.y = -a
	# The bi disc, tilted back toward the camera (+Z, up).
	var charm := ModelKit.pivot(root, Vector3.UP * 1.35, Vector3(-0.55, 0, 0))
	var bi := ModelKit.torus(0.26, 0.78)
	bi.rings = 28
	ModelKit.part(charm, bi, jade, Vector3.ZERO, Vector3(PI / 2.0, 0, 0), Vector3(1, 0.32, 1))
	ModelKit.part(charm, ModelKit.torus(0.62, 0.7), jade_dark, Vector3(0, 0, -0.035), Vector3(PI / 2.0, 0, 0), Vector3(1, 0.4, 1))
	ModelKit.part(charm, ModelKit.torus(0.62, 0.7), jade_dark, Vector3(0, 0, 0.035), Vector3(PI / 2.0, 0, 0), Vector3(1, 0.4, 1))
	for k in 12:
		var a := TAU * k / 12.0
		ModelKit.part(charm, ModelKit.sphere(0.05), jade_dark, Vector3(cos(a) * 0.48, sin(a) * 0.48, 0.09))
	var pearl := ModelKit.pivot(charm, Vector3.ZERO)
	pearl.name = "pearl"
	ModelKit.part(pearl, ModelKit.sphere(0.2), pearl_mat, Vector3.ZERO)
	# The stand: two little stone horns hold it; the cord knot hangs under.
	for side: float in [-1.0, 1.0]:
		ModelKit.limb(root, m["stone"], Vector3(side * 0.4, 0.55, 0.0), Vector3(side * 0.66, 0.95, 0.18), 0.09)
	ModelKit.part(root, ModelKit.sphere(0.1), m["lacquer"], Vector3(0, 0.62, -0.35))
	_strand(root, m["lacquer"], [Vector3(0, 0.62, -0.35), Vector3(0.06, 0.45, -0.45), Vector3(0.05, 0.3, -0.42)] as Array[Vector3], 0.04, 0.06, 6)
	# The pull's reach painted on the floor, chevrons pointing in.
	var band := ModelKit.torus(radius - 0.08, radius + 0.08)
	band.rings = 64
	band.ring_segments = 4
	ModelKit.part(root, band, paint, Vector3.UP * 0.02, Vector3.ZERO, Vector3(1, 0.1, 1))
	for k in 8:
		var a := TAU * k / 8.0
		var at := Vector3(cos(a), 0, sin(a)) * (radius - 0.6)
		_chevron(root, paint, at + Vector3.UP * 0.02, 0.6, 0.08, atan2(at.x, at.z))
	return root


# --- 14. Moving cup --------------------------------------------------------------------

## The moving cup on its groove: a painted stone groove across X from -track
## to +track (plus the cup's radius), with bronze stops and tick marks, and
## "cup" (the hole, its rim and the flag) to slide along X.
static func moving_cup(track := 3.0, cup_radius := Rules.GOLF_FU_CUP_RADIUS) -> Node3D:
	var root := Node3D.new()
	root.name = "MovingCup"
	root.set_meta("height", 2.6)
	var m := _mats()
	var reach := track + cup_radius + 0.2
	ModelKit.part(root, ModelKit.box(Vector3(reach * 2.0, 0.02, cup_radius * 2.0 + 0.3)), m["stone_dark"], Vector3(0, 0.01, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(reach * 2.0, 0.025, 0.08)), m["gold"], Vector3(0, 0.012, side * (cup_radius + 0.15)))
		ModelKit.part(root, ModelKit.cyl(0.18, 0.22, 0.2), m["gold"], Vector3(side * (reach + 0.1), 0.1, 0))
		var cap := ModelKit.part(root, ModelKit.cyl(cup_radius + 0.15, cup_radius + 0.15, 0.022), m["stone_dark"], Vector3(side * reach, 0.011, 0))
		cap.scale = Vector3(0.5, 1, 1)
	var ticks := int(track * 2.0) + 1
	for i in ticks:
		var x := lerpf(-track, track, float(i) / (ticks - 1))
		ModelKit.part(root, ModelKit.box(Vector3(0.05, 0.03, 0.3 if i % 2 == 0 else 0.18)), m["cream"], Vector3(x, 0.013, cup_radius + 0.35))
	var cup := ModelKit.pivot(root, Vector3.ZERO)
	cup.name = "cup"
	ModelKit.part(cup, ModelKit.cyl(cup_radius, cup_radius, 0.02), ModelKit.flat(Color("120c0b")), Vector3.UP * 0.016)
	ModelKit.part(cup, ModelKit.torus(cup_radius - 0.02, cup_radius + 0.1), m["cream"], Vector3.UP * 0.02, Vector3.ZERO, Vector3(1, 0.3, 1))
	# The flag rides with it, its pole leaning out of the hole's back.
	ModelKit.part(cup, ModelKit.cyl(0.035, 0.035, 2.4), m["lacquer_dark"], Vector3(0, 1.2, 0.0))
	ModelKit.part(cup, ModelKit.sphere(0.08), m["gold"], Vector3(0, 2.42, 0))
	var flag := ModelKit.part(cup, ModelKit.box(Vector3(0.9, 0.55, 0.03)), m["lacquer"], Vector3(0.47, 2.1, 0))
	flag.rotation.y = -0.3
	ModelKit.part(cup, ModelKit.box(Vector3(0.9, 0.08, 0.035)), m["gold"], Vector3(0.47, 1.86, 0.0), Vector3(0, -0.3, 0))
	return root


# --- 15. Giant abacus ------------------------------------------------------------------

## One rod of the giant abacus across a Leg: half m each side. Beads
## ("bead_<i>", at their across positions in beads) are big red-lacquer beads,
## round in plan with radius bead_r exactly (the simulation's 1 m circle),
## squat like a flattened ball sitting on the floor, a gold band round the
## waist and the rod going in and out of dark holes on the +-X sides. They
## slide along X. The rod is drawn as a floor track with plain cream ticks and
## brass studs, and a high beam on posts outside the fairway, well over the
## tallest fighter, so an open gap reads as open.
## "lamp_<side>": a small paper lantern hung from each end of the beam,
## dark until abacus_light_gaps() lights it for a gap wide enough for a
## ball on the rod (meta "lamp_mat": their shared glowing paper).
static func giant_abacus(half := 4.5, beads: Array[float] = [-2.7, 0.0, 2.8], bead_r := 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "GiantAbacus"
	root.set_meta("height", 3.6)
	root.set_meta("half", half)
	root.set_meta("bead_r", bead_r)
	var m := _mats()
	var beam_y := 3.35
	ModelKit.part(root, ModelKit.box(Vector3(half * 2.0, 0.03, 0.42)), m["wood_dark"], Vector3(0, 0.015, 0))
	for k in int(half * 2.0 / 0.5) + 1:
		var x := -half + k * 0.5
		ModelKit.part(root, ModelKit.box(Vector3(0.06, 0.035, 0.7 if k % 2 == 0 else 0.5)), m["cream"], Vector3(x, 0.017, 0))
	for k in int(half * 2.0) + 1:
		ModelKit.part(root, ModelKit.box(Vector3(0.08, 0.05, 0.08)), m["gold"], Vector3(-half + k, 0.03, 0.15))
		ModelKit.part(root, ModelKit.box(Vector3(0.08, 0.05, 0.08)), m["gold"], Vector3(-half + k, 0.03, -0.15))
	for side: float in [-1.0, 1.0]:
		var x := side * (half + 0.4)
		ModelKit.part(root, ModelKit.box(Vector3(0.7, 0.3, 0.7)), m["stone"], Vector3(x, 0.15, 0))
		ModelKit.part(root, ModelKit.box(Vector3(0.36, beam_y, 0.36)), m["lacquer"], Vector3(x, beam_y * 0.5, 0))
		ModelKit.part(root, ModelKit.box(Vector3(0.46, 0.14, 0.46)), m["gold"], Vector3(x, beam_y - 0.6, 0))
		# The rod's end stop on the floor.
		ModelKit.part(root, ModelKit.box(Vector3(0.22, 0.5, 0.5)), m["wood_dark"], Vector3(side * (half - 0.11), 0.25, 0))
	ModelKit.part(root, ModelKit.box(Vector3(half * 2.0 + 1.4, 0.32, 0.4)), m["wood_dark"], Vector3(0, beam_y + 0.16, 0))
	ModelKit.part(root, ModelKit.box(Vector3(half * 2.0 + 1.6, 0.08, 0.5)), m["gold"], Vector3(0, beam_y + 0.36, 0))
	# A paper lantern under each end of the beam, lit while a lane is open.
	var lamp_mat := _glow(Color("8a3a22"), Color("ffb860"), 0.0)
	root.set_meta("lamp_mat", lamp_mat)
	for side: float in [-1.0, 1.0]:
		var lamp := ModelKit.pivot(root, Vector3(side * (half + 0.4), beam_y - 0.95, 0.6))
		lamp.name = "lamp_%d" % (0 if side < 0.0 else 1)
		ModelKit.limb(lamp, m["wood_dark"], Vector3(0, 0.75, -0.42), Vector3(0, 0.75, 0), 0.03)
		ModelKit.limb(lamp, m["wood_dark"], Vector3(0, 0.75, 0), Vector3(0, 0.3, 0), 0.015)
		ModelKit.part(lamp, ModelKit.sphere(0.24), lamp_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.25, 1.0))
		for y: float in [-0.29, 0.29]:
			ModelKit.part(lamp, ModelKit.cyl(0.12, 0.12, 0.06), m["lacquer_dark"], Vector3(0, y, 0))
	var h := bead_r * 1.5  # a squat bead: round in plan, 1.5 m tall
	for i in beads.size():
		var bead := ModelKit.pivot(root, Vector3(beads[i], 0, 0))
		bead.name = "bead_%d" % i
		var c := Vector3(0, h * 0.5, 0)
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 24
		ball.rings = 10
		ModelKit.part(bead, ball, m["lacquer"], c, Vector3.ZERO, Vector3(bead_r, h * 0.5, bead_r))
		# The gold band round its widest line, so the circle's edge reads from above.
		var band := ModelKit.torus(bead_r - 0.07, bead_r + 0.03)
		band.rings = 32
		band.ring_segments = 6
		ModelKit.part(bead, band, m["gold"], c, Vector3.ZERO, Vector3(1, 1.4, 1))
		for side: float in [-1.0, 1.0]:
			# The hole's dark rim and a stub of the rod.
			var hole := ModelKit.part(bead, ModelKit.cyl(bead_r * 0.2, bead_r * 0.2, 0.06), m["lacquer_dark"],
				c + Vector3(side * (bead_r - 0.06), 0, 0), Vector3(0, 0, PI / 2.0))
			hole.mesh.set("radial_segments", 12)
			_rod(bead, m["gold"], c + Vector3(side * (bead_r + 0.02), 0, 0), Vector3.RIGHT, bead_r * 0.1, 0.12)
		ModelKit.part(bead, ModelKit.sphere(bead_r * 0.25), m["lacquer_dark"], Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(3.6, 0.04, 3.6))
	return root


## Lights one abacus rod's lanterns (built by giant_abacus) while the
## beads, at their current positions, leave a gap of at least clear m on the
## rod for a ball; dark while the rod is shut. Call it after moving the beads.
static func abacus_light_gaps(abacus: Node3D, clear := 2.0 * Rules.GONG_BALL_RADIUS) -> void:
	var half: float = abacus.get_meta("half")
	var r: float = abacus.get_meta("bead_r")
	var xs: Array[float] = []
	var i := 0
	while abacus.has_node("bead_%d" % i):
		xs.append((abacus.get_node("bead_%d" % i) as Node3D).position.x)
		i += 1
	xs.sort()
	var edge := -half + 0.22
	var open := false
	for x: float in xs:
		open = open or x - r - edge >= clear
		edge = x + r
	open = open or half - 0.22 - edge >= clear
	(abacus.get_meta("lamp_mat") as StandardMaterial3D).emission_energy_multiplier = 2.2 if open else 0.0


# --- 16. Temple bell -------------------------------------------------------------------

## The temple bell: a great dark bronze bell (1.3 m across the mouth's radius,
## its lip 0.7 m over the floor) hung from a lacquered frame under a plain
## beam (no roof, so the camera sees the bell), and a log striker on ropes. "bell": its pivot at the hang
## point; swing it about X or Z on a boom. "striker" swings about X.
## "boom_ring": a dust ring on the floor, hidden; show it and scale it from 1
## out to BELL_RADIUS on a boom. "bell_mat": the bronze, to flash.
static func temple_bell() -> Node3D:
	var root := Node3D.new()
	root.name = "TempleBell"
	root.set_meta("height", 5.4)
	var m := _mats()
	var bronze := ModelKit.metal(Color("6d6338"))
	bronze.roughness = 0.45
	bronze.emission_enabled = true
	bronze.emission = Color("c98a2e")
	bronze.emission_energy_multiplier = 0.0
	bronze.cull_mode = BaseMaterial3D.CULL_DISABLED
	root.set_meta("bell_mat", bronze)
	var patina := ModelKit.mat(Color("5f8a72"))
	var hang := 3.55
	var px := 2.3
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.7, 0.3, 0.7)), m["stone"], Vector3(side * px, 0.15, 0))
		ModelKit.part(root, ModelKit.cyl(0.18, 0.2, 4.2), m["lacquer"], Vector3(side * px, 2.1, 0))
		for e: float in [-1.0, 1.0]:
			ModelKit.limb(root, m["lacquer_dark"], Vector3(side * px, 0.3, e * 0.9), Vector3(side * px, 1.6, 0), 0.08)
	ModelKit.part(root, ModelKit.box(Vector3(px * 2.0 + 0.8, 0.34, 0.4)), m["lacquer_dark"], Vector3(0, 4.15, 0))
	ModelKit.part(root, ModelKit.box(Vector3(px * 2.0 + 1.4, 0.26, 0.5)), m["lacquer"], Vector3(0, 4.5, 0))
	for side: float in [-1.0, 1.0]:
		var eave := ModelKit.part(root, ModelKit.cyl(0.0, 0.13, 0.5), m["gold"], Vector3(side * (px + 0.8), 4.65, 0))
		eave.rotation.z = -side * 0.9
		ModelKit.part(root, ModelKit.sphere(0.16), m["gold"], Vector3(side * px, 4.75, 0))
	var bell := ModelKit.pivot(root, Vector3(0, hang + 0.35, 0))
	bell.name = "bell"
	ModelKit.part(bell, ModelKit.torus(0.12, 0.24), bronze, Vector3(0, -0.15, 0), Vector3(PI / 2.0, 0, 0))
	# The bell itself, a lathe from lip to crown, thick, round both faces.
	var lip := -hang + 0.35  # bell-local y of the lip: 0.7 m up (the pivot is 0.35 over hang)
	var outer: Array[Vector2] = [Vector2(1.3, lip), Vector2(1.24, lip + 0.35), Vector2(1.08, lip + 0.9), Vector2(1.02, lip + 1.6),
		Vector2(1.0, lip + 2.2), Vector2(0.92, lip + 2.55), Vector2(0.6, lip + 2.78), Vector2(0.0, lip + 2.84)]
	var body := _st()
	var shell: Array[Vector2] = []
	shell.append(Vector2(1.2, lip))
	shell.append_array(outer)
	_lathe(body, shell, 0.0, TAU, 28)
	var hollow: Array[Vector2] = [Vector2(0.0, lip + 2.7), Vector2(0.9, lip + 2.45), Vector2(1.15, lip + 0.35), Vector2(1.2, lip)]
	_lathe(body, hollow, 0.0, TAU, 28)
	_add_mesh(bell, "body", body, bronze)
	for y: float in [lip + 0.42, lip + 1.55, lip + 2.2]:
		ModelKit.part(bell, ModelKit.torus(1.0, 1.1 if y > lip + 1.0 else 1.3), bronze, Vector3(0, y, 0), Vector3.ZERO,
			Vector3(1, 0.5, 1) if y > lip + 1.0 else Vector3(0.97, 0.5, 0.97))
	# Bosses in rows on the shoulder, a patina lotus striking seat each side.
	for row in 2:
		for k in 12:
			var a := TAU * (k + row * 0.5) / 12.0
			var r := 1.03 - row * 0.02
			_blob(bell, patina, Vector3(cos(a) * r, lip + 1.75 + row * 0.25, sin(a) * r), Vector3.ONE * 0.14, 6)
	for side: float in [-1.0, 1.0]:
		ModelKit.facing(bell, ModelKit.cyl(0.24, 0.24, 0.04), patina, Vector3(side * 1.1, lip + 0.9, 0), Vector3(side, 0, 0), Vector3.ONE,
			0.0, true)
	ModelKit.part(bell, ModelKit.sphere(0.6), patina, Vector3(0, lip + 2.74, 0), Vector3.ZERO, Vector3(1, 0.35, 1))
	# The striker: a log hung on two ropes, ready on the -X side.
	var striker := ModelKit.pivot(root, Vector3(-px + 0.4, 4.0, 0))
	striker.name = "striker"
	for e: float in [-0.25, 0.45]:
		ModelKit.limb(striker, m["rope"], Vector3(e, 0, 0), Vector3(e, -2.25, 0), 0.025)
	_rod(striker, m["wood"], Vector3(0.1, -2.3, 0), Vector3.RIGHT, 0.17, 1.2)
	ModelKit.part(striker, ModelKit.torus(0.16, 0.22), m["gold"], Vector3(0.65, -2.3, 0), Vector3(0, 0, PI / 2.0))
	var ring := ModelKit.pivot(root, Vector3.UP * 0.05)
	ring.name = "boom_ring"
	ring.visible = false
	var dust := _clear(Color(0.92, 0.85, 0.7, 0.5))
	var band := ModelKit.torus(0.9, 1.0)
	band.rings = 48
	band.ring_segments = 4
	ModelKit.part(ring, band, dust, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.5, 1))
	return root


# --- 17. Carry zone (the carry stair) -------------------------------------------------

## The carry stair's floor height at z (the stair climbs toward -Z from
## z = length / 2 to -length / 2 in steps even steps up to rise). For the
## carry zone's marks and a sheet's test stair; the course builds the stair.
static func carry_step_y(z: float, length: float, rise: float, steps: int) -> float:
	var t := clampf((length * 0.5 - z) / length, 0.0, 0.9999)
	return rise * floorf(t * steps) / maxf(1.0, steps - 1.0)


## The carry zone's markings, length m along Z by width m across, laid on a
## stair of steps steps rising rise m toward -Z (rise 0: a flat zone): a trail
## of painted paw prints up the middle, amber dashes along both edges on every
## step, a band with the carry glyph (a ball held in two hands) across each
## end, and a banner post either side of the foot. Look only.
static func carry_zone(length := 21.0, width := 6.1, rise := 3.2, steps := 14) -> Node3D:
	var root := Node3D.new()
	root.name = "CarryZone"
	root.set_meta("height", rise + 2.4)
	var m := _mats()
	var paint := ModelKit.mat(Color("f2e2b8"))
	var amber := ModelKit.mat(Color("e0892c"))
	var hw := width * 0.5
	var lift := 0.012
	# Paw prints, left and right in turn, up the middle.
	var z := length * 0.5 - 0.9
	var k := 0
	while z > -length * 0.5 + 0.6:
		var x := (0.42 if k % 2 == 0 else -0.42)
		var y := carry_step_y(z, length, rise, steps) + lift
		_paw(root, paint, Vector3(x, y, z))
		z -= 1.1
		k += 1
	# Dashes along both edges, one per step (or every 1.5 m on the flat).
	var n := steps if rise > 0.0 else int(length / 1.5)
	for i in n:
		var zc := length * 0.5 - (i + 0.5) * length / n
		var y := carry_step_y(zc, length, rise, steps) + lift
		for side: float in [-1.0, 1.0]:
			ModelKit.part(root, ModelKit.box(Vector3(0.18, 0.02, length / n * 0.6)), amber, Vector3(side * (hw - 0.15), y, zc))
	# End bands with the glyph.
	for end: float in [1.0, -1.0]:
		var ze := end * (length * 0.5 - 0.45)
		var y := carry_step_y(ze, length, rise, steps) + lift
		ModelKit.part(root, ModelKit.box(Vector3(width - 0.2, 0.02, 0.16)), amber, Vector3(0, y, ze + end * 0.3))
		_carry_glyph(root, paint, amber, Vector3(0, y + 0.004, ze - end * 0.1), 0.55)
	# Banner posts at the foot.
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * (hw + 0.45), 0, length * 0.5 - 0.3)
		ModelKit.part(root, ModelKit.box(Vector3(0.4, 0.2, 0.4)), m["stone"], at + Vector3.UP * 0.1)
		ModelKit.part(root, ModelKit.cyl(0.06, 0.07, 2.4), m["lacquer_dark"], at + Vector3.UP * 1.2)
		ModelKit.part(root, ModelKit.cyl(0.04, 0.04, 0.9), m["lacquer_dark"], at + Vector3(-side * 0.4, 2.3, 0), Vector3(0, 0, PI / 2.0))
		var cloth := ModelKit.part(root, ModelKit.box(Vector3(0.72, 1.15, 0.03)), amber, at + Vector3(-side * 0.42, 1.7, 0))
		cloth.rotation.y = 0.0
		_carry_glyph(root, paint, m["lacquer_dark"], at + Vector3(-side * 0.42, 1.75, 0.025), 0.26, Vector3.BACK)
		ModelKit.part(root, ModelKit.sphere(0.07), m["gold"], at + Vector3.UP * 2.45)
	return root


## A painted paw print (a pad and three toes) at at, pointing -Z.
static func _paw(parent: Node3D, m: Material, at: Vector3) -> void:
	_blob(parent, m, at, Vector3(0.46, 0.012, 0.4), 8)
	for t in 3:
		var a := (t - 1) * 0.55
		_blob(parent, m, at + Vector3(sin(a) * 0.36, 0, -cos(a) * 0.38 - 0.04), Vector3(0.16, 0.012, 0.2), 6)


## The carry glyph: a ball in two cupped hands, size r, facing n (up by default).
static func _carry_glyph(parent: Node3D, ball: Material, hands: Material, at: Vector3, r: float, n := Vector3.UP) -> void:
	var holder := ModelKit.pivot(parent, at)
	holder.basis = ModelKit.facing_basis(n)
	# Local: -Z out of the face; Y up the face (toward -Z on the floor).
	ModelKit.part(holder, ModelKit.cyl(r * 0.42, r * 0.42, 0.01), ball, Vector3(0, r * 0.2, 0), Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = []
		for j in 6:
			var a := lerpf(PI * 1.05, PI * 1.6, j / 5.0)
			pts.append(Vector3(side * cos(a) * r * 0.62 * -1.0, r * 0.2 + sin(a) * r * 0.62, 0))
		_strand(holder, hands, pts, r * 0.1, r * 0.08, 6)


# --- 18. Turning courtyard -------------------------------------------------------------

## A point round the courtyard at angle deg (0 = +X, 90 = -Z, like rotation.y).
static func _round(deg: float, r: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(cos(a) * r, y, -sin(a) * r)


## The plain door's angle from the gold door (degrees) so that, turning
## turn_sign (-1: rotation.y falling), it reaches the exit gate cross_deg of
## turn after the gold door stands at the entry.
static func courtyard_door_apart(entry_deg := -90.0, exit_deg := 66.0, cross_deg := 70.0, turn_sign := -1.0) -> float:
	return fposmod(exit_deg - entry_deg - turn_sign * cross_deg, 360.0)


## The turning courtyard, radius m: a fixed paved round floor, a fixed outer
## curb with a gate (stone posts and a floor arrow) at entry_deg and exit_deg
## (degrees, 0 = +X, 90 = -Z; the path's way in and out), and "ring", the
## turning wall: cream plaster on a red base under a tiled coping, with a
## gold door (door m wide, gold posts and lintel) at entry_deg at rest and a
## plain wooden door at entry_deg + door_apart. The ring turns one way only:
## turn_sign -1 means rotation.y falls as it turns (the spec's default), +1
## that it rises; root meta "turn_sign" says which, for the view. The default
## 226 = the gates' 156 degrees + 70 degrees of turn while a walker crosses,
## which is right for turn_sign -1: whoever comes in by the gold door and
## walks straight over meets the plain door at the exit. For turn_sign +1 use
## courtyard_door_apart() (it gives 86). Turn "ring" about Y. "ratchet" (a
## toothed wheel by the entry gate) turns about Z. "gold_mat" glows.
static func turning_courtyard(radius := 11.0, door := 3.0, entry_deg := -90.0, exit_deg := 66.0, door_apart := 226.0,
		wall_h := 1.3, turn_sign := -1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "TurningCourtyard"
	root.set_meta("height", 3.6)
	root.set_meta("turn_sign", turn_sign)
	var m := _mats()
	var gold := ModelKit.metal(GOLD)
	gold.emission_enabled = true
	gold.emission = Color("ffcf5a")
	gold.emission_energy_multiplier = 0.25
	root.set_meta("gold_mat", gold)
	var r := radius
	# The floor: concentric paving bands and a lotus medallion under the bell.
	var floor_st := _st()
	var bands: Array[Vector2] = []
	var shades: Array[float] = []
	var rr := r + 0.5
	bands.append(Vector2(rr, 0.02))
	while rr > 2.2:
		rr -= 1.5
		bands.append(Vector2(maxf(rr, 2.2), 0.02))
		shades.append(1.0 if bands.size() % 2 == 0 else 0.88)
	bands.append(Vector2(0.0, 0.02))
	shades.append(0.75)
	_lathe(floor_st, bands, 0.0, TAU, 64, shades)
	var paving := ModelKit.mat(Color("b9b0a0"))
	paving.vertex_color_use_as_albedo = true
	paving.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(root, "floor", floor_st, paving)
	for k in 8:
		var a := TAU * k / 8.0
		var petal := _blob(root, m["stone_light"], Vector3(cos(a) * 1.6, 0.03, sin(a) * 1.6), Vector3(1.1, 0.03, 0.55), 8)
		petal.rotation.y = -a
	# The fixed curb outside the ring, open at the two gates.
	var gate_half := rad_to_deg(asin(clampf((door * 0.5 + 0.35) / r, 0.0, 1.0)))
	var curb := _st()
	var curb_prof: Array[Vector2] = [Vector2(r + 0.75, 0.0), Vector2(r + 0.75, 0.3), Vector2(r + 0.15, 0.3), Vector2(r + 0.15, 0.0)]
	var gates: Array[float] = [entry_deg, exit_deg]
	gates.sort()
	_lathe(curb, curb_prof, deg_to_rad(gates[0] + gate_half), deg_to_rad(gates[1] - gate_half), 40)
	_lathe(curb, curb_prof, deg_to_rad(gates[1] + gate_half), deg_to_rad(gates[0] - gate_half + 360.0), 40)
	var curb_mat := ModelKit.mat(STONE)
	curb_mat.vertex_color_use_as_albedo = true
	_add_mesh(root, "curb", curb, curb_mat)
	for g in 2:
		var deg: float = [entry_deg, exit_deg][g]
		for side: float in [-1.0, 1.0]:
			var p := _round(deg + side * gate_half, r + 0.45)
			ModelKit.part(root, ModelKit.box(Vector3(0.6, 1.6, 0.6)), m["stone"], p + Vector3.UP * 0.8, Vector3(0, deg_to_rad(deg), 0))
			ModelKit.part(root, ModelKit.box(Vector3(0.8, 0.14, 0.8)), m["stone_light"], p + Vector3.UP * 1.67, Vector3(0, deg_to_rad(deg), 0))
			ModelKit.part(root, ModelKit.sphere(0.22), gold if g == 0 else m["stone_light"], p + Vector3.UP * 1.9)
		# A floor arrow: in at the entry, out at the exit.
		var at := _round(deg, r - 1.6, 0.03)
		var into := -at.normalized()
		_chevron(root, m["cream"], at, 1.4, 0.18, atan2(-into.x, -into.z) + (0.0 if g == 0 else PI))
	# The ratchet by the entry gate.
	var rat := ModelKit.pivot(root, _round(entry_deg - gate_half - 7.0, r + 0.9, 0.9), Vector3(0, deg_to_rad(entry_deg - gate_half - 7.0), 0))
	var wheel := ModelKit.pivot(rat, Vector3.ZERO)
	wheel.name = "ratchet"
	ModelKit.part(wheel, ModelKit.cyl(0.42, 0.42, 0.16), m["wood"], Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
	for k in 10:
		var a := TAU * k / 10.0
		var tooth := ModelKit.part(wheel, ModelKit.box(Vector3(0.12, 0.18, 0.16)), m["wood_dark"], Vector3(cos(a), sin(a), 0) * 0.47)
		tooth.rotation.z = a
	ModelKit.part(rat, ModelKit.box(Vector3(0.2, 0.9, 0.2)), m["wood_dark"], Vector3(0, -0.45, 0.15))
	# The turning ring wall.
	var ring := ModelKit.pivot(root, Vector3.ZERO)
	ring.name = "ring"
	var dh := rad_to_deg(asin(clampf(door * 0.5 / (r - 0.2), 0.0, 1.0)))
	var doors: Array[float] = [entry_deg, entry_deg + door_apart]
	var spans: Array = [[doors[0] + dh, doors[1] - dh], [doors[1] + dh, doors[0] - dh + 360.0]]
	var base := _st()
	var plaster := _st()
	var coping := _st()
	var t := 0.4
	for span: Array in spans:
		var a0 := deg_to_rad(float(span[0]))
		var a1 := deg_to_rad(float(span[1]))
		var segs := maxi(4, int((a1 - a0) / TAU * 72.0))
		_lathe(base, [Vector2(r, 0.0), Vector2(r, 0.4), Vector2(r - t, 0.4), Vector2(r - t, 0.0)] as Array[Vector2], a0, a1, segs)
		_lathe(plaster, [Vector2(r - 0.03, 0.4), Vector2(r - 0.03, wall_h), Vector2(r - t + 0.03, wall_h), Vector2(r - t + 0.03, 0.4)] as Array[Vector2],
			a0, a1, segs)
		_lathe(coping, [Vector2(r + 0.14, wall_h - 0.04), Vector2(r - t * 0.5, wall_h + 0.28), Vector2(r - t - 0.14, wall_h - 0.04)] as Array[Vector2],
			a0, a1, segs)
	_add_mesh(ring, "base", base, ModelKit.mat(LACQUER))
	_add_mesh(ring, "plaster", plaster, ModelKit.mat(CREAM))
	_add_mesh(ring, "coping", coping, ModelKit.mat(Color("3c4448")))
	for d in 2:
		var deg := doors[d]
		var frame_mat: Material = gold if d == 0 else m["wood_dark"]
		for side: float in [-1.0, 1.0]:
			var p := _round(deg + side * dh, r - t * 0.5)
			ModelKit.part(ring, ModelKit.box(Vector3(0.34, 3.2 if d == 0 else wall_h + 0.5, 0.5)), frame_mat,
				p + Vector3.UP * (1.6 if d == 0 else (wall_h + 0.5) * 0.5), Vector3(0, deg_to_rad(deg), 0))
		if d == 0:
			var mid := _round(deg, (r - t * 0.5) * cos(deg_to_rad(dh)), 3.25)
			ModelKit.part(ring, ModelKit.box(Vector3(0.4, 0.3, door + 0.9)), gold, mid, Vector3(0, deg_to_rad(deg), 0))
			ModelKit.part(ring, ModelKit.box(Vector3(0.5, 0.12, door + 1.3)), m["lacquer_dark"], mid + Vector3.UP * 0.2, Vector3(0, deg_to_rad(deg), 0))
	return root


# --- 19. River Festival: dragon boat, floating lantern, tide markers -------------------

## The dragon boat's half-width at t (0 the bow, 1 the stern).
static func _boat_w(t: float, beam: float) -> float:
	var w := beam * 0.5
	if t < 0.32:
		w *= sqrt(1.0 - pow((0.32 - t) / 0.32, 2.0)) * 0.85 + 0.15
	if t > 0.85:
		w *= 1.0 - (t - 0.85) / 0.15 * 0.12
	return w


## A festival dragon boat, deck length m (along Z, bow to -Z) by beam m: a red
## lacquered hull with a gold gunwale and painted scales, a plank deck at
## DECK_Y over the water (the origin is the water's surface), a low open stern
## a ball can roll onto, oars along both sides, a carved dragon head rearing
## over the bow and its tail curling up at a stern corner. "drum": the
## drummer's drum amidships (bounce it on the beat); "drum_mat" glows.
const BOAT_DECK_Y := 0.18
static func dragon_boat(length := 4.8, beam := 1.6) -> Node3D:
	var root := Node3D.new()
	root.name = "DragonBoat"
	root.set_meta("height", 2.4)
	var m := _mats()
	var drum_mat := _glow(LACQUER, Color("ff8a3a"), 0.0)
	root.set_meta("drum_mat", drum_mat)
	var hl := length * 0.5
	var rows := 16
	var hull := _st()
	var keel := 0.45
	var gun := BOAT_DECK_Y + 0.2
	var sections: Array = []
	for i in rows + 1:
		var t := float(i) / rows
		var w := _boat_w(t, beam)
		var z := lerpf(-hl, hl, t)
		var top := gun + (0.25 * pow(1.0 - t / 0.3, 2.0) if t < 0.3 else 0.0) - (0.18 * (t - 0.85) / 0.15 if t > 0.85 else 0.0)
		sections.append([Vector3(-w, top, z), Vector3(-w * 0.95, 0.0, z), Vector3(-w * 0.6, -keel * 0.8, z), Vector3(0, -keel, z),
			Vector3(w * 0.6, -keel * 0.8, z), Vector3(w * 0.95, 0.0, z), Vector3(w, top, z)])
	for i in rows:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		for e in a.size() - 1:
			var p0: Vector3 = a[e]
			var p1: Vector3 = a[e + 1]
			var q0: Vector3 = b[e]
			var q1: Vector3 = b[e + 1]
			var nrm := (q0 - p0).cross(p1 - p0).normalized()
			var shade := 1.0 if (e == 0 or e == 5) else 0.8
			for v: Vector3 in [p0, q1, q0, p0, p1, q1]:
				st_add(hull, v, nrm, shade)
	var hull_mat := ModelKit.mat(LACQUER)
	hull_mat.vertex_color_use_as_albedo = true
	hull_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(root, "hull", hull, hull_mat)
	# The deck: planks between the gunwales, open at the stern.
	var deck := _st()
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		var w0 := _boat_w(t0, beam) - 0.04
		var w1 := _boat_w(t1, beam) - 0.04
		var z0 := lerpf(-hl, hl, t0)
		var z1 := lerpf(-hl, hl, t1)
		var shade := 1.0 if i % 2 == 0 else 0.86
		for v: Vector3 in [Vector3(-w0, BOAT_DECK_Y, z0), Vector3(w0, BOAT_DECK_Y, z0), Vector3(w1, BOAT_DECK_Y, z1),
				Vector3(-w0, BOAT_DECK_Y, z0), Vector3(w1, BOAT_DECK_Y, z1), Vector3(-w1, BOAT_DECK_Y, z1)]:
			st_add(deck, v, Vector3.UP, shade)
	var deck_mat := ModelKit.mat(WOOD_LIGHT)
	deck_mat.vertex_color_use_as_albedo = true
	deck_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(root, "deck", deck, deck_mat)
	# Gold gunwales and painted scales along the hull.
	for side: float in [-1.0, 1.0]:
		var rail: Array[Vector3] = []
		for i in range(0, rows + 1, 2):
			var s: Array = sections[i]
			var pt: Vector3 = s[0] if side < 0.0 else s[6]
			rail.append(pt)
		_strand(root, m["gold"], rail, 0.05, 0.05, 6)
		for i in range(3, rows - 1, 2):
			var t := float(i) / rows
			var w := _boat_w(t, beam)
			var scale_mesh := SphereMesh.new()
			scale_mesh.radius = 0.14
			scale_mesh.height = 0.28
			scale_mesh.radial_segments = 8
			scale_mesh.rings = 4
			ModelKit.facing(root, scale_mesh, m["gold"], Vector3(side * (w * 0.97 + 0.01), 0.08, lerpf(-hl, hl, t)),
				Vector3(side, 0, 0), Vector3(1, 0.8, 0.3))
	# Oars: three a side, blades in the water.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var z := lerpf(-hl * 0.4, hl * 0.6, k / 2.0)
			var w := _boat_w((z + hl) / length, beam)
			var from := Vector3(side * (w - 0.1), gun + 0.15, z)
			var to := Vector3(side * (w + 0.9), -0.15, z + 0.3)
			ModelKit.limb(root, m["wood_dark"], from, to, 0.035)
			var blade := ModelKit.part(root, ModelKit.box(Vector3(0.05, 0.42, 0.2)), m["lacquer_dark"], to + Vector3(side * 0.1, -0.1, 0.05))
			blade.rotation.z = side * 0.55
	# The drum amidships on a little stand.
	var drum := ModelKit.pivot(root, Vector3(0, BOAT_DECK_Y, -hl * 0.25))
	drum.name = "drum"
	ModelKit.part(drum, ModelKit.cyl(0.26, 0.26, 0.4), drum_mat, Vector3(0, 0.45, 0))
	ModelKit.part(drum, ModelKit.cyl(0.25, 0.25, 0.02), m["cream"], Vector3(0, 0.66, 0))
	ModelKit.part(drum, ModelKit.torus(0.25, 0.29), m["gold"], Vector3(0, 0.62, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.limb(drum, m["wood_dark"], Vector3(side * 0.2, 0.0, 0), Vector3(side * 0.22, 0.3, 0), 0.03)
	# The dragon head over the bow.
	var bow := Vector3(0, gun + 0.25, -hl)
	ModelKit.chain(root, m["lacquer"], [bow + Vector3(0, -0.1, 0.4), bow + Vector3(0, 0.25, 0.05), bow + Vector3(0, 0.75, -0.15),
		bow + Vector3(0, 1.05, -0.35)] as Array[Vector3], 0.2, 0.16)
	var head := bow + Vector3(0, 1.15, -0.45)
	_blob(root, m["lacquer"], head, Vector3(0.48, 0.42, 0.62), 12)
	_blob(root, m["gold"], head + Vector3(0, -0.04, -0.4), Vector3(0.34, 0.24, 0.42), 10)
	_blob(root, m["lacquer_dark"], head + Vector3(0, -0.2, -0.32), Vector3(0.3, 0.12, 0.4), 8)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.sphere(0.08), m["cream"], head + Vector3(side * 0.16, 0.14, -0.22))
		ModelKit.part(root, ModelKit.sphere(0.045), m["ink"], head + Vector3(side * 0.17, 0.15, -0.29))
		_strand(root, m["gold"], [head + Vector3(side * 0.12, 0.2, 0.0), head + Vector3(side * 0.25, 0.5, 0.2),
			head + Vector3(side * 0.3, 0.65, 0.45)] as Array[Vector3], 0.04, 0.025, 6)
		_strand(root, m["gold"], [head + Vector3(side * 0.15, -0.1, -0.5), head + Vector3(side * 0.45, -0.05, -0.4),
			head + Vector3(side * 0.6, -0.25, -0.15)] as Array[Vector3], 0.025, 0.015, 4)
		_blob(root, m["jade"], head + Vector3(side * 0.18, 0.05, 0.3), Vector3(0.18, 0.42, 0.3), 8)
	# The tail curling up from the stern's left corner (the stern stays open).
	var corner := Vector3(-_boat_w(1.0, beam) + 0.12, gun - 0.1, hl - 0.15)
	ModelKit.chain(root, m["lacquer"], [corner, corner + Vector3(-0.05, 0.4, 0.15), corner + Vector3(0.0, 0.75, 0.05),
		corner + Vector3(0.12, 0.85, -0.2)] as Array[Vector3], 0.11, 0.05)
	for k in 3:
		var tip := ModelKit.part(root, ModelKit.cyl(0.0, 0.08, 0.3), m["gold"], corner + Vector3(-0.05 + k * 0.08, 0.85 + k * 0.05, -0.1 - k * 0.1))
		tip.rotation.x = -0.6
	# Pennants.
	var pole := Vector3(0, BOAT_DECK_Y, -hl * 0.6)
	ModelKit.part(root, ModelKit.cyl(0.025, 0.025, 1.4), m["wood_dark"], pole + Vector3.UP * 0.7)
	var flag := ModelKit.part(root, ModelKit.cyl(0.0, 0.2, 0.55), m["jade"], pole + Vector3(0, 1.25, 0.3), Vector3(PI / 2.0, 0, 0),
		Vector3(1, 1, 0.12))
	flag.rotation = Vector3(PI / 2.0, 0, 0)
	return root


## One vertex into a SurfaceTool with its normal and a grey shade.
static func st_add(st: SurfaceTool, v: Vector3, n: Vector3, shade := 1.0) -> void:
	st.set_normal(n)
	st.set_color(Color(shade, shade, shade))
	st.add_vertex(v)


## A floating lantern (a soft Bumper for balls, radius m): a lotus of pink
## petals round a glowing paper lantern, origin at the water. "bob" (bob it
## and tip it gently); "glow_mat".
static func floating_lantern(radius := 0.45) -> Node3D:
	var root := Node3D.new()
	root.name = "FloatingLantern"
	root.set_meta("height", 0.9)
	var m := _mats()
	var glow := _glow(Color("ffe2a8"), Color("ffb44d"), 1.6)
	root.set_meta("glow_mat", glow)
	var bob := ModelKit.pivot(root, Vector3.ZERO)
	bob.name = "bob"
	ModelKit.part(bob, ModelKit.cyl(radius * 0.8, radius * 0.6, 0.12), m["pad"], Vector3(0, 0.0, 0))
	for k in 8:
		var a := TAU * k / 8.0
		var petal := _blob(bob, m["lotus"], Vector3(cos(a), 0, sin(a)) * radius * 0.62 + Vector3.UP * 0.12, Vector3.ONE, 6)
		petal.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(a), 1.3, sin(a)).normalized())) * Basis.from_scale(Vector3(radius * 0.5, radius * 0.8, radius * 0.2))
	var box := ModelKit.cyl(radius * 0.4, radius * 0.45, radius * 0.8)
	box.radial_segments = 6
	ModelKit.part(bob, box, glow, Vector3.UP * (0.12 + radius * 0.4))
	var cap := ModelKit.cyl(radius * 0.15, radius * 0.5, 0.1)
	cap.radial_segments = 6
	ModelKit.part(bob, cap, m["lacquer"], Vector3.UP * (0.17 + radius * 0.8))
	return root


## A tide gauge post (height m above the fairway, standing in the shallows):
## a dark post banded in red and white every 0.3 m, gold marks at the drained,
## flood and deep levels, a little roof and a river bell under it.
static func tide_post(height := 2.4) -> Node3D:
	var root := Node3D.new()
	root.name = "TidePost"
	root.set_meta("height", height + 0.5)
	var m := _mats()
	ModelKit.part(root, ModelKit.box(Vector3(0.22, height, 0.22)), m["wood_dark"], Vector3.UP * height * 0.5)
	var bands := int(height / 0.3)
	for k in bands:
		ModelKit.part(root, ModelKit.box(Vector3(0.25, 0.15, 0.25)), m["lacquer"] if k % 2 == 0 else m["cream"], Vector3.UP * (0.08 + k * 0.3))
	for y: float in [0.05, 0.5, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.5, 0.05, 0.08)), m["gold"], Vector3(0.12, y, -0.1))
	var roof := ModelKit.cyl(0.05, 0.4, 0.25)
	roof.radial_segments = 4
	ModelKit.part(root, roof, ModelKit.mat(Color("3c4448")), Vector3.UP * (height + 0.12), Vector3(0, PI / 4.0, 0))
	ModelKit.part(root, ModelKit.cyl(0.1, 0.16, 0.22), m["gold"], Vector3(0, height - 0.2, -0.28))
	ModelKit.limb(root, m["wood_dark"], Vector3(0, height - 0.05, 0), Vector3(0, height - 0.05, -0.3), 0.03)
	return root


## Shallows markers along path (the tide zone's edge): short posts every
## step m with a rope sagging between and a little pennant on each.
static func shallows_markers(path: Array[Vector3], step := 3.0) -> Node3D:
	var root := Node3D.new()
	root.name = "ShallowsMarkers"
	root.set_meta("height", 1.2)
	var m := _mats()
	var fr := _frames(path)
	var rights: Array[Vector3] = fr[0]
	var dist: Array[float] = fr[1]
	var count := maxi(2, int(round(dist[-1] / step)) + 1)
	var prev := Vector3.INF
	for i in count:
		var at: Array = _along(path, rights, dist, dist[-1] * i / (count - 1))
		var p: Vector3 = at[0]
		ModelKit.part(root, ModelKit.cyl(0.07, 0.08, 1.0), m["wood_dark"], p + Vector3.UP * 0.5)
		ModelKit.part(root, ModelKit.box(Vector3(0.16, 0.12, 0.16)), m["lacquer"] if i % 2 == 0 else m["cream"], p + Vector3.UP * 0.85)
		var pen := ModelKit.part(root, ModelKit.cyl(0.0, 0.14, 0.4), m["lacquer"], p + Vector3(0.18, 1.0, 0), Vector3(0, 0, PI / 2.0),
			Vector3(1, 1, 0.15))
		pen.rotation = Vector3(0, 0, -PI / 2.0)
		if prev != Vector3.INF:
			var a := prev + Vector3.UP * 0.8
			var b := p + Vector3.UP * 0.8
			_strand(root, m["rope"], [a, (a + b) * 0.5 + Vector3.DOWN * 0.25, b] as Array[Vector3], 0.025, 0.025, 4)
		prev = p
	return root


# --- 20. Pachinko board ----------------------------------------------------------------

## The default peg lattice for a pachinko board (as pachinko_board and the
## simulation should both take it): (x across, d along the board from its top
## edge, toward -Z), rows spacing m apart from 1 m down to 0.5 m before the
## foot, every other row shifted half a spacing, each row centred on the
## board with at least margin m to the side strips.
static func pachinko_pegs(length := 15.0, half := 4.5, spacing := 1.6, margin := 0.7) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var span := half - margin
	var full := int(floor(span * 2.0 / spacing + 0.001)) + 1  # pegs in a full row
	var row := 0
	var d := 1.0
	while d < length - 0.5:
		var n := full if row % 2 == 0 else full - 1
		for k in n:
			out.append(Vector2((k - (n - 1) * 0.5) * spacing, d))
		row += 1
		d += spacing
	return out


## The pachinko board down a steep straight: length m along -Z, falling drop
## m, half m either side. A peg at each of pegs (x across, d along from the
## top edge; pachinko_pegs() gives the default lattice): a bronze post with a
## jade cap, peg_r. Lacquered side strips; then slot walls at the foot (at
## slots across, slot_len m long) and a painted sign at each slot's mouth:
## fish (koi pond), dunes (sand), a firework (rocket strip) and a wave
## (stream). Origin at the board's top centre on the fairway. A peg's chime
## flash belongs to the effect.
static func pachinko_board(pegs: Array[Vector2], length := 15.0, half := 4.5, drop := 2.6, peg_r := 0.15,
		slots: Array[float] = [-2.25, 0.0, 2.25], slot_len := 5.0,
		kinds: Array[String] = ["fish", "sand", "firework", "wave"]) -> Node3D:
	var root := Node3D.new()
	root.name = "PachinkoBoard"
	root.set_meta("height", 1.0)
	var m := _mats()
	var jade := ModelKit.mat(Color("6cc49e"))
	var bronze := ModelKit.metal(Color("b07a3a"))
	var slope := drop / length
	var tilt := atan(slope)
	for peg in pegs:
		var x := peg.x
		var z := -peg.y
		var y := z * slope
		var post := ModelKit.cyl(peg_r, peg_r * 1.15, 0.55)
		post.radial_segments = 8
		ModelKit.part(root, post, bronze, Vector3(x, y + 0.27, z))
		_blob(root, jade, Vector3(x, y + 0.58, z), Vector3.ONE * peg_r * 2.3, 8)
		var foot := ModelKit.cyl(peg_r * 1.7, peg_r * 1.9, 0.06)
		foot.radial_segments = 8
		ModelKit.part(root, foot, m["gold"], Vector3(x, y + 0.03, z))
	# Lacquered strips down both sides, on the slope.
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.2, 0.04, sqrt(length * length + drop * drop))), m["lacquer"],
			Vector3(side * (half - 0.15), -drop * 0.5 + 0.02, -length * 0.5), Vector3(-tilt, 0, 0))
	# Slot walls at the foot.
	var foot := -length
	for x in slots:
		ModelKit.part(root, ModelKit.box(Vector3(0.24, 0.6, slot_len)), m["lacquer"], Vector3(x, -drop + 0.3, foot - slot_len * 0.5))
		ModelKit.part(root, ModelKit.box(Vector3(0.3, 0.08, slot_len + 0.04)), m["gold"], Vector3(x, -drop + 0.62, foot - slot_len * 0.5))
		var cap := ModelKit.cyl(0.15, 0.15, 0.6)
		cap.radial_segments = 10
		ModelKit.part(root, cap, m["gold"], Vector3(x, -drop + 0.3, foot))
	# Signs at the slots' mouths.
	var edges: Array[float] = [-half]
	edges.append_array(slots)
	edges.append(half)
	for i in edges.size() - 1:
		var cx := (edges[i] + edges[i + 1]) * 0.5
		_slot_sign(root, kinds[mini(i, kinds.size() - 1)], Vector3(cx, -drop + 0.012, foot - 1.2), m)
	return root


## A painted slot sign on the floor: a cream disc with an icon.
static func _slot_sign(root: Node3D, kind: String, at: Vector3, m: Dictionary) -> void:
	ModelKit.part(root, ModelKit.cyl(0.75, 0.75, 0.02), m["cream"], at)
	var rim := ModelKit.torus(0.72, 0.8)
	rim.ring_segments = 4
	ModelKit.part(root, rim, m["lacquer_dark"], at + Vector3.UP * 0.005, Vector3.ZERO, Vector3(1, 0.1, 1))
	var y := at + Vector3.UP * 0.018
	match kind:
		"fish":
			_blob(root, m["koi_orange"], y, Vector3(0.36, 0.015, 0.8), 10)
			ModelKit.part(root, _fan(0.3, PI * 0.5 - 0.6, PI * 0.5 + 0.6, 6), m["koi_orange"], y + Vector3(0, 0.002, 0.35))
			_blob(root, m["koi_white"], y + Vector3(0, 0.004, -0.15), Vector3(0.2, 0.015, 0.25), 8)
		"sand":
			var sand := ModelKit.mat(Color("e3c47e"))
			for k in 2:
				_blob(root, sand, y + Vector3((k - 0.5) * 0.5, 0, (k - 0.5) * -0.2), Vector3(0.8, 0.015, 0.4), 10)
			for k in 5:
				ModelKit.part(root, ModelKit.sphere(0.04), m["wood_dark"], y + Vector3(-0.4 + k * 0.2, 0.01, 0.35 - (k % 2) * 0.1))
		"firework":
			for k in 8:
				var a := TAU * k / 8.0
				var ray := ModelKit.part(root, ModelKit.box(Vector3(0.08, 0.015, 0.45)), m["lacquer"],
					y + Vector3(cos(a), 0, sin(a)) * 0.35)
				ray.rotation.y = -a + PI / 2.0
			ModelKit.part(root, ModelKit.cyl(0.14, 0.14, 0.02), m["gold"], y)
		_:
			for k in 2:
				var pts: Array[Vector3] = []
				for j in 9:
					var u := j / 8.0
					pts.append(y + Vector3(lerpf(-0.5, 0.5, u), 0.0, (k - 0.5) * 0.4 + sin(u * TAU) * 0.12))
				_strand(root, m["deep"], pts, 0.06, 0.06, 4)


# --- 21. The dragon's back (crumbling tiles) -------------------------------------------

## The crumbling dragon's back: a bridge of basalt scale tiles, length m along
## -Z from the origin (its start, on the spine), width m across, tile m each.
## Each tile is "tile_<i>" (its centre, top at y 0): one baked mesh, "slab",
## dark basalt with a raised scale plate, an ember-red joint and low spines
## along its edges, all in one vertex-coloured surface (one draw call a tile).
## Shake, sink or hide "tile_<i>" itself. The cracks, the lava glow below a
## fallen tile and the falling chips belong to the effect, not the prop.
static func dragon_back(length := 20.0, width := 3.0, tile := 2.0) -> Node3D:
	var root := Node3D.new()
	root.name = "DragonBack"
	root.set_meta("height", 0.8)
	var basalt := ModelKit.mat(Color("2f2a2a"))
	var basalt_light := ModelKit.mat(Color("4a4140"))
	var seam := ModelKit.mat(Color("8a3218"))
	var baked := ModelKit.mat(Color.WHITE)
	baked.vertex_color_use_as_albedo = true
	baked.vertex_color_is_srgb = true
	var count := maxi(1, int(round(length / tile)))
	var step := length / count
	var slab_mesh: ArrayMesh = null
	for i in count:
		var t := ModelKit.pivot(root, Vector3(0, 0, -step * (i + 0.5)))
		t.name = "tile_%d" % i
		if slab_mesh == null:
			var parts := Node3D.new()
			ModelKit.part(parts, ModelKit.box(Vector3(width, 0.55, step - 0.08)), basalt, Vector3(0, -0.275, 0))
			ModelKit.part(parts, ModelKit.box(Vector3(width - 0.4, 0.4, step - 0.5)), basalt, Vector3(0, -0.6, 0))
			# A raised scale plate, its rounded edge toward -Z, ember in the joint.
			_blob(parts, basalt_light, Vector3(0, 0.0, -0.05), Vector3(width * 0.8, 0.1, step * 0.9), 14)
			ModelKit.part(parts, ModelKit.box(Vector3(width + 0.02, 0.03, 0.06)), seam, Vector3(0, -0.02, step * 0.5 - 0.02))
			for side: float in [-1.0, 1.0]:
				var fin := ModelKit.part(parts, ModelKit.cyl(0.0, 0.16, 0.34), basalt_light, Vector3(side * (width * 0.5 - 0.05), 0.12, 0.1))
				fin.rotation = Vector3(0.5, 0, side * 0.5)
			slab_mesh = _bake_tinted(parts)
			parts.free()
		var slab := MeshInstance3D.new()
		slab.name = "slab"
		slab.mesh = slab_mesh
		slab.material_override = baked
		slab.set_meta("keep", true)
		t.add_child(slab)
	return root


## Bakes every MeshInstance3D child of parts into one surface, each part's
## vertices coloured with its material's albedo (for one vertex-coloured
## material and one draw call).
static func _bake_tinted(parts: Node3D) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for c in parts.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		var arr := ModelKit.mesh_arrays(mi.mesh)
		var xf := mi.transform
		var nb := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var off := verts.size()
		var v := xf * (arr[0] as PackedVector3Array)
		var n := nb * (arr[1] as PackedVector3Array)
		for k in n.size():
			n[k] = n[k].normalized()
		var col := (mi.material_override as StandardMaterial3D).albedo_color
		verts.append_array(v)
		norms.append_array(n)
		for k in v.size():
			cols.append(col)
		for k: int in arr[2] as PackedInt32Array:
			idx.append(off + k)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	out[Mesh.ARRAY_COLOR] = cols
	out[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh


# --- 22. See-saw bridge ----------------------------------------------------------------

## The see-saw's full tilt (rad) for a bridge length m long whose ends swing
## +-lift m.
static func seesaw_tilt(length := 22.0, lift := 1.2) -> float:
	return atan(lift / (length * 0.5))


## The see-saw bridge: a Plank deck length m along Z and width m across,
## centred on its pivot at the origin (top at y 0 at rest), on a stone and
## bronze fulcrum rising out of the void. "deck" turns about X (rotation.x up
## to +-seesaw_tilt; positive lifts the -Z end). Made to read from the match
## camera: a bright lacquer end-board at each end of the deck rides between two
## tall cream posts banded red at +-lift and gold at level, so the low end
## sinks visibly past its post's lower band and the high end stands proud; and
## a flat dial on a stone plinth beside the fulcrum, face up, with "needle"
## (turn rotation.y = deck.rotation.x * meta "dial_gain") sweeping between red
## ticks drawn at +-seesaw_tilt * dial_gain (gain 1: the ticks are the true tilt).
static func seesaw_bridge(length := 22.0, width := 2.8, lift := 1.2, dial_gain := 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "SeesawBridge"
	root.set_meta("height", 2.0)
	root.set_meta("dial_gain", dial_gain)
	var m := _mats()
	var bronze := ModelKit.metal(Color("b07a3a"))
	var tilt := seesaw_tilt(length, lift)
	# The fulcrum: a rock pillar out of the void, a stone cap, bronze bearings.
	_blob(root, m["stone_dark"], Vector3(0, -3.6, 0), Vector3(2.6, 6.0, 2.4), 10)
	ModelKit.part(root, ModelKit.box(Vector3(width + 0.8, 0.4, 1.4)), m["stone"], Vector3(0, -0.85, 0))
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.3, 0.75, 0.6)), m["stone"], Vector3(side * (width * 0.5 + 0.25), -0.35, 0))
		ModelKit.part(root, ModelKit.cyl(0.28, 0.28, 0.2), bronze, Vector3(side * (width * 0.5 + 0.42), -0.3, 0), Vector3(0, 0, PI / 2.0))
	# The dial, face up on a plinth beside the fulcrum (+X side).
	var dx := width * 0.5 + 1.45
	_blob(root, m["stone_dark"], Vector3(dx, -2.2, 0), Vector3(1.6, 3.6, 1.6), 8)
	var plinth := ModelKit.cyl(0.8, 0.9, 0.5)
	plinth.radial_segments = 12
	ModelKit.part(root, plinth, m["stone"], Vector3(dx, -0.25, 0))
	var face := ModelKit.cyl(0.72, 0.72, 0.04)
	face.radial_segments = 24
	ModelKit.part(root, face, m["cream"], Vector3(dx, 0.02, 0))
	var rim := ModelKit.torus(0.7, 0.8)
	rim.rings = 24
	rim.ring_segments = 4
	ModelKit.part(root, rim, m["gold"], Vector3(dx, 0.03, 0), Vector3.ZERO, Vector3(1, 0.5, 1))
	# Ticks: gold at level, red at full tilt either way (the needle points -Z at rest).
	for k in 3:
		var a := (k - 1) * tilt * dial_gain
		var tick := ModelKit.part(root, ModelKit.box(Vector3(0.07, 0.03, 0.26)), m["gold"] if k == 1 else m["lacquer"],
			Vector3(dx, 0.05, 0) + Vector3(-sin(a), 0, -cos(a)) * 0.52)
		tick.rotation.y = a
	var needle := ModelKit.pivot(root, Vector3(dx, 0.07, 0))
	needle.name = "needle"
	var arm := ModelKit.part(needle, ModelKit.box(Vector3(0.09, 0.03, 0.66)), m["ink"], Vector3(0, 0, -0.3))
	arm.name = "arm"
	var tip := ModelKit.part(needle, ModelKit.cyl(0.0, 0.12, 0.2), m["ink"], Vector3(0, 0, -0.66), Vector3(-PI / 2.0, 0, 0))
	tip.mesh.set("radial_segments", 4)
	ModelKit.part(needle, ModelKit.cyl(0.1, 0.1, 0.06), m["gold"], Vector3(0, 0.01, 0))
	# The deck.
	var deck := ModelKit.pivot(root, Vector3(0, -0.3, 0))
	deck.name = "deck"
	var boards := plank(length, width)
	boards.position = Vector3(0, 0.3 - PLANK_LIFT, 0)
	deck.add_child(boards)
	ModelKit.part(deck, ModelKit.box(Vector3(0.5, 0.3, length * 0.9)), m["wood_dark"], Vector3(0, 0.0, 0))
	_rod(deck, bronze, Vector3.ZERO, Vector3.RIGHT, 0.12, width + 0.7)
	var post_x := width * 0.5 + 0.55
	for end: float in [-1.0, 1.0]:
		var ez := end * (length * 0.5 - 0.2)
		# The end-board: red lacquer with a gold cap, out to the posts.
		ModelKit.part(deck, ModelKit.box(Vector3(post_x * 2.0 - 0.52, 0.3, 0.4)), m["lacquer"], Vector3(0, 0.45, ez))
		ModelKit.part(deck, ModelKit.box(Vector3(post_x * 2.0 - 0.52, 0.08, 0.48)), m["gold"], Vector3(0, 0.63, ez))
	# Tall cream posts at each end, banded at +lift, level and -lift.
	for end: float in [-1.0, 1.0]:
		var z := end * (length * 0.5 - 0.2)
		for side: float in [-1.0, 1.0]:
			var p := Vector3(side * post_x, 0, z)
			var bottom := -lift - 1.2
			var top := lift + 1.3
			ModelKit.part(root, ModelKit.box(Vector3(0.42, top - bottom, 0.42)), m["cream"], p + Vector3.UP * ((top + bottom) * 0.5))
			for k in 3:
				var y := (k - 1) * lift + 0.15  # the end-board's centre at rest
				ModelKit.part(root, ModelKit.box(Vector3(0.5, 0.32, 0.5)), m["gold"] if k == 1 else m["lacquer"], p + Vector3.UP * y)
			ModelKit.part(root, ModelKit.box(Vector3(0.54, 0.14, 0.54)), m["lacquer_dark"], p + Vector3.UP * (top + 0.07))
	return root


# --- 23. Jade wind dragon --------------------------------------------------------------

## The jade wind dragon: a pale jade cloud-dragon's head rising out of a
## cloud, breathing toward -Z (lay it beside the Plank so -Z blows across).
## Soft and round where the stone tunnel dragon is carved and fierce: pale jade
## (well lighter than the tunnel dragon's bronze-green), cream whiskers like
## smoke, a mane of cloud puffs, no flames. Nodes:
##   "head"    the head (pull it back a little on the inhale);
##   "cheeks"  scale up to about WIND_PUFF to puff them on the inhale;
##   "jaw"     the lower jaw: rotation.x WIND_JAW_OPEN opens it to blow;
##   "inhale"  wisps flowing into the mouth (hidden; show for the Telegraph);
##   "breath"  the gust streaming out to -Z (hidden; show and stretch along Z).
## "breath_mat" and "eye_mat" can glow.
const WIND_PUFF := 1.35
const WIND_JAW_OPEN := 0.55
static func wind_dragon() -> Node3D:
	var root := Node3D.new()
	root.name = "WindDragon"
	root.set_meta("height", 4.4)
	var m := _mats()
	var jade := ModelKit.mat(Color("a9dcc5"))
	var jade_light := ModelKit.mat(Color("d8f2e6"))
	var jade_deep := ModelKit.mat(Color("6dbb9c"))
	var cloud := ModelKit.mat(Color("f3f1ea"))
	var cloud_shade := ModelKit.mat(Color("d9dde3"))
	var eye := _glow(Color("eafff6"), Color("9effd8"), 0.25)
	root.set_meta("eye_mat", eye)
	var breath := _clear(Color(0.85, 0.97, 0.95, 0.45), Color("c8fff0"), 0.4)
	root.set_meta("breath_mat", breath)
	# The cloud it rises from.
	var puffs: Array[Vector4] = [Vector4(0, 0.7, 0.6, 1.4), Vector4(-1.2, 0.55, 0.3, 1.0), Vector4(1.2, 0.55, 0.4, 1.05),
		Vector4(-0.6, 0.5, -0.9, 0.9), Vector4(0.8, 0.45, -0.8, 0.85), Vector4(-1.8, 0.35, 1.2, 0.7), Vector4(1.7, 0.35, 1.3, 0.75),
		Vector4(0.2, 0.5, 1.8, 1.0)]
	for i in puffs.size():
		var p := puffs[i]
		_blob(root, cloud if i % 3 else cloud_shade, Vector3(p.x, p.y, p.z), Vector3(2.0, 1.4, 2.0) * p.w, 10)
	# Cloud swirls on the puffs (a dragon-cloud curl).
	for side: float in [-1.0, 1.0]:
		var curl: Array[Vector3] = []
		for j in 8:
			var a := j / 7.0 * TAU * 0.85
			var rr := lerpf(0.55, 0.15, j / 7.0)
			curl.append(Vector3(side * (1.3 + cos(a) * rr), 1.25 + sin(a) * rr * 0.6, 0.6 + sin(a) * rr))
		_strand(root, jade_deep, curl, 0.06, 0.04, 6)
	# The neck coiling up out of the cloud.
	_strand(root, jade, _smooth([Vector3(0, 1.0, 1.4), Vector3(0, 1.9, 1.5), Vector3(0, 2.6, 1.0), Vector3(0, 2.9, 0.4)] as Array[Vector3], 2),
		0.62, 0.55, 14)
	for k in 4:
		var y := 1.3 + k * 0.45
		_blob(root, jade_light, Vector3(0, y, 1.5 - k * 0.25 - (0.2 if k > 1 else 0.0) - 0.5), Vector3(0.52, 0.26, 0.31), 10)
	var head := ModelKit.pivot(root, Vector3(0, 3.0, 0.2))
	head.name = "head"
	# Skull and a long soft snout.
	_blob(head, jade, Vector3(0, 0.15, 0.1), Vector3(1.5, 1.2, 1.4), 12)
	_blob(head, jade, Vector3(0, -0.05, -0.75), Vector3(1.0, 0.7, 1.3), 12)
	_blob(head, jade_light, Vector3(0, 0.2, -0.95), Vector3(0.7, 0.32, 0.9), 12)
	_blob(head, jade, Vector3(0, 0.05, -1.4), Vector3(0.9, 0.6, 0.55), 14)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(head, ModelKit.sphere(0.07), jade_deep, Vector3(side * 0.2, 0.2, -1.65))
	# Cheeks to puff.
	var cheeks := ModelKit.pivot(head, Vector3(0, -0.15, -0.55))
	cheeks.name = "cheeks"
	for side: float in [-1.0, 1.0]:
		_blob(cheeks, jade_light, Vector3(side * 0.48, 0, 0), Vector3(0.6, 0.55, 0.7), 12)
	# Eyes: big, round and calm, under soft brows.
	for side: float in [-1.0, 1.0]:
		var e := Vector3(side * 0.5, 0.42, -0.45)
		ModelKit.part(head, ModelKit.sphere(0.24), eye, e)
		var look := Vector3(side * 0.4, 0.05, -1.0).normalized()
		ModelKit.facing(head, ModelKit.sphere(0.15), ModelKit.flat(Color("1d4a3c")), e + look * 0.2, look, Vector3(1, 1.15, 0.4))
		ModelKit.part(head, ModelKit.sphere(0.04), ModelKit.flat(Color("ffffff")), e + look * 0.27 + Vector3(-side * 0.03, 0.05, 0))
		ModelKit.limb(head, jade_deep, e + Vector3(-side * 0.2, 0.3, -0.05), e + Vector3(side * 0.22, 0.24, 0.12), 0.05)
	# Soft cream antlers and cloud-puff mane.
	for side: float in [-1.0, 1.0]:
		_strand(head, jade_light, [Vector3(side * 0.35, 0.7, 0.2), Vector3(side * 0.6, 1.1, 0.5), Vector3(side * 0.7, 1.3, 0.95)] as Array[Vector3],
			0.1, 0.06, 8)
		_strand(head, jade_light, [Vector3(side * 0.6, 1.1, 0.5), Vector3(side * 0.95, 1.35, 0.45)] as Array[Vector3], 0.06, 0.04, 6)
		for k in 3:
			_blob(head, cloud, Vector3(side * (0.7 + k * 0.1), 0.25 - k * 0.25, 0.55 + k * 0.25), Vector3(0.6, 0.55, 0.6) * (1.0 - k * 0.12), 10)
		# Whiskers trailing back like smoke.
		var w: Array[Vector3] = [Vector3(side * 0.35, -0.05, -1.55), Vector3(side * 0.9, 0.0, -1.5), Vector3(side * 1.4, -0.25, -1.0),
			Vector3(side * 1.6, -0.6, -0.2), Vector3(side * 1.75, -0.65, 0.6)]
		_strand(head, cloud, _smooth(w, 3), 0.06, 0.03, 6)
	_blob(head, cloud, Vector3(0, 0.75, 0.55), Vector3(0.8, 0.5, 0.9), 10)
	# The lower jaw, hinged under the cheeks.
	var jaw := ModelKit.pivot(head, Vector3(0, -0.3, -0.3))
	jaw.name = "jaw"
	_blob(jaw, jade, Vector3(0, -0.1, -0.75), Vector3(0.8, 0.3, 1.2), 12)
	_blob(jaw, jade_deep, Vector3(0, 0.02, -0.85), Vector3(0.55, 0.12, 0.9), 10)
	for side: float in [-1.0, 1.0]:
		var fang := ModelKit.part(jaw, ModelKit.cyl(0.0, 0.05, 0.14), cloud, Vector3(side * 0.24, 0.07, -1.25))
		fang.rotation.x = 0.1
	# The inhale: wisps curling in toward the mouth.
	var inhale := ModelKit.pivot(head, Vector3(0, -0.1, -1.6))
	inhale.name = "inhale"
	inhale.visible = false
	for k in 5:
		var a := TAU * k / 5.0
		var pts: Array[Vector3] = []
		for j in 6:
			var u := j / 5.0
			var rr := lerpf(1.6, 0.2, u)
			pts.append(Vector3(cos(a + u * 1.2) * rr, sin(a + u * 1.2) * rr * 0.6, -lerpf(1.8, 0.1, u)))
		_strand(inhale, breath, pts, 0.04, 0.09, 6)
	# The breath: streamers blowing out along -Z, 8 m long at scale 1.
	var gust := ModelKit.pivot(head, Vector3(0, -0.15, -1.7))
	gust.name = "breath"
	gust.visible = false
	for k in 7:
		var off := Vector3((k - 3) * 0.35, sin(k * 1.7) * 0.4, 0)
		var pts: Array[Vector3] = []
		for j in 7:
			var u := j / 6.0
			pts.append(off * (1.0 + u * 2.5) + Vector3(sin(u * 5.0 + k) * 0.25, 0, -u * 8.0))
		_strand(gust, breath, _smooth(pts, 2), 0.18, 0.05, 6)
	for k in 3:
		var ring := ModelKit.torus(0.5 + k * 0.5, 0.65 + k * 0.55)
		ring.ring_segments = 4
		ModelKit.part(gust, ring, breath, Vector3(0, 0, -1.5 - k * 2.2), Vector3(PI / 2.0, 0, 0), Vector3(1, 0.2, 1))
	return root


# --- 24. Kickers -----------------------------------------------------------------------

## A kicker ramp: the lip at the origin (its top edge across X at lip m up)
## and the run-up back toward +Z over length m, half_width m either side. The
## top curves up like a ski jump: y = lip * (1 - z / length)^2. style:
##   "ramp"     planked wood on stone cheeks, a red lip band, gold chevrons
##              (Thunder Drums' dais kicker, 1.8 m half-width);
##   "ski_jump" bamboo poles running up the curve, lashed, on bamboo legs,
##              its lip turned up more (Bamboo Bend, 1.0 m);
##   "tongue"   a coral-pink dragon tongue with a dark groove, curling up into
##              the lip, between stone jaws with cream fangs (Dragon Spine,
##              1.4 m). Deliberately unlike the dragon tail's flat red tongue.
## "lip": a marker at the lip's centre (-Z out).
static func kicker(style := "ramp", half_width := 1.8, length := 2.0, lip := 0.55) -> Node3D:
	var root := Node3D.new()
	root.name = "Kicker"
	root.set_meta("height", lip + 1.0)
	var m := _mats()
	var steps := 10
	var hw := half_width
	var surf_y := func(z: float) -> float: return lip * pow(1.0 - clampf(z / length, 0.0, 1.0), 2.0)
	match style:
		"ski_jump":
			var poles := maxi(4, int(hw * 2.0 / 0.22))
			var curve: Array[Vector3] = []
			for j in steps + 1:
				var z := length * (1.0 - float(j) / steps)
				curve.append(Vector3(0, surf_y.call(z) as float, z))
			curve.append(Vector3(0, lip + 0.09, -0.12))
			var fr := _frames(curve)
			var tubes := _st()
			for k in poles:
				var x := lerpf(-hw + 0.1, hw - 0.1, float(k) / (poles - 1))
				_tube(tubes, curve, fr[0], fr[1], x, 0.09 + (0.0 if k % 2 == 0 else 0.005), 0.1)
			var bam := ModelKit.mat(BAMBOO)
			bam.vertex_color_use_as_albedo = true
			_add_mesh(root, "poles", tubes, bam)
			_rod(root, m["lacquer"], Vector3(0, lip + 0.12, -0.08), Vector3.RIGHT, 0.08, hw * 2.0 + 0.1)
			for zf: float in [0.15, 0.5, 0.85]:
				var z := length * zf
				_rod(root, m["rope"], Vector3(0, surf_y.call(z) as float + 0.12, z), Vector3.RIGHT, 0.12, hw * 2.0 + 0.05)
				_rod(root, m["bamboo_node"], Vector3(0, surf_y.call(z) as float - 0.02, z), Vector3.RIGHT, 0.08, hw * 2.0 + 0.2)
			for side: float in [-1.0, 1.0]:
				ModelKit.limb(root, m["bamboo"], Vector3(side * (hw - 0.05), 0, 0.05), Vector3(side * (hw - 0.05), lip + 0.05, 0.0), 0.08)
				ModelKit.limb(root, m["bamboo"], Vector3(side * (hw - 0.05), 0, 0.6), Vector3(side * (hw - 0.05), lip * 0.6, 0.3), 0.07)
				_lash(root, m["rope"], Vector3(side * (hw - 0.05), lip * 0.9, 0.02), Vector3.UP, 0.08)
		"tongue":
			var stone := ModelKit.mat(DSTONE)
			var stone_d := ModelKit.mat(DSTONE_DARK)
			var tongue := ModelKit.mat(Color("d9687c"))
			tongue.cull_mode = BaseMaterial3D.CULL_DISABLED
			var groove := ModelKit.mat(Color("8a2f43"))
			var st := _st()
			for j in steps:
				var z0 := length * (1.0 - float(j) / steps)
				var z1 := length * (1.0 - float(j + 1) / steps)
				for k in 8:
					var x0 := lerpf(-hw, hw, k / 8.0)
					var x1 := lerpf(-hw, hw, (k + 1) / 8.0)
					var bulge := func(x: float) -> float: return 0.08 * (1.0 - pow(x / hw, 2.0))
					var a := Vector3(x0, surf_y.call(z0) as float + bulge.call(x0) as float, z0)
					var b := Vector3(x1, surf_y.call(z0) as float + bulge.call(x1) as float, z0)
					var c := Vector3(x1, surf_y.call(z1) as float + bulge.call(x1) as float, z1)
					var d := Vector3(x0, surf_y.call(z1) as float + bulge.call(x0) as float, z1)
					var n := (b - a).cross(d - a).normalized()
					if n.y < 0.0:
						n = -n
					for v: Vector3 in [a, c, b, a, d, c]:
						st_add(st, v, n)
			_add_mesh(root, "tongue", st, tongue)
			var gp: Array[Vector3] = []
			for j in steps + 1:
				var z := length * (1.0 - float(j) / steps) * 0.95
				gp.append(Vector3(0, surf_y.call(z) as float + 0.09, z))
			_strand(root, groove, gp, 0.05, 0.05, 6)
			# The tongue's forked tip, rolled under the lip.
			for side: float in [-1.0, 1.0]:
				_strand(root, tongue, [Vector3(side * hw * 0.3, lip - 0.02, -0.02), Vector3(side * hw * 0.5, lip - 0.05, -0.25),
					Vector3(side * hw * 0.6, lip - 0.3, -0.3), Vector3(side * hw * 0.5, lip - 0.45, -0.12)] as Array[Vector3], 0.12, 0.05, 8)
			# The stone lower jaw round it: thick sides, a chin, fangs pointing up.
			for side: float in [-1.0, 1.0]:
				_blob(root, stone, Vector3(side * (hw + 0.28), lip * 0.35, length * 0.45), Vector3(0.6, lip + 0.35, length * 1.1), 12)
				_blob(root, stone_d, Vector3(side * (hw + 0.35), 0.06, length * 0.5), Vector3(0.85, 0.25, length * 1.15), 10)
				for k in 3:
					var z := length * (0.12 + k * 0.32)
					var fang := ModelKit.part(root, ModelKit.cyl(0.0, 0.12, 0.38 - k * 0.06), m["cream"],
						Vector3(side * (hw + 0.15), surf_y.call(z) as float + 0.35, z))
					fang.rotation.z = side * 0.25
			_blob(root, stone, Vector3(0, lip * 0.35, -0.15), Vector3(hw * 2.0 + 0.4, lip * 0.75, 0.5), 12)
		_:
			var st := _st()
			for j in steps:
				var z0 := length * (1.0 - float(j) / steps)
				var z1 := length * (1.0 - float(j + 1) / steps)
				var a := Vector3(-hw, surf_y.call(z0) as float, z0)
				var b := Vector3(hw, surf_y.call(z0) as float, z0)
				var c := Vector3(hw, surf_y.call(z1) as float, z1)
				var d := Vector3(-hw, surf_y.call(z1) as float, z1)
				var n := (b - a).cross(d - a).normalized()
				if n.y < 0.0:
					n = -n
				var shade := 1.0 if j % 2 == 0 else 0.85
				for v: Vector3 in [a, c, b, a, d, c]:
					st_add(st, v, n, shade)
			var wood := ModelKit.mat(WOOD_LIGHT)
			wood.vertex_color_use_as_albedo = true
			_add_mesh(root, "boards", st, wood)
			# Stone cheeks: a wedge each side, and the lip's front face.
			for side: float in [-1.0, 1.0]:
				var cheek := _st()
				var x := side * (hw + 0.12)
				for j in steps:
					var z0 := length * (1.0 - float(j) / steps)
					var z1 := length * (1.0 - float(j + 1) / steps)
					for v: Vector3 in [Vector3(x, 0, z0), Vector3(x, surf_y.call(z0) as float + 0.08, z0), Vector3(x, surf_y.call(z1) as float + 0.08, z1),
							Vector3(x, 0, z0), Vector3(x, surf_y.call(z1) as float + 0.08, z1), Vector3(x, 0, z1)]:
						st_add(cheek, v, Vector3(side, 0, 0))
				var cm := ModelKit.mat(STONE)
				cm.cull_mode = BaseMaterial3D.CULL_DISABLED
				_add_mesh(root, "cheek_%d" % int(side + 1.0), cheek, cm)
				ModelKit.part(root, ModelKit.box(Vector3(0.26, 0.1, length + 0.1)), m["stone_light"], Vector3(side * (hw + 0.12), 0.05, length * 0.5))
			ModelKit.part(root, ModelKit.box(Vector3(hw * 2.0 + 0.36, lip, 0.12)), m["stone"], Vector3(0, lip * 0.5, -0.06))
			ModelKit.part(root, ModelKit.box(Vector3(hw * 2.0 + 0.1, 0.1, 0.22)), m["lacquer"], Vector3(0, lip + 0.01, -0.04))
			var arrow := ModelKit.metal(GOLD)
			for zf: float in [0.35, 0.7]:
				var z := length * zf
				var slope := atan(2.0 * lip * (1.0 - zf) / length)
				var holder := ModelKit.pivot(root, Vector3(0, surf_y.call(z) as float + 0.015, z), Vector3(slope, 0, 0))
				_chevron(holder, arrow, Vector3.ZERO, minf(hw * 1.2, 1.4), 0.12)
	var mark := ModelKit.pivot(root, Vector3(0, lip, 0))
	mark.name = "lip"
	return root


# --- 25. Front-runner lantern ----------------------------------------------------------

## The Front-runner's red paper lantern, to bob over its head: origin at the
## lantern's foot (put it about 0.35 m over the fighter's head_top). A ribbed
## red lantern 0.7 m tall at size 1 (1 m at the default 1.4, to read in a
## scramble) with gold caps, a gold band and a tassel; its top
## cap is a gold ring round a red disc so it reads from the match camera.
## "lantern" bobs and sways; "puff" (hidden) is the smoke puff when it blows
## out; "glow_mat".
static func front_runner_lantern(size := 1.4) -> Node3D:
	var root := Node3D.new()
	root.name = "FrontRunnerLantern"
	root.set_meta("height", 1.0 * size)
	var m := _mats()
	var paper := _glow(Color("c8281e"), Color("ff4a2a"), 0.8)
	paper.vertex_color_use_as_albedo = true
	root.set_meta("glow_mat", paper)
	var lantern := ModelKit.pivot(root, Vector3.ZERO)
	lantern.name = "lantern"
	lantern.scale = Vector3.ONE * size
	var prof: Array[Vector2] = []
	var shades: Array[float] = []
	for j in 9:
		var u := j / 8.0
		prof.append(Vector2(0.2 + sin(u * PI) * 0.17, 0.12 + u * 0.56))
		if j > 0:
			shades.append(0.7 if j % 2 == 0 else 1.0)
	var body := _st()
	_lathe(body, prof, 0.0, TAU, 16, shades)
	_add_mesh(lantern, "paper", body, paper)
	ModelKit.part(lantern, ModelKit.cyl(0.22, 0.2, 0.08), m["gold"], Vector3.UP * 0.1)
	ModelKit.part(lantern, ModelKit.cyl(0.2, 0.22, 0.08), m["gold"], Vector3.UP * 0.71)
	ModelKit.part(lantern, ModelKit.cyl(0.13, 0.13, 0.02), m["lacquer"], Vector3.UP * 0.755)
	ModelKit.part(lantern, ModelKit.torus(0.36, 0.4), m["gold"], Vector3.UP * 0.4, Vector3.ZERO, Vector3(1, 0.5, 1))
	ModelKit.part(lantern, ModelKit.torus(0.04, 0.07), m["gold"], Vector3.UP * 0.82, Vector3(PI / 2.0, 0, 0))
	ModelKit.part(lantern, ModelKit.sphere(0.04), m["gold"], Vector3.UP * 0.03)
	ModelKit.part(lantern, ModelKit.cyl(0.015, 0.06, 0.22), m["lacquer_dark"], Vector3.UP * -0.09)
	var puff := ModelKit.pivot(root, Vector3.UP * 0.4 * size)
	puff.name = "puff"
	puff.scale = Vector3.ONE * size
	puff.visible = false
	var smoke := _clear(Color(0.75, 0.74, 0.72, 0.7))
	for k in 5:
		var a := TAU * k / 5.0
		_blob(puff, smoke, Vector3(cos(a) * 0.22, 0.1 + (k % 2) * 0.15, sin(a) * 0.22), Vector3.ONE * 0.4, 8)
	return root
