extends BossView
## Lady Lung, the Pearl Dragon (client only, look only; ADR 0014). Draws the
## snapshot's "boss" array (DragonBoss.to_snapshot): its long body laid along
## the sim's path (flying, or lying across the void as a bridge with a flat,
## lit back that reads as walkable), its head with whiskers and mane, the
## Pearl (with LAO-9000's green glitch now and then), its Pearl bolts, and on
## the floor its Pearl holes (cups with pennants) and its Telegraphs: the
## dive's glowing landing lane, the tail's arc,
## the cloud it means to puff, the lift-off ripple running tail to head, and
## its Rage's fire clouds. Her Thunder imps ride the drifting clouds: little
## puffy cloud sprites made here from primitives (no model), jade, white and
## gold like her, two glowing eyes and a spark that swells in their Telegraph;
## their lightning orbs crackle across the floor.
##
## Its model is assets/bosses/dragon.glb (docs/boss-pearl-dragon.md): body
## nodes seg_00... laid on the sim's body points, a head node ("head", with
## whisker_l / whisker_r hidden as they break, and the claw_pearl socket), its
## clips played by act. Until that lands (or if it will not load) a code
## dragon of primitives stands in. assets/bosses/dragon_pearl.glb is the
## Pearl, a glowing sphere without it. Sounds play by event name
## (dragon_<what>.wav, a missing one skipped for an older stand-in).
##
## The Cloud wave is drawn here as a wall of storm-cloud billows (no longer
## dragon_cloud_wave.glb, whose thin inked roll read as a dark rope). Her
## segments covering a fighter fade see-through, with a ring and marker drawn
## through her. Impacts, glows, trails and lightning go through dragon_fx.gd's
## fixed pools, and a big impact holds her pose a beat (her own hit-stop).

const GLB := "res://assets/bosses/dragon.glb"
const PEARL_GLB := "res://assets/bosses/dragon_pearl.glb"
const BOLT_GLB := "res://assets/bosses/dragon_bolt.glb"
const ORB_GLB := "res://assets/bosses/dragon_imp_orb.glb"
const FLAME_SWAY_HZ := 1.8     ## the flames' slow breathing (no frame swaps: they jittered)
const FLAME_SWAY := 0.07      ## how far they breathe, a fraction of their size
const FLAME_SPIN := 0.5       ## rad/s the Pearl's aura turns, so its tongues flow round
const PEARL_FLAME_H := 0.5    ## the Pearl aura's height, scaled so it hugs the Pearl
const BOLT_FLAME_LEN := 0.7   ## the bolt flame's tongues, shortened along its trail (+Z)
const BACK_TINT_A := 0.45  ## a returned shot's tint over its model
## The clip for each DragonBoss.Act, and the ones that loop.
const DRAGON_CLIPS := ["Idle", "DiveWindup", "Dive", "Idle", "Idle", "Bolt", "Idle", "Idle", "Laugh", "Crash",
	"Stunned", "Liftoff", "Sulk", "Laugh", "Rage", "Defeated", "DiveWindup", "DiveWindup", "Dive"]
const DRAGON_LOOPS := ["Idle", "Stunned"]
const JADE := Color("2f9e6e")
const JADE_DARK := Color("1d6b4a")
const GOLD := Color("e3b23c")
const BELLY := Color("f1d98a")
const MANE := Color("ff6a2b")
const PEARL_COL := Color("fff4f8")
const GLITCH_COL := Color("33ff88")
const LANE_COL := Color(0.95, 0.68, 0.12)
const CRASH_COL := Color(1.0, 0.45, 0.25)
const TAIL_COL := Color(0.95, 0.32, 0.1)
const FIRE_COL := Color(1.0, 0.35, 0.08, 0.75)
const BRIDGE_COL := Color(1.0, 0.93, 0.62, 0.55)
const WHIP_EASE := 0.45   ## s to ease from the tail sweep back to flight
const WHIP_LOW := 0.45    ## m: her tail's height as it sweeps the floor
const WHIP_UNWIND := 0.1  ## s: the sweep catching up from the windup's wind-back
const DRAGON_BLEND := 0.25  ## s: her head clips cross-fade a touch longer than a boar's
const WHIP_BEND := 3.0   ## m: the bend from her tail's arm onto the arc's edge
const PATH_SUBDIV := 6    ## curve samples between two of the sim's body points
const SHAPE_LAG := 0.12   ## s: how far the tail tip's shape lags the head's (follow-through)
const LIE_RATE := 7.0     ## /s: easing into and out of lying as a bridge, and of the sway
const GUST_COL := Color(0.97, 0.98, 1.0)  ## the tail sweep's wind and cloud
const GUST_OUT := 0.8    ## s the gust's wake lingers after the sweep, handing off to the wave
const FLUTTER := preload("res://scripts/client/dragon_flutter.gd")
## Her poses (view only): springs toward each act's pose, so a release
## overshoots into follow-through instead of stopping dead.
const COIL_K := 90.0      ## the coil's stiffness (/s^2): 1 coiled back, below 0 stretched out
const COIL_C := 11.0      ## and its damping (/s): a little under critical, it overshoots
const REAR_K := 110.0     ## the rear-up before her bolts
const REAR_C := 10.0
const SNAKE_AMP := 0.42   ## m: the S-wave's sideways swing at her tail
const SNAKE_HZ := 0.38    ## its beats a second
const SNAKE_K := 0.5      ## rad a metre down her body: one S over her length
const BANK := 1.6         ## her lean into a turn per unit of curvature
const BANK_MAX := 0.65    ## and its most (the up vector's sideways part)
const CRASH_FOR := 1.3    ## s the crash's squash and bounce ring on
const LAUNCH_FOR := 1.1   ## s the lift-off's whip runs down her body
const BREATH_HZ := 0.42   ## her slow, limp breathing as a bridge
const WAVE_GROW := 0.3    ## s a wave segment takes to swell to full
const WAVE_UNFURL := 0.22 ## s the wave takes to unfurl along its front from her tail's side
const WAVE_WAKE := 1.0    ## m of churned wake behind the front
## Pearl holes, drawn only, in the Sea of Clouds' own look: a dark opening
## onto the night sky below, cloud curls (the floor's lavender scrolls)
## swirling round it into the dark, and a faint jade and gold glow at its lip;
## a jade ring where its lip draws a struck Pearl in. The one holding the
## Pearl glows pearl-pink, its curls spinning faster.
const HOLE_SKY := Color(0.07, 0.06, 0.2, 0.97)
const HOLE_DEEP := Color(0.01, 0.01, 0.06, 1.0)
const HOLE_STAR := Color(0.85, 0.85, 1.0, 0.8)
const HOLE_CURL := Color(0.56, 0.5, 0.78, 0.95)
const HOLE_CURL_DARK := Color(0.33, 0.28, 0.58, 0.95)
const HOLE_JADE := Color(0.2, 0.75, 0.5, 0.55)
const HOLE_GOLD := Color(0.95, 0.75, 0.3, 0.7)
const HOLE_PULL_COL := Color(0.2, 0.7, 0.48, 0.35)
const HOLE_SUNK_COL := Color(1.0, 0.6, 0.85, 0.9)
const HOLE_ARMS := 4       ## cloud curls swirling round each hole
## The target hole (the only one that takes the Pearl, s[36]) glows gold: a
## thick gold lip, a soft gold halo and rings pulsing out; the other holes'
## glow dims to HOLE_DIM so it stands out.
const TARGET_GOLD := Color(1.0, 0.82, 0.3, 0.95)
const HOLE_DIM := 0.35
const TARGET_RIM := Color(0.85, 0.5, 0.12, 1.0)   ## its opening, glowing up from below
const TARGET_CORE := Color(1.0, 0.96, 0.75, 1.0)
const PUFF_COL := Color(0.75, 0.9, 1.0, 0.8)
## The Cloud wave: a surging wall of storm cloud, billows of lit cloud
## piled along its arc front (slate indigo at the foot, lavender grey up its
## face, never white, so it stands out on the cream floor), a dark band of its
## shadow ahead, a churned wake behind and lightning flickering in its crest.
const WAVE_FOOT := Color(0.2, 0.21, 0.38, 0.9)
const WAKE_COL := Color(0.36, 0.37, 0.6)  ## the churned wake behind a Cloud wave
const STORM_FOOT := Color(0.17, 0.17, 0.32)
const STORM_MID := Color(0.31, 0.31, 0.5)
const STORM_TOP := Color(0.47, 0.46, 0.64)
const STORM_SPRAY := Color(0.5, 0.5, 0.7, 0.85)  ## the spray and foam it throws
const STORM_BOLT := Color(0.85, 0.75, 1.0, 0.95)
## Kept slim, close to the sim's band (DRAGON_WAVE_HALF either side of the
## front), so it reads as a line a Dodge carries you through.
const BILLOW_BACK: Array[float] = [-0.05, 0.15, 0.35, 0.55]   ## m behind the front, per row (foot first)
const BILLOW_RAD: Array[float] = [0.62, 0.7, 0.66, 0.5]     ## radius, per row
const BILLOW_HGT: Array[float] = [0.32, 0.72, 1.12, 1.4]    ## height, per row (for a 1.4 m wall)
const BILLOW_STEP := 0.42  ## m between billows along the front
const BILLOW_R := 0.36     ## m: a front billow's radius
const WAVE_TALL := 0.85    ## m: the wall's crest height, full grown
const DASH_COL := Color(0.78, 0.04, 0.22)
const BOLT_COL := Color(0.72, 0.05, 0.55)
const BOLT_BACK_COL := Color(0.0, 0.55, 0.4)
## Segment radii of the code dragon, head end to tail tip.
const SEG_R0 := 0.85
const SEG_R1 := 0.3
# --- Her entrance ------------------------------------------------------------------

## Cloud bursting where she breaks up through the sea and past the floor's
## height, cloud streaming off her as she climbs, and her roar's shock wave.
func _intro_fx(e: float, head: Vector3, pts: Array[Vector3]) -> void:
	var c := _moves.rise_at
	var inward := Vector3(_moves.rise_in.x, 0.0, _moves.rise_in.y)
	if _intro_puffed == 0 and e >= MOVES.INTRO_RISE + 0.1:
		# Breaking up through the sea of cloud below: a swirl of cloud flung up.
		_intro_puffed = 1
		var sea := Vector3(c.x, -22.0, c.z)
		_fx.shock(sea, 1.0, 9.0, 0.8, 0.7, Color(DUST_COL, 0.8))
		for _q in 24:
			var v := Vector3(_puff_rng.randf_range(-5, 5), _puff_rng.randf_range(8, 18), _puff_rng.randf_range(-5, 5))
			_fx.puff(sea + Vector3(0, 2, 0), v, _puff_rng.randf_range(1.4, 2.4), 1.4, Color(0.95, 0.94, 1.0, 0.9), 1.6)
	if _intro_puffed == 1 and head.y > -1.0:
		# Past the floor's height, by the rim: a ring of cloud and spray.
		_intro_puffed = 2
		_fx.shock(Vector3(c.x, 0.1, c.z), 0.8, 6.0, 0.6, 0.35, Color(DUST_COL, 0.85))
		for _q in 18:
			var v := Vector3(_puff_rng.randf_range(-4, 4), _puff_rng.randf_range(3, 9), _puff_rng.randf_range(-4, 4))
			_fx.puff(Vector3(c.x, 0.0, c.z), v, _puff_rng.randf_range(0.9, 1.6), 1.1, Color(0.97, 0.97, 1.0, 0.9), 2.2)
		_fx.spark_burst(Vector3(c.x, 1.0, c.z), 16, 9.0, SPARK_GOLD, 0.4, 0.6, 0.9)
	if _intro_puffed == 2 and e >= MOVES.INTRO_ROAR + 0.05:
		# The roar: a shock wave from her jaws over the floor, a shake, gold sparks.
		_intro_puffed = 3
		_shake = maxf(_shake, 0.35)
		var mouth := head + inward * 1.6
		_fx.shock(mouth, 0.6, 7.0, 0.55, 0.3, Color(1.0, 0.9, 0.7, 0.8))
		_fx.shock(Vector3(mouth.x, 0.12, mouth.z) + inward * 2.0, 1.0, 11.0, 0.9, 0.45, Color(SPARK_GOLD, 0.7))
		_fx.spark_burst(mouth, 20, 10.0, SPARK_GOLD, 0.45, 0.6, 0.3)
		_fx.flash(mouth, 3.0, Color(1.0, 0.95, 0.8, 0.85), 0.25)
	if _intro_puffed == 3 and e >= MOVES.INTRO_ROAR + 0.3:
		_intro_puffed = 4
		var mouth := head + inward * 1.6
		_fx.shock(mouth, 0.6, 9.0, 0.6, 0.25, Color(1.0, 0.85, 0.6, 0.6))
	# Cloud streaming off her length as she climbs out of the sea.
	if e > MOVES.INTRO_RISE and e < MOVES.INTRO_SWOOP and _puff_rng.randf() < 0.55:
		var i := _puff_rng.randi_range(0, maxi(0, pts.size() - 1))
		if i < pts.size() and pts[i].y > -20.0 and pts[i].y < 4.0:
			var v := Vector3(_puff_rng.randf_range(-1.5, 1.5), _puff_rng.randf_range(-2.5, 0.5), _puff_rng.randf_range(-1.5, 1.5))
			_fx.puff(pts[i], v, _puff_rng.randf_range(0.6, 1.1), 0.9, Color(0.96, 0.96, 1.0, 0.8), 2.5)


# --- Her defeat ----------------------------------------------------------------------

func _start_defeat(head: Vector3, pts: Array[Vector3], lying: bool) -> void:
	_defeat_t = 0.0
	_defeat_lying = lying
	_melted = 0
	_pearl_burst = false
	var face := Vector2.RIGHT
	if not pts.is_empty():
		face = Vector2(head.x - pts[0].x, head.z - pts[0].z)
	if lying:
		# Riders stand on her: her body stays, her head rears up and out to her side.
		_defeat_c = Vector3(head.x, 0.4, head.z)
		var along := Vector3(face.x, 0.0, face.y).normalized() if face.length_squared() > 0.0001 else Vector3.FORWARD
		_defeat_side = Vector3(-along.z, 0.0, along.x)
		if _defeat_side.z > 0.0:
			_defeat_side = -_defeat_side
	else:
		# The camera eases in on the Round's winner (the `win` event's fighter):
		# she coils up just behind it, where that camera looks. Until that comes,
		# behind whoever struck her last, else down over the floor near her.
		_defeat_head = head
		_won_by = -1
		var near := Vector2(head.x, head.z).limit_length(DEFEAT_IN)
		_defeat_goal = Vector3(near.x, DEFEAT_LOW, near.y)
		_defeat_aim(_last_by)
		_defeat_c = _defeat_goal
		face = Vector2(_defeat_c.x - head.x, _defeat_c.z - head.z)
	_defeat_turn = face.angle() - PI * 0.5


## Her defeat called off (its blow rolled back): her pieces and Pearl show again.
func _cancel_defeat() -> void:
	_defeat_t = -1.0
	_undefeat_t = 0.0
	_melted = 0
	_pearl_burst = false
	_won_by = -1


## Her coil's place behind fighter id (where the victory camera will look).
func _defeat_aim(id: int) -> void:
	if _defeat_lying or not fighters_at.has(id):
		return
	var w := fighters_at[id] as Vector3
	var side := DEFEAT_ASIDE * (1.0 if _defeat_head.x >= w.x else -1.0)
	_defeat_goal = Vector3(w.x + side, DEFEAT_LOW, w.z - DEFEAT_BEHIND)


## Her pose while Defeated (head in _moves.head, the points changed in place):
## flying, she swoops down into a coil with her head on top, swooning; lying
## as a bridge her body stays (riders stand on it) and shudders while her
## head rears up and swoons. Then the Pearl's burst, and her pieces pop into
## cloud and petals, tail first, head last.
func _defeat_pose(head: Vector3, face: Vector2, pts: Array[Vector3]) -> Vector2:
	var n := pts.size()
	var out_head := head
	var out_face := face
	var wc := smoothstep(0.0, DEFEAT_COIL, _defeat_t)
	if not _defeat_lying:
		# (Eased onto a late-known winner, so the coil never jumps.)
		_defeat_c = _defeat_c.lerp(_defeat_goal, 1.0 - exp(-6.0 * _pdelta))
		var cp := _coil_pts
		_moves.coil(_defeat_c, n, DEFEAT_TALL, _defeat_turn, _defeat_t, cp)
		out_head = head.lerp(_moves.head, smoothstep(0.0, 0.75, wc))
		out_face = face.slerp(_moves.face, wc) if face.length_squared() > 0.0001 else _moves.face
		for i in n:
			var lag := 0.35 * float(i + 1) / float(n)
			pts[i] = pts[i].lerp(cp[i], smoothstep(lag, lag + 0.65, wc))
	else:
		# A last shudder down her length, and her head and neck rearing up.
		var sh := 0.18 * exp(-_defeat_t * 2.5)
		# (Swung out to her side, away from the camera, so her head never hides
		# the winner striking it from her body.)
		var rear := (Vector3(0, DEFEAT_REAR, 0) + _defeat_side * DEFEAT_LEAN) * wc
		for i in n:
			pts[i] += rear * exp(-float(i + 1) * 1.6)  # the neck only: riders stand further down
			pts[i].y += sh * sin(_defeat_t * 26.0 - float(i) * 0.8)
		out_head = head + rear
	_moves.head = out_head
	if not _pearl_burst and _defeat_t >= DEFEAT_BURST:
		_pearl_burst = true
		_burst_pearl()
	if _pearl_burst and _defeat_t < DEFEAT_BURST + 0.6:
		_pearl_rays(_defeat_t - DEFEAT_BURST)
	# Pieces into cloud and petals: the tail's segment first, the head last.
	while _melted <= n and _defeat_t >= DEFEAT_MELT + (DEFEAT_GONE - DEFEAT_MELT) * float(_melted) / float(maxi(n, 1)):
		var i := n - 1 - _melted if _melted < n else n
		var at := out_head if i >= n else (_segs[i].global_position if i < _segs.size() else out_head)
		_melt_piece(at, i >= n)
		_melted += 1
	return out_face


## When piece i (0 the neck's segment, n - 1 the tail's, n the head) starts to
## come apart: the tail's first, the head last.
func _melt_at(i: int, n: int) -> float:
	var rank := n if i >= n else n - 1 - i
	return DEFEAT_MELT + (DEFEAT_GONE - DEFEAT_MELT) * float(rank) / float(maxi(n, 1))


## Piece i's size while Defeated: a swell, then gone (1 when not Defeated).
func _piece_scale(i: int, n: int) -> float:
	if _defeat_t < 0.0:
		return 1.0
	var u := (_defeat_t - _melt_at(i, n)) / DEFEAT_POP
	if u <= 0.0:
		return 1.0
	if u >= 1.0:
		return 0.0
	return (1.0 + 0.35 * u) * (1.0 - smoothstep(0.3, 1.0, u))


func _melt_piece(at: Vector3, is_head: bool) -> void:
	var puffs := 6 if is_head else 3
	for _q in puffs:
		var v := Vector3(_puff_rng.randf_range(-1.6, 1.6), _puff_rng.randf_range(0.4, 2.0), _puff_rng.randf_range(-1.6, 1.6))
		_fx.puff(at, v, _puff_rng.randf_range(0.8, 1.3), _puff_rng.randf_range(1.1, 1.6), Color(0.97, 0.96, 1.0, 0.92), 1.8)
	var petals := 12 if is_head else 5
	for q in petals:
		# Petals: soft pink, white and gold, drifting down slowly and sideways.
		var v := Vector3(_puff_rng.randf_range(-2.5, 2.5), _puff_rng.randf_range(1.0, 3.5), _puff_rng.randf_range(-2.5, 2.5))
		_fx.spark(at, v, _puff_rng.randf_range(0.14, 0.24), _puff_rng.randf_range(1.6, 2.6), PETAL_COLS[q % PETAL_COLS.size()], 1.4)
	_fx.flash(at, 1.6 if not is_head else 3.0, Color(1.0, 0.92, 0.96, 0.7), 0.2)
	if is_head:
		_fx.shock(Vector3(at.x, maxf(at.y - 0.5, 0.15), at.z), 0.4, 3.0, 0.5, 0.2, Color(1.0, 0.8, 0.9, 0.8))


## The Pearl bursting into light: a white flash, rings, gold and pink sparks
## drifting down.
func _burst_pearl() -> void:
	var p := _pearl.global_position
	_shake = maxf(_shake, 0.4)
	_fx.flash(p, 9.0, Color(1.0, 0.98, 0.92, 1.0), 0.35)
	_fx.flash(p, 5.0, Color(1.0, 0.7, 0.88, 0.9), 0.6)
	_fx.shock(p, 0.5, 8.0, 0.6, 0.35, Color(1.0, 0.85, 0.95, 0.9))
	_fx.shock(Vector3(p.x, 0.15, p.z), 1.0, 12.0, 0.9, 0.5, Color(SPARK_GOLD, 0.85))
	_fx.spark_burst(p, 36, 12.0, SPARK_GOLD, 0.45, 0.9, 0.5)
	_fx.spark_burst(p, 24, 8.0, Color(1.0, 0.7, 0.88), 0.4, 1.1, 0.5)
	_cue("dragon_pearl_sunk", "pingpong_pok", -2.0, 1.25)


