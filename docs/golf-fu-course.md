# Golf-Fu course redesign

This was designed on 2026-12-19 from decisions the user passed on through the coordinator, and revised the same day after the user read the first draft. The designer never spoke with the user directly.

**What the user decided:**
- Every hole winds, and each is 130-300 m long.
- Obstacles hit fighters as well as balls.
- The Room's hole picker offers one hole or the full course.
- Golf-Fu is a pure race: strokes are only shown, and no hole has a time limit (a hole ends when a ball drops).
- A fighter rung out comes back where it fell.
- When the tee is too narrow for one line, three or four golfers start in two rows, the second a strike's reach further along the path.

**What the user asked for after playing:**
- Wide openings for the opening scrum, with a way to avoid it.
- A mix of wide and narrow stretches.
- Every shortcut a real gamble.
- Smooth, deliberate width tapers.
- Minigolf genre ideas, borrowed freely and given Leaping Tiger flavour.

**Sketches:**
- `docs/golf-fu-sketches/overview.png` shows all six holes at one scale.
- `hole-N-*.png` is one sheet per hole.
- `python3 tools/golf_fu_sketch.py` redraws them and checks every hole: length, leg gap, bends, tapers only on straights, furniture on the fairway, and each drum's flight.
- The script holds every waypoint, width station, height and obstacle position below, for a builder to copy.

## The course at a glance

| # | Hole | Path | Built round | Twist | Difficulty |
|---|------|-----:|-------------|-------|:---:|
| 1 | Bamboo Bend | 151 m | wooden dummies: the dummy gauntlet, a guard at the cup | time a shot through three dummies in step, or ski-jump over them | 1 |
| 2 | Lantern Banks | 190 m | stream fast lane, koi ponds, lacquered causeway, a wind dragon | ride the stream, but get out before the pond; putt the slick causeway between gusts | 2 |
| 3 | Thunder Drums | 144 m | taiko drums, banked hairpins, a kicker onto a two-tier green | drum hops across the gaps or whip round the banks | 3 |
| 4 | Dragon Spine | 244 m | dragon mouth, war drum, spine ridge, dragon-tongue kicker | the mouth (fussy) against the war drum (sure); jump the last corner | 3 |
| 5 | Waterfall Run | 275 m | water wheels, streams, firecracker strips | a wet lane through the wheel against a boosted dry lane | 4 |
| 6 | Cloud Stair | 297 m | Planks against banked hairpins, a wind dragon, a two-tier summit green | walk the Plank between gusts, or take the balustraded road | 5 |

- **Length and order:** short, medium, short, long, long, longest: 1,301 m in all. Hole 3 is short, so its drums carry the twist.
- **Difficulty:** the first three holes each teach one idea (a striker, water, flight). The last three combine them, and the course ends on its riskiest choice.
- **Course time:** at about 0.3 s per metre of path (walking at 5.5 m/s plus about 3 s per stroke), a scrappy four-player course should run about 10-13 minutes.
- **Every hole stands alone** for the hole picker. Each has its own mood, its own obstacles and its own opening.

## Course-wide rules

### Starts, the opening scrum, widths
- **Tees and opening stretches are 13 m wide** (half-width 6.5) for the first 18-30 m:
  - Three golfers fit side by side, at the user's tee spacing (strike reach plus radius plus `GOLF_FU_TEE_MARGIN`, about 3.4-4.5 m) with `GOLF_FU_TEE_RAIL` each side.
  - Four start in two rows of two, as the game already does.
  - The sheets draw the two rows.
- **Then a smooth taper of 10-12 m**, always on a straight, never on a bend, down to the hole's normal 9 m.
- **Later stretches** go from 6-7 m (necks, the causeway, the spine: chokepoints and risk lines) to 13 m (the pond corner) and 10-11 m on greens.
- **The opening scrum is deliberate.** Everyone starts just out of each other's Swing reach, so the first step decides whether you swing at your ball or at a rival. The roomy opening means strikes there mostly drain Balance and cost rivals time rather than ring them out.
- **Every hole has a way out of the scrum, at a price:**

| Hole | Way out | Price |
|------|---------|-------|
| Bamboo Bend | a 2.5-3 m quiet lane behind a row of bamboo clumps | it ends in sand |
| Lantern Banks | the stream fast lane | it ends in a koi pond |
| Thunder Drums | drum A, 9 m from the tee | it is beside the scrum, and a weak hit Splashes |
| Dragon Spine | a 2.6-3 m quiet lane outside a row of basalt spires | a Slider waits at its end |
| Waterfall Run | the stream down the middle | it ends in a plunge pool |
| Cloud Stair | none at the tee | the first Plank comes soon after |

### Splash (a lost ball)
- **When:** a ball drops into a koi pond or plunge pool, falls off a Plank, or flies off the course into the void.
- **Where it comes back:** after a short splash or puff (about 0.6 s), the ball comes back still to the spot it was last struck from. A ball that falls off a Plank comes back to the Plank's start.
- **Strokes:** the stroke count goes up by one for show. The real cost is the time and the ground lost.

### Ring-out return (the user's rule)
- **Where:** a fighter rung out in Golf-Fu comes back on the nearest safe floor to where it went off, after `GOLF_FU_RESPAWN_TIME` (4 s). It is not brought back by its ball.
- **"Safe" means:**
  - Inside the rails by the fighter's radius plus 0.75 m.
  - Clear of solids, water, streams and dummy sweeps.
  - On the path band, never on a Plank: a fighter knocked off a Plank comes back at the Plank's start.
- **Splashes:** a fighter who splashes into a koi pond is rung out the same way and comes back on the bank.
- Stepping off the rail is never a shortcut now. A fighter knocked across the void that lands on another leg simply plays on from there, as today.

### Obstacles that hit fighters
- **Hazard strikes:** the wooden dummy's arms and the water wheel's paddles drain Balance and knock back by a fixed amount, without the Golf-Fu fighter multiplier. On a fighter at zero Balance they Smash, so "drain a rival, then shove them into the arms" is a real play.
- **Answers:** a Dodge passes through both. A Parry reverses a wooden dummy.
- **Placement:** arm tips and paddles stay at least 1 m inside the rails, and they knock along their sweep or the flow, so on their own they rarely ring out a fighter who still has Balance.
- **Sliders** keep today's rule: 2 m clear of the rails.
- **The rest:**
  - Streams push fighters.
  - Ponds splash them out.
  - Drums bounce them.
  - Firecracker strips shove them (a Shockwave).
  - The dragon's head and tail are solid.
  - Balustrades stop them.

