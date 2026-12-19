class_name GolfFuProps
extends RefCounted
## Golf-Fu course obstacles (client only, look only): models for obstacles
## that no course uses yet. They are built from ModelKit parts the way
## golf_fu.gd builds its bumpers, Risers and Sliders. Nothing here is wired
## into a course or the simulation.
##
## Every builder returns a fresh Node3D. Units are metres, Y is up, the origin is
## on the fairway (y = 0 is the fairway's top), and front is -Z. A part that
## moves is its own named node, which the view turns or scales from its rest pose:
##   mook_jong()     "arms": turns about Y (rest: the first arm points along -Z)
##   water_wheel()   "wheel": turns about X at the axle (WHEEL_AXLE_Y up)
##   taiko_drum()    "skin": scale its Y to squash (origin on the rim plane)
##   dragon_head()   "jaw": the lower jaw, which tips about X at the back hinge.
##                   rotation.x = 0 is open (flush, DRAGON_MOUTH_OPEN under the
##                   palate) and DRAGON_JAW_SHUT is shut. "eye_l"/"eye_r" glow
##                   (own materials). Markers "mouth" and "throat" sit at the
##                   ball's centre height.
##   dragon_tail()   "vent": a marker at the ball's centre in the vent, its -Z out
##   plank(length)   one bridge piece, length along Z, centred, top at y = 0
##   koi_pond(rx, rz) a sunk oval: "water", "pad_<i>", "koi_<i>"
##   gutter(length, style, bend)  one channel tile from z = 0 toward -Z;
##                   gutter_end() gives where the next tile starts.
## Call ModelKit.merge(root, key, height) on a finished prop to bake its still
## parts. Give each size its own key: plank, pond and gutter shapes depend on
## their arguments.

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

## The mook jong's arm tips reach this far from the post's axis (m), and the
## heights of its three arms: across the ball (0.65 m up) and a fighter's body.
const MOOK_SWEEP := 1.2
const MOOK_ARM_Y: Array[float] = [0.45, 0.85, 1.25]
## The water wheel: its radius (m), and its axle's height, set so the paddles
## dip 0.1 m under the gutter's water.
const WHEEL_RADIUS := 1.75
const WHEEL_AXLE_Y := WHEEL_RADIUS - 0.38
const WHEEL_WIDTH := 1.15
const WHEEL_PADDLES := 10
## The taiko: radius and how far its rim stands above the fairway.
const TAIKO_RADIUS := 1.25
const TAIKO_RAISE := 0.14
## The dragon head: the mouth's floor is this wide between the lower teeth, and
## it is this tall when open; the jaw's hinge, and the angle (rad) that shuts it.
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
## The plank: width, board thickness, and spacing of its battens and lashings.
const PLANK_WIDTH := 2.6
const PLANK_THICK := 0.14
const PLANK_LASH_STEP := 1.3
## The gutter: outer and inner width, water and floor depth, and the length of
## one tile. Each tile is built from GUTTER_SLICE-long slices, so it can bend.
const GUTTER_WIDTH := 1.8
const GUTTER_INNER := 1.5
const GUTTER_WATER_Y := -0.28
const GUTTER_FLOOR_Y := -0.48
const GUTTER_TILE := 2.0
const GUTTER_SLICE := 0.5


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


## Moves a temporary slice's parts up into parent, through the slice's
## transform, so a tile's parts all sit under one node and merge together.
static func _flatten(slice: Node3D, parent: Node3D) -> void:
	for c in slice.get_children():
		var n := c as Node3D
		slice.remove_child(n)
		n.transform = slice.transform * n.transform
		parent.add_child(n)
	slice.free()


## A rope lashing: a flat band of rope round something, in the plane whose
## normal is axis.
static func _lash(parent: Node3D, m: Material, at: Vector3, axis: Vector3, r: float, wraps := 2) -> void:
	for k in wraps:
		var band := ModelKit.torus(r, r + 0.045)
		var off := axis.normalized() * (float(k) - (wraps - 1) * 0.5) * 0.06
		var mi := ModelKit.part(parent, band, m, at + off)
		mi.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))


