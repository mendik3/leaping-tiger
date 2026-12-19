# Golf-Fu course redesign

Designed 2026-12-19 from the user's decisions, passed on by the coordinator: every hole winds, lengths run from 130 to 300 m, obstacles hit fighters as well as balls, holes can be picked in the Room, and the obstacle list is theirs. Their playtest of Serpent Switchback with four fighters added more: ~9 m was too cramped. They want wide and narrow stretches mixed, and above all wide starts where the opening scrum is a deliberate fight that a player can choose to avoid. Later still: start areas no wider than the tee line needs (16 m), fighters on the tee just out of each other's full-charge Swing, and a 4 s Golf-Fu respawn (the user's own changes, not yet in `main` when this was written). The game designer never spoke with the user directly, so every call left to the user is in **Open questions** with a recommendation.

Sketches (to scale, with the leg gap and lengths checked by the script that draws them): `docs/golf-fu-sketches/overview.png` shows all holes at one scale, and `hole-N-*.png` has one sheet per hole. Run `python3 tools/golf_fu_sketch.py` to redraw them and re-run the checks. The script holds every waypoint, width, height and obstacle position below, so a builder can copy them.

## The course at a glance

Six holes replace all eight of today's. Three names are kept: Bamboo Bend, Dragon Spine and Waterfall Run. Lantern Banks and Cloud Stair keep their names with new layouts. Serpent Switchback, Pagoda Spiral and Ember Links go. The Switchback's hairpin climb lives on in Thunder Drums and Cloud Stair, the pagoda stands at the top of Cloud Stair, and the embers light Dragon Spine.

| # | Hole | Path | Time limit | Built round | Twist | Difficulty |
|---|------|-----:|-----------:|-------------|-------|:---:|
| 1 | Bamboo Bend | 151 m | 150 s | Mook jongs (wooden dummies) | a mook jong guards the cup | 1 |
| 2 | Lantern Banks | 190 m | 175 s | Stream channel, koi ponds | the stream is a fast lane that ends in a pond | 2 |
| 3 | Thunder Drums | 144 m | 140 s | Taiko drums | drum hops skip whole hairpins (short hole) | 3 |
| 4 | Dragon Spine | 244 m | 205 s | Dragon-mouth tunnel, narrow ridge | the mouth skips 115 m, but your fighter still runs it | 3 |
| 5 | Waterfall Run | 275 m | 225 s | Bamboo water wheels, streams | ride the stream through the wheel or take the dry lane | 4 |
| 6 | Cloud Stair | 297 m | 240 s | Fork: Planks or the long road; Risers | two Planks across the void cut ~50-60 m each | 5 |

- **Length mix:** short, medium, short, long, long, longest: 1,301 m in all. Hole 3 is the breather and is short; its drums make up for that.
- **Difficulty curve:** obstacles first teach one idea at a time (a striker, then water, then flight). The second half combines them, and the course ends on the riskiest choice.
- **Course time:** the limits add up to 18 min 55 s. A typical course should run 11-14 min, because a hole ends when the first ball drops. That is long for a party game, so the hole picker matters; see Open question 1.
- **Every hole stands alone** for the Room's hole picker. Each has its own mood, its own main obstacles and its own opening, and nothing carries over between holes.
- **Time limits** are rough: about 60 s plus 0.6 s per metre of path. Walking a 300 m path at medium speed takes about 55 s, and a full Swing rolls a ball about 40 m on the flat, so a 300 m hole takes roughly 10-12 strokes.

## Course-wide rules (new)

### Wide starts and the opening scrum
- **The tee box is exactly as wide as the tee line needs, no wider.** Neighbours on the tee line now stand just out of each other's full-charge Swing: `GolfFu.strike_reach` plus a radius plus `GOLF_FU_TEE_MARGIN` (0.25 m), about 3.4-4.5 m apart depending on the animals (the user's change). Four fighters span roughly 11-13.5 m. With `GOLF_FU_TEE_RAIL` (1.3 m) each side, that comes to 16 m for the widest line (half-width 8.0). Every sketch's tee box is 16 m wide for its first ~8 m.
  - A builder should compute the tee width from the widest four-fighter line, rather than type 16. A test should check that every hole's tee holds it.
- **After the tee, the opening stretch is 12 m wide** (half-width 6) for about 20-30 m, then narrows to 9 m. Later stretches range from 6 m (chokepoints and risky lines) to 13 m (corners with water) and 10-11 m on greens.
- **The opening scrum is deliberate.** Everyone starts just out of Swing reach of their neighbours, so the first step decides whether you swing at your ball or at a rival. The 12 m stretch past the tee is roomy enough that strikes there mostly drain Balance and delay rivals rather than ring them out. The first player out of the scrum leads the race.
- **Every hole has a way out of the scrum**, each with its own price:

