# Handoff: paused work and new-computer setup

Status as of 2026-12-19. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon look pass (restarted 2026-12-18 evening; the first session died, its unsaved drafts are in `build/dragon-look-leftovers/`, before-shots in `build/dragon-look-before/`). Each piece in its own worktree, Fable-reviewed, then collected on branch `dragon-look` for the user to play before `main`:
  - on `dragon-look` (2026-12-19, tests pass): new jade back, Sea of Clouds backdrop, new Pearl/bolt/imp orb models, the fight view effects (storm-cloud wave, fighters seen under her, hit/crash effects, Telegraphs, glow), 12 new sounds wired plus a pitch fix, and the **target hole** gameplay rule (wrong hole spits the Pearl out and she dives at it, user's choice). Each was Fable-reviewed and fixed. Review notes: `build/reviews/`.
  - 2026-12-19 (usage limit hit): `dragon-look` (pushed) has everything above plus the slimmer Cloud wave, the target hole's gold glow, the dragon's own Boss Rush title card, main merged in, and 9 more dragon sounds (NOT wired: one-line changes in `build/reviews/sfx-wiring-2.md`). Rule tests and smoke test passed before the last sounds merge. User wants ALL of it finished before anything goes into `main`, then tell the "Version 3.0 itch.io release" session it's in.
  - animator pass DONE and merged into `dragon-look` (e293d7f; entrance clip, smoothing, whisker damage, defeat), but NOT yet Fable-reviewed or re-tested after merge. Its bots lost all 6 test matches: check with `BOSSES=dragon` boss_bench whether the dragon got too hard (target hole + animation?). Its notes: `.claude/worktrees/agent-aaff4112bccb4f000/build/REPORT.md`.
  - sky run-in DONE and merged into `dragon-look` (4c21f53), not Fable-reviewed; rules-reviewer found no blockers (notes in build/reviews/dragon-look-rules/). Was in flight: sky run-in for Sea of Clouds on `worktree-agent-a1517475c97de54dd`; rules-reviewer notes go to `build/reviews/dragon-look-rules/NOTES.md`. Check those branches, Fable-review, merge into `dragon-look`.
  - still to do after: one pass on `dragon_boss_view.gd` for the crash camera (bridge and head in view, arrow if off-screen), Rage look (red glow, embers, darker sky, thunder), more visible Pearl bolts, wiring the 9 sounds; then test_rules, smoke test, merge into `main`. Small: unused dragon_cloud_wave.glb, trim body triangles, dragon_check.gd ground_glow nit. Roars stay code-built (user).

### Giant Octopus look pass (2026-12-19, in main)
New face and clubs, wet skin, defeat glitch into green digits, curling wave, oily ink, grab coil and putter props, restyled Taunt box, hit flinch, a Stunned flop showing the face, rising from the sea at the start (all on `octopus-look`, reviewed by Fable three times and the rules-reviewer). See `docs/boss-octopus.md` round 5. The user played it (2026-12-19) and it went into `main`.
Follow-ups planned (from the reviews; none blocking):
- The BOSS RUSH countdown banner hides its rise from the sea (moving or shortening it changes every Boss's banner: the user's call), and its hint is stale ("sever the bare tentacles": it is Stunned only by returned barrels and chip shots now).
- The monocle fling never fires on the .glb (the monocle is a bone, not a node; older than this pass).
- The grab coil doesn't flush red in its Rage, vanishes in one frame on a bite or free, and its stub has no taper.
- The putter floats (its tentacle tip joined to nothing) and stands upright on a tilted deck.
- A goalie's swat isn't faded out of a tentacle's hit recoil; `octopus_body_touch.gd` has unnamed numbers and small per-frame allocations.
- `boss_hit` could carry the struck part (`k`), so the view needn't guess it (boss-builder, shared code).
- A real modelled tongue (the view builds one); about 5-6k triangles recoverable from the suckers and club rims.
- The `--screenshot` boss shots are timed in real time, so a saved frame can show an earlier moment than its name says.

### Twists: Firecracker String + shaking Earthquake (done 2026-12-18, in main)
The Firecracker String (a little Nian, two runs) joined the Twists, and the Earthquake now shakes Fighters about instead of draining Balance, with ink-brush cracks. ADR 0005 rewritten (Twists may change movement). `-- --twist ID` forces one Twist every 10 s for playtesting. Open: no `twist_firecrackers` stinger yet (falls back to `twist`); smoke test not run.

### Marionette Nian (in main, 2026-12-19)
In `main` and on the Boss Rush ladder (`BOSS_ORDER` is `["boar","octopus","dragon","nian","ai"]`). Spec: `docs/boss-nian.md`; Fable review and its fixes: `.claude/worktrees/nian/build/review/NOTES.md`. test_rules and smoke.sh passed; four bots win 10/16. Merged at the user's request before they had played the final version.
Open follow-ups:
- The user plays it and we tune from that (difficulty, the curtains' timing, how readable the shadow, routine signs and lie glitch are).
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
5. Python 3 for `tools/audio` and `tools/art`; Blender for the modeler and animator.
6. Personal Claude Code settings to match, in `~/.claude/settings.json`: `"model": "opus"`, `"worktree": {"baseRef": "fresh"}`, `"autoCompactEnabled": true`. (plus `"advisorModel": "fable"` if available)

## Your Claude settings (personal, set once on each computer)
Paste this into Claude Code on the new computer:

> Set my user settings in ~/.claude/settings.json: model "opus", worktree baseRef "fresh", autoCompactEnabled true, tui "fullscreen", theme "auto", inputNeededNotifEnabled true, syncClaudeAiSkills false, syncClaudeAiPlugins false, disableClaudeAiConnectors true.

If your account there has Fable, also set advisorModel "fable" (the stronger reviewer); without it, leave it out. Optional: the Warp terminal plugin (`warp@claude-code-warp`), only if you use Warp. On Windows, if `blender` or `godot` isn't found, tell Claude where they're installed.