# --- 1. Wooden training dummy (mook jong) -------------------------------------

## A wing chun dummy: a lacquer-capped post on a stone plinth, and three
## wooden arms on a sleeve that spins round it ("arms"). The arms sit at ball
## height and at a fighter's body height. Each ends in a knob with a red wrap,
## which shows from the match camera.
static func mook_jong() -> Node3D:
	var root := Node3D.new()
	root.name = "MookJong"
	var m := _mats()
	var plinth := ModelKit.cyl(0.55, 0.64, 0.18)
	plinth.radial_segments = 8
	ModelKit.part(root, plinth, m["stone"], Vector3.UP * 0.09)
	var step := ModelKit.cyl(0.38, 0.46, 0.1)
	step.radial_segments = 8
	ModelKit.part(root, step, m["stone_light"], Vector3.UP * 0.23)
	var top := 2.0
	ModelKit.part(root, ModelKit.cyl(0.19, 0.23, top - 0.28), m["wood"], Vector3.UP * (0.28 + (top - 0.28) * 0.5))
	for y: float in [0.32, 1.62]:
		ModelKit.part(root, ModelKit.torus(0.2, 0.26), m["iron"], Vector3.UP * y)
	# A red lacquer cap with a gold knob on top: what the camera sees of the post.
	ModelKit.part(root, ModelKit.cyl(0.24, 0.27, 0.16), m["lacquer"], Vector3.UP * (top + 0.02))
	ModelKit.part(root, ModelKit.cyl(0.12, 0.2, 0.1), m["lacquer_dark"], Vector3.UP * (top + 0.15))
	ModelKit.part(root, ModelKit.sphere(0.1), m["gold"], Vector3.UP * (top + 0.25))
	var arms := ModelKit.pivot(root, Vector3.ZERO)
	arms.name = "arms"
	for i in 3:
		var angle := TAU * i / 3.0
		var out := Vector3(-sin(angle), 0, -cos(angle))
		var y := MOOK_ARM_Y[i]
		var at := Vector3.UP * y
		# The sleeve the arm is socketed into, round the post.
		ModelKit.part(arms, ModelKit.cyl(0.27, 0.27, 0.22), m["wood_dark"], at)
		ModelKit.part(arms, ModelKit.torus(0.26, 0.3), m["gold"], at + Vector3.UP * 0.11)
		var knob := MOOK_SWEEP - 0.15
		ModelKit.limb(arms, m["wood_light"], at + out * 0.25, at + out * (knob - 0.1), 0.1)
		ModelKit.part(arms, ModelKit.sphere(0.15), m["wood"], at + out * knob)
		_rod(arms, m["lacquer"], at + out * (knob - 0.32), out, 0.125, 0.22)
		_lash(arms, m["rope"], at + out * 0.42, out, 0.1)
	return root


# --- 2. Bamboo water-wheel -----------------------------------------------------

