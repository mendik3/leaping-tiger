class_name OctopusBossView
extends BossView
## How Master Eight-Iron, the Giant Octopus looks (client only, look only;
## docs/boss-octopus.md). Draws the snapshot's "boss" array
## (OctopusBoss.to_snapshot) in world space: its head over the stern rail (or
## flopped onto the deck while Stunned), its four tentacles from their rail
## spots with a club in each armed one, and on the deck: each practice swing's
## arc (the Telegraph, filling as its club nears, its rim flashing white in
## the Club clash window), the rail it is about to heave, its ink blob,
## and the clubs knocked out of its tentacles. Round 2: each swinging club
## glows and pulses (the thing to hit), and a timing ring closes on its
## landing spot, meeting the club as it lands and turning gold inside the Club
## clash window; a tentacle moving along the rail sinks, slithers along the
## hull as a bulge in the water and rises again; tee-shot lanes are marked; the
## ink lies glossy, purple-black and bubbling (toxic); and its crabs, barrels,
## tee and pop-up words are OctopusProps'.
##
## Its model, assets/bosses/octopus.glb (nodes tentacle_0..3, each with a
## `club` child; clips Idle, PracticeSwing, Swing, Clash, Heave, Ink, Regrip,
## Stunned, Rage, Defeated, and Sink, Slither and Rise for a tentacle's trip
## along the hull), is used when it loads; until then a code model
## stands in. Two more clips, used when the model has them: ClubChange (the
## Interlude: every tentacle changes its club) and Sniff (the body's, at a
## BLOCKED strike). The model's origin is on the deck at the stern rail, its front
## (-Z) toward the deck's centre, built at game size: it is placed at the rail
## below its head, never centred or scaled. Each tentacle_k is put at its
## tentacle's grip spot every frame; the clips move all four tentacles alike,
## so the body plays them without the tentacles' tracks and each tentacle has
## its own AnimationPlayer with only its own. Everything sits on the tilted
## deck (Hazard.ground_height). Its sounds are "octopus_<what>" (skipped while
## missing, with an older sound in their place).

const GLB := "res://assets/bosses/octopus.glb"
const CLUB_PROP := "res://assets/arenas/junk_deck/club_prop.glb"
## The model's clips, as measured on it: the Swing clip's club meets the deck
## GLB_SWING_IMPACT s in, GLB_SWING_IMPACT_DEG round (toward the tentacle's
## +X) from straight ahead of its grip spot, sweeping toward +X; the Regrip
## clip has the club back in hand GLB_REGRIP_SHOW of the way through; the
## Stunned clip already slumps its head GLB_STUN_LEAN m toward the deck (the
## rest of OCTOPUS_HEAD_FLOP is the view's, so its head lies on the planks over
## the sim's flopped head, its face rolled up to the camera).
const GLB_SWING_IMPACT := 0.46
const GLB_SWING_IMPACT_DEG := 40.0
const GLB_REGRIP_SHOW := 0.55
const GLB_STUN_LEAN := 0.6
## How far the Swing clip's club reaches from the grip spot (m): a swinging
## tentacle is stretched across the deck so its club reaches the arc's edge.
const GLB_SWING_REACH := 4.42
## Seconds either side of the landing over which that stretch eases in and out.
const GLB_STRETCH_SPAN := 0.25
## How much of a reach's stretch also thickens the tentacle (0: none, 1: as much as it lengthens).
const GLB_STRETCH_GIRTH := 0.15
## How fast a tentacle turns to its swing's aim (1/s, eased).
const GLB_TURN_RATE := 10.0
## One eye's iris turns green this long in its Rage (LAO-9000's hand).
const GLITCH_TIME := 1.2
## club_prop.glb's club lies along its +X, its middle this far out.
const LOOSE_PROP_MID := 3.0
## The clip for each OctopusBoss.Act.
const OCTO_CLIPS := ["Idle", "PracticeSwing", "Swing", "Heave", "Ink", "Ink", "Clash", "Stunned", "Idle", "Rage",
	"Defeated", "Clash", "PracticeSwing", "Stunned", "ClubChange", "PracticeSwing", "Heave"]
const OCTO_LOOPS := ["Idle", "Stunned", "Slither"]
## A tentacle hauls for as long as the deck is heaved: its Heave loops too.
const TENT_LOOPS := ["Idle", "Stunned", "Slither", "Heave"]
## How long each clip takes to blend in (s): the body's (BLEND otherwise), and a
## tentacle's (TENT_BLEND otherwise). A shock is sudden; going limp is not.
const BODY_BLENDS := {"Clash": 0.05, "Swing": 0.08, "Sniff": 0.1, "Stunned": 0.25}
const TENT_BLEND := 0.25
const TENT_BLENDS := {"Clash": 0.05, "Swing": 0.06, "PracticeSwing": 0.18, "Sink": 0.12, "Slither": 0.1, "Rise": 0.08,
	"Idle": 0.22, "Stunned": 0.3}
## A clip held at a time set by hand plays at this speed (as good as still),
## so its blend from the last clip still runs: nothing cuts.
const HELD_SPEED := 0.0001
## It sniffs at a BLOCKED strike no more often than this (s).
const SNIFF_GAP := 2.5
## A travelling tentacle is under the water from this far through its Sink
## clip, until this long into its Rise (s).
const SINK_UNDER := 0.72
const RISE_BREACH := 0.08
## Its tentacle travel clips: Sink (into the sea outboard), Slither (looping
## along the hull) and Rise, whose grip slaps onto the rail GLB_RISE_GRIP s in:
## Rise starts that long before the sim's tentacle arrives. A trip too short
## for the whole Sink plays it faster, keeping at least half the trip to
## slither in; the tentacle stays at its old spot while it sinks and is at its
## new one as it rises, sliding between them while it slithers.
const GLB_RISE_GRIP := 0.5
const SKIN := Color("8a2a55")
const SKIN_DARK := Color("5a1838")
const SUCKER := Color("f2c9c9")
const ARC_COL := Color(1.0, 0.55, 0.2)
const CLASH_COL := Color(1.0, 1.0, 0.92)
const HEAVE_COL := Color(0.95, 0.25, 0.2)
const INK_COL := Color(0.02, 0.0, 0.05, 0.96)
const GLITCH_COL := Color("33ff88")
## Its sounds' playback levels (dB) and pitch spread (±, of 1) where
## docs/audio.md suggests other than 0 dB and none.
const CUE_DB := {"octopus_practice": -3.0, "octopus_clash": 2.0, "octopus_club_land": -4.0, "octopus_heave": -2.0,
	"octopus_ink": -2.0, "octopus_ink_spit": -4.0, "octopus_barrel_swat": 0.0, "octopus_regrip": -3.0, "octopus_crab_overboard": -2.0, "octopus_crab_delivered": -2.0, "octopus_tee_up": -3.0,
	"octopus_fore": 1.0, "octopus_barrel_returned": 1.0, "octopus_barrel_smash": 1.0,
	"octopus_barrel_overboard": -3.0, "octopus_ink_sizzle": -3.0, "octopus_grip": -2.0,
	"octopus_chip_returned": 1.0, "octopus_chip_gone": -4.0}
const CUE_PITCH := {"octopus_swing": 0.03, "octopus_club_land": 0.04, "octopus_tink": 0.03, "octopus_crab_out": 0.05, "octopus_barrel_hit": 0.04,
	"octopus_ink_sizzle": 0.08, "octopus_grip": 0.05, "octopus_chip_hit": 0.04, "octopus_crab_nip": 0.06}
