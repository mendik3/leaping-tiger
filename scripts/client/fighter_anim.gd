class_name FighterAnim
extends RefCounted
## Body animation for a Fighter's model, pure presentation (client only): the
## Dodge roll, the Recovery's tucked push, the Flash Cut's lunge, each animal's Combo hits and Signature, the Mouse's Scurry and the victory
## dance the winner of a Round plays while the "Round over" pause runs.
##
## It only moves the model built by client.gd's build_fighter_model: its Body,
## its Club and the named rig pivots ("arm_l", "trunk", "wing_r", ...). It never
## reads or writes simulation state, so prediction (ADR 0003) is untouched.
## Every function is a pure function of the time it is given.
##
## Axes: the model's front is -Z. Body rotation.x < 0 leans forward, > 0 back.
## An arm's rotation.x swings it forward and up (PI/2 points it ahead, PI up).

const VICTORY_TIME := 3.2  ## seconds of each victory dance, after which it loops a short flourish
## Fighters that stand on four legs (Princess Sparkle): forelegs on the arm
## pivots, no hands, the horn as the Club. See arms() and horn().
const QUADRUPEDS: Array[String] = ["unicorn"]
## How far a quadruped's foreleg swings for an arm's swing in a shared pose.
const QUADRUPED_LEG_SWING := 0.5
## A horn thrust or toss turns the whole Body (horn()): about this share of its
## height (her shoulders), by this share of the asked-for dip.
const HORN_PIVOT := 0.35
const HORN_BODY_TURN := 0.6


## Puts the model back at rest: body upright on its feet, every rig pivot as built.
static func reset(view: Node3D) -> void:
	(view.get_node("Body") as Node3D).transform = Transform3D.IDENTITY
	var rig: Dictionary = view.get_meta("rig", {})
	for k: String in rig:
		var e: Array = rig[k]
		var n := e[0] as Node3D
		n.transform = e[1]
		n.visible = bool(e[2])


## Sets the body: offset, then rotation about a point pivot metres up (default
## the middle of the body), and scale about the feet.
static func body(view: Node3D, off: Vector3, rot: Vector3, scl := Vector3.ONE, pivot := -1.0) -> void:
	body_basis(view, off, Basis.from_euler(rot), scl, pivot)


static func body_basis(view: Node3D, off: Vector3, turn: Basis, scl := Vector3.ONE, pivot := -1.0) -> void:
	var py := pivot if pivot >= 0.0 else float(view.get_meta("h", 2.0)) * 0.42
	var t := Transform3D(Basis.IDENTITY, off + Vector3(0, py, 0))
	t = t * Transform3D(turn, Vector3.ZERO)
	t = t * Transform3D(Basis.IDENTITY, Vector3(0, -py, 0))
	t = t * Transform3D(Basis.from_scale(scl), Vector3.ZERO)
	(view.get_node("Body") as Node3D).transform = t


## Poses the club: tilt up (+) or down (-), yaw (0 straight ahead, negative to
## the right), at height times its usual grip height. follow: carried along
## with the body's offset and rotation (not its squash).
static func club(view: Node3D, tilt: float, yaw: float, height := 1.0, follow := true, roll := 0.0,
		shift := Vector3.ZERO) -> void:
	var c := view.get_node("Club") as Node3D
	var local := Transform3D(Basis.from_euler(Vector3(tilt, yaw, roll)),
		Vector3(0, float(view.get_meta("club_y", 1.0)) * height, 0) + shift)
	if follow:
		var b := (view.get_node("Body") as Node3D).transform
		local = Transform3D(b.basis.orthonormalized(), b.origin) * local
	c.transform = local
	c.visible = true


static func hide_club(view: Node3D) -> void:
	(view.get_node("Club") as Node3D).visible = false


## Moves a rig pivot from its rest pose: shifted by dpos, turned by drot (in the
## body's frame). Missing pivots are ignored, so any animal can be asked.
static func rig(view: Node3D, part: String, dpos: Vector3, drot := Vector3.ZERO, scl := 1.0) -> void:
	var r: Dictionary = view.get_meta("rig", {})
	if not r.has(part):
		return
	var e: Array = r[part]
	var n := e[0] as Node3D
	var rest: Transform3D = e[1]
	n.transform = Transform3D(Basis.from_euler(drot) * rest.basis.scaled(Vector3.ONE * scl), rest.origin + dpos)
	n.visible = true


## Both arms: fwd swings each forward and up, out lifts it out to the side.
## A four-legged Fighter (QUADRUPEDS: build_fighter_model sets the view's
## "quadruped" meta) has forelegs on its arm pivots: they swing half as far
## (a pose's arm thrown forward is a foreleg lifted and pawing) and never out
## to the side, so every shared pose reads as legs, not arms.
static func arms(view: Node3D, fwd_l: float, out_l: float, fwd_r: float, out_r: float) -> void:
	if bool(view.get_meta("quadruped", false)):
		fwd_l *= QUADRUPED_LEG_SWING
		fwd_r *= QUADRUPED_LEG_SWING
		out_l = 0.0
		out_r = 0.0
	rig(view, "arm_l", Vector3.ZERO, Vector3(fwd_l, 0, -out_l))
	rig(view, "arm_r", Vector3.ZERO, Vector3(fwd_r, 0, out_r))


## Both wings spread by k (0 folded at the sides, 1 swung straight out and
## raised a little, a size bigger so they read from above; past 1 they beat up).
static func wings(view: Node3D, k: float) -> void:
	var out := 1.35 * clampf(k, 0.0, 1.0)
	var up := 0.7 * k
	rig(view, "wing_l", Vector3.ZERO, Vector3(0, -out, -up), 1.0 + 0.5 * clampf(k, 0.0, 1.0))
	rig(view, "wing_r", Vector3.ZERO, Vector3(0, out, up), 1.0 + 0.5 * clampf(k, 0.0, 1.0))


## Body rotations, release offsets and club follow-through for each cast.
const PROJECTILE_POSES := {
	"panda": [Vector3(-12, -38, 6), Vector3(20, 33, -10), Vector3(0, -0.07, -0.29), Vector3(-12, 72, -28)],
	"bear": [Vector3(-26, 13, -8), Vector3(35, -18, 12), Vector3(0, -0.24, -0.22), Vector3(-62, -6, 12)],
	"rhino": [Vector3(10, -13, -7), Vector3(-29, 11, 5), Vector3(0, 0.08, -0.36), Vector3(45, -8, 24)],
	"elephant": [Vector3(-23, -22, 12), Vector3(-12, 29, -12), Vector3(0.06, 0.1, -0.13), Vector3(39, 88, 0)],
	"tiger": [Vector3(7, 48, 16), Vector3(21, -54, -21), Vector3(-0.15, 0.1, -0.34), Vector3(17, -100, 54)],
	"monkey": [Vector3(-26, -48, -17), Vector3(8, 75, 15), Vector3(0.12, 0.28, -0.22), Vector3(68, 126, 40)],
	"crane": [Vector3(-15, -29, -12), Vector3(12, 52, 28), Vector3(0.2, 0.22, -0.1), Vector3(36, 111, 63)],
	"kangaroo": [Vector3(-15, -40, -7), Vector3(27, 38, 5), Vector3(0, 0.13, -0.37), Vector3(18, 12, 4)],
	"rabbit": [Vector3(-12, -36, 18), Vector3(-16, 29, -9), Vector3(-0.02, 0.12, -0.08), Vector3(24, 8, 68)],
	"mouse": [Vector3(18, -35, -14), Vector3(28, 12, 18), Vector3(0.22, -0.1, -0.29), Vector3(-12, 12, -27)],
	"frog": [Vector3(-10, -52, -14), Vector3(23, 45, 15), Vector3(0, -0.15, -0.25), Vector3(-46, 86, 22)],
	"duck": [Vector3(-13, -58, 15), Vector3(6, 54, -24), Vector3(-0.12, 0.23, -0.13), Vector3(41, 28, -68)],
}


static func projectile(view: Node3D, animal: String, st: float) -> void:
	var pose: Array = PROJECTILE_POSES.get(animal, PROJECTILE_POSES["tiger"])
	var release := smoothstep(0.016, Rules.PROJECTILE_STARTUP + 0.052, st)
	var settle := 1.0 - smoothstep(Rules.PROJECTILE_STARTUP + 0.065, Rules.PROJECTILE_RECOVERY, st)
	var wind: Vector3 = pose[0]
	var swing: Vector3 = pose[1]
	var offset: Vector3 = pose[2]
	var club_angles: Vector3 = pose[3]
	var follow := release * settle
	body(view, offset * follow, wind.lerp(swing, release) * (settle * PI / 180.0))
	var angle := Vector3(-28, -125, 10).lerp(club_angles, release)
	angle = Vector3(-20, -50, 0).lerp(angle, settle) * (PI / 180.0)
	club(view, angle.x, angle.y, 1.0 + offset.y * follow, true, angle.z)
	match animal:
		"panda": arms(view, 1.55 * follow, 0.2 * follow, 1.65 * follow, 0.35 * follow)
		"bear": arms(view, 0.7 * follow, 0.45 * follow, 2.0 * settle * (1.0 - release), 0.2)
		"rhino": rig(view, "head", Vector3(0, 0.06, -0.15) * follow, Vector3(-0.35, 0, 0) * follow)
		"elephant": rig(view, "trunk", Vector3(0, 0.12, -0.18) * follow, Vector3(-1.3, 0.3, 0) * follow)
		"tiger": arms(view, 0.65 * follow, 0.8 * follow, 1.7 * follow, 0.4 * follow)
		"monkey": rig(view, "leg_l", Vector3(0, 0.17, 0) * follow, Vector3(-1.2, 0, 0) * follow)
		"crane": wings(view, 1.3 * follow)
		"kangaroo":
			hide_club(view)
			arms(view, 1.15 * settle, 0.35, lerpf(1.22, 2.48, release) * settle, 0.26 * settle)
			if st < Rules.PROJECTILE_STARTUP:
				rig(view, "glove_r", Vector3.ZERO, Vector3.ZERO, 0.64 + 0.36 * smoothstep(0.0, Rules.PROJECTILE_STARTUP, st))
		"rabbit": arms(view, 0.55 * settle, 0.7 * follow, 1.3 * follow, 0.15)
		"mouse": arms(view, 0.25 * follow, 0.65 * follow, 2.2 * follow, 0.1)
		"frog": arms(view, 0.45 * follow, 0.45 * follow, 1.6 * follow, 0.55)
		"duck": wings(view, 0.8 * follow)
		"unicorn":
			# A diva's head-toss flings the heart off her horn.
			horn(view, 0.35 * (1.0 - release) * settle - 0.45 * follow, 0.0, -0.12 * follow)
			arms(view, 0.4, 0.5 * follow, 0.9 * follow, 0.9 * follow)


# --- Dodge -----------------------------------------------------------------

