class_name InputFrame
extends RefCounted
## What one player is doing during one tick. Buttons are "held" flags; presses
## and releases are worked out by the fighter, so a repeated or replayed frame
## never fires the same action twice.

var seq: int = 0
var move: Vector2 = Vector2.ZERO  ## x = world x, y = world z
var aim: Vector2 = Vector2.ZERO   ## direction on the ground; zero = keep facing
## How far from the fighter the aim points (the mouse on the ground), in m;
## 0 = not known (a stick or a bot). The Hair Clone's decoy pokes at that spot.
var aim_dist: float = 0.0
var swing: bool = false
var dodge: bool = false
var parry: bool = false
var signature: bool = false
## Its player has left the Match (MatchSim eliminates the fighter). Only the
## host sets it, for a player who disconnected (ADR 0011).
var quit: bool = false
var dummy_parry: bool = false
var sprint: bool = false
## Gongball's dribble button (right click there): a press opens a timed trap,
## holding it dribbles a slow ball at the feet. Nothing in other modes.
var dribble: bool = false

const AIM_STEPS := 4096  ## aim directions a packed frame tells apart
const MOVE_STEPS := 127  ## stick steps either side of centre, per axis
const NEUTRAL := 0  ## the packed idle frame: no stick, no aim, no buttons
const QUIT_BIT := 16  ## pack()'s bit for `quit`
const DUMMY_PARRY_BIT := 64
const SPRINT_BIT := 128
const DRIBBLE_BIT := 1 << 44  ## pack()'s bit for `dribble`, above the aim distance
const AIM_DIST_STEP := 0.2  ## m per step of the packed aim distance
const AIM_DIST_STEPS := 255  ## the farthest packed aim distance, in steps (51 m)


func to_array() -> Array:
	var buttons := int(swing) | (int(dodge) << 1) | (int(parry) << 2) | (int(signature) << 3) | (SPRINT_BIT if sprint else 0) \
		| (DRIBBLE_BIT if dribble else 0)
	return [seq, move.x, move.y, aim.x, aim.y, buttons, aim_dist]


## The frame as one int, as rollback stores and sends it (ADR 0011): buttons in
## bits 0-4, "has aim" in bit 5, the stick in bits 8-23 (a signed byte per
## axis), the aim's angle in bits 24-35, its distance in bits 36-43 (in
## AIM_DIST_STEPs, 0 = not known) and Gongball's dribble button in bit 44. 0 is the idle frame (NEUTRAL). Every peer simulates the unpacked frame, so
## a frame's packed value is what decides the simulation.
func pack() -> int:
	var buttons := int(swing) | (int(dodge) << 1) | (int(parry) << 2) | (int(signature) << 3) | (int(quit) << 4)
	if dummy_parry:
		buttons |= DUMMY_PARRY_BIT
	if sprint:
		buttons |= SPRINT_BIT
	if dribble:
		buttons |= DRIBBLE_BIT
	var mv := move.limit_length(1.0)
	var mx := clampi(roundi(mv.x * MOVE_STEPS), -MOVE_STEPS, MOVE_STEPS)
	var my := clampi(roundi(mv.y * MOVE_STEPS), -MOVE_STEPS, MOVE_STEPS)
	# Rounding may push a full stick a hair past 1: pull the longer axis in.
	while mx * mx + my * my > MOVE_STEPS * MOVE_STEPS:
		if absi(mx) >= absi(my):
			mx -= signi(mx)
		else:
			my -= signi(my)
	var v := buttons | ((mx & 0xFF) << 8) | ((my & 0xFF) << 16)
	if aim.length_squared() > 0.0001:
		var turn := fposmod(aim.angle() / TAU, 1.0)
		v |= (1 << 5) | ((roundi(turn * AIM_STEPS) % AIM_STEPS) << 24)
		v |= clampi(roundi(aim_dist / AIM_DIST_STEP), 0, AIM_DIST_STEPS) << 36
	return v


## The frame a packed int stands for (see pack). Any int gives a valid frame,
## so a peer's packets need no other check.
static func unpack(v: int) -> InputFrame:
	var f := InputFrame.new()
	f.swing = v & 1 != 0
	f.dodge = v & 2 != 0
	f.parry = v & 4 != 0
	f.signature = v & 8 != 0
	f.quit = v & 16 != 0
	f.dummy_parry = v & DUMMY_PARRY_BIT != 0
	f.sprint = v & SPRINT_BIT != 0
	f.dribble = v & DRIBBLE_BIT != 0
	var mx := _signed_byte((v >> 8) & 0xFF)
	var my := _signed_byte((v >> 16) & 0xFF)
	f.move = Vector2(float(mx), float(my)) / MOVE_STEPS
	if mx * mx + my * my > MOVE_STEPS * MOVE_STEPS:
		f.move = f.move.normalized()  # only from a hand-made int: pack() never gives one
	if v & 32 != 0:
		f.aim = Vector2.from_angle(float((v >> 24) & (AIM_STEPS - 1)) * TAU / AIM_STEPS)
		f.aim_dist = float((v >> 36) & AIM_DIST_STEPS) * AIM_DIST_STEP
	return f


static func _signed_byte(b: int) -> int:
	return maxi(b - 256 if b > 127 else b, -MOVE_STEPS)


## The frame as every peer will simulate it: packed and unpacked again.
func quantized() -> InputFrame:
	var q := unpack(pack())
	q.seq = seq
	return q


static func from_array(a: Array) -> InputFrame:
	if a.size() < 6:
		return null
	var f := InputFrame.new()
	f.seq = int(a[0])
	f.move = Vector2(float(a[1]), float(a[2])).limit_length(1.0)
	var aim_raw := Vector2(float(a[3]), float(a[4]))
	f.aim = aim_raw.normalized() if aim_raw.length_squared() > 0.0001 else Vector2.ZERO
	var buttons := int(a[5])
	f.swing = buttons & 1 != 0
	f.dodge = buttons & 2 != 0
	f.parry = buttons & 4 != 0
	f.signature = buttons & 8 != 0
	f.sprint = buttons & SPRINT_BIT != 0
	f.dribble = buttons & DRIBBLE_BIT != 0
	if a.size() > 6:
		f.aim_dist = clampf(float(a[6]), 0.0, AIM_DIST_STEPS * AIM_DIST_STEP)
	return f
