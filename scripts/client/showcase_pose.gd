class_name ShowcasePose
extends RefCounted
## Each Fighter's character pose on the Room's fighter showcase (FighterShowcase),
## pure presentation (client only): a quick entrance when the fighter comes on,
## then a looping idle in a pose that says who they are, breathing, with a
## little flourish every few seconds, and the face to go with it.
##
## Kept apart from FighterAnim (the match's poses) on purpose; it only uses
## FighterAnim's helpers (body, arms, rig, club, wings) on the model built by
## client.gd's build_fighter_model. Every function is a pure function of the
## time it is given. Axes as FighterAnim: the model's front is -Z, +X its right.

const ENTRANCE := 0.62  ## seconds of the entrance
const FLOURISH_EVERY := 4.2  ## seconds between flourishes
const FLOURISH_TIME := 1.1  ## seconds each flourish lasts
const A := preload("res://scripts/client/fighter_anim.gd")


## How a fighter comes on: heavies drop in and slam the pedestal, mediums spin
## in, lights hop in from the side.
static func entrance_kind(animal: String) -> String:
	match Rules.archetype_of(animal):
		"heavy":
			return "slam"
		"light":
			return "hop"
	return "spin"


## When the feet hit the pedestal (s), for the dust puff.
static func landing_at(animal: String) -> float:
	match entrance_kind(animal):
		"slam":
			return 0.3
		"hop":
			return 0.42
	return 0.36


## The pivot holding the model, t seconds into the entrance: where it is, its
## turn and squash. h: the model's height (metres).
static func entrance(animal: String, t: float, h: float) -> Transform3D:
	var land := landing_at(animal)
	var after := clampf((t - land) / (ENTRANCE - land), 0.0, 1.0)
	var squash := sin(PI * after) * (1.0 - after)  # a squash on landing that settles
	var y := 0.0
	var yaw := 0.0
	var side := 0.0
	var k := 1.0
	var flat := 0.0
	match entrance_kind(animal):
		"slam":
			# From above the frame, falling faster and faster, then a heavy squash.
			var f := clampf(t / land, 0.0, 1.0)
			y = h * 1.6 * (1.0 - f * f)
			flat = 0.32 * squash
		"hop":
			# A hop in from the left, a little spin on the way.
			var f := clampf(t / land, 0.0, 1.0)
			side = -h * 1.4 * (1.0 - f)
			y = h * 0.9 * sin(PI * f) * (1.0 - f * 0.3)
			yaw = -TAU * 0.5 * (1.0 - ease(f, 0.6))
			flat = 0.22 * squash
		_:
			# A whirl up out of nothing, one and a half turns, growing as it turns.
			var f := clampf(t / land, 0.0, 1.0)
			yaw = TAU * 1.5 * (1.0 - ease(f, 0.4))
			k = lerpf(0.2, 1.0, ease(f, 0.5)) + 0.08 * sin(PI * after) * (1.0 - after)
			y = h * 0.25 * sin(PI * f)
			flat = 0.15 * squash
	var scl := Vector3(k * (1.0 + flat), k * (1.0 - flat), k * (1.0 + flat))
	return Transform3D(Basis(Vector3.UP, yaw).scaled(scl), Vector3(side, y, 0))


## 0..1: how far into a flourish the idle is t seconds in (0 between them).
static func flourish(t: float) -> float:
	var since := fmod(maxf(0.0, t - 1.6), FLOURISH_EVERY)
	return clampf(since / FLOURISH_TIME, 0.0, 1.0) if since < FLOURISH_TIME else 0.0


## A smooth 0..1..0 bell over the flourish.
static func _bell(f: float) -> float:
	return sin(PI * f) if f > 0.0 else 0.0


## Where a builder's _arms arm of this length ends (its paw), in its pivot's frame.
static func _paw(h: float, length: float, side: float) -> Vector3:
	return -(Basis.from_euler(Vector3(0, 0, 0.3 * side)) * Vector3.UP) * h * length * 0.96


