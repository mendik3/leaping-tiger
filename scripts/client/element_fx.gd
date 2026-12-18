class_name ElementFx
extends RefCounted
## Each Fighter's element (the one behind it on the select screen, see
## ElementStage) as small accents on its moves in the arena: on every Combo
## hit, bigger on the finisher, on the Signature's start and impact, and now
## and then along a Signature's trail. Look only (client only): Tig-Hu's claw
## rakes trail embers and his tail whip leaves a ring of fire, Master Bao's
## belly bump gusts bamboo leaves, Captain Salmon's slam splashes river water,
## Iron Horn throws sparks, Lao Heffalump's trunk sweep sprays rain, Xiao
## Wukong's vault kick puffs golden cloud, Lady Lotus fans petals, Roo-Roo
## kicks up red dust, Jade Rabbit's strum flashes neon beams, Xiao Shu's Nibble
## Dash leaves yellow lightning, Lily-Za's smash splashes pond water with a lily
## pad and Auntie Yaya's swing sends a gust of tiny paper umbrellas.
##
## Kept small and low so it never hides a fighter or a hit from the match
## camera. Drawn with SigFx's bits (SigFx owns and ages them), so the
## --anim-gallery stills can fast-forward them too.

const LEAF := Color(0.36, 0.62, 0.26, 0.95)
const LEAF_LIGHT := Color(0.6, 0.8, 0.36, 0.95)
const WATER := Color(0.55, 0.8, 0.98, 0.9)
const FOAM := Color(0.95, 0.98, 1.0, 0.9)
const SPARK := Color(1.0, 0.82, 0.35)
const SPARK_HOT := Color(1.0, 0.96, 0.75)
const EMBER := Color(1.0, 0.55, 0.12)
const FIRE := Color(1.0, 0.45, 0.08)
const FIRE_IN := Color(1.0, 0.82, 0.3)
const RAIN := Color(0.5, 0.68, 0.92, 0.85)
const CLOUD := Color(1.0, 0.93, 0.68, 0.95)
const CLOUD_GOLD := Color(1.0, 0.78, 0.25, 0.9)
const PETAL := Color("f29abb")
const PETAL_PALE := Color("fde3ec")
const RED_DUST := Color(0.8, 0.38, 0.2, 0.8)
const NEON: Array[Color] = [Color(1.0, 0.3, 0.8), Color(0.3, 0.9, 1.0), Color(0.4, 1.0, 0.6)]
const ZAP := Color(1.0, 0.9, 0.15)
const POND := Color(0.55, 0.85, 0.78, 0.9)
const PAD := Color(0.3, 0.6, 0.28)
const UMBRELLA := Color(0.85, 0.2, 0.14)

static var _rng := RandomNumberGenerator.new()
static var _brolly: ArrayMesh
static var _disc: CylinderMesh


