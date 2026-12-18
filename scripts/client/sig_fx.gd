class_name SigFx
extends Node3D
## The look of every Signature in the arena (client only, look only): the move's
## calligraphy character flashing over the fighter, its Shockwave drawn where
## the server applied it (rings, cones and lanes from the "sig_fx" event), dust,
## debris, ink splashes and brush strokes on the floor, and speed lines and
## trails while the move runs. Each call returns the screen juice it asks for,
## {"shake", "hitstop", "kick", "flash"}, for the client to apply.
##
## Everything here is computed from its age, so advance() can fast-forward it
## (the --anim-gallery "sigfx" stills use demo()). Ground is y = 0.

## The character that flashes over the fighter as its signature starts.
const GLYPHS := {"panda": "崩", "bear": "釣", "rhino": "鐵", "elephant": "雨", "tiger": "蹦",
	"monkey": "分", "crane": "蓮", "kangaroo": "拳", "rabbit": "遁", "mouse": "疾", "frog": "舌", "duck": "飛",
	"unicorn": "虹"}
## Each animal's accent for its rings, streaks and glyph edge.
const TINTS := {"panda": Color("f4f1e6"), "bear": Color("ff8a3d"), "rhino": Color("ffcf6b"),
	"elephant": Color("bfe8ff"), "tiger": Color("ff9a2e"), "monkey": Color("ffd84a"),
	"crane": Color("7fe0b4"), "kangaroo": Color("ffb36b"), "rabbit": Color("d9a066"),
	"mouse": Color("e6e6f0"), "frog": Color("8be07a"), "duck": Color("fff3b0"), "unicorn": Color("ff9ec7")}
## Princess Sparkle's pastel rainbow: her mane, her Horn Beam's bands.
const RAINBOW: Array[Color] = [Color("ff9ec7"), Color("ffc48a"), Color("fff08a"), Color("a8f0b4"), Color("9ad8ff"),
	Color("c7a8ff")]
const INK := Color(0.06, 0.045, 0.035)
const DUST := Color(0.88, 0.79, 0.63)
const DIRT := Color(0.45, 0.31, 0.18)
const STONE := Color(0.5, 0.46, 0.42)
const SMOKE := Color(0.86, 0.84, 0.9)       ## the Hair Clone's puffs of smoke
const HAIR := Color(1.0, 0.8, 0.25)         ## golden monkey hairs
const LEAF := Color(0.45, 0.68, 0.3)        ## leaves whirled up with them
const FLOUR := Color(1.0, 0.98, 0.92, 0.92) ## Dumpling Avalanche's puffs of flour and steam
const WATER := Color(0.55, 0.8, 0.98, 0.9)  ## river water and rain
## Monsoon Trumpet's music notes riding the blast: ink, gold, cream, rain blue.
const NOTE_COLOURS: Array[Color] = [Color(0.06, 0.045, 0.035), Color(0.95, 0.75, 0.24), Color(1.0, 0.96, 0.86),
	Color(0.55, 0.8, 0.98)]
const NOTE_LIFE := 1.0
## The Light Signatures' own characters, over GLYPHS: 奏 "play" (Power Chord),
## 酪 "cheese" (Cheesy Scurry), 乒 "ping" (Ping-Pong Smash), 伞 "umbrella".
const LIGHT_GLYPHS := {"rabbit": "奏", "mouse": "酪", "frog": "乒", "duck": "伞"}
const JADE := Color("3fd08a")              ## Jade Rabbit's guitar, its sound waves
const NOTE_GOLD := Color("ffd45a")         ## her music notes
const CHEESE := Color("f7c23c")            ## Xiao Shu's cheese
const CHEESE_DARK := Color("d89a1c")
const PADDLE_RED := Color("e0383c")        ## Lily-Za's paddle
const BALL := Color("fff6e8")              ## the ping-pong ball
const CANOPY := Color("e86a9a")            ## Auntie Yaya's umbrella
const GHOST_TINT := Color(0.86, 0.82, 1.0, 0.4)  ## Xiao Shu's afterimages
const PETAL := Color("f29abb")              ## Lotus Dance petals
const PETAL_PALE := Color("fde3ec")
const GLOVE := Color("e0242c")              ## Pouch Punch's boxing gloves
const STAFF_RED := Color("c8282c")          ## the Monkey's staff as it shoots out
const STAFF_LIFE := 0.3                     ## its staff strike, out and back (a swing's recovery)
const STAFF_HELD := 1.4                     ## the staff's length as it winds up
const GLYPH_LIFE := 0.65
const GLYPH_ALPHA := 0.55  ## the character stays a subtle accent, never covering the action
const TRAIL_STEP := 1.0 / 30.0
const FLOOR_Y := 0.06  ## ink and brush strokes sit just above the arena top

## When true, effects only move through advance() (the gallery's stills).
var frozen: bool = false

## Each running effect: {"node", "age", "life", "kind", "mat", "alpha", ...}
var _live: Array[Dictionary] = []
## fighter id -> {"pos": Vector3, "acc": float, "ink": float}: the last trail sample.
var _trails: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _mesh_cache: Dictionary = {}


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	if not frozen:
		advance(delta)


## Moves every effect on by dt seconds.
func advance(dt: float) -> void:
	var i := _live.size() - 1
	while i >= 0:
		var e: Dictionary = _live[i]
		e["age"] = float(e["age"]) + dt
		if _update(e):
			(e["node"] as Node3D).queue_free()
			_live.remove_at(i)
		i -= 1


## Removes every running effect.
func clear() -> void:
	for e in _live:
		(e["node"] as Node3D).queue_free()
	_live.clear()
	_trails.clear()
	for key: String in _puddles:
		((_puddles[key] as Dictionary)["node"] as Node3D).queue_free()
	_puddles.clear()


# --- What each signature looks like -----------------------------------------

## A short, animal-specific anticipation cue. These are visual only and use
## the same transient effect system as the existing Signature impacts.
func _signature_flourish(animal: String, ground: Vector3, facing: Vector2) -> void:
	var forward := _v3(facing)
	var tint: Color = TINTS.get(animal, Color.WHITE)
	match animal:
		"panda":
			_wave(ground, facing, 1.5, 360.0, FLOUR, 0.4, 0.25)
			_ink(ground, facing, 5, 1.1, 360.0, 0.7)
		"bear":
			_wave(ground, facing, 1.7, 240.0, WATER, 0.4, 0.2)
			_spray(ground + Vector3.UP, facing, 12, 65.0, WATER)
		"rhino":
			_chunks(ground, 10, 4.0, STONE, 0.55)
			_wave(ground, facing, 1.6, 360.0, tint, 0.3, 0.25)
		"elephant":
			_gust(ground, facing, 3.0, 70.0, 8, WATER)
			_notes(ground, facing, 3.0, 70.0, 5)
		"tiger":
			_tiger_burst(ground, facing)
			_lines(ground + Vector3.UP * 0.6, -forward, 6, 1.3, 0.55, 0.2, tint)
		"monkey":
			_hairs(ground + Vector3.UP, 8)
			_wave(ground, facing, 1.4, 360.0, HAIR, 0.35, 0.2)
		"crane":
			_petals(ground + Vector3.UP, 8, 1.8)
			_wave(ground, facing, 1.8, 360.0, PETAL, 0.45, 0.16)
		"kangaroo":
			_lines(ground + forward * 0.7 + Vector3.UP, forward, 8, 1.0, 0.45, 0.18, GLOVE)
			_wave(ground, facing, 1.3, 120.0, GLOVE, 0.3, 0.22)
		"rabbit":
			_chunks(ground, 7, 2.8, DIRT, 0.5)
			_wave(ground, facing, 1.4, 360.0, JADE, 0.4, 0.18)
		"mouse":
			_chunks(ground + Vector3.UP * 0.2, 8, 2.0, CHEESE, 0.35)
			_wave(ground, facing, 1.2, 360.0, CHEESE, 0.3, 0.2)
		"frog":
			_lines(ground + Vector3.UP, forward, 7, 1.5, 0.4, 0.2, PADDLE_RED)
			_wave(ground, facing, 1.0, 360.0, BALL, 0.3, 0.2)
		"duck":
			_feathers(ground + Vector3.UP, 8, CANOPY.lightened(0.35), 0.14)
			_wave(ground, facing, 1.7, 360.0, CANOPY, 0.4, 0.2)


## A small, readable accent at the actual victim, distinct from the move's
## larger launch/landing effects. Multi-hit attacks keep this deliberately brief.
func contact(animal: String, at: Vector3, direction: Vector2) -> void:
	var ground := Vector3(at.x, 0.0, at.z)
	var forward := _v3(direction.normalized() if direction.length_squared() > 0.01 else Vector2(0, -1))
	match animal:
		"panda":
			_dust(at + Vector3.UP * 0.5, 8, 2.4, FLOUR, 0.6, 0.35, 0.35)
		"bear":
			_spray(at + Vector3.UP * 0.7, direction, 8, 100.0, WATER)
		"rhino":
			_chunks(ground, 7, 4.0, STONE, 0.5)
		"elephant":
			_notes(at, direction, 1.5, 70.0, 4)
		"tiger":
			_tiger_burst(ground, direction)
		"monkey":
			_hairs(at + Vector3.UP * 0.7, 8)
		"crane":
			_petals(at + Vector3.UP * 0.7, 8, 2.0)
		"kangaroo":
			_lines(at + Vector3.UP * 0.8, forward, 6, 0.8, 0.3, 0.16, GLOVE)
		"rabbit":
			_notes(at, direction, 1.4, 100.0, 4)
		"mouse":
			_chunks(at, 5, 1.8, CHEESE, 0.3)
		"frog":
			_lines(at + Vector3.UP * 0.8, forward, 6, 0.9, 0.3, 0.16, PADDLE_RED)
		"duck":
			_feathers(at + Vector3.UP * 0.7, 6, CANOPY.lightened(0.35), 0.12)


