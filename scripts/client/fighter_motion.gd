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
## Walking plants each foot for real (an IK-lite step cycle): while a foot is
## down it is held still in the world (its spot rides an odometer of the ground
## the fighter actually covers, so remote fighters' noisy velocity cannot make it
## skate), and the leg pivot is re-aimed and stretched from the hip to it; then it
## lifts (toe-off), swings ahead in an arc and lands heel first, half a step past
## its home spot so it passes under the body as the body moves on. The cycle's
## cadence comes from the ground speed and the stride, so stride, speed and
## steps always agree. Steps reach past the body's round outline, so they read
## from the match camera, and the body rides them: weight shift and roll onto the
## planted foot, a dip and squash at each step-down, shoulders and arms
## countering the legs, leaning into speed. Stopping takes a settling step or
## two to bring the feet home; starting dips first.
##
## Fighters face their aim, so they often move sideways or backwards. The gait
## blends by the angle between the travel direction and the facing: a forward
## walk or run, a guarded backpedal (shorter steps, landing toe first), and a
## sneaky crossover sidestep (a grapevine: the trailing foot lands across in
## front of the leading one, then behind it, the hips kept square to the aim).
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
const BACK_STRIDE := 0.7      ## a backpedal's step reach, times the forward one: short careful steps
const SIDE_STRIDE := 0.85     ## a sidestep's step reach, times the forward one
const POSE_FEET := Vector3(0.75, 1.0, 0.8)  ## how much of a pose's foot offset (stance, lunge) shows
const SETTLE_TIME := 0.15     ## seconds of a settling step (stopping, or a foot left behind)
const SETTLE_TOL := 0.12      ## a foot this far from its spot (times the radius) takes a settling step
const STRETCH := Vector2(0.8, 1.45)  ## how far a leg squashes or stretches reaching from hip to foot
const TOE_OFF := 0.6          ## rad the foot tips onto its toe as it leaves the ground
const HEEL_STRIKE := 0.35     ## rad the toe is raised as the foot lands on its heel
const TIP_FREQ := 2.2         ## Hz of the lean spring (into a start, back and then over on a stop)
const TIP_DAMP := 0.4

## Gait per archetype: [walk, run] pairs, blended by ground speed. reach: how far
## ahead of its spot a foot lands (and behind it lifts), times the radius: past
## the body's outline, so steps read from above. duty: the share of a cycle each
## foot is down (above a half both are down between steps; below, a run's flight).
## The stride (metres per cycle, two steps) follows: 2 reach / duty. lift: foot
## lift (times radius). bob: the body's rise between step-downs (m). squash: the
## squash at each step-down. shift: side to side weight shift (times radius) and
## roll: its tilt (rad). lean: forward lean. arm: arm swing (rad). out: arms
## held out at a run. twist: shoulder counter-turn. spread: feet set this much
## wider than built. turn: toes turned out (rad). breath: idle breathing depth and rate (Hz).
const GAITS := {
	"heavy": {"reach": [0.72, 0.8], "duty": [0.62, 0.42], "lift": [0.3, 0.42], "bob": [0.04, 0.08],
		"squash": [0.05, 0.09], "shift": [0.1, 0.08], "roll": [0.09, 0.11], "lean": [0.06, 0.16],
		"arm": [0.5, 0.8], "out": 0.25, "twist": [0.14, 0.12], "spread": 1.2, "turn": 0.1,
		"breath": [0.022, 0.3], "style": "biped"},
	"medium": {"reach": [0.8, 0.9], "duty": [0.6, 0.4], "lift": [0.36, 0.5], "bob": [0.05, 0.1],
		"squash": [0.04, 0.08], "shift": [0.08, 0.06], "roll": [0.06, 0.07], "lean": [0.07, 0.22],
		"arm": [0.6, 1.0], "out": 0.1, "twist": [0.12, 0.12], "spread": 1.15, "turn": 0.05,
		"breath": [0.018, 0.38], "style": "biped"},
	"light": {"reach": [0.85, 0.95], "duty": [0.58, 0.38], "lift": [0.36, 0.5], "bob": [0.06, 0.12],
		"squash": [0.04, 0.08], "shift": [0.07, 0.05], "roll": [0.05, 0.05], "lean": [0.07, 0.2],
		"arm": [0.6, 0.9], "out": 0.05, "twist": [0.1, 0.1], "spread": 1.15, "turn": 0.05,
		"breath": [0.02, 0.5], "style": "biped"},
}