| Hole | Way out | Price |
|------|---------|-------|
| Bamboo Bend | a quiet lane behind a row of bamboo clumps | it ends in sand |
| Lantern Banks | tee into the stream and ride away | it pours into a koi pond |
| Thunder Drums | hop straight off the tee lawn on a drum | a miss loses the ball |
| Dragon Spine | a quiet lane outside a row of basalt spires | narrower, and a Slider waits |
| Waterfall Run | tee into the stream down the middle | it ends in a plunge pool |
| Cloud Stair | the first Plank, straight from the tee lawn | no rails |

### Splash: the lost-ball rule (new)
A ball that drops into a koi pond or a plunge pool, falls off a Plank, or flies off the course and lands in the void, comes back to the spot it was last struck from. It comes back still, after a short splash or puff of about 0.6 s, with +1 stroke.

The ball's owner keeps playing, so the real cost is the time and ground lost. Strokes decide nothing in a race today (Open question 2).

### Ring-out return closes a shortcut (rule change)
- **Today's problem:** a fighter rung out comes back beside its own ball after `GOLF_FU_RESPAWN_TIME` (now 4 s, up from 3). On long holes that is a shortcut: after a long shot, step off the rail and reappear by your ball in about 5.6 s (fall plus 4 s) instead of walking 40 m or more. Tunnels and drums would make it worse.
- **Proposal:** a fighter still comes back beside its own ball, but no sooner than it could have walked there. The delay is the larger of `GOLF_FU_RESPAWN_TIME` and the path distance from where it went off to its ball divided by `GOLF_FU_RETURN_WALK` (5.5 m/s, a medium walk). Path distance is measured along the path, using the Plank-aware progress described under Engine changes.
- Being knocked off still costs at least 4 s. Jumping off is never faster than walking.

### Obstacles that hit fighters
- The mook jong's arms and the water wheel's paddles are **Hazard strikes**. Each one drains Balance and knocks back by a fixed amount, without the Golf-Fu fighter multiplier, and a hit on a fighter at zero Balance is a Smash. That makes "drain a rival, then shove them into the arms" a real play.
- A Dodge passes through either one.
- Their arm tips and paddles stay at least 1 m inside the rails, and they knock along their sweep or the flow, not across the fairway, so on their own they rarely ring out a fighter with Balance left. Sliders keep today's rule: 2 m clear of the rails, which on a 9 m stretch leaves them only about 1.5 m of travel each way.
- Streams push fighters, ponds splash them out (a Ring-out), drums bounce them, and the dragon's head and tail are solid.

## The holes

