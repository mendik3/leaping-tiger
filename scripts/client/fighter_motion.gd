class_name FighterMotion
extends RefCounted
## The smoothing state of one Fighter's model, pure presentation (client only):
## its walk and run cycle, idle breathing, facing turns, squash and stretch, and
## the short cross-fades that hide every pose change (charge, Swing, Parry,
## Dodge, Knockback, Signature, victory). One lives on each view (meta
## "motion"), so it never touches the simulation and prediction (ADR 0003) is
## untouched.
##
## Per frame, client.gd's _pose calls begin() before it poses the model, then
## body() for the walking and fighting layer (when no whole-body move such as a
## Dodge or Signature owns the body), then finish() last.
##
## The walk phase advances with the distance the fighter actually covers, not
## with time, so feet do not skate whatever the speed (charging, sand, ice).

const TURN_TIME := 0.07       ## seconds the facing takes to catch up (critically damped), times the archetype's TURN_SCALE
const TURN_SCALE := {"heavy": 1.35, "medium": 1.0, "light": 0.85}  ## heavies swing their bulk round a touch slower
const SPEED_TIME := 0.09      ## seconds the gait's speed takes to follow the ground speed
const SQUASH_FREQ := 3.4      ## Hz of the squash-and-stretch wobble
const SQUASH_DAMP := 0.34     ## its damping ratio (below 1: it overshoots and settles)
const RESET_JUMP := 2.0       ## metres moved in one frame that count as a teleport (new Round)
const LAG_FREQ := 2.6         ## Hz of the secondary-motion spring (tails, ears, ribbons, club)
const LAG_DAMP := 0.28        ## its damping ratio: loose, so they swing past and settle
const RECOVER_TIME := 0.55    ## seconds of stagger after a Knockback ends on the feet

## Gait per archetype: [walk, run] pairs, blended by ground speed. stride: metres
## travelled per full cycle (two steps). bob: body rise per step. roll: side to
## side weight shift. lean: forward lean. leg: leg swing (rad). lift: foot lift.
## arm: arm swing (rad). out: arms held out at a run. twist: shoulder counter-turn.
## breath: idle breathing depth and rate (Hz).
const GAITS := {
	"heavy": {"stride": [1.7, 2.2], "bob": [0.03, 0.06], "roll": [0.10, 0.12], "lean": [0.05, 0.14],
		"leg": [0.4, 0.6], "lift": [0.05, 0.1], "arm": [0.3, 0.55], "out": 0.22, "twist": [0.08, 0.1],
		"breath": [0.022, 0.3], "style": "biped"},
	"medium": {"stride": [1.9, 2.4], "bob": [0.04, 0.09], "roll": [0.05, 0.05], "lean": [0.06, 0.2],
		"leg": [0.5, 0.75], "lift": [0.07, 0.14], "arm": [0.4, 0.75], "out": 0.08, "twist": [0.07, 0.12],
		"breath": [0.018, 0.38], "style": "biped"},
	"light": {"stride": [1.3, 1.8], "bob": [0.06, 0.13], "roll": [0.05, 0.04], "lean": [0.06, 0.18],
		"leg": [0.55, 0.8], "lift": [0.07, 0.12], "arm": [0.4, 0.7], "out": 0.05, "twist": [0.05, 0.08],
		"breath": [0.02, 0.5], "style": "biped"},
}

## Animals whose gait differs from their archetype's: only the keys given change.
const ANIMAL_GAITS := {
	"panda": {"roll": [0.13, 0.14]},  # the roly-poly waddle
	"elephant": {"stride": [1.9, 2.4], "roll": [0.08, 0.1]},
	"rhino": {"lean": [0.1, 0.24]},  # head down, charging along
	"kangaroo": {"style": "hop", "stride": [1.4, 2.6], "hop": [0.18, 0.45], "lean": [0.1, 0.22]},
	"frog": {"style": "hop", "stride": [0.8, 1.3], "hop": [0.12, 0.28], "lean": [0.05, 0.12]},
	"duck": {"style": "waddle", "stride": [1.0, 1.4], "roll": [0.2, 0.18], "bob": [0.03, 0.06],
		"twist": [0.14, 0.16], "leg": [0.5, 0.7]},
	"crane": {"style": "stalk", "stride": [2.6, 3.2], "leg": [0.55, 0.75], "lift": [0.16, 0.24],
		"bob": [0.05, 0.08], "lean": [0.08, 0.16]},
	"monkey": {"style": "knuckle", "lean": [0.12, 0.38], "bob": [0.05, 0.12], "stride": [1.8, 2.2]},
	"mouse": {"style": "scamper", "stride": [0.9, 1.3], "lean": [0.1, 0.3], "bob": [0.03, 0.06]},
	"rabbit": {"style": "bound", "bob": [0.08, 0.2], "stride": [1.4, 2.0]},
}