## Animals whose gait differs from their archetype's: only the keys given change.
const ANIMAL_GAITS := {
	"panda": {"roll": [0.15, 0.15], "shift": [0.15, 0.11], "spread": 1.3},  # the roly-poly waddle
	"bear": {"roll": [0.1, 0.12], "shift": [0.12, 0.1], "squash": [0.06, 0.1]},  # a heavy, rolling plod
	"elephant": {"reach": [0.68, 0.75], "squash": [0.07, 0.11], "bob": [0.03, 0.06]},  # slow, stately stomps
	"rhino": {"lean": [0.1, 0.26], "squash": [0.06, 0.1]},  # head down, charging along
	"tiger": {"bob": [0.07, 0.14], "squash": [0.05, 0.1]},  # a springy, cocky strut
	# Roo-Roo bounds on both feet together: a long flight, a squat on landing.
	"kangaroo": {"style": "hop", "duty": [0.4, 0.3], "reach": [1.0, 1.3], "hop": [0.2, 0.45], "lean": [0.1, 0.22]},
	# Lily-Za's lazy hop-steps: a little flight between each step, a squash on every landing.
	"frog": {"style": "skip", "duty": [0.42, 0.3], "reach": [0.75, 0.85], "bob": [0.1, 0.16], "squash": [0.08, 0.12],
		"lean": [0.05, 0.12], "spread": 1.0},
	# Auntie Yaya's waddle: short, quick steps, toes out, rocking side to side.
	"duck": {"style": "waddle", "reach": [0.55, 0.65], "roll": [0.22, 0.2], "shift": [0.16, 0.12],
		"twist": [0.18, 0.16], "turn": 0.4, "lift": [0.3, 0.36], "bob": [0.03, 0.06], "spread": 1.1},
	# Lady Lotus prances: long reaching steps, knees high, toes pointed.
	"crane": {"style": "stalk", "reach": [0.95, 1.1], "lift": [0.85, 1.0], "duty": [0.6, 0.45], "bob": [0.06, 0.1],
		"lean": [0.08, 0.16], "spread": 1.0, "turn": 0.0},
	"monkey": {"style": "knuckle", "lean": [0.12, 0.38], "bob": [0.05, 0.12]},
	# Xiao Shu scurries: tiny, very quick steps, low and leaning in.
	"mouse": {"style": "scamper", "reach": [0.6, 0.7], "duty": [0.55, 0.4], "lean": [0.1, 0.3], "bob": [0.03, 0.06],
		"lift": [0.35, 0.45]},
	# Jade Rabbit bounds along, springing off each foot.
	"rabbit": {"style": "bound", "bob": [0.1, 0.22], "duty": [0.5, 0.32], "reach": [0.9, 1.05]},
	# Princess Sparkle prances: a high-stepping, bouncy trot, knees and forelegs
	# lifted high, her head tossed with every step (her Trait: she walks faster).
	# Numbers from her model's rig json ("prance"); "arm" is doubled because
	# FighterAnim.arms halves a quadruped's foreleg swing, so they lift ~1.1 rad.
	"unicorn": {"style": "prance", "lift": [0.75, 0.9], "bob": [0.1, 0.16], "duty": [0.42, 0.32], "reach": [0.7, 0.85],
		"squash": [0.05, 0.08], "lean": [-0.05, 0.0], "spread": 1.0, "turn": 0.0, "arm": [1.6, 1.8], "out": 0.0,
		"twist": [0.06, 0.05], "roll": [0.03, 0.03], "shift": [0.02, 0.02]},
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
	# Princess Sparkle, diva: on all four hooves, chest up and chin high, forelegs
	# planted (no guard: she has no hands), a vain little toss of the mane.
	"unicorn": {"low": 0.0, "wide": 0.0, "stagger": 0.0, "lean": -0.06, "guard": [0.0, 0.0, 0.0], "club": [0.0, 0.0],
		"bounce": [0.015, 2.2], "sway": 0.04, "tempo": 0.95, "spring": 1.3},
}