Positions are path coordinates, which is how the sketch script places everything: **s** m along the path from the tee end, and **across** m from the centreline (+ is the golfer's right as they play). The sheets show the camera's view: the camera looks from the bottom of the page.

### 1. Bamboo Bend: 151 m, 150 s
- **Mood:** misty jade dawn in a bamboo grove. Low sun, gold shafts through the stalks, birds lifting from the canopy, soft greens and creams.
- **Shape:** a lazy S, almost flat, with a soft 0.6 m hump in the middle. A 16 m tee box, a 12 m opening lawn, narrowing to 9 m by s 46, a 6 m **bamboo gate** neck at s 108, and an 11 m green.
- **Obstacles:**
  - Mook jong A in the middle of the fairway on the diagonal (s 60, arm sweep 2.4 m): go round it either side.
  - Mook jong B beside the cup (s 146, across -1.8, sweep 2.3 m): its arms sweep over the cup, and the arm tips stay 1 m inside the rail.
  - A row of three bamboo clumps (Bumpers) at s 12-28, across -2.5, splits the opening lawn. The quiet lane behind it narrows from 4.3 m to 2.5 m, room for one fighter and a ball.
  - Two more clumps, and sand at s 33-41 (the end of the quiet lane) and at s 117-124.
- **Twist:** the guarded cup, classic minigolf windmill timing. Putt between the arms.
- **Climbs and drops:** barely any. This is the teaching hole.
- **Fighting:**
  - The opening scrum on the right of the bamboo row.
  - Mook jong A: drain a rival, then knock them into its arms.
  - The bamboo gate, where everyone funnels.
  - The green, where a rival waiting for the arms is a target.
- **Bots:** walk round each mook jong outside its sweep (post plus arm plus own radius plus 0.3 m). On the green, wait for the gap between arms before putting; this needs the arms' angle as a pure function of the clock (and of Parry reversals). Lining up near the bamboo row is fine.

### 2. Lantern Banks: 190 m, 175 s
- **Mood:** warm lantern-lit evening in a palace garden. Red paper lanterns with their reflections in still koi water, willows, a moon gate at the green, fireflies.
- **Shape:** a big horseshoe, nearly flat (0-0.4 m).
  - The 16 m tee box and 12 m opening terrace run along the back, then a wide right-hand corner opens to 13 m round the first koi pond.
  - The front leg runs back to a 6.4 m **causeway** (s 174) and a small 10 m green.
- **Obstacles:**
  - The stream channel runs along the right of the first leg (s 8-86, across +2 to +4.2) and pours into koi pond 1. The pond fills the inside of the corner (s 94, across +3.3, radius 3).
  - Koi pond 2 guards the green's left (s 181, radius 1.5).
  - Stone lanterns (Bumpers), a Riser on the corner's outside lane, a Slider across the front leg (s 140), and sand.
- **Twist:** the stream is a fast lane. A ball in it rides at 4.5 m/s toward pond 1, so a player can tee into it and walk alongside. It has to be struck out before the corner or it Splashes.
- **Climbs and drops:** none to speak of. Water does the work.
- **Fighting:**
  - The opening scrum.
  - The corner's dry outside lane, where everyone squeezes past the pond and a Riser rises.
  - The causeway, where a knock into pond 2 is a splash Ring-out.
- **Bots:** treat ponds as off the floor, both for aim (`clear_line` must fail through a pond) and for walking. Don't aim along the stream unless the next aim point lies before its end. Strike a ball out of the stream before s 80.

### 3. Thunder Drums: 144 m, 140 s (short hole)
- **Mood:** festival afternoon at a drum temple. Red-lacquer drum towers, long banners, paper streamers, warm orange haze, distant fireworks puffing.
- **Shape:** a tight Z of three terraces climbing away from the camera, at 0 m, 1.2 m and 2.4-2.6 m, joined by two hairpins.
  - A 16 m tee box and a 12 m tee lawn, the middle terrace 8 m, the top 9-10 m.
  - The legs are 18 m and 15 m apart, centre to centre.
- **Obstacles:** three taiko drums.
  - Drum A sits on the tee lawn's left edge (s 13, across -4.2), about 9 m from the tee line. It throws a ball north over the gap onto the middle terrace (landing near s 92), which skips the first hairpin.
  - Drum B is on the middle terrace's right edge at its far end (s 95). It throws onto the start of the top terrace (near s 119), which skips the second hairpin.
  - Drum C is in the middle of the top terrace (s 125) and hops a ball over the Slider that guards the green (s 131).
  - The script checks both throws with a 16 m/s pop and gravity 30: about 1 s in the air. Drum A lands for a ball reaching it at 10.7-17 m/s; a ~13.5 m/s tee shot (half to three-quarter charge) gets there at about 12. Drum B lands for 8.9-16.5 m/s.
  - Bumpers sit at the hairpin apexes.
- **Twist:** the short hole is all flight. Each drum has a set throw line (it is tilted toward its landing), so getting there is about power, not aim: roll onto the skin too softly and the ball drops into the gap (Splash); too hard and it overshoots off the far rail. Fighters can't take the drums' shortcut, so a drum shot leaves your fighter running the hairpin.
- **Climbs and drops:**
  - Both hairpins climb 1.2 m.
  - A ball that misses up a hairpin ramp rolls back.
- **Fighting:**
  - The opening scrum, and the queue at drum A, where knocking a player off its line is the whole fight.
  - The landing zones on the middle terrace: balls drop in among fighters walking round.
- **Bots:** play the road (no drums) at first. Harder bots may use drum C, which is the safe one. Drums A and B need the bot to aim at a spot across the fairway at a set speed. That fits `BotBrain` aiming, but it is new code.

### 4. Dragon Spine: 244 m, 205 s
- **Mood:** ember twilight on volcanic heights. Basalt cliffs, glowing lava seams far below, ash drifting. A great stone dragon lies coiled in the void inside the course, its head by the second leg and its tail by the green.
- **Shape:** an inward coil (counter-clockwise on the page).
  - A 16 m tee box, a 12 m plaza, then a 9 m first leg east.
  - An 8 m second leg climbing north, then **the spine**: a 7 m ridge, the highest leg at 3.2 m, with four knobs (mounds) along it.
  - A crest at s 190 where balls fly, then down onto the 10 m final leg inside the coil.
- **Obstacles:**
  - The **dragon mouth** on the second leg's inside (s 97, across -2.2), facing down the fairway. Its jaws open and shut on a cycle.
  - The tail on the final leg (s 214, across +2.2) spits the ball out along the fairway about 25 m from the cup. That skips about 115 m of path.
  - A Slider sweeps in front of the mouth (s 91), and another crosses the first leg (s 50).
  - Basalt spires (Bumpers) at s 10-26, across +2.5, make the quiet lane (4.5 m narrowing to 2.7 m). A Riser and sand by the green.
- **Twist:** the tunnel saves strokes, not the walk. Your fighter still runs the coil (about 21 s), while rivals play it and can strike you on the spine. Bench it: done well it should save 10-15 s, not more.
- **Climbs and drops:** 0 to 3.2 m up the second leg and onto the spine, then a 2 m drop over the crest.
- **Fighting:**
  - The opening scrum.
  - The mouth: whoever is lining up a putt into it is a sitting target.
  - The spine: narrow, high, no room. Being knocked off here is the classic Ring-out.
- **Bots:** first version ignores the mouth (it is a solid Bumper to them). Later, a bot whose ball sits within about 8 m straight in front of an open mouth putts into it. Walking the spine, keep to the middle.

### 5. Waterfall Run: 275 m, 225 s
- **Mood:** bright mountain noon at a bamboo mill. White falls, rainbow spray over the cascades, pines, prayer flags, the wheels' steady creak and splash.
- **Shape:** a long meander down the mountain toward the camera, from a spring terrace at 6.5 m to a pool green at 0 m.
  - A 16 m tee box, a 12 m spring terrace, then 10 m below it.
  - Two cascades (steep drops at s 75-95 and s 165-200) where balls fly.
- **Obstacles:**
  - Stream 1 runs down the middle of the spring terrace and the first cascade (s 6-104) into plunge pool 1.
  - Stream 2 is on the right of the middle leg (s 118-160), with **water wheel 1** over it (s 136) and plunge pool 2 at its end.
  - Stream 3 is on the right of the last leg (s 210-262), with **water wheel 2** (s 236) and a pond by the cup.
  - Each wheel covers the stream lane only. The dry lane beside it is always open but slower, with no carry and with mossy rocks (Bumpers) and sand.
- **Twist:** two lanes on every leg. The wet lane carries your ball fast through the wheel's gate if you time the paddles; a paddle coming down bats it on. The dry lane is safe and slow.
- **Climbs and drops:**
  - 6.5 m down in all.
  - The cascades fling balls: a hard shot down the first cascade can overshoot the corner and bounce off the rail.
- **Fighting:**
  - The opening scrum on the spring terrace.
  - The wheel gates: knock a rival into the paddles, or stand in the wet lane to block it and get batted.
  - The pool green.
- **Bots:**
  - Walk the dry lane past a wheel.
  - Aim through the gate only when it will be open as the ball arrives (a pure function of the clock); otherwise aim down the dry lane.
  - Get a ball out of a stream before its pool.
  - Stream drift needs the walk code to lean against the flow.

### 6. Cloud Stair: 297 m, 240 s
- **Mood:** golden sunset above a sea of clouds. Cranes flying past, bronze bells on the rails, a red pagoda at the top beside the green, the far peaks pink.
- **Shape:** a four-leg zig-zag climbing away from the camera, 0 m to 5 m.
  - The legs climb gently and the hairpins flatten, so points across the gap are within about 1.3 m of each other in height.
  - A 16 m tee box, a 12 m tee lawn, 8-9 m legs, an 11 m summit green.
- **The fork:** the long, safe road and two **Planks**.
  - The road takes the hairpins, each with a Riser on its apex (s 76, 155, 235), plus Sliders across the second and third legs.
  - The risky line takes the Planks.
- **Planks:**
  - Plank 1 runs from the tee leg (s 42) to the second leg (s 109). It is 18 m long, crosses ~9.5 m of void, climbs 1.3 m and saves 49 m.
  - Plank 2 runs from the third leg (s 196) to the last (s 274). It is 16 m long, climbs 1.2 m and saves 61 m.
  - Both are 2.6 m wide with no rails.
- **Twist:** a ball rolled straight along a Plank arrives far ahead. A ball that drifts off falls (Splash). Fighters can walk the Planks too, so they are the fastest way up and also a sumo bout on a plank.
- **Climbs and drops:** a steady 5 m climb. Uphill putts on the Planks need pace, or they roll back.
- **Fighting:**
  - The opening scrum.
  - Both Planks: a knock off one is a Ring-out.
  - The Riser hairpins, where road-takers bunch up.
- **Bots:** the road only, at first; `sight_ahead` must not see along a Plank. Later, a bot lined up square with a Plank's start may roll it at a set pace. Walking bots stay off Planks.

## The new obstacles

All of their motion is a pure function of the hole's clock, like Risers and Sliders today. The only exceptions are the mook jong's Parry reversals, a ball's tunnel trip and each ball's last stroke spot, which are kept as script variables in `GolfFu` (ADR 0011). Values are **starting points** to tune, to become `rules.gd` tunables with these names.

### Koi pond
- **What it is:** a round water hole in the fairway, with koi under the surface.
- **Balls:** a ball whose centre rolls in Splashes, by the lost-ball rule.
- **Fighters:** the water is not floor. A fighter who goes in splashes down and is rung out at once (no 18 m fall). It comes back by the Golf-Fu return rule.
- **Tunables:** `GOLF_FU_SPLASH_TIME` 0.6 s.
- **Layout data:** `ponds: [Vector3(x, z, radius)]`.
- **Telegraph:** the water itself, with lily pads on its rim.

### Stream channel
- **What it is:** a flush strip of running water along the fairway, flowing one way.
- **Balls:** a ball in the strip has its velocity eased toward the flow, at `GOLF_FU_STREAM_SPEED` 4.5 m/s with `GOLF_FU_STREAM_GRIP` 3 per s. A struck ball still leaves it at full speed.
- **Fighters:** pushed along it through `Hazard.drift`, at `GOLF_FU_STREAM_PUSH` 2.0 m/s. That is slow wading against the flow, quick going with it.
- **Layout data:** `streams: [[s from, s to, across from, across to]]`, flowing toward the cup.
- **Telegraph:** the flow arrows painted in the water, and foam.

### Dragon mouth (tunnel; balls only)
- **What it is:** a stone dragon's head at the fairway's edge, and its tail elsewhere on the hole.
- **The jaws:** they open for `GOLF_FU_JAWS_OPEN` 2.6 s and shut for `GOLF_FU_JAWS_SHUT` 1.4 s. Shut, the head is a solid Bumper.
- **Balls:**
  - A rolling ball that enters the open mouth (centre within its `GOLF_FU_MOUTH_WIDTH` 1.6 m opening, moving into it) is swallowed.
  - It is hidden and can't be struck for `GOLF_FU_TUNNEL_TIME` 2.5 s.
  - Then the tail spits it out along the path at `GOLF_FU_TUNNEL_EXIT` 7 m/s.
  - Several balls may ride at once.
  - At the time limit, a swallowed ball counts as if it were at the tail.
- **Fighters:** the head and tail are solid, nothing more.
- **Telegraph:**
  - The jaws visibly close, and the eyes glow 0.5 s before they shut.
  - A smoke puff from the tail's nostrils (sic: the tail's vent) 0.5 s before a ball comes out.
  - A rumble travels along the body while a ball rides.
