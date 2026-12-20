# Handoff: paused work and new-computer setup

Status as of 2026-12-19. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Bot difficulty (in main 2026-12-19)
Spec and measured numbers: `docs/bot-difficulty.md` ("Measuring a bot", "Built"). Easy/Normal/Hard levels and animal personalities (`bot_brain.gd`, numbers in `rules.gd` `BOT_LEVELS`/`BOT_PERSONAS`), chosen on the Quick match page (remembered) or per bot in a Room (`--bot-level L` on the command line). Boss Rush, Gongball and Training dummies keep their old bots at every level; Golf-Fu's bot reads the level only for how often it fights on the way and how long its shots are (`GOLF_FU_BOT_LEVELS`, 2026-12-20). Measuring: `tools/balance_sim.py --brains A,B` against the frozen yardstick `tools/bench/bot_brain_frozen.gd` (baseline `tools/bench/bots_baseline_2026-12-19.json`). Fable-reviewed, rules-reviewed, smoke.sh passes; the user played Hard 1v1 and approved.
Open: Normal beats the old bot 73% (is it too hard for newcomers? a playtest question); the Mouse is weakest at Normal (35%) and Panda/Crane strongest at Hard (~67%), balance-pass questions; in a 1v1 seat 1 wins 53%, in an FFA only 21% (fair 25%); the Room's "Start match" button text is cut off ("START MAT…", older than this work).

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon look pass: **in main 2026-12-19** (merge 21679e7). Includes the target Pearl hole gameplay rule (wrong hole spits the Pearl out, she dives at it). Review notes: `build/reviews/`.
- Small follow-ups: a `dragon_thunder` sound for her Rage (stand-in now); a rolled-back Rage still flashes and roars (`dragon_rage` not in CONFIRMED_ONLY, `rollback_session.gd:30`, a shared change to decide); her glow pops at crash and lift-off (`dragon_boss_view.gd` ~1729); a windier `intro_rush` for the cloud run-in; unused `dragon_cloud_wave.glb`; body triangles (74k) could be trimmed; `dragon_check.gd` still requires the empty `ground_glow`; `--anim-gallery --anim mist` crashes (`NianLaoLines` has no `visible`). Roars stay code-built (user).

### Giant Octopus look pass (2026-12-19, in main)
New face and clubs, wet skin, defeat glitch into green digits, curling wave, oily ink, grab coil and putter props, restyled Taunt box, hit flinch, a Stunned flop showing the face, rising from the sea at the start (all on `octopus-look`, reviewed by Fable three times and the rules-reviewer). See `docs/boss-octopus.md` round 5. The user played it (2026-12-19) and it went into `main`.
Follow-ups (done 2026-12-19, in main): the octopus countdown banner sits lower (`OCTOPUS_BANNER_Y`, other Bosses unchanged) with an up-to-date hint; the monocle flings off the .glb (its bone hidden by `OctopusBodyTouch`); the grab coil flushes in Rage and lets go over 0.25 s; the putter stands upright to the tilted deck; no recoil on a goalie swat; `boss_hit` carries `"part"` (`Boss.struck_part()`); the model has a real tongue (TongueOut/TongueLoll on their own player) and is 41k triangles (was 48k); the screenshot clock skips stalls.
Still open, small: the grab stub has no taper (a taper would meet a thick tentacle at the rail); the putter is not joined to a tentacle tip (its curl reads as holding it).

### Hot Bao Twist (in main 2026-12-20)
A steaming bun lands on the Fighter with the most Balance; a landed strike passes it on (not a Parried or Dodged one); whoever holds it when the fuse runs out is Stunned 2.75 s (`BAO_STUN`, tuned by playtest), and a Stun blocks Recovery. Spec `docs/twist-hot-bao.md`; bun model `art/blender/props/hot_bao.py`, size `BUN_SCALE` in `bao_fx.gd`. Open: the spec's HUD icons (bun by the holder's portrait, dizzy icon); a Stun still waiting (ledge hang) shows dizzy stars in the client. `-- --twist bao` to playtest.

### Twists: Firecracker String + shaking Earthquake (done 2026-12-18, in main)
The Firecracker String (a little Nian, two runs) joined the Twists, and the Earthquake now shakes Fighters about instead of draining Balance, with ink-brush cracks. ADR 0005 rewritten (Twists may change movement). `-- --twist ID` forces one Twist every 10 s for playtesting. The `twist_firecrackers` stinger came with Hot Bao.

