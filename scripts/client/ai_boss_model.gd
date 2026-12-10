class_name AiBossModel
extends Node3D
## LAO-9000's code model (client only, look only): a giant monitor set like an
## altar in a little shrine, its face on the screen (AiScreen), on a round
## plinth of dark jade as wide as its body in the rules (Rules.AI_BODY_RADIUS),
## a console with a glowing core in front, server towers with blinking lights
## either side, a curved tiled roof with a gold ridge on top, and thick cables
## trailing off behind it like vines. Front along -Z, like every Boss model.
##
## Kept to a small interface so a Blender model can take its place: set_mood(),
## set_prompt(), set_version(), set_progress(), set_heat(), flash() and tick().
## The screen is the one part a .glb would still take from here (its texture).

const SCREEN_W := 4.6
const SCREEN_H := 2.85
const SCREEN_Y := 3.05

var screen: AiScreen
var _viewport: SubViewport
var _core_mat: StandardMaterial3D
var _led_mats: Array[StandardMaterial3D] = []
var _screen_mat: StandardMaterial3D
var _flash := 0.0
var _heat := 0.0
var _t := 0.0
var _rack_lights: Array[MeshInstance3D] = []


func _init() -> void:
	name = "AiModel"
	_build()


func _build() -> void:
	var jade := ModelKit.mat(Color("2c5a48"))
	var jade_dark := ModelKit.mat(Color("1b3a30"))
	var stone := ModelKit.mat(Color("3a3f3c"))
	var lacquer := ModelKit.mat(Color("7a1f18"))
	var tile := ModelKit.mat(Color("2a2e33"))
	var gold := ModelKit.metal(Color("d9a441"))
	var casing := ModelKit.mat(Color("d9d2bf"))  # old beige computer plastic, aged like bone
	casing.roughness = 0.6
	var bezel := ModelKit.mat(Color("15181a"))
	var r := Rules.AI_BODY_RADIUS
	# The plinth: as wide as its body, so what you see is what stops you.
	ModelKit.part(self, ModelKit.cyl(r, r + 0.15, 0.5), stone, Vector3(0, 0.25, 0))
	ModelKit.part(self, ModelKit.cyl(r - 0.1, r - 0.1, 0.06), jade_dark, Vector3(0, 0.53, 0))
	ModelKit.part(self, ModelKit.torus(r - 0.05, r + 0.05), gold, Vector3(0, 0.5, 0))
	# The console: a keyboard desk with the core glowing in its middle.
	ModelKit.part(self, ModelKit.box(Vector3(4.4, 0.7, 1.3)), casing, Vector3(0, 0.85, -1.25), Vector3(-0.12, 0, 0))
	for row in 3:
		for k in 11:
			ModelKit.part(self, ModelKit.box(Vector3(0.28, 0.08, 0.24)), bezel,
				Vector3(-1.75 + float(k) * 0.35, 1.22 - row * 0.04, -1.62 + float(row) * 0.3), Vector3(-0.12, 0, 0))
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color("6dffb0")
	_core_mat.emission_enabled = true
	_core_mat.emission = Color("6dffb0")
	_core_mat.emission_energy_multiplier = 2.0
	ModelKit.part(self, ModelKit.sphere(0.36), _core_mat, Vector3(0, 1.32, -1.95))
	ModelKit.part(self, ModelKit.torus(0.38, 0.48), gold, Vector3(0, 1.32, -1.95), Vector3(PI / 2, 0, 0))
	# The monitor: a deep old casing, a black bezel and the screen.
	ModelKit.part(self, ModelKit.box(Vector3(5.2, 3.6, 2.2)), casing, Vector3(0, SCREEN_Y, 0.45))
	ModelKit.part(self, ModelKit.box(Vector3(4.9, 3.15, 0.1)), bezel, Vector3(0, SCREEN_Y, -0.66))
	ModelKit.part(self, ModelKit.box(Vector3(1.6, 0.9, 1.4)), casing, Vector3(0, 1.0, 0.5))  # its neck
	_viewport = SubViewport.new()
	_viewport.size = AiScreen.SIZE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen = AiScreen.new()
	_viewport.add_child(screen)
	add_child(_viewport)
	var quad := QuadMesh.new()
	quad.size = Vector2(SCREEN_W, SCREEN_H)
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_screen_mat.albedo_texture = _viewport.get_texture()
	var shown := MeshInstance3D.new()
	shown.mesh = quad
	shown.material_override = _screen_mat
	shown.position = Vector3(0, SCREEN_Y, -0.72)
	shown.rotation.y = PI  # the quad faces +Z; the screen faces -Z
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	# The shrine round it: lacquered posts and a curved tiled roof.
	for side: float in [-1.0, 1.0]:
		ModelKit.part(self, ModelKit.cyl(0.16, 0.18, 5.3), lacquer, Vector3(side * 2.75, 2.65, -0.7))
		# Server towers beside the screen, with blinking lights.
		ModelKit.part(self, ModelKit.box(Vector3(0.9, 4.2, 1.3)), jade_dark, Vector3(side * 2.05, 2.1, 1.25))
		for k in 7:
			var led := MeshInstance3D.new()
			led.mesh = ModelKit.box(Vector3(0.5, 0.08, 0.05))
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color("6dffb0")
			led.material_override = m
			led.position = Vector3(side * 2.05, 0.7 + float(k) * 0.5, 0.58)
			add_child(led)
			_led_mats.append(m)
			_rack_lights.append(led)
	var roof := ModelKit.pivot(self, Vector3(0, 5.35, 0.2))
	ModelKit.part(roof, ModelKit.box(Vector3(6.6, 0.22, 3.2)), tile, Vector3.ZERO)
	ModelKit.part(roof, ModelKit.box(Vector3(5.2, 0.5, 2.2)), tile, Vector3(0, 0.3, 0))
	ModelKit.part(roof, ModelKit.box(Vector3(5.6, 0.12, 0.14)), gold, Vector3(0, 0.6, 0))
	for side: float in [-1.0, 1.0]:
		# The eaves curl up at the corners.
		ModelKit.part(roof, ModelKit.box(Vector3(1.0, 0.16, 3.3)), tile, Vector3(side * 3.55, 0.2, 0), Vector3(0, 0, side * 0.35))
		ModelKit.part(roof, ModelKit.sphere(0.16), gold, Vector3(side * 4.0, 0.45, -1.6))
	# The seal on the roof: 劳, labour.
	var seal := Label3D.new()
	seal.text = "劳"
	seal.font = UiStyle.glyph_font()
	seal.font_size = 96
	seal.pixel_size = 0.008
	seal.modulate = Color("ffd97a")
	seal.outline_modulate = Color("6e1712")
	seal.outline_size = 18
	seal.position = Vector3(0, 5.55, -1.45)
	seal.rotation.y = PI
	add_child(seal)
	# Cables trailing off behind it like vines.
	var cable := ModelKit.mat(Color("101314"))
	var vine := ModelKit.mat(Color("23493a"))
	for k in 5:
		var x := lerpf(-1.8, 1.8, float(k) / 4.0)
		var pts: Array[Vector3] = [Vector3(x, 1.5, 1.4), Vector3(x * 1.2, 0.6, 2.4), Vector3(x * 1.5, 0.12, 3.2),
			Vector3(x * 1.9 + sin(float(k)) * 0.6, 0.1, 4.8), Vector3(x * 2.4, 0.08, 6.2)]
		ModelKit.chain(self, cable if k % 2 == 0 else vine, pts, 0.12, 0.09)