## A signature starts: its character over the fighter, plus the burst of a
## start Shockwave (Crane, Duck), a launch (Rhino, Tiger, Rabbit) or the Monkey
## vanishing in a puff of smoke, hairs and leaves.
func start(animal: String, at: Vector3, facing: Vector2, head_top: float) -> Dictionary:
	var ground := Vector3(at.x, 0.0, at.z)
	var tint: Color = TINTS.get(animal, Color.WHITE)
	_glyph(String(LIGHT_GLYPHS.get(animal, GLYPHS.get(animal, ""))), at + Vector3(0, head_top + 1.1, 0), tint)
	ElementFx.sig_start(self, animal, at, facing)
	_signature_flourish(animal, ground, facing)
	if LIGHT_GLYPHS.has(animal):
		return _light_start(animal, ground, at, facing)
	var w := Rules.shockwave(animal)
	match animal:
		"panda":
			# Dumpling Avalanche: he curls up in a puff of flour and steam.
			_dust(ground, 14, 3.0, DUST, 0.5, 0.55, 0.45)
			_dust(ground + Vector3(0, 0.4, 0), 10, 1.8, FLOUR, 1.0, 0.6, 0.4)
			return _juice(0.15, 0.0, 0.2)
		"bear":
			# Catch of the Day: the salmon is swung back to cast, flicking water.
			_spray(ground + Vector3(0, 1.2, 0), -facing, 10, 70.0, WATER)
			return _juice(0.1, 0.0, 0.1)
		"rhino":
			_dust(ground - _v3(facing) * 0.4, 18, 3.5, DUST, 0.6, 0.6, 0.5)
			_lines(ground + Vector3(0, 0.6, 0), -_v3(facing), 6, 1.6, 0.8, 0.25, tint)
			return _juice(0.25, 0.0, 0.25)
		"tiger":
			# Springs off showing off: a puff of dust, ink flicked back, a springy ring.
			_dust(ground, 12, 3.0, DUST, 0.8, 0.5, 0.4)
			_ink(ground, -facing, 5, 1.3, 120.0, 1.0)
			_wave(ground, facing, 1.0, 360.0, tint, 0.3, 0.3)
			return _juice(0.15, 0.0, 0.2)
		"monkey":
			# Hair Clone: it plucks a hair, blows, and is gone in a puff; the
			# decoy is left standing in the smoke.
			clone_puff(at, 1.4)
			_feathers(at + Vector3(0, 1.0, 0), 8, LEAF, 0.2)
			return _juice(0.15, 0.0, 0.15)
		"crane":
			# Lotus Dance: rising onto one leg, a ripple of petals rolls out, an
			# ink enso is brushed round its foot and a lotus opens beneath it.
			for k in 3:
				_wave(ground, facing, float(w["range"]) * (1.0 - 0.18 * k), 360.0, PETAL.lerp(tint, 0.3 * k), 0.55, 0.22, 0.1 * k)
			_enso(ground, 1.1)
			_lotus_bloom(ground, 1.2)
			_petals(at + Vector3(0, 0.9, 0), 14, 2.5)
			return _juice(0.2, 0.0, 0.25)
		"kangaroo":
			# Pouch Punch: the gloves pop out of the pouch with a puff and a sparkle.
			var pouch := at + Vector3(facing.x * 0.35, 0.9, facing.y * 0.35)
			_dust(pouch, 8, 1.6, Color(1, 1, 1, 0.9), 0.4, 0.35, 0.22)
			_burst("chunk", _box_mesh(), GLOVE, 0.35, PackedVector3Array([pouch, pouch]),
				PackedVector3Array([Vector3(-facing.y, 2.0, facing.x) * 1.5, Vector3(facing.y, 2.0, -facing.x) * 1.5]),
				PackedFloat32Array([0.18, 0.18]), 10.0, false)
			return _juice(0.1, 0.0, 0.15)
		"unicorn":
			# Horn Beam: she rears up in a shimmer of sparkles off her mane.
			for i in RAINBOW.size():
				_wave(ground, facing, float(w["range"]) * (0.5 + 0.1 * i), 360.0, Color(RAINBOW[i], 0.55), 0.45, 0.18, 0.04 * i)
			_feathers(at + Vector3(0, 1.4, 0), 10, Color(1, 0.92, 0.98, 0.95), 0.1)
			return _juice(0.15, 0.0, 0.2)
	return _juice(0.1, 0.0, 0.1)


## A signature's impact, from the server's "sig_fx" event: k is "strike",
## "pull", "land", "pop", "trample" or "start"; wr/wa/ww its Shockwave.
func impact(ev: Dictionary, animal: String) -> Dictionary:
	var k := String(ev["k"])
	if k == "start":
		return {}  # drawn by start() already
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	var facing := Vector2(float(ev.get("fx", 0.0)), float(ev.get("fz", -1.0)))
	if facing.length_squared() < 0.0001:
		facing = Vector2(0, -1)
	facing = facing.normalized()
	var tint: Color = TINTS.get(animal, Color.WHITE)
	var s := Rules.signature(animal)
	var wr := float(ev.get("wr", 0.0))
	var wa := float(ev.get("wa", 360.0))
	ElementFx.sig_impact(self, animal, k, at, facing, wr)  # the animal's element joins in
	if LIGHT_GLYPHS.has(animal):
		return _light_impact(ev, animal, k, at, facing, wr)
	match animal:
		"panda":
			if k == "scoop":
				# Picked up: a puff of flour where the ball scooped them.
				_dust(at + Vector3(0, 0.5, 0), 10, 2.0, FLOUR, 0.8, 0.45, 0.35)
				return _juice(0.2, 0.03, 0.2)
			# The bounce: flour and steam burst off the ball, flinging its riders.
			_wave(at, facing, wr, 360.0, Color(1, 1, 1, 0.9), 0.4, 0.22)
			_wave(at, facing, wr * 0.7, 360.0, FLOUR, 0.5, 0.3, 0.06)
			_dust(at + Vector3(0, 0.4, 0), 26, 5.0, FLOUR, 1.4, 0.8, 0.6)
			_dust(at, 16, 4.0, DUST, 0.4, 0.6, 0.45)
			_ink(at, facing, 8, 1.6, 360.0, 1.0)
			return _juice(0.6, 0.06, 0.6, 0.15)
		"bear":
			if k == "hook":
				# The hook bites: a splash and a ring where it caught them.
				_wave(at, facing, 0.9, 360.0, Color(1, 1, 1, 0.9), 0.25, 0.3)
				_spray(at + Vector3(0, 0.6, 0), -facing, 12, 120.0, WATER)
				return _juice(0.25, 0.04, 0.25)
			# The salmon slap: a wet smack in front, river water sprayed all round.
			_wave(at, facing, float(s["range"]), float(s["arc"]), Color(1, 1, 1, 0.95), 0.25, 0.3)
			_wave(at, facing, wr, 360.0, WATER, 0.6, 0.14, 0.04)
			_spray(at + _v3(facing) * 1.2 + Vector3(0, 0.7, 0), facing, 26, 100.0, WATER)
			_spray(at + Vector3(0, 0.4, 0), -facing, 14, 300.0, WATER.lightened(0.3))
			_ink(at, facing, 7, 1.8, float(s["arc"]), 0.9)
			return _juice(0.7, 0.08, 0.7, 0.2)
		"rhino":
			_wave(at, facing, wr, 360.0, tint, 0.45, 0.25)
			_wave(at, facing, float(s.get("stomp_range", wr * 0.6)), 360.0, Color(1, 1, 1, 0.9), 0.25, 0.2)
			_ink(at, facing, 8, 1.8, 360.0, 1.0)
			_dust(at, 26, 6.0, DUST, 0.6, 0.65, 0.55)
			_chunks(at, 14, 6.5, STONE, 0.8)
			return _juice(0.7, 0.07, 0.7, 0.2)
		"elephant":
			# Monsoon Trumpet: the blast in its cone, the gust's wider cone and
			# wind streaks, music notes riding out on it, and the rain it
			# carries splashing down where the puddle lands.
			for i in 3:
				_wave(at, facing, wr * (0.55 + 0.22 * i), wa, tint, 0.5, 0.18, 0.07 * i)
			_wave(at, facing, float(s["range"]), float(s["arc"]), Color(1, 1, 1, 0.9), 0.3, 0.3)
			_gust(at, facing, wr, wa, 14, tint)
			_notes(at, facing, float(s["range"]), float(s["arc"]), 11)
			var wet := at + _v3(facing) * float(s.get("puddle_at", 3.5))
			_spray(wet + Vector3(0, 0.3, 0), facing, 18, 360.0, WATER)
			_wave(wet, facing, float(s.get("puddle_radius", 2.0)), 360.0, WATER, 0.6, 0.25, 0.15)
			return _juice(0.4, 0.03, 0.45)
		"tiger":
			# Bounce Bounce Pounce: each bounce a springy ring and a puff, the
			# pounce the full landing with claw rakes and its Shockwave.
			var hops: Array = s.get("hops", [])
			var hop: Dictionary = hops[clampi(int(ev.get("n", hops.size() - 1)), 0, hops.size() - 1)] if not hops.is_empty() else {}
			var reach := float(hop.get("range", 2.0))
			if k == "bounce":
				_wave(at, facing, reach, 360.0, Color(1, 1, 1, 0.9), 0.22, 0.25)
				_wave(at, facing, reach * 0.7, 360.0, tint, 0.3, 0.2, 0.03)
				_dust(at, 12, 3.5, DUST, 0.4, 0.45, 0.4)
				_ink(at, facing, 4, 1.0, 360.0, 0.8)
				return _juice(0.25, 0.02, 0.25)
			_wave(at, facing, reach, 360.0, Color(1, 1, 1, 0.95), 0.28, 0.22)
			_wave(at, facing, wr, 360.0, tint, 0.5, 0.14, 0.04)
			_tiger_burst(at, facing)
			_dust(at, 24, 5.5, DUST, 0.5, 0.6, 0.5)
			_chunks(at, 8, 5.0, STONE, 0.7)
			return _juice(0.6, 0.06, 0.6)
		"kangaroo":
			# Pouch Punch: each jab a white pow-star of streaks and a red glove
			# flash just ahead; the kick the full dust spray and its Shockwave.
			var blows: Array = s.get("blows", [])
			var blow: Dictionary = blows[clampi(int(ev.get("n", blows.size() - 1)), 0, blows.size() - 1)] if not blows.is_empty() else {}
			var reach := float(blow.get("range", 2.0))
			var arc := float(blow.get("arc", 100.0))
			if k == "bound":
				# Springing off its tail: a puff of dust behind it.
				_dust(at - _v3(facing) * 0.3, 10, 2.5, DUST, 0.3, 0.4, 0.35)
				return _juice(0.05, 0.0, 0.05)
			if k == "bound_land":
				# The bound lands with a thud: a dust ring, a small hit-stop and a light shake.
				_wave(at, facing, 1.6, 360.0, Color(1, 1, 1, 0.85), 0.25, 0.22)
				_dust(at, 18, 3.5, DUST, 0.35, 0.5, 0.45)
				return _juice(0.25, 0.03, 0.2)
			if k == "punch":
				var pow := at + _v3(facing) * reach * 0.75 + Vector3(0, 0.9, 0)
				_lines(pow, _v3(facing), 5, 0.6, 0.35, 0.16, Color(1, 1, 1, 0.95))
				_lines(pow, -_v3(facing), 3, 0.4, 0.3, 0.12, GLOVE)
				_wave(at, facing, reach, arc, Color(1, 1, 1, 0.85), 0.18, 0.3)
				return _juice(0.18, 0.025, 0.12)
			_wave(at, facing, reach, arc, Color(1, 1, 1, 0.9), 0.28, 0.3)
			_wave(at, facing, wr, wa, Color("fff0c8"), 0.45, 0.3, 0.05)
			_gust(at, facing, wr, wa, 8, tint)
			_spray(at, facing, 18, wa, DUST)
			_ink(at, facing, 5, 1.8, wa, 0.9)
			return _juice(0.5, 0.06, 0.4)
		"monkey":
			if k == "reappear":
				clone_puff(at + Vector3(0, 0.0, 0), 0.9)
				return _juice(0.1, 0.0, 0.1)
			if k == "staff_ready":
				# The wind-up: a glint runs up the staff, held level along the aim.
				staff_thrust(at, facing, 0.0, float(s.get("staff_windup", 0.2)))
				_lines(at + Vector3(0, 0.9, 0), -_v3(facing), 4, 0.5, 0.2, float(s.get("staff_windup", 0.2)), HAIR)
				return _juice(0.05, 0.0, 0.0)
			if k == "staff":
				# The staff strike: the staff shoots out to its full length along
				# the aim and snaps back, golden streaks racing down the lane.
				var reach := float(ev.get("r", s.get("staff_range", 4.5)))
				var width := float(s.get("staff_width", 0.4))
				staff_thrust(at, facing, reach)
				_lane(at, facing, reach, width, tint)
				_lines(at + Vector3(0, 0.9, 0), _v3(facing), 6, 1.6, width, 0.25, Color.WHITE)
				_stroke_on_floor(at, at + _v3(facing) * reach, width * 1.2, 0.6)
				return _juice(0.3, 0.03, 0.35)
			# The decoy's spin: a golden swirl at its club's reach, the swirl's
			# Shockwave rolling out past it, then the decoy goes up in smoke.
			var reach := float(s["range"])
			for i in 4:
				_wave(at, facing.rotated(PI * 0.5 * i), reach * (0.55 + 0.15 * i), 250.0, tint, 0.4, 0.2, 0.035 * i)
			_wave(at, facing, reach, 360.0, Color(1, 1, 1, 0.9), 0.28, 0.22)
			_wave(at, facing, wr, 360.0, HAIR.lightened(0.3), 0.55, 0.12, 0.06)
			_gust(at, facing.rotated(PI * 0.5), reach, 360.0, 12, tint)
			clone_puff(at, 1.1)
			return _juice(0.45, 0.04, 0.4)
		"unicorn":
			# A pulse of the Horn Beam: rainbow streaks racing out along it (the
			# beam itself is drawn on her view while it fires, client.gd).
			var n := int(ev.get("n", 0))
			var d := _v3(facing)
			_lines(at + Vector3(0, 1.3, 0), d, 4, 1.4, float(s.get("width", 0.45)), 0.3, RAINBOW[n % RAINBOW.size()])
			if n == 0:
				_lines(at + Vector3(0, 1.3, 0), d, 10, 2.2, float(s.get("width", 0.45)), 0.45, Color.WHITE)
				return _juice(0.3, 0.03, 0.35, 0.1)
			return _juice(0.04, 0.0, 0.0)
	if wr > 0.0:
		_wave(at, facing, wr, wa, tint, 0.45, 0.2)
	return _juice(0.2, 0.0, 0.15)


