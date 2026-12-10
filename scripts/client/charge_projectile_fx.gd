class_name ChargeProjectileFx
extends Node3D
## The halfway-release projectiles (docs/halfway-charge-projectiles.md), client only.
##
## Each shot is a chunky, ink-outlined element model (its Art, local forward -Z)
## flown at the shot's position, with a soft aura behind it and an ink blot on the
## floor under it. A dry-brush trail and the element's own particles stay behind in
## world space. Casting, a Parry (each boost) and the shot being spent each splash
## an ensō ring; every boost also hangs a gold ensō round the shot and makes it
## bigger, hotter and busier.
##
## Cost per shot in flight: the Art's merged mesh and its ink hull (plus a pair for
## each moving part), aura, blot, trail and one MultiMesh of particles, about 10 to
## 14 draw calls; all brush strokes share one material (their looks are instance
## uniforms).

## [title, main colour, light colour, spin (unused since round 1)]. title() is the
## name the charge bar shows.
const STYLES := {
	"panda": ["Bamboo Gale", Color("9ce775"), Color("eaffbf"), 1.7],
	"bear": ["River Breaker", Color("329edc"), Color("d3faff"), -0.5],
	"rhino": ["Forge Bolt", Color("ed602a"), Color("ffcd77"), 4.0],
	"elephant": ["Rain Squall", Color("637fcb"), Color("c2dfff"), 0.0],
	"tiger": ["Ember Slash", Color("ff5b24"), Color("ffde78"), -0.8],
	"monkey": ["Golden Nimbus", Color("f5b432"), Color("fff3a7"), 2.8],
	"crane": ["Lotus Fan", Color("ee70aa"), Color("ffe6f4"), -2.0],
	"kangaroo": ["Red Dust Jab", Color("d13b39"), Color("ffc790"), 1.2],
	"rabbit": ["Neon Riff", Color("e447d1"), Color("73faff"), 0.6],
	"mouse": ["Saffron Spark", Color("ffbd28"), Color("ffffa6"), 5.2],
	"frog": ["Lily Skipper", Color("44bd94"), Color("bdf8dd"), 1.5],
	"duck": ["Paper Gale", Color("e54c45"), Color("fff3cf"), 5.8],
	"unicorn": ["Heartbreaker", Color("f0559f"), Color("ffd1ec"), 0.0],
}

## How each element trails and what it sheds.
##   trail: brush width; wisps: thin strokes twisting round it; ink: outline colour
##   bits: particle kind (see _bit_mesh); rate: per second; tints: their colours
##   aura: glow size behind the Art
const ELEMENTS := {
	"panda": {"trail": 0.34, "wisps": 2, "ink": "173a12", "bits": "leaf", "rate": 24.0, "aura": 1.9,
		"tints": ["4f9a30", "7fcf4f", "c9f59a"]},
	"bear": {"trail": 0.46, "wisps": 0, "ink": "0d2a40", "bits": "drop", "rate": 38.0, "aura": 2.0,
		"tints": ["d3faff", "8fd3f5", "ffffff"]},
	"rhino": {"trail": 0.30, "wisps": 0, "ink": "1f0f0a", "bits": "spark", "rate": 46.0, "aura": 1.8,
		"tints": ["ffde78", "ffa53a", "fff6d0"]},
	"elephant": {"trail": 0.56, "wisps": 0, "ink": "1b2340", "bits": "rain", "rate": 52.0, "aura": 2.1,
		"tints": ["c2dfff", "8fb0ff", "eef6ff"]},
	"tiger": {"trail": 0.48, "wisps": 2, "ink": "3a0c04", "bits": "ember", "rate": 40.0, "aura": 2.0,
		"tints": ["ffde78", "ff8a2a", "ff5b24"]},
	"monkey": {"trail": 0.46, "wisps": 2, "ink": "4a2408", "bits": "puff", "rate": 22.0, "aura": 2.0,
		"tints": ["fff3a7", "f5c242", "ffe07a"]},
	"crane": {"trail": 0.38, "wisps": 2, "ink": "4a1230", "bits": "petal", "rate": 24.0, "aura": 1.9,
		"tints": ["ee70aa", "ffe6f4", "f7a6c9"]},
	"kangaroo": {"trail": 0.54, "wisps": 0, "ink": "380a10", "bits": "puff", "rate": 40.0, "aura": 1.8,
		"tints": ["d9a27a", "c48a62", "ead0b0"]},
	"rabbit": {"trail": 0.36, "wisps": 2, "ink": "2a0830", "bits": "note", "rate": 13.0, "aura": 2.0,
		"tints": ["73faff", "ff6fe8"]},
	"mouse": {"trail": 0.28, "wisps": 2, "ink": "3a2402", "bits": "spark", "rate": 48.0, "aura": 1.9,
		"tints": ["ffffa6", "ffd23a", "ffffff"]},
	"frog": {"trail": 0.30, "wisps": 0, "ink": "0c2a1c", "bits": "drop", "rate": 8.0, "aura": 1.7,
		"tints": ["bdf8dd", "6fd6b0", "ffffff"]},
	"duck": {"trail": 0.36, "wisps": 2, "ink": "3a0d0a", "bits": "paper", "rate": 18.0, "aura": 1.9,
		"tints": ["fff3cf", "e54c45", "f7d9a0"]},
	"unicorn": {"trail": 0.4, "wisps": 2, "ink": "4a0f3a", "bits": "twinkle", "rate": 26.0, "aura": 2.0,
		"tints": ["ffffff", "ffd1ec", "ff8cc6", "c6adf1"]},
}

const SHOT_Y := 0.85  ## the Art's centre above the floor
const ART_SCALE := 1.15
const TRAIL_TIME := 0.16  ## seconds of flight the trail spans
const TRAIL_SAMPLES := 14
const MAX_BITS := 56  ## particles per shot
const LINGER := 0.9  ## seconds a spent shot's trail and particles take to go
const BOOST_STEPS := 4  ## boosts that still change the look
const GOLD := Color("ffd24a")
## Per particle kind: how fast it falls (negative rises) and how quickly the air slows it.
const BIT_GRAVITY := {"leaf": 1.6, "petal": 1.2, "paper": 1.4, "drop": 9.0, "spark": 8.0, "rain": 0.0,
	"ember": -1.0, "puff": -0.4, "note": -0.6, "twinkle": -0.3}
const BIT_DRAG := {"leaf": 3.0, "petal": 3.0, "paper": 3.0, "puff": 4.0, "note": 1.5, "ember": 2.0, "twinkle": 2.5}
const FLAT := 1.0  ## Kit glow flag: lit evenly and bright, no toon shading

static var _toon: ShaderMaterial
static var _stroke: Shader
static var _stroke_shared: ShaderMaterial
static var _glow: Shader
static var _outline: Shader
static var _ring_mesh: ArrayMesh
static var _quad: QuadMesh
static var _plane: PlaneMesh

var _shots: Dictionary = {}  ## id -> Shot
var _fading: Array[Shot] = []  ## spent shots whose trail and particles still fade
var _rings: Array[Dictionary] = []  ## ensō splashes: node, age, life, from, to, dry
var _templates: Dictionary = {}  ## animal -> hidden Art to duplicate
var _bit_meshes: Dictionary = {}  ## particle kind -> Mesh
var _rng := RandomNumberGenerator.new()


## One shot in flight (or fading out once spent).
class Shot:
	var animal := ""
	var root: Node3D  ## at the shot, turned to its heading, scaled by boosts
	var art: Node3D
	var bodies: Array[GeometryInstance3D] = []  ## take the flash
	var aura: MeshInstance3D
	var halos: Array[MeshInstance3D] = []  ## one gold ensō per boost
	var fx: Node3D  ## world space: trail, particles, blot
	var blot: MeshInstance3D
	var trail_mesh: ImmediateMesh
	var bits: MultiMesh
	var history: Array[Vector4] = []  ## x, y, z, age
	var parts: Array[Bit] = []
	var age := 0.0
	var dir := Vector2.ZERO
	var boosts := 0
	var flash := 0.0
	var owed := 0.0  ## particles due
	var tick := 0.0  ## flicker clock
	var hop := 0  ## Lily Skipper's landings so far
	var spent := -1.0  ## seconds since spent, or -1 in flight
	var at := Vector3.ZERO


class Bit:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var age := 0.0
	var life := 0.5
	var axis := Vector3.UP
	var spin := 0.0
	var size := 1.0
	var color := Color.WHITE


static func title(animal: String) -> String:
	return STYLES.get(animal, STYLES["tiger"])[0]


func _init() -> void:
	_rng.seed = 7177


func clear() -> void:
	for s: Shot in _shots.values():
		s.root.queue_free()
		s.fx.queue_free()
	for s in _fading:
		s.fx.queue_free()
	for r in _rings:
		(r["node"] as Node).queue_free()
	_shots.clear()
	_fading.clear()
	_rings.clear()


## ground: the arena hazard, for the height of a Golf-Fu course under each shot.
func show_shots(shots: Array, delta: float, ground: Hazard = null) -> void:
	var seen := {}
	for data: Array in shots:
		var id := int(data[0])
		seen[id] = true
		var animal := String(data[1])
		if not STYLES.has(animal):
			animal = "tiger"
		var at := Vector3(float(data[2]), SHOT_Y, float(data[3]))
		if ground != null:
			at.y += ground.ground_height(at)
		var dir := Vector2(float(data[4]), float(data[5]))
		var boosts := int(data[6]) if data.size() > 6 else 0
		if not _shots.has(id):
			_shots[id] = _spawn(animal, at, dir)
		_fly(_shots[id] as Shot, at, dir, boosts, delta)
	for id: int in _shots.keys():
		if not seen.has(id):
			var s: Shot = _shots[id]
			_shots.erase(id)
			_spend(s)
	for s: Shot in _shots.values():
		_update_fx(s, delta)
	for i in range(_fading.size() - 1, -1, -1):
		var s := _fading[i]
		s.spent += delta
		_update_fx(s, delta)
		if s.spent > LINGER:
			s.fx.queue_free()
			_fading.remove_at(i)
	_update_rings(delta)