## A big wheel of bamboo spokes and wooden paddles ("wheel", turning about X),
## held on two bamboo A-frames either side of a stream gutter running along Z.
## The paddles dip into the gutter's water. with_gutter adds two gutter tiles
## under it, centred.
static func water_wheel(with_gutter := true, style := "bamboo") -> Node3D:
	var root := Node3D.new()
	root.name = "WaterWheel"
	var m := _mats()
	if with_gutter:
		var g := gutter(GUTTER_TILE * 2.0, style)
		g.position = Vector3(0, 0, GUTTER_TILE)
		root.add_child(g)
	var axle_y := WHEEL_AXLE_Y
	var half := WHEEL_WIDTH * 0.5
	# The frames: an A of bamboo each side, outside the gutter, on stone feet.
	var fx := GUTTER_WIDTH * 0.5 + 0.32
	for side: float in [-1.0, 1.0]:
		var x := side * fx
		var apex := Vector3(x, axle_y + 0.22, 0)
		for end: float in [-1.0, 1.0]:
			var foot := Vector3(x, 0.0, end * 1.25)
			var block := ModelKit.box(Vector3(0.42, 0.22, 0.42))
			ModelKit.part(root, block, m["stone"], foot + Vector3.UP * 0.11)
			ModelKit.limb(root, m["bamboo"], foot + Vector3.UP * 0.2, apex, 0.1)
			for t: float in [0.3, 0.62]:
				ModelKit.part(root, ModelKit.cyl(0.115, 0.115, 0.05), m["bamboo_node"],
					(foot + Vector3.UP * 0.2).lerp(apex, t)).basis = Basis(Quaternion(Vector3.UP, (apex - foot).normalized()))
		_rod(root, m["bamboo"], Vector3(x, 0.75, 0), Vector3.BACK, 0.075, 1.9)
		_lash(root, m["rope"], Vector3(x, 0.75, -0.66), Vector3.BACK, 0.08)
		_lash(root, m["rope"], Vector3(x, 0.75, 0.66), Vector3.BACK, 0.08)
		# The bearing: a wooden block with a rope lashing over the axle.
		ModelKit.part(root, ModelKit.box(Vector3(0.34, 0.3, 0.42)), m["wood_dark"], Vector3(x, axle_y, 0))
		_lash(root, m["rope"], Vector3(x, axle_y + 0.12, 0), Vector3.RIGHT, 0.2)
		ModelKit.part(root, ModelKit.sphere(0.13), m["bamboo_node"], apex + Vector3.UP * 0.06)
	var wheel := ModelKit.pivot(root, Vector3(0, axle_y, 0))
	wheel.name = "wheel"
	_rod(wheel, m["wood_dark"], Vector3.ZERO, Vector3.RIGHT, 0.09, fx * 2.0 + 0.3)
	_rod(wheel, m["wood"], Vector3.ZERO, Vector3.RIGHT, 0.3, WHEEL_WIDTH * 0.8)
	_rod(wheel, m["lacquer"], Vector3.ZERO, Vector3.RIGHT, 0.32, 0.12)
	var rim := WHEEL_RADIUS - 0.45
	for side: float in [-1.0, 1.0]:
		var ring := ModelKit.part(wheel, ModelKit.torus(rim - 0.07, rim + 0.07), m["bamboo"], Vector3(side * half, 0, 0))
		ring.rotation = Vector3(0, 0, PI / 2.0)
		for k in 8:
			var a := TAU * (k + 0.5) / 8.0
			var d := Vector3(0, cos(a), sin(a))
			ModelKit.limb(wheel, m["bamboo"], Vector3(side * half * 0.8, 0, 0) + d * 0.3, Vector3(side * half, 0, 0) + d * rim, 0.055)
	for k in WHEEL_PADDLES:
		var a := TAU * k / WHEEL_PADDLES
		var d := Vector3(0, cos(a), sin(a))
		var paddle := ModelKit.part(wheel, ModelKit.box(Vector3(WHEEL_WIDTH + 0.1, 0.62, 0.07)), m["wood_light"],
			d * (WHEEL_RADIUS - 0.31))
		paddle.rotation = Vector3(a, 0, 0)
		var stay := ModelKit.part(wheel, ModelKit.box(Vector3(0.08, 0.5, 0.09)), m["wood_dark"], d * (WHEEL_RADIUS - 0.62))
		stay.rotation = Vector3(a, 0, 0)
		for side: float in [-1.0, 1.0]:
			ModelKit.part(wheel, ModelKit.sphere(0.075), m["rope"], d * rim + Vector3(side * half, 0, 0))
	return root


# --- 3. Taiko drum trampoline ------------------------------------------------------