## A Dodge along dir (in the model's own frame), p from 0 to 1: a quick dip,
## then a tucked roll (knees to the chest, arms hugging them, the club held in
## tight) and a stretch out of it onto the feet. Each fighter rolls its own way:
## Lady Lotus pirouettes, Wukong cartwheels, Auntie Yaya flaps a hop, Xiao Shu
## rolls twice as fast, Lily-Za flops through a lazy belly roll.
static func dodge(view: Node3D, p: float, dir: Vector3, animal := "") -> void:
	var d := Vector3(dir.x, 0, dir.z)
	if d.length_squared() < 0.0001:
		d = Vector3.FORWARD
	d = d.normalized()
	var axis := Vector3.UP.cross(d).normalized()
	var dip := 1.0 - smoothstep(0.0, 0.12, p)  # the push-off
	var out := smoothstep(0.8, 1.0, p)  # unrolling onto the feet
	var curl := sin(PI * clampf((p - 0.05) / 0.85, 0.0, 1.0))
	var h := float(view.get_meta("h", 2.0))
	match animal:
		"crane":
			# A pirouette away, wings swept out, on the tip of one foot.
			var spin := TAU * ease(p, -1.8)
			body_basis(view, Vector3(0, 0.15 * curl, 0), Basis(Vector3.UP, -spin) * Basis(axis, -0.25 * curl),
				Vector3(1.0 - 0.06 * curl, 1.0 + 0.08 * curl, 1.0 - 0.06 * curl))
			wings(view, 0.9 * curl)
			rig(view, "leg_l", Vector3(0, 0.12 * curl, 0), Vector3(-1.1 * curl, 0, -0.2 * curl))
			club(view, 0.2, -PI / 2, 1.0)
			return
		"monkey":
			# A handspring cartwheel: over the hands, legs splayed wide.
			var turn := Basis(axis, TAU * ease(p, -1.5))
			body_basis(view, Vector3(0, 0.35 * curl, 0), turn, Vector3(1.0, 1.0 - 0.1 * curl, 1.0))
			arms(view, 2.9 * curl, 0.6 * curl, 2.9 * curl, 0.6 * curl)
			rig(view, "leg_l", Vector3.ZERO, Vector3(0, 0, -0.7 * curl))
			rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.7 * curl))
			club(view, 1.2 * curl, -0.4, 0.9)
			return
		"duck":
			# A flustered flapping hop, legs paddling.
			var air := sin(PI * p)
			var beat := absf(sin(p * 22.0))
			body(view, Vector3(0, 0.45 * air, 0), Vector3(-0.3 * air, 0, 0), Vector3(1.0 - 0.1 * dip, 1.0 + 0.1 * air - 0.2 * dip, 1.0))
			wings(view, 0.4 + 1.3 * beat * air)
			rig(view, "leg_l", Vector3.ZERO, Vector3(0.6 * sin(p * 30.0) * air, 0, 0))
			rig(view, "leg_r", Vector3.ZERO, Vector3(-0.6 * sin(p * 30.0) * air, 0, 0))
			club(view, 0.4, -0.9, 1.0)
			return
	var turns := 2.0 if animal == "mouse" else 1.0
	var q := clampf((p - 0.08) / 0.82, 0.0, 1.0)
	var roll := TAU * turns * ease(q, -1.5)
	if animal == "frog":
		roll = TAU * smoothstep(0.0, 1.0, q)  # unhurried
	body_basis(view, Vector3(0, 0.25 * curl - 0.05 * h * dip, 0), Basis(axis, roll),
		Vector3(1.0 - 0.12 * curl + 0.12 * dip - 0.06 * out, 1.0 - 0.32 * curl - 0.15 * dip + 0.1 * out, 1.0 - 0.12 * curl + 0.12 * dip - 0.06 * out))
	arms(view, 1.8 * curl, -0.35 * curl, 1.8 * curl, -0.35 * curl)
	# Knees tucked up to the chest.
	rig(view, "leg_l", Vector3(0, 0.15 * curl, -0.08 * curl), Vector3(1.4 * curl, 0, 0))
	rig(view, "leg_r", Vector3(0, 0.15 * curl, -0.08 * curl), Vector3(1.4 * curl, 0, 0))
	rig(view, "foot_l", Vector3(0, 0.15 * curl, -0.1 * curl), Vector3(0.8 * curl, 0, 0))
	rig(view, "foot_r", Vector3(0, 0.15 * curl, -0.1 * curl), Vector3(0.8 * curl, 0, 0))
	rig(view, "feet", Vector3(0, 0.1 * curl, 0), Vector3(1.0 * curl, 0, 0))
	wings(view, 0.0)
	club(view, -0.2 + 0.5 * curl, -0.6 - 0.5 * curl, 0.8)


# --- Recovery ----------------------------------------------------------------

## A Recovery (glossary), p from 0 to 1 over Rules.RECOVERY_POSE_TIME: the
## fighter snaps into a tuck (knees to the chest, arms hugging them), then
## kicks out of it and pushes forward toward the stick (its facing), body
## stretched along the dash, arms thrust ahead, legs trailing.
static func recovery(view: Node3D, p: float) -> void:
	var h := float(view.get_meta("h", 2.0))
	var tuck := 1.0 - smoothstep(0.12, 0.5, p)
	var push := smoothstep(0.2, 0.45, p) * (1.0 - 0.6 * smoothstep(0.75, 1.0, p))
	body(view, Vector3(0, 0.12 * h * tuck, 0), Vector3(-0.35 * tuck - 0.85 * push, 0, 0),
		Vector3(1.0 + 0.12 * tuck - 0.06 * push, 1.0 - 0.3 * tuck + 0.08 * push, 1.0 + 0.12 * tuck + 0.15 * push))
	arms(view, 1.9 * tuck + 1.5 * push, -0.35 * tuck + 0.25 * push, 1.9 * tuck + 1.5 * push, -0.35 * tuck + 0.25 * push)
	var leg := 1.4 * tuck - 0.6 * push
	rig(view, "leg_l", Vector3(0, 0.15 * tuck, -0.08 * tuck), Vector3(leg, 0, 0))
	rig(view, "leg_r", Vector3(0, 0.15 * tuck, -0.08 * tuck), Vector3(leg + 0.25 * push, 0, 0))
	rig(view, "foot_l", Vector3(0, 0.15 * tuck, -0.1 * tuck), Vector3(0.8 * tuck - 0.4 * push, 0, 0))
	rig(view, "foot_r", Vector3(0, 0.15 * tuck, -0.1 * tuck), Vector3(0.8 * tuck - 0.4 * push, 0, 0))
	rig(view, "feet", Vector3(0, 0.1 * tuck, 0), Vector3(1.0 * tuck - 0.5 * push, 0, 0))
	wings(view, 0.9 * push)
	club(view, -0.2 + 0.4 * tuck, -0.6 - 0.4 * tuck, 0.8)


# --- Flash Cut ---------------------------------------------------------------

## A Flash Cut (glossary). dashing: the slicing dash itself, t seconds in: a low
## lunge, leaning hard into it, legs split, the club drawn and held straight out
## to the side like a blade. Else the recovery, t seconds in: frozen in the
## finishing stance (club extended forward past the cut), rising slowly out of it.
static func flash_cut(view: Node3D, dashing: bool, t: float) -> void:
	var h := float(view.get_meta("h", 2.0))
	if dashing:
		var p := clampf(t / Rules.FLASH_CUT_TIME, 0.0, 1.0)
		var low := smoothstep(0.0, 0.25, p)
		var streak := sin(PI * p)  # stretched thin at full speed
		body(view, Vector3(0, -0.12 * h * low, 0), Vector3(-0.6 * low, 0.35 * low, 0.05),
			Vector3(0.95 - 0.08 * streak, 0.9 - 0.05 * streak, 1.18 + 0.2 * streak))
		rig(view, "leg_l", Vector3.ZERO, Vector3(0.95 * low, 0, 0))
		rig(view, "leg_r", Vector3.ZERO, Vector3(-0.95 * low, 0, 0))
		rig(view, "foot_l", Vector3(0, 0, -0.1 * low), Vector3(0.6 * low, 0, 0))
		rig(view, "foot_r", Vector3(0, 0.05 * low, 0.12 * low), Vector3(-0.6 * low, 0, 0))
		arms(view, 1.2, 0.2, 1.5, 1.2)
		club(view, -0.08, deg_to_rad(-100.0), 0.75)
		wings(view, 0.4)
		return
	var u := clampf(t / Rules.FLASH_CUT_RECOVERY, 0.0, 1.0)
	var rise := smoothstep(0.35, 1.0, u)
	var hold := 1.0 - rise
	# The moment after the cut: frozen, a single shiver of the blade, then a twirl of
	# the club as it is drawn back into the guard (a sword going home to its sheath).
	var shiver := 0.04 * sin(t * 70.0) * (1.0 - smoothstep(0.0, 0.18, u))
	var twirl := smoothstep(0.45, 0.9, u)
	body(view, Vector3(0, -0.14 * h * hold, 0), Vector3(-0.35 * hold, -0.5 * hold, shiver),
		Vector3(1.0 + 0.06 * hold, 1.0 - 0.1 * hold, 1.0))
	rig(view, "leg_l", Vector3(0, 0.05 * h * hold, 0), Vector3(0.8 * hold, 0, 0))
	rig(view, "leg_r", Vector3(0, 0.05 * h * hold, 0), Vector3(-0.8 * hold, 0, 0))
	arms(view, 0.4 + 0.3 * hold, 0.1, 1.5 * hold + 0.3 + 0.4 * sin(PI * twirl), 0.6 * hold)
	club(view, -0.25 * hold - 0.35 * rise + shiver, deg_to_rad(lerpf(-25.0, -50.0, rise)) - TAU * ease(twirl, -2.0),
		0.8 + 0.2 * rise)


# --- Scurry (the Mouse's Signature) ----------------------------------------

## Cheesy Scurry: down on all fours, body low and level, feet a frantic blur,
## head darting about in a panic, arms clutching the chopstick, tail streaming.
## t: a clock.
static func scurry(view: Node3D, t: float) -> void:
	var r := float(view.get_meta("r", 0.4))
	var step := sin(t * 46.0)
	var dart := sin(t * 9.0) * 0.6 + sin(t * 23.0) * 0.4  # glancing back over its shoulder
	body(view, Vector3(0.04 * sin(t * 13.0), r * 0.75 + 0.06 * absf(step), 0), Vector3(-1.2 + 0.05 * absf(step), 0.18 * dart, 0.08 * step),
		Vector3(1.0, 0.9 + 0.04 * absf(step), 1.04), 0.0)
	rig(view, "foot_l", Vector3(0, 0.07 * maxf(0.0, step), 0), Vector3(1.1 * step, 0, 0))
	rig(view, "foot_r", Vector3(0, 0.07 * maxf(0.0, -step), 0), Vector3(-1.1 * step, 0, 0))
	arms(view, 1.3 + 0.5 * step, 0.2, 1.3 - 0.5 * step, 0.2)
	rig(view, "tail", Vector3.ZERO, Vector3(1.1, 0.25 * sin(t * 31.0), 0))
	club(view, 1.2, -0.2 + 0.1 * dart, 0.9)