func set_mood(mood: String) -> void:
	screen.mood = mood


func set_prompt(text: String, shown_chars: int) -> void:
	screen.prompt = text
	screen.shown = shown_chars


func set_version(v: int) -> void:
	screen.version = v


func set_progress(k: float) -> void:
	screen.progress = clampf(k, 0.0, 1.0)


## 0 calm .. 1 red hot (its core and lights).
func set_heat(k: float) -> void:
	_heat = clampf(k, 0.0, 1.0)


## A flash of the core and lights when struck.
func flash(k := 1.0) -> void:
	_flash = maxf(_flash, k)


func tick(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	screen.tick(delta)
	var calm := Color("6dffb0")
	var hot := Color("ff4a2a")
	var c := calm.lerp(hot, _heat)
	_core_mat.albedo_color = c
	_core_mat.emission = c
	_core_mat.emission_energy_multiplier = 1.6 + 1.2 * sin(_t * (3.0 + _heat * 9.0)) * 0.5 + _flash * 3.0
	for i in _led_mats.size():
		var on := fmod(_t * (2.0 + float(i % 5)) + float(i) * 0.37, 1.0) < 0.6
		_led_mats[i].albedo_color = (c if on else Color(c, 1.0).darkened(0.75)).lerp(Color.WHITE, _flash * 0.6)
	_screen_mat.albedo_color = Color.WHITE.lerp(Color(1.6, 1.6, 1.6), _flash)
