# Handoff: paused work and new-computer setup

Status as of 2026-12-18. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon look pass (restarted 2026-12-18 evening; the first session died, its unsaved drafts are in `build/dragon-look-leftovers/`, before-shots in `build/dragon-look-before/`). Each piece in its own worktree, Fable-reviewed, then collected on branch `dragon-look` for the user to play before `main`:
  - on `dragon-look` (2026-12-19, tests pass): new jade back, Sea of Clouds backdrop, new Pearl/bolt/imp orb models, the fight view effects (storm-cloud wave, fighters seen under her, hit/crash effects, Telegraphs, glow), 12 new sounds wired plus a pitch fix, and the **target hole** gameplay rule (wrong hole spits the Pearl out and she dives at it, user's choice). Each was Fable-reviewed and fixed. Review notes: `build/reviews/`.
  - **paused 2026-12-19 by the user.** The animator pass (smoother movement, entrance rising from the clouds, bigger defeat, whisker-break damage) was stopped mid-way; its unfinished, unreviewed work is on `wip/dragon-anim` (built on `dragon-look`; it was about to do the Blender clips). Resume by giving a fresh animator that branch, then Fable review.
  - queued after it: camera framing the crashed bridge and her head (arrow if off-screen), Rage look (red glow, embers, darker sky, thunder), the target hole's glow (client reads snapshot[36] and `dragon_pearl_rejected`; must land before `main`), a sky run-in instead of the bamboo one on this Arena, bolts hard to see in flight.
  - before `main`: user plays it, rules-reviewer, smoke test (gameplay change). Roars stay code-built for now (user).

### Twists: Firecracker String + shaking Earthquake (done 2026-12-18, in main)
The Firecracker String (a little Nian, two runs) joined the Twists, and the Earthquake now shakes Fighters about instead of draining Balance, with ink-brush cracks. ADR 0005 rewritten (Twists may change movement). `-- --twist ID` forces one Twist every 10 s for playtesting. Open: no `twist_firecrackers` stinger yet (falls back to `twist`); smoke test not run.

### Marionette Nian — paused 2026-12-19 by the user, close to done
Everything is on branch `claude/nian-72a645` (worktree `.claude/worktrees/nian`), tests pass. Spec: `docs/boss-nian.md`. Older `wip/*-nian`, `boss-nian`, `model-nian`, `music-nian`, `sfx-nian` branches are superseded.
- Added 2026-12-18/19 after the user played it: painted night backdrop (curtains, town below, lanterns), the shadow as the model's real silhouette with the camera framing the paper below the Boss bar, Puppet routines and a Lying shadow in Rage (bench: 4 bots win 9/16, was 12/16; user: keep it, tune after playing; lies only on single attacks), string-cut juice, string wear and string pips on the Boss bar, cower and bow, LAO-9000 typed lines during the fight, 24 voiced LAO lines (eye + fight, $0.21), firecracker landing arc and fuse, rim boards cracking away, Sweeping curtains in Rage, four stage sounds.
- Fable review: `.claude/worktrees/nian/build/review/NOTES.md` (1 high, 3 medium, 7 low). Fixes were started and stopped: none done for the stage (H1 curtains can ring fighters out, M1 boards vs real floor, L3 stage flashing, L6 hazards after defeat, L1/L2 docs; branch `nian-stage-play`); half done for the Nian on `nian-harder` (WIP commit: M3 a lie never reveals a dance + a sound on `nian_lie`, L3 view flashing, L7, L4, L5, M2, L2). Resume: one arena-builder and one boss-builder, each merging `claude/nian-72a645` first, then combine, test, smoke.sh.
- Then: the user plays it; only then into `main`.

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