# --- Signatures ------------------------------------------------------------

## The look of each animal's Signature while its state runs. st: seconds into it.
static func signature(view: Node3D, animal: String, st: float) -> void:
	var sig := Rules.signature(animal)
	var dur := maxf(0.01, float(sig.get("time", 0.5)))
	var p := clampf(st / dur, 0.0, 1.0)
	var w := float(sig.get("windup", 0.2))
	var h := float(view.get_meta("h", 2.0))
	match animal:
		"panda":
			# Dumpling Avalanche: curled into a ball that swells as it rolls,
			# tumbling end over end with a jolly bounce, paws hugging his knees.
			var size := lerpf(1.0, float(sig.get("grow", 1.0)), p)
			var hop := 0.1 * size * absf(sin(st * 14.0))
			body(view, Vector3(0, hop, 0), Vector3(-st * 15.0, 0, 0.12 * sin(st * 7.0)),
				Vector3(1.15, 0.85, 1.15) * size, h * 0.35 * size)
			arms(view, 1.9, -0.4, 1.9, -0.4)
			hide_club(view)
		"bear":
			# Catch of the Day: gruffly swings the salmon back over his shoulder,
			# whips it forward to cast, cranks the line in hand over hand, then
			# slaps the catch with a big flat sweep of the salmon.
			var cast_at := float(sig.get("cast_at", 0.2))
			var back := smoothstep(0.0, cast_at, st)
			var whip := smoothstep(cast_at, cast_at + 0.08, st)
			var crank := clampf((st - cast_at - 0.1) / maxf(0.01, w - cast_at - 0.25), 0.0, 1.0)
			var wind := clampf((st - (w - 0.14)) / 0.14, 0.0, 1.0)
			var slap := clampf((st - w) / 0.09, 0.0, 1.0)
			var rest := smoothstep(w + 0.1, dur, st)
			var lean := lerpf(0.25 * back, -0.2, whip) * (1.0 - wind) + lerpf(0.0, -0.35, slap) * (1.0 - rest)
			var twist := 0.6 * wind * (1.0 - slap) - 0.7 * slap * (1.0 - rest)
			body(view, Vector3(0, 0.05 * sin(st * 18.0) * crank * (1.0 - wind), 0), Vector3(lean, twist, 0))
			if st < w - 0.14:
				# Cast and crank: the salmon held out like a rod, the paw reeling.
				var reel := sin(st * 26.0) * crank
				arms(view, lerpf(2.8 * back, 1.3, whip) + 0.25 * reel, 0.2, lerpf(2.6 * back, 1.1, whip) - 0.25 * reel, 0.3)
				club(view, lerpf(1.5 * back, 0.35, whip), lerpf(0.4 * back, 0.0, whip), 1.1)
			else:
				# The slap: wound round to the right, then swept flat across.
				arms(view, 1.2, 0.6 * wind, 1.2, 0.2)
				club(view, 0.1, lerpf(lerpf(0.0, -1.7, wind), 1.4, ease(slap, 0.5)) * (1.0 - rest) - 0.87 * rest, 1.0)
		"rhino":
			# Iron Wall Charge: head down, a hard galloping charge; then he
			# rears up stern and stamps down with his whole weight.
			var t := float(sig.get("time", 0.6))
			if st < t:
				var g := sin(st * 24.0)
				body(view, Vector3(0, 0.2 * absf(g), 0), Vector3(-0.5 + 0.08 * g, 0, 0.06 * g), Vector3(0.95, 0.9, 1.15))
				arms(view, 0.9 + 0.6 * g, 0.1, 0.9 - 0.6 * g, 0.1)
				club(view, -0.1, 0.0, 0.8)
			else:
				var k := clampf((st - t) / maxf(0.01, float(sig.get("stomp_time", 0.3))), 0.0, 1.0)
				var rear := sin(PI * clampf(k / 0.45, 0.0, 1.0)) if k < 0.45 else 0.0
				var land := clampf((k - 0.45) / 0.1, 0.0, 1.0)
				var sq := sin(PI * clampf((k - 0.45) / 0.4, 0.0, 1.0))
				body(view, Vector3(0, 0.45 * rear, 0), Vector3(0.45 * rear - 0.15 * land * (1.0 - k), 0, 0),
					Vector3(1.0 + 0.2 * sq, 1.0 + 0.08 * rear - 0.25 * sq, 1.0 + 0.2 * sq))
				arms(view, 2.2 * rear + 0.6 * land, 0.3, 2.2 * rear + 0.6 * land, 0.3)
				rig(view, "leg_l", Vector3(0, 0.25 * rear, 0), Vector3(-0.9 * rear, 0, 0))
				club(view, lerpf(-0.1, 0.9, rear) - 0.5 * land, 0.0, 0.9)
		"elephant":
			# Monsoon Trumpet: serenely draws the trunk up high, eyes on the
			# sky, then plays the blast forward and sways gently with the tune.
			var up := smoothstep(0.0, 1.0, st / w)
			var blast := clampf((st - w) / 0.08, 0.0, 1.0)
			var puff := sin(PI * clampf((st - w) / (dur - w), 0.0, 1.0))
			var sway := 0.08 * sin(st * 9.0) * blast
			body(view, Vector3(0, 0.15 * up * (1.0 - blast), 0), Vector3(lerpf(0.3 * up, -0.2, blast), 0, sway),
				Vector3(1.0 + 0.12 * puff, 1.0, 1.0 + 0.12 * puff))
			rig(view, "trunk", Vector3.ZERO, Vector3(lerpf(2.6 * up, 1.55, blast) + 0.08 * puff * sin(st * 60.0), 0, 0.2 * sway))
			arms(view, 0.6 * up + 0.3 * puff, 0.5 + 0.3 * puff, 0.6 * up + 0.3 * puff, 0.5 + 0.3 * puff)
			club(view, -0.35, -0.87)
		"tiger":
			bounce_bounce_pounce(view, st)
		"monkey":
			# Hair Clone: vanished (only its own side sees this ghost), it
			# tiptoes low and quick, staff tucked along its back, grinning.
			var tip := absf(sin(st * 13.0))
			body(view, Vector3(0, 0.05 * tip, 0), Vector3(-0.32, 0, 0.08 * sin(st * 13.0)),
				Vector3(1.05, 0.86 + 0.04 * tip, 1.05))
			arms(view, 0.5 + 0.5 * sin(st * 13.0), 0.35, 0.5 - 0.5 * sin(st * 13.0), 0.35)
			club(view, 0.25, PI * 0.92, 1.0)
		"crane":
			lotus_dance(view, st)
		"kangaroo":
			pouch_punch(view, st)
		"rabbit":
			if st >= dur:
				_power_chord(view, st - dur, sig)
				return
			# Power Chord: dives into the earth, a mound of soil tunnels along, then she pops out.
			var dive := smoothstep(0.0, 0.14, st)
			var rise := clampf((st - (dur - 0.12)) / 0.12, 0.0, 1.0)
			var depth := dive * (1.0 - rise)
			body(view, Vector3(0, -h * 1.1 * depth, 0), Vector3(-0.5 * dive * (1.0 - rise), 0, 0),
				Vector3(1.0, 1.0 + 0.3 * rise, 1.0))
			var wob := sin(st * 30.0)
			var m := clampf(depth * 1.5, 0.0, 1.0)
			rig(view, "mound", Vector3(0, -0.05 + 0.05 * absf(wob), 0), Vector3(0, st * 4.0, 0.08 * wob))
			var mound := (view.get_meta("rig") as Dictionary)["mound"][0] as Node3D
			mound.scale = Vector3(m, m * (1.0 + 0.15 * wob), m)
			mound.visible = m > 0.02
			if depth > 0.4:
				hide_club(view)
			else:
				club(view, -0.35, -0.87)
		"frog":
			_ping_pong_smash(view, st, w, dur)
		"duck":
			_umbrella_glide(view, st, float(sig.get("time", 1.8)))
		"unicorn":
			_horn_beam(view, st, sig)


# --- The Light Signatures ---------------------------------------------------

## Jade Rabbit's Power Chord, c seconds after she pops up: she springs out of
## the ground and plants a wide rock stance, leaning back, the jade guitar slung
## across her body. Each pulse is a hard downstroke with a head-bang; on the
## last she leaps, neck of the guitar thrown up high.
static func _power_chord(view: Node3D, c: float, sig: Dictionary) -> void:
	var gap := maxf(0.05, float(sig.get("pulse_gap", 0.4)))
	var pulses := int(sig.get("pulses", 3))
	var spring := 1.0 - smoothstep(0.0, 0.14, c)  # just out of the ground: stretched tall
	var k := mini(int(c / gap), pulses - 1)
	var since := c - k * gap
	var hit := exp(-since * 14.0)  # each downstroke, dying away
	var last := smoothstep((pulses - 1) * gap - 0.04, (pulses - 1) * gap + 0.08, c)
	var jump := sin(PI * clampf((c - (pulses - 1) * gap) / 0.32, 0.0, 1.0)) * last
	body(view, Vector3(0, 0.3 * spring + 0.45 * jump, 0),
		Vector3(0.3 - 0.45 * hit * (1.0 - last) + 0.2 * last, 0.25 * (1.0 - last), 0.08 * sin(c * 20.0) * hit),
		Vector3(1.0 - 0.1 * spring + 0.06 * hit, 1.0 + 0.25 * spring - 0.08 * hit, 1.0 - 0.1 * spring + 0.06 * hit))
	rig(view, "leg_l", Vector3.ZERO, Vector3(0, 0, -0.45))
	rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.45))
	rig(view, "foot_l", Vector3(-0.06, 0, 0), Vector3.ZERO)
	rig(view, "foot_r", Vector3(0.06, 0, 0), Vector3.ZERO)
	# Left paw up the neck, right paw strumming: down on the hit, back up between.
	arms(view, 1.3 + 0.5 * last, 0.55, 0.9 + 0.7 * (1.0 - hit), 0.15 - 0.3 * hit)
	club(view, -0.15 + 1.05 * last, PI * 0.42, 0.72, true, 0.25 - 0.2 * last)
	var r: Dictionary = view.get_meta("rig", {})
	if r.has("mound"):
		var mound := (r["mound"] as Array)[0] as Node3D
		mound.scale = Vector3.ONE * maxf(0.0, 1.0 - c / 0.2)
		mound.visible = c < 0.2


