# Handoff: paused work and new-computer setup

Status as of 2026-12-18. Run `git fetch` first; anything here may have moved on since.

## Paused work

### Giant Octopus and Pearl Dragon (in main)
Both Bosses are in `main` (`BOSS_ORDER` is `["boar","octopus","dragon","ai"]`).
- Pearl Dragon visual pass (started 2026-12-18): sky and Sea of Clouds backdrop, the Cloud wave (reads as a black rope today), the crashed bridge's back, hit and crash effects, fighters hidden under her body. Pieces in their own worktrees, collected on branch `dragon-look` for the user to play before it goes into `main`.
- Still missing dragon sounds (imp, wave, lock, dash) and the `twist_firecrackers` stinger: being made on a sound-effects branch.

### Giant Octopus look pass (2026-12-19, in main)
New face and clubs, wet skin, defeat glitch into green digits, curling wave, oily ink, grab coil and putter props, restyled Taunt box, hit flinch, a Stunned flop showing the face, rising from the sea at the start (all on `octopus-look`, reviewed by Fable three times and the rules-reviewer). See `docs/boss-octopus.md` round 5. The user played it (2026-12-19) and it went into `main`. Open: the BOSS RUSH countdown banner hides its arrival (a shared banner; the user's call); its banner hint is stale ("sever the bare tentacles"); the monocle fling never fires on the .glb (older); the grab coil doesn't flush in Rage. `tests/twists/test_firecrackers.gd` ("the second run starts on the side the first one left by") fails about 1 run in 5 with no shared code changed: a flaky test in main, worth a look.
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

### Nian — paused
Snapshots on `wip/boss-nian` and `wip/model-nian`; see `docs/boss-nian.md`.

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