- **Layout data:** `tunnels: [[mouth s, mouth across, tail s, tail across, phase s]]`.

### Taiko drum
- **What it is:** a big drum laid flat and flush in the fairway.
- **Balls:**
  - A ball rolling onto the skin faster than `GOLF_FU_DRUM_MIN` 3 m/s pops up at `GOLF_FU_DRUM_POP` 16 m/s (about 1 s in the air, apex about 4 m). It keeps its speed along the ground, but along the drum's **throw line**, which is fixed per drum (the drum is tilted toward its landing; a drum with no throw line, such as drum C, keeps the ball's own heading).
  - At 12 m/s of pop, a ball would carry only 7-8 m, short of every landing, so the pop has to be about 16.
  - A ball flying above the rail top (`GOLF_FU_RAIL_TOP` 0.35 m) crosses the rail, and the void beyond (engine change).
  - A ball that lands on no floor Splashes.
- **Fighters:** stepping on the skin bounces a fighter straight up, a hop of about 1.2 m with no Balance lost (`GOLF_FU_DRUM_HOP` 8 m/s). A fighter knocked onto it bounces higher. Each drum hop sounds a BOOM.
- **Layout data:** `drums: [[x, z, radius, throw direction or none]]`.
- **Telegraph:** the skin ripples and a deep boom plays.

