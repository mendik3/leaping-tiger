class_name FighterDetail
extends RefCounted
## The small things on each Fighter's model (client only): paws and claws, toes,
## tufts of fur, inner ears, folds, trims and stitching on costumes, and the
## finishing touches on each Club. Each builder in client.gd calls its animal's
## function last, with the anchors it built around (a: head centre "c", head
## radius "hr", and its materials). Parts go on the body or on its rig pivots
## (arms, legs), never in place of anything the animation or BalanceTint use.
## ModelKit.merge bakes them with the rest, so they cost no extra draw calls
## beyond their materials.

const K := preload("res://scripts/client/model_kit.gd")


# --- Shared --------------------------------------------------------------------

## The arm's pivot and side (-1 left), from the body's rig.
static func _arm(body: Node3D, side: float) -> Node3D:
	var rig: Dictionary = body.get_meta("rig", {})
	return rig.get("arm_l" if side < 0.0 else "arm_r") as Node3D


static func _leg(body: Node3D, side: float) -> Node3D:
	var rig: Dictionary = body.get_meta("rig", {})
	return rig.get("leg_l" if side < 0.0 else "leg_r") as Node3D


## Where the paw sits at the end of a _arms arm of this length (h * length long).
static func _paw_at(h: float, length: float, side: float, k := 0.96) -> Vector3:
	var axis := Basis.from_euler(Vector3(0, 0, 0.3 * side)) * Vector3.UP
	return -axis * h * length * k


## Round paws at the ends of both arms, with claws (claw_mat, count of them) or none.
static func paws(body: Node3D, r: float, h: float, length: float, m: Material, claw_mat: Material = null,
		claws := 3, size := 0.27) -> void:
	for side: float in [-1.0, 1.0]:
		var arm := _arm(body, side)
		if arm == null:
			continue
		var at := _paw_at(h, length, side)
		K.part(arm, K.sphere(r * size), m, at, Vector3.ZERO, Vector3(1.0, 0.9, 1.1))
		if claw_mat != null:
			for i in claws:
				var x := (float(i) - (claws - 1) * 0.5) * r * 0.1
				K.part(arm, K.cyl(0.0, r * 0.045, r * 0.13), claw_mat, at + Vector3(x, -r * size * 0.55, -r * size * 0.75),
					Vector3(-2.4, 0, 0))


## The centre of a leg's foot part (the first mesh on the hip pivot), in the pivot's frame.
static func _foot(hip: Node3D) -> Vector3:
	for c in hip.get_children():
		if c is MeshInstance3D:
			return (c as MeshInstance3D).position
	return Vector3.ZERO


## Toes (or toenails) along the front of both feet: count of them, size, and how
## far forward (fwd) and down (down) of the foot's centre.
static func toes(body: Node3D, m: Material, count: int, size: float, spread: float, fwd: float, down: float,
		scl := Vector3(1, 0.7, 1)) -> void:
	for side: float in [-1.0, 1.0]:
		var hip := _leg(body, side)
		if hip == null:
			continue
		var f := _foot(hip)
		for i in count:
			var u := (float(i) - (count - 1) * 0.5)
			K.part(hip, K.sphere(size), m, f + Vector3(u * spread, -down, -fwd + absf(u) * spread * 0.35),
				Vector3.ZERO, scl)


## A tuft of fur: count cones fanned from at, pointing along d.
static func tuft(parent: Node3D, m: Material, at: Vector3, d: Vector3, length: float, rad: float, count := 3,
		fan := 0.45) -> void:
	var dn := d.normalized()
	var side := dn.cross(Vector3.UP if absf(dn.y) < 0.9 else Vector3.RIGHT).normalized()
	for i in count:
		var u := (float(i) - (count - 1) * 0.5)
		var dir := (dn + side * u * fan).normalized()
		var mi := K.part(parent, K.cyl(0.0, rad, length), m, at + dir * length * 0.45 + side * u * rad * 0.8)
		mi.basis = Basis(Quaternion(Vector3.UP, dir))


## Stitches across a band: count short dashes round a ring (centre, radius rad).
static func stitches(parent: Node3D, m: Material, centre: Vector3, rad: float, count: int, size: float,
		a0 := 0.0, a1 := TAU) -> void:
	K.ring_of(parent, K.box(Vector3(size * 0.35, size, size * 0.35)), m, centre, rad, Vector3.UP, count, a0, a1)


# --- Animals -------------------------------------------------------------------

