class_name WindowShortcut
extends Node
## F11 and Alt+Enter: switch between windowed and fullscreen, on any screen,
## and save the choice (GameSettings.toggle_fullscreen). The client adds it
## last, so it hears a key before every menu and can keep Alt+Enter from also
## pressing the focused button. Never added for a --bot or with --window-size
## (`wanted`). Client only.


## Whether this client has the shortcut at all.
static func wanted(is_bot: bool) -> bool:
	return not is_bot and not GameSettings.keep_window


## F11, or Enter (either one) with Alt. Not AltGr+Enter, which counts as Ctrl+Alt.
static func matches(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return false
	if k.keycode == KEY_F11:
		return not (k.alt_pressed or k.ctrl_pressed or k.shift_pressed or k.meta_pressed)
	return k.keycode in [KEY_ENTER, KEY_KP_ENTER] and k.alt_pressed and not k.ctrl_pressed


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if not matches(event):
		return
	get_viewport().set_input_as_handled()  # a held key's repeats too
	if not event.is_echo():
		GameSettings.current().toggle_fullscreen()