### Bamboo water wheel
- **What it is:** a wheel over a stream lane, its axle across the fairway. The stream turns it.
- **The gate:** its paddles dip into a gate strip `GOLF_FU_WHEEL_GATE` 1.6 m deep. A paddle is down for `GOLF_FU_WHEEL_DOWN` 0.5 s of every `GOLF_FU_WHEEL_BEAT` 1.4 s.
- **Balls:**
  - A ball meeting a down paddle bounces back upstream, like off a Bumper.
  - A ball in the gate as a paddle comes down is batted on downstream at `GOLF_FU_WHEEL_BAT` 9 m/s.
- **Fighters:**
  - A fighter in the gate as a paddle comes down takes a Hazard strike downstream: knock `GOLF_FU_WHEEL_KNOCK` 7 m/s and drain `GOLF_FU_WHEEL_DRAIN` 15.
  - A down paddle is a wall.
  - A Dodge passes through.
- **Layout data:** `wheels: [[s, across from, across to, phase s]]`.
- **Telegraph:** the turning wheel, water sheeting off each paddle before it dips, and the creak-and-slap rhythm.

### Mook jong (wooden dummy)
- **What it is:** a wooden post with three arms spinning round it, one turn per `GOLF_FU_JONG_TURN` 4 s.
- **Balls:** the post is a Bumper (radius 0.5 m). The arms sweep low, between ball height and knee height, and bat a ball off at the arm's speed plus `GOLF_FU_JONG_BAT` 4 m/s.
- **Fighters:**
  - An arm is a Hazard strike along its sweep: knock `GOLF_FU_JONG_KNOCK` 6 m/s and drain `GOLF_FU_JONG_DRAIN` 12.
  - A Dodge passes through.
  - **A Parry on an arm reverses the mook jong's spin.** It counts as a successful Parry, and the fighter takes nothing. That is what the real thing is for, and it lets a player turn the cup guard against a rival's putt.