# --- A shot's life ------------------------------------------------------------

func _spawn(animal: String, at: Vector3, dir: Vector2) -> Shot:
	_ensure_shared()
	var s := Shot.new()
	s.animal = animal
	s.dir = dir
	s.at = at
	var style: Array = STYLES[animal]
	var el: Dictionary = ELEMENTS[animal]
	s.root = Node3D.new()
	add_child(s.root)
	s.root.position = at
	s.root.rotation.y = atan2(-dir.x, -dir.y)
	if not _templates.has(animal):
		var template := _make(animal)
		template.hide()
		add_child(template)
		_templates[animal] = template
	s.art = (_templates[animal] as Node3D).duplicate() as Node3D
	s.art.name = "Art"
	s.art.show()
	s.art.scale = Vector3.ONE * ART_SCALE
	s.root.add_child(s.art)
	for n in s.art.find_children("*", "MeshInstance3D", true, false):
		if n.name != "Ink":
			s.bodies.append(n as GeometryInstance3D)
	s.aura = _soft(s.root, _quad, true, Color(style[2] as Color, 0.5))
	s.aura.scale = Vector3.ONE * float(el["aura"])
	for i in BOOST_STEPS:
		var halo := MeshInstance3D.new()
		halo.mesh = _ring_mesh
		halo.material_override = _stroke_mat()
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position.y = -0.12 + 0.03 * i
		halo.scale = Vector3.ONE * (0.78 + 0.13 * i)
		halo.rotation.y = i * 2.1
		halo.set_instance_shader_parameter("tint", [GOLD, Color("fff0b0"), Color("ffb02a"), Color("ffffff")][i])
		halo.set_instance_shader_parameter("dry", 0.75)
		halo.hide()
		s.root.add_child(halo)
		s.halos.append(halo)
	s.fx = Node3D.new()
	add_child(s.fx)
	s.blot = _soft(s.fx, _plane, false, Color(0.07, 0.05, 0.04, 0.42))
	s.blot.scale = Vector3.ONE * 1.7
	s.trail_mesh = ImmediateMesh.new()
	var trail := MeshInstance3D.new()
	trail.mesh = s.trail_mesh
	trail.material_override = _stroke_mat()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.set_instance_shader_parameter("dry", 0.75)
	s.fx.add_child(trail)
	s.bits = MultiMesh.new()
	s.bits.transform_format = MultiMesh.TRANSFORM_3D
	s.bits.use_colors = true
	s.bits.mesh = _bit_mesh(String(el["bits"]))
	s.bits.instance_count = MAX_BITS
	s.bits.visible_instance_count = 0
	var bits := MultiMeshInstance3D.new()
	bits.multimesh = s.bits
	bits.material_override = _toon
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bits.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 30, 120))
	s.fx.add_child(bits)
	# The cast: a splash of the element's colour and a puff of its bits.
	_splash(at + Vector3(0, -0.1, 0), style[1] as Color, 0.3, 1.5, 0.28, 0.4)
	_burst(s, 8, 2.5)
	s.flash = 0.6
	return s


func _fly(s: Shot, at: Vector3, dir: Vector2, boosts: int, delta: float) -> void:
	s.age += delta
	s.tick += delta
	if s.dir != dir:
		s.root.position = at  # Parried: it turns on the spot
	s.dir = dir
	s.root.position = s.root.position.lerp(at, 1.0 - exp(-38.0 * delta))
	s.at = s.root.position
	s.root.rotation.y = atan2(-dir.x, -dir.y)
	if boosts > s.boosts:
		_boosted(s, boosts)
	s.boosts = boosts
	var b := mini(boosts, BOOST_STEPS)
	s.root.scale = Vector3.ONE * (1.0 + 0.1 * b + 0.12 * s.flash)
	for i in BOOST_STEPS:
		var halo := s.halos[i]
		halo.visible = i < b
		if halo.visible:
			halo.rotation.y += delta * (7.0 if i % 2 == 0 else -5.0) * (1.0 + 0.2 * i)
	var style: Array = STYLES[s.animal]
	var el: Dictionary = ELEMENTS[s.animal]
	var tint := (style[2] as Color).lerp(GOLD, 0.7 * b / float(BOOST_STEPS))
	s.aura.set_instance_shader_parameter("tint", Color(tint, 0.6 - 0.02 * b + 0.3 * s.flash))
	s.aura.scale = Vector3.ONE * float(el["aura"]) * (1.0 + 0.06 * sin(s.age * 21.0) + 0.05 * b)
	if s.flash > 0.0:
		s.flash = maxf(0.0, s.flash - delta * 4.0)
		for body in s.bodies:
			body.set_instance_shader_parameter("flash", s.flash)
	_animate(s, delta)


## A Parry sent it back faster: a gold ensō, a flash and a spray of its bits.
func _boosted(s: Shot, boosts: int) -> void:
	_splash(s.at + Vector3(0, -0.1, 0), GOLD, 0.5, 2.3, 0.3, 0.2)
	_splash(s.at + Vector3(0, -0.06, 0), STYLES[s.animal][1] as Color, 0.3, 1.6, 0.22, 0.5)
	_burst(s, 10 + 2 * mini(boosts, BOOST_STEPS), 4.0)
	s.flash = 1.0


## Gone (it hit, or ran out of reach): the Art pops in a splash and the trail and
## bits fade where they are.
func _spend(s: Shot) -> void:
	_splash(s.at + Vector3(0, -0.1, 0), STYLES[s.animal][1] as Color, 0.4, 1.7, 0.3, 0.5)
	_burst(s, 12, 3.2)
	s.root.queue_free()
	s.blot.hide()
	s.spent = 0.0
	_fading.append(s)


func _animate(s: Shot, delta: float) -> void:
	var t := s.age
	var art := s.art
	match s.animal:
		"panda":
			(art.get_node("Spin") as Node3D).rotation.y = -t * 15.0
			art.rotation.z = 0.12 * sin(t * 9.0)
		"bear":
			var fish := art.get_node("Fish") as Node3D
			fish.position.y = 0.14 + 0.07 * sin(t * 15.0)
			fish.rotation.x = 0.2 * cos(t * 15.0)
			fish.rotation.y = 0.12 * sin(t * 24.0 + 1.3)
			(fish.get_node("Tail") as Node3D).rotation.y = 0.6 * sin(t * 24.0)
		"rhino":
			art.rotation.z = t * 7.0
		"elephant":
			art.scale = Vector3(1.0 + 0.05 * sin(t * 11.0), 1.0, 1.0 + 0.05 * cos(t * 9.0))
			if s.tick > 0.05:
				s.tick = 0.0
				var lit := _rng.randf() < 0.55
				(art.get_node("BoltL") as Node3D).visible = lit and _rng.randf() < 0.7
				(art.get_node("BoltR") as Node3D).visible = lit and _rng.randf() < 0.7
		"tiger":
			if s.tick > 0.04:
				s.tick = 0.0
				var flames := art.get_node("Flames") as Node3D
				flames.scale = Vector3(1.0, 1.0 + _rng.randf_range(-0.2, 0.3), _rng.randf_range(0.7, 1.25))
			art.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 30.0))
		"monkey":
			art.rotation.y = 0.14 * sin(t * 6.0)
			art.position.y = 0.07 * sin(t * 9.0)
		"crane":
			(art.get_node("Spin") as Node3D).rotation.y = t * 11.0
		"kangaroo":
			art.position.z = -0.14 * pow(absf(sin(t * 11.0)), 4.0)
			art.rotation.z = 0.22 * sin(t * 7.0)
		"rabbit":
			for i in 3:
				var wave := art.get_node("Wave%d" % i) as Node3D
				var p := fmod(t * 3.2 + i / 3.0, 1.0)
				wave.position.z = -0.1 - 0.45 * p
				wave.scale = Vector3.ONE * (0.5 + 0.6 * p) * (1.0 - smoothstep(0.7, 1.0, p))
			(art.get_node("Pick") as Node3D).scale = Vector3.ONE * (1.0 + 0.1 * pow(absf(sin(t * 10.0)), 6.0))
		"mouse":
			if s.tick > 0.045:
				s.tick = 0.0
				for i in 3:
					var arc := art.get_node("Arc%d" % i) as Node3D
					arc.visible = _rng.randf() < 0.6
					arc.rotation.y = _rng.randf() * TAU
			(art.get_node("Orb") as Node3D).scale = Vector3.ONE * (0.9 + 0.2 * _rng.randf())
		"frog":
			# A stone skipping: each landing rings the floor and splashes.
			var rate := 6.5
			var bounce := absf(sin(t * PI * rate))
			var pad := art.get_node("Pad") as Node3D
			pad.position.y = -0.55 + 0.6 * bounce
			pad.rotation.x = 0.35 * cos(t * PI * rate) * signf(sin(t * PI * rate))
			var landings := int(t * rate)
			if landings > s.hop:
				s.hop = landings
				_splash(Vector3(s.at.x, 0.04, s.at.z), Color("bdf8dd"), 0.25, 1.1, 0.55, 0.3)
				_burst(s, 5, 2.0, Vector3(0, -0.6, 0))
		"duck":
			(art.get_node("Tilt/Spin") as Node3D).rotation.y = t * 13.0
		"unicorn":
			# A heartbeat (a double thump), a rocking roll, the sparkles circling it.
			var beat := fmod(t * 2.4, 1.0)
			var thump := exp(-pow((beat - 0.1) / 0.06, 2.0)) + 0.6 * exp(-pow((beat - 0.32) / 0.06, 2.0))
			(art.get_node("Gem") as Node3D).scale = Vector3.ONE * (1.0 + 0.16 * thump)
			art.rotation.z = 0.2 * sin(t * 5.0)
			(art.get_node("Orbit") as Node3D).rotation.y = t * 8.0


