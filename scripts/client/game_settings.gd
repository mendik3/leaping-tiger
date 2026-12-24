class_name GameSettings
extends RefCounted
## The player's settings: audio volumes, video, gameplay comfort options,
## their name and their controls, kept in user://settings.cfg (a ConfigFile,
## one section per settings tab, plus "keys" and "pad" for the bindings, see
## InputBindings) and applied when the client starts. Client only.
##
## One shared instance: GameSettings.current(), loaded on first use (from
## --settings PATH if the client was given one, for tests and screenshots).
## Code that only reads a value (camera shake, particles…) asks the shared
## instance each time; code that must react to a change (the 3D sun's
## shadows) listens to `changed`.
##
## Audio: the four buses Master, Music, SFX and Voice (default_bus_layout.tres,
## and ensure_buses() makes any that are missing). Music plays on "Music"
## (Music), sound effects on "SFX" and voices on "Voice" (Sfx).

signal changed(key: String)

const DEFAULT_PATH := "user://settings.cfg"
const BUSES: Array[String] = ["Master", "Music", "SFX", "Voice"]

## The display modes, by the number kept in the settings file (never renumber them).
const WINDOW_MODES: Array[String] = ["Windowed", "Fullscreen", "Borderless fullscreen"]
const WINDOWED := 0
const FULLSCREEN := 1
const BORDERLESS := 2
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440)]
const QUALITY: Array[String] = ["Low", "Medium", "High"]
## What each quality preset sets: shadows, 3D MSAA and how many particles
## (a share of each effect's own count).
const QUALITY_PRESETS: Array[Dictionary] = [
	{"shadows": false, "msaa": Viewport.MSAA_DISABLED, "particles": 0.5},
	{"shadows": true, "msaa": Viewport.MSAA_DISABLED, "particles": 1.0},
	{"shadows": true, "msaa": Viewport.MSAA_4X, "particles": 1.0},
]
const UI_SCALE_MIN := 0.75
const UI_SCALE_MAX := 1.5

## Every setting: "section/key" -> its default. The type of the default is the
## setting's type; a stored value of another type is ignored.
const DEFAULTS := {
	"audio/master": 1.0,
	"audio/music": 0.8,
	"audio/sfx": 1.0,
	"audio/voice": 1.0,
	"video/window_mode": 0,
	"video/fullscreen_kind": FULLSCREEN,  ## which full screen F11 goes to: the last one used
	"video/resolution": 0,
	"video/vsync": true,
	"video/quality": 1,
	"video/ui_scale": 1.0,
	"gameplay/shake": 1.0,
	"gameplay/reduced_flash": false,
	"gameplay/hitstop": true,
	"gameplay/combo_counter": true,
	"gameplay/player_name": "",
	"gameplay/bot_level": Rules.BOT_DEFAULT_LEVEL,  ## the quick match's bots (Rules.BOT_LEVEL_NAMES)
	"controls/stick_deadzone": 0.2,
	"controls/aim_deadzone": 0.3,
	"controls/stick_response": 0.25,
	"controls/aim_assist": true,
	"controls/rumble": true,
}
## A stick's deadzone can be set this small and this large (a share of its travel).
const DEADZONE_MIN := 0.05
const DEADZONE_MAX := 0.6

static var _current: GameSettings = null
## Set before the first current(): where the shared settings are kept.
static var path_override: String = ""
## Set when the client was given --window-size (layout checks, screenshots):
## then the window's size and mode are left alone.
static var keep_window := false
## The mode _apply_window last set (-1: none yet), and where the player had the
## window, and whether maximised, when it last left windowed mode.
static var _applied_mode := -1
static var _windowed_rect := Rect2i()
static var _windowed_maximized := false

var path: String = DEFAULT_PATH
var _values: Dictionary = {}
## Which keys and buttons do what (the Controls tab). Saved with the rest.
var bindings := InputBindings.new()


func _init(file_path: String = DEFAULT_PATH) -> void:
	path = file_path
	for key: String in DEFAULTS:
		_values[key] = DEFAULTS[key]


## The shared settings, loaded from disk on first use.
static func current() -> GameSettings:
	if _current == null:
		_current = GameSettings.new(path_override if path_override != "" else DEFAULT_PATH)
		_current.load_file()
	return _current