## Rays of light out of the burst, turning and fading, s after it.
func _pearl_rays(s: float) -> void:
	var p := _pearl.global_position
	var a := 1.0 - s / 0.6
	for k in 10:
		var ang := TAU * float(k) / 10.0 + s * 0.8
		var dir := Vector3(cos(ang), 0.35 * sin(ang * 3.0), sin(ang))
		var length := 3.0 + 9.0 * sqrt(s / 0.6)
		_fx.ribbon(PackedVector3Array([p + dir * length, p + dir * 0.6]), 0.5 * a + 0.1,
			Color(1.0, 0.93, 0.75, 0.8 * a))


# --- Her hurts ----------------------------------------------------------------------

## Where whisker k (0 left, 1 right) grows from her face.
func _whisker_root(k: int) -> Vector3:
	if _skel != null:
		var bone := _skel.find_bone("wl_0" if k == 0 else "wr_0")
		if bone >= 0:
			return _skel.global_transform * _skel.get_bone_global_pose(bone).origin
	if k < _whiskers.size() and _whiskers[k] != null:
		return _whiskers[k].global_position
	return _head.global_position if _head != null else global_position


## Her flinch from a blow struck by fighter `by` (or from side: -1 her left,
## 1 her right): her head snaps away from it, rocks back and squashes, by
## `big` (1 a full hit).
func _flinch_from(by: int, big: float, side := 0.0) -> void:
	if _head == null:
		return
	if side == 0.0:
		side = 1.0 if _rng.randf() < 0.5 else -1.0
		if fighters_at.has(by):
			var rel := (fighters_at[by] as Vector3) - _head.global_position
			side = 1.0 if rel.dot(_head.global_basis.x) > 0.0 else -1.0
	# Struck from her right, her head yaws to her left (and the other way).
	_flinch_v += Vector3(side * 7.0, 4.0, side * 8.0) * big
	_jolt_v += 5.5 * big
	_squash = maxf(_squash, minf(1.0, 0.7 * big))


## Her flinch springs, a broken whisker's crackle and the pieces flying off.
func _damage_fx(s: Array, delta: float) -> void:
	for c in 3:
		var sp := _spring(_flinch[c], _flinch_v[c], 0.0, FLINCH_K, FLINCH_C, delta)
		_flinch[c] = clampf(sp.x, -0.7, 0.7)
		_flinch_v[c] = sp.y
	var sj := _spring(_jolt, _jolt_v, 0.0, 200.0, 13.0, delta)
	_jolt = clampf(sj.x, -0.4, 0.9)
	_jolt_v = sj.y
	_squash = _ease_to(_squash, 0.0, 7.0, delta)
	if _flutter != null:
		_flutter.set("hurt", absf(_flinch.x) + absf(_flinch.z))
	var wh: PackedFloat32Array = s[20]
	for k in mini(2, wh.size()):
		if wh[k] > 0.0 or _defeat_t >= 0.0 or _head == null:
			continue
		# The broken stump crackles now and then: sparks and a little zap.
		_stub_next[k] -= delta
		if _stub_next[k] <= 0.0:
			_stub_next[k] = _puff_rng.randf_range(STUB_EVERY.x, STUB_EVERY.y)
			var root := _whisker_root(k)
			_fx.spark_burst(root, 4, 3.5, STUB_COL, 0.22, 0.35, 0.4)
			var d := Vector3(_puff_rng.randf_range(-1, 1), _puff_rng.randf_range(-0.3, 0.8), _puff_rng.randf_range(-1, 1)).normalized()
			_zaps.append([root, root + d * 0.7, 0.1, k + 20])
	for i in range(_bits.size() - 1, -1, -1):
		var bit: Array = _bits[i]
		var node := bit[0] as Node3D
		bit[3] = float(bit[3]) + delta
		var v := bit[1] as Vector3
		v.y -= 14.0 * delta
		bit[1] = v
		node.global_position += v * delta
		node.rotate(bit[2] as Vector3, 9.0 * delta)
		var age := float(bit[3])
		node.scale = Vector3.ONE * Rules.DRAGON_MODEL_SCALE * clampf(1.4 - age, 0.0, 1.0)
		if age > 1.4:
			node.queue_free()
			_bits.remove_at(i)


## Whisker k snaps: her head jerks away, cloud bursts off the stump, a
## crack of sparks, and the gold whisker spins away and falls.
func _snap_whisker(k: int) -> void:
	var root := _whisker_root(k)
	var side := 1.0 if k == 0 else -1.0  # her left one gone: the blow came from her left
	_flinch_from(-1, 1.3, -side)
	_fx.puff_burst(root, 8, 3.0, Color(DUST_COL, 0.9), 0.55, 0.7)
	for q in 5:
		var d := Vector3(_puff_rng.randf_range(-1, 1), _puff_rng.randf_range(-0.2, 1.0), _puff_rng.randf_range(-1, 1)).normalized()
		_zaps.append([root, root + d * 1.3, 0.22, q + 30])
	_stub_next[k] = 0.4
	if _head == null:
		return
	var bit := MeshInstance3D.new()
	bit.mesh = ModelKit.cyl(0.03, 0.06, 1.5)
	bit.material_override = ModelKit.metal(GOLD)
	bit.top_level = true
	add_child(bit)
	bit.global_position = root
	var out := _head.global_basis.x.normalized() * (-1.0 if k == 0 else 1.0)
	var vel := out * 5.0 + Vector3(0, 6.0, 0) + _head.global_basis.z.normalized() * 1.5
	bit.global_basis = Basis(Vector3.FORWARD, 1.2)  # lying along her face, tipped out
	_bits.append([bit, vel, Vector3(0.4, 1.0, 0.2).normalized(), 0.0])


## Fighters under her stay readable: a body segment (or her head) covering
## one on screen eases to XRAY_FADE see-through, and a ring at its feet and a
## marker over it show through her (no depth test).
const XRAY_FADE := 0.68
const XRAY_RATE := 12.0    ## /s: easing in and out of see-through
const XRAY_SEG_R := 1.35   ## m: a body segment's reach on screen
const XRAY_HEAD_R := 2.3   ## m: her head's (with its mane and whiskers)
const XRAY_COL := Color(1.0, 0.97, 0.86, 0.95)
const XRAY_EDGE := Color(0.1, 0.07, 0.2, 0.8)
## Impacts (the effects' pools, DRAGON_FX): colours, and her own small
## hit-stop, s her pose and clips hold on a big impact (the client's own
## freeze is the fighters'; this one is hers).
const LIFT_COL := Color(1.0, 0.25, 0.1)  ## her back's flash in the lift-off Telegraph
const DUST_COL := Color(0.86, 0.84, 0.95)   ## cloud dust kicked up by her landings
const SPARK_GOLD := Color(1.0, 0.8, 0.3)
const SPARK_HOT := Color(1.0, 0.55, 0.2)
const SHOCK_COL := Color(0.42, 0.36, 0.7, 0.85)
const SUNK_COL := Color(1.0, 0.45, 0.78)
const DEFEAT_COL := Color(0.55, 0.85, 0.7)
const STOP_STUN_HIT := 0.07
const STOP_CRASH := 0.12
const STOP_WHISKER := 0.09
const STOP_DEFEAT := 0.16
const HOLD_GAP := 0.35   ## s at least between two of her hit-stops, so a flurry of hits never freezes her for long
## The lane Telegraph (dive, Streak): a shader strip with a crisp edge at the
## sim's half-width, a dark outline just outside it, chevrons racing along
## it toward where she ends, a fill sweeping up it to the hit, and a glow
## LANE_PAD m out onto the floor.
const LANE_PAD := 0.75
const DRAGON_LANE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.95, 0.68, 0.12, 1.0);
uniform vec4 ink : source_color = vec4(0.25, 0.08, 0.04, 1.0);
uniform float near = 0.0;
uniform float len_m = 10.0;
uniform float half_m = 1.0;
uniform float pad_m = 0.7;
uniform float lock = 0.0;
uniform float live = 0.0;
void fragment() {
	float x_m = abs(UV.x - 0.5) * 2.0 * (half_m + pad_m);
	float along_m = UV.y * len_m;
	float de = x_m - half_m;
	float inside = step(de, 0.0);
	float flow = TIME * (1.0 + 3.0 * near + 3.0 * live);
	float cph = fract(along_m / 1.6 + x_m / max(half_m, 0.1) * 0.55 - flow);
	float chev = smoothstep(0.0, 0.05, cph) * smoothstep(0.28, 0.2, cph) * inside * smoothstep(0.98, 0.75, x_m / max(half_m, 0.1));
	float edge = smoothstep(0.1, 0.04, abs(de + 0.06));
	float outline = smoothstep(0.02, 0.05, de) * smoothstep(0.17, 0.12, de);
	float glow = exp(-max(de, 0.0) * 4.0) * (1.0 - inside) * (1.0 - outline);
	float front = near * len_m;
	float behind = step(along_m, front) * inside;
	float front_line = smoothstep(0.35, 0.0, abs(along_m - front)) * inside * (1.0 - live);
	float urgent = smoothstep(0.65, 1.0, max(near, lock)) * (0.5 + 0.5 * sin(TIME * 26.0)) * (1.0 - live);
	float fill = inside * (0.24 + 0.26 * behind + 0.2 * urgent + 0.3 * live);
	float ends = smoothstep(0.0, 0.4, along_m) * smoothstep(0.0, 0.4, len_m - along_m);
	vec3 col = tint.rgb;
	col = mix(col, vec3(1.0, 0.97, 0.85), clamp(front_line + chev * 0.55 + urgent * 0.3, 0.0, 1.0));
	col = mix(col, ink.rgb, outline);
	float a = fill + chev * (0.4 + 0.35 * near + 0.2 * live) + edge * 0.95 + outline * 0.75
		+ glow * (0.25 + 0.3 * near) + front_line * 0.8;
	ALBEDO = col;
	ALPHA = clamp(a * ends, 0.0, 0.95);
}
"""
const DIVE_INK := Color(0.32, 0.14, 0.02)
const DASH_INK := Color(0.22, 0.0, 0.06)
## The Pearl, her bolts and the imps' orbs: glows, trails and crackle.
const PEARL_GLOW := Color(1.0, 0.72, 0.88, 0.75)
const PEARL_TRAIL := Color(1.0, 0.8, 0.92, 0.8)
const PEARL_GROUND := Color(1.0, 0.55, 0.8, 0.4)
const TRAIL_N := 14         ## trail points kept per shot (and for the Pearl)
const TRAIL_EVERY := 0.025  ## s between trail points
const BOLT_GLOW := Color(0.95, 0.15, 0.7, 0.8)
const BOLT_HALO := 2.4          ## m: a Pearl bolt's halo in flight (pulsing a little)
const BOLT_CORE := 0.8          ## m: its white-hot heart
const BOLT_TRAIL_W := 0.62      ## m: its trail's width at the bolt
const BOLT_LAUNCH_FLASH := 3.2  ## m: the flash where each one leaves her
const BOLT_GROUND := Color(1.0, 0.3, 0.75, 0.32)  ## its glow on the floor under it
const ORB_GLOW := Color(0.55, 0.35, 1.0, 0.85)
const ORB_ARC := Color(0.75, 0.65, 1.0, 0.95)
const BACK_GLOW := Color(0.15, 0.85, 0.6, 0.85)
const IMP_AIM := Color(1.0, 0.8, 0.2, 0.75)
const IMP_INK := Color(0.3, 0.2, 0.02, 0.6)
const FX := preload("res://scripts/client/dragon_fx.gd")
const STORM := preload("res://scripts/client/dragon_storm.gd")
## Lying as a bridge, the camera frames her head with this much room (m)
## on its far side (under the HUD's Boss bar), its near side and either side.
const CAM_HEAD_FAR := 6.0
const CAM_HEAD_NEAR := 3.0
const CAM_HEAD_SIDE := 3.5
## Her Rage's look: a red-hot glow pulsing down her body, embers streaming
## off her, the sky darkening (dragon_storm.gd) and thunder now and then.
const RAGE_EASE := 0.8          ## s to ease into the look (and out, defeated)
const RAGE_HOT := Color(1.0, 0.24, 0.04)
## Her Rage's red-hot overlay: a wash over her scales, hottest at their rims
## (facing away from the camera), with pulses of heat running down her.
const RAGE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 hot : source_color = vec4(1.0, 0.24, 0.04, 1.0);
uniform float amount = 0.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float run = 0.5 + 0.5 * sin(TIME * 7.0 - (world.x + world.z) * 0.55);
	float k = amount * (0.22 + 0.5 * rim + 0.28 * run * run);
	ALBEDO = mix(hot.rgb, vec3(1.0, 0.75, 0.3), rim * run * 0.5) * k;
	ALPHA = 1.0;
}
"""
const RAGE_BRIDGE := 0.35       ## her glow lying as a bridge, of the full
const EMBERS := 40.0            ## embers a second off her body
const EMBER_COLS: Array[Color] = [Color(1.0, 0.45, 0.08, 0.95), Color(1.0, 0.75, 0.2, 0.95), Color(1.0, 0.25, 0.05, 0.9)]
const THUNDER_EVERY := Vector2(5.0, 11.0)  ## s between two claps of thunder in her Rage
const THUNDER_FIRST := Vector2(2.0, 4.0)   ## s from her Rage to the first
const SKY_BOLT_LIFE := 0.3      ## s a lightning stroke in the sky lingers
const SKY_BOLT_COL := Color(0.9, 0.85, 1.0, 0.95)
const SKY_GLOW_COL := Color(0.75, 0.65, 1.0, 0.55)
const FLASH_FADE := 3.5         ## /s: the lightning flash on screen dies away
const MOVES := preload("res://scripts/client/dragon_moves.gd")
## Head clips timed to the sim: these one-shots are stretched to their act's
## length (Liftoff's rise lands as she launches, the windup's pounce as she
## dives); Bolt's flick (at BOLT_RELEASE of the clip) lands as the bolts fly.
const FIT_CLIPS := ["DiveWindup", "Crash", "Liftoff", "Bolt"]
const BOLT_RELEASE := 0.45
## One-shots that play to their end before she goes back to Idle.
const FINISH_CLIPS := ["Bolt", "Laugh", "Sulk", "Rage", "Intro"]
const SLAM_HEAD := 0.12   ## s: crashing, her head onto the sim's place...
const SLAM_TAIL := 0.45   ## ...and her tail onto the bridge
const LEAD_DASH := 0.6    ## s: the same before a Streak, her whole length straightening onto the lane
const LEAD := 0.25         ## s: before a dive or Streak she travels onto the sim's lane start
## Her flinch when struck: a damped spring on her head (yaw, pitch, roll) and
## a jolt back along her neck. Underdamped, so a big hit shakes her head.
const FLINCH_K := 260.0
const FLINCH_C := 9.0
const STUB_EVERY := Vector2(0.35, 0.9)  ## s between crackles at a broken whisker's root
const STUB_COL := Color(1.0, 0.7, 0.3)
## Her defeat, s from the blow (a Round's end shows for Rules.ROUND_OVER_TIME):
## she coils up swooning, her Pearl rises into the coil glowing, bursts into
## light, and she comes apart into cloud and petals from the tail up.
## The camera eases in on the winner over 0.9 s (client.gd VICTORY_CAM_EASE),
## so it all happens close behind the winner and early.
const DEFEAT_COIL := 0.9     ## s to wind up
const DEFEAT_BURST := 1.05   ## the Pearl bursts
const DEFEAT_MELT := 1.15    ## her tail starts to come apart...
const DEFEAT_GONE := 2.3     ## ...and her head is gone
const DEFEAT_BEHIND := 6.5   ## m behind the winner (away from the camera) she coils...
const DEFEAT_ASIDE := 2.0    ## ...and to the side she came from
const DEFEAT_IN := 9.0       ## m from the centre at most she coils with no winner known
const DEFEAT_LOW := 0.3      ## m: the coil's foot
const DEFEAT_TALL := 2.6     ## m: the coil's height
const DEFEAT_REAR := 1.5     ## m her head rears up lying as a bridge...
const DEFEAT_LEAN := 2.4     ## ...and out to her side, away from the camera
const DEFEAT_UNDO := 0.6     ## s drawn not Defeated before a predicted defeat is called off
const DEFEAT_POP := 0.22     ## s each piece takes to swell and vanish
const PETAL_COLS: Array[Color] = [Color(1.0, 0.72, 0.84, 0.95), Color(1.0, 0.92, 0.96, 0.95), Color(1.0, 0.85, 0.45, 0.95)]

var _ground: ArrayMesh               ## the floor's marks, rebuilt each frame from _gv / _gc in one go
var _gv := PackedVector3Array()
var _gc := PackedColorArray()
var _garr: Array = []
var _segs: Array[Node3D] = []        ## the code dragon's, or the .glb's seg_xx
var _head: Node3D
var _whiskers: Array[Node3D] = []
var _pearl: Node3D
var _pearl_mat: StandardMaterial3D
var _pearl_body: Node3D = null    ## dragon_pearl.glb's pearl and its glitch variant
var _pearl_glitch: Node3D = null
var _bolts: Array[Node3D] = []
var _bolt_flames: Array[Node3D] = []  ## per bolt: its .glb's flame_0 (null without the .glb)
var _pearl_flame: Node3D = null     ## dragon_pearl.glb's flames (flames_1, flames_2 stay hidden)
var _pearl_flame_at := Transform3D.IDENTITY
var _back_tint: StandardMaterial3D = null
var _glb := false
var _glb_root: Node3D = null
var _laughing := 0.0
var _seen_act := -1
var _whip_out := 0.0                ## s left of the tail sweep's ease back to flight
var _whip_last := PackedFloat32Array()  ## the last sweep: pivot x, z, angle, reach, trail sign
var _laid: Array[Vector3] = []     ## each segment's eased centre, relative to the head
var _lie := 0.0                     ## 0 flying, 1 lying as a bridge, eased
var _sway := 1.0                    ## the flying sway's weight, eased
var _gust := PackedFloat32Array()  ## the last sweep's arc: centre x, z, from, span, reach
var _gust_out := 0.0                ## s left of its wake
var _puff_rng := RandomNumberGenerator.new()  ## the view's own: puffs are drawn only
var _back_mat: StandardMaterial3D   ## her back's soft glow while she lies as a bridge
var _imps: Array[Node3D] = []        ## one per Thunder imp: [body, spark] under each
var _imp_eyes: Array[StandardMaterial3D] = []
var _imp_seen := PackedInt32Array()   ## the state each was last drawn in
var _imp_fall := PackedFloat32Array() ## s since knocked off (its tumble), or since back (its pop)
var _orbs: Array[Node3D] = []
var _wave_front := -1.0  ## m: the youngest rolling wave's radius this frame (-1: none)
var _coil := 0.0          ## spring: 1 coiled back before a dive or Streak, below 0 stretched
var _coil_v := 0.0
var _rear := 0.0          ## spring: 1 reared up before her bolts, below 0 the lunge after
var _rear_v := 0.0
var _limp := 0.0          ## 0 to 1, lying Stunned (eased)
var _blur := 0.0          ## 0 to 1, the Streak's speed blur (eased)
var _crash_t := 99.0      ## s since the crash landed
var _launch_t := 99.0     ## s since the lift-off launch
var _speed := 0.0         ## m/s her head moves (smoothed)
var _last_head := Vector3.INF
var _last_act := -1
var _bank: Array[Vector3] = []  ## per segment: its eased up vector, leaning into turns
var _flutter: Node = null
var fighters_at: Dictionary = {}  ## id -> where its view stands (the client's, for the dash's mark)
var _fx: FX                         ## the effects' pools (dragon_fx.gd)
var _target_was := 0  ## the target hole last frame, to ring out a new pick
var _billow_cols: Array[Color] = [STORM_FOOT, STORM_FOOT.lerp(STORM_MID, 0.6), STORM_MID.lerp(STORM_TOP, 0.4), STORM_TOP]
var _xr_want := PackedFloat32Array()   ## see-through scratch, kept between frames
var _xr_screen := PackedVector2Array()
var _xr_rad := PackedFloat32Array()
var _xr_dist := PackedFloat32Array()
var _xr_covered: Array[Vector3] = []
var _seg_geo: Array = []            ## per body segment, then her head: its GeometryInstance3Ds
var _seg_fade := PackedFloat32Array()  ## each one's eased see-through
var _xray: ImmediateMesh            ## the rings and markers drawn through her
var _lane_mi: MeshInstance3D
var _lane_im: ImmediateMesh
var _lane_sh: ShaderMaterial
var _freeze := 0.0                  ## s left of her own hit-stop
var _held_at := -9.0                ## when her last hit-stop began
var _held_a: Array = []             ## the snapshots she is frozen in
var _held_b: Array = []
var _held_t := 0.0
var _trails: Dictionary = {}        ## shot serial (or -1 the Pearl) -> PackedVector3Array, newest first
var _trail_seen: Dictionary = {}    ## serial -> [last place, colour] (the frame it vanishes, a burst)
var _trail_clock := 0.0
var _imp_aim: Dictionary = {}       ## imp -> the fighter its Telegraph aims at
var _cam_at := Vector3(0, 30, 30)
var _zaps: Array = []               ## short lightning cracks: [from, to, s left, seed]
var _moves := MOVES.new()           ## glides over the sim's snaps; the entrance and defeat poses
var _intro_on := false              ## her entrance under way (only if the first snapshot is the countdown)
var _intro_seen := false            ## the first snapshot has been looked at
var _intro_t := 0.0                 ## s into the countdown, on the view's own clock from its first snapshot
var _intro_cued := false
var _intro_pitch := 0.0             ## rad of chin-up the entrance gives her head
var _intro_puffed := 0              ## the entrance's bursts fired so far
var _flinch := Vector3.ZERO         ## head yaw, pitch, roll (rad), sprung
var _flinch_v := Vector3.ZERO
var _jolt := 0.0                    ## m her head is knocked back along her neck (sprung)
var _jolt_v := 0.0
var _squash := 0.0                  ## her head's squash from a big hit, easing out
var _skel: Skeleton3D = null
var _stub_next := PackedFloat32Array([0.0, 0.0])  ## s to each broken whisker's next crackle
var _coil_pts: Array[Vector3] = []  ## the defeat coil's points, kept between frames
var _undefeat_t := 0.0              ## s drawn not Defeated while her defeat plays (a rolled-back blow)
var _defeat_t := -1.0               ## s since the defeating blow, -1 not defeated
var _defeat_lying := false
var _defeat_c := Vector3.ZERO       ## the coil's centre
var _defeat_turn := 0.0
var _defeat_side := Vector3.ZERO     ## lying: the side her head swings out to
var _slam_act := -1                 ## the act her slam last looked at
var _defeat_goal := Vector3.ZERO      ## where the coil is easing to (behind the winner)
var _defeat_head := Vector3.ZERO      ## her head as she was defeated
var _won_by := -1                     ## the `win` event's fighter, once it came
var _last_by := -1                  ## the fighter who struck her last (boss_hit), for her defeat
var _melted := 0                    ## pieces already burst into cloud (tail first; n + 1 is the head)
var _pearl_burst := false
var _clip_speed := 1.0
var _pdelta := 0.0                  ## this frame's delta for her pose (0 in her hit-stop)
var _bits: Array = []               ## broken whisker pieces tumbling away: [node, vel, spin, age]
var _storm: CanvasLayer             ## dragon_storm.gd: the Rage's darkening sky, the arrow to her head
var _lying_drawn := false           ## lying as a bridge this frame (for frame_points)
var _rage_mat: ShaderMaterial       ## her Rage's red-hot overlay (between the bridge glow and the hit flash)
var _rage_glow := -1.0
var _rage := 0.0                    ## 0 to 1, her Rage's look (eased)
var _ember_due := 0.0               ## embers owed this frame (fractions carry over)
var _thunder_in := -1.0             ## s to the next clap (-1: not raging)
var _sky_flash := 0.0               ## the lightning flash on screen, fading
var _sky_bolt := PackedVector3Array()  ## the sky's lightning stroke: from, to
var _sky_bolt_t := 0.0              ## s left of it
var _sky_bolt_k := 0