## The Monkey's staff strike (look only): its staff, red with golden bands of
## light, shoots out from its hands to `reach` m along facing in a blink, holds
## and snaps back (the "staff" effect in _update). With `ready` (the wind-up's
## length) it is instead held short and level, its glow brightening, for that
## long: the Telegraph.
func staff_thrust(at: Vector3, facing: Vector2, reach: float, ready := 0.0) -> void:
	var node := Node3D.new()
	add_child(node)
	var mats: Array[StandardMaterial3D] = []
	for i in 2:
		var m := _unshaded(STAFF_RED if i == 0 else Color(HAIR, 0.45), i == 1)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.05 if i == 0 else 0.1
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 1.0
		cyl.radial_segments = 10
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = Vector3(0, 0, -PI / 2)  # its length along the node's x
		mi.position = Vector3(0.5, 0, 0)
		node.add_child(mi)
		mats.append(m)
	var e := {"node": node, "age": 0.0, "life": ready if ready > 0.0 else STAFF_LIFE,
		"kind": "staff_ready" if ready > 0.0 else "staff", "mat": mats[0], "glow": mats[1],
		"alpha": 1.0, "base": at + Vector3(0, 0.9, 0), "dir": _v3(facing), "reach": reach}
	_live.append(e)
	_update(e)


## A Hair Clone puff (vanishing, reappearing, or a decoy popped by a hit): a
## ball of smoke with golden hairs flying out of it. size scales it.
func clone_puff(at: Vector3, size := 1.0) -> Dictionary:
	var ground := Vector3(at.x, 0.0, at.z)
	_dust(ground + Vector3(0, 0.5, 0), int(18 * size), 2.2 * size, SMOKE, 1.1, 0.6, 0.55 * size)
	_dust(ground, int(10 * size), 3.0 * size, SMOKE.darkened(0.15), 0.3, 0.5, 0.4 * size)
	_hairs(ground + Vector3(0, 0.9, 0), int(14 * size))
	return _juice(0.12 * size, 0.0, 0.0)


## The Lotus Dance turned a strike back (the server's "lotus" event): a swirl
## of lotus petals spins round the flung striker at `at`, a pink ring blooms
## round the dancer at `from`, and the turn's character flashes over the striker.
## yours: the local player was in it (a bigger cue).
func lotus_counter(from: Vector3, at: Vector3, yours: bool) -> Dictionary:
	var ground := Vector3(at.x, 0.0, at.z)
	var d := Vector2(at.x - from.x, at.z - from.z)
	var facing := d.normalized() if d.length() > 0.01 else Vector2(0, -1)
	_wave(Vector3(from.x, 0, from.z), facing, 2.0, 360.0, PETAL, 0.45, 0.2)
	_wave(Vector3(from.x, 0, from.z), facing, 1.2, 360.0, Color(1, 1, 1, 0.9), 0.25, 0.25)
	_lotus_bloom(Vector3(from.x, 0, from.z), 0.9)
	_petals(ground + Vector3(0, 0.9, 0), 22, 4.5, true)
	_petals(Vector3(from.x, 1.2, from.z), 10, 2.0)
	_glyph("轉", at + Vector3(0, 2.4, 0), PETAL)
	return _juice(0.4 if yours else 0.25, 0.07 if yours else 0.04, 0.6 if yours else 0.3, 0.1 if yours else 0.0)


## Lotus petals thrown out from at, fluttering down; swirl: whirled round as
## they fly (the Lotus Dance's fling).
func _petals(at: Vector3, n: int, speed: float, swirl := false) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var ang := _rng.randf() * TAU
		var out := Vector3(cos(ang), 0, sin(ang))
		var sp := speed * _rng.randf_range(0.4, 1.0)
		var vel := out * sp + Vector3(0, _rng.randf_range(0.8, 2.8), 0)
		if swirl:
			vel += Vector3(-out.z, 0, out.x) * sp * 1.2  # round in the turn of the dance
		p0.append(at + out * _rng.randf_range(0.1, 0.4))
		v.append(vel)
		s.append(_rng.randf_range(0.14, 0.24))
	var pale := int(n / 3.0)
	_burst("feather", _box_mesh(), PETAL, 1.1, p0.slice(pale), v.slice(pale), s.slice(pale), 2.5, false)
	if pale > 0:
		_burst("feather", _box_mesh(), PETAL_PALE, 1.1, p0.slice(0, pale), v.slice(0, pale), s.slice(0, pale), 2.5, false)


## A flat pink lotus opening on the floor under the dancer: eight petals
## brushed out from the centre, then fading.
func _lotus_bloom(at: Vector3, radius: float) -> void:
	var items: Array[Dictionary] = []
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		items.append({"p": Vector3(at.x, FLOOR_Y, at.z) + d * 0.1, "d": d, "len": radius, "w": radius * 0.45})
	_strokes(items, Color(PETAL, 0.55), 1.2, true)


## A fighter was shoved by a Shockwave (the server's "shove" event), k its
## strength (1 at the centre): a scuff of dust at its feet.
func shove(at: Vector3, k: float) -> Dictionary:
	_dust(Vector3(at.x, 0.0, at.z), 6 + int(8 * k), 2.5 * k + 1.0, DUST, 0.4, 0.4, 0.35)
	_wave(Vector3(at.x, 0.0, at.z), Vector2(0, -1), 0.9, 360.0, Color(1, 1, 1, 0.6), 0.22, 0.3)
	return _juice(0.12 + 0.12 * k, 0.0, 0.0)


## Trails while a signature runs, called every frame for every fighter.
## sig_buff: seconds left of a buff signature (Mouse's Scurry).
func track(id: int, animal: String, pos: Vector3, state: int, sig_buff: float, delta: float) -> void:
	var kind := String(Rules.signature(animal).get("kind", ""))
	# A vanished Monkey (kind "clone") leaves no trail: that would give it away.
	var running := (state == Fighter.State.SIGNATURE and kind != "stance" and kind != "strike" and kind != "clone") \
		or (kind == "buff" and sig_buff > 0.0)
	if not running:
		_trails.erase(id)
		return
	if not _trails.has(id):
		_trails[id] = {"pos": pos, "acc": 0.0}
		return
	var tr: Dictionary = _trails[id]
	tr["acc"] = float(tr["acc"]) + delta
	if float(tr["acc"]) < TRAIL_STEP:
		return
	tr["acc"] = 0.0
	var last: Vector3 = tr["pos"]
	tr["pos"] = pos
	if kind == "dance" and state == Fighter.State.SIGNATURE and _rng.randf() < 0.35:
		_petals(pos + Vector3(0, 0.8, 0), 1, 1.6, true)  # the Lotus Dance sheds petals as it turns
	_trail_bit(animal, last, pos)


