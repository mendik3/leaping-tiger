class_name InputBindings
extends RefCounted
## The player's bindings: which keys and mouse buttons, and which gamepad
## buttons and triggers, do each action in a Match. Two devices (keyboard and
## mouse; gamepad), each action with up to SLOTS bindings. GameSettings owns
## the shared one and keeps it in the settings file (sections "keys" and
## "pad"). Client only: what reaches the simulation is still an InputFrame.
##
## A binding is a short string: "k:<physical keycode>", "m:<mouse button>",
## "b:<pad button>" or "a:<pad axis>" (a trigger pulled past TRIGGER_ON).
## "" is an empty slot. On a gamepad the sticks are not bindings: the left one
## moves and the right one aims (GamepadInput).
##
## One binding does one action per device: assign() reports the action that
## already has it (a conflict) unless told to take it over. "pause" (the match
## menu) always keeps at least one binding on each device, so nobody is locked
## out of the menu.

signal changed

enum Device { KEYBOARD, GAMEPAD }

const SLOTS := 2
const NONE := ""
const SECTIONS: Array[String] = ["keys", "pad"]
const TRIGGER_ON := 0.5  ## how far a trigger is pulled to count as held

## Every action of the keyboard and mouse, in the order the Controls tab lists them.
const KEYBOARD_ACTIONS: Array[String] = ["move_up", "move_down", "move_left", "move_right", "swing", "dodge",
	"parry", "dribble", "signature", "sprint", "pause"]
## The gamepad's (its sticks move and aim).
const GAMEPAD_ACTIONS: Array[String] = ["swing", "dodge", "parry", "dribble", "signature", "sprint", "pause"]
## "dribble" is Gongball's trap and dribble button, used only there, so it may
## share a binding with Parry (right click by default): in Gongball a binding
## both have is the dribble button's alone (held_split), elsewhere Parry's.
const TITLES := {
	"move_up": "Move up",
	"move_down": "Move down",
	"move_left": "Move left",
	"move_right": "Move right",
	"swing": "Swing",
	"dodge": "Dodge",
	"parry": "Parry",
	"dribble": "Trap / dribble (Gongball)",
	"signature": "Signature",
	"sprint": "Sprint",
	"pause": "Match menu",
}
## Mouse buttons that can be bound (not the wheel).
const MOUSE_BUTTONS: Array[int] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
	MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
## Pad axes that can be bound: the triggers.
const PAD_AXES: Array[int] = [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]

