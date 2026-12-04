class_name FighterFace
extends RefCounted
## A Fighter's face, pure presentation (client only): eyes with lids that blink,
## brows that lift and knit, and a mouth that swaps between a few shapes, so a
## fighter frowns as it charges, winces when hit, goes dizzy after a knockback
## and pulls its own face through its victory dance. Never touches simulation
## state (ADR 0003): it reads the state the client poses.
##
## Building: client.gd's _face calls eyes() (and builders call mouth(), brow
## pivots and extras), which put the parts in pivots and note them in the body's
## meta "face_rig". build_fighter_model hands that to the view ("face_rig"), and
## of(view) wraps it. One lives on each view (meta "face").
##
## Expressions: a dictionary of parameters (see _neutral), eased toward each
## frame. update() picks them from the fighter's state, or from the animal's own
## victory sequence (_victory).

const EASE := 16.0          ## 1/s: how fast the face moves to a new expression
const BLINK_TIME := 0.14    ## seconds of a blink
const BLINK_GAP := Vector2(2.2, 5.5)  ## seconds between blinks (random within)
const DIZZY_TIME := 1.3     ## seconds a fighter looks dizzy after a knockback ends
const MOUTHS := ["rest", "smile", "grin", "o", "shout", "flat", "frown", "wavy", "smirk", "sneer", "tongue", "teeth"]

var rig: Dictionary = {}    ## the built parts (see eyes(), mouth())
var cur: Dictionary = {}    ## the parameters shown
var _blink_in := 1.5
var _blink := 0.0           ## seconds left of the current blink
var _clock := 0.0
var _last_state := -1
var _dizzy := 0.0


static func of(view: Node3D) -> FighterFace:
	if not view.has_meta("face"):
		var f := FighterFace.new()
		f.rig = view.get_meta("face_rig", {})
		f._blink_in = randf_range(0.5, BLINK_GAP.y)
		f.cur = f._neutral()
		view.set_meta("face", f)
	return view.get_meta("face")


# --- Building ---------------------------------------------------------------

static func _rig_of(body: Node3D) -> Dictionary:
	if not body.has_meta("face_rig"):
		body.set_meta("face_rig", {"eyes": [], "brows": [], "extras": {}})
	return body.get_meta("face_rig")