func _build() -> void:
	_rng.seed = 1717
	_body = Node3D.new()
	add_child(_body)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.6)  # cloud puffs
	_wood_mat = ModelKit.mat(GOLD)
	_ground = ArrayMesh.new()
	_garr.resize(Mesh.ARRAY_MAX)
	var gm := MeshInstance3D.new()
	gm.mesh = _ground
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.vertex_color_use_as_albedo = true
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gm.material_override = gmat
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gm)
	_stars = Node3D.new()
	_stars.visible = false
	add_child(_stars)
	var gold := ModelKit.flat(Color("ffd76a"))
	for i in 4:
		var star := MeshInstance3D.new()
		star.mesh = ModelKit.star_mesh(0.3, 0.08)
		star.material_override = gold
		_stars.add_child(star)
	if not _load_glb():
		_code_dragon()
	_build_pearl()
	_set_overlay(_body)
	_build_back_glow()
	_fx = FX.new()
	_fx.top_level = true
	add_child(_fx)
	_build_xray()
	_build_lane()
	_storm = STORM.new()
	add_child(_storm)
	_sky_bolt.resize(2)


## Who covers a fighter: each body segment's meshes (with the legs hung on
## them), then her head's; and the mesh drawn through her over them.
func _build_xray() -> void:
	for seg in _segs:
		_seg_geo.append(_geos(seg))
	# Not her head: seen through, its ink rim and open mouth show as a dark
	# blob. The ring and marker drawn through her show a fighter under it.
	_seg_geo.append([] as Array[GeometryInstance3D])
	_seg_fade.resize(_seg_geo.size())
	_xray = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _xray
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.render_priority = 10
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.top_level = true
	add_child(mi)


static func _geos(node: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if node == null:
		return out
	if node is GeometryInstance3D:
		out.append(node as GeometryInstance3D)
	for c in node.get_children():
		out.append_array(_geos(c))
	return out


func _build_lane() -> void:
	_lane_im = ImmediateMesh.new()
	_lane_mi = MeshInstance3D.new()
	_lane_mi.mesh = _lane_im
	_lane_sh = ShaderMaterial.new()
	_lane_sh.shader = Shader.new()
	_lane_sh.shader.code = DRAGON_LANE_SHADER
	_lane_mi.material_override = _lane_sh
	_lane_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lane_mi.extra_cull_margin = 16384.0
	_lane_mi.top_level = true
	_lane_mi.visible = false
	add_child(_lane_mi)


## Her back glows softly while she lies as a bridge, so the team sees it is
## floor to run on: an additive overlay on the body segments only (the head
## stays plain, it is the opening), chained to the hit flash so both show.
func _build_back_glow() -> void:
	_back_mat = StandardMaterial3D.new()
	_back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_back_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_back_mat.albedo_color = Color(BRIDGE_COL, 0.0)
	var sh := Shader.new()
	sh.code = RAGE_SHADER
	_rage_mat = ShaderMaterial.new()
	_rage_mat.shader = sh
	_rage_mat.set_shader_parameter("hot", RAGE_HOT)
	_rage_mat.set_shader_parameter("amount", 0.0)
	_rage_mat.next_pass = _flash_mat
	_back_mat.next_pass = _rage_mat
	for seg in _segs:
		_set_back_overlay(seg)
	if _head != null:
		_set_rage_overlay(_head)


## Her head glows red-hot in her Rage too (its overlay was the hit flash alone).
func _set_rage_overlay(node: Node) -> void:
	if node is GeometryInstance3D and (node as GeometryInstance3D).material_overlay == _flash_mat:
		(node as GeometryInstance3D).material_overlay = _rage_mat
	for c in node.get_children():
		_set_rage_overlay(c)


func _set_back_overlay(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = _back_mat
	for c in node.get_children():
		_set_back_overlay(c)


## The .glb, with its seg_xx and head nodes found; false if missing or wrong.
func _load_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var ps := load(GLB) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var segs: Array[Node3D] = []
	var k := 0
	while true:
		var n := inst.find_child("seg_%02d" % k, true, false) as Node3D
		if n == null:
			break
		segs.append(n)
		k += 1
	var head := inst.find_child("head", true, false) as Node3D
	if segs.size() < 2 or head == null:
		inst.free()
		return false
	_glb_root = inst
	_body.add_child(inst)
	inst.scale = Vector3.ONE * Rules.DRAGON_MODEL_SCALE
	_segs = segs
	_head = head
	for w: String in ["whisker_l", "whisker_r"]:
		_whiskers.append(inst.find_child(w, true, false) as Node3D)
	var skel := head.find_child("Skeleton3D", true, false) as Skeleton3D
	_skel = skel
	if skel != null:
		_flutter = FLUTTER.new()
		skel.add_child(_flutter)
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		for clip: String in DRAGON_LOOPS:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_glb = true
	return true


## A cloud dragon of primitives: a jade chain of segments with a gold belly
## and a flame mane down its back, a long head with gold horns and whiskers.
func _code_dragon() -> void:
	var jade := ModelKit.mat(JADE)
	var belly := ModelKit.mat(BELLY)
	var mane := ModelKit.flat(MANE)
	for i in Rules.DRAGON_SEGMENTS:
		var seg := Node3D.new()
		_body.add_child(seg)
		seg.top_level = true
		var k := float(i) / float(Rules.DRAGON_SEGMENTS - 1)
		var r := lerpf(SEG_R0, SEG_R1, k)
		ModelKit.part(seg, ModelKit.sphere(r), jade, Vector3.ZERO)
		ModelKit.part(seg, ModelKit.sphere(r * 0.8), belly, Vector3(0, -r * 0.35, 0))
		ModelKit.part(seg, ModelKit.cyl(0.0, r * 0.35, r * 0.9), mane, Vector3(0, r * 1.05, 0))
		_segs.append(seg)
	_head = Node3D.new()
	_head.top_level = true
	_body.add_child(_head)
	# Front is -Z, as for the models.
	ModelKit.part(_head, ModelKit.capsule(0.75, 2.4), jade, Vector3(0, 0.1, -0.2), Vector3(PI * 0.5, 0, 0))
	ModelKit.part(_head, ModelKit.box(Vector3(1.0, 0.35, 1.0)), belly, Vector3(0, -0.35, -0.9))
	var gold := ModelKit.metal(GOLD)
	for sx: float in [-1.0, 1.0]:
		ModelKit.part(_head, ModelKit.cyl(0.02, 0.12, 1.1), gold, Vector3(0.35 * sx, 0.8, 0.5), Vector3(-0.6, 0, 0.3 * sx))
		ModelKit.part(_head, ModelKit.sphere(0.16), ModelKit.flat(Color("ffef9a")), Vector3(0.42 * sx, 0.45, -0.7))
		var w := Node3D.new()
		_head.add_child(w)
		w.position = Vector3(0.45 * sx, 0.0, -1.2)
		ModelKit.part(w, ModelKit.cyl(0.03, 0.05, 1.6), gold, Vector3(0.5 * sx, 0, -0.5), Vector3(PI * 0.5, 0, -0.8 * sx))
		_whiskers.append(w)
	ModelKit.part(_head, ModelKit.cyl(0.0, 0.45, 1.2), mane, Vector3(0, 0.75, 0.6), Vector3(-0.9, 0, 0))


func _build_pearl() -> void:
	_pearl = Node3D.new()
	_pearl.top_level = true
	add_child(_pearl)
	_pearl_mat = StandardMaterial3D.new()
	_pearl_mat.albedo_color = PEARL_COL
	_pearl_mat.emission_enabled = true
	_pearl_mat.emission = Color(1.0, 0.85, 0.95)
	_pearl_mat.emission_energy_multiplier = 1.2
	_pearl_mat.metallic = 0.3
	_pearl_mat.roughness = 0.15
	var loaded := false
	if ResourceLoader.exists(PEARL_GLB):
		var ps := load(PEARL_GLB) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				_pearl.add_child(inst)
				_pearl_body = inst.find_child("pearl_body", true, false) as Node3D
				_pearl_glitch = inst.find_child("glitch", true, false) as Node3D
				_pearl_flame = inst.find_child("flames", true, false) as Node3D
				if _pearl_flame != null:
					_pearl_flame_at = _pearl_flame.transform
				loaded = true
	if not loaded:
		ModelKit.part(_pearl, ModelKit.sphere(Rules.GONG_BALL_RADIUS), _pearl_mat, Vector3.ZERO)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.9, 0.95)
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	_pearl.add_child(glow)


# --- Each frame ---------------------------------------------------------------------

func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	if b.size() < 30:
		visible = false
		_storm.set_storm(0.0, 0.0)
		_storm.point_at(null, Vector3.ZERO, false, 0.0)
		return
	visible = true
	if a.size() < 30:
		a = b
	if not _intro_seen:
		# Her entrance, once per view (made once per Rung), only if it opens on
		# the countdown (the sim has not moved her yet): not on a rejoin mid-fight.
		_intro_seen = true
		# (The sim doesn't step her in the countdown: CIRCLE at act time 0.)
		_intro_on = int(b[5]) == DragonBoss.Act.CIRCLE and float(b[6]) == 0.0
		if not _intro_on:
			_intro_cued = true
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_cam_at = cam.global_position
	_fx.begin_frame(_cam_at, _time)
	var s: Array = b if t > 0.5 else a
	var act := int(s[5])
	# Act time between the two snapshots (it steps at the tick rate otherwise,
	# and the Telegraphs, the whip and the ripple driven by it with it).
	var act_time := lerpf(float(a[6]), float(b[6]), t) if int(a[5]) == int(b[5]) else float(s[6])
	# Her own hit-stop: her body holds the pose it had, the lift-off ripple
	# on it too (the floor marks and the effects run on, as the sim does).
	var pa := a
	var pb := b
	var pt := t
	var pdelta := delta
	if _freeze > 0.0 and not _held_b.is_empty():
		_freeze -= delta
		pa = _held_a
		pb = _held_b
		pt = _held_t
		pdelta = 0.0
	else:
		_freeze = 0.0
		_held_a = a
		_held_b = b
		_held_t = t
	if _anim != null:
		_anim.speed_scale = 0.0 if pdelta == 0.0 else _clip_speed
	var ps: Array = pb if pt > 0.5 else pa
	var pact := int(ps[5])
	var pact_time := lerpf(float(pa[6]), float(pb[6]), pt) if int(pa[5]) == int(pb[5]) else float(ps[6])
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color.a = 0.4 * _flash
	_laughing = maxf(0.0, _laughing - delta)
	var head := Vector3(lerpf(float(pa[1]), float(pb[1]), pt), lerpf(float(pa[9]), float(pb[9]), pt), lerpf(float(pa[2]), float(pb[2]), pt))
	var face := Vector2(float(pa[3]), float(pa[4])).slerp(Vector2(float(pb[3]), float(pb[4])), pt)
	var pts := _body_points(pa[18] as PackedFloat32Array, pb[18] as PackedFloat32Array, pt)
	# Onto the lane before a dive or Streak: the sim puts her there (low, on
	# the line, her body behind her for the Streak) the tick it starts; she
	# travels there over the windup's last LEAD s instead, so the first frame
	# of the run is where the sim has her.
	if pact == DragonBoss.Act.DIVE_WINDUP or pact == DragonBoss.Act.DASH_WINDUP:
		var lane: PackedFloat32Array = ps[19]
		var alen := float(ps[10])
		var lead := LEAD_DASH if pact == DragonBoss.Act.DASH_WINDUP else LEAD
		var lw := smoothstep(alen - minf(lead, 0.8 * alen) - Rules.DT, alen - Rules.DT, pact_time)
		var ld := Vector2(lane[2] - lane[0], lane[3] - lane[1])
		if lw > 0.0 and ld.length() > 0.01:
			ld = ld.normalized()
			var lf := Vector3(lane[0], Rules.DRAGON_DIVE_ALT, lane[1])
			head = head.lerp(lf, lw)
			face = face.normalized().slerp(ld, lw) if face.length_squared() > 0.0001 else ld
			if pact == DragonBoss.Act.DASH_WINDUP:
				for i in pts.size():
					var straight := lf - Vector3(ld.x, 0.0, ld.y) * Rules.DRAGON_SEG_LEN * float(i + 1)
					pts[i] = pts[i].lerp(straight, lw)
	_pdelta = pdelta
	_moves.glide(head, face, pts, pdelta)
	# (Keyed on the newer snapshot: the snap starts as soon as it is drawn toward.)
	var slam_act := int(pb[5])
	if slam_act == DragonBoss.Act.CRASH and _slam_act != DragonBoss.Act.CRASH:
		# The sim lays her straight as a bridge the tick she crashes: her body
		# slams down onto it head to tail instead.
		_moves.slam(SLAM_HEAD, SLAM_TAIL)  # (this frame's pose already carries the snap)
	_slam_act = slam_act
	head = _moves.head
	face = _moves.face
	_intro_pitch = 0.0
	if _intro_on:
		if pact != DragonBoss.Act.CIRCLE or pact_time > 0.0:
			# The fight is on before she is done (a late view): the rest at triple
			# speed, or, still hidden in the sea, none of it.
			_intro_t = _intro_t + delta * 3.0 if _intro_t >= MOVES.INTRO_RISE else MOVES.INTRO_END
		else:
			_intro_t += delta
		if not MOVES.intro_on(_intro_t):
			_intro_on = false
		else:
			_moves.intro(_intro_t, head, face, pts, _time)
			head = _moves.head
			face = _moves.face
			_intro_pitch = _moves.pitch
			_intro_fx(_intro_t, head, pts)
	if not _intro_cued and _intro_t >= MOVES.INTRO_CUE:
		_intro_cued = true
		_cue("dragon_intro", "")
	var whip := _whip(ps, pact, pact_time, head, pdelta)
	if whip.w > 0.0:
		var pose := _whip_pose(head, whip)
		for i in mini(pts.size(), pose.size()):
			pts[i] = pts[i].lerp(pose[i], whip.w)
		face = face.slerp(-Vector2.from_angle(whip.z), whip.w)
	if pact == DragonBoss.Act.DEFEATED and _defeat_t < 0.0:
		_start_defeat(head, pts, bool(ps[28]))  # no event seen (joined late): from here, lying as she is
	# Online, the defeating blow may have been predicted and rolled back
	# (dragon_defeated is not confirmed-only): if the drawn snapshots keep
	# showing her not Defeated well past the event's lead (the draw delay and
	# her hit-stop), the defeat is called off and she is whole again.
	if _defeat_t >= 0.0 and pact != DragonBoss.Act.DEFEATED:
		_undefeat_t += minf(delta, 0.1)  # one long frame (a hitch) must not call off a real defeat
		if _undefeat_t > DEFEAT_UNDO:
			_cancel_defeat()
	else:
		_undefeat_t = 0.0
	var fade := 1.0
	if _defeat_t >= 0.0:
		_defeat_t += pdelta
		face = _defeat_pose(head, face, pts)
		head = _moves.head
	_pose_springs(pact, pact_time, float(ps[10]), head, pdelta)
	if _glb:
		_lay_glb(head, face, pts, pact, pact_time, fade, whip.w, pdelta)
	else:
		if _defeat_t >= 0.0:
			fade = clampf(1.0 - (_defeat_t - DEFEAT_MELT) / (DEFEAT_GONE - DEFEAT_MELT), 0.0, 1.0)
		_place_body(head, face, pts, pact, pact_time, fade)
	_damage_fx(s, pdelta)
	_see_through(cam, delta, pact)
	_place_pearl(a, b, t, s)
	_place_bolts(s[23] as PackedFloat32Array)
	if s.size() >= 32:
		_place_imps(a, b, t, s, delta)
		_place_orbs(s[31] as PackedFloat32Array)
	_shot_trails(s, delta)
	_play_dragon(act, act_time, float(s[10]))
	_gv.clear()
	_gc.clear()
	_draw_holes(s)
	_draw_bridge(s, pts, head, act, act_time)
	_glow_back(s, act, act_time)
	_draw_lane(s, act, act_time)
	_draw_pearl_ground(s)
	_draw_bolt_ground(s[23] as PackedFloat32Array)
	if s.size() >= 35:
		_draw_lock(int(s[33]), act, act_time, float(s[10]))
		_draw_waves(s[32] as PackedFloat32Array, delta)
	_draw_blur(head)
	_draw_tail(s, act, act_time, delta)
	_draw_fire(s[22] as PackedFloat32Array)
	_draw_puff(s, act)
	if s.size() >= 32:
		_draw_imp_warn(s[30] as PackedFloat32Array)
	_ground.clear_surfaces()
	if not _gv.is_empty():
		_garr[Mesh.ARRAY_VERTEX] = _gv
		_garr[Mesh.ARRAY_COLOR] = _gc
		_ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _garr)
	_stars.visible = act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.CRASH
	if _stars.visible:
		var n := _stars.get_child_count()
		for i in n:
			var star := _stars.get_child(i) as Node3D
			var ang := _time * 3.2 + TAU * float(i) / float(n)
			star.position = head + Vector3(cos(ang) * 0.9, 1.6 + 0.12 * sin(ang * 2.0), sin(ang) * 0.9)
			star.rotation = Vector3(0.4, _time * 5.0 + i, 0)
	var lying := bool(s[28]) and act != DragonBoss.Act.DEFEATED and _head != null
	_lying_drawn = lying
	_rage_look(s, act, delta)
	# Lying as a bridge with her head off screen: an arrow at the edge to it.
	_storm.point_at(cam, _head.global_position if _head != null else head, lying, _time)
	_update_dust(delta)
	_fx.end_frame(delta)


## Her own hit-stop, s (the longest asked for wins; off with the hit-stop setting).
func _hold(sec: float) -> void:
	if GameSettings.current().hitstop_on() and _time - _held_at >= HOLD_GAP:
		_freeze = maxf(_freeze, sec)
		_held_at = _time


