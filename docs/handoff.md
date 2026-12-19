# Handoff: paused work and new-computer setup

Status as of 2026-12-19. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Bot difficulty (started 2026-12-19)
Spec: `docs/bot-difficulty.md`. Step 1 is in main: the measuring harness (`tools/balance_sim.py --brains A,B`, behaviour tables) plus today's bot frozen as the yardstick (`tools/bench/bot_brain_frozen.gd`) and its baseline (`tools/bench/bots_baseline_2026-12-19.json`); "Measuring a bot" in the spec has the commands and numbers. Step 2 (2026-12-19, branch `bot-levels-brain`, not merged): the Easy/Normal/Hard levels and animal personalities in `bot_brain.gd` (numbers in `rules.gd` `BOT_LEVELS`/`BOT_PERSONAS`; measured results in the spec's "Built" section). Combined with the lobby/Room level picker on branch `bot-levels`, Fable-reviewed (`build/review/NOTES.md` there); review fixes done: plans hold through the real matches' input delay (charged Swings, shots and Flash Cuts were lost online), Signature Telegraphs read, Lotus Dance as an answer, brisker levels, pill hidden where bots ignore it. smoke.sh passes. Waiting for the user to play it. Open: the Mouse still weakest at Normal (35%), Panda and Crane strongest at Hard (~67%), Hard's FFA shares not re-measured. Found on the way: in a 1v1 seat 1 wins 53%, in an FFA only 21% (fair 25%), a fairness question for the balance pass.

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon look pass: **in main 2026-12-19** (merge 21679e7). Includes the target Pearl hole gameplay rule (wrong hole spits the Pearl out, she dives at it). Review notes: `build/reviews/`.
- Small follow-ups: a `dragon_thunder` sound for her Rage (stand-in now); a rolled-back Rage still flashes and roars (`dragon_rage` not in CONFIRMED_ONLY, `rollback_session.gd:30`, a shared change to decide); her glow pops at crash and lift-off (`dragon_boss_view.gd` ~1729); a windier `intro_rush` for the cloud run-in; unused `dragon_cloud_wave.glb`; body triangles (74k) could be trimmed; `dragon_check.gd` still requires the empty `ground_glow`; `--anim-gallery --anim mist` crashes (`NianLaoLines` has no `visible`). Roars stay code-built (user).

### Giant Octopus look pass (2026-12-19, in main)
New face and clubs, wet skin, defeat glitch into green digits, curling wave, oily ink, grab coil and putter props, restyled Taunt box, hit flinch, a Stunned flop showing the face, rising from the sea at the start (all on `octopus-look`, reviewed by Fable three times and the rules-reviewer). See `docs/boss-octopus.md` round 5. The user played it (2026-12-19) and it went into `main`.
Follow-ups (done 2026-12-19, in main): the octopus countdown banner sits lower (`OCTOPUS_BANNER_Y`, other Bosses unchanged) with an up-to-date hint; the monocle flings off the .glb (its bone hidden by `OctopusBodyTouch`); the grab coil flushes in Rage and lets go over 0.25 s; the putter stands upright to the tilted deck; no recoil on a goalie swat; `boss_hit` carries `"part"` (`Boss.struck_part()`); the model has a real tongue (TongueOut/TongueLoll on their own player) and is 41k triangles (was 48k); the screenshot clock skips stalls.
Still open, small: the grab stub has no taper (a taper would meet a thick tentacle at the rail); the putter is not joined to a tentacle tip (its curl reads as holding it).

### Twists: Firecracker String + shaking Earthquake (done 2026-12-18, in main)
The Firecracker String (a little Nian, two runs) joined the Twists, and the Earthquake now shakes Fighters about instead of draining Balance, with ink-brush cracks. ADR 0005 rewritten (Twists may change movement). `-- --twist ID` forces one Twist every 10 s for playtesting. Open: no `twist_firecrackers` stinger yet (falls back to `twist`); smoke test not run.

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

### Golf-Fu winding holes (branch `worktree-agent-a8712a2383c0fa39d`, not merged)
Two new holes that wind and climb: Serpent Switchback and Pagoda Spiral (`path`, `width`, `bend`, `heights` in `GOLF_FU_COURSES`). Waiting for the user to play them (`--mode golf_fu --hole serpent_switchback`). Tests: `tests/hazards/test_golf_fu_winding.gd`; old holes checked unchanged tick for tick with seeded bots. Open: sounds, more winding holes, bot putting on winding greens.

### Golf-Fu course engine (branch `worktree-agent-a72cb7db274af7458`, not merged)
Groundwork for the course redesign (`docs/golf-fu-course.md`): per-waypoint `widths`, furniture placed `along` the path (s, across), rail-less `open` stretches and `lost` zones (a ball there is a Dunk: back where it was struck from after `GOLF_FU_DUNK_TIME`), a rung-out golfer coming back where it went off, and the Room's hole picker (the full course or one hole). `--hole ID` now plays that one hole (`--hole course`: the full course). The test hole `proving_ground` (`Rules.GOLF_FU_TEST_COURSES`) is picked only on a host run with `--test-holes`. Tests: `tests/hazards/test_golf_fu_engine.gd`. Open: a ball can fly off an open stretch onto another leg (a shortcut, by design or not); bots never chip or bank off a missing rail on purpose.

### Golf-Fu terrain follow-ups (open)
- rules-reviewer was never run on the terrain work.
- Fighters stay on the flat sim floor (drawn at terrain height); really climbing would mean reworking `Fighter.step`. Only if asked.
- Hit sparks and effects other than fighters/balls/projectiles aren't lifted onto terrain.
- No new sounds for Risers/Sliders/landings yet.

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

If your account there has Fable, also set advisorModel "fable" (the stronger reviewer); without it, leave it out. Optional: the Warp terminal plugin (`warp@claude-code-warp`), only if you use Warp. On Windows, if `blender` or `godot` isn't found, tell Claude where they're installed.