func _trail_bit(animal: String, last: Vector3, pos: Vector3) -> void:
	var step := pos - last
	var flat := Vector3(step.x, 0.0, step.z)
	if step.length() < 0.02:
		return
	var back := -step.normalized()
	var tint: Color = TINTS.get(animal, Color.WHITE)
	var feet := Vector3(pos.x, 0.0, pos.z)
	ElementFx.trail(self, animal, pos, back)
	match animal:
		"panda":
			_stroke_on_floor(Vector3(last.x, 0, last.z), feet, 0.55, 0.85)
			_dust(feet, 3, 1.5, DUST, 0.3, 0.4, 0.35)
			_lines(pos + Vector3(0, 0.6, 0), back, 2, 1.0, 0.7, 0.16, tint)
		"rhino":
			_stroke_on_floor(Vector3(last.x, 0, last.z), feet, 0.45, 0.7)
			_dust(feet, 4, 2.0, DUST, 0.4, 0.45, 0.4)
			_lines(pos + Vector3(0, 0.7, 0), back, 3, 1.6, 0.9, 0.16, tint)
		"tiger", "monkey":
			_lines(pos + Vector3(0, 0.6, 0), back, 2, 1.3, 0.6, 0.16, tint)
		"rabbit", "mouse", "duck":
			_light_trail(animal, last, pos, back, flat, tint)


## Everything one animal's signature shows, as if it started at the right
## moment and `t` seconds have passed since its main moment (its impact, or its
## start for one without). For the gallery stills; `at` is where it ends up.
func demo(animal: String, at: Vector3, facing: Vector2, t: float, head_top: float) -> void:
	frozen = true
	var s := Rules.signature(animal)
	var w := Rules.shockwave(animal)
	var kind := String(s.get("kind", ""))
	var dur := float(s.get("time", 0.5))
	var lead := 0.0
	var from := at
	var d3 := _v3(facing)
	match kind:
		"strike":
			lead = float(s.get("windup", 0.3))
		"leap", "burrow":
			lead = dur
			from = at - d3 * float(s.get("distance", 3.0))
		"bounce":
			lead = dur
			var span := 0.0
			for h: Dictionary in s.get("hops", []):
				span += float(h["distance"])
			from = at - d3 * span
		"flurry":
			var blows: Array = s.get("blows", [])
			lead = float(blows[blows.size() - 1]["at"]) if not blows.is_empty() else 0.6
			from = at - d3 * float(s.get("hop", 0.0))  # it bounds in
		"dash":
			lead = dur * 0.8
			from = at - d3 * float(s.get("speed", 10.0)) * lead
		"buff":
			lead = 0.6
			from = at - d3 * float(Rules.archetype("light")["speed"]) * float(s.get("speed_mult", 1.5)) * lead
	if String(w.get("at", "")) == "start":
		lead = 0.0  # its main moment is the start itself
		from = at
	var id := -1000 - _live.size()
	start(animal, from, facing, head_top)
	var clock := 0.0
	var at_ground := Vector3(at.x, 0, at.z)
	var impact_ev := {"x": at.x, "z": at.z, "fx": facing.x, "fz": facing.y,
		"wr": float(w.get("range", 0.0)), "wa": float(w.get("arc", 360.0)), "ww": float(w.get("width", 0.0))}
	var fired := false
	while clock < lead + t:
		var u := clampf(clock / maxf(lead, 0.001), 0.0, 1.0)
		var pos := from.lerp(at, u)
		if kind == "leap":
			pos.y = 4.0 * u * (1.0 - u) * 1.6
		elif kind == "bounce":
			pos.y = FighterAnim.bounce_height(animal, clock)
		var moving := clock < lead or (kind == "buff" and clock < float(s.get("time", 2.0)))
		track(id, animal, pos, Fighter.State.SIGNATURE if moving else Fighter.State.NORMAL,
			1.0 if moving and kind == "buff" else 0.0, TRAIL_STEP)
		if not fired and clock >= lead:
			fired = true
			match String(w.get("at", "")):
				"impact":
					impact_ev["k"] = {"strike": "strike", "leap": "land", "burrow": "pop", "bounce": "pounce",
							"flurry": "kick"}.get(kind, "strike")
					impact(impact_ev, animal)
				"trample":
					impact_ev["k"] = "trample"
					impact(impact_ev, animal)
				"fling":
					impact_ev["k"] = "fling"
					impact(impact_ev, animal)
				"roll", "pass":
					shove(at_ground + Vector3(-d3.z, 0, d3.x) * 1.3, 1.0)
			_light_demo(animal, impact_ev, from)
		advance(TRAIL_STEP)
		clock += TRAIL_STEP


# --- The Light Signatures: Power Chord, Cheesy Scurry, Ping-Pong Smash, Umbrella Glide

## fighter id -> seconds until its next afterimage or cheese drip.
var _light_clock: Dictionary = {}
## Cheese puddles on the floor: key "owner:x:z" -> {"node", "mats", "left", "seen", "age"}.
var _puddles: Dictionary = {}


func _light_start(animal: String, ground: Vector3, at: Vector3, facing: Vector2) -> Dictionary:
	match animal:
		"rabbit":
			# She dives into the earth: dirt flies, a jade glint where she went under.
			_dust(ground, 18, 2.5, DIRT, 0.9, 0.6, 0.45)
			_chunks(ground, 10, 4.0, DIRT, 0.6)
			_wave(ground, facing, 1.0, 360.0, JADE, 0.3, 0.3)
			return _juice(0.15, 0.0, 0.1)
		"mouse":
			# Bolting: speed lines, a puff of dust and a squirt of cheese behind.
			_lines(ground + Vector3(0, 0.4, 0), -_v3(facing), 8, 1.4, 0.6, 0.22, Color(1, 1, 1, 0.9))
			_dust(ground, 10, 2.5, DUST, 0.3, 0.4, 0.3)
			return _juice(0.1, 0.0, 0.15)
		"frog":
			return _juice(0.08, 0.0, 0.1)
		"duck":
			# The umbrella snaps open: a pink burst overhead, feathers and dust below.
			_wave(ground, facing, 1.4, 360.0, CANOPY, 0.35, 0.35)
			_dust(ground, 14, 3.0, DUST, 0.3, 0.5, 0.4)
			_feathers(at + Vector3(0, 1.6, 0), 8, CANOPY.lightened(0.5), 0.14)
			_feathers(at + Vector3(0, 0.8, 0), 6)
			return _juice(0.12, 0.0, 0.12)
	return _juice(0.1, 0.0, 0.1)


func _light_impact(ev: Dictionary, animal: String, k: String, at: Vector3, facing: Vector2, wr: float) -> Dictionary:
	var s := Rules.signature(animal)
	match animal:
		"rabbit":
			if k == "pulse":
				_chord_rings(at, facing, wr, int(ev.get("n", 0)))
				return _juice(0.2 + 0.12 * float(ev.get("n", 0)), 0.0, 0.25 + 0.1 * float(ev.get("n", 0)))
			# Pop! She bursts out of the mound: dirt and a ring of earth at her reach.
			_wave(at, facing, float(s["range"]), 360.0, Color(1, 0.95, 0.8, 0.9), 0.3, 0.3)
			_chunks(at, 22, 7.5, DIRT, 1.0)
			_dust(at, 20, 4.0, DIRT.lightened(0.35), 1.2, 0.6, 0.5)
			_ink(at, facing, 6, 1.3, 360.0, 0.9)
			return _juice(0.35, 0.03, 0.3)
		"frog":
			if k == "smack":
				var to := Vector3(float(ev.get("tx", at.x)), 0.0, float(ev.get("tz", at.z)))
				_paddle_smack(at, to, facing)
				return _juice(0.5, 0.06, 0.45, 0.15)
			if k == "whiff":
				_lines(at + Vector3(0, 0.9, 0) + _v3(facing) * 0.6, _v3(facing.rotated(-1.2)), 5, 1.0, 0.4, 0.2, Color(1, 1, 1, 0.8))
				return {}
			# The lash's wind: streaks racing back down the lane toward the frog.
			var ww := float(ev.get("ww", 1.0))
			_lane(at, facing, wr, ww, TINTS["frog"])
			_spray(at + _v3(facing) * 0.6, facing, 10, 50.0, Color("9fe8d8"))
			return _juice(0.25, 0.0, 0.2)
		"duck":
			# The scolding whack: a white ring at the umbrella's reach, its gust
			# rolling out past it, petals and a stamped 叱 ("scold!").
			_wave(at, facing, Rules.UMBRELLA_WHACK_RANGE, 360.0, Color(1, 1, 1, 0.95), 0.28, 0.25)
			_wave(at, facing, wr, 360.0, CANOPY, 0.5, 0.15, 0.04)
			_ink(at, facing, 8, 1.6, 360.0, 1.0)
			_dust(at, 22, 5.0, DUST, 0.5, 0.6, 0.5)
			_feathers(at + Vector3(0, 0.6, 0), 10, CANOPY.lightened(0.45), 0.13)
			_mini_glyph("叱", at + Vector3(0, 2.2, 0), CANOPY)
			return _juice(0.45, 0.05, 0.4)
	return _juice(0.2, 0.0, 0.15)


## The gallery's stills: what the server would send after the impact.
func _light_demo(animal: String, ev: Dictionary, from: Vector3) -> void:
	var at := Vector3(float(ev["x"]), 0.0, float(ev["z"]))
	var facing := Vector2(float(ev["fx"]), float(ev["fz"]))
	match animal:
		"mouse":
			# The cheese left where the scurry started, already spread out.
			cheese_splat(from)
			var p := _make_puddle(from)
			(p["node"] as Node3D).scale = Vector3.ONE
			_puddles["demo%d" % _puddles.size()] = p
		"rabbit":
			var gap := float(Rules.signature("rabbit")["pulse_gap"])
			for n in 3:
				_chord_rings(at, facing, float(ev["wr"]) + Rules.POWER_CHORD_RANGE_STEP * n, n, gap * n)
		"frog":
			_paddle_smack(at, at + _v3(facing) * 1.3, facing, 0.35)


func _light_trail(animal: String, last: Vector3, pos: Vector3, back: Vector3, flat: Vector3, tint: Color) -> void:
	var feet := Vector3(pos.x, 0.0, pos.z)
	match animal:
		"rabbit":
			# A mound of dirt runs along under the ground.
			_dust(feet, 3, 1.2, DIRT.lightened(0.3), 0.5, 0.45, 0.35)
			if _rng.randf() < 0.5:
				_chunks(feet, 2, 2.5, DIRT, 0.35)
		"mouse":
			_lines(pos + Vector3(0, 0.35, 0), back, 3, 1.2, 0.5, 0.14, tint)
			_stroke_on_floor(Vector3(last.x, 0, last.z), feet, 0.18, 0.4)
			if _rng.randf() < 0.5:
				_dust(feet, 2, 1.0, DUST, 0.3, 0.3, 0.22)  # tiny scuffs of panicky feet
		"duck":
			if flat.length() > 0.03 and _rng.randf() < 0.3:
				_feathers(pos + Vector3(0, 0.6, 0), 1)
			if _rng.randf() < 0.25:
				_lines(pos + Vector3(0, 1.9, 0), back, 1, 0.8, 0.5, 0.25, Color(1, 1, 1, 0.6))  # air off the canopy