## Fighters under her stay readable: a segment (or her head) nearer the
## camera than a fighter and over it on screen eases see-through, and the
## fighter gets a ring at its feet and a marker over its head drawn through her.
func _see_through(cam: Camera3D, delta: float, act: int) -> void:
	_xray.clear_surfaces()
	if cam == null or _seg_geo.is_empty():
		return
	var n := _seg_geo.size()
	if _xr_want.size() != n:
		_xr_want.resize(n)
		_xr_screen.resize(n)
		_xr_rad.resize(n)
		_xr_dist.resize(n)
	_xr_want.fill(0.0)
	_xr_covered.clear()
	# Lying as a bridge she is low floor that fighters run along, and once
	# Defeated she is gone: never faded or ringed then.
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	var right := cam.global_basis.x
	if not lying and act != DragonBoss.Act.DEFEATED and not fighters_at.is_empty():
		# Each segment on screen once: where, how big, how far.
		for i in n:
			var node: Node3D = _segs[i] if i < _segs.size() else _head
			var c := node.global_position
			_xr_dist[i] = INF if cam.is_position_behind(c) else _cam_at.distance_to(c)
			if _xr_dist[i] == INF:
				continue
			var sc := cam.unproject_position(c)
			_xr_screen[i] = sc
			var reach := (XRAY_SEG_R if i < _segs.size() else XRAY_HEAD_R) * Rules.DRAGON_MODEL_SCALE
			_xr_rad[i] = (cam.unproject_position(c + right * reach) - sc).length()
		for id: int in fighters_at:
			var at := fighters_at[id] as Vector3
			var mid := at + Vector3(0, 0.7, 0)
			if cam.is_position_behind(mid):
				continue
			var sf := cam.unproject_position(mid)
			var fr := (cam.unproject_position(mid + right * 0.6) - sf).length()
			var df := _cam_at.distance_to(mid) - 0.3
			var hit := false
			for i in n:
				if _xr_dist[i] > df:
					continue
				if _xr_screen[i].distance_to(sf) < _xr_rad[i] + fr:
					_xr_want[i] = 1.0
					hit = true
			if hit:
				_xr_covered.append(at)
	var want := _xr_want
	var covered := _xr_covered
	for i in n:
		var f := _ease_to(_seg_fade[i], want[i], XRAY_RATE, delta)
		if absf(f - _seg_fade[i]) < 0.0005 and (f == 0.0 or f == 1.0):
			continue
		_seg_fade[i] = f if f > 0.002 else 0.0
		for g: GeometryInstance3D in _seg_geo[i]:
			g.transparency = XRAY_FADE * _seg_fade[i]
	if covered.is_empty():
		return
	_xray.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var pulse := 0.85 + 0.15 * sin(_time * 8.0)
	for at in covered:
		var c := Vector2(at.x, at.z)
		var steps := 24
		var y := at.y + 0.08
		for k in steps:
			var d0 := Vector2.from_angle(TAU * k / steps)
			var d1 := Vector2.from_angle(TAU * (k + 1) / steps)
			for band in 2:
				var r0 := (0.74 if band == 0 else 0.78) * pulse
				var r1 := (0.9 if band == 0 else 0.86) * pulse
				var col := XRAY_EDGE if band == 0 else XRAY_COL
				var v0 := Vector3(c.x + d0.x * r0, y, c.y + d0.y * r0)
				var v1 := Vector3(c.x + d1.x * r0, y, c.y + d1.y * r0)
				var v2 := Vector3(c.x + d1.x * r1, y, c.y + d1.y * r1)
				var v3 := Vector3(c.x + d0.x * r1, y, c.y + d0.y * r1)
				_xray.surface_set_color(col)
				_xray.surface_add_vertex(v0)
				_xray.surface_add_vertex(v1)
				_xray.surface_add_vertex(v2)
				_xray.surface_add_vertex(v0)
				_xray.surface_add_vertex(v2)
				_xray.surface_add_vertex(v3)
		# A marker over its head, pointing down at it, facing the camera.
		var top := at + Vector3(0, 2.3 + 0.12 * sin(_time * 6.0), 0)
		var sd := right * 0.32
		for tri: Array in [[top + sd * 1.25 + Vector3(0, 0.08, 0), top - sd * 1.25 + Vector3(0, 0.08, 0), top + Vector3(0, -0.5, 0), XRAY_EDGE],
				[top + sd, top - sd, top + Vector3(0, -0.36, 0), XRAY_COL]]:
			for q in 3:
				_xray.surface_set_color(tri[3])
				_xray.surface_add_vertex(tri[q])
	_xray.surface_end()


## Its body's points (head end first), between two snapshots.
static func _body_points(ba: PackedFloat32Array, bb: PackedFloat32Array, t: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var use_a := ba.size() == bb.size()
	for i in range(0, bb.size() - 2, 3):
		var p := Vector3(bb[i], bb[i + 2], bb[i + 1])
		if use_a:
			p = Vector3(ba[i], ba[i + 2], ba[i + 1]).lerp(p, t)
		out.append(p)
	return out


func _place_body(head: Vector3, face: Vector2, pts: Array[Vector3], act: int, act_time: float, fade: float) -> void:
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	var lift := 0.45 if lying else 0.0  # lying, its back is the floor's height plus its own
	var fwd := Vector3(face.x, 0.0, face.y)
	_head.global_position = head + Vector3(0, lift + 0.5, 0)
	if fwd.length_squared() > 0.001:
		_head.global_basis = Basis.looking_at(fwd, Vector3.UP).scaled(Vector3.ONE * (Rules.DRAGON_MODEL_SCALE if _glb else 1.0))
	var n := _segs.size()
	for i in n:
		# The model's segments spread over the sim's points.
		var u := float(i) / maxf(1.0, float(n - 1)) * float(pts.size() - 1) if pts.size() > 1 else 0.0
		var j := mini(int(u), maxi(0, pts.size() - 2))
		var p := head
		var prev := head
		if pts.size() > 1:
			p = pts[j].lerp(pts[j + 1], u - float(j))
			prev = head if j == 0 and u < 0.5 else pts[maxi(0, j - 1)]
		if not lying and act != DragonBoss.Act.DEFEATED:
			# A gentle serpentine sway in flight.
			p.y += 0.35 * sin(_time * 3.0 - float(i) * 0.6)
		elif act == DragonBoss.Act.LIFTOFF_WARN:
			# The ripple runs tail to head.
			var k := act_time / Rules.DRAGON_LIFTOFF_WARN
			var wave := exp(-pow((1.0 - float(i) / float(n)) - k, 2.0) * 60.0)
			p.y += 0.35 * wave
		p.y += lift
		var seg := _segs[i]
		seg.global_position = p
		var dir := prev - p
		if dir.length_squared() > 0.0004:
			seg.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP).scaled(Vector3.ONE * (Rules.DRAGON_MODEL_SCALE if _glb else 1.0))
		seg.visible = fade > 0.02
		if act == DragonBoss.Act.DEFEATED:
			seg.scale = Vector3.ONE * maxf(0.02, fade)
	_head.visible = fade > 0.02


## The model laid along the sim's path (docs: the model's NOTES): its head
## node's origin (the neck, on the back's top line) at the sim's head, and
## seg_i at arc length (i + 0.5) m behind it, -Z toward the head, the path at
## y = 0 when it lies as a bridge. The path is a Catmull-Rom curve through the
## sim's points, not their polyline, and each segment lies along the curve's
## chord across its own length, so the rigid segments bend as one body. The
## laid shape (relative to the head) eases toward the target, lagging more
## down the tail: turns, the whip and act changes flow instead of snapping.
## The lift-off ripple, the Defeated fade and a flying sway are the client's.
func _lay_glb(head: Vector3, face: Vector2, pts: Array[Vector3], act: int, act_time: float, fade: float, whip_w: float, delta: float) -> void:
	var lying := act == DragonBoss.Act.CRASH or act == DragonBoss.Act.STUNNED or act == DragonBoss.Act.LIFTOFF_WARN
	_lie = _ease_to(_lie, 1.0 if lying else 0.0, LIE_RATE, delta)
	var flying := not lying and act != DragonBoss.Act.DEFEATED
	_sway = _ease_to(_sway, (1.0 - whip_w) if flying else 0.0, LIE_RATE, delta)
	var fwd := Vector3(face.x, 0.0, face.y)
	var fwd_n := fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var ctrl: Array[Vector3] = [head]
	ctrl.append_array(pts)
	for i in ctrl.size():
		ctrl[i].y = lerpf(ctrl[i].y, 0.0, _lie)
	# Her poses on the head end: coiled back and up before a dive or Streak
	# (pushed forward when stretched), reared high before bolts (and lunging
	# after), fading down the neck so the body bends into them.
	var coil_up := maxf(_coil, 0.0)
	var air := 1.0 - _lie
	var hoff := -fwd_n * (0.9 * _coil + 0.5 * _rear) * air + Vector3.UP * (0.5 * coil_up + 1.4 * _rear) * air
	for i in ctrl.size():
		var fall := exp(-float(i) * 0.75)
		ctrl[i] += Vector3(hoff.x * fall, hoff.y * exp(-float(i) * 0.45), hoff.z * fall)
		if not _intro_on:
			ctrl[i].y = maxf(ctrl[i].y, 0.0)  # (rising out of the sea she is below the floor)
	# A hit knocks her head back along her neck, the neck giving with it.
	ctrl[0] -= fwd_n * _jolt
	if ctrl.size() > 1:
		ctrl[1] -= fwd_n * _jolt * 0.4
	var tail_dir := -fwd_n
	if ctrl.size() >= 2:
		tail_dir = (ctrl[-1] - ctrl[-2]).normalized() if ctrl[-1].distance_to(ctrl[-2]) > 0.001 else tail_dir
	var curve := _spline(ctrl, PATH_SUBDIV)
	var lens := PackedFloat32Array([0.0])
	for k in range(1, curve.size()):
		lens.append(lens[k - 1] + curve[k].distance_to(curve[k - 1]))
	var n := _segs.size()
	# Coiled, the segments bunch up; stretched (the Streak, the launch) they draw out.
	var spacing := clampf(1.0 - 0.16 * _coil * air, 0.82, 1.15)
	var unit := Rules.DRAGON_MODEL_SCALE * spacing
	var total := float(n) * unit
	var want: Array[Vector3] = []
	var lift_k := act_time / Rules.DRAGON_LIFTOFF_WARN if act == DragonBoss.Act.LIFTOFF_WARN else -9.0
	var shake := 0.24 * pow(clampf(lift_k, 0.0, 1.0), 1.5)
	var snake := SNAKE_AMP * _sway * clampf(1.0 + 1.3 * _coil, 0.15, 2.3)
	for i in n:
		var d := (float(i) + 0.5) * unit
		var p := _at_len(curve, lens, d, tail_dir)
		var tan := _at_len(curve, lens, maxf(d - 0.4, 0.0), tail_dir) - _at_len(curve, lens, d + 0.4, tail_dir)
		var side := Vector3(-tan.z, 0.0, tan.x).normalized() if Vector2(tan.x, tan.z).length() > 0.01 else Vector3.ZERO
		var dk := d / total
		# The sinuous S travelling down her body as she swims the air, a gentle rise and fall with it.
		p += side * snake * sin(_time * TAU * SNAKE_HZ - d * SNAKE_K) * smoothstep(0.4, 3.0, d) * (0.65 + 0.5 * dk)
		p.y += 0.22 * _sway * sin(_time * 3.0 - d * 0.6) * smoothstep(0.0, 2.0, d)
		# The lift-off: the ripple tail to head, and a growing shake to throw the riders off.
		p.y += 0.3 * exp(-pow((1.0 - dk) - lift_k, 2.0) * 60.0)
		p += side * shake * sin(_time * 31.0 + d * 1.2)
		# The launch: a whip of her body up and over, head first, the tail last.
		if _launch_t < LAUNCH_FOR:
			var u := clampf((_launch_t - d * 0.035) / 0.5, 0.0, 1.0)
			p.y += 0.9 * sin(PI * u) * (1.0 - 0.4 * dk)
		# The crash: her body bounces down its length as it slams in.
		p.y += _crash_bounce(d)
		want.append(p - head)
	if _laid.size() != n:
		_laid = want.duplicate()
	var tail_lag := SHAPE_LAG * (0.5 if act == DragonBoss.Act.TAIL else 1.0)
	for i in n:
		var tau := tail_lag * (float(i) + 1.0) / float(n)
		_laid[i] = _laid[i].lerp(want[i], 1.0 - exp(-delta / maxf(tau, 0.001)))
	while _bank.size() < n:
		_bank.append(Vector3.UP)
	var neck := ctrl[0] - head
	var breath := sin(_time * TAU * BREATH_HZ)
	var bank_gain := BANK * clampf(_speed / 8.0, 0.35, 1.5) * air
	for i in n:
		var p := head + _laid[i]
		# Along the body: from the next centre (or past the tail, straight on) to the last.
		var prev := neck if i == 0 else _laid[i - 1]
		var here := _laid[i]
		var next := _laid[i + 1] if i + 1 < n else here * 2.0 - prev
		var to_head := prev - next
		# Banking: up leans toward the inside of the turn (the change of direction along her).
		var t0 := (prev - here).normalized()
		var t1 := (here - next).normalized()
		var bend := (t0 - t1) / maxf(unit, 0.3) * bank_gain
		bend.y = 0.0
		bend = bend.limit_length(BANK_MAX)
		_bank[i] = _bank[i].lerp((Vector3.UP + bend).normalized(), 1.0 - exp(-10.0 * delta))
		var seg := _segs[i]
		seg.global_position = p
		var d := (float(i) + 0.5) * unit
		# Squash: bunched or drawn out along her, the crash's flattening, the limp breath.
		var sq := _crash_squash(d)
		var br := _limp * breath * (1.0 - 0.5 * float(i) / float(n))
		var sx := (1.0 / sqrt(spacing)) * (1.0 + 0.6 * sq) * (1.0 + 0.04 * br)
		var sy := (1.0 / sqrt(spacing)) * (1.0 - sq) * (1.0 + 0.07 * br)
		var ps := _piece_scale(i, n) * fade
		seg.visible = ps > 0.02
		if to_head.length_squared() > 0.0001:
			var up := _bank[i]
			if absf(to_head.normalized().dot(up)) >= 0.95:
				up = -fwd_n  # straight up or down (rising from the sea): her back faces out
			seg.global_basis = Basis.looking_at(to_head.normalized(), up) * Basis.from_scale(
				Vector3(sx, sy, spacing) * Rules.DRAGON_MODEL_SCALE * maxf(0.02, ps))
	# The head last, in case the model hangs it on a segment.
	var head_at := ctrl[0]
	head_at.y += _crash_bounce(0.0) + 0.04 * _limp * breath
	_head.global_position = head_at
	if fwd.length_squared() > 0.001:
		# Chin up rearing and launching, eyes down on the mark coiled, lolling limp.
		var launch := sin(PI * clampf(_launch_t / 0.6, 0.0, 1.0)) if _launch_t < LAUNCH_FOR else 0.0
		var pitch := 0.45 * _rear - 0.22 * coil_up * air + 0.4 * launch - 0.12 * _crash_squash(0.0) - 0.06 * _limp \
			+ _intro_pitch + _flinch.y
		var roll := 0.12 * _limp * sin(_time * 0.9) + _flinch.z
		var up := _bank[0] if n > 0 else Vector3.UP
		# A big hit squashes her head flat and wide a moment (cartoon weight).
		var hs := _piece_scale(n, n) * fade
		var sq := Vector3(1.0 + 0.14 * _squash, 1.0 - 0.2 * _squash, 1.0 + 0.08 * _squash)
		_head.global_basis = Basis.looking_at(fwd_n, up) * Basis(Vector3.UP, _flinch.x) * Basis(Vector3.BACK, roll) \
			* Basis(Vector3.RIGHT, pitch) * Basis.from_scale(sq * Rules.DRAGON_MODEL_SCALE * maxf(0.02, hs))
		_head.visible = hs > 0.02
	_glb_root.visible = fade > 0.02


## Her pose springs and timers, from the act: the coil before a dive or the
## Streak (stretched out in it), the rear-up before bolts, the crash, the
## limp bridge, the launch, the speed blur and how fast she is going.
func _pose_springs(act: int, act_time: float, act_len: float, head: Vector3, delta: float) -> void:
	var k := clampf(act_time / maxf(act_len, 0.01), 0.0, 1.0)
	var coil := 0.0
	match act:
		DragonBoss.Act.DIVE_WINDUP:
			coil = smoothstep(0.0, 0.6, k)
		DragonBoss.Act.DASH_LOCK:
			coil = 0.5 * smoothstep(0.0, 1.0, k)
		DragonBoss.Act.DASH_WINDUP:
			coil = lerpf(0.5, 1.0, smoothstep(0.0, 0.7, k))
		DragonBoss.Act.DIVE:
			coil = -0.35
		DragonBoss.Act.DASH:
			coil = -0.75
		DragonBoss.Act.LIFTOFF_WARN:
			coil = 0.7 * smoothstep(0.65, 1.0, k)  # gathering herself to spring
	var rear := smoothstep(0.0, 0.7, k) if act == DragonBoss.Act.BOLT_WINDUP else 0.0
	if act != _last_act:
		if act == DragonBoss.Act.CRASH:
			_crash_t = 0.0
		if _last_act == DragonBoss.Act.LIFTOFF_WARN and act != DragonBoss.Act.DEFEATED:
			_launch_t = 0.0
			_coil_v -= 14.0  # springs out of the crouch into a stretch
		if _last_act == DragonBoss.Act.BOLT_WINDUP:
			_rear_v -= 6.0   # the snap forward as the bolts fly
		_last_act = act
	var sc := _spring(_coil, _coil_v, coil, COIL_K, COIL_C, delta)
	_coil = sc.x
	_coil_v = sc.y
	var sr := _spring(_rear, _rear_v, rear, REAR_K, REAR_C, delta)
	_rear = sr.x
	_rear_v = sr.y
	_crash_t += delta
	_launch_t += delta
	_limp = _ease_to(_limp, 1.0 if act == DragonBoss.Act.STUNNED else 0.0, 3.0, delta)
	_blur = _ease_to(_blur, 1.0 if act == DragonBoss.Act.DASH else 0.0, 9.0 if act == DragonBoss.Act.DASH else 4.0, delta)
	if _last_head.x != INF and delta > 0.0:
		var v := Vector2(head.x - _last_head.x, head.z - _last_head.z).length() / delta
		_speed = _ease_to(_speed, minf(v, 40.0), 6.0, delta)
	_last_head = head
	if _flutter != null:
		_flutter.set("speed", _speed / 12.0 + 0.6 * _blur)
		_flutter.set("limp", _limp)
		_flutter.set("jaw", 0.3 * maxf(_rear, 0.0) + 0.18 * maxf(_coil, 0.0) + 0.3 * _blur)


## A damped spring from x (speed v) toward target, in small steps: (x, v).
static func _spring(x: float, v: float, target: float, stiff: float, damp: float, delta: float) -> Vector2:
	var steps := maxi(1, ceili(delta / 0.008))
	var h := delta / float(steps)
	for _i in steps:
		v += (-stiff * (x - target) - damp * v) * h
		x += v * h
	return Vector2(x, v)


## The crash's bounce at d m down her body: rebounds running head to tail, dying away.
func _crash_bounce(d: float) -> float:
	var t := _crash_t - d * 0.025
	if t <= 0.0 or t > CRASH_FOR:
		return 0.0
	return 0.45 * absf(sin(t * 9.0)) * exp(-t * 4.5)


## The crash's squash at d m down her body: flattened on impact, springing back.
func _crash_squash(d: float) -> float:
	var t := _crash_t - d * 0.025
	if t <= 0.0 or t > CRASH_FOR:
		return 0.0
	return 0.32 * exp(-t * 5.0) * cos(t * 16.0)


## v eased toward target at rate per second, frame-rate independent.
static func _ease_to(v: float, target: float, rate: float, delta: float) -> float:
	return lerpf(v, target, 1.0 - exp(-rate * delta))