var yaw := 0.0
var yaw_vel := 0.0
var speed := 0.0      ## smoothed ground speed, m/s
var speed_vel := 0.0
var flat_speed := 0.0  ## this frame's ground speed, m/s
var dir := Vector2(0, -1)  ## travel direction in the model's frame (y is z), smoothed
var phase := 0.0      ## the gait cycle, advanced by distance
var accel := 0.0      ## the lean into speeding up (a loose spring: a stop tips back, then over)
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
var _r := 0.5  ## the body's radius (meta "r")
var _hip := [0.3, 0.3]  ## height of each leg's hip pivot (for turning a foot offset into a swing)
var _foot_x := 0.2  ## how far each foot stands out from the middle at rest
var _sink := 0.0  ## how far the body crouches this frame (a share of its height, as a squash)
var _fid_off := Vector3.ZERO  ## _fidget's results
var _fid_rot := Vector3.ZERO
var _fid_al := 0.0
var _fid_ar := 0.0
var _odo := Vector3.ZERO  ## the ground covered (an odometer of position, or velocity on a treadmill): planted feet hold still in it
var _u_prev := 0.0  ## the cycle (0..1) before this frame's advance
var _dcyc := 0.0  ## cycles advanced this frame
var _still_t := 9.0  ## seconds stood still (for the start's anticipation dip)
var _moved_t := 0.0  ## seconds on the move (for the stop's settle)
# Planted feet (IK-lite). Per foot (left, right; one for a pair of feet on one pivot):
var _fn: Array[Node3D] = []  ## the pivot
var _fsole: Array[Vector3] = []  ## the sole's middle, in the pivot's frame
var _fhome: Array[Vector3] = []  ## the sole at rest, in the model's frame (feet set a little wider)
var _fhip: Array[Vector3] = []  ## the pivot's rest origin (the hip), in the body's frame
var _fbasis: Array[Basis] = []  ## the pivot's rest turn
var _flen: Array[float] = []  ## rest length hip to sole (0: a foot pivot, not a leg)
var _flimb: Array[bool] = []  ## a long, thin leg up to the hip (it stretches; else a stubby foot under the body, which tilts)
var _fhalf: Array[float] = []  ## half the foot's length (heel and toe pivots for its tilt)
var _fw: Array[Vector3] = []  ## where the foot is, in odometer space (still while planted)
var _ff: Array[Vector3] = []  ## where a swinging foot lifted off
var _fs: Array[float] = []  ## swing progress 0..1, or < 0 while planted
var _fset: Array[bool] = []  ## the swing is a settling step (timed, to its spot)
var _fz: Array[float] = []  ## the sidestep's crossing offset chosen at lift-off
var _fq: Array[float] = []  ## stance progress since landing (0..1 of its time down)
var _fd: Array[Vector3] = []  ## this frame's sole target, in the model's frame
var _fp: Array[float] = []  ## this frame's sole tilt (rad, > 0 toe up)
var _fturn: Array[float] = []  ## this frame's toe-out (rad)
var _feet_ok := false  ## feet planted and tracked (false: re-plant at home next time)
var _anchored := false  ## this frame's feet are world-planted (else posed with the body)
var _cross := 1.0  ## which way the next grapevine crossing goes (front, behind)
var _foff: Array[float] = [0.0, 0.5]  ## each foot's lift-off point in the cycle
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
		_setup_feet(view)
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
		accel_vel = 0.0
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
		_feet_ok = false
		_still_t = 9.0
		_moved_t = 0.0
		_dcyc = 0.0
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
	# Ground covered: the position's own change (smooth for remote fighters too, as
	# they glide between snapshots), or the velocity when the model stands on a
	# treadmill (the gallery). Speed, direction and the cycle all follow it.
	var mv := Vector3(pos.x - _last_pos.x, 0.0, pos.z - _last_pos.z)
	if mv.length_squared() < 1e-10:
		mv = flat * delta
	_odo += mv
	flat_speed = mv.length() / delta
	var old := speed
	speed = maxf(0.0, _damp(speed, flat_speed, speed_vel, SPEED_TIME, delta))
	speed_vel = _dv
	if flat_speed > 0.3:
		var local := mv.rotated(Vector3.UP, -yaw)
		var want := Vector2(local.x, local.z).normalized()
		var to := dir.lerp(want, 1.0 - exp(-14.0 * delta))
		if to.length_squared() > 0.0001:
			dir = to.normalized()
	# The lean into speed: a loose spring after the acceleration, so a hard stop
	# rocks back on the heels and then tips over forward before it settles.
	var want_tip := clampf((speed - old) / delta / 30.0, -0.25, 0.25)
	var tk := pow(TAU * TIP_FREQ, 2.0)
	accel_vel += (-tk * (accel - want_tip) - 2.0 * TIP_DAMP * TAU * TIP_FREQ * accel_vel) * delta
	accel = clampf(accel + accel_vel * delta, -0.3, 0.3)
	var run_w := smoothstep(0.45, 0.95, speed / max_speed)
	# Setting off after standing still: a quick dip first, and the left foot leads.
	if flat_speed > 0.5 and _still_t > 0.2:
		kick(0.7)
		phase = TAU * 0.98
		var off := mv.rotated(Vector3.UP, -yaw)
		dir = Vector2(off.x, off.z).normalized()  # no turning through other directions on the first step
	if speed < 0.2:
		_still_t += delta
		_moved_t = 0.0
	else:
		_still_t = 0.0
		_moved_t += delta
	_u_prev = phase / TAU
	_dcyc = minf(0.9, mv.length() / _stride(run_w))
	phase = fposmod(phase + TAU * _dcyc, TAU)
	_cycles = fposmod(_cycles + _dcyc, 2.0)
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