## Extra things a fighter holds on the showcase only: Xiao Shu's cheese.
static func add_props(view: Node3D, animal: String) -> void:
	if animal != "mouse":
		return
	var rig: Dictionary = view.get_meta("rig", {})
	if not rig.has("arm_l"):
		return
	var arm := (rig["arm_l"] as Array)[0] as Node3D
	var h := float(view.get_meta("h", 2.0))
	var r := float(view.get_meta("r", 0.45))
	var wedge := PrismMesh.new()
	wedge.left_to_right = 0.0
	wedge.size = Vector3(r * 0.75, r * 0.5, r * 0.42)
	var cheese := ModelKit.mat(Color("f6c843"))
	var at := _paw(h, 0.3, -1.0) + Vector3(0, 0, -r * 0.12)
	var mi := ModelKit.part(arm, wedge, cheese, at, Vector3(0.0, 0.4, 0.15))
	mi.name = "Cheese"
	var hole := ModelKit.mat(Color("d9a62a"))
	for p: Vector3 in [Vector3(-0.12, -0.05, -0.5), Vector3(0.1, 0.06, -0.5), Vector3(0.02, -0.12, 0.5)]:
		ModelKit.part(mi, ModelKit.sphere(r * 0.06), hole, Vector3(p.x * r * 2.0, p.y * r * 2.0, p.z * r * 0.42),
			Vector3.ZERO, Vector3(1, 1, 0.4))


