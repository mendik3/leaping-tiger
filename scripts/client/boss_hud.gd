class_name BossHud
extends VBoxContainer

var _title: Label
var _health: ProgressBar
var _instruction: Label
var _speech: Label
var _last := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -241
	offset_right = 241
	offset_top = 15
	add_theme_constant_override("separation", 3)
	_title = _label(23, UiStyle.GOLD_LIGHT)
	_title.add_theme_font_override("font", UiStyle.display_font())
	add_child(_title)
	_health = ProgressBar.new()
	_health.show_percentage = false
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.custom_minimum_size.y = 14
	_health.add_theme_stylebox_override("background", _bar(UiStyle.INK))
	_health.add_theme_stylebox_override("fill", _bar(Color("c83d35")))
	add_child(_health)
	_instruction = _label(16, UiStyle.CREAM)
	add_child(_instruction)
	_speech = _label(19, UiStyle.GOLD_LIGHT)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_speech)
	hide()


func present(boss: Dictionary, my_id: int, round_phase: int, fight_time: float) -> void:
	visible = not boss.is_empty()
	if not visible:
		return
	var stage := int(boss["stage"])
	var boar := stage == BossEncounter.BOAR
	var phase := int(boss["phase"])
	var stocks := int(boss["reserves"])
	var key := "%d:%d:%s:%d:%d" % [stage, phase, boss["hp"], stocks, my_id]
	if key != _last:
		_title.text = "Iron Tusk" if boar else "The Engine"
		_health.max_value = float(boss["max_hp"])
		_health.value = float(boss["hp"])
		_last = key
	var directive := ""
	match phase:
		BossEncounter.Phase.IDLE, BossEncounter.Phase.RETURN:
			directive = "Line up a stump behind you" if boar else "Watch the terminal"
		BossEncounter.Phase.WINDUP:
			if boar:
				directive = "You’re marked. Bait a stump, then Dodge" if int(boss["target"]) == my_id else "Clear the charge lane"
			else:
				directive = "Parry all three shots. Watch for the beats." if int(boss["cycle"]) % 2 == 1 else "Dodge across the sweep"
		BossEncounter.Phase.CHARGE:
			directive = "Dodge clear!"
		BossEncounter.Phase.VOLLEY:
			var beat := int(boss["beat"])
			var incoming := (boss["shots"] as Dictionary).values().any(
				func(shot: Dictionary) -> bool: return int(shot["target"]) == my_id)
			if bool(boss["tell"]):
				directive = "Beat %d incoming" % (beat + 1)
			elif incoming:
				directive = "Parry your shot   %d / %d" % [beat, BossEncounter.VOLLEY_BEATS.size()]
			else:
				directive = "Watch the next beat" if beat < BossEncounter.VOLLEY_BEATS.size() else "Wait for the team"
		BossEncounter.Phase.PULSE:
			directive = "Dodge across the sweep"
		BossEncounter.Phase.CRASH, BossEncounter.Phase.STUNNED:
			directive = "Exposed. Attack together!"
	_instruction.text = "Shared stocks  %d     ·     %s" % [stocks, directive] if directive != "" else "Shared stocks  %d" % stocks
	_speech.visible = not boar and fight_time < 6.5 and round_phase != RoundSim.Phase.OVER
	if _speech.visible:
		_speech.text = BossEncounter.SPEECH


static func _label(points: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiStyle.body_font())
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", UiStyle.INK)
	label.add_theme_constant_override("outline_size", 7)
	return label


static func _bar(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	return box