## Eyes on the front of a head of radius hr centred at c: oval whites, big pupils
## with two glints, top lids, and optional brows. spread and up place them as
## fractions of hr, size is the eye's radius as a fraction of hr. Options (o):
##   look: Vector2  where the pupils point (x right, y up), as a fraction of the eye
##   brow: Material brows in this; tilt: Vector2 of the right and left brow's tilt
##                  (positive frowns, inner end low; negative raised or worried);
##                  brow_up: extra height, in eye sizes; brow_w: their length
##   lid: 0 open to 1 shut, the top lid's rest; lid_mat: the lid (default the
##                  face's skin, skin); lid_roll: slants the lid (positive: inner
##                  end low, cross; negative: sleepy, outer end low)
##   shut: at rest the eyes are shut arcs: 1 serene (a smile curve), -1 happy (^)
##   out: how far out from the centre the eyes sit, in hr (default 0.93)
##   squash: the head's scale, so the eyes sit on a stretched head
##   one: a single eye at spread (its sign gives the side), for eyes on stalks
static func eyes(body: Node3D, c: Vector3, hr: float, spread: float, up: float, size: float, o := {}) -> void:
	var f := _rig_of(body)
	var white := ModelKit.flat(Color("fdfaf2"))
	var ink := ModelKit.flat(Color("17130f"))
	var out := float(o.get("out", 0.93))
	var s := hr * size
	var look: Vector2 = o.get("look", Vector2.ZERO)
	var tilt: Vector2 = o.get("tilt", Vector2.ZERO)
	var lid := float(o.get("lid", 0.0))
	var lid_mat: Material = o.get("lid_mat", o.get("skin", null))
	var brow: Material = o.get("brow", null)
	var squash: Vector3 = o.get("squash", Vector3.ONE)
	var sides: Array[float] = [1.0, -1.0]
	if bool(o.get("one", false)):
		sides = [signf(spread)]
		spread = absf(spread)
	if o.has("shut"):
		f["rest_eyes"] = "serene" if float(o["shut"]) > 0.0 else "happy"
	f["rest_lid"] = lid
	f["rest_look"] = look
	for side in sides:
		var n := ModelKit.dir(spread * side, up)
		var p := c + n * hr * out * squash
		var piv := ModelKit.pivot(body, p)
		piv.basis = ModelKit.facing_basis(n)
		var e := {"pivot": piv, "rest": piv.transform, "side": side, "s": s, "lid_roll": float(o.get("lid_roll", 0.0)) * side}
		# The open eye: white, pupil (with its glints) on a pivot that looks about.
		var open := ModelKit.pivot(piv, Vector3.ZERO)
		ModelKit.part(open, ModelKit.sphere(s), white, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.18, 0.6))
		var pupil := ModelKit.pivot(open, Vector3(look.x, look.y, 0) * s * 0.36 + Vector3(0, 0, -s * 0.36))
		ModelKit.part(pupil, ModelKit.sphere(s * 0.64), ink, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.12, 0.5))
		ModelKit.part(pupil, ModelKit.sphere(s * 0.2), white, Vector3(s * 0.2, s * 0.26, -s * 0.32))
		ModelKit.part(pupil, ModelKit.sphere(s * 0.09), white, Vector3(-s * 0.18, -s * 0.22, -s * 0.3))
		e["open"] = open
		e["pupil"] = pupil
		e["pupil_rest"] = pupil.position
		# The top lid: slides down over the eye (hidden while wide open).
		if lid_mat != null:
			var lp := ModelKit.pivot(piv, Vector3.ZERO)
			ModelKit.part(lp, ModelKit.sphere(s * 1.14), lid_mat, Vector3.ZERO)
			e["lid"] = lp
		# Shut shapes, shown instead of the open eye: serene (a smile curve),
		# happy (^) and pained (a chevron pointing in, > <).
		for kind: String in ["serene", "happy", "pain"]:
			var node := ModelKit.pivot(piv, Vector3.ZERO)
			var pts: Array[Vector3] = []
			if kind == "pain":
				pts = [Vector3(side * s * 0.9, s * 0.6, -s * 0.35), Vector3(-side * s * 0.6, 0, -s * 0.45),
					Vector3(side * s * 0.9, -s * 0.6, -s * 0.35)]
			else:
				var k := 1.0 if kind == "serene" else -1.0
				for i in 7:
					var t := lerpf(-1.0, 1.0, i / 6.0)
					pts.append(Vector3(t * s * 0.95, k * s * 0.45 * (t * t - 0.4), -s * 0.35))
			ModelKit.chain(node, ink, pts, s * 0.16, s * 0.16)
			node.visible = false
			e[kind] = node
		(f["eyes"] as Array).append(e)
		if brow != null:
			var t := tilt.x if side > 0.0 else tilt.y
			var bw := float(o.get("brow_w", 1.0))
			var by := up + size * (1.5 + float(o.get("brow_up", 0.0)) + 0.3 * lid)
			var x0 := spread - size * 0.75 * bw
			var x1 := spread + size * 0.95 * bw
			var pts: Array[Vector3] = []
			for i in 5:
				var u := i / 4.0
				var x := lerpf(x0, x1, u)
				var y := by + (u - 0.5) * 2.0 * t * size * 0.75 - 0.25 * size * (2.0 * u - 1.0) * (2.0 * u - 1.0)
				pts.append(c + ModelKit.dir(x * side, y) * hr * (out + size * (0.3 + 0.6 * lid)) * squash)
			var bp := brow_pivot(body, pts[2], ModelKit.dir(lerpf(x0, x1, 0.5) * side, by), side, s)
			var local: Array[Vector3] = []
			for q in pts:
				local.append(bp.transform.affine_inverse() * q)
			ModelKit.chain(bp, brow, local, s * 0.24, s * 0.2)


## A pivot for a brow (or anything that should lift and knit like one: the
## elephant's long brows) at, facing n, on side (+1 right). s: the eye's size.
static func brow_pivot(body: Node3D, at: Vector3, n: Vector3, side: float, s: float) -> Node3D:
	var bp := ModelKit.pivot(body, at)
	bp.basis = ModelKit.facing_basis(n)
	(_rig_of(body)["brows"] as Array).append({"node": bp, "rest": bp.transform, "side": side, "s": s})
	return bp