## A big drum set into the fairway, its lacquered rim standing TAIKO_RAISE
## proud, studded with brass tacks and ringed with flagstones. Its skin is
## "skin": origin on the rim plane, so scaling its Y squashes it down into the
## drum. The skin is painted with a mitsudomoe (three red tomoe in a ring).
## The body goes 0.9 m down into the slab.
static func taiko_drum(radius := TAIKO_RADIUS) -> Node3D:
	var root := Node3D.new()
	root.name = "TaikoDrum"
	var m := _mats()
	var raise := TAIKO_RAISE
	ModelKit.part(root, ModelKit.cyl(radius + 0.04, radius * 0.9, 0.9), m["wood"], Vector3.UP * (raise - 0.1 - 0.45))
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
		var slab := ModelKit.box(Vector3(0.44, 0.05, (radius + 0.4) * TAU / stones - 0.06))
		var s := ModelKit.part(root, slab, m["stone_light"] if i % 3 else m["stone"],
			Vector3(cos(a) * (radius + 0.34), 0.005, sin(a) * (radius + 0.34)))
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
			ModelKit.part(skin, disc, m["crest"], Vector3(cos(a) * d, lift.call(d) as float, sin(a) * d))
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
static func _pair(parent: Node3D, m: Material, pts: Array[Vector3], r0: float, r1: float, steps := 3) -> void:
	for side: float in [-1.0, 1.0]:
		var mirrored: Array[Vector3] = []
		for p in pts:
			mirrored.append(Vector3(p.x * side, p.y, p.z))
		_strand(parent, m, _smooth(mirrored, steps), r0, r1)