## The idle character pose, t seconds after the fighter came on.
static func idle(view: Node3D, animal: String, t: float) -> void:
	var h := float(view.get_meta("h", 2.0))
	var r := float(view.get_meta("r", 0.5))
	var br := sin(t * 2.1)  # breathing
	var f := flourish(t)
	var fb := _bell(f)
	match animal:
		"panda":
			# Master Bao: leaning back, belly out and proud, the bun held up to admire,
			# the other paw patting the belly; the flourish is a belly-laugh and a nibble.
			var laugh := absf(sin(f * PI * 6.0)) * fb
			A.body(view, Vector3(0, 0.03 * laugh, 0), Vector3(0.2 + 0.03 * br + 0.06 * laugh, 0, 0.04 * sin(t * 1.3)),
				Vector3(1.04 + 0.02 * br + 0.05 * laugh, 0.98 - 0.03 * laugh, 1.06 + 0.02 * br + 0.05 * laugh), 0.0)
			var pat := absf(sin(t * 4.0)) * (1.0 - fb)
			A.arms(view, 1.95 + 0.3 * fb + 0.05 * br, -0.55, 0.45 + 0.2 * pat, -0.45)
			A.club(view, 0.95, -2.5, 1.05)
		"bear":
			# Captain Salmon: feet planted wide, a fist on the hip, the salmon held up
			# like a prize; the flourish shakes it at you, gruffly.
			var shake := sin(f * PI * 8.0) * fb
			A.body(view, Vector3(0, 0, 0), Vector3(-0.06 + 0.02 * br, 0.1 * shake, 0), Vector3(1.03 + 0.02 * br, 1.0, 1.03))
			A.rig(view, "leg_l", Vector3.ZERO, Vector3(0, 0, -0.18))
			A.rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.18))
			A.arms(view, 0.35, 0.75, 2.2 + 0.25 * fb, 0.2)
			A.club(view, 0.75 + 0.15 * fb, -0.8 + 0.35 * shake, 1.1, true, 0.0, Vector3(r * 1.05, r * 0.2, -r * 0.1))
		"rhino":
			# Iron Horn: a stern, wide sumo stance, arms folded, the pillar planted
			# upright at his side; the flourish is one ground-shaking stomp.
			var lift := smoothstep(0.0, 0.4, f) * (1.0 - smoothstep(0.4, 0.5, f))
			var thud := sin(PI * clampf((f - 0.45) / 0.3, 0.0, 1.0))
			A.body(view, Vector3(0, -0.03 + 0.1 * lift, 0), Vector3(0.04 + 0.02 * br, 0, -0.08 * lift),
				Vector3(1.06 + 0.12 * thud, 0.95 - 0.1 * thud + 0.015 * br, 1.06 + 0.12 * thud), 0.0)
			A.rig(view, "leg_l", Vector3(0, 0.22 * lift, 0), Vector3(-0.3 * lift, 0, -0.3 - 0.3 * lift))
			A.rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.3))
			A.arms(view, 1.25, -0.55, 1.15, -0.5)
			A.club(view, PI * 0.5 - 0.06, -0.9, 0.05, true, 0.0, Vector3(r * 1.3, 0, -r * 0.3))
		"elephant":
			# Lao Heffalump: serene, palms together, the trunk raised high and swaying
			# slowly; the flourish curls it higher in a quiet toot.
			var sway := sin(t * 0.9)
			A.body(view, Vector3(0, 0.02 * br, 0), Vector3(0.1 + 0.02 * br, 0, 0.05 * sway), Vector3(1.0, 1.0 + 0.015 * br, 1.0), 0.0)
			A.rig(view, "trunk", Vector3.ZERO, Vector3(2.35 + 0.45 * fb + 0.06 * br, 0, 0.2 * sway))
			A.arms(view, 1.05, -0.42, 1.05, -0.42)
			A.club(view, 1.25, -2.7, 1.1)
		"tiger":
			# Tig-Hu: a low, coiled crouch, claws out, tail-up ready to pounce; the
			# flourish rears up in a roar.
			var roar := fb
			A.body(view, Vector3(0, -0.06 * (1.0 - roar), 0), Vector3(-0.38 + 0.5 * roar + 0.03 * br, 0.12, 0),
				Vector3(1.1 - 0.1 * roar, 0.84 + 0.2 * roar + 0.02 * br, 1.1 - 0.1 * roar), 0.0)
			A.rig(view, "leg_l", Vector3.ZERO, Vector3(0.35, 0, -0.25))
			A.rig(view, "leg_r", Vector3.ZERO, Vector3(-0.25, 0, 0.25))
			var claw := 0.06 * sin(t * 3.0)
			A.arms(view, 1.25 + claw + 1.1 * roar, 0.4 + 0.4 * roar, 0.75 - claw + 1.6 * roar, 0.55 + 0.3 * roar)
			A.club(view, -0.75 + 0.5 * roar, -2.6, 0.9)
		"monkey":
			# Xiao Wukong: leaning cheekily on his staff, planted upright, one leg
			# crossed, a paw behind his head; the flourish is a hop and a wink.
			var hop := sin(PI * f) * 0.18
			A.body(view, Vector3(0.06, hop, 0), Vector3(0.02 * br, -0.25, -0.16 + 0.03 * sin(t * 1.4)), Vector3.ONE, 0.0)
			A.rig(view, "leg_l", Vector3(0.1, 0.04, 0), Vector3(0, 0, 0.45))
			A.arms(view, 2.85, 0.5, 2.25 + 0.15 * sin(t * 1.4), 0.55)
			A.club(view, PI * 0.5 - 0.04, -0.6, 0.25, false, 0.0, Vector3(r * 1.5, 0, -r * 0.4))
		"crane":
			# Lady Lotus: the crane stance on one leg, wings open like petals, the rod
			# held out like a dancer's ribbon; the flourish beats the wings once.
			var beat := fb
			A.body(view, Vector3(0, 0.1 + 0.02 * br + 0.06 * beat, 0), Vector3(0.05, 0, 0.03 * sin(t * 1.1)), Vector3.ONE, 0.0)
			var out := 1.0 + 0.05 * br + 0.25 * beat
			var up := 0.45 + 0.6 * beat
			A.rig(view, "wing_l", Vector3.ZERO, Vector3(0, -out, -up))
			A.rig(view, "wing_r", Vector3.ZERO, Vector3(0, out, up))
			A.rig(view, "leg_l", Vector3(0, 0.14, 0), Vector3(-1.45, 0, -0.35))
			A.rig(view, "leg_r", Vector3.ZERO, Vector3(0.05, 0, 0))
			A.club(view, 0.45 + 0.2 * beat + 0.05 * br, -PI / 2, 1.15)
		"kangaroo":
			# Roo-Roo: up on the toes in a boxing stance, gloves up, bouncing; the
			# flourish is a quick one-two.
			var bob := absf(sin(t * 6.5))
			var jab_l := sin(PI * clampf(f / 0.4, 0.0, 1.0))
			var jab_r := sin(PI * clampf((f - 0.35) / 0.4, 0.0, 1.0))
			A.body(view, Vector3(0, 0.06 * bob, 0), Vector3(-0.15, 0.3 * (jab_l - jab_r) + 0.15, 0),
				Vector3(1.0, 1.0 + 0.04 * bob, 1.0))
			for side: String in ["l", "r"]:
				A.rig(view, "glove_" + side, Vector3.ZERO, Vector3.ZERO, 1.0)
			A.rig(view, "arm_l", Vector3(0.08, 0.12, -0.7) * jab_l + Vector3(-0.06, -0.08, 0.0) * (1.0 - jab_l),
				Vector3(-0.8 * jab_l - 0.2 * (1.0 - jab_l), 0, 0))
			A.rig(view, "arm_r", Vector3(-0.08, 0.12, -0.7) * jab_r + Vector3(0.06, -0.08, 0.0) * (1.0 - jab_r),
				Vector3(-0.8 * jab_r - 0.2 * (1.0 - jab_r), 0, 0))
			A.rig(view, "feet", Vector3(0, 0.04 * bob, 0), Vector3.ZERO)
			A.hide_club(view)
		"rabbit":
			# Jade Rabbit: a wide rock stance, leaning back, the jade guitar slung
			# across her, strumming; the flourish is a big windmill and a jump.
			var strum := exp(-fmod(t, 0.5) * 9.0) * (1.0 - fb)
			var jump := sin(PI * clampf((f - 0.5) / 0.45, 0.0, 1.0))
			var mill := smoothstep(0.0, 0.5, f) * (1.0 - smoothstep(0.5, 0.6, f))
			A.body(view, Vector3(0, 0.4 * jump, 0),
				Vector3(0.18 - 0.14 * strum + 0.15 * jump, 0.25, 0.05 * sin(t * 3.0)),
				Vector3(1.0 + 0.04 * strum, 1.0 - 0.04 * strum + 0.1 * jump, 1.0 + 0.04 * strum))
			A.rig(view, "leg_l", Vector3.ZERO, Vector3(0, 0, -0.45))
			A.rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.45))
			A.rig(view, "foot_l", Vector3(-0.06, 0, 0), Vector3.ZERO)
			A.rig(view, "foot_r", Vector3(0.06, 0, 0), Vector3.ZERO)
			A.arms(view, 1.15 + 0.4 * jump, 0.75, 0.6 + 0.35 * (1.0 - strum) + 2.2 * mill, -0.3 + 0.2 * strum + 0.8 * mill)
			A.club(view, 0.45 + 0.6 * jump, PI * 0.42, 0.72, true, 0.25 - 0.2 * jump)
		"mouse":
			# Xiao Shu: crouched low, ready to scurry, cheese clutched to his chest,
			# glancing about; the flourish is a quick nibble.
			var glance := sin(t * 1.7) + 0.4 * sin(t * 4.3)
			var nib := absf(sin(f * PI * 7.0)) * fb
			A.body(view, Vector3(0, -0.02 + 0.015 * br, 0), Vector3(-0.32 + 0.12 * fb, 0.25 * glance * (1.0 - fb), 0.04 * br),
				Vector3(1.04, 0.88 + 0.03 * nib, 1.04), 0.0)
			A.rig(view, "foot_l", Vector3(0, 0, 0.05), Vector3.ZERO)
			A.rig(view, "foot_r", Vector3(0, 0.03 * absf(sin(t * 9.0)), -0.05), Vector3.ZERO)
			A.arms(view, 1.55 + 0.25 * fb + 0.05 * nib, -0.15, 0.7, 0.35)
			A.club(view, -0.6, -2.5, 0.8)
		"frog":
			# Lily-Za: a lazy ping-pong ready stance, knees wide, paddle drawn back,
			# swaying side to side; the flourish is a practice forehand.
			var shuffle := sin(t * 2.4)
			var swing := ease(clampf(f / 0.35, 0.0, 1.0), 0.4) * (1.0 - smoothstep(0.55, 1.0, f))
			A.body(view, Vector3(0.05 * shuffle, 0.02 * absf(shuffle), 0),
				Vector3(-0.12, 0.35 - 0.9 * swing, 0.06 * shuffle), Vector3(1.06, 0.93 + 0.02 * br, 1.06), r)
			A.club(view, 0.7 - 0.6 * swing, lerpf(-2.75, 0.9, swing), 1.0)
		"duck":
			# Auntie Yaya: chest out, a wing on her hip, the furled umbrella pointed
			# straight at you; the flourish wags it, scolding, with a foot tap.
			var wag := sin(f * PI * 8.0) * fb
			var tap := maxf(0.0, sin(t * 5.0)) * (1.0 - fb)
			A.body(view, Vector3.ZERO, Vector3(0.22 + 0.02 * br + 0.05 * wag, 0.25, 0.04 * wag), Vector3(1.04, 1.0, 1.04), 0.0)
			A.rig(view, "wing_l", Vector3.ZERO, Vector3(0, -0.6, -0.5))
			A.rig(view, "wing_r", Vector3.ZERO, Vector3(0.6, 0.5, 0.35))
			A.rig(view, "leg_r", Vector3(0, 0.05 * tap, 0), Vector3(0.3 * tap, 0, 0))
			A.club(view, 0.18 + 0.25 * wag, -1.25 + 0.1 * wag, 1.1)
		_:
			A.body(view, Vector3(0, 0.02 * br, 0), Vector3.ZERO)
			A.club(view, -0.35, -0.87)


