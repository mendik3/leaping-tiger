class_name TeamStyle
extends RefCounted
## How the two teams of Teams mode look (glossary: Team): Red lacquer and Jade.
## Client only; the rules side is Rules.TEAM_NAMES and RoundSim.teams.

const COLORS: Array[Color] = [Color("c4372b"), Color("2f9a6e")]
const RING_Y := 0.04


static func color(team: int) -> Color:
	return COLORS[clampi(team, 0, COLORS.size() - 1)]


static func team_name(team: int) -> String:
	return L10n.t("Team %s") % L10n.t(Rules.TEAM_NAMES[clampi(team, 0, Rules.TEAM_NAMES.size() - 1)])


## A glowing ring on the ground around a fighter of the given radius.
static func make_ring(radius: float, team: int) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius + 0.12
	torus.outer_radius = radius + 0.3
	torus.rings = 48
	torus.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color(team)
	mat.emission_enabled = true
	mat.emission = color(team)
	mat.emission_energy_multiplier = 0.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = mat
	var ring := MeshInstance3D.new()
	ring.name = "TeamRing"
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.25, 1.0)
	ring.position.y = RING_Y
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## A small pill button showing a team, coloured like it.
static func style_team_pill(b: Button, team: int) -> void:
	var c := color(team)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = c.lightened(0.15) if state == "hover" else (c.darkened(0.2) if state == "pressed" else c)
		if state == "disabled":
			box.bg_color = Color(c, 0.75)
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
		box.border_color = UiStyle.GOLD if state == "hover" else c.darkened(0.35)
		box.set_border_width_all(2)
		box.set_corner_radius_all(14)
		box.content_margin_left = 12
		box.content_margin_right = 12
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		box.anti_aliasing = true
		b.add_theme_stylebox_override(state, box)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(key, UiStyle.CREAM)
	b.add_theme_font_size_override("font_size", 16)