var yaw := 0.0
var yaw_vel := 0.0
var speed := 0.0      ## smoothed ground speed, m/s
var speed_vel := 0.0
var flat_speed := 0.0  ## this frame's ground speed, m/s
var dir := Vector2(0, -1)  ## travel direction in the model's frame (y is z), smoothed
var phase := 0.0      ## the gait cycle, advanced by distance
var accel := 0.0      ## smoothed forward acceleration lean
var accel_vel := 0.0
var squash := 0.0     ## > 0 squashed, < 0 stretched; a spring
var squash_vel := 0.0
var clock := 0.0
var dt := 0.0
var max_speed := 5.0
var turn_time := TURN_TIME
var gait: Dictionary = {}
var _fresh := true
var _last_pos := Vector3.ZERO
var _last_state := -1
var _airborne := false
var _air_vy := 0.0
var _key := ""
var _fade := 0.0
var _fade_len := 0.0
var _from: Dictionary = {}  ## Node3D -> Transform3D: the pose shown when the key changed
var since := 0.0       ## seconds in the current state, by this view's own clock
var recover := 9.0     ## seconds since a Knockback ended on the feet (the stagger)
var lag := Vector2.ZERO  ## secondary motion: how far loose parts trail (x: to the side, y: back)
var lag_vel := Vector2.ZERO
var _last_flat := Vector3.ZERO
var _walked := false  ## body() posed this frame (no whole-body move owns the body)
var _animal := ""  ## whose model this is, for its idle fidget
var _fidget_at := -1.0  ## offsets this view's fidget clock, so fighters don't fidget in step


static func of(view: Node3D) -> FighterMotion:
	if not view.has_meta("motion"):
		view.set_meta("motion", FighterMotion.new())
	return view.get_meta("motion") as FighterMotion


## The gait for an animal: its archetype's, with its own changes on top.
static func gait_of(animal: String) -> Dictionary:
	var g: Dictionary = (GAITS[Rules.archetype_of(animal)] as Dictionary).duplicate()
	g.merge(ANIMAL_GAITS.get(animal, {}) as Dictionary, true)
	return g


## A critically damped step of value toward target (Unity's SmoothDamp, stable
## at any frame rate). Returns [value, velocity].
static func damp(value: float, target: float, vel: float, time: float, delta: float) -> Array:
	var omega := 2.0 / maxf(0.0001, time)
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := value - target
	var temp := (vel + omega * change) * delta
	return [target + (change + temp) * e, (vel - omega * temp) * e]