## A centripetal-free (uniform) Catmull-Rom curve through pts, sub samples a span.
static func _spline(pts: Array[Vector3], sub: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var m := pts.size()
	if m < 3:
		return pts.duplicate()
	for k in m - 1:
		var p0 := pts[maxi(k - 1, 0)] if k > 0 else pts[0] * 2.0 - pts[1]
		var p1 := pts[k]
		var p2 := pts[k + 1]
		var p3 := pts[k + 2] if k + 2 < m else pts[m - 1] * 2.0 - pts[m - 2]
		for j in sub:
			var t := float(j) / float(sub)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	out.append(pts[m - 1])
	return out


## The point at arc length d along a sampled curve (lens its running lengths),
## carrying straight on along tail_dir past its end.
static func _at_len(curve: Array[Vector3], lens: PackedFloat32Array, d: float, tail_dir: Vector3) -> Vector3:
	var last := curve.size() - 1
	if d >= lens[last]:
		return curve[last] + tail_dir * (d - lens[last])
	var k := lens.bsearch(d, true)
	k = clampi(k, 1, last)
	var span := lens[k] - lens[k - 1]
	return curve[k - 1].lerp(curve[k], (d - lens[k - 1]) / span if span > 0.0001 else 0.0)


func _place_pearl(a: Array, b: Array, t: float, s: Array) -> void:
	var at := Vector3(lerpf(float(a[13]), float(b[13]), t), lerpf(float(a[14]), float(b[14]), t), lerpf(float(a[15]), float(b[15]), t))
	at = _moves.glide_pearl(at, _pdelta)
	_pearl.global_position = at + Vector3(0, Rules.GONG_BALL_RADIUS, 0)
	_pearl.visible = at.y > -6.0 and int(s[5]) != DragonBoss.Act.DEFEATED
	_pearl.scale = Vector3.ONE
	if _defeat_t >= 0.0:
		# Her defeat: it floats up into her coil, swelling and glowing, and bursts.
		var k := smoothstep(0.15, DEFEAT_BURST, _defeat_t)
		var top := _defeat_c + Vector3(0, (DEFEAT_REAR + 1.3 if _defeat_lying else DEFEAT_TALL + 1.6), 0)
		_pearl.global_position = _pearl.global_position.lerp(top, k)
		_pearl.scale = Vector3.ONE * (1.0 + 0.8 * k * k + 0.12 * k * sin(_time * 30.0))
		_pearl.visible = _defeat_t < DEFEAT_BURST
		if _pearl.visible:
			_fx.halo(_pearl.global_position, 2.0 + 5.0 * k * k, Color(1.0, 0.85, 0.95, 0.5 + 0.45 * k))
	var glitch := float(s[25]) > 0.0 and fmod(_time * 23.0, 1.0) < 0.6
	_pearl_mat.albedo_color = GLITCH_COL if glitch else PEARL_COL
	_pearl_mat.emission = GLITCH_COL if glitch else Color(1.0, 0.85, 0.95)
	if _pearl_flame != null:
		# A slow, flowing breath and turn, squashed low so the fire hugs the Pearl.
		var br := sin(_time * TAU * FLAME_SWAY_HZ)
		var br2 := sin(_time * TAU * FLAME_SWAY_HZ * 0.61 + 1.3)
		_pearl_flame.transform = Transform3D(Basis(Vector3.UP, _time * FLAME_SPIN).scaled(Vector3(
			1.0 + FLAME_SWAY * 0.5 * br2, PEARL_FLAME_H * (1.0 + FLAME_SWAY * br), 1.0 - FLAME_SWAY * 0.5 * br2)), Vector3.ZERO) * _pearl_flame_at
	if _pearl_glitch != null and _pearl_body != null:
		# The model's glitch variant: a terminal-green ball of glyphs.
		_pearl_glitch.visible = glitch
		_pearl_body.visible = not glitch
	# Whiskers hide as they break.
	var wh: PackedFloat32Array = s[20]
	for k in mini(2, _whiskers.size()):
		if _whiskers[k] != null:
			_whiskers[k].visible = wh[k] > 0.0


## The Pearl's, her bolts' and the imps' orbs' light: a glow round each, a
## ribbon trail behind each in flight (the Pearl's only while struck and
## flying), sparkles off the Pearl, an orb's crackling arcs and the sparks it
## sheds, and a burst where a bolt or orb ends. Plus the short lightning
## cracks of a throw or an orb's hit.
func _shot_trails(s: Array, delta: float) -> void:
	_trail_clock += delta
	var step := _trail_clock >= TRAIL_EVERY
	if step:
		_trail_clock = 0.0
	var live := {}
	if _pearl.visible:
		var pp := _pearl.global_position
		var glitch := float(s[25]) > 0.0
		var pc := GLITCH_COL if glitch else PEARL_GLOW
		_fx.halo(pp, 1.5 + 0.18 * sin(_time * 3.4), Color(pc, pc.a * 0.85))
		_fx.halo(pp, 0.75, Color(1.0, 0.95, 1.0, 0.7))
		_trail(-1, pp, step, live, Color(PEARL_TRAIL, 0.75), 0.4)
		if _puff_rng.randf() < delta * 7.0:
			var off := Vector3(_puff_rng.randf_range(-0.4, 0.4), _puff_rng.randf_range(-0.1, 0.3), _puff_rng.randf_range(-0.4, 0.4))
			_fx.spark(pp + off, Vector3(0, 0.7, 0), _puff_rng.randf_range(0.14, 0.24), 0.8, Color(pc, 0.95), -0.3)
	var bf: PackedFloat32Array = s[23]
	for i in bf.size() / 6:
		var back := int(bf[i * 6 + 1]) != DragonBoss.Bolt.FLYING
		var at := Vector3(bf[i * 6 + 2], 0.7, bf[i * 6 + 3])
		var col := BACK_GLOW if back else BOLT_GLOW
		var key := int(bf[i * 6])
		if not _trails.has(key):
			# Its launch: a hot flash and a spit of sparks where it leaves her.
			_fx.flash(at, BOLT_LAUNCH_FLASH, Color(1.0, 0.85, 0.95, 0.95), 0.22)
			_fx.spark_burst(at, 10, 8.0, col, 0.4, 0.3, 0.1)
			_fx.shock(Vector3(at.x, 0.1, at.z), 0.3, 2.2, 0.3, 0.14, Color(col, 0.85))
		# A wide pulsing halo, a white-hot heart, and a bright trail with a
		# white core, so it reads in flight against the clouds.
		_fx.halo(at, BOLT_HALO + 0.3 * sin(_time * 11.0 + float(i)), col)
		_fx.halo(at, BOLT_CORE, Color(1.0, 0.92, 0.98, 0.95))
		_trail(key, at, step, live, Color(col, 0.95), BOLT_TRAIL_W)
		_fx.ribbon(_trails[key], BOLT_TRAIL_W * 0.4, Color(1.0, 0.9, 0.97, 0.9))
		if _puff_rng.randf() < delta * 30.0:
			var v := Vector3(_puff_rng.randf_range(-1.5, 1.5), _puff_rng.randf_range(0.3, 1.8), _puff_rng.randf_range(-1.5, 1.5))
			_fx.spark(at, v, 0.22, 0.3, Color(col, 0.95), 4.0)
	if s.size() >= 32:
		var of: PackedFloat32Array = s[31]
		for i in of.size() / 6:
			var back := int(of[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			var at := _orbs[i].global_position if i < _orbs.size() else Vector3(of[i * 6 + 2], 0.65, of[i * 6 + 3])
			var col := BACK_GLOW if back else ORB_GLOW
			var serial := int(of[i * 6])
			_fx.halo(at, 2.3 + 0.4 * absf(sin(_time * 23.0 + float(i))), col)
			# Its bright heart is as big as what it hits with (DRAGON_IMP_ORB_RADIUS).
			_fx.halo(at, Rules.DRAGON_IMP_ORB_RADIUS * 2.0 / 0.3, Color(ORB_ARC, 0.9))
			_trail(100000 + serial, at, step, live, col, 0.36)
			# Crackling: arcs leaping off it, re-struck many times a second.
			for q in 3:
				var ang := float(serial * 7 + q) * 2.1 + floorf(_time * 18.0) * 1.3
				var d := Vector3(cos(ang), 0.5 * sin(ang * 1.7), sin(ang)).normalized()
				_fx.arc(at, at + d * 0.85, Color(ORB_ARC if not back else BACK_GLOW, 0.9), 0.06, 4, 0.16, serial * 10 + q)
			if _puff_rng.randf() < delta * 22.0:
				var v := Vector3(_puff_rng.randf_range(-2, 2), _puff_rng.randf_range(0.5, 2.5), _puff_rng.randf_range(-2, 2))
				_fx.spark(at, v, 0.2, 0.3, Color(ORB_ARC, 0.9), 6.0)
	# Bolts and orbs gone since last frame: a burst where each ended.
	for key: int in _trail_seen.keys():
		if live.has(key):
			continue
		var last: Array = _trail_seen[key]
		if key != -1:
			var at: Vector3 = last[0]
			var col: Color = last[1]
			_fx.spark_burst(at, 12, 6.5, col, 0.4, 0.35)
			_fx.flash(at, 2.2, Color(col, 0.9), 0.15)
			_fx.shock(Vector3(at.x, 0.1, at.z), 0.2, 1.6, 0.3, 0.1, Color(col, 0.75))
		_trail_seen.erase(key)
		_trails.erase(key)
	for k in range(_zaps.size() - 1, -1, -1):
		var z: Array = _zaps[k]
		z[2] = float(z[2]) - delta
		if float(z[2]) <= 0.0:
			_zaps.remove_at(k)
			continue
		_fx.arc(z[0], z[1], ORB_ARC, 0.08, 5, 0.3, int(z[3]) + 500)


## One trail: its point pushed every TRAIL_EVERY s, newest first, drawn as a ribbon.
func _trail(key: int, at: Vector3, step: bool, live: Dictionary, col: Color, width: float) -> void:
	live[key] = true
	_trail_seen[key] = [at, col]
	var pts: PackedVector3Array = _trails.get(key, PackedVector3Array())
	if pts.is_empty() or pts[0].distance_to(at) > 3.0:  # new, or snapped (grabbed, popped out)
		pts = PackedVector3Array()
		pts.append(at)
	if step:
		pts.insert(0, at)
		if pts.size() > TRAIL_N:
			pts.resize(TRAIL_N)
	else:
		pts[0] = at
	_trails[key] = pts
	_fx.ribbon(pts, width, col)


## Under the Pearl on the floor, a soft pink pool of its light.
func _draw_pearl_ground(s: Array) -> void:
	if not _pearl.visible:
		return
	var pp := _pearl.global_position
	if pp.y > 2.0:
		return
	var c := Vector2(pp.x, pp.z)
	var k := 1.0 - clampf(pp.y / 2.0, 0.0, 1.0)
	var pc := GLITCH_COL if float(s[25]) > 0.0 else PEARL_GROUND
	for j in 3:
		_disc(c, 1.5 - 0.4 * float(j), Color(pc, 0.14 * k), 0.065 + 0.001 * float(j), 20)
	_ring(c, 1.0 + 0.12 * sin(_time * 3.4), 0.05, Color(pc, 0.5 * k), 0.068, 28)


## The boss camera (client.gd _frame_boss_fight) also frames these: lying as
## a bridge, her head as drawn, padded round so it clears the screen's edges
## and the HUD's Boss bar along the top (the camera's fit is only rough
## there: the far side shows foreshortened, under the bar).
func frame_points(pts: Array[Vector2]) -> void:
	if not _lying_drawn or _head == null:
		return
	var h := Vector2(_head.global_position.x, _head.global_position.z)
	pts.append(h + Vector2(0.0, -CAM_HEAD_FAR))
	pts.append(h + Vector2(0.0, CAM_HEAD_NEAR))
	pts.append(h + Vector2(-CAM_HEAD_SIDE, 0.0))
	pts.append(h + Vector2(CAM_HEAD_SIDE, 0.0))


## Her Rage's look, eased in on the snapshot's Rage flag (s[17]): embers off
## her body, the storm on screen, thunder now and then with lightning in the
## sea of cloud below. Out again as she is defeated.
func _rage_look(s: Array, act: int, delta: float) -> void:
	var want := 1.0 if bool(s[17]) and act != DragonBoss.Act.DEFEATED and _defeat_t < 0.0 else 0.0
	_rage = move_toward(_rage, want, delta / RAGE_EASE)
	if want > 0.0 and _thunder_in < 0.0:
		_thunder_in = _puff_rng.randf_range(THUNDER_FIRST.x, THUNDER_FIRST.y)
	elif want == 0.0:
		_thunder_in = -1.0
	if _rage > 0.0 and not _segs.is_empty() and _pdelta > 0.0:
		_ember_due += EMBERS * _rage * delta
		while _ember_due >= 1.0:
			_ember_due -= 1.0
			var seg := _segs[_puff_rng.randi() % _segs.size()]
			var off := Vector3(_puff_rng.randf_range(-0.5, 0.5), _puff_rng.randf_range(0.0, 0.5), _puff_rng.randf_range(-0.5, 0.5))
			var v := Vector3(_puff_rng.randf_range(-0.8, 0.8), _puff_rng.randf_range(0.8, 2.2), _puff_rng.randf_range(-0.8, 0.8))
			_fx.spark(seg.global_position + off, v, _puff_rng.randf_range(0.18, 0.32), _puff_rng.randf_range(0.7, 1.2),
				EMBER_COLS[_puff_rng.randi() % EMBER_COLS.size()], -0.6)
	if _thunder_in >= 0.0:
		_thunder_in -= delta
		if _thunder_in < 0.0:
			_thunder_in = _puff_rng.randf_range(THUNDER_EVERY.x, THUNDER_EVERY.y)
			_thunder()
	_sky_flash = maxf(0.0, _sky_flash - delta * FLASH_FADE)
	if _sky_bolt_t > 0.0:
		_sky_bolt_t -= delta
		# It flickers as it dies, struck afresh a few times.
		var flick := 1.0 if fmod(_sky_bolt_t * 20.0, 1.0) < 0.7 else 0.35
		_fx.arc(_sky_bolt[0], _sky_bolt[1], Color(SKY_BOLT_COL, SKY_BOLT_COL.a * flick), 0.7, 9, 3.0,
			_sky_bolt_k * 7 + int(_sky_bolt_t * 12.0))
	_storm.set_storm(_rage, _sky_flash * GameSettings.current().flash_scale())
	# Red-hot while she flies; a lower glow lying as a bridge, so her back
	# still reads as the opening (and the lift-off Telegraph over it).
	var glow := _rage * (RAGE_BRIDGE if _lying_drawn else 1.0)
	if not is_equal_approx(glow, _rage_glow):
		_rage_glow = glow
		_rage_mat.set_shader_parameter("amount", glow)


## A clap of thunder: a lightning stroke down into the sea of cloud out past
## the floor, the clouds lit from within, the screen's edge flashing white.
func _thunder() -> void:
	_cue("dragon_thunder", "ground_quake", -9.0, 0.55)
	var ang := _puff_rng.randf() * TAU
	var r := maxf(floor_radius, 10.0) * _puff_rng.randf_range(1.5, 2.4)
	var foot := Vector3(cos(ang) * r, -22.0, sin(ang) * r)
	_sky_bolt[0] = foot + Vector3(_puff_rng.randf_range(-4.0, 4.0), 26.0, _puff_rng.randf_range(-4.0, 4.0))
	_sky_bolt[1] = foot
	_sky_bolt_t = SKY_BOLT_LIFE
	_sky_bolt_k += 1
	_fx.flash(foot, 22.0, SKY_GLOW_COL, 0.5)
	_fx.flash(foot.lerp(_sky_bolt[0], 0.5), 12.0, Color(SKY_GLOW_COL, 0.35), 0.3)
	_sky_flash = 1.0


## Under each Pearl bolt in flight, its glow on the floor: from the high
## camera that shows where it is over the ground, not only how high.
func _draw_bolt_ground(bf: PackedFloat32Array) -> void:
	for i in bf.size() / 6:
		var c := Vector2(bf[i * 6 + 2], bf[i * 6 + 3])
		if c.length() > floor_radius:
			continue  # out over the sea of cloud: no floor to light
		var back := int(bf[i * 6 + 1]) != DragonBoss.Bolt.FLYING
		var col := Color(BACK_GLOW, BOLT_GROUND.a) if back else BOLT_GROUND
		_disc(c, 1.0, col, 0.07, 14)
		_ring(c, 0.9 + 0.1 * sin(_time * 11.0 + float(i)), 0.06, Color(col, 0.7), 0.072, 20)


func _place_bolts(bf: PackedFloat32Array) -> void:
	var n := bf.size() / 6
	while _bolts.size() < n:
		var m := _shot_model(BOLT_GLB)
		if m == null:
			var mi := MeshInstance3D.new()
			mi.mesh = ModelKit.sphere(Rules.DRAGON_BOLT_RADIUS)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = BOLT_COL
			mi.material_override = mat
			m = mi
		m.top_level = true
		add_child(m)
		_bolts.append(m)
		_bolt_flames.append(m.find_child("flame_0", true, false) as Node3D)
	for i in _bolts.size():
		_bolts[i].visible = i < n
		if i < n:
			var back := int(bf[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			var at := Vector3(bf[i * 6 + 2], 0.7, bf[i * 6 + 3])
			_face_along(_bolts[i], at, Vector2(bf[i * 6 + 4], bf[i * 6 + 5]), 0.0)
			_tint_back(_bolts[i], back, BOLT_BACK_COL, BOLT_COL)
			var f := _bolt_flames[i]
			if f != null:
				# One flame, shortened, breathing slowly (flame_1 and flame_2 stay hidden).
				var br := sin(_time * TAU * FLAME_SWAY_HZ * 1.3 + float(i) * 2.0)
				f.scale = Vector3(1.0 + FLAME_SWAY * 0.5 * br, 1.0 + FLAME_SWAY * 0.5 * br, BOLT_FLAME_LEN * (1.0 + FLAME_SWAY * br))


## A shot's model from its .glb (pointing -Z along its flight, trail on +Z), or null.
func _shot_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


## Places a shot at `at`, -Z along its velocity (the trail behind), rolled `spin` about it.
static func _face_along(n: Node3D, at: Vector3, vel: Vector2, spin: float) -> void:
	n.global_position = at
	if vel.length_squared() > 0.0001:
		n.global_basis = Basis.looking_at(Vector3(vel.x, 0, vel.y).normalized(), Vector3.UP) * Basis(Vector3.BACK, spin)


## A shot sent back by a fighter: the .glb gets a jade overlay; the fallback sphere its colour.
func _tint_back(n: Node3D, back: bool, back_col: Color, col: Color) -> void:
	var mi := n as MeshInstance3D
	if mi != null and mi.material_override is StandardMaterial3D:
		(mi.material_override as StandardMaterial3D).albedo_color = back_col if back else col
		return
	if _back_tint == null:
		_back_tint = StandardMaterial3D.new()
		_back_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_back_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_back_tint.albedo_color = Color(BOLT_BACK_COL, BACK_TINT_A)
	_overlay(n, _back_tint if back else null)


static func _overlay(node: Node, mat: Material) -> void:
	var gi := node as GeometryInstance3D
	if gi != null and gi.material_overlay != mat:
		gi.material_overlay = mat
	for c in node.get_children():
		_overlay(c, mat)


## Her head clip for the act, cross-faded. The one-shots in FIT_CLIPS are
## stretched to the act's length (so the Liftoff clip's rise lands as she
## launches); the ones in FINISH_CLIPS play out before she goes back to Idle.
## Her entrance plays Intro, her defeat Defeated.
func _play_dragon(act: int, act_time: float, act_len: float) -> void:
	if not _glb or _anim == null:
		return
	var clip := String(DRAGON_CLIPS[act]) if act < DRAGON_CLIPS.size() else "Idle"
	if _laughing > 0.0 and (act == DragonBoss.Act.CIRCLE or act == DragonBoss.Act.HOLD):
		clip = "Laugh"
	if _intro_on:
		clip = "Intro"
	if _defeat_t >= 0.0:
		clip = "Defeated"
	if clip == "Idle" and _clip in FINISH_CLIPS and _anim.current_animation == _clip \
			and _anim.current_animation_position < _anim.current_animation_length - DRAGON_BLEND:
		if _clip == "Bolt" and act != DragonBoss.Act.BOLT_WINDUP:
			_clip_speed = 1.0  # the bolts are away: the flick's follow-through at its own pace
		return
	if clip == _clip or not _anim.has_animation(clip):
		return
	_clip = clip
	_clip_speed = 1.0
	if clip in FIT_CLIPS and act_len > 0.05:
		var share := BOLT_RELEASE if clip == "Bolt" else 1.0
		_clip_speed = clampf(_anim.get_animation(clip).length * share / maxf(act_len - act_time, 0.1), 0.4, 2.5)
	_anim.play(clip, DRAGON_BLEND)
	if clip == "Intro":
		_anim.seek(_intro_t, true)  # the clip is timed to the countdown from its start


# --- On the floor -------------------------------------------------------------------

func _tri(p: Array[Vector3], col: Color) -> void:
	for v in p:
		_gv.append(v)
		_gc.append(col)


## One floor triangle.
func _tri3(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	_gv.append(a)
	_gv.append(b)
	_gv.append(c)
	_gc.append(col)
	_gc.append(col)
	_gc.append(col)


## One floor vertex.
func _gvert(v: Vector3, col: Color) -> void:
	_gv.append(v)
	_gc.append(col)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, y := 0.06) -> void:
	var va := Vector3(a.x, y, a.y)
	var vc := Vector3(c.x, y, c.y)
	_gv.append(va)
	_gv.append(Vector3(b.x, y, b.y))
	_gv.append(vc)
	_gv.append(va)
	_gv.append(vc)
	_gv.append(Vector3(d.x, y, d.y))
	for _i in 6:
		_gc.append(col)


func _strip(p0: Vector2, p1: Vector2, half: float, col: Color, y := 0.06) -> void:
	var d := (p1 - p0).normalized() if p1.distance_to(p0) > 0.001 else Vector2.RIGHT
	var n := Vector2(-d.y, d.x) * half
	_quad(p0 + n, p1 + n, p1 - n, p0 - n, col, y)


func _ring(c: Vector2, r: float, half: float, col: Color, y := 0.06, steps := 28) -> void:
	for k in steps:
		var a0 := TAU * k / steps
		var a1 := TAU * (k + 1) / steps
		_quad(c + Vector2.from_angle(a0) * (r - half), c + Vector2.from_angle(a1) * (r - half),
			c + Vector2.from_angle(a1) * (r + half), c + Vector2.from_angle(a0) * (r + half), col, y)


## The tail sweep, as she does it: the sim's sweep is an arm DRAGON_TAIL_REACH
## long turning about the spot it hovers over, so her body is laid along that
## arm (head at the pivot, looking out) and swings with it, its tail whipping
## round the arc's edge behind. Wound back and trembling in the windup, at the
## sim's own angle in the sweep (so the body is where the hit is), eased back
## to flight after. Returns (pivot x, pivot z, angle, weight); drawn only.
func _whip(s: Array, act: int, act_time: float, head: Vector3, delta: float) -> Vector4:
	var tl: PackedFloat32Array = s[21]
	var from := tl[2]
	var span := tl[3]
	var sgn := signf(span) if span != 0.0 else 1.0
	if act == DragonBoss.Act.TAIL_WINDUP:
		var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0)
		var ang := from - sgn * 0.35 * near + 0.06 * sin(_time * 40.0) * near
		_whip_last = PackedFloat32Array([head.x, head.z, ang, tl[4], -sgn])
		_whip_out = 0.0
		return Vector4(head.x, head.z, ang, smoothstep(0.0, 0.6, near))
	if act == DragonBoss.Act.TAIL:
		# The sim's angle, less the windup's wind-back unwinding over the first
		# WHIP_UNWIND s, so the body springs out of the windup instead of jumping.
		var unwind := 1.0 - smoothstep(0.0, WHIP_UNWIND, act_time)
		var ang := from + span * clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0) - sgn * 0.35 * unwind
		_whip_last = PackedFloat32Array([head.x, head.z, ang, tl[4], -sgn])
		_whip_out = WHIP_EASE
		return Vector4(head.x, head.z, ang, 1.0)
	if _whip_out <= 0.0 or _whip_last.size() < 5:
		return Vector4.ZERO
	_whip_out = maxf(0.0, _whip_out - delta)
	return Vector4(_whip_last[0], _whip_last[1], _whip_last[2], smoothstep(0.0, WHIP_EASE, _whip_out))


## Body points for the sweep: straight out along the arm, dropping from the
## head's height to near the floor at the arc's edge, then trailing round the
## edge behind the sweep. The turn from the arm onto the edge is a bend
## WHIP_BEND m long centred on the edge, not a corner. One point every
## DRAGON_SEG_LEN, like the sim's.
func _whip_pose(head: Vector3, whip: Vector4) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var reach := _whip_last[3] if _whip_last.size() >= 5 else Rules.DRAGON_TAIL_REACH
	var trail := _whip_last[4] if _whip_last.size() >= 5 else 1.0
	var b0 := reach - WHIP_BEND * 0.5
	var pos := Vector2(whip.x, whip.y)
	var heading := whip.z
	var d := 0.0
	var step := Rules.DRAGON_SEG_LEN / 6.0
	for i in Rules.DRAGON_SEGMENTS:
		for _k in 6:
			var mid := d + step * 0.5
			# Curvature: a sin^2 bump turning a right angle over the bend, then round the edge.
			var u := clampf((mid - b0) / WHIP_BEND, 0.0, 1.0)
			var kappa := (PI / WHIP_BEND) * sin(PI * u) * sin(PI * u) + smoothstep(0.0, 1.0, u) / reach
			heading += trail * kappa * step
			pos += Vector2.from_angle(heading) * step
			d += step
		out.append(Vector3(pos.x, lerpf(head.y, WHIP_LOW, minf(d / reach, 1.0)), pos.y))
	return out


## The Pearl holes (DragonBoss.hole_point on the sim's rim, s[11]), each a
## little cloud vortex: the sky-dark opening with a star or two, curls of
## cloud spiralling in round it, a jade and gold glow at its lip, and the
## ring where its lip draws a struck Pearl in (brighter while one is loose and
## struck). The hole holding the Pearl glows pearl-pink and spins faster.
func _draw_holes(s: Array) -> void:
	var rim := float(s[11])
	if rim <= 1.0 or int(s[5]) == DragonBoss.Act.DEFEATED:
		return
	var sunk := int(s[35]) if s.size() >= 36 else 0
	var armed := not bool(s[12]) and sunk == 0 and bool(s[29])
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var r := Rules.DRAGON_HOLE_RADIUS
	var target := int(s[36]) if s.size() >= 37 else 0
	if target != _target_was and target > 0:
		# A new pick: a burst of gold rings and light so everyone looks.
		var tc := DragonBoss.hole_point(target, rim)
		var t3 := Vector3(tc.x, 0.1, tc.y)
		_fx.shock(t3, 0.4, 4.0, 0.8, 0.22, TARGET_GOLD)
		_fx.flash(t3 + Vector3(0, 0.6, 0), 3.0, Color(TARGET_GOLD, 0.8), 0.35)
		_fx.spark_burst(t3, 16, 5.0, TARGET_GOLD, 0.35, 0.7, 1.2)
	_target_was = target
	for k in range(1, DragonBoss.hole_count() + 1):
		var c := DragonBoss.hole_point(k, rim)
		var here := sunk == k
		var is_target := target == 0 or target == k
		var dim := 1.0 if is_target else HOLE_DIM
		if armed and is_target:
			_ring(c, Rules.DRAGON_HOLE_PULL_R, 0.07, Color(HOLE_PULL_COL, HOLE_PULL_COL.a * (0.6 + 0.4 * pulse)), 0.045, 36)
		# The glow at its lip, under the curls.
		_ring(c, r + 0.55, 0.3, Color(HOLE_JADE, HOLE_JADE.a * (0.7 + 0.3 * pulse) * dim), 0.048, 28)
		_ring(c, r + 0.12, 0.08, Color(HOLE_GOLD, HOLE_GOLD.a * dim), 0.052, 28)
		# The opening onto the sky below.
		var lit := target == k and sunk != k
		_disc(c, r, TARGET_RIM.lerp(TARGET_GOLD, 0.5 + 0.5 * pulse) if lit else HOLE_SKY, 0.055, 28)
		_disc(c, r * 0.55, TARGET_CORE if lit else HOLE_DEEP, 0.058, 20)
		for i in 2:
			var a := _time * 0.3 + float(k) * 2.1 + PI * float(i)
			_disc(c + Vector2.from_angle(a) * r * (0.35 + 0.25 * float(i)), 0.04, HOLE_STAR, 0.06, 5)
		# Cloud curls spiralling in, turning slowly (fast round the Pearl).
		var spin := _time * (2.4 if here else 0.6) * (1.0 if k % 2 == 0 else -1.0)
		for arm in HOLE_ARMS:
			_hole_curl(c, r, spin + TAU * float(arm) / float(HOLE_ARMS) + float(k), k % 2 == 0)
		if lit:
			_draw_target(c, r, pulse)
		if here:
			var grow := fmod(_time * 1.3, 1.0)
			_ring(c, r + 0.2 + grow * 1.3, 0.09, Color(HOLE_SUNK_COL, HOLE_SUNK_COL.a * (1.0 - grow)), 0.07, 32)
			_ring(c, r + 0.12, 0.12, Color(HOLE_SUNK_COL, 0.6 + 0.4 * pulse), 0.07, 28)


## The target hole's glow: a thick gold lip, gold rings pulsing out over the
## floor and a soft gold halo over it.
func _draw_target(c: Vector2, r: float, pulse: float) -> void:
	_ring(c, r + 0.12, 0.1, Color(TARGET_GOLD, 0.85 + 0.15 * pulse), 0.075, 32)
	for i in 2:
		var grow := fmod(_time * 0.8 + 0.5 * float(i), 1.0)
		_ring(c, r + 0.3 + grow * 1.8, 0.12, Color(TARGET_GOLD, 0.95 * (1.0 - grow)), 0.074, 32)
	_fx.halo(Vector3(c.x, 0.3, c.y), 2.2, Color(TARGET_GOLD, 0.45 + 0.2 * pulse))


## One cloud curl: a tapering band spiralling from outside the lip in over
## the edge of the opening, ending in a little curled-up tip like the floor's
## scrolls.
func _hole_curl(c: Vector2, r: float, start: float, ccw: bool) -> void:
	var turn := 1.0 if ccw else -1.0
	var steps := 9
	var prev := Vector2.ZERO
	for i in steps + 4:
		var u := float(i) / float(steps)
		var ang := start + turn * u * 2.2
		var rad := r * (1.75 - 0.95 * minf(u, 1.0))
		if i > steps:  # the curled tip
			var v := float(i - steps) / 3.0
			ang = start + turn * (2.2 + v * 2.6)
			rad = r * 0.8 + r * 0.22 * (1.0 - v)
		var p := c + Vector2.from_angle(ang) * rad
		if i > 0:
			var w := 0.17 * (1.0 - 0.6 * minf(float(i) / float(steps + 3), 1.0))
			_strip(prev, p, w + 0.04, HOLE_CURL_DARK, 0.06)
			_strip(prev, p, w, HOLE_CURL, 0.062)
		prev = p


## The bridge's colour: warm gold, flashing red as the lift-off nears.
func _bridge_col(act: int, act_time: float) -> Color:
	if act == DragonBoss.Act.LIFTOFF_WARN:
		var k := act_time / Rules.DRAGON_LIFTOFF_WARN
		return BRIDGE_COL.lerp(Color(1.0, 0.35, 0.2, 0.8), 0.5 + 0.5 * sin(_time * 18.0) * k)
	return BRIDGE_COL


## The back glow: a slow soft pulse while the bridge is up, off otherwise.
func _glow_back(s: Array, act: int, act_time: float) -> void:
	if not bool(s[28]):
		_back_mat.albedo_color.a = 0.0
		return
	var col := _bridge_col(act, act_time)
	if act == DragonBoss.Act.LIFTOFF_WARN:
		# The lift-off Telegraph: her whole back flashes red-hot, faster and
		# stronger as she nears rising, over the new jade scales.
		var k := clampf(act_time / Rules.DRAGON_LIFTOFF_WARN, 0.0, 1.0)
		_back_mat.albedo_color = Color(LIFT_COL, 0.12 + 0.4 * k * (0.5 + 0.5 * sin(_time * (10.0 + 14.0 * k))))
		return
	_back_mat.albedo_color = Color(col, 0.06 + 0.04 * sin(_time * 3.0))


## Its body lying across the void: a flat, lit walkway the width of the
## bridge under it, glowing as the lift-off nears.
func _draw_bridge(s: Array, pts: Array[Vector3], head: Vector3, act: int, act_time: float) -> void:
	if not bool(s[28]) or pts.is_empty():
		return
	var col := _bridge_col(act, act_time)
	var edge := 0.05
	if act == DragonBoss.Act.LIFTOFF_WARN:
		# Lifting off: the edges thicken and flash, and dust shakes off her sides.
		var k := clampf(act_time / Rules.DRAGON_LIFTOFF_WARN, 0.0, 1.0)
		edge = 0.07 + 0.13 * k
		col.a = 0.9
		if _puff_rng.randf() < get_process_delta_time() * (6.0 + 18.0 * k):
			var p := pts[_puff_rng.randi() % pts.size()]
			var side := Vector3(_puff_rng.randf_range(-1, 1), 0, _puff_rng.randf_range(-1, 1)).normalized()
			_fx.puff(Vector3(p.x, 0.5, p.z) + side * 0.9, side * 2.0 + Vector3(0, 1.5, 0), 0.4, 0.5, Color(DUST_COL, 0.85))
	var prev := Vector2(head.x, head.z)
	for p in pts:
		var q := Vector2(p.x, p.z)
		# Two thin edge lines, not a full-width strip, so her jade back and gold spine show.
		var dd := (q - prev).normalized() if q.distance_to(prev) > 0.001 else Vector2.RIGHT
		var nn := Vector2(-dd.y, dd.x) * (Rules.DRAGON_BRIDGE_WIDTH * 0.5)
		_strip(prev + nn, q + nn, edge, col, 0.4)
		_strip(prev - nn, q - nn, edge, col, 0.4)
		prev = q


## The lane Telegraph, dive and Streak alike: the shader strip (gold for a
## dive, orange-red for one that will end in a crash, crimson for the
## Streak) filling up toward the hit as it nears, its chevrons racing the way
## she will come, a dark outline so it reads on the pale cloud. A dive's end
## gets a closing target; the Streak's lane flashes once it stops sliding.
func _draw_lane(s: Array, act: int, act_time: float) -> void:
	var dash := act == DragonBoss.Act.DASH_WINDUP or act == DragonBoss.Act.DASH
	if act != DragonBoss.Act.DIVE_WINDUP and act != DragonBoss.Act.DIVE and not dash:
		_lane_mi.visible = false
		return
	var l: PackedFloat32Array = s[19]
	var from := Vector2(l[0], l[1])
	var to := Vector2(l[2], l[3])
	var half := l[4]
	var crash := l[5] > 0.5
	var windup := act == DragonBoss.Act.DIVE_WINDUP or act == DragonBoss.Act.DASH_WINDUP
	var act_len := maxf(float(s[10]), 0.01)
	var near := clampf(act_time / act_len, 0.0, 1.0) if windup else 1.0
	var col := DASH_COL if dash else (CRASH_COL if crash else LANE_COL)
	var length := from.distance_to(to)
	if length < 0.1:
		_lane_mi.visible = false
		return
	var d := (to - from) / length
	var side := Vector2(-d.y, d.x) * (half + LANE_PAD)
	_lane_mi.visible = true
	_lane_im.clear_surfaces()
	_lane_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.075
	var c := [Vector3(from.x + side.x, y, from.y + side.y), Vector3(from.x - side.x, y, from.y - side.y),
		Vector3(to.x - side.x, y, to.y - side.y), Vector3(to.x + side.x, y, to.y + side.y)]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for q: int in [0, 1, 2, 0, 2, 3]:
		_lane_im.surface_set_uv(uv[q])
		_lane_im.surface_add_vertex(c[q])
	_lane_im.surface_end()
	var lock := 0.0
	if act == DragonBoss.Act.DASH_WINDUP:
		lock = 1.0 if act_len - act_time <= Rules.DRAGON_DASH_SET else 0.0
	_lane_sh.set_shader_parameter("tint", Color(col, 1.0))
	_lane_sh.set_shader_parameter("ink", DASH_INK if dash else DIVE_INK)
	_lane_sh.set_shader_parameter("near", near)
	_lane_sh.set_shader_parameter("len_m", length)
	_lane_sh.set_shader_parameter("half_m", half)
	_lane_sh.set_shader_parameter("pad_m", LANE_PAD)
	_lane_sh.set_shader_parameter("lock", lock)
	_lane_sh.set_shader_parameter("live", 0.0 if windup else 1.0)
	if not dash and windup:
		# Where she lands: a target closing in on the Pearl's spot.
		var r := lerpf(half * 2.4, half * 1.05, smoothstep(0.0, 1.0, near))
		var tc := Color(col, 0.6 + 0.35 * absf(sin(_time * (6.0 + 14.0 * near))))
		_ring(to, r + 0.06, 0.12, Color(DIVE_INK, 0.55), 0.08, 36)
		_ring(to, r, 0.09, tc, 0.085, 36)
		for j in 4:
			var dj := Vector2.from_angle(TAU * j / 4.0 + PI * 0.25)
			_strip(to + dj * (r + 0.15), to + dj * (r + 0.75), 0.1, tc, 0.085)


func _draw_tail(s: Array, act: int, act_time: float, delta: float) -> void:
	if act != DragonBoss.Act.TAIL_WINDUP and act != DragonBoss.Act.TAIL:
		# The gust's hand-off to the Cloud wave: the cone's wash and its bank of
		# cloud linger, fading, only ahead of the wave's front, so the wave rolls
		# out through them and gathers them up, and the gust's streaks blow on.
		if _gust_out > 0.0 and _gust.size() == 5:
			_gust_out = maxf(0.0, _gust_out - delta)
			var k := _gust_out / GUST_OUT
			var gc := Vector2(_gust[0], _gust[1])
			var front := maxf(_wave_front, 0.0)
			var steps := 18
			if front < _gust[4]:
				for q in steps:
					var d0 := Vector2.from_angle(_gust[2] + _gust[3] * float(q) / steps)
					var d1 := Vector2.from_angle(_gust[2] + _gust[3] * float(q + 1) / steps)
					_quad(gc + d0 * front, gc + d1 * front, gc + d1 * _gust[4], gc + d0 * _gust[4], Color(TAIL_COL, 0.3 * k * k), 0.05)
			var bumps := maxi(8, int(absf(_gust[3]) * _gust[4] / 0.55))
			var rr := _gust[4] - 0.15
			var taken := clampf((rr - front) / 1.2, 0.0, 1.0) if _wave_front > 0.0 else 1.0
			if taken > 0.0:
				for q in bumps:
					var at := gc + Vector2.from_angle(_gust[2] + _gust[3] * (float(q) + 0.5) / float(bumps)) * rr
					var rb := 0.42 + 0.1 * sin(_time * 5.0 + float(q) * 1.7) + 0.25 * (1.0 - k)
					_disc(at, rb, Color(GUST_COL, 0.8 * k * taken), 0.07)
			for m in 6:
				var r := _gust[4] * (0.3 + 0.12 * float(m))
				var a0 := _gust[2] + _gust[3] * (0.45 + 0.08 * float(m % 3) + 0.35 * (1.0 - k))
				_streak(gc, r, a0, a0 + _gust[3] * 0.4, 0.16 * k, Color(GUST_COL, 0.75 * k), 0.08)
		return
	var tl: PackedFloat32Array = s[21]
	var c := Vector2(tl[0], tl[1])
	var from := tl[2]
	var span := tl[3]
	var reach := tl[4]
	var sgn := signf(span) if span != 0.0 else 1.0
	var near := clampf(act_time / maxf(float(s[10]), 0.01), 0.0, 1.0) if act == DragonBoss.Act.TAIL_WINDUP else 1.0
	var done := clampf(act_time / Rules.DRAGON_TAIL_TIME, 0.0, 1.0) if act == DragonBoss.Act.TAIL else 0.0
	_gust = PackedFloat32Array([c.x, c.y, from, span, reach])
	_gust_out = GUST_OUT
	# The hit's area: a warm wash, stronger where the gust has already passed.
	var steps := 24
	for k in steps:
		var a0 := from + span * float(k) / steps
		var a1 := from + span * float(k + 1) / steps
		var col := TAIL_COL
		col.a = 0.24 + 0.3 * near if float(k + 1) / steps > done else 0.5
		_tri3(Vector3(c.x, 0.05, c.y), Vector3(c.x + cos(a0) * reach, 0.05, c.y + sin(a0) * reach),
			Vector3(c.x + cos(a1) * reach, 0.05, c.y + sin(a1) * reach), col)
	if act == DragonBoss.Act.TAIL_WINDUP:
		# Wind winding up inside it: curling streaks that race faster as the hit nears.
		for m in 6:
			var r := reach * (0.25 + 0.13 * float(m))
			var ph := fmod(_time * (0.5 + 1.8 * near) * (1.0 + 0.15 * float(m)) + 0.37 * float(m), 1.0)
			var t0 := clampf(ph * 1.3 - 0.3, 0.0, 1.0)
			var t1 := clampf(ph * 1.3, 0.0, 1.0)
			_streak(c, r, from + span * t0, from + span * t1, 0.22, Color(GUST_COL, 0.4 + 0.5 * near), 0.07)
		if _puff_rng.randf() < delta * 16.0 * near:
			var at := c + Vector2.from_angle(from + span * _puff_rng.randf()) * reach
			_spawn_puff(Vector3(at.x, 0.2, at.y), Vector3(0.0, 0.8, 0.0), 0.75, 0.9)
	else:
		# The gust front: streaks trailing the tail, and cloud thrown off it.
		var ang := from + span * done
		for m in 7:
			var r := reach * (0.2 + 0.12 * float(m))
			var behind := (0.3 + 0.25 * float((m * 5) % 3)) * sgn
			_streak(c, r, ang - behind, ang, 0.2, Color(GUST_COL, 0.85), 0.08)
		for _q in 2:
			var at := c + Vector2.from_angle(ang) * reach * _puff_rng.randf_range(0.55, 1.0)
			var v := Vector2.from_angle(ang + sgn * PI * 0.5) * _puff_rng.randf_range(3.0, 6.0) + Vector2.from_angle(ang) * 1.5
			_spawn_puff(Vector3(at.x, 0.4, at.y), Vector3(v.x, 1.2, v.y), _puff_rng.randf_range(0.9, 1.4), 0.6)
	# Its edge: a bank of billowing cloud, haloed in the warning's colour.
	var bumps := maxi(8, int(absf(span) * reach / 0.55))
	for row in 2:
		var rr := reach - 0.15 - 0.5 * float(row)
		for k in bumps:
			var at := c + Vector2.from_angle(from + span * (float(k) + 0.5 * float(row + 1)) / float(bumps)) * rr
			var rb := (0.42 - 0.12 * float(row)) + 0.1 * sin(_time * 5.0 + float(k) * 1.7 + float(row))
			if row == 0:
				_disc(at, rb + 0.12, Color(TAIL_COL, 0.95), 0.06)
			_disc(at, rb, Color(GUST_COL, 0.7 + 0.25 * near), 0.07 + 0.005 * float(row))
	_strip(c, c + Vector2.from_angle(from) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)
	_strip(c, c + Vector2.from_angle(from + span) * reach, 0.1, Color(TAIL_COL, 0.9), 0.06)


## A wind streak along the arc of radius r round c from angle a0 to a1,
## tapered at both ends.
func _streak(c: Vector2, r: float, a0: float, a1: float, half: float, col: Color, y: float) -> void:
	var n := 8
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var h0 := half * sin(PI * t0)
		var h1 := half * sin(PI * t1)
		var d0 := Vector2.from_angle(lerpf(a0, a1, t0))
		var d1 := Vector2.from_angle(lerpf(a0, a1, t1))
		_quad(c + d0 * (r - h0), c + d1 * (r - h1), c + d1 * (r + h1), c + d0 * (r + h0), col, y)


## A flat filled disc.
func _disc(c: Vector2, r: float, col: Color, y: float, steps := 10) -> void:
	for k in steps:
		var a0 := TAU * float(k) / steps
		var a1 := TAU * float(k + 1) / steps
		_tri3(Vector3(c.x, y, c.y), Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r),
			Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r), col)


## A cloud puff thrown by the gust (or a wave, in its storm colour): it
## grows, drifts, slows and fades, in the effects' pool.
func _spawn_puff(at: Vector3, vel: Vector3, size: float, life: float, col := Color(GUST_COL, 0.85)) -> void:
	_fx.puff(at, vel, size, life, col)


## The base view's dust and splinters make a node apiece: here they go to the pools.
func _puff(at: Vector3, count: int, speed: float) -> void:
	_fx.puff_burst(at, count, speed, Color(DUST_COL, 0.85), 0.55, 0.8)


func _splinters(at: Vector3, count: int) -> void:
	_fx.spark_burst(at, count * 3, 7.0, SPARK_GOLD, 0.3, 0.7, 0.8)


func _draw_fire(ff: PackedFloat32Array) -> void:
	for i in range(0, ff.size() - 2, 3):
		var col := FIRE_COL
		col.a *= clampf(ff[i + 2] / 0.5, 0.0, 1.0)
		_ring(Vector2(ff[i], ff[i + 1]), Rules.DRAGON_FIRE_RADIUS * 0.55, Rules.DRAGON_FIRE_RADIUS * 0.5, col, 0.08)


## The cloud it is about to puff, ringed.
func _draw_puff(s: Array, act: int) -> void:
	var k := int(s[27])
	var sea := hazard as CloudSea
	if act != DragonBoss.Act.PUFF_WINDUP or k <= 0 or sea == null:
		return
	_ring(sea.cloud_center(k), sea.cloud_radius(k), 0.2 + 0.1 * sin(_time * 10.0), PUFF_COL, 0.08)


## The Streak's mark: a crimson crosshair closing in round the fighter she
## marked (dark-edged so it reads on the cloud), four pointers sweeping in,
## and a faint fill, while she locks on and between her passes.
func _draw_lock(mark: int, act: int, act_time: float, act_len: float) -> void:
	if mark < 0 or not fighters_at.has(mark):
		return
	var at := fighters_at[mark] as Vector3
	var c := Vector2(at.x, at.z)
	var k := clampf(act_time / maxf(act_len, 0.01), 0.0, 1.0) if act == DragonBoss.Act.DASH_LOCK else 1.0
	var r := lerpf(3.0, 1.1, smoothstep(0.0, 1.0, k))
	var col := DASH_COL
	col.a = 0.6 + 0.35 * absf(sin(_time * (8.0 + 10.0 * k)))
	_disc(c, r, Color(DASH_COL, 0.12 + 0.1 * k), 0.11, 28)
	_ring(c, r + 0.05, 0.14, Color(DASH_INK, 0.6), 0.115, 36)
	_ring(c, r, 0.1, col, 0.12, 36)
	_ring(c, r * 0.45, 0.05, Color(col, col.a * 0.7), 0.12, 24)
	var spin := _time * 1.5
	for j in 4:
		var d := Vector2.from_angle(spin + TAU * j / 4.0)
		var n := Vector2(-d.y, d.x)
		var tip := c + d * (r + 0.12)
		var back := c + d * (r + 0.9)
		_quad(tip, back + n * 0.32, back + n * 0.08, tip, Color(DASH_INK, 0.6), 0.118)
		_quad(tip, back - n * 0.08, back - n * 0.32, tip, Color(DASH_INK, 0.6), 0.118)
		_quad(tip, back + n * 0.24, back - n * 0.24, tip, col, 0.12)


## The Cloud waves: each a surging wall of storm cloud along its arc front,
## only over the main floor where it strikes: rows of lit cloud billows (the
## effects' pool), dark slate at the foot, lavender grey up the face, piled
## higher behind the front (its leading edge stays on the sim's front, so a
## Dodge times true), each billow churning up and over as it rolls; a dark
## shadow band on the floor ahead, a churned wake behind, lightning
## flickering in the crest and storm spray thrown off it. Born small, it
## swells to full over WAVE_GROW s, unfurling along the front from her
## tail's side of the sweep (WAVE_UNFURL).
func _draw_waves(wf: PackedFloat32Array, delta: float) -> void:
	_wave_front = -1.0
	# Where her tail tip finished the sweep: the wave starts from that side.
	var tip := _gust[2] + _gust[3] if _gust.size() == 5 else INF
	for i in range(0, wf.size() - 5, 6):
		var r := wf[i + 4]
		if r < Rules.DRAGON_WAVE_START:
			continue
		var age := (r - Rules.DRAGON_WAVE_START) / Rules.DRAGON_WAVE_SPEED
		if _wave_front < 0.0 or r < _wave_front:
			_wave_front = r
		var c := Vector2(wf[i], wf[i + 1])
		var mid := Vector2(wf[i + 2], wf[i + 3]).angle()
		var span := 2.0 * Rules.DRAGON_WAVE_HALF_ARC
		var tip_a := tip if tip != INF else mid
		_wave_wake(c, mid, r, smoothstep(0.0, WAVE_GROW + WAVE_UNFURL, age), float(i))
		var n := maxi(2, ceili(span * r / BILLOW_STEP))
		for k in n:
			var a0 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * k / n
			var a1 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * (k + 1) / n
			var p0 := c + Vector2.from_angle(a0) * r
			var p1 := c + Vector2.from_angle(a1) * r
			if p0.length() > floor_radius + 0.3 or p1.length() > floor_radius + 0.3:
				continue
			var am := (a0 + a1) * 0.5
			var g := clampf((age - absf(angle_difference(tip_a, am)) / span * WAVE_UNFURL) / WAVE_GROW, 0.0, 1.0)
			# Its shadow on the floor ahead: dark right at the front, fading out.
			var sh := 0.18 + 0.32 * g
			var q0 := c + Vector2.from_angle(a0) * (r + 0.35)
			var q1 := c + Vector2.from_angle(a1) * (r + 0.35)
			var dark := Color(WAVE_FOOT, sh)
			var clear := Color(WAVE_FOOT, 0.0)
			var w0 := Vector3(p0.x, 0.045, p0.y)
			var w1 := Vector3(q1.x, 0.045, q1.y)
			_gvert(w0, dark)
			_gvert(Vector3(p1.x, 0.045, p1.y), dark)
			_gvert(w1, clear)
			_gvert(w0, dark)
			_gvert(w1, clear)
			_gvert(Vector3(q0.x, 0.045, q0.y), clear)
			if g <= 0.0:
				continue
			var pop := _back_out(g)
			var out := Vector2.from_angle(am)
			var out3 := Vector3(out.x, 0, out.y)
			var side3 := Vector3(-out.y, 0, out.x)
			var seed_k := float(k) * 1.7 + float(i) * 3.1
			# Rows from the front back: the foot at the front, piling up behind.
			for row in 4:
				var ph := _time * (2.2 + 0.3 * float(row)) + seed_k * (1.0 + 0.21 * float(row))
				var churn := sin(ph)
				var back := BILLOW_BACK[row]
				var vary := 0.75 + 0.5 * absf(fmod(sin(seed_k * 7.31 + float(row) * 3.7) * 437.58, 1.0))
				var rad := BILLOW_RAD[row] * (1.0 + 0.12 * churn) * vary
				var hgt := BILLOW_HGT[row] * WAVE_TALL / 1.4
				var col := _billow_cols[row]
				# Each billow rolls up the face and over: forward and up, then back down.
				var roll := 0.12 * churn * float(row)
				var jitter := side3 * 0.18 * sin(seed_k * 2.3 + float(row))
				var at := Vector3(c.x, 0.0, c.y) + out3 * (r - BILLOW_R * 0.6 - back * pop + roll) + jitter
				at.y = hgt * lerpf(0.15, 1.0, pop) + 0.1 * cos(ph)
				var sz := rad * BILLOW_R / 0.62 * lerpf(0.3, 1.0, pop)
				_fx.billow(at, Vector3(sz * 1.25, sz * 0.95, sz * 1.1), col.darkened(0.08 * (0.5 + 0.5 * churn)))
			# Lightning now and then, flickering through the crest.
			var flick := fmod(sin(seed_k * 12.9898 + floorf(_time * 7.0) * 78.233) * 43758.5453, 1.0)
			if absf(flick) > 0.93 and pop > 0.6:
				var top := Vector3(c.x, 0.0, c.y) + out3 * (r - 0.5) + Vector3(0, WAVE_TALL * 1.15, 0)
				_fx.arc(top, top - out3 * 0.4 + side3 * 0.5 - Vector3(0, WAVE_TALL * 0.8, 0), STORM_BOLT, 0.09, 5, 0.25, k + i * 100)
				_fx.halo(top - Vector3(0, 0.4, 0), 1.6, Color(STORM_BOLT, 0.5))
			# Storm spray thrown off the crest, left behind as it rolls on.
			if _puff_rng.randf() < delta * 2.0 * pop:
				var top := Vector3(c.x, 0.0, c.y) + out3 * (r - 0.3) + Vector3(0, WAVE_TALL, 0)
				_spawn_puff(top + side3 * _puff_rng.randf_range(-0.5, 0.5), out3 * _puff_rng.randf_range(2.0, 4.5) + Vector3(0, _puff_rng.randf_range(0.8, 1.8), 0),
					_puff_rng.randf_range(0.3, 0.5), 0.55, STORM_SPRAY)


## A wave's churned wake on the floor: a band WAVE_WAKE m deep behind its
## front, fading from the front back, with broken foam lines drifting in it.
func _wave_wake(c: Vector2, mid: float, r: float, grow: float, seed_k: float) -> void:
	var r0 := maxf(Rules.DRAGON_WAVE_START * 0.6, r - WAVE_WAKE * lerpf(0.4, 1.0, grow))
	if r - r0 < 0.2:
		return
	var span := 2.0 * Rules.DRAGON_WAVE_HALF_ARC
	var n := maxi(4, ceili(span * r / 0.9))
	var front := Color(WAKE_COL, 0.4 * grow)
	var back := Color(WAKE_COL, 0.0)
	for k in n:
		var a0 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * k / n
		var a1 := mid - Rules.DRAGON_WAVE_HALF_ARC + span * (k + 1) / n
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		if (c + d0 * r).length() > floor_radius + 0.3 or (c + d1 * r).length() > floor_radius + 0.3:
			continue
		var y := 0.045
		var vb0 := Vector3(c.x + d0.x * r0, y, c.y + d0.y * r0)
		var vb1 := Vector3(c.x + d1.x * r0, y, c.y + d1.y * r0)
		var vf0 := Vector3(c.x + d0.x * r, y, c.y + d0.y * r)
		var vf1 := Vector3(c.x + d1.x * r, y, c.y + d1.y * r)
		_gvert(vb0, back)
		_gvert(vb1, back)
		_gvert(vf1, front)
		_gvert(vb0, back)
		_gvert(vf1, front)
		_gvert(vf0, front)
		# Broken foam lines, drifting along the front as they fall behind.
		for row in 2:
			var rr := r - (0.7 + 1.1 * float(row)) * lerpf(0.4, 1.0, grow)
			if rr <= r0:
				continue
			var gap := fmod(float(k) * 0.37 + _time * (0.6 + 0.3 * float(row)) + seed_k * 0.11, 1.0)
			if gap < 0.45:
				continue
			var fa := lerpf(a0, a1, 0.15)
			var fb := lerpf(a0, a1, 0.85)
			_streak(c, rr, fa, fb, 0.07 + 0.03 * float(row), Color(STORM_MID, (0.55 - 0.18 * float(row)) * grow), 0.05)


## 0 to 1 with a little overshoot: a swell that bulges past full and settles.
static func _back_out(x: float) -> float:
	var s := 1.6
	var u := x - 1.0
	return 1.0 + u * u * ((s + 1.0) * u + s)


## The Streak's speed blur: tapered crimson-white streaks along and behind
## her body, the length of her speed, and a soft wake down the lane.
func _draw_blur(head: Vector3) -> void:
	if _blur < 0.02 or _segs.is_empty():
		return
	var tail := _segs[-1].global_position
	var along := Vector2(head.x - tail.x, head.z - tail.z)
	if along.length() < 0.5:
		return
	var dir := along.normalized()
	var side := Vector2(-dir.y, dir.x)
	var h := maxf(0.12, head.y * 0.5)
	var t2 := Vector2(tail.x, tail.z)
	# The wake: a soft jade afterimage of her body trailing her tail down the lane.
	var wake_len := 8.0 * _blur
	for j in 6:
		var u0 := float(j) / 6.0
		var u1 := float(j + 1) / 6.0
		_strip(t2 - dir * wake_len * u0, t2 - dir * wake_len * u1, 0.75 * (1.0 - 0.6 * u0),
			Color(JADE, 0.4 * _blur * (1.0 - u0)), 0.08)
	# Speed lines: from beside her along her length to well past her tail.
	for m in 8:
		var o := (float(m) - 3.5) / 3.5
		var start := Vector2(head.x, head.z) - dir * (1.5 + 2.5 * absf(o) + 1.2 * float(m % 3)) + side * o * 1.9
		var length := (along.length() + 6.0 - 3.0 * absf(o)) * _blur
		var col := Color(1.0, 0.97, 0.9) if m % 2 == 0 else DASH_COL
		for j in 6:
			var u0 := float(j) / 6.0
			var u1 := float(j + 1) / 6.0
			_strip(start - dir * length * u0, start - dir * length * u1, 0.13 * (1.0 - 0.75 * u0),
				Color(col, 0.85 * _blur * (1.0 - u0 * u0)), h + 0.05 * float(m % 2))


## The Cloud wave's release: a gust of spray where it is born, and a stream
## of it flung from her tail tip into the new front.
func _wave_spray(c: Vector2, dir: Vector2) -> void:
	var start := c + dir.normalized() * Rules.DRAGON_WAVE_START
	for _j in 12:
		var a := dir.angle() + _puff_rng.randf_range(-Rules.DRAGON_WAVE_HALF_ARC, Rules.DRAGON_WAVE_HALF_ARC)
		var p := c + Vector2.from_angle(a) * Rules.DRAGON_WAVE_START * _puff_rng.randf_range(0.8, 1.3)
		var v := Vector2.from_angle(a) * _puff_rng.randf_range(4.0, 8.0)
		_spawn_puff(Vector3(p.x, 0.4, p.y), Vector3(v.x, _puff_rng.randf_range(1.5, 3.0), v.y), _puff_rng.randf_range(0.6, 1.0), 0.7, STORM_SPRAY)
	if _segs.is_empty():
		return
	var tip := _segs[-1].global_position
	var to := Vector3(start.x, 0.5, start.y)
	for j in 8:
		var v := (to - tip).normalized() * _puff_rng.randf_range(3.0, 6.0) + Vector3(0, 1.0, 0)
		_spawn_puff(tip.lerp(to, float(j) / 7.0), v, _puff_rng.randf_range(0.45, 0.75), 0.55, STORM_SPRAY)


func set_fighters(at: Dictionary) -> void:
	fighters_at = at


# --- Events ------------------------------------------------------------------------

## Its own sound if made yet, else an older one.
## Her own files' levels (dB) and pitch spread (each play a little apart).
const CUE_DB := {"dragon_crash": 1.0, "dragon_bolt": -2.0, "dragon_laugh": -1.0}
const CUE_PITCH := {"dragon_pearl_hit": 0.04, "dragon_dive": 0.03, "dragon_bolt": 0.03, "dragon_imp_orb": 0.04,
	"dragon_imp_knocked": 0.05, "dragon_imp_return": 0.05, "dragon_dash": 0.02,
	"dragon_hit": 0.05, "dragon_hit_imp": 0.05, "dragon_bolt_back": 0.03, "dragon_imp_orb_back": 0.04}


func _cue(sound: String, fallback: String, volume_db := 0.0, pitch := 1.0, from := 0.0) -> void:
	if sfx != null and sfx.has(sound):
		# Her own file at its own pitch (the pitch argument is the stand-in's), a
		# touch of spread on the ones that repeat, and its own level.
		var spread := float(CUE_PITCH.get(sound, 0.0))
		sfx.play(sound, float(CUE_DB.get(sound, 0.0)), 1.0 + _rng.randf_range(-spread, spread), from)
	elif fallback != "":
		_play(fallback, volume_db, pitch)


func on_event(ev: Dictionary) -> void:
	var at := Vector3(float(ev.get("x", 0.0)), 0.3, float(ev.get("z", 0.0)))
	match String(ev["t"]):
		"win":
			if _defeat_t >= 0.0:
				_won_by = int(ev.get("id", -1))
				_defeat_aim(_won_by)
		"boss_hit":
			_last_by = int(ev.get("by", -1))
			if _defeat_t >= 0.0 and _won_by < 0:
				_defeat_aim(_last_by)  # (the killing blow's event comes after her defeat's)
			_flash = 1.0 if bool(ev.get("stun", false)) else 0.35
			var hp := _head.global_position + Vector3(0, 0.6, 0) if _head != null else at
			if bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.9)
				var dmg := float(ev.get("dmg", 0.0))
				_shake = maxf(_shake, clampf(dmg / 60.0, 0.06, 0.3))
				# A full-damage hit on the opening: a gold burst, a shock ring, a beat of freeze.
				var big := clampf(dmg / 40.0, 0.5, 1.6)
				_fx.spark_burst(hp, int(14 * big), 9.0, SPARK_GOLD, 0.45, 0.45)
				_fx.spark_burst(hp, int(6 * big), 6.0, SPARK_HOT, 0.6, 0.3)
				_fx.flash(hp, 3.0 * big, Color(1.0, 0.95, 0.8, 0.9))
				_fx.shock(Vector3(hp.x, 0.5, hp.z), 0.6, 2.6 * big, 0.35, 0.22, Color(SPARK_GOLD, 0.9))
				_fx.puff_burst(Vector3(hp.x, 0.6, hp.z), 6, 3.5, Color(DUST_COL, 0.8), 0.45, 0.5)
				_fx.puff_burst(hp, 5, 2.5, Color(0.97, 0.97, 1.0, 0.9), 0.55, 0.6)
				_flinch_from(int(ev.get("by", -1)), clampf(dmg / 30.0, 0.6, 1.4))
				_hold(STOP_STUN_HIT)
			else:
				_play("brace", -6.0, 1.1)
				# Barely a scratch: a few dull glints off her scales.
				var gp := _head.global_position + Vector3(0, 0.5, 0) if _head != null else Vector3(at.x, 1.0, at.z)
				_fx.spark_burst(gp, 5, 4.0, Color(0.85, 0.9, 0.85, 0.8), 0.25, 0.25)
				# A small, offended flinch and a puff of cloud off her scales.
				_fx.puff_burst(gp, 3, 1.8, Color(0.97, 0.97, 1.0, 0.8), 0.4, 0.5)
				_flinch_from(int(ev.get("by", -1)), 0.35)
		"dragon_pearl_hit":
			# One file, a little random pitch so a rally never sounds the same.
			_cue("dragon_pearl_hit", "pingpong_pok", -2.0, _rng.randf_range(0.96, 1.04))
			# A chime of light off the Pearl.
			var pp := _pearl.global_position
			_fx.spark_burst(pp, 8, 6.0, Color(PEARL_GLOW, 0.95), 0.3, 0.35)
			_fx.shock(Vector3(pp.x, 0.12, pp.z), 0.2, 1.4, 0.3, 0.1, Color(PEARL_GLOW, 0.8))
		"dragon_dive_windup":
			# Its bloom lands as the dive starts: a shorter Telegraph starts it part-way in.
			var w := float(ev.get("w", Rules.DRAGON_DIVE_WARN))
			_cue("dragon_dive_windup", "swing_charge", -6.0, 0.5, maxf(0.0, 1.5 - w))
		"dragon_dive":
			_cue("dragon_dive", "intro_rush_short", -3.0, 1.0)
			_shake = maxf(_shake, 0.1)
			if _head != null:
				_fx.puff_burst(_head.global_position, 8, 4.0, Color(DUST_COL, 0.7), 0.5, 0.5)
		"dragon_pearl_sunk":
			_cue("dragon_pearl_sunk", "pingpong_pok", -1.0, 0.55)
			# Sunk: a fountain of pink and gold light up out of the hole, rings out over the floor.
			var hole := Vector3(at.x, 0.15, at.z)
			for _q in 18:
				var v := Vector3(_puff_rng.randf_range(-1.5, 1.5), _puff_rng.randf_range(6.0, 10.0), _puff_rng.randf_range(-1.5, 1.5))
				_fx.spark(hole, v, _puff_rng.randf_range(0.3, 0.55), _puff_rng.randf_range(0.6, 1.0), SUNK_COL if _q % 2 == 0 else SPARK_GOLD, 14.0)
			_fx.shock(hole, 0.3, 3.2, 0.55, 0.2, Color(SUNK_COL, 0.9))
			_fx.shock(hole, 0.2, 2.0, 0.4, 0.12, Color(SPARK_GOLD, 0.9))
			_fx.puff_burst(hole, 8, 2.0, Color(DUST_COL, 0.8), 0.45, 0.7)
		"dragon_crash":
			_cue("dragon_crash", "impact_thud", 2.0, 0.6)
			_shake = maxf(_shake, 0.55)
			# She slams down as a bridge: shock rings out from her head, a cloud
			# burst down her whole length, sparks off her scales, a beat of freeze.
			var ground := Vector3(at.x, 0.12, at.z)
			_fx.shock(ground, 0.8, 7.5, 0.7, 0.4, SHOCK_COL)
			_fx.shock(ground, 0.5, 4.5, 0.45, 0.25, Color(SPARK_GOLD, 0.9))
			_fx.puff_burst(Vector3(at.x, 0.4, at.z), 22, 6.5, Color(DUST_COL, 0.9), 0.8, 0.9)
			_fx.spark_burst(Vector3(at.x, 0.8, at.z), 22, 11.0, SPARK_GOLD, 0.4, 0.55)
			for seg in _segs:
				var sp := seg.global_position
				for side: float in [-1.0, 1.0]:
					var v := Vector3(_puff_rng.randf_range(-1.0, 1.0) * 3.0 + side * 2.0, _puff_rng.randf_range(0.8, 2.0), _puff_rng.randf_range(-1.0, 1.0) * 3.0 - side * 2.0)
					_fx.puff(Vector3(sp.x, 0.3, sp.z), v, _puff_rng.randf_range(0.6, 0.95), 0.8, Color(DUST_COL, 0.85))
			_hold(STOP_CRASH)
		"dragon_liftoff":
			_cue("dragon_liftoff", "twist_gong", -6.0, 1.4)
		"dragon_rise":
			_cue("dragon_rise", "", 0.0, 1.0)
			_puff(at, 12, 3.0)
			_fx.shock(Vector3(at.x, 0.12, at.z), 0.5, 4.0, 0.5, 0.2, Color(DUST_COL, 0.8))
			# She shakes the cloud off her whole length as she launches.
			for seg in _segs:
				for _q in 2:
					var v := Vector3(_puff_rng.randf_range(-3.0, 3.0), _puff_rng.randf_range(2.0, 4.0), _puff_rng.randf_range(-3.0, 3.0))
					_spawn_puff(seg.global_position + Vector3(0, 0.3, 0), v, _puff_rng.randf_range(0.5, 0.85), 0.75)
		"dragon_whisker_break":
			_cue("dragon_whisker_break", "smash_whistle", -2.0, 1.4)
			_shake = maxf(_shake, 0.3)
			# A Part breaks: a hot snap of sparks and gold at its root, a ring, a beat
			# of freeze, her head jerking away and the whisker spinning off.
			var wk := clampi(int(ev.get("k", 0)), 0, 1)
			var wp := _whisker_root(wk)
			_snap_whisker(wk)
			_fx.spark_burst(wp, 26, 12.0, SPARK_GOLD, 0.4, 0.65, 0.8)
			_fx.spark_burst(wp, 10, 7.0, SPARK_HOT, 0.6, 0.35)
			_fx.flash(wp, 4.0, Color(1.0, 0.92, 0.6, 0.95))
			_fx.shock(Vector3(wp.x, 0.5, wp.z), 0.5, 3.5, 0.4, 0.28, Color(SPARK_HOT, 0.9))
			_hold(STOP_WHISKER)
		"dragon_bolt":
			_cue("dragon_bolt", "pingpong_pok", -4.0, _rng.randf_range(0.97, 1.03))
			# The launch: a magenta flash where they leave her.
			var bp := Vector3(at.x, 0.7, at.z)
			_fx.spark_burst(bp, 12, 7.0, BOLT_GLOW, 0.4, 0.35, 0.2)
			_fx.flash(bp, 2.6, Color(BOLT_GLOW, 0.9))
			_fx.shock(Vector3(at.x, 0.1, at.z), 0.3, 2.0, 0.3, 0.12, Color(BOLT_GLOW, 0.8))
		"dragon_bolt_back":
			_cue("dragon_bolt_back", "parry", -2.0, 1.2)
			var kp := Vector3(at.x, 0.7, at.z)
			_fx.spark_burst(kp, 14, 8.0, BACK_GLOW, 0.4, 0.4, 0.3)
			_fx.flash(kp, 2.4, Color(BACK_GLOW, 0.9))
		"dragon_tail_sweep":
			_cue("dragon_tail_sweep", "intro_rush_short", -3.0, 0.7)
		"dragon_tail_windup":
			_cue("dragon_tail_windup", "swing_charge", -10.0, 0.6, maxf(0.0, Rules.DRAGON_TAIL_WARN - float(ev.get("w", Rules.DRAGON_TAIL_WARN))))
		"dragon_wave":
			_cue("dragon_wave", "intro_rush_short", -4.0, 0.55)
			_shake = maxf(_shake, 0.15)
			_wave_spray(Vector2(float(ev.get("x", 0.0)), float(ev.get("z", 0.0))),
				Vector2(float(ev.get("dx", 0.0)), float(ev.get("dz", 1.0))))
		"dragon_lock":
			# The sound's peak lands as her mark closes: a shorter Telegraph starts it part-way in.
			var lw := float(ev.get("w", Rules.DRAGON_LOCK_WARN))
			_cue("dragon_lock", "swing_charge", -6.0, 1.6, maxf(0.0, Rules.DRAGON_LOCK_WARN - lw))
		"dragon_dash_windup":
			_cue("dragon_dash_windup", "swing_charge", -8.0, 1.1)
		"dragon_dash":
			_cue("dragon_dash", "intro_rush_short", -2.0, 1.25)
			_shake = maxf(_shake, 0.12)
		"dragon_hit":
			var what := String(ev.get("w", ""))
			var fp := Vector3(at.x, 0.8, at.z)
			if what == "imp_orb":
				_cue("dragon_hit_imp", "hit_full", -5.0, 1.3)
				_shake = maxf(_shake, 0.12)
				_fx.spark_burst(fp, 12, 7.0, ORB_GLOW, 0.4, 0.4)
				for q in 4:
					var d := Vector3(_puff_rng.randf_range(-1, 1), _puff_rng.randf_range(-0.4, 0.8), _puff_rng.randf_range(-1, 1)).normalized()
					_zaps.append([fp, fp + d * 1.4, 0.18, q])
			else:
				_cue("dragon_hit", "hit_full", 0.0, 0.8)
				_shake = maxf(_shake, 0.25)
				# Her hit on a fighter, in the colour of the move that landed it.
				var hc := {"wave": STORM_MID, "dash": DASH_COL, "bolt": BOLT_GLOW, "fire": FIRE_COL}.get(what, SPARK_GOLD) as Color
				_fx.spark_burst(fp, 14, 9.0, Color(hc, 0.95), 0.45, 0.4)
				_fx.flash(fp, 2.2, Color(1.0, 0.97, 0.9, 0.85))
				_fx.shock(Vector3(at.x, 0.12, at.z), 0.3, 2.4, 0.35, 0.16, Color(hc, 0.85))
				if what == "wave" or what == "tail":
					_fx.puff_burst(Vector3(at.x, 0.5, at.z), 6, 3.0, STORM_SPRAY if what == "wave" else Color(DUST_COL, 0.8), 0.5, 0.6)
		"dragon_imp_windup":
			var iw := float(ev.get("w", Rules.DRAGON_IMP_WARN))
			_cue("dragon_imp_windup", "swing_charge", -12.0, 1.8, maxf(0.0, Rules.DRAGON_IMP_WARN - iw))
			_imp_aim[int(ev.get("i", -1))] = int(ev.get("to", -1))
		"dragon_imp_orb":
			_cue("dragon_imp_orb", "pingpong_pok", -6.0, _rng.randf_range(1.35, 1.5))
			# The throw: a crack of lightning off the imp.
			var ip := Vector3(at.x, 1.4, at.z)
			_fx.spark_burst(ip, 12, 7.0, ORB_ARC, 0.35, 0.35)
			_fx.flash(ip, 2.6, Color(ORB_GLOW, 0.9))
			for q in 3:
				var d := Vector3(_puff_rng.randf_range(-1, 1), _puff_rng.randf_range(-0.2, 1.0), _puff_rng.randf_range(-1, 1)).normalized()
				_zaps.append([ip, ip + d * 1.6, 0.15, q + 10])
			_imp_aim.erase(int(ev.get("i", -1)))
		"dragon_imp_orb_back":
			_cue("dragon_imp_orb_back", "parry", -4.0, 1.4)
			var ob := Vector3(at.x, 0.65, at.z)
			_fx.spark_burst(ob, 12, 7.0, BACK_GLOW, 0.35, 0.35)
			_fx.flash(ob, 2.2, Color(BACK_GLOW, 0.9))
		"dragon_imp_knocked":
			_cue("dragon_imp_knocked", "smash_twinkle", -4.0, 1.6)
			_puff(at + Vector3(0, 0.5, 0), 8, 2.5)
		"dragon_imp_return":
			_cue("dragon_imp_return", "smash_twinkle", -10.0, 2.0)
			_puff(at + Vector3(0, 0.5, 0), 6, 1.5)
		"dragon_laugh":
			_laughing = _anim.get_animation("Laugh").length if _anim != null and _anim.has_animation("Laugh") else 1.0
			_cue("dragon_laugh", "smash_twinkle", -6.0, 1.3)
		"dragon_pearl_glitch":
			_cue("dragon_pearl_glitch", "", 0.0, 1.0)
		"dragon_grab":
			_cue("dragon_grab", "pingpong_pok", -4.0, 0.8)
		"dragon_puff_windup":
			_cue("dragon_puff_windup", "swing_charge", -8.0, 1.3, maxf(0.0, Rules.DRAGON_PUFF_WARN - float(ev.get("w", Rules.DRAGON_PUFF_WARN))))
		"dragon_puff":
			_cue("dragon_puff", "intro_rush_short", -4.0, 1.4)
			_puff(at, 16, 5.0)
		"dragon_pearl_rejected":
			_cue("dragon_pearl_rejected", "pingpong_pok", -2.0, 1.3)
			_puff(at, 6, 2.0)
		"dragon_rage":
			_cue("dragon_rage", "twist_gong", 0.0, 0.8)
			_sky_flash = 1.0  # (the roar opens on its own thunder crack)
			_shake = maxf(_shake, 0.5)
			if _head != null:
				var rp := _head.global_position
				_fx.shock(Vector3(rp.x, 0.15, rp.z), 1.0, 9.0, 0.8, 0.35, Color(FIRE_COL, 0.85))
				_fx.spark_burst(rp, 24, 10.0, Color(FIRE_COL, 0.95), 0.5, 0.6)
		"dragon_defeated":
			_cue("dragon_defeated", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.6)
			# Defeated: rings of light out over the floor, a burst of gold and
			# jade, her head snapping back.
			var dp := _head.global_position if _head != null else at
			_fx.shock(Vector3(dp.x, 0.15, dp.z), 1.0, 10.0, 1.0, 0.45, Color(SPARK_GOLD, 0.9))
			_fx.shock(Vector3(dp.x, 0.15, dp.z), 0.6, 6.0, 0.7, 0.3, Color(DEFEAT_COL, 0.9))
			_fx.spark_burst(dp, 40, 13.0, SPARK_GOLD, 0.5, 0.9, 0.9)
			_fx.spark_burst(dp, 20, 9.0, DEFEAT_COL, 0.5, 0.8, 0.9)
			_fx.flash(dp, 3.5, Color(1.0, 0.97, 0.85, 0.95), 0.3)
			_puff(at, 12, 3.5)
			# Then she coils, her Pearl bursts and she comes apart (_defeat_pose).
			if _defeat_t < 0.0:
				var pts: Array[Vector3] = []
				for seg in _segs:
					pts.append(seg.global_position)
				_start_defeat(dp, pts, bool(ev.get("lying", false)))
			_flinch_from(int(ev.get("by", -1)), 1.4)
			_hold(STOP_DEFEAT)