## A cheap tapering strand of low-segment capsules through pts (ModelKit.chain
## sizes segments for fighters, which is too dense for long flowing locks).
static func _strand(parent: Node3D, m: Material, pts: Array[Vector3], r0: float, r1: float) -> void:
	for i in pts.size() - 1:
		var rad := lerpf(r0, r1, float(i) / maxf(1.0, pts.size() - 2.0))
		var d := pts[i + 1] - pts[i]
		var cap := CapsuleMesh.new()
		cap.radius = rad
		cap.height = d.length() + rad * 2.0
		cap.radial_segments = 10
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
	var w := DRAGON_MOUTH_WIDTH * 0.5
	var roof := DRAGON_MOUTH_OPEN + 0.02  # the palate's underside
	# --- The cave of the mouth: dark sides, roof and back, so it reads as a tunnel.
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.box(Vector3(0.1, roof, 2.3)), m["throat"], Vector3(side * (w + 0.32), roof * 0.5, -0.55))
	ModelKit.part(root, ModelKit.box(Vector3(w * 2.0 + 0.7, roof, 0.1)), m["throat"], Vector3(0, roof * 0.5, 0.62))
	ModelKit.part(root, ModelKit.box(Vector3(w * 2.0 + 0.7, 0.012, 1.0)), m["throat"], Vector3(0, 0.005, 0.15))
	ModelKit.part(root, ModelKit.box(Vector3(w * 2.0 + 0.7, 0.1, 2.9)), m["lacquer_dark"], Vector3(0, roof + 0.05, -0.85))
	# --- Cheeks framing the mouth, down to the fairway, with flame beards.
	for side: float in [-1.0, 1.0]:
		ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(side * (w + 0.75), 0.95, -0.55), Vector3.ZERO,
			Vector3(0.5, 1.05, 1.35))
		ModelKit.part(root, ModelKit.sphere(1.0), m["d_dark"], Vector3(side * (w + 0.82), 0.25, -0.5), Vector3.ZERO,
			Vector3(0.55, 0.35, 1.45))
		for k in 3:
			var z := -1.35 + k * 0.45
			var lock: Array[Vector3] = [Vector3(w + 1.15, 1.05 - k * 0.15, z), Vector3(w + 1.55, 0.75 - k * 0.1, z - 0.1),
				Vector3(w + 1.75, 0.35, z + 0.05), Vector3(w + 1.6, 0.08, z + 0.3)]
			_pair(root, m["flame"] if k != 1 else m["flame_tip"], lock, 0.16, 0.05)
	# --- The long snout over the mouth, its upper lip curling up at the front.
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(0, roof + 0.42, -1.25), Vector3.ZERO, Vector3(1.3, 0.48, 1.55))
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_light"], Vector3(0, roof + 0.75, -1.45), Vector3.ZERO, Vector3(0.75, 0.25, 1.15))
	var lip: Array[Vector3] = [Vector3(w + 0.35, roof + 0.05, 0.1), Vector3(w + 0.38, roof + 0.02, -1.3),
		Vector3(w + 0.1, roof + 0.08, -2.45), Vector3(0.55, roof + 0.3, -2.85), Vector3(0.0, roof + 0.38, -2.92)]
	_pair(root, m["lacquer"], lip, 0.17, 0.15, 4)
	# Upper teeth: fangs at the corners, a short row across the front.
	for k in 6:
		var x := lerpf(-w + 0.15, w - 0.15, k / 5.0)
		var fang := k == 0 or k == 5
		var tall := 0.48 if fang else 0.18
		var z := -2.55 + absf(x) * 0.25
		ModelKit.part(root, ModelKit.cyl(0.11 if fang else 0.08, 0.0, tall), m["cream"], Vector3(x, roof - tall * 0.5, z))
	# The nose: a big bulb on the snout's tip with curled, gold-rimmed nostrils.
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(0, roof + 0.62, -2.55), Vector3.ZERO, Vector3(0.85, 0.42, 0.5))
	for side: float in [-1.0, 1.0]:
		var nose := Vector3(side * 0.38, roof + 0.78, -2.78)
		ModelKit.part(root, ModelKit.sphere(0.22), m["d_light"], nose)
		ModelKit.facing(root, ModelKit.sphere(0.1), m["socket"], nose + Vector3(side * 0.04, 0.02, -0.17),
			Vector3(side * 0.3, 0.4, -0.85), Vector3(1.4, 0.55, 0.5), side * 0.5)
	var curl: Array[Vector3] = [Vector3(0.45, roof + 0.95, -2.7), Vector3(0.62, roof + 1.15, -2.45), Vector3(0.5, roof + 1.22, -2.2),
		Vector3(0.36, roof + 1.1, -2.15)]
	_pair(root, m["flame_tip"], curl, 0.08, 0.05)
	# --- The skull, a heavy brow ridge, and the eyes under it.
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(0, 2.45, 0.2), Vector3.ZERO, Vector3(1.5, 0.85, 1.3))
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(side * 0.82, 2.5, -0.78)
		ModelKit.part(root, ModelKit.sphere(0.36), m["d_dark"], eye + Vector3(side * 0.02, 0.0, 0.1), Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
		var ball := ModelKit.part(root, ModelKit.sphere(0.3), m["d_eye"].duplicate() as Material, eye + Vector3(side * 0.05, 0, -0.08))
		ball.name = "eye_r" if side > 0.0 else "eye_l"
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
		Vector3(2.35, roof - 0.2, -1.6), Vector3(2.55, roof - 0.55, -0.7), Vector3(2.9, roof - 0.5, 0.1)]
	_pair(root, m["gold"], whisker, 0.08, 0.035, 4)
	# --- The flame mane, flowing back from behind the jaw and over the neck.
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(0, 1.55, 1.55), Vector3.ZERO, Vector3(1.4, 1.45, 1.1))
	for k in 5:
		var s := float(k)
		var mane: Array[Vector3] = [Vector3(0.55 + s * 0.22, 3.0 - s * 0.32, 0.6 + s * 0.05),
			Vector3(1.0 + s * 0.24, 3.15 - s * 0.38, 1.35 + s * 0.05), Vector3(1.35 + s * 0.22, 2.75 - s * 0.42, 2.05),
			Vector3(1.4 + s * 0.15, 2.3 - s * 0.45, 2.55)]
		_pair(root, m["flame"] if k % 2 == 0 else m["flame_tip"], mane, 0.26 - s * 0.02, 0.04, 4)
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
	ModelKit.part(root, ModelKit.sphere(1.0), m["d_stone"], Vector3(0, 0.8, 1.45), Vector3.ZERO, Vector3(1.2, 1.0, 0.95))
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
		_strand(root, m["flame"] if k % 2 == 0 else m["flame_tip"], _smooth(lock, 4), 0.17, 0.04)
	ModelKit.part(root, ModelKit.sphere(0.5), m["moss"], Vector3(-0.55, 1.6, 1.15), Vector3.ZERO, Vector3(1.0, 0.25, 0.9))
	var vent := ModelKit.pivot(root, Vector3(0, Rules.GONG_BALL_RADIUS, front))
	vent.name = "vent"
	return root