## A mouth at p facing n, about w wide: returns the node the builder draws its
## own resting mouth into, and adds the other shapes (MOUTHS) next to it, hidden.
## lip: the muzzle's material (covers the top of open mouths); inner: the tongue;
## curve: how far the mouth's ends wrap back round the muzzle (fraction of w).
static func mouth(body: Node3D, p: Vector3, n: Vector3, w: float, lip: Material, inner: Material = null,
		curve := 0.25) -> Node3D:
	var f := _rig_of(body)
	var root := ModelKit.pivot(body, p)
	root.basis = ModelKit.facing_basis(n)
	var rest := Node3D.new()
	body.add_child(rest)  # the builder works in body space; reparented below
	var shapes := {"rest": rest}
	var dark := ModelKit.flat(Color("3a1416"))
	var line := ModelKit.flat(Color("2a1a16"))
	var tongue_mat := inner if inner != null else ModelKit.mat(Color("e0707c"))
	var tooth := ModelKit.flat(Color("fdfaf2"))
	var th := maxf(0.012, w * 0.06)
	for kind: String in MOUTHS:
		if kind == "rest":
			continue
		var node := ModelKit.pivot(root, Vector3.ZERO)
		node.visible = false
		shapes[kind] = node
		match kind:
			"smile", "flat", "frown", "wavy", "smirk":
				var pts: Array[Vector3] = []
				for i in 9:
					var t := lerpf(-1.0, 1.0, i / 8.0)
					var y := 0.0
					match kind:
						"smile":
							y = w * (0.22 * t * t - 0.08)
						"frown":
							y = w * (-0.18 * t * t + 0.05)
						"wavy":
							y = w * 0.06 * sin(t * PI * 2.0)
						"smirk":
							y = w * (0.04 * t + (0.26 * t * t if t > 0.0 else 0.03 * t * t) - 0.05)
					var half := 0.42 if kind != "smirk" else 0.4
					pts.append(_bend(Vector3(t * w * half, y, 0), w, curve))
				ModelKit.chain(node, line, pts, th, th)
			"grin", "sneer", "tongue":
				# A crescent: a dark oval with its top under a lip.
				var k := 0.6 if kind == "grin" else 0.45
				var roll := 0.0 if kind != "sneer" else 0.35
				var wide := w * (0.95 if kind == "grin" else 0.75)
				var b := Basis(Vector3.BACK, roll)
				ModelKit.part(node, ModelKit.sphere(wide * 0.5), dark, Vector3(0, 0, -w * 0.02), Vector3(0, 0, roll),
					Vector3(1.0, k, 0.35))
				ModelKit.part(node, ModelKit.box(Vector3(wide * 0.55, wide * 0.12, w * 0.05)), tooth,
					b * Vector3(0, wide * 0.1 * k, -w * 0.08), Vector3(0, 0, roll))
				if kind != "tongue":
					ModelKit.part(node, ModelKit.sphere(wide * 0.28), tongue_mat, b * Vector3(0, -wide * 0.16 * k, -w * 0.06),
						Vector3(0, 0, roll), Vector3(1.0, 0.5, 0.3))
				ModelKit.part(node, ModelKit.sphere(wide * 0.56), lip, b * Vector3(0, wide * 0.38 * k, -w * 0.03),
					Vector3(0, 0, roll), Vector3(1.08, k * 0.6, 0.26))
				if kind == "tongue":
					# Blowing a raspberry: the tongue sticks out and down.
					var tm := ModelKit.part(node, ModelKit.capsule(w * 0.22, w * 0.7), tongue_mat,
						Vector3(w * 0.05, -w * 0.26, -w * 0.2), Vector3(-0.9, 0, 0.15), Vector3(1.0, 1.0, 0.55))
					tm.set_meta("tongue", true)
					ModelKit.part(node, ModelKit.box(Vector3(w * 0.015, w * 0.4, w * 0.01)), line,
						Vector3(w * 0.05, -w * 0.3, -w * 0.36), Vector3(-0.9, 0, 0.15))
			"o", "shout":
				var r := w * (0.2 if kind == "o" else 0.32)
				ModelKit.part(node, ModelKit.sphere(r), dark, Vector3(0, -r * 0.2, -w * 0.02), Vector3.ZERO,
					Vector3(1.0 if kind == "o" else 1.3, 1.25 if kind == "o" else 1.05, 0.35))
				ModelKit.part(node, ModelKit.sphere(r * 0.55), tongue_mat, Vector3(0, -r * 0.75, -w * 0.06), Vector3.ZERO,
					Vector3(1.2, 0.5, 0.3))
				if kind == "shout":
					ModelKit.part(node, ModelKit.box(Vector3(r * 1.5, r * 0.28, w * 0.04)), tooth,
						Vector3(0, r * 0.55, -w * 0.07))
			"teeth":
				# Gritted: a row of teeth with a line between, in a dark rim.
				ModelKit.part(node, ModelKit.sphere(w * 0.38), dark, Vector3(0, 0, -w * 0.01), Vector3.ZERO,
					Vector3(1.0, 0.36, 0.3))
				ModelKit.part(node, ModelKit.box(Vector3(w * 0.6, w * 0.17, w * 0.05)), tooth, Vector3(0, 0, -w * 0.09))
				ModelKit.part(node, ModelKit.box(Vector3(w * 0.62, w * 0.02, w * 0.02)), line, Vector3(0, 0, -w * 0.12))
				for x: float in [-0.15, 0.0, 0.15]:
					ModelKit.part(node, ModelKit.box(Vector3(w * 0.015, w * 0.17, w * 0.02)), line, Vector3(x * w, 0, -w * 0.12))
	f["mouth"] = {"root": root, "shapes": shapes}
	return rest