# --- Trail, particles and splashes -------------------------------------------

func _update_fx(s: Shot, delta: float) -> void:
	var alive := s.spent < 0.0
	for i in s.history.size():
		var h := s.history[i]
		h.w += delta
		s.history[i] = h
	if alive:
		var p := s.root.position + Vector3(0, -0.12, 0)
		s.history.append(Vector4(p.x, p.y, p.z, 0.0))
		s.blot.position = Vector3(p.x, 0.08, p.z)
	while s.history.size() > 2 and s.history[0].w > TRAIL_TIME:
		s.history.remove_at(0)
	_draw_trail(s)
	if alive:
		var el: Dictionary = ELEMENTS[s.animal]
		s.owed += delta * float(el["rate"]) * (1.0 + 0.5 * mini(s.boosts, BOOST_STEPS))
		while s.owed >= 1.0:
			s.owed -= 1.0
			_emit(s)
	_step_bits(s, delta)


func _draw_trail(s: Shot) -> void:
	var m := s.trail_mesh
	m.clear_surfaces()
	var n := s.history.size()
	if n < 2:
		return
	var fade := 1.0 if s.spent < 0.0 else maxf(0.0, 1.0 - s.spent / 0.35)
	if fade <= 0.0:
		return
	# Even samples from the head (newest) back to the tail.
	var pts: Array[Vector3] = []
	var lengths: Array[float] = [0.0]
	for i in range(n - 1, -1, -1):
		var h := s.history[i]
		pts.append(Vector3(h.x, h.y, h.z))
		if pts.size() > 1:
			lengths.append(lengths.back() + pts[-1].distance_to(pts[-2]))
	var total: float = lengths.back()
	if total < 0.05:
		return
	var style: Array = STYLES[s.animal]
	var el: Dictionary = ELEMENTS[s.animal]
	var main: Color = style[1]
	var light: Color = style[2]
	var b := mini(s.boosts, BOOST_STEPS)
	var width := 1.3 * float(el["trail"]) * (1.0 + 0.22 * b) * (0.6 + 0.4 * fade)
	var samples: Array[Vector3] = []
	var sides: Array[Vector3] = []
	var k := 0
	for j in TRAIL_SAMPLES:
		var d := total * j / float(TRAIL_SAMPLES - 1)
		while k < lengths.size() - 2 and lengths[k + 1] < d:
			k += 1
		var span := maxf(lengths[k + 1] - lengths[k], 0.0001)
		samples.append(pts[k].lerp(pts[k + 1], clampf((d - lengths[k]) / span, 0.0, 1.0)))
		var along := (pts[k] - pts[k + 1])
		along.y = 0.0
		sides.append(Vector3(-along.z, 0, along.x).normalized() if along.length() > 0.0001 else Vector3.RIGHT)
	var edge := main.lerp(GOLD, b * 0.15)
	# The main stroke in two halves: the element's colour at the edges, light down the middle.
	for half in 2:
		m.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in TRAIL_SAMPLES:
			var u := j / float(TRAIL_SAMPLES - 1)
			var w := width * pow(1.0 - u, 0.55) * (0.75 + 0.25 * sin(u * 9.0 + s.age * 20.0))
			var a := fade * pow(1.0 - u, 0.8)
			var c := samples[j]
			var side := sides[j] * (-1.0 if half == 0 else 1.0)
			m.surface_set_color(Color(light, a * 0.95))
			m.surface_set_uv(Vector2(u, 0.5))
			m.surface_add_vertex(c)
			m.surface_set_color(Color(edge, a * 0.85))
			m.surface_set_uv(Vector2(u, 0.0 if half == 0 else 1.0))
			m.surface_add_vertex(c + side * w)
		m.surface_end()
	# Wisps: thin strokes twisting round the main one, wider apart towards the tail.
	var wisps := int(el["wisps"])
	for w_i in wisps:
		m.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in TRAIL_SAMPLES:
			var u := j / float(TRAIL_SAMPLES - 1)
			var phase := s.age * 17.0 - u * 7.0 + w_i * PI
			var c := samples[j] + sides[j] * sin(phase) * width * (0.5 + 1.1 * u) + Vector3.UP * cos(phase) * 0.12
			var w := width * 0.22 * (1.0 - u)
			var a := fade * (1.0 - u) * 0.9
			m.surface_set_color(Color(light if w_i == 0 else main.lightened(0.25), a))
			m.surface_set_uv(Vector2(u, 0.0))
			m.surface_add_vertex(c - sides[j] * w)
			m.surface_set_uv(Vector2(u, 1.0))
			m.surface_add_vertex(c + sides[j] * w)
		m.surface_end()


func _emit(s: Shot, speed := 1.0, offset := Vector3.ZERO) -> void:
	if s.parts.size() >= MAX_BITS:
		return
	var el: Dictionary = ELEMENTS[s.animal]
	var kind := String(el["bits"])
	var tints: Array = el["tints"]
	var b := Bit.new()
	var turn := s.root.global_transform.basis.orthonormalized() if s.spent < 0.0 else Basis()
	var rand := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	b.pos = s.at + turn * (Vector3(0, 0, 0.3) + rand * 0.35) + offset
	b.vel = rand * speed * 1.4
	b.color = Color(String(tints[_rng.randi() % tints.size()]))
	b.axis = rand.normalized() if rand.length() > 0.01 else Vector3.UP
	b.spin = _rng.randf_range(-12, 12)
	b.size = _rng.randf_range(1.05, 1.7)
	b.life = _rng.randf_range(0.4, 0.7)
	match kind:
		"spark":
			b.vel = rand * 4.5 * speed + Vector3.UP * 1.5
			b.life = _rng.randf_range(0.18, 0.35)
		"rain":
			b.pos = s.at + turn * Vector3(_rng.randf_range(-0.5, 0.5), -0.2, _rng.randf_range(-0.5, 0.4))
			b.vel = Vector3(0, -8.0, 0) + rand * 0.4
			b.life = 0.45
		"ember":
			b.vel = rand * 1.2 * speed + Vector3.UP * 1.6
		"drop":
			b.vel = rand * 1.8 * speed + Vector3.UP * 2.2
		"note":
			b.vel = Vector3(rand.x, 1.2, rand.z) * speed
			b.life = 0.75
			b.spin = 0.0
		"puff":
			b.vel = rand * 0.9 * speed
			b.size = _rng.randf_range(1.1, 2.0)
		"twinkle":
			b.vel = rand * 1.1 * speed + Vector3.UP * 0.6
			b.life = _rng.randf_range(0.45, 0.8)
			b.spin = _rng.randf_range(-4, 4)
	s.parts.append(b)


## A ring of bits thrown outward, at a cast, a Parry or the end.
func _burst(s: Shot, count: int, speed: float, offset := Vector3.ZERO) -> void:
	for i in count:
		_emit(s, speed, offset)


func _step_bits(s: Shot, delta: float) -> void:
	var kind := String(ELEMENTS[s.animal]["bits"])
	var gravity := float(BIT_GRAVITY.get(kind, 2.0))
	var drag := float(BIT_DRAG.get(kind, 0.6))
	var i := 0
	while i < s.parts.size():
		var b := s.parts[i]
		b.age += delta
		if b.age >= b.life or (b.pos.y < 0.03 and kind in ["rain", "drop"]):
			s.parts.remove_at(i)
			continue
		b.vel.y -= gravity * delta
		b.vel *= exp(-drag * delta)
		if kind in ["leaf", "petal", "paper"]:
			b.vel.x += sin(b.age * 11.0 + b.spin) * 3.0 * delta
		b.pos += b.vel * delta
		i += 1
	var mm := s.bits
	mm.visible_instance_count = s.parts.size()
	for j in s.parts.size():
		var b := s.parts[j]
		var u := b.age / b.life
		var size := b.size * (pow(1.0 - u, 0.6) if kind != "puff" else sin(PI * minf(1.0, u * 1.2 + 0.1)))
		var bb: Basis
		if kind in ["spark", "rain"] and b.vel.length() > 0.1:
			var up := Vector3.UP if absf(b.vel.normalized().y) < 0.95 else Vector3.FORWARD
			bb = Basis.looking_at(b.vel, up) * Basis.from_scale(Vector3(size, size, size * clampf(b.vel.length() * 0.25, 0.8, 2.6)))
		elif kind == "note":
			bb = Basis(Vector3.UP, b.age * 3.0 + b.axis.x * 3.0) * Basis.from_scale(Vector3.ONE * size * 1.2)
		else:
			bb = Basis(b.axis, b.age * b.spin) * Basis.from_scale(Vector3.ONE * maxf(size, 0.001))
		var c := b.color
		if kind in ["ember", "spark"] and _rng.randf() < 0.25:
			c = c.lightened(0.5)
		mm.set_instance_transform(j, Transform3D(bb, b.pos))
		mm.set_instance_color(j, c)


## An ensō: a brush ring that opens out from r0 to r1 over life seconds and dries up.
func _splash(at: Vector3, color: Color, r0: float, r1: float, life: float, dry: float) -> void:
	_ensure_shared()
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _stroke_mat()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = at
	ring.rotation.y = _rng.randf() * TAU
	ring.scale = Vector3.ONE * r0
	ring.set_instance_shader_parameter("tint", color)
	add_child(ring)
	_rings.append({"node": ring, "age": 0.0, "life": life, "from": r0, "to": r1, "dry": dry})


func _update_rings(delta: float) -> void:
	for i in range(_rings.size() - 1, -1, -1):
		var r := _rings[i]
		r["age"] = float(r["age"]) + delta
		var u := float(r["age"]) / float(r["life"])
		var ring := r["node"] as MeshInstance3D
		if u >= 1.0:
			ring.queue_free()
			_rings.remove_at(i)
			continue
		ring.scale = Vector3.ONE * lerpf(float(r["from"]), float(r["to"]), 1.0 - pow(1.0 - u, 3.0))
		ring.set_instance_shader_parameter("fade", pow(1.0 - u, 1.3))
		ring.set_instance_shader_parameter("dry", lerpf(float(r["dry"]), 1.0, u))