## Finds the feet: each leg (or foot) pivot, its sole (the middle of the bottom of
## its lowest part), its spot at rest and its hip.
func _setup_feet(view: Node3D) -> void:
	_r = float(view.get_meta("r", 0.5))
	_fn.clear()
	var parts: Array[String] = []
	if String(gait.get("style", "")) == "hop" and _rigd.has("feet"):
		parts = ["feet"]
	else:
		for i in 2:
			var leg: String = "leg_l" if i == 0 else "leg_r"
			var foot: String = "foot_l" if i == 0 else "foot_r"
			if _rigd.has(leg):
				parts.append(leg)
			elif _rigd.has(foot):
				parts.append(foot)
		if parts.size() < 2:
			parts.clear()
			if _rigd.has("feet"):
				parts = ["feet"]
	_foff.assign([0.0] if parts.size() == 1 else [0.0, 0.5])
	var spread := float(gait.get("spread", 1.0))
	for part in parts:
		var e: Array = _rigd[part]
		var n := e[0] as Node3D
		var rest: Transform3D = e[1]
		# The lowest part's bottom middle, in the pivot's frame.
		var lo := INF
		var top := -INF
		var depth := 0.0
		var boxes: Array[AABB] = []
		for m in n.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var to := Transform3D.IDENTITY
			var at: Node = mi
			while at != n and at != null:
				to = (at as Node3D).transform * to
				at = at.get_parent()
			var b := to * mi.get_aabb()
			boxes.append(b)
			lo = minf(lo, b.position.y)
			top = maxf(top, b.end.y)
			depth = maxf(depth, b.size.z)
		var sum := Vector3.ZERO
		var count := 0
		var half := _r * 0.2
		for b in boxes:
			if b.position.y < lo + 0.03:
				sum += b.get_center()
				half = maxf(half, b.size.z * 0.5)
				count += 1
		var sole := Vector3.ZERO if count == 0 else Vector3(sum.x / count, lo, sum.z / count)
		var home := rest * sole
		home.x *= spread
		home.y = maxf(0.0, home.y)
		_fn.append(n)
		_fsole.append(sole)
		_fhome.append(home)
		_fhip.append(rest.origin)
		_fbasis.append(rest.basis)
		_flen.append(maxf(0.05, sole.length()) if part.begins_with("leg") else 0.0)
		_flimb.append(top - lo > 0.6 * absf(sole.y) and top - lo > 1.2 * depth)  # long and thin, like the crane's
		_fhalf.append(minf(half, _r * 0.5))
		_fw.append(home)
		_ff.append(home)
		_fs.append(-1.0)
		_fset.append(false)
		_fz.append(0.0)
		_fq.append(1.0)
		_fd.append(home)
		_fp.append(0.0)
		_fturn.append(0.0)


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
	if b == str(Fighter.State.COMBO):
		return 0.05  # a Combo's hits are quick: snap into each one like a Swing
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


