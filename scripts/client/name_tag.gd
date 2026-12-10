class_name NameTag
extends Node3D
## The tag above a fighter's head: the player's name in the display font and
## their slot (or Team) colour, on a short ink brush stroke, with the
## fighter's title (Rules.title_of: "Master Bao") small beneath. The match
## leader gets a gold seal with 冠 ("crown") before the name; a fighter out of
## the Round fades to a grey ghost of it. Client only, look only.
##
## It floats free of the fighter's turns, squash and lean (top_level, placed
## each frame over the fighter's root), always faces the camera, and draws over
## the world in a fixed order per slot, so overlapping tags never flicker.

const NAME_SIZE := 46
const TITLE_SIZE := 26
const PIXEL := 0.0105  ## world units per font pixel
const LIFT := 0.62  ## above the head's top
const PAD := 0.5  ## brush stroke width past the name, world units
const STROKE_H := 0.6

var _height: float = 2.0
var _colour: Color = Color.WHITE
var _name: Label3D
var _title: Label3D
var _stroke: MeshInstance3D
var _stroke_mat: StandardMaterial3D
var _seal: Sprite3D
var _crown: Label3D
var _out: bool = false
var _leader: bool = false
var _name_w: float = 0.0
var _size_factor := 1.0
var _stack: float = 0.0  ## extra lift so it clears an overlapping tag (eased)
var _stack_goal: float = 0.0


## head_top: the model's head height. order: the player's slot (draw order).
func setup(player_name: String, fighter_title: String, colour: Color, head_top: float, order: int, compact := false) -> void:
	name = "NameTag"
	top_level = true
	_size_factor = 0.64 if compact else 1.0
	_height = head_top + LIFT * _size_factor
	_colour = colour
	# Above the world's own see-through things (mist, water, decals), in slot order.
	var base := 60 + clampi(order, 0, 15) * 4
	# The stroke is a billboarded quad (sized directly, no scaling).
	_stroke_mat = StandardMaterial3D.new()
	_stroke_mat.albedo_texture = UiStyle.art("brush")
	_stroke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stroke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stroke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_stroke_mat.no_depth_test = true
	_stroke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stroke_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_stroke_mat.render_priority = base
	_stroke = MeshInstance3D.new()
	_stroke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stroke)
	_name = _label(UiStyle.display_font(), NAME_SIZE, 10, base + 2)
	_name.text = player_name
	add_child(_name)
	_title = _label(UiStyle.body_font(), TITLE_SIZE, 8, base + 2)
	_title.text = fighter_title if not compact and fighter_title != player_name else ""
	_title.offset = Vector2(0, -NAME_SIZE * 0.95)
	add_child(_title)
	_seal = Sprite3D.new()
	_seal.texture = UiStyle.art("seal")
	_seal.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_seal)
	_crown = _label(UiStyle.glyph_font(), 40, 0, base + 3)
	_crown.text = "冠"
	add_child(_crown)
	for s: Sprite3D in [_seal]:
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.no_depth_test = true
		s.shaded = false
		s.double_sided = true
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seal.render_priority = base + 1
	_name_w = UiStyle.display_font().get_string_size(player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x * PIXEL * _size_factor
	# The stroke: STROKE_H tall, stretched to the name plus padding.
	var quad := QuadMesh.new()
	quad.size = Vector2(_name_w + PAD * _size_factor, STROKE_H * _size_factor)
	quad.center_offset = Vector3(0, 0.03, 0)
	quad.material = _stroke_mat
	_stroke.mesh = quad
	# The leader's seal sits just left of the name.
	var seal_size := 0.5
	_seal.pixel_size = seal_size / float(_seal.texture.get_height())
	var seal_x := -(_name_w * 0.5 + seal_size * 0.55)
	_seal.offset = Vector2(seal_x / _seal.pixel_size, 0)
	_crown.offset = Vector2(seal_x / PIXEL, 2)
	_apply()


func set_state(out: bool, leader: bool) -> void:
	if out == _out and leader == _leader:
		return
	_out = out
	_leader = leader
	_apply()


## Where the tag would sit with no stacking (world).
func anchor() -> Vector3:
	var host := get_parent() as Node3D
	return (host.global_position if host != null else Vector3.ZERO) + Vector3(0, _height, 0)


## The tag's size on its billboard plane, world units: the stroke's width and
## the height of name and title together.
func extent() -> Vector2:
	return Vector2(_name_w + PAD * _size_factor, STROKE_H * _size_factor + (0.28 if _title.text != "" else 0.0))


## Lift the tag this much higher (world units) to clear a tag it would
## overlap; it eases there, so tags part smoothly instead of jumping.
func set_stack(lift: float) -> void:
	_stack_goal = lift


func _process(delta: float) -> void:
	_stack = lerpf(_stack, _stack_goal, 1.0 - exp(-delta * 10.0))
	global_position = anchor() + Vector3(0, _stack, 0)


func _apply() -> void:
	var grey := Color(0.62, 0.6, 0.56)
	var fade := 0.4 if _out else 1.0
	var c := grey if _out else _colour.lightened(0.18)
	_name.modulate = Color(c, fade)
	_name.outline_modulate = Color(UiStyle.INK, 0.95 * fade)
	_title.modulate = Color(UiStyle.CREAM, 0.85 * fade)
	_title.outline_modulate = Color(UiStyle.INK, 0.85 * fade)
	_stroke_mat.albedo_color = Color(UiStyle.INK, 0.72 * fade)
	_seal.visible = _leader and not _out
	_crown.visible = _seal.visible
	_seal.modulate = UiStyle.GOLD
	_crown.modulate = UiStyle.LACQUER_DARK


func _label(font: Font, size: int, outline: int, priority: int) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.outline_size = outline
	l.pixel_size = PIXEL * _size_factor
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.double_sided = true
	l.render_priority = priority
	l.outline_render_priority = priority - 1
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return l
