extends SceneTree
## The Room's Start button shows every one of its texts in full without
## widening its column, and the display mode: the F11 / Alt+Enter shortcut, what
## it saves, the open Settings page following it, and the window arithmetic. No
## window is ever switched (headless). Run with (fails on any SCRIPT ERROR too):
##   godot --headless --path . --script res://tests/client/test_display_and_start.gd

const SETTINGS := "user://test_display_and_start.cfg"

var _fails := 0
var _presses := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)


func _run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	GameSettings.path_override = SETTINGS
	await _start_button()
	await _shortcut()
	_saved_files()
	_window_maths()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	print("display and start: %s" % ("ok" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _start_button() -> void:
	var client: GDScript = load("res://scripts/client/client.gd")
	var texts: Array[String] = [client.start_words(false, true, 2), client.start_words(true, true, 2),
		client.start_words(false, false, 1), client.start_words(false, false, 2)]
	_check(texts == (["Start match ▶", "Train ▶", "Waiting for players…", "Both teams need a fighter"] as Array[String]),
		"the four texts: %s" % [texts])
	# The Room's own fit: at any window and interface size its layout is this one, scaled.
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		for ui_scale: float in [0.75, 1.0, 1.5]:
			root.size = window
			root.content_scale_factor = ui_scale
			for column: float in [320.0, 360.0]:  # its smallest, and with the bot buttons shown
				var side := VBoxContainer.new()
				side.theme = UiStyle.panel_theme()
				side.custom_minimum_size = Vector2(column, 0)
				root.add_child(side)
				var foot: HBoxContainer = client.build_room_foot()
				side.add_child(foot)
				var start := foot.get_child(1) as FitButton
				for t in texts:
					start.words = t
					await process_frame
					await process_frame
					var at := "%s, %d%%, column %d: \"%s\"" % [window, ui_scale * 100, column, t]
					_check(start.text.replace("\n", " ") == t, "all the words are there: " + at)
					_check(start.fits(), "it fits: " + at)
					if ui_scale == 1.0 and window.x == 1280:
						print("  column %d: %s at %d px" % [column, start.text.c_escape(), start.get_theme_font_size("font_size")])
					_check(start.get_theme_font_size("font_size") >= 17, "it is big enough to read (%d px): %s" % [
						start.get_theme_font_size("font_size"), at])
					_check(is_equal_approx(side.size.x, column), "the column keeps its width: " + at)
					_check(is_equal_approx(foot.size.y, 78.0), "the row keeps its height (%s): %s" % [foot.size.y, at])
				side.free()
	root.content_scale_factor = 1.0


func _key(code: Key, alt := false, echo := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = true
	k.alt_pressed = alt
	k.echo = echo
	return k


func _send(k: InputEventKey) -> void:
	root.push_input(k)
	var up := k.duplicate() as InputEventKey
	up.pressed = false
	up.echo = false
	root.push_input(up)


func _shortcut() -> void:
	var settings := GameSettings.current()
	var menu := SettingsMenu.new()
	root.add_child(menu)
	menu.open()
	var button := Button.new()
	button.pressed.connect(func() -> void: _presses += 1)
	root.add_child(button)
	root.add_child(WindowShortcut.new())
	await process_frame
	await process_frame
	button.grab_focus()
	var picker := menu._display_mode
	_check(is_equal_approx(picker.get_combined_minimum_size().x, 300.0), "the longest mode name fits its column (%s)" % picker.get_combined_minimum_size())
	_check(picker.selected == GameSettings.WINDOWED, "it starts windowed")
	_send(_key(KEY_ENTER))
	_check(_presses == 1 and settings.get_value("video/window_mode") == 0, "plain Enter only presses the button")
	_send(_key(KEY_ENTER, true))
	_check(settings.get_value("video/window_mode") == GameSettings.FULLSCREEN, "Alt+Enter goes to fullscreen")
	_check(_presses == 1, "Alt+Enter does not press the focused button")
	_check(picker.selected == GameSettings.FULLSCREEN, "the open Settings page follows")
	_check(menu._resolution.disabled, "Window size is off in fullscreen")
	_send(_key(KEY_ENTER, true, true))
	_check(settings.get_value("video/window_mode") == GameSettings.FULLSCREEN and _presses == 1,
		"a held Alt+Enter does nothing more")
	_send(_key(KEY_F11))
	_check(settings.get_value("video/window_mode") == GameSettings.WINDOWED, "F11 goes back to windowed")
	_check(picker.selected == GameSettings.WINDOWED and not menu._resolution.disabled, "and the page follows")
	settings.set_value("video/window_mode", GameSettings.BORDERLESS)
	settings.set_value("video/window_mode", GameSettings.WINDOWED)
	var again := GameSettings.new(SETTINGS)
	again.load_file()
	again.toggle_fullscreen()
	_check(again.get_value("video/window_mode") == GameSettings.BORDERLESS,
		"F11 goes back to the kind of full screen last used, after a restart too")
	menu.close()
	_check(not WindowShortcut.wanted(true), "no shortcut for a --bot")
	GameSettings.keep_window = true
	_check(not WindowShortcut.wanted(false), "no shortcut with --window-size")
	GameSettings.keep_window = false
	_check(WindowShortcut.wanted(false), "a player has it")


## Settings files from before keep their meaning.
func _saved_files() -> void:
	for mode in 3:
		var cfg := ConfigFile.new()
		cfg.set_value("video", "window_mode", mode)
		cfg.save(SETTINGS)
		var s := GameSettings.new(SETTINGS)
		s.load_file()
		_check(s.get_value("video/window_mode") == mode, "an old file's mode %d is kept" % mode)
		s.toggle_fullscreen()
		_check((s.get_value("video/window_mode") == GameSettings.WINDOWED) == (mode != 0), "F11 from an old file's %d" % mode)
		if mode != 0:
			s.toggle_fullscreen()
			_check(s.get_value("video/window_mode") == mode, "and back to %d" % mode)


func _window_maths() -> void:
	const W := DisplayServer.WINDOW_MODE_WINDOWED
	const B := DisplayServer.WINDOW_MODE_FULLSCREEN  # Godot's name for the borderless one
	const X := DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	const M := DisplayServer.WINDOW_MODE_MAXIMIZED
	for row: Array in [[W, 1, [X]], [W, 2, [B]], [M, 0, [W]], [M, 1, [X]], [X, 0, [W]], [B, 0, [W]],
			[X, 1, [X]], [X, 2, [W, B]], [B, 1, [W, X]]]:
		var got := GameSettings.window_steps(row[0], row[1], true)
		_check(Array(got) == row[2] or str(got) == str(row[2]), "from %d to setting %d: %s" % [row[0], row[1], got])
	_check(GameSettings.window_steps(X, 2, false).size() == 1, "off Windows, straight from one to the other")
	# A 1080p monitor with a taskbar, right of another one, and Windows' own frame.
	var usable := Rect2i(1920, 0, 1920, 1040)
	var corner := Vector2i(8, 31)
	var extra := Vector2i(16, 39)
	for want in GameSettings.RESOLUTIONS:
		var r := GameSettings.windowed_rect(want, usable, corner, extra)
		_check(usable.encloses(Rect2i(r.position - corner, r.size + extra)), "%s: the title bar is on the monitor (%s)" % [want, r])
	_check(GameSettings.windowed_rect(Vector2i(1280, 720), usable, corner, extra).size == Vector2i(1280, 720),
		"a size with room is kept")