## The face for the idle t seconds in: a preset (FighterFace.preset) to the
## fighter's personality, changing on the flourish.
static func expression(face: FighterFace, animal: String, t: float) -> Dictionary:
	var f := flourish(t)
	var on := f > 0.0
	var e: Dictionary
	match animal:
		"panda":
			e = face.preset("joy")
			if on:
				e["eyes"] = "serene"
				e["mouth"] = "o" if absf(sin(f * PI * 7.0)) > 0.6 else "grin"
		"bear":
			e = face.preset("focused")
			e["mouth"] = "shout" if on else "frown"
			e["open"] = 0.6 if on else 0.0
		"rhino":
			e = face.preset("focused")
			e["mouth"] = "o" if on and f > 0.4 and f < 0.7 else "flat"
		"elephant":
			e = face.preset("joy")
			e["eyes"] = "serene"
			e["blush"] = 0.0
			e["mouth"] = "o" if on else "smile"
			e["open"] = 0.4 if on else 0.0
		"tiger":
			e = face.preset("focused")
			if on:
				e["mouth"] = "shout"
				e["open"] = 1.0
		"monkey":
			e = face.preset("smug")
			if on:
				e["lid_l"] = 1.0
				e["mouth"] = "tongue"
		"crane":
			e = face.preset("smug")
			e["mouth"] = "smile"
			e["eyes"] = "serene" if on else String(e["eyes"])
		"kangaroo":
			e = face.preset("focused")
			e["mouth"] = "shout" if on else "grin"
			e["lid_l"] = 0.15
			e["lid_r"] = 0.15
		"rabbit":
			e = face.preset("joy")
			e["blush"] = 0.0
			if on:
				e["mouth"] = "shout"
				e["open"] = 1.0
				e["eyes"] = "happy"
			else:
				e["eyes"] = "open"
				e["mouth"] = "smirk"
		"mouse":
			e = face.preset("neutral")
			e["wide"] = 1.15
			e["look"] = Vector2(0.5 * sin(t * 1.7), 0.1)
			e["mouth"] = "teeth" if on else "o"
			e["open"] = 0.3
		"frog":
			e = face.preset("smug")
			if on:
				e["mouth"] = "tongue"
		"duck":
			e = face.preset("focused")
			e["mouth"] = "shout" if on and fmod(f, 0.25) < 0.14 else "frown"
			e["open"] = 0.7 if on else 0.0
			e["brow_tilt_l"] = 0.6
			e["brow_tilt_r"] = 0.6
		_:
			e = face.preset("neutral")
	return e
