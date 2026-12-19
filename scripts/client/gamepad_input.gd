class_name GamepadInput
extends RefCounted
## A gamepad's side of a Match: turns its sticks and buttons into the same
## InputFrame the keyboard and mouse make (client.gd pushes it through
## Net.push_input, so the simulation never knows which device it came from),
## and rumbles it on hits. Client only.
##
## Left stick moves, right stick aims. The camera looks down the Arena's z
## axis, so a stick's (x, y) is the ground's (x, z) as it is. With the right
## stick idle the aim falls back (fallback_aim): the fighter faces the way it
## moves, and with aim assist on it turns to an opponent that is close and
## roughly ahead (any side when standing still), so a Swing thrown with the
## left stick alone still lands.

const STICK_OUTER := 0.95  ## a stick pushed this far counts as all the way (worn sticks never reach 1)
const RESPONSE_POWER := 2.0  ## "stick response" 1 raises the stick's travel to the power 1 + this
const ASSIST_RANGE := 7.0  ## aim assist looks for opponents this near (m)
const ASSIST_CONE := deg_to_rad(55.0)  ## and, while moving, this far either side of the move direction
const MOVING := 0.2  ## a shaped move stick past this is "moving" for the fallback aim

## A hit's rumble: [weak motor, strong motor, seconds].
const RUMBLE_HIT_GIVEN := [0.35, 0.0, 0.1]
const RUMBLE_HIT_TAKEN := [0.3, 0.6, 0.18]
const RUMBLE_PARRY := [0.6, 0.3, 0.15]
const RUMBLE_SMASH_GIVEN := [0.7, 0.8, 0.3]
const RUMBLE_SMASH_TAKEN := [1.0, 1.0, 0.45]
const RUMBLE_RING_OUT := [0.4, 0.9, 0.35]


## A raw stick as the game reads it: nothing inside the deadzone, then 0..1
## from the deadzone's edge to the rim, softened near the centre by
## `response` (0 linear .. 1 very soft). Direction is kept.
static func shape_stick(raw: Vector2, deadzone: float, response: float = 0.0) -> Vector2:
	var length := raw.length()
	deadzone = clampf(deadzone, 0.0, STICK_OUTER - 0.05)
	if length <= deadzone or length <= 0.0:
		return Vector2.ZERO
	var t := clampf((length - deadzone) / (STICK_OUTER - deadzone), 0.0, 1.0)
	t = pow(t, 1.0 + RESPONSE_POWER * clampf(response, 0.0, 1.0))
	return raw / length * t


## The aim when the right stick is idle. move: the shaped move stick. own and
## targets: ground positions (x, z) of the fighter and of the opponents it can
## see. Returns a unit direction, or zero for "keep facing".
static func fallback_aim(move: Vector2, own: Vector2, targets: Array[Vector2], assist: bool) -> Vector2:
	var moving := move.length() > MOVING
	var ahead := move.normalized() if moving else Vector2.ZERO
	if not assist:
		return ahead
	var best := Vector2.ZERO
	var best_score := INF
	for at in targets:
		var to := at - own
		var dist := to.length()
		if dist > ASSIST_RANGE or dist < 0.05:
			continue
		var score := dist
		if moving:
			var off := absf(ahead.angle_to(to))
			if off > ASSIST_CONE:
				continue
			score = dist * (1.0 + off)  # the nearer one, and the one more squarely ahead
		if score < best_score:
			best_score = score
			best = to / dist
	return best if best_score < INF else ahead


## Fills an InputFrame from a gamepad's state. left and right: the raw sticks.
## held: action -> bool for "swing", "dodge", "parry", "dribble" and "signature". own and
## targets: as fallback_aim.
static func fill(f: InputFrame, left: Vector2, right: Vector2, held: Dictionary, settings: GameSettings,
		own: Vector2 = Vector2.ZERO, targets: Array[Vector2] = []) -> void:
	f.move = shape_stick(left, settings.stick_deadzone(), settings.stick_response()).limit_length(1.0)
	var aim := shape_stick(right, settings.aim_deadzone())
	if aim != Vector2.ZERO:
		f.aim = aim.normalized()
	else:
		f.aim = fallback_aim(f.move, own, targets, settings.aim_assist_on())
	f.swing = bool(held.get("swing", false))
	f.dodge = bool(held.get("dodge", false))
	f.parry = bool(held.get("parry", false))
	f.dribble = bool(held.get("dribble", false))
	f.signature = bool(held.get("signature", false))
	f.sprint = bool(held.get("sprint", false))


## Reads gamepad `pad` now and fills the frame from it. gongball: the dribble
## button is live, taking over the bindings it shares with Parry.
static func read(f: InputFrame, pad: int, settings: GameSettings, own: Vector2, targets: Array[Vector2],
		gongball := false) -> void:
	var left := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
	var right := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	var held := {}
	for action: String in ["swing", "dodge", "signature", "sprint"]:
		held[action] = settings.bindings.held(InputBindings.Device.GAMEPAD, action, pad)
	held.merge(settings.bindings.held_split(InputBindings.Device.GAMEPAD, gongball, pad))
	fill(f, left, right, held, settings, own, targets)


## The rumble one Round event gives the local player: [weak, strong, seconds],
## or [] for none. Only what happens to, or is done by, fighter my_id.
static func rumble_for(ev: Dictionary, my_id: int) -> Array:
	var by := int(ev.get("by", -1))
	var to := int(ev.get("to", -1))
	match String(ev.get("t", "")):
		"hit":
			if bool(ev.get("smash", false)):
				if to == my_id:
					return RUMBLE_SMASH_TAKEN
				if by == my_id:
					return RUMBLE_SMASH_GIVEN
			if to == my_id:
				return RUMBLE_HIT_TAKEN
			if by == my_id:
				return RUMBLE_HIT_GIVEN
		"parry":
			if bool(ev.get("smash", false)) and to == my_id:
				return RUMBLE_SMASH_TAKEN
			if bool(ev.get("smash", false)) and by == my_id:
				return RUMBLE_SMASH_GIVEN
			if by == my_id or to == my_id:
				return RUMBLE_PARRY
		"prop_parry":
			if by == my_id:
				return RUMBLE_PARRY
		"boar_hit", "ai_shot_hit", "ai_sweep_hit", "boar_ring_hit", "boar_mud_hit":
			# A Boss's Smash, its charge or a Lock-on shot (not every glyph).
			if int(ev.get("id", -1)) == my_id:
				if bool(ev.get("smash", false)):
					return RUMBLE_SMASH_TAKEN
				if String(ev["t"]) in ["boar_hit", "boar_ring_hit"] or int(ev.get("k", 0)) == AiBoss.Shot.LOCK:
					return RUMBLE_HIT_TAKEN
		"ringout":
			if int(ev.get("id", -1)) == my_id:
				return RUMBLE_RING_OUT
	return []


## Rumbles the gamepad in use for a Round event, if the player is on a
## gamepad and has rumble on.
static func rumble_event(ev: Dictionary, my_id: int) -> void:
	if not InputPrompts.gamepad or not GameSettings.current().rumble_on():
		return
	var r := rumble_for(ev, my_id)
	if not r.is_empty():
		Input.start_joy_vibration(InputPrompts.pad_id, float(r[0]), float(r[1]), float(r[2]))