## Shows one of the mouth's shapes (MOUTHS) at rest instead of a mouth of the builder's own.
static func rest_mouth(body: Node3D, kind: String) -> void:
	var f := _rig_of(body)
	if f.has("mouth"):
		(f["mouth"] as Dictionary)["rest_as"] = kind


## A point of a mouth shape in its flat frame, its ends pushed back round the muzzle.
static func _bend(q: Vector3, w: float, curve: float) -> Vector3:
	var u := q.x / maxf(0.001, w * 0.5)
	return q + Vector3(0, 0, curve * w * u * u)


## Moves the builder's resting mouth (drawn in body space into the node mouth()
## returned) under the mouth's pivot; build_fighter_model calls it.
static func settle(body: Node3D) -> void:
	var f: Dictionary = body.get_meta("face_rig", {})
	if not f.has("mouth"):
		return
	var m: Dictionary = f["mouth"]
	var root := m["root"] as Node3D
	var rest := (m["shapes"] as Dictionary)["rest"] as Node3D
	if rest.get_parent() == root:
		return
	var inv := root.transform.affine_inverse()
	body.remove_child(rest)
	root.add_child(rest)
	for c in rest.get_children():
		(c as Node3D).transform = inv * (c as Node3D).transform


## Extra face parts by name: "jaw" (opens with the mouth), "bill" (purses for a
## pout), "shades" (slide down the nose), "sweat", "blush" (shown by expressions).
static func extra(body: Node3D, name: String, node: Node3D) -> void:
	(_rig_of(body)["extras"] as Dictionary)[name] = {"node": node, "rest": node.transform}


## The dizzy stars that circle over the head (hidden until dizzy), centred at top.
static func stars(root: Node3D, top: float, rad: float) -> void:
	var ring := ModelKit.pivot(root, Vector3(0, top + 0.1, 0))
	ring.visible = false
	var gold := ModelKit.flat(Color("ffd447"))
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.38, 0.05)
	var mesh := ModelKit.star_mesh(0.09, 0.03)
	for i in 3:
		var a := TAU * i / 3.0
		var st := ModelKit.part(ring, mesh, gold, Vector3(cos(a), 0.06 * sin(a * 2.0), sin(a)) * rad)
		st.set_meta("keep", true)
	var f: Dictionary = root.get_meta("face_rig", {})
	(f.get("extras", {}) as Dictionary)["stars"] = {"node": ring, "rest": ring.transform}


# --- Expressions --------------------------------------------------------------

func _neutral() -> Dictionary:
	var look: Vector2 = rig.get("rest_look", Vector2.ZERO)
	var lid := float(rig.get("rest_lid", 0.0))
	return {"eyes": String(rig.get("rest_eyes", "open")), "lid_l": lid, "lid_r": lid, "roll": 0.0,
		"look": look, "pupil": 1.0, "wide": 1.0, "brow_up_l": 0.0, "brow_up_r": 0.0,
		"brow_tilt_l": 0.0, "brow_tilt_r": 0.0, "mouth": "rest", "open": 0.0, "mouth_k": 1.0,
		"stars": 0.0, "sweat": 0.0, "blush": 0.0, "shades": 0.0, "pout": 0.0, "spin": 0.0}


## The named expression: neutral, blink, focused, pained, dizzy, joy, smug.
func preset(name: String, t := 0.0) -> Dictionary:
	var e := _neutral()
	var lid := float(rig.get("rest_lid", 0.0))
	match name:
		"blink":
			e["lid_l"] = 1.0
			e["lid_r"] = 1.0
			e["eyes"] = "open"
		"focused":
			e["eyes"] = "open"
			e["lid_l"] = maxf(lid, 0.38)
			e["lid_r"] = maxf(lid, 0.38)
			e["roll"] = 0.25
			e["brow_tilt_l"] = 0.45
			e["brow_tilt_r"] = 0.45
			e["brow_up_l"] = -0.25
			e["brow_up_r"] = -0.25
			e["pupil"] = 0.85
			e["mouth"] = "teeth"
		"pained":
			e["eyes"] = "pain"
			e["brow_tilt_l"] = -0.5
			e["brow_tilt_r"] = -0.5
			e["brow_up_l"] = 0.35
			e["brow_up_r"] = 0.35
			e["mouth"] = "shout"
			e["mouth_k"] = 1.0 + 0.15 * sin(t * 40.0)
			e["open"] = 1.0
			e["sweat"] = 1.0
		"dizzy":
			e["eyes"] = "open"
			e["lid_l"] = 0.3
			e["lid_r"] = 0.5
			e["pupil"] = 0.7
			e["spin"] = 1.0
			e["brow_up_l"] = 0.4
			e["brow_up_r"] = -0.1
			e["brow_tilt_l"] = -0.3
			e["brow_tilt_r"] = 0.2
			e["mouth"] = "wavy"
			e["open"] = 0.3
			e["stars"] = 1.0
		"joy":
			e["eyes"] = "happy"
			e["brow_up_l"] = 0.35
			e["brow_up_r"] = 0.35
			e["mouth"] = "grin"
			e["open"] = 0.6
			e["blush"] = 1.0
		"smug":
			e["lid_l"] = maxf(lid, 0.45)
			e["lid_r"] = maxf(lid, 0.45)
			e["roll"] = -0.2
			e["brow_up_l"] = 0.25
			e["brow_up_r"] = -0.05
			e["mouth"] = "smirk"
	return e