# --- Thunder imps -------------------------------------------------------------------

const IMP_CLOUD := Color(0.97, 0.98, 1.0)
const IMP_EYE := Color(1.0, 0.86, 0.35)
const IMP_SPARK := Color(1.0, 0.9, 0.45)
const IMP_WARN_COL := Color(1.0, 0.85, 0.3, 0.55)
const ORB_COL := Color(0.32, 0.12, 0.85)
const ORB_BACK_COL := Color(0.0, 0.55, 0.4)
const IMP_SCALE := 1.6  ## the code imp's size (its parts are laid out at 1)


## A Thunder imp from primitives: a puffy white cloud body with a jade tuft,
## two glowing gold eyes and a gold spark above. Its children: 0 the body, 1
## the spark.
func _make_imp() -> Node3D:
	var root := Node3D.new()
	root.top_level = true
	root.scale = Vector3.ONE * IMP_SCALE
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var cloud := ModelKit.mat(IMP_CLOUD)
	cloud.emission_enabled = true
	cloud.emission = Color(0.55, 0.6, 0.7)
	var jade := ModelKit.mat(JADE)
	ModelKit.part(body, ModelKit.sphere(0.42), cloud, Vector3(0, 0.55, 0))
	ModelKit.part(body, ModelKit.sphere(0.28), cloud, Vector3(0.34, 0.47, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.28), cloud, Vector3(-0.34, 0.47, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.3), cloud, Vector3(0, 0.6, -0.24))
	ModelKit.part(body, ModelKit.sphere(0.24), cloud, Vector3(0.12, 0.86, 0.02))
	ModelKit.part(body, ModelKit.sphere(0.2), cloud, Vector3(-0.15, 0.82, -0.05))
	ModelKit.part(body, ModelKit.sphere(0.16), jade, Vector3(0, 0.45, -0.45))
	ModelKit.part(body, ModelKit.sphere(0.1), jade, Vector3(0, 0.38, -0.6))
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = IMP_EYE
	_imp_eyes.append(eye)
	for side: float in [-1.0, 1.0]:
		ModelKit.part(body, ModelKit.sphere(0.09), eye, Vector3(0.15 * side, 0.62, 0.36), Vector3.ZERO,
			Vector3(1.0, 1.5, 0.6))
	var spark := Node3D.new()
	spark.position = Vector3(0, 1.3, 0)
	root.add_child(spark)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = IMP_SPARK
	ModelKit.part(spark, ModelKit.star_mesh(0.22, 0.08), gold, Vector3.ZERO)
	ModelKit.part(spark, ModelKit.box(Vector3(0.05, 0.3, 0.05)), gold, Vector3(0.04, -0.2, 0), Vector3(0, 0, 0.5))
	return root