## The ink blob: how high its arc peaks over the deck (m), how high it
## leaves its mouth, its size, and its target circle's colour (the warm
## Telegraph style, over the dark OUTLINE).
const BLOB_ARC := 7.0
const BLOB_MOUTH_Y := 3.2
const BLOB_SIZE := 0.75
const INK_TARGET_COL := Color(1.0, 0.62, 0.1)
## A goalie's catch: its marker's colour and size (m).
const GOALIE_COL := Color(1.0, 0.45, 0.1)
const GOALIE_RING := 1.1
## The chip shot's golf ball: drawn this much bigger than the sim's ball so it
## reads from the match camera; its trail's length (m) and how high a ball
## sent back hops.
const BALL_SCALE := 1.25
const BALL_TRAIL := 2.2
const BALL_HOP := 0.9
## The ball's look: white with dimples (bumped in its shader) and a small red
## brand mark, so its spin shows.
const BALL_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 mark_col : source_color = vec3(0.85, 0.08, 0.06);
varying vec3 opos;
void vertex() { opos = VERTEX; }
vec3 cell(vec3 p) {
	vec3 g = floor(p);
	vec3 best = vec3(0.0);
	float bd = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = g + vec3(float(x), float(y), float(z));
		vec3 o = fract(sin(vec3(dot(c, vec3(127.1, 311.7, 74.7)), dot(c, vec3(269.5, 183.3, 246.1)),
			dot(c, vec3(113.5, 271.9, 124.6)))) * 43758.5453) * 0.6 + 0.2;
		vec3 q = c + o;
		float d = length(p - q);
		if (d < bd) { bd = d; best = q; }
	}
	return best;
}
void fragment() {
	vec3 n = normalize(opos);
	vec3 p = n * 9.0;
	vec3 v = p - cell(p);
	v -= n * dot(v, n);  // across the surface
	float cup = smoothstep(0.55, 0.15, length(v));
	vec3 bent = normalize(n - v * 0.9 * cup);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bent, 0.0)).xyz);
	float logo = smoothstep(0.93, 0.95, n.x) * (1.0 - smoothstep(0.975, 0.985, n.x));
	float dot_mark = smoothstep(0.992, 0.996, n.x);
	vec3 white = vec3(0.97, 0.97, 0.94) * (1.0 - 0.18 * cup);
	ALBEDO = mix(white, mark_col, max(logo, dot_mark));
	ROUGHNESS = 0.32;
	SPECULAR = 0.6;
	RIM = 0.25;
}
"""
## How many capsules draw each tentacle of the code model.
const SEGMENTS := 6
## The timing ring: it starts RING_FROM m out from the club's landing spot
## RING_TIME s before the landing and closes to RING_TO as the club lands.
const RING_FROM := 4.5
const RING_TO := 0.7
const RING_TIME := 1.2
const TIMING_COL := Color(1.0, 1.0, 1.0, 0.85)
const RING_GOLD := Color(1.0, 0.8, 0.15, 1.0)
const GLOW_COL := Color(1.0, 0.85, 0.3)
const LANE_COL := Color(1.0, 0.35, 0.15)
const INK_SHEEN := Color(0.45, 0.2, 0.62, 0.3)
## Round 3 Telegraphs: a bare sweep or slam (harsher red than a club arc), a
## grab's circle, a chip shot's aim line and ball, a wave's low side. Warm and
## bright so they read on the planks and the sea, every edge drawn over a dark
## OUTLINE.
const LASH_COL := Color(1.0, 0.12, 0.05)
const GRAB_COL := Color(1.0, 0.55, 0.0)
const CHIP_COL := Color(1.0, 1.0, 1.0)
const WAVE_COL := Color(0.72, 0.95, 0.93)  # sea foam
const OUTLINE := Color(0.1, 0.03, 0.0, 0.7)
## How much wider the dark outline is than the bright edge it sits under (m).
const OUTLINE_PAD := 0.07
## How deep a travelling tentacle sinks below the rail (m), and how fast it
## goes under and comes back up (of the way a second).
const SINK_DEPTH := 3.0
const SINK_RATE := 4.0
## Its idle sway: radians either way, and how fast.
const SWAY := 0.09
const SWAY_RATE := 1.3
## The monocle is off its face this long after a big clash (s).
const MONOCLE_OFF := 3.0
## Defeated: the [from, to] seconds its model shows as LAO-9000's green
## scrolling 1s and 0s, and how long it holds before sinking.
const MATRIX_BURSTS: Array[Vector2] = [Vector2(0.15, 0.5), Vector2(0.62, 0.7), Vector2(0.82, 1.3), Vector2(1.6, 1.95),
	Vector2(2.25, 2.35), Vector2(2.6, 3.2)]
const MATRIX_HOLD := 1.35
const MATRIX_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 glyph : source_color = vec4(0.2, 1.0, 0.53, 1.0);
uniform float cell = 14.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 px = FRAGCOORD.xy / cell;
	float col = floor(px.x);
	float speed = 2.0 + 4.0 * hash(vec2(col, 1.0));
	px.y += TIME * speed;  // each column falls at its own pace
	vec2 id = floor(px);
	vec2 f = fract(px) - 0.5;
	float bit = step(0.5, hash(id + floor(TIME * 6.0) * 0.37));
	// a 1: a bar; a 0: a ring
	float one = step(abs(f.x), 0.07) * step(abs(f.y), 0.32);
	float zero = step(abs(length(f * vec2(1.6, 1.0)) - 0.3), 0.07);
	float g = mix(zero, one, bit);
	float bright = 0.35 + 0.65 * hash(vec2(col, id.y));
	ALBEDO = mix(vec3(0.0, 0.08, 0.03), glyph.rgb * bright * 1.4, g);
}
"""
## Props from assets/bosses/octopus_props/: the coil round a held fighter
## (nodes coil, stub: 1 m along -Z; clip Squeeze) and its chip-shot putter
## (origin the grip's top, shaft down, face -Z; clip Putt, its impact PUTT_IMPACT s in).
const WRAP_GLB := "res://assets/bosses/octopus_props/grab_wrap.glb"
const PUTTER_GLB := "res://assets/bosses/octopus_props/putter.glb"
## The coil is built round the heaviest Fighters (its hole WRAP_CORE m across
## at scale 1); each is fitted to its fighter's drawn width times WRAP_HUG,
## within WRAP_SCALE_MIN..MAX (WRAP_SCALE when its model can't be measured).
const WRAP_SCALE := 0.85
const WRAP_CORE := 1.7
const WRAP_HUG := 0.95
const WRAP_SCALE_MIN := 0.55
const WRAP_SCALE_MAX := 1.05
## The stub's mesh runs on this far (m) behind its origin, into the coil; kept that long when stretched.
const WRAP_STUB_TUCK := 0.2
## On a bite or a free the coil lets go over this long (s), loosening as it sinks into the deck.
const WRAP_RELEASE := 0.25
const WRAP_LOOSEN := 0.35
## How high its stub leaves the rail (m), where the tentacle comes over it.
const WRAP_RAIL_Y := 1.0
const PUTT_IMPACT := 0.71
## The putter stands this far behind its ball (m), and stays this long after the stroke (s).
const PUTTER_BACK := 0.62
## From its grip's top down to the deck (m).
const PUTTER_LENGTH := 3.0
## Its blade's centre lies this far along its own X from the grip (m): shifted so the blade, not the neck, meets the ball.
const PUTTER_BLADE_X := -0.5
## The stroke's downswing (from PUTT_DOWN s into Putt to its impact) is played in this long (s) as the ball goes.
const PUTT_DOWN := 0.5
const PUTT_DOWN_TIME := 0.08
const PUTTER_LINGER := 0.7
## An ink puddle's quad is this much wider than its radius (room for its lobes and soaked rim).
const PUDDLE_PAD := 1.35
## Ink: near-black purple, mirror-glossy, a thin-film rainbow sheen swirling
## on it, a lobed splashed edge and a dark soaked ring in the wood round it.
const PUDDLE_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
instance uniform float seed = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float edge = 0.74 * (1.0 + 0.11 * sin(a * 7.0 + seed) + 0.06 * sin(a * 13.0 + seed * 2.3)
		+ 0.035 * sin(a * 23.0 + seed * 0.7));
	float d = length(p) - edge;
	float ink = 1.0 - smoothstep(-0.015, 0.015, d);
	float soak = (1.0 - smoothstep(0.0, 0.14, d)) * (1.0 - ink);
	// The oily sheen: swirling thin-film colours, strongest at a glancing look.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float swirl = sin(p.x * 5.0 + TIME * 0.6 + seed) + sin(p.y * 6.0 - TIME * 0.45 + seed * 1.7)
		+ sin((p.x + p.y) * 9.0 + TIME * 0.3);
	vec3 film = 0.5 + 0.5 * cos(6.2832 * (swirl * 0.18 + fres + vec3(0.0, 0.33, 0.67)));
	float sheen = 0.12 + 0.25 * fres;
	vec3 base = vec3(0.025, 0.0, 0.045);
	ALBEDO = mix(vec3(0.16, 0.07, 0.05), mix(base, film * 0.5, sheen), ink);
	ROUGHNESS = mix(0.8, 0.04, ink);
	SPECULAR = mix(0.2, 0.9, ink);
	EMISSION = film * sheen * 0.12 * ink;
	ALPHA = max(ink * 0.97, soak * 0.45);
}
"""
## The .glb's finish, by material name: [roughness, metallic, rim]. Its skin
## is wet (glossy, a soft rim of light against the deck and sea), its eyes
## glassy, its monocle and trim gold.
const FINISH := {"skin": [0.36, 0.0, 0.35], "skin_dark": [0.4, 0.0, 0.3], "belly": [0.36, 0.0, 0.3],
	"sucker": [0.45, 0.0, 0.0], "lips": [0.35, 0.0, 0.0], "eye": [0.12, 0.0, 0.0], "iris_r": [0.12, 0.0, 0.0],
	"gold": [0.3, 0.35, 0.0], "shell": [0.45, 0.0, 0.0]}
## The .glb's skins that flush red in its Rage, and that red.
const RAGE_SKINS: Array[String] = ["skin", "skin_dark", "belly"]
const RAGE_SKIN := Color("c01f3a")
## How far in over the deck from its head the STUNNED! pop-up shows (m).
const STUNNED_POP_IN := 8.0

# --- Animation pass 2: flinch, the Stunned face, its arrival (look only) ---------------
## A strike landing on it: the body flinches on a spring (its head snaps back
## and squashes, the eyes screw shut a moment, OctopusBodyTouch), and a struck
## tentacle recoils away from the striker on its own spring. Three tiers: a
## BLOCKED strike (it barely notices), a hit, and a full-damage hit (Stunned,
## or a barrel golfed into its face), which also sets the mantle wobbling.
const FLINCH_HZ := 4.5
const FLINCH_DAMP := 0.38
const WOBBLE_HZ := 2.4
const WOBBLE_DAMP := 0.13
## Per tier (BLOCKED, hit, full): the flinch's kick (of a full one), the
## wobble's, and how long the eyes stay shut (s).
const FLINCH_KICK: Array[float] = [0.3, 0.65, 1.0]
const WOBBLE_KICK: Array[float] = [0.0, 0.25, 1.0]
const SQUEEZE_TIME: Array[float] = [0.0, 0.18, 0.45]
## At a full flinch: the head tips back this far (rad), the whole body is
## shoved this far out over the sea (m), tips back this far (rad) and squashes
## this much (of its height).
const FLINCH_RECOIL := 0.42
const FLINCH_SHOVE := 0.7
const FLINCH_TIP := 0.1
const FLINCH_SQUASH := 0.1
## How fast its eyes screw shut and open again (of the way a second).
const SQUEEZE_IN := 16.0
const SQUEEZE_OUT := 6.0
## A struck tentacle: how far it tips away from the striker at a full recoil
## (rad), its spring, and the kick per tier.
const TENT_RECOIL := 0.6
const TENT_FLINCH_HZ := 3.4
const TENT_FLINCH_DAMP := 0.28
const TENT_KICK: Array[float] = [0.45, 1.0, 1.0]
## Stunned: once its head is down (FLOP_LANDED) it hits the planks (a squash
## and a wobble), and its tongue lolls out (TONGUE_*: its two segments'
## radius and length (m), its colour, how fast it comes out and goes back in).
## The model's tongue clips: flopping out, then lolling (on a player of their own).
const TONGUE_CLIPS: Array[String] = ["TongueOut", "TongueLoll"]
const TONGUE_R := 0.3
const TONGUE_LEN := 0.75
const TONGUE_COL := Color("ec6a8a")
const TONGUE_RATE := 3.0
## Its arrival, at the first Round's countdown (cosmetic: it is done before
## Hajime): from ARRIVE_AT s into the countdown (once the mist is torn away)
## it surges up out of the sea behind the stern, ARRIVE_DEPTH m down and
## ARRIVE_OUT m out, in ARRIVE_RISE s (overshooting, then a squash as it
## settles), and its tentacles come up over the rail one by one, each
## slapping its grip down (their Rise clips) ARRIVE_TENTS s into it, in that
## order; then a haughty sniff.
const ARRIVE_AT := 1.8
const ARRIVE_DEPTH := 7.5
const ARRIVE_OUT := 2.5
const ARRIVE_RISE := 0.5
const ARRIVE_BREACH := 0.12
const ARRIVE_TENTS: Array[float] = [0.4, 0.22, 0.3, 0.48]
## Its tentacles' Rise clips play this much faster in the arrival.
const ARRIVE_RISE_SPEED := 1.35
const ARRIVE_SNIFF := 0.75
const ARRIVE_LEN := 1.2
## Dazed (a barrel or a chip shot in the face) it plays the Stunned clip but
## its head stays over the rail in the sim (no flop): the slump the clip puts
## in is taken back out (m out and up), eased in at DAZE_RATE a second.
const DAZE_OUT := 2.2
const DAZE_UP := 1.2
const DAZE_RATE := 4.0

var _ground: ImmediateMesh
var _head: Node3D            ## head, eyes, monocle and caddy bag
var _eye_l: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _tentacles: Array[Node3D] = []     ## the code model's, or the .glb's tentacle_k nodes
var _segments: Array = []              ## per tentacle: its capsules (code model)
var _clubs: Array[Node3D] = []         ## the club in each tentacle
var _loose: Array[Node3D] = []         ## knocked-away clubs on the deck
var _glb := false
var _glitch := 0.0                     ## seconds left of the green eye flicker
var _sink := 0.0                       ## how far it has slid back into the sea (Defeated)
var _rage_glow := 0.0
var _wave_slide := 0.0  ## the wave warning's chevrons, 0..1 of their slide seaward
var _wrap: Node3D = null            ## the coil round a held fighter (WRAP_GLB)
var _wrap_stub: Node3D = null
var _wrap_anim: AnimationPlayer = null
var _wrap_mats: Array[StandardMaterial3D] = []  ## the coil's own copies of its materials (flushed red in its Rage)
var _wrap_cols: Array[Color] = []
var _wrap_let := -1.0       ## seconds since it let go (its release), -1 while holding or gone
var _wrap_fit_now := WRAP_SCALE
var _putter_scene: PackedScene = null
var _drawn_at := {}       ## fighter id -> where it is drawn (set_fighters)
var _fighter_nodes := {}  ## fighter id -> its drawn model (set_fighter_nodes)
var _wrap_fit := {}       ## fighter id -> its coil scale (_wrap_scale)
var _puddles: Array[MeshInstance3D] = []  ## one per ink puddle (_puddle)
var _puddle_mat: ShaderMaterial
var _matrix_t := -1.0  ## seconds into its defeat (-1: not defeated)
var _matrix_mat: ShaderMaterial
var _matrix_shown := false
var _rage_skins := {}  ## the .glb's skin material name -> [its copy, its own colour]
var _swing_seen := -1
var _club_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
## The .glb's own parts: each tentacle's AnimationPlayer (only its tracks) and
## the clip it plays, the way each faces (eased), seconds into its Regrip clip
## (-1: not regripping), the tentacle just clashed, the spare clubs in its bag,
## and its left iris (turned green in its Rage).
var _tent_anims: Array[AnimationPlayer] = []
var _tent_clips: Array[String] = []
var _tent_face: Array[Vector2] = []
var _regrip_t := PackedFloat32Array()
var _clash_k := -1
var _spares: Array[Node3D] = []
var _iris: MeshInstance3D = null
var _iris_surface := -1
var _iris_green: StandardMaterial3D
var _club_prop: PackedScene = null
var _head_top: Node3D = null  ## the .glb's anchor on its crown, for the dizzy stars
var props: OctopusProps
var _glow_mat: StandardMaterial3D
var _club_meshes: Array = []          ## per tentacle: its club's MeshInstance3Ds (for the glow)
var _sunk := PackedFloat32Array()     ## per tentacle: 0 gripping .. 1 under the rail
var _monocle: Node3D = null
var _monocle_off := 0.0
var _ring_said := -1                   ## the swing whose ring tick has played
## Tentacle travel with the .glb's clips, per tentacle: seconds since it let go
## (-1: not travelling), the rail angle it let go at and is heading to, how
## long its Sink plays, its seconds into the Rise clip once arrived (-1: none),
## and where it was last drawn on the rail.
var _trav_t := PackedFloat32Array()
var _trav_from := PackedFloat32Array()
var _trav_to := PackedFloat32Array()
var _trav_sink := PackedFloat32Array()
var _rise_t := PackedFloat32Array()
var _shown_base: Array[Vector2] = []
var _delta := 0.0
var _sniff := 0.0       ## seconds left of its sniff
var _sniff_wait := 0.0  ## seconds until it may sniff again
var _blob: MeshInstance3D = null     ## the ink blob in the air
var _blob_mat: StandardMaterial3D
## Per tentacle: seconds into its goalie swat (its Swing clip, -1: none), and
## the way it swats.
var _guard_t := PackedFloat32Array()
var _guard_face: Array[Vector2] = []
var _balls := {}   ## chip shot serial -> {"node", "spin" (Node3D), "seen"}
var _ball_mat: ShaderMaterial
## Animation pass 2 (see FLINCH_HZ, FLOP_LANDED, ARRIVE_AT): the body's bone
## touches, its flinch and wobble springs (x, velocity), how shut its eyes are
## and for how long more, each tentacle's recoil spring and the way it
## recoils, where the parts were last drawn (to tell what a strike hit), the
## frame of the latest BLOCKED and Club clash events, the fighters' spots,
## the head's flop to come, its tongue; and its arrival: 0 not known yet, 1
## arriving, 2 arrived (or joined too late), the countdown's time at the
## latest snapshot and how long ago that was, and the tentacles that have
## slapped down.
var _touch: OctopusBodyTouch = null
var _fl := Vector2.ZERO
var _wob := Vector2.ZERO
var _squeeze := 0.0
var _squeeze_left := 0.0
var _tfl: Array[Vector2] = []
var _tfl_dir: Array[Vector2] = []
var _last_tents := PackedFloat32Array()
var _last_head := Vector2.ZERO
var _tink_pending := false
var _clash_pending := false
var _daze := 0.0
var _arrive_last := -INF
var _flop_landed := false  ## its Stunned head has come down on the planks (from the snapshot's flop)
var _cur_act := -1  ## the act drawn this frame
var _tongue: Node3D = null   ## the code-built tongue, when the model has none
var _tongue_anim: AnimationPlayer = null  ## the model's tongue clips (TONGUE_CLIPS)
var _model_tongue: Node3D = null
var _tongue_shown := false   ## the model's tongue is out (or on its way out)
var _tongue_tip: Node3D = null
var _tongue_out := 0.0
var _muzzle: Node3D = null
var _arrival := 0
var _arrive_pt := 0.0
var _arrive_age := 0.0
var _arrive_slapped: Array[bool] = [false, false, false, false]
var _arrive_splashed := false
var _arrive_sniffed := false
var _arrive_landed := false


func _build() -> void:
	_rng.seed = 808
	_body = Node3D.new()
	add_child(_body)
	_load_props()
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.85, 0.92, 1.0, 0.55)  # sea spray
	_wood_mat = ModelKit.mat(Color("c9a46a"))
	_club_mat = ModelKit.metal(Color("d8d8e0"))
	_skin_mat = ModelKit.mat(SKIN)
	_ground = ImmediateMesh.new()
	var gm := MeshInstance3D.new()
	gm.mesh = _ground
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.vertex_color_use_as_albedo = true
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.no_depth_test = false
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
		_code_octopus()
	_setup_anim2()
	_set_overlay(_body)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.albedo_color = Color(GLOW_COL, 0.0)
	_glow_mat.grow = true
	_glow_mat.grow_amount = 0.12
	for k in _clubs.size():
		var list: Array[MeshInstance3D] = []
		if _clubs[k] != null:
			for m: Node in _clubs[k].find_children("*", "MeshInstance3D", true, false):
				list.append(m as MeshInstance3D)
		_club_meshes.append(list)
		_sunk.append(0.0)
	if _monocle == null and _model != null:
		_monocle = _model.find_child("monocle", true, false) as Node3D
	props = OctopusProps.new()
	add_child(props)
	_blob_mat = StandardMaterial3D.new()
	_blob_mat.albedo_color = Color(0.03, 0.01, 0.05)
	_blob_mat.metallic = 0.35
	_blob_mat.roughness = 0.06
	_blob_mat.clearcoat_enabled = true
	_blob_mat.rim_enabled = true
	_blob_mat.rim = 0.7
	_blob = MeshInstance3D.new()
	_blob.mesh = ModelKit.sphere(1.0)
	_blob.material_override = _blob_mat
	_blob.top_level = true
	_blob.visible = false
	add_child(_blob)
	var sh := Shader.new()
	sh.code = BALL_SHADER
	_ball_mat = ShaderMaterial.new()
	_ball_mat.shader = sh


## Where fighters stand now (the ink's fizz on them).
func set_fighters(at: Dictionary) -> void:
	_drawn_at = at
	if props == null:
		return
	var pts: Array[Vector3] = []
	for id: int in at:
		pts.append(at[id] as Vector3)
	props.set_fighters(pts)


## Each fighter's drawn model by id (from the client), to size the grab's coil to it.
func set_fighter_nodes(nodes: Dictionary) -> void:
	_fighter_nodes = nodes


## How much the coil is scaled to hug fighter `id`: from its drawn model's
## width (measured once), WRAP_CORE being the coil's hole at scale 1.
func _wrap_scale(id: int) -> float:
	if _wrap_fit.has(id):
		return float(_wrap_fit[id])
	var got: Variant = _fighter_nodes.get(id)
	if not is_instance_valid(got) or not (got is Node3D):
		return WRAP_SCALE
	var node := got as Node3D
	var box := AABB()
	var first := true
	var inv := node.global_transform.affine_inverse()
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := (inv * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return WRAP_SCALE
	var width := maxf(box.size.x, box.size.z) * node.scale.x
	var fit := clampf(width * WRAP_HUG / WRAP_CORE, WRAP_SCALE_MIN, WRAP_SCALE_MAX)
	_wrap_fit[id] = fit
	return fit


## The .glb, with its tentacle nodes found; false if it is missing or wrong.
func _load_glb() -> bool:
	if not ResourceLoader.exists(GLB):
		return false
	var ps := load(GLB) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return false
	var found: Array[Node3D] = []
	for k in OctopusBoss.TENTACLES:
		var n := inst.find_child("tentacle_%d" % k, true, false) as Node3D
		if n == null:
			push_error("OctopusBossView: %s has no tentacle_%d; the code model stands in" % [GLB, k])
			inst.free()
			return false
		found.append(n)
	_body.add_child(inst)
	_model = inst
	_head = inst
	_anim = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_split_clips(inst)
	for k in found.size():
		var n := found[k]
		# Placed in world space each frame at its grip spot.
		n.top_level = true
		_tentacles.append(n)
		_clubs.append(n.find_child("club", true, false) as Node3D)
		_segments.append([])
		_tent_clips.append("")
		_tent_face.append(Vector2.ZERO)
		_regrip_t.append(-1.0)
		_trav_t.append(-1.0)
		_trav_from.append(0.0)
		_trav_to.append(0.0)
		_trav_sink.append(0.0)
		_rise_t.append(-1.0)
		_shown_base.append(Vector2.ZERO)
		_guard_t.append(-1.0)
		_guard_face.append(Vector2.ZERO)
	for n in Rules.OCTOPUS_SPARE_CLUBS:
		var spare := inst.find_child("spare_%d" % n, true, false) as Node3D
		if spare != null:
			_spares.append(spare)
	var finished := {}  # material name -> its finished copy
	for mi: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count() if m.mesh != null else 0:
			var sm := m.mesh.surface_get_material(i)
			if sm != null and sm.resource_name == "iris_l":
				_iris = m
				_iris_surface = i
			if sm is StandardMaterial3D and FINISH.has(sm.resource_name) and sm.resource_name != "iris_l":
				# Its own copy of each, with its finish; the skins flush red in its Rage (update_view).
				var nm := sm.resource_name
				if not finished.has(nm):
					var dup := sm.duplicate() as StandardMaterial3D
					var f: Array = FINISH[nm]
					dup.roughness = float(f[0])
					dup.metallic = float(f[1])
					dup.rim_enabled = float(f[2]) > 0.0
					dup.rim = float(f[2])
					dup.rim_tint = 0.6
					finished[nm] = dup
					if nm in RAGE_SKINS:
						_rage_skins[nm] = [dup, dup.albedo_color]
				m.set_surface_override_material(i, finished[nm])
	_iris_green = StandardMaterial3D.new()
	_iris_green.albedo_color = GLITCH_COL
	_iris_green.emission_enabled = true
	_iris_green.emission = GLITCH_COL
	_iris_green.emission_energy_multiplier = 2.0
	_iris_green.vertex_color_use_as_albedo = true  # the model's shading is in its vertex colours
	_head_top = inst.find_child("head_top", true, false) as Node3D
	if ResourceLoader.exists(CLUB_PROP):
		_club_prop = load(CLUB_PROP) as PackedScene
	_glb = true
	return true


## The clips move all four tentacles alike: the body's player keeps every
## clip without the tentacles' tracks, and each tentacle gets a player of its
## own with only its tracks (driven by hand, from update_view), so one
## tentacle can swing while the others idle.
func _split_clips(inst: Node3D) -> void:
	var src := _anim.get_animation_library(&"")
	if src == null:
		return
	var body := AnimationLibrary.new()
	var per: Array[AnimationLibrary] = []
	for k in OctopusBoss.TENTACLES:
		per.append(AnimationLibrary.new())
	var tongue_lib := AnimationLibrary.new()
	for clip: StringName in src.get_animation_list():
		var a := src.get_animation(clip)
		if String(clip) in TONGUE_CLIPS:
			# On a player of their own: in the body's set its other clips would hold the tongue at rest.
			tongue_lib.add_animation(clip, _only_tracks(a, "", Animation.LOOP_LINEAR if String(clip) == "TongueLoll"
				else Animation.LOOP_NONE))
			continue
		var loop := Animation.LOOP_LINEAR if String(clip) in OCTO_LOOPS else Animation.LOOP_NONE
		var tent_loop := Animation.LOOP_LINEAR if String(clip) in TENT_LOOPS else Animation.LOOP_NONE
		body.add_animation(clip, _only_tracks(a, "", loop))
		for k in OctopusBoss.TENTACLES:
			per[k].add_animation(clip, _only_tracks(a, "tentacle_%d/" % k, tent_loop))
	_anim.remove_animation_library(&"")
	_anim.add_animation_library(&"", body)
	for k in OctopusBoss.TENTACLES:
		var p := AnimationPlayer.new()
		p.name = "TentacleAnim%d" % k
		inst.add_child(p)
		p.root_node = _anim.root_node
		p.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		p.add_animation_library(&"", per[k])
		_tent_anims.append(p)
	if tongue_lib.has_animation("TongueOut"):
		_tongue_anim = AnimationPlayer.new()
		_tongue_anim.name = "TongueAnim"
		inst.add_child(_tongue_anim)
		_tongue_anim.root_node = _anim.root_node
		_tongue_anim.add_animation_library(&"", tongue_lib)
		_model_tongue = inst.find_child("tongue", true, false) as Node3D


## A copy of clip `a` keeping only the tracks under `tentacle` ("tentacle_k/"),
## or with "" every track but the tentacles'.
func _only_tracks(a: Animation, tentacle: String, loop: Animation.LoopMode) -> Animation:
	var c := a.duplicate() as Animation
	for i in range(c.get_track_count() - 1, -1, -1):
		var path := String(c.track_get_path(i))
		var keep := path.contains(tentacle) if tentacle != "" else not path.contains("tentacle_")
		if not keep:
			c.remove_track(i)
	c.loop_mode = loop
	return c


## The stand-in: a red-violet head with a smug face, a monocle and a golf
## visor, a caddy bag on its back, and four tentacles each holding a club.
func _code_octopus() -> void:
	_head = Node3D.new()
	_body.add_child(_head)
	_model = _head
	var dark := ModelKit.mat(SKIN_DARK)
	var white := ModelKit.flat(Color("fff8ec"))
	var black := ModelKit.flat(Color("140b10"))
	var r := Rules.OCTOPUS_HEAD_RADIUS
	ModelKit.part(_head, ModelKit.sphere(r), _skin_mat, Vector3(0, r * 0.75, 0), Vector3.ZERO, Vector3(1.0, 1.15, 0.9))
	ModelKit.part(_head, ModelKit.sphere(r * 0.6), dark, Vector3(0, r * 1.55, 0.35), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * r * 0.42, r * 0.95, -r * 0.78)
		var eye := ModelKit.part(_head, ModelKit.sphere(0.42), white, at)
		ModelKit.part(_head, ModelKit.sphere(0.2), black, at + Vector3(0, -0.06, -0.3))
		# Half-lidded: smug.
		ModelKit.part(_head, ModelKit.sphere(0.46), dark, at + Vector3(0, 0.2, 0.02), Vector3(0.3, 0, 0), Vector3(1.05, 0.5, 1.05))
		if side < 0.0:
			_eye_l = eye
			_eye_mat = white.duplicate() as StandardMaterial3D
			eye.material_override = _eye_mat
			var mono := ModelKit.facing(_head, ModelKit.torus(0.44, 0.52), ModelKit.metal(Color("e6c15a")),
				at + Vector3(0, 0, -0.32), Vector3(0, 0, -1), Vector3.ONE, 0.0, true)
			if side < 0.0:
				_monocle = mono
	# A golf visor.
	ModelKit.part(_head, ModelKit.cyl(r * 0.78, r * 0.8, 0.25), ModelKit.mat(Color("f4f1e6")), Vector3(0, r * 1.35, 0))
	ModelKit.part(_head, ModelKit.box(Vector3(r * 1.2, 0.08, 1.1)), ModelKit.mat(Color("2a6a4a")),
		Vector3(0, r * 1.3, -r * 0.85), Vector3(-0.2, 0, 0))
	# The caddy bag on its back, spare clubs sticking out.
	var bag := ModelKit.pivot(_head, Vector3(r * 0.9, r * 0.9, r * 0.6), Vector3(0.2, 0, -0.35))
	ModelKit.part(bag, ModelKit.cyl(0.55, 0.5, 2.2), ModelKit.mat(Color("d9c39a")), Vector3.ZERO)
	ModelKit.part(bag, ModelKit.cyl(0.57, 0.57, 0.25), ModelKit.mat(Color("7a3b1e")), Vector3(0, 0.7, 0))
	for i in 3:
		ModelKit.part(bag, ModelKit.cyl(0.04, 0.04, 1.0), _club_mat, Vector3(-0.25 + 0.25 * i, 1.4, 0))
		ModelKit.part(bag, ModelKit.box(Vector3(0.3, 0.14, 0.12)), _club_mat, Vector3(-0.25 + 0.25 * i, 1.95, 0))
	var sucker := ModelKit.flat(SUCKER)
	for k in OctopusBoss.TENTACLES:
		var t := Node3D.new()
		t.top_level = true
		add_child(t)
		var segs: Array[MeshInstance3D] = []
		for i in SEGMENTS:
			var seg := ModelKit.part(t, ModelKit.capsule(1.0, 2.0), _skin_mat, Vector3.ZERO)
			segs.append(seg)
			var dot := ModelKit.part(seg, ModelKit.sphere(0.35), sucker, Vector3(0, 0, -0.85))
			dot.scale = Vector3(1, 0.5, 0.4)
		_tentacles.append(t)
		_segments.append(segs)
		var club := Node3D.new()
		t.add_child(club)
		ModelKit.part(club, ModelKit.cyl(0.05, 0.05, 2.2), _club_mat, Vector3(0, 0, -1.1), Vector3(PI / 2, 0, 0))
		ModelKit.part(club, ModelKit.box(Vector3(0.5, 0.22, 0.18)), _club_mat, Vector3(0.15, 0, -2.25))
		ModelKit.part(club, ModelKit.cyl(0.08, 0.08, 0.5), ModelKit.mat(Color("222222")), Vector3(0, 0, -0.1),
			Vector3(PI / 2, 0, 0))
		_clubs.append(club)


func update_view(a: Array, b: Array, t: float, delta: float) -> void:
	_time += delta
	_delta = delta
	if b.size() < 26:
		visible = false
		return
	visible = true
	if a.size() < 26:
		a = b
	var s: Array = b if t > 0.5 else a
	var act := int(s[5])
	var act_time := float(s[6])
	var head := Vector2(lerpf(float(a[9]), float(b[9]), t), lerpf(float(a[10]), float(b[10]), t))
	var flop := lerpf(float(a[23]), float(b[23]), t)
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_mat.albedo_color.a = 0.28 * _flash
	_glitch = maxf(0.0, _glitch - delta)
	_sniff = maxf(0.0, _sniff - delta)
	_sniff_wait = maxf(0.0, _sniff_wait - delta)
	# Defeated: it glitches into LAO-9000's green digits a moment (a nudge
	# toward the Giant AI), then slides back into the sea.
	if act == OctopusBoss.Act.DEFEATED:
		_matrix_t = maxf(_matrix_t, 0.0) + delta
	else:
		_matrix_t = -1.0
	_matrix_overlay(_matrix_on(_matrix_t))
	var sinking := act == OctopusBoss.Act.DEFEATED and _matrix_t >= MATRIX_HOLD
	_sink = minf(1.0, _sink + delta * 0.5) if sinking else (_sink if act == OctopusBoss.Act.DEFEATED else 0.0)
	var raging := bool(s[17])
	_rage_glow = move_toward(_rage_glow, 1.0 if raging else 0.0, delta)
	var rim := float(s[12])
	if _glb:
		_place_glb(rim, flop, act, s)
		_anim2_body(act, delta, s)
	else:
		_place_head(head, flop, act, act_time)
	var waggling := s.size() >= 38 and act == OctopusBoss.Act.IDLE and float((s[37] as PackedFloat32Array)[0]) > 0.0
	_play_octo(OctopusBoss.Act.TEE if waggling else act)  # its tee shot's waggle runs alongside its moves
	_ground.clear_surfaces()
	_ground.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], Color(0, 0, 0, 0))  # never an empty surface
	var tents: PackedFloat32Array = s[18]
	var tents_a: PackedFloat32Array = a[18]
	var tents_b: PackedFloat32Array = b[18]
	var swings: PackedFloat32Array = s[19]
	var clock := float(s[24])
	var travel: PackedFloat32Array = b[32] if b.size() >= 33 else PackedFloat32Array()
	for k in OctopusBoss.TENTACLES:
		if _glb:
			_place_glb_tentacle(k, tents_a, tents_b, t, swings, act, act_time, float(s[11]), clock, delta,
				travel[k] if k < travel.size() else 0.0)
		else:
			_place_tentacle(k, tents_a, tents_b, t, swings, act, act_time, clock)
	_draw_arcs(s, act, clock)
	_draw_heave(s, act)
	_draw_ink(s, act, act_time, a, b, t)
	if s.size() >= 32:
		_draw_ring(s, act, clock)
		_draw_tee_lanes(s, act, act_time)
	if s.size() >= 38:
		_draw_chips(a[33] if a.size() >= 38 else s[33], b[33] as PackedFloat32Array, t)
		_draw_goalies(s)
		_draw_grab(s, act, act_time)
		_draw_wave(s)
	_draw_loose(s[21] as PackedFloat32Array)
	_ground.surface_end()
	_update_stars_at(head, flop, act, delta)
	_update_dust(delta)
	_monocle_off = maxf(0.0, _monocle_off - delta)
	if _monocle != null:
		_monocle.visible = _monocle_off <= 0.0
	if props != null:
		props.sfx = sfx
		props.hazard = hazard
		props.update(a, b, t, s, delta)


# --- Its body -------------------------------------------------------------------

## The tilted deck's height here (0 while level, or with no hazard yet).
func _deck_y(p: Vector2) -> float:
	return hazard.ground_height(Vector3(p.x, 0.0, p.y)) if hazard != null else 0.0


## The grab's coil and the chip shots' putter, when their models are there
## (else the Telegraph lines alone show them).
func _load_props() -> void:
	if ResourceLoader.exists(WRAP_GLB):
		var ps := load(WRAP_GLB) as PackedScene
		if ps != null:
			_wrap = ps.instantiate() as Node3D
			_wrap.top_level = true
			_wrap.visible = false
			add_child(_wrap)
			_wrap_stub = _wrap.find_child("stub", true, false) as Node3D
			_wrap_anim = _wrap.find_child("AnimationPlayer", true, false) as AnimationPlayer
			for n: Node in _wrap.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				for i in mi.mesh.get_surface_count() if mi.mesh != null else 0:
					var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
					if sm != null:
						var dup := sm.duplicate() as StandardMaterial3D
						_wrap_mats.append(dup)
						_wrap_cols.append(dup.albedo_color)
						mi.set_surface_override_material(i, dup)
			if _wrap_anim != null and _wrap_anim.has_animation("Squeeze"):
				_wrap_anim.get_animation("Squeeze").loop_mode = Animation.LOOP_LINEAR
	if ResourceLoader.exists(PUTTER_GLB):
		_putter_scene = load(PUTTER_GLB) as PackedScene


## The coil squeezing the held fighter at `at`, its stub reaching back over
## the rail to the tentacle's grip spot `base`; hidden when `on` is false.
func _place_wrap(on: bool, at: Vector2, base: Vector2, id: int = -1) -> void:
	if _wrap == null:
		return
	for i in _wrap_mats.size():
		_wrap_mats[i].albedo_color = _wrap_cols[i].lerp(_wrap_cols[i] * RAGE_SKIN * 1.6, _rage_glow * 0.5)
	if not on:
		if _wrap.visible:
			# Letting go: loosening and sinking a moment, then gone.
			if _wrap_let < 0.0:
				_wrap_let = 0.0
			_wrap_let += _delta
			var u := clampf(_wrap_let / WRAP_RELEASE, 0.0, 1.0)
			var b := _wrap.global_basis.orthonormalized()
			_wrap.global_basis = b * Basis.from_scale(Vector3(1.0 + WRAP_LOOSEN * u, 1.0 - u, 1.0 + WRAP_LOOSEN * u) * _wrap_fit_now)
			if _wrap_stub != null:
				_wrap_stub.visible = false  # its tentacle has already let go
			if u >= 1.0:
				_wrap.visible = false
				if _wrap_stub != null:
					_wrap_stub.visible = true
				_wrap_let = -1.0
				if _wrap_anim != null:
					_wrap_anim.stop()
		return
	_wrap_let = -1.0
	var to_rail := base - at
	var face := to_rail.normalized() if to_rail.length() > 0.01 else Vector2.UP
	if not _wrap.visible:
		_wrap.visible = true
		if _wrap_anim != null and _wrap_anim.has_animation("Squeeze"):
			_wrap_anim.play("Squeeze")
	# The coil's stub leaves on its -X side: turn it so that side faces the rail.
	var x := Vector3(-face.x, 0.0, -face.y)
	var turn := Basis(x, Vector3.UP, x.cross(Vector3.UP))
	var fit := _wrap_scale(id)
	_wrap_fit_now = fit
	_wrap.global_transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * fit),
		Vector3(at.x, _deck_y(at), at.y))
	if _wrap_stub != null:
		var from := _wrap_stub.global_position
		var rail := Vector3(base.x, _deck_y(base) + WRAP_RAIL_Y, base.y)
		var reach := rail - from
		if reach.length() > 0.05:
			var aim := reach.normalized()
			var b := Basis.looking_at(aim, Vector3.UP if absf(aim.y) < 0.99 else Vector3.BACK)
			# Stretched by its length, but its tuck into the coil kept WRAP_STUB_TUCK long:
			# slid along its aim by what the stretch would add to the tuck.
			var span := reach.length()
			_wrap_stub.global_transform = Transform3D(b * Basis.from_scale(Vector3(fit, fit, span)),
				from + aim * WRAP_STUB_TUCK * (span - 1.0))


## Chip shot c's putter: addressing its ball at `at` along `d` with little
## waggles while it aims, then the stroke through as the ball rolls off.
func _place_putter(c: Dictionary, st: int, at: Vector2, d: Vector2) -> void:
	if _putter_scene == null:
		return
	if not c.has("putter"):
		if st != OctopusBoss.Chip.AIM:
			return  # joined mid-roll: no stroke to show
		var p := _putter_scene.instantiate() as Node3D
		p.top_level = true
		add_child(p)
		c["putter"] = p
		c["putter_anim"] = p.find_child("AnimationPlayer", true, false)
		c["putt_t"] = -1.0
		c["putt_at"] = at
		c["putt_d"] = d
	var p: Node3D = c["putter"]
	var anim := c["putter_anim"] as AnimationPlayer
	if st == OctopusBoss.Chip.AIM:
		c["putt_at"] = at
		c["putt_d"] = d
	else:
		c["putt_t"] = maxf(float(c["putt_t"]), 0.0) + _delta
	var t := float(c["putt_t"])
	p.visible = t < PUTTER_LINGER
	var ball: Vector2 = c["putt_at"]
	var dir: Vector2 = c["putt_d"]
	if dir.length() < 0.01:
		dir = Vector2.DOWN
	var stand := ball - dir * PUTTER_BACK
	# Upright to the deck where it stands (it leans with the junk).
	var dx := (_deck_y(stand + Vector2(1, 0)) - _deck_y(stand - Vector2(1, 0))) * 0.5
	var dz := (_deck_y(stand + Vector2(0, 1)) - _deck_y(stand - Vector2(0, 1))) * 0.5
	var up := Vector3(-dx, 1.0, -dz).normalized()
	var fwd := Vector3(dir.x, 0.0, dir.y)
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var face := Basis.looking_at(fwd, up)
	var grip := Vector3(stand.x, _deck_y(stand), stand.y) + up * PUTTER_LENGTH - face.x * PUTTER_BLADE_X
	p.global_transform = Transform3D(face, grip)
	if not p.visible:
		return
	if anim != null and anim.has_animation("Putt"):
		if anim.current_animation != "Putt":
			anim.play("Putt")
		# Aiming: small waggles over the take-back; then the stroke, met at impact as the ball goes.
		var at_s := PUTT_IMPACT * 0.25 * (1.0 - cos(_time * 5.0))
		if t >= 0.0:
			# The downswing, quickly, then on through the follow-through.
			at_s = lerpf(PUTT_DOWN, PUTT_IMPACT, t / PUTT_DOWN_TIME) if t < PUTT_DOWN_TIME else PUTT_IMPACT + t - PUTT_DOWN_TIME
		anim.seek(minf(at_s, anim.current_animation_length), true)
		anim.pause()


func _matrix_on(t: float) -> bool:
	for b: Vector2 in MATRIX_BURSTS:
		if t >= b.x and t < b.y:
			return true
	return false


## Every mesh of its model (body, tentacles, clubs) drawn as green digits, or not.
func _matrix_overlay(on: bool) -> void:
	if on == _matrix_shown or _model == null or not _glb:  # the code model's parts keep their own overrides
		return
	_matrix_shown = on
	if on and _matrix_mat == null:
		var sh := Shader.new()
		sh.code = MATRIX_SHADER
		_matrix_mat = ShaderMaterial.new()
		_matrix_mat.shader = sh
	var roots: Array[Node] = [_model]
	roots.append_array(_tentacles)
	for r: Node in roots:
		for n: Node in r.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = _matrix_mat if on else null
	if on:
		_glitch = maxf(_glitch, 0.2)


## The .glb: its origin at the stern rail below its head (Rules.OCTOPUS_HEAD_DEG,
## at the rim now), on the deck, facing the deck's centre. Stunned, it slumps
## inward as far as its head flops in the sim (less the Stunned clip's own
## loll). Its spare clubs show while its bag holds them; its left iris glows
## green a moment in its Rage.
func _place_glb(rim: float, flop: float, act: int, s: Array) -> void:
	var out := Vector2.from_angle(deg_to_rad(Rules.OCTOPUS_HEAD_DEG))
	var at := out * (rim - flop * maxf(0.0, Rules.OCTOPUS_HEAD_FLOP - GLB_STUN_LEAN))
	_model.global_transform = Transform3D(Basis.looking_at(Vector3(-out.x, 0.0, -out.y)),
		Vector3(at.x, _deck_y(at), at.y))
	if act == OctopusBoss.Act.HEAVE_WINDUP:
		_model.position.y += 0.06 * sin(_time * 40.0)
	var spares := int(s[13])
	for n in _spares.size():
		_spares[n].visible = n < spares
	for nm: String in _rage_skins:
		var pair: Array = _rage_skins[nm]
		(pair[0] as StandardMaterial3D).albedo_color = (pair[1] as Color).lerp(RAGE_SKIN,
			_rage_glow * (0.45 + 0.15 * sin(_time * 6.0)))
	if _iris != null:
		var green := _glitch > 0.0 and fmod(_time, 0.2) < 0.15
		_iris.set_surface_override_material(_iris_surface, _iris_green if green else null)


func _place_head(head: Vector2, flop: float, act: int, act_time: float) -> void:
	var out := head.normalized()
	_head.position = Vector3(head.x, -0.9 - _sink * 5.0, head.y)
	_head.rotation = Vector3.ZERO
	_head.rotation.y = atan2(out.x, out.y)  # faces the deck (-Z inward)
	# Stunned its head lolls forward onto the planks; in a Heave it strains.
	_head.rotation.x = -0.5 * flop
	if act == OctopusBoss.Act.HEAVE_WINDUP:
		_head.position.y += 0.08 * sin(act_time * 40.0)
	if act == OctopusBoss.Act.RAGE or act == OctopusBoss.Act.CLASH:
		_head.rotation.z = 0.08 * sin(act_time * 30.0)
	if _eye_mat != null:
		var green := _glitch > 0.0 and fmod(_time, 0.12) < 0.07
		_eye_mat.albedo_color = GLITCH_COL if green else Color("fff8ec").lerp(Color("ffb3b3"), _rage_glow * 0.6)
	if _skin_mat != null:
		_skin_mat.albedo_color = SKIN.lerp(RAGE_SKIN, _rage_glow * (0.5 + 0.2 * sin(_time * 6.0)))


## Tentacle k: from below the rail, up over it, and down onto the deck to its
## end; while it swings, its club sweeps the arc.
func _place_tentacle(k: int, ta: PackedFloat32Array, tb: PackedFloat32Array, t: float, swings: PackedFloat32Array,
		act: int, act_time: float, clock: float) -> void:
	var i := k * 7
	if tb.size() < i + 7:
		return
	var base := Vector2(lerpf(ta[i], tb[i], t), lerpf(ta[i + 1], tb[i + 1], t))
	var tip := Vector2(lerpf(ta[i + 2], tb[i + 2], t), lerpf(ta[i + 3], tb[i + 3], t))
	var grip := int(tb[i + 4])
	var node := _tentacles[k]
	node.visible = grip != OctopusBoss.Grip.SEVERED and _sink < 0.99
	if not node.visible:
		return
	var club := _clubs[k]
	if club != null:
		club.visible = grip == OctopusBoss.Grip.ARMED
	var sunk := _sink_step(k, int(tb[i + 6]) == 3, base)
	_glow(k, j_of(k, swings) >= 0 and grip == OctopusBoss.Grip.ARMED and (act == OctopusBoss.Act.PRACTICE
		or act == OctopusBoss.Act.SWING), clock)
	# The swing: its club end waggles (practice) or sweeps the arc (the swing).
	var j := -1
	for n in range(0, swings.size() - 6, 7):
		if int(swings[n]) == k:
			j = n
	var reach_dir := (tip - base).normalized() if tip.distance_to(base) > 0.01 else -base.normalized()
	if j >= 0:
		var aim := Vector2(swings[j + 1], swings[j + 2])
		var sweep := deg_to_rad(Rules.OCTOPUS_SWING_HALF_ARC_DEG) * swings[j + 3]
		var ang := 0.0
		if act == OctopusBoss.Act.PRACTICE:
			ang = -sweep * (0.6 + 0.4 * sin(act_time * 9.0))  # fussy little practice swings, wound back
		elif act == OctopusBoss.Act.SWING:
			ang = lerpf(-sweep, sweep, clampf((act_time) / (Rules.OCTOPUS_SWING_LAND * 2.0), 0.0, 1.0))
		reach_dir = aim.rotated(ang)
		tip = base + reach_dir * base.distance_to(tip)
	var sink := Vector3(0, -_sink * 4.0, 0)
	# At rest it sways; travelling it is under the rail, its end tucked in.
	var sway := reach_dir.rotated(SWAY * sin(_time * SWAY_RATE + float(k) * 1.7))
	if j < 0:
		tip = base + sway * base.distance_to(tip)
	tip = tip.lerp(base * 1.06, sunk)
	var down := Vector3(0, -SINK_DEPTH * sunk, 0)
	var p0 := Vector3(base.x * 1.08, -1.2, base.y * 1.08) + sink + down
	var p1 := Vector3(base.x, 1.0, base.y) + sink + down
	var p2 := Vector3(tip.x, 0.45, tip.y) + sink + down
	var mid := (p1 + p2) * 0.5 + Vector3(0, 0.7 + 0.15 * sin(_time * 2.1 + float(k)), 0)
	if act == OctopusBoss.Act.HEAVE_WINDUP or (act == OctopusBoss.Act.STUNNED):
		mid.y -= 0.4
	if _glb:
		node.global_position = p1
		var look := Vector3(p2.x, p1.y, p2.z) - p1
		if look.length() > 0.01:
			node.global_basis = ModelKit.facing_basis(look.normalized())
		return
	var pts: Array[Vector3] = []
	for n in SEGMENTS + 1:
		var u := float(n) / float(SEGMENTS)
		if u < 0.35:
			pts.append(p0.lerp(p1, u / 0.35))
		else:
			var v := (u - 0.35) / 0.65
			pts.append(p1.lerp(mid, v).lerp(mid.lerp(p2, v), v))
	var segs: Array = _segments[k]
	for n in SEGMENTS:
		var seg: MeshInstance3D = segs[n]
		var a := pts[n]
		var c := pts[n + 1]
		var rad := lerpf(Rules.OCTOPUS_TENTACLE_RADIUS * 1.15, Rules.OCTOPUS_TENTACLE_RADIUS * 0.45, float(n) / SEGMENTS)
		var d := c - a
		seg.position = (a + c) * 0.5
		var up := d.normalized() if d.length() > 0.001 else Vector3.UP
		seg.basis = Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(Vector3(rad, (d.length() + rad * 2.0) * 0.5, rad))
	if club != null:
		club.position = p2
		club.basis = ModelKit.facing_basis(Vector3(reach_dir.x, -0.15, reach_dir.y).normalized())


## The .glb's tentacle k: its node at its grip spot on the (tilted) deck,
## facing in; while it swings, turned so its Swing clip's club meets the deck
## along the swing's aim, mirrored for a swing the other way round. Its own
## player picks its clip: the practice swing, then the Swing clip timed so its
## club lands with the sim's; Clash when it was clashed; Heave while it pulls;
## Regrip (the club back in hand GLB_REGRIP_SHOW in); Stunned, Rage, Defeated
## with the body; else Idle. Travelling (`left` s still to go): Sink, Slither
## and Rise (see GLB_RISE_GRIP), or without those clips, sunk by hand.
func _place_glb_tentacle(k: int, ta: PackedFloat32Array, tb: PackedFloat32Array, t: float, swings: PackedFloat32Array,
		act: int, act_time: float, act_len: float, clock: float, delta: float, left: float) -> void:
	var i := k * 7
	if tb.size() < i + 7:
		return
	var base := Vector2(lerpf(ta[i], tb[i], t), lerpf(ta[i + 1], tb[i + 1], t))
	var tip := Vector2(tb[i + 2], tb[i + 3])
	var grip := int(tb[i + 4])
	var busy := int(tb[i + 6])
	var node := _tentacles[k]
	node.visible = grip != OctopusBoss.Grip.SEVERED
	if node.visible and not _arrive_tentacle(k, base):
		node.visible = false  # still under the sea, arriving
		return
	if _regrip_t[k] >= 0.0:
		_regrip_t[k] += delta
	var p: AnimationPlayer = _tent_anims[k] if k < _tent_anims.size() else null
	var clips := p != null and p.has_animation("Sink") and p.has_animation("Slither") and p.has_animation("Rise")
	var trip := Vector2(-1.0, -1.0)  # (Sink clip seconds, or -1; Rise clip seconds, or -1)
	if clips and node.visible:
		trip = _travel_step(k, busy == 3, left, base, Vector2(tb[i], tb[i + 1]), p.get_animation("Sink").length, delta)
		base = _shown_base[k]
	# Under the rail (for the wake and the splashes): with the clips, from the
	# moment it sinks until its Rise breaks the surface.
	var under := busy == 3 and (not clips or (trip.y < RISE_BREACH and (trip.x < 0.0
		or trip.x > SINK_UNDER * p.get_animation("Sink").length)))
	var sunk := _sink_step(k, under and node.visible, base)
	if clips:
		sunk = 0.0  # the clips take it under and back; the node stays on the rail
	if not node.visible:
		_trav_t[k] = -1.0
		_rise_t[k] = -1.0
		return
	var j := -1
	for n in range(0, swings.size() - 6, 7):
		if int(swings[n]) == k:
			j = n
	var swinging := j >= 0 and (act == OctopusBoss.Act.PRACTICE or act == OctopusBoss.Act.SWING) and busy != 3
	var guard := k < _guard_t.size() and _guard_t[k] >= 0.0 and not swinging and busy != 3
	if guard:
		_guard_t[k] += delta
	var inward := -base.normalized() if base.length() > 0.01 else Vector2.DOWN
	var face := inward
	var mirror := false
	var stretch := 1.0
	if swinging:
		# Stretched to the arc's reach around the club's landing only, so the
		# back and follow-through swings stay the model's own size.
		var near_land := 1.0 - clampf(absf(clock) / GLB_STRETCH_SPAN, 0.0, 1.0)
		stretch = lerpf(1.0, maxf(1.0, swings[j + 4] / GLB_SWING_REACH), near_land)
		var sweep_sign := signf(swings[j + 3]) if swings[j + 3] != 0.0 else 1.0
		face = Vector2(swings[j + 1], swings[j + 2]).rotated(-sweep_sign * deg_to_rad(GLB_SWING_IMPACT_DEG))
		mirror = sweep_sign < 0.0
	elif (act == OctopusBoss.Act.CLASH or act == OctopusBoss.Act.REEL) and k == _clash_k and tip.distance_to(base) > 0.01:
		face = (tip - base).normalized()
	elif guard and _guard_face[k] != Vector2.ZERO:
		# A goalie: its Swing meets the barrel at the catch point.
		face = _guard_face[k].rotated(-deg_to_rad(GLB_SWING_IMPACT_DEG))
		if busy == 5:
			stretch = maxf(1.0, tip.distance_to(base) / GLB_SWING_REACH)
	else:
		face = face.rotated(SWAY * sin(_time * SWAY_RATE + float(k) * 1.7))  # alive: a slow sway
	if _tent_face[k] == Vector2.ZERO:
		_tent_face[k] = face
	_tent_face[k] = _tent_face[k].slerp(face, 1.0 - exp(-GLB_TURN_RATE * delta)).normalized()
	var f := _tent_face[k]
	# Stretched along its reach only (the line its club meets), so a long reach
	# makes it longer, not fatter: GLB_STRETCH_GIRTH of the stretch goes into its girth.
	var reach_at := f.rotated(deg_to_rad(GLB_SWING_IMPACT_DEG) * (-1.0 if mirror else 1.0))
	var girth := lerpf(1.0, stretch, GLB_STRETCH_GIRTH)
	var along := Vector3(reach_at.x, 0.0, reach_at.y)
	var widen := Basis.from_scale(Vector3(girth, 1.0, girth))
	widen.x += along * along.x * (stretch - girth)
	widen.z += along * along.z * (stretch - girth)
	var basis := widen * Basis.looking_at(Vector3(f.x, 0.0, f.y)) * Basis.from_scale(Vector3(-1.0 if mirror else 1.0, 1.0, 1.0))
	# Travelling: sunk below the rail, leaning out over the hull.
	basis = Basis(Vector3.RIGHT.rotated(Vector3.UP, atan2(f.x, f.y)), -0.6 * sunk) * basis
	basis = _tentacle_recoil(k, swinging, clock, guard) * basis
	node.global_transform = Transform3D(basis, Vector3(base.x, _deck_y(base) - SINK_DEPTH * sunk, base.y))
	_glow(k, swinging and grip == OctopusBoss.Grip.ARMED, clock)
	# Its clip, and where in it (-1: let it run).
	var clip := "Idle"
	var at := -1.0
	if act == OctopusBoss.Act.DEFEATED:
		clip = "Defeated"
	elif busy == 3 and trip.x >= 0.0:
		clip = "Sink"
		at = trip.x
	elif busy == 3 and trip.y >= 0.0:
		clip = "Rise"
		at = trip.y
	elif busy == 3:
		clip = "Slither"  # the modeler's clip if it is there; else Idle, sunk by hand
	elif _rise_t[k] >= 0.0 and not (swinging and GLB_SWING_IMPACT + clock >= 0.0):
		clip = "Rise"  # settling after its grip landed (a swing's strike cuts it short)
		at = _rise_t[k]
	elif act == OctopusBoss.Act.RAGE:
		clip = "Rage"
	elif swinging and GLB_SWING_IMPACT + clock >= 0.0:
		clip = "Swing"
		at = GLB_SWING_IMPACT + clock
	elif guard:
		clip = "Swing"
		at = _guard_t[k]
	elif swinging:
		clip = "PracticeSwing"
		var practice := maxf(act_len - (GLB_SWING_IMPACT - Rules.OCTOPUS_SWING_LAND), 0.05)
		at = clampf(act_time / practice, 0.0, 1.0)  # a fraction, scaled below
	elif (act == OctopusBoss.Act.CLASH or act == OctopusBoss.Act.REEL) and k == _clash_k:
		clip = "Clash"
	elif busy == 4:
		clip = "Heave" if act == OctopusBoss.Act.GRAB else "PracticeSwing"  # hauling a fighter in, or rearing to grab
	elif busy == 2:
		clip = "Heave"
	elif _regrip_t[k] >= 0.0:
		clip = "Regrip"
	elif act == OctopusBoss.Act.STUNNED or act == OctopusBoss.Act.DAZED:
		clip = "Stunned"
	elif act == OctopusBoss.Act.INTERLUDE and p != null and p.has_animation("ClubChange"):
		clip = "ClubChange"  # the Interlude: it changes its clubs, in time with the body
		at = act_time
	if clip != "Regrip":
		_regrip_t[k] = -1.0  # something else took the tentacle over: the club is in hand
	if clip != "Rise" and busy != 3:
		_rise_t[k] = -1.0
	var club := _clubs[k]
	var held := grip == OctopusBoss.Grip.ARMED
	if p != null:
		if not p.has_animation(clip):
			clip = "Idle"
			at = -1.0
		var length := p.get_animation(clip).length
		if clip == "Regrip":
			at = _regrip_t[k]
			held = held and at >= GLB_REGRIP_SHOW * length
			if at >= length:
				_regrip_t[k] = -1.0
		elif clip == "PracticeSwing":
			at *= length
		if clip == "Swing" and guard and at >= length:
			_guard_t[k] = -1.0  # the swat is done
		if clip == "Rise" and at >= length and busy != 3:
			_rise_t[k] = -1.0  # settled: Idle takes over next frame (the Rise ends in Idle's first pose)
		if clip != _tent_clips[k]:
			# Every clip blends in from the last, the ones held at a time set by
			# hand too (HELD_SPEED): nothing cuts or pops.
			p.play(clip, float(TENT_BLENDS.get(clip, TENT_BLEND)), 1.0 if at < 0.0 else HELD_SPEED)
			_tent_clips[k] = clip
		if at >= 0.0:
			p.seek(minf(at, length), false)
		p.advance(delta)
	if club != null:
		club.visible = held


## Tentacle k's trip along the hull with the travel clips (see
## GLB_RISE_GRIP): where it is drawn on the rail (_shown_base) and which clip
## plays: (seconds into Sink, -1) while it sinks, (-1, seconds into Rise) as it
## rises, else (-1, -1) (slithering, or not travelling; _rise_t carries a Rise
## on after it arrives).
func _travel_step(k: int, travelling: bool, left: float, base: Vector2, base_b: Vector2, sink_len: float,
		delta: float) -> Vector2:
	var rim := maxf(base.length(), 1.0)
	if not travelling:
		if _trav_t[k] >= 0.0:
			_trav_t[k] = -1.0
			_rise_t[k] = maxf(_rise_t[k], GLB_RISE_GRIP)  # it has gripped: the Rise settles
			_grip_slap(base)
		elif _rise_t[k] >= 0.0:
			_rise_t[k] += delta
		_shown_base[k] = base
		return Vector2(-1.0, -1.0)
	if _trav_t[k] < 0.0:
		# It lets go: from where it was drawn, to its grip spot `left` s on
		# from the latest snapshot's spot (base_b), in the way it has set off.
		if _shown_base[k] == Vector2.ZERO:
			_shown_base[k] = base
		var from := _shown_base[k].angle()
		var dir := signf(wrapf(base_b.angle() - from, -PI, PI))
		if dir == 0.0:
			return Vector2(0.0, -1.0)  # not off yet: the Sink's first frame
		_trav_t[k] = 0.0
		_trav_from[k] = from
		_trav_to[k] = base_b.angle() + dir * left * Rules.OCTOPUS_TENTACLE_TRAVEL_SPEED / rim
		_trav_sink[k] = minf(sink_len, maxf(left - GLB_RISE_GRIP, 0.0) * 0.5)
		_rise_t[k] = -1.0
	else:
		_trav_t[k] += delta
	var e := _trav_t[k]
	var slither_end := e + maxf(left - GLB_RISE_GRIP, 0.0)  # when its Rise starts, from the start
	var u := clampf((e - _trav_sink[k]) / maxf(slither_end - _trav_sink[k], 0.01), 0.0, 1.0)
	var out := Vector2(-1.0, -1.0)
	if left <= GLB_RISE_GRIP:
		u = 1.0
		out.y = GLB_RISE_GRIP - left
	elif e < _trav_sink[k]:
		u = 0.0
		out.x = e * sink_len / maxf(_trav_sink[k], 0.01)
	_shown_base[k] = Vector2.from_angle(lerp_angle(_trav_from[k], _trav_to[k], smoothstep(0.0, 1.0, u))) * rim
	return out


## Its grip slaps down on the rail at `base` as a tentacle arrives: a wet
## smack, spray off the rail and a small jolt.
func _grip_slap(base: Vector2) -> void:
	var at := Vector3(base.x, _deck_y(base) + Rules.OCTOPUS_TOUCH_HEIGHT + 0.5, base.y)
	_cue("octopus_grip", "", 0.0)
	_shake = maxf(_shake, 0.07)
	_puff(at, 7, 2.2)
	if props != null:
		props.splash(Vector3(base.x * 1.03, 0.3, base.y * 1.03), 6)


func _play_octo(act: int) -> void:
	if _anim == null:
		return
	var clip: String = OCTO_CLIPS[clampi(act, 0, OCTO_CLIPS.size() - 1)]
	if clip == "ClubChange" and not _anim.has_animation(clip):
		clip = "Regrip"
	if not _anim.has_animation(clip):
		clip = "Idle"
	# A sniff at a BLOCKED strike, only over its Idle (anything it does cuts it short).
	if clip != "Idle":
		_sniff = 0.0
	elif _sniff > 0.0 and _anim.has_animation("Sniff"):
		clip = "Sniff"
	if clip != _clip and _anim.has_animation(clip):
		_anim.play(clip, float(BODY_BLENDS.get(clip, BLEND)))
		_clip = clip


func _update_stars_at(head: Vector2, flop: float, act: int, delta: float) -> void:
	var on := act == OctopusBoss.Act.STUNNED or act == OctopusBoss.Act.CLASH
	_stars.visible = on
	var big := 1.8 if act == OctopusBoss.Act.STUNNED else 1.0  # big and plain while Stunned
	if not on:
		return
	var c := Vector3(head.x, Rules.OCTOPUS_HEAD_RADIUS * (2.2 - flop * 0.8), head.y)
	if _head_top != null:
		c = _head_top.global_position + Vector3.UP * 0.6
	for i in _stars.get_child_count():
		var a := _time * 3.0 + TAU * float(i) / float(_stars.get_child_count())
		var st := _stars.get_child(i) as Node3D
		st.position = c + Vector3(cos(a) * 1.2 * big, 0.15 * sin(a * 2.0), sin(a) * 1.2 * big)
		st.scale = Vector3.ONE * big
		st.rotate_y(delta * 4.0)


# --- On the deck ---------------------------------------------------------------------

## A triangle on the deck: each corner lifted onto the tilted deck.
func _tri(p: Array[Vector3], col: Color) -> void:
	for v in p:
		_ground.surface_set_color(col)
		_ground.surface_add_vertex(v + Vector3.UP * _deck_y(Vector2(v.x, v.z)))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color, y := 0.06) -> void:
	var va := Vector3(a.x, y, a.y)
	var vb := Vector3(b.x, y, b.y)
	var vc := Vector3(c.x, y, c.y)
	var vd := Vector3(d.x, y, d.y)
	_tri([va, vb, vc], col)
	_tri([va, vc, vd], col)


func _strip(p0: Vector2, p1: Vector2, half: float, col: Color, y := 0.06) -> void:
	var d := (p1 - p0).normalized() if p1.distance_to(p0) > 0.001 else Vector2.RIGHT
	var n := Vector2(-d.y, d.x) * half
	_quad(p0 + n, p1 + n, p1 - n, p0 - n, col, y)


## Each swing's area: a club's arc (a fan from its rail spot, filling toward
## the rim as its club nears; its edge flashes white while a Club clash would
## win), a bare sweep's much wider fan or a slam's long strip with its
## shockwave's reach, in a harsher red (no clash on those).
func _draw_arcs(s: Array, act: int, clock: float) -> void:
	if act != OctopusBoss.Act.PRACTICE and act != OctopusBoss.Act.SWING:
		return
	var sw: PackedFloat32Array = s[19]
	var kinds: PackedFloat32Array = s[36] if s.size() >= 38 else PackedFloat32Array()
	var length := maxf(float(s[11]), 0.01)
	var near := clampf(1.0 + clock / length, 0.0, 1.0)
	for j in range(0, sw.size() - 6, 7):
		var lash := int(kinds[j / 7]) if j / 7 < kinds.size() else OctopusBoss.Lash.CLUB
		var base := Vector2(sw[j + 5], sw[j + 6])  # its grip spot (the tentacle may still be on its way)
		var aim := Vector2(sw[j + 1], sw[j + 2])
		var reach := sw[j + 4]
		var window := lash == OctopusBoss.Lash.CLUB and absf(clock) <= Rules.OCTOPUS_CLASH_WINDOW
		var col := ARC_COL if lash == OctopusBoss.Lash.CLUB else LASH_COL
		var fill := col
		fill.a = 0.12 + 0.3 * near if act == OctopusBoss.Act.PRACTICE else 0.55
		if lash != OctopusBoss.Lash.CLUB:
			fill.a = (0.18 + 0.4 * near) * (0.85 + 0.15 * sin(_time * lerpf(6.0, 20.0, near))) \
				if act == OctopusBoss.Act.PRACTICE else 0.7
		var edge := CLASH_COL if window else col
		edge.a = 0.95 if window else 0.5 + 0.4 * near
		if lash == OctopusBoss.Lash.SLAM:
			var to := base + aim * reach
			var wave := Color(col, 0.08 + 0.15 * near)
			_strip(base, to, Rules.OCTOPUS_SLAM_HALF_WIDTH + Rules.OCTOPUS_SLAM_WAVE, wave, 0.05)
			_strip(base, base.lerp(to, 0.3 + 0.7 * near), Rules.OCTOPUS_SLAM_HALF_WIDTH, fill, 0.06)
			var side := Vector2(-aim.y, aim.x) * Rules.OCTOPUS_SLAM_HALF_WIDTH
			_edge_strip(base + side, to + side, 0.09, edge, 0.07)
			_edge_strip(base - side, to - side, 0.09, edge, 0.07)
			continue
		var half := deg_to_rad(Rules.OCTOPUS_SWEEP_HALF_ARC_DEG if lash == OctopusBoss.Lash.SWEEP
			else Rules.OCTOPUS_SWING_HALF_ARC_DEG)
		var steps := 20 if lash == OctopusBoss.Lash.SWEEP else 14
		for n in steps:
			var a0 := -half + 2.0 * half * float(n) / steps
			var a1 := -half + 2.0 * half * float(n + 1) / steps
			var d0 := aim.rotated(a0)
			var d1 := aim.rotated(a1)
			var r := reach * (0.3 + 0.7 * near)
			_tri([Vector3(base.x, 0.05, base.y), Vector3(base.x + d0.x * r, 0.05, base.y + d0.y * r),
				Vector3(base.x + d1.x * r, 0.05, base.y + d1.y * r)], fill)
			if lash != OctopusBoss.Lash.CLUB:
				_quad(base + d0 * (reach - 0.32), base + d1 * (reach - 0.32), base + d1 * (reach + 0.07),
					base + d0 * (reach + 0.07), OUTLINE, 0.065)
			_quad(base + d0 * (reach - 0.25), base + d1 * (reach - 0.25), base + d1 * reach, base + d0 * reach, edge, 0.07)
		_edge_strip(base, base + aim.rotated(-half) * reach, 0.09, edge, 0.07)
		_edge_strip(base, base + aim.rotated(half) * reach, 0.09, edge, 0.07)


## Chip shots: a short dashed aim line while it lines one up, then the golf
## ball: a dimpled white ball with a red brand mark, spinning as it rolls (or
## flies back), with a soft shadow and a fading streak behind it on the deck.
func _draw_chips(fa: PackedFloat32Array, ch: PackedFloat32Array, t: float) -> void:
	for c: Dictionary in _balls.values():
		c["seen"] = false
	var r := Rules.OCTOPUS_CHIP_RADIUS * BALL_SCALE
	for i in range(0, ch.size() - 6, 7):
		var serial := int(ch[i])
		var st := int(ch[i + 1])
		var at := Vector2(ch[i + 2], ch[i + 3])
		for j in range(0, fa.size() - 6, 7):
			if int(fa[j]) == serial and int(fa[j + 1]) == st:
				at = Vector2(fa[j + 2], fa[j + 3]).lerp(at, t)
		var d := Vector2(ch[i + 4], ch[i + 5])
		if st == OctopusBoss.Chip.AIM:
			var col := Color(CHIP_COL, 0.45 + 0.45 * absf(sin(_time * 14.0)))
			var u := 0.0
			while u < Rules.OCTOPUS_CHIP_LINE:
				_edge_strip(at + d * u, at + d * minf(u + 0.35, Rules.OCTOPUS_CHIP_LINE), 0.09, col, 0.08)
				u += 0.6
		if not _balls.has(serial):
			_balls[serial] = _make_ball(r)
		var c: Dictionary = _balls[serial]
		c["seen"] = true
		var node: Node3D = c["node"]
		var hop := 0.0
		if st == OctopusBoss.Chip.BACK:
			hop = BALL_HOP * absf(sin(ch[i + 6] * 6.0))
		node.position = Vector3(at.x, _deck_y(at) + r + hop, at.y)
		_place_putter(c, st, at, d)
		if st != OctopusBoss.Chip.AIM:
			# Rolling (or sent back): it spins about the axis across its way.
			var axis := Vector3(d.y, 0.0, -d.x).normalized() * (-1.0 if st == OctopusBoss.Chip.BACK else 1.0)
			var speed := Rules.OCTOPUS_CHIP_RETURN_SPEED if st == OctopusBoss.Chip.BACK else Rules.OCTOPUS_CHIP_SPEED
			var spin: Node3D = c["spin"]
			spin.transform.basis = Basis(axis, speed * _delta / r) * spin.transform.basis
			spin.transform.basis = spin.transform.basis.orthonormalized()
			# The streak behind it, fading and narrowing.
			var back := -d if st == OctopusBoss.Chip.ROLL else d
			var segs := 6
			for n in segs:
				var u0 := float(n) / segs
				var u1 := float(n + 1) / segs
				_strip(at + back * (r * 0.5 + BALL_TRAIL * u0), at + back * (r * 0.5 + BALL_TRAIL * u1),
					r * 0.7 * (1.0 - u0 * 0.8), Color(1.0, 1.0, 0.95, 0.45 * (1.0 - u0)), 0.085)
		# A soft shadow under it (fainter and wider in the air).
		var lift := clampf(hop / BALL_HOP, 0.0, 1.0)
		_disc(at, r * (1.15 + 0.4 * lift), Color(0.0, 0.0, 0.0, 0.18 * (1.0 - 0.5 * lift)), 0.075)
		_disc(at, r * (0.8 + 0.3 * lift), Color(0.0, 0.0, 0.0, 0.25 * (1.0 - 0.5 * lift)), 0.078)
	for serial: int in _balls.keys():
		var c: Dictionary = _balls[serial]
		if not bool(c["seen"]):
			(c["node"] as Node3D).queue_free()
			if c.has("putter"):
				(c["putter"] as Node3D).queue_free()
			_balls.erase(serial)


func _make_ball(r: float) -> Dictionary:
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	var spin := Node3D.new()
	root.add_child(spin)
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	mi.mesh = sphere
	mi.material_override = _ball_mat
	spin.add_child(mi)
	return {"node": root, "spin": spin, "seen": true}


## Goalies: a golfed-back barrel's catch point (where an armed tentacle will
## swat it away), a warm ring over a dark outline, and a dashed reach from the
## tentacle's grip to it.
func _draw_goalies(s: Array) -> void:
	var bf: PackedFloat32Array = s[29]
	var tents: PackedFloat32Array = s[18]
	for i in range(0, bf.size() - 9, 10):
		var k := int(bf[i + 7])
		if int(bf[i + 1]) != OctopusBoss.Barrel.RETURNED or k < 0 or tents.size() < k * 7 + 7:
			continue
		var at := Vector2(bf[i + 8], bf[i + 9])
		var base := Vector2(tents[k * 7], tents[k * 7 + 1])
		var col := Color(GOALIE_COL, 0.75 + 0.25 * absf(sin(_time * 18.0)))
		_annulus(at, GOALIE_RING, 0.22 + OUTLINE_PAD * 2.0, OUTLINE, 0.095)
		_annulus(at, GOALIE_RING, 0.22, col, 0.1)
		var x := Vector2(0.55, 0.55)
		_edge_strip(at - x, at + x, 0.08, col, 0.1)
		_edge_strip(at + Vector2(-x.x, x.y), at + Vector2(x.x, -x.y), 0.08, col, 0.1)
		var length := base.distance_to(at)
		var d := (at - base) / maxf(length, 0.01)
		var u := 0.4
		while u < length - GOALIE_RING:
			_edge_strip(base + d * u, base + d * minf(u + 0.4, length - GOALIE_RING), 0.07, col, 0.1)
			u += 0.8


## A grab: its circle pulsing, tightening as the tentacle comes down; while it
## drags a fighter, a line from its rail spot to the fighter.
func _draw_grab(s: Array, act: int, act_time: float) -> void:
	var g: PackedFloat32Array = s[34]
	var k := int(g[0])
	var held := k >= 0 and act == OctopusBoss.Act.GRAB
	if not held:
		_place_wrap(false, Vector2.ZERO, Vector2.ZERO)
	if k < 0:
		return
	var at := Vector2(g[2], g[3])
	if act == OctopusBoss.Act.GRAB_WINDUP:
		var near := clampf(act_time / maxf(float(s[11]), 0.01), 0.0, 1.0)
		var pulse := absf(sin(_time * lerpf(6.0, 18.0, near)))
		# The whole circle fills as the tentacle comes down; a bright rim over a
		# dark one; a ring closing in on the spot.
		_disc(at, Rules.OCTOPUS_GRAB_RADIUS, Color(GRAB_COL, 0.12 + 0.35 * near * (0.7 + 0.3 * pulse)), 0.08)
		_annulus(at, Rules.OCTOPUS_GRAB_RADIUS, 0.3 + OUTLINE_PAD * 2.0, OUTLINE, 0.085)
		_annulus(at, Rules.OCTOPUS_GRAB_RADIUS, 0.3, Color(GRAB_COL, 0.75 + 0.25 * pulse), 0.09)
		_annulus(at, Rules.OCTOPUS_GRAB_RADIUS * (1.0 - 0.8 * near), 0.14, Color(1.0, 0.95, 0.8, 0.5 + 0.5 * near), 0.095)
	elif act == OctopusBoss.Act.GRAB:
		var tents: PackedFloat32Array = s[18]
		var b := Vector2(tents[k * 7], tents[k * 7 + 1])
		var id := int(g[1])
		var drawn: Variant = _drawn_at.get(id)
		var hold := Vector2((drawn as Vector3).x, (drawn as Vector3).z) if drawn is Vector3 else at
		_place_wrap(true, hold, b, id)
		if _clubs[k] != null:
			_clubs[k].visible = false  # its whole end is round the fighter
		if _wrap == null:
			_edge_strip(b, at, 0.25, Color(GRAB_COL, 0.8), 0.08)
		_annulus(at, 0.9, 0.18 + OUTLINE_PAD * 2.0, OUTLINE, 0.085)
		_annulus(at, 0.9, 0.18, Color(GRAB_COL, 0.8 + 0.2 * sin(_time * 10.0)), 0.09)


## A wave building over the low rail: the low side marked, chevrons pointing
## seaward, pulsing faster as it is about to break.
func _draw_wave(s: Array) -> void:
	var w: PackedFloat32Array = s[35]
	if float(w[0]) <= 0.0:
		return
	var dir := Vector2(w[1], w[2])
	var rim := float(s[12])
	var near := 1.0 - clampf(float(w[0]) / Rules.OCTOPUS_WAVE_WARN, 0.0, 1.0)
	var col := Color(WAVE_COL, 0.15 + 0.3 * near + 0.15 * absf(sin(_time * lerpf(5.0, 15.0, near))))
	var across := Vector2(-dir.y, dir.x)
	var from := rim * Rules.OCTOPUS_WAVE_FROM
	var steps := 8
	for n in steps:
		var a := from + (rim - from) * float(n) / steps
		var b := from + (rim - from) * float(n + 1) / steps
		var ha := sqrt(maxf(0.0, rim * rim - a * a))
		var hb := sqrt(maxf(0.0, rim * rim - b * b))
		_quad(dir * a - across * ha, dir * b - across * hb, dir * b + across * hb, dir * a + across * ha, col, 0.075)
	var hf := sqrt(maxf(0.0, rim * rim - from * from))
	_edge_strip(dir * from - across * hf, dir * from + across * hf, 0.12, Color(WAVE_COL, 0.6 + 0.4 * near), 0.078)
	var c := Color(WAVE_COL, 0.6 + 0.4 * near)
	_wave_slide = fmod(_wave_slide + _delta * lerpf(0.6, 1.6, near), 1.0)
	for m in 10:
		# Two rows of chevrons sliding seaward (where it will shove fighters).
		var slide := fmod(_wave_slide + (0.5 if m >= 5 else 0.0), 1.0)
		var out := from + 0.6 + slide * maxf(rim - from - 1.5, 0.5)
		var side := (float(m % 5) - 2.0) * 2.5
		if absf(side) > sqrt(maxf(0.0, rim * rim - out * out)) - 0.8:
			continue  # past the rail there
		var p := dir * out + across * side
		c.a = (0.6 + 0.4 * near) * sin(slide * PI)
		_tri([Vector3(p.x + across.x * 0.6, 0.08, p.y + across.y * 0.6), Vector3(p.x - across.x * 0.6, 0.08, p.y - across.y * 0.6),
			Vector3(p.x + dir.x * 0.9, 0.08, p.y + dir.y * 0.9)], c)


## The rail it is about to pull down (Telegraph), and the low side while it heaves.
func _draw_heave(s: Array, act: int) -> void:
	var left := float(s[14])
	if act != OctopusBoss.Act.HEAVE_WINDUP and left <= 0.0:
		return
	var dir := Vector2(float(s[15]), float(s[16]))
	var rim := float(s[12])
	var col := HEAVE_COL
	col.a = 0.35 + 0.3 * absf(sin(_time * 8.0)) if act == OctopusBoss.Act.HEAVE_WINDUP else 0.28
	var span := deg_to_rad(40.0)
	var steps := 10
	for n in steps:
		var a0 := dir.angle() - span + 2.0 * span * float(n) / steps
		var a1 := dir.angle() - span + 2.0 * span * float(n + 1) / steps
		_quad(Vector2.from_angle(a0) * (rim - 1.6), Vector2.from_angle(a1) * (rim - 1.6),
			Vector2.from_angle(a1) * rim, Vector2.from_angle(a0) * rim, col, 0.08)


## The ink: each round puddle (glossy purple-black, with a splashed, lobed
## edge, ripples running out over it and a glint wandering on it; it spreads
## as it lands and shrinks as it dries), the target circle while it rears and
## while the blob is in the air (warm, over a dark outline, filling as the
## landing nears), and the blob itself arcing there with its shadow under it.
func _draw_ink(s: Array, act: int, act_time: float, a: Array, b: Array, t: float) -> void:
	var ink: PackedFloat32Array = s[20]
	for n in range(ink.size() / 5, _puddles.size()):
		_puddles[n].visible = false
	for i in range(0, ink.size() - 4, 5):
		var c := Vector2(ink[i], ink[i + 1])
		var r := ink[i + 2]
		var age := ink[i + 4]
		var sd := c.x * 3.1 + c.y * 1.7
		_puddle(i / 5, c, r, sd)
		for n in 2:
			# Ripples running outward.
			var k := fmod(_time * 0.5 + float(n) * 0.5 + sd, 1.0)
			_annulus(c, r * (0.2 + 0.7 * k), 0.08, Color(INK_SHEEN, INK_SHEEN.a * (1.0 - k) * 1.6), 0.058)
		if age < Rules.OCTOPUS_INK_SPREAD:
			# The splash ring as it lands and spreads.
			var k := age / Rules.OCTOPUS_INK_SPREAD
			_annulus(c, r * 1.05, 0.3 * (1.0 - k), Color(0.02, 0.0, 0.05, 0.8 * (1.0 - k)), 0.059)
	var sq: PackedFloat32Array = s[25]
	var sb: PackedFloat32Array = b[25]
	var sa: PackedFloat32Array = a[25] if (a[25] as PackedFloat32Array).size() >= 9 else sb
	var flying := sb.size() >= 9 and sb[8] > 0.0
	var aiming := act == OctopusBoss.Act.INK_WINDUP and sq.size() >= 4
	var total := Rules.OCTOPUS_INK_WINDUP + Rules.OCTOPUS_INK_FLIGHT
	if aiming:
		_draw_ink_target(Vector2(sq[2], sq[3]), clampf(act_time / total, 0.0, 1.0))
	_blob.visible = flying
	if not flying:
		return
	var left := lerpf(sa[8] if sa[8] > 0.0 else sb[8], sb[8], t)
	var from := Vector2(sb[4], sb[5])
	var to := Vector2(sb[6], sb[7])
	var u := clampf(1.0 - left / Rules.OCTOPUS_INK_FLIGHT, 0.0, 1.0)
	_draw_ink_target(to, (Rules.OCTOPUS_INK_WINDUP + u * Rules.OCTOPUS_INK_FLIGHT) / total)
	var at := from.lerp(to, u)
	var y := lerpf(BLOB_MOUTH_Y, _deck_y(to) + BLOB_SIZE * 0.5, u) + 4.0 * BLOB_ARC * u * (1.0 - u)
	_blob.position = Vector3(at.x, y, at.y)
	# Wobbling, stretched along its flight.
	var vy := 4.0 * BLOB_ARC * (1.0 - 2.0 * u) + _deck_y(to) - BLOB_MOUTH_Y
	var vel := Vector3(to.x - from.x, vy, to.y - from.y).normalized()
	var wob := 1.0 + 0.12 * sin(_time * 30.0)
	var basis := Basis.looking_at(vel if absf(vel.y) < 0.99 else Vector3.FORWARD)
	_blob.transform.basis = basis * Basis.from_scale(Vector3(BLOB_SIZE * wob, BLOB_SIZE / wob, BLOB_SIZE * 1.35))
	# Its shadow on the deck: smaller and darker as it comes down.
	var hk := clampf(y / (BLOB_ARC + BLOB_MOUTH_Y), 0.0, 1.0)
	_disc(at, BLOB_SIZE * (1.6 - 0.7 * (1.0 - hk)), Color(0.0, 0.0, 0.0, 0.2 + 0.35 * (1.0 - hk)), 0.07)


## Puddle n: a quad lying on the tilted deck at c, drawn by
## PUDDLE_SHADER as glossy oily ink with a lobed edge and a soaked rim.
func _puddle(n: int, c: Vector2, r: float, seed: float) -> void:
	while _puddles.size() <= n:
		if _puddle_mat == null:
			var sh := Shader.new()
			sh.code = PUDDLE_SHADER
			_puddle_mat = ShaderMaterial.new()
			_puddle_mat.shader = sh
			_puddle_mat.render_priority = -1  # under the Telegraphs drawn over it
		var q := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.0, 2.0)
		q.mesh = pm
		q.material_override = _puddle_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.top_level = true
		add_child(q)
		_puddles.append(q)
	var q := _puddles[n]
	q.visible = r > 0.01
	var half := r * PUDDLE_PAD
	var y := _deck_y(c)
	# Lying on the deck: its slope from the heights either side.
	var dx := (_deck_y(c + Vector2(1, 0)) - _deck_y(c - Vector2(1, 0))) * 0.5
	var dz := (_deck_y(c + Vector2(0, 1)) - _deck_y(c - Vector2(0, 1))) * 0.5
	var up := Vector3(-dx, 1.0, -dz).normalized()
	var x := Vector3(1, dx, 0).normalized()
	var z := x.cross(up).normalized()
	q.global_transform = Transform3D(Basis(x * half, up, z * half), Vector3(c.x, y + 0.055, c.y))
	q.set_instance_shader_parameter("seed", seed)


## The ink's target circle (the Telegraph): k 0 as it rears .. 1 as it lands.
func _draw_ink_target(at: Vector2, k: float) -> void:
	var r := Rules.OCTOPUS_INK_SPLAT_RADIUS
	var col := Color(INK_TARGET_COL, 0.7 + 0.3 * absf(sin(_time * lerpf(6.0, 20.0, k))))
	_disc(at, r * k, Color(INK_TARGET_COL, 0.12 + 0.2 * k), 0.062)
	_annulus(at, r, 0.24 + OUTLINE_PAD * 2.0, OUTLINE, 0.064)
	_annulus(at, r, 0.24, col, 0.068)
	_annulus(at, r * 0.35, 0.1 + OUTLINE_PAD * 2.0, OUTLINE, 0.064)
	_annulus(at, r * 0.35, 0.1, col, 0.068)
	for n in 4:
		var d := Vector2.from_angle(TAU * float(n) / 4.0 + PI / 4.0)
		_edge_strip(at + d * r * 0.55, at + d * r * 0.85, 0.08, col, 0.068)


## Knocked-away clubs: arcing through the air, then lying on the planks.
func _draw_loose(cl: PackedFloat32Array) -> void:
	var n := int(cl.size() / 3.0)
	while _loose.size() < n:
		var c := Node3D.new()
		c.top_level = true
		add_child(c)
		if _club_prop != null:
			# The modelled club lies along its +X, its middle LOOSE_PROP_MID in.
			var prop := _club_prop.instantiate() as Node3D
			prop.position = Vector3(-LOOSE_PROP_MID, 0.0, 0.0)
			c.add_child(prop)
		else:
			ModelKit.part(c, ModelKit.cyl(0.05, 0.05, 2.0), _club_mat, Vector3(0, 0.06, 0), Vector3(0, 0, PI / 2))
			ModelKit.part(c, ModelKit.box(Vector3(0.18, 0.22, 0.5)), _club_mat, Vector3(1.0, 0.1, 0.15))
		_loose.append(c)
	for i in _loose.size():
		var c := _loose[i]
		c.visible = i < n
		if i >= n:
			continue
		var fly := cl[i * 3 + 2]
		var k := 1.0 - fly / Rules.OCTOPUS_CLUB_FLIGHT
		var on := Vector2(cl[i * 3], cl[i * 3 + 1])
		c.position = Vector3(on.x, _deck_y(on) + (4.0 * k * (1.0 - k) * 3.0 if fly > 0.0 else 0.0), on.y)
		c.rotation = Vector3(0, float(i) * 1.7 + (_time * 12.0 if fly > 0.0 else 0.0), 0)


# --- Events ------------------------------------------------------------------------

## Its own sound if made yet ("octopus_<what>"), else an older one.
## Plays its own sound at its level from docs/audio.md (CUE_DB, a little
## pitch spread from CUE_PITCH), or `fallback` at volume_db and pitch while
## the file is missing.
func _cue(sound: String, fallback: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sfx != null and sfx.has(sound):
		var spread := float(CUE_PITCH.get(sound, 0.0))
		_play(sound, float(CUE_DB.get(sound, 0.0)), 1.0 + randf_range(-spread, spread))
	elif fallback != "":
		_play(fallback, volume_db, pitch)


func on_event(ev: Dictionary) -> void:
	var at := Vector3(float(ev.get("x", 0.0)), 0.3, float(ev.get("z", 0.0)))
	match String(ev["t"]):
		"boss_hit":
			_flinch(Vector2(at.x, at.z), int(ev.get("by", -1)), bool(ev.get("stun", false)), int(ev.get("part", -2)))
			_flash = 1.0 if bool(ev.get("stun", false)) else 0.35
			if bool(ev.get("stun", false)):
				_play("hit_full", -4.0, 0.8)
				_shake = maxf(_shake, clampf(float(ev.get("dmg", 0.0)) / 60.0, 0.06, 0.3))
			else:
				_play("brace", -6.0, 0.9)  # a rubbery thud
		"octopus_practice":
			_cue("octopus_practice", "swing_charge", -6.0, 0.8)
		"octopus_swing":
			_cue("octopus_swing", "intro_rush_short", -3.0, 0.9)
		"octopus_hit":
			_play("hit_full", 0.0, 0.7 if not bool(ev.get("slap", false)) else 1.1)
			_shake = maxf(_shake, 0.12 if bool(ev.get("slap", false)) else 0.3)
		"octopus_clash":
			_clash_pending = true
			_clash_k = int(ev.get("k", -1))
			if _glb and _clash_k >= 0 and _clash_k < _clubs.size() and _clubs[_clash_k] != null:
				_clubs[_clash_k].visible = false  # knocked away: it flies on as a loose club
			_cue("octopus_clash", "twist_gong", 0.0, 1.6)
			var big := bool(ev.get("big", true))
			_shake = maxf(_shake, 0.6 if bool(ev.get("double", false)) else (0.5 if big else 0.3))
			_flash = 1.0
			_splinters(at + Vector3(0, 0.6, 0), 10 if big else 6)
			if props != null:
				props.pop("CLANG!" if not bool(ev.get("double", false)) else "DOUBLE CLANG!", at, Color("fff3b0"), 96,
					OctopusProps.POP_LIFT_HIGH)
				if big and _monocle_off <= 0.0:
					if _monocle != null and _monocle.is_inside_tree():
						props.fling_monocle(_monocle.global_position)  # the stand-in's
					elif _touch != null:
						props.fling_monocle(_touch.monocle_position())  # the .glb's monocle is a bone
			if big:
				_monocle_off = MONOCLE_OFF
		"octopus_tink":
			_tink_pending = true
			_cue("octopus_tink", "brace", -4.0, 1.6)
			if _sniff_wait <= 0.0 and _anim != null and _anim.has_animation("Sniff"):
				_sniff = _anim.get_animation("Sniff").length
				_sniff_wait = SNIFF_GAP
			if props != null:
				props.pop("BLOCKED", at, Color(0.9, 0.93, 1.0), 60, OctopusProps.POP_LIFT_HIGH)
		"octopus_crab_out":
			_cue("octopus_crab_out", "", -4.0)
		"octopus_crab_hit":
			_cue("octopus_crab_hit", "hit_1", -2.0, 1.5)
			_splinters(at + Vector3(0, 0.4, 0), 3)
		"octopus_crab_overboard":
			_cue("octopus_crab_overboard", "knockback", -4.0, 1.3)
			if props != null:
				props.splash(Vector3(at.x, -0.2, at.z), 10)
		"octopus_crab_delivered":
			_cue("octopus_crab_delivered", "", -4.0)
			if props != null:
				props.crab_delivered(int(ev.get("s", -1)), Vector2(at.x, at.z))
		"octopus_tee_up":
			_cue("octopus_tee_up", "swing_charge", -8.0, 0.7)
		"octopus_fore":
			_cue("octopus_fore", "intro_rush_short", -2.0, 1.2)
			if props != null:
				props.pop("FORE!", at, Color("ffb347"), 88)
		"octopus_barrel_hit":
			_cue("octopus_barrel_hit", "hit_full", 0.0, 0.8)
			_shake = maxf(_shake, 0.25)
		"octopus_barrel_returned":
			_cue("octopus_barrel_returned", "hit_full", 0.0, 1.2)
			if props != null:
				props.pop("GOLFED!", at, Color("b8ffcf"), 72, OctopusProps.POP_LIFT_HIGH)
		"octopus_barrel_smash":
			_cue("octopus_barrel_smash", "tile_smash", 0.0, 0.8)
			_shake = maxf(_shake, 0.45)
			_flash = 1.0
			_splinters(at + Vector3(0, 1.5, 0), 14)
		"octopus_barrel_overboard":
			_cue("octopus_barrel_overboard", "knockback", -6.0, 0.8)
			if props != null:
				props.splash(Vector3(at.x, -0.2, at.z), 12)
		"octopus_back_nine":
			_cue("octopus_back_nine", "twist_gong", -2.0, 0.9)
		"octopus_ink_spit":
			_cue("octopus_ink_spit", "cheese_splat", -4.0, 0.7)
		"octopus_ink":
			_cue("octopus_ink", "cheese_splat", 0.0, 0.8)
			_shake = maxf(_shake, 0.12)
			if props != null:
				props.ink_splat(Vector3(at.x, _deck_y(Vector2(at.x, at.z)), at.z))
		"octopus_goalie":
			var gk := int(ev.get("k", -1))
			if gk >= 0 and gk < _guard_t.size():
				_guard_t[gk] = maxf(0.0, GLB_SWING_IMPACT - float(ev.get("w", 0.3)))
				var gb := Vector2(_tentacles[gk].global_position.x, _tentacles[gk].global_position.z)
				var to := Vector2(at.x, at.z) - gb
				_guard_face[gk] = to.normalized() if to.length() > 0.01 else Vector2.ZERO
		"octopus_annoyed":
			_cue("octopus_tink", "brace", -2.0, 0.7)
			_puff(at + Vector3.UP * 0.8, 10, 2.0)
			if props != null:
				props.pop("ANNOYED!", at, Color("ff7a4a"), 84, OctopusProps.POP_LIFT_HIGH)
		"octopus_barrel_swat":
			_cue("octopus_barrel_swat", "hit_full", 0.0, 1.3)
			_shake = maxf(_shake, 0.15)
			if props != null:
				props.pop("SWATTED!", at, Color("ffb070"), 72, OctopusProps.POP_LIFT_HIGH)
		"octopus_ink_hit":
			# No sound of its own: the toxic ink's acid fizz on the fighter.
			_cue("octopus_ink_sizzle", "cheese_splat", -2.0, 1.1)
		"octopus_club_land":
			_cue("octopus_club_land", "tile_smash", -6.0, 1.4)
		"octopus_club_whack":
			_play("hit_1", -2.0, 1.3)
		"octopus_club_splash":
			_play("splash" if sfx != null and sfx.has("splash") else "knockback", -4.0, 1.0)
			_puff(at, 10, 2.5)
		"octopus_sever":
			_cue("octopus_sever", "smash_whistle", -2.0, 1.2)
			_shake = maxf(_shake, 0.3)
			_puff(at, 14, 3.0)
		"octopus_heave":
			_cue("octopus_heave", "ground_quake", -4.0, 0.7)
		"octopus_heave_pull":
			_shake = maxf(_shake, 0.25)
			_puff(Vector3(float(ev["x"]), 0.2, float(ev["z"])), 16, 3.5)
		"octopus_ink_windup":
			_play("swing_charge", -10.0, 1.4)
		"octopus_regrip":
			var rk := int(ev.get("k", -1))
			if _glb and rk >= 0 and rk < _regrip_t.size():
				_regrip_t[rk] = 0.0
			if sfx == null or not sfx.has("octopus_crab_delivered"):
				_cue("octopus_regrip", "pingpong_pok", -6.0, 0.8)  # a crab's delivery sounds in its place
		"octopus_stunned":
			_cue("octopus_stunned", "smash_twinkle", -4.0, 0.8)
			_shake = maxf(_shake, 0.35)
			_flash = 1.0
			_puff(at, 18, 3.0)
			if props != null:
				# Out over the deck in front of its head, clear of the Boss bar above it.
				var inward := -Vector3(at.x, 0.0, at.z).normalized() if Vector2(at.x, at.z).length() > 0.1 else Vector3.BACK
				props.pop("STUNNED!", at + inward * STUNNED_POP_IN, Color("ffe066"), 120)
		"octopus_rage":
			_glitch = GLITCH_TIME  # one eye flickers green, a moment (LAO-9000's hand)
			_play("twist_gong", 0.0, 0.7)
			_shake = maxf(_shake, 0.5)
		# Round 3: busier. Its own sounds when made (docs/boss-octopus.md), older ones meanwhile.
		"octopus_sweep_windup":
			_cue("octopus_sweep_windup", "swing_charge", -4.0, 0.6)
		"octopus_sweep":
			_cue("octopus_sweep", "intro_rush_short", 0.0, 0.7)
			_shake = maxf(_shake, 0.2)
		"octopus_slam_windup":
			_cue("octopus_slam_windup", "swing_charge", -4.0, 0.5)
		"octopus_slam":
			_cue("octopus_slam", "ground_quake", 0.0, 1.1)
			_shake = maxf(_shake, 0.45)
			_puff(at, 18, 3.5)
		"octopus_grab_windup":
			_cue("octopus_grab_windup", "swing_charge", -6.0, 0.7)
		"octopus_grab":
			_cue("octopus_grab", "cheese_splat", -2.0, 0.6)
		"octopus_grab_miss":
			_cue("octopus_grab_miss", "brace", -6.0, 0.7)
		"octopus_grab_free":
			_cue("octopus_grab_free", "hit_full", -2.0, 1.3)
			if props != null:
				props.pop("FREED!", at, Color("e6c6ff"), 64)
		"octopus_grab_bite":
			_cue("octopus_grab_bite", "hit_full", 0.0, 0.6)
			_shake = maxf(_shake, 0.3)
		"octopus_chip_aim":
			_cue("octopus_chip_aim", "", -8.0)
		"octopus_chip":
			_cue("octopus_chip", "pingpong_pok", -4.0, 1.2)
		"octopus_chip_hit":
			_cue("octopus_chip_hit", "hit_1", -3.0, 1.4)
		"octopus_chip_returned":
			_cue("octopus_chip_returned", "pingpong_pok", 0.0, 1.5)
		"octopus_chip_smash":
			_cue("octopus_chip_smash", "brace", 0.0, 1.3)
		"octopus_chip_gone":
			_cue("octopus_chip_gone", "", -8.0)
		"octopus_crab_nip":
			_cue("octopus_crab_nip", "hit_1", -6.0, 1.8)
		"octopus_wave_warn":
			_cue("octopus_wave_warn", "ground_quake", -8.0, 0.6)
		"octopus_wave":
			_cue("octopus_wave", "knockback", -2.0, 0.6)
			if props != null:
				props.splash(Vector3(at.x, 0.3, at.z), 14)
		"octopus_defeated":
			_cue("octopus_defeated", "smash_whistle", -2.0, 0.5)
			_shake = maxf(_shake, 0.5)
			_puff(at, 24, 4.0)


# --- Round 2: alive tentacles, the glowing club, the timing ring, tee lanes ---------

func j_of(k: int, swings: PackedFloat32Array) -> int:
	for n in range(0, swings.size() - 6, 7):
		if int(swings[n]) == k:
			return n
	return -1


## Tentacle k sinking below the rail while it travels and rising once there
## (eased), its wake in the water meanwhile, and a splash as it breaks the
## surface either way. Returns how far under it is (0..1, eased).
func _sink_step(k: int, travelling: bool, base: Vector2) -> float:
	if k >= _sunk.size():
		return 0.0
	var was := _sunk[k]
	_sunk[k] = move_toward(was, 1.0 if travelling else 0.0, SINK_RATE * _delta)
	if props != null:
		if (was < 0.5) != (_sunk[k] < 0.5):
			props.splash(Vector3(base.x * 1.04, 0.0, base.y * 1.04), 8)
		props.wake(k, base, _sunk[k] > 0.5, _delta)
	return smoothstep(0.0, 1.0, _sunk[k])


## Tentacle k's club glows and pulses while it swings (the thing to hit),
## faster and brighter as it nears its landing.
func _glow(k: int, on: bool, clock: float) -> void:
	if k >= _club_meshes.size():
		return
	var near := clampf(1.0 + clock / RING_TIME, 0.0, 1.0) if on else 0.0
	if on:
		_glow_mat.albedo_color.a = 0.35 + 0.45 * near + 0.2 * sin(_time * lerpf(8.0, 22.0, near))
	for m: MeshInstance3D in _club_meshes[k]:
		m.material_overlay = _glow_mat if on else null


## The timing ring: round each armed swing's landing spot, closing in as the
## club comes down and meeting it as it lands, gold inside the Club clash
## window (a tick sounds as it turns gold).
func _draw_ring(s: Array, act: int, clock: float) -> void:
	if act != OctopusBoss.Act.PRACTICE and act != OctopusBoss.Act.SWING:
		return
	if clock < -RING_TIME or clock > Rules.OCTOPUS_CLASH_WINDOW:
		return
	var tents: PackedFloat32Array = s[18]
	var sw: PackedFloat32Array = s[19]
	var gold := absf(clock) <= Rules.OCTOPUS_CLASH_WINDOW
	if gold and _ring_said != int(s[22]):
		_ring_said = int(s[22])
		_cue("octopus_clash_ring", "", -6.0)
	var k01 := clampf(-clock / RING_TIME, 0.0, 1.0)
	var r := lerpf(RING_TO, RING_FROM, k01 * k01)
	for j in range(0, sw.size() - 6, 7):
		var k := int(sw[j])
		if int(tents[k * 7 + 4]) != OctopusBoss.Grip.ARMED:
			continue
		var land := Vector2(sw[j + 5], sw[j + 6]) + Vector2(sw[j + 1], sw[j + 2]) * Rules.OCTOPUS_SWING_ARM
		var col := RING_GOLD if gold else TIMING_COL
		col.a *= 0.55 + 0.45 * (1.0 - k01)
		_annulus(land, r, 0.28 if not gold else 0.45, col, 0.09)
		# The target the ring closes on.
		_annulus(land, RING_TO, 0.08, Color(RING_GOLD, 0.6), 0.085)


## A bright strip over a slightly wider dark one, so its edges read on any
## ground.
func _edge_strip(p0: Vector2, p1: Vector2, half: float, col: Color, y := 0.06) -> void:
	var d := (p1 - p0).normalized() * OUTLINE_PAD if p1.distance_to(p0) > 0.001 else Vector2.ZERO
	_strip(p0 - d, p1 + d, half + OUTLINE_PAD, Color(OUTLINE, OUTLINE.a * clampf(col.a * 1.3, 0.0, 1.0)), y - 0.004)
	_strip(p0, p1, half, col, y)


## A filled circle on the deck.
func _disc(c: Vector2, r: float, col: Color, y: float) -> void:
	var steps := 32
	for n in steps:
		var d0 := Vector2.from_angle(TAU * float(n) / steps) * r
		var d1 := Vector2.from_angle(TAU * float(n + 1) / steps) * r
		_tri([Vector3(c.x, y, c.y), Vector3(c.x + d0.x, y, c.y + d0.y), Vector3(c.x + d1.x, y, c.y + d1.y)], col)


func _annulus(c: Vector2, r: float, w: float, col: Color, y: float) -> void:
	var steps := 40
	for n in steps:
		var a0 := TAU * float(n) / steps
		var a1 := TAU * float(n + 1) / steps
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		_quad(c + d0 * (r - w * 0.5), c + d1 * (r - w * 0.5), c + d1 * (r + w * 0.5), c + d0 * (r + w * 0.5), col, y)


## A tee shot's lanes (its Telegraph): dashes and chevrons from the tee to
## the rail, pulsing faster as the drive nears.
func _draw_tee_lanes(s: Array, _act: int, _act_time: float) -> void:
	if s.size() < 38:
		return
	var waggle: PackedFloat32Array = s[37]  # [seconds left, its length]: tee shots run alongside its moves
	var tee: PackedFloat32Array = s[30]
	if waggle[0] <= 0.0 or tee.size() < 4:
		return
	var from := Vector2(tee[0], tee[1])
	var rim := float(s[12])
	var k := clampf(1.0 - waggle[0] / maxf(waggle[1], 0.01), 0.0, 1.0)
	var col := LANE_COL
	col.a = 0.3 + 0.4 * absf(sin(_time * lerpf(5.0, 16.0, k)))
	for i in range(2, tee.size() - 1, 2):
		var d := Vector2(tee[i], tee[i + 1])
		var b := from.dot(d)
		var c := from.length_squared() - rim * rim
		var length := maxf(0.0, -b + sqrt(maxf(0.0, b * b - c)))
		var side := Vector2(-d.y, d.x) * Rules.OCTOPUS_BARREL_RADIUS
		_strip(from + side, from + side + d * length, 0.06, col, 0.07)
		_strip(from - side, from - side + d * length, 0.06, col, 0.07)
		var at := 1.0
		while at < length - 1.0:
			var p := from + d * at
			_tri([Vector3(p.x + side.x, 0.07, p.y + side.y), Vector3(p.x - side.x, 0.07, p.y - side.y),
				Vector3(p.x + d.x * 0.7, 0.07, p.y + d.y * 0.7)], col)
			at += 1.8


# --- Animation pass 2: flinch, the Stunned face, its arrival -------------------------

## The .glb's extras: the bone touches over its clips (OctopusBodyTouch), each
## tentacle's recoil spring, and the tongue it lolls out while Stunned (the
## model has none: two pink lobes hung from its mouth, ink_muzzle).
func _setup_anim2() -> void:
	for k in OctopusBoss.TENTACLES:
		_tfl.append(Vector2.ZERO)
		_tfl_dir.append(Vector2.ZERO)
	if not _glb:
		return
	for n: Node in _model.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		if sk.find_bone("head") >= 0 and sk.find_bone("lid_l") >= 0:
			_touch = OctopusBodyTouch.new()
			_touch.name = "OctopusBodyTouch"
			sk.add_child(_touch)
	_muzzle = _model.find_child("ink_muzzle", true, false) as Node3D
	if _muzzle == null or _model_tongue != null:
		return  # the model's own tongue (_loll_tongue plays its clips)
	var mat := ModelKit.mat(TONGUE_COL)
	_tongue = Node3D.new()
	_tongue.top_level = true
	_tongue.visible = false
	add_child(_tongue)
	var lobe := ModelKit.capsule(TONGUE_R, TONGUE_LEN + TONGUE_R * 2.0)
	# Each lobe hangs down (-Y) from its pivot, flat across (thin in Z).
	ModelKit.part(_tongue, lobe, mat, Vector3(0, -TONGUE_LEN * 0.5, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.45))
	_tongue_tip = Node3D.new()
	_tongue_tip.position = Vector3(0, -TONGUE_LEN, 0)
	_tongue.add_child(_tongue_tip)
	ModelKit.part(_tongue_tip, lobe, mat, Vector3(0, -TONGUE_LEN * 0.45, 0), Vector3.ZERO, Vector3(1.05, 0.9, 0.45))
	# A darker groove down its middle.
	ModelKit.part(_tongue, ModelKit.box(Vector3(0.05, TONGUE_LEN, 0.05)), ModelKit.mat(TONGUE_COL.darkened(0.35)),
		Vector3(0, -TONGUE_LEN * 0.5, -TONGUE_R * 0.42))


## Called by the client with every snapshot's Round phase and time: the
## arrival plays at the first Round's countdown seen from its start.
func set_round_clock(phase: int, phase_time: float) -> void:
	if _arrival == 0:
		_arrival = 1 if phase == RoundSim.Phase.COUNTDOWN and phase_time < ARRIVE_AT + ARRIVE_RISE * 0.5 else 2
	if _arrival == 1 and phase != RoundSim.Phase.COUNTDOWN:
		_arrival = 2  # the fight is on: it is there, whatever the countdown showed
	_arrive_pt = phase_time
	_arrive_age = 0.0


## Seconds into its arrival (negative: not yet), or INF once it has arrived.
func _arrive_time() -> float:
	if _arrival != 1 or not _glb:
		return INF  # arrived, or never told of a countdown
	# Never backward (a resync can step the countdown back a little): no pops.
	var a := maxf(_arrive_pt + minf(_arrive_age, 0.25) - ARRIVE_AT, _arrive_last)
	_arrive_last = a
	if a >= ARRIVE_LEN:
		_arrival = 2
		return INF
	return a


## Each frame, after _place_glb: the springs and the eyes step on, the
## flop hits the planks, the tongue lolls, the arrival lifts it out of the
## sea, and the touches go on its model and bones.
## The flinch springs: stepped at most this long at a time, and over at most SPRING_MAX_DT a frame.
const SPRING_STEP := 1.0 / 240.0
const SPRING_MAX_DT := 0.1
## Its Stunned head counts as down on the planks from this much of the sim's flop.
const FLOP_LANDED := 0.95


func _anim2_body(act: int, delta: float, s: Array) -> void:
	_last_tents = s[18]
	_last_head = Vector2(float(s[9]), float(s[10]))
	_arrive_age += delta
	_fl = _spring(_fl, FLINCH_HZ, FLINCH_DAMP, delta)
	_wob = _spring(_wob, WOBBLE_HZ, WOBBLE_DAMP, delta)
	for k in _tfl.size():
		_tfl[k] = _spring(_tfl[k], TENT_FLINCH_HZ, TENT_FLINCH_DAMP, delta)
	_squeeze_left = maxf(0.0, _squeeze_left - delta)
	_squeeze = move_toward(_squeeze, 1.0 if _squeeze_left > 0.0 else 0.0, (SQUEEZE_IN if _squeeze_left > 0.0 else SQUEEZE_OUT) * delta)
	# A clash or tink with no boss_hit this frame (a Parry disarm) mustn't hold over to a later hit.
	_clash_pending = false
	_tink_pending = false
	_cur_act = act
	# Its head hits the planks as the sim's flop comes down (not on a frame timer, so a hitch can't run ahead).
	var landed := act == OctopusBoss.Act.STUNNED and s.size() > 23 and float(s[23]) >= FLOP_LANDED
	if landed and not _flop_landed:
		_kick(1, 0.9)
	_flop_landed = landed
	var out3 := _model.global_basis.z.normalized()  # out over the sea
	var a := _arrive_time()
	var lift := 0.0
	var away := 0.0
	var stretch := 0.0
	if a < INF:
		_model.visible = a > 0.0
		var u := clampf(a / ARRIVE_RISE, 0.0, 1.0)
		lift = -ARRIVE_DEPTH * (1.0 - _ease_out_back(u, 1.4))
		away = ARRIVE_OUT * pow(1.0 - u, 2.0)
		stretch = 0.2 * sin(PI * u) if u < 1.0 else 0.0  # stretched as it surges up
		if a >= ARRIVE_BREACH and not _arrive_splashed:
			_arrive_splashed = true
			var at := _model.global_position + out3 * 1.5
			_cue("octopus_heave", "knockback", -6.0, 1.2)
			_play("splash" if sfx != null and sfx.has("splash") else "knockback", -2.0, 0.7)
			_shake = maxf(_shake, 0.2)
			_puff(at + Vector3.UP * 0.5, 16, 4.0)
			if props != null:
				props.splash(Vector3(at.x, 0.3, at.z), 18)
		if u >= 1.0 and not _arrive_landed:
			_arrive_landed = true
			_kick(1, 0.8)  # it lands on the rail: a squash and a wobble
		if a >= ARRIVE_SNIFF and not _arrive_sniffed:
			_arrive_sniffed = true
			if _anim != null and _anim.has_animation("Sniff"):
				_sniff = _anim.get_animation("Sniff").length  # haughty: here it is
	elif not _model.visible and act != OctopusBoss.Act.DEFEATED:
		_model.visible = true
	# The flinch: shoved out, tipped back and squashed about its foot on the rail.
	var r := _fl.x
	var w := _wob.x
	var sq := FLINCH_SQUASH * (r + 0.8 * w) - stretch
	var side := _model.global_basis.x.normalized()
	var tf := _model.global_transform
	tf.basis = Basis(side, FLINCH_TIP * r) * tf.basis * Basis.from_scale(Vector3(1.0 + sq * 0.6, 1.0 - sq,
		1.0 + sq * 0.6))
	_daze = move_toward(_daze, 1.0 if act == OctopusBoss.Act.DAZED else 0.0, DAZE_RATE * delta)
	var dz := _daze * _daze * (3.0 - 2.0 * _daze)
	tf.origin += out3 * (FLINCH_SHOVE * r + away + DAZE_OUT * dz) + Vector3.UP * (lift + DAZE_UP * dz)
	_model.global_transform = tf
	if _touch != null:
		_touch.recoil = FLINCH_RECOIL * r
		_touch.squash = r + 0.6 * w
		_touch.wobble = w
		_touch.squeeze = _squeeze
		_touch.monocle_off = _monocle_off > 0.0
	_loll_tongue(act, delta)


## A damped spring (x, velocity) stepped on by dt toward 0.
## Stepped in slices of at most SPRING_STEP s, so a slow frame (or a long
## hitch) never lets it blow up.
func _spring(v: Vector2, hz: float, damp: float, dt: float) -> Vector2:
	var om := TAU * hz
	var left := minf(dt, SPRING_MAX_DT)
	var x := v.x
	var vel := v.y
	while left > 0.0:
		var h := minf(left, SPRING_STEP)
		vel += (-om * om * x - 2.0 * damp * om * vel) * h
		x += vel * h
		left -= h
	if not is_finite(x) or not is_finite(vel) or (absf(x) < 0.0005 and absf(vel) < 0.005):
		return Vector2.ZERO
	return Vector2(x, vel)


## The flinch of tier `tier` (0 BLOCKED, 1 a hit, 2 a full-damage hit),
## scaled by `amount`. A new hit restarts the kick (never adds to it), so a
## flurry of hits keeps it flinching without flying off.
func _kick(tier: int, amount := 1.0) -> void:
	var k := FLINCH_KICK[tier] * amount
	_fl.y = maxf(_fl.y, k * TAU * FLINCH_HZ)
	var wk := WOBBLE_KICK[tier] * amount
	if wk > 0.0:
		_wob.y = maxf(_wob.y, wk * TAU * WOBBLE_HZ)
	if _cur_act != OctopusBoss.Act.STUNNED:
		_squeeze_left = maxf(_squeeze_left, SQUEEZE_TIME[tier])  # Stunned, its eyes keep spinning


## Tentacle k's tip away from its striker (a rotation about its grip spot),
## faded out round a swing's landing so its club still meets the ring.
func _tentacle_recoil(k: int, swinging: bool, clock: float, guard := false) -> Basis:
	# A goalie's swat has to meet the barrel at its catch point: no recoil on it.
	if guard or k >= _tfl.size() or absf(_tfl[k].x) < 0.001 or _tfl_dir[k] == Vector2.ZERO:
		return Basis.IDENTITY
	var fade := clampf(absf(clock) / GLB_STRETCH_SPAN, 0.0, 1.0) if swinging else 1.0
	var d := Vector3(_tfl_dir[k].x, 0.0, _tfl_dir[k].y)
	return Basis(Vector3.UP.cross(d).normalized(), TENT_RECOIL * _tfl[k].x * fade)


## A strike (boss_hit) at `p` by fighter `by`: which part it hit (`part`, the
## sim's: the head -1 or tentacle k; or, when not sent, the nearest one drawn,
## as the sim aims at the nearest) and its flinch.
func _flinch(p: Vector2, by: int, full: bool, part := -2) -> void:
	# The sim reports a BLOCKED strike or a Club clash just before its boss_hit.
	var clashed := _clash_pending
	var tier := 0 if _tink_pending else (2 if full else 1)
	_clash_pending = false
	_tink_pending = false
	if clashed:
		return  # the Club clash's own shock plays
	_kick(tier)
	var best := part  # the sim's own (its boss_hit's "part"); -2: not sent, so guessed below
	var best_d := p.distance_to(_last_head) - Rules.OCTOPUS_HEAD_RADIUS
	for k in mini(OctopusBoss.TENTACLES, _last_tents.size() / 7) if part == -2 else 0:
		var i := k * 7
		if int(_last_tents[i + 4]) == OctopusBoss.Grip.SEVERED:
			continue
		var b := Vector2(_last_tents[i], _last_tents[i + 1])
		var e := Vector2(_last_tents[i + 2], _last_tents[i + 3])
		var dk := p.distance_to(Geometry2D.get_closest_point_to_segment(p, b, e)) - Rules.OCTOPUS_TENTACLE_RADIUS
		if dk < best_d - 0.05:
			best = k
			best_d = dk
	if best < 0 or best >= _tfl.size():
		return
	var from: Variant = _drawn_at.get(by)
	var dir := p - Vector2((from as Vector3).x, (from as Vector3).z) if from is Vector3 else p
	_tfl_dir[best] = dir.normalized() if dir.length() > 0.01 else p.normalized()
	_tfl[best].y = maxf(_tfl[best].y, TENT_KICK[tier] * TAU * TENT_FLINCH_HZ)


## Tentacle k in the arrival: false while it is still under the sea; it
## starts its Rise clip at its turn and slaps its grip down on the rail.
func _arrive_tentacle(k: int, base: Vector2) -> bool:
	var a := _arrive_time()
	if a == INF or k >= ARRIVE_TENTS.size():
		return true
	var ta := a - ARRIVE_TENTS[k]
	if ta < 0.0:
		_rise_t[k] = -1.0
		return false
	ta *= ARRIVE_RISE_SPEED
	if ta < _tent_anim_len(k, "Rise"):
		_rise_t[k] = ta  # its Rise clip, quicker; after it, Idle (_place_glb_tentacle)
	if ta >= GLB_RISE_GRIP and not _arrive_slapped[k]:
		_arrive_slapped[k] = true
		_grip_slap(base)
		_kick(0, 0.5)
	return ta >= 0.06  # past the Rise's first frames' blend from Idle


func _ease_out_back(u: float, over: float) -> float:
	var v := u - 1.0
	return 1.0 + (over + 1.0) * v * v * v + over * v * v


## The tongue: out while Stunned (after the flop), lolling and swinging a beat
## behind; back in otherwise.
func _loll_tongue(act: int, delta: float) -> void:
	if _model_tongue != null and _tongue_anim != null:
		_loll_model_tongue()
		return
	if _tongue == null:
		return
	var want := 1.0 if _flop_landed else 0.0
	_tongue_out = move_toward(_tongue_out, want, TONGUE_RATE * delta)
	_tongue.visible = _tongue_out > 0.01 and _model.visible
	if not _tongue.visible:
		return
	var e := _tongue_out * _tongue_out * (3.0 - 2.0 * _tongue_out)
	var inward := -_model.global_basis.z
	inward.y = 0.0
	var look := Basis.looking_at(inward.normalized() if inward.length() > 0.01 else Vector3.FORWARD)
	var sway := sin(_time * 1.9)
	_tongue.global_transform = Transform3D(look * Basis.from_euler(Vector3(0.95 + 0.15 * sin(_time * 2.6), 0.0,
		0.3 * sway)) * Basis.from_scale(Vector3(1.0, maxf(e, 0.01), 1.0)), _muzzle.global_position)
	_tongue_tip.rotation = Vector3(0.35 + 0.25 * sin(_time * 2.6 - 0.9), 0.0, 0.35 * sin(_time * 1.9 - 0.8))


## The model's tongue: it flops out once its Stunned head is down
## (TongueOut, then TongueLoll), and is drawn back in (TongueOut backwards) as it
## comes round, hidden once in.
func _loll_model_tongue() -> void:
	if _flop_landed and not _tongue_shown:
		_tongue_shown = true
		_model_tongue.visible = true
		_tongue_anim.play("TongueOut")
		_tongue_anim.queue("TongueLoll")
	elif not _flop_landed and _tongue_shown:
		_tongue_shown = false
		_tongue_anim.clear_queue()
		_tongue_anim.play_backwards("TongueOut")
	elif not _tongue_shown and _model_tongue.visible and not _tongue_anim.is_playing():
		_model_tongue.visible = false


func _tent_anim_len(k: int, clip: String) -> float:
	var p: AnimationPlayer = _tent_anims[k] if k < _tent_anims.size() else null
	return p.get_animation(clip).length if p != null and p.has_animation(clip) else 0.0
