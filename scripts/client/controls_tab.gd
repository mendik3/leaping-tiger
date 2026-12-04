class_name ControlsTab
extends VBoxContainer
## The Settings' Controls tab, for now a read-only list of the current
## bindings: the fight keys (client.gd reads them in _human_input) and the
## menu actions from the InputMap. A placeholder on purpose: rebinding and
## gamepads will replace this class whole, so nothing else depends on its
## insides. Client only.

## What each fight action is bound to today (keep in step with client.gd's _human_input).
const FIGHT: Array[Array] = [
	["Move", "W A S D  /  arrow keys"],
	["Aim", "mouse"],
	["Swing", "hold left mouse, release to hit (tap for a Combo)"],
	["Dodge", "Space (full charge: Flash Cut)"],
	["Parry", "Shift  /  right mouse"],
	["Signature", "E  /  Q  /  middle mouse"],
]
## Menu actions and how they read in the list.
const MENU: Array[Array] = [
	["ui_accept", "Choose"],
	["ui_cancel", "Back"],
	["pause", "Match menu"],
]


func _ready() -> void:
	add_theme_constant_override("separation", 1)
	_section("In a match")
	for row in FIGHT:
		_row(String(row[0]), String(row[1]))
	_section("Menus")
	for row in MENU:
		_row(String(row[1]), _keys_of(String(row[0])))
	_row("Move between", "arrow keys  /  pad d-pad  /  mouse")
	add_child(_gap(2))
	MenuKit.note(self, "Rebinding keys and gamepad controls are coming in a later update.", 15)


func _section(text: String) -> void:
	add_child(_gap(2))
	var l := MenuKit.label(self, text.to_upper(), UiStyle.SIZE_CAPTION)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.theme_type_variation = &"CaptionLabel"


func _row(what: String, keys: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var a := MenuKit.label(row, what, 17, UiStyle.INK)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	a.custom_minimum_size = Vector2(150, 0)
	var b := MenuKit.label(row, keys, 15, Color(UiStyle.INK, 0.75))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## The keys (and pad buttons) bound to an InputMap action, readable.
static func _keys_of(action: String) -> String:
	if not InputMap.has_action(action):
		return "—"
	var names: Array[String] = []
	for ev in InputMap.action_get_events(action):
		var n := ""
		if ev is InputEventKey:
			var k := ev as InputEventKey
			var code := k.physical_keycode if k.keycode == KEY_NONE else k.keycode
			n = OS.get_keycode_string(code)
		elif ev is InputEventJoypadButton:
			n = "pad %s" % _pad_name((ev as InputEventJoypadButton).button_index)
		if n != "" and not names.has(n):
			names.append(n)
	return "  /  ".join(names) if not names.is_empty() else "—"


static func _pad_name(button: int) -> String:
	match button:
		JOY_BUTTON_A:
			return "A"
		JOY_BUTTON_B:
			return "B"
		JOY_BUTTON_START:
			return "Start"
		JOY_BUTTON_DPAD_UP:
			return "up"
		JOY_BUTTON_DPAD_DOWN:
			return "down"
	return str(button)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
