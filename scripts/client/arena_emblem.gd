class_name ArenaEmblem
extends Control
## One Arena's round logo (glossary: Arena), or the Room's "Random" choice:
## the medallion from assets/icons/arenas/<id>.svg (written by
## tools/icons/make_arenas.py) with the Arena's red seal character stamped on
## its lower right. Set `glow` (0..1) for the warm hover halo and `spin` to
## turn the medallion. Client only, look only.
##
## The Arena copy for the picker (seal character and one line on its Hazard)
## lives here too, keyed by Arena id; an Arena without an entry still shows,
## with its title from Rules.ARENAS and a plain seal.

const LOGOS := "res://assets/icons/arenas/%s.svg"

## Seal character and one line about the Arena's Hazard, per Arena id. The
## line is translated where it is read (line_of); its glyph never is.
const COPY := {
	Rules.RANDOM_ARENA: {"glyph": "随", "line":
		"A new Arena every round"},  # l10n
	"dojo": {"glyph": "道", "line":
		"Plain boards, no Hazard"},  # l10n
	"zen_garden": {"glyph": "禅", "line":
		"Raked sand slows you down"},  # l10n
	"frozen_pond": {"glyph": "冰", "line":
		"Hits slide far on the ice"},  # l10n
	"bamboo_grove": {"glyph": "竹", "line":
		"Stalks block feet and Swings"},  # l10n
	"tea_house_roof": {"glyph": "茶", "line":
		"Sloped tiles pull to the edge"},  # l10n
	"hot_spring": {"glyph": "泉", "line":
		"Steam vents throw you up"},  # l10n
	"volcano_rim": {"glyph": "火", "line":
		"Lava cracks drain Balance"},  # l10n
	"lantern_raft": {"glyph": "灯", "line":
		"The deck tips under weight"},  # l10n
}

var arena_id: String = "":
	set(v):
		arena_id = v
		_logo = load(LOGOS % v) as Texture2D if ResourceLoader.exists(LOGOS % v) else null
		queue_redraw()
var glow: float = 0.0:
	set(v):
		glow = v
		queue_redraw()
var spin: float = 0.0:
	set(v):
		spin = v
		queue_redraw()
## Draw the seal stamp (off for very small emblems).
var seal: bool = true

var _logo: Texture2D


## The name the Room shows for a choice: "Random", or the Arena's title, in
## the player's language.
static func title_of(id: String) -> String:
	if id == Rules.RANDOM_ARENA:
		return L10n.t("Random")
	return L10n.t(String(Rules.ARENAS[id]["title"])) if Rules.ARENAS.has(id) else id.capitalize()


static func glyph_of(id: String) -> String:
	return String(COPY[id]["glyph"]) if COPY.has(id) else "场"


static func line_of(id: String) -> String:
	return L10n.t(String(COPY[id]["line"])) if COPY.has(id) else ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The logo is imported large and shown small: mipmaps keep it crisp.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side < 2.0:
		return
	var c := size * 0.5
	var r := side * 0.5
	# The medallion sits a touch inside its box, so the halo shows round it
	# and it can swell when hovered without leaving the box.
	if glow > 0.0:
		draw_circle(c, r, Color(UiStyle.GOLD, 0.4 * glow))
	var s := side * (0.9 + 0.07 * glow)
	draw_set_transform(c, spin, Vector2.ONE)
	if _logo != null:
		draw_texture_rect(_logo, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false)
	else:
		draw_circle(Vector2.ZERO, s * 0.5, UiStyle.LACQUER)
		draw_circle(Vector2.ZERO, s * 0.43, UiStyle.GOLD)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if seal:
		var half := side * 0.15
		UiStyle.draw_seal(self, c + Vector2(r * 0.66, r * 0.66), half, glyph_of(arena_id), -8.0, 1.0)