## Starts a frame: smooths the facing (and sets the view's yaw), measures the
## ground speed and advances the gait, catches landings and state changes for
## squash and stretch, and keeps the shown pose when key (the pose's kind)
## changes so finish() can fade from it. still: snap everything (the gallery).
func begin(view: Node3D, animal: String, pos: Vector3, facing: Vector2, vel: Vector3, state: int,
		key: String, delta: float, still: bool) -> void:
	dt = delta
	_walked = false
	if gait.is_empty():
		gait = gait_of(animal)
		_animal = animal
		max_speed = float(Rules.archetype(Rules.archetype_of(animal))["speed"]) * Rules.trait_mod(animal, "speed")
		turn_time = TURN_TIME * float(TURN_SCALE.get(Rules.archetype_of(animal), 1.0))
	var target_yaw := yaw
	if facing.length_squared() > 0.0001:
		target_yaw = atan2(-facing.x, -facing.y)
	var flat := Vector3(vel.x, 0.0, vel.z)
	if _fresh or still or delta > 0.25 or pos.distance_to(_last_pos) > RESET_JUMP:
		yaw = target_yaw
		yaw_vel = 0.0
		speed = 0.0 if still else flat.length()
		speed_vel = 0.0
		flat_speed = speed
		accel = 0.0
		squash = 0.0
		squash_vel = 0.0
		_airborne = false
		_fade = 0.0
		_from.clear()
		since = 0.0
		recover = 9.0
		lag = Vector2.ZERO
		lag_vel = Vector2.ZERO
		_last_flat = flat
		_key = key
		_last_state = state
		_last_pos = pos
		_fresh = false
		view.rotation.y = yaw
		return
	if delta <= 0.0:  # hit-stop: hold everything
		view.rotation.y = yaw
		return
	clock += delta
	since += delta
	recover += delta
	# Facing: turn the short way round, quickly but never in one jump.
	var goal := yaw + wrapf(target_yaw - yaw, -PI, PI)
	var y: Array = damp(yaw, goal, yaw_vel, turn_time, delta)
	yaw = wrapf(float(y[0]), -PI, PI)
	yaw_vel = float(y[1])
	view.rotation.y = yaw
	# Ground speed and direction in the model's own frame.
	flat_speed = flat.length()
	var old := speed
	var s: Array = damp(speed, flat_speed, speed_vel, SPEED_TIME, delta)
	speed = maxf(0.0, float(s[0]))
	speed_vel = float(s[1])
	if flat_speed > 0.3:
		var local := flat.rotated(Vector3.UP, -yaw)
		var want := Vector2(local.x, local.z).normalized()
		dir = dir.lerp(want, 1.0 - exp(-14.0 * delta)).normalized()
	var a: Array = damp(accel, clampf((speed - old) / delta / 40.0, -0.25, 0.25), accel_vel, 0.12, delta)
	accel = float(a[0])
	accel_vel = float(a[1])
	var run_w := smoothstep(0.45, 0.95, speed / max_speed)
	phase = fposmod(phase + TAU * flat_speed * delta / _mix("stride", run_w), TAU)
	# Landings: a squash as big as the fall was fast.
	var vy := (pos.y - _last_pos.y) / delta
	if state == Fighter.State.FALLING or state == Fighter.State.OUT:
		_airborne = false
	elif pos.y > 0.12:
		_airborne = true
		_air_vy = minf(_air_vy, vy)
	elif _airborne and pos.y < 0.05:
		_airborne = false
		kick(clampf(-_air_vy * 0.16, 0.5, 3.2))
		_air_vy = 0.0
	_last_pos = pos
	# Secondary motion: loose parts are pushed the opposite way to the body's
	# acceleration (and flung outward on turns), then spring back and settle.
	var acc := (flat - _last_flat).rotated(Vector3.UP, -yaw) / delta
	_last_flat = flat
	var push := Vector2(-acc.x * 0.01 + yaw_vel * speed * 0.015, -acc.z * 0.01).limit_length(0.5)
	var lk := pow(TAU * LAG_FREQ, 2.0)
	var lc := 2.0 * LAG_DAMP * TAU * LAG_FREQ
	var lleft := delta
	while lleft > 0.0:
		var lh := minf(lleft, 1.0 / 120.0)
		lag_vel += (-lk * (lag - push) - lc * lag_vel) * lh
		lag += lag_vel * lh
		lleft -= lh
	lag = lag.limit_length(0.6)
	# Squash and stretch on the moments that deserve it.
	if state != _last_state:
		since = 0.0
		if state == Fighter.State.NORMAL and (_last_state == Fighter.State.KNOCKBACK):
			recover = 0.0
		match state:
			Fighter.State.KNOCKBACK:
				kick(2.4)
			Fighter.State.SWING:
				kick(-1.6)
			Fighter.State.PARRY:
				kick(1.0)
			Fighter.State.CHARGING:
				kick(0.9)  # anticipation: a quick dip before the wind-up
			Fighter.State.NORMAL:
				if _last_state == Fighter.State.DODGE:
					kick(1.2)
			Fighter.State.FLASH_CUT:
				kick(-2.4)  # stretched long by the burst of speed
			Fighter.State.FLASH_CUT_RECOVERY:
				kick(1.8)  # lands into the low finishing stance
		_last_state = state
	var k := pow(TAU * SQUASH_FREQ, 2.0)
	var c := 2.0 * SQUASH_DAMP * TAU * SQUASH_FREQ
	var left := delta
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		squash_vel += (-k * squash - c * squash_vel) * h
		squash += squash_vel * h
		left -= h
	# A new kind of pose: remember what was on screen, to fade from it.
	if key != _key:
		_fade_len = fade_time(_key, key)
		_fade = _fade_len
		_capture(view)
		_key = key