## Every shortcut is a gamble

Fighters walk the path either way, apart from Planks, which fighters can walk too. Those walks happen while the ball waits, so a ball-only shortcut saves about the strokes it skips, roughly 3-4 s each. Each shortcut below is tuned so that it wins about half the time for a decent player. The long way always has a reward of its own. All times are starting estimates for a playtest bench to confirm.

### Thunder Drums: drums A and B against the banked hairpins
- **The shortcut:** roll the ball onto the drum's 2.4 m skin. Drum A is 9 m from the tee, beside the scrum. Drum B is on the middle terrace's far end.
  - Each drum throws a ball along its fixed throw line onto the next terrace, saving one stroke (~3-4 s).
  - The script's check: drum A lands a ball reaching it at 10-17.5 m/s, which takes at least about a three-quarter charge. Drum B lands one at 9-16.5 m/s.
- **The risk:** a ball that misses the skin rolls on to the rail and costs the stroke (~3 s). A weak hit lands short in the gap and Splashes (~3.5 s plus the stroke). On drum A, rivals in the scrum bump the player lining up.
- **The long way's reward:** each hairpin is a **banked turn**, its outer half rising like a half-pipe wall, with a stone balustrade on its outer rail.
  - A hard shot into the bank whips the ball round the hairpin in one stroke, so a good long-way player loses at most one stroke to a good drum player.
  - Nobody can be rung out on a balustraded bank.
- **Rough balance:** at about 55-60% success, the drum gains about 0.5-1 s on average. That is a coin flip, swung by nerve and by who is standing near the drum.

### Dragon Spine: the dragon mouth against the war drum
- **The shortcut:** the mouth sits up a short **lip ramp** on the second leg's inside.
  - It swallows a ball only while its jaws are open (2.6 s of every 4 s), and only at 4-7 m/s. Faster balls bounce off the teeth; slower ones stall on the lip and roll back.
  - The tail drops the ball 50 m on, in the middle of the spine. That saves about one stroke (~3-4 s).
  - The fighter cannot follow the ball. It runs the corner and the spine, through the brawl there.
- **The risk:** a miss rolls about 8 m back down the lip. That is ~1.5 s of walking plus the wasted stroke, about 4-5 s in all.
- **The long way's reward:** a **war drum** in the corner, in easy reach of a normal shot, throws the ball about 18 m along the spine. The long way costs only about one stroke more and is nearly sure.
- **Rough balance:** at about 50-60% success, an even bet.

### Cloud Stair: Planks against the banked hairpins
- **The shortcut:** two Planks cut across the void beside the east hairpins. They are 2.6 m wide, have no rails, and climb about 0.5-0.7 m.
  - Each saves about 29 m of walking (~5 s) for the fighter.
  - The ball needs one straight shot along the Plank, about as many strokes as the bank shot round the hairpin.
- **The risk:**
  - A ball off the Plank Splashes back to the Plank's start (~4 s).
  - A fighter knocked off it is rung out and comes back at the Plank's start after 4 s, about 6-7 s lost in all.
  - With a rival on the Plank, the odds drop sharply.
  - On Plank 1, the wind dragon's gusts add a timing test: about 2.8 s of calm in each 4 s cycle, while a firm roll takes about 1.8 s.
- **The long way's reward:** banked, balustraded hairpins. A hard bank shot whips round, and nobody can knock you off there.
- **Rough balance:** alone on the Plank, it is worth about +2-3 s. With a rival on it, about -1 to -3 s. The scramble decides.

### Bamboo Bend: the ski-jump against the gauntlet's wave
- **The wave** costs nothing but patience: wait for the DONG, then a half charge from the pace mark. Waiting averages about 2 s, and a mistimed shot is batted back about 5-8 m (~3 s).
- **The ski-jump** needs a near-full Swing from close in (13.5 m/s or more at the lip). It saves the wait (~2 s). A short hit lands among the arms and is batted back, the same cost as a mistimed wave. A rival standing on the landing blocks it.
- **Rough balance:** about even, with the jump better under pressure (no waiting while rivals swing at you) and the wave better for a calm player.

### Dragon Spine: the dragon-tongue kicker against the corner
- **Saves** about 35 m of path, roughly one stroke (~3-4 s). The fighter still walks the corner.
- **Costs**, if short: the void, a Splash back to where it was struck (~4 s).
- **The corner** is two calm strokes downhill, with no risk.
- **Rough balance:** about even for a player who can judge 12.5 m/s or more at the lip.

### The fast lanes (streams) and the boosted dry lane
- **Lantern Banks:** the stream carries a ball about 70 m with no strokes (worth about two strokes, ~6-8 s).
  - A ball still in it at the corner pours into the pond and Splashes all the way back to where it entered the stream: ~15 s or more.
  - The ball rides at 4.5 m/s, slower than a walk, so its player must walk alongside and strike it out in time.
  - The dry side has normal shots, a Riser and the lantern rocks.
- **Waterfall Run:** the wet lane rides the stream through the water wheel's gate.
  - A ball in the gate as a paddle comes down is batted on, about +15 m free.
  - A ball meeting a down paddle bounces back upstream, about -5 to -10 m.
  - The dry lane's **firecracker strip** boosts every ball across it, so the dry lane is a little slower on average but never goes backwards.

## The holes

Positions are path coordinates:
- **s** is metres along the path from the tee end.
- **across** is metres from the centreline, + being the golfer's right.

The camera looks from the bottom of each sheet.

### 1. Bamboo Bend: 151 m
- **Mood:** misty jade dawn in a bamboo grove. Gold shafts of light through the stalks, birds lifting, soft greens and creams.
- **Shape:** a lazy S, almost flat, with a soft 0.6 m hump.
  - 13 m tee and opening lawn, tapering to 9 m by s 36.
  - Tapering (s 81.5-89) into a 6 m lane between bamboo walls: **the dummy gauntlet** (s 88.5-102.5), which carries on as the 6 m **bamboo gate** round the bend to s 116.
  - Widening to an 11 m green at s 150.
- **Obstacles:**
  - Wooden dummy A in the middle of the diagonal (s 60, sweep 2.4 m): the lesson before the gauntlet.
  - **The dummy gauntlet:** three wooden dummies in a row down the lane's middle (s 91, 95.5, 100; sweep 2.3 m), phase-locked as one group. Their arm tips stop 0.7 m short of the walls, less than a ball's width, so no ball slips past. Neighbours turn opposite ways, meshing like gears. A sheet close-up shows the rhythm.
  - **A pace mark** painted on the approach (s 80, across +1.5).
  - **A bamboo ski-jump** (a kicker) on the approach's left half (lip at s 86, across -1.6), a deliberate way over the gauntlet.
  - Wooden dummy B beside the cup (s 146, across -1.8, sweep 2.3 m), its arms sweeping over the cup. It is not in the group and keeps its own pace.
  - A row of three bamboo clumps (Bumpers) at s 12-22, across -2.5, with the quiet lane behind it.
  - Sand at the quiet lane's end and after the gate.