- **Layout data:** `jongs: [Vector4(x, z, sweep radius, phase)]`.
- **Telegraph:** the arms are always visible and turn at a steady pace, with a wooden clack per pass. A reversal gives a loud crack and a dust puff.

### Plank (the fork's short, risky route)
- **What it is:** a straight wooden plank from one leg to a later leg across the void, `GOLF_FU_PLANK_HALF` 1.3 m half-width, with no rails.
- **Balls:** a ball rolls on it like any floor, and its height rises evenly between its ends. A ball off its sides falls and Splashes.
- **Fighters:** it is floor. Walking off its side is a fall like any rim.
- **Layout data:** `planks: [[s from, s to]]`.

Existing Bumpers, Risers, Sliders, sand and mounds stay as they are, placed by path coordinates.

## Engine changes

1. **Variable width (`widths`, one per waypoint, eased like `heights`).**
   - Every use of `half_width(spec)` becomes the width at the nearest centreline point: `on_floor`, `under_floor`, `ledge_spot`, `_confine_ball`, the tee line's fit, `clear_line`, bot walking and the camera clamp.
   - The client's ribbon and rails follow it.
   - The leg-gap test uses both points' widths: `d >= w_i + w_j + GOLF_FU_LEG_GAP`.
   - The bend test becomes `arc radius > width there + 0.5`, which keeps the nearest centreline point unique.
   - `width` stays as the default.
2. **Per-hole `time_limit`** in each course entry. `GOLF_FU_TIME_LIMIT` becomes the fallback, and the HUD reads the hole's own limit. Tee spacing follows the user's new strike-reach rule; the only per-hole tee need is the 16 m box.
3. **Furniture in path coordinates** (s, across), converted once when the shape is built. This is optional but strongly recommended: layouts will keep shifting while being tuned.
4. **Balls fly over rails and the void.**
   - `_confine_ball` holds a ball in only while it is below the rail top (terrain plus `GOLF_FU_RAIL_TOP`).
   - Above it, the ball flies free, its floor height taken from the leg it is over.
   - A ball over no floor and falling below the lowest nearby leg minus 2 m is lost.
   - A flying ball meeting a rail below its top bounces as now.
   - Needed by the drums. The crests and cascades also start throwing balls out, which is intended.
5. **Splash (lost ball).** Each ball remembers the spot it was last struck from, kept by `stroke()`. Ponds, the void and Planks send it back there, with an event for the splash effect.
6. **Ring-out return delay** by path distance (see the course-wide rules), in `RoundSim`'s Golf-Fu respawn branch.
7. **Water as not-floor:** ponds are holes in the floor test, with a quick splash Ring-out instead of the long fall.
8. **Moving strikers:** mook jong arms and wheel paddles, as Hazard strikes on fighters in `RoundSim`, because they touch fighters other than through `Fighter.step`. Parry and Dodge are checked as for a Boss's or Hazard's strike today.
9. **Planks: the fork.** This is the biggest change. Recommendation: Planks as chords, not general branches.
   - The floor is the path band OR any Plank's strip.
   - Height on a Plank rises evenly between the path heights at its ends.
   - A spot on a Plank has a **progress** that runs evenly from its start s to its end s. `to_cup`, time-out ranking and the return delay use progress instead of raw s.
   - `path_nearest` stays as it is for rails and height on the path.
   - `rim_outward` and `ledge_spot` on a Plank point square off the plank.
   - The leg-gap test skips a Plank's own end legs, but checks it against every other stretch.
   - Bots' `sight_ahead` ignores Planks.
   - General branching paths (two routes of any shape) can come later if a hole needs them.
10. **Tunnel state per ball** (swallowed time left, which tunnel), carried in the Golf-Fu snapshot so the client can hide the ball and show the tail's puff.
11. **Camera and HUD for long holes.** Today the camera rides along the path with the own fighter at a fixed angle, with about 30 m of fairway in view. Footprints now reach about 110 x 75 m. Proposed:
    - (a) a 3 s **flyover** from tee to cup during the countdown, the client only. It matters most for a hole picked on its own.
    - (b) when the own ball is moving or flying more than about 14 m from the own fighter, the camera eases out (up to about 1.4x) to frame both, like the Gongball camera's framing.
    - (c) an **edge marker** for the own ball when it is off screen, including "in the dragon" while it rides.
    - (d) a **hole map** in a HUD corner: the ribbon's outline with every ball and fighter, drawn from the layout.

    The fixed camera angle stays.