## A push to the squash spring: > 0 squashes, < 0 stretches.
func kick(amount: float) -> void:
	squash_vel += amount


## How long the fade between two pose keys lasts (keys start with the state).
static func fade_time(from: String, to: String) -> float:
	var a := from.get_slice(":", 0)
	var b := to.get_slice(":", 0)
	if b == "victory" or a == "victory":
		return 0.3
	if b == str(Fighter.State.FLASH_CUT) or b == str(Fighter.State.FLASH_CUT_RECOVERY):
		return 0.03  # the Flash Cut snaps into its lunge, then its finish
	if a == str(Fighter.State.FLASH_CUT_RECOVERY):
		return 0.2
	if b == str(Fighter.State.SWING):
		return 0.05  # the strike is fast; only smooth the hand-over
	if a == str(Fighter.State.SWING):
		return 0.24  # follow-through settles back to the guard
	if b == str(Fighter.State.KNOCKBACK) or b == str(Fighter.State.DODGE) or b == str(Fighter.State.PARRY):
		return 0.06
	if a == str(Fighter.State.SIGNATURE) or a == str(Fighter.State.KNOCKBACK):
		return 0.22
	if b == str(Fighter.State.SIGNATURE):
		return 0.08
	if a == str(Fighter.State.DODGE):
		return 0.14
	return 0.12


func _capture(view: Node3D) -> void:
	_from.clear()
	var body := view.get_node("Body") as Node3D
	var club := view.get_node("Club") as Node3D
	_from[body] = body.transform
	_from[club] = club.transform
	var rig: Dictionary = view.get_meta("rig", {})
	for part: String in rig:
		var n := (rig[part] as Array)[0] as Node3D
		_from[n] = n.transform


func _mix(key: String, run_w: float) -> float:
	var v: Variant = gait.get(key, 0.0)
	if v is Array:
		return lerpf(float(v[0]), float(v[1]), run_w)
	return float(v)