## Each frame, from _pose: state, its clock and the charge; victory_t >= 0 in the
## victory dance; dt: seconds of animation this frame; snap: no easing (stills).
func update(view: Node3D, animal: String, state: int, state_time: float, charge: float, victory_t: float,
		dt: float, snap := false) -> void:
	if rig.is_empty():
		return
	_clock += dt
	var hurt := state == Fighter.State.KNOCKBACK or state == Fighter.State.FALLING
	if _last_state == Fighter.State.KNOCKBACK and state != Fighter.State.KNOCKBACK and not hurt:
		_dizzy = DIZZY_TIME
	_last_state = state
	_dizzy = maxf(0.0, _dizzy - dt)
	var want: Dictionary
	if victory_t >= 0.0:
		want = _victory(animal, victory_t)
	elif hurt:
		want = preset("pained", _clock)
	elif _dizzy > 0.0 and state == Fighter.State.NORMAL:
		want = preset("dizzy")
	else:
		match state:
			Fighter.State.CHARGING:
				want = preset("focused")
				if charge < 0.5:
					want["mouth"] = "flat"
			Fighter.State.SWING, Fighter.State.SIGNATURE, Fighter.State.FLASH_CUT, Fighter.State.COMBO:
				want = preset("focused")
				want["mouth"] = "shout"  # a kiai
				want["open"] = 1.0
			Fighter.State.PARRY, Fighter.State.DODGE, Fighter.State.FLASH_CUT_RECOVERY:
				want = preset("focused")
				want["mouth"] = "flat"
			_:
				want = _neutral()
	# Idle blinks (only while the eyes are open).
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink = BLINK_TIME
		_blink_in = randf_range(BLINK_GAP.x, BLINK_GAP.y)
	_blink = maxf(0.0, _blink - dt)
	if _blink > 0.0 and String(want["eyes"]) == "open" and not snap:
		var b := sin(PI * (1.0 - _blink / BLINK_TIME))
		want["lid_l"] = maxf(float(want["lid_l"]), b)
		want["lid_r"] = maxf(float(want["lid_r"]), b)
	_ease_to(want, 1.0 if snap else 1.0 - exp(-EASE * dt))
	apply(view)


## Eases toward an expression (a preset(), maybe tweaked) with the idle blinks:
## the Room's fighter showcase (ShowcasePose.expression). snap: no easing.
func hold(view: Node3D, want: Dictionary, dt: float, snap := false) -> void:
	if rig.is_empty():
		return
	_clock += dt
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink = BLINK_TIME
		_blink_in = randf_range(BLINK_GAP.x, BLINK_GAP.y)
	_blink = maxf(0.0, _blink - dt)
	if _blink > 0.0 and String(want.get("eyes", "open")) == "open" and not snap:
		var b := sin(PI * (1.0 - _blink / BLINK_TIME))
		want["lid_l"] = maxf(float(want["lid_l"]), b)
		want["lid_r"] = maxf(float(want["lid_r"]), b)
	_ease_to(want, 1.0 if snap else 1.0 - exp(-EASE * dt))
	apply(view)


## Shows an expression at once (the tool's stills, the Smash splat's model).
func preview(view: Node3D, name: String, t := 0.4) -> void:
	_clock = t
	var e := preset(name, t)
	_ease_to(e, 1.0)
	apply(view)


func _ease_to(want: Dictionary, k: float) -> void:
	for key: String in want:
		var v: Variant = want[key]
		if v is float and cur.has(key):
			cur[key] = lerpf(float(cur[key]), float(v), k)
		elif v is Vector2 and cur.has(key):
			cur[key] = (cur[key] as Vector2).lerp(v as Vector2, k)
		else:
			cur[key] = v