# --- Shared materials and meshes ----------------------------------------------

const _LIN := """
vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
"""

## Toon: three flat tones from a fixed light, an inked rim; UV.x 1 parts stay flat and bright.
const _TOON := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
instance uniform float flash = 0.0;
%s
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(n, normalize(vec3(-0.3, 1.0, 0.45)));
	float tone = mix(0.66, 1.0, smoothstep(-0.2, 0.0, l)) + 0.12 * smoothstep(0.72, 0.85, l);
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	tone *= 1.0 - 0.22 * smoothstep(0.55, 0.95, rim);
	vec3 base = lin(COLOR.rgb);
	vec3 col = mix(base * tone, base * 1.1 + 0.03, clamp(UV.x, 0.0, 1.0));
	ALBEDO = mix(col, vec3(1.0, 0.96, 0.82), flash);
}
"""

## The ink hull: the model grown along its smoothed normals, back faces only, a
## steady width on screen whatever the distance.
const _OUTLINE := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;
uniform vec4 ink : source_color = vec4(0.08, 0.06, 0.05, 1.0);
uniform float width = 0.0034;
void vertex() {
	float s = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float d = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	VERTEX += NORMAL * width * clamp(d, 2.0, 40.0) / s;
}
void fragment() {
	ALBEDO = ink.rgb;
}
"""

## A dry brush stroke: UV.x runs along it (bristles break up towards 1, by dry),
## UV.y across it.
const _STROKE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float fade = 1.0;
instance uniform float dry = 0.4;
%s
void fragment() {
	float bristle = noise(vec2(UV.y * 24.0, UV.x * 3.0)) * 0.65 + noise(vec2(UV.y * 57.0, UV.x * 8.0)) * 0.35;
	float edge = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	float t = UV.x * dry;
	float keep = smoothstep(t - 0.1, t + 0.06, bristle * 0.9 + 0.12);
	vec4 c = COLOR;
	ALBEDO = lin(c.rgb) * tint.rgb * (0.86 + 0.24 * bristle);
	ALPHA = clamp(c.a * tint.a * fade * edge * keep, 0.0, 1.0);
}
"""

## A soft round glow: billboarded and pushed behind its centre (the aura), or lying
## flat (the ink blot under a shot).
const _GLOW := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0);
uniform bool billboard = true;
%s
void vertex() {
	if (billboard) {
		vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float s = length(MODEL_MATRIX[0].xyz);
		vec3 v = c + vec3(VERTEX.xy * s, 0.0) + normalize(c) * 0.9;
		POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	}
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float ragged = noise(vec2(atan(p.y, p.x) * 2.5, 3.0)) * 0.22;
	float d = length(p) + (billboard ? 0.0 : ragged);
	float a = 1.0 - smoothstep(billboard ? 0.15 : 0.35, 1.0, d);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * a * (billboard ? a : 1.0);
}
"""


func _ensure_shared() -> void:
	if _toon != null:
		return
	var toon := Shader.new()
	toon.code = _TOON % _LIN
	_toon = ShaderMaterial.new()
	_toon.shader = toon
	_stroke = Shader.new()
	_stroke.code = _STROKE % _LIN
	_stroke_shared = ShaderMaterial.new()
	_stroke_shared.shader = _stroke
	_glow = Shader.new()
	_glow.code = _GLOW % _LIN
	_outline = Shader.new()
	_outline.code = _OUTLINE
	_quad = QuadMesh.new()
	_plane = PlaneMesh.new()
	_plane.size = Vector2.ONE
	# The ensō's ring: UV.x round it, UV.y from its inside to its outside.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	for i in segs:
		for c: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i, 1), Vector2(i + 1, 0), Vector2(i + 1, 1),
				Vector2(i, 1)]:
			var a := TAU * c.x / segs
			var r := 0.86 + 0.14 * c.y
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(c.x / segs, c.y))
			st.add_vertex(Vector3(sin(a) * r, 0, cos(a) * r))
	_ring_mesh = st.commit()


func _stroke_mat() -> ShaderMaterial:
	return _stroke_shared


func _soft(parent: Node3D, mesh: Mesh, billboard: bool, color: Color) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = _glow
	m.set_shader_parameter("billboard", billboard)
	m.render_priority = -1 if billboard else 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("tint", color)
	parent.add_child(node)
	return node


# --- Building the models -------------------------------------------------------

## Collects one model's triangles (vertex colours, a glow flag in UV.x) and its ink
## hull, so each still part costs two draw calls whatever it is made of.
class Kit:
	var st := SurfaceTool.new()
	var hull_p := PackedVector3Array()
	var hull_n := PackedVector3Array()
	var count := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	## A triangle, wound to face along the normals it is given.
	func tri(p: Array[Vector3], n: Array[Vector3], c: Array[Color], glow: float, ink: bool) -> void:
		var face := (p[0] - p[2]).cross(p[0] - p[1])
		if face.length_squared() < 1e-12:
			return
		var order := [0, 1, 2] if face.dot(n[0] + n[1] + n[2]) >= 0.0 else [0, 2, 1]
		for k in order:
			st.set_normal(n[k])
			st.set_color(c[k])
			st.set_uv(Vector2(glow, 0))
			st.add_vertex(p[k])
			if ink:
				hull_p.append(p[k])
				hull_n.append(n[k])
		count += 1

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3,
			ca: Color, cb: Color, cc: Color, cd: Color, glow: float, ink: bool) -> void:
		tri([a, b, c], [na, nb, nc], [ca, cb, cc], glow, ink)
		tri([b, d, c], [nb, nd, nc], [cb, cd, cc], glow, ink)

	## An ellipsoid of radii r turned by basis, shaded from col (below) to top (above),
	## the change centred at split (the normal's height).
	func blob(c: Vector3, r: Vector3, col: Color, top: Color, glow := 0.0, ink := true, basis := Basis(),
			split := 0.2, seg := 12, rings := 7) -> void:
		var pts: Array[Vector3] = []
		var nrm: Array[Vector3] = []
		var cols: Array[Color] = []
		for i in rings + 1:
			var th := PI * i / rings
			for j in seg + 1:
				var ph := TAU * j / seg
				var u := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
				var n := (basis * Vector3(u.x / r.x, u.y / r.y, u.z / r.z)).normalized()
				pts.append(c + basis * (u * r))
				nrm.append(n)
				cols.append(col.lerp(top, smoothstep(split - 0.4, split + 0.4, n.y)))
		for i in rings:
			for j in seg:
				var a := i * (seg + 1) + j
				var b := a + seg + 1
				quad(pts[a], pts[a + 1], pts[b], pts[b + 1], nrm[a], nrm[a + 1], nrm[b], nrm[b + 1],
					cols[a], cols[a + 1], cols[b], cols[b + 1], glow, ink)

	## A tube along path with a radius per point (0 closes an end), coloured col to
	## top by facing, or along cols if given.
	func tube(path: Array[Vector3], radii: Array[float], col: Color, top: Color, glow := 0.0, ink := true,
			sides := 8, cols: Array[Color] = [], closed := false) -> void:
		var rings: Array = []
		var n_pts := path.size()
		for k in n_pts:
			var prev := path[(k - 1 + n_pts) % n_pts] if closed else path[maxi(k - 1, 0)]
			var next := path[(k + 1) % n_pts] if closed else path[mini(k + 1, n_pts - 1)]
			var d := (next - prev).normalized()
			var ref := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
			var right := d.cross(ref).normalized()
			var up := right.cross(d).normalized()
			var ring: Array = []
			for j in sides + 1:
				var a := TAU * j / sides
				var n := right * cos(a) + up * sin(a)
				var base := cols[k] if cols.size() == n_pts else col
				var tint := top if cols.size() != n_pts else base.lightened(0.3)
				ring.append([path[k] + n * radii[k], n, base.lerp(tint, smoothstep(-0.2, 0.6, n.y))])
			rings.append(ring)
		var last := n_pts if closed else n_pts - 1
		for k in last:
			var r0: Array = rings[k]
			var r1: Array = rings[(k + 1) % n_pts]
			for j in sides:
				var a: Array = r0[j]
				var b: Array = r0[j + 1]
				var c: Array = r1[j]
				var e: Array = r1[j + 1]
				quad(a[0], b[0], c[0], e[0], a[1], b[1], c[1], e[1], a[2], b[2], c[2], e[2], glow, ink)
		if closed:
			return
		for end: int in [0, n_pts - 1]:
			if radii[end] < 0.002:
				continue
			var d := (path[1] - path[0]).normalized() * -1.0 if end == 0 else (path[end] - path[end - 1]).normalized()
			var ring: Array = rings[end]
			for j in sides:
				var a: Array = ring[j]
				var b: Array = ring[j + 1]
				tri([path[end], a[0], b[0]], [d, d, d], [a[2], a[2], b[2]], glow, ink)

	## An outline (x, z) extruded h high, placed by xf: top face top, sides and below col.
	func slab(outline: PackedVector2Array, h: float, xf: Transform3D, col: Color, top: Color, glow := 0.0,
			ink := true) -> void:
		var nb := xf.basis.inverse().transposed()
		var up := (nb * Vector3.UP).normalized()
		var under := col.darkened(0.12)
		var tris := Geometry2D.triangulate_polygon(outline)
		var hi: Array[Vector3] = []
		var lo: Array[Vector3] = []
		for v in outline:
			hi.append(xf * Vector3(v.x, h * 0.5, v.y))
			lo.append(xf * Vector3(v.x, -h * 0.5, v.y))
		for i in range(0, tris.size(), 3):
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			tri([hi[a], hi[b], hi[c]], [up, up, up], [top, top, top], glow, ink)
			tri([lo[a], lo[b], lo[c]], [-up, -up, -up], [under, under, under], glow, ink)
		var cw := Geometry2D.is_polygon_clockwise(outline)
		for i in outline.size():
			var j := (i + 1) % outline.size()
			var e := outline[j] - outline[i]
			var out2 := Vector2(e.y, -e.x) if not cw else Vector2(-e.y, e.x)
			var n := (nb * Vector3(out2.x, 0, out2.y)).normalized()
			# Which way is out is checked against the outline's centre, in case.
			var mid := (outline[i] + outline[j]) * 0.5
			if not Geometry2D.is_point_in_polygon(mid + out2.normalized() * -0.002, outline):
				n = -n
			quad(hi[i], hi[j], lo[i], lo[j], n, n, n, n, col, col, col, col, glow, ink)

	func node(label: String, ink: Color, toon: ShaderMaterial, outline: Shader) -> Node3D:
		var root := Node3D.new()
		root.name = label
		if count == 0:
			return root
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = st.commit()
		body.material_override = toon
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(body)
		if hull_p.is_empty():
			return root
		# Smooth the hull's normals across every corner that shares a position, so
		# the grown outline has no cracks at hard edges.
		var sums := {}
		for i in hull_p.size():
			var key := Vector3i((hull_p[i] * 2000.0).round())
			sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + hull_n[i]
		var hull := SurfaceTool.new()
		hull.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in hull_p.size():
			var key := Vector3i((hull_p[i] * 2000.0).round())
			var n := sums[key] as Vector3
			hull.set_normal(n.normalized() if n.length() > 0.0001 else hull_n[i])
			hull.add_vertex(hull_p[i])
		var line := MeshInstance3D.new()
		line.name = "Ink"
		line.mesh = hull.commit()
		var m := ShaderMaterial.new()
		m.shader = outline
		m.set_shader_parameter("ink", ink)
		line.material_override = m
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(line)
		return root