## The walking and fighting layer of the body, for states that do not hand the
## whole body to FighterAnim: walk, run and idle, the wind-up and follow-through
## twist (twist, rad), the parry's set, the knockback's recoil and the fall.
## squash_scl: the body's scale from charging or parrying.
func body(view: Node3D, state: int, vel: Vector3, twist: float, squash_scl: Vector3) -> void:
	_walked = true
	var r := float(view.get_meta("r", 0.5))
	var style := String(gait.get("style", "biped"))
	var m := speed / maxf(0.1, max_speed)
	var stepping := state == Fighter.State.NORMAL or state == Fighter.State.CHARGING or state == Fighter.State.PARRY
	var move_w := smoothstep(0.03, 0.3, m) if stepping else 0.0
	var run_w := smoothstep(0.45, 0.95, m)
	var idle_w := 1.0 - move_w
	var busy := 0.0 if state == Fighter.State.NORMAL else 1.0
	var s := sin(phase)
	var c := cos(phase)
	var d := dir
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var scl := squash_scl
	var arm_l := 0.0
	var arm_r := 0.0
	var out := 0.0

	# Idle: slow breathing and a lazy shift of weight from foot to foot.
	var breath: Array = gait["breath"]
	var br := sin(clock * TAU * float(breath[1]))
	scl *= Vector3(1.0 - 0.4 * float(breath[0]) * br * idle_w, 1.0 + float(breath[0]) * br * idle_w,
		1.0 - 0.4 * float(breath[0]) * br * idle_w)
	rot.z += 0.025 * sin(clock * 0.8) * idle_w
	arm_l += 0.05 * br * idle_w
	arm_r += 0.05 * br * idle_w

	# Lean into the direction of travel, into speeding up and into turns.
	var lean := _mix("lean", run_w) * move_w + accel * (1.0 - busy)
	rot.x += d.y * lean
	rot.z += -d.x * lean
	rot.z += clampf(yaw_vel * speed * 0.012, -0.22, 0.22) * move_w

	var bob := _mix("bob", run_w) * move_w
	var roll := _mix("roll", run_w) * move_w
	var leg := _mix("leg", run_w) * move_w
	var lift := _mix("lift", run_w) * move_w
	var arm := _mix("arm", run_w) * move_w * (1.0 - 0.75 * busy)
	match style:
		"hop":
			# Hops with both feet together: a crouch on landing, a stretch in the air.
			var u := phase / TAU
			var air_frac := 0.62
			var hop := _mix("hop", run_w) * move_w
			var sq := 0.0
			if u < air_frac:
				var k := u / air_frac
				off.y += hop * sin(PI * k)
				rot.x += 0.25 * cos(PI * k) * move_w * absf(d.y)
				sq = -0.08 * sin(PI * k) * move_w
				_rig(view, "feet", Vector3.ZERO, Vector3(-0.6 * sin(PI * k) * move_w, 0, 0))
				_rig(view, "leg_l", Vector3.ZERO, Vector3(-0.7 * sin(PI * k) * move_w, 0, 0))  # legs kick out behind
				_rig(view, "leg_r", Vector3.ZERO, Vector3(-0.7 * sin(PI * k) * move_w, 0, 0))
			else:
				sq = 0.16 * sin(PI * (u - air_frac) / (1.0 - air_frac)) * move_w
			scl *= Vector3(1.0 + 0.5 * sq, 1.0 - sq, 1.0 + 0.5 * sq)
			arm_l += 0.3 * move_w * sin(PI * minf(u / air_frac, 1.0))
			arm_r = arm_l
		"knuckle":
			# A bounding knuckle-run: both long arms reach forward and plant together.
			off.y += bob * absf(c)
			rot.z += roll * c
			_legs(view, d, leg, lift, s, c, r)
			var gallop := 0.55 + 0.6 * s
			arm_l += lerpf(-arm * s, gallop, run_w) * move_w
			arm_r += lerpf(arm * s, gallop, run_w) * move_w
		_:
			off.y += bob * pow(absf(c), 0.7 if style == "bound" else 1.0)
			rot.z += -roll * c  # the weight rides over the planted foot
			rot.y += _mix("twist", run_w) * move_w * s
			_legs(view, d, leg, lift, s, c, r)
			arm_l += -arm * s
			arm_r += arm * s
			out = float(gait.get("out", 0.0)) * run_w * move_w
			if style == "stalk":
				# The crane's deliberate stride: high knees, the body bobbing on and back.
				off.z += -0.07 * cos(2.0 * phase) * move_w
				rot.x += -0.05 * absf(s) * move_w
				FighterAnim.wings(view, 0.18 * run_w * move_w)
			elif style == "waddle":
				FighterAnim.wings(view, (0.12 + 0.15 * run_w) * move_w + 0.05 * absf(s) * move_w)
			elif style == "scamper":
				var tail := _rig_node(view, "tail")
				if tail != null:
					tail.rotation.x += 0.8 * move_w
	# Trunk swings with the stride.
	if move_w > 0.0:
		_rig(view, "trunk", Vector3.ZERO, Vector3(0.12 * s, 0, 0.12 * c) * move_w)

	# Each animal's own fidget while it stands about.
	var still := idle_w * (1.0 - busy) * (1.0 if recover >= RECOVER_TIME else 0.0)
	if still > 0.0:
		var f := _fidget(view, still)
		off += f[0] as Vector3
		rot += f[1] as Vector3
		arm_l += float(f[2])
		arm_r += float(f[3])

	# Fighting on top of it.
	rot.y += twist
	match state:
		Fighter.State.CHARGING:
			# Anticipation: settles back onto the heels and coils as it winds up, the
			# club arm drawn back and the other reaching across; trembles when full.
			var wind := clampf(-twist / 0.52, 0.0, 1.0)
			rot.x += 0.06 + 0.1 * wind
			off.z += 0.06 * wind * r
			arm_r += -0.55 * wind
			arm_l += 0.7 * wind
			rot.z += 0.018 * sin(clock * 47.0) * smoothstep(0.85, 1.0, wind)
		Fighter.State.SWING:
			# The strike: a lunge forward through the hit, arms flung after the club,
			# then the weight settles back.
			var lunge := sin(PI * clampf(since / 0.22, 0.0, 1.0))
			var after := smoothstep(0.08, 0.3, since)
			rot.x += -0.2 * lunge + 0.05 * after
			off.z += -0.18 * r * lunge
			off.y += -0.03 * lunge
			arm_l += 1.1 * lunge + 0.5 * after
			arm_r += 1.3 * lunge + 0.3 * after
			out += 0.2 * after
		Fighter.State.PARRY:
			rot.x += 0.1
			arm_l += 0.5
			arm_r += 0.5
		Fighter.State.KNOCKBACK, Fighter.State.FALLING:
			# The body lags behind the push, the arms flail.
			var local := Vector3(vel.x, 0, vel.z).rotated(Vector3.UP, -yaw)
			var push := Vector2(local.x, local.z)
			var k := clampf(push.length() / 10.0, 0.0, 1.0)
			if push.length() > 0.1:
				push = push.normalized()
				rot.x += -push.y * 0.4 * k
				rot.z += push.x * 0.4 * k
			var flail := sin(clock * 22.0)
			var up := 1.0 if state == Fighter.State.FALLING else 0.5 + 0.5 * k
			arm_l += (1.5 + 0.5 * flail) * up
			arm_r += (1.5 - 0.5 * flail) * up
			out += 0.5 * up
			_rig(view, "leg_l", Vector3.ZERO, Vector3(0.35 + 0.3 * flail, 0, 0) * up)
			_rig(view, "leg_r", Vector3.ZERO, Vector3(0.35 - 0.3 * flail, 0, 0) * up)
			if state == Fighter.State.FALLING:
				rot.x += 0.3
	# Back on its feet after a Knockback: a dizzy stagger and windmilling arms that die away.
	if state == Fighter.State.NORMAL and recover < RECOVER_TIME:
		var k := 1.0 - recover / RECOVER_TIME
		var e := k * k
		rot.z += 0.14 * sin(recover * 17.0) * e
		rot.x += 0.12 * e
		arm_l += 1.4 * e * (0.6 + 0.4 * sin(recover * 24.0))
		arm_r += 1.4 * e * (0.6 - 0.4 * sin(recover * 24.0))
		out += 0.5 * e
	FighterAnim.body(view, off, rot, scl, 0.0)
	FighterAnim.arms(view, arm_l, out, arm_r, out)
	# The club rides with the body's bob.
	var club := view.get_node("Club") as Node3D
	club.position += Vector3(0, off.y, 0)