## A Combo hit thrown (the "combo" event): at is the fighter's feet, facing
## its facing, n the hit (1..3), fin the finisher; reach the hit's range.
static func combo(fx: SigFx, animal: String, n: int, fin: bool, at: Vector3, facing: Vector2, reach: float) -> void:
	var d := Vector3(facing.x, 0, facing.y).normalized()
	var side := Vector3(-d.z, 0, d.x)
	var g := Vector3(at.x, 0.0, at.z)
	var front := g + d * reach * 0.55 + Vector3(0, 0.9, 0)
	var flip := 1.0 if n % 2 == 1 else -1.0
	match animal:
		"panda":
			if not fin:
				_leaves(fx, front, d, 3, 3.0, 50.0)
				return
			# Belly Bounce's bump: a green gust of bamboo leaves bursting forward.
			_leaves(fx, g + d * 0.6 + Vector3(0, 0.8, 0), d, 14, 6.0, 80.0)
			fx._gust(g, Vector2(d.x, d.z), reach * 1.3, 70.0, 6, LEAF_LIGHT)
		"bear":
			if not fin:
				fx._spray(front - Vector3(0, 0.5, 0), Vector2(d.x, d.z), 4, 60.0, Color(WATER, 0.75))
				return
			# The slam: river water splashing up and out, a ring of it on the floor.
			var hit := g + d * reach * 0.7
			fx._spray(hit + Vector3(0, 0.2, 0), Vector2(d.x, d.z), 16, 140.0, WATER)
			_drops(fx, hit + Vector3(0, 0.4, 0), d, 12, 4.0, 160.0, FOAM)
			fx._wave(hit, Vector2(d.x, d.z), 1.4, 360.0, Color(WATER, 0.8), 0.35, 0.25)
		"rhino":
			if not fin:
				_sparks(fx, front, d, 6, 5.0, 70.0)
				return
			# Horn Hook's charge: a shower of forge sparks off the horn.
			_sparks(fx, g + d * 0.9 + Vector3(0, 1.0, 0), d, 18, 7.0, 120.0)
			fx._wave(g + d * 0.6, Vector2(d.x, d.z), 1.0, 360.0, Color(EMBER, 0.6), 0.25, 0.25)
		"elephant":
			if not fin:
				_rain(fx, front + side * 0.3 * flip, 0.5, 5)
				return
			# The trunk sweep sprays rain round the half circle in front, and it
			# ripples where it falls.
			for i in 5:
				var a := deg_to_rad(-75.0 + 37.5 * i)
				var p := g + d.rotated(Vector3.UP, a) * reach * 0.8
				_rain(fx, p + Vector3(0, 1.4, 0), 0.4, 3)
				fx._wave(p, Vector2(d.x, d.z), 0.5, 360.0, Color(RAIN, 0.7), 0.4, 0.3, 0.12 + 0.03 * i)
			_drops(fx, g + d * 0.8 + Vector3(0, 1.0, 0), d, 10, 4.5, 180.0, RAIN)
		"tiger":
			if not fin:
				# A claw rake: three glowing scratches in the air, trailing embers.
				_rake(fx, front, d, side, flip)
				_embers(fx, front, 5, 0.4)
				return
			# The tail whip spins round: a ring of fire on the floor and embers flying off it.
			fx._wave(g, Vector2(d.x, d.z), reach + 0.2, 360.0, Color(FIRE, 0.85), 0.32, 0.22)
			fx._wave(g, Vector2(d.x, d.z), reach * 0.75, 360.0, Color(FIRE_IN, 0.7), 0.26, 0.18, 0.03)
			for i in 8:
				var a := TAU * i / 8.0
				_embers(fx, g + Vector3(cos(a), 0, sin(a)) * reach * 0.85 + Vector3(0, 0.3, 0), 2, 0.2)
		"monkey":
			if not fin:
				fx._dust(front - Vector3(0, 0.4, 0), 3, 1.2, CLOUD, 0.3, 0.35, 0.22)
				return
			# The pole-vault kick lands on a puff of golden somersault cloud.
			_cloud_puff(fx, g + Vector3(0, 0.05, 0), 1.0)
		"crane":
			if not fin:
				_petal_fan(fx, front, d, 4, 3.5, 60.0)
				return
			# Wing Fan's big beat: petals fanned out along it on a pink gust.
			_petal_fan(fx, g + d * 0.5 + Vector3(0, 1.0, 0), d, 16, 7.0, 50.0)
			fx._gust(g, Vector2(d.x, d.z), reach * 1.1, 50.0, 5, PETAL)
		"kangaroo":
			if not fin:
				fx._dust(g + d * 0.3, 3, 1.5, RED_DUST, 0.2, 0.35, 0.28)
				return
			# The tail kick kicks up red desert dust.
			fx._spray(g + d * 0.3, Vector2(d.x, d.z), 12, 100.0, RED_DUST)
			fx._dust(g, 10, 3.0, Color(RED_DUST, 0.65), 0.4, 0.55, 0.45)
		"rabbit":
			if not fin:
				_neon(fx, front, d, 2, 30.0, n)
				return
			# The power strum: neon beams flashing out across the stage.
			_neon(fx, g + d * 0.5 + Vector3(0, 1.1, 0), d, 7, 130.0, 0)
		"mouse":
			if not fin:
				_zap(fx, front + side * 0.25 * flip, front + d * 0.6 - side * 0.15 * flip + Vector3(0, -0.25, 0), 3)
				return
			# The Nibble Dash: yellow lightning streaked along the path he tore down.
			var from := g - d * 2.4
			for k in 2:
				var off := side * (0.3 if k == 0 else -0.3) + Vector3(0, 0.45 + 0.35 * k, 0)
				_zap(fx, from + off, g + off - d * 0.2, 7)
			fx._lines(g + Vector3(0, 0.6, 0), -d, 6, 1.6, 0.45, 0.22, Color(ZAP, 0.9))
		"frog":
			if not fin:
				_drops(fx, front - Vector3(0, 0.3, 0), d, 4, 2.5, 70.0, POND)
				return
			# The smash: a splash of pond water and a lily pad bobbing up under it.
			var hit := g + d * reach * 0.7
			_lily_pad(fx, hit)
			fx._spray(hit + Vector3(0, 0.15, 0), Vector2(d.x, d.z), 14, 160.0, POND)
			fx._wave(hit, Vector2(d.x, d.z), 1.1, 360.0, Color(POND, 0.8), 0.4, 0.25)
		"duck":
			if not fin:
				fx._lines(front, d.rotated(Vector3.UP, 0.4 * flip), 3, 0.9, 0.3, 0.2, Color(1, 1, 1, 0.75))
				return
			# The umbrella swing: a gust carrying tiny red paper umbrellas.
			fx._gust(g, Vector2(d.x, d.z), reach * 1.2, 110.0, 7, Color(1, 1, 1, 0.9))
			_brollies(fx, g + d * 0.6 + Vector3(0, 1.0, 0), d, 4)


