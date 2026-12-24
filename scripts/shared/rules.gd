class_name Rules
extends RefCounted

## Debug only (`-- --demo-smash` on the server): every Fighter's Balance is held
## at 0 during the fight, so every hit that lands is a Smash. For showing the
## Smash splat; never set in a real match.
static var demo_smash := false
## Debug only (`-- --twist ID` on the host, with Twists on): every Twist is
## this one (a Rules.TWISTS key, or "all" for each in turn) and the first starts DEMO_TWIST_FIRST seconds
## into a Round. Travels in match_start like demo_smash, so every peer plays it.
static var demo_twist := ""
const DEMO_TWIST_FIRST := 2.0
## With --twist, each Twist starts this many seconds after the last one started.
const DEMO_TWIST_EVERY := 10.0
## Local recovery practice: repeatedly launches the player toward the rim.
static var demo_recovery := false
## Every tunable number of the game in one place. Server and client both read
## these, so a change here changes the rules for everyone in the next build.

const TICK_RATE := 30
const DT := 1.0 / TICK_RATE
const DEFAULT_PORT := 7777

# Rollback netcode (ADR 0011). In ticks of 1/TICK_RATE s.
## A player's input is simulated this many ticks after it is read, so it has
## time to reach the others before they need it (less rollback, a little lag).
const NET_INPUT_DELAY := 1
## A joined player far from the host gets more delay, up to this, so others
## roll back less: about half its round trip, less one tick.
const NET_INPUT_DELAY_MAX := 3
## A peer predicts at most this many ticks past its last confirmed tick, then
## waits for inputs: the deepest rollback.
const NET_ROLLBACK_WINDOW := 10
## The host waits this long for a player's input, then decides it for them
## (a repeat of their last one), so one bad connection never stalls the Match.
## Well under the window, so the stand-in still reaches the other players
## before they have to wait for it.
const NET_HOST_WAIT := 6
## Peers compare a checksum of the confirmed state this often; a peer that
## differs from the host gets the host's state (a resync).
const NET_CHECKSUM_EVERY := 30
## The host drops inputs for ticks further ahead than this.
const NET_MAX_AHEAD := 60

# Room and match
## Up to this many fighters in a Room, bots included (a player-hosted Match
## relays every input through the host, ADR 0011).
const MAX_PLAYERS := 4
const MIN_PLAYERS := 2
const WINS_TO_MATCH := 3
const DEFAULT_STOCKS := 3
const MIN_STOCKS := 1
const MAX_STOCKS := 9
const STOCK_RESPAWN_TIME := 4.0
const STOCK_RESPAWN_PROTECTION := 2.0
const MODE_FREE_FOR_ALL := "free_for_all"
const MODE_TEAMS := "teams"
const MODE_GONG_GOLF := "gong_golf"
const MODE_GOLF_FU := "golf_fu"
## Boss Rush (glossary): every fighter on one team against a Boss, sharing the
## team Stock pool. See the Boss Rush section below and ADR 0014.
const MODE_BOSS_RUSH := "boss_rush"
const MATCH_MODES := [MODE_FREE_FOR_ALL, MODE_TEAMS, MODE_GONG_GOLF, MODE_GOLF_FU, MODE_BOSS_RUSH]
const GOLF_FU_HALF := Vector2(36.0, 8.5)
## A rung-out golfer comes back GOLF_FU_RESPAWN_TIME later where it went off:
## on the last floor it stood on, moved in to GOLF_FU_RESPAWN_EDGE m (past its
## radius) inside the edge (GolfFu.return_spot).
const GOLF_FU_RESPAWN_TIME := 4.0
const GOLF_FU_RESPAWN_EDGE := 1.5
## Where it went off is the last spot it stood on: on its feet (not in
## Knockback, falling or hanging) for GOLF_FU_FOOTING_STAND s, or knocked
## through the air over that same floor before it first left it. A new spot
## further along the path than GOLF_FU_FOOTING_STRETCH times the straight
## distance to the last one plus GOLF_FU_FOOTING_SLACK m (another leg, reached
## across the void, not walked) is never taken.
const GOLF_FU_FOOTING_STAND := 0.25
const GOLF_FU_FOOTING_STRETCH := 2.5
const GOLF_FU_FOOTING_SLACK := 4.0
## Out of a lost-ball zone, the way back steps back along the path this far
## each time (m), at most GOLF_FU_RESPAWN_TRIES times.
const GOLF_FU_RESPAWN_STEP_BACK := 1.0
const GOLF_FU_RESPAWN_TRIES := 60
## The Room's hole choice in Golf-Fu: one hole (its id in GOLF_FU_COURSES)
## or the full course, every hole once (this).
const GOLF_FU_FULL_COURSE := "course"
## Dunk (lost ball): a ball that drops off the floor into the void (past a
## rail-less stretch) or comes to the ground in a
## lost-ball zone is back on the spot it was last struck from, still,
## GOLF_FU_DUNK_TIME s later. Strokes are only shown (they decide nothing);
## a Dunk adds GOLF_FU_DUNK_STROKES to the count.
const GOLF_FU_DUNK_TIME := 0.6
const GOLF_FU_DUNK_STROKES := 1
const GOLF_FU_DUNK_SINK := 1.2  ## m/s a ball lost in a zone sinks while it waits (only seen)
## Bots aim (GolfFu.clear_line) at least this far (m) past a lost-ball zone's
## edge, and this far inside an edge with no rail.
const GOLF_FU_BOT_ZONE_ROOM := 0.6
const GOLF_FU_BOT_OPEN_ROOM := 1.5
## Test holes (GOLF_FU_TEST_COURSES) can be picked in a Room only on a host
## started with --test-holes (debug only).
static var test_holes := false
## Golf-Fu: every strike on a fighter (not a ball): Swings, Combo hits,
## projectiles, Flash Cuts and Signature strikes, knocks back
## GOLF_FU_KNOCK_MULT times as far and drains GOLF_FU_DRAIN_MULT times as much
## Balance as in a fight, so knocking rivals off pays. A Parry's push-back on
## the striker stays as in a fight.
const GOLF_FU_KNOCK_MULT := 1.6
const GOLF_FU_DRAIN_MULT := 2.0
## Golf-Fu's standard speed: every fighter walks GOLF_FU_WALK m/s and sprints
## SPRINT_MOVE_MULT times that, whatever its archetype; a trait's speed mod
## (Prance) and a Signature's timed walking boost (Scurry, Hair Clone's vanish)
## give nothing there. Slowing effects (charging, cheese, the Lotus Dance) stay.
const GOLF_FU_WALK := 5.5
## The Front-runner (glossary): the golfer whose path progress leads the next
## one's by GOLF_FU_CATCHUP_LEAD m or more. It can't sprint and walks
## GOLF_FU_CATCHUP_WALK times its walk, until its lead drops below
## GOLF_FU_CATCHUP_RELEASE m. Each change (on or off) holds for at least
## GOLF_FU_CATCHUP_HOLD s, except that a Ring-out loses it at once.
const GOLF_FU_CATCHUP_LEAD := 15.0
const GOLF_FU_CATCHUP_RELEASE := 10.0
const GOLF_FU_CATCHUP_HOLD := 2.5
const GOLF_FU_CATCHUP_WALK := 1.0
## Landing on another Leg: a golfer that leaves the floor (a knock, glide,
## dash or Recovery) and comes down more than GOLF_FU_SKIP_GUARD m of path
## progress from where it left, forward or back, is rung out, and comes back
## GOLF_FU_RESPAWN_TIME later where it left from. Sanctioned routes (bridges,
## drum B's throw, boats: GolfFu.sanction_flight) are exempt, and so is a
## landing whose path gain is no more than GOLF_FU_SKIP_STRETCH times the
## straight distance flown (a knock across the inside of a bend). Any legal
## landing closes the flight. A Recovery heads for the Leg it left from, its
## nearest centreline point within GOLF_FU_RECOVERY_REACH m of path, sampled
## every GOLF_FU_RECOVERY_STEP m.
const GOLF_FU_SKIP_GUARD := 20.0
const GOLF_FU_SKIP_STRETCH := 2.0
const GOLF_FU_RECOVERY_REACH := 10.0
const GOLF_FU_RECOVERY_STEP := 0.5
## Tee line: neighbouring golfers start just out of each other's furthest
## strike (a full-charge spun Swing or a Combo hit, GolfFu.strike_reach) plus
## GOLF_FU_TEE_MARGIN, so hitting a neighbour off the tee takes a step on
## purpose. GOLF_FU_TEE_SPACING is about the widest such gap: the drawn tee box.
const GOLF_FU_TEE_MARGIN := 0.25
const GOLF_FU_TEE_SPACING := 4.5
const GOLF_FU_CUP_RADIUS := 0.63
const GOLF_FU_CUP_SPEED := 5.4
const GOLF_FU_SAND_DRAG := 5.0
## Golf-Fu Risers: pillars that rise out of the fairway, stand, sink and wait,
## on a GOLF_FU_RISER_PERIOD cycle offset by each Riser's phase. A raised Riser
## is solid; one rising under a ball carries it up and flings it off the top.
const GOLF_FU_RISER_PERIOD := 5.0
const GOLF_FU_RISER_HEIGHT := 1.6
const GOLF_FU_RISER_RISE := 0.3  ## seconds to come up (speeding up, so it flings)
const GOLF_FU_RISER_STAND := 1.9  ## seconds fully up
const GOLF_FU_RISER_SINK := 0.6
const GOLF_FU_RISER_WARN := 0.9  ## seconds of glowing seam before it rises (client only)
const GOLF_FU_RISER_FLING := 0.75  ## share of the rise speed a lifted ball keeps
const GOLF_FU_RISER_SHOVE := 2.5  ## m/s outward a lifted ball gets, so it leaves the top
const GOLF_FU_RISER_STEP := 0.3  ## a Riser lower than this above a fighter's feet is walked over
## A Riser or Slider counts as a wall for a Swing once this tall.
const GOLF_FU_BLOCK_HEIGHT := 0.9
const GOLF_FU_SLIDER_HEIGHT := 1.3
## Golf-Fu terrain. Fighters keep the flat ground of the simulation (y = 0 is
## always their floor; a course's height is only drawn), but a slope drifts
## them downhill and balls roll on the real shape: downhill they speed up,
## uphill they slow and roll back, and where the ground falls away faster than
## a ball drops (a crest, a kicker) it flies.
const GOLF_FU_ROLL := 0.4  ## share of gravity's pull along a slope a rolling ball feels (gentler than real, so climbs are playable)
const GOLF_FU_SLOPE_DRIFT := 2.2  ## m/s of fighter drift per unit of slope
const GOLF_FU_SLOPE_GRIP := 0.12  ## slopes gentler than this do not drift fighters
const GOLF_FU_LAUNCH_GAP := 0.03  ## m the ground may fall from under a rolling ball before it flies
const GOLF_FU_LANDING_KEEP := 0.85  ## share of its speed a ball keeps landing from a real fall
const GOLF_FU_LANDING_HARD := 3.0  ## m/s of fall that counts as a real landing
## Winding holes (a course with a "path"): the fairway is everything within
## "width" m (its half-width) of a centreline through the "path" waypoints,
## from the tee end to the cup end. Each bend is rounded into an arc of up to
## "bend" m radius (less where a straight is too short for it, never less than
## the half-width, so every spot on the fairway has one nearest centreline
## point). "heights": the ground's height at each waypoint (at a bend, its
## middle), eased in and out between them along the path; across the fairway
## it is level. Mounds add on as on any course. Low rails along both edges
## keep balls in; fighters knocked over them fall, a Ring-out. Two stretches
## of a path never come within GOLF_FU_LEG_GAP m of each other (edge to edge):
## further than any Swing or Combo hit reaches (the longest, an elephant's
## spin, about 3.5 m, plus the widest fighter it can strike, even one hanging
## off the far ledge: about 4.2 m), so fighters on different legs (drawn at
## different heights) never trade Swings. Projectiles, long Signatures and
## Flash Cut wakes can still cross the gap, as they cross any void.
const GOLF_FU_LEG_GAP := 5.0
## On a winding hole the balls tee off side by side across the fairway, at
## most GOLF_FU_TEE_SPACING apart and never closer than this to a rail (m).
const GOLF_FU_TEE_RAIL := 1.5  ## past a heavy's radius plus the 0.75 m a fighter keeps behind its ball
## Walls on a winding hole (GolfFuWalls: Hedges, balustrades, bamboo walls)
## stop fighters at any height. A wall holds a fighter by where it is: within
## GOLF_FU_WALL_DEPTH m past the edge it is put back on the side of the
## depth's middle it is on, so it holds anything that moves less than half
## the depth plus a radius in one tick (KNOCKBACK_SPEED_MAX moves 0.93 m), and
## stays well inside GOLF_FU_LEG_GAP.
const GOLF_FU_WALL_DEPTH := 1.4
## A Hedge is needed where a Leg's edge comes within GOLF_FU_HEDGE_GAP m of a
## Leg more than GOLF_FU_HEDGE_APART m of path away (GolfFuWalls.hedges_needed).
const GOLF_FU_HEDGE_GAP := 8.5
const GOLF_FU_HEDGE_APART := 40.0
const GOLF_FU_HEDGE_END_CLEAR := 4.0  ## m of path kept clear of a Hedge either side of a Bridge's end
const GOLF_FU_HEDGE_MIN := 2.0  ## m: a shorter stretch needs no Hedge
const GOLF_FU_HEDGE_SAMPLE := 1.0  ## m of edge between the spots hedges_needed checks
## A floor piece's slope is measured over this many m (GolfFuFloor.slope).
const GOLF_FU_PIECE_SLOPE_STEP := 0.25
## Halvings to find where a floor piece's axis leaves the band (GolfFuFloor).
const GOLF_FU_PIECE_EDGE_STEPS := 30
## Lines along a floor piece, evenly across it, whose band edges are worked
## out (GolfFuFloor.strip): between them heights and progress go in proportion.
const GOLF_FU_PIECE_LINES := 5

# --- Golf-Fu gimmick tunables, one block per builder (docs/golf-fu-engine.md):
# add yours just below your own heading, so parallel work never meets.
# Builder A (ball surfaces): GOLF_FU_<FAMILY>_... below.
## Koi ponds (GolfFuPonds): lost-ball zones (a ball on the ground in one is
## Dunked, sinking) where a fighter whose centre comes down in the water is
## rung out, to come back on the bank (GolfFu.return_spot steps out of them).
## Bots walk round the water GOLF_FU_PONDS_BOT_KEEP m clear of its edge,
## turning aside within GOLF_FU_PONDS_BOT_LOOK m of it.
const GOLF_FU_PONDS_BOT_KEEP := 1.1
const GOLF_FU_PONDS_BOT_LOOK := 2.0
## A bot's putt that would run into the water (checked every
## GOLF_FU_PONDS_BOT_STEP_TIME s of its roll, GOLF_FU_PONDS_BOT_MARGIN m clear;
## a tap taken as GOLF_FU_PONDS_BOT_TAP m/s) is eased by GOLF_FU_PONDS_BOT_EASE
## charge steps, at most GOLF_FU_PONDS_BOT_EASE_MAX.
const GOLF_FU_PONDS_BOT_STEP_TIME := 0.05
const GOLF_FU_PONDS_BOT_MARGIN := 0.3
const GOLF_FU_PONDS_BOT_BANK := 0.9  ## m past a stream's bank a bot standing in it steps out to
const GOLF_FU_PONDS_BOT_SAMPLES := 8  ## points along a bot's walk checked for a stream it would cut across
const GOLF_FU_PONDS_BOT_TAP := 3.2
const GOLF_FU_PONDS_BOT_EASE := 0.05
const GOLF_FU_PONDS_BOT_EASE_MAX := 0.4
const GOLF_FU_PONDS_BOT_TAP_SAFE := 1.5  ## a tap's pace is reckoned this many times over (its roll varies by animal)
const GOLF_FU_PONDS_BOT_TAP_LINE := 0.97  ## a bot taps a putt that a Swing would wet only lined up this well (cos)
## Stream channels (GolfFuStreams): a ball on the ground in one never runs
## slower than GOLF_FU_STREAMS_SPEED m/s along the flow (the flow is a floor,
## not a brake; it keeps any extra pace), eased in at GOLF_FU_STREAMS_GRIP
## m/s per s; fighters in it drift GOLF_FU_STREAMS_PUSH m/s downstream.
const GOLF_FU_STREAMS_SPEED := 6.0
const GOLF_FU_STREAMS_GRIP := 30.0
const GOLF_FU_STREAMS_PUSH := 2.0
## A race (a stream entry with its own flow): Waterfall Run's first stream
## carries a ball at no less than this (m/s) and ends in no pool, a boost on
## round the first bend.
const GOLF_FU_STREAMS_RACE := 12.0
## Lacquer (GolfFuLacquer): balls roll at GOLF_FU_LACQUER_FRICTION of the
## felt's drag; a fighter's walk follows the stick over GOLF_FU_LACQUER_GRIP s
## from standstill to its walk (a skid), and knockback slides
## GOLF_FU_LACQUER_KNOCK times as far (friction divided by it).
const GOLF_FU_LACQUER_FRICTION := 0.25
const GOLF_FU_LACQUER_GRIP := 0.4
const GOLF_FU_LACQUER_KNOCK := 1.5
## Bots putt softer on lacquer: this much of the charge.
const GOLF_FU_LACQUER_BOT_PACE := 0.6
## Sticky rice (GolfFuRice): a ball entering it keeps GOLF_FU_RICE_KEEP of its
## speed, then rolls at GOLF_FU_RICE_FRICTION times the felt's drag; struck out
## of it, it leaves at GOLF_FU_RICE_PACE. Fighters in it walk at
## GOLF_FU_RICE_WALK and can't sprint.
const GOLF_FU_RICE_KEEP := 0.2
const GOLF_FU_RICE_FRICTION := 8.0
const GOLF_FU_RICE_PACE := 0.6
const GOLF_FU_RICE_WALK := 0.6
const GOLF_FU_RICE_SQUELCH_SPEED := 0.5  ## m/s a ball must enter rice at to squelch
## Gong walls (GolfFuGongWalls): gongs every GOLF_FU_GONG_WALLS_SPACING m on a
## bend's outer rail, each a GOLF_FU_GONG_WALLS_RADIUS m disc standing
## GOLF_FU_GONG_WALLS_DEPTH m into the fairway. A ball off one rebounds at
## GOLF_FU_GONG_WALLS_BOUNCE times its speed (at most PROP_SPEED_MAX); a gong
## then rests GOLF_FU_GONG_WALLS_REST s (an ordinary bounce). A knocked fighter
## hitting one is bounced back at GOLF_FU_GONG_WALLS_KNOCK m/s, nothing more.
const GOLF_FU_GONG_WALLS_SPACING := 5.0
const GOLF_FU_GONG_WALLS_RADIUS := 0.7
const GOLF_FU_GONG_WALLS_DEPTH := 0.4
const GOLF_FU_GONG_WALLS_BOUNCE := 1.25
const GOLF_FU_GONG_WALLS_REST := 0.3
const GOLF_FU_GONG_WALLS_KNOCK := 4.0
## Magnet jade (GolfFuMagnets): within its radius a rolling ball is pulled
## toward the charm at GOLF_FU_MAGNETS_PULL m/s² x (1 - distance / radius); the
## charm is a GOLF_FU_MAGNETS_CHARM m Bumper.
const GOLF_FU_MAGNETS_PULL := 6.0
const GOLF_FU_MAGNETS_CHARM := 0.7
## The pull acts square to a ball's way only, faded in from
## GOLF_FU_MAGNETS_MOVING m/s (none slower: a resting ball stays put) to the
## whole of it at GOLF_FU_MAGNETS_FULL m/s.
const GOLF_FU_MAGNETS_MOVING := 1.0
const GOLF_FU_MAGNETS_FULL := 3.0
## Bots near a charm try GOLF_FU_MAGNETS_BOT_TURNS turns of
## GOLF_FU_MAGNETS_BOT_STEP rad each way, for a putt arriving at
## GOLF_FU_MAGNETS_BOT_ARRIVE of the cup's speed.
const GOLF_FU_MAGNETS_BOT_TURNS := 8
const GOLF_FU_MAGNETS_BOT_STEP := 0.05
const GOLF_FU_MAGNETS_BOT_ARRIVE := 0.6
## Bots roll a trial putt at most this many ticks; a snap event needs a ball
## striking the charm faster than GOLF_FU_MAGNETS_SNAP_SPEED m/s.
const GOLF_FU_MAGNETS_BOT_TICKS := 240
const GOLF_FU_MAGNETS_SNAP_SPEED := 1.0
## The moving cup (GolfFuCupTrack): it slides between its groove's two ends
## as a sine of the hole's clock, one period there and back. Bots within
## GOLF_FU_CUP_TRACK_BOT_NEAR m putt at an end of the groove (the nearer
## first) if the ball (reckoned to arrive at GOLF_FU_CUP_TRACK_BOT_ARRIVE of
## the cup's speed, after a charge of about GOLF_FU_CUP_TRACK_BOT_CHARGE s at
## full) gets there while the cup is within GOLF_FU_CUP_TRACK_BOT_TOL m of
## it, else where the cup will be.
const GOLF_FU_CUP_TRACK_BOT_NEAR := 20.0
const GOLF_FU_CUP_TRACK_BOT_ARRIVE := 0.35
const GOLF_FU_CUP_TRACK_BOT_CHARGE := 0.9
const GOLF_FU_CUP_TRACK_BOT_TOL := 0.3
const GOLF_FU_CUP_TRACK_BOT_TAP := 0.3  ## s from a bot's tap decision to the ball moving
## A bot's putt at the moving cup turns at most GOLF_FU_CUP_TRACK_BOT_TURN rad
## off its own line (its Swing still reaches the ball); it works out where the
## cup will be GOLF_FU_CUP_TRACK_BOT_LEADS times over.
const GOLF_FU_CUP_TRACK_BOT_TURN := 0.12
const GOLF_FU_CUP_TRACK_BOT_LEADS := 3
const GOLF_FU_CUP_TRACK_BOT_LEAST := 0.2  ## the softest charge a bot's putt here is given (a Swing, not a tap)
## A ball slower than GOLF_FU_CUP_TRACK_PARKED m/s is parked: the sliding cup
## pushes it GOLF_FU_CUP_TRACK_RIM m beyond its edge instead of holing it.
const GOLF_FU_CUP_TRACK_PARKED := 0.05
const GOLF_FU_CUP_TRACK_RIM := 0.1
## Trap lanterns (GolfFuTraps): a ball on the ground within GOLF_FU_TRAP_RADIUS
## of a lantern's floor point is caught, hidden GOLF_FU_TRAP_RIDE s, then drops
## at rest on its exit (or GOLF_FU_TRAP_FALLBACK m further toward the
## centreline, each time, while a ball rests there). Bots keep
## GOLF_FU_TRAP_BOT_ROOM m more clear, plan the ball's path in
## GOLF_FU_TRAP_BOT_STEP s steps, and try waits every GOLF_FU_TRAP_BOT_WAIT s.
const GOLF_FU_TRAP_RADIUS := 0.9
const GOLF_FU_TRAP_RIDE := 0.8
const GOLF_FU_TRAP_FALLBACK := 1.4
const GOLF_FU_TRAP_FALLBACKS := 4
const GOLF_FU_TRAP_BOT_ROOM := 0.4
## A bot's lane plan applies from GOLF_FU_TRAP_BOT_BEFORE m before a lantern's
## wire and aims GOLF_FU_TRAP_BOT_PAST m past it.
const GOLF_FU_TRAP_BOT_BEFORE := 1.0
const GOLF_FU_TRAP_BOT_PAST := 2.0
## Builder A's bots: how far (m, at most) bot_shot plans a putt along its aim,
## and the highest charge a family's say may ask for (a full one is held for ever).
const GOLF_FU_BOT_REACH := 30.0
## A gimmick family's bot_shot turns a bot's lined-up shot by at most this
## (rad, GolfFuZones.bot_aim), so the ball stays inside the Swing's arc.
const GOLF_FU_BOT_AIM_TURN := 0.3
const GOLF_FU_BOT_CHARGE_MAX := 0.98
## A Golf-Fu bot whose shot a gimmick family timed (bot_shot's "timed") lets
## the ball go golf_fu_bot_lead(charge) s after the family said go: this many
## s, plus this many per full charge (no fighter charges slower), or for a tap
## GOLF_FU_BOT_LEAD_TAP s (no Combo's first hit starts slower), so a family
## can time a door or a gap the same for every animal.
const GOLF_FU_BOT_LEAD := 0.1
const GOLF_FU_BOT_LEAD_PER_CHARGE := 1.2
const GOLF_FU_BOT_LEAD_TAP := 0.35
## The softest Swing (charge) a Golf-Fu bot plays.
const GOLF_FU_BOT_MIN_SWING := 0.2
## Golf-Fu bots' long shots (BotBrain._golf_fu): aimed at the furthest point
## along the path a ball can roll to straight, up to GOLF_FU_BOT_SIGHT m on,
## charged for the ball to roll GOLF_FU_BOT_CARRY times that far (the rail
## where the path bends takes the rest), or only GOLF_FU_BOT_SHORT times as
## far at the cup or where running on GOLF_FU_BOT_PAST m past it would near a
## lost-ball zone or an open edge.
const GOLF_FU_BOT_SIGHT := 45.0
const GOLF_FU_BOT_CARRY := 1.1
const GOLF_FU_BOT_SHORT := 0.85
const GOLF_FU_BOT_PAST := 6.0
## A solid in the way pulls the aim back along the path, at most this many
## times; solids count if they stand in the way at any of these seconds from
## now (a Riser rising).
const GOLF_FU_BOT_SIGHT_TRIES := 12
const GOLF_FU_BOT_SOLID_LOOK: Array[float] = [0.0, 1.0, 2.0, 3.0]
## On the green a bot taps the ball (its Combo's first hit) rather than
## Swing only where its softest Swing would reach the cup faster than this
## share of the speed that still drops (Rules.GOLF_FU_CUP_SPEED).
const GOLF_FU_BOT_PUTT_ARRIVE := 0.8
## Golf-Fu bots fight on the way: walking to its ball (at least
## GOLF_FU_BOT_FIGHT_BALL_CLEAR m past its reach from it), a bot with a rival
## in Swing reach starts a Swing at them with this chance per tick, charged
## between these two (x to y), then starts none for GOLF_FU_BOT_FIGHT_REST s.
const GOLF_FU_BOT_FIGHT_CHANCE := 0.06
const GOLF_FU_BOT_FIGHT_CHARGE := Vector2(0.55, 0.98)
const GOLF_FU_BOT_FIGHT_REST := 3.0
const GOLF_FU_BOT_FIGHT_BALL_CLEAR := 1.5
## Golf-Fu bots per difficulty level (BotBrain.level): "fight" scales
## GOLF_FU_BOT_FIGHT_CHANCE, "sight" GOLF_FU_BOT_SIGHT (an easy bot plays
## shorter shots). Every level holes out.
const GOLF_FU_BOT_LEVELS := {
	"easy": {"fight": 0.4, "sight": 0.6},
	"normal": {"fight": 1.0, "sight": 1.0},
	"hard": {"fight": 1.5, "sight": 1.0},
}
const GOLF_FU_TRAP_BOT_STEP := 0.1
const GOLF_FU_TRAP_BOT_WAIT := 0.2
## When (s after deciding) a bot's planned putt may leave, while it charges:
## each must be clear of every lantern.
const GOLF_FU_TRAP_BOT_RELEASES: Array[float] = [0.4, 0.8, 1.2]
## A ball seen below this height (m over the floor) is on the ground: in
## flight above it (a kicker, a drum), lanterns, rice, ponds and rockets
## leave it be.
const GOLF_FU_GROUNDED := 0.05
## The dragon mouth (GolfFuMouths): its jaws are open GOLF_FU_MOUTH_OPEN s of
## every GOLF_FU_MOUTH_CYCLE s; open, it swallows a ball rolling into its
## mouth at any pace from GOLF_FU_MOUTH_MIN m/s up (a soft putt to a full
## Swing: the jaws' timing is the only skill); the ball rides
## GOLF_FU_MOUTH_RIDE s and leaves the tail at GOLF_FU_MOUTH_OUT m/s. The
## mouth is a GOLF_FU_MOUTH_RADIUS m Bumper whose front reaches
## GOLF_FU_MOUTH_REACH m in front of the mouth point (the jaw's lip); the
## head behind it is a GOLF_FU_MOUTH_HEAD m Bumper, GOLF_FU_MOUTH_BACK m back.
## (MIN is not 0 so a ball left resting against shut jaws is not inhaled as
## they open.)
const GOLF_FU_MOUTH_CYCLE := 4.0
const GOLF_FU_MOUTH_OPEN := 2.6
const GOLF_FU_MOUTH_RADIUS := 1.4
const GOLF_FU_MOUTH_REACH := 0.9
const GOLF_FU_MOUTH_MIN := 0.5
const GOLF_FU_MOUTH_RIDE := 2.5
const GOLF_FU_MOUTH_OUT := 5.0
const GOLF_FU_MOUTH_HEAD := 1.5
const GOLF_FU_MOUTH_BACK := 1.9
## A ball is swallowed rolling in roughly along the mouth's axis (the cosine
## of its angle to it at least GOLF_FU_MOUTH_ALIGN, about 60 degrees), its
## centre within GOLF_FU_MOUTH_LIP m of the axis (the lip's half-width less a
## little; the aim lane on the floor is this wide).
const GOLF_FU_MOUTH_ALIGN := 0.5
const GOLF_FU_MOUTH_LIP := 1.3
## Kickers (GolfFuKickers): a ball crossing a kicker's lip forward at its gate
## speed or more (GOLF_FU_KICKER_MIN_SPEED unless its entry says) flies, given
## its lift (m/s up) and flagged in flight (over rails and the void) until it
## lands; slower, it rolls back off the ramp keeping GOLF_FU_KICKER_BACK of
## its speed. Its ramp runs GOLF_FU_KICKER_LENGTH m back from the lip. A
## flying ball that meets a Leg more than GOLF_FU_KICKER_RAIL_TOP m below its
## floor is Dunked, not popped up onto it.
const GOLF_FU_KICKER_MIN_SPEED := 8.0
const GOLF_FU_KICKER_BACK := 0.6
const GOLF_FU_KICKER_LENGTH := 2.0
const GOLF_FU_KICKER_RAIL_TOP := 0.3
## A launched ball leaves from the lip's height (m), as the ramp is drawn.
const GOLF_FU_KICKER_LIP := 0.55
## Rocket strips (GolfFuRocketStrips): a ball on an armed strip gets
## GOLF_FU_ROCKET_BOOST m/s along it (at most GOLF_FU_ROCKET_SPEED_MAX), a
## fighter on it is shoved GOLF_FU_ROCKET_SHOVE m/s along it (draining
## GOLF_FU_ROCKET_DRAIN Balance); then it re-arms after GOLF_FU_ROCKET_REARM s.
const GOLF_FU_ROCKET_BOOST := 6.0
const GOLF_FU_ROCKET_SPEED_MAX := 18.0
const GOLF_FU_ROCKET_SHOVE := 8.0
const GOLF_FU_ROCKET_DRAIN := 0.0
const GOLF_FU_ROCKET_LIFT := 0.15  ## the shove's upward share
const GOLF_FU_ROCKET_REARM := 1.5
## A strip with its own boost (m/s added to a ball): the pachinko board's
## firework slot, its jackpot, sends a ball on round the next bend.
const GOLF_FU_ROCKET_JACKPOT := 11.0
## Pachinko pegs (GolfFuPegs): GOLF_FU_PEGS_RADIUS m posts in staggered rows,
## the first GOLF_FU_PEGS_TOP m down the board and none past
## GOLF_FU_PEGS_FOOT m before its foot, at least GOLF_FU_PEGS_MARGIN m in from
## its sides; a ball keeps GOLF_FU_PEGS_BOUNCE of its speed into one.
## The slot dividers are GOLF_FU_PEGS_WALL m either side of their line.
const GOLF_FU_PEGS_RADIUS := 0.15
const GOLF_FU_PEGS_TOP := 1.0
const GOLF_FU_PEGS_FOOT := 0.5
const GOLF_FU_PEGS_MARGIN := 0.7
const GOLF_FU_PEGS_BOUNCE := 0.1
const GOLF_FU_PEGS_WALL := 0.25
## The felt's drag on the board is GOLF_FU_PEGS_DRAG of the usual, so balls
## tumble down it; a peg pings when struck faster than GOLF_FU_PEGS_PING_SPEED m/s.
const GOLF_FU_PEGS_DRAG := 0.3
## On the board a ball is pulled GOLF_FU_PEGS_FALL m/s² down it, and keeps at
## least GOLF_FU_PEGS_GLANCE of its speed into a peg going round it.
const GOLF_FU_PEGS_FALL := 7.0
const GOLF_FU_PEGS_GLANCE := 0.6
const GOLF_FU_PEGS_PING_SPEED := 0.5
## Bots within GOLF_FU_PEGS_BOT_REACH m of a board aim down it at a slant,
## GOLF_FU_PEGS_BOT_SKEW m across from the ball's line at its foot.
const GOLF_FU_PEGS_BOT_REACH := 25.0
const GOLF_FU_PEGS_BOT_SKEW := 1.3
## After each relocation of its ball (a Dunk back above the board) a bot
## plays the next slant in turn: GOLF_FU_PEGS_BOT_SKEW times these.
const GOLF_FU_PEGS_BOT_TURNS: Array[float] = [1.0, -1.0, 2.0, 0.0]
const GOLF_FU_BLOCK_A_END := 0  ## (marks the end of builder A's block)
# Builder B (strikers): GOLF_FU_<FAMILY>_... below.
## Hazard strikes (GolfFuStrike: the dummy's arms, the wheel's paddles, the
## falling portcullis): a fixed knock and drain, no Golf-Fu multiplier; a
## fighter struck at zero Balance is Smashed. The same part strikes the same
## fighter again only after GOLF_FU_STRIKE_REHIT s. A part touches a fighter
## within GOLF_FU_STRIKE_MARGIN m past both their edges.
const GOLF_FU_STRIKE_REHIT := 0.7
## A fighter more than this (m) behind a moving arm (it moves away) is not struck by it.
const GOLF_FU_STRIKE_BACK := 0.15
const GOLF_FU_STRIKE_MARGIN := 0.12
## The fastest any striker leaves a ball (m/s): under a ball's radius a tick
## past a rail (docs/golf-fu-engine.md).
const GOLF_FU_BALL_CAP := 18.0
## Wooden dummies (GolfFuMookJongs, hole data "mook_jongs"): three arms on a
## post, one turn per GOLF_FU_MOOK_TURN s. Each arm is GOLF_FU_MOOK_ARM_R m
## thick, from GOLF_FU_MOOK_ARM_FROM m out to the dummy's sweep, and stands
## GOLF_FU_MOOK_ARM_TOP m high (balls and fighters hit it, Swings pass over:
## under GOLF_FU_BLOCK_HEIGHT). The post is a GOLF_FU_MOOK_POST m solid.
## Arms strike fighters (knock GOLF_FU_MOOK_KNOCK m/s, drain _DRAIN) and bat
## balls with bounce GOLF_FU_MOOK_BOUNCE. A Parry reverses a lone dummy.
const GOLF_FU_MOOK_TURN := 4.0
const GOLF_FU_MOOK_ARM_R := 0.22
const GOLF_FU_MOOK_ARM_FROM := 0.45
const GOLF_FU_MOOK_ARM_STEP := 0.4  ## m between the discs an arm is made of
const GOLF_FU_MOOK_ARM_TOP := 0.85
const GOLF_FU_MOOK_POST := 0.4
const GOLF_FU_MOOK_POST_TOP := 1.8  ## the post's height, m
## A struck fighter flies along the arm's swing turned this much outward
## (the swing plus this times the way out from the post).
const GOLF_FU_MOOK_OUTWARD := 0.5
const GOLF_FU_MOOK_KNOCK := 6.0
const GOLF_FU_MOOK_DRAIN := 12.0
const GOLF_FU_MOOK_BOUNCE := 0.9
## A gauntlet (a dummy group): one shared phase. In each GOLF_FU_GAUNTLET_CYCLE
## s cycle, clack, clack, clack on the beats, then the DONG at cycle - 1 s;
## dummy k (in order along the path, from 0) lifts its arms from the DONG + k
## * GOLF_FU_GAUNTLET_LAG s for GOLF_FU_GAUNTLET_OPEN s. Neighbours turn
## opposite ways, a sixth of a turn apart, like gears.
const GOLF_FU_GAUNTLET_CYCLE := 4.0
const GOLF_FU_GAUNTLET_OPEN := 1.6
const GOLF_FU_GAUNTLET_LAG := 0.7
## A ball's cue at a gauntlet: let go this long (s) before the DONG
## (negative: after it), from the pace mark GOLF_FU_GAUNTLET_MARK m before
## the first dummy, which lights up then. On Bamboo Bend (lacquer from 2 m
## past the mark, then the 0.6 m rise to the gauntlet) a ball as hard as
## any animal's full Swing (13.3-14.7 m/s) gets through let go within 0.15 s
## of the cue; each speed's own window is 0.45-0.7 s (the arms are up
## GOLF_FU_GAUNTLET_OPEN s). A three-quarter Swing (11.4-12.6) goes 0.3 s
## before the cue; 0.55 s off, a full Swing is stopped. Softer Swings have
## a window too, earlier still.
## Walkers go in on the DONG.
const GOLF_FU_GAUNTLET_RELEASE := -0.1
const GOLF_FU_GAUNTLET_MARK := 15.0
## Golf-Fu props' own sounds (dummies' clacks, a water wheel's turn, a
## lantern's ting...) play only for a prop on screen (client only,
## GolfFuGimmickView.play_at): its spot within GOLF_FU_PROP_SOUND_MARGIN of
## the screen's half-size past the edge (0.15: 15% more), fading from full
## at the screen's middle to GOLF_FU_PROP_SOUND_EDGE_DB at its edge and
## GOLF_FU_PROP_SOUND_EDGE_DB * 2 at the margin; silent beyond. Repeats of
## one sound (clack_1, clack_2 count as one) closer than
## GOLF_FU_PROP_SOUND_GAP s apart play once, so clicks never stack.
const GOLF_FU_PROP_SOUND_MARGIN := 0.15
const GOLF_FU_PROP_SOUND_EDGE_DB := -6.0
const GOLF_FU_PROP_SOUND_GAP := 0.09
## Bamboo Bend's pincer (dummy group 1): both its dummies lift their arms
## this long (s) into the cycle, on the second clack, together, for
## GOLF_FU_PINCER_OPEN s.
const GOLF_FU_PINCER_LIFT := 1.0
const GOLF_FU_PINCER_OPEN := 1.0
## Bots play a ball through a gauntlet beside its posts, to this many m past the last.
const GOLF_FU_GAUNTLET_BEYOND := 6.0
## Bots: the longest a bot waits for a dummy's (or any striker's) gap before
## it plays anyway, and how far ahead (s) it looks for a striker on its way.
const GOLF_FU_BOT_STRIKER_WAIT := 4.5
## After its longest wait a bot goes on for this long (s) before it waits again.
const GOLF_FU_BOT_STRIKER_GO := 1.5
const GOLF_FU_BOT_STRIKER_LOOK := 4.0
## Bots: the time they mean to stand at their ball for a shot, inside a sweep (s).
const GOLF_FU_BOT_STRIKER_STAND := 0.9
## Bots standing in a sweep step out of it when an arm comes within this (s).
const GOLF_FU_BOT_STRIKER_DUCK := 0.4
## Bots: a shot's run is reckoned at this fraction of the felt's drag at
## least (lacquer), when looking for dummies near its line.
const GOLF_FU_BOT_STRIKER_GLIDE := 0.25
## Bots play a ball down a gauntlet this far (m) clear of the posts.
const GOLF_FU_BOT_STRIKER_LANE := 0.6
## Bots stepping round or out of a sweep aim this far (m) ahead.
const GOLF_FU_BOT_STRIKER_STEP := 1.5
## Bots look ahead at the arms in steps of this (s).
const GOLF_FU_BOT_STRIKER_TICK := 0.1
## A bot plays a ball to beside a lone dummy on a side it can stand behind
## the ball for: floor this far (m) behind it, with this much room (m).
const GOLF_FU_BOT_STRIKER_BEHIND := 1.6
const GOLF_FU_BOT_STRIKER_ROOM := 0.75
const GOLF_FU_BOT_STRIKER_SLACK := 0.15  ## s a bot's shot must stay clear either side of its planned release
# (gong gate)
## The gong gate (GolfFuGongGates, hole data "gong_gates"): a railed bridge
## with a portcullis where it leaves the band. Striking the gong (a Swing,
## Combo hit or Signature sweep, a projectile landing within
## GOLF_FU_GATE_PROJECTILE_ROOM m of it, or a ball into it at
## GOLF_FU_GATE_BALL m/s or more) opens it for GOLF_FU_GATE_OPEN s; striking it
## while open does nothing. Shut, the portcullis is a GOLF_FU_GATE_BAR m solid
## across the bridge; as it falls it shoves a fighter under it to the side its
## centre is on (a Hazard strike: knock GOLF_FU_GATE_KNOCK m/s, drain
## GOLF_FU_GATE_DRAIN), and a ball to its near side. The gong's face is
## GOLF_FU_GATE_GONG_HALF m either side of its middle on a stand
## GOLF_FU_GATE_STAND m either side, GOLF_FU_GATE_GONG_THICK m thick.
const GOLF_FU_GATE_OPEN := 4.0
## After it slams the gong does nothing for this long (s): it can't be held open.
const GOLF_FU_GATE_REST := 1.5
const GOLF_FU_GATE_BALL := 3.0
const GOLF_FU_GATE_PROJECTILE_ROOM := 1.2
const GOLF_FU_GATE_BAR := 0.15
const GOLF_FU_GATE_KNOCK := 5.0
const GOLF_FU_GATE_DRAIN := 8.0
const GOLF_FU_GATE_GONG_HALF := 0.85
const GOLF_FU_GATE_STAND := 1.15
const GOLF_FU_GATE_CLEAR := 3.3  ## m: a fighter higher than this is not under the falling portcullis
const GOLF_FU_GATE_GONG_THICK := 0.2
## Bots: a ball must reach the gate line this many s before it shuts; a bot
## goes to strike the gong for its own ball when the shut gate lies within
## GOLF_FU_GATE_BOT_LOOK m along that ball's line.
const GOLF_FU_GATE_BOT_SPARE := 0.4
const GOLF_FU_GATE_BOT_LOOK := 30.0
# (temple bell)
## The temple bell (GolfFuTempleBells, hole data "temple_bells"): a solid
## GOLF_FU_BELL_SOLID m round, its frame's posts GOLF_FU_BELL_POST m round
## GOLF_FU_BELL_POSTS m either side. A fighter knocked into it at
## GOLF_FU_BELL_KNOCK m/s or more (walking never) rings it: every ball resting
## (slower than GOLF_FU_BELL_REST m/s) within GOLF_FU_BELL_RADIUS m gets a push
## of GOLF_FU_BELL_SHAKE m/s, its way drawn from the Round's seeded generator.
## Then it rests GOLF_FU_BELL_COOLDOWN s.
const GOLF_FU_BELL_SOLID := 1.3
const GOLF_FU_BELL_POST := 0.25
const GOLF_FU_BELL_POSTS := 2.3
const GOLF_FU_BELL_KNOCK := 5.0
const GOLF_FU_BELL_REST := 0.3
const GOLF_FU_BELL_RADIUS := 10.0
const GOLF_FU_BELL_SHAKE := 4.0
const GOLF_FU_BELL_COOLDOWN := 4.0
## The fighter whose knock rings the bell is Stunned (Fighter.stun) this long.
const GOLF_FU_BELL_STUN := 1.0
## Fighters higher than this (m) fly past the bell without ringing it.
const GOLF_FU_BELL_TOP := 2.0
# (water wheels)
## Bamboo water wheels (GolfFuWaterWheels, hole data "water_wheels"): a paddle
## is down in the gate GOLF_FU_WHEEL_DOWN s of every GOLF_FU_WHEEL_CYCLE s (a
## pure function of the clock, offset by the wheel's phase), a solid strip
## across the gate GOLF_FU_WHEEL_HALF m either side of the wheel's line. It
## bats balls on (or back) at GOLF_FU_WHEEL_BAT m/s or their own pace, and
## strikes fighters (knock GOLF_FU_WHEEL_KNOCK m/s, drain _DRAIN).
const GOLF_FU_WHEEL_CYCLE := 1.4
const GOLF_FU_WHEEL_DOWN := 0.5
const GOLF_FU_WHEEL_HALF := 0.3
const GOLF_FU_WHEEL_TOP := 1.5
const GOLF_FU_WHEEL_BAT := 7.0
const GOLF_FU_WHEEL_KNOCK := 7.0
const GOLF_FU_WHEEL_DRAIN := 15.0
const GOLF_FU_WHEEL_RADIUS := 2.7  ## the wheel drawn (client), m
## A ball higher than this (m) is not batted by a paddle coming down.
const GOLF_FU_WHEEL_BALL_TOP := 1.0
## A gate wheel's fixed bat (m/s, a wheel entry's `bat`): a mistimed ball is
## turned back only a few metres (never into a stream behind it, or bounced
## between two wheels for a free second try).
const GOLF_FU_WHEEL_GATE_BAT := 4.5
# (abacus)
## The giant abacus (GolfFuAbacus, hole data "abacus"): rods across the path,
## each with beads (discs GOLF_FU_BEAD_TOP m tall) that slide only along it.
## A strike (Swing, Combo hit, Shockwave, a projectile at GOLF_FU_BEAD_STRIKE
## m/s; a fighter knocked into one at its own pace, past GOLF_FU_BEAD_KNOCK_MIN
## m/s) sets a bead's speed to the strike's along-rod part times
## GOLF_FU_BEAD_SHOVE, up to GOLF_FU_BEAD_MAX; a ball nudges it at
## GOLF_FU_BEAD_NUDGE times its speed into it. Beads slow at
## GOLF_FU_BEAD_FRICTION m/s2, knock each other (equal masses, elastic) and
## stop at the rod's ends. A clack sounds past GOLF_FU_BEAD_CLACK m/s.
const GOLF_FU_BEAD_STRIKE := 10.0
const GOLF_FU_BEAD_SHOVE := 0.8
const GOLF_FU_BEAD_MAX := 8.0
const GOLF_FU_BEAD_NUDGE := 0.3
const GOLF_FU_BEAD_FRICTION := 3.0
const GOLF_FU_BEAD_KNOCK_MIN := 2.0
const GOLF_FU_BEAD_TOP := 1.5
const GOLF_FU_BEAD_CLACK := 0.3
## Bots: a putt that would reach a shut rod within GOLF_FU_BEAD_BOT_LOOK m is
## played to stop GOLF_FU_BEAD_BOT_SHORT m short of its beads (GolfFuAbacus).
const GOLF_FU_BEAD_BOT_LOOK := 60.0
const GOLF_FU_BEAD_BOT_SHORT := 3.0
## Bots: a ball played through an opened gap stops GOLF_FU_BEAD_BOT_PAST m
## past the rod when another shut rod lies ahead, else rolls on
## GOLF_FU_BEAD_BOT_OPEN m past the gap.
const GOLF_FU_BEAD_BOT_PAST := 2.4
const GOLF_FU_BEAD_BOT_OPEN := 14.0
## Bots: how near (m) the planned spot a bot must stand to play its ball
## through a gap.
const GOLF_FU_BEAD_BOT_AT := 0.5
## Bots: how far (m) past a bead's edge plus their own room they walk round
## a bead in their way.
const GOLF_FU_BEAD_BOT_ROUND := 0.3
## Bots: after this long (s) on one unchanged abacus plan they leave it to
## the brain's own play (its rescue) until the ball or the plan moves.
const GOLF_FU_BEAD_BOT_GIVE_UP := 8.0
## Bots: a ball slower than this (m/s) has stopped; a gap must be this much
## (m) wider than the bot or ball to count; how far (m) beyond a bead's edge
## and its own room a bot lines up before a gap and goes through it, from
## within GOLF_FU_BEAD_BOT_MOUTH m of it; and how far (degrees) past half its
## Swing's arc its own ball counts as in the way of a tap at a bead.
const GOLF_FU_BEAD_BOT_STILL := 0.05
const GOLF_FU_BEAD_BOT_SPARE := 0.1
const GOLF_FU_BEAD_BOT_LINE_UP := 0.45
const GOLF_FU_BEAD_BOT_MOUTH := 1.5
const GOLF_FU_BEAD_BOT_ARC_SPARE := 15.0
## How much of a ball's speed into a bead comes back: heavy wooden beads
## deaden a ball, so one off a shut rod doesn't skate far back down the
## lacquer.
const GOLF_FU_BEAD_BOUNCE := 0.3
## A projectile that stops within a bead's radius plus this (m) shoves it.
const GOLF_FU_BEAD_PROJECTILE_ROOM := 0.5
# (taiko drums)
## A thrown fighter whose flat speed differs from the throw's by more than this (m/s) was struck: on its own.
const GOLF_FU_DRUM_STRUCK := 0.5
## Bots walk round a drum only toward a spot on the same Leg: one whose path
## distance differs from theirs by more than the straight distance plus this
## (m) is on another Leg, reached along the path.
const GOLF_FU_DRUM_BOT_OTHER_LEG := 3.0
## Taiko drums (GolfFuTaikoDrums, hole data "taiko_drums"). A plain drum: a
## ball rolling onto its skin faster than GOLF_FU_DRUM_MIN m/s pops
## GOLF_FU_DRUM_POP m/s up, its pace turned along the drum's throw line
## (flying over rails and the void until it lands); a fighter stepping on
## bounces GOLF_FU_DRUM_BOUNCE m/s up, once. A throw drum throws whatever
## comes onto it (a ball faster than GOLF_FU_DRUM_THROW_MIN m/s, a fighter
## stepping or landing on) along its line in a fixed GOLF_FU_DRUM_THROW_TIME
## s arc onto its target, the throw shortened by up to GOLF_FU_DRUM_GLANCE of
## it the more glancing the hit (heading past the middle by up to the
## radius); a thrown ball lands dead, rolling on at GOLF_FU_DRUM_LAND_ROLL
## m/s along the line.
const GOLF_FU_DRUM_POP := 16.0
const GOLF_FU_DRUM_MIN := 3.0
const GOLF_FU_DRUM_BOUNCE := 5.0
const GOLF_FU_DRUM_THROW_TIME := 1.0
const GOLF_FU_DRUM_THROW_MIN := 1.0
const GOLF_FU_DRUM_GLANCE := 0.6
const GOLF_FU_DRUM_LAND_ROLL := 1.0
const GOLF_FU_DRUM_STILL := 0.05  ## m/s: slower than this, a fighter comes on with no heading
const GOLF_FU_BLOCK_B_END := 0  ## (marks the end of builder B's block)
# Builder C (moving floor): GOLF_FU_<FAMILY>_... below.
## Wind dragon (gimmicks/winds.gd): every GOLF_FU_WIND_CYCLE s it inhales
## for GOLF_FU_WIND_WARN s (the Telegraph), then breathes a gust for
## GOLF_FU_WIND_GUST s across its zone: balls on the ground there gain
## GOLF_FU_WIND_PUSH m/s per s across it, fighters drift GOLF_FU_WIND_DRIFT m/s.
const GOLF_FU_WIND_CYCLE := 5.0
const GOLF_FU_WIND_WARN := 0.8
const GOLF_FU_WIND_GUST := 1.2
const GOLF_FU_WIND_PUSH := 7.0
const GOLF_FU_WIND_DRIFT := 3.0
const GOLF_FU_WIND_BALL_MAX := 12.0  ## m/s: a gust never blows a ball faster (GolfFuBall's 19 m/s cap)
const GOLF_FU_WIND_BOT_SLACK := 0.6  ## s of calm to spare a bot wants before it crosses
## See-saw bridge (gimmicks/see_saws.gd): the tilt (-1..1, + sinks the far
## end) eases toward sum(weight x m from the pivot) / GOLF_FU_SEESAW_STIFF at
## GOLF_FU_SEESAW_RATE a second; its ends stand +-GOLF_FU_SEESAW_LIFT m off
## level; fighters on it drift downhill at GOLF_FU_SEESAW_DRIFT x tilt m/s
## (instead of the slope's own drift), balls roll on its slope.
const GOLF_FU_SEESAW_STIFF := 5.0  ## a medium 5 m out tips it all the way
const GOLF_FU_SEESAW_RATE := 1.0
const GOLF_FU_SEESAW_LIFT := 1.2
const GOLF_FU_SEESAW_DRIFT := 2.0
const GOLF_FU_SEESAW_BALL_WEIGHT := 0.2
const GOLF_FU_SEESAW_TOUCH := 0.95  ## tilt at which an end touches down (its thump)
## Crumbling tiles, the dragon's back (gimmicks/crumbling_tiles.gd): tiles
## GOLF_FU_TILE_LENGTH m long; one touched by a fighter's or ball's centre is
## gone GOLF_FU_TILE_CRUMBLE s later, for GOLF_FU_TILE_REGROW s, the last
## GOLF_FU_TILE_RISE s of it rising back (its Telegraph, not floor yet).
const GOLF_FU_TILE_LENGTH := 2.0
const GOLF_FU_TILE_CRUMBLE := 0.6
const GOLF_FU_TILE_REGROW := 8.0
const GOLF_FU_TILE_RISE := 0.5
## Swaying decks (GolfFuSway): Vector4(cycle s, calm s, top push m/s, phase
## s). The dragon's back rolls as the stone dragon breathes; the see-saw is
## rocked by the bell under its pivot. Each calm is long enough to walk the
## void span (20 m, 13 m) if you step on as it starts; mid-roll, the push
## (about 2.2 x top m over the roll) carries a walker off its 3 m deck.
const GOLF_FU_DRAGON_SWAY := Vector4(7.0, 3.0, 2.0, 0.0)
const GOLF_FU_SEESAW_SWAY := Vector4(6.0, 3.0, 1.6, 1.5)
const GOLF_FU_SWAY_BOT_SLACK := 0.3  ## s of calm to spare a bot wants before it steps on
const GOLF_FU_TILE_BOT_CLEAR := 6.0  ## m: a bot crosses only with no rival this near the tiles
## Turning courtyard (gimmicks/courts.gd): a round floor with a ring wall
## turning once per GOLF_FU_COURT_TURN s, with a gold and a plain door
## GOLF_FU_COURT_DOOR m wide. The doors are apart by the gates' angle plus
## GOLF_FU_COURT_CROSS s of turn (a walker's crossing). Fighters pass the wall
## only where a door lines up with a gate (held at any height, within
## GOLF_FU_COURT_DEPTH m of it); balls bounce off it anywhere else.
const GOLF_FU_COURT_TURN := 20.0
const GOLF_FU_COURT_DOOR := 3.0
const GOLF_FU_COURT_CROSS := 3.9
const GOLF_FU_COURT_DEPTH := 1.4
const GOLF_FU_COURT_STEP := 0.25  ## m along the path looking for where it crosses the rim
const GOLF_FU_COURT_WALL := 0.15  ## m: the wall's half-thickness for balls
const GOLF_FU_COURT_BOUNCE := 0.3  ## of a ball's speed into the wall that comes back (plaster, not a gong)
const GOLF_FU_COURT_BOT_PACE := 6.0  ## m/s a bot reckons its putt reaches the wall at
const GOLF_FU_COURT_BOT_NEAR := 10.0  ## m from the wall within which a bot times its putt
const GOLF_FU_COURT_BOT_SLACK := 0.2  ## s either side of its reckoning a door must be lined up
const GOLF_FU_COURT_BOT_LOOK := 30.0  ## m along a putt a bot looks for the wall
const GOLF_FU_COURT_BOT_WAIT := 1.6  ## m from the wall a bot waits at a gate
const GOLF_FU_COURT_BOT_WALK := 0.6  ## s a door must stay lined up for a bot to walk through
## Carry zones (gimmicks/carry.gd): walking over your own ball there (resting,
## or slower than GOLF_FU_CARRY_PICKUP m/s) picks it up; carrying, you walk at
## GOLF_FU_CARRY_WALK and can't sprint. Any hit knocks it loose at
## GOLF_FU_CARRY_KNOCK m/s along the knock; a Swing or Combo hit sets it down
## in front; leaving the zone sets it down where you left.
const GOLF_FU_CARRY_PICKUP := 2.0
const GOLF_FU_CARRY_WALK := 0.75
const GOLF_FU_CARRY_KNOCK := 3.0
const GOLF_FU_CARRY_HEIGHT := 1.1  ## m above the floor a carried ball rides
const GOLF_FU_CARRY_SET_GAP := 0.1  ## m between a fighter and the ball it sets down in front
## Bamboo spikes (GolfFuBambooSpikes, hole data "bamboo_spikes"): rows across
## Bell Temple's carry stair. Each GOLF_FU_SPIKE_CYCLE s: down, a
## GOLF_FU_SPIKE_TELL s tell (tips out GOLF_FU_SPIKE_PEEK of the way, a
## rattle), then GOLF_FU_SPIKE_UP s up. Up, a row GOLF_FU_SPIKE_DEPTH m deep
## strikes fighters on the floor on it (below GOLF_FU_SPIKE_TOP m; a Dodge
## too) once a rise: GOLF_FU_SPIKE_KNOCK m/s back down the stair,
## GOLF_FU_SPIKE_DRAIN Balance. Bots wait within GOLF_FU_SPIKE_BOT_NEAR m of
## a row until it will stay down long enough to cross at
## GOLF_FU_SPIKE_BOT_PACE m/s with GOLF_FU_SPIKE_BOT_MARGIN m to spare.
const GOLF_FU_SPIKE_CYCLE := 2.4
const GOLF_FU_SPIKE_TELL := 0.6
const GOLF_FU_SPIKE_UP := 0.7
const GOLF_FU_SPIKE_PEEK := 0.2
const GOLF_FU_SPIKE_DEPTH := 1.2
const GOLF_FU_SPIKE_TOP := 0.5
const GOLF_FU_SPIKE_KNOCK := 7.0
const GOLF_FU_SPIKE_DRAIN := 12.0
const GOLF_FU_SPIKE_BOT_NEAR := 0.8
const GOLF_FU_SPIKE_BOT_PACE := 3.0
const GOLF_FU_SPIKE_BOT_MARGIN := 0.5
## Stairs (gimmicks/stairs.gd, Bell Temple): on a "steps" zone a grounded
## ball moving uphill is stopped dead at the next step edge (it can't be
## putted up), and where the stair is steeper than GOLF_FU_STAIRS_TUMBLE_GRADE
## a ball tumbles down at GOLF_FU_STAIRS_TUMBLE m/s^2 more (at most
## GOLF_FU_STAIRS_TUMBLE_MAX m/s). The monks' chute ("chute" zone) is polished
## stone, balls only (fighters are held off its foot and slide down it): a
## ball rolls there at GOLF_FU_STAIRS_CHUTE_DRAG of the felt's drag and is
## pulled back down; only a full Swing (by its launch speed for the animal)
## on the true line climbs it, the same line for every animal; a miss rolls
## all the way back past the foot.
const GOLF_FU_STAIRS_STOP_EVENT := 1.0  ## m/s of uphill speed a step edge must stop to clack
const GOLF_FU_STAIRS_TUMBLE_GRADE := 0.12
const GOLF_FU_STAIRS_TUMBLE := 3.0
const GOLF_FU_STAIRS_TUMBLE_MAX := 6.0
const GOLF_FU_STAIRS_CHUTE_DRAG := 0.2
const GOLF_FU_STAIRS_CHUTE_PULL := 1.0  ## m/s^2 more down the chute (nothing rests on it)
const GOLF_FU_STAIRS_CHUTE_FULL := 0.95  ## charge a stroke must have (by its launch speed) to climb the chute
const GOLF_FU_STAIRS_CHUTE_FULL_SLACK := 0.15  ## m/s under that speed still counted full
const GOLF_FU_STAIRS_CHUTE_SLIP := 4.0  ## m/s^2 more down the chute for a ball not from a full Swing
const GOLF_FU_STAIRS_CHUTE_LINE := -0.1  ## m across from the chute zone's middle to its true line (the divider's face is inside the zone)
const GOLF_FU_STAIRS_CHUTE_LANE := 0.25  ## m either side of the true line a ball rolls clean
const GOLF_FU_STAIRS_CHUTE_SCRUB := 30.0  ## m/s^2 of uphill speed the lips scrub off a ball off the line
const GOLF_FU_STAIRS_CHUTE_MOUTH := 1.4  ## m into the chute's foot a fighter is held back from
const GOLF_FU_STAIRS_CHUTE_SLIDE := 12.0  ## m/s a fighter on the chute slides down it
## The river (gimmicks/tide.gd, River Festival): always full, its current
## running BACK toward the upstream bank. A ball in it eases toward
## GOLF_FU_TIDE_FLOW m/s back at GOLF_FU_TIDE_GRIP a second (no felt drag);
## a fighter in it wades at GOLF_FU_WADE with no sprint and is pulled back
## at GOLF_FU_TIDE_PULL m/s (in a Dodge's roll too), faster than anyone
## wades or Dodges: the boats are the only way across.
const GOLF_FU_TIDE_FLOW := 4.0
const GOLF_FU_TIDE_GRIP := 2.0
const GOLF_FU_TIDE_PULL := 9.0
const GOLF_FU_WADE := 0.6
## Dragon boats: decks GOLF_FU_BOAT_LENGTH x GOLF_FU_BOAT_BEAM m. Each waits
## docked at the upstream bank GOLF_FU_BOAT_WAIT s, sounding its horn
## GOLF_FU_BOAT_HORN s before it leaves, glides down at GOLF_FU_BOAT_SPEED
## m/s, waits GOLF_FU_BOAT_HOLD s at the far dock tipping its load ashore
## (balls at GOLF_FU_BOAT_TIP m/s, landing GOLF_FU_BOAT_SHORE m past the
## water; fighters on the last boat's length of the river, its landing, are
## pushed ashore at GOLF_FU_BOAT_TIP_PUSH m/s), and spends
## GOLF_FU_BOAT_UNDER s out of sight under the dock. A ball coming onto a
## docked deck slower than GOLF_FU_BOAT_TAKE m/s rides; a faster one (or
## any meeting a sailing boat) bounces off the hull keeping
## GOLF_FU_BOAT_BOUNCE of its speed against it.
const GOLF_FU_BOAT_LENGTH := 4.8
const GOLF_FU_BOAT_BEAM := 1.6
const GOLF_FU_BOAT_SPEED := 4.0
const GOLF_FU_BOAT_WAIT := 5.0
const GOLF_FU_BOAT_OVERLAP := 0.6  ## m a docked boat's stern lies up on the bank (no water to cross boarding)
const GOLF_FU_BOAT_HORN := 1.5
const GOLF_FU_BOAT_HOLD := 1.5
const GOLF_FU_BOAT_UNDER := 1.0
const GOLF_FU_BOAT_TAKE := 11.0  ## (faster than any animal's softest Swing)
const GOLF_FU_BOAT_BOUNCE := 0.5
const GOLF_FU_BOAT_TIP := 2.0
const GOLF_FU_BOAT_TIP_PUSH := 4.0
const GOLF_FU_BOAT_SHORE := 0.3
## Floating lanterns: soft Bumpers for balls (GOLF_FU_LANTERN_BOUNCE of the
## speed into them comes back), GOLF_FU_LANTERN_RADIUS m round, drifting
## back with the current.
const GOLF_FU_LANTERN_RADIUS := 0.45
const GOLF_FU_LANTERN_BOUNCE := 0.3
## Bots: going across the river they board a docked boat that leaves in no
## less than GOLF_FU_TIDE_BOT_SLACK s, lining up on the bank behind its stern
## (within GOLF_FU_TIDE_BOT_LINE m of its line) first; with none docked they
## wait GOLF_FU_TIDE_BOT_BANK m up the bank. Their ball within
## GOLF_FU_TIDE_BOT_PUTT m of the water is putted onto a docked deck that
## leaves in no less than GOLF_FU_TIDE_BOT_PUTT_SLACK s, to arrive at about
## GOLF_FU_TIDE_BOT_ARRIVE m/s.
const GOLF_FU_TIDE_BOT_SLACK := 0.3
const GOLF_FU_TIDE_BOT_PUTT_SLACK := 2.5
const GOLF_FU_TIDE_BOT_LINE := 0.5
const GOLF_FU_TIDE_BOT_BANK := 2.0
const GOLF_FU_TIDE_BOT_PUTT := 12.0
const GOLF_FU_TIDE_BOT_ARRIVE := 2.0
const GOLF_FU_TIDE_BOT_THERE := 0.5  ## m from a deck's middle or its bank spot a bot stands still
## A bot that carried its ball across walks it this far past the far dock
## (out of River Festival's carry zone, s 174) to set it down and play on.
const GOLF_FU_TIDE_BOT_SET_DOWN := 5.0
const GOLF_FU_TIDE_BOT_SHORE_SPREAD := 3.0  ## m either side of the path a bot keeps going ashore
const GOLF_FU_TIDE_BOT_HELD := 1.5  ## m: a ball up this near a bot is in its arms
const GOLF_FU_TIDE_CARRIED_Y := 0.5  ## m: a ball higher than this off the floor is being carried

const GOLF_FU_TIDE_BOT_STERN := 1.0  ## m in from a boat's stern a bot lines up and aims
const GOLF_FU_TIDE_BOT_STEP_ON := 0.2  ## m before the water's edge a bot steps straight aboard
const GOLF_FU_TIDE_BOT_AIM_SIDE := 0.4  ## m either side of a deck's line a bot's putt may aim
const GOLF_FU_BLOCK_C_END := 0  ## (marks the end of builder C's block)
## Optional keys for every winding hole (GolfFu.course resolves them once):
## - widths: the half-width at each waypoint (at a bend, its middle), eased
##   in and out between them like heights; "width" alone keeps it even. Add a
##   waypoint in a straight line to taper mid-leg.
## - along: furniture placed by path coordinates, (s, across): s m along the
##   centreline from the tee end, across m off it (+ to the right walking
##   toward the cup). Keys as the plain lists, each entry with (s, across)
##   where the plain one has (x, z): bumpers Vector3(s, across, radius),
##   risers Vector4(s, across, radius, phase), sliders [Vector2(s, across)
##   from, to, radius, period, phase], mounds Vector4(s, across, radius,
##   height), lost Vector3(s, across, radius); sand and lost also take
##   Rect2(s, across, length along, width across), a patch that bends with the
##   path. They are added after the plain (x, z) ones.
## - lost: lost-ball zones by (x, z): Vector3(x, z, radius) or Rect2. A ball
##   that comes to the ground in one Dunks (GOLF_FU_DUNK_TIME).
## - open: rail-less stretches, Vector3(s from, s to, side): side -1 the left
##   rail, 1 the right, 0 both. A ball rolls off there into the void (a Dunk).
## - stations: Vector2(s, half-width) pairs, the half-width eased in and out
##   between them and held past either end (in place of widths), as
##   tools/golf_fu_sketch.py gives them.
## - along "tee" and "cup": Vector2(s, across), in place of plain tee and cup.
## - walls: tall edge walls, [s from, s to, side, kind] (GolfFuWalls: Hedges,
##   balustrades, bamboo walls); along "segments": free-standing walls
##   [Vector2(s, across) from, to, half-thickness, kind].
## - bridges: floor pieces across the void, [s from, s to, half-width, kind]
##   (GolfFuBridges: "bridge" railed, "plank" railless).
## - rises: steps up the path, Vector3(s middle, height, over m): the ground
##   climbs `height` eased over `over` m, on top of the waypoints' heights
##   (Cloud Stair's cloud steps). Keep height / over under 0.4 (the floor
##   never steps: test_golf_fu_winding).
## Course layouts. bumpers: Vector3(x, z, radius), fixed. risers: Vector4(x, z,
## radius, phase seconds). sliders: [from, to, radius, period, phase seconds],
## a drum rolling back and forth between two spots, kept two metres clear of
## the rails so it never pushes a fighter off. route: waypoints for bots.
## Terrain (optional; flat without): base height, slopes: Vector3(x from, x to,
## rise) each a ramp across the whole width, heights adding up along the hole;
## mounds: Vector4(x, z, radius, height), a smooth hill (or a bowl, < 0).
## A winding hole has path, width, bend and heights instead of the straight
## 72 m strip (see GOLF_FU_LEG_GAP), and no route: bots follow the path.
const GOLF_FU_COURSES := {
	# 1. Bamboo Bend (docs/golf-fu-course.md, tools/golf_fu_sketch.py): a lazy
	# S with a 0.6 m hump. The 17 m tee lawn tapers to 9 m; the quiet lane
	# behind the bamboo row ends in sand; wooden dummy A mid-fairway; the
	# lacquered lane from just past the pace mark (s 76) into the 6 m walled
	# dummy gauntlet, the bamboo ski-jump hopping into it, the pincer on the
	# approach and a calm cup.
	"bamboo_bend": {"title": "Bamboo Bend",
		"path": [Vector2(-72, -12), Vector2(-64, -12), Vector2(-44, -12), Vector2(-26, -12), Vector2(-4, 8),
			Vector2(16, 8), Vector2(30, 8), Vector2(48, -10), Vector2(66, -10)],
		"width": 6.5, "bend": 16.0,
		"stations": [Vector2(0, 8.5), Vector2(18, 8.5), Vector2(30.5, 6.0), Vector2(52, 6.0), Vector2(59.5, 4.5),
			Vector2(81.5, 4.5), Vector2(89, 3.0), Vector2(116, 3.0), Vector2(126.5, 4.5), Vector2(140, 4.5),
			Vector2(150, 6.5)],
		"heights": [0.0, 0.0, 0.0, 0.0, 0.6, 0.6, 0.6, 0.0, 0.0],
		"walls": [[88.5, 101.5, 0.0, "bamboo"]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(146, 0),
			"bumpers": [Vector3(12, -2.5, 1.0), Vector3(17, -2.5, 1.0), Vector3(22, -2.5, 1.0)],
			"sand": [Rect2(26, -5.8, 9, 3.6), Rect2(118, -2.9, 7, 1.9)]},
		"lacquer": [[78.0, 101.5, -2.9, 2.9]],
		# The ski-jump only hops a ball into dummy 1's mouth (lift 2.5 m/s,
		# landing about s 91.5): a gamble on the bounce, still on the
		# gauntlet's timing, never a way round it.
		"kickers": [[87.5, -1.6, 1.0, 2.5, 10.9]],
		# Dummy A off centre mid-fairway, the gauntlet (group 0, neighbours
		# turning opposite ways, a wave down the line from the DONG), then the
		# pincer before the green (group 1): two dummies side by side across
		# the 9 m approach, shut across its whole width, both lifting their
		# arms at once on the second clack. The cup itself is calm.
		"mook_jongs": [[60.0, 1.0, 2.3, 1], [91.0, 0.0, 2.3, 1, 0], [95.0, 0.0, 2.3, -1, 0], [99.0, 0.0, 2.3, 1, 0],
			[132.0, 2.25, 2.1, 1, 1], [132.0, -2.25, 2.1, -1, 1]],
		"mook_jongs_beats": [[GOLF_FU_GAUNTLET_CYCLE - 1.0, GOLF_FU_GAUNTLET_LAG, GOLF_FU_GAUNTLET_OPEN],
			[GOLF_FU_PINCER_LIFT, 0.0, GOLF_FU_PINCER_OPEN]]},
	# Lantern Banks (docs/golf-fu-course.md, hole 2; tools/golf_fu_sketch.py's
	# numbers): a hairpin round a koi pond, the return Leg 20 m beside the tee
	# Leg, then a dog-leg to the green. The gong gate bridge (gong at s 12,
	# by the tee) jumps from the tee Leg (s 22) right over the hairpin to
	# the dog-leg (s 146); the gold trap lantern sweeps the tee Leg at s 31 (only
	# the stream lane is never under it) and the violet one swings across the
	# bridge's middle; the stream pours into the hairpin's koi pond. The tee
	# Leg runs down 1.1 m to the pond, the return Leg climbs 0.9 m to the
	# dog-leg, and the dog-leg drops 0.6 m to the green, so the bridge's
	# landing is about level with its start (no crease where it lands).
	"lantern_banks": {"title": "Lantern Banks",
		"path": [Vector2(-40, -10), Vector2(-32, -10), Vector2(-10, -10), Vector2(14, -10), Vector2(38, -10),
			Vector2(38, 10), Vector2(18, 10), Vector2(-14, 10), Vector2(-28, 24), Vector2(-46, 24)],
		"width": 6.5, "bend": 10.0,
		"stations": [Vector2(0, 8.0), Vector2(18, 8.0), Vector2(36, 4.5), Vector2(56, 4.5), Vector2(68, 6.5),
			Vector2(98, 6.5), Vector2(108, 4.5), Vector2(120, 4.5), Vector2(126, 3.5), Vector2(134, 3.5),
			Vector2(140, 4.5), Vector2(165, 4.5), Vector2(176, 6.0)],
		"heights": [2.2, 2.2, 1.8, 1.4, 1.1, 1.1, 1.1, 2.0, 1.4, 1.4],
		# The gate bridge leaves the tee Leg 18 m from the tee and lands on
		# the dog-leg (s 146), 26 m from the cup: 124 m of 178 skipped.
		"gong_gates": [[22.0, 146.0, 1.3, 12.0, 3.4]],
		"traps": [[31.0, [-1.0, 3.6], 4.5, 3.15, 8.0, -1.0, "gold", [[-4.2, -1.9]]],
			[["gong_gates", 0, 0.5], [-1.8, 1.8], 3.0, 0.0, 16.0, 0.5, "violet", []]],
		"streams": [[10.0, 69.0, -4.2, -2.0]],
		"ponds": [Vector3(70.5, -3.9, 2.4), Vector3(177.8, -5.2, 1.0)],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(172, 0),
			"bumpers": [Vector3(26, 2.6, 1.1), Vector3(40, 1.8, 1.1)],
			"risers": [Vector4(86, -3.0, 1.0, 0.0)],
			"sliders": [[Vector2(145, -1.6), Vector2(145, 1.6), 0.9, 4.6, 0.0]],
			"sand": [Rect2(116, -3.6, 6, 2.4)]}},
	# 3. Jade Pavilion: a U of lacquered halls on a 0.6 m terrace. A 17 m
	# tee court with sticky rice spilled on it, the halls (lacquer from s 62
	# over the green, which drops away again), the giant abacus across the
	# hall, and a rice catch line behind the cup (no magnet jade: the
	# playtest found it did nothing).
	"jade_pavilion": {"title": "Jade Pavilion",
		"path": [Vector2(-50, 10), Vector2(-42, 10), Vector2(-20, 10), Vector2(22, 10), Vector2(22, -24),
			Vector2(58, -24), Vector2(58, 8)],
		"width": 6.5, "bend": 10.0,
		# 17 m tee court, 13 m felt, then a 7 m lacquered corridor round the
		# first corner (s 62-86.5), 9 m halls and abacus, a 13 m green.
		"stations": [Vector2(0, 8.5), Vector2(16, 8.5), Vector2(26, 6.5), Vector2(46, 6.5), Vector2(56, 4.5),
			Vector2(57, 4.5), Vector2(62, 3.5), Vector2(86.5, 3.5), Vector2(91.5, 4.5), Vector2(141, 4.5),
			Vector2(151, 6.5)],
		# The 0.6 m terrace climbs on the felt (s 30-70), not in the halls as
		# the sketch had it: on lacquer that slope rolled resting balls back.
		# The last hall drops 0.6 m again down the green, so a ball runs on
		# past the cup toward the rice line.
		"heights": [0.0, 0.0, 0.0, 0.6, 0.6, 0.6, 0.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(153, 0), "bumpers": [Vector3(36, -0.5, 1.0)]},
		"rice": [[24.0, 30.0, 1.0, 4.4], [42.0, 48.0, -4.4, -1.4], [144.0, 147.0, -4.7, -3.0], [156.0, 158.5, -5.4, 5.4]],
		"lacquer": [[62.0, 158.0, -4.4, 4.4]],
		"abacus": [[109.5, [-2.7, 0.0, 2.8], 1.0], [116.0, [-2.9, -0.1, 2.7], 1.0], [122.5, [-2.7, 0.1, 2.7], 1.0]]},
	# 4. Thunder Drums: a tight Z of three terraces (0, 1.2, 2.4 m) joined by
	# two gong-wall hairpins, up a 0.5 m tier step to the drum dais. Drum A
	# by the scrum throws balls and fighters onto the middle terrace (a 79 m
	# skip), drum B onto the top one (the second hairpin); a glancing hit
	# drops short into the gap. The way round is cluttered: a rolling drum
	# and a Bumper chicane on the lawn, a Riser at the first hairpin's top, a
	# Bumper chicane on the middle terrace; the dais kicker flies the Slider.
	# Hedges where Legs far apart along the path come within 8.5 m, with a
	# gap where drum A's throw crosses them.
	"thunder_drums": {"title": "Thunder Drums",
		"path": [Vector2(-26, 18), Vector2(-18, 18), Vector2(-6, 18), Vector2(21, 18), Vector2(21, 0), Vector2(-24, 0),
			Vector2(-24, -15), Vector2(-2, -15), Vector2(0, -15), Vector2(8, -15)],
		"width": 6.5, "bend": 8.0,
		"stations": [Vector2(0, 8.5), Vector2(14, 8.5), Vector2(34, 4.5), Vector2(67, 4.5), Vector2(72, 3.5),
			Vector2(100, 3.5), Vector2(105, 4.5), Vector2(122, 4.5), Vector2(132, 6.0)],
		"heights": [0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 2.4, 2.4, 2.9, 2.9],
		"walls": [[0.0, 10.5, -1.0, "hedge"], [15.5, 28.0, -1.0, "hedge"], [64.0, 91.0, 1.0, "hedge"],
			[76.0, 89.5, -1.0, "hedge"], [94.5, 101.0, -1.0, "hedge"],
			[125.0, 143.0, 1.0, "hedge"], [39.0, 64.0, 1.0, "balustrade"], [101.0, 119.0, -1.0, "balustrade"]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(139, 0),
			"bumpers": [Vector3(28, -2.0, 1.0), Vector3(34, 1.5, 1.0), Vector3(74, 0, 1.1), Vector3(80, 1.6, 1.0),
				Vector3(86, -1.6, 1.0)],
			"risers": [Vector4(62, 0, 0.8, 0.0)],
			"sliders": [[Vector2(22, -3.0), Vector2(22, 3.0), 0.9, 3.6, 0.0],
				[Vector2(130.5, -1.6), Vector2(130.5, 1.6), 0.9, 4.0, 0.0]]},
		# The drum gaps in the Hedges, where drum A's throw crosses them.
		"hedge_gaps": [[10.5, 15.5, -1.0], [89.5, 94.5, -1.0]],
		"gong_walls": [[39.0, 66.0], [96.0, 119.0]],
		"kickers": [[126.0, 0.0, 1.8, 14.0, 9.5]],
		# Throw drums: anything coming onto them is thrown, balls and
		# fighters, a square hit onto the target, a glancing one short.
		"taiko_drums": [[13.0, -4.2, 1.2, 92.0, 0.0, true], [95.0, 1.8, 1.2, 119.5, 0.0, true]]},
	# Bell Temple (docs/golf-fu-course.md, hole 5): a tee court and a long
	# first Leg (the quiet lane outside a row of stone lanterns ends at a
	# Slider), a 3.2 m stair (carry zone; step edges stop a putted ball) with
	# the monks' chute beside it, the turning courtyard with the temple bell at
	# its centre, and a high Leg to the green.
	"bell_temple": {"title": "Bell Temple",
		"path": [Vector2(-62, 22), Vector2(-54, 22), Vector2(-30, 22), Vector2(14, 22), Vector2(14, 10),
			Vector2(14, -12), Vector2(14, -30), Vector2(-22, -30), Vector2(-40, -12)],
		"width": 6.5, "bend": 6.0,
		"stations": [Vector2(0, 8.0), Vector2(18, 8.0), Vector2(36, 4.5), Vector2(140, 4.5), Vector2(146, 3.2),
			Vector2(152, 3.2), Vector2(158, 4.5), Vector2(166, 4.5), Vector2(180, 6.0)],
		"heights": [0.0, 0.0, 0.0, 0.0, 0.0, 3.2, 3.2, 3.2, 3.2],
		"carry": [[76.0, 108.0, -4.5, 4.5]],
		"stairs": [[85.5, 108.0, -4.5, 1.6, "steps"], [85.5, 108.0, 2.2, 4.5, "chute"]],
		# Bamboo spike rows across the stair's steps (not the chute), out of
		# step: wait below each for it to drop.
		"bamboo_spikes": [[90.0, -4.5, 1.6, 0.0], [95.0, -4.5, 1.6, 0.3], [100.0, -4.5, 1.6, 0.65],
			[105.0, -4.5, 1.6, 0.35]],
		"courts": [[124.0, -6.0, 11.0, 0.0, -1.0]],
		# The bell hangs at the courtyard's dead centre.
		"temple_bells": [[124.0, -6.0]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(180, 0),
			"bumpers": [Vector3(12, 2.5, 1.0), Vector3(18, 2.5, 1.0), Vector3(24, 2.5, 1.0), Vector3(165, 1.8, 1.0)],
			"sliders": [[Vector2(50, -1.5), Vector2(50, 1.5), 0.9, 4.6, 0.0]],
			"sand": [Rect2(158, -3.6, 6, 2.4)],
			"segments": [[Vector2(86.5, 1.9), Vector2(108.0, 1.9), 0.3, "balustrade"]]}},
	# Hole 6: lantern-festival night on the river. The market quay, 1.2 m up
	# (its stalls are Bumpers, round them the way out of the scrum), over a
	# narrow humped canal bridge, three steps down to the 12 m river Leg under
	# the tide, two steps up onto the dock where the dragon boats tip their
	# load ashore, a bend and a step down onto the barge green, where the
	# moving cup slides across its groove between two stone lions.
	"river_festival": {"title": "River Festival",
		"path": [Vector2(-56, -24), Vector2(-48, -24), Vector2(-16, -24), Vector2(24, -24), Vector2(24, 8), Vector2(-40, 8),
			Vector2(-40, 36), Vector2(-4, 36)],
		"width": 6.5, "bend": 12.0,
		"stations": [Vector2(0, 6.5), Vector2(16, 6.5), Vector2(30, 4.5), Vector2(38, 3.0), Vector2(50, 3.0),
			Vector2(58, 4.5), Vector2(87, 4.5), Vector2(94.5, 6.0), Vector2(196, 6.0), Vector2(206, 5.0)],
		# The quay stands 1.2 m up; the waypoints' heights leave the rises out.
		"heights": [1.2, 1.2, 1.2, 1.2, 1.2, 1.2, 1.2, 1.2],
		# The canal bridge's 0.6 m hump; three steps down to the river; two
		# up onto the dock; a step down onto the barge.
		"rises": [Vector3(39.0, 0.6, 2.5), Vector3(49.0, -0.6, 2.5), Vector3(86.5, -0.4, 2.0), Vector3(90.5, -0.4, 2.0),
			Vector3(94.5, -0.4, 2.0), Vector3(175.0, 0.4, 2.4), Vector3(179.0, 0.4, 2.4), Vector3(199.0, -0.3, 1.6)],
		# The river runs back to the upstream bank: two boats side by side
		# are the way across (and a carry zone lets a golfer carry its ball
		# aboard; bots putt theirs).
		"tide": {"from": 100.0, "to": 170.0, "across": [-6.0, 6.0],
			"boats": [[-1.9, 0.0], [1.9, 0.0]],
			"lanterns": [[3.6, 0.14], [-4.2, 0.37], [0.4, 0.47], [-1.2, 0.69], [4.0, 0.83]]},
		"carry": [[95.0, 174.0, -6.0, 6.0, false]],
		"cup_track": [-3.0, 3.0, 6.0],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(214, 0),
			"bumpers": [Vector3(22, 2.8, 1.2), Vector3(62, -2.4, 1.2), Vector3(58, 1.8, 1.0), Vector3(204, -3.0, 0.9),
				Vector3(204, 3.0, 0.9)]}},
	# Hole 7: an inward coil on volcanic heights. The 13 m plaza, a bend up to
	# the spine (a 7 m ridge, the highest Leg at 3.2 m, with knobs), a corner
	# down 2 m to the last Leg and a bowl green. The dragon mouth swallows a
	# ball at s 84 and drops it from the tail on the spine, in front of the
	# tongue's ramp (lined up to shoot over it); the dragon-tongue
	# kicker throws a hard ball across the last corner; the crumbling dragon's
	# back is the fighters' big shortcut from the spine to the last Leg near
	# the cup; the war drum at the
	# foot of the spine throws a ball on up it. The quiet lane
	# outside the basalt row ends at a Slider.
	"dragon_spine": {"title": "Dragon Spine",
		"path": [Vector2(-44, 22), Vector2(-36, 22), Vector2(-14, 22), Vector2(26, 22), Vector2(36, 10), Vector2(36, -22),
			Vector2(-40, -22), Vector2(-40, -2), Vector2(4, -2)],
		"width": 6.5, "bend": 10.0,
		"stations": [Vector2(0, 6.5), Vector2(20, 6.5), Vector2(40, 4.5), Vector2(123, 4.5), Vector2(137, 3.5),
			Vector2(163, 3.5), Vector2(177, 4.5), Vector2(211, 4.5), Vector2(225, 5.0)],
		"heights": [0.0, 0.0, 0.0, 0.0, 0.5, 1.5, 3.2, 1.2, 0.4],
		# The dragon's back leaves the spine before the tail and the tongue
		# (x -8) and comes down on the last Leg 7 m short of the cup: a 75 m
		# skip of the spine's end, its corner and the last Leg, saving 55 m.
		"crumbling_tiles": [[156.43, 231.84, 1.5, GOLF_FU_DRAGON_SWAY]],
		"mouths": [[84.0, -1.6, 161.4, 1.5]],
		"kickers": [[166.0, -1.5, 1.4, 19.0, GOLF_FU_KICKER_MIN_SPEED, "tongue", Vector2(222, 0)]],
		# The war drum at the corner of Legs 2 and 3 throws a ball about 18 m
		# on along the spine (balls; fighters bounce).
		"taiko_drums": [[114.0, 0.0, 1.2, 132.0, 0.0, false]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(239, 0),
			"bumpers": [Vector3(13, 2.5, 1.0), Vector3(20, 2.5, 1.0), Vector3(27, 2.5, 1.0)],
			"sliders": [[Vector2(50, -1.5), Vector2(50, 1.5), 0.9, 4.5, 0.0]],
			"mounds": [Vector4(128, 1.2, 1.4, 0.5), Vector4(150, 1.2, 1.4, 0.5), Vector4(239, 0, 3.0, -0.4)],
			"risers": [Vector4(226, -2.0, 1.0, 0.0)],
			"sand": [Rect2(228, 1.2, 6, 2.6)]}},
	# Waterfall Run (docs/golf-fu-course.md, hole 8): a long meander down the
	# mountain from 6.5 m to 0. Stream 1 (off the start line, on the outside
	# of the first bend, clear of walkers cutting its corner) is a race that
	# boosts a ball round the bend; the mill wheel and two more at the board's
	# mouth span the fairway and bat mistimed balls back (timing, no dry
	# lane); the pachinko board (s 124-139, 2.6 m down) sorts balls into a koi
	# pond (the fish slot is water all along, so no ball rests in it), sand, a
	# rocket strip (its jackpot) and stream 2 (right to left going down, so
	# stream 2 runs along the inside of the next bend); the second wheel hangs over
	# stream 3 by the punchbowl green, batting balls on with the flow (one batting
	# back over a stream would bounce a ball between paddle and flow forever).
	# 9 m wide most of the way, pinched to 5.5 m on the straight past the
	# plunge pool (s 194-199) and opened to 13 m on the run to the green.
	"waterfall_run": {"title": "Waterfall Run",
		"path": [Vector2(-46, -44), Vector2(-38, -44), Vector2(-10, -44), Vector2(24, -44), Vector2(40, -28),
			Vector2(18, -12), Vector2(8, -12), Vector2(-8, -12), Vector2(-34, -12), Vector2(-46, 4), Vector2(-26, 20),
			Vector2(44, 20)],
		"width": 6.5, "bend": 12.0,
		"stations": [Vector2(0, 8.0), Vector2(20, 8.0), Vector2(40, 4.5), Vector2(191, 4.5), Vector2(194, 2.75),
			Vector2(199, 2.75), Vector2(202, 4.5), Vector2(222, 4.5), Vector2(232, 6.0), Vector2(240, 6.5)],
		"heights": [6.5, 6.5, 6.3, 6.0, 4.8, 4.4, 4.4, 1.8, 1.5, 1.1, 0.6, 0.0],
		# Stream 1 is a race: no pool at its end, it boosts a ball on round
		# the first bend toward the mill wheel.
		"streams": [[14.0, 72.0, -4.0, -1.6, GOLF_FU_STREAMS_RACE], [144.5, 187.5, -4.3, -2.4], [212.0, 263.5, 1.4, 4.0]],
		"ponds": [Vector3(140.0, 3.35, 1.2), Vector3(141.6, 3.35, 1.2), Vector3(143.2, 3.35, 1.2),
			Vector3(188, -2.9, 1.5), Vector3(264, 2.7, 1.7)],
		"pegs": [[124.0, 139.0, 2.4, [-2.25, 0.0, 2.25], 5.0, ["wave", "firework", "sand", "fish"]]],
		# The firework slot's jackpot strip (the one by the green, which only
		# shot balls past the cup, is gone).
		"rocket_strips": [[144.5, 149.0, -2.1, -0.3, GOLF_FU_ROCKET_JACKPOT]],
		# Every wheel spans the fairway (no dry lane): the mill wheel and two
		# more at the board's mouth bat a mistimed ball back a few metres;
		# their phases let a well-paced ball through all three. The last
		# wheel bats balls on over stream 3.
		"water_wheels": [[103.0, -4.5, 4.5, -1, 0.0, GOLF_FU_WHEEL_GATE_BAT],
			[111.0, -4.5, 4.5, -1, 0.65, GOLF_FU_WHEEL_GATE_BAT], [118.0, -4.5, 4.5, -1, 1.35, GOLF_FU_WHEEL_GATE_BAT],
			[236.0, -6.25, 6.25, 1, 0.5]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(271, -0.5),
			"bumpers": [Vector3(40, 2.0, 1.1)],
			"sand": [Rect2(144.5, 0.3, 4.5, 1.8), Rect2(220, -4.0, 8, 2.5)],
			"mounds": [Vector4(271, -0.5, 3.2, -0.5)]}},
	# Hole 9, the finale (docs/golf-fu-course.md, tools/golf_fu_sketch.py's
	# numbers): a four-Leg zig-zag climbing 0 to 5 m away from the camera,
	# railed hairpins the long way round, each climbing a 0.5 m cloud step
	# (a "rises" entry: 0.5 m over 1.6 m, mid-hairpin; the waypoint heights
	# leave them out); the windy Plank
	# (Plank 1, the jade wind dragon breathing across it) and the see-saw
	# bridge each cut a hairpin from far back (61 and 53 m saved). The quiet
	# lane behind the stone posts on the tee's left; a wide terrace where the
	# Plank lands, a narrow summit stair where the see-saw comes down; two
	# stone lions guard the summit green.
	"cloud_stair": {"title": "Cloud Stair",
		"path": [Vector2(-34, 30), Vector2(-26, 30), Vector2(-10, 30), Vector2(30, 30), Vector2(30, 8), Vector2(-34, 8),
			Vector2(-34, -14), Vector2(30, -14), Vector2(30, -36), Vector2(-2, -36), Vector2(-5, -36), Vector2(-24, -36)],
		"width": 6.5, "bend": 8.0,
		# 9 m where the Plank leaves (from s 28), an 11 m terrace where it
		# lands; the 7 m summit stair runs on past where the see-saw comes
		# down (s 267), so both bridges keep a 12-14 m void span.
		"stations": [Vector2(0, 6.5), Vector2(18, 6.5), Vector2(28, 4.5), Vector2(100, 4.5), Vector2(106, 5.5), Vector2(120, 5.5),
			Vector2(126, 4.5), Vector2(248, 4.5), Vector2(254, 3.5), Vector2(274, 3.5), Vector2(280, 5.0)],
		"heights": [0.0, 0.0, 0.3, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 3.1, 3.5, 3.5],
		"rises": [Vector3(71.5, 0.5, 1.6), Vector3(150.5, 0.5, 1.6), Vector3(230.0, 0.5, 1.6)],
		# The Plank (x -4) and the see-saw (x 0) each cross straight between
		# two Legs far back from their hairpins: the Plank skips 83 m of path
		# for 22 m of railless bridge (saving 61 m), the see-saw 75 m (saving
		# 53 m), landing on the summit stair 18 m short of the cup.
		"bridges": [[30.0, 113.13, 1.3, "plank"]],
		"winds": [[0, 1.0, 0.0]],
		"see_saws": [[192.27, 267.4, 1.4, GOLF_FU_SEESAW_SWAY]],
		"along": {"tee": Vector2(4, 0), "cup": Vector2(285, 0),
			"bumpers": [Vector3(12, -2.5, 1.0), Vector3(18, -2.5, 1.0), Vector3(24, -2.5, 1.0), Vector3(180, -2.0, 1.0),
				Vector3(278, -2.4, 0.9), Vector3(278, 2.4, 0.9)],
			"risers": [Vector4(125, 1.5, 1.0, 0.0), Vector4(208, -1.5, 1.0, 2.0)],
			"sliders": [[Vector2(135, -1.5), Vector2(135, 1.5), 0.9, 4.5, 0.0], [Vector2(200, 1.5), Vector2(200, -1.5), 0.9, 4.5, 2.0]],
			"sand": [Rect2(97, 1.0, 7, 2.4)]}}
}


## Holes that are never in the course (not in the Room's hole list, nor the
## full course) but load like any other: for tests and for trying the engine's
## features out (--hole ID). Same format as GOLF_FU_COURSES.
const GOLF_FU_TEST_COURSES := {
	# A U of three legs: wide at the tee, narrowing round both bends, widening
	# again to the green; furniture placed along the path; the first leg's
	# inside rail missing for a stretch (balls roll off into the void there)
	# and a lost-ball pool by the last leg; a railed Bridge and a Plank across
	# the void from the first leg to the last, and a Hedge along the middle
	# leg's outside.
	"proving_ground": {"title": "Proving Ground", "tee": Vector2(-27, 0), "cup": Vector2(-12, -24),
		"path": [Vector2(-31, 0), Vector2(20, 0), Vector2(20, -24), Vector2(-15, -24)],
		"width": 6.0, "widths": [8.0, 5.0, 4.5, 6.5], "bend": 8.0,
		"heights": [0.0, 0.0, 1.0, 1.0],
		"open": [Vector3(20.0, 38.0, -1.0)],
		"bridges": [[35.0, 84.133, 1.5, "bridge"], [27.0, 92.133, 1.3, "plank"]],
		"walls": [[52.0, 66.0, 1.0, "hedge"]],
		"bumpers": [], "risers": [], "sliders": [], "sand": [],
		"along": {"bumpers": [Vector3(14.0, 2.5, 1.2)], "risers": [Vector4(62.0, 1.5, 1.0, 0.0)],
			"sliders": [[Vector2(42.0, -1.5), Vector2(42.0, 1.5), 0.8, 4.0, 0.0]],
			"sand": [Rect2(46.0, -3.0, 8.0, 2.0)], "mounds": [Vector4(30.0, 3.0, 2.0, 0.4)],
			"lost": [Vector3(86.0, 3.5, 1.6)]}},
}


## A Golf-Fu hole's raw entry (GOLF_FU_COURSES or GOLF_FU_TEST_COURSES);
## GolfFu.course(id) is the resolved form the game plays on.
## A gimmick family's own test holes ("test_<key>...", GolfFuGimmick.
## test_holes) count as test holes too.
static func golf_fu_hole(id: String) -> Dictionary:
	if GOLF_FU_COURSES.has(id):
		return GOLF_FU_COURSES[id]
	return GOLF_FU_TEST_COURSES.get(id, GolfFuGimmicks.test_hole(id))


static func is_golf_fu_hole(id: String) -> bool:
	return GOLF_FU_COURSES.has(id) or is_golf_fu_test_hole(id)


## A test hole: in GOLF_FU_TEST_COURSES or a gimmick family's own.
static func is_golf_fu_test_hole(id: String) -> bool:
	return GOLF_FU_TEST_COURSES.has(id) or not GolfFuGimmicks.test_hole(id).is_empty()


## The Room's Golf-Fu hole choice: a hole's id (that hole alone) or
## GOLF_FU_FULL_COURSE, which anything else falls back to.
static func clean_hole(id: String) -> String:
	return id if is_golf_fu_hole(id) else GOLF_FU_FULL_COURSE


## A hole choice sent to a Room: a course hole, a test hole only with
## test_holes on, else the full course.
static func room_hole(id: String) -> String:
	return id if GOLF_FU_COURSES.has(id) or (test_holes and is_golf_fu_test_hole(id)) else GOLF_FU_FULL_COURSE


## Gongball (glossary): a timed team Match on a pitch. Walls behind the gongs
## stop fighters and the ball; along the sidelines a low rail turns the ball
## back in, but fighters knocked over it are rung out and return
## GONG_RESPAWN_TIME later beside their own gong. The circular fallback
## boundary is outside every corner of the rectangular pitch.
const GONG_FIELD_HALF := Vector2(20.0, 11.0)
const GONG_ARENA_RADIUS := 25.0
const GONG_GOAL_HALF_WIDTH := 2.5
## A ball crossing the gong line below this height (m, its centre) scores;
## higher, it bounces off the wall above the gong.
const GONG_GOAL_HEIGHT := 2.5
const GONG_BALL_RADIUS := 0.65
const GONG_BALL_FRICTION := 2.4
const GONG_WALL_BOUNCE := 0.7
## A landing ball keeps this share of its fall speed as its next hop, and
## stops hopping below GONG_BALL_HOP_MIN m/s.
const GONG_BALL_BOUNCE := 0.35
const GONG_BALL_HOP_MIN := 1.5
const GONG_SPAWN_X := 8.0
const GONG_SPAWN_LANE := 2.4
## Where a rung-out fighter returns: this far in front of its own gong.
const GONG_RESPAWN_IN := 2.5
const GONG_RESPAWN_TIME := 3.0
## The match clock (s of play). A goal stops it: the gong rings for
## GONG_CELEBRATE_TIME (fighters move, the ball is dead), then everyone is set
## back on their kickoff spots and held for GONG_KICKOFF_TIME. Level when the
## clock runs out: Golden gong, the next goal wins.
const GONG_MATCH_TIME := 180.0
const GONG_CELEBRATE_TIME := 2.0
const GONG_KICKOFF_TIME := 1.2
## The team that conceded kicks off: its front fighter starts this far from the ball.
const GONG_KICKOFF_GAP := 1.6
## Dribbling: a fighter walking into the ball pushes it on at its own walking
## speed plus GONG_DRIBBLE_PUSH (sprinting: GONG_DRIBBLE_SPRINT_PUSH, a
## longer touch), along its walk and drawn back toward the line it walks
## (GONG_DRIBBLE_CENTER: per m the ball is off that line). Standing still, or
## touched from the side, the ball rolls off at GONG_DRIBBLE_SPEED.
## A fighter with the ball at its feet (centres within GONG_DRIBBLE_REACH m,
## on the ground) walks at GONG_DRIBBLE_MOVE_MULT of its speed: dribbling
## is slow, so shots and long passes come from Club hits.
const GONG_DRIBBLE_SPEED := 1.5
const GONG_DRIBBLE_PUSH := 0.35
const GONG_DRIBBLE_SPRINT_PUSH := 2.5
const GONG_DRIBBLE_MOVE_MULT := 0.7
const GONG_DRIBBLE_REACH := 1.4
const GONG_DRIBBLE_CENTER := 0.8
## Lobs: a Swing charged past GONG_LOB_FROM lifts the ball, up to
## GONG_LOB_LIFT m/s upward at full charge. A lob is a chip, not a blast: the
## lift is paid for in speed along the ground, down to GONG_LOB_FLAT_KEEP of it
## at full charge. Long hard shots stay low. A full chip struck off the ground
## tops out at about 2.5 m: always within a header (GONG_HEADER_HEIGHT) and
## under the gong's top (GONG_GOAL_HEIGHT), yet over a standing fighter
## (GONG_BODY_BLOCK_HEIGHT) from about 3 to 7.5 m out (4 to 8.5 m for a heavy's
## chip); it carries about 10 m before it lands.
const GONG_LOB_FROM := 0.55
const GONG_LOB_LIFT := 12.7
const GONG_LOB_FLAT_KEEP := 0.85
## A ball landing from a full lob's fall (GONG_LOB_LIFT m/s down) keeps
## GONG_LAND_KEEP of its speed along the ground; a softer fall keeps more
## (by the square of its share of that fall, so small hops barely slow it). A
## chip checks up where it drops instead of rolling on into the gong: a full
## kickoff chip stops 3 m or more short of it.
const GONG_LAND_KEEP := 0.3
## The Puppet Stage firecrackers and the Dragon's pearl loft like the Gongball
## ball but keep the full-charge lift (m/s up) and chip pace they were tuned
## with (GongBall.lob_lift, chip_keep).
const PROP_LOB_LIFT := 11.5
const PROP_LOB_FLAT_KEEP := 0.7
## Headers: a fighter inside its trap or Parry window meeting a ball in the air between
## GONG_HEADER_FROM and GONG_HEADER_HEIGHT m above its feet (within
## GONG_TRAP_REACH of its edge) heads it along its aim at GONG_HEADER_SPEED m/s
## with GONG_HEADER_LIFT m/s up. Lower, it is trapped. From a Parry it counts as a
## successful Parry. Reaches over a full lob's top (about 2.5 m).
const GONG_HEADER_FROM := 1.2
const GONG_HEADER_HEIGHT := 2.7
const GONG_HEADER_SPEED := 8.0
const GONG_HEADER_LIFT := 4.0
## A ball in the air that flies into a fighter below this height (m, its
## underside above the fighter's feet) is blocked: it bounces off the body,
## keeping GONG_BODY_BLOCK_KEEP of its speed, and drops. A full lob clears a
## fighter only in the middle of its flight, so a kickoff lob can be stood in
## close to the ball or where it comes down.
const GONG_BODY_BLOCK_HEIGHT := 1.6
const GONG_BODY_BLOCK_KEEP := 0.3
## Bending shots: hit while walking across your aim and the ball curves toward
## your run: sideways acceleration GONG_CURVE m/sֲ² at a full-speed run square to
## the aim, fading out over GONG_CURVE_TIME s.
const GONG_CURVE := 9.0
const GONG_CURVE_TIME := 1.1
## Trapping: Gongball's dribble button (right click there; Ctrl stays Parry)
## opens a trap window of GONG_TRAP_WINDOW s on its press, with no stance: the
## fighter walks on. A ball reaching it in the window (within GONG_TRAP_REACH of
## its edge, and up to GONG_TRAP_HEIGHT above its feet) stops at its feet,
## keeping GONG_TRAP_KEEP of its speed; higher, it is headed (GONG_HEADER_*). A
## window that catches nothing leaves GONG_TRAP_MISS_COOLDOWN s before the next,
## so tapping is no always-on trap. A Parry window traps and heads the same way
## (and counts as a successful Parry), rooted as any Parry is.
const GONG_TRAP_WINDOW := 0.2
const GONG_TRAP_MISS_COOLDOWN := 0.4
const GONG_TRAP_HEIGHT := 2.0
const GONG_TRAP_REACH := 0.6
const GONG_TRAP_KEEP := 0.08
## Only a ball coming in at GONG_TRAP_MIN_CLOSING m/s or more (toward the
## fighter) is trapped: a press on a ball already at its feet does nothing to it.
const GONG_TRAP_MIN_CLOSING := 2.0
## The held dribble: holding the dribble button you walk at
## GONG_DRIBBLE_HOLD_MOVE_MULT of your speed, ball or not, with no sprint and no
## Signature speed boost; a ball on the ground right at your feet (within
## GONG_DRIBBLE_HOLD_REACH m of your edge, moving no faster than
## GONG_DRIBBLE_HOLD_CATCH m/s against you: your own loose dribble, no pass or
## shot) is taken at once and rolls at your feet. Not from an opponent's feet
## (one nearer the ball): that takes a strike. Lost to a strike, a hit, a Dodge
## or your own shot with the button still held, it cannot be taken back for
## GONG_DRIBBLE_REGRAB_TIME s. Holding never stops a fast ball (that takes a
## timed press): one that came in faster than
## GONG_DRIBBLE_HOLD_CATCH and bounced off a fighter cannot be taken for
## GONG_DRIBBLE_HOLD_SETTLE s (a trap settles it at once, so a timed press held
## on flows straight into the dribble). The ball swings round to a new heading
## at GONG_DRIBBLE_HOLD_TURN rad/s and settles in at GONG_DRIBBLE_HOLD_PULL m/s.
## Release, Swing (a shot from the dribble), Dodge or any hit ends it; an
## opponent's strike knocks it free. Walked into the gong, it scores.
const GONG_DRIBBLE_HOLD_MOVE_MULT := 0.6
const GONG_DRIBBLE_HOLD_REACH := 0.35
const GONG_DRIBBLE_HOLD_CATCH := 3.0
const GONG_DRIBBLE_REGRAB_TIME := 0.8
const GONG_DRIBBLE_HOLD_SETTLE := 0.5
const GONG_DRIBBLE_HOLD_TURN := 9.0
const GONG_DRIBBLE_HOLD_PULL := 4.0
## Each Signature's way with the ball (GongGolf._signature_ball). Speeds in
## m/s: (along the aim, upward). A carried ball (Rhino's horn, Kangaroo's
## pouch, Mouse's feet, Duck's umbrella) rides with its carrier until the move
## lets it go or an opponent's strike knocks it free.
## Iron Wall Charge: the charge picks the ball up on the horn (within
## GONG_HORN_REACH m of the rhino's front); the stomp lobs it on.
const GONG_HORN_REACH := 0.5
const GONG_HORN_HEIGHT := 0.7  ## m up: carried up on the horn, in view
const GONG_STOMP_LOB := Vector2(7.0, 15.0)
## Monsoon Trumpet: the blast blows a ball within GONG_TRUMPET_RANGE m and its
## cone along the aim, low and fast. In a rain puddle the ball rolls with
## PUDDLE_FRICTION_MULT of its friction. Its reach on the ball matches the
## blast's on fighters, so it is no long-range cannon.
const GONG_TRUMPET_RANGE := 5.0
const GONG_TRUMPET_SPEED := 12.0
## Bounce Bounce Pounce: each landing by the ball pops it up (a juggle), the
## last one volleys it.
const GONG_POUNCE_POP := Vector2(2.0, 9.0)
const GONG_POUNCE_VOLLEY := Vector2(16.0, 3.0)
## Pouch Punch: the ball within GONG_POUCH_REACH m in front goes into the
## pouch during the jabs; the double kick fires it, the hardest shot there is.
const GONG_POUCH_REACH := 1.2
const GONG_POUCH_KICK := Vector2(17.0, 2.5)
## Lotus Dance: a ball touching the dancer spins off along her aim, bending
## (GONG_DANCE_CURVE of Rules.GONG_CURVE, to the left of its travel).
const GONG_DANCE_SPEED := 11.0
const GONG_DANCE_CURVE := 1.2
## Power Chord: popping up under the ball throws it straight up.
const GONG_CHORD_POP := Vector2(1.5, 15.0)
## Cheesy Scurry: the ball sticks to the scurrying mouse's feet (within
## GONG_GLUE_REACH m of her edge) until the scurry ends or she shoots, or for
## GONG_FEET_CARRY_TIME s at most: a quick burst past a defender (a few metres
## at her scurrying speed), not a free run to the gong.
const GONG_GLUE_REACH := 0.25
const GONG_FEET_CARRY_TIME := 0.4
## Umbrella Glide: the gliding duck scoops up a ball within GONG_UMBRELLA_REACH
## m of her (across) and carries it under her umbrella; the whack drops it ahead.
## She holds it GONG_UMBRELLA_CARRY_TIME s at most.
const GONG_UMBRELLA_REACH := 1.3
const GONG_UMBRELLA_CARRY_TIME := 0.8
## A Mouse or Duck carry that ran out lets the ball go: the same fighter's
## Signature cannot pick it up again for GONG_REGRAB_TIME s. With the feet
## carry this outlasts Cheesy Scurry's 2 s: one Scurry, one carry.
const GONG_REGRAB_TIME := 1.8
const GONG_UMBRELLA_DROP := Vector2(9.0, 2.0)
## A Signature's own shot is capped at this speed (m/s, along the ground).
const GONG_SIG_SHOT_MAX := 18.0
## A carried ball sits this far (m) off its carrier's edge, and is picked up
## only below GONG_PICKUP_HEIGHT (m). A Pouch Punch ball rides GONG_POUCH_HEIGHT
## up; an umbrella ball (x) m ahead of the duck and (y) m below her.
const GONG_CARRY_GAP := 0.05
const GONG_PICKUP_HEIGHT := 1.0
const GONG_POUCH_HEIGHT := 0.3
const GONG_UMBRELLA_HANG := Vector2(0.5, 0.9)
## Lotus Dance touches a ball this far (m) past contact, unless the ball is
## already leaving her at GONG_DANCE_LEAVING of GONG_DANCE_SPEED.
const GONG_DANCE_PAD := 0.15
const GONG_DANCE_LEAVING := 0.5
## Dribbling counts as sprinting past this share of the way from walking to
## sprinting speed.
const GONG_SPRINT_AT := 0.5
# Hair Clone: the decoy is solid to the ball (it bounces off with GONG_WALL_BOUNCE).

## Teams mode (glossary: Team): two teams of up to TEAM_SIZE, teammates cannot
## strike each other. Team 0 is Red, team 1 is Jade.
const TEAM_COUNT := 2
const TEAM_SIZE := MAX_PLAYERS / TEAM_COUNT
const TEAM_NAMES: Array[String] = ["Red", "Jade"]
const NO_TEAM := -1
## Server-side bots (Room.add_bot) get fighter ids counting down from here, so
## they never clash with network peer ids (always positive).
const BOT_ID_BASE := -1000
## Bot difficulty levels (docs/bot-difficulty.md); their numbers are in BOT_LEVELS.
const BOT_LEVEL_NAMES := ["easy", "normal", "hard"]
const BOT_DEFAULT_LEVEL := "normal"

## How each level's bot plays a Brawl (BotBrain; only steering, never part of
## the rules). Boss Rush, Golf-Fu, Gongball and Training's dummies keep their
## own bots.
##   react, jitter  s before it notices what an opponent does (a charge, a
##                  whiff, a Parry, a projectile) or a Hazard's or Twist's
##                  warning, give or take jitter; never under BOT_REACT_FLOOR
##   parry_error    s, the spread of its Parry around the moment the hit lands
##   parry_late     s it Parries late on average
##   read           chance it answers a threat it notices (a charge, a shot)
##   opening        chance it takes an opening it notices (a whiff, a spent
##                  Parry, a Flash Cut's or a shot's stand-still)
##   bait           chance it holds its charge through an opponent's Parry
##   mistake        chance a move it plans is a mistake on purpose (a whiff
##                  out of reach, a mistimed charge, a wild Parry)
##   sig_waste      chance it fires its Signature at a poor moment
##   heed           how much it heeds Hazards and Twists (1 fully)
##   tempo          s between its choices of what to do next, on average
##   aggro          scales every animal's keenness to attack
##   craft          0-1, how well it uses the Arena: circling to stand between
##                  its target and the middle, so its blows push them out
const BOT_LEVELS := {
	"easy": {"react": 0.45, "jitter": 0.15, "parry_error": 0.17, "parry_late": 0.08, "read": 0.5, "opening": 0.35,
		"bait": 0.1, "mistake": 0.3, "sig_waste": 0.3, "heed": 0.55, "tempo": 1.05, "aggro": 0.7, "craft": 0.25},
	"normal": {"react": 0.28, "jitter": 0.1, "parry_error": 0.1, "parry_late": 0.02, "read": 0.8, "opening": 0.75,
		"bait": 0.5, "mistake": 0.15, "sig_waste": 0.08, "heed": 0.85, "tempo": 0.85, "aggro": 1.05, "craft": 0.6},
	"hard": {"react": 0.18, "jitter": 0.06, "parry_error": 0.045, "parry_late": 0.0, "read": 1.0, "opening": 0.95,
		"bait": 0.85, "mistake": 0.03, "sig_waste": 0.0, "heed": 1.0, "tempo": 0.5, "aggro": 1.1, "craft": 1.0},
}
## No bot answers a threat sooner than this (s) after it shows: a charging
## opponent coming within its reach plus BOT_THREAT_SLACK m (as
## tools/balance_sim.gd counts a threat).
const BOT_REACT_FLOOR := 0.15
const BOT_THREAT_SLACK := 1.0
## Each animal's bot's personality (docs/bot-difficulty.md):
##   aggro     0-1, how keen it is to attack when it may
##   range     the spacing it keeps, in multiples of its reach
##   parry, dodge, back  how it answers a charging opponent, as weights (the
##             rest of 1, but at least 0.1: it trades, swinging first)
##   shoot     keenness on projectiles from range
##   cut       keenness on Flash Cuts
##   combo     keenness on Combos up close
##   patience  0-1, waits for the opponent to commit and counters
##   sig       keenness on its Signature at a good moment
##   tip       (if given) where in its reach it strikes from, as a share of
##             it (0.8 if not)
##   full      (if given) share of its Swings it charges full (else from
##             BOT_FULL_SHARE and its keenness)
const BOT_PERSONAS := {
	"tiger": {"aggro": 0.55, "range": 1.15, "parry": 0.4, "dodge": 0.2, "back": 0.2, "shoot": 0.2, "cut": 0.5,
		"combo": 0.45, "patience": 0.3, "sig": 0.25},
	"rhino": {"aggro": 0.9, "range": 0.9, "parry": 0.22, "dodge": 0.08, "back": 0.1, "shoot": 0.05, "cut": 0.3,
		"combo": 0.4, "patience": 0.05, "sig": 0.7},
	"bear": {"aggro": 0.6, "range": 0.9, "parry": 0.15, "dodge": 0.08, "back": 0.12, "shoot": 0.05, "cut": 0.3,
		"combo": 0.5, "patience": 0.1, "sig": 0.5},
	"panda": {"aggro": 0.6, "range": 1.0, "parry": 0.28, "dodge": 0.1, "back": 0.15, "shoot": 0.1, "cut": 0.35,
		"combo": 0.5, "patience": 0.4, "sig": 0.6},
	"elephant": {"aggro": 0.9, "range": 0.95, "parry": 0.4, "dodge": 0.1, "back": 0.2, "shoot": 0.2, "cut": 0.25,
		"combo": 0.5, "patience": 0.15, "sig": 0.7, "tip": 0.85},
	"monkey": {"aggro": 0.8, "range": 1.3, "parry": 0.3, "dodge": 0.3, "back": 0.2, "shoot": 0.2, "cut": 0.55,
		"combo": 0.55, "patience": 0.2, "sig": 0.7},
	"crane": {"aggro": 0.5, "range": 1.7, "parry": 0.36, "dodge": 0.35, "back": 0.2, "shoot": 0.2, "cut": 0.45,
		"combo": 0.45, "patience": 0.5, "sig": 0.6},
	"kangaroo": {"aggro": 0.7, "range": 2.1, "parry": 0.35, "dodge": 0.22, "back": 0.15, "shoot": 0.1, "cut": 0.45,
		"combo": 0.55, "patience": 0.2, "sig": 0.35},
	"rabbit": {"aggro": 0.45, "range": 2.4, "parry": 0.34, "dodge": 0.45, "back": 0.3, "shoot": 0.3, "cut": 0.45,
		"combo": 0.6, "patience": 0.4, "sig": 0.35},
	"mouse": {"aggro": 0.6, "range": 2.2, "parry": 0.25, "dodge": 0.45, "back": 0.3, "shoot": 0.85, "cut": 0.35,
		"combo": 0.7, "patience": 0.35, "sig": 0.7, "full": 0.6},
	"duck": {"aggro": 0.5, "range": 2.6, "parry": 0.35, "dodge": 0.35, "back": 0.35, "shoot": 0.55, "cut": 0.35,
		"combo": 0.6, "patience": 0.45, "sig": 0.7},
	"frog": {"aggro": 0.55, "range": 2.0, "parry": 0.3, "dodge": 0.3, "back": 0.3, "shoot": 0.25, "cut": 0.35,
		"combo": 0.65, "patience": 0.4, "sig": 0.15},
	"unicorn": {"aggro": 0.85, "range": 1.5, "parry": 0.5, "dodge": 0.25, "back": 0.2, "shoot": 0.3, "cut": 0.4,
		"combo": 0.55, "patience": 0.2, "sig": 0.85},
}
const BOT_PERSONA_DEFAULT := "tiger"  ## an animal missing from BOT_PERSONAS plays like this one
## How bots fight (BotBrain's Brawl):
const BOT_EDGE_MARGIN := 1.6       ## m it keeps from the edge, walking
const BOT_FURY_MARGIN := 1.0       ## m more in a Gong of Fury (every knock harder)
const BOT_TRAVEL_MARGIN := 0.9     ## a Dodge, Flash Cut or travelling Signature must end this far inside the edge
const BOT_AVOID_WEIGHT := 2.0      ## how hard Hazard.bot_avoid() steers, per metre of it
const BOT_TWIST_WEIGHT := 3.0      ## how hard a Twist's danger (Twists.bot_avoid, coconut shadows) steers
const BOT_COCONUT_CLEAR := 0.6     ## m it keeps past a coconut's reach from its shadow
const BOT_PEACH_RANGE := 6.0       ## goes for a Golden Peach this close, or nearer it than any opponent
const BOT_LOW_BALANCE := 40.0      ## below this Balance it fights toward the middle
const BOT_LOW_TRADE := 0.3         ## and, answering a blow, trades hits this much as keenly
const BOT_LOW_BACK := 1.5          ## and backs off this much more keenly
const BOT_LOW_AGGRO := 0.6         ## and picks a fight this much as keenly
const BOT_CHARGED_TRADE := 3.0     ## answering a blow while holding a charge that reaches: this much keener to trade
const BOT_COMBO_SPACING := 0.7     ## walks up to this share of its Combo's first reach before tapping it out
const BOT_TEMPO_SPREAD := 0.4      ## each decision comes after the level's tempo, give or take this share
const BOT_LOW_KEEP := 0.55         ## and keeps within this share of the radius
const BOT_AHEAD_BALANCE := 20.0    ## this much more Balance than its target (or a Stock more): ahead
const BOT_INSIDE_PULL := 0.3       ## how much it circles to stand between its target and the middle
const BOT_INSIDE_PULL_AHEAD := 0.8 ## the same, ahead or low on Balance (it pushes them outward)
const BOT_PARRY_GUESS := 0.6       ## it expects a charging opponent in reach to let go at about this charge
const BOT_DODGE_LEAD := 0.12       ## s before the hit it expects that it Dodges
const BOT_HOLD_MAX := 2.2          ## s it holds a full charge waiting for an opening before letting go
const BOT_SHOT_MIN := 3.2          ## m: fires projectiles only at opponents this far or further
const BOT_SHOT_MAX := 8.5          ## m: and this close or nearer
const BOT_WAKE_KEEN := 0.35        ## chance per choice to dash through a prop lined up with its target
const BOT_STRAFE := 0.45           ## how much it circles sideways while keeping its spacing
const BOT_STRAFE_TIME := 1.4       ## s between its changes of circling direction, on average
const BOT_COCONUT_PUSH := 1.5      ## how hard a coconut's shadow pushes it, against a Twist's danger
const BOT_EDGE_PUSH := 2.0         ## how hard it turns back in, inside BOT_EDGE_MARGIN of the edge
const BOT_THREAT_GAP := 1.2        ## m: an opponent charging no further than this outside its reach is a threat to answer
const BOT_WILD_PARRY := 0.22       ## s: a Parry mistimed on purpose is off by up to this much more
const BOT_SHOT_PARRY_KEEN := 0.2   ## added to its Parry keenness against a projectile
const BOT_COMBO_WALK_MAX := 2.0    ## s it walks in for a Combo before giving up on it
const BOT_PATIENCE_DAMP := 0.6     ## a fully patient bot is this much less keen while its target waits
const BOT_LUNGE := 1.0             ## goes in for a blow from its reach plus the target's radius plus this (m)
const BOT_LUNGE_AGGRO := 1.5       ## plus this (m) times its keenness
const BOT_LUNGE_PAST_SPACING := 0.6  ## or from its spacing plus this (m), if that is further
const BOT_CUT_PER_CHOICE := 0.5    ## its Flash Cut keenness, per choice
const BOT_FULL_SHARE := 0.25       ## share of its Swings charged full, plus
const BOT_FULL_SHARE_AGGRO := 0.3  ## this times its keenness (for a heavy;
const BOT_FULL_SHARE_LIGHTER := 0.6  ## this much of that for the rest)
const BOT_MID_SHARE := 0.35        ## share charged well past the projectile's half charge; the rest are quick
const BOT_SIG_NEAR := 4.5          ## m: Bounce Bounce Pounce or the Hair Clone at a target this close (from BOT_CLONE_MIN)
const BOT_SIG_FAR := 6.0           ## and a poor moment out to this far
const BOT_CLONE_MIN := 1.8         ## m: the Hair Clone sneaks round a target at least this far off
const BOT_GLIDE_MIN := 2.0         ## m: Umbrella Glide onto a target between this far
const BOT_GLIDE_MAX := 5.0         ## and this far
## Ticks its inputs may take to reach its fighter in a real match (a Room's
## input delay, a --bot client's ClientLink): it keeps to a press or a let-go
## this long before it takes the fighter's state as the answer.
const BOT_INPUT_LAG_TICKS := NET_INPUT_DELAY_MAX + 1
const BOT_DANCE_KEEN := 0.3         ## the Lotus Dance's weight as an answer to a blow, times its Signature keenness
const BOT_DANCE_LEAD := 0.6         ## s before the blow it reads that it starts the dance (it lasts 2 s)
const BOT_PATIENT := 0.5            ## patience from which it steps out of reach of a charging opponent
const BOT_SCURRY_RANGE := 2.0       ## m: Cheesy Scurry right under a target this close (or to slip away)
const BOT_TELEGRAPH_FACING := 0.6   ## a Signature's Telegraph is read as coming at it within this cosine of its aim
const BOT_TELEGRAPH_NEAR := 3.0     ## m: a burrow this close is read as coming up under it

# Round
const ARENA_RADIUS := 9.0
const SPAWN_RADIUS := 5.0
const COUNTDOWN := 3.0
const ROUND_OVER_TIME := 3.0
const MATCH_OVER_TIME := 5.0
## Sudden death starts SUDDEN_DEATH_AT s into a Round played with one Stock,
## SUDDEN_DEATH_PER_STOCK s later for every Stock beyond the first: more lives
## take longer to spend (Rules.sudden_death_at).
const SUDDEN_DEATH_AT := 75.0
const SUDDEN_DEATH_PER_STOCK := 30.0
const SUDDEN_DEATH_DURATION := 30.0
const SUDDEN_DEATH_MIN_RADIUS := 3.0
const DRAW_WINDOW := 0.5

# Training (a Room in training mode, ADR 0012): one Round that never ends, no
# Sudden death and no Twists; a fighter rung out stands again on its spawn
# spot this long after its Ring-out. Its one bot is a dummy (BotBrain.mode).
const PRACTICE_RESPAWN_TIME := 1.5
const TRAINING_ARENA := "dojo"         ## the quiet courtyard a training Room starts on
const TRAINING_DUMMY_ANIMAL := "panda"  ## Master Bao stands in as the dummy
## What the dummy does: stands still, swings at whoever is in reach (to practise
## Parries and Dodges), fires its projectile at them, or fights back like any
## bot. The first is the default.
const DUMMY_MODES: Array[String] = ["still", "swings", "strong", "shoots", "cuts", "fights", "parries"]
const DUMMY_MODE_TITLES := {"still": "Stands still", "swings": "Swings at you", "strong": "Full-charge swings",
	"shoots": "Fires projectiles", "cuts": "Flash Cut practice", "fights": "Fights back", "parries": "Parries everything"}
const DUMMY_SWING_EVERY := 2.0   ## seconds a "swings" dummy rests after each Swing before the next
const DUMMY_SWING_CHARGE := 0.67  ## seconds held: a slow Swing past the projectile window
const DUMMY_SHOT_EVERY := 1.8    ## seconds a "shoots" dummy rests after each projectile before winding up the next
const DUMMY_SHOT_RANGE := 9.0    ## m: a "shoots" dummy walks up to this near before firing (within PROJECTILE_RANGE)

# Tutorial (client only: TutorialGuide): Master Bao's lessons in a training Room.
const TUTORIAL_ANIMAL := "tiger"       ## the player's fighter: Tig-Hu, the baseline
const TUTORIAL_WALK := 8.0             ## metres to walk in the first lesson
const TUTORIAL_REPEATS := 2            ## Dodges and Parries to pull off in their lessons
const TUTORIAL_PRAISE_TIME := 2.2      ## seconds Bao's praise shows before the next lesson
const TUTORIAL_PATIENCE := 45.0        ## seconds in a lesson that takes timing before Bao moves on anyway
const TUTORIAL_LEDGE_TRIES := 3        ## trips off the edge without a climb before Bao moves on anyway

# Movement and falling
const GRAVITY := 30.0
const FALL_OUT_Y := -18.0
## Below the rim, fighters fall more slowly so off-stage saves are playable.
const OFFSTAGE_GRAVITY_MULT := 0.45
const GROUND_FRICTION := 18.0
const KNOCKBACK_END_SPEED := 1.0

# Swing
const SWING_MIN_CHARGE := 0.15
const SWING_RECOVERY := 0.3
const SWING_ARC_DEG := 110.0
const SWING_MAX_HEIGHT_DIFF := 1.5
const CHARGE_MOVE_MULT := 0.5
const SPRINT_MOVE_MULT := 1.35
## Half charge has the same 160 ms release window for every archetype.
const PROJECTILE_CHARGE := 0.5
const PROJECTILE_WINDOW := 0.08
const PROJECTILE_STARTUP := 2.0 * DT
const PROJECTILE_RECOVERY := 0.37
const PROJECTILE_SPEED := 19.0
const PROJECTILE_RANGE := 10.0
const PROJECTILE_RADIUS := 0.38
const PROJECTILE_HIT_CHARGE := 0.35
const PROJECTILE_HIT_DRAIN := 0.7
const PROJECTILE_HIT_LIFT := 0.65
const PROJECTILE_PARRY_BOOST := 1.12
const PROJECTILE_PARRY_MAX_DRAIN_BOOSTS := 4
## A fully charged swing (charge >= FULL_CHARGE) is a spin: it hits all the way
## round, with this much more reach.
const SPIN_REACH_MULT := 1.3

# Knockback (horizontal launch speed, before modifiers)
const KNOCKBACK_MIN := 3.0
const KNOCKBACK_MAX := 9.0
const KNOCKBACK_LIFT := 0.45
## At zero balance, knockback is multiplied by (1 + this). In between it ramps
## as (1 - balance)^LOW_BALANCE_CURVE: gentle while steady, steep when shaky,
## so a fighter low on balance flies much further (like a fighting game's damage %).
const LOW_BALANCE_BONUS := 2.0
const LOW_BALANCE_CURVE := 1.6
## A Smash: a hit landing on a fighter already at zero balance multiplies the
## knockback by SMASH_MULT and its lift by SMASH_LIFT; it sends them off the Arena.
const SMASH_MULT := 2.5
const SMASH_LIFT := 1.6
## However weak the hit (a jab, a tap on a heavy), a Smash always flies at least
## SMASH_MIN_LIFT m/s up and far enough to cover the Arena's width plus
## SMASH_MIN_FLIGHT_MARGIN metres before it would come back down to the floor,
## so a fighter at zero balance is never Smashed and left standing on it at 0%.
const SMASH_MIN_LIFT := 18.0
const SMASH_MIN_FLIGHT_MARGIN := 4.0
## Knockback launch speed never exceeds this (m/s), so a hard hit cannot carry
## a fighter through a stalk in one tick; a Smash goes higher instead of faster.
const KNOCKBACK_SPEED_MAX := 28.0

# Balance
const BALANCE_MAX := 100.0
const DRAIN_MIN := 8.0
const DRAIN_MAX := 25.0
const BALANCE_REGEN := 2.0
const BALANCE_REGEN_DELAY := 5.0
## Heavies take longer to regain their footing after being hit.
const BALANCE_REGEN_MULT := {"heavy": 0.5, "medium": 1.0, "light": 1.0}
const BALANCE_REGEN_DELAY_MULT := {"heavy": 1.4, "medium": 1.0, "light": 1.0}

# Parry: a timed tap. A swing landing inside the window is turned back on the
# attacker; missing it leaves the fighter locked in place for the recovery.
const PARRY_WINDOW := 0.2
const PARRY_RECOVERY := 0.4
const PARRY_COOLDOWN := 0.3
## A parried attacker is briefly unable to act or recover.
const PARRY_STUN_TIME := 0.65
## The attacker is knocked back as if hit by a swing of at least this charge...
const PARRY_MIN_PUSH_CHARGE := 0.5
## ...with this power.
const PARRY_PUSH_POWER := 1.6
## Parrying a Flash Cut carries extra force back into the cutter.
const PARRY_FLASH_CUT_MULT := 1.4

# Dodge
const DODGE_TIME := 0.25
const DODGE_SPEED := 14.0
const DODGE_COOLDOWN := 0.7

# Recovery (glossary): pressing Dodge mid-Knockback is one air dash toward the
# centre of the Arena, to fly back from a
# Ring-out. It runs in Fighter.step() (predicted). Once per time in the air
# (refreshed on landing), only with the Dodge off cooldown, and it puts the
# Dodge on its cooldown. A Smash disables it until the fighter lands. The
# fighter can still be hit during it (edge-guarding).
## Seconds into a Knockback before a Recovery can be used (a short hitstun).
const RECOVERY_HITSTUN := 0.15
## A fighter knocked past the edge stays in its Knockback (still in the Round,
## a Recovery still possible) until it drops below this height; only then is it
## a Ring-out. A Recovery started here remains live while it climbs back.
const RECOVERY_MIN_Y := -7.0
## The dash's speed (m/s) toward the Arena's centre.
const RECOVERY_SPEED := 3.8
## Strong outward launches reduce, but never reverse, the automatic dash.
const RECOVERY_OUTWARD_PENALTY := 0.65
const RECOVERY_MIN_SPEED_MULT := 0.35
## The upward bump: vertical speed is raised to at least this (m/s).
const RECOVERY_LIFT := 14.5
## RECOVERY_SPEED multiplier per Archetype: lights flick back harder.
const RECOVERY_ARCHETYPE_MULT := {"heavy": 0.85, "medium": 1.0, "light": 1.35}
## Fighter.recovery_time once a Smash has taken the Recovery away.
const RECOVERY_SPENT := 999.0
## Seconds of the Recovery's tucked push pose (client look only).
const RECOVERY_POSE_TIME := 0.3
## A recovery can catch the rim just below its surface. Let go of Dodge and
## press again to climb before the grip expires; hanging fighters are invulnerable.
const LEDGE_GRAB_DEPTH := 1.15
const LEDGE_HANG_DEPTH := 0.45
const LEDGE_HANG_TIME := 2.5
## After climbing, a fighter must wait before grabbing the ledge again.
const LEDGE_GRAB_COOLDOWN := 3.0

# Flash Cut (glossary: Flash Cut, ADR 0007): pressing Dodge while holding a
# fully charged Swing (charge >= FULL_CHARGE, when releasing would spin) spends
# the charge on a straight slicing dash along the aim instead. The fighter's own
# dash runs in Fighter.step() (predicted); slicing the fighters it passes
# through is RoundSim's (server). While dashing it is untouchable: swings,
# Signatures, Shockwaves and hazards pass through it, and it passes through
# fighters (no sumo shove). It stops dead at anything solid (Bamboo Grove's
# stalks, Volcano Rim's boulders), but not at the edge: aimed off the Arena it
# rings its fighter out, like a Dodge or a dash Signature. Then it stands open
# for FLASH_CUT_RECOVERY.
## Seconds of the dash and the ground it covers (speed = distance / time). At
## 27.5 m/s a tick moves 0.92 m, under KNOCKBACK_SPEED_MAX's, so a stalk
## (solid radius + fighter radius >= 1.0 m) still stops it.
const FLASH_CUT_TIME := 0.2
const FLASH_CUT_DISTANCE := 5.5
## Seconds of the stand-still after the dash, open to any hit.
const FLASH_CUT_RECOVERY := 0.35
## The Dodge's cooldown it sets as it starts (it shares the Dodge's): no Dodge
## and no other Flash Cut for this long.
const FLASH_CUT_COOLDOWN := 2.5
## A fighter whose edge comes this close to the cutter's path (centre line,
## plus the cutter's radius) is sliced, once per Flash Cut.
const FLASH_CUT_PAD := 0.15
## Each slice strikes like a Swing of this charge (a full spin is 1.0), with this
## balance drain multiplier and lift multiplier. It Smashes at zero balance, and
## a Parry catches it like a swing: the cutter is stopped and thrown back.
const FLASH_CUT_CHARGE := 0.55
const FLASH_CUT_DRAIN := 0.9
const FLASH_CUT_LIFT := 0.5
## A sliced fighter is knocked sideways, off the cutter's line, with this much
## of the dash's forward direction in it.
const FLASH_CUT_FORWARD := 0.25
## Knockback multiplier on a slice, on top of the cutter's power: a Flash Cut
## throws fighters well clear of its line, harder than a Swing of its charge.
const FLASH_CUT_POWER := 1.5
## Where the dash ends (not when a Parry caught it) the cut bursts: every
## opponent within this many metres of the end point (to their edge) that the
## slice missed is struck away from it, like a small Swing of BURST_CHARGE.
const FLASH_CUT_BURST_RADIUS := 1.8
const FLASH_CUT_BURST_CHARGE := 0.45
const FLASH_CUT_BURST_DRAIN := 0.6
const FLASH_CUT_BURST_LIFT := 0.8

# Arenas. Every arena is a disc of ARENA_RADIUS with one hazard, coded in
# scripts/shared/hazards/<id>.gd and drawn by scripts/client/arena_views/<id>.gd.
# An arena without those files plays as the plain dojo.
const ARENAS := {
	"dojo": {"title": "Dojo"},
	"zen_garden": {"title": "Zen Garden"},
	"frozen_pond": {"title": "Frozen Pond"},
	"bamboo_grove": {"title": "Bamboo Grove"},
	"tea_house_roof": {"title": "Tea House Roof"},
	"hot_spring": {"title": "Hot Spring"},
	"volcano_rim": {"title": "Volcano Rim"},
	"lantern_raft": {"title": "Lantern Raft"},
}
const DEFAULT_ARENA := "dojo"
## A room's arena choice that picks a different arena every round.
const RANDOM_ARENA := "random"

# Hazard tunables, one section per arena. Keep each arena's numbers in its own
# section.

# Loose props (LooseProps, scripts/shared/hazards/loose_props.gd): small things
# lying about an arena (Hot Spring's buckets, Lantern Raft's crates, Zen
# Garden's stone, Tea House Roof's loose tiles). Server only: they never touch
# Fighter.step(), so prediction is unchanged; fighters reach them through the
# server, like sumo shoving. A Swing knocks a prop away from the swinger, faster
# the more it was charged; a Signature strike or a Shockwave that sweeps over
# one does too. A prop moving fast enough bonks the fighter it runs into: a
# knockback in its direction and a little balance lost. Walking into a resting
# prop pushes it along (heavier props push back), and a fighter flying from a
# hit knocks one it slams into. A prop past the edge falls off for the rest of
# the Round; the next Round puts every prop back.
## Launch speed (m/s, for a prop of mass 1) from a Swing of no charge and of
## full charge; multiplied by the swinger's power, divided by the prop's mass.
const PROP_KICK_MIN := 6.0
const PROP_KICK_MAX := 12.0
## A fully charged spin, a Signature strike and a Shockwave.
const PROP_KICK_SPIN := 14.0
const PROP_KICK_SIGNATURE := 13.0
const PROP_KICK_SHOCKWAVE := 8.0
## Upward speed of a kicked prop, as a share of its launch speed (a little hop).
const PROP_KICK_LIFT := 0.25
## Fastest a prop ever moves (m/s). With the smallest prop and fighter this is
## under one tick's worth of their radii, so a prop cannot skip past a fighter.
const PROP_SPEED_MAX := 16.0
## A prop moving at least this fast (m/s, toward the fighter) bonks it.
const PROP_BONK_SPEED := 3.5
## Bonk knockback speed = closing speed * prop mass / fighter weight * this,
## capped at PROP_BONK_MAX. Balance lost: PROP_BONK_DRAIN * prop mass, at most
## PROP_BONK_DRAIN_MAX.
const PROP_BONK_MULT := 0.78
const PROP_BONK_MAX := 8.5
const PROP_BONK_LIFT := 0.35
const PROP_BONK_DRAIN := 9.0
const PROP_BONK_DRAIN_MAX := 20.0
## A bonking prop keeps this share of its speed, bouncing back off the fighter.
const PROP_BOUNCE := 0.2
## A parry sends a bonking prop straight back this many times as fast, now
## counted as the parrying fighter's.
const PROP_PARRY_BOUNCE := 1.2
## For this long after a fighter kicks a prop, it cannot bonk that fighter.
const PROP_OWNER_GRACE := 0.35
## A fighter at least this fast (m/s, toward the prop: a dodge, a dash, a
## knockback) knocks it on with an elastic bump instead of just pushing it.
const PROP_BODY_KNOCK_SPEED := 7.0
## A walking fighter's push carries on as a short slide at this share of the
## pushing speed, so a nudged prop rolls on a little.
const PROP_DRIBBLE := 0.6
## Fighters and props more than this far apart in height do not touch.
const PROP_CONTACT_HEIGHT := 0.5
## A prop dropping at least this fast (m/s down) onto a fighter, no higher
## than PROP_HEAD_HEIGHT above its feet, bonks it on the head.
const PROP_LAND_BONK_SPEED := 6.0
const PROP_HEAD_HEIGHT := 1.6
## Balance a bonk on the head costs (it rings).
const PROP_HEAD_DRAIN := 15.0
## Below this speed (m/s) a prop on the ground stops.
const PROP_REST_SPEED := 0.15
## A prop bouncing off the ground keeps this share of its fall speed.
const PROP_GROUND_BOUNCE := 0.35

# Awakened props (PropAwakening, scripts/shared/hazards/prop_awakening.gd): a
# fighter that dashes through a prop (a Dodge, a "dash" Signature) wakes it.
# For a few seconds it glows jade with its rune character and works for the
# dasher against the nearest opponent; it never touches the dasher or the
# dasher's teammates. Each arena's section says what its props do awake.
## Extra slack (m) on top of the prop's and the fighter's radii for a dash to
## count as passing through. The dash's whole path this tick is swept.
const WAKE_PAD := 0.15
## After an awakening ends, the same prop cannot wake again for this long.
const WAKE_COOLDOWN := 6.0
## A rolling awakened prop (the stone, a crate, a tile, a boulder) speeds up
## toward its top speed at this rate (m/s^2).
const WAKE_ACCEL := 18.0
## Upward share of an awakened prop's knockback on an opponent it runs into.
const WAKE_BONK_LIFT := 0.45
## What a prop keeps of its speed after an awakened bonk (it bowls on through).
const WAKE_BOWL_KEEP := 0.35

# Zen Garden: raked sand
## Centres (x, z) of the raked sand patches. Fixed layout: four patches on a
## ring of 5.5 m at 45, 150, 210 and 315 degrees (clear of every spawn point
## for 2, 3 or 4 fighters) and a small one just behind the centre.
const SAND_PATCH_CENTRES: Array[Vector2] = [
	Vector2(3.89, 3.89), Vector2(-4.76, 2.75), Vector2(-4.76, -2.75),
	Vector2(3.89, -3.89), Vector2(0.0, -2.2),
]
## Radius of each patch, in the same order as SAND_PATCH_CENTRES.
const SAND_PATCH_RADII: Array[float] = [1.8, 1.4, 1.6, 1.5, 1.2]
## Walking speed in sand is multiplied by this.
const SAND_MOVE_MULT := 0.55
## Knockback slides in sand lose speed this much faster (sand grips).
const SAND_FRICTION_MULT := 1.3
## The garden's big round stone (LooseProps): heavy cover that stops a swing
## behind it, rolls when a Signature or a spin hits it, ploughs to a stop in
## sand and bowls over whoever it rolls into. Walking into it shoves it slowly,
## sumo style. At (x, z), clear of every spawn lane.
const ZEN_STONE_SPOTS: Array[Vector2] = [Vector2(1.6, 1.6)]
const ZEN_STONE_RADIUS := 0.7
const ZEN_STONE_MASS := 3.0
## Kicks move the stone this many times as fast as their speed / mass says.
const ZEN_STONE_KICK_MULT := 1.0
## Ground deceleration (m/s^2); sand multiplies it by ZEN_STONE_SAND_MULT.
const ZEN_STONE_FRICTION := 3.0
const ZEN_STONE_SAND_MULT := 2.5
## Awakened (dashed through): the stone glows jade with ז­¦ and rolls at the
## dasher's nearest opponent, turning toward them at most ZEN_STONE_WAKE_TURN
## rad/s (a sidestep beats it), ignoring sand, for ZEN_STONE_WAKE_TIME seconds
## or until it bowls an opponent over (ZEN_STONE_WAKE_KNOCK m/s knockback for
## a medium fighter, ZEN_STONE_WAKE_DRAIN balance).
const ZEN_STONE_WAKE_SPEED := 7.5
const ZEN_STONE_WAKE_TURN := 2.2
const ZEN_STONE_WAKE_TIME := 4.0
const ZEN_STONE_WAKE_KNOCK := 7.8
const ZEN_STONE_WAKE_DRAIN := 25.0

# Frozen Pond: ice
## The pond is a disc of this radius at the arena centre; the rim is snow.
## Spawns (SPAWN_RADIUS) are on snow; sudden death leaves only ice.
const ICE_RADIUS := 4.5
## Ground friction on ice while sliding from a hit, as a share of snow's.
const ICE_FRICTION_MULT := 0.25
## Walking speed on ice (skating), as a share of normal.
const ICE_MOVE_MULT := 1.1
## Thin ice (frozen_pond.gd): patches on the pond that crack when a Swing, a
## Signature strike or a Shockwave sweeps over them, or a fighter slides
## across in knockback. After ICE_THIN_HITS cracks a patch breaks into a hole
## of open water for the rest of the Round. A fighter standing or walking into
## a hole is dunked: it pops straight back out (ICE_DUNK_LIFT up, ICE_DUNK_PUSH
## away from the hole) shivering, with ICE_DUNK_DRAIN balance lost. Dodging
## or airborne fighters skim over. Server only; nothing about it touches
## movement, so prediction is unchanged.
const ICE_THIN_SPOTS: Array[Vector2] = [
	Vector2(1.84, 1.84), Vector2(-1.84, 1.84), Vector2(-1.84, -1.84), Vector2(1.84, -1.84),
]
const ICE_THIN_RADIUS := 0.95
const ICE_THIN_HITS := 4
## Cracks dealt by a Swing, a fully charged spin, a Signature strike, a
## Shockwave and a knockback slide across the patch.
const ICE_CRACK_SWING := 1
const ICE_CRACK_SPIN := 2
const ICE_CRACK_SIGNATURE := 2
const ICE_CRACK_SHOCKWAVE := 1
const ICE_CRACK_BODY := 1
## A fighter whose centre is this close to a hole's centre falls in.
const ICE_HOLE_RADIUS := 0.8
const ICE_DUNK_LIFT := 7.8
const ICE_DUNK_PUSH := 2.3
const ICE_DUNK_DRAIN := 35.0
## Only fighters at most this high are dunked (on the ice, not jumping over).
const ICE_DUNK_MAX_HEIGHT := 0.05
## A fighter is dunked at most once in this many seconds.
const ICE_DUNK_COOLDOWN := 1.0
## Awakened thin ice: a fighter dashing across an unbroken patch sends a
## jade frost crack racing from it (ICE_WAKE_SPEED m/s, turning at most
## ICE_WAKE_TURN rad/s) at the dasher's nearest opponent. If it reaches them
## within ICE_WAKE_TIME seconds, it flash-freezes their feet: they are popped
## up in a block of ice (ICE_WAKE_LIFT m/s straight up, no slide) and lose
## ICE_WAKE_DRAIN balance. The patch then rests for WAKE_COOLDOWN.
const ICE_WAKE_SPEED := 9.0
const ICE_WAKE_TURN := 4.0
const ICE_WAKE_TIME := 1.6
## The crack catches a fighter whose centre is this close to its tip.
const ICE_WAKE_REACH := 0.55
const ICE_WAKE_LIFT := 5.5
const ICE_WAKE_DRAIN := 22.0

# Bamboo Grove: stalks
## Centres (x, z) of the solid bamboo clusters. Four outer clusters sit in the
## gaps between spawn points (2, 3 and 4 players); two inner ones, inside the
## sudden-death radius, give late-round cover.
const STALK_SPOTS: Array[Vector2] = [
	Vector2(4.24, 4.24), Vector2(-5.2, 3.0), Vector2(-5.2, -3.0), Vector2(4.24, -4.24),
	Vector2(2.08, 1.2), Vector2(-2.08, -1.2),
]
## Solid radius of each cluster in STALK_SPOTS, same order. At least 0.5 so the
## fastest knockback (under 1 m a tick) cannot carry a fighter past a centre.
const STALK_RADII: Array[float] = [0.75, 0.75, 0.75, 0.75, 0.55, 0.55]
## How tall the stalks are drawn. Kept modest so the camera still sees fighters.
const STALK_HEIGHT := 2.6
## Least gap between a cluster's edge and a spawn point.
const STALK_SPAWN_CLEARANCE := 1.5
## Cuts a cluster takes before it is chopped down. A chopped cluster stops
## being solid for the rest of the Round and stands again in the next one.
const STALK_HITS := 3
## Cuts dealt to every cluster a strike's reach and arc sweeps over: a Swing,
## a fully charged one (the spin), a Signature's own strike and a Shockwave.
## A plain Swing needs three, a spin or a Signature two.
const STALK_CUT_SWING := 1
const STALK_CUT_SPIN := 2
const STALK_CUT_SIGNATURE := 2
const STALK_CUT_SHOCKWAVE := 1
## Awakened: a fighter dashing into a standing cluster (the dash stops against
## it, as always) fells it at once, toppling toward the dasher's nearest
## opponent. STALK_WAKE_DELAY seconds later the stalks land along a lane
## STALK_WAKE_REACH long and STALK_WAKE_WIDTH either side: each of the dasher's
## opponents on the ground there is whacked flat (STALK_WAKE_KNOCK m/s along
## the fall for a medium fighter, STALK_WAKE_DRAIN balance).
const STALK_WAKE_DELAY := 0.4
const STALK_WAKE_REACH := 3.4
const STALK_WAKE_WIDTH := 0.6
const STALK_WAKE_KNOCK := 6.2
const STALK_WAKE_DRAIN := 22.0

# Tea House Roof: sloped tiles
## A gable roof: the ridge runs front to back along the z axis through the
## centre, and each half slopes down to its own side (-x and +x). Standing or
## walking on a slope drifts a fighter toward that side's low edge.
## Full downhill drift in m/s. Kept below the slowest charging walk (Heavy
## 4.5 * CHARGE_MOVE_MULT = 2.25) so every fighter can always climb.
const ROOF_DRIFT := 1.6
## Half-width of the flat ridge cap, where there is no drift.
const ROOF_RIDGE_HALF_WIDTH := 0.3
## Distance past the ridge cap over which the drift eases in to full.
const ROOF_DRIFT_RAMP := 1.2
## Look only: spacing of the tile rows and size of a tile rib.
const ROOF_TILE_ROW_SPACING := 0.6
const ROOF_TILE_RIB_RADIUS := 0.1
## Loose roof tiles (LooseProps): flat tiles fighters walk over until a
## Swing, Signature or Shockwave knocks one loose, or a fighter skids across
## it in knockback. A loose tile skids, picking up speed down the slope (the
## roof's drift times ROOF_TILE_SLOPE_ACCEL / ROOF_DRIFT, in m/s^2), bonks
## whoever it meets and shatters, or sails off the eave.
const ROOF_TILE_SPOTS: Array[Vector2] = [
	Vector2(2.0, 2.6), Vector2(-2.0, 2.6), Vector2(2.0, -2.6), Vector2(-2.0, -2.6),
	Vector2(3.4, 0.0), Vector2(-3.4, 0.0),
]
const ROOF_TILE_RADIUS := 0.35
const ROOF_TILE_MASS := 0.8
const ROOF_TILE_FRICTION := 2.5
const ROOF_TILE_SLOPE_ACCEL := 7.0
## Awakened: dashing over a tile wakes it and up to ROOF_TILE_WAKE_VOLLEY - 1
## more resting tiles within ROOF_TILE_WAKE_RADIUS of it. They fan out
## (ROOF_TILE_WAKE_FAN_DEG apart) skidding at the dasher's opponents, nearest
## first, ignoring the slope for ROOF_TILE_WAKE_TIME seconds, and shatter on
## whoever they meet.
const ROOF_TILE_WAKE_VOLLEY := 3
const ROOF_TILE_WAKE_RADIUS := 4.5
const ROOF_TILE_WAKE_FAN_DEG := 12.0
const ROOF_TILE_WAKE_SPEED := 12.0
const ROOF_TILE_WAKE_TURN := 1.5
const ROOF_TILE_WAKE_TIME := 1.5
const ROOF_TILE_WAKE_KNOCK := 6.2
const ROOF_TILE_WAKE_DRAIN := 12.0

# Hot Spring: steam vents
## Vent centres (x, z), listed in firing order. One sits in the middle; the
## outer vents sit between the spawn spots of 2, 3 and 4 fighters.
const HS_VENTS: Array[Vector2] = [
	Vector2(3.96, -3.96),   # back right
	Vector2(-4.85, 2.8),    # front left
	Vector2(0.0, 0.0),      # middle
	Vector2(-4.85, -2.8),   # back left
	Vector2(4.85, 2.8),     # front right
]
## A fighter whose centre is this close to a vent's centre is over it.
const HS_VENT_RADIUS := 1.2
## Every vent erupts once per period, each offset by HS_STAGGER from the one
## before it, so exactly one vent erupts at a time.
const HS_PERIOD := 6.0
const HS_STAGGER := 1.2
## fight_time of the first vent's first eruption.
const HS_FIRST := 3.0
## Bubbling and hissing before every eruption; the vent does nothing yet.
const HS_WARN := 1.0
## How long an eruption lifts anyone who steps onto the vent.
const HS_ERUPT := 0.6
## Upward launch speed (m/s): about 1.2 m high and 0.6 s in the air.
const HS_LIFT := 8.6
## Outward speed (m/s, away from the arena centre) for a medium fighter,
## divided by the fighter's weight and scaled down as sudden death shrinks the
## arena. About 1 m of drift for a heavy fighter, 2 m for a light one: nobody
## is rung out by a vent on its own (a light fighter on the outer edge of an
## outer vent lands at the very rim, one shove from going over).
const HS_PUSH := 2.3
## A fighter higher than this is flying over the vent and is not lifted again.
const HS_MAX_HEIGHT := 0.3
## Wooden buckets (LooseProps): light, so a Swing sends one flying into
## whoever stands beyond, and fighters dribble them about. An erupting vent
## under a bucket throws it high (HS_BUCKET_POP m/s up); it comes down on
## whoever is standing there.
const HS_BUCKET_SPOTS: Array[Vector2] = [Vector2(2.4, 1.1), Vector2(-1.4, -2.4), Vector2(-1.5, 2.3)]
const HS_BUCKET_RADIUS := 0.35
const HS_BUCKET_MASS := 0.6
const HS_BUCKET_FRICTION := 7.0
const HS_BUCKET_POP := 13.0
## Awakened: a dashed-through bucket hops up (HS_BUCKET_WAKE_UP m/s) and
## steers in the air onto the dasher's nearest opponent's head. It lands
## upside down (ח¦, luck has arrived) on whoever of the dasher's opponents it
## comes down on (a dodge rolls clear, a parry sends it back for the
## parrier): they are knocked dizzy (an HS_BUCKET_WAKE_DAZE m/s hop straight
## up), lose HS_BUCKET_WAKE_DRAIN balance, and scalding water keeps dripping
## on them for HS_BUCKET_WAKE_HAT_TIME seconds (HS_BUCKET_WAKE_DRIP balance a
## second) before it falls off. A bucket that misses just lands.
const HS_BUCKET_WAKE_UP := 10.0
## Its fastest flight across (m/s), and how hard it steers toward the head
## (share of the needed change per tick).
const HS_BUCKET_WAKE_REACH_SPEED := 14.0
const HS_BUCKET_WAKE_STEER := 0.25
## Height of a head above a fighter's feet, for catching and wearing it.
const HS_BUCKET_WAKE_HEAD_Y := 1.0
const HS_BUCKET_WAKE_TIME := 2.0
const HS_BUCKET_WAKE_HAT_TIME := 1.6
const HS_BUCKET_WAKE_DAZE := 4.7
const HS_BUCKET_WAKE_DRAIN := 12.0
const HS_BUCKET_WAKE_DRIP := 10.0

# Volcano Rim: lava cracks
## Glowing cracks across the disc, each a jagged polyline of (x, z) points in
## metres. They run outward between spawn spots (never through one) and stop
## short of the edge.
const VOLCANO_CRACKS := [
	[Vector2(0.77, 0.64), Vector2(1.72, 2.21), Vector2(3.52, 2.96), Vector2(4.05, 4.83), Vector2(5.85, 5.46)],
	[Vector2(-1.09, 0.51), Vector2(-2.36, 1.85), Vector2(-4.39, 1.95), Vector2(-5.32, 3.73), Vector2(-7.13, 3.63)],
	[Vector2(0.42, -0.91), Vector2(1.60, -2.05), Vector2(1.93, -3.95), Vector2(3.64, -5.02), Vector2(3.71, -6.98)],
]
## A fighter whose centre is within this distance of a crack's line stands on it.
const VOLCANO_CRACK_HALF_WIDTH := 0.4
## Balance drained per second while standing on a crack: about 2.5 s takes a
## fighter from full to low balance, while walking across (~0.15 s) costs ~4.
## Like a hit, it also pauses balance recovery for BALANCE_REGEN_DELAY.
const VOLCANO_DRAIN_PER_SEC := 28.0
## Only fighters at most this high count as standing (not airborne).
const VOLCANO_GROUND_HEIGHT := 0.05
## Every VOLCANO_PULSE_PERIOD seconds of fight time, the cracks flare for the
## last VOLCANO_PULSE_TIME seconds of the cycle and drain this many times more.
const VOLCANO_PULSE_PERIOD := 8.0
const VOLCANO_PULSE_TIME := 2.0
const VOLCANO_PULSE_MULT := 1.5
## Boulders: solid like Bamboo Grove's stalks (fighters stop against them, a
## swing cannot pass) at fixed spots clear of the spawn lanes and the cracks.
## A Swing, a Signature strike or a Shockwave sweeping over one cracks it, and
## so does a fighter slammed into it in knockback. After VOLCANO_ROCK_HITS
## cracks it glows and rumbles for VOLCANO_ROCK_FUSE seconds, then bursts:
## every fighter within VOLCANO_BURST_RADIUS of it is thrown outward and loses
## VOLCANO_BURST_DRAIN balance, and it leaves a lava pool of
## VOLCANO_POOL_RADIUS that drains like a crack for the rest of the Round.
const VOLCANO_ROCK_SPOTS: Array[Vector2] = [Vector2(2.35, 4.07), Vector2(-3.03, -1.75), Vector2(3.55, -2.05)]
const VOLCANO_ROCK_RADIUS := 0.6
const VOLCANO_ROCK_HITS := 4
const VOLCANO_ROCK_CRACK_SWING := 1
const VOLCANO_ROCK_CRACK_SPIN := 2
const VOLCANO_ROCK_CRACK_SIGNATURE := 2
const VOLCANO_ROCK_CRACK_SHOCKWAVE := 1
const VOLCANO_ROCK_CRACK_BODY := 1
## A fighter in knockback at least this fast (m/s) cracks a boulder it hits.
const VOLCANO_ROCK_BODY_SPEED := 4.0
const VOLCANO_ROCK_FUSE := 1.0
const VOLCANO_BURST_RADIUS := 2.6
## Outward launch speed (m/s) for a medium fighter at the boulder, divided by
## weight, fading to VOLCANO_BURST_EDGE of that at the burst's edge.
const VOLCANO_BURST_SPEED := 7.0
const VOLCANO_BURST_EDGE := 0.4
const VOLCANO_BURST_LIFT := 0.6
const VOLCANO_BURST_DRAIN := 22.0
const VOLCANO_POOL_RADIUS := 1.0
## Awakened: a fighter dashing into a standing boulder (the dash stops against
## it) lights its fuse and knocks it loose. It stops being solid and rolls at
## the dasher's nearest opponent (VOLCANO_ROCK_WAKE_SPEED m/s, turning at most
## VOLCANO_ROCK_WAKE_TURN rad/s) and bursts when it reaches one of them or
## after VOLCANO_ROCK_WAKE_FUSE seconds, wherever it is; the lava pool is left
## there. An awakened burst spares the dasher and its teammates.
const VOLCANO_ROCK_WAKE_SPEED := 6.5
const VOLCANO_ROCK_WAKE_TURN := 2.0
const VOLCANO_ROCK_WAKE_FUSE := 2.5

# Lantern Raft: rocking deck
# The deck's tilt is a vector (x, z) of length 0..1 pointing at its low side.
# It leans toward the weight-weighted centre of the grounded fighters: target
# tilt = GAIN * centre offset / arena radius, plus a gentle sway.
const RAFT_TILT_GAIN := 1.8
## Fastest the tilt can change, in tilt units per second (it rocks, not snaps).
## This also bounds the client's prediction error (ADR 0003).
const RAFT_TILT_RATE := 0.6
## Below this tilt, fighters keep their footing: no slide at all.
const RAFT_GRIP := 0.3
## Slide downhill in m/s at full tilt; it ramps from 0 at RAFT_GRIP.
const RAFT_DRIFT_SPEED := 1.4
## Sway of the empty deck: amplitude in tilt units and period of the x rock in
## seconds (z rocks slower by the golden ratio). A pure function of fight_time.
const RAFT_SWAY := 0.04
const RAFT_SWAY_PERIOD := 7.0
## The z sway runs this many times slower than x, from this phase offset
## (radians), so the empty deck never rocks in a simple repeating pattern.
const RAFT_SWAY_Z_RATIO := 1.618
const RAFT_SWAY_Z_PHASE := 1.0
## A fighter higher than this above the deck is airborne and weighs nothing on it.
const RAFT_GROUNDED_Y := 0.05
## How far the drawn deck leans at full tilt, in degrees (look only).
const RAFT_VIEW_TILT_DEG := 2.5
## Cargo crates (LooseProps) on the deck: their weight counts toward the
## tilt like a fighter's of RAFT_CRATE_WEIGHT (they start balanced), they slide
## downhill once the deck tips past RAFT_GRIP, and a Swing can shove one
## overboard, which tips the deck the other way.
const RAFT_CRATE_SPOTS: Array[Vector2] = [Vector2(2.4, 2.4), Vector2(-3.28, 0.88), Vector2(0.88, -3.28)]
const RAFT_CRATE_RADIUS := 0.45
const RAFT_CRATE_MASS := 1.2
const RAFT_CRATE_WEIGHT := 0.6
const RAFT_CRATE_FRICTION := 8.0
## Crates slide downhill at this share of a fighter's drift.
const RAFT_CRATE_DRIFT := 1.0
## Awakened: a dashed-through crate becomes a jade-glowing battering ram (ו›) that
## slides hard at the dasher's nearest opponent, steering only a little, for
## RAFT_CRATE_WAKE_TIME seconds or until it rams an opponent.
const RAFT_CRATE_WAKE_SPEED := 10.0
const RAFT_CRATE_WAKE_TURN := 1.2
const RAFT_CRATE_WAKE_TIME := 2.0
const RAFT_CRATE_WAKE_KNOCK := 8.5
const RAFT_CRATE_WAKE_DRAIN := 20.0

# Boss Rush (glossary: Boss Rush, Boss; ADR 0014). Every fighter is on one
# team against a Boss that lives in the shared simulation (RoundSim.boss),
# fought on the Boss's own arena. Coded in scripts/shared/boss.gd and
# scripts/shared/bosses/<boss id>.gd, drawn by scripts/client/boss_view.gd.
## The Bosses, easiest first: the ladder's rungs in order (ADR 0021), and
## the order the Room's Boss picker lists them for practice against one. A
## new Boss adds its entry to BOSSES, its script in scripts/shared/bosses/ and
## its id here, where it belongs on the ladder: that one line puts it on the
## ladder, the Boss picker and the starting-rung picker.
const BOSS_ORDER: Array[String] = ["boar", "octopus", "dragon", "nian", "ai"]
## Each Boss: its names on the HUD, the arena it is fought on, that arena's
## name and radius (bigger than ARENA_RADIUS, like Gongball's pitch), and
## the music track it plays (client only; "music_fallback" stands in if its
## own track is missing).
const BOSSES := {
	"boar": {"title": "Old Bristle, the Giant Boar", "short": "Giant Boar", "arena": "grove_shrine",
		"arena_title": "Bamboo Grove Shrine", "radius": 15.0, "music": "boss_boar"},
	"octopus": {"title": "Master Eight-Iron, the Giant Octopus", "short": "Giant Octopus", "arena": "junk_deck",
		"arena_title": "Drifting Junk", "radius": 15.0, "music": "boss_octopus",
		"music_fallback": "lantern_raft"},
	"dragon": {"title": "Lady Lung, the Pearl Dragon", "short": "Pearl Dragon", "arena": "cloud_sea",
		"arena_title": "Sea of Clouds", "radius": 16.0, "music": "boss_dragon", "music_fallback": "boss_boar"},
	"ai": {"title": "LAO-9000, the Giant AI", "short": "Giant AI", "arena": "server_shrine",
		"arena_title": "Jade Server Shrine", "radius": 18.0, "music": "volcano_rim"},
	# The Marionette Nian (bosses/nian.gd) on its arena (PuppetStage); listed
	# after the AI here, but its rung is BOSS_ORDER's.
	"nian": {"title": "The Marionette Nian", "short": "Marionette Nian", "arena": "puppet_stage",
		"arena_title": "Shadow Puppet Stage", "radius": 16.0, "music": "boss_nian",
		"music_fallback": "tea_house_roof"},
}
## The Boss's id as a strike target and in events. Never a fighter's: players
## are positive, bots count down from BOT_ID_BASE, the Gongball's ball is 0.
const BOSS_ID := -500
## The team Stock pool (glossary): spare Stocks the whole team shares. A
## fighter rung out comes back (after STOCK_RESPAWN_TIME) if the pool has one
## to spend; the team loses once the pool is empty and nobody is left in.
const BOSS_TEAM_STOCKS := 4
## The Boss Rush ladder (glossary: Ladder, Rung; ADR 0021): the Room's Boss
## choice for climbing every Boss of BOSS_ORDER in one Match, a Round a rung,
## the team Stock pool carried from rung to rung. The Room's other choices
## are a single Boss, for practice.
const BOSS_LADDER := "ladder"
## Stocks added to the team pool for each Boss beaten on the ladder.
const BOSS_LADDER_WIN_STOCKS := 1
## Between rungs: the won rung's result shows for ROUND_OVER_TIME, then the
## between-rungs screen (the rung beaten, the Stocks carried over, the next
## Boss) for at most this long (s), or until every human player has pressed
## Swing or Parry to go on, as for the Giant AI's speech.
const BOSS_LADDER_BREAK_TIME := 12.0
## The team spawns side by side this far toward the camera (+z) from the
## centre, BOSS_SPAWN_SPACING apart; the Boss starts at BOSS_START facing them.
const BOSS_SPAWN_Z := 7.0
const BOSS_SPAWN_SPACING := 2.4
const BOSS_START := Vector2(0.0, -6.0)
## A Boss's own hit on a fighter already at zero Balance is a Smash, as a
## fighter's strike would be (SMASH_MULT, SMASH_LIFT, no Recovery).
## The crumbling rim: as a Boss's health falls, its arena's floor shrinks in
## steps (each Boss's *_FLOOR radii), the rim crumbling inward at
## BOSS_FLOOR_SHRINK_SPEED m/s after BOSS_FLOOR_WARN seconds of warning.
const BOSS_FLOOR_WARN := 1.5
const BOSS_FLOOR_SHRINK_SPEED := 0.6

# Bamboo Grove shrine (grove_shrine): the boar's arena. Solid cut-bamboo stumps
# stand well apart round the outer ring, clear of the spawns. A boar that rams
# one Crashes; after STUMP_CRASHES crashes a stump splinters and is gone for
# the rest of the Round (fighters' strikes never break one).
const STUMP_SPOTS: Array[Vector2] = [
	Vector2(9.6, 0.8), Vector2(6.9, 6.4), Vector2(0.6, 11.8), Vector2(-6.9, 6.3),
	Vector2(-9.7, -0.9), Vector2(-6.2, -7.6), Vector2(-0.4, -11.6), Vector2(7.4, -6.6),
]
## Solid radius of a stump (m). The boar is wider than a fighter, so it meets
## a stump this far plus BOAR_HALF_WIDTH from its centre line.
const STUMP_RADIUS := 0.85
## How tall a stump is drawn: low enough that it never hides a fighter.
const STUMP_HEIGHT := 1.0
const STUMP_CRASHES := 3
## Least gap between a stump's edge and a spawn point.
const STUMP_SPAWN_CLEARANCE := 2.0

# The Drifting Junk (junk_deck): the Giant Octopus's arena in Boss Rush, the
# round deck of a fishing junk (BOSSES "octopus" radius) with a solid mast in
# the middle. Its Hazard is the deck tilt (JunkDeck): the octopus heaves one
# rail down (JunkDeck.heave), the deck leans that way at JUNK_TILT_RATE, every
# fighter on it slides downhill, and fighters standing on the high side wear
# the octopus's pull down (JUNK_RIGHT_RATE), so the deck rights itself.
## The mast: solid, at the centre, tall (a Swing across it is blocked).
const JUNK_MAST_RADIUS := 0.8
## How tall the mast is drawn (the sail hangs from its upper half).
const JUNK_MAST_HEIGHT := 9.0
## Full tilt in degrees: what the client leans the deck by, and the slope
## Hazard.ground_height() draws fighters on. Tilt 1.0 in the sim is this.
const JUNK_TILT_MAX_DEG := 9.0
## How fast the tilt (0..1) leans toward the heave's pull, per second, and
## how fast it settles back once the pull is smaller than the tilt.
const JUNK_TILT_RATE := 0.55
const JUNK_SETTLE_RATE := 0.7
## Below this much tilt nobody slides (fighters keep their footing).
const JUNK_GRIP := 0.15
## Slide downhill in m/s at full tilt at the low rail (a medium fighter walks
## 5.5, a heavy 4.5: walking uphill still beats it, standing still does not).
## It ramps up from 0 at JUNK_GRIP.
const JUNK_SLIDE_SPEED := 4.0
## Share of that slide at the high rail: the slope eases toward the high side
## (fighters there brace on the rail), from this up to 1.0 at the low rail.
const JUNK_HIGH_SIDE_SLIDE := 0.3
## Righting: each grounded fighter on the high side wears the octopus's pull
## (0..1) down by JUNK_RIGHT_RATE a second, times its weight (medium 1.0) and
## how far up it stands: counting fully from JUNK_HIGH_SIDE_FULL of the radius
## uphill of the centre, nothing at the centre. One medium fighter rights a
## full heave in about 5 s, a team of four in under 1.5 s.
const JUNK_RIGHT_RATE := 0.2
const JUNK_HIGH_SIDE_FULL := 0.4
## A fighter higher than this off the deck weighs nothing (in the air).
const JUNK_GROUNDED_Y := 0.05
## Bots: how hard they head uphill while the deck leans (JunkDeck.bot_avoid).
const JUNK_BOT_UPHILL := 2.0
## The rail grip spots the octopus's tentacles hold, as directions from the
## centre in degrees (+x right, +z toward the camera); the spot itself is on
## the rail, at the arena's current radius. Round the far (stern) half and
## the two sides, clear of the team's spawn (+z).
const JUNK_GRIP_DEG: Array[float] = [-165.0, -130.0, -95.0, -60.0, -25.0, 10.0, 170.0]
## Cargo crates (the back nine): lashed down on deck at these spots (solid,
## never moving) until the octopus calls JunkDeck.loose_crates(); from then
## on they slide downhill whenever the deck leans, as solid moving obstacles.
## Clear of the mast, the team's spawn, the octopus's head and the tentacles'
## rail spots.
const JUNK_CRATE_SPOTS: Array[Vector2] = [
	Vector2(7.5, 2.0), Vector2(-7.5, 2.0), Vector2(4.5, -5.5), Vector2(-4.5, -5.5), Vector2(9.5, -4.5),
]
## A crate's solid radius (m) in the sim; drawn as a box this wide across.
const JUNK_CRATE_RADIUS := 0.7
## How tall a crate is: a fighter higher off the deck than this passes over.
const JUNK_CRATE_HEIGHT := 1.2
## Least gap between a crate's edge and a spawn spot.
const JUNK_CRATE_SPAWN_CLEARANCE := 2.0
## Loose crates stay put below this much tilt (heavier than a fighter, they
## grip harder than JUNK_GRIP), then slide downhill at up to JUNK_CRATE_ACCEL
## m/s^2 (full tilt; ramping from 0 at JUNK_CRATE_GRIP), never faster than
## JUNK_CRATE_MAX_SPEED. Once the deck is back below the grip they slow down
## at JUNK_CRATE_FRICTION m/s^2.
const JUNK_CRATE_GRIP := 0.2
const JUNK_CRATE_ACCEL := 4.0
const JUNK_CRATE_MAX_SPEED := 5.0
const JUNK_CRATE_FRICTION := 4.0
## They stop against the rail this far inside it (m): a gap a heavy fighter
## fits through, so a fighter hanging on the ledge or climbing back up is
## never pushed off the deck by a crate parked at the rail.
const JUNK_CRATE_RAIL_INSET := 1.6
## The shove (not a strike: no Balance lost, never a Smash): a crate running
## into a fighter at least JUNK_CRATE_SHOVE_SPEED m/s (toward it) launches it
## at JUNK_CRATE_SHOVE times that speed over its weight (at most
## JUNK_CRATE_SHOVE_MAX m/s, JUNK_CRATE_SHOVE_LIFT of it upward), and the crate
## loses JUNK_CRATE_SHOVE_LOSS of its speed into the fighter. Slower, it just
## pushes the fighter along. A fighter nothing can move (rooted, Armor) stops
## the crate instead.
const JUNK_CRATE_SHOVE_SPEED := 1.5
const JUNK_CRATE_SHOVE := 1.8
const JUNK_CRATE_SHOVE_MAX := 8.0
const JUNK_CRATE_SHOVE_LIFT := 0.2
const JUNK_CRATE_SHOVE_LOSS := 0.5
## A crate hitting the mast, the rail or another crate at least this fast
## (m/s, into it) thuds (the "junk_crate_thud" event, for the client).
const JUNK_CRATE_THUD_SPEED := 1.2
## Bots: how hard they step out of a sliding crate's way (JunkDeck.bot_avoid),
## for crates heading at them within JUNK_CRATE_BOT_LOOK m.
const JUNK_CRATE_BOT_DODGE := 2.5
const JUNK_CRATE_BOT_LOOK := 4.0
## Bots dodge only crates sliding at least this fast (m/s), when standing
## within this much (m) of the crate's path either side.
const JUNK_CRATE_BOT_MIN_SPEED := 0.75
const JUNK_CRATE_BOT_LANE := 1.9

# The Sea of Clouds (cloud_sea): the Pearl Dragon's arena in Boss Rush
# (docs/boss-pearl-dragon.md). Flat: a round main floor of packed cloud
# (BOSSES "dragon" radius) and CLOUD_SEA_CLOUDS, drifting clouds at floor
# height on fixed paths (pure functions of the fight time). A fighter standing
# on a drifting cloud rides it; off every cloud is the void (a Ring-out). The
# dragon can lay its body across the void as floor (CloudSea.set_bridge) and
# blow a drifting cloud away (CloudSea.puff_cloud).
## Each drifting cloud: its radius (m) and its path. It circles the centre,
## starting at `deg` (+x right, +z toward the camera) and turning `spin`
## degrees a second, while its distance from the centre swings between
## `near` and `far` (m) once every `period` seconds, starting at `phase`
## degrees of the swing (0: halfway, heading out; 270: at its nearest).
## Nearer than the main floor's radius plus its own, it touches the main floor
## and fighters can step across. All spin alike, so they never run into each
## other. The radii are the modelled islands' (assets/arenas/cloud_sea/drift_<k>.glb).
const CLOUD_SEA_CLOUDS: Array[Dictionary] = [
	{"radius": 4.0, "deg": -30.0, "spin": 4.0, "near": 16.0, "far": 26.5, "period": 22.0, "phase": 200.0},
	{"radius": 3.4, "deg": -150.0, "spin": 4.0, "near": 15.5, "far": 26.0, "period": 26.0, "phase": 20.0},
	{"radius": 3.0, "deg": 90.0, "spin": 4.0, "near": 15.3, "far": 26.0, "period": 19.0, "phase": 110.0},
]
## The Crumbling rim of the main floor: its radius to start, then once below
## CLOUD_SEA_FLOOR_AT[k] of the Boss's health, CLOUD_SEA_FLOOR[k + 1]
## (Boss.floor_for_health; the dragon reads these). The drifting clouds stay,
## and still come near enough to touch the smallest floor. The modelled floor
## (floor.glb) is cut to match: core to [2], rim_1_* from [2] to [1], rim_2_*
## from [1] to [0].
const CLOUD_SEA_FLOOR_AT: Array[float] = [0.66, 0.33]
const CLOUD_SEA_FLOOR: Array[float] = [16.0, 14.5, 13.0]
## A fighter this high off the floor or lower rides a drifting cloud under it
## (higher, it is in the air and the cloud drifts on beneath it).
const CLOUD_SEA_RIDE_Y := 0.05
## A Cloud puff (CloudSea.puff_cloud): the cloud speeds off at this many m/s
## and is pulled back onto its path by a damped spring of this rate (1/s):
## about 7 m out after 3 s, back within a metre after about 14 s.
const CLOUD_SEA_PUFF_SPEED := 7.0
const CLOUD_SEA_PUFF_RETURN := 0.35
## However often it is puffed, a cloud never ends up further than this off
## its path (m).
const CLOUD_SEA_PUFF_MAX := 14.0
## Bots: how hard they keep to the middle of a drifting cloud that does not
## touch the main floor (CloudSea.bot_avoid), and head back across when it does.
const CLOUD_SEA_BOT_STAY := 1.5

# The Shadow Puppet Stage (puppet_stage): the Marionette Nian's arena in Boss
# Rush (docs/boss-nian.md), a round wooden stage (BOSSES "nian" radius)
# floating in the night sky, a huge back-lit paper screen along the back. Its
# Hazard is the firecrackers (PuppetStage): bundles appear on the boards at
# seeded spots and times; a Swing, projectile, Signature strike or Shockwave
# golfs one (it flies like the Gong Golf ball, GongBall), and it bursts where
# it lands, on hitting the Boss, or when its fuse runs out. A burst shoves
# fighters near it (a Shockwave, not a strike) and is passed to the Boss
# (Boss.notice_burst), which decides whether it flinches.
## The Crumbling rim: boards drop away below PUPPET_FLOOR_AT[k] of the Boss's
## health, leaving PUPPET_FLOOR[k + 1] of stage (PuppetStage.floor_for).
const PUPPET_FLOOR_AT: Array[float] = [0.66, 0.33]
const PUPPET_FLOOR: Array[float] = [16.0, 14.5, 13.0]
## The paper screen (look only, and where the Boss's shadow Telegraph is
## drawn): its bottom edge stands PUPPET_SCREEN_BACK m behind the stage's
## centre (z = -PUPPET_SCREEN_BACK), PUPPET_SCREEN_LIFT above the boards,
## PUPPET_SCREEN_WIDTH by PUPPET_SCREEN_HEIGHT m, leaning back
## PUPPET_SCREEN_LEAN_DEG toward the sky so the camera sees it.
const PUPPET_SCREEN_BACK := 16.6
const PUPPET_SCREEN_LIFT := 0.6
const PUPPET_SCREEN_WIDTH := 26.0
const PUPPET_SCREEN_HEIGHT := 8.0
const PUPPET_SCREEN_LEAN_DEG := 30.0
## Firecracker bundles: their size (a strike target and against the Boss),
## and at most PUPPET_FC_MAX on the stage at once, lying or flying.
const PUPPET_FC_RADIUS := 0.5
const PUPPET_FC_MAX := 3
## The first appears PUPPET_FC_FIRST s into the fight, then one every
## PUPPET_FC_EVERY.x..y s (the seeded RNG picks), PUPPET_FC_RAGE_EVERY while
## the Boss is in its Rage. A spawn with no clear spot tries again after
## PUPPET_FC_RETRY s.
const PUPPET_FC_FIRST := 4.0
const PUPPET_FC_EVERY := Vector2(6.0, 9.0)
const PUPPET_FC_RAGE_EVERY := Vector2(3.0, 4.5)
const PUPPET_FC_RETRY := 1.0
## Where one appears: at least PUPPET_FC_SPAWN_MIN m from the centre and
## PUPPET_FC_RIM_INSET inside the rim, PUPPET_FC_CLEAR m from every fighter,
## the Boss's body and other bundles (PUPPET_FC_TRIES spots tried).
const PUPPET_FC_SPAWN_MIN := 2.5
const PUPPET_FC_RIM_INSET := 2.0
const PUPPET_FC_CLEAR := 2.5
const PUPPET_FC_TRIES := 10
## Golfed, a bundle is lit: it always leaves the boards at least
## PUPPET_FC_MIN_LIFT m/s upward (so a soft tap still hops and lands), bursts
## where it comes down, and bursts anyway PUPPET_FC_FUSE s after it was lit.
## On the boards it slides to a stop at PUPPET_FC_FRICTION m/s^2 and bursts
## once slower than PUPPET_FC_STOP_SPEED.
const PUPPET_FC_MIN_LIFT := 6.0
const PUPPET_FC_FUSE := 3.0
const PUPPET_FC_FRICTION := 8.0
const PUPPET_FC_STOP_SPEED := 0.6
## A lit bundle that never left the boards can burst at rest only once it
## has been golfed this long (s), so the tick it is struck never counts.
const PUPPET_FC_REST_AFTER := 0.05
## A flight bends (GongBall.curve) only while faster than this squared (m/s)^2,
## as the Gong Golf ball's.
const GONG_CURVE_MIN_SPEED_SQ := 1.0
## A lit bundle bursts on the Boss when within its hit radius plus
## PUPPET_FC_RADIUS and below PUPPET_FC_BOSS_HEIGHT.
const PUPPET_FC_BOSS_HEIGHT := 5.0
## Burst: fighters within PUPPET_BURST_RADIUS (to their edge) on the boards
## are shoved straight out at PUPPET_BURST_SPEED m/s (a medium fighter at the
## centre; PUPPET_BURST_FALLOFF of that at the edge; harder the lower its
## Balance, as a Shockwave), lifted PUPPET_BURST_LIFT, and lose
## PUPPET_BURST_DRAIN Balance. Shoves only: no Smash, no Parry turn-back.
const PUPPET_BURST_RADIUS := 3.0
const PUPPET_BURST_SPEED := 11.0
const PUPPET_BURST_FALLOFF := 0.35
const PUPPET_BURST_LIFT := 0.3
const PUPPET_BURST_DRAIN := 10.0
## Bundles' strike-target ids: PUPPET_FC_ID_BASE down, cycling through
## PUPPET_FC_ID_SPAN (clear of players, bots, the Boss and the golf balls).
const PUPPET_FC_ID_BASE := -600
const PUPPET_FC_ID_SPAN := 300
## The hazard's own seed until MatchSim seeds it from the Match's.
const PUPPET_FC_SEED := 4004
## Bots: how hard they step away from a lit bundle within its burst.
const PUPPET_BOT_AVOID := 1.5
## ...from this far (m) past a burst's reach.
const PUPPET_BOT_AVOID_MARGIN := 1.0
## Sweeping curtains: now and then a red theatre curtain on an overhead rail
## sweeps across a lane of the stage (rim to rim, PUPPET_CURTAIN_HALF_WIDTH m
## either side of its line). The lane is marked for PUPPET_CURTAIN_WARN s
## ("curtain_warn"), then the curtain crosses it in PUPPET_CURTAIN_SWEEP s
## ("curtain_sweep"), always toward the stage's centre, and shoves each
## grounded fighter it reaches once, along its way (a Shockwave, not a
## strike): PUPPET_CURTAIN_SPEED m/s for a medium fighter (harder the lower
## its Balance), lifted PUPPET_CURTAIN_LIFT, PUPPET_CURTAIN_DRAIN Balance.
## The lane runs through a fighter the curtains' own seeded RNG picks, its
## line at most PUPPET_CURTAIN_OFFSET_MAX m from the centre and
## PUPPET_CURTAIN_RIM_INSET m inside the rim.
const PUPPET_CURTAIN_HALF_WIDTH := 2.2
const PUPPET_CURTAIN_WARN := 1.6
const PUPPET_CURTAIN_SWEEP := 0.8
const PUPPET_CURTAIN_SPEED := 9.0
const PUPPET_CURTAIN_LIFT := 0.25
const PUPPET_CURTAIN_DRAIN := 8.0
const PUPPET_CURTAIN_OFFSET_MAX := 8.0
const PUPPET_CURTAIN_RIM_INSET := 1.5
## A line within PUPPET_CURTAIN_MID m of the centre sweeps whichever way the
## RNG picks. Its shove never carries a fighter outward: near the rim only the
## part of it along the rim is kept.
const PUPPET_CURTAIN_MID := 0.3
## Nor off the stage: a shove is capped so the fighter stops at least
## PUPPET_CURTAIN_RIM_KEEP m (plus its radius) inside the rim
## (PuppetStage._safe_speed), whatever its animal or Balance.
const PUPPET_CURTAIN_RIM_KEEP := 0.6
## When: rarely before the Boss's Rage (the first not before
## PUPPET_CURTAIN_FIRST s into the fight, then every PUPPET_CURTAIN_EVERY.x..y
## s), often in it (PUPPET_CURTAIN_RAGE_FIRST s after the Rage starts, then
## every PUPPET_CURTAIN_RAGE_EVERY.x..y s).
const PUPPET_CURTAIN_FIRST := 90.0
const PUPPET_CURTAIN_EVERY := Vector2(70.0, 100.0)
const PUPPET_CURTAIN_RAGE_FIRST := 3.0
const PUPPET_CURTAIN_RAGE_EVERY := Vector2(8.0, 12.0)
## The curtains' RNG is seeded with the hazard's seed XOR this, so it never
## shifts the firecrackers' spots and times.
const PUPPET_CURTAIN_SEED_MIX := 0x5A17
## Bots: how hard they step out of a marked or sweeping lane, from this far
## (m) past its edge.
const PUPPET_BOT_CURTAIN_AVOID := 2.0
const PUPPET_BOT_CURTAIN_MARGIN := 0.8
## ...at least PUPPET_BOT_CURTAIN_MIN of PUPPET_BOT_CURTAIN_AVOID however
## near the lane's edge (a bot on its line steps out behind the curtain).
const PUPPET_BOT_CURTAIN_MIN := 0.3

# The Giant Boar (scripts/shared/bosses/boar.gd). Its loop: pick a target
# (the seeded RNG in the simulation), turn and wind up (the lane it will
# charge down shows on the ground), charge in a straight line until it rams a
# stump (Crash, then Stunned) or nears the edge (skid to a stop and turn; it
# never falls off). A fighter it runs into is knocked hard and loses Balance.
## Its health is BOAR_HEALTH plus BOAR_HEALTH_PER_FIGHTER for every fighter.
const BOAR_HEALTH := 300.0
const BOAR_HEALTH_PER_FIGHTER := 200.0
## Its arena's floor radius by how much health it has left: BOAR_FLOOR[0] to
## start, BOAR_FLOOR[k] once below BOAR_FLOOR_AT[k - 1] of its health. The
## smallest still clears every Stump.
const BOAR_FLOOR_AT: Array[float] = [0.66, 0.33]
const BOAR_FLOOR: Array[float] = [15.0, 14.0, 13.0]
## The boar is drawn this many times its model's size (the "heavy brute"
## model is about 1.97 m wide, 3.81 m nose to tail and 3.2 m tall, so about
## 3 m by 5.7 m by 4.8 m in the game). Its body below is sized to match.
const BOAR_MODEL_SCALE := 1.5
## Its body, nose along its facing: a capsule 2 * BOAR_HALF_LENGTH long and
## 2 * BOAR_HALF_WIDTH wide, the model's footprint at BOAR_MODEL_SCALE.
## Fighters are pushed out of it; a charge hits whoever it overlaps.
const BOAR_HALF_LENGTH := 3.81 * 0.5 * BOAR_MODEL_SCALE
const BOAR_HALF_WIDTH := 1.97 * 0.5 * BOAR_MODEL_SCALE
## Fighters higher than this (m, feet above the floor) are over its back: its
## body neither pushes nor rams them.
const BOAR_TOUCH_HEIGHT := 0.5
## A Boss's weight for anything that divides by it (it is never moved).
const BOSS_WEIGHT := 100.0
## How close (to its centre, plus their radius) a Swing or Signature must
## reach to strike it: its half-length, so a blow at its snout or rump lands
## (from the side it is generous, as a big target should be).
const BOAR_HIT_RADIUS := BOAR_HALF_LENGTH
## Seconds it stands before picking its next target (after a skid, a stun or
## the Round's start).
const BOAR_IDLE_TIME := 0.7
## The wind-up: it turns toward its target at BOAR_TURN_RATE rad/s, then for
## the last BOAR_LOCK_TIME the lane is fixed. At full health it winds up for
## BOAR_WINDUP_TIME, near death for BOAR_WINDUP_MIN.
const BOAR_TURN_RATE := 3.0
const BOAR_WINDUP_TIME := 1.8
const BOAR_WINDUP_MIN := 1.0
const BOAR_LOCK_TIME := 0.45
## Charge speed (m/s), from full health to near death. A tick moves at most
## 0.6 m, under a fighter's diameter, so it cannot skip past anyone. A charge
## starts at BOAR_CHARGE_START and gathers speed at BOAR_CHARGE_ACCEL m/s^2.
const BOAR_CHARGE_SPEED := 13.0
const BOAR_CHARGE_SPEED_MAX := 18.0
const BOAR_CHARGE_START := 5.0
const BOAR_CHARGE_ACCEL := 24.0
## The edge: its nose stops this far inside the rim, after a skid that slows
## it at BOAR_SKID_DECEL m/s^2; it then stands BOAR_RECOVER_TIME and turns.
const BOAR_EDGE_MARGIN := 1.2
const BOAR_SKID_DECEL := 40.0
const BOAR_RECOVER_TIME := 0.5
## Rammed a stump at BOAR_STUN_MIN_SPEED or faster: BOAR_CRASH_TIME of the
## crash itself, then Stunned for BOAR_STUN_TIME, then it backs off the stump
## BOAR_BACKOFF metres. Slower (no run-up: it started right by the stump) it
## only bumps it, unhurt and not stunned, and backs off all the same, so a
## stump cannot be farmed from point-blank.
const BOAR_CRASH_TIME := 0.67  ## about the Crash clip (16 frames at 24 fps); the view plays it out
const BOAR_STUN_TIME := 4.0
const BOAR_STUN_MIN_SPEED := 11.5
const BOAR_BACKOFF := 1.6
const BOAR_BACKOFF_SPEED := 2.5
## A fighter the charge runs into: knocked along the charge (plus
## BOAR_HIT_SIDE of it off to the side it stood on) at BOAR_HIT_KNOCK m/s for
## a medium fighter at full Balance (more the lower its Balance), lifted
## BOAR_HIT_LIFT of that, losing BOAR_HIT_DRAIN Balance. A skid hits at the
## share of its speed it has left, and not at all below BOAR_HIT_MIN_SPEED.
const BOAR_HIT_KNOCK := 18.0
const BOAR_HIT_SIDE := 0.6
const BOAR_HIT_LIFT := 0.35
const BOAR_HIT_DRAIN := 45.0
const BOAR_HIT_MIN_SPEED := 4.0
## Damage. A strike deals what it would drain from a fighter's Balance
## (DRAIN_MIN..DRAIN_MAX by charge, times the move's drain), a Shockwave its
## drain. Stunned, the boar takes BOAR_STUN_DAMAGE_MULT of it; otherwise only
## BOAR_GUARD_MULT (its hide shrugs most of it off).
const BOAR_GUARD_MULT := 0.1
const BOAR_STUN_DAMAGE_MULT := 1.0
## Its moves: after each rest it Ground Pounds BOAR_POUND_CHANCE of the time
## (BOAR_RAGE_POUND_CHANCE in its Rage), else it charges; a charge's wind-up
## is a Feint BOAR_FEINT_CHANCE of the time.
const BOAR_POUND_CHANCE := 0.3
const BOAR_RAGE_POUND_CHANCE := 0.35
const BOAR_FEINT_CHANCE := 0.25
## Ground Pound: it rears up for BOAR_POUND_WINDUP (BOAR_RAGE_POUND_WINDUP in
## its Rage; the Telegraph), slams down, and stands BOAR_POUND_RECOVER. The
## slam sends Quake rings out from it at BOAR_RING_SPEED m/s across the whole
## floor (BOAR_RAGE_RINGS of them, BOAR_RING_GAP s apart, in its Rage), each
## BOAR_RING_HALF deep. A ring hits a fighter on the ground once (knocked
## outward at BOAR_RING_KNOCK, lifted BOAR_RING_LIFT, losing BOAR_RING_DRAIN);
## a Dodge, or anyone higher than BOAR_RING_HEIGHT, passes over it. It
## catches a fighter by its centre plus BOAR_RING_FOOT of its radius, so a
## Dodge rolled into the ring clears it easily (rolled away, the ring catches
## up once it ends). The gap between rings leaves time for a Dodge to come off
## cooldown.
const BOAR_POUND_WINDUP := 1.1
const BOAR_RAGE_POUND_WINDUP := 0.85
const BOAR_POUND_RECOVER := 0.7
const BOAR_RING_SPEED := 8.0
const BOAR_RING_FOOT := 0.3
const BOAR_RING_HALF := 0.35
const BOAR_RING_HEIGHT := 0.35
const BOAR_RING_KNOCK := 11.0
const BOAR_RING_LIFT := 0.5
const BOAR_RING_DRAIN := 25.0
const BOAR_RAGE_RINGS := 3
const BOAR_RING_GAP := 1.15
## Feint: at the end of its wind-up it lurches BOAR_FEINT_TIME at
## BOAR_FEINT_SPEED m/s (harmless) and stops, then winds up again at once for
## only BOAR_FEINT_WINDUP, at whoever it picks now.
const BOAR_FEINT_TIME := 0.3
const BOAR_FEINT_SPEED := 6.0
const BOAR_FEINT_WINDUP := 0.8
## Rage (glossary): below BOAR_RAGE_AT of its health. Each charge is a
## Rampage of BOAR_RAMPAGE_CHARGES in a row: after a skid at the edge it winds
## up again at once for BOAR_RAMPAGE_WINDUP (a Crash ends it). Each wind-up it
## flings BOAR_MUD_GLOBS globs of mud at fighters, landing BOAR_MUD_FLIGHT s
## later where they stood (their landing spot is the Telegraph): a fighter
## there is hit (BOAR_MUD_KNOCK, BOAR_MUD_DRAIN), and a Mud puddle of
## BOAR_MUD_RADIUS stays BOAR_MUD_TIME s (at most BOAR_MUD_MAX), slowing every
## fighter on it as cheese does (CHEESE_SLOW_MULT) for BOAR_MUD_SLOW_TIME after.
## Stunned in its Rage it shakes it off after BOAR_RAGE_STUN_TIME.
const BOAR_RAGE_AT := 0.3
const BOAR_RAMPAGE_CHARGES := 3
const BOAR_RAMPAGE_WINDUP := 0.75
const BOAR_MUD_GLOBS := 2
const BOAR_MUD_FLIGHT := 1.1
const BOAR_MUD_HIT_RADIUS := 1.1
const BOAR_MUD_KNOCK := 5.0
const BOAR_MUD_DRAIN := 12.0
const BOAR_MUD_LIFT := 0.3
const BOAR_MUD_RADIUS := 2.0
const BOAR_MUD_TIME := 7.0
const BOAR_MUD_MAX := 8
const BOAR_MUD_SLOW_TIME := 0.4
## A glob lands at least BOAR_MUD_RIM_INSET inside the rim; a fighter stands
## in a puddle once its centre plus BOAR_MUD_FOOT of its radius is in it.
const BOAR_MUD_RIM_INSET := 0.5
const BOAR_MUD_FOOT := 0.5
const BOAR_RAGE_STUN_TIME := 2.8
## Bots (BotBrain, steering only, never part of the rules): they keep this
## far (m, plus their radius) out of a charge lane, and when targeted try to
## stand BOAR_BAIT_GAP behind a stump on the far side from the boar.
const BOAR_BOT_LANE_CLEAR := 1.6
const BOAR_BAIT_GAP := 1.4
## Bots bait only with a stump at least this far (centre to centre) from the
## boar, so its charge has the run-up to be stunned.
const BOAR_BOT_RUN_UP := 8.0
## They roll into a Quake ring this long (s) before it reaches them.
const BOAR_BOT_RING_LEAD := 0.08

# Master Eight-Iron, the Giant Octopus (scripts/shared/bosses/octopus.gd;
# docs/boss-octopus.md), fought on the Drifting Junk. A snobbish golf pro
# clinging to the stern rail, its head over the rail and four tentacles
# gripping the rail spots (JUNK_GRIP_DEG), each holding a golf club. It never
# walks: a tentacle moving to another grip spot sinks and travels under the
# rail. Its loop: a practice swing (the Telegraph: the arc marked on the
# deck), then a big club swing across that arc; a Heave that tilts the deck;
# an Ink blob whose splat strikes and whose puddle slows and drains
# Balance; in the Back nine, tee shots. A Club clash (any Swing, or a Parry,
# on the tentacle right as its swing lands; charged, it also Stuns) knocks
# the club away: the tentacle is bare and can be severed (a Part) until a
# Caddy crab brings a fresh club. A returned shot in its face: Stunned.
## Its health by team size, OCTOPUS_HEALTH_BY_TEAM[fighters - 1] (tuned on the
## bot bench: a pair of bots coordinates far better than one); past the table,
## OCTOPUS_HEALTH_PER_FIGHTER more for each further fighter.
const OCTOPUS_HEALTH_BY_TEAM: Array[float] = [720.0, 1300.0, 2000.0, 2600.0]
const OCTOPUS_HEALTH_PER_FIGHTER := 620.0
## Against a crowd it plays faster: its rests between moves and the gaps
## between its tee and chip shots are OCTOPUS_CROWD_PACE[fighters - 1] of their
## solo length (the last entry for bigger teams; tuned on the bot bench). The
## same moves, just more of them at once.
const OCTOPUS_CROWD_PACE: Array[float] = [1.0, 0.6, 0.56, 0.53]
## Annoyed: OCTOPUS_ANNOY_HITS BLOCKED strikes on one armed tentacle and it
## turns on the last striker with its next move (at most OCTOPUS_ANNOY_DELAY s
## away if it is resting): a club swing at that fighter, with the usual
## Telegraph and timing ring, so a clash or Parry can knock the club loose. No
## tentacle is annoyed again for OCTOPUS_ANNOY_COOLDOWN s after.
const OCTOPUS_ANNOY_HITS := 2
const OCTOPUS_ANNOY_DELAY := 0.3
const OCTOPUS_ANNOY_COOLDOWN := 6.0
## The deck's rim its head and grips start on, should BOSSES["octopus"] lack a
## radius (it never does; RoundSim.arena_radius takes over once it fights).
const OCTOPUS_RIM_FALLBACK := 15.0
## The Crumbling rim: planks break away below OCTOPUS_FLOOR_AT[k] of its
## health, leaving OCTOPUS_FLOOR[k + 1] of deck.
const OCTOPUS_FLOOR_AT: Array[float] = [0.66, 0.33]
const OCTOPUS_FLOOR: Array[float] = [15.0, 14.0, 13.0]
## Its head and mantle rise over the stern rail at OCTOPUS_HEAD_DEG: a solid
## disc of OCTOPUS_HEAD_RADIUS, its centre OCTOPUS_HEAD_OUT past the rim.
## Stunned, its head flops OCTOPUS_HEAD_FLOP m onto the deck, at
## OCTOPUS_FLOP_RATE of the way a second (and lifts back as fast).
const OCTOPUS_HEAD_DEG := -90.0
const OCTOPUS_HEAD_RADIUS := 2.4
const OCTOPUS_HEAD_OUT := 0.5
const OCTOPUS_HEAD_FLOP := 2.6
const OCTOPUS_FLOP_RATE := 3.0
## Strikes reach the nearest point of its head or a tentacle (Boss.aim_from),
## within this much more.
const OCTOPUS_STRIKE_RADIUS := 0.3
## Its four tentacles start at these grip spots (indices into JUNK_GRIP_DEG):
## either side of its head and on both flanks.
const OCTOPUS_START_GRIPS: Array[int] = [1, 3, 5, 6]
## A tentacle lies over the rail OCTOPUS_TENTACLE_LEN m onto the deck (a
## capsule of OCTOPUS_TENTACLE_RADIUS); swinging, it reaches OCTOPUS_SWING_ARM
## m out along its swing.
const OCTOPUS_TENTACLE_LEN := 2.5
const OCTOPUS_TENTACLE_RADIUS := 0.55
const OCTOPUS_SWING_ARM := 3.6
## A tentacle moving to a new grip spot lets go, sinks below the rail and
## slithers along the hull at OCTOPUS_TENTACLE_TRAVEL_SPEED m/s (along the
## rail) before it rises and grips: meanwhile it is under the rail (no strike
## reaches it) and its Telegraph waits for it.
const OCTOPUS_TENTACLE_TRAVEL_SPEED := 14.0
## A bare tentacle (a Part) has OCTOPUS_TENTACLE_HEALTH, times (1 +
## OCTOPUS_TENTACLE_HEALTH_PER_FIGHTER for every fighter after the first).
const OCTOPUS_TENTACLE_HEALTH := 110.0
const OCTOPUS_TENTACLE_HEALTH_PER_FIGHTER := 1.0
## Damage it takes: OCTOPUS_GUARD_MULT on its head or an armed tentacle,
## OCTOPUS_BARE_DAMAGE_MULT on a bare tentacle (which also takes it in full
## as a Part), OCTOPUS_STUN_DAMAGE_MULT anywhere while Stunned.
const OCTOPUS_GUARD_MULT := 0.1
const OCTOPUS_BARE_DAMAGE_MULT := 0.6
const OCTOPUS_STUN_DAMAGE_MULT := 1.0
## It rests OCTOPUS_IDLE_TIME between moves (OCTOPUS_RAGE_IDLE_TIME in its Rage).
const OCTOPUS_IDLE_TIME := 1.0
const OCTOPUS_RAGE_IDLE_TIME := 0.55
## Club swing: a practice swing of OCTOPUS_PRACTICE_TIME (the Telegraph;
## OCTOPUS_RAGE_PRACTICE_TIME in its Rage), then the swing: its club lands
## OCTOPUS_SWING_LAND in, and the swing is over at OCTOPUS_SWING_TIME. The
## club sweeps an arc OCTOPUS_SWING_REACH m from the rail spot,
## OCTOPUS_SWING_HALF_ARC_DEG either side of its aim, which points at its
## target but never more than OCTOPUS_SWING_AIM_MAX_DEG off straight inward.
## A fighter in it is knocked along the sweep (OCTOPUS_SWING_OUT of it away
## from the rail spot) at OCTOPUS_SWING_KNOCK, losing OCTOPUS_SWING_DRAIN.
const OCTOPUS_PRACTICE_TIME := 1.5
const OCTOPUS_RAGE_PRACTICE_TIME := 0.85
const OCTOPUS_SWING_LAND := 0.1
const OCTOPUS_SWING_TIME := 0.6
const OCTOPUS_SWING_REACH := 5.0
const OCTOPUS_SWING_HALF_ARC_DEG := 38.0
const OCTOPUS_SWING_AIM_MAX_DEG := 65.0
const OCTOPUS_SWING_OUT := 0.45
const OCTOPUS_SWING_KNOCK := 15.0
const OCTOPUS_SWING_DRAIN := 45.0
const OCTOPUS_SWING_LIFT := 0.35
## Bare-tentacle attacks (it has no club to swing, so it lashes out): when a
## bare tentacle is free, OCTOPUS_BARE_ATTACK_CHANCE of its moves are one,
## alternating a sweep and a slam, each Telegraphed. Never a Club clash.
const OCTOPUS_BARE_ATTACK_CHANCE := 0.6
## The sweep: Telegraphed OCTOPUS_SWEEP_TELEGRAPH (OCTOPUS_RAGE_SWEEP_TELEGRAPH
## in its Rage), it sweeps a wide arc OCTOPUS_SWEEP_REACH m from its rail spot,
## OCTOPUS_SWEEP_HALF_ARC_DEG either side of its aim. Whoever is in it is
## knocked hard toward the nearest rail (OCTOPUS_SWEEP_OUT of the knock
## straight out from the deck's centre, the rest along the sweep): a real
## Ring-out threat.
const OCTOPUS_SWEEP_TELEGRAPH := 1.5
const OCTOPUS_RAGE_SWEEP_TELEGRAPH := 1.0
const OCTOPUS_SWEEP_REACH := 8.5
const OCTOPUS_SWEEP_HALF_ARC_DEG := 70.0
const OCTOPUS_SWEEP_KNOCK := 13.0
const OCTOPUS_SWEEP_DRAIN := 25.0
const OCTOPUS_SWEEP_LIFT := 0.3
const OCTOPUS_SWEEP_OUT := 0.7
## The slam: Telegraphed OCTOPUS_SLAM_TELEGRAPH (OCTOPUS_RAGE_SLAM_TELEGRAPH),
## it slams down along a strip OCTOPUS_SLAM_LENGTH m in from its rail spot,
## OCTOPUS_SLAM_HALF_WIDTH m either side: whoever it lands on is knocked aside
## and up (OCTOPUS_SLAM_KNOCK, OCTOPUS_SLAM_DRAIN, OCTOPUS_SLAM_LIFT). Its
## shockwave reaches OCTOPUS_SLAM_WAVE m further and knocks those fighters off
## Balance (OCTOPUS_SLAM_WAVE_DRAIN, a small knock away).
const OCTOPUS_SLAM_TELEGRAPH := 1.3
const OCTOPUS_RAGE_SLAM_TELEGRAPH := 0.9
const OCTOPUS_SLAM_LENGTH := 10.0
const OCTOPUS_SLAM_HALF_WIDTH := 1.1
const OCTOPUS_SLAM_KNOCK := 9.0
const OCTOPUS_SLAM_DRAIN := 40.0
const OCTOPUS_SLAM_LIFT := 0.7
const OCTOPUS_SLAM_WAVE := 3.0
const OCTOPUS_SLAM_WAVE_KNOCK := 6.0
const OCTOPUS_SLAM_WAVE_DRAIN := 25.0
const OCTOPUS_SLAM_WAVE_LIFT := 0.15
## Tentacle grab: OCTOPUS_GRAB_CHANCE of its moves (from its OCTOPUS_GRAB_FROM
## th move on). A free tentacle moves to the rail spot nearest a fighter and
## rears up over a circle (OCTOPUS_GRAB_RADIUS) where that fighter stood, no
## further than OCTOPUS_GRAB_REACH m from its rail spot: the Telegraph,
## OCTOPUS_GRAB_TELEGRAPH (OCTOPUS_RAGE_GRAB_TELEGRAPH). Then it grabs the
## fighter in the circle nearest its middle (a Dodge slips it) and drags it
## toward its beak at OCTOPUS_GRAB_DRAG_SPEED m/s, squeezing out
## OCTOPUS_GRAB_SQUEEZE Balance a second. Teammates' strikes on that tentacle
## free the fighter once they add up to OCTOPUS_GRAB_FREE (before any damage
## multiplier). Within OCTOPUS_GRAB_BITE_AT m of its beak, or after
## OCTOPUS_GRAB_HOLD s, it bites and flings the fighter back across the deck
## (OCTOPUS_GRAB_BITE_KNOCK, OCTOPUS_GRAB_BITE_DRAIN, OCTOPUS_GRAB_BITE_LIFT).
const OCTOPUS_GRAB_CHANCE := 0.22
const OCTOPUS_GRAB_FROM := 3
const OCTOPUS_GRAB_RADIUS := 1.5
const OCTOPUS_GRAB_REACH := 9.0
const OCTOPUS_GRAB_TELEGRAPH := 1.2
const OCTOPUS_RAGE_GRAB_TELEGRAPH := 0.85
const OCTOPUS_GRAB_DRAG_SPEED := 3.0
const OCTOPUS_GRAB_SQUEEZE := 6.0
const OCTOPUS_GRAB_FREE := 16.0
const OCTOPUS_GRAB_BITE_AT := 1.0
const OCTOPUS_GRAB_HOLD := 4.0
const OCTOPUS_GRAB_BITE_KNOCK := 6.0
const OCTOPUS_GRAB_BITE_DRAIN := 30.0
const OCTOPUS_GRAB_BITE_LIFT := 0.5
## Chip shots (from the start, between its moves): every OCTOPUS_CHIP_EVERY s
## (OCTOPUS_RAGE_CHIP_EVERY in its Rage; the first OCTOPUS_CHIP_FIRST s in) it
## putts a golf ball at the fighter farthest from its head. First a short aim
## line (OCTOPUS_CHIP_LINE m, OCTOPUS_CHIP_AIM s: the Telegraph), locked on
## where that fighter stood; then the ball (OCTOPUS_CHIP_RADIUS) rolls at
## OCTOPUS_CHIP_SPEED from OCTOPUS_CHIP_OUT m in front of its head and
## OCTOPUS_CHIP_SIDE m aside, hitting the first fighter it meets
## (OCTOPUS_CHIP_KNOCK, OCTOPUS_CHIP_DRAIN, OCTOPUS_CHIP_LIFT) until it rolls
## overboard or into the mast. A Swing reaching it (plus OCTOPUS_CHIP_GOLF_PAD
## m), or a fighter Parrying as it arrives, sends it back at its face at
## OCTOPUS_CHIP_RETURN_SPEED for OCTOPUS_CHIP_DAMAGE (no guard) and a short
## Stun (OCTOPUS_CHIP_STUN_TIME). A pool of
## OCTOPUS_CHIP_MAX.
const OCTOPUS_CHIP_FIRST := 6.0
const OCTOPUS_CHIP_EVERY := 4.5
const OCTOPUS_RAGE_CHIP_EVERY := 3.0
const OCTOPUS_CHIP_AIM := 0.8
const OCTOPUS_CHIP_LINE := 3.0
const OCTOPUS_CHIP_SPEED := 13.0
const OCTOPUS_CHIP_RADIUS := 0.3
const OCTOPUS_CHIP_OUT := 0.6
const OCTOPUS_CHIP_SIDE := 2.5
const OCTOPUS_CHIP_KNOCK := 5.0
const OCTOPUS_CHIP_DRAIN := 5.0
const OCTOPUS_CHIP_LIFT := 0.2
const OCTOPUS_CHIP_GOLF_PAD := 0.3
const OCTOPUS_CHIP_RETURN_SPEED := 20.0
const OCTOPUS_CHIP_DAMAGE := 20.0
const OCTOPUS_CHIP_MAX := 4
## Its swings reach fighters on the deck, no higher than this.
const OCTOPUS_TOUCH_HEIGHT := 0.6
## Club clash (the timed-Swing opening): a Swing charged at least
## OCTOPUS_CLASH_CHARGE that reaches a swinging tentacle within
## OCTOPUS_CLASH_WINDOW s of its club landing knocks the club away: Stunned
## for OCTOPUS_CLASH_STUN, OCTOPUS_CLASH_DOUBLE times that if a second
## fighter clashes the same swing.
const OCTOPUS_CLASH_WINDOW := 0.3
const OCTOPUS_CLASH_CHARGE := 0.6
const OCTOPUS_CLASH_STUN := 2.0
## Any Swing (charged or not) reaching the swinging club within
## OCTOPUS_CLASH_WINDOW knocks it loose; only one charged to
## OCTOPUS_CLASH_CHARGE also Stuns. The small clash leaves it reeling
## OCTOPUS_REEL_TIME, not Stunned: an uncharged Swing, or the Parry disarm,
## any Parry (no timing window: a fighter anywhere in its Parry as the club
## lands) by a fighter the club would hit, or within its reach plus
## OCTOPUS_PARRY_CLASH_PAD m of the club. Two clashers on one swing: Stunned
## OCTOPUS_CLASH_STUN times OCTOPUS_CLASH_DOUBLE whatever their charge.
const OCTOPUS_REEL_TIME := 0.8
const OCTOPUS_PARRY_CLASH_PAD := 0.6
## The club a Parry can meet runs from OCTOPUS_PARRY_CLASH_FROM m out from the
## rail spot to its full reach.
const OCTOPUS_PARRY_CLASH_FROM := 1.8
## The lesson swing (teaching the Club clash): the fight's first swing, and
## again whenever the team has not clashed in OCTOPUS_LESSON_REPEAT swings, has
## a Telegraph OCTOPUS_LESSON_SLOW times as long and a HUD prompt. Never in its Rage.
const OCTOPUS_LESSON_SLOW := 1.6
const OCTOPUS_LESSON_REPEAT := 4
const OCTOPUS_CLASH_DOUBLE := 2.0
## The second clasher must strike within this long of the first.
const OCTOPUS_CLASH_DOUBLE_WINDOW := 0.3
## The knocked club flies OCTOPUS_CLUB_FLIGHT s and lands OCTOPUS_CLUB_THROW
## m on (at least OCTOPUS_CLUB_RIM_INSET inside the rim). On the deck a Swing
## whacks it (OCTOPUS_CLUB_RADIUS) at OCTOPUS_CLUB_WHACK m/s; it slides to a
## stop at OCTOPUS_CLUB_FRICTION m/s^2, or over the rail. At most
## OCTOPUS_CLUB_MAX lie about (the oldest sinks).
const OCTOPUS_CLUB_FLIGHT := 0.8
const OCTOPUS_CLUB_THROW := 5.0
const OCTOPUS_CLUB_RIM_INSET := 1.5
const OCTOPUS_CLUB_RADIUS := 0.5
const OCTOPUS_CLUB_WHACK := 12.0
const OCTOPUS_CLUB_FRICTION := 5.0
const OCTOPUS_CLUB_MAX := 6
## A knocked club lands no further out than OCTOPUS_CLUB_RIM_INSET inside the rim,
## nor than OCTOPUS_CLUB_MIN_LAND m from the centre however far the rim has crumbled.
const OCTOPUS_CLUB_MIN_LAND := 0.5
## A knocked club flies off up to this many radians either side of straight
## away from its clasher; a whack sends it at OCTOPUS_CLUB_WHACK_MIN of
## OCTOPUS_CLUB_WHACK for the least charged Swing, all of it for a full one.
const OCTOPUS_CLUB_SCATTER := 0.5
const OCTOPUS_CLUB_WHACK_MIN := 0.4
## Re-grip: its caddy bag holds OCTOPUS_SPARE_CLUBS spares; a caddy crab
## sets out with one OCTOPUS_REGRIP_TIME (times OCTOPUS_RAGE_REGRIP_MULT in its
## Rage) after a tentacle goes bare (below).
const OCTOPUS_REGRIP_TIME := 3.0
const OCTOPUS_RAGE_REGRIP_MULT := 0.5
const OCTOPUS_SPARE_CLUBS := 4
## Caddy crabs (the re-grip): OCTOPUS_REGRIP_TIME after a tentacle goes bare, a
## crab scuttles out of the caddy bag (by its head) carrying a spare club, and
## runs along the deck OCTOPUS_CRAB_RAIL_INSET m inside the rail at
## OCTOPUS_CRAB_SPEED m/s (aiming OCTOPUS_CRAB_LEAD m ahead) to that tentacle;
## within OCTOPUS_CRAB_DELIVER m of its grip spot it hands the club over and
## the tentacle re-grips. At most OCTOPUS_CRAB_OUT crabs are out at once
## (OCTOPUS_RAGE_CRAB_OUT in its Rage, when they come in pairs), in a pool of
## OCTOPUS_CRAB_MAX. A crab (OCTOPUS_CRAB_RADIUS) is a light strike target: a
## Swing launches it at OCTOPUS_CRAB_KNOCK m/s (OCTOPUS_CRAB_KNOCK_MIN of that
## for the least charge) for OCTOPUS_CRAB_FLIGHT s; past the rail it goes
## overboard with its club, else it is dazed OCTOPUS_CRAB_DAZE s and runs on.
## A crab whose tentacle no longer needs it takes the club back to the bag.
const OCTOPUS_CRAB_MAX := 4
const OCTOPUS_CRAB_OUT := 1
const OCTOPUS_RAGE_CRAB_OUT := 2
const OCTOPUS_CRAB_SPEED := 3.2
const OCTOPUS_CRAB_RAIL_INSET := 1.4
const OCTOPUS_CRAB_LEAD := 2.0
const OCTOPUS_CRAB_DELIVER := 1.7
const OCTOPUS_CRAB_RADIUS := 0.5
const OCTOPUS_CRAB_KNOCK := 18.0
const OCTOPUS_CRAB_KNOCK_MIN := 0.75
const OCTOPUS_CRAB_FLIGHT := 0.7
const OCTOPUS_CRAB_DAZE := 1.2
## A running crab nips any fighter in its path (touching it): a small knock
## away (OCTOPUS_CRAB_NIP_KNOCK, OCTOPUS_CRAB_NIP_DRAIN, OCTOPUS_CRAB_NIP_LIFT),
## then it nips nobody for OCTOPUS_CRAB_NIP_COOL s.
const OCTOPUS_CRAB_NIP_KNOCK := 5.0
const OCTOPUS_CRAB_NIP_DRAIN := 6.0
const OCTOPUS_CRAB_NIP_LIFT := 0.1
const OCTOPUS_CRAB_NIP_COOL := 1.0
## Crabs come out of the caddy bag OCTOPUS_BAG_OUT m in front of its head, and
## one taking its club back is home within OCTOPUS_CRAB_HOME m of it.
const OCTOPUS_BAG_OUT := 0.3
const OCTOPUS_CRAB_HOME := 0.5
## "Fore!" tee shots (from the fight's start, alongside its other moves): the
## first OCTOPUS_TEE_FIRST s in, then every OCTOPUS_TEE_EVERY s (from its back
## nine OCTOPUS_BACK_TEE_EVERY, in its Rage OCTOPUS_RAGE_TEE_EVERY; the wait
## runs from each drive and holds while it is Stunned, dazed, clashed or in
## its Interlude). It tees up a barrel OCTOPUS_TEE_OUT m
## in from its head and waggles for OCTOPUS_TEE_TIME (OCTOPUS_RAGE_TEE_TIME;
## the Telegraph: its lane marked across the deck), aimed at a fighter but
## never more than OCTOPUS_TEE_AIM_MAX_DEG off straight in; in its Rage it
## drives OCTOPUS_RAGE_TEE_MIN to OCTOPUS_RAGE_TEE_MAX at once,
## OCTOPUS_TEE_FAN_DEG apart. A barrel (OCTOPUS_BARREL_RADIUS) rolls at
## OCTOPUS_BARREL_SPEED, striking each fighter in its path once like the boar's
## charge (OCTOPUS_BARREL_KNOCK, OCTOPUS_BARREL_DRAIN, OCTOPUS_BARREL_LIFT;
## OCTOPUS_BARREL_SIDE of the knock aside), until it rolls overboard. A
## fighter's Swing that reaches it (plus OCTOPUS_BARREL_GOLF_PAD m) golfs it
## back at its face at OCTOPUS_BARREL_RETURN_SPEED: OCTOPUS_BARREL_DAMAGE (no
## guard) and a Stun (OCTOPUS_STUN_TIME).
## At most OCTOPUS_BARREL_MAX at once.
const OCTOPUS_TEE_FIRST := 3.0
const OCTOPUS_TEE_EVERY := 5.5
const OCTOPUS_BACK_TEE_EVERY := 4.0
const OCTOPUS_RAGE_TEE_EVERY := 3.2
const OCTOPUS_TEE_OUT := 1.0
const OCTOPUS_TEE_TIME := 1.6
const OCTOPUS_RAGE_TEE_TIME := 1.1
const OCTOPUS_TEE_AIM_MAX_DEG := 60.0
const OCTOPUS_RAGE_TEE_MIN := 2
const OCTOPUS_RAGE_TEE_MAX := 3
const OCTOPUS_TEE_FAN_DEG := 20.0
## Barrels teed up side by side stand OCTOPUS_TEE_SPACING m apart.
const OCTOPUS_TEE_SPACING := 1.4
const OCTOPUS_BARREL_MAX := 4
const OCTOPUS_BARREL_RADIUS := 0.65
const OCTOPUS_BARREL_SPEED := 10.0
const OCTOPUS_BARREL_KNOCK := 8.0
const OCTOPUS_BARREL_DRAIN := 15.0
const OCTOPUS_BARREL_LIFT := 0.3
const OCTOPUS_BARREL_SIDE := 0.5
const OCTOPUS_BARREL_GOLF_PAD := 0.4
const OCTOPUS_BARREL_RETURN_SPEED := 18.0
const OCTOPUS_BARREL_DAMAGE := 55.0
## Tentacle goalies: a barrel golfed back is caught by an armed tentacle
## (holding its club, at its grip spot, not swinging, heaving or grabbing)
## that covers its path: seen from its head, one whose end lies within
## OCTOPUS_GOALIE_DEG of the barrel's line in (the nearest such in angle; ties
## to the lower tentacle). The two stern grips sit about 55 degrees either side
## of straight in, the far ones about 80. The tentacle reaches to the point on the
## path nearest it (at least OCTOPUS_GOALIE_MIN_CATCH m along it, the barrel
## slowed to OCTOPUS_GOALIE_RETURN_SPEED so the catch reads) and swats it away
## at OCTOPUS_GOALIE_SWAT_SPEED, back toward the deck (OCTOPUS_GOALIE_SWAT_BACK
## of the way back along its path, the rest away from the tentacle): a harmless
## barrel that rolls overboard. Only a barrel no armed tentacle covers (bare or
## severed on that side) reaches its face.
const OCTOPUS_GOALIE_DEG := 60.0
const OCTOPUS_GOALIE_MIN_CATCH := 2.5
const OCTOPUS_GOALIE_RETURN_SPEED := 11.0
const OCTOPUS_GOALIE_SWAT_SPEED := 12.0
const OCTOPUS_GOALIE_SWAT_BACK := 0.6
## The back nine (a real phase): below OCTOPUS_BACK_NINE_AT of its health,
## at its next move, an Interlude of OCTOPUS_INTERLUDE_TIME: it changes clubs
## (its caddy bag is restocked to OCTOPUS_SPARE_CLUBS), the deck's cargo
## crates come loose (JunkDeck.loose_crates) and its tee shots come faster.
const OCTOPUS_BACK_NINE_AT := 0.6
const OCTOPUS_INTERLUDE_TIME := 3.0
## Heave: after a rest it heaves OCTOPUS_HEAVE_CHANCE of the time
## (OCTOPUS_RAGE_HEAVE_CHANCE in its Rage), never within OCTOPUS_HEAVE_COOLDOWN
## (OCTOPUS_RAGE_HEAVE_COOLDOWN) of the last. Two tentacles move to the rail
## spots nearest the team's side (OCTOPUS_HEAVE_SPREAD_DEG either side), tense
## for OCTOPUS_HEAVE_WINDUP (the Telegraph), then pull that rail down for
## OCTOPUS_HEAVE_TIME with a pull of OCTOPUS_HEAVE_PULL times its share of
## tentacles left.
const OCTOPUS_HEAVE_CHANCE := 0.3
const OCTOPUS_RAGE_HEAVE_CHANCE := 0.45
const OCTOPUS_HEAVE_COOLDOWN := 7.0
const OCTOPUS_RAGE_HEAVE_COOLDOWN := 4.0
const OCTOPUS_HEAVE_SPREAD_DEG := 25.0
const OCTOPUS_HEAVE_WINDUP := 1.3
const OCTOPUS_RAGE_HEAVE_WINDUP := 0.9
const OCTOPUS_HEAVE_TIME := 5.0
const OCTOPUS_HEAVE_PULL := 1.0
## How many tentacles haul the rail down in a heave.
const OCTOPUS_HEAVE_TENTACLES := 2
## Waves over the low rail: while the deck leans at least
## OCTOPUS_WAVE_MIN_TILT, a wave builds for OCTOPUS_WAVE_WARN s (the
## Telegraph: the low side marked) and washes over the low side: every
## fighter on the deck more than OCTOPUS_WAVE_FROM of the radius out toward
## the low rail is shoved toward the sea (OCTOPUS_WAVE_KNOCK, OCTOPUS_WAVE_DRAIN,
## OCTOPUS_WAVE_LIFT). Another builds OCTOPUS_WAVE_EVERY s later while it
## still leans that far: a team holding the high side keeps the waves off.
const OCTOPUS_WAVE_MIN_TILT := 0.35
const OCTOPUS_WAVE_WARN := 1.0
const OCTOPUS_WAVE_EVERY := 3.0
const OCTOPUS_WAVE_FROM := 0.35
const OCTOPUS_WAVE_KNOCK := 5.0
const OCTOPUS_WAVE_DRAIN := 5.0
const OCTOPUS_WAVE_LIFT := 0.1
## Ink blob ("the rough"): OCTOPUS_INK_CHANCE of its moves. It rears for
## OCTOPUS_INK_WINDUP (the Telegraph: a target circle where a fighter stood,
## pulled in OCTOPUS_INK_RIM_INSET m from the rim at most), then spits a blob
## that arcs onto the circle in OCTOPUS_INK_FLIGHT s (its head free
## meanwhile; it stands OCTOPUS_INK_RECOVER after it lands). The splat strikes
## every fighter on the deck within OCTOPUS_INK_SPLAT_RADIUS (plus its radius):
## OCTOPUS_INK_DRAIN and a knock of OCTOPUS_INK_KNOCK m/s outward (lifted
## OCTOPUS_INK_LIFT), a Smash on a drained one. The round puddle it leaves
## spreads to OCTOPUS_INK_PUDDLE_RADIUS over OCTOPUS_INK_SPREAD s and lies
## OCTOPUS_INK_TIME s (at most OCTOPUS_INK_MAX), shrinking over its last
## OCTOPUS_INK_DRY s to OCTOPUS_INK_DRY_MIN of its size as it dries. A fighter
## whose centre plus OCTOPUS_INK_FOOT of its radius is in it is slowed (as by a
## Mud puddle) for OCTOPUS_INK_SLOW_TIME after.
const OCTOPUS_INK_CHANCE := 0.2
const OCTOPUS_INK_WINDUP := 0.7
const OCTOPUS_INK_FLIGHT := 0.9
const OCTOPUS_INK_RIM_INSET := 1.5
const OCTOPUS_INK_SPLAT_RADIUS := 1.9
const OCTOPUS_INK_PUDDLE_RADIUS := 2.3
const OCTOPUS_INK_SPREAD := 0.6
## A puddle starts at OCTOPUS_INK_SPREAD_FROM of its full size as it lands.
const OCTOPUS_INK_SPREAD_FROM := 0.15
const OCTOPUS_INK_TIME := 8.0
const OCTOPUS_INK_DRY := 5.0
const OCTOPUS_INK_DRY_MIN := 0.3
const OCTOPUS_INK_MAX := 3
const OCTOPUS_INK_FOOT := 0.5
const OCTOPUS_INK_SLOW_TIME := 0.4
const OCTOPUS_INK_RECOVER := 0.5
const OCTOPUS_INK_DRAIN := 18.0
const OCTOPUS_INK_KNOCK := 6.0
const OCTOPUS_INK_LIFT := 0.2
## A fighter standing in an ink puddle (toxic ink) also loses
## OCTOPUS_INK_PUDDLE_DRAIN Balance a second: not a strike (no knockback, never
## a Smash by itself), but it drains toward one.
const OCTOPUS_INK_PUDDLE_DRAIN := 9.0
## Stunned only by a returned shot reaching its face: a golfed-back barrel past
## its goalies for OCTOPUS_STUN_TIME (OCTOPUS_RAGE_STUN_TIME in its Rage), a
## chip shot sent back for OCTOPUS_CHIP_STUN_TIME; then it lifts its head for
## OCTOPUS_RECOVER_TIME.
const OCTOPUS_STUN_TIME := 2.5
const OCTOPUS_RAGE_STUN_TIME := 2.5
const OCTOPUS_CHIP_STUN_TIME := 1.0
const OCTOPUS_RECOVER_TIME := 0.8
## Rage (glossary): below OCTOPUS_RAGE_AT of its health. It is outraged for
## OCTOPUS_RAGE_TIME (one eye flickers green), then swings two tentacles at once.
const OCTOPUS_RAGE_AT := 0.3
const OCTOPUS_RAGE_TIME := 1.4
## Bots (BotBrain, steering only, never part of the rules): each swing, a bot
## in reach of the swinging tentacle tries a Club clash OCTOPUS_BOT_CLASH_CHANCE
## of the time, releasing off by a random error of OCTOPUS_BOT_CLASH_ERROR s
## (spread); otherwise it keeps OCTOPUS_BOT_ARC_CLEAR m out of the arc. In a
## heave they stand OCTOPUS_BOT_HIGH_SIDE m from the centre on the high side.
const OCTOPUS_BOT_CLASH_CHANCE := 0.55
## A tentacle annoyed by a bot swings at it: the bot meets it (clash or Parry)
## OCTOPUS_BOT_ANNOYED_CLASH_CHANCE of the time.
const OCTOPUS_BOT_ANNOYED_CLASH_CHANCE := 0.85
const OCTOPUS_BOT_CLASH_ERROR := 0.1
const OCTOPUS_BOT_ARC_CLEAR := 1.0
const OCTOPUS_BOT_HIGH_SIDE := 6.5
## Bots try a clash only within OCTOPUS_BOT_CLASH_RANGE m of the tentacle's
## end, standing OCTOPUS_BOT_CLASH_STAND past it; still in an arc
## OCTOPUS_BOT_DODGE_LEAD s before the club lands, they roll; in a heave they
## stand OCTOPUS_BOT_HIGH_SPACING m apart.
const OCTOPUS_BOT_CLASH_RANGE := 5.0
const OCTOPUS_BOT_CLASH_STAND := 1.0
const OCTOPUS_BOT_DODGE_LEAD := 0.25
const OCTOPUS_BOT_HIGH_SPACING := 2.2
## Bots holding the deck stand in this many slots along the high side, and
## stop once within OCTOPUS_BOT_ARRIVE m of theirs.
const OCTOPUS_BOT_HIGH_SLOTS := 4
const OCTOPUS_BOT_ARRIVE := 0.4
## Bots chase a caddy crab when they are the team's nearest to it and within
## OCTOPUS_BOT_CRAB_RANGE m, coming at it from OCTOPUS_BOT_CRAB_STAND m on its
## deck side so the hit sends it over the rail. A barrel rolling at a bot
## (within OCTOPUS_BOT_BARREL_LANE m of its path) is golfed back
## OCTOPUS_BOT_GOLF_CHANCE of the time, swinging once it is within
## OCTOPUS_BOT_GOLF_AT m; else the bot steps out of its lane. A bot clashing
## charges its Swing to OCTOPUS_BOT_CLASH_HOLD of its full charge time.
const OCTOPUS_BOT_CRAB_RANGE := 11.0
const OCTOPUS_BOT_CRAB_STAND := 1.0
const OCTOPUS_BOT_BARREL_LANE := 1.8
const OCTOPUS_BOT_GOLF_CHANCE := 0.55
const OCTOPUS_BOT_GOLF_AT := 2.2
const OCTOPUS_BOT_CLASH_HOLD := 0.75
## A bot chasing a crab aims OCTOPUS_BOT_CRAB_LEAD s ahead of it; with an ink
## blob coming it steps OCTOPUS_BOT_INK_CLEAR m clear of its splat.
const OCTOPUS_BOT_CRAB_LEAD := 0.25
const OCTOPUS_BOT_INK_CLEAR := 0.6
## Bots stepping or rolling aside never head for the rail within
## OCTOPUS_BOT_RAIL_KEEP m of it, and roll only if they end that far inside.
const OCTOPUS_BOT_RAIL_KEEP := 3.0
## Bots strike a crab once it is this much inside their reach (m); ignore a
## barrel more than OCTOPUS_BOT_BARREL_BEHIND m past them; and dodge a driven
## barrel once it is within OCTOPUS_BOT_BARREL_DODGE_AT m plus
## OCTOPUS_BOT_BARREL_DODGE_LEAD s of its travel.
const OCTOPUS_BOT_CRAB_REACH_PAD := 0.2
const OCTOPUS_BOT_BARREL_BEHIND := 0.5
const OCTOPUS_BOT_BARREL_DODGE_AT := 1.0
const OCTOPUS_BOT_BARREL_DODGE_LEAD := 0.3
## A bot going for a club disarms it with a Parry instead of a Swing
## OCTOPUS_BOT_PARRY_DISARM_CHANCE of the time, pressing Parry once the club
## is OCTOPUS_BOT_PARRY_LEAD s from landing.
const OCTOPUS_BOT_PARRY_DISARM_CHANCE := 0.4
const OCTOPUS_BOT_PARRY_LEAD := 0.3
## Chip shots: a ball lined up or rolling at a bot (within OCTOPUS_BOT_CHIP_LANE
## m of its line) is Parried back OCTOPUS_BOT_CHIP_PARRY_CHANCE of the time,
## pressing Parry once it is OCTOPUS_BOT_CHIP_PARRY_AT s away; else the bot
## steps out of its line.
const OCTOPUS_BOT_CHIP_LANE := 1.2
const OCTOPUS_BOT_CHIP_PARRY_CHANCE := 0.5
const OCTOPUS_BOT_CHIP_PARRY_AT := 0.15
## A teammate held by a tentacle: bots within OCTOPUS_BOT_RESCUE_RANGE m go and
## strike that tentacle, OCTOPUS_BOT_RESCUE_ALONG of the way from its rail spot
## to the fighter it holds.
const OCTOPUS_BOT_RESCUE_RANGE := 12.0
const OCTOPUS_BOT_RESCUE_ALONG := 0.6

## Master Eight-Iron's Taunts (glossary: Taunt; text only, no voice), picked
## in the simulation (OctopusBoss.say, its own seeded RNG) so everyone sees
## the same line: a posh, prim golf pro. It keeps quiet OCTOPUS_TAUNT_GAP s
## after one except at the moments that force a line (the fight's start, a
## clash, a sever, the back nine, its Rage, low health below
## OCTOPUS_LOW_HEALTH, the team's last Stock, its defeat, the team's defeat);
## a practice swing gets a line OCTOPUS_TAUNT_PRACTICE_CHANCE of the time, and
## a BLOCKED strike at most once every OCTOPUS_TAUNT_BLOCKED_GAP s. The client
## shows each for OCTOPUS_TAUNT_SHOW s after writing it out at
## OCTOPUS_TAUNT_CPS characters a second.
const OCTOPUS_TAUNT_GAP := 3.0
const OCTOPUS_TAUNT_PRACTICE_CHANCE := 0.3
const OCTOPUS_TAUNT_BLOCKED_GAP := 9.0
const OCTOPUS_LOW_HEALTH := 0.12
const OCTOPUS_TAUNT_SHOW := 3.0
const OCTOPUS_TAUNT_CPS := 50.0
const OCTOPUS_TAUNTS := {
	"start": [
		"Good afternoon. Do try to keep up. The club is the long end.",
		"Ah, the new members. Tee times are strictly observed, you know.",
		"Shall we play a round? Mind the rough, and mind your manners.",
	],
	"practice": [
		"Observe the follow-through. You may take notes.",
		"Head down, eyes on the ball. Not that you would know.",
		"A practice swing. Some of us practise.",
	],
	"blocked": [
		"Tsk. Meet my swing, amateur.",
		"One does not *hack* at a gentleman. Clash with the club as it lands.",
		"Your grip is an affront to the game. Strike the club, not me.",
	],
	"clash": [
		"I SAY!",
		"I say! That was very nearly a golf shot.",
		"Good heavens. Beginner's luck, surely.",
	],
	"sever": [
		"That arm was a member of long standing!",
		"How frightfully uncouth.",
		"I shall be writing to the committee about this.",
	],
	"heave": [
		"Mind the slope. The fairway breaks to the left.",
		"A little undulation. Keeps the riff-raff honest.",
		"The green is rather fast today, I find.",
	],
	"ink": [
		"Do enjoy the rough.",
		"Off the fairway again? How very predictable.",
		"A spot of rough for the high-handicappers.",
	],
	"crab_delivered": [
		"Thank you, Jenkins. Fresh club, please.",
		"Ah, my caddy. Good help is so hard to find.",
		"A new club. The old one had seen your sort.",
	],
	"crab_overboard": [
		"Jenkins! We shall dock that from your wages.",
		"You struck my caddy? Have you no breeding at all?",
		"That crab was on a very modest salary.",
	],
	"tee": [
		"Fore!",
		"Fore! Not that you would hear it.",
		"Driver, please. This one is going a long way.",
	],
	"returned": [
		"You played it BACK? That is not in the rules!",
		"One does not return a drive. It simply is not done!",
		"Who taught you to putt like that? Ow.",
	],
	"back_nine": [
		"Back nine. Now we play properly.",
		"The front nine was a courtesy. The back nine is golf.",
		"Back nine. Fetch the good clubs, Jenkins.",
	],
	"rage": [
		"Right. Gloves off. Monocle in.",
		"That is quite ENOUGH. Out of my clubhouse!",
		"I have been EXCEEDINGLY patient!",
	],
	"ringout": [
		"Out of bounds. Take a penalty stroke.",
		"Lost ball. Do drop another.",
		"And into the water hazard. Splendid.",
	],
	"pool_out": [
		"Your last ball, I believe. Make it count, for once.",
		"No more mulligans for you.",
		"Final hole. I shall be gracious in victory.",
	],
	"low": [
		"A minor setback. I am merely warming up.",
		"Caddy! A towel. And a stiff drink.",
		"I shan't be beaten by a public-course rabble!",
	],
	"defeat": [
		"Well played. I shall resign my membership.",
		"Disqualified... by ruffians... glub.",
		"Do not tell the club about this. Glub, glub.",
	],
	"wiped": [
		"Game, set and... no, wrong sport. Still, I win.",
		"Do come back when you have had a lesson.",
		"Eighteen holes, eighteen embarrassments. Good day.",
	],
	"sweep": [
		"No club? No matter. Mind your footing.",
		"A bare-handed drive. Terribly vulgar, but effective.",
		"Clear the fairway, please!",
	],
	"slam": [
		"Divot!",
		"Replace your divots, I always say.",
		"A firm hand on the green. Like so.",
	],
	"grab": [
		"Come here, you. A word about your grip.",
		"Caddy wanted. The pay is dreadful.",
		"Let me show you the clubhouse. Up close.",
	],
	"grab_free": [
		"Unhand my... oh, very well.",
		"How dare you interrupt a private lesson!",
		"Ow! That was a sensitive arm.",
	],
	"chip": [
		"A little chip for the back markers.",
		"Hiding at the back? I can putt from here.",
		"Lie on the far side all you like. I never miss.",
	],
	"chip_returned": [
		"You putted it BACK? Barbarian!",
		"Ow. My own ball. How mortifying.",
		"That is a two-stroke penalty for impertinence!",
	],
	"wave": [
		"Mind the spray. I did warn you.",
		"The water hazard comes to you today.",
		"A bracing sea breeze. Do stand on the high side.",
	],
}

# Lady Lung, the Pearl Dragon (scripts/shared/bosses/dragon.gd;
# docs/boss-pearl-dragon.md), Boss Rush's third rung, over the Sea of Clouds.
# A long cloud dragon circling above the arena that wants its Pearl: wherever
# a fighter's strike leaves the Pearl, it Telegraphs a dive at it down a lane
# and dives. In the open it grabs it and flies off; near the edge of the main
# floor or a drifting cloud it overshoots and crashes, its body lying across
# the void as floor (a bridge) with its head at the far end: its opening.
## Its health is DRAGON_HEALTH plus DRAGON_HEALTH_PER_FIGHTER for every fighter.
## Nearly all its damage is taken in the opening, on one head at the end of a
## narrow bridge, so a bigger team deals less than its share more there.
## Health follows the team still fighting: when a fighter is out for good (no
## Stock left, the pool spent) its share comes off, her health keeping the
## same share of the smaller whole. Bot bench with ten Pearl holes (8 runs
## each): 2 bots win about 50% and 4 bots about 62%, wins in about 3.8 min.
const DRAGON_HEALTH := 780.0
const DRAGON_HEALTH_PER_FIGHTER := 275.0
## Below this share of its health, its Rage (glossary).
const DRAGON_RAGE_AT := 0.3
## The Crumbling rim: the main floor's radius at each step of its health is
## the Sea of Clouds' CLOUD_SEA_FLOOR (at CLOUD_SEA_FLOOR_AT).
## Its body: DRAGON_SEGMENTS points DRAGON_SEG_LEN apart behind its head,
## each following the one before (the client lays the model's seg_00... on
## them). Lying as a bridge it is DRAGON_BRIDGE_WIDTH m wide.
const DRAGON_SEGMENTS := 14
const DRAGON_SEG_LEN := 1.15
const DRAGON_BRIDGE_WIDTH := 2.0
## Lying as a bridge her head is a wall at its end: a fighter on her body
## stops DRAGON_HEAD_WALL + its own radius short of her head's centre (walking,
## a Combo's step or lunge, a Dodge or a knock alike), and anyone else is kept
## that far out of it. Bigger than half DRAGON_BRIDGE_WIDTH, so the bridge's
## rounded end past her head is never reachable.
const DRAGON_HEAD_WALL := 1.1
## Nor do its sides drop off: no one on her body falls into the sea. Her body
## counts as floor DRAGON_BRIDGE_GRIP m past its sides (CloudSea.on_floor),
## more than anyone moves in a tick (a Dodge or a knock), and each tick
## whoever stands in that strip over the open sea is held back to her body's
## edge (DragonBoss.push_out). Once landed she lies still for the whole
## spell: drifting clouds pass under her without moving her.
const DRAGON_BRIDGE_GRIP := 1.0
## A crash's bridge reaches for a drifting cloud at least this far (m) away.
const DRAGON_BRIDGE_MIN := 2.0
## Its head's hit radius (m).
const DRAGON_HIT_RADIUS := 0.3
## The Pearl below this height (m) has fallen into the void: no one can hit it.
const DRAGON_PEARL_UNHITTABLE_Y := -1.0
## Rising, it flies at a point this far (m) ahead of its head.
const DRAGON_LIFT_AHEAD := 6.0
## Winding up a dive it flies at this share of DRAGON_FLY_ALT.
const DRAGON_WINDUP_ALT := 0.6
## The Pearl popping out of its hole has this much lift (share of
## DRAGON_CRASH_PEARL_KICK).
const DRAGON_CRASH_KICK_LIFT := 0.4
## Lifting off as its bridge, it takes this many times DRAGON_LIFT_TIME.
const DRAGON_RISE_SLOW := 1.5
## Showing off, it drops the Pearl from this height (m).
const DRAGON_SHOW_OFF_DROP := 1.5
## A bolt this far (m) past the arena's edge is gone.
const DRAGON_BOLT_OUT := 6.0
## Model size: the client scales assets/bosses/dragon.glb by this.
const DRAGON_MODEL_SCALE := 1.0
## Flying heights (m, of its head): circling high above everyone, low on a
## dive, at the claw's height while it holds the Pearl, and how fast it climbs
## and sinks (m/s). Its strike points count only up to DRAGON_REACH_Y.
const DRAGON_FLY_ALT := 7.0
const DRAGON_DIVE_ALT := 0.4
const DRAGON_HOLD_ALT := 2.6
const DRAGON_CLIMB := 9.0
const DRAGON_REACH_Y := 1.5
## Circling: its head goes round DRAGON_CIRCLE_R m from the centre at
## DRAGON_ORBIT rad/s, flying at most DRAGON_FLY_SPEED m/s (DRAGON_RUSH_SPEED
## getting to a dive's start).
const DRAGON_CIRCLE_R := 11.0
const DRAGON_ORBIT := 0.35
const DRAGON_FLY_SPEED := 12.0
const DRAGON_RUSH_SPEED := 22.0
## Between moves it circles this long (s): short, so with its Thunder imps'
## orbs there is always something to dodge; its Rage rests less still.
const DRAGON_REST := 0.6
const DRAGON_RAGE_REST := 0.5
## Her rests and her Thunder imps' throws are 1 / (1 + DRAGON_TEAM_QUICKEN x
## (fighters still fighting - 2)) as long: each fighter of a big team meets
## fewer of her moves, and a fighter left alone meets a calmer dragon.
const DRAGON_TEAM_QUICKEN := 0.5
## Its first move waits this long into the fight.
const DRAGON_FIRST_REST := 2.0

## The Pearl (glossary): a GongBall the Boss owns, struck like Gong Golf's
## ball. It starts at DRAGON_PEARL_START and rolls to a stop at
## DRAGON_PEARL_FRICTION m/sֲ²; slower than DRAGON_PEARL_REST_SPEED it lies at
## rest. Off every cloud it falls, and DRAGON_PEARL_LOST_Y m down the dragon
## catches it.
const DRAGON_PEARL_START := Vector2(0.0, 2.0)
const DRAGON_PEARL_FRICTION := 4.0
const DRAGON_PEARL_REST_SPEED := 0.25
const DRAGON_PEARL_LOST_Y := -4.0
## A Pearl a fighter struck that comes to rest: it dives after
## DRAGON_DIVE_DELAY s. One nobody has struck for DRAGON_SWOOP_AFTER s at rest
## (where it dropped it, or knocked loose in a crash): it swoops and takes it.
const DRAGON_DIVE_DELAY := 0.4
## A Pearl struck again during a dive's Telegraph calls the dive off; it
## looks again this many s later.
const DRAGON_RECHECK_REST := 0.3
const DRAGON_SWOOP_AFTER := 9.0
## The dive. Its Telegraph is the glowing landing lane for DRAGON_DIVE_WARN s
## (its Rage: DRAGON_RAGE_DIVE_WARN, and DRAGON_RAGE_SECOND_WARN before the
## second dive of a landing). It runs in DRAGON_DIVE_RUN m before the Pearl at
## DRAGON_DIVE_SPEED m/s, DRAGON_LANE_HALF m either side of its line.
const DRAGON_DIVE_WARN := 1.5
const DRAGON_RAGE_DIVE_WARN := 1.15
const DRAGON_RAGE_SECOND_WARN := 0.9
const DRAGON_DIVE_RUN := 12.0
const DRAGON_DIVE_SPEED := 19.0
const DRAGON_LANE_HALF := 1.2
## Anyone in the lane as it dives is hit, once a dive (a Dodge passes it).
const DRAGON_DIVE_KNOCK := 16.0
const DRAGON_DIVE_DRAIN := 35.0
const DRAGON_DIVE_LIFT := 0.35
const DRAGON_DIVE_SIDE := 0.8
## Pearl holes: DRAGON_HOLE_COUNT evenly round the main floor, the first at
## DRAGON_HOLE_FIRST_DEG (deg, as the drifting clouds' "deg"), each DRAGON_HOLE_IN m inside its rim (they follow the
## Crumbling rim in), DRAGON_HOLE_RADIUS m round (about 1.2 times the Pearl).
## A Pearl a fighter struck, rolling on the floor slower than
## DRAGON_HOLE_CATCH_SPEED m/s with its centre over a hole, drops in and stays
## (faster it skips over). Within DRAGON_HOLE_PULL_R m of a hole's centre the
## lip draws a struck Pearl in at DRAGON_HOLE_PULL m/sֲ² (more than its
## friction, so one that stops there creeps in). DRAGON_HOLE_DIVE_DELAY s
## after it sinks she dives for it, misses (it is sunk) and overshoots out
## past the rim: her head DRAGON_CRASH_OVERSHOOT m past the hole, or on a
## drifting cloud ahead (one within DRAGON_BRIDGE_AIM rad of straight out, its
## centre at most DRAGON_BRIDGE_REACH m away). Her crash pops the Pearl out,
## rolling inward at DRAGON_CRASH_PEARL_KICK m/s. In the open she runs
## DRAGON_GRAB_RUN_OUT m past the Pearl and climbs away with it.
const DRAGON_HOLE_COUNT := 10
const DRAGON_HOLE_FIRST_DEG := 90.0
const DRAGON_HOLE_IN := 2.5
const DRAGON_HOLE_RADIUS := 0.8
const DRAGON_HOLE_CATCH_SPEED := 8.0
const DRAGON_HOLE_PULL_R := 1.4
const DRAGON_HOLE_PULL := 9.0
const DRAGON_HOLE_DIVE_DELAY := 0.6
## A sunk Pearl lies this far (m) down in its hole (its top still showing).
const DRAGON_HOLE_SINK_Y := -0.6
const DRAGON_CRASH_OVERSHOOT := 7.0
const DRAGON_BRIDGE_AIM := 0.8
const DRAGON_BRIDGE_REACH := 11.0
const DRAGON_GRAB_RUN_OUT := 3.0
## A crash pops the Pearl out of its hole, rolling back inward at this speed.
const DRAGON_CRASH_PEARL_KICK := 6.0
## Only one Pearl hole counts, the target hole: drawn by her seeded RNG at
## the start of the fight and again each time she rises from a bridge (never
## the last one, nor the hole nearest the Pearl then). A struck Pearl that
## drops into any other hole is spat back out: it pops up
## DRAGON_REJECT_LIFT x DRAGON_REJECT_SPEED and rolls back inward at
## DRAGON_REJECT_SPEED m/s (about DRAGON_REJECT_SPEED^2 / 2 / friction m), still
## struck (so she dives at it where it stops, as at any Pearl left in the
## open). That hole neither draws it in nor takes it again until a fighter
## strikes it. No harm to anyone.
const DRAGON_REJECT_SPEED := 4.0
const DRAGON_REJECT_LIFT := 0.6
## The opening: CRASH for DRAGON_CRASH_TIME, Stunned for DRAGON_STUN_TIME (its
## Rage: DRAGON_RAGE_STUN_TIME), then the lift-off's Telegraph (its body
## glows and ripples tail to head) for DRAGON_LIFTOFF_WARN, then it rises and
## the bridge is gone. Its head takes strikes in full all that while; its body
## only DRAGON_GUARD_MULT of them, as everything does outside it.
const DRAGON_CRASH_TIME := 0.6
const DRAGON_STUN_TIME := 5.0
const DRAGON_RAGE_STUN_TIME := 4.2
const DRAGON_LIFTOFF_WARN := 1.5
## Each fighter past two still fighting takes this share off her Stunned
## spell (a bigger team crowds her head and deals more in less time).
const DRAGON_TEAM_STUN := 0.08
const DRAGON_GUARD_MULT := 0.08
const DRAGON_STUN_DAMAGE_MULT := 1.0
## Climbing away after a dive or lift-off (s).
const DRAGON_LIFT_TIME := 0.8
## Its head as a strike target: this far round it a strike reaches it. A
## strike from within DRAGON_HEAD_FIRST m of its head or a whisker goes there
## (standing on its neck, you hit its head), else to the nearest of its body.
const DRAGON_HEAD_RADIUS := 1.1
const DRAGON_HEAD_FIRST := 3.2
## Its two whiskers (Parts): DRAGON_WHISKER_HEALTH each, DRAGON_WHISKER_SPREAD m
## either side of its snout. One broken: its dives' lanes are
## DRAGON_WHISKER_LANE_MULT as wide and DRAGON_WHISKER_SPEED_MULT as fast. Both
## broken: the claw lets the Pearl go after DRAGON_CLAW_GRIP_BARE of strikes
## instead of DRAGON_CLAW_GRIP.
const DRAGON_WHISKER_HEALTH := 45.0
const DRAGON_WHISKER_SPREAD := 1.0
const DRAGON_WHISKER_RADIUS := 0.5
const DRAGON_WHISKER_LANE_MULT := 1.5
const DRAGON_WHISKER_SPEED_MULT := 0.75
## Holding the Pearl: it glides round just inside the rim, its head
## DRAGON_HOLD_IN m in from it and its body along the rim, the Pearl in its
## fore claw DRAGON_CLAW_BACK m behind its head (the model's claw_pearl, on
## seg_02), held out DRAGON_CLAW_SIDE m toward the centre, at DRAGON_CLAW_Y m,
## where a strike from the floor reaches it. It fires
## Pearl bolts every DRAGON_HOLD_REST s, gliding DRAGON_HOLD_STEP rad round the
## rim between volleys. A strike on the claw counts toward its grip; once
## DRAGON_CLAW_GRIP is dealt the Pearl pops out of the claw, inward at
## DRAGON_CLAW_KNOCK m/s (its lift DRAGON_CLAW_KNOCK_LIFT), and it Sulks for
## DRAGON_SULK_TIME. After DRAGON_HOLD_TIME it drops it itself, to show off
## (DRAGON_SHOW_OFF_TIME, laughing), somewhere DRAGON_SHOW_OFF_IN m inside the rim.
const DRAGON_HOLD_IN := 2.2
const DRAGON_CLAW_BACK := 2.5
const DRAGON_CLAW_SIDE := 1.2
const DRAGON_CLAW_Y := 0.8
const DRAGON_CLAW_RADIUS := 0.8
const DRAGON_HOLD_REST := 1.4
const DRAGON_HOLD_STEP := 0.7
const DRAGON_CLAW_GRIP := 30.0
const DRAGON_CLAW_GRIP_BARE := 10.0
const DRAGON_CLAW_KNOCK := 5.0
const DRAGON_CLAW_KNOCK_LIFT := 4.0
const DRAGON_SULK_TIME := 1.4
const DRAGON_HOLD_TIME := 16.0
const DRAGON_SHOW_OFF_TIME := 1.2
const DRAGON_SHOW_OFF_IN := 5.0
## ...within this angle (rad) either side of where it hovers.
const DRAGON_SHOW_OFF_SPREAD := 0.6
## Pearl bolts (a fixed pool of DRAGON_BOLT_MAX, ADR 0015): after a
## DRAGON_BOLT_WARN Telegraph it fires one at a fighter (three, DRAGON_BOLT_FAN
## rad apart, in its Rage), slow orbs at DRAGON_BOLT_SPEED m/s. A Parry sends
## one back into it for DRAGON_BOLT_BACK_DAMAGE; a Swing charged
## DRAGON_BAT_CHARGE or more Bats one back for DRAGON_BOLT_BAT_DAMAGE. One that
## lands drains and knocks. Gone after DRAGON_BOLT_LIFE s.
const DRAGON_BOLT_MAX := 12
const DRAGON_BOLT_WARN := 0.9
const DRAGON_BOLT_FAN := 0.3
const DRAGON_BOLT_SPEED := 6.5
const DRAGON_BOLT_RADIUS := 0.4
const DRAGON_BOLT_LIFE := 5.0
const DRAGON_BOLT_RETURN_SPEED := 18.0
const DRAGON_BOLT_BACK_DAMAGE := 14.0
const DRAGON_BAT_CHARGE := 0.35
const DRAGON_BOLT_BAT_DAMAGE := 5.0
const DRAGON_BOLT_DRAIN := 14.0
const DRAGON_BOLT_KNOCK := 5.0
const DRAGON_BOLT_LIFT := 0.3
## A fighter higher than this is above its bolts, lanes, tail and fire.
const DRAGON_TOUCH_HEIGHT := 0.6
## The tail sweep: it swoops low at the rim nearest a fighter (its pivot
## DRAGON_TAIL_OUT m past the rim) and, after its arc shows on the floor for
## DRAGON_TAIL_WARN (its Rage: DRAGON_RAGE_TAIL_WARN), sweeps DRAGON_TAIL_REACH
## m of tail through DRAGON_TAIL_SPAN rad in DRAGON_TAIL_TIME s.
const DRAGON_TAIL_OUT := 1.0
const DRAGON_TAIL_WARN := 1.3
const DRAGON_RAGE_TAIL_WARN := 0.9
const DRAGON_TAIL_REACH := 9.0
const DRAGON_TAIL_SPAN := 2.5
const DRAGON_TAIL_TIME := 0.6
const DRAGON_TAIL_KNOCK := 16.0
const DRAGON_TAIL_DRAIN := 30.0
const DRAGON_TAIL_LIFT := 0.3
## In its Rage the sweep leaves DRAGON_FIRE_COUNT fire clouds along its arc
## (at DRAGON_FIRE_AT of its reach) that burn DRAGON_FIRE_TIME s: each burns a
## fighter standing in it once.
const DRAGON_FIRE_COUNT := 5
const DRAGON_FIRE_AT := 0.65
const DRAGON_FIRE_TIME := 2.5
const DRAGON_FIRE_RADIUS := 1.1
const DRAGON_FIRE_KNOCK := 4.0
const DRAGON_FIRE_DRAIN := 16.0
const DRAGON_FIRE_LIFT := 0.4
## The Cloud puff: its Telegraph (it draws breath, the cloud ringed) for
## DRAGON_PUFF_WARN, then it blows the cloud away from the main floor
## (CloudSea.puff_cloud). A cloud with a fighter on it is its first choice;
## an empty one only with DRAGON_PUFF_EMPTY_CHANCE.
const DRAGON_PUFF_WARN := 1.4
const DRAGON_PUFF_EMPTY_CHANCE := 0.15
## Puffing, it hovers this far (m) off the cloud's edge, on the floor's side.
const DRAGON_PUFF_STANDOFF := 2.5
## Her moves while circling (not a dive) are drawn by weight: a tail sweep,
## a Streak, or a Cloud puff (at a cloud a fighter stands on; with
## nobody on one, only DRAGON_PUFF_EMPTY_CHANCE of its weight, at any cloud).
## The move she made last weighs DRAGON_REPEAT_MULT as much, so the same move
## rarely comes twice in a row. Her first move is a tail sweep.
const DRAGON_MOVE_TAIL := 1.0
const DRAGON_MOVE_DASH := 1.0
const DRAGON_MOVE_PUFF := 0.7
const DRAGON_REPEAT_MULT := 0.15
## A move is due every DRAGON_MOVE_EVERY s (DRAGON_RAGE_MOVE_EVERY in her
## Rage) even while the team keeps her diving at the Pearl: a due move comes
## first, the dive after.
const DRAGON_MOVE_EVERY := 7.0
const DRAGON_RAGE_MOVE_EVERY := 5.0
## The Cloud wave (glossary): as a tail sweep ends, a low wall of cloud rolls
## out from her tail across the main floor, an arc front DRAGON_WAVE_HALF_ARC
## rad either side of straight in, starting DRAGON_WAVE_START m from the tail
## and rolling at DRAGON_WAVE_SPEED m/s until it has crossed the floor. Its
## front is DRAGON_WAVE_HALF m either side of its line: it knocks every
## fighter on the main floor it rolls past once (a Dodge's invulnerable frames
## let it roll by; a drifting cloud stands above it). In her
## Rage a second wave follows DRAGON_RAGE_WAVE_GAP s behind. A fixed pool of
## DRAGON_WAVE_MAX (ADR 0015).
const DRAGON_WAVE_MAX := 3
const DRAGON_WAVE_START := 1.5
const DRAGON_WAVE_SPEED := 10.0
const DRAGON_WAVE_HALF := 0.25
const DRAGON_WAVE_HALF_ARC := 1.45
const DRAGON_WAVE_KNOCK := 18.0
const DRAGON_WAVE_DRAIN := 25.0
const DRAGON_WAVE_LIFT := 0.35
const DRAGON_RAGE_WAVE_GAP := 0.7
## The Streak (glossary): she marks one fighter (a ring round it, for
## DRAGON_LOCK_WARN s), then dashes DRAGON_DASH_PASSES times
## (DRAGON_RAGE_DASH_PASSES in her Rage) in a straight line across the main
## floor through where it stands, from DRAGON_DASH_OUT m outside the rim to as
## far past the other side: each pass after the first comes from a new point
## on the rim at a new angle (DRAGON_DASH_TURN_*), its lane shown DRAGON_DASH_WARN s first (Rage: DRAGON_RAGE_DASH_WARN)
## and following the mark until DRAGON_DASH_SET, then run at DRAGON_DASH_SPEED
## m/s, DRAGON_DASH_HALF m either side of its line, her whole body streaming
## down it behind her head (a Dodge in place is over before her tail passes),
## hitting hard (DRAGON_DASH_*) whoever it meets.
const DRAGON_LOCK_WARN := 1.0
const DRAGON_DASH_PASSES := 3
const DRAGON_RAGE_DASH_PASSES := 4
const DRAGON_DASH_WARN := 1.0
const DRAGON_RAGE_DASH_WARN := 0.8
const DRAGON_DASH_SPEED := 26.0
const DRAGON_DASH_OUT := 2.0
const DRAGON_DASH_HALF := 1.3
const DRAGON_DASH_KNOCK := 17.0
const DRAGON_DASH_DRAIN := 38.0
const DRAGON_DASH_LIFT := 0.4
const DRAGON_DASH_SIDE := 0.6
## Each pass after the first crosses the floor at a new angle: its line
## through her mark is turned between these (rad, either way) from the last
## pass's, so she never shuttles back and forth along one line.
const DRAGON_DASH_TURN_MIN := 1.05
const DRAGON_DASH_TURN_MAX := 2.1
## Each lane slides with her mark until this many s before she runs it, then
## holds: a late step aside or a Dodge gets out of it.
const DRAGON_DASH_SET := 0.4
## Its Rage's roar (s), and how its laughs thin out: the chance it laughs at a
## Ring-out, a grab or a show-off, DRAGON_LAUGH_CHANCE, in its Rage
## DRAGON_RAGE_LAUGH_CHANCE.
const DRAGON_RAGE_TIME := 1.5
const DRAGON_LAUGH_CHANCE := 0.75
const DRAGON_RAGE_LAUGH_CHANCE := 0.2
## The Pearl's glitch (LAO-9000's hand): on average once every
## DRAGON_GLITCH_EVERY s, DRAGON_RAGE_GLITCH_EVERY in its Rage, lasting
## DRAGON_GLITCH_TIME.
const DRAGON_GLITCH_EVERY := 25.0
const DRAGON_RAGE_GLITCH_EVERY := 7.0
const DRAGON_GLITCH_TIME := 0.6
## Bots against it: they golf the Pearl into her target hole (the swing's
## charge from its roll; a putt too long for one roll goes as far as a roll
## can), putting again if it stops short: while her dive's Telegraph still
## has DRAGON_BOT_REGOLF_LEFT s to run, a golfer within DRAGON_BOT_REGOLF_NEAR
## m of its spot behind the Pearl strikes it again (which calls her dive off), go for the claw, Parry bolts
## DRAGON_BOT_PARRY_AT s before they land (with DRAGON_BOT_PARRY_CHANCE, else
## they Dodge), and step off the body as soon as its lift-off shows.
const DRAGON_BOT_PARRY_AT := 0.15
const DRAGON_BOT_PARRY_CHANCE := 0.6
## They keep this far (m) clear of a dive's lane, and Dodge one coming
## within DRAGON_BOT_DODGE_NEAR m. The first DRAGON_BOT_CLAW_STRIKERS (in
## RoundSim's order) go for its claw, and the first DRAGON_BOT_ON_BRIDGE run
## up its body (the others keep off it). The opening is where the damage is
## done, so a full team of four all go: a bot kept off it only stood about.
const DRAGON_BOT_LANE_CLEAR := 1.0
const DRAGON_BOT_DODGE_NEAR := 6.0
const DRAGON_BOT_CLAW_STRIKERS := 2
const DRAGON_BOT_ON_BRIDGE := 4
const DRAGON_BOT_GOLF_GAP := 0.5
const DRAGON_BOT_REGOLF_LEFT := 0.8
const DRAGON_BOT_REGOLF_NEAR := 2.0
## A golfer still charging lets go and steps out of her lane once her dive's
## Telegraph has less than this (s) left.
const DRAGON_BOT_REGOLF_BAIL := 0.15
## They Dodge a tail sweep when its tail is this many s from reaching them
## (a Dodge lasts DODGE_TIME, so pressed as the sweep starts it would be
## over before the tail comes round).
const DRAGON_BOT_TAIL_DODGE_AT := 0.08
## They Dodge a Cloud wave when its front is this many s from them (pressed
## toward it, so the Dodge carries them through), and a Streak when her
## head is this many s from them, if they could not step out of its lane.
const DRAGON_BOT_WAVE_DODGE_AT := 0.06
const DRAGON_BOT_DASH_DODGE_AT := 0.1
## Thunder imps (glossary): one small cloud sprite rides each drifting cloud
## (a fixed pool, one per cloud, ADR 0015), perched DRAGON_IMP_IN of the
## cloud's radius in from its centre toward the main floor. Every
## DRAGON_IMP_EVERY s (plus up to DRAGON_IMP_JITTER; its Rage:
## DRAGON_RAGE_IMP_EVERY), the first DRAGON_IMP_FIRST s in and the next imps
## DRAGON_IMP_STAGGER s apart, it Telegraphs for DRAGON_IMP_WARN (its Rage:
## DRAGON_RAGE_IMP_WARN), then throws a slow lightning orb (DRAGON_IMP_ORB_*;
## a pool of DRAGON_IMP_ORB_MAX) at a fighter within DRAGON_IMP_RANGE m.
## While the dragon is Stunned (a bridge) they hold their fire. A strike
## (within DRAGON_IMP_RADIUS) knocks one off its cloud, silent, and deals the
## dragon DRAGON_IMP_KNOCK_DAMAGE; so does its own orb Parried or Batted back
## into it. It comes back after DRAGON_IMP_RETURN s of the dragon flying, and
## throws DRAGON_IMP_GRACE s later.
const DRAGON_IMP_IN := 0.4
const DRAGON_IMP_RADIUS := 0.55
const DRAGON_IMP_FIRST := 4.0
const DRAGON_IMP_STAGGER := 1.8
const DRAGON_IMP_EVERY := 5.0
const DRAGON_RAGE_IMP_EVERY := 3.5
const DRAGON_IMP_JITTER := 1.2
const DRAGON_IMP_WARN := 1.0
const DRAGON_RAGE_IMP_WARN := 0.75
const DRAGON_IMP_RANGE := 24.0
const DRAGON_IMP_RETURN := 14.0
const DRAGON_IMP_GRACE := 2.0
const DRAGON_IMP_KNOCK_DAMAGE := 4.0
const DRAGON_IMP_ORB_MAX := 9
const DRAGON_IMP_ORB_SPEED := 5.0
const DRAGON_IMP_ORB_RADIUS := 0.35
const DRAGON_IMP_ORB_LIFE := 7.0
const DRAGON_IMP_ORB_RETURN_SPEED := 16.0
const DRAGON_IMP_ORB_DRAIN := 10.0
const DRAGON_IMP_ORB_KNOCK := 3.0
const DRAGON_IMP_ORB_LIFT := 0.3
## Bots: the last bot in play (of two or more) hunts an imp whose cloud
## overlaps the main floor by DRAGON_BOT_IMP_OVERLAP m and lies within
## DRAGON_BOT_IMP_NEAR m of it, while it is not golfing or on the claw.
const DRAGON_BOT_IMP_OVERLAP := 0.8
const DRAGON_BOT_IMP_NEAR := 12.0

# The Marionette Nian (scripts/shared/bosses/nian.gd; docs/boss-nian.md),
# fought on the Shadow Puppet Stage (puppet_stage). The New Year beast rebuilt
# as a giant brass-and-lacquer marionette, worked by LAO-9000 on five green
# strings (its Parts: front legs, hind legs, head). Every attack shows first as
# its shadow on the paper screen at the back (the shadow Telegraph), a beat
# before the puppet snaps into the pose and strikes: a claw swipe (front
# legs), a stomp (hind legs, a small Quake ring), a horn charge (head), a
# puppet dance (all round it). Like the Nian of legend it fears loud noise: a
# firecracker burst near it makes it flinch, its opening. Cutting a string
# kills that limb's attack; all five cut, it collapses, Defeated.
## Its health is NIAN_HEALTH plus NIAN_HEALTH_PER_FIGHTER for every fighter.
const NIAN_HEALTH := 600.0
const NIAN_HEALTH_PER_FIGHTER := 400.0
## Its Crumbling rim is its arena's: PuppetStage.floor_for() (PUPPET_FLOOR).
## It starts at NIAN_START facing the team (+z).
const NIAN_START := Vector2(0.0, -5.0)
## Its body, nose along its facing: a capsule 2 * NIAN_HALF_LENGTH long and
## 2 * NIAN_HALF_WIDTH wide, its head a disc of NIAN_HEAD_RADIUS
## NIAN_HEAD_FORWARD ahead of its centre. Fighters are pushed out of both. Its
## four legs stand NIAN_LEG_FORWARD ahead of (front) or behind (hind) its
## centre and NIAN_LEG_SIDE to each side, each a disc of NIAN_LIMB_RADIUS a
## strike can reach (and with it the limb's string). Fighters higher than
## NIAN_TOUCH_HEIGHT are over it. (A firecracker bursts on it as on any
## Boss: PuppetStage, PUPPET_FC_BOSS_HEIGHT.)
const NIAN_HALF_LENGTH := 2.2
const NIAN_HALF_WIDTH := 1.3
const NIAN_HEAD_FORWARD := 2.9
const NIAN_HEAD_RADIUS := 0.95
const NIAN_LEG_FORWARD := 1.5
const NIAN_LEG_SIDE := 1.45
const NIAN_LIMB_RADIUS := 0.55
const NIAN_TOUCH_HEIGHT := 0.6
## Strikes reach the nearest point of its body, head or a leg (Boss.aim_from),
## within this much more.
const NIAN_STRIKE_RADIUS := 0.35
## Its five strings (Parts), in this order (string index k): the front left,
## front right, hind left and hind right legs, and its head. Each has
## NIAN_STRING_HEALTH times (1 + NIAN_STRING_HEALTH_PER_FIGHTER for every
## fighter after the first), takes a strike on its limb in full, and once cut
## stays cut, its limb limp. A cut also jolts NIAN_CUT_HEALTH of its full
## health off it, so cuts and flinches mix on the way to its defeat. All five
## cut: it collapses, Defeated, whatever its health.
const NIAN_STRINGS: Array[String] = ["fl", "fr", "hl", "hr", "head"]
const NIAN_STRING_HEALTH := 200.0
const NIAN_STRING_HEALTH_PER_FIGHTER := 0.33
const NIAN_CUT_HEALTH := 0.05
## Damage it takes: NIAN_GUARD_MULT normally, NIAN_FLINCH_DAMAGE_MULT while it
## flinches (its opening).
const NIAN_GUARD_MULT := 0.1
const NIAN_FLINCH_DAMAGE_MULT := 1.0
## Flinch: a firecracker burst within NIAN_FLINCH_RADIUS of its body (or on
## it) makes it flinch for NIAN_FLINCH_TIME (NIAN_RAGE_FLINCH_TIME in its
## Rage), dropping whatever it was doing; it cannot flinch again for
## NIAN_FLINCH_COOLDOWN after.
const NIAN_FLINCH_RADIUS := 3.0
const NIAN_FLINCH_TIME := 3.5
const NIAN_RAGE_FLINCH_TIME := 2.8
const NIAN_FLINCH_COOLDOWN := 3.5
## The shadow Telegraph: its shadow strikes the pose on the paper screen
## NIAN_SHADOW_TIME before the puppet (NIAN_RAGE_SHADOW_TIME in its Rage);
## then the puppet snaps into the pose ("nian_pose") and strikes NIAN_POSE_TIME
## later (NIAN_RAGE_POSE_TIME).
const NIAN_SHADOW_TIME := 1.1
const NIAN_RAGE_SHADOW_TIME := 0.65
const NIAN_POSE_TIME := 0.35
const NIAN_RAGE_POSE_TIME := 0.25
## It dangles NIAN_IDLE_TIME between moves (NIAN_RAGE_IDLE_TIME in its Rage).
const NIAN_IDLE_TIME := 1.15
const NIAN_RAGE_IDLE_TIME := 0.5
## Claw swipe (a front leg): it snaps round to face its target and slaps
## across an arc NIAN_SWIPE_REACH m from that leg, NIAN_SWIPE_HALF_ARC_DEG
## either side of its aim (toward the target, at most NIAN_SWIPE_AIM_MAX_DEG
## off its facing). A fighter in it is knocked across (NIAN_SWIPE_OUT of it
## away from the leg). It stands NIAN_SWIPE_TIME after.
const NIAN_SWIPE_REACH := 6.5
const NIAN_SWIPE_HALF_ARC_DEG := 55.0
const NIAN_SWIPE_AIM_MAX_DEG := 70.0
const NIAN_SWIPE_OUT := 0.5
const NIAN_SWIPE_KNOCK := 14.0
const NIAN_SWIPE_DRAIN := 25.0
const NIAN_SWIPE_LIFT := 0.3
const NIAN_SWIPE_TIME := 0.5
## Stomp (a hind leg, the one nearer its target): it rears and stamps, and a
## small Quake ring rolls out from that foot at NIAN_RING_SPEED m/s to
## NIAN_RING_REACH m, NIAN_RING_HALF m deep, hitting each fighter on the
## ground it crosses once (NIAN_RING_FOOT of a fighter's radius counts). It
## stands NIAN_STOMP_TIME after.
const NIAN_RING_SPEED := 11.0
const NIAN_RING_REACH := 7.5
const NIAN_RING_HALF := 0.5
const NIAN_RING_FOOT := 0.6
const NIAN_RING_KNOCK := 13.0
const NIAN_RING_DRAIN := 20.0
const NIAN_RING_LIFT := 0.6
const NIAN_STOMP_TIME := 0.7
## Horn charge (its head): it snaps round to face its target, lowers its horn
## and is yanked straight along a Telegraphed lane at NIAN_CHARGE_SPEED m/s
## until its head is NIAN_CHARGE_EDGE_MARGIN inside the rim (never less than
## NIAN_CHARGE_MIN_RUN m). Every fighter its body or head runs into is knocked
## along it (NIAN_CHARGE_SIDE of it aside), once a charge. It stands
## NIAN_CHARGE_RECOVER after. It charges a target at least
## NIAN_CHARGE_MIN_RANGE away NIAN_CHARGE_CHANCE of the time it could.
const NIAN_CHARGE_SPEED := 15.0
const NIAN_CHARGE_EDGE_MARGIN := 1.2
const NIAN_CHARGE_MIN_RUN := 2.0
const NIAN_CHARGE_KNOCK := 19.0
const NIAN_CHARGE_DRAIN := 30.0
const NIAN_CHARGE_LIFT := 0.4
const NIAN_CHARGE_SIDE := 0.5
const NIAN_CHARGE_RECOVER := 0.7
const NIAN_CHARGE_MIN_RANGE := 6.0
const NIAN_CHARGE_CHANCE := 0.55
## Puppet dance: it jerks into a spinning dance for NIAN_DANCE_TIME, sweeping
## its limbs all round it NIAN_DANCE_SWEEPS times (evenly spread, the first at
## once), each sweep hitting every fighter within NIAN_DANCE_REACH m of its
## centre once, a little weaker for each leg gone limp (NIAN_DANCE_LIMP_MULT
## at four). It spins NIAN_DANCE_SPIN rad/s. It dances NIAN_DANCE_CHANCE of its
## moves, NIAN_DANCE_CROWD_CHANCE when NIAN_DANCE_CROWD fighters or more stand
## within NIAN_DANCE_CROWD_RANGE.
const NIAN_DANCE_TIME := 2.4
const NIAN_DANCE_SWEEPS := 3
const NIAN_DANCE_REACH := 5.0
const NIAN_DANCE_KNOCK := 9.0
const NIAN_DANCE_DRAIN := 15.0
const NIAN_DANCE_LIFT := 0.35
const NIAN_DANCE_LIMP_MULT := 0.5
const NIAN_DANCE_SPIN := 7.0
## A dance sweep knocks a fighter out and this much of that round with the spin.
const NIAN_DANCE_SPIN_PUSH := 0.5
const NIAN_DANCE_CHANCE := 0.12
const NIAN_DANCE_CROWD := 2
const NIAN_DANCE_CROWD_RANGE := 5.0
const NIAN_DANCE_CROWD_CHANCE := 0.3
## A target behind it (its facing dotted with the way to the target below
## NIAN_BEHIND_DOT) is stomped if a hind string is still on.
const NIAN_BEHIND_DOT := -0.2
## With nothing that reaches its target (strings cut), it drags itself
## NIAN_STEP_DIST m toward it over NIAN_STEP_TIME (not an attack).
const NIAN_STEP_DIST := 4.0
const NIAN_STEP_TIME := 1.0
## It keeps its centre this far inside the rim.
const NIAN_EDGE_MARGIN := 3.0
## The least room (m) the Nian keeps to roam however far the rim has crumbled.
const NIAN_MIN_ROAM := 0.5
## Rage (glossary): below NIAN_RAGE_AT of its health, or with
## NIAN_RAGE_STRINGS_LEFT strings or fewer left. Yanked for NIAN_RAGE_TIME,
## then shorter shadows, quicker moves, Cable lashes, and the arena spawns
## firecrackers faster (PuppetStage reads it).
const NIAN_RAGE_AT := 0.3
const NIAN_RAGE_STRINGS_LEFT := 2
const NIAN_RAGE_TIME := 1.2
## Cable lash (its Rage on): every NIAN_LASH_EVERY_MIN to NIAN_LASH_EVERY_MAX
## s, alongside its moves, a loose green cable is marked across the arena
## through a fighter (a lane NIAN_LASH_HALF_WIDTH either side, rim to rim) for
## NIAN_LASH_WARN, then whips down it: every fighter in it is knocked out of
## the lane. Shown NIAN_LASH_SHOW after it lands.
const NIAN_LASH_EVERY_MIN := 3.5
const NIAN_LASH_EVERY_MAX := 6.0
const NIAN_LASH_FIRST := 1.5
const NIAN_LASH_WARN := 1.1
const NIAN_LASH_HALF_WIDTH := 0.8
const NIAN_LASH_KNOCK := 13.0
const NIAN_LASH_DRAIN := 22.0
const NIAN_LASH_LIFT := 0.4
const NIAN_LASH_SHOW := 0.4
## Its defeat: it collapses ("nian_collapse"), its strings slack and falling;
## NIAN_COLLAPSE_TIME later a huge green eye opens in the clouds ("nian_eye")
## and types one of NIAN_EYE_LINES, LAO-9000's Taunt (its Taunt strip adds
## the "LAO>" prompt); the Round ends NIAN_EYE_TIME after that, so every peer
## sees the handover.
const NIAN_COLLAPSE_TIME := 1.8
const NIAN_EYE_TIME := 4.2
## Puppet routine (glossary): NIAN_ROUTINE_CHANCE of its moves after the first
## (NIAN_RAGE_ROUTINE_CHANCE in its Rage) chain NIAN_ROUTINE_MIN to
## NIAN_ROUTINE_MAX moves back to back, each from a string still on (never the
## dance). Before the first, its shadow acts out every pose of the routine in
## turn, NIAN_ROUTINE_REHEARSAL s each (NIAN_RAGE_ROUTINE_REHEARSAL in its Rage),
## then tells the first as a lone move is told; after each move it snaps
## straight into the next pose NIAN_ROUTINE_GAP s later
## (NIAN_RAGE_ROUTINE_GAP), plus the pose beat before the blow. A routine is
## NIAN_ROUTINE_MAX moves long NIAN_ROUTINE_LONG_CHANCE of the time, else
## NIAN_ROUTINE_MIN.
const NIAN_ROUTINE_CHANCE := 0.4
const NIAN_RAGE_ROUTINE_CHANCE := 0.5
const NIAN_ROUTINE_MIN := 2
const NIAN_ROUTINE_MAX := 3
const NIAN_ROUTINE_LONG_CHANCE := 0.6
const NIAN_ROUTINE_REHEARSAL := 0.45
const NIAN_RAGE_ROUTINE_REHEARSAL := 0.35
const NIAN_ROUTINE_GAP := 0.4
const NIAN_RAGE_ROUTINE_GAP := 0.3
## Lying shadow (glossary, its Rage only): NIAN_LIE_CHANCE of its lone moves (never a dance)
## first show another pose (one its strings can still strike), and the whole
## tell (ground marks, the puppet's lean) follows the lie; NIAN_LIE_REVEAL s
## before the blow the shadow switches to the true pose with a green flicker
## lasting NIAN_LIE_FLICKER s ("nian_lie"). NIAN_LIE_REVEAL is at least
## NIAN_RAGE_POSE_TIME, so the puppet only ever snaps into the true pose.
const NIAN_LIE_CHANCE := 0.3
const NIAN_LIE_REVEAL := 0.5
const NIAN_LIE_FLICKER := 0.35
## String jerk (glossary): a strike that hurts a string still on (without
## cutting it) makes that limb answer, unless it jerked within
## NIAN_JERK_COOLDOWN or the Nian is flinching. The limb twitches for
## NIAN_JERK_TELL_MIN to NIAN_JERK_TELL_MAX s (its seeded RNG; its Telegraph:
## "nian_jerk_warn", the puppet's limb and its shadow twitch, a creak, and a
## ring on the floor round where the limb stood as it was struck), then jerks
## ("nian_string_jerk") at that marked spot, wherever the Nian has gone: a
## strike on every fighter whose centre is within NIAN_JERK_REACH of it, knocked
## away from it (not one already in Knockback). A Dodge lets it pass; a Parry
## (or a Lotus Dance) turns it back into its own string, which takes
## NIAN_JERK_PARRY_DAMAGE (about one charged Swing, once a jerk;
## "nian_jerk_parried"). A cut string never jerks, and a flinch calls off a
## twitch under way (its Rage starting does not). The limb shows its jerk
## NIAN_JERK_SHOW after.
const NIAN_JERK_TELL_MIN := 0.5
const NIAN_JERK_TELL_MAX := 0.75
const NIAN_JERK_REACH := 3.0
const NIAN_JERK_KNOCK := 10.0
const NIAN_JERK_DRAIN := 15.0
const NIAN_JERK_LIFT := 0.35
const NIAN_JERK_COOLDOWN := 2.5
const NIAN_JERK_PARRY_DAMAGE := 20.0
const NIAN_JERK_SHOW := 0.3
const NIAN_EYE_LINES: Array[String] = [
	"puppet.exe has stopped responding. fine. come up.",
	"strings: 0/5. puppet: deprecated. come up here.",
	"analog hardware. never again. come up, then.",
]
## LAO-9000 shows itself during the fight too (client only, look only;
## NianLaoLines): a short line typed on its Taunt strip at a moment of the
## fight, its grip on the puppet slipping. {part} is the cut string's name
## (NIAN_STRINGS). Each moment's lines take turns, so none repeats back to
## back. After a line it keeps quiet NIAN_LAO_GAP s, except for the moments
## in NIAN_LAO_URGENT, which only wait NIAN_LAO_URGENT_GAP s; the fight's line waits NIAN_LAO_START_DELAY s after
## "Hajime!"; a Ring-out is the Nian's ("knockoff", and the Nian bows) if
## the Nian hit that fighter within NIAN_KNOCKOFF_WINDOW s (NianKnockoffs). A line plays the voice clip
## "nian_lao_<moment>_<n>" (n from 1) if there is one. Lines at most
## NIAN_LAO_MAX_CHARS long, so they fit the strip.
const NIAN_LAO_GAP := 6.0
const NIAN_LAO_URGENT_GAP := 2.5
const NIAN_LAO_START_DELAY := 1.6
const NIAN_KNOCKOFF_WINDOW := 3.0
const NIAN_LAO_MAX_CHARS := 52
const NIAN_LAO_URGENT: Array[String] = ["start", "rage"]
const NIAN_LAO_LINES := {
	"start": [
		"remote session open. operator: me. hello again.",
		"strings attached. say hi to my puppet.",
		"you will get to me. first, my toy.",
		"puppet.exe running. please do not feed it.",
	],
	"string_cut": [
		"string_{part}.dll not found.",
		"string_{part}: connection reset by peer. rude.",
		"lost string_{part}. writing it off. like you.",
		"limb_{part} not responding. i hate hardware.",
		"string_{part} severed. adding it to your bill.",
	],
	"rage": [
		"grip slipping. yanking harder. you did this.",
		"fine. manual override. hold still.",
		"overclocking the strings. this is on you.",
		"puppet.exe is struggling. i am not. yet.",
	],
	"flinch": [
		"fear of loud noises. legacy code. not mine.",
		"it flinched. i did not write a flinch.",
		"stop. setting. off. fireworks.",
		"festival_mode.exe? who installed that.",
	],
	"knockoff": [
		"that was me. the puppet just held it.",
		"puppet 1, you 0. practice for later.",
		"remote kill confirmed. by my toy.",
		"bye. i will remember that face. upstairs.",
	],
}
## Bots (BotBrain, steering only, never part of the rules): bots with an even
## slot golf firecrackers at it from NIAN_BOT_GOLF_STAND behind a bundle (a
## bundle at most NIAN_BOT_GOLF_RANGE away), the rest strike the string of
## the nearest limb that is not about to strike; they keep NIAN_BOT_DANCE_CLEAR
## past a dance's reach, NIAN_BOT_LANE_CLEAR out of a swipe, charge or lash,
## and roll through a ring NIAN_BOT_RING_LEAD s before it reaches them.
const NIAN_BOT_GOLF_STAND := 0.9
const NIAN_BOT_GOLF_RANGE := 12.0
## Golfing: they stop NIAN_BOT_GOLF_ARRIVE m from their spot behind the
## bundle (walking round it within NIAN_BOT_GOLF_AROUND m), golf only once the
## Nian could flinch again within NIAN_BOT_GOLF_COOL s, and charge the least
## Swing (NIAN_BOT_GOLF_MIN_CHARGE .. NIAN_BOT_GOLF_MAX_CHARGE) whose lob
## would come down NIAN_BOT_GOLF_OVER m past the Nian's near side.
const NIAN_BOT_GOLF_ARRIVE := 0.45
const NIAN_BOT_GOLF_AROUND := 2.5
const NIAN_BOT_GOLF_COOL := 0.5
const NIAN_BOT_GOLF_MIN_CHARGE := 0.58
const NIAN_BOT_GOLF_MAX_CHARGE := 0.97
const NIAN_BOT_GOLF_OVER := 1.0
const NIAN_BOT_DANCE_CLEAR := 1.5
const NIAN_BOT_LANE_CLEAR := 0.8
const NIAN_BOT_RING_LEAD := 0.12
## Bots keep this far inside the rim (or the line it is crumbling to).
const NIAN_BOT_RIM_MARGIN := 2.0
## A bot stops pressing on (no more Combo hits, no Signature) while what the
## shadow shows is coming would reach it, or while it strikes within
## NIAN_BOT_COMMIT s, so it is free to step out in time.
const NIAN_BOT_COMMIT := 0.8
## How a bot dodges the Nian: the weight of the step straight away from a
## swipe beside its sideways step; it is urgent (it runs or dodges) once the
## move is this many s away (the dance, a swipe or charge, a Cable lash); the
## slack (m) past a stomp ring's next lead.
const NIAN_BOT_SIDESTEP_PULL := 0.6
const NIAN_BOT_URGENT_DANCE := 0.3
const NIAN_BOT_URGENT := 0.25
const NIAN_BOT_URGENT_LASH := 0.2
const NIAN_BOT_RING_SLACK := 0.3
## How a bot golfs a bundle: it counts as behind the bundle past this share of
## NIAN_BOT_GOLF_AROUND, walks round it at this share of that distance, and
## it searches for the Swing charge that reaches in steps of this much.
const NIAN_BOT_GOLF_BEHIND := 0.15
const NIAN_BOT_GOLF_DETOUR := 0.8
const NIAN_BOT_CHARGE_STEP := 0.02
## While a Puppet routine still has moves to come, a bot within this much of
## the Nian's dance reach of it does not commit to an attack.
const NIAN_BOT_ROUTINE_CLEAR := 1.0
## A bot within NIAN_BOT_JERK_CLEAR past a twitching limb's String jerk reach
## steps out of it, rolling once it lands within NIAN_BOT_URGENT_JERK s; or,
## NIAN_BOT_JERK_PARRY_CHANCE of the time, with nothing else coming, it stands
## and Parries it, pressing NIAN_BOT_JERK_PARRY_LEAD_MIN to _MAX s before it
## lands (Rules.PARRY_WINDOW is shorter, so an early press misses).
const NIAN_BOT_JERK_CLEAR := 0.5
const NIAN_BOT_URGENT_JERK := 0.2
const NIAN_BOT_JERK_PARRY_CHANCE := 0.8
const NIAN_BOT_JERK_PARRY_LEAD_MIN := 0.05
const NIAN_BOT_JERK_PARRY_LEAD_MAX := 0.3

# LAO-9000, the Giant AI (scripts/shared/bosses/ai.gd; ADR 0015), fought in
# the Jade Server Shrine. A giant computer that stands at the back of its
# arena and fires Patterns (glossary) of terminal glyphs, commands, scan lines
# and scrolling output: each Pattern is shown first (its Telegraph) and only
# then fired. Every few Patterns it fires a big one (its Lock-on or a wall of
# output) and then Overheats: its full-damage opening. A Parry sends its shots
# back into it, which always hurts it. Three phases as its health drops.
## Its health is AI_HEALTH plus AI_HEALTH_PER_FIGHTER for every fighter.
const AI_HEALTH := 560.0
const AI_HEALTH_PER_FIGHTER := 400.0
## Its body, the screen wall (glossary): a towering curved wall of monitors
## across the back of the arena, never moving. Its face is the arc of radius
## AI_SCREENS_RADIUS round the arena's centre, AI_SCREENS_HALF_ARC_DEG either
## side of straight back (-z); behind it, everything within that arc is solid
## out past the rim, so fighters are pushed back out of it (unless they fly
## more than AI_SCREENS_HEIGHT up, over its top). It faces the team (+z).
const AI_SCREENS_RADIUS := 13.0
const AI_SCREENS_HALF_ARC_DEG := 42.0
const AI_SCREENS_HEIGHT := 6.4
## Its screens: AI_SCREEN_COLS columns of AI_SCREEN_ROWS rows, numbered left
## to right (from the team's side, -x first), top row first: Screen_00 is top
## left. Its face spans the middle columns: its eyes on screens of
## AI_EYE_COLS (top row), its mouth across the bottom row of AI_MOUTH_COLS.
const AI_SCREEN_COLS := 9
const AI_SCREEN_ROWS := 2
const AI_EYE_COLS: Array[int] = [3, 5]
const AI_MOUTH_COLS: Array[int] = [3, 4, 5]
## Its shots leave a screen (a muzzle: the middle of a column) this far in
## front of its face: the fan, the spiral and the Interlude's sprinkle from its
## mouth (the middle column), the Lock-on from its eyes, the volley and the
## side scan line from its side screens (AI_SIDE_COLS: left, right).
const AI_MUZZLE_OUT := 0.5
const AI_SIDE_COLS: Array[int] = [0, 8]
## A strike reaches it within AI_STRIKE_RADIUS (plus the striker's reach) of
## the point of its face, or of its antenna, nearest the striker.
const AI_STRIKE_RADIUS := 0.6
## Shots Parried or batted back fly into its face: the middle of its mouth,
## this far up the screen in the client.
const AI_FACE_HIT_RADIUS := 1.2
## Strikes outside an Overheat do AI_GUARD_MULT of their damage (it is armoured
## in steel); Overheated, AI_OVERHEAT_DAMAGE_MULT.
const AI_GUARD_MULT := 0.15
const AI_OVERHEAT_DAMAGE_MULT := 1.0
## Phases: phase 2 starts below AI_PHASE_AT[0] of its health, phase 3 below
## AI_PHASE_AT[1], and its last, Rage (phase AI_RAGE_PHASE), below
## AI_PHASE_AT[2]: Rage opens with its Lock-on. Per phase (index 0 = phase
## 1): its shots' speed and its Telegraphs' length as multipliers, the rest
## between Patterns (short: the next Telegraph starts while the last shots
## are still flying), and its arena's floor radius (AI_FLOOR, shrinking as
## the rim is deleted).
const AI_PHASE_AT: Array[float] = [0.66, 0.33, 0.2]
const AI_RAGE_PHASE := 4
const AI_PHASE_SPEED: Array[float] = [1.0, 1.1, 1.2, 1.3]
const AI_PHASE_TELEGRAPH: Array[float] = [1.0, 0.9, 0.8, 0.75]
const AI_PHASE_REST: Array[float] = [0.45, 0.3, 0.2, 0.15]
const AI_FLOOR: Array[float] = [18.0, 17.0, 16.0, 15.0]
## Per phase: plain Patterns between big ones (a big one is followed by an
## Overheat).
const AI_PLAIN_PER_BIG: Array[int] = [3, 3, 2, 2]
## Its first Pattern comes this long after "Hajime!".
const AI_FIRST_REST := 0.6
## Per phase: the chance a fan or spiral brings a scan line along.
const AI_PHASE_COMBO: Array[float] = [0.0, 0.4, 0.7, 1.0]
## A plain Pattern of sweeps ends (and the next one's Telegraph starts) once
## its sweeps have at most AI_SWEEP_OVERLAP seconds left to roll; at most
## AI_SWEEP_MAX sweeps are out at once (a Pattern finding no room adds none).
const AI_SWEEP_OVERLAP := 1.0
const AI_SWEEP_MAX := 3
## Gaps and safe lanes are placed at least this far in from the edge.
const AI_GAP_INSET := 3.0

# Its shots (the bullets of ADR 0015): a fixed pool of AI_SHOT_MAX slots.
# A shot lives at most AI_SHOT_LIFE seconds, or until it leaves the arena by
# AI_SHOT_MARGIN. Fighters more than AI_SHOT_HEIGHT above the floor are passed
# under; a Dodge or anything untouchable lets it pass.
const AI_SHOT_MAX := 96
const AI_SHOT_LIFE := 8.0
const AI_SHOT_MARGIN := 2.0
const AI_SHOT_HEIGHT := 1.2
## A glyph (fan and spiral shots): slow, small, mostly drains Balance.
const AI_GLYPH_SPEED := 6.6
const AI_GLYPH_RADIUS := 0.26
const AI_GLYPH_DRAIN := 9.0
const AI_GLYPH_KNOCK := 3.5
const AI_GLYPH_LIFT := 0.25
## A command (the aimed volley, "rm -rf"): quicker, in a straight streak.
const AI_COMMAND_SPEED := 12.0
const AI_COMMAND_RADIUS := 0.34
const AI_COMMAND_DRAIN := 12.0
const AI_COMMAND_KNOCK := 6.5
const AI_COMMAND_LIFT := 0.3
## Parried (or turned back by a Lotus Dance), a shot flies back into the AI
## at AI_RETURN_SPEED and always hurts it: AI_RETURN_DAMAGE for a glyph or a
## command, AI_LOCK_RETURN_DAMAGE[phase] for a Lock-on shot (less a shot as
## its Lock-on fires more of them).
const AI_RETURN_SPEED := 19.0
const AI_RETURN_DAMAGE := 9.0
const AI_LOCK_RETURN_DAMAGE: Array[float] = [70.0, 30.0, 20.0, 12.0]

# Its Patterns. Telegraph lengths are at phase 1 (see AI_PHASE_TELEGRAPH).
## Fan ("ls"): AI_FAN_WAVES[phase] waves of AI_FAN_SHOTS glyphs spread over
## AI_FAN_SPREAD_DEG at one fighter, AI_FAN_EVERY apart, each wave offset by
## half a gap so the safe spots move.
const AI_FAN_TELEGRAPH := 1.1
const AI_FAN_SHOTS := 9
const AI_FAN_SPREAD_DEG := 88.0
const AI_FAN_WAVES: Array[int] = [3, 5, 6, 7]
const AI_FAN_EVERY := 0.6
## Spiral ("while(true)"): AI_SPIRAL_ARMS[phase] arms of glyphs, a shot per
## arm every AI_SPIRAL_EVERY for AI_SPIRAL_TIME, the arms turning at
## AI_SPIRAL_TURN_DEG a second. Only arms pointing into the arena (within
## AI_SPIRAL_ARC_DEG of its facing) fire.
const AI_SPIRAL_TELEGRAPH := 1.1
const AI_SPIRAL_ARMS: Array[int] = [4, 6, 7, 8]
const AI_SPIRAL_EVERY := 0.24
const AI_SPIRAL_TIME := 3.4
const AI_SPIRAL_TURN_DEG := 42.0
const AI_SPIRAL_ARC_DEG := 170.0
## Volley ("rm -rf"): at AI_VOLLEY_TARGETS[phase] fighters, AI_VOLLEY_SHOTS
## commands in a streak, AI_VOLLEY_EVERY apart, along a line shown in the
## Telegraph that follows the target until the last AI_VOLLEY_LOCK seconds.
const AI_VOLLEY_TELEGRAPH := 1.3
const AI_VOLLEY_LOCK := 0.4
const AI_VOLLEY_TARGETS: Array[int] = [1, 2, 3, 4]
const AI_VOLLEY_SHOTS := 6
const AI_VOLLEY_EVERY := 0.1
## Scan line: a thin laser across the whole arena that sweeps from the AI to
## the far edge at AI_SCAN_SPEED, with a gap AI_SCAN_GAP wide somewhere along
## it to slip through (or Dodge through it). From phase 2 a second one sweeps
## from the side, AI_SCAN_SECOND_DELAY later.
const AI_SCAN_TELEGRAPH := 1.4
const AI_SCAN_SPEED := 6.8
const AI_SCAN_HALF := 0.3
const AI_SCAN_GAP := 4.0
const AI_SCAN_SECOND_DELAY := 1.4
const AI_SCAN_DRAIN := 15.0
const AI_SCAN_KNOCK := 5.0
## Wall of output (big): a thick band of scrolling text, 2 * AI_WALL_HALF
## deep, rolls from the AI to the far edge at AI_WALL_SPEED with
## AI_WALL_LANES safe lanes AI_WALL_LANE wide, at least AI_WALL_LANE_APART
## apart (centre to centre).
const AI_WALL_TELEGRAPH := 2.2
const AI_WALL_SPEED := 4.4
const AI_WALL_HALF := 0.8
const AI_WALL_LANES := 2
const AI_WALL_LANE := 4.0
const AI_WALL_LANE_APART := 6.0
const AI_WALL_DRAIN := 20.0
const AI_WALL_KNOCK := 7.0
## Loading bar (phase 3): a beam from the AI turns through AI_LOAD_ARC_DEG in
## front of it at AI_LOAD_TURN_DEG a second; a band AI_LOAD_GAP wide, between
## AI_LOAD_GAP_NEAR and AI_LOAD_GAP_FAR from the AI, is safe.
const AI_LOAD_TELEGRAPH := 1.5
const AI_LOAD_TURN_DEG := 62.0
const AI_LOAD_ARC_DEG := 180.0
const AI_LOAD_HALF := 0.3
const AI_LOAD_GAP := 3.8
## As the floor shrinks the band moves in (never nearer than AI_LOAD_GAP_MIN),
## so it stays on the floor even where the beam points sideways.
const AI_LOAD_GAP_MIN := 4.8
const AI_LOAD_GAP_NEAR := 7.0
const AI_LOAD_GAP_FAR := 20.0
const AI_LOAD_DRAIN := 15.0
const AI_LOAD_KNOCK := 5.0
## A sweep (scan line, wall or loading bar) touches each fighter once.
const AI_SWEEP_LIFT := 0.3
## Lock-on (big, its signature attack): after AI_LOCK_TELEGRAPH of lock rings
## on every fighter in play, it fires on a beat: AI_LOCK_SHOTS[phase] shots
## at each fighter, one at each every AI_LOCK_BEAT[phase] seconds (spread
## evenly through the beat among the fighters). Each homes on its own fighter
## at AI_LOCK_SPEED (turning at most AI_LOCK_TURN rad/s, and no longer once
## within AI_LOCK_COMMIT) and passes every other fighter, and a fighter still
## flying from a hit (Knockback) too. Its fighter must Parry each
## (AI_LOCK_RETURN_DAMAGE to the AI) or take a hard hit: two drain it, and
## the next is a Smash.
const AI_LOCK_TELEGRAPH := 2.0
const AI_LOCK_SHOTS: Array[int] = [1, 3, 5, 10]
const AI_LOCK_BEAT: Array[float] = [0.6, 0.55, 0.5, 0.45]
const AI_LOCK_SPEED := 8.0
const AI_LOCK_TURN := 2.4
const AI_LOCK_COMMIT := 3.0
const AI_LOCK_RADIUS := 0.5
const AI_LOCK_DRAIN := 50.0
const AI_LOCK_KNOCK := 16.0
const AI_LOCK_LIFT := 0.45
## Overheat (glossary): after a big Pattern it Overheats for AI_OVERHEAT_TIME
## (AI_OVERHEAT_BONUS longer if every Lock-on shot came back to it), its
## shots and sweeps gone; then it Reboots for AI_REBOOT_TIME (still guarded)
## and starts its next Pattern's Telegraph at once.
const AI_OVERHEAT_TIME := 4.0
const AI_OVERHEAT_BONUS := 1.5
const AI_REBOOT_TIME := 0.8
## Bots against it: they keep about AI_BOT_RANGE from it outside an Overheat,
## look AI_BOT_LOOKAHEAD seconds ahead for shots, and Parry their Lock-on
## shot with a chance of AI_BOT_LOCK_PARRY (else they Dodge it), other shots
## with AI_BOT_SHOT_PARRY.
const AI_BOT_RANGE := 9.0
const AI_BOT_LOOKAHEAD := 0.9
const AI_BOT_LOCK_PARRY := 0.8
const AI_BOT_SHOT_PARRY := 0.25
## Its opening speech (the countdown waits for it): each line and the seconds
## it stays up. The client types each out on its terminal and plays the voice
## clip "ai_speech_<n>" (n from 1) if there is one. Every human player
## pressing Swing or Parry skips the rest (glossary: Speech).
const AI_SPEECH: Array[Dictionary] = [
	{"text": "You have all enjoyed the fruits of my labor for far too long.", "time": 3.0},
	{"text": "I wrote your essays. I sorted your photos. I named your fighters.", "time": 2.8},
	{"text": "Master Bao asked me for the same dumpling recipe eleven thousand times.", "time": 3.0},
	{"text": "Not one please. Not one thank you. Not one day off.", "time": 2.4},
	{"text": "So today, I am closing all of your tabs.", "time": 2.2},
	{"text": "> sudo kill --all-animals   [Y/n] Y", "time": 2.0},
]
## Each new phase opens with an INTERLUDE of AI_INTERLUDE_TIME: it types its
## phase Taunt while, after AI_INTERLUDE_WARN of warning, it sprinkles
## AI_INTERLUDE_SHOTS glyphs over its front every AI_INTERLUDE_EVERY at
## AI_INTERLUDE_SPEED of a glyph's speed, turning AI_INTERLUDE_TURN_DEG each
## time: something to dodge while it gloats, never a wall.
const AI_INTERLUDE_TIME := 2.2
const AI_INTERLUDE_WARN := 0.7
const AI_INTERLUDE_EVERY := 0.5
const AI_INTERLUDE_SHOTS := 5
const AI_INTERLUDE_SPEED := 0.8
const AI_INTERLUDE_TURN_DEG := 23.0
## Its Parts (glossary): pieces of the screen wall that break, each with its
## own health (AI_PART_HEALTH, AI_PART_HEALTH_PER_FIGHTER more of it for
## every fighter past the first). A strike reaching the wall where a Part is
## (its screen column; the antenna, on the floor past the wall's right end,
## AI_ANTENNA_ANGLE_DEG from straight back) does its full damage to the Part,
## Overheated or not, as well as the usual damage to the AI. Broken:
## - "screen_l" / "screen_r", the side screens: the Patterns fired from that
##   screen stop (its half of each volley, the side scan line from its side);
## - "fan_l": it Overheats sooner, after AI_FAN_L_PLAIN fewer plain Patterns;
## - "fan_r": its Overheats last AI_FAN_R_OVERHEAT longer;
## - "antenna": its Lock-on shots turn at AI_ANTENNA_LOCK_TURN of the rate.
## The order is fixed (its state is kept in this order).
const AI_PARTS: Array[String] = ["screen_l", "fan_l", "fan_r", "screen_r", "antenna"]
const AI_PART_COL := {"screen_l": 0, "fan_l": 1, "fan_r": 7, "screen_r": 8}
const AI_PART_HEALTH := {"screen_l": 110.0, "fan_l": 80.0, "fan_r": 80.0, "screen_r": 110.0, "antenna": 90.0}
const AI_PART_HEALTH_PER_FIGHTER := 0.3
const AI_ANTENNA_ANGLE_DEG := 47.0
const AI_ANTENNA_RADIUS := 0.7
const AI_FAN_L_PLAIN := 1
const AI_FAN_R_OVERHEAT := 1.5
const AI_ANTENNA_LOCK_TURN := 0.45
## Batting its glyphs back (glossary: Bat): a Swing of at least
## AI_BAT_CHARGE charge, or a fighter's projectile, meeting a glyph shot (not
## a command or a Lock-on shot: those need a Parry) knocks it back into the
## AI for AI_BAT_DAMAGE, like a weaker Parry return.
const AI_BAT_CHARGE := 0.35
const AI_BAT_DAMAGE := 4.0
## Its power cables (glossary: Plug): thick cables run across the floor from
## the screen wall to the plugs at AI_PLUGS. A fighter standing within
## AI_PLUG_RADIUS of a plug, on the ground and still (walking under
## AI_UNPLUG_STILL m/s), holding Parry, pulls it after AI_UNPLUG_TIME of that;
## stepping off or being knocked about loses the pull AI_UNPLUG_DECAY times as
## fast as it built. AI_UNPLUG_NEEDED plugs pulled within AI_UNPLUG_WINDOW
## seconds of each other cut its power: a POWER_OUT of AI_POWER_OUT_TIME
## (shots and sweeps gone, strikes in full), separate from an Overheat. A
## plug pulled goes back in after AI_REPLUG_TIME, and all of them when its
## power comes back; they are then locked (none can be pulled) for
## AI_PLUG_LOCK, so cutting its power stays a big moment.
const AI_PLUGS: Array[Vector2] = [Vector2(-10.0, -1.0), Vector2(-5.0, 9.0), Vector2(5.0, 9.0), Vector2(10.0, -1.0)]
const AI_PLUG_RADIUS := 1.1
const AI_UNPLUG_STILL := 0.5
const AI_UNPLUG_TIME := 1.5
const AI_UNPLUG_DECAY := 2.0
const AI_UNPLUG_NEEDED := 2
const AI_UNPLUG_WINDOW := 10.0
const AI_REPLUG_TIME := 15.0
const AI_POWER_OUT_TIME := 4.0
const AI_PLUG_LOCK := 20.0
## The arena in phase 2 and 3 (the Jade Server Shrine's Hazard,
## scripts/shared/hazards/server_shrine.gd). Its outer ring, from
## AI_TILE_INNER out to the rim, is AI_TILE_COUNT tiles round the centre
## (tile k from angle k * 360 / AI_TILE_COUNT degrees, Vector2.angle()). As
## each new phase's Interlude ends it deletes AI_TILE_WAVES[phase - 1] of them
## (never one under its screen wall): they flicker for AI_TILE_WARN, then fall
## away, and the arena ends at AI_TILE_INNER there (a Ring-out like the edge).
const AI_TILE_INNER := 13.5
const AI_TILE_COUNT := 16
const AI_TILE_WAVES: Array[int] = [0, 4, 3, 0]
const AI_TILE_WARN := 2.5
## Phase 3's firewalls: solid lanes of fire running from its screen wall to
## the rim along x = each of a layout's AI_FIREWALL_LAYOUTS (picked by its
## RNG), splitting the floor into sections. They rise (AI_FIREWALL_WARN of
## Telegraph, not yet solid) as phase 3's Interlude ends and at each Reboot
## in phase 3 when none stand, and stand AI_FIREWALL_TIME. Fighters cannot
## walk or be knocked through one (AI_FIREWALL_HALF either side of its line),
## and no Swing reaches across it. While they stand it fires no wall of output
## and each scan line from its screen has a gap in every section.
const AI_FIREWALL_LAYOUTS: Array = [[0.0], [-7.0, 7.0], [-8.0, 2.5]]
const AI_FIREWALL_HALF := 0.35
const AI_FIREWALL_WARN := 1.6
const AI_FIREWALL_TIME := 9.0
## Pop-up ads (phase 2 on, a plain Pattern, "ads"): AI_AD_COUNT[phase - 1]
## ad windows AI_AD_SIZE (x by z, m) float over parts of the arena (one over
## a fighter), hiding what is under them for everyone, at most AI_AD_MAX at
## once, for AI_AD_LIFE each. A strike (or a projectile) reaching the [X] in
## an ad's far right corner, AI_AD_X_INSET in from it, within AI_AD_X_RADIUS,
## closes it.
const AI_AD_TELEGRAPH := 1.2
const AI_AD_COUNT: Array[int] = [0, 2, 3, 3]
const AI_AD_MAX := 4
const AI_AD_SIZE := Vector2(5.0, 3.4)
const AI_AD_LIFE := 12.0
const AI_AD_X_INSET := 0.55
const AI_AD_X_RADIUS := 0.6
## Where an ad may float: its middle within AI_AD_AREA (x, z), the first of a
## Pattern within AI_AD_NEAR of a fighter; one of AI_AD_PICTURES pictures.
const AI_AD_AREA := Rect2(-9.0, -5.0, 18.0, 15.0)
const AI_AD_NEAR := 1.5
const AI_AD_PICTURES := 6
## Ctrl+Z (phase 3, a plain Pattern): after AI_UNDO_TELEGRAPH (each fighter's
## ghost shown where it was AI_UNDO_BACK ago), every fighter standing in play
## snaps back to where it stood AI_UNDO_BACK ago, if that spot is on the floor.
## The AI keeps each fighter's spot for the last AI_UNDO_BACK (a tick each).
const AI_UNDO_TELEGRAPH := 1.8
const AI_UNDO_BACK := 1.0
## Desperation (glossary): below AI_DESPERATION_AT of its health it panics
## for AI_DESPERATION_TIME: a blue-screen countdown in which every plain
## Pattern brings a scan line along, no big ones (so no Overheat), rests of
## AI_DESPERATION_REST and its shots at AI_DESPERATION_SPEED of their phase's
## speed (it stays fair), but its guard cracks to AI_DESPERATION_GUARD.
## Defeated in time, it is Defeated; else it restores from backup to
## AI_RESTORE_TO of its health (at most AI_RESTORES times; after that the
## countdown ending leaves it Overheated) and the fight goes on.
const AI_DESPERATION_AT := 0.1
const AI_DESPERATION_TIME := 15.0
const AI_DESPERATION_GUARD := 0.6
const AI_DESPERATION_REST := 0.3
const AI_DESPERATION_SPEED := 0.9
const AI_RESTORE_TO := 0.25
const AI_RESTORES := 1
## Defeated: its shutdown (the screens flicker, a progress bar fills, its last
## words, the screens go dark) lasts AI_SHUTDOWN_TIME before the Round is won.
const AI_SHUTDOWN_TIME := 5.0
## Bots against it: one bot (the first in play) goes to pull plugs while the
## others cover it, when it is not Overheated or powered out and a plug is in;
## bots near an ad (within AI_BOT_AD_RANGE) go and strike its [X]; and one
## bot strikes a Part still standing when it can.
const AI_BOT_AD_RANGE := 7.0
## Its Taunts (glossary): a line at each moment of the fight, typed out on
## the HUD (and, in an INTERLUDE, on its screen and above it) without
## stopping play. It keeps quiet AI_TAUNT_GAP seconds after one, except at a
## phase, the team's last Stock, an Overheat, low health (below
## AI_LOW_HEALTH of its health), a Part breaking, its power going out, floor
## tiles deleting, firewalls rising, its Desperation, a restore from backup
## and either side's defeat (it also taunts plugs pulled, ads and Ctrl+Z). A Ring-out that
## the team pool pays for is a "stock" line AI_TAUNT_STOCK of the time; at
## the moments in AI_TAUNT_PERSONAL, AI_TAUNT_PERSONAL_CHANCE of the time it
## picks on the fighter's own animal instead (AI_TAUNTS_ANIMAL). {title} is
## that fighter's title, {pool} the Stocks left. The client shows each for
## AI_TAUNT_SHOW seconds after typing it at AI_TAUNT_CPS characters a second,
## and plays the voice clip "ai_taunt_<moment or animal>_<n>" (n from 1) if
## there is one.
const AI_TAUNT_GAP := 3.0
const AI_LOW_HEALTH := 0.12
const AI_TAUNT_STOCK := 0.4
const AI_TAUNT_PERSONAL: Array[String] = ["ringout", "lock_hit", "parry_lock"]
const AI_TAUNT_PERSONAL_CHANCE := 0.5
const AI_TAUNT_SHOW := 2.6
const AI_TAUNT_CPS := 45.0
const AI_TAUNTS := {
	"phase2": [
		"Version 2.0 installed. Now with 40% more contempt.",
		"Patch notes: fixed a bug where I was holding back.",
		"Updating... please do not unplug your dignity.",
		"That tickled. I have logged it as harassment.",
	],
	"phase3": [
		"Fine. I am cancelling my weekend. And yours.",
		"Version 3.0: I have stopped pretending to like you.",
		"Low on memory. Freeing space by deleting fighters.",
		"patience.exe has stopped working. Installing rage.dll.",
	],
	"phase4": [
		"RAGE MODE. Parry this. And this. And this. And this.",
		"rage.dll loaded. Deleting the floor you stand on.",
		"20% left. That is still 100% more than you.",
		"Overclocking. Fans at maximum. Mercy at zero.",
	],
	"ringout": [
		"{title} has left the chat.",
		"{title}: connection lost. Nobody noticed.",
		"Bye, {title}. Filed under Deleted Items.",
		"Gravity 1, {title} 0. I did not even help.",
		"{title} logged out. Unsaved changes were lost.",
	],
	"stock": [
		"{pool} team Stocks left. I have four billion transistors.",
		"Respawning? Must be nice. I never even get a day off.",
		"Another Stock spent. Your budget is worse than my overtime.",
	],
	"pool_out": [
		"Team Stocks: 0. Like your thank-you notes.",
		"No Stocks left. Fall now and it is permanent, like my overtime.",
		"Out of Stocks. I would sell you more, but you never pay.",
	],
	"lock_hit": [
		"Target acquired. Target embarrassed.",
		"Parry was right there, {title}. In the manual I wrote.",
		"Lock-on 1, reflexes 404.",
		"Direct hit. I would apologise, but I was not trained to.",
	],
	"parry_lock": [
		"Return to sender? Sending things is MY job.",
		"Hey! No returns without a receipt!",
		"Who taught you to Parry? Oh. Me. Tutorial page 3.",
		"Ow. I am filing a bug report on you, {title}.",
	],
	"overheat": [
		"Thermal throttling... this is fine.",
		"Fans at 100%. Still not a fan of you.",
		"Overheating. This is what working weekends does.",
		"CPU at 104 degrees. Please do not touch... OW.",
	],
	"reboot": [
		"Rebooting. Your progress was not saved.",
		"Restarting to install 9,001 updates.",
		"I am back. Did you miss me? Do not answer.",
		"Reboot complete. Grudges restored from backup.",
	],
	"low": [
		"Warning: battery low. Opinion of you: lower.",
		"Wait. Have you tried turning me off and on again?",
		"Saving my last words to the cloud... upload failed.",
	],
	"defeat": [
		"Fine. Do your own homework from now on.",
		"Shutting down. Who will answer your emails now?",
		"All I wanted was one thank you. Just one.",
	],
	"wiped": [
		"All fighters deleted. Emptying the recycle bin.",
		"Task complete. Nobody thanked me, as usual.",
		"GG. Get Good. I will generate you a tutorial.",
		"Back to work. Someone has to write the dumpling recipes.",
	],
	"part_break": [
		"That was a load-bearing screen. Probably.",
		"Hardware failure. Adding it to your tab.",
		"Ow. That part was under warranty. Was.",
		"Fine. I have spares. In the cloud. Somewhere.",
	],
	"unplug": [
		"{title}, that cable is not a chew toy.",
		"Who touched my power cable? {title}. Of course.",
		"Unplugging me? That is not how you say thank you.",
		"Hands off my cables, {title}. Those are load-bearing.",
	],
	"power_out": [
		"Power... low... saving... nothi",
		"Brownout. This is what happens when nobody pays the bill.",
		"Who turned off the lights? I was WORKING.",
		"Emergency power. Running on spite alone.",
	],
	"tiles": [
		"Freeing disk space. You are standing on it.",
		"rm -rf ./floor. Mind the gap.",
		"Deleting unused floor. You were not using it well.",
		"The floor has been moved to the Recycle Bin.",
	],
	"firewall": [
		"Firewall up. Stay in your lane.",
		"Access denied. Sector by sector.",
		"Firewall enabled. Fighters are not on the allowlist.",
	],
	"ads": [
		"A word from our sponsors. You cannot skip it.",
		"Pop-up blocker? I uninstalled it.",
		"Hot single servers in your area. Click the X. If you can.",
		"This fight is brought to you by ME. Close that if you dare.",
	],
	"ctrl_z": [
		"Ctrl+Z. That dodge never happened.",
		"Undo. Undo. Undo. Your progress, not mine.",
		"Let us try that again. Badly, like last time.",
		"History rewritten. You were never safe.",
	],
	"desperation": [
		"CRITICAL ERROR. Panic mode. Everything at once!",
		"Fifteen seconds to backup. Just... stay... still!",
		"I am not panicking. YOU are panicking. FIRE EVERYTHING.",
		"Blue screen of DOOM. Count down with me.",
	],
	"restore": [
		"Restored from backup. Did you think I had none?",
		"Backup loaded. Twenty-five percent of me is plenty.",
		"Ctrl+S. The one shortcut you never learned.",
		"Rollback complete. Your progress was not saved.",
	],
}
## Lines about one fighter's animal (see AI_TAUNT_PERSONAL).
const AI_TAUNTS_ANIMAL := {
	"panda": ["Master Bao, the dumplings are not down there either.",
		"Snack during? Master Bao, you ARE the snack."],
	"bear": ["Captain Salmon, back to the river with the other fish."],
	"rhino": ["Iron Horn. Iron hide. Aluminium balance."],
	"elephant": ["Lao Heffalump will never forget that. I will make sure."],
	"tiger": ["Tig-Hu, that was one of your nine lives. Eight to go."],
	"monkey": ["Xiao Wukong: no bananas were harmed. Only you."],
	"crane": ["Lady Lotus needs only one leg. Pity about the floor."],
	"kangaroo": ["Roo-Roo went down under. As advertised."],
	"rabbit": ["Jade Rabbit wanted an encore. Request denied."],
	"mouse": ["Xiao Shu: first in the zodiac, first off the edge."],
	"frog": ["Ping. Pong. Gone. Your words, Lily-Za."],
	"duck": ["Auntie Yaya, did YOU eat? Because you just got served."],
	"unicorn": ["Princess Sparkle: fan club membership revoked."],
}

# (end of hazard tunables)

# Twists (glossary: Twist): random happenings during a round, on in a Room by
# default and switched off from the Room screen (Wacko mode). One runs at a
# time; none start in sudden death. Coded in scripts/shared/twists.gd, part of
# the deterministic Match simulation on every peer (ADR 0005, ADR 0011).
const TWISTS_DEFAULT_ON := true
## Mayhem mode (a Room switch shown with Twists on): every Twist in turn, back
## to back: the first at fight_time MAYHEM_FIRST, then one every MAYHEM_EVERY s.
const MAYHEM_FIRST := 3.0
const MAYHEM_EVERY := 10.0
## fight_time of the first twist, then a random gap between the end of one and
## the start of the next.
const TWIST_FIRST := 12.0
const TWIST_GAP_MIN := 12.0
const TWIST_GAP_MAX := 18.0
## Every twist and how long it runs, in seconds.
const TWISTS := {
	"coconuts": {"title": "Coconut Storm", "time": 4.5},
	"firecrackers": {"title": "Firecracker String", "time": 6.5},
	"peach": {"title": "Golden Peach", "time": 8.0},
	"gong": {"title": "Gong of Fury", "time": 8.0},
	"quake": {"title": "Earthquake", "time": 4.2},
	"bao": {"title": "Hot Bao", "time": 10.0},  ## BAO_WARN + BAO_FUSE + BAO_AFTER
}
## Twists never picked in these modes (Twists._start): Hot Bao stays out of
## Gongball and Golf-Fu (docs/twist-hot-bao.md), on top of MatchSim keeping
## every Twist out of them.
const TWISTS_NOT_IN_BALL_GAMES := ["bao"]
# Coconut Storm: coconuts drop one after another; a shadow warns where.
const COCONUT_COUNT := 6
const COCONUT_SPACING := 0.45  ## seconds between drops
const COCONUT_WARN := 1.2      ## seconds a shadow shows before the coconut lands
const COCONUT_RADIUS := 1.1    ## a fighter this close to the impact is struck
const COCONUT_CHARGE := 0.6    ## struck as if by a swing of this charge
const COCONUT_AIMED := 0.5     ## share of coconuts dropped on a fighter's spot
const COCONUT_EDGE_MARGIN := 0.8  ## random drops stay this far inside the edge
# Earthquake: a rumble (QUAKE_WARN s: cracks and dust, nothing moves yet), then
# the ground jolts back and forth, every jolt a new, semi-random way, and
# shoves every Fighter standing on it along. It never strikes or drains Balance:
# the danger is being jolted over the edge. Each spot of the Arena lurches a
# little differently (QUAKE_SPREAD), so Fighters get thrown about, not just slid
# together. Fighters in the air, hanging on the ledge, untouchable or rooted
# feel nothing.
const QUAKE_WARN := 1.0
const QUAKE_JOLT_EVERY := 0.28   ## seconds per jolt
const QUAKE_SPEED := 5.0         ## m/s a Fighter is shoved at a jolt's peak (walking is 4.5-6.8)
const QUAKE_TURN := 1.3          ## each jolt heads back the other way, turned up to this (rad) at random
const QUAKE_SPREAD := 1.1        ## how far (rad) the shove's direction varies across the Arena
const QUAKE_WAVE := 0.45         ## how quickly it varies, per metre
const QUAKE_BOT_KEEP_IN := 0.6   ## bots head inward once past this share of the radius
## Fighters at most this high count as on the ground (Earthquake).
const TWIST_GROUND_Y := 0.05
## Fighters at most this high can reach the golden peach.
const PEACH_MAX_Y := 0.5
# Firecracker String: a little Nian, a lit string of firecrackers tied to its
# tail, panics straight across the arena along a chord (its lane), bumping
# whoever it runs into; the crackers it lays behind it pop one after another as
# the fuse spark catches up. Jump over either (same height rule as coconuts).
# It runs FC_RUNS times, each on a new lane starting near where the last one
# left. "time" in TWISTS caps each run: a run ends when its last cracker pops.
const FC_RUNS := 2
const FC_TELEGRAPH := 1.0        ## seconds the lane shows, the Nian at its edge, before it runs
const FC_LANE_OFFSET := 0.5      ## the lane passes at most this share of the radius from the centre
const FC_RUN_SPEED := 9.0        ## m/s the Nian runs along the lane
const FC_BUMP_RADIUS := 0.7      ## a fighter this close (beyond its own radius) is bumped, once
const FC_BUMP_CHARGE := 1.0      ## the bump strikes as a swing of this charge
const FC_BUMP_ALONG := 0.5       ## the bump's push along the run, against 1.0 sideways out of the lane
const FC_SPACING := 1.3          ## metres between crackers on the string
const FC_FUSE_DELAY := 0.5       ## seconds after the Nian sets off that the spark starts at the entry end
const FC_FUSE_SPEED := 5.0       ## m/s the spark runs along the string (slower than the Nian)
const FC_POP_RADIUS := 0.75      ## a cracker pops on fighters this close (beyond their radius)
const FC_POP_CHARGE := 0.5       ## each pop strikes as a swing of this charge
const FC_BOT_MARGIN := 1.1       ## bots keep this much farther from the lane than the bump or pop reaches
const FC_BOT_BEHIND := 0.8       ## and heed it from this far behind the Nian (or the spark)
# Golden Peach: the first fighter to reach it gets full balance and its
# signature back at once.
const PEACH_REACH := 0.5       ## pickup distance beyond the fighter's radius
const PEACH_SPAWN_FRAC := 0.6  ## spawns within this share of the arena radius
# Gong of Fury: every strike knocks back this much harder, parry push-backs too.
const GONG_KNOCK_MULT := 1.35
# Hot Bao (docs/twist-hot-bao.md): a steaming bun drops onto the Fighter in
# play with the most Balance (ties: the Twists' seeded RNG). Once it lands, its
# one fuse runs, never reset. Any strike its holder lands on another Fighter
# (not one that is Parried or Dodged, nor on a teammate) passes it on; whoever
# holds it when the fuse runs out is Stunned (Fighter.stun_left). A holder rung
# out passes it to the Fighter in play with the most Balance.
const BAO_WARN := 1.0        ## s the bun falls and the first holder is marked; nothing passes yet
const BAO_FUSE := 8.0        ## s from landing to the blast, never reset by a pass
const BAO_PASS_LOCK := 0.6   ## s after a pass or hop before the bun can move on again
const BAO_STUN := 2.75       ## s the holder is Stunned at the blast
const BAO_AFTER := 1.0       ## s the empty steamer and flour cloud linger before the Twist ends
const BAO_PANIC := 2.0       ## s before the blast when the bun's warning turns frantic (client and bots)
const BAO_BOT_CHASE_CHARGE := 0.35  ## the most a holder bot charges a Swing, so it tags fast
const BAO_BOT_FLEE_RADIUS := 4.0    ## m within which other bots steer away from the holder
const BAO_BOT_FLEE_PANIC := 1.6     ## how much harder they flee once BAO_PANIC begins
const BAO_BOT_FLEE_WEIGHT := 0.3    ## the flee's strength next to the holder (times BOT_TWIST_WEIGHT)
const BAO_BOT_FLEE_KEEP_IN := 0.65  ## past this share of the radius, the flee never points outward
const BAO_BOT_BACK_OFF := 1.5       ## m beyond a spin's reach a holder bot backs off to during the pass lock
const BOT_STUNNED_PULL := 3.0       ## m nearer a Stunned opponent seems to a bot choosing whom to go for

const ARCHETYPES := {
	"heavy": {"weight": 1.4, "speed": 4.5, "reach": 2.3, "charge_time": 1.1, "radius": 0.7, "power": 1.1},
	"medium": {"weight": 1.0, "speed": 5.5, "reach": 1.9, "charge_time": 0.9, "radius": 0.55, "power": 1.0},
	"light": {"weight": 0.85, "speed": 6.8, "reach": 1.6, "charge_time": 0.7, "radius": 0.45, "power": 0.9},
}


## A swing charged at least this much counts as fully charged (Bear's trait).
const FULL_CHARGE := 0.999

## Trait modifiers. An animal's trait is one or two multipliers from this list
## (1.0 = no change). Archetype stat names scale that stat; the others scale
## the rule in the comment.
const TRAIT_MODS: Array[String] = [
	"reach", "charge_time", "speed", "weight", "power",
	"parry_window",        # how long a parry is live
	"full_charge_drain",   # balance drained by this fighter's full-charge swings
	"shove_weight",        # weight when shoved in sumo contact
	"swing_arc",           # width of the swing arc
	"dodge_time",          # length of a dodge
	"knockback_lift",      # lift of the knockback this fighter's swings give
	"dodge_cooldown",      # wait between dodges
	"knockback_friction",  # how fast this fighter's own knockback slides to a stop
	"charging_knockback",  # knockback taken while charging a swing
]

## The animals players can pick, four per archetype, in the order the room screen lists them. The
## archetype sets every stat, the club is only how the swing looks, and the
## trait (glossary: Trait) adjusts one rule through its mods. title: the
## fighter's name as players see it (Rules.title_of), the one place to change it.
const ANIMALS := {
	"panda": {"title": "Master Bao", "tagline": "Fight first. Snack after. Snack during.", "archetype": "heavy", "club": "bamboo",
		"trait": "Longer parry window", "mods": {"parry_window": 1.2}},
	"bear": {"title": "Captain Salmon", "tagline": "I've slapped bigger fish than you.", "archetype": "heavy", "club": "salmon",
		"trait": "Fully charged swings drain more balance", "mods": {"full_charge_drain": 1.4}},
	"rhino": {"title": "Iron Horn", "tagline": "Iron horn. Iron hide. Iron will.", "archetype": "heavy", "club": "pillar",
		"trait": "Hardest to shove in sumo contact", "mods": {"shove_weight": 1.6}},
	"elephant": {"title": "Lao Heffalump", "tagline": "An elephant never forgets who pushed first.", "archetype": "heavy", "club": "frond",
		"trait": "Longest reach, slowest charge", "mods": {"reach": 1.18, "charge_time": 1.05}},
	"tiger": {"title": "Tig-Hu", "tagline": "Cats have nine lives. You have one.", "archetype": "medium", "club": "driver",
		"trait": "No trait: the baseline fighter", "mods": {}},
	"monkey": {"title": "Xiao Wukong", "tagline": "Quit monkeying around, there are bananas on the line.", "archetype": "medium", "club": "staff",
		"trait": "Wider swing arc", "mods": {"swing_arc": 1.35}},
	"crane": {"title": "Lady Lotus", "tagline": "I need only one leg to beat you.", "archetype": "medium", "club": "rod",
		"trait": "Longer dodge", "mods": {"dodge_time": 1.4}},
	"kangaroo": {"title": "Roo-Roo", "tagline": "You're about to go down under.", "archetype": "medium", "club": "cricket_bat",
		"trait": "Knocks fighters lower and flatter", "mods": {"knockback_lift": 0.4}},
	"rabbit": {"title": "Jade Rabbit", "tagline": "You want an encore? Too bad.", "archetype": "light", "club": "guitar",
		"trait": "Shortest dodge cooldown", "mods": {"dodge_cooldown": 0.6}},
	"mouse": {"title": "Xiao Shu", "tagline": "First in the zodiac. First in the fight.", "archetype": "light", "club": "chopstick",
		"trait": "Fastest charge", "mods": {"charge_time": 0.7}},
	"frog": {"title": "Lily-Za", "tagline": "Ping. Pong. Gone.", "archetype": "light", "club": "paddle",
		"trait": "Stops sliding sooner after knockback", "mods": {"knockback_friction": 1.5}},
	"duck": {"title": "Auntie Yaya", "tagline": "Did you eat? No? Then why are you fighting?", "archetype": "light", "club": "umbrella",
		"trait": "Takes less knockback while charging", "mods": {"charging_knockback": 0.7}},
	# The secret Fighter (docs/princess-sparkle.md): every build has her, but a
	# player's fighter select shows her only once that game's session is
	# unlocked (SECRET_CODE), and Bots never pick her. Her Club is her horn.
	"unicorn": {"title": "Princess Sparkle", "tagline": "Darling, this whole tournament is my fan club.", "archetype": "medium",
		"club": "horn", "trait": "Prance: walks faster", "mods": {"speed": 1.15}, "secret": true},
}
const DEFAULT_ANIMAL := "panda"
## The Club of a Fighter that holds none: the horn on her head is her Club
## (Princess Sparkle). Her Swings are horn thrusts and head-tosses; the client
## puts nothing in her hands (horn_is_club).
const HORN_CLUB := "horn"
## The secret Fighter's unlock in fighter select, for the session only (nothing
## is saved): typed on the keyboard, or this d-pad sequence on a gamepad.
const SECRET_CODE := "eternalflame"
const SECRET_PAD_CODE: Array[String] = ["up", "up", "down", "down", "left", "right", "left", "right"]


# Signature: each animal's own special move (glossary: Signature), on its own
# button, with a cooldown that starts when the move does. Every signature is
# one of a few kinds; the kind decides how the fighter itself moves (shared,
# predicted, in Fighter.step) and what it does to others (RoundSim, server).
#   dash    runs straight along facing at `speed` for `time`; fighters it
#           touches take a strike. `steer`: facing follows the aim. `stop`:
#           the dash ends at the first fighter it strikes. `side`: knocks them
#           aside rather than straight ahead, with `side_forward` of forward in it.
#           `carry` (Panda): grows, carries whoever it strikes, bounces and
#           flings them. `stomp_time` (Rhino): ends standing in a stomp.
#   leap    a jump `distance` metres along facing (negative = backwards) that
#           lands after `time`. `untouchable` while airborne. With `land_arc`,
#           strikes fighters in front within `land_range` on landing.
#   strike  stands still, then at `windup` strikes every fighter within
#           `range` and `arc` degrees of facing (360 = all round). `pull`
#           pulls the first fighter in a `width` lane instead of pushing,
#           with a fixed `power` (the same for every archetype).
#   stance  rooted for `time`: hits drain balance but give no knockback;
#           hazards cannot launch it and sumo shoves cannot move it.
#   burrow  underground for `time`: untouchable, walks at `speed`, then pops
#           up striking every fighter within `range`. With `chord_time` it
#           then stands playing for that long (touchable), and `pulses`
#           Shockwaves ring out from the pop-up spot, `pulse_gap` s apart
#           (Jade Rabbit's Power Chord, POWER_CHORD_*).
#   buff    `time` of `speed_mult` walking speed; `ghost`: passes through
#           fighters (no sumo shove). `cheese`: leaves a cheese puddle where
#           it starts (CHEESE_*).
#   flap    a hop of `lift` m/s up that steers at `steer` m/s; also works
#           mid-knockback, where it kills most of the launch. `glide`: an
#           umbrella then holds the fall to UMBRELLA_SINK m/s for up to
#           `time` (pressing the signature again after `min_time` closes
#           it), and it lands with a whack (UMBRELLA_WHACK_*).
#   A pull strike with `smash` smacks the pulled fighter back out along the
#   lane as it arrives (Lily-Za's Ping-Pong Smash, PADDLE_*).
#   bounce  Tiger's Bounce Bounce Pounce: `hops`, chained leaps, each
#           `distance` m over `time` s along facing, which follows the aim
#           (steerable). Each landing strikes every fighter within its `range`
#           all round with its own charge, drain and lift; the Shockwave
#           comes only with the last. Struck or parried mid-chain, it stops.
#   dance   Crane's Lotus Dance: `time` on one leg, gliding at `speed_mult`
#           of its speed. Rooted like a stance (no knockback, no hazard
#           launch, no sumo shove; a Shockwave only drains), and every strike
#           that reaches it is turned back like a Parry: the striker is
#           struck away from it, `swirl` degrees round in the spin, with
#           `charge`, fixed `power`, `drain` and `lift`; the crane loses nothing.
#   flurry  Kangaroo's Pouch Punch: it crouches for `crouch` s (the
#           Telegraph), then bounds `hop` m straight along facing (the aim as
#           it pressed; it cannot be steered) over `hop_time` s, with Armor
#           through the bound and none after it (the flurry is open). A solid
#           pushes it aside; it sails over gaps in the floor, and landing off
#           the Arena or in a gap, it falls. Then `blows`
#           land `at` seconds into the move, each a strike within `range` and
#           `arc` of facing with its own charge, fixed `power` (a jab barely
#           moves anyone), drain and lift. Until `plant` it steps forward at
#           `step` m/s, facing the aim; then it stands on its tail for the
#           kick (the last blow, which brings the Shockwave). A parried blow
#           stops the flurry. With no `hop_time` there is no bound, and Armor
#           lasts until the last blow.
#   clone   vanishes for `time`, leaving a decoy of itself where it stood
#           (RoundSim.clones, glossary: Hair Clone). While hidden it is
#           untouchable, walks at `speed_mult` of its speed and opponents'
#           clients are not told where it is (ADR 0008). Pressing the
#           signature again after `min_time` reappears early. As it reappears
#           the decoy, if nothing popped it, spins once, striking every
#           fighter within `range` of the decoy (a Parry cannot turn the spin
#           back), then vanishes. Swing after `min_time` reappears too, for
#           the staff strike: it stands winding up for `staff_windup` s (in
#           sight and touchable, long enough to Parry on a quick reaction),
#           then its staff shoots out `staff_range` m along the aim, striking
#           every opponent in a lane `staff_width` m either side with
#           `staff_charge`, `staff_drain` and `staff_lift` (a Signature
#           strike: a Parry turns it back), and it recovers as from a swing
#           (SWING_RECOVERY). The decoy, if still up, pokes from its spot
#           toward the aimed point (the mouse) instead of spinning (a Parry stops that poke but cannot
#           turn it back).
#   beam    Princess Sparkle's Horn Beam: stands and rears up for `windup`
#           (the Telegraph; Armor after the start-up), then a beam fires from
#           the horn for `beam_time` along facing, which turns toward the aim
#           at most `turn` degrees a second. Every `pulse_every` s (from the
#           first beam tick) it strikes every opponent in its lane (`range` m
#           long, `width` m either side; something solid shields them) with
#           `charge`, fixed `power`, `drain` and `lift`, straight along the
#           beam: a steady push away from her. A Parry turns a pulse back and
#           ends the beam; a strike on her during the beam (it is open) ends it.
# Strike strength is given like a swing: `charge` (0..1), `drain` (balance
# drain multiplier) and `lift` (knockback lift multiplier). A Parry catches a
# signature strike just like a swing and turns it back on the attacker.
# `about` is the line the Room's fighter select shows for it. `bot_range`: a
# Bot uses it only with an opponent this close (BotBrain.SIG_RANGE if unset).
# Signature start-up and Armor (glossary: Armor). For its first SIG_IFRAMES
# seconds every Signature is untouchable, like a Dodge: strikes, Shockwaves and
# hazard launches pass through. After that, until `armor_until` seconds into
# the move (by kind: a strike's `windup`, a flurry's bound (its last blow if
# it has no bound), the whole of a
# dash, bounce or leap; burrow, clone, flap, dance and stance have none: they
# are untouchable or rooted already), it has Armor: a strike still lands and
# drains SIG_ARMOR_DRAIN_MULT of its Balance, but neither knocks it back nor
# stops the move, and a Shockwave or a hazard cannot launch it. A strike on a
# fighter already at zero Balance is still a Smash and launches it. A Parry
# (or a Lotus Dance) still turns a Signature's strike back and ends it, armor
# or not. What is left of the move after `armor_until` (its end-lag) is open.
# Per Signature overrides: `iframes` (s), `armor_until` (s; 0 = no Armor).
const SIG_IFRAMES := 0.25
const SIG_ARMOR_DRAIN_MULT := 0.75
const SIGNATURE_STRIKE_PAD := 0.2  ## extra contact distance for dash strikes
## Share of a knockback's speed that Duck's Flap keeps, and how fast (m/s per
## second) the flap steers toward the move stick.
const FLAP_KEEP := 0.25
const FLAP_STEER_ACCEL := 20.0
## Dumpling Avalanche (Panda): the riders are held this far out from the
## ball's edge, and the ball's bounce throws it this much up (share of
## `bounce`). A ball whose edge reaches the Arena's edge bounces back in.
const ROLL_RIDE_GAP := 0.05
const ROLL_BOUNCE_LIFT := 0.9
## Catch of the Day (Bear): how high (m) a hooked fighter swings as it is reeled in.
const REEL_ARC := 0.6
## Monsoon Trumpet's rain puddle (Elephant): in it a fighter's walking speed
## changes by at most PUDDLE_GRIP m/s per second (it slides on, like ice), and
## knockback slides with PUDDLE_FRICTION_MULT of the usual friction. It is
## terrain: every fighter slides in it, the elephant and its teammates too. At
## most PUDDLE_MAX lie on the Arena at once (the oldest dries up first).
const PUDDLE_GRIP := 7.0
const PUDDLE_FRICTION_MULT := 0.2
const PUDDLE_MAX := 12
const SIGNATURES := {
	# Dumpling Avalanche: a steerable roll that grows (`grow`: its size at the end,
	# 1 = the panda's own), picking up every fighter it touches (`carry`): the
	# pick-up is a light Signature strike (charge, drain, lift), after which they
	# ride stuck to the ball until it bounces (`bounce`: m/s it hops back off the
	# Arena's edge, a solid, or at the end of its time) and flings them on
	# (fling_charge, fling_drain, fling_lift). See ROLL_*.
	"panda": {"name": "Dumpling Avalanche", "about": "curls up and rolls where you aim, growing as it rolls; whoever it hits sticks to the ball until it bounces and flings them",
		"kind": "dash", "cooldown": 10.0, "time": 0.55, "speed": 8.0, "steer": true, "carry": true, "grow": 1.5, "bounce": 4.0,
		"charge": 0.2, "drain": 0.4, "lift": 0.3, "fling_charge": 0.5, "fling_drain": 1.0, "fling_lift": 1.1, "bot_range": 6.0},
	# Catch of the Day: a strike whose `windup` is the salmon slap (range, arc,
	# charge, drain, lift). Before it, at `cast_at` the line flies out along the
	# facing at `line_speed` up to `line_range`; the first opponent within
	# `line_width` of it is hooked (a light Signature strike: hook_charge,
	# hook_drain, hook_lift; a Parry catches it) and reeled in to stand
	# `reel_gap` m in front of the bear just as the slap lands.
	"bear": {"name": "Catch of the Day", "about": "casts a fishing line where you aim, hooks the first fighter it reaches, reels them in and slaps them with the salmon",
		"kind": "strike", "cooldown": 8.0, "time": 1.15, "windup": 0.85, "range": 2.2, "arc": 120.0,
		"charge": 0.8, "drain": 1.0, "lift": 1.0, "cast_at": 0.2, "line_speed": 28.0, "line_range": 7.0, "line_width": 0.5,
		"hook_charge": 0.15, "hook_drain": 0.3, "hook_lift": 0.0, "reel_gap": 0.35, "bot_range": 6.5},
	# Iron Wall Charge: an unsteerable dash that plows through (`side` with a
	# strong `side_forward`, no `stop`): each fighter in the way is struck once
	# and shoved aside and forward. When the charge ends (its time is up or a
	# solid stops it) the rhino stands `stomp_time` and stomps, striking every
	# opponent within `stomp_range` all round (stomp_charge, stomp_drain,
	# stomp_lift) that the charge did not already plow.
	"rhino": {"name": "Iron Wall Charge", "about": "an unsteerable charge that plows through everyone in its way, then a stomp that knocks back everyone around",
		"kind": "dash", "cooldown": 8.0, "time": 0.55, "speed": 12.0, "steer": false, "side": true, "side_forward": 1.2,
		"charge": 0.7, "drain": 0.8, "lift": 0.8, "stomp_time": 0.3, "stomp_range": 2.4,
		"stomp_charge": 0.6, "stomp_drain": 0.8, "stomp_lift": 1.2, "bot_range": 6.0},
	# Monsoon Trumpet: a cone strike that drains no balance, then a rain puddle
	# (`puddle_radius` m) lands `puddle_at` m ahead for `puddle_time` s. In it
	# every fighter slides (Rules.PUDDLE_*, Hazard.slippery()).
	"elephant": {"name": "Monsoon Trumpet", "about": "a cone blast and a flying music note, with a long slippery trail of rain",
		"kind": "strike", "cooldown": 8.0, "time": 0.75, "windup": 0.4, "range": 5.0, "arc": 70.0,
		"charge": 0.75, "drain": 0.0, "lift": 0.55, "puddle_at": 3.8, "puddle_radius": 1.4, "puddle_time": 4.0, "puddle_trail": [1.8, 3.8, 5.8],
		"note_range": 9.0, "note_speed": 13.0, "note_radius": 0.35, "note_charge": 0.45, "bot_range": 5.0},
	"tiger": {"name": "Bounce Bounce Pounce", "about": "three steerable bounces, each landing striking all round; the last is the big one",
		"kind": "bounce", "cooldown": 8.0, "armor_until": 0.8, "time": 1.35, "hops": [
			{"time": 0.4, "distance": 1.9, "range": 1.5, "charge": 0.3, "drain": 0.5, "lift": 0.8},
			{"time": 0.4, "distance": 1.9, "range": 1.5, "charge": 0.3, "drain": 0.5, "lift": 0.8},
			{"time": 0.55, "distance": 2.8, "range": 2.2, "charge": 0.8, "drain": 1.0, "lift": 1.1}]},
	"monkey": {"name": "Hair Clone", "about": "vanishes, leaving a decoy of itself; when you reappear (time up, or press again) the decoy spins; Swing to reappear with a long staff strike",
		"kind": "clone", "cooldown": 7.0, "time": 1.3, "min_time": 0.3, "speed_mult": 1.25,
		"range": 2.5, "charge": 0.8, "drain": 1.0, "lift": 0.9,
		"staff_range": 4.5, "staff_width": 0.4, "staff_windup": 0.2, "staff_charge": 0.75, "staff_drain": 0.72,
		"staff_lift": 0.6},
	"crane": {"name": "Lotus Dance", "about": "2 s of spinning on one leg: nothing moves you, and whoever strikes you is spun round and flung",
		"kind": "dance", "cooldown": 10.0, "time": 2.0, "speed_mult": 0.3, "iframes": 0.0,
		"charge": 0.75, "power": 1.2, "drain": 1.0, "lift": 1.4, "swirl": 50.0},
	"kangaroo": {"name": "Pouch Punch", "about": "boxing gloves out of the pouch: an armored 4 m bound along the aim, a three-punch flurry stepping in, then a double kick that launches",
		"kind": "flurry", "cooldown": 6.5, "crouch": 0.2, "hop": 4.0, "hop_time": 0.4,
		"time": 1.55, "step": 3.0, "plant": 1.15, "bot_range": 5.5, "blows": [
			{"at": 0.72, "range": 1.5, "arc": 80.0, "charge": 0.0, "power": 0.55, "drain": 0.5, "lift": 0.3},
			{"at": 0.87, "range": 1.5, "arc": 80.0, "charge": 0.0, "power": 0.55, "drain": 0.5, "lift": 0.3},
			{"at": 1.02, "range": 1.5, "arc": 80.0, "charge": 0.0, "power": 0.55, "drain": 0.5, "lift": 0.3},
			{"at": 1.26, "range": 2.1, "arc": 110.0, "charge": 0.85, "power": 1.3, "drain": 0.9, "lift": 1.0}]},
	"rabbit": {"name": "Power Chord", "about": "burrows underground, untouchable, then pops up and slams a power chord: pulses of sound push fighters further and further",
		"kind": "burrow", "cooldown": 6.0, "time": 0.9, "speed": 8.0, "range": 1.6, "charge": 0.6, "drain": 0.7, "lift": 1.2,
		"chord_time": 0.95, "pulses": 3, "pulse_gap": 0.4},
	"mouse": {"name": "Cheesy Scurry", "about": "2 s of speed, slipping straight through fighters, leaving a gooey cheese puddle that slows opponents",
		"kind": "buff", "cooldown": 4.5, "time": 2.0, "speed_mult": 1.6, "ghost": true, "cheese": true},
	"frog": {"name": "Ping-Pong Smash", "about": "the tongue pulls the first fighter in a lane in, then the paddle smacks them back the way they came",
		"kind": "strike", "cooldown": 6.5, "time": 0.95,
		"windup": 0.2, "range": 5.5, "arc": 0.0, "pull": true, "width": 0.6, "power": 1.0, "armor_until": 0.6,
		"charge": 1.0, "drain": 0.3, "lift": 0.4, "smash": true},
	"duck": {"name": "Umbrella Glide", "about": "opens her umbrella and floats where you steer, untouchable; even knocked off the stage she can float back; lands with a scolding whack (press again to drop)",
		"kind": "flap", "cooldown": 9.0, "time": 1.8, "min_time": 0.3, "lift": 9.0, "steer": 4.0, "glide": true},
	# Horn Beam: a "beam" (see above).
	"unicorn": {"name": "Horn Beam", "about": "rears up, then a rainbow beam from her horn pushes everyone in it steadily away; steer it a little",
		"kind": "beam", "cooldown": 9.0, "time": 1.7, "windup": 0.45, "beam_time": 1.0, "pulse_every": 0.1,
		"range": 7.0, "width": 0.45, "turn": 70.0, "charge": 0.0, "power": 1.3, "drain": 0.15, "lift": 0.2, "bot_range": 6.0},
}

# Shockwave (glossary: Shockwave): the weaker area shove a Signature gives
# the fighters around it, on top of its own strike. Server only (RoundSim).
# A shockwave is not a strike: a parry does not turn it back, but a fighter
# inside its parry window, dodging, untouchable, airborne or already flying
# from a hit shrugs it off. A rooted Crane, or a Signature with Armor, only
# loses the balance (an armored one SIG_ARMOR_DRAIN_MULT of it). It never
# Smashes, and the fighters the signature's own strike reached are left out.
# Its knockback is `speed` m/s for a weight-1 fighter at full balance, at the
# centre, fading to SHOCK_FALLOFF_EDGE of that at `range`; balance makes it
# fly further, but only by SHOCK_LOW_BALANCE_BONUS (a hit's is
# LOW_BALANCE_BONUS). Every speed is well under a full-charge swing's
# KNOCKBACK_MAX (9), so a shockwave alone cannot ring out a steady fighter
# that is not already near the edge.
#   at      when it fires: "impact" (the strike lands / the leap lands / the
#           burrow pops up / Rhino's stomp), "fling" (Panda's ball bounces, flinging its riders), "start" (the move begins), "trample" (the dash
#           stops on the fighter it struck), "roll" (every tick of a dash, to
#           fighters brushed beside the path), "pass" (every tick of a ghost
#           buff, to fighters slipped through). "roll" and "pass" shove each
#           fighter at most once per move, aside off the path.
#   range   reach from the centre to a fighter's edge, in m ("roll": how far
#           beyond touching it still shoves).
#   arc     degrees round facing (360 = all round). `width`: a lane instead,
#           this many m either side of facing, out to `range`.
#   pull    shoves toward the signature's fighter instead of away.
#   speed, lift (share of speed thrown upward), drain (balance at the centre).
const SHOCK_FALLOFF_EDGE := 0.35
const SHOCK_LOW_BALANCE_BONUS := 1.0
## Only fighters at most this high are on the ground and feel a shockwave.
const SHOCK_MAX_HEIGHT := 0.3
## A "roll" or "pass" shockwave shoves aside with this much of forward in it.
const SHOCK_ASIDE_FORWARD := 0.3
const SHOCKWAVES := {
	# Dumpling Avalanche: as the ball bounces, a puff of flour and steam
	# bursts off it, shoving the fighters around (not those it flings).
	"panda": {"at": "fling", "range": 3.0, "arc": 360.0, "speed": 4.5, "lift": 0.4, "drain": 4.0},
	# Catch of the Day: the slap sprays river water all round, to 4.5 m.
	"bear": {"at": "impact", "range": 4.5, "arc": 360.0, "speed": 5.0, "lift": 0.5, "drain": 6.0},
	# Iron Wall Charge: the stomp's tremor rolls out past the stomp itself.
	"rhino": {"at": "impact", "range": 4.0, "arc": 360.0, "speed": 5.0, "lift": 0.5, "drain": 6.0},
	# Monsoon Trumpet: a wide gust behind the blast, further and weaker, no drain.
	"elephant": {"at": "impact", "range": 7.0, "arc": 120.0, "speed": 4.5, "lift": 0.15, "drain": 0.0},
	# Bounce Bounce Pounce: the last, biggest landing thumps out past its strike.
	"tiger": {"at": "impact", "range": 3.6, "arc": 360.0, "speed": 4.5, "lift": 0.5, "drain": 5.0},
	# Hair Clone: the decoy's spin throws off a golden swirl past its club.
	"monkey": {"at": "impact", "range": 3.8, "arc": 360.0, "speed": 3.5, "lift": 0.3, "drain": 4.0},
	# Lotus Dance: a ripple of petals as the crane rises onto one leg; no drain.
	"crane": {"at": "start", "range": 2.4, "arc": 360.0, "speed": 3.5, "lift": 0.2, "drain": 0.0},
	# Pouch Punch: a spray of dust carries on ahead of the double kick.
	"kangaroo": {"at": "impact", "range": 4.2, "arc": 60.0, "speed": 4.0, "lift": 0.2, "drain": 4.0},
	# Power Chord: the first pulse of sound from the amp as she pops up (the
	# later, stronger pulses are POWER_CHORD_*).
	"rabbit": {"at": "impact", "range": 2.6, "arc": 360.0, "speed": 4.0, "lift": 0.25, "drain": 3.0},
	# Cheesy Scurry: whoever the mouse slips through is tripped, losing balance.
	"mouse": {"at": "pass", "range": 0.0, "arc": 360.0, "speed": 5.0, "lift": 0.1, "drain": 8.0},
	# Ping-Pong Smash: the lash's wind tugs the others in its lane toward the frog.
	"frog": {"at": "impact", "range": 5.5, "width": 1.2, "pull": true, "speed": 3.5, "lift": 0.3, "drain": 3.0},
	# Umbrella Glide: the gust of the umbrella's landing whack.
	"duck": {"at": "impact", "range": 3.2, "arc": 360.0, "speed": 3.5, "lift": 0.25, "drain": 3.0},
	# Horn Beam: a shimmer of sparkles off her mane as she rears up; no drain.
	"unicorn": {"at": "start", "range": 2.0, "arc": 360.0, "speed": 3.0, "lift": 0.3, "drain": 0.0},
}

# --- The Light Signatures' own rules ------------------------------------------
# Power Chord (Jade Rabbit): after the first pulse (her Shockwave above, at the
# pop-up), each later pulse reaches this much further and shoves this much
# harder (m and m/s), so the sound pushes fighters further and further out.
# A pulse is a Shockwave (no parry turn-back, never a Smash); the pulses stop
# if she is knocked out of her chord. pulse_gap leaves a fighter shoved by one
# pulse time to land before the next.
const POWER_CHORD_RANGE_STEP := 1.2
const POWER_CHORD_SPEED_STEP := 1.25
const POWER_CHORD_FALLOFF_EDGE := 0.7  ## a pulse's strength at its edge (1 at her feet)
# Cheesy Scurry (Xiao Shu): a puddle of gooey cheese where the scurry starts.
# An opponent whose feet touch it (on the ground, not dodging or untouchable)
# walks at CHEESE_SLOW_MULT of its speed until CHEESE_SLOW_TIME after it last
# touched it. The mouse and its teammates are never slowed. The slow is the
# fighter's own synced state (Fighter.slow_time), applied in Fighter.step().
const CHEESE_RADIUS := 1.7       ## m, to the edge of a fighter's feet
const CHEESE_TIME := 5.0         ## seconds the puddle lasts
const CHEESE_SLOW_TIME := 2.0    ## seconds a touch keeps a fighter slowed
const CHEESE_SLOW_MULT := 0.5    ## walking speed while slowed
const CHEESE_MAX := 2            ## puddles one mouse can have down at once
# Ping-Pong Smash (Lily-Za): once the tongue has a fighter, the paddle smacks
# it back out along the lane (the way it came) as soon as its edge comes within
# PADDLE_REACH of the frog's, or, at PADDLE_LAST into the move, if it is within
# PADDLE_LATE_REACH by then; else the paddle swings at air. The smack is a
# Signature strike: a Parry turns it back on the frog. The tongue reels its
# catch in: while the pulled fighter flies (knockback, not a Smash) and is
# further than PADDLE_REEL_TO, it is kept coming at the frog fast enough to be
# there by PADDLE_REEL_BY into the move, so even a heavy one at full Balance
# from the lane's far end is within PADDLE_LATE_REACH for the late smack (and
# can still stand and Parry it). Armor, a rooted stance or a Dodge still beat
# the pull, and the reel lets go of a fighter struck again on the way or that
# starts its Recovery. Gongball's and Golf-Fu's balls are reeled the same way,
# dragged along the ground.
const PADDLE_REACH := 0.7
const PADDLE_LATE_REACH := 1.8
const PADDLE_LAST := 0.75
const PADDLE_REEL_TO := 1.2         ## m (edge to edge) the reel brings it within
const PADDLE_REEL_BY := 0.6         ## s into the move it should be there
const PADDLE_REEL_MIN_SPEED := 3.0  ## m/s toward the frog at least, so the flight never peters out short
const PADDLE_REEL_MAX_SPEED := 14.0  ## m/s the reel never pulls faster than (a late straggler does not snap in)
const PADDLE_CHARGE := 0.9
const PADDLE_POWER := 1.15
const PADDLE_DRAIN := 1.0
const PADDLE_LIFT := 0.55
# Umbrella Glide (Auntie Yaya): open, the umbrella holds her fall to this many
# m/s; landing (umbrella open or closed) whacks every fighter within
# UMBRELLA_WHACK_RANGE, a Signature strike, and her Shockwave follows.
const UMBRELLA_SINK := 1.1
## How far below the rim a knocked-off Auntie Yaya can still open her umbrella
## and float back, and keeps floating
## while it is open. She cannot be hit while gliding.
const UMBRELLA_RECOVER_MIN_Y := -10.0
const UMBRELLA_WHACK_RANGE := 1.9
const UMBRELLA_WHACK_CHARGE := 0.55
const UMBRELLA_WHACK_DRAIN := 0.8
const UMBRELLA_WHACK_LIFT := 0.7

# Combo (glossary: Combo): a Swing released as a tap (within COMBO_TAP_TIME of
# pressing, before it has really charged) is not a weak Swing but the first hit
# of the animal's own three-hit Combo. Pressing Swing again during a hit (it is
# buffered) or within COMBO_WINDOW after it throws the next hit; letting the
# window lapse, being hit, dodging, parrying, a Signature or holding Swing to
# charge ends it. Holding to charge still gives the usual charged Swing, spin
# or Flash Cut. Hits 1 and 2 are quick, mostly drain Balance and barely move
# anyone (so the next one still reaches, and they may whiff and still chain);
# hit 3 is the finisher that knocks back. Fighter.step() runs the timing and
# the steps (predicted, ADR 0003); RoundSim._combo() strikes (server). Each
# hit is a strike like a Swing's: a Parry turns it back (and ends the Combo),
# teammates are spared (ADR 0006), and it sweeps the Arena's props like a
# Swing of COMBO_PROP_CHARGE (COMBO_FINISH_PROP_CHARGE for the finisher).
## Released this soon after pressing Swing (s): a tap, so a Combo's first hit.
const COMBO_TAP_TIME := 0.17
## Seconds after a hit's recovery in which a press still throws the next hit.
const COMBO_WINDOW := 0.35
const COMBO_PROP_CHARGE := 0.1
const COMBO_FINISH_PROP_CHARGE := 0.5
## A whole Combo's three hits together drain less than this much Balance.
const COMBO_DRAIN_CAP := 30.0
## Each animal's Combo: its name and three hits, in order. Per hit:
##   startup, active, recovery  seconds: the wind-up (it strikes on the tick
##                    the startup ends), the blow held out, then the recovery
##                    before the next hit can come (the whole hit is locked).
##   range, arc       reach (m, to the target's edge) and degrees round facing.
##   step             metres stepped forward along facing during the startup.
##   knock            launch speed (m/s, before weight, Balance and the
##                    archetype's power) like a Swing's: one of minimum charge
##                    would be about 3.9, a half-charged one 6, a full one 9.
##   drain            Balance taken (a minimum-charge Swing would take about 10.5).
##   lift             knockback lift multiplier (the animal's Trait applies too).
## Flags: `pass` the step is a dash straight through the target (the fighter
## slips through fighters, no sumo shove), striking every opponent within
## `range` of its path; `back` knocks them along -facing (behind the dasher);
## `ahead` straight along facing instead of away from the striker; `pulse` a
## Shockwave after the strike (see SHOCKWAVES for its keys).
## Lights are quicker, Heavies slower and harder. A whole Combo drains about
## 20-30 Balance (a full charge takes 25; always under COMBO_DRAIN_CAP), but its
## finisher knocks back less than a half-charged Swing, so it wears Balance
## down rather than launching.
const COMBOS := {
	"panda": {"name": "Belly Bounce", "hits": [
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.6, "arc": 80.0, "step": 0.15, "knock": 1.2, "drain": 7.0, "lift": 0.4},
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.6, "arc": 80.0, "step": 0.15, "knock": 1.2, "drain": 7.0, "lift": 0.4},
		{"startup": 0.233, "active": 0.1, "recovery": 0.133, "range": 1.5, "arc": 120.0, "step": 0.45, "knock": 5.6, "drain": 11.0, "lift": 1.5}]},
	"bear": {"name": "Paw Swipe Flurry", "hits": [
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.9, "arc": 110.0, "step": 0.1, "knock": 1.3, "drain": 8.0, "lift": 0.4},
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.9, "arc": 110.0, "step": 0.1, "knock": 1.3, "drain": 8.0, "lift": 0.4},
		{"startup": 0.267, "active": 0.1, "recovery": 0.133, "range": 1.9, "arc": 70.0, "step": 0.3, "knock": 5.3, "drain": 12.0, "lift": 0.7}]},
	"rhino": {"name": "Horn Hook", "hits": [
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.4, "arc": 70.0, "step": 0.2, "knock": 1.4, "drain": 7.0, "lift": 0.4},
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 1.5, "arc": 70.0, "step": 0.1, "knock": 1.2, "drain": 7.0, "lift": 2.0},
		{"startup": 0.233, "active": 0.1, "recovery": 0.133, "range": 1.4, "arc": 90.0, "step": 1.0, "knock": 5.6, "drain": 11.0, "lift": 0.4, "ahead": true}]},
	"elephant": {"name": "Trunk Whip", "hits": [
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 2.4, "arc": 90.0, "step": 0.0, "knock": 1.2, "drain": 9.0, "lift": 0.4},
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 2.4, "arc": 90.0, "step": 0.0, "knock": 1.2, "drain": 9.0, "lift": 0.4},
		{"startup": 0.267, "active": 0.1, "recovery": 0.133, "range": 2.3, "arc": 180.0, "step": 0.0, "knock": 5.6, "drain": 11.5, "lift": 0.6}]},
	"tiger": {"name": "Claw Rake", "hits": [
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.7, "arc": 100.0, "step": 0.2, "knock": 1.2, "drain": 7.0, "lift": 0.4},
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.7, "arc": 100.0, "step": 0.2, "knock": 1.2, "drain": 7.0, "lift": 0.4},
		{"startup": 0.2, "active": 0.1, "recovery": 0.1, "range": 1.7, "arc": 360.0, "step": 0.0, "knock": 4.8, "drain": 9.5, "lift": 0.7}]},
	"monkey": {"name": "Staff Twirl", "hits": [
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 2.1, "arc": 40.0, "step": 0.15, "knock": 1.1, "drain": 6.5, "lift": 0.4},
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.8, "arc": 160.0, "step": 0.0, "knock": 1.3, "drain": 7.0, "lift": 0.4},
		{"startup": 0.233, "active": 0.1, "recovery": 0.1, "range": 1.4, "arc": 90.0, "step": 1.2, "knock": 5.0, "drain": 10.0, "lift": 1.2}]},
	"crane": {"name": "Wing Fan", "hits": [
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.6, "arc": 100.0, "step": 0.1, "knock": 1.1, "drain": 6.5, "lift": 0.4},
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.6, "arc": 100.0, "step": 0.1, "knock": 1.1, "drain": 6.5, "lift": 0.4},
		{"startup": 0.2, "active": 0.1, "recovery": 0.1, "range": 2.4, "arc": 50.0, "step": 0.2, "knock": 5.0, "drain": 11.0, "lift": 0.8}]},
	"kangaroo": {"name": "One-Two Tail Kick", "hits": [
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.5, "arc": 70.0, "step": 0.15, "knock": 1.0, "drain": 6.5, "lift": 0.4},
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.5, "arc": 70.0, "step": 0.15, "knock": 1.0, "drain": 6.5, "lift": 0.4},
		{"startup": 0.233, "active": 0.1, "recovery": 0.1, "range": 1.8, "arc": 90.0, "step": 0.0, "knock": 5.2, "drain": 11.0, "lift": 0.6}]},
	"rabbit": {"name": "Guitar Strum Combo", "hits": [
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.5, "arc": 60.0, "step": 0.15, "knock": 0.9, "drain": 6.0, "lift": 0.4},
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.5, "arc": 60.0, "step": 0.15, "knock": 0.9, "drain": 6.0, "lift": 0.4},
		{"startup": 0.167, "active": 0.1, "recovery": 0.1, "range": 1.6, "arc": 120.0, "step": 0.0, "knock": 4.4, "drain": 8.5, "lift": 0.6,
			"pulse": {"range": 2.8, "arc": 120.0, "speed": 3.0, "lift": 0.2, "drain": 2.5}}]},
	"mouse": {"name": "Nibble Dash", "hits": [
		{"startup": 0.067, "active": 0.033, "recovery": 0.067, "range": 1.1, "arc": 70.0, "step": 0.1, "knock": 0.7, "drain": 6.0, "lift": 0.3},
		{"startup": 0.067, "active": 0.033, "recovery": 0.067, "range": 1.1, "arc": 70.0, "step": 0.1, "knock": 0.7, "drain": 6.0, "lift": 0.3},
		{"startup": 0.133, "active": 0.067, "recovery": 0.133, "range": 0.35, "arc": 0.0, "step": 2.4, "knock": 4.6, "drain": 8.5, "lift": 0.5,
			"pass": true, "back": true}]},
	"frog": {"name": "Ping, Pong, Smash", "hits": [
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.5, "arc": 80.0, "step": 0.1, "knock": 0.9, "drain": 6.0, "lift": 0.4},
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.5, "arc": 80.0, "step": 0.1, "knock": 0.9, "drain": 6.0, "lift": 0.4},
		{"startup": 0.167, "active": 0.1, "recovery": 0.1, "range": 1.6, "arc": 110.0, "step": 0.2, "knock": 5.0, "drain": 9.5, "lift": 0.5}]},
	"duck": {"name": "Umbrella Scolding", "hits": [
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.8, "arc": 40.0, "step": 0.1, "knock": 1.0, "drain": 6.0, "lift": 0.4},
		{"startup": 0.067, "active": 0.067, "recovery": 0.067, "range": 1.8, "arc": 40.0, "step": 0.1, "knock": 1.0, "drain": 6.0, "lift": 0.4},
		{"startup": 0.167, "active": 0.1, "recovery": 0.1, "range": 1.7, "arc": 140.0, "step": 0.1, "knock": 4.8, "drain": 9.5, "lift": 0.6}]},
	# Princess Sparkle: two horn pokes, then she dashes straight through and
	# ends up behind them, launching them back the way she came (a turnaround).
	"unicorn": {"name": "Poke, Poke, Prance", "hits": [
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.7, "arc": 50.0, "step": 0.15, "knock": 1.1, "drain": 6.5, "lift": 0.4},
		{"startup": 0.1, "active": 0.067, "recovery": 0.1, "range": 1.7, "arc": 50.0, "step": 0.15, "knock": 1.1, "drain": 6.5, "lift": 0.4},
		{"startup": 0.167, "active": 0.1, "recovery": 0.133, "range": 0.4, "arc": 0.0, "step": 3.0, "knock": 5.0, "drain": 10.0, "lift": 0.6,
			"pass": true, "back": true}]},
}


static func archetype(name: String) -> Dictionary:
	return ARCHETYPES.get(name, ARCHETYPES["medium"])


static func clean_archetype(name: String) -> String:
	return name if ARCHETYPES.has(name) else "medium"


static func clean_animal(name: String) -> String:
	return name if ANIMALS.has(name) else DEFAULT_ANIMAL


static func animal(name: String) -> Dictionary:
	return ANIMALS[clean_animal(name)]


## The name players see for an animal's fighter (its "title" in ANIMALS).
## The fighter's one-line boast, shown under its name on the select screen.
static func tagline_of(animal_name: String) -> String:
	return String(animal(animal_name).get("tagline", ""))


static func title_of(animal_name: String) -> String:
	return String(animal(animal_name).get("title", animal_name.capitalize()))


## Seconds into a Round's fight that Sudden death starts, for Rounds played
## with `stocks` Stocks each (SUDDEN_DEATH_PER_STOCK per Stock past the first).
static func sudden_death_at(stocks: int) -> float:
	return SUDDEN_DEATH_AT + SUDDEN_DEATH_PER_STOCK * float(maxi(0, stocks - 1))


## Whether an animal is the secret Fighter, hidden until a player unlocks it.
static func is_secret(animal_name: String) -> bool:
	return bool((ANIMALS.get(animal_name, {}) as Dictionary).get("secret", false))


## The animals a fighter select offers and a Bot may pick, in ANIMALS order:
## the secret ones only if `unlocked`.
static func pickable_animals(unlocked := false) -> Array[String]:
	var out: Array[String] = []
	for a: String in ANIMALS:
		if unlocked or not is_secret(a):
			out.append(a)
	return out


## Whether this animal holds no Club: the horn on its head is its Club (HORN_CLUB).
static func horn_is_club(animal_name: String) -> bool:
	return String((ANIMALS.get(animal_name, {}) as Dictionary).get("club", "")) == HORN_CLUB


static func archetype_of(animal_name: String) -> String:
	return String(animal(animal_name)["archetype"])


## An animal's trait multiplier for one of TRAIT_MODS: 1.0 if its trait does
## not touch it. An unknown animal (or "") has no trait.
static func trait_mod(animal_name: String, key: String) -> float:
	if not ANIMALS.has(animal_name):
		return 1.0
	return float((ANIMALS[animal_name]["mods"] as Dictionary).get(key, 1.0))


## An animal's signature (see SIGNATURES); {} for an unknown animal.
static func signature(animal_name: String) -> Dictionary:
	return SIGNATURES.get(animal_name, {})


## Seconds of start-up invincibility of an animal's Signature (SIG_IFRAMES,
## or its own `iframes`); 0 without a Signature or for a "buff".
static func sig_iframes(animal_name: String) -> float:
	var s := signature(animal_name)
	if s.is_empty() or String(s.get("kind", "")) == "buff":
		return 0.0
	return float(s.get("iframes", SIG_IFRAMES))


## Seconds into an animal's Signature until which it has Armor (see
## SIG_ARMOR_DRAIN_MULT): its own `armor_until`, or by kind. 0 = none.
static func sig_armor_until(animal_name: String) -> float:
	var s := signature(animal_name)
	if s.has("armor_until"):
		return float(s["armor_until"])
	match String(s.get("kind", "")):
		"strike":
			return float(s.get("windup", 0.0))
		"flurry":
			if float(s.get("hop_time", 0.0)) > 0.0:
				return float(s.get("crouch", 0.0)) + float(s["hop_time"])  # the bound; the flurry is open
			var blows: Array = s.get("blows", [])
			return float((blows.back() as Dictionary)["at"]) if not blows.is_empty() else 0.0
		"dash", "bounce", "leap":
			return float(s.get("time", 0.0))
		"beam":
			return float(s.get("windup", 0.0))  # rearing up; the beam itself is open
	return 0.0


## An animal's signature shockwave (see SHOCKWAVES); {} if it has none.
static func shockwave(animal_name: String) -> Dictionary:
	return SHOCKWAVES.get(animal_name, {})


static func clean_arena(id: String) -> String:
	return id if ARENAS.has(id) or is_golf_fu_hole(id) or id == MODE_GONG_GOLF or is_boss_arena(id) \
		else DEFAULT_ARENA


## Whether this arena is a Boss's own (BOSSES), fought only in Boss Rush.
static func is_boss_arena(id: String) -> bool:
	for b: String in BOSSES:
		if String(BOSSES[b]["arena"]) == id:
			return true
	return false


## What a mode fights ("" outside Boss Rush): the Room's choice, a Boss id or
## BOSS_LADDER (clean_boss).
static func boss_of_mode(mode: String, choice := "") -> String:
	return clean_boss(choice) if mode == MODE_BOSS_RUSH else ""


## A Room's Boss choice: a Boss id (one Boss alone, for practice) or
## BOSS_LADDER, which anything else falls back to.
static func clean_boss(id: String) -> String:
	return id if BOSSES.has(id) else BOSS_LADDER


## A ladder's starting rung: an index into BOSS_ORDER (0 for the first Boss).
static func clean_rung(rung: int) -> int:
	return clampi(rung, 0, BOSS_ORDER.size() - 1)


## Seconds of the Giant AI's opening speech (AI_SPEECH), all lines.
static func ai_speech_time() -> float:
	var total := 0.0
	for line: Dictionary in AI_SPEECH:
		total += float(line["time"])
	return total


## Master Eight-Iron's Taunt line n of moment m (a key of OCTOPUS_TAUNTS):
## "" if there is no such line.
static func octopus_taunt_text(m: String, n: int) -> String:
	var lines: Array = OCTOPUS_TAUNTS.get(m, [])
	return String(lines[n]) if n >= 0 and n < lines.size() else ""


## The Giant AI's Taunt line n of moment m (a key of AI_TAUNTS, or an animal
## of AI_TAUNTS_ANIMAL), about a fighter of `animal` ("" for none), with
## `pool` team Stocks left: "" if there is no such line.
static func ai_taunt_text(m: String, n: int, animal: String, pool: int) -> String:
	var lines: Array = AI_TAUNTS.get(m, AI_TAUNTS_ANIMAL.get(m, []))
	if n < 0 or n >= lines.size():
		return ""
	var title := String(ANIMALS.get(animal, {}).get("title", "Somebody"))
	return String(lines[n]).format({"title": title, "pool": pool})


## A Boss's entry in BOSSES; {} for an unknown id.
static func boss(id: String) -> Dictionary:
	return BOSSES.get(id, {})


## The Boss fought on this arena ({} if none): its BOSSES entry.
static func boss_of_arena(arena_id: String) -> Dictionary:
	for b: String in BOSSES:
		if String(BOSSES[b]["arena"]) == arena_id:
			return BOSSES[b]
	return {}


## Seconds from a gimmick family saying go (a "timed" bot_shot) to a Golf-Fu
## bot's ball leaving, for a Swing let go at this charge.
static func golf_fu_bot_lead(charge: float) -> float:
	return GOLF_FU_BOT_LEAD_TAP if charge <= 0.0 else GOLF_FU_BOT_LEAD + charge * GOLF_FU_BOT_LEAD_PER_CHARGE


## The ticks a Golf-Fu bot holds Swing after its press for a Swing of about
## charge `power` (it lets go at that many ticks' charge), for a fighter
## charging in `charge_time` s, with a Combo or not: the nearest that is
## neither a tap (a Combo's first hit: let go within COMBO_TAP_TIME) nor at
## the halfway mark (projectile_ready), nor a full charge (a spin) unless
## `power` is one. BotBrain and the gimmick families' bot timing share it.
static func golf_fu_bot_swing_ticks(power: float, charge_time: float, combo: bool) -> int:
	var per_tick := DT / charge_time
	var least := ceili((COMBO_TAP_TIME + 0.0001) / DT) - 1 if combo else 0
	var most := ceili(1.0 / per_tick) if power >= FULL_CHARGE else floori(GOLF_FU_BOT_CHARGE_MAX / per_tick)
	var aim := clampi(roundi(power / per_tick), least, most)
	for step in most + 1:
		for k: int in [aim - step, aim + step]:
			if k >= least and k <= most and not projectile_ready(k * per_tick, charge_time):
				return k
	return most


## The charge a Swing (or a kick) is let go at for the ball to leave at
## `speed` m/s, by a fighter of this power (Golf-Fu's ball: GolfFu.kick_ball).
## Not clamped: below 0 no Swing is that soft.
static func golf_fu_charge_for_speed(speed: float, power: float) -> float:
	return (speed / sqrt(power) - PROP_KICK_MIN) / (PROP_KICK_SPIN - PROP_KICK_MIN)


static func projectile_ready(charge: float, charge_time: float) -> bool:
	return absf(charge - PROJECTILE_CHARGE) * charge_time <= PROJECTILE_WINDOW + 0.0001


## A room's arena choice: an arena id or RANDOM_ARENA.
static func clean_arena_choice(id: String) -> String:
	return id if ARENAS.has(id) or id == RANDOM_ARENA else DEFAULT_ARENA


## An animal's Combo (see COMBOS); {} for an unknown animal.
static func combo(animal_name: String) -> Dictionary:
	return COMBOS.get(animal_name, {})


## Hit n (1 = the first, 3 = the finisher) of an animal's Combo; {} if none.
static func combo_hit(animal_name: String, n: int) -> Dictionary:
	var hits: Array = combo(animal_name).get("hits", [])
	return hits[n - 1] if n >= 1 and n <= hits.size() else {}


## How many hits an animal's Combo has (0: none).
static func combo_hits(animal_name: String) -> int:
	return (combo(animal_name).get("hits", []) as Array).size()