## Poses the face's parts from cur.
func apply(_view: Node3D) -> void:
	var eyes_kind := String(cur["eyes"])
	var spin := float(cur["spin"])
	for e: Dictionary in rig.get("eyes", []):
		var side := float(e["side"])
		var s := float(e["s"])
		var piv := e["pivot"] as Node3D
		piv.transform = (e["rest"] as Transform3D) * Transform3D(Basis.from_scale(Vector3.ONE * float(cur["wide"])), Vector3.ZERO)
		var shut_kind := eyes_kind if eyes_kind != "open" else ""
		(e["open"] as Node3D).visible = shut_kind == ""
		for kind: String in ["serene", "happy", "pain"]:
			(e[kind] as Node3D).visible = kind == shut_kind
		var look: Vector2 = cur["look"]
		if spin > 0.01:
			var a := _clock * 9.0 * side
			look = look.lerp(Vector2(cos(a), sin(a)) * 0.9, spin)
		var pupil := e["pupil"] as Node3D
		pupil.position = Vector3(look.x, look.y, 0) * s * 0.36 + Vector3(0, 0, -s * 0.36)
		pupil.scale = Vector3.ONE * float(cur["pupil"])
		if e.has("lid"):
			var lid := clampf(float(cur["lid_l" if side < 0.0 else "lid_r"]), 0.0, 1.0)
			var lp := e["lid"] as Node3D
			lp.visible = lid > 0.04 and shut_kind == ""
			var roll := float(e["lid_roll"]) + float(cur["roll"]) * side
			lp.transform = Transform3D(Basis(Vector3.BACK, roll) * Basis.from_scale(Vector3(1.02, 0.82 + 0.5 * lid, 0.52 + 0.08 * lid)),
				Vector3(0, s * (1.22 - 1.25 * lid), -s * 0.06))
	for b: Dictionary in rig.get("brows", []):
		var side := float(b["side"])
		var s := float(b["s"])
		var up := float(cur["brow_up_l" if side < 0.0 else "brow_up_r"])
		var tilt := float(cur["brow_tilt_l" if side < 0.0 else "brow_tilt_r"])
		(b["node"] as Node3D).transform = (b["rest"] as Transform3D) * Transform3D(Basis(Vector3.BACK, -tilt * side * 0.6),
			Vector3(0, up * s, 0))
	if rig.has("mouth"):
		var m: Dictionary = rig["mouth"]
		var shapes: Dictionary = m["shapes"]
		var kind := String(cur["mouth"])
		if kind == "rest" and m.has("rest_as"):
			kind = String(m["rest_as"])
		if not shapes.has(kind):
			kind = "rest"
		for k: String in shapes:
			(shapes[k] as Node3D).visible = k == kind
		var root := m["root"] as Node3D
		root.scale = Vector3(1.0, float(cur["mouth_k"]), 1.0)
	var ex: Dictionary = rig.get("extras", {})
	if ex.has("jaw"):
		_extra(ex["jaw"], Vector3.ZERO, Vector3(-0.5 * float(cur["open"]), 0, 0))
	if ex.has("bill"):
		var p := float(cur["pout"])
		_extra(ex["bill"], Vector3.ZERO, Vector3.ZERO, Vector3(1.0 - 0.3 * p, 1.0 + 0.25 * p, 1.0 + 0.12 * p))
	if ex.has("shades"):
		_extra(ex["shades"], Vector3(0, -0.12, -0.03) * float(cur["shades"]), Vector3(0.25 * float(cur["shades"]), 0, 0))
	if ex.has("stars"):
		var st := (ex["stars"] as Dictionary)["node"] as Node3D
		st.visible = float(cur["stars"]) > 0.5
		st.rotation = Vector3(0, _clock * 5.0, 0.15 * sin(_clock * 3.0))
	if ex.has("sweat"):
		var sw := (ex["sweat"] as Dictionary)["node"] as Node3D
		sw.visible = float(cur["sweat"]) > 0.3
		sw.transform = (ex["sweat"] as Dictionary)["rest"] as Transform3D
		sw.position.y -= 0.06 * fposmod(_clock * 1.5, 1.0) * float(cur["sweat"])
	if ex.has("blush"):
		var bl := (ex["blush"] as Dictionary)["node"] as Node3D
		bl.visible = float(cur["blush"]) > 0.3


static func _extra(e: Dictionary, dpos: Vector3, drot: Vector3, scl := Vector3.ONE) -> void:
	var rest: Transform3D = e["rest"]
	(e["node"] as Node3D).transform = Transform3D(Basis.from_euler(drot) * rest.basis * Basis.from_scale(scl),
		rest.origin + dpos)


# --- Victory faces --------------------------------------------------------------