## Lily-Za's Ping-Pong Smash, st seconds in: crouches, lunges as the tongue
## shoots out (at the windup w), then hops back with the paddle drawn back
## behind him, waiting; when the server says the pulled fighter arrived (the
## view's "sig_moment": seconds since the smack or the whiff) he whips the
## paddle through in a big forehand smash and follows through.
static func _ping_pong_smash(view: Node3D, st: float, w: float, dur: float) -> void:
	var coil := smoothstep(0.0, 1.0, st / w)
	var lash := clampf((st - w) / 0.06, 0.0, 1.0)
	var back := smoothstep(w + 0.06, w + 0.22, st)  # tongue in, paddle drawn back
	var sm := float(view.get_meta("sig_moment", -1.0)) if view.has_meta("sig_moment") else st - 0.5
	var swing := clampf(sm / 0.09, 0.0, 1.0) if sm >= 0.0 and sm <= st else 0.0
	var settle := smoothstep(0.15, 0.4, sm) if swing > 0.0 else smoothstep(dur - 0.15, dur, st)
	var scl := Vector3.ONE.lerp(Vector3(1.25, 0.7, 1.25), coil * (1.0 - lash))
	scl = scl.lerp(Vector3(0.9, 1.05, 1.25), lash * (1.0 - back))
	var twist := lerpf(0.7 * back, -0.6, ease(swing, 0.4)) * (1.0 - settle)
	body(view, Vector3(0, 0.08 * back * (1.0 - swing), -0.3 * lash * (1.0 - back) - 0.25 * swing * (1.0 - settle)),
		Vector3(lerpf(0.15 * coil, -0.4, lash) * (1.0 - back) - 0.3 * swing * (1.0 - settle), twist, 0), scl)
	var yaw := lerpf(-0.87, -2.5, back * (1.0 - swing)) if swing <= 0.0 else lerpf(-2.5, 0.9, ease(swing, 0.35))
	yaw = lerpf(yaw, -0.87, settle)
	club(view, -0.05 - 0.3 * settle, yaw, 1.0 + 0.1 * back)
	arms(view, 0.4, 0.2, 1.2 + 0.4 * swing * (1.0 - settle), 0.6 * back)


## Auntie Yaya's Umbrella Glide, st seconds in (`time` the most the umbrella
## stays open): the umbrella pops open overhead and she floats beneath it,
## dangling, feet paddling primly; closed (time up, or pressed again) she drops
## with it raised high behind her head, ready to whack whoever she lands on.
static func _umbrella_glide(view: Node3D, st: float, time: float) -> void:
	var open := st < time - 0.0001
	var r: Dictionary = view.get_meta("rig", {})
	if open:
		var pop := smoothstep(0.0, 0.14, st)
		var sway := sin(st * 3.2)
		var paddle := sin(st * 7.0)
		body(view, Vector3(0, -0.05 * pop, 0), Vector3(0.12 * pop, 0, 0.12 * sway),
			Vector3(1.0 - 0.05 * pop, 1.0 + 0.1 * pop, 1.0 - 0.05 * pop))
		wings(view, 0.6 * pop + 0.08 * sway)
		rig(view, "leg_l", Vector3.ZERO, Vector3(0.5 * paddle, 0, 0))
		rig(view, "leg_r", Vector3.ZERO, Vector3(-0.5 * paddle, 0, 0))
		club(view, lerpf(-0.35, PI * 0.5 - 0.05, pop), lerpf(-0.87, 0.0, pop), lerpf(1.0, 1.35, pop), true,
			0.06 * sway)
		if r.has("canopy"):
			rig(view, "canopy", Vector3.ZERO, Vector3.ZERO, maxf(0.05, ease(pop, 0.4)))
		return
	# Closed: raised high behind her head, wings flung up, ready to whack.
	body(view, Vector3.ZERO, Vector3(0.35, 0, 0), Vector3(0.95, 1.08, 0.95))
	wings(view, 1.1)
	club(view, PI * 0.8, 0.0, 1.25)


# --- Bounce Bounce Pounce (Tig-Hu) -------------------------------------------

## Which hop of a "bounce" Signature is in the air st seconds in, its length
## and how far through it is: [index, seconds, 0..1].
static func bounce_hop(animal: String, st: float) -> Array:
	var hops: Array = Rules.signature(animal).get("hops", [])
	var start := 0.0
	for i in hops.size():
		var t := float(hops[i]["time"])
		if st < start + t or i == hops.size() - 1:
			return [i, t, clampf((st - start) / t, 0.0, 1.0)]
		start += t
	return [0, 1.0, 0.0]


## The height of a bounce st seconds in (Fighter._bounce_step's parabolas), for the gallery.
static func bounce_height(animal: String, st: float) -> float:
	var h := bounce_hop(animal, st)
	var t := float(h[1])
	var tau := float(h[2]) * t
	return 0.5 * Rules.GRAVITY * tau * (t - tau)


## Tig-Hu showing off: springs off each landing squashed flat and stretches
## tall in the air like a coiled spring. The first hop flings the paws up
## ("ta-da!"), the second is a full showboating twirl with a fist pumped, and
## the last tucks into a somersault before slamming down paws first, flattened.
## The height itself is the fighter's (pos.y).
static func bounce_bounce_pounce(view: Node3D, st: float) -> void:
	var hop := bounce_hop("tiger", st)
	var i := int(hop[0])
	var p := float(hop[2])
	var last := i == 2
	var squash := maxf(1.0 - smoothstep(0.0, 0.16, p), smoothstep(0.86, 1.0, p))
	var air := sin(PI * p)
	var big := 1.25 if last else 1.0
	var scl := Vector3.ONE.lerp(Vector3(0.84, 1.28, 0.84), air * (1.0 - squash))
	scl = scl.lerp(Vector3(1.22 * big, 0.66 / big, 1.22 * big), squash)
	var legs := 1.0 - squash
	rig(view, "leg_l", Vector3(0, 0.05 * legs, 0), Vector3(-0.5 * air, 0, -0.25 * air))
	rig(view, "leg_r", Vector3(0, 0.05 * legs, 0), Vector3(-0.5 * air, 0, 0.25 * air))
	match i:
		0:
			# "Ta-da!": paws flung up and out, chest out, leaning back proudly.
			body(view, Vector3.ZERO, Vector3(0.25 * air, 0, 0), scl, 0.0)
			arms(view, 2.6 * air + 0.3, 0.9 * air, 2.6 * air + 0.3, 0.9 * air)
			club(view, 1.0 * air, -0.6, 1.0)
		1:
			# A showboating twirl, one fist pumped high, the club twirled overhead.
			var spin := TAU * smoothstep(0.1, 0.85, p)
			body_basis(view, Vector3.ZERO, Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, 0.15 * air), scl, 0.0)
			arms(view, 0.4 + 0.4 * air, 0.3, 3.0 * air + 0.2, 0.2)
			club(view, 1.4 * air, -0.4 - spin, 1.0 + 0.2 * air)
		_:
			# The pounce: tucked into a somersault, then paws thrown out ahead
			# and a flat, ground-shaking landing.
			var flip := TAU * smoothstep(0.08, 0.7, p)
			var reach := smoothstep(0.6, 0.85, p)
			body(view, Vector3(0, 0, -0.25 * air), Vector3(-flip - 0.35 * reach * (1.0 - squash), 0, 0), scl)
			var paw := lerpf(1.9 * air, 1.7, reach) * (1.0 - 0.5 * squash)
			arms(view, paw, 0.25, paw, 0.25)
			club(view, 0.3 - 0.6 * squash, -0.4, 1.0)


# --- Lotus Dance (Lady Lotus) -------------------------------------------------

## Lady Lotus on the point of one foot, the other leg drawn up, wings spread
## like petals opening, turning in slow, even pirouettes that swell and settle;
## a gentle rise and fall, the rod held out like a dancer's ribbon.
static func lotus_dance(view: Node3D, st: float) -> void:
	var dur := float(Rules.signature("crane").get("time", 2.0))
	var k := smoothstep(0.0, 0.25, st) * (1.0 - smoothstep(dur - 0.25, dur, st))
	# Turns: starts slowly, a little over two turns a second at full flow.
	var spin := TAU * 2.2 * (st - 0.125 * (1.0 - smoothstep(0.0, 0.25, st)))
	var rise := 0.12 * k + 0.04 * sin(st * 5.0) * k
	body_basis(view, Vector3(0, rise, 0), Basis(Vector3.UP, spin * k) * Basis(Vector3.RIGHT, 0.08 * k), Vector3.ONE, 0.0)
	wings(view, k * (0.95 + 0.1 * sin(st * 6.0)))
	rig(view, "leg_l", Vector3(0, 0.14 * k, 0), Vector3(-1.5 * k, 0, -0.35 * k))
	rig(view, "leg_r", Vector3.ZERO, Vector3(0.05 * k, 0, 0))
	club(view, 0.25 + 0.35 * k + 0.1 * sin(st * 5.0), -PI / 2 * k - 0.87 * (1.0 - k), 1.15)


# --- Pouch Punch (Roo-Roo) ----------------------------------------------------

## How big Pouch Punch's gloves are st seconds in: popped out of the pouch with
## an overshoot, held for the flurry and the kick, shrunk back in at the end.
static func glove_scale(st: float) -> float:
	var dur := float(Rules.signature("kangaroo").get("time", 1.0))
	var pop := clampf(st / 0.12, 0.0, 1.0)
	var grow := 1.0 + 0.25 * sin(PI * pop) if pop < 1.0 else 1.0
	return clampf(ease(pop, 0.5) * grow * (1.0 - smoothstep(dur - 0.14, dur, st)), 0.02, 1.4)