### Marionette Nian (in main, 2026-12-19)
In `main` and on the Boss Rush ladder (`BOSS_ORDER` is `["boar","octopus","dragon","nian","ai"]`). Spec: `docs/boss-nian.md`; Fable review and its fixes: `.claude/worktrees/nian/build/review/NOTES.md`. test_rules and smoke.sh passed; four bots win 10/16. Merged at the user's request before they had played the final version.
Open follow-ups:
- 2026-12-19 harder pass (user found it too easy): rest 1.15 s, more and longer Puppet routines, and the new String jerk (a struck string's limb twitches 0.5-0.75 s, then strikes its marked ring; Dodge avoids, Parry turns it back for 20). Fable-reviewed and fixed; tests and smoke.sh pass. Bench, wins of 64: four bots 40 -> 21, two 20 -> 12, one 6 -> 1.
- The user plays the harder version and we tune from that. Open small calls: should a shot from afar start a twitch, may rings from two limbs stack, is the jerk's knock (10) too strong near the rim.
- The user found the stage "slightly empty" (fine for now): more life on or around it later.
- Bots dodge a lit firecracker bundle, not its landing spot (teaching them the landing spot made a lone bot outlast the Nian).
- A curtain's shove is weak or none near the rim (the price of never ringing anyone out).
- Each player's screen picks its own LAO-9000 line, so two players can see different lines.
- The lie's reveal reuses `ai_lock_on` and a creak; it could get a sound of its own.
- The bench and the motion tools (`tools/boss_bench.gd`, `tools/nian_motion.gd`, `tools/nian_shadow_poses.gd`) are where to check changes.
- Stale branches and worktrees can be cleaned up: `claude/nian-72a645`, `nian-*`, `sfx-puppet-stage`, `wip/*-nian`, `boss-nian`, `model-nian`, `music-nian`, `sfx-nian`, `arena-puppet_stage`.

### Monkey's Hair Clone rework (done 2026-12-17, in main)
- **No more Parry on the decoy's spin.** Today the decoy's spin is a Signature strike, so a Parry turns it back and knocks the Monkey off. Take that away: the spin can't be Parried (a Dodge still avoids it). Update the glossary's Hair Clone entry and the tests that expect the turn-back.
- **A second move while vanished.** While vanished, the Monkey's player can reappear with a staff strike: he stretches his staff out to full length in a long, narrow line along his aim (like the Monkey King's growing staff). It's a new strike, so decide with the user whether a Parry can turn it back, its reach, width, power and drain (tunables in `rules.gd`), and which button triggers it (Signature again already means "reappear"; Swing while vanished is one option).
- A sound for the staff strike (sound-effects-master).

### Golf-Fu course redesign (paused 2026-12-19; about two-thirds done)
The plan: nine winding minigolf holes (130-300 m each) built around gimmicks. Spec: `docs/golf-fu-course.md`; sketches: `docs/golf-fu-sketches/` (`overview.png` shows all nine). How the code is split: `docs/golf-fu-engine.md` (each gimmick family is its own file under `scripts/shared/hazards/golf_fu/gimmicks/`, with its own test hole, view handler and tests).

**In main (reviewed, tests and smoke pass):**
- the course engine: modules, the floor interface, Bridges, walls and hedges, gimmick hooks
- the fighter rules: equal speeds in Golf-Fu; the Front-runner (15 m ahead: no sprint and a red lantern, off below 10 m); front rows rotating each hole; landing on another Leg is a Ring-out; 4 s respawn; no time limit
- bot fixes: lone bots always hole out
- the moving floors (builder C): windy Plank with the jade wind dragon, see-saw, crumbling tiles, turning courtyard, carry zones, tide and dragon boats
- the ball surfaces (builder A): lacquer, rice, koi ponds and stream, kickers, rocket strips, ball-only pachinko pegs, magnet jade, gong walls, moving cup, one-way trap lanterns, dragon mouth
- the HUD: off-screen ball arrow, "your ball went HERE" moment, hole map, flyover, hole picker
- all the obstacle models (`golf_fu_props.gd`), effects (`scripts/client/golf_fu_fx/`) and sounds (`assets/audio/sfx/golf_fu_*`)

**Paused branches on GitHub (each ends with a "WIP (paused)" commit; build/REPORT.md, where saved, has the details):**
1. `golf-fu/strikers` (builder B): spinning dummies and the three-dummy gauntlet, water-wheels, gong gate, temple bell, abacus, taiko drums. Reviewed twice, with all must-fixes done. Last two asks were in progress: widen the gauntlet's timing slack from about 0.1 s to at least 0.3 s, with a test; fix the lone rabbit bot on `test_mook_jongs` and make the bot tests cover every animal. Then the rules-reviewer, merge to main, and smoke.
2. `golf-fu/holes-1-bamboo-jade-thunder`: Bamboo Bend, Jade Pavilion and Thunder Drums are laid out with their non-striker gimmicks, with hole tests. It had merged the strikers and was working on slow bots at the abacus (worse on lacquer). The user played Jade Pavilion, Bamboo Bend and Thunder Drums once; no feedback yet.
3. `golf-fu/holes-2-lantern-bell-waterfall`: Lantern Banks, Bell Temple and Waterfall Run are built (16 m tees, wide and narrow stretches), merged with main and the strikers, with hole tests, rollback runs and screenshots; it needs a Fable review and the user's play.
   - Known: a ball resting against the courtyard's inside wall just beside a gate can still stall a bot.
   - Known: bots' pachinko-board play and the lone mouse's green play are chaotic; re-run the hole gates after the charged-Swing bot rework.
