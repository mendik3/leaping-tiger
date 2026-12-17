class_name RematchPanel
extends Control
## The screen after a match: who won, the final score, and three ways on:
## Rematch (the same group and settings; everyone votes and the list shows
## who is ready, starting the moment all are), Change fighter (back to the
## Room's fighter select, staying in the Room) and Leave to menu. Client only.

signal rematch_toggled(on: bool)
signal change_fighter_requested
signal leave_requested

var _title: Label
var _winner: Label
var _rows: VBoxContainer
var _status: Label
var _rematch: Button
var _change: Button
var _leave: Button
var _voted := false
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiStyle.panel_theme()
	add_child(MenuVignette.new())
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_panel = PanelContainer.new()
	holder.add_child(_panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(560, 0)
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_title = MenuKit.heading(col, "Match over", "胜", 42)
	_winner = MenuKit.label(col, "", 26, UiStyle.INK)
	_winner.add_theme_font_override("font", UiStyle.display_font())
	col.add_child(Ornament.new("", "final score"))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	col.add_child(_rows)
	col.add_child(Ornament.new())
	_status = MenuKit.note(col, "", 16, UiStyle.LACQUER)
	_rematch = Button.new()
	_rematch.text = "Rematch"
	UiStyle.style_hero_button(_rematch, 30)
	MenuKit.focusable(_rematch, 36)
	_rematch.pressed.connect(func() -> void:
		_voted = not _voted
		_refresh_button()
		rematch_toggled.emit(_voted))
	col.add_child(_rematch)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	_change = _quiet(row, "Change fighter", func() -> void: change_fighter_requested.emit())
	_leave = _quiet(row, "Leave to menu", func() -> void: leave_requested.emit())
	_rematch.focus_neighbor_bottom = _rematch.get_path_to(_change)
	_rematch.focus_neighbor_top = _rematch.get_path_to(_change)
	for b: Button in [_change, _leave]:
		b.focus_neighbor_top = b.get_path_to(_rematch)
		b.focus_neighbor_bottom = b.get_path_to(_rematch)
	holder.resized.connect(func() -> void: _layout(holder))
	_panel.resized.connect(func() -> void: _layout(holder))
	_panel.minimum_size_changed.connect(func() -> void: _layout(holder))


func _quiet(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	UiStyle.style_quiet_button(b)
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(0, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuKit.focusable(b)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _layout(holder: Control) -> void:
	var need := _panel.get_combined_minimum_size()
	var k := minf(1.0, minf(holder.size.x * 0.95 / maxf(need.x, 1.0), holder.size.y * 0.95 / maxf(need.y, 1.0)))
	_panel.scale = Vector2(k, k)
	_panel.size = need
	_panel.position = ((holder.size - need * k) * 0.5).floor()


## A fresh screen for a match that just ended: nobody has voted yet.
func reset() -> void:
	_voted = false
	_refresh_button()
	_rematch.grab_focus.call_deferred()


func reset_focus() -> void:
	_rematch.grab_focus.call_deferred()


func voted() -> bool:
	return _voted


## Fills it from the Room's state. colors: player id -> slot colour.
func show_room(room: Dictionary, my_id: int, colors: Dictionary) -> void:
	var players: Array = room.get("players", [])
	var ready: Array = room.get("rematch", [])
	var winner := int(room.get("match_winner", -1))
	var team := int(room.get("match_team", Rules.NO_TEAM))
	var course := String(room.get("mode", "")) == Rules.MODE_GOLF_FU
	var boss := String(room.get("mode", "")) == Rules.MODE_BOSS_RUSH
	var totals: Dictionary = room.get("course_scores", {})
	var course_winners: Array = room.get("course_winners", [])
	if course:
		var names := PackedStringArray()
		for p: Dictionary in players:
			if int(p["id"]) in course_winners:
				names.append(String(p["name"]))
		if names.is_empty():
			_winner.text = "Course complete"
		elif names.size() == 1 and players.size() == 1:
			_winner.text = "Course complete · %d holes won" % int(totals.get(winner, 0))
		elif names.size() == 1:
			_winner.text = "%s wins with %d holes won" % [names[0], int(totals.get(winner, 0))]
		else:
			_winner.text = "%s tie with %d holes won" % [" & ".join(names), int(totals.get(winner, 0))]
	elif boss:
		# Boss Rush: the whole team wins or loses together, on the Boss it got to.
		var title := String(Rules.boss(String(room.get("boss_reached", room.get("boss", "")))).get("short", "Boss"))
		if winner != -1 and Rules.clean_boss(String(room.get("boss", ""))) == Rules.BOSS_LADDER:
			_winner.text = "The ladder is climbed!"
		else:
			_winner.text = ("The %s is defeated!" % title) if winner != -1 else ("The %s wins. Try again!" % title)
	elif team != Rules.NO_TEAM:
		_winner.text = "Team %s wins the match!" % Rules.TEAM_NAMES[team]
	else:
		var who := ""
		for p in players:
			if int(p["id"]) == winner:
				who = "You win" if winner == my_id else "%s wins" % String(p["name"])
		_winner.text = ("%s the match!" % who) if who != "" else "The match is over."
	for c in _rows.get_children():
		c.queue_free()
	var sorted := players.duplicate()
	if course:
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(totals.get(int(a["id"]), 0)) > int(totals.get(int(b["id"]), 0)))
	else:
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["wins"]) > int(b["wins"]))
	var humans := 0
	var ready_humans := 0
	for p: Dictionary in sorted:
		var id := int(p["id"])
		var bot := bool(p.get("bot", false))
		var is_ready := bot or ready.has(id)
		if not bot:
			humans += 1
			if is_ready:
				ready_humans += 1
		var score := "%d holes won" % int(totals.get(id, 0)) if course else str(p["wins"])
		_rows.add_child(_player_row(p, id == my_id, id in course_winners if course else id == winner,
			is_ready, colors.get(id, UiStyle.GOLD), score))
	_voted = ready.has(my_id)
	_refresh_button()
	if players.size() < (1 if course or boss else Rules.MIN_PLAYERS):
		_status.text = "Everyone else has left. Change fighter to wait for others in the Room, or leave."
		_rematch.disabled = true
	else:
		_rematch.disabled = false
		_status.text = "%d of %d ready for a rematch" % [ready_humans, humans] if humans > 1 else (
			"The same Room, settings and bots, ready when you are.")


func _refresh_button() -> void:
	_rematch.text = "Ready! (cancel)" if _voted else "Rematch"


func _player_row(p: Dictionary, me: bool, won: bool, is_ready: bool, colour: Color, score: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var chip := ColorRect.new()
	chip.color = colour
	chip.custom_minimum_size = Vector2(14, 30)
	row.add_child(chip)
	var name := MenuKit.label(row, "%s%s" % [String(p["name"]), "  (you)" if me else ""], 20, UiStyle.INK)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var fighter := MenuKit.label(row, Rules.title_of(String(p["animal"])), 16, Color(UiStyle.INK, 0.7))
	fighter.custom_minimum_size = Vector2(130, 0)
	fighter.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var wins := MenuKit.label(row, score, 24, UiStyle.LACQUER if won else UiStyle.INK)
	wins.add_theme_font_override("font", UiStyle.display_font())
	wins.custom_minimum_size = Vector2(34, 0)
	var mark := MenuKit.label(row, "Ready" if is_ready else "…", 16, UiStyle.JADE if is_ready else Color(UiStyle.INK, 0.4))
	mark.custom_minimum_size = Vector2(70, 0)
	return row
