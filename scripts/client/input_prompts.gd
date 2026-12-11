class_name InputPrompts
extends RefCounted
## Which device the player used last (keyboard and mouse, or a gamepad) and
## what to call each action's button on it, so the HUD, hints and tutorial
## text can say "Space" to one player and "A" to another. Text labels, no
## glyph images. Client only.
##
##   InputPrompts.label("dodge")   -> "Space" or "A"
##   InputPrompts.label("move")    -> "WASD" or "Left stick"
##   InputPrompts.label("aim")     -> "Mouse" or "Right stick"
##   InputPrompts.label("accept")  -> "Enter" or "A"      (menus)
##   InputPrompts.label("back")    -> "Esc" or "B"        (menus)
##
## The client feeds it every input event (note_event). A screen that shows
## prompts compares `revision` with the one it last drew: it goes up whenever
## the device or the bindings change.

const MOUSE_MOVE := 6.0  ## the mouse must move this far (px in one event) to count as "using the mouse"
const STICK_MOVE := 0.5  ## a stick or trigger must be pushed this far to count as "using the gamepad"

static var gamepad := false  ## the last device used is a gamepad
static var pad_id := 0  ## that gamepad's device id (the one read in a Match and rumbled)
static var pad_style := "xbox"  ## its family, for button names: "xbox", "playstation" or "nintendo"
static var revision := 0


## Looks at an input event and switches device if it is a deliberate use of
## the other one (a stick's drift or a nudged mouse does not count).
static func note_event(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			use_gamepad(event.device)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > STICK_MOVE:
			use_gamepad(event.device)
	elif event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			use_keyboard()
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > MOUSE_MOVE:
			use_keyboard()


static func use_gamepad(device: int) -> void:
	if gamepad and device == pad_id:
		return
	gamepad = true
	pad_id = device
	pad_style = style_of(Input.get_joy_name(device))
	revision += 1


static func use_keyboard() -> void:
	if not gamepad:
		return
	gamepad = false
	revision += 1


## A gamepad was plugged in or out (Input.joy_connection_changed): losing
## the one in use hands the game back to the keyboard and mouse, so a Match
## does not keep reading a pad that is gone.
static func joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and gamepad and device == pad_id:
		use_keyboard()


## The bindings changed: every prompt on screen is stale.
static func bindings_changed() -> void:
	revision += 1


static func device() -> int:
	return InputBindings.Device.GAMEPAD if gamepad else InputBindings.Device.KEYBOARD


## A controller's family from its name, for its button names.
static func style_of(joy_name: String) -> String:
	var n := joy_name.to_lower()
	for word: String in ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "sony"]:
		if n.contains(word):
			return "playstation"
	for word: String in ["nintendo", "switch", "joy-con", "joycon"]:
		if n.contains(word):
			return "nintendo"
	return "xbox"


## What to call an action's button on the device in use (see the list above).
static func label(action: String) -> String:
	return label_on(device(), action)


## The same for a given device (InputBindings.Device).
static func label_on(dev: int, action: String) -> String:
	var pad := dev == InputBindings.Device.GAMEPAD
	var b := GameSettings.current().bindings
	match action:
		"move":
			if pad:
				return L10n.t("Left stick")
			var keys := PackedStringArray()
			for a: String in ["move_up", "move_left", "move_down", "move_right"]:
				keys.append(_first(b, dev, a))
			var short := true
			for k in keys:
				short = short and k.length() == 1
			return ("" if short else " ").join(keys)
		"aim":
			return L10n.t("Right stick") if pad else L10n.t("Mouse")
		"accept":
			return InputBindings.label(InputBindings.pad_button(JOY_BUTTON_A), pad_style) if pad else "Enter"
		"back":
			return InputBindings.label(InputBindings.pad_button(JOY_BUTTON_B), pad_style) if pad else "Esc"
	return _first(b, dev, action)


## Every binding of an action on the device in use: "E / Q".
static func labels(action: String) -> String:
	var b := GameSettings.current().bindings
	var out := PackedStringArray()
	for binding in b.bindings_of(device(), action):
		out.append(InputBindings.label(binding, pad_style))
	return " / ".join(out) if not out.is_empty() else "—"


static func _first(b: InputBindings, dev: int, action: String) -> String:
	var list := b.bindings_of(dev, action)
	return InputBindings.label(list[0], pad_style) if not list.is_empty() else "—"