- **The gauntlet's rhythm:** a 4 s cycle, `GOLF_FU_GAUNTLET_CYCLE`.
  - For the first 3 s, the arms whirl and **clack** on every beat (0, 1, 2 s). That is the cadence, and the cue.
  - At 3 s a temple drum gives a **DONG**, and dummy 1 lifts its arms: the lane opens there for `GOLF_FU_GAUNTLET_OPEN` 0.75 s.
  - Dummy 2 opens `GOLF_FU_GAUNTLET_LAG` 0.6 s later, and dummy 3 0.6 s after that. The gap travels down the line at about 7.5 m/s, like a wave.
  - A ball that enters dummy 1 as it opens, at about 8 m/s, meets each next dummy just as it opens and passes all three. A half-charge Swing from the pace mark does it.
  - Early or late, an arm bats the ball back toward the tee.
  - Fighters can sprint the same wave (sprint is about 7.4 m/s) or Dodge through.
  - The arms strike fighters (Balance drain and knockback, see "The obstacles"). The bamboo walls stop fighters as well as balls, so being struck there means being sent back, not rung out. That makes it a dangerous place to brawl, and a great place to delay a rival.
- **The ski-jump:**
  - A ball reaching its lip at 13.5 m/s or more flies about 1.3 s, with an apex of about 6 m, over all three dummies, and lands past dummy 3's sweep (17-27 m on).
  - Slower than `GOLF_FU_KICKER_MIN_SPEED` (8 m/s), it rolls up, stalls and rolls back. Between 8 and 13.5 m/s, it flies but lands among the arms and is batted back.
  - It takes a near-full Swing from close in, against a half charge timed to the drum for the wave. It is quicker when it works (no waiting for the DONG) and costs a stroke and a wait when it doesn't.
  - A fighter standing past the gauntlet blocks a landing ball.
- **Twist:** the gauntlet, then the guarded cup. At the cup, putt between dummy B's arms, or Parry an arm to reverse it against a rival's putt.
- **Climbs and drops:** barely any. This is the teaching hole.
- **Fighting:**
  - The opening scrum.
  - Dummy A: drain a rival, then knock them into the arms.
  - The gauntlet: a fighter waiting for the wave is a target, and the arms finish the job.
  - The green.
- **Bots:**
  - Walk round dummy A outside its sweep. Cross the gauntlet on the wave: the open windows are a pure function of the clock.
  - Shoot from the pace mark at the beat that puts the ball at dummy 1 as it opens.
  - Putt when dummy B's gap will be over the cup.
  - Harder bots may try the ski-jump.

### 2. Lantern Banks: 190 m
- **Mood:** warm lantern-lit evening in a palace garden. Red paper lanterns doubled in still koi water, willows, a moon gate at the green, fireflies.
- **Shape:** a big horseshoe, nearly flat (0-0.4 m).
  - 13 m opening terrace.
  - 9 m first leg.
  - A 13 m corner round koi pond 1, with smooth tapers either side on the straights.
  - 9 m front leg.
  - A 6.4 m **lacquered causeway** (s 165-180).
  - A 10 m green in a **bowl** that feeds the cup.
- **Obstacles:**
  - The stream fast lane (s 8-86, across +2 to +4.2) pours into koi pond 1 (s 94, inside of the corner, radius 3).
  - The corner's outer rail is a **bank-shot wall** of lantern posts. A ball played off it comes round the pond.
  - A Riser on the dry outside lane.
  - A Slider across the front leg.
  - Sand.
  - The lacquered causeway: a slick floor where balls slide on.
  - **A wind dragon** beside the causeway (s 160-178), on the right: a pale jade cloud-dragon head carved on a lantern pillar. It breathes gusts across the causeway toward the left, the pond side.
  - Koi pond 2 behind the green (s 187.5).
- **Twist:** the fast lane, then the causeway.
  - A putt over the slick lacquer runs on, toward the pond beyond the cup, so the bowl green is the only thing saving an over-hit.
  - A gust curves a putt toward the left rail and pond 2. Putt between breaths, or aim right and let the gust bend it in.
- **Fighting:**
  - The opening scrum.
  - The dry outside lane at the corner.
  - The causeway: a knock into pond 2 is a splash Ring-out.
- **Bots:**
  - Ponds count as off the floor, for aim (`clear_line` must fail through them) and for walking.
  - Strike the ball out of the stream before s 80.
  - Putt softer on lacquer.
  - Putt the causeway in a gust-free window (a pure function of the clock).

### 3. Thunder Drums: 144 m (short hole)
- **Mood:** festival afternoon at a drum temple. Red-lacquer drum towers, long banners, paper streamers, warm orange haze, fireworks puffing far off.
- **Shape:** a tight Z of three terraces climbing away from the camera, at 0, 1.2 and 2.4 m.
  - 13 m tee lawn, tapering to 9 m.
  - Two **banked hairpins** with balustrades.
  - The green on a raised **drum dais**: a tier step up 0.5 m at s 133.5-135.5, then a bowl round the cup.
- **Obstacles:**
  - Drum A (s 13, across -4.2) throws onto the middle terrace near s 92.
  - Drum B (s 95) throws onto the top terrace near s 119.
  - A **kicker ramp** (lip at s 126, middle of the top terrace), drum-skin red, takes over from the old drum C.
    - At 11.2 m/s or more at the lip, it flies the ball over the Slider (s 130.5) and up onto the dais.
    - Below `GOLF_FU_KICKER_MIN_SPEED`, the ball rolls back down the ramp.
    - In between, it lands short against the step and rolls back.
    - The flat way is to wait for the Slider and putt up the step.
  - Bumpers.
- **Twist:** the drums against the banks (see "Every shortcut is a gamble"). The dream line is tee, drum A, drum B, the kicker, cup: four strokes.
- **Climbs and drops:** each hairpin climbs 1.2 m, and the dais 0.5 m. A ball short up the dais step rolls back.
- **Fighting:**
  - The opening scrum, right beside drum A.
  - The middle terrace, where drum balls land among fighters walking round.
  - The dais.