## A short burst once every period seconds, dur long: 0, rising to 1 and back.
func _burst(period: float, dur: float) -> float:
	var k := fposmod(clock + _fidget_at, period)
	return sin(PI * k / dur) if k < dur else 0.0


## The idle personality of each animal, weighted by w (1 standing still, 0
## moving or busy): [body offset, body rotation, left arm, right arm] to add.
## Cheap little loops and bursts; the burst clock differs per view.
func _fidget(view: Node3D, w: float) -> Array:
	if _fidget_at < 0.0:
		_fidget_at = float(view.get_instance_id() % 997) * 0.37
	var t := clock
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var al := 0.0
	var ar := 0.0
	match _animal:
		"panda":  # a contented little jiggle, now and then
			var e := _burst(5.0, 1.1)
			off.y += 0.035 * absf(sin(t * 13.0)) * e
			rot.z += 0.05 * sin(t * 6.5) * e
			al += 0.5 * e  # the bun comes up for a sniff
		"bear":  # a grumpy hunch and a huff
			var e := _burst(6.0, 1.2)
			rot.x += -0.08 * e
			off.y += -0.03 * e
			al += -0.15 * e
			ar += -0.15 * e
		"rhino":  # stamps and snorts
			var e := _burst(5.5, 0.8)
			rot.x += -0.04 * absf(sin(t * 18.0)) * e
			off.y += 0.02 * absf(sin(t * 18.0)) * e
		"elephant":  # a slow, wise nod
			var e := _burst(7.0, 2.4)
			rot.x += -0.07 * sin(t * 2.6) * e
			rot.z += 0.03 * sin(t * 0.5)
		"tiger":  # can't stop bouncing on his tail, chin up, pleased with himself
			var e := _burst(4.0, 1.5)
			off.y += 0.1 * absf(sin(t * 8.0)) * e + 0.012 * absf(sin(t * 3.0))
			rot.x += 0.07 * e
			al += 0.6 * e
		"monkey":  # can't keep still: hops and a scratch of the head
			var e := _burst(4.0, 1.3)
			off.y += 0.09 * absf(sin(t * 9.0)) * e
			rot.z += 0.08 * sin(t * 4.5) * e
			al += 2.4 * e
		"crane":  # a calm sway, like reeds
			rot.z += 0.035 * sin(t * 0.7)
			rot.x += 0.02 * sin(t * 0.45)
		"kangaroo":  # a kid boxer on his toes, bobbing and weaving
			off.y += 0.03 * absf(sin(t * 5.0))
			rot.y += 0.08 * sin(t * 2.5)
			rot.z += 0.03 * sin(t * 2.5)
		"rabbit":  # nodding to a beat in his head, and the odd head-bang
			var e := _burst(5.0, 1.2)
			rot.x += -0.025 * absf(sin(t * PI * 2.0)) - 0.12 * absf(sin(t * 12.0)) * e
			off.y += 0.015 * absf(sin(t * PI * 2.0))
			ar += 0.6 * e
		"mouse":  # a nervous glance left, then right
			var e := _burst(3.5, 1.0)
			rot.y += 0.35 * sin(t * 2.0 * PI / 1.0) * e
			off.y += -0.02 * e
		"frog":  # a slow slouch and a big lazy breath
			var e := _burst(8.0, 2.0)
			rot.x += 0.04 + 0.04 * e
			off.y += 0.03 * e
		"duck":  # a fussy shake of the head and a flap
			var e := _burst(4.5, 0.9)
			rot.z += 0.07 * sin(t * 22.0) * e
			FighterAnim.wings(view, 0.25 * e * w)
	return [off * w, rot * w, al * w, ar * w]


