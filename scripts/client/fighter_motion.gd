class_name FighterMotion
extends RefCounted
## The smoothing state of one Fighter's model, pure presentation (client only):
## its walk and run cycle, its fighting stance and breathing, facing turns,
## squash and stretch, and the short cross-fades that hide every pose change
## (charge, Swing, Parry, Dodge, Knockback, Signature, victory). One lives on
## each view (meta "motion"), so it never touches the simulation and prediction
## (ADR 0003) is untouched.
##
## Per frame, client.gd's _pose sets near (how far the nearest opponent is) and
## calls begin() before it poses the model, then body() for the walking and
## fighting layer (when no whole-body move such as a Dodge or Signature owns the
## body), then finish() last.
##
## Fighters face their aim, so they often move sideways or backwards. The gait
## blends by the angle between the travel direction and the facing: a forward
## walk or run, a guarded backpedal, and a sneaky crossover sidestep (a
## grapevine: the trailing foot crosses in front of the leading one, then behind
## it, the hips kept square to the aim). The cycle advances with the distance
## the fighter actually covers, and each planted foot slides back as fast as the
## body moves on, so feet do not skate whatever the speed (charging, sand, ice).
##
## Nothing here allocates per frame: results go into member variables.

const TURN_TIME := 0.07       ## seconds the facing takes to catch up (critically damped), times the archetype's TURN_SCALE
const TURN_SCALE := {"heavy": 1.35, "medium": 1.0, "light": 0.85}  ## heavies swing their bulk round a touch slower
const SPEED_TIME := 0.09      ## seconds the gait's speed takes to follow the ground speed
const SQUASH_FREQ := 3.4      ## Hz of the squash-and-stretch wobble
const SQUASH_DAMP := 0.34     ## its damping ratio (below 1: it overshoots and settles)
const RESET_JUMP := 2.0       ## metres moved in one frame that count as a teleport (new Round)
const LAG_FREQ := 2.6         ## Hz of the secondary-motion spring (tails, ears, ribbons, club)
const LAG_DAMP := 0.28        ## its damping ratio: loose, so they swing past and settle
const RECOVER_TIME := 0.55    ## seconds of get-up and stagger after a Knockback ends on the feet
const THREAT_NEAR := 2.5      ## metres: an opponent this close has the stance fully tight
const THREAT_FAR := 6.5       ## metres: farther than this the fighter is calm (and fidgets)
const THREAT_TIME := 0.35     ## seconds the stance takes to tighten or relax
const BACK_STRIDE := 0.7      ## a backpedal's stride, times the forward one: short careful steps
const SIDE_STRIDE := 0.8      ## a sidestep's stride, times the forward one
const STEP_REACH := 0.95      ## farthest a foot travels in a step, times the body radius (forward and back)
const SIDE_REACH := 1.05      ## the same for a sidestep, enough for the feet to cross

## Gait per archetype: [walk, run] pairs, blended by ground speed. stride: metres
## travelled per full cycle (two steps), short enough that planted feet barely
## slide. bob: body rise per step. roll: side to side weight shift. lean: forward
## lean. lift: foot lift. arm: arm swing (rad). out: arms held out at a run.
## twist: shoulder counter-turn. breath: idle breathing depth and rate (Hz).
const GAITS := {
	"heavy": {"stride": [1.3, 1.9], "bob": [0.03, 0.06], "roll": [0.08, 0.1], "lean": [0.05, 0.14],
		"lift": [0.07, 0.12], "arm": [0.3, 0.55], "out": 0.22, "twist": [0.08, 0.1],
		"breath": [0.022, 0.3], "style": "biped"},
	"medium": {"stride": [1.25, 1.9], "bob": [0.04, 0.09], "roll": [0.05, 0.05], "lean": [0.06, 0.2],
		"lift": [0.08, 0.15], "arm": [0.4, 0.75], "out": 0.08, "twist": [0.07, 0.12],
		"breath": [0.018, 0.38], "style": "biped"},
	"light": {"stride": [1.0, 1.5], "bob": [0.06, 0.12], "roll": [0.05, 0.04], "lean": [0.06, 0.18],
		"lift": [0.07, 0.12], "arm": [0.4, 0.7], "out": 0.05, "twist": [0.05, 0.08],
		"breath": [0.02, 0.5], "style": "biped"},
}

## Animals whose gait differs from their archetype's: only the keys given change.
const ANIMAL_GAITS := {
	"panda": {"roll": [0.13, 0.14]},  # the roly-poly waddle
	"elephant": {"stride": [1.4, 2.0], "roll": [0.08, 0.1]},
	"rhino": {"lean": [0.1, 0.24]},  # head down, charging along
	"kangaroo": {"style": "hop", "stride": [1.4, 2.6], "hop": [0.18, 0.45], "lean": [0.1, 0.22]},
	"frog": {"style": "hop", "stride": [0.8, 1.3], "hop": [0.12, 0.28], "lean": [0.05, 0.12]},
	"duck": {"style": "waddle", "stride": [0.8, 1.1], "roll": [0.2, 0.18], "bob": [0.03, 0.06],
		"twist": [0.14, 0.16]},
	"crane": {"style": "stalk", "stride": [1.7, 2.3], "lift": [0.18, 0.26], "bob": [0.05, 0.08], "lean": [0.08, 0.16]},
	"monkey": {"style": "knuckle", "lean": [0.12, 0.38], "bob": [0.05, 0.12], "stride": [1.3, 1.9]},
	"mouse": {"style": "scamper", "stride": [0.8, 1.2], "lean": [0.1, 0.3], "bob": [0.03, 0.06]},
	"rabbit": {"style": "bound", "bob": [0.08, 0.2], "stride": [1.1, 1.6]},
}