## Roo-Roo the eager kid boxer: big red gloves pop out of the pouch as he sinks
## onto his tail, coiled (the Telegraph), then a big bound with the feet tucked
## and the tail trailing (the sim lifts him: pos.y), a squash on landing, then
## a bouncing stance up on the toes, jab-jab-cross (left, right, left), the
## body twisting into each and the face tucked behind the gloves, then up onto
## the tail for a two-footed kick, and the gloves shrink back into the pouch.
static func pouch_punch(view: Node3D, st: float) -> void:
	var s := Rules.signature("kangaroo")
	var blows: Array = s.get("blows", [])
	var plant := float(s.get("plant", 0.55))
	var dur := float(s.get("time", 1.0))
	var crouch := float(s.get("crouch", 0.0))
	var hop_t := float(s.get("hop_time", 0.0))
	var land := crouch + hop_t
	if hop_t > 0.0 and st < land + 0.06:
		_pouch_bound(view, st, crouch, hop_t)
		return
	var g := glove_scale(st)
	for side: String in ["l", "r"]:
		var e: Array = (view.get_meta("rig", {}) as Dictionary).get("glove_" + side, [])
		var from: Vector3 = (e[0] as Node3D).get_meta("from", Vector3.ZERO) if not e.is_empty() else Vector3.ZERO
		var out := maxf(1.0 - smoothstep(0.0, 0.12, st), smoothstep(dur - 0.14, dur, st))
		rig(view, "glove_" + side, from * out, Vector3.ZERO, g)
	# Jabs: left, right, left, each a quick snap out and back.
	var jab_l := 0.0
	var jab_r := 0.0
	for b in mini(3, blows.size()):
		var at := float(blows[b]["at"])
		var j := sin(PI * clampf((st - at + 0.06) / 0.14, 0.0, 1.0))
		if b == 1:
			jab_r = maxf(jab_r, j)
		else:
			jab_l = maxf(jab_l, j)
	var kick_at := float(blows[blows.size() - 1]["at"]) if not blows.is_empty() else 0.66
	var lean := smoothstep(plant - 0.05, kick_at - 0.04, st) * (1.0 - smoothstep(kick_at + 0.15, dur, st))
	var kick := sin(PI * clampf((st - kick_at + 0.05) / 0.22, 0.0, 1.0))
	var boxing := 1.0 - smoothstep(plant - 0.05, plant + 0.05, st)
	var bob := absf(sin(st * 22.0)) * boxing * smoothstep(land + 0.06, land + 0.15, st)
	var twist := 0.35 * (jab_l - jab_r)
	body(view, Vector3(0, 0.06 * bob + 0.28 * lean, 0),
		Vector3(-0.18 * boxing + 0.75 * lean + 0.1 * kick, twist, 0), Vector3(1.0, 1.0 + 0.04 * bob, 1.0))
	# Guard up between jabs; a jab drives the glove straight out.
	var guard := 1.0 - lean
	rig(view, "arm_l", Vector3(0.08, 0.12, -0.7) * jab_l + Vector3(0, 0.05, 0.05) * guard * (1.0 - jab_l),
		Vector3(-0.8 * jab_l + 0.25 * guard, 0, 0))
	rig(view, "arm_r", Vector3(-0.08, 0.12, -0.7) * jab_r + Vector3(0, 0.05, 0.05) * guard * (1.0 - jab_r),
		Vector3(-0.8 * jab_r + 0.25 * guard, 0, 0))
	rig(view, "feet", Vector3(0, 0.05 * bob + 0.25 * kick, -0.45 * kick), Vector3(1.6 * kick - 0.3 * lean * (1.0 - kick), 0, 0))
	hide_club(view)


## Pouch Punch's bound, st seconds in: sinking onto the tail with the gloves
## up (crouch), stretched out of the spring then tucked in the air with the
## feet drawn up and the tail trailing (hop_t), and a squash as it lands.
static func _pouch_bound(view: Node3D, st: float, crouch: float, hop_t: float) -> void:
	var land := crouch + hop_t
	var g := glove_scale(st)
	for side: String in ["l", "r"]:
		var e: Array = (view.get_meta("rig", {}) as Dictionary).get("glove_" + side, [])
		var from: Vector3 = (e[0] as Node3D).get_meta("from", Vector3.ZERO) if not e.is_empty() else Vector3.ZERO
		rig(view, "glove_" + side, from * (1.0 - smoothstep(0.0, 0.12, st)), Vector3.ZERO, g)
	var sink := smoothstep(0.0, crouch * 0.8, st) * (1.0 - smoothstep(crouch, crouch + 0.05, st))
	var u := clampf((st - crouch) / hop_t, 0.0, 1.0) if st >= crouch else 0.0
	var air := sin(PI * u) if st >= crouch and st < land else 0.0
	var spring := (1.0 - smoothstep(crouch, crouch + 0.1, st)) * (1.0 if st >= crouch else 0.0)
	var thud := 1.0 - smoothstep(land, land + 0.06, st) if st >= land else 0.0
	# Body: coiled low and back on the tail, stretched as it springs, leaning
	# into the flight, squashed on landing.
	body(view, Vector3(0, -0.12 * sink - 0.1 * thud, 0),
		Vector3(0.12 * sink - 0.35 * air - 0.12 * thud, 0, 0),
		Vector3(1.0 + 0.1 * sink + 0.12 * thud, 1.0 - 0.14 * sink + 0.15 * spring - 0.12 * thud, 1.0 + 0.1 * sink))
	# Gloves held up by the face all through the bound.
	rig(view, "arm_l", Vector3(0, 0.08, 0.05), Vector3(0.35 + 0.3 * air, 0, 0))
	rig(view, "arm_r", Vector3(0, 0.08, 0.05), Vector3(0.35 + 0.3 * air, 0, 0))
	# Feet: braced under the crouch, kicked back off the ground, tucked up in the
	# air (which swings the tail out behind), planted wide on landing.
	rig(view, "feet", Vector3(0, 0.2 * air, 0.1 * air), Vector3(-0.6 * spring + 0.7 * air - 0.2 * thud, 0, 0))
	hide_club(view)


# --- Combo (glossary: Combo) --------------------------------------------------

## The phases of Combo hit n st seconds in, from its numbers (Rules.COMBOS):
## {"wind": 0..1 drawing back over the startup, "out": 0..1 the blow snapping
## out at the strike and held over the active time, then easing back over the
## recovery, "go": 0..1 straight through the startup and active (for sweeps),
## "p": 0..1 through the whole hit}.
static func combo_phase(animal: String, n: int, st: float) -> Dictionary:
	var h := Rules.combo_hit(animal, n)
	var su := float(h.get("startup", 0.1))
	var ac := float(h.get("active", 0.07))
	var rc := float(h.get("recovery", 0.1))
	var snap := clampf((st - su) / 0.045, 0.0, 1.0)
	var back := smoothstep(su + ac, su + ac + rc, st)
	return {"wind": smoothstep(0.0, su, st) * (1.0 - snap), "out": ease(snap, 0.4) * (1.0 - back),
		"go": clampf(st / (su + ac), 0.0, 1.0), "p": clampf(st / (su + ac + rc), 0.0, 1.0), "back": back}


