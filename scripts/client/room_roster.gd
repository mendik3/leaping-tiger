class_name RoomRoster
extends VBoxContainer
## The Room screen's "In the room" list: one row per player (bots too), with a
## colour chip, the name and animal, and in Teams mode a team pill that you can
## click to switch yourself, or a bot, to the other team (glossary: Team).
## Client only: it asks for the switch through `team_clicked`; the server decides.

signal team_clicked(id: int, team: int)


func _init() -> void:
	add_theme_constant_override("separation", 2)


## players: the Room state's player list. colors: id -> Color for the chip.
func set_players(players: Array, my_id: int, teams: bool, colors: Dictionary) -> void:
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
			var fmt := tr("%s — %s  (you)") if id == my_id else "%s — %s"
			label.text = fmt % [p["name"], L10n.fighter_title(String(p["animal"]))]
		label.add_theme_font_size_override("font_size", 19)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		if not teams:
			continue
		var team := int(p.get("team", 0))
		var pill := Button.new()
		pill.text = tr(Rules.TEAM_NAMES[clampi(team, 0, Rules.TEAM_COUNT - 1)])
		pill.custom_minimum_size = Vector2(64, 0)
		TeamStyle.style_team_pill(pill, team)
		MenuKit.focus_ring(pill, 16)
		var mine := id == my_id or bot
		pill.disabled = not mine
		pill.tooltip_text = tr("Click to switch team") if mine else tr("Only they can switch their team")
		pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if mine else Control.CURSOR_ARROW
		pill.pressed.connect(func() -> void: team_clicked.emit(id, (team + 1) % Rules.TEAM_COUNT))
		row.add_child(pill)