## Each fighter's personality in its fighting stance and timing. low: how far it
## sinks into its stance (a squash, about its height's share). wide: feet set apart (times its
## radius). stagger: the front foot forward, the back foot back (times radius).
## lean: forward lean (rad, < 0 leans back: chest or belly out). guard: [left arm,
## right arm, arms out]. club: [tilt, yaw in degrees] of the club held ready.
## bounce: [height, Hz] of bouncing on its toes. sway: slow side sway (rad).
## tremble: nervous shiver. tempo: > 1 slower and smoother (graceful, heavy or
## lazy), < 1 snappier. spring: > 1 bouncier squash and stretch. wind: seconds the
## wind-up lags behind the charge (lazy is late). lunge: the Swing's lunge.
const PERSONA_DEFAULT := {"low": 0.03, "wide": 0.15, "stagger": 0.15, "lean": 0.08, "guard": [0.6, 0.5, 0.15],
	"club": [0.0, -40.0], "bounce": [0.0, 1.0], "sway": 0.02, "tremble": 0.0, "tempo": 1.0, "spring": 1.0,
	"wind": 0.06, "lunge": 1.0}
const PERSONAS := {
	# Master Bao, jolly monk: relaxed and belly-out, bamboo held easy, a contented jiggle.
	"panda": {"low": 0.03, "wide": 0.25, "stagger": 0.1, "lean": -0.07, "guard": [0.55, 0.45, 0.3],
		"club": [0.1, -35.0], "bounce": [0.012, 1.3], "sway": 0.035, "spring": 1.2},
	# Captain Salmon, gruff fisherman: a low, wide sumo crouch, hunched and heavy.
	"bear": {"low": 0.07, "wide": 0.4, "stagger": 0.12, "lean": 0.16, "guard": [0.8, 0.65, 0.4],
		"club": [-0.05, -30.0], "tempo": 1.25, "spring": 0.8, "wind": 0.12, "lunge": 1.25},
	# Iron Horn, armoured guard: planted wide, head down, the pillar held upright like a halberd.
	"rhino": {"low": 0.06, "wide": 0.35, "stagger": 0.1, "lean": 0.17, "guard": [0.85, 0.9, 0.2],
		"club": [0.6, -22.0], "tempo": 1.15, "spring": 0.8, "wind": 0.1, "lunge": 1.2},
	# Lao Heffalump, wise old master: upright and calm, one palm open forward.
	"elephant": {"low": 0.04, "wide": 0.25, "stagger": 0.28, "lean": 0.02, "guard": [1.2, 0.35, 0.1],
		"club": [-0.2, -60.0], "sway": 0.02, "tempo": 1.2, "wind": 0.1},
	# Tig-Hu, boastful champ: chest out, bouncing on his toes, overly springy.
	"tiger": {"low": 0.05, "wide": 0.2, "stagger": 0.28, "lean": 0.04, "guard": [1.0, 0.7, 0.2],
		"club": [0.35, -28.0], "bounce": [0.06, 2.6], "tempo": 0.9, "spring": 1.6, "lunge": 1.2},
	# Xiao Wukong, trickster: crouched low on the balls of his feet, staff across, never still.
	"monkey": {"low": 0.1, "wide": 0.28, "stagger": 0.2, "lean": 0.3, "guard": [1.0, 1.15, 0.25],
		"club": [0.05, -12.0], "bounce": [0.025, 3.2], "sway": 0.06, "tempo": 0.8, "spring": 1.2},
	# Lady Lotus, dancer-sage: the crane on one leg, wings a little open, the rod held long.
	"crane": {"low": 0.0, "wide": 0.0, "stagger": 0.0, "lean": 0.04, "guard": [0.0, 0.0, 0.0],
		"club": [0.3, -14.0], "sway": 0.04, "tempo": 1.5, "spring": 0.9, "wind": 0.1},
	# Roo-Roo, kid boxer: up on his toes, bouncing, gloves up, the bat tucked under an arm.
	"kangaroo": {"low": 0.02, "wide": 0.0, "stagger": 0.0, "lean": 0.08, "guard": [0.25, 0.25, 0.0],
		"club": [-0.1, -62.0], "bounce": [0.05, 3.0], "tempo": 0.85, "spring": 1.3},
	# Jade Rabbit, rock star: leaning back, legs apart, the guitar slung across.
	"rabbit": {"low": 0.02, "wide": 0.32, "stagger": 0.05, "lean": -0.08, "guard": [0.4, 0.8, 0.1],
		"club": [-0.15, -75.0], "bounce": [0.015, 2.0], "sway": 0.05},
	# Xiao Shu, nervous ninja: a deep crouch, the chopstick reverse-gripped behind, twitchy.
	"mouse": {"low": 0.14, "wide": 0.3, "stagger": 0.3, "lean": 0.3, "guard": [0.9, 0.45, 0.3],
		"club": [-0.3, -150.0], "tremble": 0.012, "tempo": 0.6, "spring": 1.1, "wind": 0.02, "lunge": 1.15},
	# Lily-Za, laid-back: a slouchy, lazy guard, the paddle drooping, late to everything.
	"frog": {"low": 0.02, "wide": 0.2, "stagger": 0.05, "lean": -0.1, "guard": [0.15, 0.15, 0.0],
		"club": [-0.6, -55.0], "sway": 0.05, "tempo": 1.5, "spring": 0.9, "wind": 0.3, "lunge": 0.85},
	# Auntie Yaya, fussy auntie: chest out, the umbrella pointed straight at you.
	"duck": {"low": 0.02, "wide": 0.15, "stagger": 0.22, "lean": -0.1, "guard": [0.6, 1.0, 0.2],
		"club": [0.15, -6.0], "tempo": 0.9},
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
var persona: Dictionary = {}
var near := 99.0       ## metres to the nearest opponent, set by the client before begin()
var threat := 0.0      ## 0 calm, 1 an opponent is close: the stance tightens
var threat_vel := 0.0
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
var recover := 9.0     ## seconds since a Knockback ended on the feet (the get-up and stagger)
var lag := Vector2.ZERO  ## secondary motion: how far loose parts trail (x: to the side, y: back)
var lag_vel := Vector2.ZERO
var _last_flat := Vector3.ZERO
var _walked := false  ## body() posed this frame (no whole-body move owns the body)
var _animal := ""  ## whose model this is, for its stance and idle fidget
var _fidget_at := -1.0  ## offsets this view's fidget clock, so fighters don't fidget in step
var _cycles := 0.0  ## gait cycles walked, mod 2: which way the grapevine crosses
var _wind := 0.0  ## the wind-up as shown: lags the charge by the persona's "wind"
var _wind_vel := 0.0
var _dv := 0.0  ## _damp's new velocity
var _tempo := 1.0
var _spring := 1.0
var _rigd: Dictionary = {}  ## the view's rig (meta "rig"), cached
var _hip := [0.3, 0.3]  ## height of each leg's hip pivot (for turning a foot offset into a swing)
var _foot_x := 0.2  ## how far each foot stands out from the middle at rest
var _sink := 0.0  ## how far the body crouches this frame (a share of its height, as a squash)
var _fid_off := Vector3.ZERO  ## _fidget's results
var _fid_rot := Vector3.ZERO
var _fid_al := 0.0
var _fid_ar := 0.0
# The feet this frame, in the body's frame: offset from rest (x, lift, z) and extra turn.
var _lo := Vector3.ZERO
var _ro := Vector3.ZERO
var _lr := Vector3.ZERO
var _rr := Vector3.ZERO


static func of(view: Node3D) -> FighterMotion:
	if not view.has_meta("motion"):
		view.set_meta("motion", FighterMotion.new())
	return view.get_meta("motion") as FighterMotion


## The gait for an animal: its archetype's, with its own changes on top.
static func gait_of(animal: String) -> Dictionary:
	var g: Dictionary = (GAITS[Rules.archetype_of(animal)] as Dictionary).duplicate()
	g.merge(ANIMAL_GAITS.get(animal, {}) as Dictionary, true)
	return g


## The stance and timing personality of an animal (PERSONAS over the default).
static func persona_of(animal: String) -> Dictionary:
	var p: Dictionary = PERSONA_DEFAULT.duplicate()
	p.merge(PERSONAS.get(animal, {}) as Dictionary, true)
	return p


## A critically damped step of value toward target (Unity's SmoothDamp, stable
## at any frame rate). Returns the new value; the new velocity is left in _dv.
func _damp(value: float, target: float, vel: float, time: float, delta: float) -> float:
	var omega := 2.0 / maxf(0.0001, time)
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := value - target
	var temp := (vel + omega * change) * delta
	_dv = (vel - omega * temp) * e
	return target + (change + temp) * e


func _threat_target() -> float:
	return 1.0 - smoothstep(THREAT_NEAR, THREAT_FAR, near)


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
		persona = persona_of(animal)
		_animal = animal
		_tempo = float(persona["tempo"])
		_spring = float(persona["spring"])
		max_speed = float(Rules.archetype(Rules.archetype_of(animal))["speed"]) * Rules.trait_mod(animal, "speed")
		turn_time = TURN_TIME * float(TURN_SCALE.get(Rules.archetype_of(animal), 1.0)) * clampf(_tempo, 0.7, 1.4)
		_rigd = view.get_meta("rig", {})
		for i in 2:
			var leg: String = "leg_l" if i == 0 else "leg_r"
			var foot: String = "foot_l" if i == 0 else "foot_r"
			if _rigd.has(leg):
				_hip[i] = maxf(0.12, ((_rigd[leg] as Array)[1] as Transform3D).origin.y)
				_foot_x = absf(((_rigd[leg] as Array)[1] as Transform3D).origin.x)
			elif _rigd.has(foot):
				_foot_x = absf(((_rigd[foot] as Array)[1] as Transform3D).origin.x)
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
		threat = _threat_target()
		threat_vel = 0.0
		_wind = 0.0
		_wind_vel = 0.0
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
	yaw = wrapf(_damp(yaw, goal, yaw_vel, turn_time, delta), -PI, PI)
	yaw_vel = _dv
	view.rotation.y = yaw
	# How close the fight is: the stance tightens as an opponent comes near.
	threat = clampf(_damp(threat, _threat_target(), threat_vel, THREAT_TIME * _tempo, delta), 0.0, 1.0)
	threat_vel = _dv
	# Ground speed and direction in the model's own frame.
	flat_speed = flat.length()
	var old := speed
	speed = maxf(0.0, _damp(speed, flat_speed, speed_vel, SPEED_TIME, delta))
	speed_vel = _dv
	if flat_speed > 0.3:
		var local := flat.rotated(Vector3.UP, -yaw)
		var want := Vector2(local.x, local.z).normalized()
		var to := dir.lerp(want, 1.0 - exp(-14.0 * delta))
		if to.length_squared() > 0.0001:
			dir = to.normalized()
	accel = _damp(accel, clampf((speed - old) / delta / 40.0, -0.25, 0.25), accel_vel, 0.12, delta)
	accel_vel = _dv
	var run_w := smoothstep(0.45, 0.95, speed / max_speed)
	var step := flat_speed * delta / _stride(run_w)
	phase = fposmod(phase + TAU * step, TAU)
	_cycles = fposmod(_cycles + step, 2.0)
	# Landings: a squash as big as the fall was fast.
	var vy := (pos.y - _last_pos.y) / delta
	if state == Fighter.State.FALLING or state == Fighter.State.OUT:
		_airborne = false
	elif pos.y > 0.12:
		_airborne = true
		_air_vy = minf(_air_vy, vy)
	elif _airborne and pos.y < 0.05:
		_airborne = false
		kick(clampf(-_air_vy * 0.16, 0.5, 3.2) * (1.15 if _tempo > 1.1 else 1.0))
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
				kick(-1.6 * float(persona["lunge"]))
			Fighter.State.PARRY:
				kick(1.0)
			Fighter.State.CHARGING:
				kick(0.9 / clampf(_tempo, 0.8, 1.3))  # anticipation: a quick dip before the wind-up
			Fighter.State.NORMAL:
				if _last_state == Fighter.State.DODGE:
					kick(1.2)
			Fighter.State.FLASH_CUT:
				kick(-2.4)  # stretched long by the burst of speed
			Fighter.State.FLASH_CUT_RECOVERY:
				kick(1.8)  # lands into the low finishing stance
		_last_state = state
	var k := pow(TAU * SQUASH_FREQ, 2.0)
	var c := 2.0 * SQUASH_DAMP / _spring * TAU * SQUASH_FREQ
	var left := delta
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		squash_vel += (-k * squash - c * squash_vel) * h
		squash += squash_vel * h
		left -= h
	# A new kind of pose: remember what was on screen, to fade from it.
	if key != _key:
		_fade_len = fade_time(_key, key) * clampf(_tempo, 0.75, 1.4)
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
	for part: String in _rigd:
		var n := (_rigd[part] as Array)[0] as Node3D
		_from[n] = n.transform


func _mix(key: String, run_w: float) -> float:
	var v: Variant = gait.get(key, 0.0)
	if v is Array:
		return lerpf(float(v[0]), float(v[1]), run_w)
	return float(v)


## Metres per gait cycle for the current direction: shorter steps backwards and sideways.
func _stride(run_w: float) -> float:
	var f := _mix("stride", run_w)
	var side := dir.x * dir.x
	var back := maxf(0.0, dir.y)
	back *= back
	return f * (1.0 - side - back) + f * SIDE_STRIDE * side + f * BACK_STRIDE * back


func _p(key: String) -> float:
	return float(persona[key])


func _pa(key: String, i: int) -> float:
	return float((persona[key] as Array)[i])


## The walking and fighting layer of the body, for states that do not hand the
## whole body to FighterAnim: the stance, walk, run, backpedal and sidestep, the
## wind-up and follow-through twist (twist, rad), the parry's set, the
## knockback's flinch and the fall, and the get-up after it.
## squash_scl: the body's scale from charging or parrying.
func body(view: Node3D, state: int, vel: Vector3, twist: float, squash_scl: Vector3) -> void:
	_walked = true
	var r := float(view.get_meta("r", 0.5))
	var h := float(view.get_meta("h", 2.0))
	var style := String(gait.get("style", "biped"))
	var m := speed / maxf(0.1, max_speed)
	var stepping := state == Fighter.State.NORMAL or state == Fighter.State.CHARGING or state == Fighter.State.PARRY
	var move_w := smoothstep(0.03, 0.3, m) if stepping else 0.0
	var run_w := smoothstep(0.45, 0.95, m)
	var idle_w := 1.0 - move_w
	var normal := state == Fighter.State.NORMAL
	var busy := 0.0 if normal else 1.0
	var s := sin(phase)
	var d := dir
	var side_w := d.x * d.x  # how much of the travel is sideways
	var back_w := maxf(0.0, d.y)
	back_w *= back_w
	var fwd_w := maxf(0.0, -d.y)
	fwd_w *= fwd_w
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var scl := squash_scl
	var arm_l := 0.0
	var arm_r := 0.0
	var out := 0.0
	_sink = 0.0
	_lo = Vector3.ZERO
	_ro = Vector3.ZERO
	_lr = Vector3.ZERO
	_rr = Vector3.ZERO
	var plant := style != "hop"  # feet stay on the ground when the body sinks
	var calm := 1.0 - threat

	# The fighting stance: each animal's own guard, tighter when an opponent is near,
	# looser (and lower arms) when calm; held through walking, relaxed at a run.
	var tight := lerpf(0.55, 1.0, threat)
	var hurt := state == Fighter.State.KNOCKBACK or state == Fighter.State.FALLING
	var ready := (1.0 if normal or state == Fighter.State.PARRY else (0.0 if hurt else 0.6)) * (1.0 - 0.55 * run_w * move_w)
	var st := tight * ready
	_sink += _p("low") * 0.8 * st * (1.0 + 0.6 * side_w * move_w)  # sneaky sidesteps go lower
	rot.x += -_p("lean") * st
	var wide := _p("wide") * r * st * (1.0 - 0.7 * move_w)
	var stag := _p("stagger") * r * st * (1.0 - 0.8 * move_w)
	_lo += Vector3(-wide, 0, -stag)
	_ro += Vector3(wide, 0, stag)
	rot.y += -0.12 * stag / maxf(0.1, r)  # the leading shoulder turns toward the aim
	arm_l += _pa("guard", 0) * st
	arm_r += _pa("guard", 1) * st
	out += _pa("guard", 2) * st
	var bounce_amp := _pa("bounce", 0) * (0.6 + 0.4 * threat) * idle_w * ready
	if bounce_amp > 0.0:
		var hz := _pa("bounce", 1) * (1.0 + 0.25 * threat)
		var b := absf(sin(clock * PI * hz))
		off.y += bounce_amp * b  # on its toes: the feet stay down (see plant) until the bounce outgrows them
		_lr.x += 0.2 * b * bounce_amp / maxf(0.02, _pa("bounce", 0))
		_rr.x += 0.2 * b * bounce_amp / maxf(0.02, _pa("bounce", 0))
	rot.z += _p("sway") * sin(clock * 0.9 / _tempo) * idle_w
	rot.y += _p("sway") * 0.6 * sin(clock * 0.6 / _tempo + 1.0) * idle_w
	if _p("tremble") > 0.0:
		var tr := _p("tremble") * (0.5 + threat)
		rot.z += tr * sin(clock * 53.0)
		off.x += tr * 0.5 * sin(clock * 41.0)
	if _animal == "crane":
		# Lady Lotus waits on one leg, the other drawn up, wings half open.
		var one := idle_w * ready * (1.0 if normal else 0.0)
		_lo += Vector3(0, 0.12 * one, 0)
		_lr += Vector3(-1.2 * one, 0, -0.2 * one)
		FighterAnim.wings(view, (0.15 + 0.15 * threat) * one + 0.03 * sin(clock * 1.3) * one)
	elif _animal == "duck":
		FighterAnim.wings(view, 0.12 * st * idle_w)  # wings on hips

	# Breathing: slow and deep when calm, quicker and shallower when the fight is close.
	var breath: Array = gait["breath"]
	var br := sin(clock * TAU * float(breath[1]) * (1.0 + 0.5 * threat) / sqrt(_tempo))
	var bd := float(breath[0]) * (1.0 - 0.35 * threat) * idle_w
	scl *= Vector3(1.0 - 0.4 * bd * br, 1.0 + bd * br, 1.0 - 0.4 * bd * br)
	rot.x += -0.02 * br * idle_w
	arm_l += 0.05 * br * idle_w
	arm_r += 0.05 * br * idle_w

	# Lean into the direction of travel, into speeding up and into turns; less when
	# backpedalling or sidestepping, which keep the guard square to the aim.
	var lean := _mix("lean", run_w) * move_w * (1.0 - 0.5 * back_w - 0.6 * side_w) + accel * (1.0 - busy)
	rot.x += d.y * lean
	rot.z += -d.x * lean
	rot.z += clampf(yaw_vel * speed * 0.012, -0.22, 0.22) * move_w

	var bob := _mix("bob", run_w) * move_w * (1.0 - 0.4 * side_w - 0.3 * back_w)
	var roll := _mix("roll", run_w) * move_w
	var lift := _mix("lift", run_w) * move_w
	var arm := _mix("arm", run_w) * move_w * (1.0 - 0.75 * busy) * (fwd_w + 0.3 * back_w + 0.25 * side_w)
	match style:
		"hop":
			# Hops with both feet together: a crouch on landing, a stretch in the air.
			var u := phase / TAU
			var air_frac := 0.62
			var hop := _mix("hop", run_w) * move_w * (1.0 - 0.35 * side_w)
			var sq := 0.0
			if u < air_frac:
				var k := sin(PI * u / air_frac)
				off.y += hop * k
				rot.x += 0.25 * cos(PI * u / air_frac) * move_w * -d.y
				rot.z += -0.15 * k * move_w * d.x
				sq = -0.08 * k * move_w
				var kick_back := 0.7 * k * move_w  # legs kick out behind the hop
				_lr += Vector3(d.y * kick_back, 0, -d.x * kick_back)
				_rr += Vector3(d.y * kick_back, 0, -d.x * kick_back)
				_rig(view, "feet", Vector3.ZERO, Vector3(d.y * 0.6 * k * move_w, 0, -d.x * 0.4 * k * move_w))
			else:
				sq = 0.16 * sin(PI * (u - air_frac) / (1.0 - air_frac)) * move_w
			scl *= Vector3(1.0 + 0.5 * sq, 1.0 - sq, 1.0 + 0.5 * sq)
			arm_l += 0.3 * move_w * sin(PI * minf(u / air_frac, 1.0))
			arm_r += 0.3 * move_w * sin(PI * minf(u / air_frac, 1.0))
		_:
			# Weight rides over the planted foot: up as it passes, down at each contact,
			# and side to side onto whichever foot is down.
			off.y += bob * (s * s if style != "bound" else pow(absf(s), 0.7))
			rot.z += -roll * s
			off.x += 0.25 * roll * r * s * (1.0 - side_w)
			rot.y += _mix("twist", run_w) * move_w * s * (fwd_w + 0.4 * back_w)  # shoulders counter the hips
			_steps(d, r, lift, move_w, run_w, side_w)
			arm_l += -arm * s
			arm_r += arm * s
			out += float(gait.get("out", 0.0)) * run_w * move_w * fwd_w
			if style == "knuckle":
				# A bounding knuckle-run: both long arms reach forward and plant together.
				var gallop := 0.55 + 0.6 * s
				arm_l += lerpf(0.0, gallop + arm * s, run_w * fwd_w) * move_w
				arm_r += lerpf(0.0, gallop - arm * s, run_w * fwd_w) * move_w
			elif style == "stalk":
				# The crane's deliberate stride: high knees, the body bobbing on and back.
				off.z += -0.07 * cos(2.0 * phase) * move_w * fwd_w
				rot.x += -0.05 * absf(s) * move_w
				FighterAnim.wings(view, (0.18 * run_w + 0.12 * side_w) * move_w)
			elif style == "waddle":
				FighterAnim.wings(view, (0.12 + 0.15 * run_w) * move_w + 0.05 * absf(s) * move_w)
			elif style == "scamper":
				var tail := _rig_node("tail")
				if tail != null:
					tail.rotation.x += 0.8 * move_w
	# Trunk swings with the stride.
	if move_w > 0.0:
		_rig(view, "trunk", Vector3.ZERO, Vector3(0.12 * s, 0, 0.12 * cos(phase)) * move_w)

	# Each animal's own fidget while it stands about, only when no opponent is near.
	var still := idle_w * (1.0 - busy) * (1.0 if recover >= RECOVER_TIME * _tempo else 0.0) * smoothstep(0.2, 0.8, calm)
	if still > 0.0:
		_fidget(view, still)
		off += _fid_off
		rot += _fid_rot
		arm_l += _fid_al
		arm_r += _fid_ar

	# Fighting on top of it.
	match state:
		Fighter.State.CHARGING:
			# Anticipation: settles back onto the heels and coils as it winds up, weight on
			# the back foot, the club arm drawn back and the other reaching across; each
			# fighter in its own way, and trembling when full.
			var raw := clampf(-twist / 0.52, 0.0, 1.0)
			_wind = clampf(_damp(_wind, raw, _wind_vel, _p("wind"), dt), 0.0, 1.0)
			_wind_vel = _dv
			var wind := _wind
			twist *= wind / maxf(0.01, raw) if raw > 0.01 else 1.0
			_charge_club(view, raw, wind)
			rot.x += 0.06 + 0.1 * wind
			off.z += 0.06 * wind * r
			_sink += 0.03 * wind
			arm_r += -0.55 * wind
			arm_l += 0.7 * wind
			_lo += Vector3(0, 0, -0.08 * r * wind)
			_ro += Vector3(0.05 * r * wind, 0, 0.15 * r * wind)
			rot.z += 0.018 * sin(clock * 47.0) * smoothstep(0.85, 1.0, wind)
			_charge_style(view, wind, r, h)
			off += _fid_off
			rot += _fid_rot
			arm_l += _fid_al
			arm_r += _fid_ar
		Fighter.State.SWING:
			# The strike: the front foot steps in, a lunge forward through the hit, arms
			# flung after the club, then the weight settles back onto the back foot.
			_wind = 0.0
			var lg := _p("lunge")
			var lunge := sin(PI * clampf(since / 0.22, 0.0, 1.0))
			var stepin := smoothstep(0.0, 0.08, since)
			var after := smoothstep(0.08, 0.3, since)
			rot.x += (-0.2 * lunge + 0.05 * after) * lg
			off.z += -0.18 * r * lunge * lg
			_sink += 0.04 * lunge
			arm_l += 1.1 * lunge + 0.5 * after
			arm_r += 1.3 * lunge + 0.3 * after
			out += 0.2 * after
			_lo += Vector3(0.05 * r, 0.06 * (1.0 - stepin) * stepin * 4.0, -0.4 * r * stepin * lg)
			_ro += Vector3(0, 0.04 * after, 0.2 * r * stepin)
			_rr += Vector3(0, -0.6 * after, 0)  # the back foot pivots through
			_swing_style(view, lunge, after, r)
			off += _fid_off
			rot += _fid_rot
			arm_l += _fid_al
			arm_r += _fid_ar
		Fighter.State.PARRY:
			# Braced: feet set wide, weight down, club up across the body.
			var brace := smoothstep(0.0, 0.06, since)
			rot.x += 0.1 * brace
			_sink += 0.04 * brace
			arm_l += 0.5
			arm_r += 0.5
			_lo += Vector3(-0.15 * r * brace, 0, -0.1 * r * brace)
			_ro += Vector3(0.15 * r * brace, 0, 0.12 * r * brace)
		Fighter.State.KNOCKBACK, Fighter.State.FALLING:
			# A flinch away from the blow, then the body lags behind the push, the arms flail.
			var local := Vector3(vel.x, 0, vel.z).rotated(Vector3.UP, -yaw)
			var push := Vector2(local.x, local.z)
			var k := clampf(push.length() / 10.0, 0.0, 1.0)
			var snap := exp(-since * 9.0)  # the first instant of the hit
			if push.length() > 0.1:
				push = push.normalized()
				rot.x += -push.y * (0.4 * k + 0.45 * snap)
				rot.z += push.x * (0.4 * k + 0.45 * snap)
				rot.y += -push.x * 0.5 * snap  # struck from the side, it twists away
				off += Vector3(push.x, 0, push.y) * 0.12 * r * snap
			var flail := sin(clock * 22.0)
			var up := 1.0 if state == Fighter.State.FALLING else 0.5 + 0.5 * k
			up = maxf(up, snap)
			arm_l += (1.5 + 0.5 * flail) * up
			arm_r += (1.5 - 0.5 * flail) * up
			out += 0.5 * up + 0.4 * snap
			scl *= Vector3(1.0 + 0.12 * snap, 1.0 - 0.15 * snap, 1.0 + 0.12 * snap)
			_lr += Vector3(0.35 + 0.3 * flail, 0, -0.2) * up
			_rr += Vector3(0.35 - 0.3 * flail, 0, 0.2) * up
			plant = false
			if state == Fighter.State.FALLING:
				rot.x += 0.3
	if state != Fighter.State.CHARGING:
		_wind = 0.0
		_wind_vel = 0.0
	rot.y += twist
	# Back on its feet after a Knockback: a moment crouched with hands on knees, a
	# shake of the head, then a dizzy stagger and windmilling arms that die away.
	var rt := RECOVER_TIME * _tempo
	if normal and recover < rt:
		var k := 1.0 - recover / rt
		var e := k * k
		var crouch := 1.0 - smoothstep(0.0, 0.45, recover / rt)
		_sink += 0.1 * crouch
		rot.x += -0.25 * crouch + 0.12 * e * (1.0 - crouch)
		rot.y += 0.25 * sin(recover * 30.0 / _tempo) * crouch * (1.0 - crouch) * 4.0
		rot.z += 0.14 * sin(recover * 17.0 / _tempo) * e * (1.0 - crouch)
		arm_l += lerpf(1.4 * e * (0.6 + 0.4 * sin(recover * 24.0)), 0.5, crouch)
		arm_r += lerpf(1.4 * e * (0.6 - 0.4 * sin(recover * 24.0)), 0.5, crouch)
		_lo += Vector3(-0.15 * r * crouch, 0, 0)
		_ro += Vector3(0.15 * r * crouch, 0, 0)
		out += 0.5 * e * (1.0 - crouch)
	# Keep planted feet on the ground however the body sinks or bobs.
	if plant:
		var comp := clampf(-off.y, -0.04 if style != "hop" else 0.0, 0.3)
		_lo.y += comp
		_ro.y += comp
	_apply_feet(view)
	# Sinking into a crouch squashes the body down onto its feet (it never sinks into the floor).
	var sink := clampf(_sink, 0.0, 0.3)
	scl *= Vector3(1.0 + 0.45 * sink, 1.0 - sink, 1.0 + 0.45 * sink)
	FighterAnim.body(view, off, rot, scl, 0.0)
	FighterAnim.arms(view, arm_l, out, arm_r, out)
	# The club rides with the body; at rest it is held ready in the fighter's own guard.
	var club := view.get_node("Club") as Node3D
	if normal:
		var hold := tight * (1.0 - 0.6 * run_w * move_w)
		club.rotation.x = lerpf(club.rotation.x, _pa("club", 0) + 0.15 * threat, hold)
		club.rotation.y = lerp_angle(club.rotation.y, deg_to_rad(_pa("club", 1)), hold)
	club.position.y *= 1.0 - sink
	club.position += Vector3(off.x, off.y, off.z)
	club.rotation.x += 0.5 * rot.x


## The sneaky, planted stepping of both feet into _lo and _ro (body frame). Each
## foot swings forward along the travel for half a cycle, lifting, then is
## planted and slides back at the body's speed. Sideways, the feet draw closer
## and step far enough to cross: the trailing foot over in front of the leading
## one, then (next cycle) behind it, a grapevine, so the fighter circles sneakily.
func _steps(d: Vector2, r: float, lift: float, move_w: float, run_w: float, side_w: float) -> void:
	if move_w <= 0.0:
		return
	var u := phase / TAU
	var reach := r * lerpf(STEP_REACH, SIDE_REACH, side_w)
	# Sideways the steps are exaggerated a touch past planted, so the crossing reads.
	var travel := minf(_stride(run_w) * 0.5, reach) * move_w * (1.0 + 0.3 * side_w)
	var pl := _foot(u)
	var pr := _foot(fposmod(u + 0.5, 1.0))
	var ll := lift * maxf(0.0, sin(phase))
	var lr := lift * maxf(0.0, -sin(phase))
	_lo += Vector3(d.x * pl * travel, ll, d.y * pl * travel)
	_ro += Vector3(d.x * pr * travel, lr, d.y * pr * travel)
	# Knees lift the swinging foot forward a touch.
	_lr.x += 0.5 * ll / maxf(0.05, _hip[0])
	_rr.x += 0.5 * lr / maxf(0.05, _hip[1])
	if side_w <= 0.01:
		return
	# Sidestep: feet closer together, and a crossing foot passes in front or behind.
	var narrow := 0.75 * _foot_x * side_w * move_w
	_lo.x += narrow
	_ro.x -= narrow
	var zc := 0.45 * r * move_w  # the crossing foot pokes out in front, so it reads from above
	var right := smoothstep(0.1, 0.6, d.x)
	var left := smoothstep(0.1, 0.6, -d.x)
	if right > 0.0:
		# Moving right the left foot trails: crossed at u = 0.5, apart at u = 0.
		var k := 0.5 - 0.5 * cos(TAU * u)
		var flip := 1.0 if int(_cycles) % 2 == 0 else -0.6
		_lo += Vector3(0, 0.3 * ll, -zc * k * flip) * right
		_ro += Vector3(0, 0, 0.6 * zc * k * flip) * right
	if left > 0.0:
		# Moving left the right foot trails: crossed at u = 0, apart at u = 0.5.
		var k := 0.5 + 0.5 * cos(TAU * u)
		var flip := 1.0 if int(_cycles + 0.5) % 2 == 0 else -0.6
		_ro += Vector3(0, 0.3 * lr, -zc * k * flip) * left
		_lo += Vector3(0, 0, 0.6 * zc * k * flip) * left


## Where a foot is along the travel at cycle point u (0..1), from -0.5 (behind)
## to 0.5 (ahead): swings forward in the first half, planted and sliding back
## evenly in the second.
static func _foot(u: float) -> float:
	if u < 0.5:
		return -0.5 + smoothstep(0.0, 1.0, u * 2.0)
	return 0.5 - (u - 0.5) * 2.0


## Puts the feet where _lo/_ro and _lr/_rr say: a hip pivot both shifts and
## swings (so a short leg reaches), a foot-only pivot just moves.
func _apply_feet(view: Node3D) -> void:
	for i in 2:
		var o := _lo if i == 0 else _ro
		var t := _lr if i == 0 else _rr
		var leg: String = "leg_l" if i == 0 else "leg_r"
		if _rigd.has(leg):
			var hy := float(_hip[i])
			var sw := Vector3(clampf(-0.45 * o.z / hy, -0.9, 0.9), 0, clampf(0.3 * o.x / hy, -0.6, 0.6))
			_rig(view, leg, Vector3(o.x * 0.7, o.y, o.z * 0.55), sw + t)
		else:
			var foot: String = "foot_l" if i == 0 else "foot_r"
			if _rigd.has(foot):
				_rig(view, foot, o, t * 0.5)


## The wind-up's club, lagging the charge for a lazy fighter (wind behind raw).
func _charge_club(view: Node3D, raw: float, wind: float) -> void:
	if raw <= 0.01 or absf(raw - wind) < 0.001:
		return
	var club := view.get_node("Club") as Node3D
	var rest := deg_to_rad(-50.0)
	club.rotation.y = rest + (club.rotation.y - rest) * wind / raw


## Each fighter's own wind-up on top of the shared one, into _fid_* (off, rot, arms) and the feet.
func _charge_style(view: Node3D, w: float, r: float, h: float) -> void:
	_fid_off = Vector3.ZERO
	_fid_rot = Vector3.ZERO
	_fid_al = 0.0
	_fid_ar = 0.0
	match _animal:
		"panda":  # belly out, the bamboo hoisted over a shoulder, a little bounce of glee
			_fid_rot.x += 0.1 * w
			_fid_off.y += 0.02 * absf(sin(clock * 9.0)) * w
			_fid_ar += -0.2 * w
		"bear":  # rears up big and grumpy, heaving
			_fid_rot.x += 0.14 * w
			_fid_off.y += 0.05 * h * w * 0.4
			_fid_al += 0.4 * w
		"rhino":  # paws the ground, head down
			_fid_rot.x += -0.12 * w
			_ro += Vector3(0, 0.05 * maxf(0.0, sin(clock * 11.0)) * w, 0.2 * r * sin(clock * 11.0) * w)
		"elephant":  # a slow, centred breath; the trunk curls up
			_fid_off.y += 0.02 * sin(clock * 3.0) * w
			_rig(view, "trunk", Vector3.ZERO, Vector3(0.9 * w, 0, 0))
		"tiger":  # can't help bouncing as the power builds
			_fid_off.y += 0.05 * absf(sin(clock * 11.0)) * w
			_fid_rot.x += -0.05 * w
		"monkey":  # coils right down, a spring ready to go
			_sink += 0.05 * w
			_fid_rot.x += -0.12 * w
			_fid_rot.z += 0.06 * sin(clock * 7.0) * w
		"crane":  # rises onto one leg, the front knee lifting, wings opening
			_lo += Vector3(0, 0.1 * w, -0.1 * r * w)
			_lr += Vector3(1.0 * w, 0, 0)
			FighterAnim.wings(view, 0.35 * w)
			_fid_rot.x += -0.08 * w
		"kangaroo":  # bounces on his toes like a boxer about to throw
			_fid_off.y += 0.06 * absf(sin(clock * 12.0)) * w
			_fid_rot.y += 0.1 * sin(clock * 6.0) * w
		"rabbit":  # the rock-star knee lift
			_ro += Vector3(0, 0.12 * w, -0.1 * r * w)
			_rr += Vector3(1.0 * w, 0, 0)
			_fid_rot.x += 0.1 * w
		"mouse":  # low and shivering, all nerves
			_sink += 0.04 * w
			_fid_rot.z += 0.03 * sin(clock * 61.0) * (0.4 + w)
			_fid_rot.x += -0.1 * w
		"frog":  # leans back lazily, takes its time
			_fid_rot.x += 0.12 * w
			_fid_rot.z += 0.04 * sin(clock * 2.0)
		"duck":  # an indignant fluff of the wings
			FighterAnim.wings(view, 0.25 * w + 0.1 * absf(sin(clock * 14.0)) * w)
			_fid_rot.x += 0.06 * w


## Each fighter's own follow-through on top of the shared Swing, into _fid_*.
func _swing_style(view: Node3D, lunge: float, after: float, r: float) -> void:
	_fid_off = Vector3.ZERO
	_fid_rot = Vector3.ZERO
	_fid_al = 0.0
	_fid_ar = 0.0
	match _animal:
		"tiger":  # a cocky little hop through the follow-through
			_fid_off.y += 0.12 * sin(PI * after)
		"bear":  # all that weight carries him forward a stumble
			_fid_rot.x += -0.12 * after
			_fid_off.z += -0.1 * r * after
		"crane":  # the long, graceful extension, wings sweeping out
			_fid_al += 0.6 * after
			FighterAnim.wings(view, 0.6 * lunge + 0.3 * after)
			_lo += Vector3(0, 0.1 * after, 0)
			_lr += Vector3(-0.8 * after, 0, 0)
		"frog":  # lets the paddle drag through, lazily
			_fid_rot.x += 0.1 * after
		"mouse":  # snaps straight back to guard
			_fid_rot.x += -0.1 * after
			_fid_off.y -= 0.04 * after
		"monkey":  # spins on through with a skip
			_fid_off.y += 0.08 * sin(PI * after)
			_fid_rot.y += -0.3 * after
		"duck":  # a fussy flap of triumph
			FighterAnim.wings(view, 0.5 * after)
		"rabbit":  # a rock-star lean back on the follow-through
			_fid_rot.x += 0.15 * after
		"kangaroo":  # bounces back into his boxing stance
			_fid_off.y += 0.08 * sin(PI * after)


## A short burst once every period seconds, dur long: 0, rising to 1 and back.
func _burst(period: float, dur: float) -> float:
	var k := fposmod(clock + _fidget_at, period)
	return sin(PI * k / dur) if k < dur else 0.0


## The idle personality of each animal, weighted by w (1 standing still and calm,
## 0 moving, busy or facing an opponent): body offset, body rotation, left arm and
## right arm to add, left in _fid_off, _fid_rot, _fid_al and _fid_ar. Cheap little
## loops and bursts; the burst clock differs per view.
func _fidget(view: Node3D, w: float) -> void:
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
		"duck":  # a fussy shake of the head, a flap, and an impatient tap of the foot
			var e := _burst(4.5, 0.9)
			rot.z += 0.07 * sin(t * 22.0) * e
			FighterAnim.wings(view, 0.25 * e * w)
			var tap := _burst(3.0, 0.8)
			_ro.y += 0.05 * absf(sin(t * 16.0)) * tap * w
	_fid_off = off * w
	_fid_rot = rot * w
	_fid_al = al * w
	_fid_ar = ar * w


func _rig(view: Node3D, part: String, dpos: Vector3, drot: Vector3) -> void:
	if not _rigd.has(part):
		return
	var e: Array = _rigd[part]
	var n := e[0] as Node3D
	var rest: Transform3D = e[1]
	n.transform = Transform3D(Basis.from_euler(drot) * rest.basis, rest.origin + dpos)
	n.visible = true


func _rig_node(part: String) -> Node3D:
	return (_rigd[part] as Array)[0] as Node3D if _rigd.has(part) else null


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