func _add(parent: Node3D, kit: Kit, label: String, ink: Color, at := Vector3.ZERO, turn := Vector3.ZERO) -> Node3D:
	var n := kit.node(label, ink, _toon, _outline)
	n.position = at
	n.rotation = turn
	parent.add_child(n)
	return n


## A leaf or petal outline from the origin along -Z: pointed at both ends, swept
## sideways by sweep at its tip.
static func _leaf(length: float, width: float, start := 0.0, sweep := 0.0, steps := 8) -> PackedVector2Array:
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for i in steps + 1:
		var t := i / float(steps)
		var z := -(start + length * t)
		var w := width * pow(sin(PI * t), 0.75) * (1.0 - 0.25 * t)
		var bend := sweep * t * t
		right.append(Vector2(bend + w, z))
		left.append(Vector2(bend - w, z))
	left.reverse()
	var out := PackedVector2Array()
	out.append_array(right)
	out.append_array(left.slice(1, left.size() - 1))
	return out


## A crescent centred on (x, z), bulging forward (-Z) over angles -spread..spread,
## thickest (thick) in its middle.
static func _crescent(center: Vector2, radius: float, spread: float, thick: float, steps := 14) -> PackedVector2Array:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in steps + 1:
		var t := i / float(steps)
		var a := lerpf(-spread, spread, t)
		var d := Vector2(sin(a), -cos(a))
		outer.append(center + d * radius)
		inner.append(center + d * (radius - thick * pow(sin(PI * t), 0.8)))
	inner.reverse()
	var out := outer
	out.append_array(inner.slice(1, inner.size() - 1))
	return out


static func _circle(radius: float, steps: int, from := 0.0, to := TAU) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps:
		var a := lerpf(from, to, i / float(steps))
		out.append(Vector2(sin(a), -cos(a)) * radius)
	return out


## A horizontal spiral round centre, from radius r0 to r1 over turns turns.
static func _spiral(center: Vector3, r0: float, r1: float, start: float, turns: float, steps := 16) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in steps:
		var t := i / float(steps - 1)
		var a := start + TAU * turns * t
		out.append(center + Vector3(cos(a), 0.03 * t, sin(a)) * lerpf(r0, r1, t))
	return out


static func _taper(n: int, r0: float, r1: float, ease_pow := 1.0) -> Array[float]:
	var out: Array[float] = []
	for i in n:
		out.append(lerpf(r0, r1, pow(i / float(n - 1), ease_pow)))
	return out


static func _xf(at: Vector3, yaw := 0.0, pitch := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), at)


func _make(animal: String) -> Node3D:
	_ensure_shared()
	var art := Node3D.new()
	var style: Array = STYLES[animal]
	var main: Color = style[1]
	var light: Color = style[2]
	var ink := Color(String(ELEMENTS[animal]["ink"]))
	var k := Kit.new()
	match animal:
		"panda":
			_bamboo_gale(art, k, ink, main, light)
		"bear":
			_river_breaker(art, k, ink)
		"rhino":
			_forge_bolt(k, main)
		"elephant":
			_rain_squall(art, k, ink, main, light)
		"tiger":
			_ember_slash(art, k, ink, main, light)
		"monkey":
			_golden_nimbus(k, main, light)
		"crane":
			_lotus_fan(art, k, ink, main, light)
		"kangaroo":
			_red_dust_jab(k, light)
		"rabbit":
			_neon_riff(art, k, ink, main, light)
		"mouse":
			_saffron_spark(art, k, ink, main, light)
		"frog":
			_lily_skipper(art, k, ink, light)
		"duck":
			_paper_gale(art, ink, main, light)
		"unicorn":
			_crystal_heart(art, k, ink, main, light)
	_add(art, k, "Core", ink)
	return art


## A pinwheel of three bamboo leaves spinning flat behind a pale crescent of wind,
## two gusts curling back round it.
func _bamboo_gale(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var spin := Kit.new()
	for i in 3:
		var xf := _xf(Vector3.ZERO, TAU * i / 3.0, 0.0, 0.0) * _xf(Vector3.ZERO, 0, 0, 0.28)
		spin.slab(_leaf(0.5, 0.15, 0.08, 0.16), 0.06, xf, Color("3f8a2a"), main)
		var rib: Array[Vector3] = []
		for j in 5:
			var t := j / 4.0
			rib.append(xf * Vector3(0.16 * pow(0.1 + 0.8 * t, 2.0), 0.035, -(0.12 + 0.42 * t)))
		spin.tube(rib, _taper(5, 0.018, 0.006), Color("2f6d25"), Color("2f6d25"), 0.0, false, 5)
	spin.tube([Vector3(0, -0.1, 0), Vector3(0, 0.1, 0)], [0.1, 0.1], Color("6fae3e"), Color("c7f08f"))
	spin.tube([Vector3(0, 0.02, 0), Vector3(0, 0.05, 0)], [0.115, 0.115], Color("3f7a2a"), Color("3f7a2a"), 0.0, false)
	_add(art, spin, "Spin", ink)
	k.slab(_crescent(Vector2(0, 0.22), 0.9, 0.8, 0.2), 0.12, _xf(Vector3(0, 0.02, 0)), main.lerp(light, 0.5), light, 0.6)
	for side: float in [-1.0, 1.0]:
		var gust: Array[Vector3] = [Vector3(side * 0.62, 0.02, -0.42), Vector3(side * 0.74, 0.04, -0.05),
			Vector3(side * 0.62, 0.07, 0.35), Vector3(side * 0.34, 0.1, 0.62), Vector3(side * 0.08, 0.12, 0.7)]
		k.tube(gust, [0.07, 0.065, 0.05, 0.03, 0.0], light, Color.WHITE, 0.8, true, 6)


## A sockeye salmon (red body, green hooked head) leaping through a bow wave.
func _river_breaker(art: Node3D, k: Kit, ink: Color) -> void:
	var water := Color("329edc")
	var foam := Color("eafcff")
	k.blob(Vector3(0, -0.24, 0.08), Vector3(0.5, 0.15, 0.74), Color("1f6fae"), Color("6cc4f0"), 0.0, true, Basis(), 0.5)
	for side: float in [-1.0, 1.0]:
		var crest: Array[Vector3] = [Vector3(0, -0.12, -0.74), Vector3(side * 0.3, -0.08, -0.5),
			Vector3(side * 0.52, -0.06, -0.05), Vector3(side * 0.5, -0.08, 0.4), Vector3(side * 0.34, -0.14, 0.74)]
		k.tube(crest, [0.03, 0.075, 0.09, 0.07, 0.0], foam, Color.WHITE, 0.7, true, 7)
		k.blob(Vector3(side * 0.56, -0.02, -0.12), Vector3(0.07, 0.07, 0.07), foam, Color.WHITE, 0.7, true)
		k.blob(Vector3(side * 0.6, 0.02, 0.18), Vector3(0.05, 0.05, 0.05), water.lightened(0.5), Color.WHITE, 0.7, true)
	var fish := Kit.new()
	var red := Color("c9362a")
	var red_top := Color("e85a3e")
	var green := Color("587a34")
	var cream := Color("ffe6c8")
	fish.blob(Vector3(0, 0.06, -0.02), Vector3(0.21, 0.19, 0.46), cream, red_top, 0.0, true, Basis(), -0.45)
	fish.blob(Vector3(0, 0.1, -0.44), Vector3(0.2, 0.18, 0.23), cream, green, 0.0, true, Basis(), -0.6)
	fish.blob(Vector3(0, 0.03, -0.62), Vector3(0.1, 0.08, 0.1), cream, Color("7d8f4a"), 0.0, true)
	for side: float in [-1.0, 1.0]:
		fish.blob(Vector3(side * 0.15, 0.16, -0.5), Vector3(0.065, 0.065, 0.065), Color.WHITE, Color.WHITE, FLAT, true)
		fish.blob(Vector3(side * 0.19, 0.18, -0.53), Vector3(0.034, 0.034, 0.034), Color("101010"), Color("101010"), FLAT, false)
		var fin := PackedVector2Array([Vector2(0, 0), Vector2(0.13, 0.08), Vector2(0.17, 0.2), Vector2(0.03, 0.13)])
		if side < 0.0:
			for i in fin.size():
				fin[i].x = -fin[i].x
		fish.slab(fin, 0.04, _xf(Vector3(side * 0.16, 0.0, -0.28)), Color("8f2a24"), red)
		for j in 3:
			fish.blob(Vector3(side * 0.08 * (j - 1), 0.245, -0.12 + 0.17 * j), Vector3(0.03, 0.015, 0.03),
				Color("4a1410"), Color("4a1410"), FLAT, false)
	var dorsal := PackedVector2Array([Vector2(0, 0.14), Vector2(0.0, -0.12), Vector2(0.08, -0.06), Vector2(0.12, 0.06), Vector2(0.1, 0.14)])
	fish.slab(dorsal, 0.04, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(0, 0.2, -0.02)), Color("8f2a24"), red)
	var tail := Kit.new()
	tail.tube([Vector3(0, 0, -0.08), Vector3(0, 0, 0.12)], [0.1, 0.06], red, red_top)
	var fan := PackedVector2Array([Vector2(0, 0.02), Vector2(0.1, 0.1), Vector2(0.22, 0.26), Vector2(0.3, 0.44),
		Vector2(0.16, 0.38), Vector2(0, 0.26), Vector2(-0.16, 0.38), Vector2(-0.3, 0.44), Vector2(-0.22, 0.26),
		Vector2(-0.1, 0.1)])
	tail.slab(fan, 0.05, _xf(Vector3(0, 0, 0.05)), Color("8f2a24"), red_top)
	var fish_node := _add(art, fish, "Fish", ink, Vector3(0, 0.16, 0))
	_add(fish_node, tail, "Tail", ink, Vector3(0, 0.06, 0.4))