## Reads the file; a missing or broken file leaves the defaults. Values out
## of range are clamped.
func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: String in DEFAULTS:
		var section := key.get_slice("/", 0)
		var name := key.get_slice("/", 1)
		if not cfg.has_section_key(section, name):
			continue
		var v: Variant = cfg.get_value(section, name)
		var want: Variant = DEFAULTS[key]
		if typeof(want) == TYPE_FLOAT and typeof(v) == TYPE_INT:
			v = float(v)
		if typeof(v) == typeof(want):
			_values[key] = _clean(key, v)
	bindings.load_from(cfg)


func save_file() -> Error:
	var cfg := ConfigFile.new()
	for key: String in DEFAULTS:
		cfg.set_value(key.get_slice("/", 0), key.get_slice("/", 1), _values[key])
	bindings.save_to(cfg)
	return cfg.save(path)


## The bindings changed (the Controls tab): saves them and tells the listeners.
func save_bindings() -> Error:
	var err := save_file()
	changed.emit("controls/bindings")
	return err


func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


## Sets one setting (clamped), applies it at once and saves the file.
func set_value(key: String, value: Variant, save := true) -> void:
	if not DEFAULTS.has(key):
		push_warning("unknown setting %s" % key)
		return
	var want: Variant = DEFAULTS[key]
	if typeof(want) == TYPE_FLOAT and typeof(value) == TYPE_INT:
		value = float(value)
	if typeof(value) != typeof(want):
		return
	var before: Variant = _values[key]
	_values[key] = _clean(key, value)
	if key == "video/window_mode":
		# F11 comes back to the kind of full screen the player chose.
		for mode: int in [before, _values[key]]:
			if mode != WINDOWED:
				_values["video/fullscreen_kind"] = mode
	apply_one(key)
	if save:
		save_file()
	changed.emit(key)


## Windowed to full screen (the kind last used) and back, saved (WindowShortcut).
func toggle_fullscreen() -> void:
	var windowed := int(get_value("video/window_mode")) == WINDOWED
	set_value("video/window_mode", int(get_value("video/fullscreen_kind")) if windowed else WINDOWED)


func _clean(key: String, v: Variant) -> Variant:
	match key:
		"audio/master", "audio/music", "audio/sfx", "audio/voice", "gameplay/shake":
			return clampf(v, 0.0, 1.0)
		"video/window_mode":
			return clampi(v, 0, WINDOW_MODES.size() - 1)
		"video/fullscreen_kind":
			return clampi(v, FULLSCREEN, BORDERLESS)
		"video/resolution":
			return clampi(v, 0, RESOLUTIONS.size() - 1)
		"video/quality":
			return clampi(v, 0, QUALITY.size() - 1)
		"video/ui_scale":
			return clampf(v, UI_SCALE_MIN, UI_SCALE_MAX)
		"controls/stick_deadzone", "controls/aim_deadzone":
			return clampf(v, DEADZONE_MIN, DEADZONE_MAX)
		"controls/stick_response":
			return clampf(v, 0.0, 1.0)
		"gameplay/player_name":
			return String(v).strip_edges().left(16)
		"gameplay/bot_level":
			return v if Rules.BOT_LEVEL_NAMES.has(v) else Rules.BOT_DEFAULT_LEVEL
	return v


# --- What the game reads -------------------------------------------------------

## How much camera shake to keep (0 none .. 1 full).
func shake() -> float:
	return float(get_value("gameplay/shake"))


## A screen flash's strength multiplier: low with "reduced flash" on.
func flash_scale() -> float:
	return 0.25 if bool(get_value("gameplay/reduced_flash")) else 1.0


func hitstop_on() -> bool:
	return bool(get_value("gameplay/hitstop"))


func combo_counter_on() -> bool:
	return bool(get_value("gameplay/combo_counter"))


func player_name() -> String:
	return String(get_value("gameplay/player_name"))


## The level the last quick match's bots played at (Rules.BOT_LEVEL_NAMES).
func bot_level() -> String:
	return String(get_value("gameplay/bot_level"))


## The move stick's deadzone, as a share of its travel.
func stick_deadzone() -> float:
	return float(get_value("controls/stick_deadzone"))


## The aim stick's deadzone: under it the right stick is idle and the aim
## falls back to the move direction and the aim assist (GamepadInput).
func aim_deadzone() -> float:
	return float(get_value("controls/aim_deadzone"))


## How soft the move stick is near its centre: 0 linear .. 1 very soft.
func stick_response() -> float:
	return float(get_value("controls/stick_response"))


func aim_assist_on() -> bool:
	return bool(get_value("controls/aim_assist"))


