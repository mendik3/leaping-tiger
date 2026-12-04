# Leaping Tiger

_(Codename: Zoon.)_

A 3D party brawler for our friend group: animal fighters knock each other off a floating arena with charged golf swings. Kung fu animals meet sumo meets battle golf. Words used here are defined in [GLOSSARY.md](GLOSSARY.md), and the big decisions are recorded in [docs/adr/](docs/adr/).

**Milestone 1 (current):** an online blockout duel. Simple panda and rabbit fighters, one flat arena and the full rules (swing, dodge, parry, balance, ring-out, sudden death, first to 3), played over a real dedicated server.

## Play

Requires [Godot 4.7](https://godotengine.org) (`brew install --cask godot` on Mac).

1. Start a server (see below) or use a friend's.
2. Open the project in Godot and press Play (or run `godot --path .`).
3. Press any key on the title, then **Play**: type the server address and **Host match**, and share the 4-letter code. Friends choose **Join by code** and type it in. (**Quick match** starts a private server on your machine and fills the Room with bots.)
4. Pick a fighter and press **Start match** once 2–4 players are in. In a match, **Esc** opens the match menu (the match keeps running); after it, everyone votes for a **Rematch** or goes back to fighter select.

Settings (audio buses, window, quality, camera shake, flashing, hit-stop, combo counter, name) live in `user://settings.cfg`. Client flags: `--connect HOST[:PORT]` (straight to the Play menu), `--name`, `--settings PATH`, `--window-size WxH`, `--quick-match N`, and for screenshots `--ui-tour DIR`, `--shot-pause DIR`, `--shot-rematch DIR`, `--menu-screenshot DIR`, `--lobby-screenshot DIR`.

Each fighter plays as its archetype, plus one small trait and its own signature move. The numbers are in `ANIMALS` and `SIGNATURES` in `scripts/shared/rules.gd`.

| Fighter | Name | Archetype | Club | Trait | Signature |
|---|---|---|---|---|---|
| Panda | Master Bao | Heavy | Bamboo cane | Longer parry window | Dumpling Avalanche: curls up and rolls where you aim, growing; fighters it hits stick to the ball until it bounces and flings them |
| Bear | Captain Salmon | Heavy | Frozen salmon | Fully charged swings drain more balance | Catch of the Day: casts a fishing line, hooks the first fighter it reaches, reels them in and slaps them with the salmon |
| Rhino | Iron Horn | Heavy | Stone pillar | Hardest to shove in sumo contact | Iron Wall Charge: an unsteerable charge that plows through everyone in the way, ending in a stomp all round |
| Elephant | Lao Heffalump | Heavy | Palm frond | Longest reach, slowest charge | Monsoon Trumpet: a cone blast of music notes that pushes without draining balance and leaves a slippery rain puddle |
| Tiger | Tig-Hu | Medium | Golf driver | None: the baseline fighter | Bounce Bounce Pounce: three steerable bounces (E, then aim); each landing strikes all round, the last one biggest |
| Monkey | Xiao Wukong | Medium | Bo staff | Wider swing arc | Hair Clone: vanishes for 1.3 s, leaving a decoy that pops if hit; when it reappears (or E again) the decoy spins all round |
| Crane | Lady Lotus | Medium | Fishing rod | Longer dodge | Lotus Dance: 2 s spinning on one leg, unmovable; whoever strikes it is spun round and flung |
| Kangaroo | Roo-Roo | Medium | Cricket bat | Knocks fighters lower and flatter | Pouch Punch: big boxing gloves pop out for a three-jab flurry stepping in, then a double kick that launches |
| Rabbit | Jade Rabbit | Light | Guitar | Shortest dodge cooldown | Power Chord: burrows (untouchable, moving), pops up striking, then slams a chord whose three sound pulses push ever further |
| Mouse | Xiao Shu | Light | Chopstick | Fastest charge | Cheesy Scurry: 2 s of speed, slipping through fighters, leaving a cheese puddle that slows opponents |
| Frog | Lily-Za | Light | Ping-pong paddle | Stops sliding sooner after knockback | Ping-Pong Smash: the tongue pulls the first fighter in a lane in, then the paddle smacks them back out along the line |
| Duck | Auntie Yaya | Light | Umbrella | Takes less knockback while charging | Umbrella Glide: a long steerable glide that also works mid-knockback (it can save her from a Ring-out), landing with a scolding umbrella whack |

| Control | Action |
|---|---|
| WASD | Move |
| Hold left mouse, release | Charge a swing, then hit toward the cursor. Fully charged, it becomes a spin that hits all round with longer reach |
| Space | Dodge (a short roll that avoids hits) |
| Space while holding a full charge | Flash Cut: a slicing dash along the aim, untouchable while it dashes; slices everyone it passes through sideways |
| Shift or right mouse (tap) | Parry: tap just before a swing or signature strike lands to knock the attacker back. A miss leaves you open for a moment |
| E, Q or middle mouse | Signature: your animal's special move, then a cooldown (shown at the bottom of the screen) |

Twists, random happenings mid-round, are on by default: falling coconuts, an earthquake, a golden peach that restores balance and your signature, and a gong that makes every hit harder. Untick them in the Room to play without.

## Run a server

Locally:

```sh
godot --headless --path . -- --server --port 7777
```

In Docker (for the VPS):

```sh
docker build -t zoon-server .
docker run -d --restart unless-stopped -p 7777:7777/udp zoon-server
```

The server uses UDP port 7777, so open it in the VPS firewall. Any small Linux VPS (1 vCPU, 512 MB) is enough.

### Playtest log and balance report

The server appends one JSON line per finished round to a playtest log: the arena, round length, sudden death, and for each fighter its animal, whether it won, when it rang out and its hits landed and taken. After a playtest evening, summarise the log to see which fighters win more or less than their fair share:

```sh
python3 tools/balance_report.py playtest_log.jsonl
```

The log goes to `user://playtest_log.jsonl`: `~/Library/Application Support/Godot/app_userdata/Zoon/` on a Mac and `~/.local/share/godot/app_userdata/Zoon/` on Linux. Start the server with `--playtest-log PATH` to write it somewhere else, or `--playtest-log off` to turn it off. In Docker, keep the log across restarts with a volume: add `-v zoon-logs:/home/zoon/.local/share/godot` to `docker run`.

## Test

```sh
godot --headless --import                                    # once, and after adding a class_name script
godot --headless --path . --script res://tests/test_rules.gd # rule tests
tests/smoke.sh                                               # real server + 2 bots play a full match
```

## Debug options

The client takes these options after a `--` on the Godot command line:

- `--connect HOST`
- `--port N`
- `--name NAME`
- `--bot` plays by itself. Use it with `--create [--wait N]` or `--join CODE`, plus `--animal NAME` (a key of `ANIMALS` in `rules.gd`). A creating bot also takes `--arena ID` (an id from `ARENAS` in `rules.gd`).
- `--quit-after-match`
- `--speed N` speeds up time; set it the same on the server and every client.
- `--screenshot DIR` saves frames 2s, 6s and 12s into a match.

## Layout

```
scripts/shared/   rules every machine runs: Rules (tunables), Fighter, RoundSim, InputFrame
scripts/server/   dedicated server: rooms, matches, input queues
scripts/client/   menu, lobby, 3D view, prediction and interpolation
scripts/shared/hazards/      one file per arena hazard (Hazard subclasses)
scripts/client/arena_views/  one file per arena look (ArenaView subclasses)
tests/hazards/               one test file per arena hazard
scripts/net/      the Net autoload: every RPC in one place
tests/            rule tests and the end-to-end smoke test
```

## How the netcode works (ADR 0003)

- The server runs every round at 30 ticks per second and has the final say.
- Your client predicts only your own fighter, running the same `Fighter.step()` on your inputs, so moving, dodging and charging feel instant.
- Every snapshot, your client resets your fighter to the server's state and replays the inputs the server hasn't processed yet.
- Other fighters are drawn about 100 ms in the past, smoothed between snapshots.
- Hits, knockback and ring-outs come only from the server.

All tuning numbers are in `scripts/shared/rules.gd`.