## A red-hot rhino horn forged into a crossbow bolt: hot gold tip, iron collar,
## two iron fletchings either side, rolling as it flies.
func _forge_bolt(k: Kit, main: Color) -> void:
	var iron := Color("3a3133")
	var path: Array[Vector3] = []
	var cols: Array[Color] = []
	var stops: Array[Color] = [Color("3f3436"), Color("7a2e1a"), main, Color("ffa23a"), Color("ffe48a"), Color("fff6d0")]
	for i in 6:
		var t := i / 5.0
		path.append(Vector3(0, 0.16 * t * t, lerpf(0.3, -0.82, t)))
		cols.append(stops[i])
	k.tube(path, [0.3, 0.27, 0.22, 0.15, 0.08, 0.0], iron, iron, 0.25, true, 10, cols)
	k.blob(Vector3(0, 0.14, -0.74), Vector3(0.06, 0.06, 0.08), Color("fffbe8"), Color.WHITE, FLAT, false)
	for a: float in [0.6, 2.2, 3.9, 5.3]:
		var crack: Array[Vector3] = []
		for i in range(1, 5):
			var t := i / 5.0
			var r := lerpf(0.3, 0.0, t) * 0.97
			var wiggle := 0.25 * sin(i * 2.3 + a)
			crack.append(path[i] + Vector3(cos(a + wiggle), sin(a + wiggle), 0) * r)
		k.tube(crack, [0.02, 0.026, 0.02, 0.008], Color("ffb03a"), Color("ffe48a"), FLAT, false, 4)
	var ring: Array[Vector3] = []
	for i in 12:
		var a := TAU * i / 12.0
		ring.append(Vector3(cos(a) * 0.31, sin(a) * 0.31, 0.32))
	k.tube(ring, _taper(12, 0.075, 0.075), Color("2a2224"), Color("6a5c5c"), 0.0, true, 6, [], true)
	for i in 6:
		var a := TAU * i / 6.0 + 0.5
		k.blob(Vector3(cos(a) * 0.33, sin(a) * 0.33, 0.25), Vector3(0.04, 0.04, 0.04), Color("ff7a2a"), Color("ffd27a"), FLAT, false)
	var fin := PackedVector2Array([Vector2(0.18, 0.28), Vector2(0.66, 0.62), Vector2(0.66, 0.82), Vector2(0.5, 0.82),
		Vector2(0.18, 0.62)])
	for side: float in [-1.0, 1.0]:
		var xf := Transform3D(Basis.from_scale(Vector3(side, 1, 1)), Vector3.ZERO)
		k.slab(fin, 0.07, xf, iron, Color("5a4c4c"))
		k.tube([xf * Vector3(0.22, 0.04, 0.28), xf * Vector3(0.66, 0.04, 0.62), xf * Vector3(0.66, 0.04, 0.8)],
			[0.025, 0.03, 0.02], main, Color("ffb03a"), FLAT, false, 5)
	var up := Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO)
	k.slab(fin, 0.07, up, iron, Color("5a4c4c"))