func rumble_on() -> bool:
	return bool(get_value("controls/rumble"))


func quality() -> Dictionary:
	return QUALITY_PRESETS[int(get_value("video/quality"))]


func shadows_on() -> bool:
	return bool(quality()["shadows"])


func msaa() -> Viewport.MSAA:
	return quality()["msaa"]


## A share of each particle effect's own count to spawn (quality preset).
static func particle_density() -> float:
	if _current == null:
		return 1.0
	return float(_current.quality()["particles"])


# --- Applying ----------------------------------------------------------------

## Applies everything: called once when the client starts.
func apply_all() -> void:
	apply_audio()
	apply_video()  # once for all of it: the window moves once


func apply_one(key: String) -> void:
	var section := key.get_slice("/", 0)
	if section == "audio":
		apply_audio()
	elif section == "video":
		apply_video(key)


## Sets the four buses' volumes (a slider at 0 mutes its bus).
func apply_audio() -> void:
	ensure_buses()
	for bus: String in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		var v := float(get_value("audio/" + bus.to_lower()))
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(idx, v <= 0.001)


## The window, vsync, 3D quality and UI scale. Not on a headless run.
func apply_video(key: String = "") -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	if key == "" or key == "video/vsync":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if bool(get_value("video/vsync")) else DisplayServer.VSYNC_DISABLED)
	if not keep_window:
		if key == "" or key == "video/window_mode":
			_apply_window()
		elif key == "video/resolution" and int(get_value("video/window_mode")) == WINDOWED:
			_windowed_rect = Rect2i()  # the chosen size, not where the window was
			_windowed_maximized = false
			_apply_window()
	if (key == "" or key == "video/ui_scale") and tree != null:
		tree.root.content_scale_factor = float(get_value("video/ui_scale"))
	if (key == "" or key == "video/quality") and tree != null:
		tree.root.msaa_3d = msaa()


func _apply_window() -> void:
	var mode := int(get_value("video/window_mode"))
	var screen := DisplayServer.window_get_current_screen()  # stay on this monitor
	var now := DisplayServer.window_get_mode()
	if mode != WINDOWED and _applied_mode == WINDOWED:
		_windowed_maximized = now == DisplayServer.WINDOW_MODE_MAXIMIZED
		if not _windowed_maximized:
			_windowed_rect = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	for step in window_steps(now, mode, OS.has_feature("windows")):
		DisplayServer.window_set_mode(step)
	_applied_mode = mode
	if mode != WINDOWED:
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var rect := _windowed_rect
	if not usable.has_point(rect.get_center()) or not rect.has_area():
		# The frame is measured now that the window has one again.
		var corner := DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()
		var extra := DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
		rect = windowed_rect(RESOLUTIONS[int(get_value("video/resolution"))], usable, corner, extra)
	DisplayServer.window_set_size(rect.size)
	DisplayServer.window_set_position(rect.position)
	if _windowed_maximized:
		_windowed_maximized = false
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


## The window modes to set, in order, to get from `now` to a WINDOW_MODES one.
## On Windows, Godot does not resize the window between its two full screens,
## which differ by a pixel or two (that is what makes one exclusive), so the way
## from one to the other goes through a plain window.
static func window_steps(now: DisplayServer.WindowMode, mode: int, windows: bool) -> Array[DisplayServer.WindowMode]:
	var to := DisplayServer.WINDOW_MODE_WINDOWED
	if mode == FULLSCREEN:
		to = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	elif mode == BORDERLESS:
		# Godot's plain fullscreen is a borderless window covering the screen.
		to = DisplayServer.WINDOW_MODE_FULLSCREEN
	var full: Array[DisplayServer.WindowMode] = [DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if windows and now != to and now in full and to in full:
		return [DisplayServer.WINDOW_MODE_WINDOWED, to]
	return [to]


## Where a window whose inside is `want` goes: centred in the monitor's usable
## area with its whole frame in it, smaller if it must be, so the title bar can
## always be reached. `corner` is the frame's width at the left and the top,
## `extra` what the frame adds to the size.
static func windowed_rect(want: Vector2i, usable: Rect2i, corner: Vector2i, extra: Vector2i) -> Rect2i:
	var inside := want.min(usable.size - extra)
	return Rect2i(usable.position + (usable.size - inside - extra) / 2 + corner, inside)


## Makes any of the Master, Music, SFX and Voice buses that the layout lacks
## (each new one sends to Master).
static func ensure_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, "Master")