## Hit n (1, 2, or 3 the finisher) of an animal's Combo, st seconds in. Each
## animal has its own three moves (Rules.COMBOS names them); hits 1 and 2 are
## quick little blows, the finisher a big committed one.
static func combo(view: Node3D, animal: String, n: int, st: float) -> void:
	var ph := combo_phase(animal, n, st)
	var w := float(ph["wind"])
	var k := float(ph["out"])
	var go := float(ph["go"])
	var back := float(ph["back"])
	var side := -1.0 if n == 2 else 1.0  # hit 1 leads with the left, hit 2 the right
	var h := float(view.get_meta("h", 2.0))
	match animal:
		"panda":
			if n < 3:
				# Paw jab: a little twist back, then the paw punched straight out.
				body(view, Vector3(0, 0, -0.1 * k), Vector3(-0.12 * k, side * (0.25 * w - 0.3 * k), 0))
				var jab := 1.6 * k - 0.3 * w
				arms(view, jab if n == 1 else 0.7, 0.1, jab if n == 2 else 0.7, 0.1)
				club(view, -0.6, -1.5, 0.8)
			else:
				# Belly Bounce: leans back, arms flung wide, then the belly bumps out.
				var pre := Vector3.ONE.lerp(Vector3(0.95, 1.05, 0.9), w)
				body(view, Vector3(0, 0.06 * k, -0.35 * k), Vector3(0.3 * w + 0.32 * k, 0, 0),
					pre.lerp(Vector3(1.2, 0.92, 1.32), k))
				arms(view, 0.6 * w - 0.4 * k, 1.0 * w + 1.2 * k, 0.6 * w - 0.4 * k, 1.0 * w + 1.2 * k)
				club(view, 0.4, -2.2, 0.9)
		"bear":
			if n < 3:
				# Claw swipe: the paw cocked high and out, raked down across.
				body(view, Vector3.ZERO, Vector3(-0.2 * k, side * (0.35 * w - 0.45 * k), 0))
				var up := 2.4 * w + 1.3 * k
				var across := 0.9 * w - 0.5 * k
				arms(view, up if n == 1 else 0.5, across if n == 1 else 0.1, up if n == 2 else 0.5, across if n == 2 else 0.1)
				club(view, -0.9, -2.0, 0.8)
			else:
				# Overhead slam: both paws and the salmon up high, then down hard.
				body(view, Vector3(0, 0.12 * w - 0.08 * k, -0.15 * k), Vector3(0.35 * w - 0.5 * k, 0, 0),
					Vector3(1.0 + 0.15 * k, 1.0 + 0.06 * w - 0.15 * k, 1.0 + 0.15 * k))
				var arm := 2.9 * w + 1.1 * k
				arms(view, arm, 0.2, arm, 0.2)
				club(view, 1.5 * w - 0.7 * k, 0.0, 1.1)
		"rhino":
			match n:
				1:
					# Headbutt: rears back, then drives the horn forward.
					body(view, Vector3(0, 0, -0.18 * k), Vector3(0.3 * w - 0.6 * k, 0, 0))
					arms(view, 0.4, 0.3, 0.4, 0.3)
				2:
					# Horn uppercut: dips low, then hooks the horn up.
					body(view, Vector3(0, -0.12 * h * w * 0.3 + 0.12 * k, -0.08 * k), Vector3(-0.45 * w + 0.45 * k, 0.15 * k, 0))
					arms(view, 0.3 + 0.8 * k, 0.4, 0.3, 0.4)
				_:
					# Shoulder charge: turns side-on, head low, and barges through.
					body(view, Vector3(0, 0.05 * sin(st * 30.0) * (1.0 - back), -0.2 * k), Vector3(-0.3 * go - 0.1 * k, 0.9 * go * (1.0 - back), 0),
						Vector3(1.0, 1.0 - 0.06 * k, 1.0 + 0.1 * k))
					arms(view, 0.3, -0.2, 0.3, -0.2)
			club(view, -0.5, -2.2, 0.8)
		"elephant":
			if n < 3:
				# Trunk slap: the trunk swung out to one side, then whipped across.
				var swing := side * (-0.9 * w + 1.0 * k)
				body(view, Vector3.ZERO, Vector3(-0.1 * k, 0.25 * swing, 0))
				rig(view, "trunk", Vector3.ZERO, Vector3(0.8 + 0.4 * (w + k), 0, swing))
			else:
				# The wide sweep: trunk up and round to the right, then a half
				# circle across the front to the left.
				var a := lerpf(-1.4, 1.5, smoothstep(0.55, 1.0, go)) * (1.0 - back)
				var lift := 1.2 * smoothstep(0.0, 0.5, go) * (1.0 - back)
				body(view, Vector3(0, 0, 0), Vector3(-0.15 * k, 0.45 * a, 0.05 * a))
				rig(view, "trunk", Vector3.ZERO, Vector3(0.6 + lift, 0, a))
			arms(view, 0.4, 0.4, 0.4, 0.4)
			club(view, -0.35, -1.5)
		"tiger":
			if n < 3:
				# Claw rake: the paw raised high, then raked down across.
				body(view, Vector3(0, 0, -0.1 * k), Vector3(-0.3 * k, side * (0.3 * w - 0.35 * k), 0))
				var paw := 2.7 * w + 0.9 * k
				var out := 0.6 * w - 0.4 * k
				arms(view, paw if n == 1 else 0.5, out if n == 1 else 0.1, paw if n == 2 else 0.5, out if n == 2 else 0.1)
				club(view, -0.7, -2.2, 0.8)
			else:
				# Spinning tail whip: a crouched full turn, the club trailing like a tail.
				var spin := TAU * smoothstep(0.2, 1.0, go)
				body_basis(view, Vector3(0, -0.1 * h * 0.2 * (1.0 - back), 0), Basis(Vector3.UP, -spin) * Basis(Vector3.RIGHT, -0.2 * (1.0 - back)),
					Vector3(1.05, 0.92, 1.05), 0.0)
				arms(view, 0.8, 0.5, 0.8, 0.5)
				club(view, -0.1, PI * 0.9, 1.0)
		"monkey":
			match n:
				1:
					# Staff poke: both hands drive the staff straight ahead.
					body(view, Vector3(0, 0, -0.15 * k), Vector3(-0.2 * k, 0.15 * w, 0))
					arms(view, 1.2 + 0.4 * k, 0.1, 1.2 + 0.4 * k, 0.1)
					club(view, 0.05, -0.15 * (1.0 - k), 1.0, true, 0.0, Vector3(0, 0, 0.3 * w - 0.45 * k))
				2:
					# Twirling sweep: low, the staff whirled round flat.
					body(view, Vector3(0, -0.08 * h * 0.4 * (1.0 - back), 0), Vector3(-0.15, 0.4 * sin(PI * go), 0))
					arms(view, 1.3, 0.4, 1.3, 0.4)
					club(view, -0.1, -2.6 + 5.6 * go * (1.0 - back), 1.0, true, 0.6 * sin(go * TAU * 2.0))
				_:
					# Pole-vault kick: plants the staff ahead and swings up off it,
					# both feet kicking out (Sun Wukong style).
					var vault := sin(PI * clampf(go * 1.1, 0.0, 1.0)) * (1.0 - back)
					body(view, Vector3(0, 0.55 * vault, -0.2 * k), Vector3(0.55 * vault, 0, 0), Vector3(1.0, 1.05 * (1.0 - 0.1 * w), 1.0))
					arms(view, 1.9, 0.2, 1.9, 0.2)
					rig(view, "leg_l", Vector3(0, 0.08 * vault, 0), Vector3(1.5 * k + 0.6 * w, 0, 0))
					rig(view, "leg_r", Vector3(0, 0.08 * vault, 0), Vector3(1.5 * k + 0.6 * w, 0, 0))
					club(view, -1.15 * (1.0 - back) - 0.35 * back, 0.0, 1.0, false, 0.0, Vector3(0, 0, -0.5 * (1.0 - back)))
		"crane":
			if n < 3:
				# Wing slap: one wing swept back and out, then fanned forward.
				var wing := "wing_l" if n == 1 else "wing_r"
				var sgn := -1.0 if n == 1 else 1.0
				wings(view, 0.15)
				rig(view, wing, Vector3.ZERO, Vector3(0, sgn * (1.3 * w + 2.0 * k), sgn * (0.5 * w + 0.3 * k)), 1.0 + 0.5 * maxf(w, k))
				body(view, Vector3.ZERO, Vector3(-0.1 * k, -sgn * (0.2 * w - 0.3 * k), 0))
				club(view, -0.4, -1.2, 0.9)
			else:
				# The crane kick: up on one long leg, wings spread for balance,
				# the other leg snapped out straight ahead.
				var up := smoothstep(0.0, 0.6, go) * (1.0 - back)
				body(view, Vector3(0, 0.15 * up, 0), Vector3(0.25 * up + 0.1 * k, 0, 0))
				wings(view, 0.9 * up)
				rig(view, "leg_l", Vector3(0, 0.15 * up, -0.05 * k), Vector3(-1.2 * w + 1.6 * k, 0, 0))
				club(view, 0.3, -1.6, 1.0)
		"kangaroo":
			if n < 3:
				# Bare-paw jab, left then right, bouncing on the toes.
				var bob := absf(sin(st * 22.0))
				body(view, Vector3(0, 0.05 * bob, -0.08 * k), Vector3(-0.15, side * 0.3 * k, 0))
				var ja := k if n == 1 else 0.0
				var jb := k if n == 2 else 0.0
				rig(view, "arm_l", Vector3(0.08, 0.12, -0.7) * ja + Vector3(0, 0.05, 0.05) * (1.0 - ja), Vector3(-0.8 * ja + 0.25 * (1.0 - ja), 0, 0))
				rig(view, "arm_r", Vector3(-0.08, 0.12, -0.7) * jb + Vector3(0, 0.05, 0.05) * (1.0 - jb), Vector3(-0.8 * jb + 0.25 * (1.0 - jb), 0, 0))
			else:
				# Leans back on the tail and kicks out with both feet.
				var lean := maxf(w, k) if back < 1.0 else 0.0
				lean = maxf(lean, 1.0 - back) * smoothstep(0.0, 0.5, go)
				body(view, Vector3(0, 0.28 * lean, 0), Vector3(0.75 * lean + 0.1 * k, 0, 0))
				rig(view, "feet", Vector3(0, 0.25 * k, -0.45 * k), Vector3(1.6 * k - 0.3 * w, 0, 0))
				arms(view, 0.6, 0.5, 0.6, 0.5)
			club(view, -0.8, -2.6, 0.9)
		"rabbit":
			if n < 3:
				# Guitar-neck jab: the guitar held by its body, neck rammed forward.
				body(view, Vector3(0, 0, -0.12 * k), Vector3(-0.2 * k, side * 0.15 * k, 0))
				arms(view, 1.3 + 0.3 * k, 0.15, 1.3 + 0.3 * k, 0.15)
				club(view, 0.1, side * 0.15 * (1.0 - k), 0.85, true, 0.0, Vector3(0, 0, 0.25 * w - 0.4 * k))
			else:
				# Power strum: the guitar swung across, a big downstroke with a head-bang.
				var hit := k
				body(view, Vector3(0, 0.1 * w, 0), Vector3(0.3 * w - 0.35 * hit, 0.3 * w, 0.06 * sin(st * 40.0) * hit),
					Vector3(1.0 + 0.06 * hit, 1.0 - 0.08 * hit, 1.0 + 0.06 * hit))
				rig(view, "leg_l", Vector3.ZERO, Vector3(0, 0, -0.4))
				rig(view, "leg_r", Vector3.ZERO, Vector3(0, 0, 0.4))
				arms(view, 1.3, 0.55, 0.9 + 1.2 * w - 0.6 * hit, 0.15 - 0.3 * hit)
				club(view, -0.15 + 0.5 * w, PI * 0.42, 0.72, true, 0.25)
		"mouse":
			if n < 3:
				# Lightning nibble: darts the head in for a bite and back.
				body(view, Vector3(0, -0.03 * k, -0.18 * k), Vector3(-0.15 * w - 0.55 * k, side * 0.2 * k, 0))
				arms(view, 1.0 + 0.4 * k, 0.2, 1.0 + 0.4 * k, 0.2)
				club(view, 0.6, -0.3, 0.9)
			elif back <= 0.0:
				# Nibble Dash: down on all fours, scurrying straight through.
				scurry(view, st)
			else:
				# Pops up on the far side with a cheeky little turn back.
				body(view, Vector3(0, 0.08 * sin(PI * back), 0), Vector3(0.2 * (1.0 - back), 0.6 * sin(PI * back), 0))
				club(view, 0.8 * (1.0 - back), -0.6, 1.0)
		"frog":
			if n < 3:
				# Ping (forehand tap), pong (backhand tap): small and neat.
				var yaw := lerpf(-0.9, 0.3, k) if n == 1 else lerpf(0.4, -1.4, k)
				body(view, Vector3(0, 0, -0.06 * k), Vector3(-0.1 * k, 0.25 * yaw, 0))
				club(view, 0.05, yaw - 0.3 * w * side, 0.95)
				arms(view, 0.4, 0.2, 1.1 + 0.3 * k, 0.4 * w)
			else:
				# Forehand smash: drawn right back, then whipped through.
				var sw := k
				var yaw := lerpf(-2.5 * w, 0.9, ease(k, 0.35)) if k > 0.0 else -2.5 * w
				yaw = lerpf(yaw, -0.87, back)
				body(view, Vector3(0, 0.08 * w, -0.25 * k), Vector3(-0.3 * k, 0.6 * w - 0.6 * k, 0),
					Vector3.ONE.lerp(Vector3(1.15, 0.85, 1.15), w).lerp(Vector3(0.95, 1.05, 1.15), sw))
				club(view, -0.05 - 0.2 * back, yaw, 1.05)
				arms(view, 0.4, 0.2, 1.2 + 0.4 * k, 0.6 * w)
		"duck":
			if n < 3:
				# Umbrella poke (the second with a scolding head-wag and a wing raised).
				var wag := 0.18 * sin(st * 38.0) * float(n == 2) * (1.0 - back)
				body(view, Vector3(0, 0, -0.12 * k), Vector3(-0.15 * k + 0.15 * w, wag, 0))
				wings(view, 0.2)
				if n == 2:
					rig(view, "wing_l", Vector3.ZERO, Vector3(0, -0.6, -1.4 * (1.0 - back)), 1.2)
				club(view, 0.0, -0.1, 0.95, true, 0.0, Vector3(0, 0, 0.3 * w - 0.5 * k))
			else:
				# The full umbrella swing: wound back over the shoulder, swept across.
				var yaw := lerpf(-2.3 * w, 1.4, ease(k, 0.4)) if k > 0.0 else -2.3 * w
				yaw = lerpf(yaw, -0.87, back)
				body(view, Vector3(0, 0.05 * k, -0.15 * k), Vector3(-0.2 * k + 0.2 * w, 0.5 * w - 0.55 * k, 0))
				wings(view, 0.3 + 0.8 * k)
				club(view, 0.2 * w + 0.05, yaw, 1.05)
		"unicorn":
			hide_club(view)  # her horn is her Club
			if n < 3:
				# Horn poke: the head drawn back, then stabbed straight out, a toss to one side.
				body(view, Vector3(0, 0, -0.12 * k), Vector3(0.12 * w - 0.25 * k, side * 0.15 * k, 0))
				horn(view, 0.25 * w - 0.55 * k, side * 0.2 * k, -0.18 * k)
				arms(view, 0.5 + 0.3 * w, 0.35, 0.5 + 0.3 * w, 0.35)
			else:
				# The dash through: horn levelled, low and stretched out, legs flying.
				var run := go * (1.0 - back)
				body(view, Vector3(0, 0.08 * sin(st * 40.0) * run, -0.2 * run), Vector3(-0.45 * run, 0, 0),
					Vector3(0.92, 1.0, 1.12).lerp(Vector3.ONE, back))
				horn(view, -0.5 * run, 0.0, -0.22 * run)
				arms(view, -0.6 * run, 0.2, -0.6 * run, 0.2)
				rig(view, "leg_l", Vector3.ZERO, Vector3(1.1 * sin(st * 40.0) * run, 0, 0))
				rig(view, "leg_r", Vector3.ZERO, Vector3(-1.1 * sin(st * 40.0) * run, 0, 0))
		_:
			body(view, Vector3(0, 0, -0.1 * k), Vector3(-0.2 * k, 0, 0))
			club(view, 0.0, lerpf(-1.5, 1.0, k), 1.0)