## Per frame for every fighter: Xiao Shu's afterimages while he scurries, and
## cheese dripping off the feet of a fighter he slowed (slow: its slow_time).
func light_look(id: int, view: Node3D, animal: String, sig_buff: float, slow: float, delta: float) -> void:
	var scurrying := animal == "mouse" and sig_buff > 0.0
	if not scurrying and slow <= 0.0:
		_light_clock.erase(id)
		return
	var c := float(_light_clock.get(id, 0.0)) - delta
	if c > 0.0:
		_light_clock[id] = c
		return
	_light_clock[id] = 0.06 if scurrying else 0.16
	if scurrying:
		_afterimage(view)
	if slow > 0.0:
		var feet := Vector3(view.position.x, 0.0, view.position.z)
		_chunks(feet + Vector3(0, 0.1, 0), 2, 1.2, CHEESE, 0.45)
		_wave(feet, Vector2(0, -1), 0.6, 360.0, Color(CHEESE, 0.7), 0.25, 0.4)


## The cheese puddles in the snapshot ("ch", RoundSim.cheese_to_array): each
## a glossy, wobbling yellow puddle with holes, that spreads as it lands and
## shrinks away as it dries up.
func cheese(list: Array, delta: float) -> void:
	for key: String in _puddles:
		(_puddles[key] as Dictionary)["seen"] = false
	for c: Array in list:
		var key := "%d:%.2f:%.2f" % [int(c[0]), float(c[1]), float(c[2])]
		if not _puddles.has(key):
			_puddles[key] = _make_puddle(Vector3(float(c[1]), 0.0, float(c[2])))
		var p: Dictionary = _puddles[key]
		p["seen"] = true
		p["left"] = float(c[3])
	for key: String in _puddles.keys():
		var p: Dictionary = _puddles[key]
		p["age"] = float(p["age"]) + delta
		if not bool(p["seen"]):
			p["left"] = float(p["left"]) - delta * 4.0  # gone from the snapshot: shrink away fast
		var left := float(p["left"])
		var node: Node3D = p["node"]
		if left <= 0.0:
			node.queue_free()
			_puddles.erase(key)
			continue
		var age := float(p["age"])
		var grow := ease(clampf(age / 0.25, 0.0, 1.0), 0.3) * (1.0 + 0.12 * sin(age * 18.0) * exp(-age * 4.0))
		var dry := clampf(left / 0.8, 0.0, 1.0)
		var wob := 1.0 + 0.03 * sin(age * 3.0 + float(node.get_instance_id() % 7))
		node.scale = Vector3(grow * wob * (0.4 + 0.6 * dry), 1.0, grow / wob * (0.4 + 0.6 * dry))


func _make_puddle(at: Vector3) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(at.x, FLOOR_Y - 0.03, at.z)
	node.rotation.y = _rng.randf() * TAU
	add_child(node)
	var r := Rules.CHEESE_RADIUS
	var goo := _lit(CHEESE)
	goo.roughness = 0.25
	goo.metallic_specular = 0.8
	var dark := _lit(CHEESE_DARK)
	# A blobby outline: a big disc and lobes round its edge.
	var disc := CylinderMesh.new()
	disc.top_radius = r * 0.82
	disc.bottom_radius = r * 0.86
	disc.height = 0.05
	_puddle_part(node, disc, goo, Vector3(0, 0.025, 0), Vector3.ONE)
	for i in 7:
		var a := TAU * i / 7.0 + _rng.randf_range(-0.25, 0.25)
		var lobe := CylinderMesh.new()
		lobe.top_radius = r * _rng.randf_range(0.22, 0.32)
		lobe.bottom_radius = lobe.top_radius * 1.05
		lobe.height = 0.045
		_puddle_part(node, lobe, goo, Vector3(cos(a), 0.0, sin(a)) * r * 0.72 + Vector3(0, 0.022, 0), Vector3.ONE)
	# Holes, and glossy bubbles of goo.
	for i in 5:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.1, 0.6) * r
		var hole := CylinderMesh.new()
		hole.top_radius = _rng.randf_range(0.08, 0.16)
		hole.bottom_radius = hole.top_radius
		hole.height = 0.06
		_puddle_part(node, hole, dark, Vector3(cos(a) * d, 0.03, sin(a) * d), Vector3.ONE)
	for i in 4:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.2, 0.7) * r
		_puddle_part(node, _sphere_mesh(), goo, Vector3(cos(a) * d, 0.05, sin(a) * d), Vector3(0.28, 0.1, 0.22))
	node.scale = Vector3(0.05, 1.0, 0.05)
	return {"node": node, "left": Rules.CHEESE_TIME, "seen": true, "age": 0.0}


func _puddle_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## The cheese lands (the "cheese" event): a gooey splash.
func cheese_splat(at: Vector3) -> Dictionary:
	var ground := Vector3(at.x, 0.0, at.z)
	_chunks(ground, 14, 4.0, CHEESE, 0.7)
	_wave(ground, Vector2(0, -1), Rules.CHEESE_RADIUS * 1.1, 360.0, Color(CHEESE, 0.9), 0.35, 0.3)
	return _juice(0.12, 0.0, 0.0)


## An opponent steps in the cheese (the "cheese_stuck" event): a sticky splash
## at its feet and strings of goo.
func cheese_stuck(at: Vector3) -> Dictionary:
	var ground := Vector3(at.x, 0.0, at.z)
	_chunks(ground + Vector3(0, 0.2, 0), 8, 2.5, CHEESE, 0.5)
	_lines(ground + Vector3(0, 0.15, 0), Vector3.UP, 5, 0.6, 0.35, 0.35, CHEESE)
	return _juice(0.08, 0.0, 0.0)


## Power Chord pulse n: speaker waves rolling out to radius (thick rings and
## ")))" arcs in jade and gold, bigger with each pulse) and music notes flung
## up and out. delay: seconds before it shows (the gallery's stills).
func _chord_rings(at: Vector3, facing: Vector2, radius: float, n: int, delay := 0.0) -> void:
	var ground := Vector3(at.x, 0.0, at.z)
	var thick := 0.18 + 0.05 * n
	_wave(ground, facing, radius, 360.0, Color(JADE, 0.95), 0.5, thick, delay)
	_wave(ground, facing, radius * 0.75, 360.0, Color(1, 1, 1, 0.85), 0.4, thick * 0.7, delay + 0.05)
	_wave(ground, facing, radius * 0.5, 360.0, Color(NOTE_GOLD, 0.9), 0.35, thick, delay + 0.1)
	for i in 4:
		var dir := facing.rotated(PI * 0.5 * i + 0.4 * n)
		for k in 3:
			_wave(ground, dir, radius * (0.45 + 0.2 * k), 50.0, Color(JADE.lightened(0.3), 0.9), 0.4, 0.12, delay + 0.06 * k)
	for i in 4 + 2 * n:
		var ang := _rng.randf() * TAU
		var d := Vector3(cos(ang), 0, sin(ang))
		_note(ground + d * 0.5 + Vector3(0, 1.0, 0), d * _rng.randf_range(2.0, 3.5) * (1.0 + 0.3 * n)
			+ Vector3(0, _rng.randf_range(1.5, 3.0), 0), NOTE_GOLD if i % 2 == 0 else JADE.lightened(0.2), delay, i % 3 == 0)
	_dust(ground, 8 + 4 * n, 3.0 + n, DUST, 0.2, 0.45, 0.4)


## The large note follows the same straight path and lifetime as the simulation.
func music_note_start(id: int, at: Vector3, direction: Vector2) -> void:
	music_note_stop(id)
	var node := MeshInstance3D.new()
	node.mesh = _note_mesh(true)
	var mat := _unshaded(Color("ffd45a"))
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = true
	node.material_override = mat
	node.scale = Vector3.ONE * 1.4
	node.position = at + Vector3.UP
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": 0.8, "kind": "light_projectile_note",
		"owner": id, "p0": node.position, "v": Vector3(direction.x, 0, direction.y) * float(Rules.signature("elephant")["note_speed"])})


func music_note_stop(id: int) -> void:
	for i in range(_live.size() - 1, -1, -1):
		if String(_live[i].get("kind", "")) == "light_projectile_note" and int(_live[i].get("owner", 0)) == id:
			(_live[i]["node"] as Node3D).queue_free()
			_live.remove_at(i)


## One music note (a quaver, or two beamed ones) flying from at with velocity
## v, wobbling, turned to face the camera, fading out.
func _note(at: Vector3, v: Vector3, color: Color, delay: float, beamed := false) -> void:
	var node := Node3D.new()
	add_child(node)
	var mat := _unshaded(color)
	mat.no_depth_test = true
	mat.render_priority = 5
	var parts: Array = [[Vector3(0, 0, 0), Vector3(0.24, 0.17, 0.05), true], [Vector3(0.1, 0.25, 0), Vector3(0.04, 0.5, 0.04), false],
		[Vector3(0.18, 0.44, 0), Vector3(0.16, 0.08, 0.04), false]]
	if beamed:
		parts = [[Vector3(0, 0, 0), Vector3(0.22, 0.16, 0.05), true], [Vector3(0.38, 0.06, 0), Vector3(0.22, 0.16, 0.05), true],
			[Vector3(0.1, 0.25, 0), Vector3(0.04, 0.5, 0.04), false], [Vector3(0.48, 0.31, 0), Vector3(0.04, 0.5, 0.04), false],
			[Vector3(0.29, 0.5, 0), Vector3(0.42, 0.08, 0.04), false]]
	for pt: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _sphere_mesh() if bool(pt[2]) else _box_mesh()
		mi.material_override = mat
		mi.position = pt[0]
		mi.scale = pt[1] * 1.6
		mi.rotation.z = 0.35 if bool(pt[2]) else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	node.position = at
	node.visible = delay <= 0.0
	_live.append({"node": node, "age": -delay, "life": 0.9, "kind": "light_note", "mat": mat, "alpha": color.a,
		"p0": at, "v": v, "spin": _rng.randf_range(-1.0, 1.0)})