## How far ahead of its spot a foot lands, in metres, for the current direction
## and speed: shorter backwards and sideways, and shorter steps when slow.
func _reach(run_w: float) -> float:
	var side := dir.x * dir.x
	var back := maxf(0.0, dir.y)
	back *= back
	var k := (1.0 - side - back) + SIDE_STRIDE * side + BACK_STRIDE * back
	var slow := lerpf(0.6, 1.0, smoothstep(0.0, 0.45, speed / maxf(0.1, max_speed)))
	return _mix("reach", run_w) * _r * k * slow


## Metres per gait cycle (two steps): a planted foot passes from reach ahead to
## reach behind its spot while the body covers the cycle's duty share of it.
func _stride(run_w: float) -> float:
	return 2.0 * _reach(run_w) / maxf(0.2, _mix("duty", run_w))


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
	var plant := true  # feet planted on the ground (false: knocked off them)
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
		off.y += bounce_amp * b  # on its toes: the feet stay planted, the legs stretch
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

	# The step cycle. u: 0..1 through a cycle (two steps); the left foot lifts at 0
	# and lands at 1 - duty, the right half a cycle later. w: 0 at each step-down,
	# rising to 1 by the next. lead: +1 with the left foot out in front (just
	# landed), -1 the right. weight: +1 with the weight over the left foot.
	var duty := _mix("duty", run_w)
	var u := phase / TAU
	var land := 1.0 - duty
	var w := fposmod(2.0 * (u - land), 1.0)
	var lead := cos(TAU * (u - land))
	var weight := sin(TAU * (u - 1.0 + duty * 0.5 + 0.25))
	var bob := _mix("bob", run_w) * move_w * (1.0 - 0.4 * side_w - 0.3 * back_w)
	var roll := _mix("roll", run_w) * move_w
	var shift := _mix("shift", run_w) * r * move_w * (1.0 - 0.6 * side_w)
	var arm := _mix("arm", run_w) * move_w * (1.0 - 0.75 * busy) * (fwd_w + 0.35 * back_w + 0.3 * side_w)
	var twist_k := _mix("twist", run_w) * move_w * (fwd_w + 0.4 * back_w + 0.2 * side_w)
	var step_sq := _mix("squash", run_w) * move_w * _spring
	match style:
		"hop":
			# Bounds on both feet together: a squat on landing, stretched long in the air,
			# tipping forward into each bound and back for the landing.
			var hop := _mix("hop", run_w) * move_w * (1.0 - 0.35 * side_w)
			var sq := 0.0
			if u < land:
				var k := sin(PI * u / land)
				off.y += hop * k
				rot.x += 0.25 * cos(PI * u / land) * move_w * -d.y
				rot.z += -0.15 * k * move_w * d.x
				sq = -0.1 * k * move_w
			else:
				sq = (0.12 + step_sq) * sin(PI * (u - land) / duty) * move_w
			scl *= Vector3(1.0 + 0.5 * sq, 1.0 - sq, 1.0 + 0.5 * sq)
			arm_l += 0.5 * move_w * sin(PI * minf(u / land, 1.0))
			arm_r += 0.5 * move_w * sin(PI * minf(u / land, 1.0))
		_:
			# Weight rides over the planted foot: lowest just after each step-down (with a
			# squash), highest as the other foot swings past (or in a run's flight), and
			# side to side over whichever foot is down.
			var rise := 0.5 - 0.5 * cos(TAU * (w - 0.15))
			if style == "bound" or style == "skip" or style == "prance":
				rise = pow(rise, 0.6)  # springs up off each foot
			off.y += bob * rise
			var sq := step_sq * (sin(PI * w / 0.3) if w < 0.3 else 0.0)
			scl *= Vector3(1.0 + 0.6 * sq, 1.0 - sq, 1.0 + 0.6 * sq)
			rot.z += roll * weight
			off.x += -shift * weight
			rot.y += twist_k * lead  # shoulders counter the legs
			arm_l += -arm * lead
			arm_r += arm * lead
			out += float(gait.get("out", 0.0)) * run_w * move_w * fwd_w
			if style == "knuckle":
				# A bounding knuckle-run: both long arms reach forward and plant together.
				var gallop := 0.55 + 0.6 * cos(TAU * w)
				arm_l += lerpf(0.0, gallop + arm * lead, run_w * fwd_w) * move_w
				arm_r += lerpf(0.0, gallop - arm * lead, run_w * fwd_w) * move_w
			elif style == "stalk":
				# Lady Lotus prances: the body glides on and back over each long step,
				# chest up, wings lifting a little with every stride.
				off.z += -0.07 * cos(TAU * w) * move_w * fwd_w
				rot.x += 0.05 * move_w - 0.06 * rise * move_w
				FighterAnim.wings(view, (0.18 * run_w + 0.12 * side_w + 0.1 * rise) * move_w)
			elif style == "waddle":
				FighterAnim.wings(view, (0.12 + 0.15 * run_w) * move_w + 0.08 * absf(weight) * move_w)
			elif style == "prance":
				# Forelegs flicked high in turn, chest up, the horn tossed on each step.
				arm_l += 0.6 * maxf(0.0, lead) * move_w
				arm_r += 0.6 * maxf(0.0, -lead) * move_w
				# Chest up, chin tossed on each step (her head has no pivot: the Body pitches).
				rot.x += (0.06 - 0.08 * rise) * move_w
			elif style == "scamper":
				var tail := _rig_node("tail")
				if tail != null:
					tail.rotation.x += 0.8 * move_w
	# Trunk swings with the stride.
	if move_w > 0.0:
		_rig(view, "trunk", Vector3.ZERO, Vector3(0.14 * lead, 0, 0.14 * weight) * move_w)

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
	# The feet: planted in the world and stepping (placed in finish(), once the body's
	# squash is known), or, when knocked about, posed with the body.
	_anchored = plant and not _fn.is_empty()
	if _anchored:
		_step_feet(state, move_w, run_w, side_w, back_w)
	else:
		_feet_ok = false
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