- **Bots:** first, the road and the flat way past the Slider. Later, harder bots try a drum or the kicker from a set spot at a set charge.

### 4. Dragon Spine: 244 m
- **Mood:** ember twilight on volcanic heights. Basalt cliffs, lava seams glowing far below, drifting ash. A great stone dragon lies coiled in the void inside the course.
- **Shape:** an inward coil.
  - 13 m opening plaza.
  - 9 m first and second legs.
  - **The spine:** a 7 m ridge, the highest leg (up to 3.2 m), with four knobs (mounds) along it. It tapers in and out on its straight.
  - At the spine's end, a **dragon-tongue kicker** (lip at s 175, across -1.5): a curled stone tongue that jumps the last corner.
  - Down to a 10 m bowl green inside the coil.
- **Obstacles:**
  - The mouth up its lip (s 100). The tail on the spine (s 150).
  - The war drum on the corner (s 114).
  - A Slider in front of the mouth, and one on the first leg.
  - The basalt row (s 13-27, across +2.5) with the quiet lane outside it.
  - A Riser and sand by the green.
  - The dragon-tongue kicker. A ball reaching its lip at 12.5-18.9 m/s flies about 1.2 s and drops 2 m onto the last leg (14.8-22.2 m on). It skips the corner, about 35 m of path, roughly one stroke.
    - Slower, it falls into the void and Splashes back to where it was struck.
    - A fighter already on the last leg blocks it.
    - The fighter still walks the corner.
- **Twist:** the mouth against the war drum (see "Every shortcut is a gamble"), then the tongue.
- **Climbs and drops:** 0 m to 3.2 m up the second leg and the spine, then a 2 m drop round the corner (or over it, off the tongue).
- **Fighting:**
  - The opening scrum.
  - The mouth: a player lining up there is a sitting target.
  - The spine: narrow and high. Being knocked off there is the classic Ring-out.
- **Bots:**
  - First version: use the war drum and ignore the mouth, treating it as a Bumper.
  - Later: putt into an open mouth from a set spot at a set pace.
  - Keep to the middle of the spine.

### 5. Waterfall Run: 275 m
- **Mood:** bright mountain noon at a bamboo mill. White falls, rainbow spray over the cascades, pines, prayer flags, the wheels' creak and splash.
- **Shape:** a long meander down the mountain toward the camera, from 6.5 m to 0 m.
  - 13 m spring terrace, tapering to 9 m.
  - Two **cascades** (steep drops, s 75-95 and 165-200) that fling a hard shot.
  - A **punchbowl** green.
- **Obstacles:**
  - Stream 1 runs down the middle of the terrace and the first cascade into plunge pool 1.
  - Stream 2 is on the middle leg, with **water wheel 1** and plunge pool 2.
  - Stream 3 is on the last leg, with **water wheel 2** and a pond by the cup.
  - The dry lanes have **firecracker strips** (s 146-150, 244-248), plus sand and mossy rocks.
- **Twist:** two lanes on every leg (see "The fast lanes").
- **Fighting:**
  - The spring terrace scrum.
  - The wheel gates: knock a rival into the paddles.
  - The punchbowl green.
- **Bots:**
  - Walk the dry lane.
  - Aim through a wheel gate only when it will be open as the ball arrives; otherwise use the dry lane.
  - Get a ball out of a stream before its pool.
  - Lean into the stream's push when walking.

### 6. Cloud Stair: 297 m
- **Mood:** golden sunset above a sea of clouds. Cranes passing, bronze bells on the balustrades, a red pagoda at the summit, pink peaks far off.
- **Shape:** a four-leg zig-zag climbing away from the camera, 0 m to 5.3 m.
  - 13 m tee lawn, tapering to 9 m legs.
  - Three **banked hairpins** with balustrades.
  - A **two-tier summit green**: a step up 0.7 m at s 284 onto the pagoda terrace, with a bowl round the cup.
- **Obstacles:**
  - The two Planks (s 52 to 99, and 212.5 to 257.5).
  - **A wind dragon** on a cloud beside Plank 1: a pale jade cloud-dragon that breathes mountain gusts across the Plank, with prayer flags streaming on its line. A ball on the Plank in a gust is pushed sideways off it, so time the roll between breaths. A fighter on it is pushed too, gently.
  - Risers and Sliders on the legs, placed where both routes pass them.
  - Sand and a pine-rock Bumper.
- **Twist:** the fork (see "Every shortcut is a gamble"). The second tier punishes an underhit approach: it rolls back down the step.
- **Fighting:**
  - The opening scrum.
  - Both Planks: sumo on a plank.
  - The summit step.
- **Bots:**
  - The road only, at first. `sight_ahead` must not see along a Plank, and walking bots stay off Planks.
  - Later: roll a ball along a Plank from a set spot at a set pace.

## The obstacles

All motion is a pure function of the hole's clock, like Risers and Sliders today (ADR 0011). The only stored state, kept as script variables in `GolfFu`, is:
- the wooden dummy's Parry reversals,
- a ball's ride through the dragon,
- each ball's last stroke spot.

Values are **starting points**, to become `rules.gd` tunables under these names.

### Koi pond, plunge pool
Water in the fairway.
- **Balls:** a ball whose centre rolls in Splashes.
- **Fighters:** the water is not floor. A fighter who goes in splashes straight out (a Ring-out, with no long fall) and comes back on the bank.
- **Tunables:** `GOLF_FU_SPLASH_TIME` 0.6 s.
- **Layout data:** `ponds: [Vector3(x, z, radius)]`.

### Stream channel (fast lane)
A flush strip of running water.
- **Balls:** a ball in it has its speed eased toward the flow, at `GOLF_FU_STREAM_SPEED` 4.5 m/s with `GOLF_FU_STREAM_GRIP` 3 per s. A struck ball still leaves it at full pace.
- **Fighters:** pushed along it at `GOLF_FU_STREAM_PUSH` 2 m/s, through `Hazard.drift`.
- **Layout data:** `streams: [[s from, s to, across from, across to]]`.
- **Telegraph:** flow arrows painted in the water, and foam.

### Dragon mouth (balls only)
A stone dragon's head at the fairway's edge, up a lip ramp (a mound rising about 0.6 m), with its tail elsewhere on the hole.
- **Jaws:** open for `GOLF_FU_JAWS_OPEN` 2.6 s and shut for `GOLF_FU_JAWS_SHUT` 1.4 s. Shut, the head is a solid Bumper.
- **Swallowing a ball:** a rolling ball entering the open mouth (its centre within the `GOLF_FU_MOUTH_WIDTH` 1.6 m opening, moving into it) is swallowed only at `GOLF_FU_MOUTH_SPEED` 4-7 m/s.
  - Faster, it bounces off the teeth.
  - Slower, it stalls on the lip and rolls back.
