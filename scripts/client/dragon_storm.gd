extends CanvasLayer
## Lady Lung's screen layer (client only, look only), under the HUD:
## - her Rage's storm: the edges of the screen (the Sea of Clouds sky round
##   the floor) darken to a bruised violet, lit white for a beat by each
##   lightning flash;
## - while she lies as a bridge with her head off screen (or under the HUD's
##   Boss bar), a gold arrow at the screen's edge pointing at her head, where
##   everyone must run.
## Made once with the view; nothing is made or freed per frame.

const LAYER := 0               ## under the HUD's layer (1), over the 3D world
const STORM_TINT := Color(0.13, 0.05, 0.14)
const STORM_EDGE := 0.5        ## how dark the screen's edge gets at full Rage
const STORM_MIDDLE := 0.08     ## and its middle (the floor stays clear)
const FLASH_COL := Color(0.86, 0.84, 1.0)
const ARROW_COL := Color(1.0, 0.82, 0.3, 0.95)
const ARROW_INK := Color(0.25, 0.12, 0.02, 0.9)
const ARROW_MARGIN := 46.0     ## px from the screen's edge
const ARROW_SIZE := 30.0       ## px, tip to tail
const HUD_TOP := 0.13          ## the top share of the screen the HUD's Boss bar covers
const STORM_SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float flash = 0.0;
uniform float edge = 0.5;
uniform float middle = 0.08;
uniform vec4 tint : source_color = vec4(0.13, 0.05, 0.14, 1.0);
uniform vec4 flash_col : source_color = vec4(0.86, 0.84, 1.0, 1.0);
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.5, 1.0);
	float v = smoothstep(0.2, 0.85, length(d));
	float dark = amount * mix(middle, edge, v);
	float lit = flash * (0.12 + 0.3 * v);
	COLOR = vec4(mix(tint.rgb, flash_col.rgb, clamp(lit / max(dark + lit, 0.001), 0.0, 1.0)), clamp(dark + lit, 0.0, 1.0));
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial
var _arrow: Polygon2D
var _arrow_ink: Polygon2D
var _amount := -1.0
var _flash := -1.0


func _init() -> void:
	layer = LAYER
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color.WHITE
	var sh := Shader.new()
	sh.code = STORM_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("tint", STORM_TINT)
	_mat.set_shader_parameter("flash_col", FLASH_COL)
	_mat.set_shader_parameter("edge", STORM_EDGE)
	_mat.set_shader_parameter("middle", STORM_MIDDLE)
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)
	# A fat chevron pointing +x, its tip at the origin; an ink copy under it.
	var s := ARROW_SIZE
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(-s, -s * 0.62), Vector2(-s * 0.68, 0), Vector2(-s, s * 0.62)])
	_arrow_ink = Polygon2D.new()
	_arrow_ink.polygon = pts
	_arrow_ink.color = ARROW_INK
	_arrow_ink.scale = Vector2.ONE * 1.25
	_arrow_ink.visible = false
	add_child(_arrow_ink)
	_arrow = Polygon2D.new()
	_arrow.polygon = pts
	_arrow.color = ARROW_COL
	_arrow.visible = false
	add_child(_arrow)


## The Rage storm's darkness (0 to 1) and a lightning flash's light (0 to 1).
func set_storm(amount: float, flash: float) -> void:
	_rect.visible = amount > 0.001 or flash > 0.001
	if not is_equal_approx(amount, _amount):
		_amount = amount
		_mat.set_shader_parameter("amount", amount)
	if not is_equal_approx(flash, _flash):
		_flash = flash
		_mat.set_shader_parameter("flash", flash)


## Points the arrow at `target` from the screen's edge if `want` and it is off
## screen (or behind the camera, or under the HUD's Boss bar); hides it
## otherwise. `time` drives its pulse.
func point_at(cam: Camera3D, target: Vector3, want: bool, time: float) -> void:
	var show := false
	var at := Vector2.ZERO
	var dir := Vector2.RIGHT
	if want and cam != null:
		var size := cam.get_viewport().get_visible_rect().size
		var mid := size * 0.5
		var behind := cam.is_position_behind(target)
		var p := cam.unproject_position(target)
		if behind:
			p = mid + (mid - p) * 1000.0  # mirrored: it is behind us, off the far side
		var top := size.y * HUD_TOP
		var inside := p.x >= 0.0 and p.x <= size.x and p.y >= top and p.y <= size.y
		if behind or not inside:
			show = true
			dir = (p - mid).normalized() if p.distance_squared_to(mid) > 1.0 else Vector2.DOWN
			# Where the line from the middle toward it leaves the inner box.
			var lo := Vector2(ARROW_MARGIN, top + ARROW_MARGIN)
			var hi := size - Vector2(ARROW_MARGIN, ARROW_MARGIN)
			var box_mid := (lo + hi) * 0.5
			var half := (hi - lo) * 0.5
			var k := INF
			if absf(dir.x) > 0.0001:
				k = minf(k, half.x / absf(dir.x))
			if absf(dir.y) > 0.0001:
				k = minf(k, half.y / absf(dir.y))
			at = box_mid + dir * k
	_arrow.visible = show
	_arrow_ink.visible = show
	if show:
		# It bobs toward the head, a beat a second.
		var bob := dir * 7.0 * (0.5 + 0.5 * sin(time * TAU * 1.6))
		var pulse := 1.0 + 0.12 * sin(time * TAU * 1.6)
		_arrow.position = at + bob
		_arrow.rotation = dir.angle()
		_arrow.scale = Vector2.ONE * pulse
		_arrow_ink.position = _arrow.position - dir * 3.0
		_arrow_ink.rotation = _arrow.rotation
		_arrow_ink.scale = Vector2.ONE * 1.25 * pulse
