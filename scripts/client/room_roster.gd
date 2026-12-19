class_name RoomRoster
extends VBoxContainer
## The Room screen's "In the room" list: one row per player (bots too), with a
## colour chip, the name and animal, and in Teams mode a team pill that you can
## click to switch yourself, or a bot, to the other team (glossary: Team), and
## on each bot's row its level (Rules.BOT_LEVEL_NAMES), a pill the host presses
## to step it to the next level. Client only: it asks through `team_clicked`
## and `level_clicked`; the Room decides.

signal team_clicked(id: int, team: int)
signal level_clicked(id: int, level: String)


func _init() -> void:
	add_theme_constant_override("separation", 2)


## players: the Room state's player list. colors: id -> Color for the chip.
## may_set_levels: whether this player may change the bots' levels (the host).
## show_levels: false in a training Room (its dummy has no level).
func set_players(players: Array, my_id: int, teams: bool, colors: Dictionary,
		may_set_levels := false, show_levels := true) -> void:
	# The rows are rebuilt on every Room state: a pill that had the focus (a
	# gamepad just pressed it) gets it back on its new row.
	var had_focus := ""
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused != null and is_ancestor_of(focused):
		had_focus = String(focused.get_meta("roster_key", ""))
	var refocus: Control = null
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for p: Dictionary in players:
		var id := int(p["id"])
		var bot := bool(p.get("bot", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(8, 20)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.color = colors.get(id, UiStyle.GOLD)
		row.add_child(chip)
		var label := Label.new()
		if bot:
			label.text = String(p["name"])  # "Tig-Hu (bot)" says both
		else:
			var tag := "  (you)" if id == my_id else ""
			label.text = "%s — %s%s" % [p["name"], Rules.title_of(String(p["animal"])), tag]
		label.add_theme_font_size_override("font_size", 19)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		if bot and show_levels:
			var lp := _level_pill(id, String(p.get("level", Rules.BOT_DEFAULT_LEVEL)), may_set_levels)
			row.add_child(lp)
			if lp.get_meta("roster_key") == had_focus:
				refocus = lp
		if not teams:
			continue
		var team := int(p.get("team", 0))
		var pill := Button.new()
		pill.text = Rules.TEAM_NAMES[clampi(team, 0, Rules.TEAM_COUNT - 1)]
		pill.custom_minimum_size = Vector2(64, 0)
		TeamStyle.style_team_pill(pill, team)
		MenuKit.focus_ring(pill, 16)
		var mine := id == my_id or bot
		pill.disabled = not mine
		pill.tooltip_text = "Click to switch team" if mine else "Only they can switch their team"
		pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if mine else Control.CURSOR_ARROW
		pill.pressed.connect(func() -> void: team_clicked.emit(id, (team + 1) % Rules.TEAM_COUNT))
		pill.set_meta("roster_key", "team %d" % id)
		if pill.get_meta("roster_key") == had_focus:
			refocus = pill
		row.add_child(pill)
	if refocus != null and not refocus.disabled:
		refocus.grab_focus.call_deferred()


## A bot's level pill: its level's name; pressing it asks for the next level
## (Easy, Normal, Hard, Easy...). Only the host's is enabled.
func _level_pill(id: int, level: String, enabled: bool) -> Button:
	var pill := Button.new()
	var i := maxi(0, Rules.BOT_LEVEL_NAMES.find(level))
	pill.text = String(Rules.BOT_LEVEL_NAMES[i]).capitalize()
	pill.custom_minimum_size = Vector2(84, 0)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color(UiStyle.PAPER_EDGE, 0.4 if state == "hover" else (0.5 if state == "pressed" else 0.22))
		var border := UiStyle.GOLD if state == "hover" else Color(UiStyle.PAPER_EDGE, 0.9)
		var box := UiStyle.box(fill, border, 2, 14)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		pill.add_theme_stylebox_override(state, box)
	pill.add_theme_color_override("font_color", UiStyle.INK)
	pill.add_theme_color_override("font_hover_color", UiStyle.LACQUER)
	pill.add_theme_color_override("font_focus_color", UiStyle.INK)
	pill.add_theme_color_override("font_pressed_color", UiStyle.INK)
	pill.add_theme_color_override("font_disabled_color", Color(UiStyle.INK, 0.7))
	pill.add_theme_font_size_override("font_size", 16)
	MenuKit.focus_ring(pill, 14)
	pill.disabled = not enabled
	pill.tooltip_text = "How hard this bot fights: click for the next level" if enabled \
		else "How hard this bot fights (the host chooses)"
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	var next := String(Rules.BOT_LEVEL_NAMES[(i + 1) % Rules.BOT_LEVEL_NAMES.size()])
	pill.pressed.connect(func() -> void: level_clicked.emit(id, next))
	pill.set_meta("roster_key", "level %d" % id)
	return pill