- **The ride:** a swallowed ball is hidden and can't be struck for `GOLF_FU_TUNNEL_TIME` 2.5 s. Then the tail drops it out along the path at `GOLF_FU_TUNNEL_EXIT` 5 m/s.
- **Fighters:** the head and tail are solid, nothing more.
- **Telegraph:**
  - The eyes glow 0.5 s before the jaws shut.
  - A rumble travels along the coiled body while a ball rides.
  - The tail puffs smoke 0.5 s before it drops a ball.
- **Layout data:** `tunnels: [[mouth s, mouth across, tail s, tail across, phase]]`.

### Taiko drum and war drum (bounce pad)
A drum laid flush in the fairway.
- **Balls:** a ball rolling onto the skin faster than `GOLF_FU_DRUM_MIN` 3 m/s pops up at `GOLF_FU_DRUM_POP` 16 m/s (about 1 s in the air, apex about 4 m).
  - It keeps its speed along the ground, but along the drum's fixed **throw line** (the drum is tilted toward its landing).
  - A drum with no throw line keeps the ball's heading.
  - At 12 m/s of pop a ball carries only 7-8 m, short of every landing, so the pop needs to be about 16 m/s.
- **Flying over the edge:** a ball flying above `GOLF_FU_RAIL_TOP` (0.35 m) crosses rails and the void. A ball that lands on no floor Splashes.
- **Fighters:** stepping on the skin bounces a fighter straight up, a hop of about 1.2 m at `GOLF_FU_DRUM_HOP` 8 m/s, with no Balance lost and a BOOM.
- **Layout data:** `drums: [[x, z, radius, throw direction or none]]`.

### Bamboo water wheel (windmill gate)
A wheel over a stream lane, turned by the stream.
- **The gate:** its paddles dip into a gate strip `GOLF_FU_WHEEL_GATE` 1.6 m deep. A paddle is down for `GOLF_FU_WHEEL_DOWN` 0.5 s of every `GOLF_FU_WHEEL_BEAT` 1.4 s.
- **Balls:**
  - A ball meeting a down paddle bounces back upstream.
  - A ball in the gate as a paddle comes down is batted on downstream at `GOLF_FU_WHEEL_BAT` 9 m/s.
- **Fighters:**
  - A fighter in the gate as a paddle comes down takes a Hazard strike downstream: `GOLF_FU_WHEEL_KNOCK` 7 m/s, `GOLF_FU_WHEEL_DRAIN` 15.
  - A down paddle is a wall.
  - A Dodge passes through.
- **Layout data:** `wheels: [[s, across from, across to, phase]]`.
- **Telegraph:** water sheeting off each paddle before it dips, and the creak-and-slap rhythm.

### Wooden dummy (spinning blocker)
In the UI it is a "wooden dummy"; in code, `mook_jong`. A post with three arms that turn once per `GOLF_FU_JONG_TURN` 4 s.
- **Balls:** the post is a Bumper (radius 0.5 m). The arms sweep between ball height and knee height, batting a ball off at the arm's speed plus `GOLF_FU_JONG_BAT` 4 m/s.
- **Fighters:**
  - An arm is a Hazard strike along its sweep: `GOLF_FU_JONG_KNOCK` 6 m/s, `GOLF_FU_JONG_DRAIN` 12.
  - A Dodge passes through.
  - **A Parry reverses the dummy's spin.** It counts as a successful Parry, and the fighter takes nothing.
- **Layout data:** `jongs: [Vector4(x, z, sweep radius, phase)]`.
- **Telegraph:** the arms always in view at a steady pace, a wooden clack each pass. A reversal gives a crack and a dust puff.

### Wooden dummy groups (the gauntlet)
Dummies can form a **group** that shares one phase: `jong_groups: [[cycle, open, lag, phase, [dummy indices]]]`.
- **Sync rule:** every dummy in a group takes its arm state from the group's single clock phase (a pure function of the hole's clock), never from its own.
- **The cycle:** the arms whirl through the cycle; dummy k (in path order) is "arms up" (open: no blocking, no strikes) from `cycle - 1 + k × lag` for `open` seconds, wrapping round the cycle.
- **Parry:** a Parry on a grouped dummy's arm counts as a successful Parry and the fighter takes nothing, but the group keeps time (no reversal), so the rhythm never breaks.
- **Arm reach:** grouped dummies may reach to within 0.7 m of their walls, the gauntlet's bamboo walls, which stop fighters like a balustrade.
- **Telegraph:**
  - One wooden clack per beat while closed.
  - A temple drum DONG as the first opens.
  - The lifted arms are bright, and a painted arrow on the lane floor lights dummy by dummy with the wave.

Starting values: `GOLF_FU_GAUNTLET_CYCLE` 4 s, `GOLF_FU_GAUNTLET_OPEN` 0.75 s, `GOLF_FU_GAUNTLET_LAG` 0.6 s.

### Kicker ramp (ski-jump)
A short wedge in the fairway (a real rise in the heightfield, about 0.8 m over 2 m) ending in a lip.
- **The launch:** an explicit rule at the lip, rather than relying on the crest physics. A heightfield lip alone launches at whatever angle and speed the ball has left after climbing, which gives arcs too short and too unreliable at our gravity (30).
  - A ball crossing the lip at `GOLF_FU_KICKER_MIN_SPEED` (8 m/s) or faster keeps its speed and heading along the ground, and gets the kicker's own **lift** straight up: 12-19 m/s per kicker, `lift` in its data.
  - Its flight time is about 2 × lift / 30 s (more if it lands lower), so the **flight length scales with speed**: about speed × 2 × lift / 30 m. The launch angle is atan(lift / speed): steep for a soft ball, flatter for a hard one.
- **A slower ball** rolls up the wedge, stalls and rolls back (the existing slope physics).
- **Landing:**
  - A flying ball crosses rails above `GOLF_FU_RAIL_TOP` and lands by the usual rules: on floor, it keeps `GOLF_FU_LANDING_KEEP` of its speed; on no floor, it Splashes.
  - A fighter standing where it comes down blocks it, by the Gongball body-block rule (the ball bounces off a fighter below `GONG_BODY_BLOCK_HEIGHT`).