## Master Bao.
static func panda(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var white: Material = a["white"]
	var black: Material = a["black"]
	paws(body, r, h, 0.36, black, null, 0, 0.29)
	# Soft round toes on the black feet.
	toes(body, black, 3, r * 0.11, r * 0.13, r * 0.42, r * 0.06)
	# Grey inside the round ears, and a fluffy cheek ruff that rounds the face.
	var inner := K.mat(Color("57545e"))
	K.part(body, K.sphere(hr * 0.19), inner, Vector3(hr * 0.74, c.y + hr * 0.68, -0.04), Vector3.ZERO, Vector3(1, 1, 0.4))
	K.part(body, K.sphere(hr * 0.19), inner, Vector3(-hr * 0.74, c.y + hr * 0.68, -0.04), Vector3.ZERO, Vector3(1, 1, 0.4))
	for side: float in [-1.0, 1.0]:
		K.part(body, K.sphere(hr * 0.3), white, K.on(c, hr * 0.84, side * 0.72, -0.35), Vector3.ZERO, Vector3(0.9, 0.8, 0.8))
	# A little curl of fur on the crown.
	tuft(body, white, c + Vector3(0, hr * 0.9, -hr * 0.05), Vector3(0, 1, -0.4), hr * 0.25, hr * 0.07, 3, 0.5)
	# The robe: a darker hem along its edge and a knot on the shoulder.
	var hem := K.mat(Color("b8611a"))
	K.part(body, K.torus(r * 1.02, r * 1.08), hem, Vector3(0, h * 0.43 + r * 0.03, -r * 0.04), Vector3(0.12, 0, 0.62),
		Vector3(1.04, 1.2, 1.1))
	K.part(body, K.sphere(r * 0.14), hem, Vector3(-r * 0.55, h * 0.62, -r * 0.55), Vector3.ZERO, Vector3(1, 0.8, 1))
	# The mala's red tassel under its jade bead.
	K.part(body, K.cyl(r * 0.02, r * 0.07, r * 0.22), K.mat(Color("c23a2a")), a["tassel"] as Vector3)
	# The bun's pleats.
	var arm := _arm(body, -1.0)
	if arm != null:
		var axis := Basis.from_euler(Vector3(0, 0, -0.3)) * Vector3.UP
		var paw := -axis * (h * 0.36 + r * 0.18) + Vector3(0, r * 0.08, -r * 0.3)
		K.part(arm, K.torus(r * 0.08, r * 0.12), K.mat(Color("eadcc0")), paw + Vector3(0, r * 0.19, 0), Vector3.ZERO,
			Vector3(1, 0.5, 1))


## Captain Salmon.
static func bear(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var coat: Material = a["coat"]
	var tan: Material = a["tan"]
	var claw := K.mat(Color("e9dcc2"))
	paws(body, r, h, 0.38, coat, claw, 3, 0.28)
	# Shaggy cheeks and a shaggy chest tuft, a heavy brow ridge over the small eyes.
	for side: float in [-1.0, 1.0]:
		tuft(body, coat, K.on(c, hr * 0.9, side * 0.78, -0.2), Vector3(side, -0.5, 0.1), hr * 0.32, hr * 0.09, 3, 0.4)
		K.part(body, K.sphere(hr * 0.2), coat, K.on(c, hr * 0.92, side * 0.36, 0.34), Vector3(0, 0, side * 0.3),
			Vector3(1.5, 0.55, 0.7))
	tuft(body, tan, Vector3(0, h * 0.58, -r * 0.62), Vector3(0, 0.6, -1), r * 0.25, r * 0.07, 3, 0.4)
	# The rope's knot and a buckle on the creel's strap; a stitched patch on the boots.
	var rope := K.mat(Color("c9b083"))
	K.part(body, K.sphere(r * 0.12), rope, Vector3(r * 0.5, h * 0.66, -r * 0.5))
	K.part(body, K.box(Vector3(r * 0.2, r * 0.2, r * 0.04)), K.metal(Color("b0a48a")), Vector3(-r * 0.62, h * 0.38, -r * 0.62),
		Vector3(0, 0.5, -0.65))
	var patch := K.mat(Color("6d5a3a"))
	for side: float in [-1.0, 1.0]:
		var hip := _leg(body, side)
		if hip != null:
			var f := _foot(hip)
			K.part(hip, K.box(Vector3(r * 0.2, r * 0.18, 0.02)), patch, f + Vector3(0, r * 0.05, -r * 0.31))
	# Gold braid on the cap's peak.
	K.part(body, K.torus(hr * 0.76, hr * 0.82), K.metal(Color("e3b44a")), c + Vector3(0, hr * 0.5, hr * 0.02),
		Vector3(-0.12, 0, 0), Vector3(1.03, 0.6, 1.03))


## Iron Horn.
static func rhino(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var hide: Material = a["hide"]
	var fold: Material = a["fold"]
	var nail := K.mat(Color("4a4440"))
	paws(body, r, h, 0.36, hide, nail, 3, 0.27)
	toes(body, nail, 3, r * 0.08, r * 0.14, r * 0.33, r * 0.2, Vector3(1, 0.6, 0.8))
	# Thick folds of hide: round the neck, over the brow, at the shoulders.
	K.part(body, K.torus(r * 0.7, r * 0.86), fold, Vector3(0, h * 0.62, -r * 0.3), Vector3(-0.5, 0, 0), Vector3(1, 1.6, 1))
	for side: float in [-1.0, 1.0]:
		K.part(body, K.sphere(hr * 0.22), fold, c + Vector3(side * hr * 0.42, hr * 0.42, -hr * 0.55), Vector3(0, 0, side * 0.35),
			Vector3(1.4, 0.5, 0.8))
	# Pink inside the ears; gold studs round the helmet's rim; a red cord through the mirror.
	var helm: Vector3 = a["helm"]
	var gold := K.metal(Color("e0b84e"))
	K.ring_of(body, K.sphere(hr * 0.06), gold, helm + Vector3(0, -hr * 0.08, 0), hr * 0.98, Vector3(0, 1, -0.15), 12,
		0.0, TAU)
	var pink := K.mat(Color("c98c86"))
	for side: float in [-1.0, 1.0]:
		K.part(body, K.cyl(0.0, hr * 0.12, hr * 0.32), pink, Vector3(side * hr * 0.83, c.y + hr * 0.52, c.z + hr * 0.38),
			Vector3(0, 0, -0.9 * side))
	var chest := Vector3(0, h * 0.47, -r * 0.92)
	K.part(body, K.torus(r * 0.18, r * 0.22), gold, chest + Vector3(0, 0, -0.03), Vector3(PI / 2 + 0.12, 0, 0))
	# Lacing up the back of the skirt plates.
	K.part(body, K.torus(r * 1.0, r * 1.06), K.mat(Color("6b1d19")), Vector3(0, h * 0.27, 0), Vector3.ZERO, Vector3(1, 0.6, 1))


## Lao Heffalump.
static func elephant(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var skin: Material = a["skin"]
	var ivory := K.mat(Color("f1ead8"))
	paws(body, r, h, 0.36, skin, ivory, 3, 0.27)
	toes(body, ivory, 3, r * 0.08, r * 0.14, r * 0.33, r * 0.2, Vector3(1, 0.7, 0.7))
	# Wrinkles across the brow and rings down the trunk.
	var crease := K.mat(Color("76808f"))
	for k in 3:
		K.stroke(body, crease, c, hr * 1.005, -0.22, 0.22, 0.12 - 0.09 * k, -0.03, 0.012)
	var trunk: Node3D = (body.get_meta("rig", {}) as Dictionary).get("trunk")
	if trunk != null:
		var pts: Array = a["trunk_pts"]
		for i in pts.size() - 1:
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			for k: float in [0.35, 0.7]:
				var at := p0.lerp(p1, k) - trunk.position
				var mi := K.part(trunk, K.torus(hr * (0.21 - 0.04 * i), hr * (0.25 - 0.04 * i)), crease, at)
				mi.basis = Basis(Quaternion(Vector3.UP, (p1 - p0).normalized()))
	# A gold hem round the robe's foot and its crossed collar trimmed.
	var gold := K.metal(Color("d9ad45"))
	K.part(body, K.torus(r * 1.12, r * 1.2), gold, Vector3(0, h * 0.1, 0))
	K.part(body, K.torus(r * 0.76, r * 0.81), gold, Vector3(0, h * 0.62, -r * 0.05), Vector3(-0.35, 0, 0), Vector3(1, 1.4, 1))
	# A tuft of white hair poking out under the hat behind each ear.
	var snow: Material = a["snow"]
	for side: float in [-1.0, 1.0]:
		tuft(body, snow, c + Vector3(side * hr * 0.6, hr * 0.55, hr * 0.35), Vector3(side, 0.3, 0.6), hr * 0.25, hr * 0.06, 2, 0.5)


## Tig-Hu.
static func tiger(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var coat: Material = a["coat"]
	var white: Material = a["white"]
	var black: Material = a["black"]
	paws(body, r, h, 0.36, white, K.mat(Color("f2efe8")), 3, 0.24)
	toes(body, white, 3, r * 0.09, r * 0.12, r * 0.4, r * 0.05)
	# Stripes round the arms, and champion's red tape at the wrists.
	var tape := K.mat(Color("c62e2e"))
	for side: float in [-1.0, 1.0]:
		var arm := _arm(body, side)
		if arm == null:
			continue
		var axis := Basis.from_euler(Vector3(0, 0, 0.3 * side)) * Vector3.UP
		for k: float in [0.25, 0.45]:
			K.part(arm, K.torus(r * 0.2, r * 0.26), black, -axis * h * 0.36 * k, Vector3(0, 0, 0.3 * side), Vector3(1, 0.5, 1))
		K.part(arm, K.cyl(r * 0.26, r * 0.26, r * 0.12), tape, -axis * h * 0.36 * 0.76, Vector3(0, 0, 0.3 * side))
	# White cheek ruffs that flare out, whisker dots, and a fluffy chest tuft.
	for side: float in [-1.0, 1.0]:
		tuft(body, white, K.on(c, hr * 0.82, side * 0.68, -0.38), Vector3(side, -0.35, -0.2), hr * 0.34, hr * 0.1, 3, 0.35)
		for k in 3:
			K.part(body, K.sphere(hr * 0.025), black, K.on(c, hr * 1.06, side * (0.1 + 0.07 * k), -0.4 - 0.05 * (k % 2)))
	tuft(body, white, Vector3(0, h * 0.58, -r * 0.6), Vector3(0, 0.5, -1), r * 0.26, r * 0.08, 3, 0.4)
	# Stripes on the haunches, seen from above.
	for side: float in [-1.0, 1.0]:
		var hip := _leg(body, side)
		if hip != null:
			var f := _foot(hip)
			K.part(hip, K.torus(r * 0.28, r * 0.33), black, f + Vector3(0, r * 0.12, r * 0.05), Vector3(0.3, 0, 0),
				Vector3(1, 0.6, 1.2))
	# The medal's ribbon gets a gold stripe.
	K.part(body, K.box(Vector3(r * 0.06, r * 0.1, 0.02)), K.metal(Color("f0c34a")), Vector3(0, h * 0.44 + r * 0.22, -r * 1.0))


## Xiao Wukong.
static func monkey(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var coat: Material = a["coat"]
	var face: Material = a["face"]
	var gold := K.metal(Color("e3b44a"))
	# Pale hands with long fingers, and the Monkey King's gold bracelets.
	paws(body, r, h, 0.46, face, face, 3, 0.24)
	for side: float in [-1.0, 1.0]:
		var arm := _arm(body, side)
		if arm != null:
			var axis := Basis.from_euler(Vector3(0, 0, 0.3 * side)) * Vector3.UP
			K.part(arm, K.torus(r * 0.2, r * 0.27), gold, -axis * h * 0.46 * 0.78, Vector3(0, 0, 0.3 * side))
	toes(body, face, 3, r * 0.08, r * 0.1, r * 0.32, r * 0.02)
	# The vest: a gold hem and two gold frog clasps across the open front.
	K.part(body, K.torus(r * 1.0, r * 1.08), gold, Vector3(0, h * 0.3, r * 0.02), Vector3.ZERO, Vector3(1, 0.8, 1))
	for y: float in [0.42, 0.52]:
		K.limb(body, gold, Vector3(-r * 0.36, h * y, -r * 0.9), Vector3(r * 0.36, h * y, -r * 0.9), r * 0.025)
		for side: float in [-1.0, 1.0]:
			K.part(body, K.sphere(r * 0.06), gold, Vector3(side * r * 0.38, h * y, -r * 0.9))
	# Shaggy sideburns, and a tuft at the end of the tail.
	for side: float in [-1.0, 1.0]:
		tuft(body, coat, c + Vector3(side * hr * 0.85, -hr * 0.3, -hr * 0.2), Vector3(side, -0.6, -0.2), hr * 0.3, hr * 0.08, 3, 0.4)


## Lady Lotus.
static func crane(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var head: Vector3 = a["head"]
	var hr := float(a["hr"])
	var white: Material = a["white"]
	var black: Material = a["black"]
	var by := h * 0.36
	# A fan of long black tail feathers, white coverts layered on the wings.
	for k in 5:
		var u := float(k) - 2.0
		K.part(body, K.sphere(r * 0.3), black, Vector3(u * r * 0.14, by + r * 0.15 - absf(u) * r * 0.05, r * 1.25),
			Vector3(-0.5, u * 0.25, 0), Vector3(0.35, 0.18, 1.6))
	for side: float in [-1.0, 1.0]:
		var sh: Node3D = (body.get_meta("rig", {}) as Dictionary).get("wing_l" if side < 0.0 else "wing_r")
		if sh == null:
			continue
		for k in 3:
			K.part(sh, K.sphere(r * 0.22), white, Vector3(side * r * 0.82, by + r * (0.62 - 0.14 * k), r * (0.0 + 0.2 * k))
				- sh.position, Vector3(0.3, 0, 0), Vector3(0.3, 0.45, 1.1))
	# Scaled knees and three toes on each foot.
	for side: float in [-1.0, 1.0]:
		var hip := _leg(body, side)
		if hip == null:
			continue
		for k in 3:
			var dirx := (float(k) - 1.0) * 0.5
			K.limb(hip, black, Vector3(0, 0.03 - hip.position.y, -r * 0.1), Vector3(dirx * r * 0.3, 0.02 - hip.position.y,
				-r * 0.5), r * 0.035)
	# A ruff of feathers at the base of the neck.
	K.ring_of(body, K.sphere(r * 0.12), white, Vector3(0, by + r * 0.92, -r * 0.3), r * 0.22, Vector3(0, 1, -0.4), 8,
		0.0, TAU, Vector3(0.7, 1.3, 0.7))
	# The scarf's fringe and a rosy blush for her bow (FighterFace shows it).
	var blush := Node3D.new()
	body.add_child(blush)
	blush.visible = false
	var rose := K.flat(Color("f4a0b5"))
	for side: float in [-1.0, 1.0]:
		K.facing(blush, K.sphere(hr * 0.17), rose, K.on(head, hr * 0.96, side * 0.6, -0.2), K.dir(side * 0.6, -0.2),
			Vector3(1.2, 0.7, 0.3))
	FighterFace.extra(body, "blush", blush)


## Roo-Roo.
static func kangaroo(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var coat: Material = a["coat"]
	var cream: Material = a["cream"]
	# A forelock tuft, whisker dots and a dark tail tip.
	tuft(body, coat, c + Vector3(0, hr * 0.85, -hr * 0.3), Vector3(0, 0.6, -1), hr * 0.35, hr * 0.09, 3, 0.45)
	var dark := K.mat(Color("6e3a1e"))
	K.part(body, K.sphere(r * 0.12), dark, Vector3(0, 0.1, r * 2.65), Vector3.ZERO, Vector3(1, 0.8, 1.3))
	# The trunks: a white waistband with a stripe, side stripes and a stitched pouch rim.
	var band := K.mat(Color("f4efe4"))
	K.part(body, K.torus(r * 1.0, r * 1.1), band, Vector3(0, h * 0.3, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	K.part(body, K.torus(r * 1.04, r * 1.09), K.mat(Color("d23a32")), Vector3(0, h * 0.3, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
	for side: float in [-1.0, 1.0]:
		K.part(body, K.box(Vector3(0.03, r * 0.5, r * 0.12)), band, Vector3(side * r * 1.08, h * 0.2, 0), Vector3(0, 0, side * 0.2))
	K.part(body, K.torus(r * 0.42, r * 0.47), K.mat(Color("cfa77c")), Vector3(0, h * 0.44, -r * 0.83), Vector3(PI / 2 + 0.2, 0, 0),
		Vector3(1, 1, 0.6))
	# Blue stripes on the towel's ends, toes on the big feet.
	var blue := K.mat(Color("4a6ab8"))
	for side: float in [-1.0, 1.0]:
		K.part(body, K.box(Vector3(r * 0.25, r * 0.05, 0.055)), blue, Vector3(side * r * 0.32, h * 0.47, -r * 0.72), Vector3(-0.25, 0, side * 0.1))
	var feet: Node3D = (body.get_meta("rig", {}) as Dictionary).get("feet")
	if feet != null:
		for side: float in [-1.0, 1.0]:
			for k in 3:
				K.part(feet, K.sphere(r * 0.08), dark, Vector3(side * r * 0.42 + (k - 1) * r * 0.09, -r * 0.05, -r * 1.75),
					Vector3.ZERO, Vector3(1, 0.7, 1.2))
	for side: float in [-1.0, 1.0]:
		for k in 2:
			K.part(body, K.sphere(hr * 0.025), K.mat(Color("1d1a1a")), c + Vector3(side * hr * (0.18 + 0.06 * k), -hr * 0.2,
				-hr * 1.25))


## Jade Rabbit.
static func rabbit(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var coat: Material = a["coat"]
	var cream: Material = a["cream"]
	paws(body, r, h, 0.3, cream, null, 0, 0.25)
	# A silver zip down the vest, a chest fluff, cheek fluff and whiskers.
	var torso_h := h * 0.6
	var silver := K.metal(Color("d4d6dc"))
	K.limb(body, silver, Vector3(-r * 0.36, torso_h * 0.88, -r * 0.82), Vector3(-r * 0.3, torso_h * 0.36, -r * 0.95), r * 0.025)
	tuft(body, cream, Vector3(0, torso_h * 0.88, -r * 0.7), Vector3(0, 0.5, -1), r * 0.25, r * 0.08, 3, 0.45)
	var dark := K.mat(Color("5a4a3a"))
	for side: float in [-1.0, 1.0]:
		tuft(body, cream, K.on(c, hr * 0.85, side * 0.72, -0.3), Vector3(side, -0.4, -0.1), hr * 0.25, hr * 0.08, 2, 0.45)
		for k in 2:
			K.limb(body, dark, K.on(c, hr * 1.04, side * 0.28, -0.36 - 0.06 * k),
				K.on(c, hr * 1.0, side * 0.62, -0.3 - 0.12 * k), 0.006)
	# A guitar pick on a chain round the neck.
	K.part(body, K.cyl(r * 0.1, r * 0.1, 0.02), K.mat(Color("3fae7a")), Vector3(0, torso_h * 0.78, -r * 1.02),
		Vector3(PI / 2 - 0.2, 0, 0), Vector3(1, 1, 1.2))
	K.part(body, K.torus(r * 0.62, r * 0.66), silver, Vector3(0, torso_h * 0.95, -r * 0.05), Vector3(-0.4, 0, 0))


## Xiao Shu.
static func mouse(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var wrap := K.mat(Color("8d8fa6"))
	var dark := K.mat(Color("1f2238"))
	# Dark mitts with wraps up the forearms, wraps on the shins, stitched seams on the hood.
	paws(body, r, h, 0.3, dark, null, 0, 0.24)
	for side: float in [-1.0, 1.0]:
		var arm := _arm(body, side)
		if arm == null:
			continue
		var axis := Basis.from_euler(Vector3(0, 0, 0.3 * side)) * Vector3.UP
		for k: float in [0.6, 0.72]:
			K.part(arm, K.torus(r * 0.2, r * 0.27), wrap, -axis * h * 0.3 * k, Vector3(0.15 * (k - 0.66) * 10.0, 0, 0.3 * side),
				Vector3(1, 0.6, 1))
	for side: float in [-1.0, 1.0]:
		var foot: Node3D = (body.get_meta("rig", {}) as Dictionary).get("foot_l" if side < 0.0 else "foot_r")
		if foot != null:
			K.part(foot, K.torus(r * 0.14, r * 0.2), wrap, Vector3(0, r * 0.05, r * 0.05), Vector3(0.2, 0, 0))
	var seam := K.mat(Color("232a4d"))
	K.stroke(body, seam, c, hr * 1.005, 0.0, 0.0, 0.5, 0.0, 0.012)
	var pts: Array[Vector3] = []
	for i in 7:
		var t := lerpf(-0.3, 1.9, i / 6.0)
		pts.append(c + Vector3(0, cos(t), -sin(t)) * hr * 1.01)
	K.chain(body, seam, pts, 0.012, 0.012)
	# A pouch on the belt and a pink tail tip wrapped like the rest of him.
	K.part(body, K.box(Vector3(r * 0.35, r * 0.3, r * 0.15)), dark, Vector3(r * 0.6, h * 0.3, -r * 0.6), Vector3(0, 0.6, 0))


## Lily-Za.
static func frog(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var hc: Vector3 = a["hc"]
	var skin: Material = a["skin"]
	# Darker spots across the back and the top of the head (they read from above).
	var spot := K.mat(Color("3f8a2a"))
	var spots: Array[Vector3] = [Vector3(0.35, 1.45, 0.55), Vector3(-0.4, 1.3, 0.6), Vector3(0.05, 1.7, 0.75),
		Vector3(-0.15, 1.0, 0.85), Vector3(0.45, 0.95, 0.75)]
	for p: Vector3 in spots:
		var n := (Vector3(p.x, p.y - 1.1, p.z)).normalized()
		K.facing(body, K.sphere(r * 0.16), spot, Vector3(0, r * 1.1, 0) + n * r * Vector3(1.05, 1.15, 1.0) * 0.99, n,
			Vector3(1, 1, 0.3))
	for x: float in [-0.5, 0.45]:
		var n := Vector3(x, 0.8, 0.5).normalized()
		K.facing(body, K.sphere(r * 0.13), spot, hc + n * r * Vector3(1.45, 0.62, 1.18), n, Vector3(1, 1, 0.3))
	# Knobbly knees and long toes on the webbed feet.
	toes(body, skin, 3, r * 0.08, r * 0.15, r * 0.5, r * 0.02, Vector3(0.8, 0.5, 1.6))
	# A red stripe on each wristband.
	var red := K.mat(Color("d0362e"))
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * r * 0.85, r * 1.45, -r * 0.2).lerp(Vector3(side * r * 1.05, r * 0.85, -r * 0.55), 0.75)
		K.part(body, K.torus(r * 0.17, r * 0.205), red, at, Vector3(0.6, 0, 0.3 * side), Vector3(1, 0.8, 1))


## Auntie Yaya.
static func duck(body: Node3D, r: float, h: float, a: Dictionary) -> void:
	var c: Vector3 = a["c"]
	var hr := float(a["hr"])
	var down: Material = a["down"]
	var wing: Material = a["wing"]
	# Darker feather tips layered on each wing.
	var tip := K.mat(Color("b97a14"))
	for side: float in [-1.0, 1.0]:
		var sh: Node3D = (body.get_meta("rig", {}) as Dictionary).get("wing_l" if side < 0.0 else "wing_r")
		if sh == null:
			continue
		for k in 3:
			K.part(sh, K.sphere(r * 0.2), tip, Vector3(side * r * 0.86, r * (0.95 - 0.08 * k), r * (0.55 + 0.12 * k)) - sh.position,
				Vector3(0.3 + 0.1 * k, 0, 0), Vector3(0.3, 0.4, 1.0))
	# A kiss-curl of feathers peeking from under the headscarf.
	tuft(body, down, c + Vector3(hr * 0.2, hr * 0.62, -hr * 0.82), Vector3(0.3, 0.2, -1), hr * 0.25, hr * 0.07, 2, 0.6)
	# The handbag's clasp and stitching, webbing lines on the feet.
	var arm: Node3D = (body.get_meta("rig", {}) as Dictionary).get("wing_l")
	if arm != null:
		var bag_at := Vector3(-r * 1.15, r * 0.95, -r * 0.05) - arm.position
		K.part(arm, K.box(Vector3(r * 0.18, r * 0.06, r * 0.57)), K.mat(Color("7a2828")), bag_at + Vector3(0, r * 0.13, 0),
			Vector3(0, 0, 0.1))
		K.part(arm, K.sphere(r * 0.04), K.metal(Color("e3b44a")), bag_at + Vector3(-r * 0.09, r * 0.08, 0))
	var web := K.mat(Color("d9741a"))
	for side: float in [-1.0, 1.0]:
		var hip := _leg(body, side)
		if hip == null:
			continue
		var f := _foot(hip)
		for k in 3:
			K.limb(hip, web, f + Vector3(0, r * 0.05, r * 0.1), f + Vector3((k - 1) * r * 0.15, r * 0.05, -r * 0.35), r * 0.02)
	# Tail feathers.
	var wag: Node3D = null
	for w: Dictionary in body.get_meta("wiggles", []) as Array:
		if (w["node"] as Node3D).position.is_equal_approx(Vector3(0, r * 1.4, r * 0.85)):
			wag = w["node"]
	if wag != null:
		for side: float in [-1.0, 1.0]:
			K.part(wag, K.cyl(0.0, r * 0.22, r * 0.6), wing, Vector3(side * r * 0.2, r * 0.2, r * 0.15), Vector3(1.1, 0, side * 0.4),
				Vector3(1.2, 1, 0.5))


# --- Clubs ---------------------------------------------------------------------

## Finishing touches on a club (kind: Rules' club name) reach long, along -Z.
static func club(club: Node3D, kind: String, reach: float) -> void:
	match kind:
		"bamboo":
			# Pale rings at the nodes and a second sprig of leaves.
			var leaf := K.mat(Color("8cc24a"))
			K.part(club, K.sphere(0.08), leaf, Vector3(-0.1, 0.05, -reach * 0.72), Vector3(0.2, -0.8, 0), Vector3(0.4, 0.12, 1.7))
			K.part(club, K.sphere(0.07), leaf, Vector3(0.09, 0.03, -reach * 0.92), Vector3(-0.2, 0.6, 0), Vector3(0.4, 0.12, 1.6))
		"guitar":
			# A strap hanging from the neck and a whammy bar.
			var strap := K.mat(Color("1d1514"))
			K.part(club, K.box(Vector3(0.06, 0.012, 0.4)), strap, Vector3(0.06, -0.06, -0.25), Vector3(0.6, 0, 0))
			K.limb(club, K.metal(Color("dadde2")), Vector3(0.12, 0.07, -reach + 0.2), Vector3(0.22, 0.09, -reach + 0.08), 0.008)
		"salmon":
			# A gill line, a dorsal fin and a tail fin edge.
			var dark := K.mat(Color("a4523f"))
			K.part(club, K.torus(0.13, 0.15), dark, Vector3(0, 0.0, -reach + 0.34), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.8))
			K.part(club, K.box(Vector3(0.02, 0.08, 0.16)), dark, Vector3(0, 0.17, -reach * 0.55))
		"pillar":
			# Carved gold cloud bands down the shaft.
			var gold := K.metal(Color("e0b84e"))
			for k: float in [0.35, 0.55]:
				K.part(club, K.torus(0.12, 0.14), gold, Vector3(0, 0, -reach * k), Vector3(PI / 2, 0, 0))
		"frond":
			# A dark midrib along the stem's leafy end.
			K.limb(club, K.mat(Color("3a6a2a")), Vector3(0, 0.02, -0.45), Vector3(0, 0.02, -reach + 0.1), 0.012)
		"driver":
			# A gold ferrule and grooves across the clubface.
			K.limb(club, K.metal(Color("f0c34a")), Vector3(0, 0, -reach + 0.2), Vector3(0, 0, -reach + 0.13), 0.022)
			for k in 3:
				K.part(club, K.box(Vector3(0.12, 0.006, 0.006)), K.mat(Color("8a6a1a")), Vector3(0.07, -0.02 + k * 0.02, -reach - 0.01))
		"staff":
			# Studs round the gold bands.
			var gold := K.metal(Color("e3b44a"))
			for z: float in [0.06, -reach + 0.08]:
				K.ring_of(club, K.sphere(0.014), gold, Vector3(0, 0, z), 0.074, Vector3(0, 0, 1), 6)
		"rod":
			# A knob on the reel's handle and the line wound on it.
			K.part(club, K.sphere(0.025), K.mat(Color("23324a")), Vector3(0.12, -0.09, -0.2))
			K.part(club, K.cyl(0.06, 0.06, 0.05), K.mat(Color("f3f3ef")), Vector3(0, -0.09, -0.2), Vector3(0, 0, PI / 2))
		"cricket_bat":
			# A spiral of tape round the grip and a red edge stripe on the blade.
			var tape := K.mat(Color("c0392b"))
			for k in 4:
				K.part(club, K.torus(0.04, 0.047), tape, Vector3(0, 0, -0.08 - k * 0.1), Vector3(PI / 2 + 0.3, 0, 0))
		"chopstick":
			# Gold dots in a ring round the lacquer.
			K.ring_of(club, K.sphere(0.009), K.metal(Color("e3b44a")), Vector3(0, 0, -reach * 0.5), 0.045, Vector3(0, 0, 1), 8)
		"paddle":
			# A flared handle end and a rim round the blade.
			var br := (reach - 0.8) * 0.5
			K.part(club, K.box(Vector3(0.14, 0.09, 0.06)), K.mat(Color("8e6a3a")), Vector3(0, 0, 0.03))
			K.part(club, K.torus(br * 0.96, br * 1.0), K.mat(Color("8e6a3a")), Vector3(0, 0, -(reach - br)))
		"umbrella":
			# A silk tassel hanging from the handle.
			var tassel := K.mat(Color("8e3d86"))
			K.part(club, K.sphere(0.02), tassel, Vector3(0, -0.21, 0.08))
			K.part(club, K.cyl(0.005, 0.03, 0.1), tassel, Vector3(0, -0.27, 0.08))