## Alternating steps: each leg swings along the travel direction and lifts
## while it swings forward. Feet-only pivots slide instead of swinging.
func _legs(view: Node3D, d: Vector2, leg: float, lift: float, s: float, c: float, r: float) -> void:
	for side in 2:
		var sw := s if side == 0 else -s
		var up := lift * maxf(0.0, c if side == 0 else -c)
		var swing := leg * sw
		var tag := "_l" if side == 0 else "_r"
		_rig(view, "leg" + tag, Vector3(0, up, 0), Vector3(-d.y * swing, 0, d.x * swing))
		_rig(view, "foot" + tag, Vector3(d.x, 0, d.y) * r * 0.45 * sw + Vector3(0, up, 0),
			Vector3(0.5 * up / maxf(0.01, lift) * signf(leg), 0, 0))


func _rig(view: Node3D, part: String, dpos: Vector3, drot: Vector3) -> void:
	FighterAnim.rig(view, part, dpos, drot)


func _rig_node(view: Node3D, part: String) -> Node3D:
	var rig: Dictionary = view.get_meta("rig", {})
	return (rig[part] as Array)[0] as Node3D if rig.has(part) else null


## Ends a frame: squash and stretch about the feet, then the fade from the pose
## shown when the pose's kind last changed.
func finish(view: Node3D) -> void:
	var body := view.get_node("Body") as Node3D
	var club := view.get_node("Club") as Node3D
	var q := clampf(squash, -0.22, 0.28)
	if absf(q) > 0.001:
		var s := Vector3(1.0 + 0.5 * q, 1.0 - q, 1.0 + 0.5 * q)
		body.transform = Transform3D(Basis.from_scale(s), Vector3.ZERO) * body.transform
		club.position.y *= s.y
	# Secondary motion: tails, ears and ribbons trail the body's moves and bounce with
	# its steps; the club lags a little behind turns and starts.
	var move := smoothstep(0.05, 0.4, speed / maxf(0.1, max_speed)) if _walked else 0.0
	var bounce := sin(2.0 * phase) * move
	for w: Dictionary in view.get_meta("wiggles", []) as Array:
		var n := w["node"] as Node3D
		var axis := w["axis"] as Vector3
		var amp := float(w["amp"])
		var side := absf(axis.y) > absf(axis.x)
		var k := (lag.x if side else lag.y) * 2.2 + bounce * 0.8
		n.rotation += axis * clampf(k, -1.5, 1.5) * amp
	if club.visible:
		club.rotation.y += lag.x * 0.35
		club.rotation.x += -lag.y * 0.25 + 0.04 * bounce
	if _fade > 0.0 and _fade_len > 0.0:
		var w := smoothstep(0.0, 1.0, 1.0 - _fade / _fade_len)
		for n: Node3D in _from:
			if is_instance_valid(n):
				var from := _from[n] as Transform3D
				# A part scaled to zero (hidden) can't be decomposed into a
				# rotation, so it snaps instead of blending.
				if is_zero_approx(from.basis.determinant()) or is_zero_approx(n.transform.basis.determinant()):
					continue
				n.transform = from.interpolate_with(n.transform, w)
		_fade -= dt