## Each imp on its cloud: bobbing when perched, trembling and lit up with its
## spark swelling in its Telegraph, tumbling off when knocked, popping back.
func _place_imps(a: Array, b: Array, t: float, s: Array, delta: float) -> void:
	var pb: PackedFloat32Array = b[30]
	var pa: PackedFloat32Array = a[30] if a.size() >= 32 and (a[30] as PackedFloat32Array).size() == pb.size() else pb
	var n := pb.size() / 4
	var cur: PackedFloat32Array = s[30]
	while _imps.size() < n:
		_imps.append(_make_imp())
		_imp_seen.append(DragonBoss.Imp.PERCHED)
		_imp_fall.append(1.0)
	for k in n:
		var st := int(cur[k * 4]) if cur.size() == pb.size() else int(pb[k * 4])
		var at := Vector3(lerpf(pa[k * 4 + 1], pb[k * 4 + 1], t), 0.0, lerpf(pa[k * 4 + 2], pb[k * 4 + 2], t))
		if st != _imp_seen[k]:
			if st == DragonBoss.Imp.OFF or _imp_seen[k] == DragonBoss.Imp.OFF:
				_imp_fall[k] = 0.0
			_imp_seen[k] = st
		_imp_fall[k] += delta
		var imp := _imps[k]
		var body := imp.get_child(0) as Node3D
		var spark := imp.get_child(1) as Node3D
		var out := Vector2(at.x, at.z)
		# Mostly toward the camera (+z), so its eyes read, turned a little inward.
		var face := (Vector2(0, 1) - out.normalized() * 0.5).normalized() if out.length() > 0.5 else Vector2(0, 1)
		imp.rotation = Vector3(0, atan2(face.x, face.y), 0)
		var f := _imp_fall[k]
		if st == DragonBoss.Imp.OFF:
			# Knocked off: tumbles out and down past the cloud.
			imp.visible = f < 1.4
			var away := Vector3(out.normalized().x, 0, out.normalized().y) if out.length() > 0.5 else Vector3.RIGHT
			imp.position = at + away * f * 2.5 + Vector3(0, 1.2 * f - 5.0 * f * f, 0)
			body.rotation = Vector3(f * 9.0, 0, f * 5.0)
			spark.visible = false
			continue
		imp.visible = true
		var pop := clampf(f / 0.35, 0.0, 1.0)
		var bob := 0.12 * sin(_time * 2.6 + float(k) * 1.9)
		var warn := st == DragonBoss.Imp.WINDUP
		var shake := Vector3(sin(_time * 53.0 + k) * 0.05, 0, cos(_time * 47.0 + k) * 0.05) if warn else Vector3.ZERO
		imp.position = at + Vector3(0, bob + (0.25 if warn else 0.0), 0) + shake
		var squash := 1.0 + 0.06 * sin(_time * 5.2 + float(k))
		body.rotation = Vector3.ZERO
		body.scale = Vector3(squash, 2.0 - squash, squash) * (0.2 + 0.8 * pop)
		spark.visible = true
		var swell := 1.0
		if warn:
			var left := cur[k * 4 + 3] if cur.size() == pb.size() else pb[k * 4 + 3]
			swell = 1.0 + 1.6 * clampf(1.0 - left / Rules.DRAGON_IMP_WARN, 0.0, 1.0)
		spark.scale = Vector3.ONE * swell * (0.85 + 0.15 * sin(_time * 21.0 + k)) * pop
		spark.rotation = Vector3(0, _time * 4.0, 0)
		if warn:
			# Charging: its spark glows hotter and lightning crackles down round it, more as it nears.
			var charge := (swell - 1.0) / 1.6
			var sp := spark.global_position
			_fx.halo(sp, 1.0 + 1.8 * charge, Color(IMP_SPARK, 0.55 + 0.4 * charge))
			for q in 1 + int(charge * 3.0):
				var ang := float(q) * 2.4 + floorf(_time * 14.0) * 0.9 + float(k)
				var to := imp.global_position + Vector3(cos(ang) * 0.9, 0.4 + 0.3 * sin(ang * 1.3), sin(ang) * 0.9) * IMP_SCALE
				_fx.arc(sp, to, Color(IMP_SPARK, 0.9), 0.06, 4, 0.18, k * 20 + q)
		_imp_eyes[k].albedo_color = IMP_EYE.lerp(Color.WHITE, 0.7) if warn and fmod(_time * 10.0, 1.0) < 0.5 else IMP_EYE