## A Combo hit lands on the fighter at `at` (about chest high): a dab of the
## striker's element where it struck.
static func combo_hit(fx: SigFx, animal: String, at: Vector3, fin: bool) -> void:
	var k := 2 if fin else 1
	match animal:
		"panda": _leaves(fx, at, Vector3.UP, 2 * k, 2.5, 360.0)
		"bear": _drops(fx, at, Vector3.UP, 4 * k, 2.5, 360.0, WATER)
		"rhino": _sparks(fx, at, Vector3.UP, 5 * k, 4.5, 360.0)
		"elephant": _drops(fx, at, Vector3.UP, 4 * k, 2.0, 360.0, RAIN)
		"tiger": _embers(fx, at, 4 * k, 0.3)
		"monkey": fx._dust(at, 3 * k, 1.5, CLOUD, 0.3, 0.35, 0.22)
		"crane": fx._petals(at, 3 * k, 2.0)
		"kangaroo": fx._dust(at - Vector3(0, 0.5, 0), 3 * k, 1.5, RED_DUST, 0.3, 0.35, 0.25)
		"rabbit": _neon(fx, at, Vector3.UP, 2 * k, 360.0, 0, 0.6)
		"mouse": _zap(fx, at + Vector3(-0.3, 0.3, 0), at + Vector3(0.3, -0.3, 0), 3)
		"frog": _drops(fx, at, Vector3.UP, 4 * k, 2.5, 360.0, POND)
		"duck": _brollies(fx, at, Vector3.UP, k - 1)