## Steps the feet (into _fd, _fp and _fturn, the model's frame). A planted foot
## holds still on the ground (in odometer space). At its point in the cycle it
## lifts, toe last, swings in an arc and lands heel first reach ahead of its
## spot, so it passes back under the body while planted: the cycle advances by
## the ground covered, so the landing comes as the stride says. Sideways, the
## trailing foot lands across the leading one, in front and then behind (the
## grapevine). Standing, a foot left away from its spot takes a quick settling step.
func _step_feet(state: int, move_w: float, run_w: float, side_w: float, back_w: float) -> void:
	var n := _fn.size()
	var rb := Basis(Vector3.UP, yaw)
	var inv := rb.transposed()
	if not _feet_ok:
		for i in n:
			_fw[i] = _odo + rb * _fhome[i]
			_fs[i] = -1.0
			_fq[i] = 1.0
		_feet_ok = true
	var style := String(gait.get("style", "biped"))
	var duty := _mix("duty", run_w)
	var reach := _reach(run_w)
	var lift := _mix("lift", run_w) * _r * maxf(move_w, 0.5)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var moving := _dcyc > 0.0 and flat_speed > 0.15 and (state == Fighter.State.NORMAL or state == Fighter.State.CHARGING
		or state == Fighter.State.PARRY)
	var settle_ok := state == Fighter.State.NORMAL or state == Fighter.State.CHARGING
	var narrow := 1.0 - 0.55 * side_w * move_w  # sidestepping, the feet draw in so they can cross
	var cross := smoothstep(0.1, 0.6, absf(dir.x)) * move_w
	var trail := 0 if dir.x > 0.0 else 1  # moving right, the left foot trails
	var swinging := false
	for i in n:
		if _fs[i] >= 0.0:
			swinging = true
	# Lift-off at each foot's point in the cycle.
	for i in n:
		if moving and _fs[i] < 0.0 and fposmod(_foff[i] - _u_prev - 1e-6, 1.0) < _dcyc:
			_lift_off(i, false)
			swinging = true
			_fz[i] = 0.0
			if n == 2 and cross > 0.0:
				if i == trail:
					_cross = -_cross
					_fz[i] = -0.5 * _r * _cross * cross
				else:
					_fz[i] = 0.3 * _r * _cross * cross
	# A planted foot far from its spot: standing still, a settling step brings it home
	# (one foot at a time); stretched out of reach (sliding on ice, a lunge), at once.
	var worst := -1
	var far := SETTLE_TOL * _r
	for i in n:
		if _fs[i] >= 0.0:
			continue
		var at := inv * (_fw[i] - _odo) - _fhome[i] * Vector3(narrow, 1.0, 1.0)
		var dev := Vector2(at.x, at.z).length()
		if dev > 2.4 * _r:
			_lift_off(i, true)
			swinging = true
		elif not moving and settle_ok and not swinging and speed < 0.3 and dev > far:
			far = dev
			worst = i
	if worst >= 0:
		_lift_off(worst, true)
	var turn := float(gait.get("turn", 0.0))
	var hop := style == "hop"
	for i in n:
		var home := _fhome[i] * Vector3(narrow, 1.0, 1.0)
		var h := 0.0
		var pitch := 0.0
		if _fs[i] >= 0.0:
			var settle := _fset[i]
			var aim := home + Vector3(0.0, 0.0, _fz[i])
			if not settle:
				aim += d3 * reach
			var rate := dt / (SETTLE_TIME * clampf(_tempo, 0.7, 1.3)) if settle \
				else maxf(_dcyc / maxf(0.1, 1.0 - duty), dt / 0.3)  # never left hanging when the body stops
			var sp := minf(1.0, _fs[i] + rate)
			_fs[i] = sp
			var e := sp * sp * (3.0 - 2.0 * sp)
			_fw[i] = _ff[i].lerp(_odo + rb * aim, e)
			var arc := sin(PI * pow(sp, 0.75))  # the knee comes up early, the foot reaches down to land
			h = arc * (lift * (0.45 if settle else 1.0))
			if hop:
				pitch = -0.5 * arc
			elif style == "stalk":
				pitch = -0.75 * arc + HEEL_STRIKE * 0.5 * smoothstep(0.8, 1.0, sp)  # toes pointed, a dancer's step
			else:
				pitch = -TOE_OFF * (1.0 - smoothstep(0.0, 0.4, sp)) + HEEL_STRIKE * smoothstep(0.5, 1.0, sp)
			if settle:
				pitch *= 0.4
			if sp >= 1.0:
				_fs[i] = -1.0
				_fq[i] = 0.0
				if settle and not hop:
					kick(0.3)  # a little settle onto the foot
		else:
			_fq[i] = minf(1.0, _fq[i] + _dcyc / maxf(0.2, duty))
			var q := _fq[i]
			pitch = (HEEL_STRIKE * (1.0 - smoothstep(0.0, 0.3, q)) - TOE_OFF * 0.6 * smoothstep(0.7, 1.0, q)) * move_w
		# Backwards a foot lands toe first and lifts heel last; sideways it stays flat.
		pitch *= (1.0 - 2.0 * back_w) * (1.0 - 0.8 * side_w)
		var pose := _lo if i == 0 else _ro
		if n == 1:
			pose = (_lo + _ro) * 0.5
		_fd[i] = inv * (_fw[i] - _odo) + Vector3(0.0, h, 0.0) + pose * POSE_FEET
		_fp[i] = pitch
		_fturn[i] = (turn if i == 0 else -turn) if n == 2 else 0.0