## Lily-Za's smack: the paddle's red arc sweeping through where the fighter
## arrived, a white "pok" flash on it, and the ping-pong ball flying off down
## the lane, bouncing. delay: seconds before it shows (the gallery's stills).
func _paddle_smack(at: Vector3, to: Vector3, facing: Vector2, delay := 0.0) -> void:
	var ground := Vector3(at.x, 0.0, at.z)
	_wave(ground, facing.rotated(0.4), 1.9, 150.0, Color(PADDLE_RED, 0.9), 0.25, 0.35, delay)
	var hit := Vector3(to.x, 0.0, to.z)
	_wave(hit, facing, 1.1, 360.0, Color(1, 1, 1, 1.0), 0.18, 0.4, delay)
	_lines(hit + Vector3(0, 0.8, 0), _v3(facing), 8, 1.8, 0.5, 0.3, Color(1, 1, 1, 0.9))
	var node := MeshInstance3D.new()
	node.mesh = _sphere_mesh()
	var mat := _unshaded(BALL)
	node.material_override = mat
	node.scale = Vector3.ONE * 0.26
	node.visible = delay <= 0.0
	add_child(node)
	var d := _v3(facing).rotated(Vector3.UP, _rng.randf_range(-0.15, 0.15))
	_live.append({"node": node, "age": -delay, "life": 1.3, "kind": "light_ball", "mat": mat, "alpha": 1.0,
		"p0": hit + Vector3(0, 1.0, 0), "v": d * 11.0})
	_mini_glyph("乓", hit + Vector3(0, 2.0, 0), PADDLE_RED, delay)