# --- 5. Plank bridge ------------------------------------------------------------------

## One plank bridge piece, PLANK_WIDTH across (X) and length long (Z),
## centred, its top at y = 0: four long boards with staggered joints, on
## battens underneath, with rope lashings every PLANK_LASH_STEP. Nothing is
## scaled: boards are cut and lashings spaced at fixed steps, so any length
## looks the same. No rails.
static func plank(length: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Plank"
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
	return root


# --- 6. Koi pond -----------------------------------------------------------------------

## A sunk oval pond rx by rz (to the rim stones' middle): rounded stones round
## the edge spaced by arc length, the water 0.14 m under the fairway
## ("water", see-through), a dark bed, lily pads ("pad_<i>", some with a lotus)
## and koi ("koi_<i>", nose along -Z) under the water. The ground needs a hole
## of rx - 0.15 by rz - 0.15 for it. seed varies the stones, pads and fish.
static func koi_pond(rx := 3.0, rz := 3.0, koi := 4, pads := 6, seed := 7) -> Node3D:
	var root := Node3D.new()
	root.name = "KoiPond"
	var m := _mats()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var inner := Vector2(rx - 0.15, rz - 0.15)
	var wall := ModelKit.cyl(1.0, 1.0, 0.6)
	wall.cap_top = false
	wall.cap_bottom = false
	wall.radial_segments = 48
	ModelKit.part(root, wall, m["bank"], Vector3.UP * -0.3, Vector3.ZERO, Vector3(inner.x, 1, inner.y))
	var bed := ModelKit.cyl(1.0, 1.0, 0.02)
	bed.radial_segments = 48
	ModelKit.part(root, bed, m["deep"], Vector3.UP * -0.58, Vector3.ZERO, Vector3(inner.x, 1, inner.y))
	var water := ModelKit.part(root, bed, m["water"], Vector3.UP * -0.14, Vector3.ZERO, Vector3(inner.x, 1, inner.y))
	water.name = "water"
	water.set_meta("keep", true)
	# Rim stones by arc length round the ellipse.
	var pts: Array[Vector2] = []
	var lens: Array[float] = [0.0]
	var fine := 256
	for i in fine + 1:
		var a := TAU * i / fine
		pts.append(Vector2(cos(a) * rx, sin(a) * rz))
		if i > 0:
			lens.append(lens[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := lens[fine]
	var count := maxi(8, int(round(total / 0.62)))
	var j := 0
	for i in count:
		var s := total * i / count
		while j < fine - 1 and lens[j + 1] < s:
			j += 1
		var t := (s - lens[j]) / maxf(0.0001, lens[j + 1] - lens[j])
		var p := pts[j].lerp(pts[j + 1], t)
		var tangent := (pts[j + 1] - pts[j]).normalized()
		var big := i % 5 == 2
		var long := (total / count) * (0.62 if big else 0.56) * rng.randf_range(0.95, 1.1)
		var tall := rng.randf_range(0.16, 0.22) * (1.5 if big else 1.0)
		var deep := rng.randf_range(0.3, 0.38) * (1.25 if big else 1.0)
		var tone: Material = m["stone"] if i % 3 != 1 else (m["stone_light"] if i % 2 else m["stone_dark"])
		var stone := _blob(root, tone, Vector3(p.x, 0.02, p.y), Vector3.ONE, 10)
		stone.basis = Basis(Vector3.UP, -tangent.angle()) * Basis.from_scale(Vector3(long * 2.0, tall * 2.0, deep * 2.0))
		if i % 4 == 0:
			_blob(root, m["moss"], Vector3(p.x, 0.02 + tall * 0.75, p.y), Vector3(0.36, 0.12, 0.32), 8)
	# Lily pads on the water, a lotus on some.
	for i in pads:
		var a := TAU * (i + rng.randf_range(0.1, 0.6)) / pads
		var d := rng.randf_range(0.45, 0.8)
		var pad := ModelKit.pivot(root, Vector3(cos(a) * inner.x * d, -0.12, sin(a) * inner.y * d), Vector3(0, rng.randf() * TAU, 0))
		pad.name = "pad_%d" % i
		var size := rng.randf_range(0.45, 0.68)
		ModelKit.part(pad, _fan(size, 0.35, TAU - 0.1), m["pad"], Vector3.ZERO)
		ModelKit.part(pad, _fan(size * 0.55, 0.35, TAU - 0.1, 10), m["pad_dark"], Vector3.UP * 0.006)
		if i % 3 == 0:
			for k in 6:
				var pa := TAU * k / 6.0
				var petal := _blob(pad, m["lotus"], Vector3.ZERO, Vector3.ONE * 0.2, 8)
				petal.position = Vector3(cos(pa) * 0.09, 0.08, sin(pa) * 0.09)
				petal.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(pa), 1.6, sin(pa)).normalized())) * Basis.from_scale(Vector3(0.12, 0.26, 0.07))
			ModelKit.part(pad, ModelKit.sphere(0.06), m["koi_gold"], Vector3.UP * 0.08)
	# Koi under the water.
	var coats: Array = [["koi_orange", "koi_white"], ["koi_white", "koi_orange"], ["koi_gold", "koi_white"], ["koi_white", "koi_black"]]
	for i in koi:
		var a := TAU * (i + 0.3) / koi + rng.randf_range(-0.3, 0.3)
		var d := rng.randf_range(0.25, 0.55)
		var fish := ModelKit.pivot(root, Vector3(cos(a) * inner.x * d, -0.24, sin(a) * inner.y * d),
			Vector3(0, a + PI * 0.5 + rng.randf_range(-0.5, 0.5), 0))
		fish.name = "koi_%d" % i
		var coat: Array = coats[i % coats.size()]
		var body: Material = m[coat[0]]
		var spot: Material = m[coat[1]]
		_blob(fish, body, Vector3.ZERO, Vector3(0.34, 0.16, 0.84))
		_blob(fish, spot, Vector3(0.0, 0.035, -0.12), Vector3(0.24, 0.11, 0.28), 8)
		_blob(fish, spot, Vector3(0.04, 0.03, 0.14), Vector3(0.18, 0.1, 0.2), 8)
		ModelKit.part(fish, _fan(0.26, PI * 0.5 - 0.6, PI * 0.5 + 0.6, 6), body, Vector3(0, 0.0, 0.36))
		for side: float in [-1.0, 1.0]:
			var fin := ModelKit.part(fish, _fan(0.12, -0.6, 0.6, 4), body, Vector3(side * 0.12, -0.01, -0.12))
			fin.rotation = Vector3(0, 0.0 if side > 0 else PI, 0)
	return root