4. `golf-fu/holes-3-river-dragon-cloud`: River Festival, Dragon Spine and Cloud Stair, early. It was writing the hole tests when paused, and they may not pass yet.

**Combined (2026-12-20):** `golf-fu/all-holes` merges holes 1, 3 and 2 onto main for one playtest of all nine holes, in the spec's order with Cloud Stair last. The old holes (ember_links, serpent_switchback, pagoda_spiral, the old straight Cloud Stair and Dragon Spine test copies and new_bamboo_bend) are gone from the course, the Room's picker and the tests; tests that used them now run on the nine holes, `proving_ground` or a gimmick family's test hole. A striker's bot say is now `"paced"` (its pace wins over a floor's softened charge); `"timed"` keeps main's meaning (Rules.golf_fu_bot_lead). Bot runs on Bamboo Bend and Thunder Drums are crash checks only (main's charged-Swing bots take far longer on Thunder Drums than the branch's did). Not on main yet: waits for the user's play.

**To resume:** finish 1 and merge it. Then each hole branch merges main, finishes its holes (with bots holing out alone for every animal, a 4-bot match finishing, rollback checks, and screenshots), gets a Fable review and the rules-reviewer, and merges. The user plays each batch. Then:
- the stage-designer does nine code-only backdrops and floor textures, once the user is happy with the hole shapes
- a playtester balance bench, then smoke

**Decisions made:**
- pachinko pegs are ball-only (fighters step over them)
- trap lanterns don't touch fighters
- off-screen arrow for your own ball only
- no chip shots (kicker ramps instead)
- strokes don't count; no time limit
- a Ring-out returns you where you fell
- a Smash always rings out (2026-12-20): a Smashed fighter flies over Golf-Fu's walls and is rung out (`Hazard.smash_flies_through`); the old `keeps_smashed` hook is gone. The paused branches above may still override `keeps_smashed` in their gimmick families: drop those overrides when merging main.

**Working rules for this project:** helpers never open game windows on the user's screen (headless, or off-screen with `--position 4000,4000 --resolution 640x360`); a fresh Fable review of every piece before merging; the rules-reviewer before committing.

## Releasing on itch.io
Page: https://mendik3.itch.io/leaping-tiger, butler target `mendik3/leaping-tiger`, channels `mac` and `windows`. See `docs/release.md`. butler needs a terminal for login, so the user logs in once by hand (`butler login`); after that push with `butler push build/release/<v>/<target> mendik3/leaping-tiger:<channel> --userversion <v>`.

## Setting up on a new computer
1. Install Git, Git LFS and Godot 4.7.2 (plus its export templates if releasing). On Windows, use Git Bash for `tests/smoke.sh`.
2. `git lfs install`, then clone `git@github.com:mendik3/leaping-tiger.git` (set up a GitHub SSH key or `gh auth login` first).
3. Copy `.env` (the OpenRouter key) over by hand from the old computer, never through GitHub. `.env.example` shows its shape.
4. `godot --headless --import`, then the two test commands in `CLAUDE.md`.
5. Python 3 with numpy (`python3 -m pip install numpy`) for `tools/audio`, and Python 3 for `tools/art`; Blender for the modeler and animator.
6. Personal Claude Code settings to match, in `~/.claude/settings.json`: `"model": "opus"`, `"worktree": {"baseRef": "fresh"}`, `"autoCompactEnabled": true`. (plus `"advisorModel": "fable"` if available)

## Your Claude settings (personal, set once on each computer)
Paste this into Claude Code on the new computer:

> Set my user settings in ~/.claude/settings.json: model "opus", worktree baseRef "fresh", autoCompactEnabled true, tui "fullscreen", theme "auto", inputNeededNotifEnabled true, syncClaudeAiSkills false, syncClaudeAiPlugins false, disableClaudeAiConnectors true.

If your account there has Fable, also set advisorModel "fable" (the stronger reviewer); without it, leave it out. Effort: this computer runs at medium with Fable reviewing; on an account without Fable, use high effort (`/model` or `/config`) to make up for it. Optional: the Warp terminal plugin (`warp@claude-code-warp`), only if you use Warp. On Windows, if `blender` or `godot` isn't found, tell Claude where they're installed.

## Working without Fable (personal account)
If Fable isn't available, a Fable review can't run. Do this instead:
- **Review each big piece twice, independently:** a fresh Opus reviewer that gets only the worktree, the diff and before/after screenshots (not the coordinator's verdict), plus `/code-review high`. The rules-reviewer still runs before committing, as always.
- **Always run the determinism test (`tests/net/test_rollback.gd`) and `tests/smoke.sh` on every big piece** (Boss, Fighter, Arena, mode, networking), even when they'd otherwise be skipped.
- **Each confirmed review bug gets a test** so it can't come back.
- **Mind usage limits:** at most one or two helpers at a time; split big features into chunks that finish and get reviewed within one session.
- The user still plays each big piece before it goes into `main`.