## Pad button names by the controller's family (InputPrompts picks one from
## the pad's name). Godot's button indices are positions (A is the bottom
## face button), so a Nintendo pad's bottom button reads "B".
const PAD_NAMES := {
	"xbox": {
		JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_BACK: "View", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Menu",
		JOY_BUTTON_LEFT_STICK: "LS", JOY_BUTTON_RIGHT_STICK: "RS",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	},
	"playstation": {
		JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
		JOY_BUTTON_BACK: "Share", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_START: "Options",
		JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
		JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
		JOY_BUTTON_MISC1: "Mic", JOY_BUTTON_TOUCHPAD: "Touchpad",
	},
	"nintendo": {
		JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X",
		JOY_BUTTON_BACK: "−", JOY_BUTTON_GUIDE: "Home", JOY_BUTTON_START: "+",
		JOY_BUTTON_LEFT_STICK: "LS", JOY_BUTTON_RIGHT_STICK: "RS",
		JOY_BUTTON_LEFT_SHOULDER: "L", JOY_BUTTON_RIGHT_SHOULDER: "R",
		JOY_BUTTON_MISC1: "Capture",
	},
}
const PAD_AXIS_NAMES := {
	"xbox": {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"},
	"playstation": {JOY_AXIS_TRIGGER_LEFT: "L2", JOY_AXIS_TRIGGER_RIGHT: "R2"},
	"nintendo": {JOY_AXIS_TRIGGER_LEFT: "ZL", JOY_AXIS_TRIGGER_RIGHT: "ZR"},
}
const PAD_DPAD := {JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right"}

## device -> action -> Array[String] of SLOTS bindings
var _map: Array[Dictionary] = [{}, {}]


func _init() -> void:
	for device: int in [Device.KEYBOARD, Device.GAMEPAD]:
		_map[device] = defaults(device)


# --- Making and reading bindings ---------------------------------------------

static func key(physical_keycode: int) -> String:
	return "k:%d" % physical_keycode


static func mouse(button: int) -> String:
	return "m:%d" % button


static func pad_button(button: int) -> String:
	return "b:%d" % button


static func pad_axis(axis: int) -> String:
	return "a:%d" % axis


static func kind_of(binding: String) -> String:
	return binding.get_slice(":", 0) if binding.contains(":") else ""


static func code_of(binding: String) -> int:
	return int(binding.get_slice(":", 1)) if binding.contains(":") else -1


## Whether a binding string is one this device can hold ("" is: an empty slot).
static func valid(device: int, binding: String) -> bool:
	if binding == NONE:
		return true
	var code_text := binding.get_slice(":", 1)
	if binding.count(":") != 1 or not code_text.is_valid_int():
		return false
	var code := int(code_text)
	match kind_of(binding):
		"k":
			return device == Device.KEYBOARD and code > 0
		"m":
			return device == Device.KEYBOARD and MOUSE_BUTTONS.has(code)
		"b":
			return device == Device.GAMEPAD and code >= 0 and code < JOY_BUTTON_SDL_MAX
		"a":
			return device == Device.GAMEPAD and PAD_AXES.has(code)
	return false


static func actions(device: int) -> Array[String]:
	return GAMEPAD_ACTIONS if device == Device.GAMEPAD else KEYBOARD_ACTIONS


static func title(action: String) -> String:
	return String(TITLES.get(action, action.capitalize()))


## The bindings a fresh install has.
static func defaults(device: int) -> Dictionary:
	if device == Device.GAMEPAD:
		return {
			"swing": [pad_axis(JOY_AXIS_TRIGGER_RIGHT), pad_button(JOY_BUTTON_X)],
			"dodge": [pad_button(JOY_BUTTON_A), pad_button(JOY_BUTTON_LEFT_SHOULDER)],
			"parry": [pad_axis(JOY_AXIS_TRIGGER_LEFT), pad_button(JOY_BUTTON_B)],
			"dribble": [pad_axis(JOY_AXIS_TRIGGER_LEFT), NONE],
			"signature": [pad_button(JOY_BUTTON_RIGHT_SHOULDER), pad_button(JOY_BUTTON_Y)],
			"sprint": [pad_button(JOY_BUTTON_LEFT_STICK), NONE],
			"pause": [pad_button(JOY_BUTTON_START), NONE],
		}
	return {
		"move_up": [key(KEY_W), key(KEY_UP)],
		"move_down": [key(KEY_S), key(KEY_DOWN)],
		"move_left": [key(KEY_A), key(KEY_LEFT)],
		"move_right": [key(KEY_D), key(KEY_RIGHT)],
		"swing": [mouse(MOUSE_BUTTON_LEFT), NONE],
		"dodge": [key(KEY_SPACE), NONE],
		"parry": [key(KEY_CTRL), mouse(MOUSE_BUTTON_RIGHT)],
		"dribble": [mouse(MOUSE_BUTTON_RIGHT), NONE],
		"signature": [key(KEY_E), key(KEY_Q)],
		"sprint": [key(KEY_SHIFT), NONE],
		"pause": [key(KEY_ESCAPE), NONE],
	}


## The binding an input event would make on this device, or "" if it is not
## one that can be bound (a release, a key repeat, the mouse wheel, a stick).
static func from_event(device: int, event: InputEvent) -> String:
	if device == Device.KEYBOARD:
		var k := event as InputEventKey
		if k != null and k.pressed and not k.echo:
			var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
			return key(code) if code != KEY_NONE else NONE
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and MOUSE_BUTTONS.has(mb.button_index):
			return mouse(mb.button_index)
		return NONE
	var jb := event as InputEventJoypadButton
	if jb != null and jb.pressed:
		return pad_button(jb.button_index)
	var jm := event as InputEventJoypadMotion
	if jm != null and PAD_AXES.has(jm.axis) and jm.axis_value > TRIGGER_ON:
		return pad_axis(jm.axis)
	return NONE


## An input event that this binding answers to (for the InputMap), or null.
static func to_event(binding: String) -> InputEvent:
	var code := code_of(binding)
	match kind_of(binding):
		"k":
			var k := InputEventKey.new()
			k.physical_keycode = code as Key
			return k
		"m":
			var mb := InputEventMouseButton.new()
			mb.button_index = code as MouseButton
			return mb
		"b":
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = code as JoyButton
			return jb
		"a":
			var jm := InputEventJoypadMotion.new()
			jm.device = -1
			jm.axis = code as JoyAxis
			jm.axis_value = 1.0
			return jm
	return null


## How a binding reads on screen: "W", "Space", "Left mouse", "A", "RT".
## pad_style: "xbox", "playstation" or "nintendo" (InputPrompts.pad_style).
static func label(binding: String, pad_style: String = "xbox") -> String:
	var code := code_of(binding)
	match kind_of(binding):
		"k":
			return _key_label(code)
		"m":
			match code:
				MOUSE_BUTTON_LEFT:
					return "Left mouse"
				MOUSE_BUTTON_RIGHT:
					return "Right mouse"
				MOUSE_BUTTON_MIDDLE:
					return "Middle mouse"
				MOUSE_BUTTON_XBUTTON1:
					return "Mouse 4"
				MOUSE_BUTTON_XBUTTON2:
					return "Mouse 5"
			return "Mouse %d" % code
		"b":
			if PAD_DPAD.has(code):
				return String(PAD_DPAD[code])
			var names: Dictionary = PAD_NAMES.get(pad_style, PAD_NAMES["xbox"])
			return String(names.get(code, "Button %d" % code))
		"a":
			var axes: Dictionary = PAD_AXIS_NAMES.get(pad_style, PAD_AXIS_NAMES["xbox"])
			return String(axes.get(code, "Axis %d" % code))
	return "—"


## A key's name: what the player's keyboard layout prints on that physical key.
static func _key_label(physical: int) -> String:
	var code := physical
	if DisplayServer.get_name() != "headless":
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(physical as Key)
		if mapped != KEY_NONE:
			code = mapped
	match code:
		KEY_ESCAPE:
			return "Esc"
		KEY_CTRL:
			return "Ctrl"
		KEY_BACKSPACE:
			return "Backspace"
	var text := OS.get_keycode_string(code as Key)
	return text if text != "" else "Key %d" % physical


# --- The store ----------------------------------------------------------------

func get_binding(device: int, action: String, slot: int) -> String:
	var list: Array = _map[device].get(action, [])
	return String(list[slot]) if slot >= 0 and slot < list.size() else NONE


## An action's bindings, without the empty slots.
func bindings_of(device: int, action: String) -> Array[String]:
	var out: Array[String] = []
	for b: String in _map[device].get(action, []):
		if b != NONE:
			out.append(b)
	return out


## The other action on this device that already has this binding, or "".
func conflict(device: int, action: String, binding: String) -> String:
	if binding == NONE:
		return ""
	for other: String in actions(device):
		if other != action and not may_share(action, other) and (_map[device][other] as Array).has(binding):
			return other
	return ""


## Whether two actions may have the same binding: Parry and Gongball's dribble
## button, which are never both in use (held_split).
static func may_share(a: String, b: String) -> bool:
	return (a == "parry" and b == "dribble") or (a == "dribble" and b == "parry")


## Puts a binding in an action's slot. If another action has it, nothing
## changes and that action's name comes back (a conflict), unless `replace`:
## then it is taken away from the other action. Taking away the match menu's
## last binding is refused ("pause" comes back even with `replace`).
## Returns "" when the binding was set.
func assign(device: int, action: String, slot: int, binding: String, replace := false) -> String:
	if not actions(device).has(action) or slot < 0 or slot >= SLOTS or not valid(device, binding) \
			or binding == NONE:
		return action
	var other := conflict(device, action, binding)
	if other != "":
		if not replace:
			return other
		if other == "pause" and bindings_of(device, "pause").size() <= 1:
			return other
		var theirs: Array = _map[device][other]
		theirs[theirs.find(binding)] = NONE
	var mine: Array = _map[device][action]
	# Already in this action's other slot: it moves rather than doubling.
	var at := mine.find(binding)
	if at >= 0 and at != slot:
		mine[at] = NONE
	mine[slot] = binding
	changed.emit()
	return ""


## Empties a slot. Refused (false) for the match menu's last binding.
func clear(device: int, action: String, slot: int) -> bool:
	if not actions(device).has(action) or slot < 0 or slot >= SLOTS:
		return false
	var mine: Array = _map[device][action]
	if mine[slot] == NONE:
		return true
	if action == "pause" and bindings_of(device, action).size() <= 1:
		return false
	mine[slot] = NONE
	changed.emit()
	return true


## Back to the defaults for one device.
func reset(device: int) -> void:
	_map[device] = defaults(device)
	changed.emit()


func is_default(device: int) -> bool:
	return _map[device] == defaults(device)


# --- The settings file ----------------------------------------------------------

func save_to(cfg: ConfigFile) -> void:
	cfg.set_value("keys", "modifier_defaults_swapped", true)
	for device: int in [Device.KEYBOARD, Device.GAMEPAD]:
		for action: String in actions(device):
			cfg.set_value(SECTIONS[device], action, (_map[device][action] as Array).duplicate())


## Reads both devices' bindings; an action the file lacks keeps its default.
## Anything that is not a binding of that device is dropped, and so is a
## binding a hand-edited file gives to two actions (the first one keeps it).
func load_from(cfg: ConfigFile) -> void:
	var old_parry := [key(KEY_SHIFT), mouse(MOUSE_BUTTON_RIGHT)]
	var old_sprint := [key(KEY_CTRL), NONE]
	var upgrade_modifiers: bool = not cfg.get_value("keys", "modifier_defaults_swapped", false) \
		and cfg.get_value("keys", "parry", old_parry) == old_parry \
		and cfg.get_value("keys", "sprint", old_sprint) == old_sprint
	for device: int in [Device.KEYBOARD, Device.GAMEPAD]:
		var fresh := defaults(device)
		var listed: Array[String] = []
		for action: String in actions(device):
			if device == Device.KEYBOARD and upgrade_modifiers and action in ["parry", "sprint"]:
				continue
			if cfg.has_section_key(SECTIONS[device], action):
				listed.append(action)
		# The file's own actions first, so a default never pushes out what the player chose.
		var seen := {}
		for action: String in listed:
			var stored: Variant = cfg.get_value(SECTIONS[device], action)
			var slots: Array = [NONE, NONE]
			if stored is Array:
				for i in mini(SLOTS, (stored as Array).size()):
					var b: Variant = (stored as Array)[i]
					if b is String and b != NONE and valid(device, b) and (not seen.has(b) or may_share(seen[b], action)):
						slots[i] = b
						seen[b] = action
			fresh[action] = slots
		for action: String in actions(device):
			if listed.has(action):
				continue
			var slots: Array = fresh[action]
			for i in slots.size():
				if slots[i] != NONE and seen.has(slots[i]) and not may_share(seen[slots[i]], action):
					slots[i] = NONE
				elif slots[i] != NONE:
					seen[slots[i]] = action
		# A file from before Gongball's dribble button whose default (right click,
		# the left trigger) went to another action: the button takes Parry's
		# second binding instead (they may share), so Gongball keeps one.
		if not listed.has("dribble") and (fresh["dribble"] as Array).count(NONE) == SLOTS:
			var parry: Array = fresh["parry"]
			if parry.count(NONE) == 0:
				fresh["dribble"] = [parry[1], NONE]
		# The match menu must open: with nothing left it takes its default back.
		if (fresh["pause"] as Array).count(NONE) == SLOTS:
			var want: Array = defaults(device)["pause"]
			for action: String in actions(device):
				var slots: Array = fresh[action]
				for i in slots.size():
					if slots[i] != NONE and want.has(slots[i]):
						slots[i] = NONE
			fresh["pause"] = want
		_map[device] = fresh
	changed.emit()


# --- Reading the devices --------------------------------------------------------

## Whether one binding is held right now. pad: the gamepad's device id.
static func binding_held(binding: String, pad: int = 0) -> bool:
	var code := code_of(binding)
	match kind_of(binding):
		"k":
			return Input.is_physical_key_pressed(code as Key)
		"m":
			return Input.is_mouse_button_pressed(code as MouseButton)
		"b":
			return Input.is_joy_button_pressed(pad, code as JoyButton)
		"a":
			return Input.get_joy_axis(pad, code as JoyAxis) > TRIGGER_ON
	return false


## Whether any of an action's bindings on this device is held right now.
## Parry and the dribble button as they work in this mode: outside Gongball the
## dribble button does nothing and Parry has all its bindings; in Gongball a
## binding both have (right click) is the dribble button's, the rest Parry's.
func held_split(device: int, gongball: bool, pad: int = 0) -> Dictionary:
	if not gongball:
		return {"parry": held(device, "parry", pad), "dribble": false}
	var dribbling: Array = _map[device].get("dribble", [])
	var parry := false
	for b: String in _map[device].get("parry", []):
		if b != NONE and not dribbling.has(b) and binding_held(b, pad):
			parry = true
	return {"parry": parry, "dribble": held(device, "dribble", pad)}


func held(device: int, action: String, pad: int = 0) -> bool:
	for b: String in _map[device].get(action, []):
		if b != NONE and binding_held(b, pad):
			return true
	return false


## Makes the InputMap's "pause" action (the match menu) follow both devices'
## bindings. The menus' own actions (ui_accept, ui_cancel, ui_up…) stay Godot's.
func apply_to_input_map() -> void:
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
	InputMap.action_erase_events("pause")
	for device: int in [Device.KEYBOARD, Device.GAMEPAD]:
		for b in bindings_of(device, "pause"):
			var ev := to_event(b)
			if ev != null:
				InputMap.action_add_event("pause", ev)