- **Fighters:** walk over a kicker as over any slope.
- **Telegraph:** the painted lip and the chevrons on the ramp.
- **Layout data:** `kickers: [[s, across, half-width, lift]]`.
- **The three kickers:**
  - Bamboo Bend's bamboo ski-jump: lift 19, over the gauntlet.
  - Thunder Drums' dais kicker: lift 12, over the Slider onto the dais.
  - Dragon Spine's dragon tongue: lift 16, across the last corner.

### Wind dragon (wind)
A carved head of a pale jade cloud-dragon, curling whiskers and cloud-scroll mane, on a pillar or a cloud at the fairway's edge.
- **Distinct look:** it is jade and cloud-white, to set it clearly apart from Dragon Spine's ember stone tunnel dragon, and never on the same hole.
- **The cycle:** it breathes on `GOLF_FU_WIND_CYCLE` (4 s).
  - **Inhale** (the Telegraph, `GOLF_FU_WIND_WARN` 0.8 s): its cheeks swell, leaves and petals are sucked toward its mouth, and the prayer flags fall slack.
  - **Exhale**, a gust of `GOLF_FU_WIND_GUST` 1.2 s: a cone across the fairway. Pale streaks, petals and leaves stream with it, and the flags snap out. Their length shows the strength.
- **Balls:** a ball inside the cone, rolling or flying, accelerates along the gust at `GOLF_FU_WIND_PUSH` 7 m/s². A gust that catches a ball for 1 s adds about 7 m/s sideways: enough to curve a straight putt, push a ball off a Plank, or bend a kicker flight.
- **Fighters:** drifted through `Hazard.drift` at `GOLF_FU_WIND_DRIFT` 1 m/s.
- **Layout data:** `winds: [[s from, s to, across from, across to, push direction (degrees from the path's heading), cycle, gust, phase]]`. A zone over a Plank gives the Plank's index instead of the s range.
- **Placement:**
  - Lantern Banks' causeway, pushing toward pond 2.
  - Cloud Stair's Plank 1, pushing across it.
  - Both holes have no other dragon.
- **Determinism:** the gust is a pure function of the clock.

### Firecracker strip (boost pad)
A strip of red firecrackers laid across a lane.
- **Balls:** a ball crossing it sets it off and gets `GOLF_FU_BOOST` +6 m/s along the path, up to `PROP_SPEED_MAX`.
- **Fighters:** the burst shoves fighters on it (a Shockwave, `GOLF_FU_BOOST_SHOVE` 4 m/s).
- **Re-arming:** it re-arms after `GOLF_FU_BOOST_REARM` 1.5 s.
- **Telegraph:** fuses glow while it is armed.
- **Layout data:** `boosts: [[s from, s to, across from, across to]]`.

### Lacquered floor (ice)
A glossy red-lacquer deck.
- **Balls:** they roll with `GOLF_FU_LACQUER_FRICTION` 0.35 of the normal friction.
- **Fighters:** walk as normal in this version. Fighters skidding would need `Fighter.step` work; see Open questions.
- **Layout data:** `lacquer: [[s from, s to, across from, across to]]`.

### Sand (sticky patch)
Sand stays as it is. Dressed as raked sand in the bamboo and garden holes, and as **sticky rice** spilled from a festival cart on Thunder Drums.

### Banked hairpin with balustrade (half-pipe bend)
The outer part of a hairpin rises toward its rail, like a half-pipe wall: up to `GOLF_FU_BANK_RISE` 1.2 m at the rail, eased from the middle.
- **Balls:** a hard shot climbs the wall and is turned round the bend.
- **Fighters:** a waist-high stone balustrade on the outer rail stops fighters as well as balls, so no Ring-out happens over it.
- **Layout data:** `banks: [[s from, s to, rise]]`, on bends only.

### Plank (the fork)
A straight, railless wooden walk across the void from one leg to a later one, `GOLF_FU_PLANK_HALF` 1.3 m half-width. Its height rises evenly between its ends.
- **Balls:** a ball off its sides Splashes back to its start.
- **Fighters:** walking off its side is a fall like any rim, and they come back at its start.
- **Layout data:** `planks: [[s from, s to]]`.

### Bowls, tiers, crests
These come from the existing terrain, needing at most an extra waypoint:
- **Bowls** are mounds with a negative height round the cup.
- **Tier steps** are a 0.5-0.7 m rise over 3 m between two close waypoints.
- **Crests and cascades** are where the path drops faster than a ball falls.

Bumpers, Risers and Sliders stay as they are, placed by path coordinates.

## Genre ideas we used, and how

Each idea was borrowed as a mechanic, then re-dressed in our world. No hole copies another game's layout or art.