## A Fighter whose horn is its Club (Rules.horn_is_club): its head (rig "head",
## carrying the horn) dips by `dip` (negative: horn down and forward, positive:
## tossed up and back), turns by `yaw` and thrusts `thrust` metres along -Z.
## Her head has no pivot of its own (FighterFace builds the face on the Body),
## so this turns the whole Body on top of the pose already set: pitched about
## her shoulders (HORN_PIVOT of her height), turned, and pushed along -Z. Call
## it after body() for the pose.
static func horn(view: Node3D, dip: float, yaw := 0.0, thrust := 0.0) -> void:
	var b := view.get_node("Body") as Node3D
	var py := float(view.get_meta("h", 2.0)) * HORN_PIVOT
	var toss := Transform3D(Basis.IDENTITY, Vector3(0, py, thrust)) \
		* Transform3D(Basis.from_euler(Vector3(dip * HORN_BODY_TURN, yaw, 0)), Vector3.ZERO) \
		* Transform3D(Basis.IDENTITY, Vector3(0, -py, 0))
	b.transform = toss * b.transform


## Where the point of her horn is now, in the view's own space (the Body's pose
## included); Vector3.INF for a Fighter without the "horn_tip" meta.
static func horn_tip(view: Node3D) -> Vector3:
	if not view.has_meta("horn_tip"):
		return Vector3.INF
	return (view.get_node("Body") as Node3D).transform * (view.get_meta("horn_tip") as Vector3)


## Princess Sparkle's Horn Beam, st seconds in: she rears up on her hind legs,
## forelegs pawing the air (the Telegraph), drops back down and levels her horn
## as the beam fires, then shakes out her mane as it ends.
static func _horn_beam(view: Node3D, st: float, sig: Dictionary) -> void:
	var w := float(sig.get("windup", 0.45))
	var beam_end := w + float(sig.get("beam_time", 1.0))
	var rear := smoothstep(0.0, w * 0.7, st) * (1.0 - smoothstep(w * 0.8, w, st))
	var fire := smoothstep(w * 0.8, w + 0.05, st) * (1.0 - smoothstep(beam_end, beam_end + 0.15, st))
	var paw := sin(st * 26.0) * rear
	body(view, Vector3(0, 0.25 * rear, 0.15 * rear + 0.06 * fire), Vector3(0.6 * rear + 0.12 * fire, 0, 0))
	arms(view, 1.7 * rear + 0.5 * paw + 0.4 * fire, 0.3, 1.7 * rear - 0.5 * paw + 0.4 * fire, 0.3)
	horn(view, 0.3 * rear - 0.35 * fire + 0.03 * sin(st * 60.0) * fire, 0.0, -0.08 * fire)
	hide_club(view)


# --- Victory ---------------------------------------------------------------

## Moments in a victory dance that the client marks with an effect:
## [seconds in, kind] with kind "thud" (dust ring, thump, a little shake),
## "puff" (a snort of breath), "sparkle" (a burst of gold) or "splash".
static func victory_cues(animal: String) -> Array:
	match animal:
		"tiger":
			return [[1.45, "thud"], [1.9, "sparkle"]]
		"panda":
			return [[2.3, "sparkle"]]
		"bear":
			return [[0.35, "puff"], [0.7, "puff"], [1.05, "puff"], [2.3, "thud"]]
		"rhino":
			return [[0.2, "puff"], [0.55, "puff"], [1.85, "thud"], [2.35, "thud"], [2.85, "thud"]]
		"elephant":
			return [[0.75, "sparkle"]]
		"monkey":
			return [[1.0, "thud"], [1.6, "sparkle"]]
		"crane":
			return [[2.6, "sparkle"]]
		"kangaroo":
			return [[0.25, "puff"], [0.5, "puff"], [0.75, "puff"], [1.15, "sparkle"], [2.05, "thud"], [2.65, "thud"]]
		"rabbit":
			return [[2.95, "sparkle"]]
		"mouse":
			return [[2.25, "sparkle"]]
		"frog":
			return [[1.9, "thud"], [2.4, "splash"]]
		"duck":
			return [[2.0, "puff"], [2.9, "sparkle"]]
		"unicorn":
			# Her jingle's high note (victory_unicorn, 1.85 s) and her curtsey (2.6 s).
			return [[1.85, "sparkle"], [2.6, "sparkle"]]
	return []


