# Golf-Fu course redesign: nine holes

This was designed on 2026-12-19 from decisions the user passed on through the coordinator, and revised several times that day. Each revision followed the user's reading of a draft, the user's answers to a set of questions on new gimmicks, or a Fable review of the previous version (`build/REVIEW_FABLE.md`). The designer never spoke with the user directly.

## Changed after the user's lantern note

The user found the teleport lantern pairs too strong: two ball shortcuts on top of the gate bridge. This revision changes:

1. **Hole data and engine piece A: trap lanterns replace teleport lanterns.**
   - Lantern Banks' lanterns are now one-way traps that move on a wire. A ball rolling under one is thrown back up the hole to that lantern's exit.
   - There are two: gold sweeps across the tee Leg, and violet swings across the middle of the gate bridge.
   - The gate bridge is now the hole's only shortcut, and the violet lantern taxes only that route: a ball caught on the bridge goes back behind the gate.
   - The rules are under [Trap lanterns](#trap-lanterns-balls-only), and the hole is under [Lantern Banks](#2-lantern-banks-178-m).
2. **Course-wide: a relocated ball's stroke spot moves with it.** A ball dropped at a trap lantern's exit has its stroke spot reset there, so a Dunk afterwards can't return it forward.
3. **Client (step 9): an off-screen ball arrow and a "your ball went HERE" moment** after every teleport, throw-back or Dunk. See Engine changes, item 8.

## Changed after the bench

The bench (`build/golf_fu_bench.md`, measured on main 984a104) corrected this spec's numbers. The core-engine and fighter-rules builders are already working from the earlier version, so each change is marked with whom it affects.

1. **Fighter rules: landing on another Leg is a Ring-out** (it replaces the old leg-jump guard, which puffed a fighter back after 0.5 s and only counted forward jumps).
   - The bench found knocks carry a fighter 9.4 m past an edge at full Balance and 16-23 m at half, a smash about 53 m, and a knocked duck's umbrella 8.8-14.3 m. No hedge or gap width can stop that.
   - The rule: a fighter who leaves the floor (knock, glide, dash, Recovery) and lands where its path progress differs by more than `GOLF_FU_SKIP_GUARD` 20 m from where it left counts as rung out. That holds forward or back.
   - It comes back after the normal 4 s, on the Leg and at the path distance it left from.
   - Sanctioned routes are exempt: bridges, drum B's throw and boats.
2. **Fighter rules: a Recovery heads for the Leg the fighter left from**, never the nearest Leg. On a real 8 m gap, the bench's Recoveries took the far Leg 5 times.
3. **Core engine: hedges stay only where gaps are under 8.5 m** (Thunder Drums). The rule above covers every wider gap. There is no change to the hedge test, only to its reason.
4. **Fighter rules: carry zones need their own pickup.** Walking into a ball never moves it today (fighters pass through balls).
   - The one contact is the duck's glide landing, which whacks her own ball 0.84 m and counts it as a stroke. That is worth fixing or keeping on purpose.
5. **Bots, before any hole is built: fix the lone-bot stalls the bench found.**
   - The panda taps Combos forever beside its ball at a rail (serpent s 114.6, pagoda s 76.9).
   - The sprinting elephant walks into a rail with its ball 0.7 m away (pagoda s 71.8).
   - With no time limit, these stall a Room.
6. **Bot gate formula:** a hole's expected time is length / 5.5 + 2.0 s per stroke, times 1.5 for gimmicks, and a lone bot must finish within twice that on 20 seeds. The old figure was 1.2 s per stroke.
7. **Hole data only (no builder yet):**
   - Bamboo Bend's lacquer starts at s 78, just past the pace mark (s 76), so a full Swing let go on the cue makes the gauntlet.
   - The courtyard's doors are 226° apart.
   - The dragon tongue's speed range is capped at a real Swing's 14.6 m/s.

Times corrected throughout:
- **Per stroke:** 1.6-2.3 s, not 1.2.
- **Per hole alone:** 60-120 s, not 35-65.
- **Full putts:** 45 m (heavy), 41 m (medium), 37 m (light).
- **Does the ball wait?** It waits for a walker (0.7-2 s on long putts), but not for a sprinter, who gets there first.

**What the user decided:**
- **Holes:** every hole winds and is 130-300 m long. The course has nine holes, each built round two or three gimmicks with a clear identity.
- **Picking holes:** the Room's hole picker offers one hole or the full course, so every hole must stand alone.
- **A pure race:**
  - The first ball in the cup wins the hole.
  - Strokes are only shown.
  - There is no time limit, and no chips: every Swing is a flat putt.
- **Fighters:**
  - A fighter rung out comes back where it fell, after 4 s.
  - A koi pond is a Ring-out.
  - Obstacles hit fighters as well as balls.
- **The start:** three or four golfers start in two rows, and the front row rotates each hole.
- **The walk:** the walk deciding the race is fine, because the walk is where the fighting happens.
  - Every fighter walks and sprints at the same speed in Golf-Fu.
  - A catch-up rule slows a clear leader.
  - Route choice for fighters matters most. Ball-only shortcuts may stay modest.
- **Shortcuts** are real gambles, edges taper smoothly, and ideas may be borrowed freely from minigolf games, naming the source and copying no whole hole.

**Sketches:**
- `docs/golf-fu-sketches/overview.png` shows all nine holes at one scale.
- `hole-N-*.png` is one sheet per hole, with its own legend.
- `python3 tools/golf_fu_sketch.py` redraws them and checks every hole:
  - length and leg gap
  - bends, and tapers only on straights
  - furniture on the fairway, courtyard and bridge clearance
  - drum and kicker flights
  - where hedges are needed
  - every stream ending in its pool
  - no taper steeper than 0.2 m of half-width per metre
  - the abacus starting closed (every gap under 0.9 m, the narrowest fighter)
  - balls at 8-11.2 m/s fitting through the gauntlet's wave with at least 0.3 s of slack (tested); walkers of each size fitting through (measured, not yet a test: only 0.05-0.35 s on the early side)
- The script holds every waypoint, width station, height and obstacle position, for a builder to copy.

## The course at a glance

| # | Hole | Path | Built round | Fighter's choice | Difficulty |
|---|------|-----:|-------------|------------------|:---:|
| 1 | Bamboo Bend | 151 m | the dummy gauntlet; the pincer before the green; a bamboo ski-jump (kicker) into the gauntlet | ride the gauntlet's wave | 1 |
| 2 | Lantern Banks | 178 m | the gong gate bridge; trap lanterns on wires; a stream and koi ponds | strike the gong and race the gate, or walk round; time your putts past the lanterns | 2 |
| 3 | Jade Pavilion | 161 m | ice and sticky rice; the giant abacus | shove the abacus open (or shut on a rival); keep your feet on the ice | 2 |
| 4 | Thunder Drums | 144 m | throw drums (balls and fighters); gong walls; a cluttered way round; a dais kicker | hit a drum square and fly the gap, or play the cluttered hairpins | 3 |
| 5 | Bell Temple | 184 m | the carry stair; the turning courtyard; the temple bell | carry your ball up the stair or chance the chute; time the courtyard's doors | 3 |
| 6 | River Festival | 219 m | the backward river and dragon boats; the moving cup | ride a boat across (the river sweeps swimmers and balls back) | 4 |
| 7 | Dragon Spine | 244 m | the dragon mouth (ball); the crumbling dragon's back (fighter); a dragon-tongue kicker | cross the crumbling back before it falls, or walk the corner | 4 |
| 8 | Waterfall Run | 275 m | the pachinko board; bamboo water wheels; streams | timing the full-width wheels; down the peg board | 4 |
| 9 | Cloud Stair | 291 m | the windy Plank; the see-saw bridge; cloud steps | the bridges (wind, tilt, no rails) or the long climb | 5 |

- **Length and order:** 1,848 m in all. The three short holes (1, 3, 4) each carry a strong twist. The longest holes come last.
- **Difficulty:** holes 1-3 each teach one family:
  - Bamboo Bend: rhythm.
  - Lantern Banks: water, bridges and timing things that move.
  - Jade Pavilion: surfaces.

  Holes 4-6 add moving routes, and 7-9 mix them over the void.
- **Course time:** everyone walks at 5.5 m/s.
  - **A stroke** costs 1.6-2.3 s (benched): the charge (1.0 s light to 1.4 s heavy at full), 0.3 s recovery, and lining up.
  - **A full putt** rolls 45 / 41 / 37 m (heavy / medium / light).
  - **A hole** takes about 60-120 s alone at today's bot pace (about 40 s per 100 m walking, 28 s sprinting), more in a scrum.
  - **The full course** (1,848 m) should run about 12-18 minutes with four players, fighting included. If that is too long for a party, the picker's single holes are the short game.
- **Every hole stands alone:** its own mood, gimmicks, opening and a way out of the scrum.

## Course-wide rules

### Standard walking speed
- In Golf-Fu every fighter walks at `GOLF_FU_WALK` 5.5 m/s and sprints at `SPRINT_MOVE_MULT` (1.35x, so 7.4 m/s), whatever its archetype.
- Traits that change walking speed (for example Prance) do nothing in Golf-Fu. The trait line in the picker greys out there.
- Everything else stays per animal: weight, Balance, reach, power, charge time and Signatures.
- **Signatures that move a fighter** (dashes, glides, hops) still work. Landing on another Leg counts as a Ring-out (below), so they can't skip a hole. The duck's glide carries 5.1-5.3 m above floor level and can reach a ledge 6.7-6.9 m out.
- **Signature speed boosts:** a Signature whose effect is a timed walking-speed boost gives no speed in Golf-Fu, but keeps its other effects. (Open question 1.)
- Ball speed still differs by power: a full Swing sends a ball about 13.3 m/s for a light fighter and 14.7 m/s for a heavy. Every speed gate below is 11 m/s or less, so every archetype can make it from close enough. On the flat, a full Swing still has 11 m/s after 11 m (light), 15 m (medium) or 19 m (heavy).

### Front-runner (the catch-up rule)
- **Who:** the Front-runner is the fighter whose **path progress** leads the next fighter's by at least `GOLF_FU_CATCHUP_LEAD` 15 m. At most one fighter at a time.
- **Measure fighters, not balls:**
  - The walk decides the race and the fighting happens round fighters.
  - Balls jump about (trap lanterns, kickers, mouths), which would make the lead flicker.
- **Path progress:**
  - On the path, it is the path distance of the spot the fighter stands on.
  - On a Plank, bridge or boat, it runs evenly from the start s to the end s.
  - While waiting to come back from a Ring-out, it is the progress of its return spot.
  - In the air (a drum throw), it is the progress of the spot it left from.
- **Hysteresis, so it never flickers:**
  - **On:** the leader's lead reaches 15 m.
  - **Off:** the lead drops below `GOLF_FU_CATCHUP_RELEASE` 10 m.
  - **Minimum hold:** it stays on, or off, for at least `GOLF_FU_CATCHUP_HOLD` 2.5 s after each change. A new leader can't take it over until the old one has been off for that long.
  - **On a Ring-out:** the Front-runner loses it at once.
- **The effect** (recommended): the Front-runner **can't sprint**. Holding sprint does nothing; it walks at 5.5 m/s while the others sprint at 7.4, so a clear gap closes at about 1.9 m/s.
  - `GOLF_FU_CATCHUP_WALK` 1.0 multiplies its walk. Keep it at 1.0 unless the bench shows the leader still escapes, then try 0.9.
  - Dodges, strikes, Parry, Signatures and its ball's strokes are untouched.
- **Cues:**
  - **On:** a red paper lantern pops up and bobs above the fighter's head, with a low festival drum BONG. Its name tag and its hole-map dot get the lantern too.
  - **Off:** the lantern blows out in a puff of smoke, with a soft wind-chime.
  - Readable from across the screen in a four-player scramble.
- **Fit with the holes:** a Front-runner can't sprint through the gauntlet's wave (walking still rides it), has less time at the gong gate (it still makes it, about 1.6 s to spare), and wades the flood at wading pace like everyone. Several gimmicks reward sprinting, so the catch-up rule bites where the routes are.
- **Bots** treat the Front-runner as their favourite target when one is in reach.
- **Determinism:** the state is the Front-runner's index, its start tick and the last change tick, kept in `GolfFu` or `RoundSim` script variables.

### Starts and the opening scrum
- **Tees are 13 m wide** (half-width 6.5) for the first 16-18 m, then taper smoothly on a straight to 9 m.
- **Two rows:** three or four golfers start in two rows, the second a strike's reach further on.
  - **The front row rotates each hole:** on the full course the start order shifts one place per hole, so everyone starts in front equally often.
  - For a single hole, the order is drawn from the Match's seeded generator.
- **Every hole has a way out of the scrum, at a price:**

| Hole | Way out | Price |
|------|---------|-------|
| Bamboo Bend | a quiet lane behind a row of bamboo clumps | it ends in sand |
| Lantern Banks | the stream fast lane | overshoot and it pours into a koi pond |
| Jade Pavilion | the right side past the sticky rice | rice patches stop a careless ball dead |
| Thunder Drums | drum A, 9 m from the tee | it is beside the scrum, and a weak hit is Dunked |
| Bell Temple | a quiet lane outside a row of stone lanterns | a Slider waits at its end |
| River Festival | the wide quay, round the market stalls | the stalls bounce a hurried shot |
| Dragon Spine | a quiet lane outside the basalt spires | a Slider waits at its end |
| Waterfall Run | the stream fast lane, now off the start line | it ends in a plunge pool |
| Cloud Stair | a quiet lane behind a row of stone posts | it is narrow and the tee hedge is on its other side |

### Dunk (a lost ball)
"Splash" is on the glossary's Avoid list, so a lost ball is now **Dunked**.
- **When:** a ball ends in a koi pond or plunge pool, falls off a Plank, bridge or gone tile, or flies off the course into the void.
- **Where it comes back:** after about 0.6 s it comes back still to the spot it was last struck from. Off a Plank or bridge, it comes back to the end its stroke started on.
- **Strokes:** the count goes up by one for show.
- **A ball moved by something else:** if a drum, kicker, boat, bell boom or a rival's Shockwave moved the ball, the stroke spot is still the last spot its **own fighter** struck it from.
- **A ball thrown back by a trap lantern** is the exception: its stroke spot becomes the lantern's exit. Otherwise a Dunk soon after would send it forward again.

### Ring-out return
- **Where:** a fighter rung out comes back after `GOLF_FU_RESPAWN_TIME` (4 s), on the Leg it last stood on, at that spot's path distance, moved in to the nearest safe spot across the fairway. It never returns to "the nearest floor in space", which could be another Leg.
- **Safe** means:
  - inside the rails by the fighter's radius plus 0.75 m
  - clear of solids, water, streams, dummy sweeps and gone tiles
- **Off a Plank, bridge, see-saw or the dragon's back:** it comes back at the end it stepped on from.
- **Into a koi pond:** it counts as a Ring-out, and the fighter comes back on the bank by the same rule.
- **The tide shallows are floor:** fighters wade there and are not rung out.

### Landing on another Leg, and hedges
- **The rule:** landing on another Leg counts as a Ring-out. It replaces the old leg-jump guard.
  - It applies to a fighter who leaves the floor (knocked, gliding, dashing, Recovering) and lands where its path progress differs by more than `GOLF_FU_SKIP_GUARD` 20 m from where it left, forward or back.
  - It comes back after `GOLF_FU_RESPAWN_TIME` (4 s) on the Leg and at the path distance it left from.
  - The bench showed why no gap is wide enough: knocks carry a fighter 9.4 m past an edge at full Balance, 16-23 m at half and about 53 m as a Smash. A knocked duck's umbrella reaches 8.8-14.3 m.
  - So being knocked across to another Leg costs what falling does. It is never a shortcut, and never a jackpot for the attacker either.
  - Sanctioned routes are exempt: Planks, bridges, the dragon's back, the see-saw, drum B's fighter throw and boats.
- **A Recovery** heads for the Leg the fighter left from, never the nearest Leg.
- **Hedges:** where a Leg's edge comes within `GOLF_FU_HEDGE_GAP` 8.5 m of a Leg more than 40 m of path away, the script draws a **hedge**: a full-height wall for fighters and balls.
  - Drum and kicker flights pass over it.
  - Hedges are for readability where Legs nearly touch, not the guard. Today that is Thunder Drums' tee lawn, middle terrace and dais.
  - Wider gaps (Lantern Banks 9-11 m, Cloud Stair 13 m) stay open, so Ring-outs still happen there.

### Obstacles that hit fighters
- **Hazard strikes:** the wooden dummy's arms, the water wheel's paddles and the gate's falling portcullis drain Balance and knock back by a fixed amount, without the Golf-Fu fighter multiplier. On a fighter at zero Balance they Smash.
  - A Dodge passes through all three.
  - A Parry reverses a lone wooden dummy.
- **Walls:** balustrades, hedges and the gauntlet's bamboo walls are full-height walls in the simulation.
  - They hold every knock, but not a Smash: a Smashed fighter flies over them and is always rung out, coming back where it fell (decided 2026-12-20, open question 2).

## Fighter routes and ball flourishes

From the bench: everyone walks 5.5 m/s and sprints 7.4 m/s, a full Swing rolls about 41 m (medium), and a stroke costs 1.6-2.3 s.
- **Does the ball wait?** It waits for a walker (0.7-2 s after a long putt). A sprinter arrives first or ties at every charge. Only the Front-runner, who can't sprint, is always waited for.
- **Fighter routes** carry the fighter. They save walking: about 1 s per 5.5 m at a walk, 26% less at a sprint (the gate's 27 m is 5 s walking, 3.6 s sprinting). They are where the gambles live, each tuned to save about 3-5 s against a real risk.
- **Ball flourishes** move only the ball. They are worth about a stroke (1.6-2.3 s), and the distance they skip, which the fighter must still cover.
  - They are there for fun and for skill, not to decide the hole.
  - The exception would be a flourish ending next to the cup, since the first ball in wins; none lands within 15 m of a cup.

### Fighter routes (estimates, medium fighter)

| Hole | Route | Saves | Risk | Balance |
|------|-------|------:|------|---------|
| Bamboo Bend | ride the gauntlet's wave (forced) | - | mistime it and the arms strike you back | the hole's rhythm test |
| Lantern Banks | the gong gate bridge | 124 m of 178 | a Swing on the gong (~1 s), a full charged Swing through the gate within its 4 s, 24 m of railless bridge over koi water, rivals using your opening, and the violet trap lantern swinging across it | good with the gong to yourself; a coin flip in a crowd; a mistimed bridge putt goes back behind the gate |
| Jade Pavilion | shove a lane open in the abacus | - (forced) | rivals shove it shut; the ice skids | the hole's brawl |
| Thunder Drums | drum A's and drum B's fighter throws | 79 m and 25 m | walk on square (at the red ring); clip the rim and you drop short into the gap; a strike in the air is a Ring-out | even in a crowd, good alone |
| Bell Temple | carry the ball up the stair, or putt the chute | - | a hit while carrying drops the ball down the stair | the hole's carry fight |
| River Festival | ride a dragon boat (the only way over) | - | the boats wait 5 s and leave on the horn; rivals on both boats Swing, Parry and shoot across the gap; knocked overboard, the river sweeps you back to the bank | the hole's brawl |
| Dragon Spine | the crumbling dragon's back | 55 m, ~10 s (was 19 m) | stop on it (struck, Parrying, fighting) and you fall; it stays broken behind you for 8 s, so a follower can't use it | strong for the first across, shut for the next |
| Waterfall Run | none: every wheel spans the fairway | - | the paddles strike fighters and bat mistimed balls back; only timing gets through | - |
| Cloud Stair | the windy Plank, the see-saw bridge | Plank 61 m, see-saw 53 m, ~10-11 s (were 25 m) | gusts push fighters off the Plank; the see-saw tips under rivals; no rails | about even with a rival near; good alone (a few seconds) |

- **The Plank alone:** the review found the Plank nearly strictly better when alone. Now:
  - The gust can push a fighter off, about 3.6 m in a gust against a 2.6 m Plank.
  - A Front-runner can't sprint the calm.
  - The saving is down to 25 m.
  - Plank 2 is the see-saw.
- **Dribbling:** none. The bench found walking into a ball never moves it, so a ball on a Plank must be putted.

### Ball flourishes (about one stroke each)
- **Trap lanterns** (Lantern Banks) are the opposite of a flourish: a ball rolling under one is thrown back up the hole. The flourish is putting through a gap the lantern has just left.
- **Kickers:** Bamboo Bend's ski-jump into the gauntlet (10.9 m/s or more at the lip), Thunder Drums' dais kicker (9.5 m/s or more) and Dragon Spine's dragon tongue (10.4 m/s or more, short is Dunked).
- **The dragon mouth** (Dragon Spine): any pace into open jaws (a soft putt to a full Swing; the jaws' timing is the only skill), out at the tail about 77 m on, resting lined up in front of the dragon tongue. With a stroke worth 1.6-2.3 s, it is a showpiece, not a gamble. (It took only 4-7 m/s through a narrow lip at first: the user found it too hard and the speed rule unreadable.)
- **Drums A and B and the war drum** throw balls.
- **Streams** (Lantern Banks, Waterfall Run): the flow is a floor, not a brake. A ball in the stream never drops below the flow (6 m/s). The gamble is overshooting into the pool at its end. Waterfall Run's first stream is a **race** instead (12 m/s, `GOLF_FU_STREAMS_RACE`, no pool): a boost round the first bend.
- **The pachinko board** (Waterfall Run) sorts the ball into one of four slots.
- **The moving cup and the bell's shake** change the final putts, not the route. (The magnet jade family remains, on no hole: the playtest found Jade Pavilion's did nothing.)

## The holes

Path distance is `s` from the tee, across is `+` to the golfer's right, as in the sheets. The camera looks from the bottom of each sheet.

### 1. Bamboo Bend: 151 m (teaching hole)
- **Mood:** misty jade dawn in a bamboo grove. Gold light through the stalks, birds lifting, soft greens and creams.
- **Shape:** a lazy S, nearly flat (a 0.6 m hump).
  - A 17 m tee lawn (s 0-18) tapers to 12 m round the first bend, then to 9 m before dummy A (s 52-59.5).
  - The fairway tapers again (s 81.5-89) into a 6 m walled lane, **the dummy gauntlet** (s 88.5-101.5), then the 6 m bamboo gate round the bend to s 116.
  - It widens to a 13 m green (s 140-150).
  - Widths changed on the coordinator's brief after the first play: a wider kickoff, and wide and narrow stretches in turn.
- **Gimmicks:**
  - **The dummy gauntlet:** three wooden dummies in a row (s 91, 95, 99; sweep 2.3 m), one group, neighbours turning opposite ways like gears.
    - Their tips stop 0.7 m from the bamboo walls, so no ball slips past.
    - The lane floor is ice (the slick-floor gimmick, data key `lacquer`), so a ball barely slows through it.
  - **The rhythm**, in a 4 s cycle:
    - Clack, clack, clack on the beats, then a temple-drum DONG.
    - Every prop's sound (the dummies' clacks and DONG, a water wheel's turn, a lantern's ting, a court's ratchet) plays only while the prop is on screen, softer toward the screen's edge, and one clack at a time (playtest: "the clicking from all the puppets gets grating"; `Rules.GOLF_FU_PROP_SOUND_*`).
    - Dummy 1 lifts its arms for 1.6 s (`GOLF_FU_GAUNTLET_OPEN`), dummy 2 opens 0.7 s later, dummy 3 0.7 s after that, so the open stretch travels down the line at about 5.7 m/s.
    - **Fighters** walking in beside the posts on the DONG ride the wave through unstruck (tested); 2 s early they are struck.
    - **A ball:** the polished lacquer starts at s 78, 2 m past the pace mark (s 76), so the approach barely slows a ball, though the 0.6 m rise to the gauntlet does. (Lacquer right from the mark timed the same, but a ball resting just before it got batted back to the same spot every time.)
      - The mark (s 76, `GOLF_FU_GAUNTLET_MARK` 15 m before dummy 1) lights with a soft tick 0.1 s after the DONG (`GOLF_FU_GAUNTLET_RELEASE` -0.1): the ball's cue.
      - **A real timing challenge, set for a skilled player's full Swing.** After the user's first play the gauntlet was "super easy", so its opening went from 2 s to 1.6 s. Each speed's own window is now 0.45-0.7 s (it was about 1.2 s).
      - Every animal's full Swing (13.3-14.7 m/s) gets through let go within 0.15 s of the cue; heavies' (14.7) a hair late, lights' (13.3) a hair early.
      - A three-quarter Swing (11.4-12.6 m/s) goes 0.3 s before the cue, within 0.15 s.
      - 0.55 s off the cue a full Swing is stopped. Softer Swings have a window too, earlier still.
      - All measured with a ball rolled from the floor at the mark at a real Swing's launch speed, on the hole (tests). The first tests threw it from 0.4 m up, so it lost pace on landing and the numbers were too kind.
    - Early or late, an arm bats it back.
  - **The bamboo ski-jump** (a kicker, lip at s 87.5, across -1.6, lift 2.5): no longer a way round. A ball at 10.9 m/s or more at the lip only hops into dummy 1's mouth (landing about s 91) and is still on the gauntlet's timing, with a gamble on the bounce: over a cycle about a third of full Swings get through. (At lift 20 every full Swing from the mark flew the whole gauntlet with no timing: the user found the gauntlet "completely skippable".)
  - Wooden dummy A mid-fairway (s 60), the lesson before the gauntlet. It sits off centre, and bots walk round its sweep.
  - **The pincer** (s 132, dummy group 1): two dummies side by side across the 9 m approach (across ±2.25, sweep 2.1), shut across its whole width, both lifting their arms together on the second clack (`GOLF_FU_PINCER_LIFT` 1 s into the cycle) for `GOLF_FU_PINCER_OPEN` 1 s. A gate that opens all at once, off the gauntlet's beat, rather than a wave. An approach shot at 11 m/s gets past for about 1 s in each 4 s.
  - **The cup is calm.** There was a dummy B over the cup; the user found the putt under it too tight ("it has to slow down enough to get into the hole ... with the dummy pushing it away"), so it went, and the pincer came instead. The nearest sweep stops 11 m short of the cup.
- **Way out of the scrum:** the quiet lane behind the bamboo row ends in sand.
- **Fighting:** the opening scrum, dummy A (drain a rival, then shove them into the arms), the gauntlet (a fighter waiting for the wave is a target; its walls stop a knock, but a Smash is still a Ring-out), the pincer and the green.
- **Bots:**
  - Walk round dummy A.
  - Enter the gauntlet on the DONG (the open windows are a pure function of the clock).
  - Shoot from the pace mark when the families' timing check (`clear_shot`) says the ball's whole run is clear.
  - Through the pincer the same way (the families' timing check). Never try the ski-jump at first.
  - Bots do not yet time the gauntlet well: several lone bots don't hole out. Their test is only a crash check; the hole is set for players.

### 2. Lantern Banks: 178 m
- **Mood:** warm lantern-lit evening in a palace garden. Red paper lanterns doubled in still koi water, willows, fireflies, a moon gate at the green.
- **Shape:** a hairpin round a koi pond, the return Leg running back beside the tee Leg, 20 m apart (an 11 m gap), then a dog-leg to the green. Flat.
- **Gimmicks:**
  - **The gong gate bridge:**
    - A red-lacquer bridge, 2.6 m wide and railless, crosses the koi water from the tee Leg (s 22, 18 m from the tee) to the dog-leg (s 146, 26 m from the cup): 24 m long, about level, and skipping 124 m of the 178. (Playtest: the old bridge, s 60 to 107.5, "only skips a super small minor turn"; the user asked for it near the start, skipping most of the hole.)
    - A portcullis gate where it leaves the tee Leg opens for `GOLF_FU_GATE_OPEN` 4 s when anyone strikes **the gong** beside the path (s 12, across +3.4, 11 m from the gate), with a Swing, Combo hit, projectile or a ball at 3 m/s or more.
    - A ball needs a hard charged Swing (12 m/s or more from the bridge's start) to reach the dog-leg; softer, it stops on the bridge (play it again from there, on railless planks). Shut, the portcullis stops any ball. Off the line, it falls into the koi water: a Dunk.
    - The tee Leg narrows to 9 m to s 56 and the return Leg from s 98, so the two Legs never come within 8.5 m (no Hedges) now that the old bridge's ends are gone.
    - It can't be shut early or held open. Anyone's ball or fighter may use it while open.
  - **Trap lanterns** (balls only; rules under [Trap lanterns](#trap-lanterns-balls-only)):
    - **Gold**, on the tee Leg at s 31: it sweeps across the fairway from across -1.0 to +3.6 and back every 4.5 s. Only the stream lane (ball centre across -4.2 to -1.9) is never under it. A ball caught here drops at the gold exit, s 8 across -1.0, just behind the opening scrum: 23 m back. The gate bridge leaves before it, so only the long way round passes gold.
    - **Violet**, hung across the middle of the gate bridge: it swings from 1.8 m out over the koi water on one side to 1.8 m out on the other, every 3 s. The bridge is 2.6 m wide, so no lane on it is ever clear: you time it. Its middle is shut a third of the time, and the longest wait is 0.6 s, so the 4 s gate gives two or three clean windows. A ball caught here drops at the violet exit behind the gate, s 16 across +0.5, between the gong and the gate.
  - **Stream and koi ponds:** the stream fast lane along the tee Leg's left (s 10-69) pours into a koi pond at the hairpin's entry. It is now also the one lane the gold lantern never crosses, so dodging the lantern means risking the pond. Another koi pond lies behind the cup.
  - A Riser in the hairpin, a Slider on the dog-leg, sand.
- **The gate's gamble:** the striker gives everyone behind them the same 4 s.
  - Strike it with your ball on the way past (a soft putt into the gong) and you lose nothing but aim.
  - Strike it with a Swing (about 0.45 s) and the gate is 11 m away: walk to your ball, lined up on the bridge, and let go a full charged Swing before the 4 s are out. Two strokes at least (one to line up, one across), against five or six round the hairpin.
  - The bridge has no rails over koi water: a knock off it is a Ring-out (back to the bridge's start) and a ball off it is Dunked.
  - **Then the lantern:** the gate's 4 s and the violet lantern's 3 s beat must both line up for a ball. A mistimed bridge putt goes back behind the gate, which may have shut by then. Fighters walk under it, so a fighter can still take the bridge and leave the ball to go round.
- **What a throw-back costs:**
  - Gold: about 20 m of walking plus one stroke, 5-6 s, like a Dunk.
  - Violet: a walk back off the bridge (10-15 m) plus one stroke, and then the gate again (the gong rests 1.5 s after the gate slams) or the hairpin. Cheap next to the 124 m a clean crossing saves, so the gate is worth trying again; what it costs is time while rivals walk on. Walking the hairpin is never taxed by it.
- **Identity:** "the garden that fights back". One big shortcut, the gate, which everyone shares, and two lanterns that punish blind long putts. Hole 2 now teaches reading moving things as well as water and bridges, and there is no second ball shortcut (open question 11).
- **Hedges:** none. The gap is 9-11 m and stays open for Ring-outs. Landing on the other Leg counts as one.
- **Fighting:**
  - The opening scrum, right beside the gong and the gate.
  - The gong (everyone wants it struck when they are next to the gate), the bridge and the hairpin.
  - A rival's ball near a lantern's wire is a target: a Shockwave or a knock into the lantern sends it back, and that counts.
- **Bots:**
  - Walk the hairpin by default.
  - Take the gate if it is open and they can reach the gate line in time (a pure function of the gate tick and the distance).
  - Never strike the gong for others at first.
  - Before each putt across a lantern's wire, predict and wait (see Trap lanterns, Bots). Fall back on the clear lanes: the stream lane past gold. On the bridge there is no clear lane, so a bot that can't find a window within the gate's time walks the ball round.
- **As built (holes-2 branch):** the tee is 16 m wide, the return Leg narrows to 7 m at s 126-134, and the green's koi pond fills the corner by the end wall (s 177.8, across -5.2), so no ball rests in a pocket where every shot is Dunked. It is no longer flat: the tee Leg runs down 1.1 m to the hairpin's pond, the return Leg climbs 0.9 m to the dog-leg (lowered from 2.1 m so the gate bridge lands level; the whole hole sits 0.8 m higher, its tee at 2.2 m), and the dog-leg drops 0.6 m to the green.

### 3. Jade Pavilion: 161 m (short hole)
- **Mood:** a moonlit winter palace. Red-lacquer halls with jade roofs under snow, braziers glowing, frost on the balustrades, lantern light on polished floors.
- **Shape:** a U of halls climbing a 0.6 m terrace. A 17 m tee court (s 0-16, 13 m to s 40) with sticky rice spilled from festival carts, then a lacquered hall up, across and down to a 13 m green.
  - Widths: 17 m tee court, 13 m felt to s 46, then 9 m, a 7 m lacquered corridor round the first corner (s 62-86.5), 9 m halls through the abacus, and a 13 m green.
  - The 0.6 m terrace climbs on the felt (s 30-70), not in the halls: on lacquer a slope rolled resting balls back.
  - The last hall drops the 0.6 m again down the green (from the last corner to the end), so a putt past the cup runs on toward the rice line. A ball at rest stays put, and putts of 1.5-4 m/s from 4-10 m drop.
- **Gimmicks:**
  - **Ice:** the halls (s 62-146) are frozen over. (Playtest: the old shiny red lacquer floor "doesn't look right"; the user asked for "slippery ice like the ice level". The rules are unchanged; it is drawn with the Frozen Pond's ice shader, edged in white frost, on Bamboo Bend's gauntlet lane too.)
    - Balls roll at a quarter of normal friction.
    - Fighters skid: they gain and lose walking speed slowly, and knocks carry 1.5x, so the hall's open sides are deadly.
    - The lacquer runs on over the green (to s 158).
  - **Sticky rice:** white rice-paste patches stop a ball dead, and fighters wade through them at 60%. Two patches lie on the tee court, one beside the green, and a catch line behind the cup.
  - **The giant abacus:** three rods across the hall (s 109.5, 116, 122.5: spaced 6.5 m so a ball can rest between them), three red beads each (1 m radius). Heavy wooden beads deaden a ball (it keeps 30% of its speed off one), so a ball off a shut rod does not skate back down the lacquer. At the start every gap on every rod is 0.6-0.8 m, too narrow for a ball (1.3 m) or the narrowest fighter (0.9 m, a light).
    - A strike shoves a bead along its rod; on lacquer it slides far.
    - A small paper lantern hangs at each end of a rod's beam, lit while a ball fits through that rod. (Playtest: the old glowing yellow floor band over an open gap is gone.)
    - Beads knock beads, so you can open a lane for yourself, or close one on a rival.
  - **No magnet jade.** It stood 2.8 m right of the cup; the playtest found "the glowing green thing at the end isn't doing anything", so it was removed from this hole.
- **The twist:** shoving and skidding round the abacus, then a putt on ice.
- **Fighting:** the opening scrum, the abacus (shove, block, ring out on the lacquer), the green.
- **Bots:**
  - Aim to stop short of rice.
  - At the abacus, strike the bead in front toward the wider side until their line is open.
  - Putt softer on lacquer.

### 4. Thunder Drums: 144 m (short hole)
- **Mood:** festival afternoon at a drum temple. Red-lacquer drum towers, banners, paper streamers, an orange haze, fireworks puffing far off.
- **Shape:** a tight Z of three terraces at 0, 1.2 and 2.4 m, joined by two **gong-wall hairpins**, up to a raised **drum dais** (a 0.5 m tier step).
  - A 17 m tee lawn (s 0-14) tapers to 9 m; the middle terrace pinches to 7 m round its Bumper and on past drum B (s 72-100), then 9 m; the dais widens to 12 m.
- **Gimmicks (changed after the user's playtest: "make them activate when anything jumps on them, and put more ball obstacles in the way"):**
  - **Throw drums:** no beat, no timing, no shot-strength window. Anything that comes onto a drum is thrown along its line in a fixed 1 s arc: a ball rolling on (any pace over 1 m/s) and a fighter stepping, landing or being knocked on.
    - **The risk is the landing:** the throw lands on the target only for a square hit. How far off the drum's middle the thing was heading (0 to the radius) shortens the throw by up to `GOLF_FU_DRUM_GLANCE` 0.6: a glancing hit drops short into the gap, a Dunk for a ball (a stroke, back where it was struck) or a Ring-out for a fighter.
    - **Drum A** (s 13, beside the scrum) throws onto the middle terrace (s 92): a 79 m skip of the first hairpin and the cluttered terrace. From the tee, aims within about 0.4 m of its middle (about 2 degrees either way) land it; wider ones on the drum are Dunked; past the rim the ball plays on down the lawn. A ball lands dead (1 m/s on).
      - Hedges stay, with a gap where drum A's throw crosses each (`hedge_gaps`: the lawn s 10.5-15.5, the middle terrace s 89.5-94.5), so its fighters fly through.
    - **Drum B** (s 95, across 1.8) throws onto the top terrace (s 119.5): the second hairpin, 25 m.
    - A thrown fighter is a sanctioned flight (no skip Ring-out); struck in the air, it falls into the gap: a Ring-out, back on its Leg.
    - Readability: a red bullseye ring round each drum's middle, its gold chevrons along the throw line, a see-through gold disc at its target.
  - **A cluttered way round (ball obstacles on the normal route):** a rolling drum (Slider) across the lawn at s 22, a Bumper at s 28 making a chicane with the one at s 34, a Riser at the first hairpin's top (s 62), and Bumpers at s 80 and s 86 making a chicane on the middle terrace with the one at s 74.
  - **Gong walls:**
    - The hairpins' outer rails are stone balustrades with bronze gongs set in them.
    - A ball off a gong comes away faster (pinball), so a hard shot whips round.
    - A fighter knocked into a gong is bounced back with a BONG and loses nothing more.
  - **The dais kicker** (lip at s 126, lift 14): at 9.5 m/s or more, the ball flies the Slider onto the dais; softer, it rolls back. The flat way is to wait for the Slider.
- **Hedges:** the tee lawn, the middle terrace and the dais are 5.5-7 m from Legs 79-135 m away, so hedges run along those edges.
- **Fighting:** the scrum by drum A, knocking fighters off their line onto a drum's rim, the landing zones, the dais.
- **Bots:**
  - Walk the hairpins, or walk straight at a drum's middle when its target is far nearer where they are going.

### 5. Bell Temple: 184 m
- **Mood:** a misty mountain monastery at dusk. Incense smoke, monks' lanterns, cedar, a great bronze bell, distant peaks in violet.
- **Shape:** a tee court and a long first Leg, then a 3.2 m **stair** up to a round **courtyard**, then a high Leg to the green.
- **Gimmicks:**
  - **The carry stair** (s 76-97):
    - The stair's step edges stop a rolling ball, so it can't be putted up the stair.
    - In this **carry zone**, walking over your own ball (resting, or slower than 2 m/s) picks it up.
    - Carrying, you walk at `GOLF_FU_CARRY_WALK` 0.75x and can't sprint. Swing sets the ball down in front of you, Dodge and Parry keep it.
    - Any hit knocks it loose and it bounces back down the stair. Leaving the zone sets it down at the edge.
    - **Bamboo spikes** (added after the user's playtest: "make some moving things in it you need to dodge"): four rows across the steps (s 90, 95, 100, 105; not the chute), each on its own beat of a `GOLF_FU_SPIKE_CYCLE` 2.4 s cycle: down, a 0.6 s tell (the tips peek out and tremble, the frame glows red, a wooden rattle), then 0.7 s up.
      - Up, a row strikes anyone on it on the floor, a Dodge's roll too (they come out of the floor; only a leap over passes): knocked 7 m/s back down the stair, 12 Balance (at none, a Smash), and a carried ball knocked loose. Once a rise. Balls pass over.
      - The rows are out of step, so walking straight up gets you caught (every start time, in the test); waiting below each row until it drops gets you up untouched. And a rival can knock you onto a rising row.
      - Bots stop short of a row that would rise before they are over it, and go when it drops.
  - **The monks' chute:** a polished stone ramp beside the stair, climbing the full 3.2 m. Balls only: fighters are held back at its foot and slide down it if knocked on. Only a full Swing (by its launch speed for the animal, 0.95 of a charge) on its true line (a lane 0.5 m wide, about 1 degree either way from a few metres below the foot) climbs it, the same for every animal; anything softer slips back, and stone lips scrub the pace off a ball off the line. A miss rolls all the way back past the stair's foot.
  - **The turning courtyard** at the top (radius 11 m):
    - A fixed round floor with a ring wall that turns once per `GOLF_FU_COURT_TURN` 20 s.
    - The wall has two 3 m doors: a **gold door** and a plain one. The path's entry and exit gates are fixed in the outer frame, about 156° apart round the ring.
    - The doors are set apart by the gates' angle plus a walker's crossing: 21.5 m between gates, 3.9 s at 5.5 m/s, about 70° of turn, so about 226°. Whoever comes in by the gold door and walks straight across meets the plain door at the exit. A sprinter waits about a second.
    - Whoever comes in by the plain door waits about 9 s for the gold door to come round. Each door lines up with a gate for about 1.5 s.
    - Inside there are no Ring-outs: the wall keeps everyone in.
  - **The temple bell** hangs at the courtyard's dead centre (over the lotus medallion), clear of the path's arc and the straight line between the gates (an elephant passes with room to spare).
    - A fighter knocked into it at `GOLF_FU_BELL_KNOCK` 5 m/s or more rings it: a BOOM that shakes every resting ball within `GOLF_FU_BELL_RADIUS` 10 m by `GOLF_FU_BELL_SHAKE` 4 m/s, and the fighter who rang it is Stunned `GOLF_FU_BELL_STUN` 1 s.
    - Each ball's direction comes from the Match's seeded generator, drawn in fighter-index order.
    - `GOLF_FU_BELL_COOLDOWN` 4 s.
    - Balls waiting by the exit gate get scattered.
- **Way out of the scrum:** the quiet lane outside the stone-lantern row, ending at a Slider.
- **Fighting:** the scrum; the stair (knock the carrier onto a rising row of spikes, watch the ball tumble down); the courtyard (a waiting room with a bell to knock rivals into, Stunning them).
- **Bots:**
  - Carry up the stair at first; never the chute.
  - In the courtyard, wait by the exit gate and go when the next door lines up (pure clock).
  - Knock rivals toward the bell when it is between them.
- **As built (holes-2 branch):**
  - The tee is 16 m wide, and the high Leg narrows to 6.4 m at s 146-152.
  - The stair (and the chute, which climbs the full 3.2 m) runs s 85-107 on the straight past the bend, because a ramp inside a bend breaks the ball's slope.
  - The bell now hangs at the courtyard's centre (the user's call; it hung 3.5 m off it before).

### 6. River Festival: 219 m
- **Mood:** lantern-festival night on the river. Dragon boats with drummers, paper lanterns floating, fireworks over a market quay, reflections everywhere.
- **Shape:** a market quay Leg, a bend down to **the river Leg** (12 m wide), a dock, a bend, and a short Leg to a **barge green**.
- **Gimmicks (changed after the user's playtest):**
  - **The backward river** (s 100-170): always full, its current running BACK to the upstream bank.
    - A ball in it eases toward `GOLF_FU_TIDE_FLOW` 4 m/s back, so even a full drive comes back and rests on the bank, playable.
    - A fighter in it wades at `GOLF_FU_WADE` 0.6x with no sprint and is pulled back at `GOLF_FU_TIDE_PULL` 9 m/s, in a Dodge's roll, a Flash Cut and a Swing too: nobody can wade or Dodge across. The water is floor: nobody is rung out in it, everyone ends up back on the bank.
    - The last boat's length before the dock is the landing (a slipway): there the water pushes fighters ashore at 4 m/s instead.
  - **Dragon boats:** two side by side, 3.8 m apart (their decks 2.2 m apart: Swings, Parries and projectiles reach across).
    - They wait docked at the upstream bank `GOLF_FU_BOAT_WAIT` 5 s, their sterns 0.6 m up on the bank so you step aboard dry. 1.5 s before they leave, a gong sounds (the horn), the pennants flash red and "ALL ABOARD!" shows.
    - They glide down at 4 m/s (about 16 s), wait 1.5 s at the far dock tipping their load ashore, go under the dock 1 s and dock upstream again: a 23.8 s trip.
    - A fighter on a deck rides it (the deck is rigid: round the bend its inner side is slower). Knocked off, the river sweeps it back to the bank: the fight for a place aboard, then the fight on the water for who stays.
    - **Balls cross on a boat:** a ball that rolls onto a docked deck slower than `GOLF_FU_BOAT_TAKE` 11 m/s (any animal's softest Swing) rides it to the far dock and is tipped ashore; a harder one, or any ball meeting a sailing boat, bounces off the hull into the river. Or carry it aboard: a carry zone covers the bank, the river and the dock (s 95-174), so you can pick your ball up on the bank and walk it aboard; knocked overboard, it drops into the river and comes back.
  - **Floating lanterns:** five lanterns drift back with the current as soft Bumpers for balls. They are scenery for fighters.
  - **The moving cup:** on the moored barge the cup slides across a 6 m groove, `GOLF_FU_CUP_SWING` 6 s each way and back (a smooth sine), so you lead your putt. Two stone lions narrow the approach.
- **Climbs and narrows (added after the holes-3 review):** the quay stands 1.2 m up and crosses a 6 m canal bridge with a 0.6 m hump (s 38-50); three 0.4 m steps lead down to the river (s 86-95), two up onto the dock (s 175-179), and one 0.3 m down onto the barge. The kickoff stays 13 m wide.
- **Fighter's choice:** none about how: the boats are the only way over. Get your ball aboard (putt it on, or carry it), get yourself aboard before the horn, and stay aboard.
- **Way out of the scrum:** the wide quay round the market stalls.
- **Bots:**
  - Play their ball onto a docked boat from the bank (a tap or a soft Swing), line up behind its stern and board, and stay at the deck's middle to the far dock; with no boat docked they wait on the bank.
  - Lead the moving cup by its known position at the ball's arrival.

### 7. Dragon Spine: 244 m
- **Mood:** ember twilight on volcanic heights. Basalt cliffs, lava seams glowing below, drifting ash. A great stone dragon lies coiled in the void inside the course.
- **Shape:** an inward coil.
  - A 13 m opening plaza.
  - The spine: a 7 m ridge, the highest Leg (3.2 m), with knobs.
  - A corner down 2 m to the last Leg and a bowl green.
- **Gimmicks:**
  - **The dragon mouth** (balls only): at s 84 (across -1.6), a wide mouth (2.9 m) with a glowing aim lane on the floor in front of its lip, as wide as the catch, bright while the jaws are open; jaws open 2.6 s of every 4 s (the eyes go hot 0.6 s before they shut); takes a ball at any pace from 0.5 m/s rolling in within about 60 degrees of the lane and 1.3 m of its middle, and drops it from the tail on the spine (s 161.4, across +1.5). It rolls 4.6 m and rests in front of the tongue's ramp, lined up with it (s 166, across +1.5, 3 m before the lip), so the next stroke is a full Swing straight over the tongue.
  - **The crumbling dragon's back** (the fighter's shortcut):
    - A 20 m bridge of basalt tiles (2 m each, 3 m wide, no rails) from the spine (s 156.4, before the tail and the tongue) straight across to the last Leg (s 231.8, 7 m short of the cup). It skips 75 m of path and saves 55 m (after the user's playtest note; it was s 174.5 to 214, saving 19 m).
    - A tile **crumbles** `GOLF_FU_TILE_CRUMBLE` 0.6 s after anything touches it, and **regrows** `GOLF_FU_TILE_REGROW` 8 s later.
    - At walking pace a tile is crossed in about 0.4 s, so you're fine while you keep moving. Struck, Parrying or stopping, you fall: a Ring-out, back at the spine end.
    - A follower closer than about 3 m falls too, and the next crosser must wait up to 8 s. First across wins it.
    - A tile is touched by a fighter's centre (and a ball's centre), so brushing an edge doesn't break the next tile.
    - **The back sways** (added after the holes-3 review, so it is not riskless alone): the stone dragon breathes, and the back rolls on a 7 s cycle (`GOLF_FU_DRAGON_SWAY`): 3 s calm, then a 4 s roll that pushes a fighter on it across at up to 2 m/s, the side alternating. Step on as the calm starts (the void span takes about 2.1 s) or steer against it; walk on blind mid-roll and you are pushed off.
  - **The dragon-tongue kicker** (balls only, lip at s 166, lift 19): at 10.4 m/s at the lip, or anything up to a full Swing's 14.6 m/s, the ball jumps the corner and lands across the last Leg, about 14-20 m on. Slower, it falls into the void and is Dunked.
    - It lands square to the Leg, so it can't run on to the cup (17 m away).
  - The war drum at the corner of Legs 2 and 3 (balls).
- **Way out of the scrum:** the quiet lane outside the basalt row, ending at a Slider.
- **Fighting:** the scrum, the mouth's lip (a putter there is a sitting target), the spine (narrow and high), the dragon's back.
- **Bots:**
  - Walk the corner at first.
  - Later, cross the back when no rival is within 6 m and the tiles are whole.
  - Use the war drum; ignore the mouth and tongue at first.

### 8. Waterfall Run: 275 m
- **Mood:** bright mountain noon at a bamboo mill. White falls, rainbow spray, pines, prayer flags, the wheels' creak and splash.
- **Shape:** a long meander down the mountain from 6.5 m to 0 m.
- **Gimmicks:**
  - **The pachinko board** (s 124-139):
    - A steep straight (a 2.6 m drop over 15 m) studded with pegs: small Bumpers 0.3 m across, staggered 1.6 m apart.
    - At its foot, four slots (s 139-144) between short walls lead into, left to right: a koi pond (Dunk), sand, a rocket strip (boost) and the second stream's fast lane.
    - No randomness is involved, just pegs and the physics. A ball's slot depends on its line and pace, so a skilled player learns lines.
    - For fighters the pegs are posts to weave through or be knocked into.
  - **Bamboo water wheels** (after the user's playtest note, every wheel spans the whole fairway: no dry lane, timing gets you through):
    - The mill wheel (s 103) and two more at the board's mouth (s 111 and 118) bat mistimed balls back softly (`GOLF_FU_WHEEL_GATE_BAT` 4.5 m/s, a few metres) and strike fighters. Their phases (0, 0.65, 1.35 s) let a hard, well-timed ball through all three into the board (about half of release moments at 13-14.6 m/s).
    - The second wheel (s 236) sits over the lower stream and bats balls on.
  - **Streams:** stream 1 along the top Leg's outside (no longer on the start line) is a race (12 m/s) with no pool: it boosts a ball round the first bend toward the mill wheel. Stream 2 runs from slot 4 to its pool. Stream 3 runs past wheel 2 to the pool by the punchbowl green.
  - **Rocket strip:** only the firework slot's, now the board's jackpot (+11 m/s, `GOLF_FU_ROCKET_JACKPOT`), with a trail of glowing gold chevrons showing where it fires the ball (round the next bend). The strip by the green, which only shot balls past the cup, is gone.
- **Way out of the scrum:** stream 1, which starts 14 m in so no ball starts in it.
- **Fighting:** the scrum, the mill wheel gate, the peg board, the second wheel.
- **Bots:**
  - Wait outside a wheel for its gap.
  - Aim down the board's middle at a set pace from a set spot (the result is deterministic; tune the spot so it lands in the rocket strip).
  - Strike out of a stream before its pool.
- **As built (holes-2 branch):**
  - The tee is 16 m wide; 9 m most of the way, pinched to 5.5 m at s 194-199 and opened to 13 m from s 240 to the green.
  - The fish slot is water all along (three koi-pond circles), so no ball rests in it.
  - Stream 1 runs on the outside of the first bend, where walkers don't cut through its pool.
  - The board's slots are mirrored (stream 2 runs along the inside of the next bend), with the floor signs to match.
  - Wheel 2 bats balls on, with stream 3's flow.
  - Bots try another slant down the board after each Dunk (`GOLF_FU_PEGS_BOT_TURNS`) rather than one set spot.

### 9. Cloud Stair: 291 m (finale)
- **Mood:** golden sunset above a sea of clouds. Cranes passing, bronze bells, a red pagoda at the summit, pink peaks far off.
- **Shape:** a four-Leg zig-zag climbing away from the camera, 0 to 5 m. The Legs are 22 m apart (13 m gaps, so no hedges). The **cloud steps** at the hairpins climb in tiers.
  - The long way: three plain railed hairpins, each with a 0.5 m tier step. No banks.
  - A flat summit green guarded by two stone lions (Bumpers).
- **Gimmicks:**
  - **The windy Plank** (Plank 1, s 30 to 113: 22 m long, skips 83 m, saves 61 m; it was s 48 to 95, saving 25 m, before the user's playtest note). A jade cloud-dragon on a cloud beside it breathes across the Plank's void span: `GOLF_FU_WIND_CYCLE` 5 s, a 0.8 s inhale as the Telegraph, then a 1.2 s gust.
    - A ball on the Plank in a gust is blown off.
    - A fighter is drifted 3 m/s across, enough to push it off.
    - The calm (3.8 s) is enough to walk the 12 m void span (2.2 s) if you go on the exhale.
  - **The see-saw bridge** (s 192 to 267: 22 m, skips 75 m, saves 53 m, landing on the narrow summit stair 18 m short of the cup; it was s 206.5 to 253.5, saving 25 m): a railless bridge on a central pivot that tips toward the weight on it.
    - Fighters weigh their archetype weight and balls 0.2. The end heights swing ±1.2 m.
    - Balls roll downhill.
    - Fighters are drifted downhill at up to 2 m/s, so you walk uphill at first, then down. A rival stepping onto the far end holds it down against you.
    - **It rocks** (added after the holes-3 review): a bronze bell hung under its pivot rocks the deck side to side on a 6 s cycle (`GOLF_FU_SEESAW_SWAY`): 3 s calm (a timed walk over its void span takes about 2.8 s), then a roll pushing fighters across at up to 1.6 m/s. Time your step on with the calm.
  - **Cloud steps:** each hairpin climbs a 0.5 m step over 1.6 m in its middle (`rises` in the hole data).
- **Way out of the scrum:** a quiet lane behind a row of stone posts.
- **Fighting:** the scrum, both bridges (sumo on a plank), the summit.
- **Bots:**
  - The road at first.
  - Later, the Plank when the next calm will cover the void span and no rival is on it.
  - The see-saw when it is empty.

## The gimmicks

Values are **starting points**, to become `rules.gd` tunables under these names. All motion is a pure function of the hole's clock unless "State" is listed, and all state is script variables in `GolfFu` (ADR 0011). Each new gimmick is followed by its engine cost: **low** (a rule on existing physics), **medium** (new state or a new collision shape) or **high** (floor that depends on state, or moving floor).

### Ice (the `lacquer` gimmick) and sticky rice
- **Balls:**
  - On lacquer, they roll at `GOLF_FU_LACQUER_FRICTION` 0.25 of normal.
  - Entering sticky rice, a ball's speed is cut to `GOLF_FU_RICE_KEEP` 0.2 at once, then rice friction (`GOLF_FU_RICE_FRICTION` 8x) stops it within about half a metre.
  - A ball struck out of rice leaves at 0.6x pace.
- **Fighters:**
  - On lacquer, walking velocity eases toward the input over `GOLF_FU_LACQUER_GRIP` 0.4 s instead of at once (a skid), and knockback slides `GOLF_FU_LACQUER_KNOCK` 1.5x as far.
  - In rice they walk at `GOLF_FU_RICE_WALK` 0.6x and can't sprint.
- **Rule:** surface zones in path coordinates. `Fighter.step` takes a surface grip and walk multiplier as input, so it still touches only its own fighter.
- **Readability:** the Frozen Pond's ice (depth, bubbles, old cracks, skate scratches) with a white frost border and moving highlights; white paste with rice grains and a bowl-and-chopsticks prop.
- **Bots:** softer putts on lacquer; aim to stop short of rice.
- **Engine:** low for balls; medium for fighter skid (`Fighter.step`).
- **Layout data:** `lacquer`, `rice: [[s from, s to, across from, across to]]`.

### Gong walls
- **Balls:** a ball hitting a gong rebounds at `GOLF_FU_GONG_BOUNCE` 1.25x its speed, capped at `PROP_SPEED_MAX`. Each gong rests `GOLF_FU_GONG_REST` 0.3 s after ringing, which stops loops.
- **Fighters:** a fighter knocked into a gong bounces back at 4 m/s with a BONG. No Balance is lost and nothing else happens.
- **Rule:** rail segments flagged as gongs.
- **Readability:** the gong shivers and glows after a hit; each gong has its own pitch.
- **Bots:** nothing new (they walk); later, bank shots off gongs.
- **Engine:** low.
- **Layout data:** `gongwalls: [[s from, s to]]` (on bends; gongs every 5 m on the outer rail).

### Trap lanterns (balls only)
A paper lantern hangs low from a wire strung between two red poles beyond the rails. It glides along the wire and back, and swallows any ball that rolls under it.

- **Motion:** each lantern's floor point is a pure function of fight time, eased like a Slider:
  - `k = 0.5 - 0.5 cos(2π (t + phase) / period)`.
  - An **across** wire runs from across `a` to `b` at a fixed s; an **along** wire runs from s0 to s1 at a fixed across.
  - Nothing is stored, so rollback needs no state for the motion. The client draws it from fight time too.
  - Lantern Banks (starting points):

| Lantern | Wire | Period | Top speed | Exit | Thrown back | Always clear (ball centre) |
|---------|------|-------:|----------:|------|------------:|----------------------------|
| Gold | across at s 31, -1.0 to +3.6 | 4.5 s | 3.2 m/s | s 11, +3.6 | 20 m | the stream lane, -4.2 to -1.9 |
| Violet | across the gate bridge's middle, -1.8 to +1.8 | 3.0 s | 3.8 m/s | s 55, +1.0 (behind the gate) | back off the bridge | none on the bridge: timing only (middle shut 33%, longest wait 0.6 s) |

  - In the lanes the gold lantern sweeps, the longest wait for it to leave is 1.9 s (at its ends, where it slows). A putt at 6-14.6 m/s crosses its 1.8 m catch band in 0.1-0.3 s, so a timed putt has plenty of room.
  - **Phases, set on purpose.** `t` is the time since the Hole started, and everyone tees off at once, so the first putts meet a lantern in the same place every game.
    - Gold's phase is 3.15 s. A full tee putt down the middle reaches s 31 3.25-4.07 s after the start (charge 1.0-1.4 s plus a 2.25-2.7 s roll). Gold is then at its far end (across +3.1 to +3.6), so the opening full putt is safe. Soft, late or scrum-knocked balls are the ones at risk.
    - Violet's phase is 0. The gate opens only when someone strikes the gong, so its timing against violet is never the same twice.
  - **A lantern on a bridge** hangs from a wire across the bridge (the bridge index and the fraction along it, `at` 0.5). Its across is measured from the bridge's centre line, and it swings out over the koi water on both sides.
- **Catch:** a ball on the ground (not flagged in flight) whose centre comes within `GOLF_FU_TRAP_RADIUS` 0.9 m of the lantern's floor point is caught, at any speed, rolling or at rest.
  - A resting ball can be caught when the lantern sweeps over it. That is fair because the wire is drawn on the floor and the lantern is slow at its ends. A ball left on the wire is a ball left in danger.
- **Throw-back:** the ball vanishes in a paper puff and is hidden for `GOLF_FU_TRAP_RIDE` 0.8 s. Then it drops, at rest, on the lantern's **exit**: a set spot marked by a small standing lantern of the same colour, at least 10 m back up the hole.
  - The stroke spot is reset to the exit.
  - Not a stroke, and no Balance or Dunk.
  - If another ball rests within a ball's width of the exit, the new one drops 1.4 m further toward the centre line. Each exit has a fixed order of fallback spots, so this stays deterministic.
  - The sketch script checks each exit: on the fairway, off every lantern's sweep, at least 1 m clear of ponds, Bumpers, Risers, Sliders, sand and the stream, at least 4 m from bridge ends, and off the tee and the cup.
- **What it moves:** any ball, whoever moved it: your own Swing, a rival's Shockwave, a Riser, the stream. Knocking a rival's ball under a lantern is fair play.
- **Fighters:** none. They walk under the lantern, whose tassel brushes their heads with a paper rustle. A moving post across a race lane would only block the walk; open question 12.
- **Telegraph** (direction and timing; the colours are kept away from the Front-runner's red):
  - **The wire on the floor:** a line of brass studs under the wire shows the whole track, with a small arrowhead at each end, like a Slider's track.
  - **A lead light:** a soft pool of the lantern's colour slides along the floor `GOLF_FU_TRAP_LEAD` 1.0 s ahead of the lantern (the same function at t + 1). You aim where the light is not.
    - That is about a bridge putt's travel time to the violet lantern. For gold, a tee putt rolls 2.3-2.7 s, longer than the lead, so the wind-chime at each end gives the beat to count.
  - **The lantern leans** into its direction of travel, its tassel streaming behind, and the painted eyes on its paper look the way it is going.
  - **At each end** it slows, dims and turns with a wind-chime ting. That is the easiest moment to putt past.
  - **The catch circle:** the lantern's mouth glows on the floor at its true 0.9 m radius.
- **Bots:** the lantern's place is known for any future time, so the bot predicts it.
  - For a planned putt, step the ball's path along the line at its start speed with ball friction (0.05 s steps). At each step, check the lantern at `now + wait + step time`.
  - If the ball comes within `GOLF_FU_TRAP_RADIUS` + 0.4 m of it, try waits of 0.1 s up to one period, and take the first that is clear.
  - If no wait works, aim down a clear lane (the table above). The hole's data lists each lantern's clear lanes for the bots.
  - A bot whose ball is thrown back from the same lantern twice in a row uses the clear lane from then on, so it can't loop.
- **Engine:** low to medium.
  - Moving catch points use Slider maths.
  - The ride reuses the mouth's hidden-ball countdown, with the stroke-spot reset.
  - Nothing new goes in the snapshot except the hidden ball and its throw-back counter (below), since the motion comes from fight time.
- **Layout data:** `traps: [[s or [s0, s1] or [bridge index, at], across or [a, b], period, phase, exit s, exit across, colour, clear lanes]]`. Lantern Banks uses an across wire on the fairway (gold) and one on a bridge (violet). The along wire stays in the engine for later holes.
- **Tunables:** `GOLF_FU_TRAP_RADIUS` 0.9, `GOLF_FU_TRAP_RIDE` 0.8 s. `GOLF_FU_TRAP_LEAD` 1.0 s is client-only, and the period and phase are per lantern in the hole data.

### Magnet jade
- **Balls:** within `GOLF_FU_MAGNET_RADIUS` 4.5 m, a ball is pulled toward the charm at `GOLF_FU_MAGNET_PULL` 6 m/s² × (1 - distance / radius). The charm itself is a 0.7 m Bumper.
- **Fighters:** none.
- **Readability:** jade rings flow inward on the floor; a ball inside the radius gets a jade trail.
- **Bots:** a lookup of aim offsets by charm side and distance.
- **Engine:** low.
- **Layout data:** `magnets: [[s, across, radius]]`.

### Moving cup
- **Balls:** the cup's centre slides along a groove: across = `GOLF_FU_CUP_TRACK` 3 m × sin(2π t / `GOLF_FU_CUP_SWING` 6 s). A ball holes when it meets the cup's current spot.
- **Fighters:** none.
- **Readability:** the flag rides with the cup, and the groove is painted.
- **Bots:** aim at the cup's position at the ball's predicted arrival.
- **Engine:** low.
- **Layout data:** `cup_track: [across from, across to, period]`.

### Gate switch (the gong gate)
- **Balls:** a ball can pass the gate line only while it is open, and a ball at 3 m/s or more striking the gong opens it.
- **Fighters:** a Swing, Combo hit or projectile on the gong opens it.
- **Rule:**
  - It opens for `GOLF_FU_GATE_OPEN` 4 s and **can't be shut early**.
  - Re-striking while open does nothing: the timer neither restarts nor extends.
  - Anyone's ball or fighter may pass while it is open.
  - When it falls, the portcullis shoves a fighter under it to whichever side its centre is on (a Hazard strike, `GOLF_FU_GATE_KNOCK` 5 m/s, drain 8), and a ball to the near side.
- **State:** the tick it closes.
- **Readability:** the gate glows gold while open, and a bell dings at 3, 2 and 1 s left. The portcullis shudders 0.5 s before falling.
- **Bots:** use it only if they can reach the gate line before it closes.
- **Engine:** low.
- **Layout data:** a bridge with `gate: [gong s, gong across]`.

### Temple bell
- **Fighters:**
  - A fighter knocked into the bell faster than `GOLF_FU_BELL_KNOCK` 5 m/s rings it. Walking into it doesn't.
  - The bell is a wall to the struck fighter.
  - Nearby fighters feel only the sound.
- **Balls:**
  - The boom gives every ball at rest (slower than 0.3 m/s) within `GOLF_FU_BELL_RADIUS` 10 m a push of `GOLF_FU_BELL_SHAKE` 4 m/s.
  - Each ball's direction is drawn from the Match's seeded generator, kept in state, in fighter-index order.
  - Cooldown `GOLF_FU_BELL_COOLDOWN` 4 s.
- **State:** the cooldown tick, plus the generator (already in the Match).
- **Readability:**
  - The bell swings and a dust ring rolls out along the floor to the radius, so you can see who is in it.
  - Balls hop.
  - A deep BOOM, and the screen shakes in the medium tier (game-feel).
- **Bots:** knock a rival toward the bell when it lies behind them and rival balls rest within reach.
- **Engine:** low-medium.

### Carry the ball
- **Fighters:**
  - In a carry zone, walking over **your own** ball while it is at rest or slower than 2 m/s picks it up. It rides in your arms.
  - While carrying, you walk at `GOLF_FU_CARRY_WALK` 0.75x and can't sprint. Swing sets the ball down in front of you; Dodge and Parry keep it.
  - Any hit (strike, Hazard strike, Shockwave, bell boom) knocks it loose: it drops at your feet with 3 m/s along the knock.
  - Leaving the zone sets it down at the zone's edge.
- **Own ball only (recommended):**
  - Today's rule makes only your own ball a target, so this keeps ownership simple.
  - Carrying rivals' balls off down the stair is funny once, then griefing. (Open question 4.)
- **State:** a carried flag per fighter.
- **Readability:** the zone's floor is painted with footprints; a carried ball glows and shows a small "carry" icon on the gauge.
- **Bots:** pick up, walk the middle, set down at the top.
- **Engine:** medium (`RoundSim`: pickup, drop and the walk multiplier fed to `Fighter.step`).
- **Layout data:** `carry: [[s from, s to, across from, across to]]`. The zone must end at least 40 m of path before the cup, so nobody can walk a ball into it.

### Turning courtyard
**Engine: hard. Simplest version:** a **fixed** round floor (a disc added to the floor test, at the path's height) with a **turning ring wall**. The floor doesn't turn, nothing rides it, and the path ribbon passes through the disc as usual, so `path_nearest` and progress still work.
- **The ring:** segments with two 3 m doors (gold and plain) about 226° apart. Its angle is `GOLF_FU_COURT_TURN` 20 s per turn, a pure function of the clock.
- **Gates:** the entry and exit are fixed openings in the outer frame where the path meets the disc.
- **Doors:** a gold door and a plain door, set apart by the gates' angle plus `GOLF_FU_COURT_CROSS` 3 s of turn, so a prompt crossing from the gold door meets the plain door at the exit.
- **Balls and fighters:** both collide with the ring segments. A ball can pass only through a door lined up with a gate.
- **No Ring-outs inside.**
- **Readability:** gold-painted door frames, a floor arrow at each gate, and a wooden ratchet that clicks faster as a door nears a gate.
- **Bots:** compute the next alignment from the clock and wait at the gate.
- **Engine:** medium-high (a disc floor plus moving wall segments).
- **Layout data:** `courts: [[s, across, radius, turn period, phase]]`.

### See-saw bridge
**Engine: hard. Simplest version:**
- It exists only as a **bridge** (a chord, like a Plank), never in the main heightfield. A chord's height already rises evenly between its ends, so the see-saw just adds one stored **tilt** to it.
- Fighters stand on the flat sim floor, so the tilt only drifts them.
- **State:** `tilt` (-1 to 1) per see-saw.
- **The rule:** each tick, the target tilt is the sum of (weight × signed distance from the pivot) over fighters and balls on it, divided by `GOLF_FU_SEESAW_STIFF`. The tilt eases toward it at `GOLF_FU_SEESAW_RATE` 1 per s. End heights are ±`GOLF_FU_SEESAW_LIFT` 1.2 m.
- **Balls** roll on the slope by the normal slope rule.
- **Fighters** drift downhill at `GOLF_FU_SEESAW_DRIFT` 2 m/s × tilt.
- **Readability:** a creaking pivot with a pointer, height marks on the end posts, dust as an end touches down.
- **Bots:** cross only when it is empty.
- **Engine:** medium-high (chord height from state).
- **Layout data:** a bridge with `seesaw: true`.

### Collapsing tiles (the dragon's back)
- **The rule:** a bridge made of tiles. A tile touched by a fighter or ball starts crumbling. After `GOLF_FU_TILE_CRUMBLE` 0.6 s it is gone (not floor) for `GOLF_FU_TILE_REGROW` 8 s, then it rises back over a 0.5 s Telegraph.
- **Fighters:** standing on a gone tile is a fall (Ring-out, back at the end stepped on from).
- **Balls:** a ball over a gone tile is Dunked.
- **State:** a countdown per tile (an int array).
- **Readability:** cracks glow ember-orange and the tile shakes while crumbling; a gone tile shows lava glow below; regrowing tiles rise glowing.
- **Bots:** cross only with no rival within 6 m and every tile whole; never stop on it.
- **Engine:** medium (the floor test reads tile state).
- **Layout data:** a bridge with `tiles: 2.0` (tile length).

### The backward river, dragon boats and floating lanterns (River Festival)
Changed after the user's playtest ("make the water never drain away, and pull you and the ball BACK ... so that the boats are the only way to pass safely"). The family keeps its data key `tide`.
- **The heightfield never changes**; boats and lanterns are pure functions of the clock.
- **The river:** always full; its current runs back to the upstream bank. Balls ease toward `GOLF_FU_TIDE_FLOW` 4 m/s back (`GOLF_FU_TIDE_GRIP` 2 per s, no felt drag); fighters wade at `GOLF_FU_WADE` 0.6x, no sprint, pulled back at `GOLF_FU_TIDE_PULL` 9 m/s (`fighter_drift`, inside `Fighter.step`; in a Dodge's roll, a Flash Cut and a Swing, which move without drift, the family's `round_step` pulls them, as every rollback peer runs it). The last boat's length is the landing, pushing fighters ashore (`GOLF_FU_BOAT_TIP_PUSH` 4 m/s).
- **Boats:** deck 4.8 x 1.6 m, each `[across, phase]`; River Festival's two sail side by side at -1.9 and +1.9. A trip: docked `GOLF_FU_BOAT_WAIT` 5 s (stern `GOLF_FU_BOAT_OVERLAP` 0.6 m up on the bank; horn at `GOLF_FU_BOAT_HORN` 1.5 s left), sailing at 4 m/s, `GOLF_FU_BOAT_HOLD` 1.5 s at the far dock, `GOLF_FU_BOAT_UNDER` 1 s under it. Events `golf_fu_tide_horn`, `_depart`, `_arrive`.
  - A fighter on a deck moves with the deck's own point under it (rigid, so round a bend too).
  - A ball rolling onto a **docked** deck slower than `GOLF_FU_BOAT_TAKE` 11 m/s rides it, and at the far dock is tipped ashore at 2 m/s; anything else bounces off the hull (`GOLF_FU_BOAT_BOUNCE`). A ball carried aboard (carry zone) rides in its fighter's arms.
- **Floating lanterns:** they drift back with the current as soft Bumpers (restitution 0.3) for balls.
- **State:** which ball rides which boat, and the golfers' animals (bot hooks).
- **Readability:** the pennants on the boats flash red and "ALL ABOARD!" shows in the last 1.5 s, with a gong (the existing gate gong, pitched down; a real horn sound is still to make); a deeper gong as they leave.
- **Bots:** see the hole.

### Pachinko board
- **The rule:** a steep straight of the path with peg Bumpers in staggered rows, and slot divider walls at its foot. Existing physics only, with no random draw.
- **Fighters:** pegs are posts.
- **Readability:** painted slot signs (fish, sand, firework, wave); pegs ring like wind chimes when hit.
- **Bots:** a set spot and pace (tuned to the rocket strip slot).
- **Engine:** low (Bumpers and short wall segments; needs wall segments, shared with the gauntlet).
- **Layout data:** `pegs: [[s from, s to, spacing]]`, `walls: [[s from, s to, across]]`.

### Giant abacus
- **The rule:** rods across the path, each with beads (radius 1 m) that slide only along their rod.
  - **State:** each bead's position and speed along its rod.
  - A strike on a bead (Swing, Combo hit, projectile, or a fighter knocked into it) sets its speed to the strike's along-rod part × `GOLF_FU_BEAD_SHOVE` 0.8, up to 8 m/s.
  - Beads slow at `GOLF_FU_BEAD_FRICTION` 3 m/s² (on lacquer), knock each other (equal masses, elastic) and stop at the rod ends.
- **Balls:** beads are moving Bumpers. A ball hitting a bead nudges it at 0.3x its speed.
- **Fighters:** beads are solid; a fighter can't push one by walking.
- **The start:** every gap is under 0.9 m: too narrow for a ball (1.3 m) or the narrowest fighter (a light, 0.9 m; a heavy needs 1.4 m).
- **Readability:** wooden clacks; a gap wide enough for a ball lights its painted floor marks.
- **Bots:** strike the bead in front toward the wider side until their line is open.
- **Engine:** medium.
- **Layout data:** `abacus: [[s, [bead across...], bead radius]]`.

### Wind dragon (wind)
Unchanged in look:
- A pale jade cloud-dragon that inhales as the Telegraph and then breathes a gust across a zone. It is never on the same hole as the ember tunnel dragon.
- It is now on Cloud Stair's Plank only, and stronger:
  - **Timing:** `GOLF_FU_WIND_CYCLE` 5 s, `GOLF_FU_WIND_WARN` 0.8 s, `GOLF_FU_WIND_GUST` 1.2 s.
  - **Balls:** `GOLF_FU_WIND_PUSH` 7 m/s².
  - **Fighters:** `GOLF_FU_WIND_DRIFT` 3 m/s.
- **Layout data:** `winds: [[Plank index or s range, across range, push direction, cycle, gust, phase]]`.

### Kept from before (brief)
- **Koi pond and plunge pool:** a ball's centre in water is Dunked; a fighter in it is rung out and returns on the bank. `GOLF_FU_DUNK_TIME` 0.6 s.
- **Stream channel:** a ball in it never drops below `GOLF_FU_STREAM_SPEED` 6 m/s along the flow (the flow is a floor, not a brake). A struck ball keeps any extra pace. Fighters are pushed at 2 m/s. Every stream ends in its pool.
- **Dragon mouth** (balls only): jaws 2.6 s open, 1.4 s shut; swallows at any pace (0.5 m/s up) within `GOLF_FU_MOUTH_LIP` 1.3 m of its axis and `GOLF_FU_MOUTH_ALIGN` 0.5 of its line; a 2.5 s ride; out of the tail at 5 m/s. A shut head, or a ball well off its line, is a Bumper (`GOLF_FU_MOUTH_RADIUS` 1.4 m, its front 0.9 m before the lip). The aim lane on the floor shows the catch.
- **Taiko drum and war drum:**
  - A ball on the skin above 3 m/s pops 16 m/s up along its throw line.
  - Fighters bounce in place, except on a beat drum (drum B), which throws a fighter on the skin at the BOOM along its throw line in a fixed arc.
  - Beat drum state: none (the beat is a clock function); the thrown fighter's flight is a scripted arc stored as start tick and start spot.
- **Flight over rails:** only a ball launched by a drum or a kicker may cross rails and the void (a flag on the ball, cleared on landing). A flying ball that enters a Leg from below its floor plus the rail top is Dunked, not popped up onto it.
- **Kicker:** an explicit launch at the lip at `GOLF_FU_KICKER_MIN_SPEED` 8 m/s or more, with its own lift; slower balls roll back. Every kicker's gate is 11 m/s or less (see the holes).
- **Bamboo water wheel:** paddles down 0.5 s of every 1.4 s; bats balls back or on; strikes fighters (knock 7 m/s, drain 15).
- **Wooden dummy** (`mook_jong`): three arms, one turn per 4 s; a Hazard strike on fighters (knock 6, drain 12); a Parry reverses a lone dummy.
- **Wooden dummy groups** (the gauntlet):
  - Dummies in a group share **one phase** (the sync rule). Dummy k is open from `cycle - 1 + k × lag` for `open` seconds.
  - `GOLF_FU_GAUNTLET_CYCLE` 4 s, `GOLF_FU_GAUNTLET_OPEN` 2 s (widened from 1.6 s so a ball on the cue has 0.3 s of slack); the cue `GOLF_FU_GAUNTLET_RELEASE` 0 (on the DONG), from the pace mark `GOLF_FU_GAUNTLET_MARK` 15 m before dummy 1, `GOLF_FU_GAUNTLET_LAG` 0.7 s, spacing 4 m.
  - A Parry on a grouped arm protects the fighter but never shifts the group.
- **Rocket strip** (was "firecracker strip"; "Firecracker" is already a glossary term): +6 m/s to a ball, shoves fighters (a Shockwave), re-arms after 1.5 s (state: re-arm tick per strip).
- **Plank:** a straight railless chord; a fall returns to the end stepped on from.
- **Bridge:** the general chord a Plank, gate bridge, see-saw and dragon's back are all made of. `bridges: [[s from, s to, half-width, kind, extras]]`.
- Bumpers, Risers, Sliders, sand, bowls and tier steps stay as they are, placed by path coordinates.

## Engine changes

All of these live inside the Golf-Fu Hazard, `RoundSim`'s Golf-Fu branches, `Fighter.step`'s inputs and the view. Checked against the ADR titles:
- Nothing here contradicts an ADR, as long as all new state stays in the rollback sim (ADR 0011).
- The standard walk only overrides archetype speed inside one mode.
- A Smash in Golf-Fu always rings out, walls or not, as everywhere else (open question 2, decided).

1. **Split `golf_fu.gd`** into a core (path, floor, progress, balls) and one module per gimmick family. Do this before the gimmicks, so builders can work in parallel without rewriting one file.
2. **One floor interface** used by everything (height, slope, rails, progress, bot sight, the camera):
   - The floor is the path band OR a bridge strip OR a courtyard disc, minus water, gone tiles and the void.
   - Every spot has a **path progress**: along the path, its s; on a bridge or boat, evenly from start to end.
   - A bridge's height equals the band's where it overlaps the band, and only interpolates (plus tilt) over the void.
3. **Width stations, path-coordinate furniture, hedges and wall segments** (hedges, balustrades, gauntlet walls, pachinko dividers, the courtyard ring).
4. **Fighter rules in Golf-Fu:**
   - Standard walk and sprint.
   - The Front-runner.
   - Ring-out return to the Leg last stood on.
   - Landing on another Leg as a Ring-out.
   - Front-row rotation.
   - Surface inputs to `Fighter.step` (grip, walk multiplier, no-sprint). Sprint is read from `input.sprint` in `Fighter.step` today (not while charging), so the Front-runner's rule is a flag that ignores it.
5. **Balls:** the flight flag, Dunk and stroke spots, surfaces (lacquer, rice, mud, shallows, streams as a floor), gong walls, magnet, moving cup, trap lanterns and the mouth.
6. **Strikers and moving floor:** the dummies and groups, wheels, gate and gong, bell, abacus, tiles, see-saw, courtyard ring, wind, and the tide with its boats.
7. **Stored state** (all in `GolfFu`):
   - Fighters: each fighter's last stood-on spot and bridge entry end; the Front-runner's index and its change ticks; carried flags; drum B flights.
   - Balls: each ball's last stroke spot and Dunk countdown, flight flag, mouth or trap-lantern ride, boat index, and a **relocation counter** with its from and to spots (it rises by one at every Dunk, throw-back, mouth ride or boat drop; the client reads it, below).
   - Obstacles: dummy angles and directions; rocket strip re-arm ticks; the gate's close tick; the bell's cooldown; bead positions and speeds; tile countdowns; see-saw tilts.
   - The view snapshot carries what the client must show: hidden balls, dummy angles, armed strips, gate, tiles, beads, tilts and the Front-runner.
8. **Camera and HUD:**
   - A 3 s tee-to-cup flyover during the countdown.
   - Ball framing when the own ball is far or flying.
   - **The off-screen ball arrow** (on each player's own screen, own ball only):
     - When your ball has been outside the safe area (screen edge inset 48 px) for 0.25 s, an arrow appears on that inset edge. It sits where the line from screen centre to the ball crosses the edge.
     - It is a chevron about 44 px long in your fighter's colour, with a dark outline and your animal's small head icon inside, so it does not rely on colour alone.
     - Under it, the straight-line distance from your fighter to your ball in whole metres ("23 m"), in white with an outline, at least 18 px high at 1080p.
     - It hides once the ball has been back inside for 0.25 s, so it doesn't flicker at the edge. A ball behind the camera is mirrored onto the bottom edge.
     - It also hides during the flyover and once your ball is in the cup.
     - It pulses (scales 1.0 to 1.3, three times in 1 s) after any relocation of your ball, then stays steady.
     - It covers long putts and a ball still rolling away, not only teleports.
     - It sits on the HUD layer, driven by the ball's screen position each frame (not by events). Anchors keep it inside the safe area on any aspect ratio.
   - **"Your ball went HERE"**, after every relocation (trap-lantern throw-back, Dunk, dragon mouth, boat drop):
     - **Where it went:** a puff where it vanished (paper for a lantern, water for a Dunk), with its usual sound.
     - **The streak:** for your own ball, an ink-brush streak in your colour flies from there to the landing spot in a 0.6 s arc, high enough to be seen over the scenery. Rivals' balls get a thin grey streak.
     - **Landing:** a column of light in your colour stands on the spot. A ring shrinks from 2 m down to the ball in 0.4 s, and a brush-stroke arrow above the ball bobs three times, about 1.5 s in all, with a soft drop sound. If the spot is off screen, the off-screen arrow pulses instead.
     - **No camera change:** the camera doesn't snap or steal control. Ball framing (above) eases to take in the new spot only if it is near.
     - **Rollback safe:** it is driven by the relocation counter in the snapshot. The client keys each moment by ball, counter and tick, and plays each key once. If a rollback undoes a relocation it stops the moment, and a re-simulated one with the same key doesn't play again.
   - A hole map with the Front-runner's lantern.
   - The fixed camera angle stays.
9. **No time limit** (already in the game). With no time limit, a bot that can't finish stalls the hole, so every hole gets a bot test (below).

## Look and sound

- **Backgrounds** (stage-designer, in code): nine moods as listed, warm and painterly with ink-wash depth.
- **Props in code** like today's Golf-Fu furniture:
  - gongs, the gong gate and bridges, the bell and courtyard ring
  - trap lanterns (paper face, wire and poles, exit lantern), floating lanterns, boats, the barge and dock
  - abacus beads, the magnet jade, rice patches, the pachinko board
  - tiles, the see-saw, the jade wind dragon, plus everything kept from before

  The modeler is optional, later.
- **Sounds** (sound-effects-master, synthesised; no paid generation):
  - Gongs and bells:
    - gong bounce pitches
    - the gate's open swell, countdown dings and portcullis slam
    - the temple bell's boom
  - Movement and surfaces:
    - abacus clacks
    - magnet hum
    - rice squelch
    - lacquer skid squeak
    - tile crack and crumble, and regrow chime
    - see-saw creak
  - The river:
    - the tide's rush and river bell
    - boat drums
  - Small effects:
    - trap lanterns: reuse `golf_fu_teleport_in` for the catch and `golf_fu_teleport_out` for the drop at the exit; new are a quiet wind-chime ting as a lantern turns at a wire end, and a short comic falling slide-whistle under the throw-back
    - the off-screen arrow's pulse and the HERE drop: a soft UI tick, quiet enough not to stack in a 4-player scramble
    - pachinko peg chimes
    - the Front-runner's BONG and wind-chime
  - Everything kept from before.
- **Music and voice:** none new. A referee call would need OpenRouter (ADR 0017), so it is not planned.

## Tests a builder should write

- **Every hole:**
  - length 130-300 m
  - the leg gap with width stations and bridges, with a courtyard disc clear of other Legs
  - tapers only on straights, and arcs wider than the width plus 0.5 m
  - furniture on the floor
  - hedges where the script lists them
  - the start rows fit the tee
- **Determinism:** the rollback test runs all nine holes, with a trap-lantern throw-back, a Dunk, a drum B fighter throw, a bell boom, a bead shove, a tile collapse, a see-saw tilt, a boat ride and a carried ball.
- **Front-runner:**
  - It turns on at a 15 m lead and not at 14.9.
  - It turns off below 10 m, and not within 2.5 s of turning on.
  - It is lost on a Ring-out.
  - Holding sprint does nothing while it is on.
- **Standard speed:** every archetype walks 5.5 m/s and sprints 7.4 m/s in Golf-Fu; Prance changes nothing there.
- **Return and guard:**
  - A fighter knocked off a Leg comes back on that Leg at that path distance, never on a nearer Leg.
  - A fighter knocked off a bridge comes back at the end it stepped on from.
  - A glide, knock or Recovery that lands more than 20 m of progress away, ahead or behind, is a Ring-out back to where it left.
- **Front row:** over four holes, each of four fighters starts in the front row twice.
- **Gimmicks, one test each:**
  - a ball into rice stops within 0.6 m
  - a gong returns 1.25x
  - a trap lantern is where its formula says at any fight time
  - a trap lantern catches a rolling or resting ball within 0.9 m and not at 0.95 m, and never a ball in flight
  - a caught ball drops at rest on its exit 0.8 s later, with its stroke spot reset there, and takes the next fallback spot if the exit is taken
  - a Shockwave-knocked ball is caught like any other
  - a lantern on the gate bridge catches a ball crossing the bridge, and its exit is behind the gate
  - on Lantern Banks, a full tee putt down the middle is not caught by gold
  - the relocation counter rises by one per Dunk, throw-back, mouth ride or boat drop, and replays the same after a rollback
  - the magnet bends a passing putt
  - the moving cup holes a ball only where the cup is
  - the gate can't be shut or extended, and the portcullis shoves out
  - the bell needs a knock of 5 m/s or more and moves only resting balls within 10 m
  - a carried ball drops on any hit and at the zone edge
  - the courtyard passes a ball only through a lined-up door
  - the see-saw tips toward weight
  - a tile is gone 0.6 s after a touch and back 8 s later
  - flooded shallows drift a ball at 2 m/s and slow fighters to 0.6x
  - a boat carries a ball to the dock
  - the pachinko board is deterministic
  - a bead slides and stops, and blocks a fighter
- **Kept gimmicks:** the gauntlet passes an 8-11.2 m/s ball let go on the cue, and bats back one let go 1.2 s late. Each kicker's numbers hold. A Riser near a rail can't throw a ball over it.
- **Bots, gating each hole:** a lone bot of each archetype holes out on 20 seeds within twice the hole's expected time (length / 5.5 + 2.0 s per stroke, times 1.5 for gimmicks).

## Suggested build order (one builder helper each, Fable review on each)

Start from current `main` (two-row tees, no time limit, 4 s respawn).

0. **playtester + arena-builder: the bench, first.** On today's holes, measure:
   - seconds per stroke and seconds per 100 m
   - how far a Golf-Fu knock carries a fighter
   - the duck's glide over a gap
   - whether walking into a ball moves it

   **Done** (`build/golf_fu_bench.md`); this spec now uses its numbers. Before any hole piece starts, a bot fix is due: the lone-bot stalls it found (the panda tapping Combos at a rail, the sprinting elephant stuck on a rail).
1. **arena-builder: core engine** (alone, as everything else builds on it):
   - Split `golf_fu.gd` into modules.
   - The floor interface with bridges and progress.
   - Width stations, path-coordinate furniture, walls and hedges.
   - Rebuild Bamboo Bend's shape with today's obstacles to prove it.
2. **arena-builder: fighter rules** (alone, as it touches `RoundSim` and `Fighter.step`):
   - Standard speeds and the Front-runner (with its client cue).
   - Ring-out return, landing on another Leg as a Ring-out, and a Recovery that heads for the Leg it left.
   - Front-row rotation.
   - Surface inputs.
   - Run `tests/smoke.sh` (it touches Match flow).

Then three engine pieces **in parallel** worktrees, each in its own modules (they share only `rules.gd` blocks and the snapshot, merged in turn):

3. **A, ball surfaces and ball-only:**
   - Flight flag and Dunk.
   - Ponds, streams, lacquer and rice.
   - Gong walls, magnet, moving cup.
   - Trap lanterns, mouth, kickers.
   - Rocket strips, pachinko pegs.
4. **B, strikers:**
   - Dummies and groups, wheels.
   - Gate and gong, bell.
   - Abacus, drums including the beat throw.
5. **C, moving and changing floor:**
   - Bridges: Plank, see-saw, tiles.
   - The courtyard ring, carry zones, wind.
   - The tide, boats and floating lanterns.

Then the holes as data, **in parallel**, three helpers with three holes each. Each one adds:
- the hole data in `GOLF_FU_COURSES`
- the bot behaviour
- the bot test that gates the hole

The three helpers:

6. Bamboo Bend, Jade Pavilion, Thunder Drums (needs A and B).
7. Lantern Banks, Bell Temple, Waterfall Run (needs A, B and C).
8. River Festival, Dragon Spine, Cloud Stair (needs A, B and C).

Remove the old holes from `GOLF_FU_COURSES` in the last of them, and update the README.

The client and polish work, running alongside:

9. **arena-builder (client):** flyover, ball framing, the off-screen ball arrow and the "your ball went HERE" moment, hole map, the picker's "one hole or the full course", and the gimmicks' views. Views can start alongside steps 3-5. Run `tests/smoke.sh` after the picker.
10. **stage-designer:** nine backdrops, alongside anything after step 1.
11. **sound-effects-master:** the sounds, alongside anything after step 1.
12. **playtester:**
    - the balance bench after each hole piece (fighter routes should win 45-55% for a decent player)
    - `tests/smoke.sh` before merging into main

No paid generation is needed.

## Genre ideas we used, and where from

Each was borrowed as a mechanic and re-dressed; no hole copies another game's layout or art.

| Idea | Source | Ours |
|------|--------|------|
| Windmill or rotating gate | classic outdoor minigolf; Golf With Your Friends | water wheels, dragon jaws, the courtyard ring |
| Spinning blockers in rhythm | classic minigolf bars; party golf spinners; platformer rhythm gates | wooden dummies, the dummy gauntlet |
| Bank boards and bumpers that kick | minigolf bumper boards; pinball | gong walls |
| Teleport pipes | minigolf tubes; party golf teleporters | the dragon mouth |
| Moving hazards to time | minigolf moving obstacles; party golf patrolling blockers | trap lanterns (they throw back, not forward) |
| Ice and sticky surfaces | Golf With Your Friends and party golf ice and sticky floors | lacquer ice, sticky rice |
| Magnets and moving holes | party golf magnets and moving cups | the magnet jade, the moving cup |
| Switch-opened gates | party golf buttons and doors; adventure games | the gong gate bridge |
| Bounce pads and ramps | party golf | taiko drums, kickers |
| Conveyors | party golf conveyor belts | streams, boats |
| Pachinko and plinko boards | pachinko; plinko-style party golf holes | the pachinko board |
| See-saws, tilting floors | party games and party golf | the see-saw bridge |
| Crumbling platforms | platformers | the dragon's back |
| Flooding and tides | party golf water levels; platformer water stages | the tide shallows |
| Carry the ball | Gongball's dribble; party games' carry-the-object modes | the carry stair |
| Rubber-banding the leader | kart racers' catch-up | the Front-runner |
| Wind | party golf fans; real golf | the jade wind dragon |
| Water hazards | real golf and minigolf | koi ponds, plunge pools (Dunk) |

## Proposed glossary lines (the builder adds them)

- **Golf-Fu**: the race mode: everyone tees off together and plays their own ball; first in the cup wins the Hole, most Holes wins the course. Strokes are counted only for show. _Avoid_: minigolf, Battle golf.
- **Hole**: one Golf-Fu layout from tee to cup, a Round of Golf-Fu. _Avoid_: level, course (the course is all the Holes).
- **Leg**: one stretch of a Hole's winding fairway between bends. _Avoid_: lane, section.
- **Front-runner**: in Golf-Fu, the fighter clearly ahead along the path (15 m or more); it carries a red lantern and can't sprint until the others close to 10 m. _Avoid_: leader (in UI), rubber band.
- **Dunk**: a lost ball comes back still to where its own fighter last struck it. _Avoid_: Splash (that word is on the Avoid list), out of bounds, penalty.
- **Bridge**: a straight walk across the void from one Leg to a later one; a **Plank**, gate bridge, see-saw bridge and the dragon's back are kinds of bridge. _Avoid_: beam, chord (in UI).
- **Hedge**: a wall along a Leg's edge where a far Leg is close, so no one skips the Hole. _Avoid_: fence.
- **Koi pond**: water in the fairway; a ball that rolls in is Dunked, a fighter who falls in is rung out. _Avoid_: water hazard, lake.
- **Tide shallows**: water that floods and drains on a cycle; balls float, fighters wade, nobody is rung out. _Avoid_: flood zone, river (for the rule).
- **Stream channel**: running water along the fairway that carries balls at no less than its flow and pushes fighters. _Avoid_: conveyor.
- **Trap lantern**: a paper lantern gliding on a wire across or along a Golf-Fu fairway; a ball rolling under it is thrown back up the Hole to its **exit** lantern. Balls only. _Avoid_: portal, teleporter, lantern pair.
- **Dragon mouth**: a stone dragon's head that swallows a ball at any pace while its jaws are open, and drops it from its tail. Balls only. _Avoid_: tunnel.
- **Taiko drum**: a drum flush in the fairway that throws a rolling ball along its throw line; a **beat drum** also throws fighters on its drummer's beat. _Avoid_: trampoline, jump pad.
- **Kicker**: a ramp with a lip that launches a ball hit hard enough; a slower ball rolls back. _Avoid_: jump, launcher.
- **Gong wall**: a balustrade set with gongs that send a ball away faster. _Avoid_: bumper board.
- **Gong gate**: a gate opened for a fixed 4 s by striking its gong, for everyone. _Avoid_: switch door.
- **Temple bell**: a bell rung by knocking a fighter into it; its boom shakes resting balls loose. _Avoid_: alarm.
- **Carry zone**: where walking over your own ball picks it up. _Avoid_: dribble zone.
- **Turning courtyard**: a round court whose ring wall turns, lining its doors up with the way in and out. _Avoid_: rotating platform.
- **See-saw bridge**, **dragon's back** (crumbling tiles): kinds of bridge, as above.
- **Ice** (data key `lacquer`), **sticky rice**: slick and sticky floors. _Avoid_: lacquer (in anything a player sees), glue.
- **Magnet jade**: a jade charm that pulls balls. _Avoid_: magnet (alone).
- **Moving cup**: a cup that slides on a groove. _Avoid_: moving hole.
- **Pachinko board**: a slope of pegs ending in slots. _Avoid_: plinko.
- **Giant abacus**: rods of beads across a Leg that strikes shove along. _Avoid_: sliding blocks.
- **Dragon boat**: a festival boat that carries what is on it downstream to the dock.
- **Rocket strip**: rockets laid across a lane that boost a ball and shove fighters. _Avoid_: firecracker strip (Firecracker is a Boss Hazard term), boost pad.
- Kept: **Bumper**, **Riser**, **Slider**, **Water wheel**, **Wooden dummy** (`mook_jong`), **Dummy gauntlet**, **Wind dragon**, **Opening scrum**.

## Open questions (each with a recommendation)

1. **Signature speed boosts in Golf-Fu.**
   - **Recommend:** a timed walking-speed boost gives no speed there, but keeps its other effects. Dashes and glides stay; landing on another Leg is a Ring-out.
2. **Smash against a wall in Golf-Fu.** The glossary says a Smashed fighter always leaves the Arena, but Golf-Fu's walls (balustrades, hedges, gauntlet, courtyard) are full height.
   - **Decided (the user, 2026-12-20):** a Smash always rings out. A Smashed fighter flies over the walls and is rung out (coming back down on the course it is rung out where it lands), then comes back where it fell after the usual wait. Walls hold every other knock.
3. **May fighters ride dragon boats?**
   - **Recommend:** yes. It gives the flood a fighter route, and knocking rivals overboard is the hole's brawl.
4. **Carry: own ball only?**
   - **Recommend:** own ball only (simple, and it matches today's own-ball targeting). Revisit if playtests want ball-stealing chaos.
5. **Front-runner effect strength.**
   - **Recommend:** no sprint only (`GOLF_FU_CATCHUP_WALK` 1.0). If the bench shows leaders still escape, try a walk of 0.9; if leaders never escape, raise the lead to 20 m.
6. **Gong gate re-strike.**
   - **Recommend:** a re-strike while open does nothing, so the 4 s window is fixed and readable and nobody holds it open. The other choice is restarting the 4 s.
7. **The gate bridge's value (27 m)** is the course's biggest single fighter saving.
   - **Recommend:** keep it, since it is open to everyone at once and needs a Swing first. If the bench shows everyone always takes it, move the gong 5 m further back.
8. **Stalls with no time limit.**
   - **Recommend:** nothing should stall a human. The per-hole bot test guards bots. An idle Room that never finishes is still the user's call.
9. **The dragon's back helps the leader.** The first across shuts it for 8 s behind them, which works against the catch-up rule.
   - **Recommend:** keep it as the hole's one first-come prize; the Front-runner, unable to sprint, is often not first there. If the bench shows it snowballs, let a tile under a Front-runner crumble in 0.4 s instead of 0.6.
10. **If chips come back later:**
   - Lobs would clear the gauntlet, the abacus and the courtyard ring.
   - The tee lawns and greens near far Legs (Thunder Drums, Lantern Banks) would need roofs or moving.
   - Decide when chips return.
11. **Should Lantern Banks get a second ball shortcut** now that the teleport pairs are gone?
   - **Recommend:** no. The gate bridge is the course's biggest saving and is open to everyone. The violet lantern swinging across it gives it a cost, and only to that route. A second shortcut would make the hole about routes again rather than timing. Revisit if playtests find the hole flat.
12. **Should trap lanterns touch fighters?** The user's rule is that obstacles hit fighters too.
   - **Recommend:** no. A moving post would block the walk without adding a decision, and the fighter's part is knocking rivals' balls under it. The other choice is a light paper bump (2 m/s, no Balance loss) as the lantern brushes past.
13. **Off-screen arrows for rivals' balls?**
   - **Recommend:** own ball only. Four arrows at the edges would be noise in a scramble, and the hole map already shows rivals.