| Idea | Where it comes from | Ours |
|------|---------------------|------|
| Windmill or rotating gate you time a shot through | classic outdoor minigolf; also in Golf With Your Friends and most party golf games | bamboo water wheel (Waterfall Run), dragon jaws (Dragon Spine) |
| Spinning blocker arms | classic minigolf rotating bars; party golf "spinners" | wooden dummy (Bamboo Bend), reversible by Parry |
| Moving blockers | minigolf and Golf With Your Friends moving walls and pistons | Sliders and Risers (already in game) |
| Bank-shot walls | every minigolf course's bumper boards | lantern-post wall on Lantern Banks' corner, balustrades |
| Banked curves and half-pipe bends | Golf With Your Friends and other party golf courses' curved walls | banked hairpins (Thunder Drums, Cloud Stair) |
| Funnels and bowls feeding the cup | classic minigolf volcano and bowl holes | bowl greens (Lantern Banks, Thunder Drums, Dragon Spine, Waterfall Run's punchbowl, Cloud Stair) |
| Multi-tier greens | minigolf tiered greens | drum dais (Thunder Drums), pagoda terrace (Cloud Stair) |
| Ramps, jumps over gaps, drops to a lower tier | party golf ramps and ski-jump kickers (Golf With Your Friends and others); minigolf drops | kicker ramps (Bamboo Bend's ski-jump over the gauntlet, Thunder Drums' dais kicker, Dragon Spine's dragon tongue), cascades (Waterfall Run), tier steps |
| Timed gauntlet of synced blockers | party golf and platformer rhythm gates | the dummy gauntlet (Bamboo Bend): three wooden dummies in step, a wave you ride |
| Wind and fans | party golf fans and wind zones; real golf's wind | the jade wind dragon (Lantern Banks, Cloud Stair) |
| Bounce pads | Golf With Your Friends and other party golf games | taiko drums and the war drum |
| Teleport pipes, tubes | minigolf tubes; party golf teleporters | dragon mouth (ball only) |
| Conveyors | party golf conveyor belts | stream channels |
| Boost or speed pads | party golf and kart racers' boost pads | firecracker strips |
| Ice | party golf ice surfaces | lacquered causeway (Lantern Banks) |
| Sticky patches | party golf sticky or slow surfaces | sand, sticky rice |
| Water hazards with a penalty | real golf and minigolf | koi ponds, plunge pools (Splash) |
| Tight, chaotic risk line beside a safe route | a staple of party golf | Planks, the causeway, quiet lanes, fast lanes |
| Hole-in-one lines | minigolf ace shots | not possible on 130-300 m holes (a full Swing rolls about 40 m). Each hole has a **dream line** instead, e.g. Thunder Drums' four-stroke drum chain |
| See-saws, tilting floors | party games and party golf | **not used yet.** A tilting plank changes the floor's height over time; possible as a pure function of a stored tilt, but it is a new kind of state. A candidate for a later hole (a tea-tray see-saw in a tea house) |
| Loop-the-loop | minigolf loops | **not possible** for fighters (one ground height per spot). A ball-only loop could be shown inside the dragon's coil as part of the mouth's ride, purely visual |

## Engine changes

1. **Width stations.** A hole lists `widths: [Vector2(s, half-width)]` stations; between two, the width tapers smoothly (smoothstep), and it holds before the first and after the last.
   - Every use of `half_width(spec)` becomes the width at the nearest centreline point: the floor tests, `ledge_spot`, `_confine_ball`, the tee-line fit, `clear_line`, bot walking and the camera clamp.
   - The leg-gap test uses both points' widths: `d >= w_i + w_j + GOLF_FU_LEG_GAP`.
   - A test checks that tapers lie only on straights, and that every arc is wider than the width there plus 0.5 m. Both keep the edges smooth and the nearest centreline point unique.
   - The client draws the rails from the same function, sampled finely.
2. **Furniture in path coordinates** (s, across), converted once when the shape is built.
3. **Balls fly over rails and the void.** Hold a ball in only while it is below the rail top. A ball over no floor, falling below the nearby legs, Splashes.
4. **Splash:** each ball's last stroke spot (and the Plank start rule), with an event for the effect.
5. **Ring-out return where the fighter fell** (the user's rule): the nearest safe floor to where it went off, as defined above, in `RoundSim`'s Golf-Fu respawn branch. It replaces "beside its ball".
6. **Water is not floor:** ponds are holes in the floor test, with a quick splash Ring-out.
7. **Moving strikers** (wooden dummy arms, wheel paddles) are Hazard strikes in `RoundSim`, with Dodge and Parry as for other Hazard strikes.
8. **Surfaces:** streams (velocity easing plus `drift`), firecracker strips (re-arm timers in `GolfFu`), lacquer (friction scale).
9. **Banked bends:** a cross-slope on chosen bends. Height rises across the fairway toward the outer rail, so the height is no longer level across. It is still one height per spot, so the slope test and the ball's roll handle it. Balustrade edges also stop fighters there, like Gongball's end walls.
10. **Drums:** pop plus a throw line.
11. **The dragon mouth:** jaws, a speed window, ride state per ball, carried in the Golf-Fu snapshot so the client can hide the ball.
12. **Planks (the fork)** as chords, not general branches.
    - The floor is the path band OR a Plank's strip, and the Plank's height rises evenly along it.
    - A spot on a Plank has a **progress** running evenly from its start s to its end s, for bots, the HUD's race order and the hole map.
    - `rim_outward` and `ledge_spot` on a Plank point square off it.
    - The leg-gap test skips a Plank's own end legs.
13. **No time limit** (already in the game). Nothing in this design depends on one. If a hole can stall, for example all-bot Rooms, that is a separate call.
14. **Camera and HUD for long holes.**
    - A 3 s tee-to-cup flyover during the countdown (client only). It matters most for a hole picked on its own.
    - The camera eases out to frame the own ball when it is moving or flying more than about 14 m away.
    - An edge marker for an off-screen own ball, including "in the dragon".
    - A hole map in a HUD corner.
    - The fixed camera angle stays.

None of this needs an ADR. It all lives inside the Golf-Fu Hazard, `RoundSim`'s existing Golf-Fu branches and the view.

15. **Grouped dummies, kickers, wind:** a shared group phase for dummies, the kicker lip launch, and wind cones that add acceleration to balls (rolling or flying) and drift to fighters. All are pure functions of the clock.
16. **If chips come later** (full-charge Swings that lob): the gauntlet and the causeway were designed for flat putts. Lobs would let a ball clear the dummies without the ski-jump, so the gauntlet would then need a bamboo lattice roof, or the ski-jump would need to become the cheaper way over. Decide when chips return.

## Look and sound

- **Backgrounds** are made in code (stage-designer), one mood per hole, as listed, in a warm, painterly, ink-wash palette.
- **Props** are built in code like today's Golf-Fu furniture:
  - the wooden dummy, water wheel, taiko drums and war drum
  - the dragon's head, tail and coiled body (scenery in the void)
  - planks and balustrades
  - firecracker strips and lacquer decks
  - koi, lanterns and the pagoda

  The modeler is optional, later.
- **Sounds** (sound-effects-master, synthesised; no paid generation):
  - splash
  - drum boom
  - wheel creak and paddle slap
  - wooden clack and reversal crack
  - the dragon's gulp, rumble and drop
  - stream burble
  - firecracker crackle
  - plank creak
  - balustrade knock
  - the gauntlet's clacks and temple-drum DONG
  - the kicker's wooden thunk and whoosh
  - the wind dragon's inhale and gust
- **Music and voice:** no new music. An optional referee "Splash!" call would need OpenRouter (ADR 0017), so it is not planned by default.

## Tests a builder should write

- **Every hole:**
  - length 130-300 m
  - the leg gap holds with width stations and Planks
  - tapers only on straights
  - arcs wider than the width there plus 0.5 m
  - furniture on the floor with room
  - the start rows fit the tee
- **Determinism:** the rollback test's winding-hole check runs all six holes, with a tunnel ride, a Splash, a drum flight, a firecracker strip and a dummy reversal in the run.
- **Splash:** a ball into a pond, off a Plank (back to its start) or short of a drum's landing comes back still, at +1 stroke.
- **Ring-out return:** a fighter knocked off beside a leg comes back on that leg's nearest safe floor after 4 s. One knocked off a Plank comes back at its start. One splashing into a pond comes back on the bank.
- **Drums:** drum A lands balls arriving at 10-17.5 m/s and Splashes them at 7 m/s. Drum B lands balls at 9-16.5 m/s.
- **Mouth:**
  - a ball at 5 m/s into an open mouth comes out of the tail 2.5 s later
  - a ball at 9 m/s bounces off the teeth
  - a ball at 3 m/s rolls back down the lip
  - a shut mouth is a Bumper
- **Wheel, dummy, firecracker strip, stream, lacquer, bank:** each does what its section says, to balls and fighters.
- **Gauntlet:**
  - A ball at 8 m/s entering dummy 1 as it opens passes all three; one 0.5 s early or late is batted back.
  - A Parry on a grouped arm never shifts the group's phase.
  - A fighter struck in the gauntlet stays inside its walls.
- **Kickers:** each kicker's script numbers hold (Bamboo: lands past the gauntlet at 13.5 m/s or more; Thunder Drums: onto the dais at 11.2 m/s or more; Dragon tongue: lands at 12.5-18.9 m/s, Splashes slower). Below 8 m/s the ball rolls back. A fighter on the landing blocks the ball.
- **Wind:** a ball rolling across a gust gains about 7 m/s across in 1 s; none between gusts; a fighter drifts at 1 m/s.
- **Balance bench:** seeded bots on every hole, and a scripted shortcut-against-long-way bench for the three gambles, to check that they come out near even.

## Suggested build order (one builder helper each, Fable review on each)

1. **arena-builder:** width stations, path-coordinate furniture, Ring-out return where the fighter fell. Rebuild Bamboo Bend's shape with today's obstacles to prove it.
2. **arena-builder:** flying balls, Splash, ponds, streams, lacquer, wind dragons. Then Lantern Banks.
3. **arena-builder:** Hazard strikes on fighters (the wooden dummy with its Parry reversal and dummy groups, the water wheel), firecracker strips, kickers. Finish Bamboo Bend (gauntlet and ski-jump), then Waterfall Run.
4. **arena-builder:** drums, banked bends with balustrades, tier steps. Then Thunder Drums.
5. **arena-builder:** the dragon mouth and the war drum. Then Dragon Spine.
6. **arena-builder:** Planks. Then Cloud Stair. Remove the old holes from `GOLF_FU_COURSES`, and update the README.
7. **arena-builder (client):** flyover, ball framing and edge marker, hole map, and the picker's "one hole or the full course".
8. **stage-designer:** the six backdrops.
9. **sound-effects-master:** the sounds.
10. **playtester:** after steps 3, 6 and 7, and the shortcut bench after 6. `tests/smoke.sh` before merging into main.

Steps 1-2 come first. Steps 3-6 can then run in parallel worktrees. No paid generation is needed.

## Proposed glossary lines (the builder adds them)

- **Golf-Fu**: the race mode: everyone tees off together and plays their own ball; first in the cup wins the Hole, most Holes wins the course. Strokes are counted only for show. _Avoid_: minigolf, Battle golf.
- **Hole**: one Golf-Fu layout from tee to cup, a Round of Golf-Fu. _Avoid_: level, course (the course is all the Holes).
- **Leg**: one stretch of a Hole's winding fairway between bends. _Avoid_: lane, section.
- **Bumper**, **Riser**, **Slider**: as today (fixed post; pillar rising on a cycle; drum rolling back and forth).
- **Koi pond**: water in the fairway; a ball that rolls in Splashes, a fighter who falls in is rung out. _Avoid_: water hazard, lake.
- **Stream channel**: running water along the fairway that carries balls and pushes fighters. _Avoid_: river, conveyor.
- **Dragon mouth**: a stone dragon's head that swallows a ball rolling in at the right pace while its jaws are open, and drops it from its tail further on; balls only. _Avoid_: tunnel, portal, teleporter.
- **Taiko drum**: a drum flush in the fairway that throws a rolling ball high along its throw line and bounces a fighter. A **war drum** is a big one. _Avoid_: trampoline, jump pad.
- **Water wheel**: a bamboo wheel whose paddles block and bat balls and strike fighters. _Avoid_: windmill.
- **Wooden dummy**: a spinning wooden post whose arms bat balls and strike fighters; a Parry reverses it (in code `mook_jong`). _Avoid_: training dummy (that is the Training bot).
- **Firecracker strip**: firecrackers across a lane that boost a ball and shove fighters. _Avoid_: boost pad, speed pad.
- **Lacquered floor**: a slick deck balls slide far on. _Avoid_: ice.
- **Banked hairpin**: a bend whose outer side rises like a wall, edged by a balustrade no one can be knocked over. _Avoid_: half-pipe, berm.
- **Dummy gauntlet**: wooden dummies in a walled lane, turning in step, whose arms lift one after another as a wave you time a shot (or a sprint) through. _Avoid_: gate, blockade.
- **Kicker**: a ramp with a lip that launches a ball hit hard enough into the air; a slower ball rolls back. _Avoid_: jump, ski-jump (as the term), launcher.
- **Wind dragon**: a pale jade cloud-dragon head that inhales, then breathes a gust across the fairway, pushing balls and drifting fighters. _Avoid_: fan, wind zone (in UI).
- **Plank**: a narrow, railless walk across the void from one Leg to a later one. _Avoid_: bridge, beam.
- **Splash**: a lost ball returned to where it was last struck (a Plank's start, off a Plank). _Avoid_: out of bounds, OB, penalty.
- **Opening scrum**: the brawl on a Hole's opening lawn as everyone tees off at once. _Avoid_: melee.

## Open questions (each with a recommendation)

1. **Do fighters skid on lacquer?**
   - It would be funny, but it needs `Fighter.step` friction per surface.
   - **Recommend:** balls only at first; try fighter skid later.
2. **Who stands on a balustraded bank?** A bank with no Ring-outs may become a resting spot.
   - **Recommend:** it is fine. It is the long way's reward, and strikes still drain Balance there.
3. **The gamble balance numbers are estimates.**
   - **Recommend:** build the shortcut bench in step 6 and tune toward the shortcut winning 45-55% for a decent player. Tune by the mouth's speed window, the drums' skin size and the Planks' length; leave the long way alone.
4. **The see-saw** (a tea-tray floor that tips under a ball).
   - **Recommend:** keep it for a seventh hole later, since it is the one borrowed idea that needs new stored floor state.
5. **The ski-jump's apex** (about 6 m at lift 19) may leave the camera's view.
   - **Recommend:** keep it, since the camera's ball framing eases out for flying balls. If it still reads poorly, lower the lift to 17 and move the lip 1 m nearer the gauntlet.
6. **Stalls with no time limit.** For example, bots stuck on a hole.
   - **Recommend:** nothing in this course should stall a human. If all-bot or AFK Rooms stall, decide separately; this design does not need a limit.