## A small character stamped over a moment (Lily-Za's 乓 "pong!", Auntie
## Yaya's 叱 "scold!"): like the start glyph, smaller and quicker.
func _mini_glyph(ch: String, at: Vector3, tint: Color, delay := 0.0) -> void:
	var label := Label3D.new()
	label.text = ch
	label.font = UiStyle.brush_font()
	label.font_size = 95
	label.pixel_size = 0.011
	label.outline_size = 12
	label.modulate = UiStyle.INK
	label.outline_modulate = tint.lerp(UiStyle.CREAM, 0.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = at
	label.visible = delay <= 0.0
	add_child(label)
	_live.append({"node": label, "age": -delay, "life": 0.55, "kind": "light_glyph", "base": at})


## A pale lavender afterimage of view where it stands now, fading fast.
func _afterimage(view: Node3D) -> void:
	var g := Node3D.new()
	add_child(g)
	g.global_transform = view.global_transform
	var mat := _unshaded(GHOST_TINT)
	for part: String in ["Body", "Club"]:
		var n := view.get_node_or_null(part) as Node3D
		if n == null or not n.visible:
			continue
		var copy := n.duplicate() as Node3D
		g.add_child(copy)
		copy.transform = n.transform
		_tint_all(copy, mat)
	_live.append({"node": g, "age": 0.0, "life": 0.28, "kind": "light_ghost", "mat": mat, "alpha": GHOST_TINT.a})


func _tint_all(n: Node, mat: Material) -> void:
	if n is Label3D:
		(n as Label3D).visible = false
	elif n is GeometryInstance3D:
		(n as GeometryInstance3D).material_override = mat
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_tint_all(c, mat)


## Moves one of the Light Signatures' effects to its age (p: share of its life).
func _update_light(e: Dictionary, age: float, p: float) -> void:
	var node: Node3D = e["node"]
	var mat: StandardMaterial3D = e.get("mat")
	var alpha := float(e.get("alpha", 1.0))
	match String(e["kind"]):
		"light_projectile_note":
			node.position = (e["p0"] as Vector3) + (e["v"] as Vector3) * age
		"light_note":
			var drag := 2.5
			var v: Vector3 = e["v"]
			var pos: Vector3 = (e["p0"] as Vector3) + v * (1.0 - exp(-drag * age)) / drag
			pos.y += 0.15 * sin(age * 12.0 + float(e["spin"]) * 3.0)
			node.position = pos
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			if cam != null:
				node.look_at(node.global_position + (node.global_position - cam.global_position), Vector3.UP)
			node.rotate_object_local(Vector3.FORWARD, 0.4 * sin(age * 9.0) * float(e["spin"]))
			node.scale = Vector3.ONE * (0.6 + 0.6 * ease(clampf(age / 0.15, 0.0, 1.0), 0.4))
			mat.albedo_color.a = alpha * (1.0 - smoothstep(0.6, 1.0, p))
		"light_ball":
			# Off down the lane in shrinking hops.
			var v: Vector3 = e["v"]
			var pos: Vector3 = (e["p0"] as Vector3) + v * (1.0 - exp(-0.8 * age)) / 0.8
			var hop := 0.0
			var t := age
			var h := 1.0
			var period := 0.32
			while t > period and period > 0.05:
				t -= period
				h *= 0.45
				period *= 0.7
			hop = h * 4.0 * (t / period) * (1.0 - t / period)
			pos.y = 0.15 + hop * (1.0 if age > 0.32 else 0.0) + (1.0 - age / 0.32) * 0.85 * float(age <= 0.32)
			node.position = pos
			mat.albedo_color.a = alpha * (1.0 - smoothstep(0.75, 1.0, p))
		"light_glyph":
			var label := node as Label3D
			var slam := clampf(age / 0.08, 0.0, 1.0)
			label.scale = Vector3.ONE * lerpf(1.25, 1.0, ease(slam, 0.4))
			label.position = (e["base"] as Vector3) + Vector3(0, 0.4 * ease(p, 0.6), 0)
			var fade := GLYPH_ALPHA * (1.0 - smoothstep(0.4, 1.0, p))
			label.modulate.a = fade
			label.outline_modulate.a = fade * 0.6
		"light_ghost":
			mat.albedo_color.a = alpha * (1.0 - p) * (1.0 - p)


# --- Pieces ---------------------------------------------------------------

## The move's character, a small faint brush mark over the fighter, drifting up and fading.
func _glyph(ch: String, at: Vector3, tint: Color) -> void:
	if ch == "":
		return
	var label := Label3D.new()
	label.text = ch
	label.font = UiStyle.brush_font()
	label.font_size = 120
	label.pixel_size = 0.013
	label.outline_size = 14
	label.modulate = UiStyle.INK
	label.outline_modulate = tint.lerp(UiStyle.CREAM, 0.35)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = at
	add_child(label)
	# A red brush daub behind it, like a seal stamped on the moment.
	var daub := Label3D.new()
	daub.text = "●"
	daub.font = UiStyle.brush_font()
	daub.font_size = 150
	daub.pixel_size = 0.013
	daub.modulate = Color(UiStyle.LACQUER_HOT, 0.25)
	daub.outline_size = 0
	daub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	daub.no_depth_test = true
	daub.render_priority = 8
	daub.position = Vector3(0, 0, -0.01)
	label.add_child(daub)
	_live.append({"node": label, "age": 0.0, "life": GLYPH_LIFE, "kind": "glyph", "base": at, "daub": daub})


## A Shockwave front: an annular sector (a ring when arc is 360) swelling out
## to radius and fading. delay: seconds before it shows.
func _wave(at: Vector3, facing: Vector2, radius: float, arc: float, color: Color, life: float,
		thickness: float, delay := 0.0) -> void:
	if radius <= 0.0:
		return
	var node := MeshInstance3D.new()
	node.mesh = _sector_mesh(clampf(arc, 1.0, 360.0), thickness)
	var mat := _unshaded(color)
	mat.vertex_color_use_as_albedo = true
	node.material_override = mat
	node.position = Vector3(at.x, 0.1, at.z)
	node.rotation.y = atan2(-facing.y, facing.x)
	node.scale = Vector3.ONE * 0.05
	node.visible = delay <= 0.0
	add_child(node)
	_live.append({"node": node, "age": -delay, "life": life, "kind": "wave", "radius": radius, "mat": mat,
		"alpha": color.a})


## A round ink circle (an enso) brushed on the floor: drawn on, then fades.
func _enso(at: Vector3, radius: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _sector_mesh(320.0, 0.16)
	var mat := _unshaded(Color(INK, 0.8))
	mat.vertex_color_use_as_albedo = true
	node.material_override = mat
	node.position = Vector3(at.x, FLOOR_Y, at.z)
	node.rotation.y = _rng.randf() * TAU
	node.scale = Vector3.ONE * radius
	add_child(node)
	_live.append({"node": node, "age": 0.0, "life": 1.1, "kind": "fade", "mat": mat, "alpha": 0.8})


## n ink splashes flung out over the floor from at, within arc of facing.
func _ink(at: Vector3, facing: Vector2, n: int, length: float, arc: float, life: float) -> void:
	var items: Array[Dictionary] = []
	var base := atan2(facing.y, facing.x)
	for i in n:
		var ang := base + deg_to_rad(_rng.randf_range(-arc * 0.5, arc * 0.5))
		var d := Vector3(cos(ang), 0, sin(ang))
		var off := _rng.randf_range(0.2, 0.6)
		items.append({"p": Vector3(at.x, FLOOR_Y, at.z) + d * off, "d": d,
			"len": length * _rng.randf_range(0.5, 1.0), "w": _rng.randf_range(0.18, 0.34)})
		# A droplet or two beyond the stroke.
		if _rng.randf() < 0.7:
			var drop := length * _rng.randf_range(1.0, 1.4) + off
			items.append({"p": Vector3(at.x, FLOOR_Y, at.z) + d * drop, "d": d, "len": 0.22, "w": 0.18})
	_strokes(items, Color(INK, 0.85), life)


## Tig-Hu lands with a clean amber ripple and brief sparks instead of floor scars.
func _tiger_burst(at: Vector3, facing: Vector2) -> void:
	var ground := Vector3(at.x, 0.0, at.z)
	_wave(ground, facing, 1.25, 360.0, Color(1.0, 0.68, 0.25, 0.75), 0.34, 0.16)
	_lines(ground + Vector3.UP * 0.35, _v3(facing), 5, 0.7, 0.45, 0.18, Color(1.0, 0.78, 0.4, 0.8))


## A brush stroke along the floor from a to b (a dash's path).
func _stroke_on_floor(a: Vector3, b: Vector3, width: float, life: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.05:
		return
	# An even band, overlapping the last one, so the pieces join into one stroke.
	var items: Array[Dictionary] = [{"p": Vector3(a.x, FLOOR_Y, a.z) - d / length * width * 0.3, "d": d / length,
		"len": length + width * 0.6, "w": width}]
	_strokes(items, Color(INK, 0.5), life, false, _band_mesh())


## Flat brush marks on the floor (tapered unless mesh says otherwise): each
## {"p", "d", "len", "w"} draws on fast from p along d, then fades.
func _strokes(items: Array[Dictionary], color: Color, life: float, glow := false, mesh: Mesh = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh if mesh != null else _stroke_mesh()
	mm.instance_count = items.size()
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := _unshaded(color, glow)
	node.material_override = mat
	add_child(node)
	var p0 := PackedVector3Array()
	var dirs := PackedVector3Array()
	var sizes := PackedVector2Array()
	for it in items:
		p0.append(it["p"])
		dirs.append(it["d"])
		sizes.append(Vector2(float(it["len"]), float(it["w"])))
	var e := {"node": node, "age": 0.0, "life": life, "kind": "stroke", "mat": mat, "alpha": color.a,
		"p0": p0, "dir": dirs, "size": sizes}
	_live.append(e)
	_update(e)


## A dust cloud: puffs rolling out along the ground and swelling as they fade.
func _dust(at: Vector3, n: int, speed: float, color: Color, up: float, life: float, size: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var ang := _rng.randf() * TAU
		var sp := speed * _rng.randf_range(0.45, 1.0)
		p0.append(at + Vector3(cos(ang) * 0.3, 0.15 + _rng.randf() * 0.2, sin(ang) * 0.3))
		v.append(Vector3(cos(ang) * sp, up * _rng.randf_range(0.5, 1.5) * 2.0, sin(ang) * sp))
		s.append(size * _rng.randf_range(0.6, 1.2))
	_burst("puff", _sphere_mesh(), color, life, p0, v, s, 0.0)


## Debris: chunks thrown up that tumble and fall back.
func _chunks(at: Vector3, n: int, speed: float, color: Color, life: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var ang := _rng.randf() * TAU
		var out := speed * _rng.randf_range(0.2, 0.6)
		p0.append(at + Vector3(cos(ang) * 0.4, 0.2, sin(ang) * 0.4))
		v.append(Vector3(cos(ang) * out, speed * _rng.randf_range(0.7, 1.2), sin(ang) * out))
		s.append(_rng.randf_range(0.1, 0.22))
	var mat_color := color
	_burst("chunk", _box_mesh(), mat_color, life, p0, v, s, 22.0, false)


## Dust sprayed in a cone along facing (a kick, a splash).
func _spray(at: Vector3, facing: Vector2, n: int, arc: float, color: Color) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	var base := atan2(facing.y, facing.x)
	for i in n:
		var ang := base + deg_to_rad(_rng.randf_range(-arc * 0.5, arc * 0.5))
		var sp := _rng.randf_range(4.0, 9.0)
		p0.append(at + Vector3(0, 0.3, 0))
		v.append(Vector3(cos(ang) * sp, _rng.randf_range(0.5, 2.5), sin(ang) * sp))
		s.append(_rng.randf_range(0.2, 0.4))
	_burst("puff", _sphere_mesh(), color, 0.5, p0, v, s, 0.0)


## Wind streaks racing out through a cone (a gust).
func _gust(at: Vector3, facing: Vector2, reach: float, arc: float, n: int, tint: Color) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	var base := atan2(facing.y, facing.x)
	for i in n:
		var ang := base + deg_to_rad(_rng.randf_range(-arc * 0.45, arc * 0.45))
		var d := Vector3(cos(ang), 0, sin(ang))
		p0.append(at + d * _rng.randf_range(0.5, 1.5) + Vector3(0, _rng.randf_range(0.3, 1.3), 0))
		v.append(d * reach * _rng.randf_range(1.3, 1.9))
		s.append(_rng.randf_range(1.0, 1.8))
	_burst("line", _box_mesh(), Color(tint, 0.85), 0.45, p0, v, s, 0.0)


## Frog's lane: streaks racing back toward the frog, along both edges of the lane.
func _lane(at: Vector3, facing: Vector2, reach: float, width: float, tint: Color) -> void:
	var d := _v3(facing)
	var side := Vector3(-d.z, 0, d.x)
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in 12:
		var across := _rng.randf_range(-width, width)
		p0.append(at + d * _rng.randf_range(reach * 0.6, reach) + side * across + Vector3(0, _rng.randf_range(0.3, 1.0), 0))
		v.append(-d * reach * 1.6)
		s.append(_rng.randf_range(0.8, 1.4))
	_burst("line", _box_mesh(), Color(tint, 0.85), 0.4, p0, v, s, 0.0)


## Speed lines behind (or ahead of) a fighter: thin streaks along dir.
func _lines(at: Vector3, dir: Vector3, n: int, length: float, spread: float, life: float, tint: Color) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	var d := dir.normalized()
	var side := Vector3(-d.z, 0, d.x)
	for i in n:
		p0.append(at + side * _rng.randf_range(-spread, spread) + Vector3(0, _rng.randf_range(-0.3, 0.5), 0) \
			+ d * _rng.randf_range(0.3, 0.8))
		v.append(d * _rng.randf_range(2.0, 4.0))
		s.append(length * _rng.randf_range(0.6, 1.0))
	_burst("line", _box_mesh(), Color(tint, 0.8), life, p0, v, s, 0.0)


## Golden hairs flung out of a puff, spinning as they fly.
func _hairs(at: Vector3, n: int) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var ang := _rng.randf() * TAU
		var sp := _rng.randf_range(1.5, 4.0)
		p0.append(at + Vector3(cos(ang), 0, sin(ang)) * 0.2)
		v.append(Vector3(cos(ang) * sp, _rng.randf_range(0.5, 3.5), sin(ang) * sp))
		s.append(_rng.randf_range(0.25, 0.45))
	_burst("line", _box_mesh(), HAIR, 0.6, p0, v, s, 4.0)


## White feathers (or, given a colour, leaves) fluttering down.
func _feathers(at: Vector3, n: int, color := Color(1, 1, 0.97, 0.95), size := 0.16) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var ang := _rng.randf() * TAU
		p0.append(at)
		v.append(Vector3(cos(ang) * _rng.randf_range(1.0, 3.0), _rng.randf_range(1.0, 3.0), sin(ang) * _rng.randf_range(1.0, 3.0)))
		s.append(size * _rng.randf_range(0.75, 1.25))
	_burst("feather", _box_mesh(), color, 0.9, p0, v, s, 3.0, false)


## Monsoon Trumpet's music notes: n of them (♪ and ♫) fly out through the
## cone from the trunk, bobbing, facing the camera.
func _notes(at: Vector3, facing: Vector2, reach: float, arc: float, n: int) -> void:
	var base := atan2(facing.y, facing.x)
	for i in n:
		var ang := base + deg_to_rad(_rng.randf_range(-arc * 0.5, arc * 0.5))
		var d := Vector3(cos(ang), 0, sin(ang))
		var node := MeshInstance3D.new()
		node.mesh = _note_mesh(i % 3 == 0)
		var mat := _unshaded(NOTE_COLOURS[i % NOTE_COLOURS.size()])
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.no_depth_test = true
		mat.render_priority = 6
		node.material_override = mat
		var p0 := at + d * 0.9 + Vector3(0, _rng.randf_range(1.0, 2.0), 0)
		node.position = p0
		add_child(node)
		var e := {"node": node, "age": -0.03 * i, "life": NOTE_LIFE, "kind": "note", "mat": mat, "alpha": 1.0,
			"p0": p0, "v": d * reach * _rng.randf_range(1.6, 2.3), "size": _rng.randf_range(0.7, 1.1),
			"phase": _rng.randf() * TAU}
		_live.append(e)
		_update(e)


## A music note in the xy plane (for a billboard), about 0.7 m tall: ♪ with a
## flag, or (double) ♫, two heads under a beam. Cached.
func _note_mesh(double: bool) -> ArrayMesh:
	var key := "note2" if double else "note1"
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heads: Array[float] = [0.0]
	if double:
		heads.append(0.42)
	for hx in heads:
		var hy := 0.06 if hx > 0.0 else 0.0
		_note_head(st, Vector2(hx, hy))
		_note_quad(st, Vector2(hx + 0.12, hy), Vector2(hx + 0.17, hy), Vector2(hx + 0.17, hy + 0.62), Vector2(hx + 0.12, hy + 0.62))
	if double:
		_note_quad(st, Vector2(0.12, 0.54), Vector2(0.59, 0.6), Vector2(0.59, 0.7), Vector2(0.12, 0.64))
	else:
		_note_quad(st, Vector2(0.12, 0.62), Vector2(0.17, 0.62), Vector2(0.36, 0.34), Vector2(0.32, 0.4))
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _note_head(st: SurfaceTool, c: Vector2) -> void:
	var n := 12
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector2(cos(a0) * 0.16, sin(a0) * 0.11).rotated(0.4) + c
		var p1 := Vector2(cos(a1) * 0.16, sin(a1) * 0.11).rotated(0.4) + c
		st.add_vertex(Vector3(c.x, c.y, 0))
		st.add_vertex(Vector3(p0.x, p0.y, 0))
		st.add_vertex(Vector3(p1.x, p1.y, 0))


func _note_quad(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(Vector3((v as Vector2).x, (v as Vector2).y, 0))


## A set of moving bits drawn as one MultiMesh. g: gravity (m/s²).
func _burst(kind: String, mesh: Mesh, color: Color, life: float, p0: PackedVector3Array, v: PackedVector3Array,
		s: PackedFloat32Array, g: float, unshaded := true) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = p0.size()
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := _unshaded(color) if unshaded else _lit(color)
	node.material_override = mat
	add_child(node)
	var spin := PackedFloat32Array()
	for i in p0.size():
		spin.append(_rng.randf_range(-12.0, 12.0))
	var e := {"node": node, "age": 0.0, "life": life, "kind": kind, "mat": mat, "alpha": color.a,
		"p0": p0, "v": v, "s": s, "g": g, "spin": spin}
	_live.append(e)
	_update(e)


## Moves one effect to its age. Returns true when it is over.
func _update(e: Dictionary) -> bool:
	var age := float(e["age"])
	var life := float(e["life"])
	var node: Node3D = e["node"]
	if age < 0.0:
		node.visible = false
		return false
	node.visible = true
	var p := clampf(age / life, 0.0, 1.0)
	var mat: StandardMaterial3D = e.get("mat")
	var alpha := float(e.get("alpha", 1.0))
	if String(e["kind"]).begins_with("light_"):
		_update_light(e, age, p)
		return age >= life
	match String(e["kind"]):
		"glyph":
			var label := node as Label3D
			var slam := clampf(age / 0.12, 0.0, 1.0)
			var sc := lerpf(1.25, 1.0, ease(slam, 0.4))
			label.scale = Vector3.ONE * sc
			label.position = (e["base"] as Vector3) + Vector3(0, 0.5 * ease(p, 0.6), 0)
			var fade := GLYPH_ALPHA * (1.0 - smoothstep(0.4, 1.0, p))
			label.modulate.a = fade
			label.outline_modulate.a = fade * 0.6
			(e["daub"] as Label3D).modulate.a = 0.25 * fade * minf(1.0, age / 0.06)
		"wave":
			node.scale = Vector3.ONE * maxf(0.05, float(e["radius"]) * ease(p, 0.3))
			mat.albedo_color.a = alpha * pow(1.0 - p, 1.3)
		"fade":
			mat.albedo_color.a = alpha * (1.0 - smoothstep(0.5, 1.0, p))
		"staff":
			# Out to full length in a blink, held, then pulled back in and gone.
			var out := ease(clampf(age / 0.07, 0.0, 1.0), 0.4) * (1.0 - smoothstep(0.6, 1.0, p))
			node.transform = Transform3D(_axes(e["dir"] as Vector3, maxf(0.05, float(e["reach"]) * out), 1.0, 1.0),
				e["base"] as Vector3)
			(e["glow"] as StandardMaterial3D).albedo_color.a = 0.45 * (1.0 - p)
		"staff_ready":
			# Held short and level, drawn back a little, glowing brighter to the strike.
			node.transform = Transform3D(_axes(e["dir"] as Vector3, STAFF_HELD, 1.0, 1.0),
				(e["base"] as Vector3) - (e["dir"] as Vector3) * 0.25 * ease(p, 0.5))
			(e["glow"] as StandardMaterial3D).albedo_color.a = 0.25 + 0.6 * p * (0.8 + 0.2 * sin(age * 60.0))
		"stroke":
			var mm := (node as MultiMeshInstance3D).multimesh
			var p0: PackedVector3Array = e["p0"]
			var dirs: PackedVector3Array = e["dir"]
			var sizes: PackedVector2Array = e["size"]
			var grow := ease(clampf(age / 0.1, 0.0, 1.0), 0.3)
			for i in p0.size():
				var sz := sizes[i]
				mm.set_instance_transform(i, Transform3D(_axes(dirs[i], sz.x * grow, 1.0, sz.y), p0[i]))
			mat.albedo_color.a = alpha * (1.0 - smoothstep(0.45, 1.0, p))
		"note":
			# Rides out along the blast, bobbing like a tune, then fades.
			var drag := 2.2
			var fly := (1.0 - exp(-drag * age)) / drag
			node.position = (e["p0"] as Vector3) + (e["v"] as Vector3) * fly \
				+ Vector3(0, 0.35 * sin(age * 9.0 + float(e["phase"])), 0)
			node.scale = Vector3.ONE * float(e["size"]) * ease(clampf(age / 0.12, 0.0, 1.0), 0.4)
			mat.albedo_color.a = alpha * (1.0 - smoothstep(0.6, 1.0, p))
		"puff", "chunk", "line", "feather", "zap", "brolly":
			_update_bits(e, age, p)
			var kind := String(e["kind"])
			if kind == "zap":
				mat.albedo_color.a = alpha * (1.0 - p) * (0.55 + 0.45 * absf(sin(age * 47.0)))
			elif kind == "puff" or kind == "line":
				mat.albedo_color.a = alpha * (1.0 - p) * (1.0 - p)
			else:
				mat.albedo_color.a = alpha * (1.0 - smoothstep(0.7, 1.0, p))
	return age >= life


func _update_bits(e: Dictionary, t: float, p: float) -> void:
	var mm := (e["node"] as MultiMeshInstance3D).multimesh
	var p0: PackedVector3Array = e["p0"]
	var v: PackedVector3Array = e["v"]
	var s: PackedFloat32Array = e["s"]
	var spin: PackedFloat32Array = e["spin"]
	var g := float(e["g"])
	var kind := String(e["kind"])
	for i in p0.size():
		var pos: Vector3
		var b: Basis
		match kind:
			"puff":
				# Drag: the puff slows to a stop as it swells.
				var drag := 4.0
				pos = p0[i] + v[i] * (1.0 - exp(-drag * t)) / drag
				pos.y = maxf(0.1, pos.y)
				b = Basis.from_scale(Vector3.ONE * s[i] * lerpf(0.5, 1.7, sqrt(p)))
			"zap":
				# A still segment of a lightning bolt along v, s long.
				pos = p0[i]
				b = _axes(v[i], s[i], 0.045, 0.045)
			"brolly":
				# A tiny paper umbrella blown along, bobbing and rocking, canopy up.
				var drag := 1.6
				pos = p0[i] + v[i] * (1.0 - exp(-drag * t)) / drag + Vector3(0, -0.5 * g * t * t, 0) \
					+ Vector3(0, 0.15 * sin(t * 7.0 + spin[i]), 0)
				pos.y = maxf(0.1, pos.y)
				b = Basis(Vector3(cos(spin[i]), 0, sin(spin[i])), 0.6 * sin(t * 5.0 + spin[i])).scaled(Vector3.ONE * s[i])
			"chunk", "feather":
				var drag := 0.5 if kind == "chunk" else 2.5
				var fall := (1.0 - exp(-drag * t)) / drag
				pos = p0[i] + v[i] * fall + Vector3(0, -0.5 * g * t * t, 0)
				if kind == "feather":
					pos += Vector3(sin(t * 6.0 + spin[i]) * 0.25, 0, 0)
				pos.y = maxf(0.06, pos.y)
				var sz := s[i] * (1.0 - 0.4 * p)
				var axis := Vector3(1, 0.6, 0.3).rotated(Vector3.UP, spin[i]).normalized()
				var flatness := 0.25 if kind == "feather" else 1.0
				b = Basis(axis, spin[i] * t).scaled(Vector3(sz * (2.0 if kind == "feather" else 1.0), sz * flatness, sz))
			_:  # "line": a thin streak along its motion, stretching then shrinking
				pos = p0[i] + v[i] * t
				var length := s[i] * sin(PI * clampf(p * 1.1, 0.0, 1.0))
				b = _axes(v[i], maxf(0.01, length), 0.08, 0.08)
		mm.set_instance_transform(i, Transform3D(b, pos))


# --- Helpers ----------------------------------------------------------------

func _juice(shake: float, hitstop: float, kick: float, flash := 0.0) -> Dictionary:
	return {"shake": shake, "hitstop": hitstop, "kick": kick, "flash": flash}


func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## A basis whose x axis runs along d, scaled (sx along d, sy up, sz across).
func _axes(d: Vector3, sx: float, sy: float, sz: float) -> Basis:
	var x := d.normalized() if d.length_squared() > 0.000001 else Vector3.RIGHT
	var up := Vector3.UP if absf(x.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	return Basis(x * sx, y * sy, z * sz)


## A flat annular sector in the xz plane, outer radius 1, centred on +x;
## vertex alpha fades toward the inner edge and the ends of an arc.
func _sector_mesh(arc: float, thickness: float) -> ArrayMesh:
	var key := "sector_%d_%d" % [int(arc), int(thickness * 100.0)]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var segs := maxi(8, int(arc / 6.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(arc) * 0.5
	var inner := 1.0 - thickness
	for i in segs:
		var a0 := -half + 2.0 * half * float(i) / segs
		var a1 := -half + 2.0 * half * float(i + 1) / segs
		var e0 := _end_fade(float(i) / segs, arc)
		var e1 := _end_fade(float(i + 1) / segs, arc)
		var o0 := Vector3(cos(a0), 0, -sin(a0))
		var o1 := Vector3(cos(a1), 0, -sin(a1))
		var cin0 := Color(1, 1, 1, 0.0)
		var cout0 := Color(1, 1, 1, e0)
		var cout1 := Color(1, 1, 1, e1)
		for tri: Array in [[o0 * inner, cin0, o0, cout0, o1, cout1], [o0 * inner, cin0, o1, cout1, o1 * inner, cin0]]:
			for k in 3:
				st.set_color(tri[k * 2 + 1])
				st.add_vertex(tri[k * 2])
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


func _end_fade(u: float, arc: float) -> float:
	if arc >= 359.0:
		return 1.0
	return smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.82, u)


## A brush stroke: flat in xz, from x = 0 to 1, fat early and tapering to a point.
func _stroke_mesh() -> ArrayMesh:
	if _mesh_cache.has("stroke"):
		return _mesh_cache["stroke"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var w0 := 0.5 * pow(sin(PI * clampf(u0 * 0.9 + 0.1, 0.0, 1.0)), 0.6) * (1.15 - 0.6 * u0)
		var w1 := 0.5 * pow(sin(PI * clampf(u1 * 0.9 + 0.1, 0.0, 1.0)), 0.6) * (1.15 - 0.6 * u1)
		var a := Vector3(u0, 0, -w0)
		var b := Vector3(u0, 0, w0)
		var c := Vector3(u1, 0, w1)
		var d := Vector3(u1, 0, -w1)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	var mesh := st.commit()
	_mesh_cache["stroke"] = mesh
	return mesh


## A flat band in xz from x = 0 to 1, width 1, with softly rounded ends.
func _band_mesh() -> ArrayMesh:
	if _mesh_cache.has("band"):
		return _mesh_cache["band"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var w0 := 0.5 * sqrt(sin(PI * clampf(u0 * 0.8 + 0.1, 0.0, 1.0)))
		var w1 := 0.5 * sqrt(sin(PI * clampf(u1 * 0.8 + 0.1, 0.0, 1.0)))
		for v: Vector3 in [Vector3(u0, 0, -w0), Vector3(u0, 0, w0), Vector3(u1, 0, w1),
				Vector3(u0, 0, -w0), Vector3(u1, 0, w1), Vector3(u1, 0, -w1)]:
			st.add_vertex(v)
	var mesh := st.commit()
	_mesh_cache["band"] = mesh
	return mesh


func _sphere_mesh() -> SphereMesh:
	if not _mesh_cache.has("sphere"):
		var m := SphereMesh.new()
		m.radius = 0.5
		m.height = 1.0
		m.radial_segments = 8
		m.rings = 4
		_mesh_cache["sphere"] = m
	return _mesh_cache["sphere"]


func _box_mesh() -> BoxMesh:
	if not _mesh_cache.has("box"):
		_mesh_cache["box"] = BoxMesh.new()
	return _mesh_cache["box"]


func _unshaded(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
	return m


func _lit(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