None of this needs an ADR. It is all inside the Golf-Fu Hazard and its view. One related decision, putting obstacle strikes on fighters in `RoundSim`, follows the rule in `CLAUDE.md` already.

## Look and sound

- **Backgrounds are made in code** (stage-designer), one mood per hole as listed: dawn bamboo, lantern evening, festival afternoon, ember twilight, mountain noon, golden sunset. All share a warm, painterly palette.
- **Props are built in code** like today's Golf-Fu furniture: mook jong, water wheel, taiko drum, dragon head, tail and coiled body (scenery in the void), planks, koi, lanterns and the pagoda. The modeler is optional, later.
- **Sounds** (sound-effects-master, synthesised, no paid generation):
  - splash
  - drum boom (deep, with a skin slap)
  - wheel creak loop and paddle slap
  - mook jong wooden clack and reversal crack
  - dragon gulp, belly rumble and tail spit
  - stream burble loop
  - plank creak
  - existing bump, land and lift sounds
- **Music and voice:** no new music is needed. No new voice is needed, though a referee "Splash!" call is optional and would need OpenRouter (ADR 0017), so it is not by default.

## Tests a builder should write

- **Every hole:** length 130-300 m; the leg gap holds with variable widths, including Planks against non-adjacent legs; every arc is wider than the width there plus 0.5 m; all furniture sits on the floor with room; tee and cup are on the floor; the widest possible four-fighter tee line (strike reach spacing) fits the tee box with `GOLF_FU_TEE_RAIL` to spare, and the box is no wider than that plus 0.5 m.
- **Determinism:** `tests/net/test_rollback.gd`'s winding-hole check runs on all six holes, with balls in tunnels, Splashes, drum flights and a mook jong reversal in the run.
- **Splash:** a ball into a pond, off a Plank, or short of a drum's landing comes back to its last stroke spot, still, +1 stroke.
- **Ring-out return:** a fighter stepping off 40 m behind its ball returns no sooner than 40 / 5.5 s; one knocked off beside its ball returns after `GOLF_FU_RESPAWN_TIME` (4 s).
- **Drums:** a ball reaching drum A at 11-16 m/s lands on the middle terrace; one at 6 m/s Splashes. The same for drum B at 9-16 m/s.
- **Tunnel:** a ball into an open mouth comes out of the tail 2.5 s later at the exit speed; a shut mouth bounces it; at the time limit a swallowed ball is ranked from the tail.
- **Wheel:** batting a ball, blocking it, striking a fighter downstream, and a Dodge passing through.
- **Mook jong:** striking a fighter, batting a ball, and a Parry reversing it.
- **Stream:** carrying a ball to its speed, and drifting a fighter.
- **Plank progress:** `to_cup` from the middle of a Plank lies between its end legs' values.
- **Bots:** four seeded bots finish every hole inside its limit in most runs, a bench like `tools/boss_bench.gd`.

## Suggested build order (one builder helper each, Fable review on each)

1. **arena-builder: widths, per-hole limit, path-coordinate furniture, Ring-out return delay.** Rebuild Bamboo Bend's shape with today's obstacles only, to prove it. Run the tests and the rollback check.
2. **arena-builder: flying balls, Splash, koi ponds, streams.** Then build Lantern Banks complete, plus its bot changes.
3. **arena-builder: Hazard strikes on fighters: the mook jong (with the Parry reversal) and the water wheel.** Finish Bamboo Bend, then Waterfall Run.
4. **arena-builder: taiko drums,** then Thunder Drums.
5. **arena-builder: the dragon mouth tunnel,** then Dragon Spine.
6. **arena-builder: Planks (the fork),** then Cloud Stair. Remove the old holes from `GOLF_FU_COURSES`; the README follows.
7. **arena-builder (client): camera flyover, ball framing and edge marker, hole map,** plus the Room's hole picker if no one has built it yet.
8. **stage-designer: six code-made backdrops and moods.**
9. **sound-effects-master: the sounds above.**
10. **playtester** after steps 3, 6 and 7. `tests/smoke.sh` before merging into main (a new mode-scale change).

Steps 1-2 must come first. Steps 3-6 can run in parallel worktrees once step 2 is in. Nothing here needs paid OpenRouter generation.

## Proposed glossary lines (the builder adds them)