## A chubby storm cloud, dark below and pale on top, an elephant's trunk of water
## curling ahead of it, lightning crackling out of its sides.
func _rain_squall(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var below := Color("3e4c78")
	var puffs: Array = [[Vector3(0, 0.04, -0.18), Vector3(0.42, 0.3, 0.38)],
		[Vector3(-0.4, -0.02, 0.08), Vector3(0.32, 0.25, 0.32)], [Vector3(0.4, -0.02, 0.08), Vector3(0.32, 0.25, 0.32)],
		[Vector3(0, 0.12, 0.22), Vector3(0.38, 0.3, 0.34)], [Vector3(-0.24, 0.0, 0.48), Vector3(0.25, 0.2, 0.25)],
		[Vector3(0.24, 0.0, 0.48), Vector3(0.24, 0.2, 0.24)], [Vector3(0.02, 0.3, -0.02), Vector3(0.3, 0.22, 0.3)]]
	for p: Array in puffs:
		k.blob(p[0] as Vector3, p[1] as Vector3, below, light, 0.0, true, Basis(), 0.0)
	var trunk := _spiral(Vector3(0.0, -0.05, -0.8), 0.28, 0.06, PI / 2.0, 0.85, 14)
	k.tube(trunk, _taper(14, 0.13, 0.05), main, Color("e6f0ff"), 0.0, true, 8)
	k.blob(trunk[-1], Vector3(0.07, 0.07, 0.07), light, Color.WHITE, 0.6, true)
	var bolt := PackedVector2Array([Vector2(0, 0), Vector2(0.22, -0.1), Vector2(0.16, 0.0), Vector2(0.42, -0.08),
		Vector2(0.3, 0.06), Vector2(0.62, 0.02), Vector2(0.24, 0.14), Vector2(0.3, 0.06), Vector2(0.08, 0.1)])
	for side: float in [-1.0, 1.0]:
		var b := Kit.new()
		var f := bolt.duplicate()
		if side < 0.0:
			for i in f.size():
				f[i].x = -f[i].x
		b.slab(f, 0.06, Transform3D.IDENTITY, Color("ffd84a"), Color("fff6c0"), FLAT)
		_add(art, b, "BoltL" if side < 0.0 else "BoltR", ink, Vector3(side * 0.6, -0.1, -0.2), Vector3(0, side * 0.4, 0))


## Three flaming claw marks, slashed diagonally, gold-hot down their middles, flame
## tongues licking off behind.
func _ember_slash(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var flames := Kit.new()
	for i in 3:
		var x := (i - 1) * 0.3
		var lead := 0.12 * absf(i - 1.0)
		var xf := _xf(Vector3(x, 0.03 * (1.0 - absf(i - 1.0)), lead), -0.32)
		var outline := _crescent(Vector2(0, 0.25), 0.62, 0.95, 0.19)
		k.slab(outline, 0.1, xf, Color("c42a10"), main, 0.3)
		k.slab(_crescent(Vector2(0, 0.25), 0.58, 0.8, 0.08), 0.06, xf * _xf(Vector3(0, 0.05, 0)), light, Color("fffbe0"), FLAT, false)
		for j in 3:
			var a := lerpf(-0.6, 0.6, j / 2.0)
			var base := Vector2(sin(a), -cos(a)) * 0.48 + Vector2(0, 0.25)
			var tongue := PackedVector2Array([base + Vector2(-0.07, 0), base + Vector2(0.07, 0),
				base + Vector2(0.05 * sin(a * 3.0), 0.34 + 0.08 * (1.0 - absf(j - 1.0)))])
			flames.slab(tongue, 0.05, xf, Color("e0461c"), Color("ffa23a"), 0.5)
	_add(art, flames, "Flames", ink)


## Sun Wukong's somersault cloud: golden, curled like a ruyi scroll, a long wisp of
## tail, the red-and-gold staff riding across it.
func _golden_nimbus(k: Kit, main: Color, light: Color) -> void:
	var deep := Color("d48a1e")
	for p: Array in [[Vector3(0, 0, 0), Vector3(0.42, 0.16, 0.36)], [Vector3(-0.34, -0.01, 0.12), Vector3(0.28, 0.14, 0.26)],
			[Vector3(0.34, -0.01, 0.12), Vector3(0.28, 0.14, 0.26)], [Vector3(0, 0.02, -0.3), Vector3(0.3, 0.15, 0.24)]]:
		k.blob(p[0] as Vector3, p[1] as Vector3, deep, main.lerp(light, 0.45), 0.0, true, Basis(), 0.3)
	for side: float in [-1.0, 1.0]:
		var curl := _spiral(Vector3(side * 0.34, 0.06, -0.34), 0.22, 0.05, PI / 2.0 + (0.0 if side > 0.0 else PI),
			side * 0.9, 14)
		k.tube(curl, _taper(14, 0.08, 0.04), main, light, 0.0, true, 7)
	# The tail: a string of shrinking puffs swinging side to side.
	for i in 5:
		var t := i / 4.0
		var r := lerpf(0.2, 0.07, t)
		k.blob(Vector3(0.14 * sin(t * 5.0), 0.02 + 0.04 * t, 0.4 + 0.24 * i), Vector3(r, r * 0.7, r), deep,
			main.lerp(light, 0.45), 0.0, true, Basis(), 0.3, 10, 6)
	k.tube([Vector3(-0.62, 0.22, -0.04), Vector3(0.62, 0.22, -0.04)], [0.052, 0.052], Color("b8322a"), Color("e0503a"))
	for side: float in [-1.0, 1.0]:
		k.tube([Vector3(side * 0.6, 0.22, -0.04), Vector3(side * 0.78, 0.22, -0.04)], [0.07, 0.07], main, light, 0.2)


## A pink lotus spinning flat, a fan of white crane feathers with black tips
## spread behind it, a red crown at their root.
func _lotus_fan(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var bloom := Kit.new()
	for i in 8:
		var xf := _xf(Vector3.ZERO, TAU * i / 8.0) * _xf(Vector3.ZERO, 0, 0.22)
		bloom.slab(_leaf(0.48, 0.17, 0.04), 0.06, xf, Color("c94a86"), main)
	for i in 6:
		var xf := _xf(Vector3(0, 0.07, 0), TAU * (i + 0.5) / 6.0) * _xf(Vector3.ZERO, 0, 0.6)
		bloom.slab(_leaf(0.32, 0.13, 0.02), 0.05, xf, main, light)
	bloom.blob(Vector3(0, 0.16, 0), Vector3(0.12, 0.07, 0.12), Color("b9a23a"), Color("f0dc6a"))
	for i in 5:
		var a := TAU * i / 5.0
		bloom.blob(Vector3(cos(a) * 0.06, 0.225, sin(a) * 0.06), Vector3(0.02, 0.01, 0.02), Color("6a6a1a"),
			Color("6a6a1a"), FLAT, false)
	_add(art, bloom, "Spin", ink)
	for i in 5:
		var yaw := PI + lerpf(-0.75, 0.75, i / 4.0)
		var xf := _xf(Vector3(0, -0.06 + 0.01 * i, 0.12), yaw)
		k.slab(_leaf(0.62, 0.11, 0.2, 0.0, 6), 0.04, xf, Color("dcd8cc"), Color("fbfaf4"))
		var tip := PackedVector2Array([Vector2(-0.075, -0.6), Vector2(0.075, -0.6), Vector2(0.05, -0.74),
			Vector2(0.0, -0.8), Vector2(-0.05, -0.74)])
		k.slab(tip, 0.05, xf * _xf(Vector3(0, 0.01, 0)), Color("1e1a18"), Color("2e2826"))
	k.blob(Vector3(0, 0.0, 0.36), Vector3(0.09, 0.06, 0.09), Color("b81e22"), Color("ee3a30"))


## A chunky red boxing glove with a laced cuff, the air ahead of its knuckles
## bowed into a shock crescent; the dust is its particles.
func _red_dust_jab(k: Kit, light: Color) -> void:
	var red := Color("b81f2a")
	var red_top := Color("ec4a4c")
	k.blob(Vector3(0, 0.02, -0.14), Vector3(0.33, 0.27, 0.36), red, red_top, 0.0, true, Basis(), -0.1)
	k.blob(Vector3(0, 0.04, -0.4), Vector3(0.3, 0.23, 0.18), red, red_top, 0.0, true, Basis(), -0.1)
	k.blob(Vector3(0.3, 0.0, -0.1), Vector3(0.12, 0.13, 0.22), red, red_top, 0.0, true, Basis(Vector3.UP, -0.4), -0.1)
	k.blob(Vector3(-0.1, 0.25, -0.3), Vector3(0.1, 0.025, 0.14), Color("ffd0d0"), Color.WHITE, FLAT, false)
	k.tube([Vector3(0, 0, 0.1), Vector3(0, 0, 0.42)], [0.25, 0.27], Color("e4d8c4"), Color("ffffff"), 0.0, true, 12)
	var band: Array[Vector3] = []
	for i in 12:
		var a := TAU * i / 12.0
		band.append(Vector3(cos(a) * 0.255, sin(a) * 0.255, 0.16))
	k.tube(band, _taper(12, 0.04, 0.04), red, red_top, 0.0, false, 6, [], true)
	for i in 3:
		var z := 0.22 + 0.06 * i
		k.tube([Vector3(-0.11, 0.25, z), Vector3(0.11, 0.255, z + 0.05)], [0.016, 0.016], Color("3a2a20"), Color("3a2a20"), 0.0, false, 4)
		k.tube([Vector3(0.11, 0.25, z), Vector3(-0.11, 0.255, z + 0.05)], [0.016, 0.016], Color("3a2a20"), Color("3a2a20"), 0.0, false, 4)
	k.slab(_crescent(Vector2(0, 0.25), 0.92, 0.7, 0.09), 0.05, _xf(Vector3(0, 0.02, 0)), light, Color("fff6e8"), FLAT, false)
	k.slab(_crescent(Vector2(0, 0.25), 1.06, 0.45, 0.06), 0.04, _xf(Vector3(0, 0.02, 0)), light, Color("fff6e8"), FLAT, false)


## A neon guitar pick with a lightning inlay, rings of sound pulsing ahead of it
## in cyan and magenta.
func _neon_riff(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var pick := Kit.new()
	var outline := PackedVector2Array([Vector2(0, -0.5), Vector2(0.15, -0.36), Vector2(0.29, -0.13),
		Vector2(0.37, 0.07), Vector2(0.35, 0.2), Vector2(0.25, 0.28), Vector2(0, 0.31), Vector2(-0.25, 0.28),
		Vector2(-0.35, 0.2), Vector2(-0.37, 0.07), Vector2(-0.29, -0.13), Vector2(-0.15, -0.36)])
	pick.slab(outline, 0.11, Transform3D.IDENTITY, Color("9c2296"), main, 0.2)
	var bolt := PackedVector2Array([Vector2(0.02, -0.3), Vector2(0.14, -0.06), Vector2(0.03, -0.05),
		Vector2(0.1, 0.18), Vector2(-0.12, -0.02), Vector2(-0.02, -0.03)])
	pick.slab(bolt, 0.05, _xf(Vector3(0, 0.065, 0)), light, Color("e8ffff"), FLAT, false)
	_add(art, pick, "Pick", ink)
	for i in 3:
		var w := Kit.new()
		var c := light if i % 2 == 0 else Color("ff6fe8")
		w.slab(_crescent(Vector2(0, 0.0), 0.5, 0.85, 0.08), 0.06, Transform3D.IDENTITY, c, c.lightened(0.5), FLAT)
		_add(art, w, "Wave%d" % i, ink)
	k.tube([Vector3(-0.2, -0.02, 0.28), Vector3(-0.1, -0.02, 0.55)], [0.035, 0.0], light, Color.WHITE, FLAT, false)
	k.tube([Vector3(0.2, -0.02, 0.28), Vector3(0.1, -0.02, 0.55)], [0.035, 0.0], Color("ff6fe8"), Color.WHITE, FLAT, false)


## A saffron lightning bolt laid flat, a white-hot orb at its heart, arcs
## crackling round it.
func _saffron_spark(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var bolt := PackedVector2Array([Vector2(-0.08, -0.95), Vector2(0.5, -0.18), Vector2(0.12, -0.16),
		Vector2(0.42, 0.55), Vector2(-0.5, -0.02), Vector2(-0.1, -0.04)])
	k.slab(bolt, 0.13, Transform3D.IDENTITY, Color("d68a10"), main, 0.25)
	var core := PackedVector2Array([Vector2(-0.05, -0.68), Vector2(0.28, -0.24), Vector2(0.02, -0.2),
		Vector2(0.22, 0.3), Vector2(-0.3, -0.04), Vector2(-0.04, -0.08)])
	k.slab(core, 0.05, _xf(Vector3(0, 0.07, 0)), light, Color.WHITE, FLAT, false)
	var orb := Kit.new()
	orb.blob(Vector3.ZERO, Vector3(0.2, 0.2, 0.2), light, Color.WHITE, FLAT, true)
	_add(art, orb, "Orb", ink, Vector3(0, 0.12, -0.08))
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	for i in 3:
		var arc := Kit.new()
		var pts: Array[Vector3] = []
		for j in 6:
			var r := 0.25 + 0.11 * j
			pts.append(Vector3(rng.randf_range(-0.12, 0.12) * j, rng.randf_range(-0.08, 0.12), -r))
		arc.tube(pts, _taper(6, 0.06, 0.02), main, light, FLAT, true, 4)
		var node := _add(art, arc, "Arc%d" % i, ink, Vector3(0, 0.1, -0.05))
		node.rotation.y = TAU * i / 3.0


## A lily pad skipping like a stone, a little lotus riding it and a bead of water.
func _lily_skipper(art: Node3D, k: Kit, ink: Color, light: Color) -> void:
	var pad := Kit.new()
	var rim := _circle(0.5, 26, 0.32, TAU - 0.32)
	rim.append(Vector2(0, 0.04))
	pad.slab(rim, 0.07, _xf(Vector3.ZERO, PI), Color("2f7a3c"), Color("5fbf6a"))
	for a: float in [0.9, 1.7, 2.6, 3.7, 4.6, 5.4]:
		var tip := Vector3(sin(a + PI), 0.04, -cos(a + PI)) * 0.42
		pad.tube([Vector3(0, 0.04, 0), Vector3(tip.x, 0.04, tip.z)], [0.016, 0.008], Color("3e9a4a"), Color("3e9a4a"),
			0.0, false, 4)
	for i in 6:
		var xf := _xf(Vector3(-0.08, 0.04, 0.08), TAU * i / 6.0) * _xf(Vector3.ZERO, 0, 0.75)
		pad.slab(_leaf(0.24, 0.08, 0.02), 0.04, xf, Color("e18caf"), Color("ffd6e8"))
	pad.blob(Vector3(-0.08, 0.1, 0.08), Vector3(0.05, 0.04, 0.05), Color("e0b040"), Color("ffe07a"))
	pad.blob(Vector3(0.2, 0.08, -0.18), Vector3(0.06, 0.05, 0.06), light, Color.WHITE, FLAT, true)
	_add(art, pad, "Pad", ink)


## An oil-paper umbrella, red and cream, tipped forward and spinning like a saw,
## its handle trailing.
func _paper_gale(art: Node3D, ink: Color, main: Color, light: Color) -> void:
	var tilt := Node3D.new()
	tilt.name = "Tilt"
	tilt.rotation.x = -1.05
	art.add_child(tilt)
	var u := Kit.new()
	var panels := 10
	var rings := 5
	for i in panels:
		var a0 := TAU * i / panels
		var a1 := TAU * (i + 1) / panels
		var col := main if i % 2 == 0 else light
		var top := col.lightened(0.15)
		for r in rings:
			var s0 := r / float(rings)
			var s1 := (r + 1) / float(rings)
			var p: Array[Vector3] = []
			for c: Vector2 in [Vector2(a0, s0), Vector2(a1, s0), Vector2(a0, s1), Vector2(a1, s1)]:
				p.append(Vector3(cos(c.x) * 0.62 * c.y, 0.3 * (1.0 - c.y * c.y), sin(c.x) * 0.62 * c.y))
			var n: Array[Vector3] = []
			for q in p:
				n.append(Vector3(q.x * 0.6, 0.62, q.z * 0.6).normalized())
			u.quad(p[0], p[1], p[2], p[3], n[0], n[1], n[2], n[3], top, top, col, col, 0.0, true)
			var off := Vector3(0, -0.03, 0)
			u.quad(p[0] + off, p[1] + off, p[2] + off, p[3] + off, -n[0], -n[1], -n[2], -n[3], col.darkened(0.3),
				col.darkened(0.3), col.darkened(0.3), col.darkened(0.3), 0.0, true)
		var rib: Array[Vector3] = []
		for r in rings + 1:
			var s := r / float(rings)
			rib.append(Vector3(cos(a0) * 0.62 * s, 0.3 * (1.0 - s * s) + 0.012, sin(a0) * 0.62 * s))
		u.tube(rib, _taper(rings + 1, 0.012, 0.012), Color("5a2a1c"), Color("5a2a1c"), 0.0, false, 4)
	var hem: Array[Vector3] = []
	for i in 20:
		var a := TAU * i / 20.0
		hem.append(Vector3(cos(a) * 0.62, -0.01, sin(a) * 0.62))
	u.tube(hem, _taper(20, 0.03, 0.03), Color("c08a2a"), Color("f0c050"), 0.0, true, 5, [], true)
	u.blob(Vector3(0, 0.33, 0), Vector3(0.06, 0.06, 0.06), Color("c08a2a"), Color("f0c050"))
	u.tube([Vector3(0, 0.3, 0), Vector3(0, -0.5, 0)], [0.03, 0.03], Color("683522"), Color("8a4a2e"))
	u.tube([Vector3(0, -0.5, 0), Vector3(0.06, -0.6, 0), Vector3(0.14, -0.56, 0)], [0.03, 0.03, 0.028], Color("683522"),
		Color("8a4a2e"))
	_add(tilt, u, "Spin", ink)


## A pink crystal heart, cut like a gem, lying nearly flat with its point leading:
## a raised table and bevelled crown on top, a pavilion below, a white-hot glint in
## it; little four-point sparkles circling round it.
func _crystal_heart(art: Node3D, k: Kit, ink: Color, main: Color, light: Color) -> void:
	var gem := Kit.new()
	var deep := Color("8e1450")
	var face := Color("ff8ac4")  # the table: a lighter pink, white only where it glints
	var steps := 28
	var rim: Array[Vector3] = []  # the girdle, in (x, z): the heart's point toward -Z
	for i in steps:
		var a := TAU * i / steps
		var hx := 16.0 * pow(sin(a), 3.0)
		var hy := 13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)
		rim.append(Vector3(hx * 0.03, 0.0, (hy + 2.0) * 0.03))
	# The heart's centre of mass sits a little behind its middle; the facets meet there.
	var mid := Vector3(0, 0, 0.07)
	var top := mid + Vector3(0, 0.22, 0)
	var bottom := mid + Vector3(0, -0.24, 0)
	var table: Array[Vector3] = []
	for p in rim:
		table.append(mid.lerp(p, 0.5) + Vector3(0, 0.15, 0))
	for i in steps:
		var j := (i + 1) % steps
		# Crown: from the girdle up to the table, flat facets alternating dark and light.
		var shade := main if i % 2 == 0 else main.lightened(0.22)
		var n := (table[i] - rim[i]).cross(rim[j] - rim[i]).normalized()
		if n.y < 0.0:
			n = -n
		gem.tri([rim[i], rim[j], table[j]], [n, n, n], [shade, shade, face], 0.35, true)
		gem.tri([rim[i], table[j], table[i]], [n, n, n], [shade, face, face], 0.35, true)
		# Table: a light fan up to a slightly domed middle.
		var nt := (table[j] - table[i]).cross(top - table[i]).normalized()
		if nt.y < 0.0:
			nt = -nt
		var tc := face if i % 3 != 0 else light
		gem.tri([table[i], table[j], top], [nt, nt, nt], [face, face, tc], 0.5, true)
		# Pavilion: down to the point underneath, dark.
		var nb := (rim[j] - rim[i]).cross(bottom - rim[i]).normalized()
		if nb.y > 0.0:
			nb = -nb
		gem.tri([rim[i], rim[j], bottom], [nb, nb, nb], [main, main, deep], 0.2, true)
	# A glint across the table and a star of light in it.
	gem.slab(_star(0.16, 0.04, 4), 0.02, _xf(top + Vector3(-0.1, 0.012, -0.06), 0.4), Color.WHITE, Color.WHITE, FLAT, false)
	gem.blob(top + Vector3(0.12, 0.0, 0.08), Vector3(0.035, 0.012, 0.035), Color.WHITE, Color.WHITE, FLAT, false)
	_add(art, gem, "Gem", ink, Vector3.ZERO, Vector3(0.15, 0, 0))
	var orbit := Kit.new()
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var at := Vector3(cos(a) * 0.62, 0.08 + 0.1 * sin(a * 2.0), sin(a) * 0.62)
		var size := 0.13 if i == 0 else 0.09
		orbit.slab(_star(size, size * 0.3, 4), 0.03, _xf(at, a), Color("ffd1ec"), Color.WHITE, FLAT, true)
		orbit.slab(_star(size * 0.8, size * 0.24, 4), 0.03, Transform3D(Basis(Vector3.RIGHT, PI / 2.0).rotated(Vector3.UP, a),
			at), Color("ffd1ec"), Color.WHITE, FLAT, false)
	_add(art, orbit, "Orbit", ink)
	# A lilac rim of light under the lobes, as the gem catches the rainbow.
	for side: float in [-1.0, 1.0]:
		var arc: Array[Vector3] = []
		for i in 6:
			var a := lerpf(0.25, 1.35, i / 5.0)
			arc.append(Vector3(side * sin(a) * 0.5, -0.03, 0.12 + cos(a) * 0.36))
		k.tube(arc, _taper(6, 0.0, 0.035, 0.6), Color("b48ce8"), Color("e6d8ff"), 0.6, false, 6)


## A star outline round the origin in (x, z): points tips of radius r, valleys of radius inner.
static func _star(r: float, inner: float, points: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points * 2:
		var a := PI * i / points
		var rad := r if i % 2 == 0 else inner
		out.append(Vector2(sin(a), -cos(a)) * rad)
	return out


# --- Particle meshes -------------------------------------------------------------

func _bit_mesh(kind: String) -> Mesh:
	if _bit_meshes.has(kind):
		return _bit_meshes[kind]
	var k := Kit.new()
	var w := Color.WHITE
	var g := Color(0.82, 0.82, 0.82)
	match kind:
		"leaf":
			k.slab(_leaf(0.24, 0.06, -0.12), 0.02, Transform3D.IDENTITY, g, w, 0.0, false)
		"petal":
			k.slab(_leaf(0.17, 0.07, -0.08), 0.02, Transform3D.IDENTITY, g, w, 0.3, false)
		"paper":
			k.slab(PackedVector2Array([Vector2(-0.05, -0.1), Vector2(0.05, -0.1), Vector2(0.05, 0.1), Vector2(-0.05, 0.1)]),
				0.015, Transform3D.IDENTITY, g, w, 0.3, false)
		"drop":
			k.blob(Vector3.ZERO, Vector3(0.05, 0.065, 0.05), g, w, FLAT, false, Basis(), 0.2, 6, 4)
		"spark", "rain":
			k.tube([Vector3.ZERO, Vector3(0, 0, 0.2)], [0.025 if kind == "spark" else 0.018, 0.004], w, w, FLAT, false, 4)
		"ember":
			k.blob(Vector3.ZERO, Vector3(0.05, 0.05, 0.05), w, w, FLAT, false, Basis(), 0.2, 4, 2)
		"puff":
			k.blob(Vector3.ZERO, Vector3(0.11, 0.09, 0.11), g, w, 0.0, false, Basis(), 0.2, 8, 5)
		"twinkle":
			k.slab(_star(0.12, 0.035, 4), 0.02, Transform3D.IDENTITY, w, w, FLAT, false)
			k.slab(_star(0.12, 0.035, 4), 0.02, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), w, w, FLAT, false)
		"note":
			k.blob(Vector3.ZERO, Vector3(0.065, 0.045, 0.05), w, w, FLAT, false, Basis(Vector3.BACK, 0.4), 0.2, 8, 4)
			k.tube([Vector3(0.055, 0, 0), Vector3(0.055, 0.2, 0)], [0.014, 0.014], w, w, FLAT, false, 4)
			k.tube([Vector3(0.055, 0.2, 0), Vector3(0.13, 0.15, 0)], [0.016, 0.012], w, w, FLAT, false, 4)
	var mesh := k.st.commit()
	_bit_meshes[kind] = mesh
	return mesh