## A Thunder imp's Telegraph on its cloud: a gold ring closing in under it
## as its throw nears, and a dashed aim line, dark-edged, out to the fighter
## it will throw at, filling in as it nears.
func _draw_imp_warn(imf: PackedFloat32Array) -> void:
	for k in imf.size() / 4:
		if int(imf[k * 4]) != DragonBoss.Imp.WINDUP:
			continue
		var c := Vector2(imf[k * 4 + 1], imf[k * 4 + 2])
		var near := clampf(1.0 - imf[k * 4 + 3] / Rules.DRAGON_IMP_WARN, 0.0, 1.0)
		var col := IMP_WARN_COL
		col.a = 0.65 + 0.3 * sin(_time * 18.0)
		var r := lerpf(2.2, 1.1, near)
		_ring(c, r + 0.04, 0.13, IMP_INK, 0.215, 24)
		_ring(c, r, 0.09, col, 0.22, 24)
		var to_id := int(_imp_aim.get(k, -1))
		if not fighters_at.has(to_id):
			continue
		var at := fighters_at[to_id] as Vector3
		var t := Vector2(at.x, at.z)
		var d := t - c
		if d.length() < 1.5:
			continue
		var dir := d.normalized()
		var from := c + dir * (r + 0.3)
		var length := from.distance_to(t) - 0.6
		var dash := 0.7
		var move := fmod(_time * 3.0, 1.0) * dash * 2.0
		var x := -move
		while x < length:
			var x0 := maxf(x, 0.0)
			var x1 := minf(x + dash, length)
			if x1 > x0 and x0 / maxf(length, 0.01) <= near + 0.15:
				_strip(from + dir * x0, from + dir * x1, 0.17, IMP_INK, 0.21)
				_strip(from + dir * x0, from + dir * x1, 0.11, Color(IMP_AIM, 0.55 + 0.4 * near), 0.215)
			x += dash * 2.0
		_ring(t, 0.95, 0.07, Color(IMP_AIM, 0.4 + 0.5 * near), 0.215, 20)


## Its orbs: dragon_imp_orb.glb's violet balls of lightning, trail behind and
## spinning a little about their flight (jade-tinted when sent back).
func _place_orbs(of: PackedFloat32Array) -> void:
	var n := of.size() / 6
	while _orbs.size() < n:
		var m := _shot_model(ORB_GLB)
		if m == null:
			var mi := MeshInstance3D.new()
			mi.mesh = ModelKit.sphere(Rules.DRAGON_IMP_ORB_RADIUS)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = ORB_COL
			mi.material_override = mat
			m = mi
		m.top_level = true
		add_child(m)
		_orbs.append(m)
	for i in _orbs.size():
		_orbs[i].visible = i < n
		if i < n:
			var back := int(of[i * 6 + 1]) != DragonBoss.Bolt.FLYING
			var at := Vector3(of[i * 6 + 2], 0.65 + 0.06 * sin(_time * 30.0 + i), of[i * 6 + 3])
			_face_along(_orbs[i], at, Vector2(of[i * 6 + 4], of[i * 6 + 5]), _time * 6.0 + float(i) * 1.3)
			_orbs[i].scale = Vector3.ONE * (0.9 + 0.15 * absf(sin(_time * 37.0 + float(i) * 2.1)))
			_tint_back(_orbs[i], back, ORB_BACK_COL, ORB_COL)