- **Golf-Fu**: the race mode on a course of Holes: everyone tees off together and plays their own ball; first in the cup wins the Hole, most Holes wins the course. _Avoid_: minigolf, Battle golf.
- **Hole**: one Golf-Fu course layout, from tee to cup; a Round of Golf-Fu. _Avoid_: level, course (the course is all the Holes).
- **Leg**: one stretch of a Hole's winding fairway between bends. _Avoid_: lane, section.
- **Bumper**: a fixed post on a Hole that balls bounce off and fighters walk round.
- **Riser**: a pillar that rises out of the fairway on a cycle (its seam glows first) and flings a ball resting on it.
- **Slider**: a drum that rolls back and forth across the fairway, shoving anything in its way.
- **Koi pond**: water in the fairway: a ball that rolls in Splashes; a fighter who falls in is rung out. _Avoid_: water hazard, lake.
- **Stream channel**: running water along the fairway that carries balls and pushes fighters. _Avoid_: river, conveyor.
- **Dragon mouth**: a stone dragon's head whose open jaws swallow a ball and spit it from its tail further along the Hole; balls only. _Avoid_: tunnel, portal, teleporter.
- **Taiko drum**: a drum flush in the fairway that pops a rolling ball high (over a gap onto another Leg) and bounces a fighter. _Avoid_: trampoline, jump pad.
- **Water wheel**: a bamboo wheel over a stream whose paddles block and bat balls and strike fighters. _Avoid_: windmill.
- **Mook jong**: a spinning wooden dummy whose arms bat balls and strike fighters; a Parry reverses it. _Avoid_: training dummy (that is the Training bot), dummy.
- **Plank**: a narrow, railless wooden walk across the void from one Leg to a later one: the short, risky way. _Avoid_: bridge, beam.
- **Splash**: a lost ball (in water, off a Plank, into the void) returned to where it was last struck from, plus a stroke. _Avoid_: out of bounds, OB, penalty.
- **Opening scrum**: the brawl on a Hole's wide tee lawn as everyone tees off at once. _Avoid_: melee.

## Open questions (each with a recommendation)

1. **How many holes does a course play, and what can the Room pick?**
   - **Recommend:** the full course is all six (about 11-14 min). The hole picker offers "one hole", "front three" (Holes 1-3, about 6 min) and "the full course from hole N".
   - An eight-hole course would run past 20 minutes, which is too long for the party pillar.
2. **Should strokes count for anything?**
   - Today they don't: first in wins, and a time-out goes to the ball nearest by path.
   - **Recommend:** keep the race, and break time-out ties by fewer strokes. Show a "fewest strokes" line on the course results as a second, bragging-only title.
   - That way the Splash's +1 matters a little without turning Golf-Fu into stroke play.
3. **The Ring-out return delay by walking distance: yes?**
   - **Recommend yes.** It closes today's step-off-the-rail shortcut, and long holes and tunnels would make that shortcut much worse.
   - With the respawn now 4 s, a step-off is already slower than before, but it still beats walking any stretch over about 25-30 m.
   - The alternative is to bring fighters back where they went off. That is simpler, but a fighter knocked off across the void then has to walk all the way back, which feels harsh in a scrum.
4. **Can a Parry reverse the mook jong?**
   - **Recommend yes:** it is funny, on theme, and gives the cup guard a counter-play.
   - The cost is one more piece of state, which is rollback-safe in `GolfFu`.
5. **Does a koi pond ring a fighter out, or only slow them (wading)?**
   - **Recommend a Ring-out (splash).** "I knocked you into the koi pond" is the payoff.
   - If it proves too punishing beside the causeway on Lantern Banks, make pond 2 smaller rather than make the water harmless.
6. **Dragon mouth strength.**
   - It skips about 115 m. Fighters still run the coil, so on paper it saves 10-15 s.
   - **Recommend:** bench it with bots. If it is too strong, shorten the jaws' open time, not the skip, because the long skip is the fun.
7. **Bots and shortcuts.**
   - **Recommend:** bots take the safe way (no outer drums, Planks or mouth) in the first build.
   - Teach the harder bots one shortcut per hole only if the bench shows humans always beat them.
8. **Old names.**
   - Serpent Switchback, Pagoda Spiral and Ember Links go, though their ideas live on in Thunder Drums, Cloud Stair and Dragon Spine.
   - **Recommend** that the user confirms the cut, or picks which old name to keep for which hole.
9. **The name "mook jong".** The user asked for a "wooden training dummy". The spec calls it a mook jong (its real name) because "dummy" already means the Training bot in the glossary.
   - **Recommend** the user confirms the name, or picks another ("wooden dummy" in the UI with `mook_jong` in code would also work).
10. **Fixed camera angle on legs that run toward the camera** (Lantern Banks' corner, Waterfall Run's cascades).
   - **Recommend:** keep the fixed angle and rely on the ball framing and hole map.
   - Turning the camera with the path tends to disorient players in a brawler.