## A Signature starts (SigFx.start): the element joins the burst.
static func sig_start(fx: SigFx, animal: String, at: Vector3, facing: Vector2) -> void:
	var g := Vector3(at.x, 0.0, at.z)
	var d := Vector3(facing.x, 0, facing.y).normalized()
	match animal:
		"panda": _leaves(fx, g + Vector3(0, 0.6, 0), Vector3.UP, 8, 3.0, 360.0)
		"rhino": _sparks(fx, g - d * 0.4 + Vector3(0, 0.3, 0), -d, 10, 5.0, 90.0)
		"elephant": _rain(fx, g + d * 1.5 + Vector3(0, 2.2, 0), 1.2, 8)
		"tiger": _embers(fx, g + Vector3(0, 0.3, 0), 8, 0.5)
		"monkey": _cloud_puff(fx, g + Vector3(0, 0.05, 0), 0.8)
		"kangaroo": fx._dust(g, 6, 2.0, RED_DUST, 0.3, 0.45, 0.35)
		"rabbit": _neon(fx, g + Vector3(0, 0.3, 0), Vector3.UP, 4, 120.0, 0)
		"mouse": _zap(fx, g + Vector3(0, 0.4, 0) - d * 0.2, g - d * 1.6 + Vector3(0, 0.5, 0), 5)
		"frog": _drops(fx, g + Vector3(0, 0.5, 0), d, 5, 3.0, 50.0, POND)
		"duck": _brollies(fx, at + Vector3(0, 1.4, 0), -d, 2)


## A Signature's impact (SigFx.impact, the server's "sig_fx" event; k its kind).
static func sig_impact(fx: SigFx, animal: String, k: String, at: Vector3, facing: Vector2, wr: float) -> void:
	var g := Vector3(at.x, 0.0, at.z)
	var d := Vector3(facing.x, 0, facing.y).normalized()
	var f2 := Vector2(d.x, d.z)
	match animal:
		"panda":
			if k == "scoop":
				_leaves(fx, g + Vector3(0, 0.6, 0), Vector3.UP, 4, 2.5, 360.0)
				return
			# Dumpling Avalanche's bounce: bamboo leaves whirled off the ball.
			_leaves(fx, g + Vector3(0, 0.6, 0), Vector3.UP, 16, 5.5, 360.0)
			fx._wave(g, f2, wr * 0.85, 360.0, Color(LEAF_LIGHT, 0.55), 0.45, 0.14, 0.05)
		"bear":
			if k == "hook":
				return
			# The salmon slap: river ripples rolling out under the spray.
			for i in 2:
				fx._wave(g + d * 1.0, f2, 1.2 + 0.7 * i, 360.0, Color(FOAM, 0.7), 0.5, 0.12, 0.08 + 0.1 * i)
		"rhino":
			# Iron Wall Charge's stomp: forge sparks showering off the ground.
			_sparks(fx, g + Vector3(0, 0.3, 0), Vector3.UP, 26, 8.0, 360.0)
			fx._wave(g, f2, wr * 0.6, 360.0, Color(EMBER, 0.65), 0.3, 0.2)
		"elephant":
			# Monsoon Trumpet: the rain coming down over the puddle.
			var wet := g + d * float(Rules.signature("elephant").get("puddle_at", 3.5))
			_rain(fx, wet + Vector3(0, 2.6, 0), 1.6, 18)
		"tiger":
			if k == "bounce":
				_embers(fx, g + Vector3(0, 0.2, 0), 6, 0.6)
				return
			# The pounce: a ring of fire on landing, embers flung up.
			fx._wave(g, f2, wr * 0.75, 360.0, Color(FIRE, 0.8), 0.4, 0.2, 0.02)
			_embers(fx, g + Vector3(0, 0.2, 0), 18, 1.2)
		"monkey":
			if k == "reappear":
				_cloud_puff(fx, g + Vector3(0, 0.05, 0), 0.6)
				return
			if k == "staff_ready":
				return
			if k == "staff":
				_cloud_puff(fx, g + d * float(Rules.signature("monkey").get("staff_range", 4.5)) + Vector3(0, 0.05, 0), 0.4)  # a wisp at the staff's tip
				return
			_cloud_puff(fx, g + Vector3(0, 0.05, 0), 1.1)
		"crane":
			fx._petals(g + Vector3(0, 1.0, 0), 8, 3.0, true)
		"kangaroo":
			if k == "punch":
				fx._dust(g + d * 0.4, 3, 1.4, RED_DUST, 0.3, 0.35, 0.28)
				return
			if k == "bound" or k == "bound_land":
				fx._dust(g, 8 if k == "bound_land" else 5, 2.5, RED_DUST, 0.3, 0.45, 0.35)
				return
			fx._spray(g + d * 0.4, f2, 14, 120.0, RED_DUST)
		"rabbit":
			if k == "pulse":
				_neon(fx, g + Vector3(0, 0.5, 0), d, 3, 140.0, 0)
				return
			# Popping up: stage lights flaring up out of the mound.
			_neon(fx, g + Vector3(0, 0.4, 0), Vector3.UP, 8, 120.0, 0)
		"mouse":
			pass
		"frog":
			if k == "smack":
				var to := Vector3(float(at.x), 0.0, float(at.z)) + d * 1.3
				fx._spray(to + Vector3(0, 0.2, 0), f2, 12, 140.0, POND)
				_lily_pad(fx, to)
		"duck":
			# The scolding whack: a gust of little umbrellas all round.
			_brollies(fx, g + Vector3(0, 0.9, 0), Vector3.UP, 5)