## The face an animal pulls t seconds into its victory dance (FighterAnim.victory's
## timings), to its personality.
func _victory(animal: String, t: float) -> Dictionary:
	var e: Dictionary
	match animal:
		"panda":
			# Master Bao: blissful, eyes shut, grinning through the belly-roll; then
			# chomping his bun with happy eyes.
			if t < 1.9:
				e = preset("joy")
				e["eyes"] = "serene"
				e["brow_up_l"] = 0.5
				e["brow_up_r"] = 0.5
			else:
				e = preset("joy")
				var chomp := absf(sin(t * 14.0))
				e["mouth"] = "o" if chomp > 0.6 else "smile"
				e["eyes"] = "happy" if t < 2.6 else "serene"
		"bear":
			# Captain Salmon: a gruff glower and huffs while he thumps his chest, a roar
			# on the slam, then a gruff half-smile and a wink.
			if t < 1.5:
				e = preset("focused")
				var huff := fmod(t, 0.35) < 0.15
				e["mouth"] = "o" if huff else "frown"
			elif t < 2.45:
				e = preset("focused")
				e["mouth"] = "shout"
				e["brow_up_l"] = 0.2
				e["brow_up_r"] = 0.2
			else:
				e = preset("smug")
				e["mouth"] = "smirk"
				if t > 2.65 and t < 3.1 or fmod(t, 3.0) < 0.3 and t > 3.2:
					e["lid_r"] = 1.0
					e["brow_up_r"] = -0.3
					e["brow_up_l"] = 0.4
		"rhino":
			# Iron Horn: stern through the snorts, a slow solemn nod (eyes shut) on
			# the head toss, stern stomps, then the tiniest proud smile.
			e = preset("focused")
			e["mouth"] = "flat"
			if t < 0.75:
				e["mouth"] = "o" if fmod(t, 0.35) < 0.14 else "flat"
			elif t < 1.6:
				e["lid_l"] = 0.9
				e["lid_r"] = 0.9
			elif t > 2.9:
				e["mouth"] = "smile"
				e["brow_tilt_l"] = 0.1
				e["brow_tilt_r"] = 0.1
				e["brow_up_l"] = 0.1
				e["brow_up_r"] = 0.1
				e["lid_l"] = 0.45
				e["lid_r"] = 0.45
		"elephant":
			# Lao Heffalump: serene, eyes shut and smiling as the trunk rises; then
			# delighted, eyes wide open and brows lifted, beaming.
			if t < 1.2:
				e = _neutral()
				e["eyes"] = "serene"
				e["mouth"] = "smile"
			elif t < 2.3:
				e = _neutral()
				e["lid_l"] = 0.0
				e["lid_r"] = 0.0
				e["wide"] = 1.15
				e["pupil"] = 1.15
				e["look"] = Vector2(0, 0.3)
				e["brow_up_l"] = 0.9
				e["brow_up_r"] = 0.9
				e["brow_tilt_l"] = -0.3
				e["brow_tilt_r"] = -0.3
				e["mouth"] = "grin"
			else:
				e = preset("joy")
				e["brow_up_l"] = 0.7
				e["brow_up_r"] = 0.7
		"tiger":
			# Tig-Hu: a cocky glare in the crouch, a whoop in the air, a roar, then the
			# biggest grin and an eyebrow waggle.
			if t < 0.65:
				e = preset("smug")
				e["brow_tilt_l"] = 0.4
				e["brow_tilt_r"] = 0.4
			elif t < 1.75:
				e = preset("joy")
				e["eyes"] = "open"
				e["wide"] = 1.15
				e["mouth"] = "shout"
			elif t < 2.85:
				e = preset("focused")
				e["mouth"] = "shout"
				e["mouth_k"] = 1.25
			else:
				e = preset("smug")
				e["mouth"] = "grin"
				var w := sin(t * 18.0) if fmod(t - 2.85, 2.4) < 0.8 else 0.0
				e["brow_up_l"] = 0.35 + 0.45 * w
				e["brow_up_r"] = 0.35 - 0.45 * w
				e["brow_tilt_l"] = -0.2
				e["brow_tilt_r"] = -0.2
		"monkey":
			# Xiao Wukong: a whoop through the backflip, a grin, then a cheeky wink
			# and tongue out.
			if t < 1.1:
				e = preset("joy")
				e["mouth"] = "shout" if t > 0.3 else "grin"
			elif t < 1.6:
				e = preset("joy")
				e["eyes"] = "open"
			else:
				e = preset("smug")
				e["mouth"] = "tongue"
				e["lid_l"] = 1.0
				e["brow_up_r"] = 0.55
				e["brow_up_l"] = -0.2
				e["look"] = Vector2(-0.3, 0.1)
		"crane":
			# Lady Lotus: a graceful glance up as the wings open, then eyes closed in
			# an elegant smile through the pirouette, a blush on the bow.
			e = _neutral()
			if t < 0.8:
				e["eyes"] = "open"
				e["lid_l"] = 0.45
				e["lid_r"] = 0.45
				e["look"] = Vector2(0, 0.5)
				e["brow_up_l"] = 0.3
				e["brow_up_r"] = 0.3
			else:
				e["eyes"] = "serene"
				e["blush"] = 1.0 if t > 1.2 else 0.0
				e["brow_up_l"] = 0.2
				e["brow_up_r"] = 0.2
		"kangaroo":
			# Roo-Roo: wide, excited eyes, a "hup!" on every punch, a big grin.
			e = preset("joy")
			e["eyes"] = "open"
			e["wide"] = 1.22
			e["pupil"] = 1.3
			e["look"] = Vector2(0, 0.25)
			e["brow_up_l"] = 0.55 + 0.15 * absf(sin(t * 10.0))
			e["brow_up_r"] = e["brow_up_l"]
			e["brow_tilt_l"] = -0.25
			e["brow_tilt_r"] = -0.25
			var hup := false
			for at: float in [0.15, 0.4, 0.65, 0.95, 1.95, 2.55]:
				hup = hup or (t > at and t < at + 0.2)
			e["mouth"] = "shout" if hup else "grin"
			if t > 3.0:
				e["eyes"] = "happy"
		"rabbit":
			# Jade Rabbit: a rock-star sneer, the star shades slid down to peek over
			# with a cocked brow, then a big shout on the final leap.
			e = preset("smug")
			e["mouth"] = "sneer"
			e["brow_up_r"] = 0.6
			e["brow_tilt_r"] = -0.2
			e["brow_up_l"] = -0.15
			e["brow_tilt_l"] = 0.35
			if t > 1.2 and t < 2.75:
				e["shades"] = 1.0
				e["lid_l"] = 0.4
				e["lid_r"] = 0.4
				e["look"] = Vector2(0.2, 0.1)
			if t >= 2.75:
				e["mouth"] = "shout" if fmod(t - 2.75, 1.6) < 0.9 else "sneer"
				e["mouth_k"] = 1.2
				e["brow_up_l"] = 0.4
				e["brow_up_r"] = 0.7
		"mouse":
			# Xiao Shu: nervous glances while he sneaks, a start of surprise (he won?),
			# then relief, worried brows and happy eyes, the sweat drop falling away.
			if t < 1.25:
				e = _neutral()
				e["look"] = Vector2(0.8 * signf(sin(t * 3.2)), 0.0)
				e["brow_tilt_l"] = -0.4
				e["brow_tilt_r"] = -0.4
				e["sweat"] = 1.0
			elif t < 1.9:
				e = _neutral()
				e["wide"] = 1.28
				e["pupil"] = 0.55
				e["lid_l"] = 0.0
				e["lid_r"] = 0.0
				e["brow_up_l"] = 0.9
				e["brow_up_r"] = 0.9
				e["brow_tilt_l"] = -0.3
				e["brow_tilt_r"] = -0.3
				e["mouth"] = "o"
				e["sweat"] = 1.0
			else:
				e = preset("joy")
				e["brow_tilt_l"] = -0.45
				e["brow_tilt_r"] = -0.45
				e["mouth"] = "smile"
				e["sweat"] = 1.0 if t < 2.5 else 0.0
		"frog":
			# Lily-Za: lazy half-lidded grin, eyes shut savouring the swig, a hiccup
			# that pops them open, then back to lazy.
			e = _neutral()
			e["lid_l"] = 0.62
			e["lid_r"] = 0.62
			e["roll"] = -0.15
			e["mouth"] = "rest"
			if t > 1.95 and t < 2.9:
				e["eyes"] = "serene"
				e["blush"] = 1.0
			elif t >= 2.9 and t < 3.25:
				e["lid_l"] = 0.0
				e["lid_r"] = 0.0
				e["wide"] = 1.2
				e["pupil"] = 0.7
				e["mouth"] = "o"
		"duck":
			# Auntie Yaya: a scolding pout and a disapproving look down the bill through
			# the strut, a satisfied huff (eyes shut, bill open), then content.
			e = _neutral()
			if t < 1.85:
				e["pout"] = 1.0
				e["lid_l"] = 0.5
				e["lid_r"] = 0.5
				e["brow_up_l"] = 0.35
				e["brow_up_r"] = 0.35
				e["brow_tilt_l"] = 0.25
				e["brow_tilt_r"] = 0.25
				e["look"] = Vector2(0.5 * sin(t * 2.0), -0.2)
			elif t < 2.5:
				e["eyes"] = "serene"
				e["open"] = 0.6 if t < 2.2 else 0.0
				e["brow_up_l"] = 0.4
				e["brow_up_r"] = 0.4
			else:
				e["eyes"] = "happy"
				e["blush"] = 1.0
				e["brow_up_l"] = 0.2
				e["brow_up_r"] = 0.2
		_:
			e = preset("joy")
	return e