## The winner's victory dance, t seconds in. The client turns the fighter to
## face the camera; this poses it. After VICTORY_TIME it loops a flourish.
static func victory(view: Node3D, animal: String, t: float) -> void:
	var h := float(view.get_meta("h", 2.0))
	var r := float(view.get_meta("r", 0.4))
	var loop := maxf(0.0, t - VICTORY_TIME)
	var bob := sin(loop * 5.0)
	match animal:
		"unicorn":
			# The diva's curtain call: a prancing turn on the spot, a grand rear on
			# her jingle's high note (1.85 s), then a deep curtsey, one foreleg out (2.6 s).
			var turn := TAU * smoothstep(0.1, 1.4, t)
			var step := absf(sin(t * 14.0)) * (1.0 - smoothstep(1.3, 1.5, t))
			var rear := smoothstep(1.5, 1.85, t) * (1.0 - smoothstep(2.15, 2.4, t))
			var bow := smoothstep(2.35, 2.6, t)
			body_basis(view, Vector3(0, 0.08 * step + 0.35 * rear + 0.02 * bob, 0.2 * rear),
				Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.7 * rear - 0.3 * bow))
			arms(view, 1.4 * step * float(sin(t * 14.0) > 0.0) + 3.2 * rear + 2.4 * bow,
				0.0, 1.4 * step * float(sin(t * 14.0) <= 0.0) + 3.2 * rear - 0.4 * bow, 0.0)
			hide_club(view)
		"tiger":
			# A low crouch, a big pounce toward the camera, then rears up and roars.
			var crouch := smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(0.6, 0.7, t))
			var air := clampf((t - 0.65) / 0.8, 0.0, 1.0)
			var land := sin(PI * clampf((t - 1.45) / 0.3, 0.0, 1.0))
			var roar := smoothstep(1.75, 2.1, t)
			var shudder := 0.03 * sin(t * 45.0) * roar * (1.0 - smoothstep(2.9, 3.1, t))
			if air <= 0.0:
				body(view, Vector3.ZERO, Vector3(-0.4 * crouch, 0, 0), Vector3.ONE.lerp(Vector3(1.2, 0.68, 1.2), crouch))
				arms(view, 0.6 * crouch, 0.1, 0.6 * crouch, 0.1)
				club(view, -0.5, -0.9, 1.0)
			elif air < 1.0:
				body(view, Vector3(0, 1.9 * sin(PI * air), -1.2 * air), Vector3(lerpf(-0.7, 0.35, air), 0, 0),
					Vector3(0.85, 1.25, 1.1))
				arms(view, 1.8, 0.2, 1.8, 0.2)
				club(view, 0.2, -0.6, 1.0)
			else:
				body(view, Vector3(0, 0.05 * bob, -1.2), Vector3(0.3 * roar + shudder, 0, shudder),
					Vector3(1.0 + 0.2 * land, (1.0 - 0.28 * land) * (1.0 + 0.08 * roar), 1.0 + 0.2 * land))
				var paw := lerpf(1.2, 2.7, roar) + 0.15 * bob
				arms(view, paw, 0.75 * roar, paw, 0.75 * roar)
				club(view, lerpf(0.0, 1.3, roar), lerpf(-0.6, -0.4, roar), 1.25)
		"panda":
			# Flops onto its back for a contented belly-roll, sits up and nibbles its bamboo.
			var lie := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(1.4, 1.9, t))
			var sit := smoothstep(1.4, 1.9, t)
			var roll := sin(t * 7.0) * smoothstep(0.3, 0.5, t) * (1.0 - sit)
			body(view, Vector3(0, r * 0.9 * lie, 0), Vector3(1.45 * lie + 0.2 * sit, 0, 0.55 * roll),
				Vector3(1.0 + 0.1 * sit, 1.0 - 0.14 * sit, 1.0 + 0.1 * sit), r)
			var nib := absf(sin(t * 14.0)) * smoothstep(1.9, 2.1, t)
			var paw := 1.4 + 0.5 * sin(t * 9.0) * lie
			arms(view, lerpf(paw, 1.3 + 0.12 * nib, sit), 0.1, lerpf(paw, 1.3 + 0.12 * nib, sit), 0.1)
			if sit > 0.0:
				club(view, 1.05, 0.6, lerpf(1.0, 1.75, sit) + 0.05 * nib, true, 0.0, Vector3(0.1, 0, -r * 1.0 * sit))
			else:
				club(view, 0.2, -1.3, 0.9)
		"bear":
			# Rears up, thumps its chest, raises both fists high and slams the ground.
			var rear := smoothstep(0.0, 0.3, t)
			var thump := absf(sin(t * 9.0)) * (1.0 - smoothstep(1.4, 1.6, t))
			var lift := smoothstep(1.5, 2.1, t)
			var slam := smoothstep(2.15, 2.3, t)
			var sq := sin(PI * clampf((t - 2.25) / 0.35, 0.0, 1.0))
			var tilt := 0.2 * rear * (1.0 - lift) + 0.35 * lift * (1.0 - slam) - 0.45 * slam * (1.0 - smoothstep(2.8, 3.2, t))
			body(view, Vector3(0, 0.2 * lift * (1.0 - slam) + 0.04 * bob, 0), Vector3(tilt, 0, 0),
				Vector3(1.0 + 0.25 * sq + 0.04 * thump, 1.0 + 0.08 * rear - 0.3 * sq, 1.0 + 0.25 * sq + 0.08 * thump))
			var l := 1.3 + 0.5 * absf(sin(t * 9.0)) * (1.0 - lift)
			var rr := 1.3 + 0.5 * absf(cos(t * 9.0)) * (1.0 - lift)
			var up := lerpf(1.0, 2.9, lift)
			var fist_l := lerpf(l, up, lift) - 1.8 * slam
			var fist_r := lerpf(rr, up, lift) - 1.8 * slam
			arms(view, fist_l, -0.35 * (1.0 - lift), fist_r, -0.35 * (1.0 - lift))
			club(view, lerpf(-0.7, 1.4, lift) - 1.9 * slam + 1.3 * smoothstep(2.8, 3.2, t), lerpf(-2.4, -0.3, lift), 1.2)
		"rhino":
			# Two snorts, a proud head toss, then three heavy stomps.
			var snort := absf(sin(t * 9.0)) * (1.0 - smoothstep(0.7, 0.8, t))
			var toss := sin(PI * clampf((t - 0.8) / 0.8, 0.0, 1.0))
			var stomp_t := fmod(maxf(0.0, t - 1.6), 0.5)
			var stomping := t > 1.6 and t < 3.1
			var hop := sin(PI * clampf(stomp_t / 0.25, 0.0, 1.0)) if stomping else 0.0
			var sq := sin(PI * clampf((stomp_t - 0.25) / 0.2, 0.0, 1.0)) if stomping else 0.0
			var side := 1.0 if int((t - 1.6) / 0.5) % 2 == 0 else -1.0
			body(view, Vector3(0, 0.3 * hop + 0.03 * bob, 0),
				Vector3(-0.15 * snort - 0.2 * (1.0 - toss) * float(t < 0.8) + 0.5 * toss + 0.1 * float(t >= 1.6), 0,
					0.15 * hop * side + 0.2 * toss * sin(t * 6.0)),
				Vector3(1.0 + 0.15 * sq, 1.0 + 0.05 * snort - 0.2 * sq, 1.0 + 0.15 * sq + 0.06 * snort))
			arms(view, 0.6 * hop, 0.4, 0.6 * hop, 0.4)
			club(view, 1.2 * toss + 0.9 * float(t >= 1.6), -0.4, 1.2)
		"elephant":
			# The trunk swings up high and it sways to its own trumpet.
			var up := smoothstep(0.0, 0.7, t)
			var sway := sin(t * 4.0) * smoothstep(0.6, 0.9, t)
			body(view, Vector3(0, 0.12 * up, 0), Vector3(0.22 * up, 0, 0.18 * sway), Vector3(1.0, 1.0 + 0.04 * up, 1.0))
			rig(view, "trunk", Vector3.ZERO, Vector3(2.7 * up + 0.2 * sin(t * 8.0) * up, 0, 0.3 * sway))
			arms(view, 0.4 + 1.4 * up * maxf(0.0, sway), 0.4, 0.4 + 1.4 * up * maxf(0.0, -sway), 0.4)
			club(view, 1.1 * up, -0.4 + 0.3 * sway, 1.2)
		"monkey":
			# A backflip, then twirls its staff overhead.
			var crouch := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.2, 0.3, t))
			var flip := clampf((t - 0.3) / 0.7, 0.0, 1.0)
			var land := sin(PI * clampf((t - 1.0) / 0.25, 0.0, 1.0))
			var air := sin(PI * flip)
			body(view, Vector3(0, 1.8 * air + 0.06 * absf(sin(t * 6.0)) * float(t > 1.3), 0),
				Vector3(TAU * ease(flip, -1.6), 0, 0),
				Vector3(1.0 + 0.15 * (crouch + land) - 0.1 * air, 1.0 - 0.25 * (crouch + land) - 0.15 * air, 1.0 + 0.15 * (crouch + land)))
			var twirl := smoothstep(1.1, 1.3, t)
			arms(view, 2.6 * air + 2.9 * twirl, 0.3 * air, 2.6 * air + 0.5 * twirl, 0.5 * twirl)
			if twirl > 0.0:
				club(view, 0.0, t * 16.0, lerpf(1.0, 2.1, twirl), false, 0.0, Vector3(r * 0.4, 0, 0))
			else:
				club(view, 1.4 * air, -0.5)
		"crane":
			# Wings spread wide, then a pirouette on one leg.
			var spread := smoothstep(0.0, 0.6, t)
			var spin := clampf((t - 0.8) / 1.8, 0.0, 1.0)
			var leg := smoothstep(0.6, 0.8, t)
			body(view, Vector3(0, 0.12 * leg, 0), Vector3(0.1 * spread - 0.25 * smoothstep(2.7, 3.0, t), TAU * 2.0 * ease(spin, -2.0), 0))
			wings(view, spread + 0.1 * sin(t * 8.0) * spread)
			rig(view, "leg_l", Vector3(0, 0.12 * leg, 0), Vector3(-1.3 * leg, 0, -0.3 * leg))
			club(view, 0.6 * spread, -PI / 2, 1.2)
		"kangaroo":
			# A boxing combo, then leans back on its tail for two big kicks.
			var combo := t < 1.6
			var punch_l := 0.0
			var punch_r := 0.0
			for at: float in [0.15, 0.65]:
				punch_l = maxf(punch_l, sin(PI * clampf((t - at) / 0.2, 0.0, 1.0)))
			for at: float in [0.4, 0.95]:
				punch_r = maxf(punch_r, sin(PI * clampf((t - at) / 0.3, 0.0, 1.0)))
			var lean := smoothstep(1.6, 1.85, t)
			var kick := maxf(sin(PI * clampf((t - 1.95) / 0.3, 0.0, 1.0)), sin(PI * clampf((t - 2.55) / 0.3, 0.0, 1.0)))
			var twist := 0.25 * (punch_l - punch_r) if combo else 0.0
			body(view, Vector3(0, 0.07 * absf(sin(t * 10.0)) * float(combo) + 0.3 * lean, 0),
				Vector3(-0.1 * float(combo) + 0.6 * lean * (1.0 - smoothstep(3.0, 3.2, t)) + 0.15 * kick, twist, 0))
			rig(view, "arm_l", Vector3(0.1, 0.1, -0.75) * punch_l, Vector3(-0.9 * punch_l, 0, 0))
			rig(view, "arm_r", Vector3(-0.1, 0.1, -0.75) * punch_r, Vector3(-0.9 * punch_r, 0, 0))
			rig(view, "feet", Vector3(0, 0.25, -0.4) * kick, Vector3(1.5 * kick - 0.3 * lean * (1.0 - kick), 0, 0))
			club(view, lerpf(-0.6, 0.8, smoothstep(2.9, 3.2, t)), lerpf(-2.6, -0.6, smoothstep(2.9, 3.2, t)), 1.1)
		"rabbit":
			# Excited hops round in a circle, ears and all.
			var rad := 0.7
			var a := TAU * clampf(t / 2.8, 0.0, 1.0)
			var hop := absf(sin(PI * 6.0 * clampf(t / 2.8, 0.0, 1.0)))
			var big := sin(PI * clampf((t - 2.8) / 0.45, 0.0, 1.0))
			body(view, Vector3(sin(a) * rad, 0.55 * hop + 0.9 * big + 0.15 * absf(sin(loop * 6.0)), (cos(a) - 1.0) * rad),
				Vector3(-0.15 * hop, a, 0), Vector3(1.0 - 0.08 * hop, 1.0 + 0.12 * hop, 1.0 - 0.08 * hop))
			club(view, 0.4 + 0.9 * big, -0.7, 1.1)
		"mouse":
			# Tiptoes sneakily, glancing about, then sweeps its chopstick up and bows.
			var sneak := 1.0 - smoothstep(1.5, 1.7, t)
			var flourish := smoothstep(1.6, 2.2, t)
			var bow := smoothstep(2.2, 2.5, t) * (1.0 - smoothstep(2.9, 3.2, t))
			body(view, Vector3(0.35 * sin(t * 3.0) * sneak, 0.08 * absf(sin(t * 6.0)) * sneak, 0),
				Vector3(-0.25 * sneak - 0.75 * bow, 0.45 * sin(t * 2.2) * sneak, 0.08 * sin(t * 6.0) * sneak),
				Vector3(1.0, 1.0 - 0.15 * sneak, 1.0))
			rig(view, "foot_l", Vector3(0, 0.05 * maxf(0.0, sin(t * 6.0)) * sneak, 0), Vector3.ZERO)
			rig(view, "foot_r", Vector3(0, 0.05 * maxf(0.0, -sin(t * 6.0)) * sneak, 0), Vector3.ZERO)
			if t < 1.6:
				club(view, -0.9, -2.6, 0.8)
			else:
				club(view, lerpf(-0.9, 0.9, flourish) - 0.9 * bow, lerpf(-2.6, PI / 2, flourish), 1.1)
		"frog":
			# A tipsy wobble, a hop, then a long swig from the wine gourd and a hiccup.
			var tipsy := 1.0 - smoothstep(1.1, 1.25, t)
			var hop := sin(PI * clampf((t - 1.2) / 0.7, 0.0, 1.0))
			var swig := smoothstep(1.95, 2.2, t)
			var hic := sin(PI * clampf((t - 2.95) / 0.2, 0.0, 1.0))
			body(view, Vector3(0.2 * sin(t * 2.5) * tipsy, 1.1 * hop + 0.3 * hic, 0),
				Vector3(0.15 * sin(t * 3.3) * tipsy - 0.3 * hop + 0.4 * swig + 0.08 * sin(loop * 2.0),
					0, 0.3 * sin(t * 5.0) * tipsy + 0.1 * sin(loop * 3.0)),
				Vector3(1.0 - 0.1 * hop, 1.0 + 0.2 * hop + 0.1 * hic, 1.0 - 0.1 * hop), r)
			rig(view, "gourd", Vector3(r * 0.8, r * 1.8 - h * 0.32, -r * 1.05) * swig, Vector3(2.2 * swig, 0, -0.4 * swig))
			club(view, -0.35, -0.87 - 0.6 * swig)
		"duck":
			# A pompous strut, chest out, then a grand flap.
			var strut := 1.0 - smoothstep(1.7, 1.9, t)
			var flap := clampf((t - 1.8) / 1.4, 0.0, 1.0)
			var step := sin(t * 7.0)
			var rise := sin(PI * flap)
			body(view, Vector3(0.5 * sin(t * 1.75) * strut, 0.06 * absf(step) * strut + 0.6 * rise, 0),
				Vector3(0.3 * strut + 0.15 * rise, 0.35 * cos(t * 1.75) * strut, 0.15 * step * strut),
				Vector3(1.0 + 0.06 * strut, 1.0, 1.0 + 0.06 * strut))
			var beat := absf(sin(t * 20.0)) * rise
			wings(view, 0.2 * strut + 1.6 * beat + 0.5 * smoothstep(3.0, 3.2, t) + 0.05 * bob)
			club(view, -0.6 * strut + 0.9 * (1.0 - strut), -1.2, 1.0)
		_:
			body(view, Vector3(0, 0.3 * absf(sin(t * 6.0)), 0), Vector3.ZERO)
			club(view, 1.3, -0.4, 1.2)