## Now and then along a Signature's trail (SigFx._trail_bit).
static func trail(fx: SigFx, animal: String, pos: Vector3, back: Vector3) -> void:
	match animal:
		"tiger":
			if _rng.randf() < 0.5:
				_embers(fx, pos + Vector3(0, 0.4, 0), 1, 0.2)
		"mouse":
			if _rng.randf() < 0.35:
				var p := pos + Vector3(0, 0.4, 0)
				_zap(fx, p, p + back * 0.9 + Vector3(0, _rng.randf_range(-0.2, 0.2), 0), 3)
		"panda":
			if _rng.randf() < 0.3:
				_leaves(fx, pos + Vector3(0, 0.5, 0), back, 1, 2.0, 120.0)
		"rhino":
			if _rng.randf() < 0.4:
				_sparks(fx, Vector3(pos.x, 0.15, pos.z), back + Vector3.UP * 0.4, 2, 4.0, 60.0)
		"duck":
			if _rng.randf() < 0.08:
				_brollies(fx, pos + Vector3(0, 1.6, 0), back, 1)


# --- The bits ---------------------------------------------------------------

## Bamboo leaves flung along dir (within arc degrees round it; 360: all round), fluttering down.
static func _leaves(fx: SigFx, at: Vector3, dir: Vector3, n: int, speed: float, arc: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var out := _out(dir, arc)
		p0.append(at + out * 0.2)
		v.append(out * speed * _rng.randf_range(0.5, 1.0) + Vector3(0, _rng.randf_range(0.5, 2.0), 0))
		s.append(_rng.randf_range(0.15, 0.22))
	var half := n / 2
	fx._burst("feather", fx._box_mesh(), LEAF, 1.0, p0.slice(half), v.slice(half), s.slice(half), 2.0, false)
	if half > 0:
		fx._burst("feather", fx._box_mesh(), LEAF_LIGHT, 1.0, p0.slice(0, half), v.slice(0, half), s.slice(0, half), 2.0, false)


## Forge sparks: bright streaks flying out and glowing bits arcing down.
static func _sparks(fx: SigFx, at: Vector3, dir: Vector3, n: int, speed: float, arc: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var out := _out(dir, arc)
		p0.append(at)
		v.append(out * speed * _rng.randf_range(0.5, 1.0) + Vector3(0, _rng.randf_range(1.0, 4.0), 0))
		s.append(_rng.randf_range(0.05, 0.09))
	fx._burst("chunk", fx._box_mesh(), SPARK, 0.55, p0, v, s, 16.0, true)
	var lp := PackedVector3Array()
	var lv := PackedVector3Array()
	var ls := PackedFloat32Array()
	for i in maxi(2, n / 2):
		lp.append(at)
		lv.append(_out(dir, arc) * speed * _rng.randf_range(0.8, 1.3))
		ls.append(_rng.randf_range(0.35, 0.6))
	fx._burst("line", fx._box_mesh(), SPARK_HOT, 0.2, lp, lv, ls, 0.0)


## Embers rising and drifting out from at.
static func _embers(fx: SigFx, at: Vector3, n: int, spread: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var a := _rng.randf() * TAU
		p0.append(at + Vector3(cos(a), 0, sin(a)) * spread * _rng.randf())
		v.append(Vector3(cos(a) * _rng.randf_range(0.3, 1.2), _rng.randf_range(0.5, 1.5), sin(a) * _rng.randf_range(0.3, 1.2)))
		s.append(_rng.randf_range(0.05, 0.09))
	fx._burst("chunk", fx._box_mesh(), EMBER, 0.75, p0, v, s, -2.5, true)


## Three short glowing scratches across the air in front (a claw rake), slanting with flip.
static func _rake(fx: SigFx, at: Vector3, d: Vector3, side: Vector3, flip: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	var slash := (side * flip + Vector3(0, -0.8, 0)).normalized()
	for i in 3:
		p0.append(at + Vector3(0, 0.25 * (i - 1), 0) + d * 0.1 * i - slash * 0.3)
		v.append(slash * 2.6)
		s.append(0.9)
	fx._burst("line", fx._box_mesh(), Color(FIRE, 0.95), 0.3, p0, v, s, 0.0)


## Droplets thrown along dir that fall back (water, rain or pond).
static func _drops(fx: SigFx, at: Vector3, dir: Vector3, n: int, speed: float, arc: float, color: Color) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var out := _out(dir, arc)
		p0.append(at)
		v.append(out * speed * _rng.randf_range(0.4, 1.0) + Vector3(0, _rng.randf_range(1.5, 3.5), 0))
		s.append(_rng.randf_range(0.08, 0.14))
	fx._burst("chunk", fx._sphere_mesh(), color, 0.6, p0, v, s, 14.0, true)


## Rain streaks falling from above `at`, within radius.
static func _rain(fx: SigFx, at: Vector3, radius: float, n: int) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var a := _rng.randf() * TAU
		p0.append(at + Vector3(cos(a), 0, sin(a)) * radius * sqrt(_rng.randf()) + Vector3(0, _rng.randf_range(0.0, 0.6), 0))
		v.append(Vector3(0.6, -7.0, 0.2))
		s.append(_rng.randf_range(0.4, 0.6))
	fx._burst("line", fx._box_mesh(), RAIN, 0.3, p0, v, s, 0.0)


## Golden somersault cloud: cream puffs rolling out, a gold rim and a curl of gold.
static func _cloud_puff(fx: SigFx, at: Vector3, size: float) -> void:
	fx._dust(at + Vector3(0, 0.2, 0), int(12 * size), 2.4 * size, CLOUD, 0.3, 0.6, 0.45 * size)
	fx._dust(at + Vector3(0, 0.1, 0), int(6 * size), 1.6 * size, CLOUD_GOLD, 0.2, 0.5, 0.3 * size)
	fx._wave(at, Vector2(1, 0), 1.2 * size, 300.0, Color(CLOUD_GOLD, 0.8), 0.45, 0.18)


## Petals fanned out along dir.
static func _petal_fan(fx: SigFx, at: Vector3, dir: Vector3, n: int, speed: float, arc: float) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var out := _out(dir, arc)
		p0.append(at + out * 0.2)
		v.append(out * speed * _rng.randf_range(0.5, 1.0) + Vector3(0, _rng.randf_range(0.3, 1.6), 0))
		s.append(_rng.randf_range(0.14, 0.22))
	var pale := n / 3
	fx._burst("feather", fx._box_mesh(), PETAL, 1.0, p0.slice(pale), v.slice(pale), s.slice(pale), 2.0, false)
	if pale > 0:
		fx._burst("feather", fx._box_mesh(), PETAL_PALE, 1.0, p0.slice(0, pale), v.slice(0, pale), s.slice(0, pale), 2.0, false)


## Neon stage beams flashing out from at, along dir within arc (in rock-show
## colours, starting from colour c0).
static func _neon(fx: SigFx, at: Vector3, dir: Vector3, n: int, arc: float, c0: int, length := 1.6) -> void:
	for c in 3:
		var p0 := PackedVector3Array()
		var v := PackedVector3Array()
		var s := PackedFloat32Array()
		for i in n:
			if (i + c0) % 3 != c:
				continue
			var out := _out(dir, arc)
			out.y += _rng.randf_range(0.0, 0.5)
			p0.append(at)
			v.append(out.normalized() * 7.0)
			s.append(length * _rng.randf_range(0.8, 1.2))
		if not p0.is_empty():
			fx._burst("line", fx._box_mesh(), NEON[c], 0.24, p0, v, s, 0.0)


## A yellow lightning streak from a to b, zigzagging in segs flickering pieces.
static func _zap(fx: SigFx, a: Vector3, b: Vector3, segs: int) -> void:
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var off := d.cross(up).normalized()
	var last := a
	for i in segs:
		var u := (i + 1) / float(segs)
		var next := a + d * u + (off * _rng.randf_range(-0.22, 0.22) + Vector3(0, _rng.randf_range(-0.15, 0.15), 0) if i < segs - 1 else Vector3.ZERO)
		p0.append(last)
		v.append(next - last)
		s.append((next - last).length())
		last = next
	fx._burst("zap", fx._box_mesh(), ZAP, 0.32, p0, v, s, 0.0)


## Tiny red paper umbrellas blown along dir, bobbing as they drift down.
static func _brollies(fx: SigFx, at: Vector3, dir: Vector3, n: int) -> void:
	if n <= 0:
		return
	var p0 := PackedVector3Array()
	var v := PackedVector3Array()
	var s := PackedFloat32Array()
	for i in n:
		var out := _out(dir, 100.0)
		p0.append(at + out * 0.3)
		v.append(out * _rng.randf_range(3.0, 5.5) + Vector3(0, _rng.randf_range(1.5, 3.0), 0))
		s.append(_rng.randf_range(0.17, 0.22))
	fx._burst("brolly", _brolly_mesh(), UMBRELLA, 1.1, p0, v, s, 1.6, false)


## A lily pad bobbing up on the floor at `at`, then fading.
static func _lily_pad(fx: SigFx, at: Vector3) -> void:
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 0.5
		_disc.bottom_radius = 0.5
		_disc.height = 0.04
		_disc.radial_segments = 20
		_disc.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = _disc
	var mat := fx._lit(PAD)
	node.material_override = mat
	node.position = Vector3(at.x, SigFx.FLOOR_Y + 0.02, at.z)
	node.scale = Vector3(1.1, 1.0, 1.1)
	fx.add_child(node)
	fx._live.append({"node": node, "age": 0.0, "life": 1.1, "kind": "fade", "mat": mat, "alpha": 1.0})


## A unit paper umbrella (canopy a shallow cone, a stick under it), cached.
static func _brolly_mesh() -> ArrayMesh:
	if _brolly != null:
		return _brolly
	var canopy := CylinderMesh.new()
	canopy.top_radius = 0.04
	canopy.bottom_radius = 1.0
	canopy.height = 0.45
	canopy.radial_segments = 10
	canopy.rings = 1
	var stick := CylinderMesh.new()
	stick.top_radius = 0.05
	stick.bottom_radius = 0.05
	stick.height = 1.0
	stick.radial_segments = 4
	stick.rings = 1
	var st := SurfaceTool.new()
	st.append_from(canopy, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)))
	st.append_from(stick, 0, Transform3D(Basis.IDENTITY, Vector3(0, -0.3, 0)))
	_brolly = st.commit()
	return _brolly


## A random direction within arc degrees round dir, kept level (dir UP or 360: any way round).
static func _out(dir: Vector3, arc: float) -> Vector3:
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length_squared() < 0.0001 or arc >= 359.0:
		var a := _rng.randf() * TAU
		return Vector3(cos(a), 0, sin(a))
	var base := atan2(flat.z, flat.x) + deg_to_rad(_rng.randf_range(-arc * 0.5, arc * 0.5))
	return Vector3(cos(base), 0, sin(base))
