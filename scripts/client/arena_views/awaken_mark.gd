class_name AwakenMark
extends Node3D
## The look every awakened Prop shares (client only, look only; see
## PropAwakening): the Prop's own model glows with cool jade spirit energy (a
## fresnel rim on its surface, pulsing gently) and its rune character (武 福 力
## 飞 冻 爆 斩) burns into its surface as if brushed on, moving and turning with
## it. Waking plays out briefly: a soft cool flash, the rune drawing itself
## stroke by stroke, wisps spiralling up round the Prop. Asleep again, it all
## fades out.
##
## Make one, add it anywhere in the view, attach() it to the Prop's model and
## drive it with set_power() each frame; play the waking sound with ring().

const JADE := Color(0.32, 1.0, 0.82)        ## the spirit glow
const RUNE := Color(0.86, 1.0, 0.96)        ## the rune's hot core
const RUNE_INK := Color(0.0, 0.32, 0.3)     ## the rune's dark rim, for light surfaces
## Seconds to fade in when it wakes, and out when it sleeps.
const FADE_IN := 0.12
const FADE_OUT := 0.5
## The waking moment: the flash, the rune drawing itself, the rising wisps.
const FLASH_TIME := 0.35
const DRAW_TIME := 0.55
const WISP_TIME := 1.1
const WISPS := 6
## Seen from the match camera: the default way a rune is laid on a model.
const TOWARD_CAMERA := Vector3(0.0, 0.8, 0.6)
const GLYPH_PX := 128

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D glyph : filter_linear_mipmap, repeat_disable;
uniform mat4 anchor_inv;
uniform vec3 axis = vec3(0.0, 0.8, 0.6);
uniform vec3 centre = vec3(0.0);
uniform float glyph_size = 1.0;
uniform float power = 0.0;
uniform float reveal = 0.0;
uniform float flash = 0.0;
uniform vec3 jade : source_color = vec3(0.32, 1.0, 0.82);
uniform vec3 rune : source_color = vec3(0.86, 1.0, 0.96);
uniform vec3 rune_ink : source_color = vec3(0.0, 0.32, 0.3);
varying vec3 lp;
varying vec3 ln;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = (anchor_inv * vec4(wp, 1.0)).xyz - centre;
	ln = mat3(anchor_inv) * (mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec3 ax = normalize(axis);
	vec3 right = normalize(vec3(1.0, 0.0, 0.0) - ax * ax.x);
	vec3 up = cross(ax, right);
	vec2 uv = vec2(dot(lp, right), -dot(lp, up)) / glyph_size + 0.5;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float facing = smoothstep(0.1, 0.5, dot(normalize(ln), ax)) * inside;
	vec4 g = texture(glyph, uv);
	vec4 hm = textureLod(glyph, uv, 3.0);
	float halo = hm.r;
	float halo_drawn = clamp((reveal - hm.g / max(hm.r, 0.001)) / 0.1, 0.0, 1.0);
	// Drawn where the brush has been (g.g is when each bit of the rune is drawn).
	float drawn = clamp((reveal - g.g) / 0.05, 0.0, 1.0);
	float tip = drawn * (1.0 - clamp((reveal - g.g) / 0.14, 0.0, 1.0)) * step(reveal, 1.0);
	float core = g.r * drawn * facing;
	float rim = clamp(halo * 2.6 - g.r * 1.2, 0.0, 1.0) * halo_drawn * facing;
	float pulse = 0.82 + 0.18 * sin(TIME * 4.2);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float glow = clamp((0.05 + fres * 0.9) * pulse + flash * 0.7, 0.0, 1.0);
	vec3 col = jade * (1.0 + flash * 0.6);
	float a = glow * 0.75;
	col = mix(col, rune_ink, rim * 0.9);
	a = max(a, rim * 0.85);
	vec3 hot = mix(rune * (1.25 + 0.25 * pulse), vec3(1.6), tip * g.r);
	col = mix(col, hot, core);
	a = max(a, core);
	ALBEDO = col;
	ALPHA = clamp(a * power, 0.0, 1.0);
}
"""


var _mat: ShaderMaterial
var _anchor: Node3D = null
var _centre := Vector3.ZERO
var _light: OmniLight3D
var _wisps: Array[MeshInstance3D] = []
var _wisp_mat: StandardMaterial3D
var _ch := "武"
var _power := 0.0
var _time := 0.0
var _wake_t := 99.0  ## seconds since it last woke
var _size := 1.0


## A mark for a prop about `size` metres across, with rune character ch.
static func make(ch: String, size: float) -> AwakenMark:
	var m := AwakenMark.new()
	m._size = size
	m._ch = ch
	m._build()
	return m


func _build() -> void:
	top_level = true  # upright wisps and light, whichever way the prop turns
	_mat = ShaderMaterial.new()
	_mat.render_priority = 2
	_mat.set_shader_parameter("glyph_size", _size * 0.85)
	_mat.set_shader_parameter("jade", JADE)
	_mat.set_shader_parameter("rune", RUNE)
	_mat.set_shader_parameter("rune_ink", RUNE_INK)
	_light = OmniLight3D.new()
	_light.light_color = JADE
	_light.omni_range = 1.5 + _size * 1.5
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)
	_wisp_mat = StandardMaterial3D.new()
	_wisp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wisp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wisp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_wisp_mat.albedo_color = Color(JADE, 0.0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.025 + 0.012 * _size
	mesh.height = mesh.radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _wisp_mat
	for i in WISPS:
		var w := MeshInstance3D.new()
		w.mesh = mesh
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)
		_wisps.append(w)
	visible = false


## Lays the glow and the rune on every mesh under anchor (the Prop's model,
## the node that moves and turns with it). The rune is projected along axis
## (anchor space; the match camera's view by default, Vector3.UP for flat
## props) through centre, so it sits on the faces players see.
func attach(anchor: Node3D, axis := TOWARD_CAMERA, centre := Vector3.ZERO) -> void:
	_anchor = anchor
	_centre = centre
	_mat.shader = _shared(anchor, "awaken_shader", func() -> Resource:
		var sh := Shader.new()
		sh.code = SHADER
		return sh) as Shader
	_mat.set_shader_parameter("axis", axis.normalized())
	_mat.set_shader_parameter("centre", centre)
	_mat.set_shader_parameter("glyph", glyph_texture(_ch, anchor))
	_lay(anchor)


func _lay(n: Node) -> void:
	if n is GeometryInstance3D and not n is Label3D:
		var g := n as GeometryInstance3D
		var over := g.material_overlay
		if over == null:
			g.material_overlay = _mat
		elif over != _mat:
			# Already has an overlay (a hit flash, a fuse glow): draw after it.
			while over.next_pass != null and over.next_pass != _mat:
				over = over.next_pass
			over.next_pass = _mat
	for c in n.get_children():
		if c != self:
			_lay(c)


## How awake it looks, 0..1: eases toward k (fast in, slower out).
func set_power(k: float, delta: float) -> void:
	_time += delta
	if k > 0.0 and _power <= 0.005:
		_wake_t = 0.0  # just woke: flash, draw the rune, wisps
	_wake_t += delta
	var rate := 1.0 / (FADE_IN if k > _power else FADE_OUT)
	_power = move_toward(_power, clampf(k, 0.0, 1.0), rate * delta)
	visible = _power > 0.005
	_mat.set_shader_parameter("power", _power)
	if not visible:
		return
	if _anchor != null and _anchor.is_inside_tree():
		var xf := _anchor.global_transform
		_mat.set_shader_parameter("anchor_inv", Projection(xf.affine_inverse()))
		global_position = xf * _centre
	var flash := maxf(0.0, 1.0 - _wake_t / FLASH_TIME)
	_mat.set_shader_parameter("flash", flash * flash)
	_mat.set_shader_parameter("reveal", smoothstep(0.0, 1.0, minf(_wake_t / DRAW_TIME, 1.0)) * 1.08)
	var pulse := 0.5 + 0.5 * sin(_time * 4.2)
	_light.light_energy = (0.7 + 0.3 * pulse + 2.6 * flash * flash) * _power
	# Wisps: spiral up round the prop as it wakes, then drift up gently while it acts.
	var calm := _wake_t >= WISP_TIME
	for i in _wisps.size():
		var w := _wisps[i]
		var u := _wake_t / WISP_TIME if not calm else fmod((_wake_t - WISP_TIME) * 0.6 + float(i) / WISPS, 1.0)
		var a := TAU * float(i) / WISPS + _wake_t * (5.5 if not calm else 1.5)
		var r := _size * (0.65 - 0.3 * u) * (1.0 if not calm else 0.8)
		w.position = Vector3(cos(a) * r, -_size * 0.25 + u * _size * (1.7 if not calm else 1.1), sin(a) * r)
		w.scale = Vector3.ONE * (1.0 - 0.6 * u) * (1.0 if not calm else 0.7)
	var wisp_a := sin(minf(_wake_t / WISP_TIME, 1.0) * PI) if not calm else 0.35
	_wisp_mat.albedo_color = Color(JADE.lightened(0.3), wisp_a * _power)


func power() -> float:
	return _power


## The waking sound, a little shake and a puff of cool sparks rising from
## the prop (debris may be null). No ring on the ground: the prop itself shows it.
static func ring(view: ArenaView, debris: ArenaDebris, at: Vector3, size: float) -> void:
	if view != null:
		view._play("prop_awaken", -2.0, randf_range(0.97, 1.03))
		view._shake_camera(0.08)
	if debris != null:
		debris.burst(at + Vector3(0, size * 0.3, 0), Vector2.ZERO, 10, spark_mat(debris), Vector3(0.04, 0.04, 0.04),
			Vector2(0.4, 1.4), Vector2(1.5, 3.5), Vector2(0.4, 0.8), "sphere", 1.0, 3.0, true)


## Glowing jade motes, for bursts and trails of awakened props.
static func spark_mat(host: Node) -> StandardMaterial3D:
	return _shared(host, "awaken_spark", func() -> Resource:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = JADE.lightened(0.35)
		return m) as StandardMaterial3D


## A resource shared by every mark in host's tree, made once by make(). Kept
## on the tree's root window (not in a static), so it goes when the game does.
static func _shared(host: Node, key: String, make: Callable) -> Resource:
	if host == null or not host.is_inside_tree():
		return make.call()
	var root := host.get_tree().root
	if not root.has_meta(key):
		root.set_meta(key, make.call())
	return root.get_meta(key)


## The rune for ch, rendered once from the brush font into a texture: red
## channel the brush's ink, green when each bit of it is drawn (0..1, roughly
## stroke order: top to bottom, left to right, each stroke along its length).
## The texture is empty until the render is done, a few frames later.
static func glyph_texture(ch: String, host: Node) -> ImageTexture:
	var blank := Image.create(4, 4, true, Image.FORMAT_RGBA8)
	if host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return ImageTexture.create_from_image(blank)
	var glyphs: Dictionary = host.get_tree().root.get_meta("awaken_runes", {})
	if glyphs.has(ch):
		return glyphs[ch]
	var tex := ImageTexture.create_from_image(blank)
	glyphs[ch] = tex
	host.get_tree().root.set_meta("awaken_runes", glyphs)
	var vp := SubViewport.new()
	vp.size = Vector2i(GLYPH_PX, GLYPH_PX)
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var label := Label.new()
	label.text = ch
	label.add_theme_font_override("font", UiStyle.brush_font())
	label.add_theme_font_size_override("font_size", int(GLYPH_PX * 0.84))
	label.add_theme_color_override("font_color", Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(GLYPH_PX, GLYPH_PX)
	vp.add_child(label)
	host.get_tree().root.add_child.call_deferred(vp)
	var state := {"frames": 4}
	var cb := [Callable()]
	cb[0] = func() -> void:
		state["frames"] = int(state["frames"]) - 1
		if int(state["frames"]) > 0:
			return
		RenderingServer.frame_post_draw.disconnect(cb[0])
		cb.clear.call_deferred()  # it holds itself: let it go once it has run
		var img := vp.get_texture().get_image()
		vp.queue_free()
		if img != null and not img.is_empty():
			tex.set_image(_rune_image(img))
	RenderingServer.frame_post_draw.connect(cb[0])
	return tex


## The rendered glyph's coverage, with the order each bit is drawn in.
static func _rune_image(src: Image) -> Image:
	src.convert(Image.FORMAT_RGBA8)
	var n := src.get_width()
	var cov := PackedFloat32Array()
	cov.resize(n * n)
	for y in n:
		for x in n:
			cov[y * n + x] = src.get_pixel(x, y).a
	const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	# Strokes as connected blobs of ink; each is drawn from its top-left end
	# along its length (distance through the ink), blobs one after another.
	var dist := PackedFloat32Array()
	dist.resize(n * n)
	dist.fill(-1.0)
	var blobs: Array = []  ## [sort key, length, pixels]
	for start in n * n:
		if cov[start] < 0.35 or dist[start] != -1.0:
			continue
		var pixels: Array[int] = []
		var queue: Array[int] = [start]
		dist[start] = -2.0
		var head := 0
		while head < queue.size():
			var p: int = queue[head]
			head += 1
			pixels.append(p)
			for d in STEPS:
				var x := p % n + d.x
				var y := p / n + d.y
				if x < 0 or y < 0 or x >= n or y >= n:
					continue
				var q := y * n + x
				if cov[q] >= 0.35 and dist[q] == -1.0:
					dist[q] = -2.0
					queue.append(q)
		# Walk again from the blob's top-left-most pixel for its drawing order.
		var first := pixels[0]
		for p in pixels:
			if p / n + (p % n) * 0.6 < first / n + (first % n) * 0.6:
				first = p
		dist[first] = 0.0
		queue = [first]
		head = 0
		var longest := 1.0
		while head < queue.size():
			var p: int = queue[head]
			head += 1
			longest = maxf(longest, dist[p])
			for d in STEPS:
				var x := p % n + d.x
				var y := p / n + d.y
				if x < 0 or y < 0 or x >= n or y >= n:
					continue
				var q := y * n + x
				if dist[q] == -2.0:
					dist[q] = dist[p] + 1.0
					queue.append(q)
		if pixels.size() >= 6:
			blobs.append([first / n + (first % n) * 0.6, longest, pixels])
	blobs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var total := 0.0
	for b: Array in blobs:
		total += float(b[1])
	var order := PackedFloat32Array()
	order.resize(n * n)
	order.fill(1.0)
	var start_at := 0.0
	for b: Array in blobs:
		for p: int in b[2]:
			order[p] = (start_at + dist[p]) / maxf(total, 1.0)
		start_at += float(b[1])
	var out := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var i := y * n + x
			var o := order[i]
			if cov[i] < 0.05:
				o = 0.0  # no ink: weighs nothing in the blurred halo's order
			elif cov[i] < 0.35:
				# The faint antialiased fringe takes the order of its nearest drawn neighbour.
				o = 1.0
				for d in STEPS:
					var xx := clampi(x + d.x, 0, n - 1)
					var yy := clampi(y + d.y, 0, n - 1)
					if cov[yy * n + xx] >= 0.35:
						o = minf(o, order[yy * n + xx])
			out.set_pixel(x, y, Color(cov[i], o, 0.0, 1.0))
	out.generate_mipmaps()
	return out