# --- 7. Stream gutter ----------------------------------------------------------------

## Where the next tile starts, relative to this one's origin: a tile runs
## from z = 0 toward -Z, curving left (toward -X) by bend radians over its length.
static func gutter_end(length := GUTTER_TILE, bend := 0.0) -> Transform3D:
	return _arc(length, bend, length)


static func _arc(length: float, bend: float, s: float) -> Transform3D:
	if absf(bend) < 0.0001:
		return Transform3D(Basis.IDENTITY, Vector3(0, 0, -s))
	var rc := length / bend
	var t := s / rc
	return Transform3D(Basis(Vector3.UP, t), Vector3(rc * (cos(t) - 1.0), 0, -rc * sin(t)))


## One stream-channel tile, GUTTER_WIDTH wide, its lips flush with the fairway
## and its water at GUTTER_WATER_Y, the ends open so tiles butt up end to end
## (gutter_end). style "stone": carved stone walls with jointed lip blocks;
## "bamboo": a trough of bamboo poles laid along the stream in a U, tied with
## rope. The ground needs a slot GUTTER_WIDTH wide for it. "flow" holds the
## water's light streaks, to slide along -Z.
static func gutter(length := GUTTER_TILE, style := "stone", bend := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Gutter"
	var m := _mats()
	var flow := Node3D.new()
	flow.name = "flow"
	var slices := maxi(1, int(round(length / GUTTER_SLICE)))
	var ds := length / slices
	var half := GUTTER_INNER * 0.5
	var outer := GUTTER_WIDTH * 0.5
	for k in slices:
		var frame := _arc(length, bend, (k + 0.5) * ds)
		var slice := Node3D.new()
		slice.transform = frame
		root.add_child(slice)
		var bendk := bend / length  # curvature: a part x across (outside of a left bend) is (1 + x * k) times as long
		var long := func(x: float, pad: float) -> float: return ds * (1.0 + x * bendk) + pad
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(GUTTER_INNER, long.call(0.0, 0.0) as float)
		ModelKit.part(slice, sheet, m["water"], Vector3(0, GUTTER_WATER_Y, 0))
		if style == "bamboo":
			# Poles round a U, each slice one bamboo internode, a node ring at its end.
			var poles := 11
			for p in poles:
				var phi := lerpf(-PI * 0.5, PI * 0.5, float(p) / (poles - 1))
				var x := sin(phi) * (outer - 0.11)
				var y := -cos(phi) * 0.5 + 0.0
				var pr := 0.115
				var seg := long.call(x, 0.0) as float
				_rod(slice, m["bamboo"], Vector3(x, y, 0), Vector3.BACK, pr, seg - 0.03)
				ModelKit.part(slice, ModelKit.cyl(pr + 0.018, pr + 0.018, 0.05), m["bamboo_node"], Vector3(x, y, seg * 0.5 - 0.025),
					Vector3(PI / 2.0, 0, 0))
			ModelKit.part(slice, ModelKit.box(Vector3(GUTTER_INNER - 0.2, 0.05, long.call(0.0, 0.02) as float)), m["deep"],
				Vector3(0, -0.47, 0))
			if k % 2 == 0:
				var tie: Array[Vector3] = []
				for p in 7:
					var phi := lerpf(-PI * 0.5, PI * 0.5, p / 6.0)
					tie.append(Vector3(sin(phi) * (outer + 0.02), -cos(phi) * 0.5 - 0.0 + (0.1 if p == 0 or p == 6 else 0.0), 0.0))
				ModelKit.chain(slice, m["rope"], tie, 0.035, 0.035)
		else:
			for side: float in [-1.0, 1.0]:
				var x := side * (half + outer) * 0.5
				ModelKit.part(slice, ModelKit.box(Vector3(outer - half, 0.6, long.call(x, 0.02) as float)), m["stone"],
					Vector3(x, -0.26, 0))
				# Lip blocks, a little proud, one per slice with a joint between.
				var lip := ModelKit.box(Vector3(outer - half + 0.08, 0.08, long.call(x, 0.0) as float - 0.035))
				ModelKit.part(slice, lip, m["stone_light"], Vector3(x - side * 0.02, 0.04, 0))
				ModelKit.part(slice, ModelKit.box(Vector3(0.05, 0.012, long.call(x, 0.0) as float * 0.6)), m["stone_dark"],
					Vector3(x - side * 0.02, 0.083, 0))
			ModelKit.part(slice, ModelKit.box(Vector3(GUTTER_INNER, 0.08, long.call(0.0, 0.02) as float)), m["deep"],
				Vector3(0, GUTTER_FLOOR_Y - 0.04, 0))
			if k % 2 == 0:
				_blob(slice, m["moss"], Vector3(-outer + 0.12, 0.06, 0.1), Vector3(0.24, 0.1, 0.4), 8)
		_flatten(slice, root)
		# Light streaks on the water.
		var streaks := Node3D.new()
		streaks.transform = frame
		flow.add_child(streaks)
		for f in 2:
			var fx := (-0.4 + f * 0.75) * half + (0.15 if k % 2 else 0.0)
			ModelKit.part(streaks, ModelKit.box(Vector3(0.05, 0.01, ds * 0.45)), m["cream"],
				Vector3(fx, GUTTER_WATER_Y + 0.006, (f - 0.5) * ds * 0.3))
		_flatten(streaks, flow)
	root.add_child(flow)
	return root