func _lift_off(i: int, settle: bool) -> void:
	_fs[i] = 0.0
	_fset[i] = settle
	_ff[i] = _fw[i]
	if settle:
		_fz[i] = 0.0


## Places each leg so its sole lands on _fd (the model's frame) whatever the body
## does: the leg is aimed from its hip (as the body now holds it) to the foot and
## stretched or squashed to reach, the sole tipped on its toe or heel (_fp) and
## turned out (_fturn), then turned about the hip by the pose's extra turn
## (_lr, _rr). body_t: the Body's final transform.
func _place_feet(body_t: Transform3D) -> void:
	var inv := body_t.affine_inverse()
	for i in _fn.size():
		var n := _fn[i]
		var sole := _fsole[i]
		var d := _fd[i]
		var hip := body_t * _fhip[i]
		var r0 := _fbasis[i]
		var v := r0
		if _flen[i] > 0.0:
			# Aim the leg (sole to hip) from where it hangs at rest to where it must go.
			var a0 := (-sole).normalized()
			var to := hip - d
			var k := clampf(to.length() / _flen[i], STRETCH.x, STRETCH.y)
			var s := Basis(Vector3(1, 0, 0) + a0 * a0.x * (k - 1.0), Vector3(0, 1, 0) + a0 * a0.y * (k - 1.0),
				Vector3(0, 0, 1) + a0 * a0.z * (k - 1.0))
			var hang := (r0 * a0).normalized()
			if not _flimb[i]:
				# A foot hanging under a round body: it tilts after the step, it doesn't stretch.
				if to.length_squared() > 0.0001:
					v = Basis(Quaternion.IDENTITY.slerp(Quaternion(hang, to.normalized()), 0.45)) * r0
			elif to.length_squared() > 0.0001:
				v = Basis(Quaternion(hang, to.normalized())) * r0 * s
			else:
				v = r0 * s
		if absf(_fturn[i]) > 0.001:
			v = Basis(Vector3.UP, _fturn[i]) * v
		var x := Transform3D(v, d - v * sole)
		if absf(_fp[i]) > 0.001:
			# Tip about the toe (lifting off) or the heel (landing).
			var c := d + Vector3(0.0, 0.0, -_fhalf[i] if _fp[i] < 0.0 else _fhalf[i])
			var tip := Basis(Vector3.RIGHT, _fp[i])
			x = Transform3D(tip, c - tip * c) * x
		var t := _lr if i == 0 else _rr
		if _fn.size() == 1:
			t = (_lr + _rr) * 0.5
		if t.length_squared() > 0.000001:
			var pivot := hip if _flen[i] > 0.0 else x.origin
			var turn := Basis.from_euler(t)
			x = Transform3D(turn, pivot - turn * pivot) * x
		n.transform = inv * x
		n.visible = true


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
	if _walked and _anchored:
		_place_feet(body.transform)
	elif not _walked:
		_feet_ok = false  # a whole-body move has the legs: plant afresh after it
	# Secondary motion: tails, ears and ribbons trail the body's moves and bounce with
	# its steps; the club lags a little behind turns and starts.
	var move := smoothstep(0.05, 0.4, speed / maxf(0.1, max_speed)) if _walked else 0.0
	var bounce := cos(TAU * fposmod(2.0 * (phase / TAU - 1.0 + _mix("duty", 0.5)), 1.0)) * move  # a jolt at each step-down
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
