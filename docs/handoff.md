# Handoff: paused work and new-computer setup

Status as of 2026-12-18. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon look pass (restarted 2026-12-18 evening; the first session died, its unsaved drafts are in `build/dragon-look-leftovers/`, before-shots in `build/dragon-look-before/`). Each piece in its own worktree, Fable-reviewed, then collected on branch `dragon-look` for the user to play before `main`:
  - running: fight effects in `dragon_boss_view.gd` (Cloud wave, fighters seen under her, hit/crash effects, lane Telegraphs, Pearl/bolt/imp-lightning glow); Sea of Clouds backdrop; her back as a bridge (model); Pearl/bolt/imp-orb models; missing dragon sounds; **gameplay**: one target Pearl hole, re-picked after each bridge, wrong hole spits the Pearl out (`dragon_pearl_rejected`), bots aim for it (needs rules-reviewer + smoke test before `main`).
  - queued after the fight-effects and model pieces: animator (smoother movement, entrance rising from the clouds with a roar, bigger defeat payoff, whisker-break damage reactions); then camera framing the crashed bridge and her head (arrow if off-screen), Rage look (red glow, embers, darker sky, thunder), the target hole's highlight.

### Twists: Firecracker String + shaking Earthquake (done 2026-12-18, in main)
The Firecracker String (a little Nian, two runs) joined the Twists, and the Earthquake now shakes Fighters about instead of draining Balance, with ink-brush cracks. ADR 0005 rewritten (Twists may change movement). `-- --twist ID` forces one Twist every 10 s for playtesting. Open: no `twist_firecrackers` stinger yet (falls back to `twist`); smoke test not run.

### Marionette Nian — built, waiting for the user to play it (2026-12-18)
All on branch `claude/nian-72a645` (worktree `.claude/worktrees/nian`), caught up with main on 2026-12-18: the Boss and its bots, the Shadow Puppet Stage, the round-2 model (concept 2, the shadow puppet), Lyria music, sound effects and the smoothed animation pass. The `wip/*-nian`, `boss-nian`, `model-nian`, `music-nian` and `sfx-nian` branches are older and superseded. Spec: `docs/boss-nian.md`. Open: the user plays it; `tests/smoke.sh` before it goes into main; the green eye's line has no voice clip (`nian_eye_line_<n>`, paid, only if asked).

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
